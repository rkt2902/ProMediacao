import 'package:flutter/foundation.dart';

import '../../../app/connectivity.dart';
import '../../requests/application/client_request_result.dart'
    show newIdempotencyKey;
import '../domain/insurance_models.dart';
import 'insurances_controller.dart';

/// Campos do formulário, pela ordem do ecrã (foco no primeiro erro).
enum InsuranceFormField { type, insurer, insurerOther, date, premium, note }

/// Erros de campo (03-design, ecrã 4, "Validação"). A página escolhe a
/// frase; o servidor decide sempre.
enum InsuranceFieldError {
  /// "Escolha o tipo de seguro."
  typeMissing,

  /// "Escolha a seguradora. Se não estiver na lista, escolha «Outra»."
  insurerMissing,

  /// "Escreva o nome da seguradora."
  insurerOtherMissing,

  /// Mais de 60 caracteres.
  insurerOtherTooLong,

  /// Com `<` ou `>`.
  insurerOtherInvalid,

  /// "Indique o dia, o mês e o ano."
  dateIncomplete,

  /// "Esta data não existe. Confira o dia e o mês."
  dateImpossible,

  /// "Confirme a data de renovação. Tem de estar entre {min} e {max}." (1.2)
  dateOutOfRange,

  /// "Indique o prémio em euros, por exemplo 412,30."
  premiumInvalid,

  /// "O prémio tem de ser até 99 999,99 €."
  premiumTooHigh,

  /// Mais de 200 caracteres.
  noteTooLong,

  /// "A nota não pode ter os sinais < e >."
  noteInvalid,

  /// Recusa do servidor sem frase própria (campo marcado).
  serverRejected,
}

enum InsuranceFormPhase {
  /// A preencher.
  editing,

  /// "A guardar…": campos e "Cancelar" inertes.
  saving,

  /// Guardado: a página fecha (novo: lista; edição: detalhe).
  saved,

  /// Edição de um seguro que já não existe: a página vai para a lista com
  /// "Este seguro já não existe." (o aviso já está no controlador da lista).
  gone,
}

/// Falha a gravar, por cima do botão (o que foi escrito fica).
enum InsuranceSaveError {
  /// "Não foi possível guardar. O que escreveu continua aqui. Tente de
  /// novo." (o botão passa a "Tentar de novo").
  failed,

  /// "Chegou ao limite de 30 seguros. Apague um para adicionar outro."
  limit,
}

/// Formulário "Adicionar seguro" / "Editar seguro" (1.1 a 1.4, 3.2, 6.1).
///
/// - Abre logo (sem esqueleto); as listas chegam de
///   [InsurancesController.ensureOptions].
/// - A chave de criação é gerada uma vez ao abrir e reenviada igual em
///   "Tentar de novo" e no toque duplo (1.4). Só `idempotency_key_reused`
///   (conteúdo mudou depois de uma falha) gera chave nova, uma vez.
/// - [save] grava uma só vez: enquanto [InsuranceFormPhase.saving], novos
///   toques não fazem nada.
class InsuranceFormController extends ChangeNotifier {
  /// Novo seguro. [typeCode] e [insurer] vêm de `?tipo=` / `?seguradora=`
  /// (atalho 6.1): ficam preenchidos e marcados em [prefilled].
  InsuranceFormController.create(
    this._list,
    this._connectivity, {
    String? typeCode,
    String? insurer,
    String? insurerOther,
    String Function()? newKey,
  }) : editing = null,
       _newKey = newKey ?? newIdempotencyKey,
       _typeCode = _clean(typeCode),
       _insurer = _clean(insurer),
       _insurerOther = insurerOther ?? '' {
    _key = _newKey();
    if (_typeCode != null) _prefilled.add(InsuranceFormField.type);
    if (_insurer != null) _prefilled.add(InsuranceFormField.insurer);
    _init();
  }

  /// Editar [insurance] (todos os campos com o valor guardado).
  InsuranceFormController.edit(
    this._list,
    this._connectivity,
    ClientInsurance insurance, {
    String Function()? newKey,
  }) : editing = insurance,
       _newKey = newKey ?? newIdempotencyKey,
       _typeCode = insurance.typeCode,
       _insurer = insurance.insurer,
       _insurerOther = insurance.insurerOther ?? '',
       _day = '${insurance.renewalDate.day}',
       _month = '${insurance.renewalDate.month}',
       _year = '${insurance.renewalDate.year}',
       _premium = insurance.annualPremiumCents == null
           ? ''
           : formatPremiumInput(insurance.annualPremiumCents!),
       _note = insurance.note ?? '' {
    _init();
  }

  final InsurancesController _list;
  final AppConnectivity _connectivity;
  final String Function() _newKey;

  /// O seguro em edição; nulo = novo.
  final ClientInsurance? editing;

  bool _disposed = false;
  String? _key;

  String? _typeCode;
  String? _insurer;
  String _insurerOther;
  String _day = '';
  String _month = '';
  String _year = '';
  String _premium = '';
  String _note = '';
  final Set<InsuranceFormField> _prefilled = {};

  InsuranceFormPhase _phase = InsuranceFormPhase.editing;
  Map<InsuranceFormField, InsuranceFieldError> _errors = const {};
  InsuranceSaveError? _saveError;
  bool _submitted = false;
  ClientInsurance? _saved;

  bool get isEdit => editing != null;

  /// A chave de criação em uso (testes e diagnóstico).
  String? get idempotencyKey => isEdit ? null : _key;

  InsuranceOptions? get options => _list.options;

  String? get typeCode => _typeCode;
  String? get insurer => _insurer;
  bool get isOtherInsurer => _insurer == otherInsurerCode;
  String get insurerOther => _insurerOther;
  String get day => _day;
  String get month => _month;
  String get year => _year;
  String get premium => _premium;
  String get note => _note;

  /// Valores que a app pôs e a cliente ainda não conferiu (`realce`, 6.1).
  Set<InsuranceFormField> get prefilled => Set.unmodifiable(_prefilled);

  /// Veio do atalho (6.1): linha `info` no topo.
  bool get fromShortcut => !isEdit && _prefilled.isNotEmpty;

  InsuranceFormPhase get phase => _phase;
  bool get isSaving => _phase == InsuranceFormPhase.saving;

  /// Erros por campo (só depois de carregar em "Guardar").
  Map<InsuranceFormField, InsuranceFieldError> get errors => _errors;
  InsuranceFieldError? errorOf(InsuranceFormField f) => _errors[f];

  /// O primeiro campo com erro (foco).
  InsuranceFormField? get firstError {
    for (final f in InsuranceFormField.values) {
      if (_errors.containsKey(f)) return f;
    }
    return null;
  }

  /// "Corrija os {n} campos assinalados."
  int get errorCount => _errors.length;

  InsuranceSaveError? get saveError => _saveError;

  /// O botão diz "Tentar de novo" depois de uma falha a gravar.
  bool get retrying => _saveError == InsuranceSaveError.failed;

  /// "Guardar" desativado com "Sem ligação…" (nunca por campos).
  bool get canSave => _connectivity.online && !isSaving;

  /// O seguro guardado ([InsuranceFormPhase.saved]).
  ClientInsurance? get saved => _saved;

  /// A data escrita, se for uma data que existe (nula se incompleta).
  DateTime? get date => _parseDate(_day, _month, _year);

  /// Data já passada (até 1 ano): não é erro, só o aviso "Esta data já
  /// passou. Pode guardar…" (1.2).
  bool get datePassed {
    final d = date;
    final today = options?.today;
    return d != null && today != null && d.isBefore(today);
  }

  void _init() {
    _connectivity.addListener(_emit);
    final o = _list.options;
    if (o != null) {
      _applyOptions(o);
    } else {
      _list.ensureOptions().then((o) {
        if (o != null && !_disposed) {
          _applyOptions(o);
          _emit();
        }
      });
    }
  }

  /// Valores do atalho que já não existem nas listas não ficam escolhidos.
  void _applyOptions(InsuranceOptions o) {
    if (isEdit) return;
    if (_typeCode != null && o.type(_typeCode) == null) {
      _typeCode = null;
      _prefilled.remove(InsuranceFormField.type);
    }
    if (_insurer != null && o.insurer(_insurer) == null) {
      _insurer = null;
      _prefilled.remove(InsuranceFormField.insurer);
    }
  }

  // ---- Edição dos campos ----------------------------------------------------

  void setType(String? code) => _set(() {
    _typeCode = _clean(code);
    _prefilled.remove(InsuranceFormField.type);
  }, InsuranceFormField.type);

  void setInsurer(String? code) => _set(() {
    _insurer = _clean(code);
    _prefilled.remove(InsuranceFormField.insurer);
  }, InsuranceFormField.insurer);

  void setInsurerOther(String v) =>
      _set(() => _insurerOther = v, InsuranceFormField.insurerOther);

  void setDay(String v) => _set(() => _day = v, InsuranceFormField.date);
  void setMonth(String v) => _set(() => _month = v, InsuranceFormField.date);
  void setYear(String v) => _set(() => _year = v, InsuranceFormField.date);

  void setPremium(String v) =>
      _set(() => _premium = v, InsuranceFormField.premium);

  void setNote(String v) => _set(() => _note = v, InsuranceFormField.note);

  void _set(VoidCallback change, InsuranceFormField field) {
    if (isSaving || _phase == InsuranceFormPhase.saved) return;
    change();
    // Depois do primeiro "Guardar", os erros acompanham o que se escreve.
    if (_submitted) _errors = validate();
    _emit();
  }

  // ---- Validação -------------------------------------------------------------

  /// Os erros dos campos agora (vazio = pode gravar).
  Map<InsuranceFormField, InsuranceFieldError> validate() {
    final e = <InsuranceFormField, InsuranceFieldError>{};
    final o = options;
    if (_typeCode == null) {
      e[InsuranceFormField.type] = InsuranceFieldError.typeMissing;
    }
    if (_insurer == null) {
      e[InsuranceFormField.insurer] = InsuranceFieldError.insurerMissing;
    } else if (isOtherInsurer) {
      final name = collapseSpaces(_insurerOther);
      final max = o?.insurerOtherMax ?? InsuranceOptions.defaultInsurerOtherMax;
      if (name.isEmpty) {
        e[InsuranceFormField.insurerOther] =
            InsuranceFieldError.insurerOtherMissing;
      } else if (name.runes.length > max) {
        e[InsuranceFormField.insurerOther] =
            InsuranceFieldError.insurerOtherTooLong;
      } else if (_hasAngle(name)) {
        e[InsuranceFormField.insurerOther] =
            InsuranceFieldError.insurerOtherInvalid;
      }
    }
    final dateError = _dateError(o);
    if (dateError != null) e[InsuranceFormField.date] = dateError;
    final premium = parsePremiumInput(_premium);
    final premiumMax =
        o?.premiumMaxCents ?? InsuranceOptions.defaultPremiumMaxCents;
    if (premium == PremiumInput.invalid) {
      e[InsuranceFormField.premium] = InsuranceFieldError.premiumInvalid;
    } else if (premium.cents != null && premium.cents! > premiumMax) {
      e[InsuranceFormField.premium] = InsuranceFieldError.premiumTooHigh;
    }
    final note = _note.trim();
    final noteMax = o?.noteMax ?? InsuranceOptions.defaultNoteMax;
    if (note.runes.length > noteMax) {
      e[InsuranceFormField.note] = InsuranceFieldError.noteTooLong;
    } else if (_hasAngle(note)) {
      e[InsuranceFormField.note] = InsuranceFieldError.noteInvalid;
    }
    return e;
  }

  InsuranceFieldError? _dateError(InsuranceOptions? o) {
    if (_day.trim().isEmpty || _month.trim().isEmpty || _year.trim().isEmpty) {
      return InsuranceFieldError.dateIncomplete;
    }
    final d = date;
    if (d == null) return InsuranceFieldError.dateImpossible;
    // Na edição, uma data que não muda não é revalidada (contrato).
    if (isEdit && _sameDay(d, editing!.renewalDate)) return null;
    if (o != null && (d.isBefore(o.renewalMin) || d.isAfter(o.renewalMax))) {
      return InsuranceFieldError.dateOutOfRange;
    }
    return null;
  }

  /// O que vai para o servidor (só com [validate] vazio).
  InsuranceInput? get input {
    final type = _typeCode;
    final insurer = _insurer;
    final d = date;
    final premium = parsePremiumInput(_premium);
    if (type == null ||
        insurer == null ||
        d == null ||
        premium == PremiumInput.invalid) {
      return null;
    }
    final note = _note.trim();
    return InsuranceInput(
      typeCode: type,
      insurer: insurer,
      insurerOther: insurer == otherInsurerCode
          ? collapseSpaces(_insurerOther)
          : null,
      renewalDate: d,
      annualPremiumCents: premium.cents,
      note: note.isEmpty ? null : note,
    );
  }

  // ---- Guardar -----------------------------------------------------------------

  /// "Guardar" (1.4). Devolve o seguro guardado, ou nulo (erros de campo,
  /// falha, sem ligação, ou já a guardar).
  Future<ClientInsurance?> save() async {
    if (isSaving || _phase != InsuranceFormPhase.editing) return _saved;
    _submitted = true;
    _errors = validate();
    final value = input;
    if (_errors.isNotEmpty || value == null) {
      _emit();
      return null;
    }
    if (!_connectivity.online) {
      _emit();
      return null;
    }
    _phase = InsuranceFormPhase.saving;
    _saveError = null;
    _emit();
    try {
      final result = await _send(value);
      _connectivity.reportReachable();
      if (_disposed) return result.insurance;
      _saved = result.insurance;
      _phase = InsuranceFormPhase.saved;
      _list.applySaved(result.insurance);
      _emit();
      return result.insurance;
    } on InsuranceFailure catch (f) {
      if (_disposed) return null;
      _phase = InsuranceFormPhase.editing;
      switch (f.kind) {
        case InsuranceFailureKind.notFound when isEdit:
          _phase = InsuranceFormPhase.gone;
          _list.applyGone(editing!.id);
        case InsuranceFailureKind.limit:
          _saveError = InsuranceSaveError.limit;
        case InsuranceFailureKind.invalidInput:
          final field = _fieldFor(f.field);
          if (field == null) {
            _saveError = InsuranceSaveError.failed;
          } else {
            _errors = {
              field: field == InsuranceFormField.date
                  ? InsuranceFieldError.dateOutOfRange
                  : InsuranceFieldError.serverRejected,
            };
          }
        case InsuranceFailureKind.network:
          _connectivity.reportNetworkFailure();
          _saveError = InsuranceSaveError.failed;
        default:
          _saveError = InsuranceSaveError.failed;
      }
      _emit();
      return null;
    }
  }

  Future<InsuranceSaveResult> _send(InsuranceInput value) async {
    final ed = editing;
    if (ed != null) return _list.repository.update(ed.id, value);
    try {
      return await _list.repository.create(idempotencyKey: _key!, input: value);
    } on InsuranceFailure catch (f) {
      if (f.kind != InsuranceFailureKind.keyReused) rethrow;
      // O conteúdo mudou depois de uma falha: chave nova, uma vez.
      _key = _newKey();
      return _list.repository.create(idempotencyKey: _key!, input: value);
    }
  }

  static InsuranceFormField? _fieldFor(InsuranceField? f) => switch (f) {
    InsuranceField.type => InsuranceFormField.type,
    InsuranceField.insurer => InsuranceFormField.insurer,
    InsuranceField.insurerOther => InsuranceFormField.insurerOther,
    InsuranceField.renewalDate => InsuranceFormField.date,
    InsuranceField.annualPremium => InsuranceFormField.premium,
    InsuranceField.note => InsuranceFormField.note,
    InsuranceField.idempotencyKey || null => null,
  };

  void _emit() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _connectivity.removeListener(_emit);
    super.dispose();
  }
}

// ---------------------------------------------------------------------------
// Auxiliares (públicos para teste)
// ---------------------------------------------------------------------------

/// Resultado de ler o prémio escrito: vazio (opcional), inválido, ou em
/// cêntimos.
class PremiumInput {
  const PremiumInput._(this.cents, {this.valid = true});

  static const empty = PremiumInput._(null);
  static const invalid = PremiumInput._(null, valid: false);

  final int? cents;
  final bool valid;
}

/// "412,30", "412.30", "1 234,50", "1.234,50", "412 €" -> cêntimos. Zero ou
/// negativo, mais de 2 casas ou texto: inválido.
PremiumInput parsePremiumInput(String raw) {
  var s = raw.replaceAll('€', '').replaceAll(RegExp('[\\s\u00A0]'), '');
  if (s.isEmpty) return PremiumInput.empty;
  final comma = s.contains(',');
  final dot = s.contains('.');
  if (comma && dot) {
    // "1.234,50": ponto = milhares.
    if (s.lastIndexOf('.') > s.lastIndexOf(',')) return PremiumInput.invalid;
    s = s.replaceAll('.', '').replaceAll(',', '.');
  } else if (comma) {
    s = s.replaceAll(',', '.');
  } else if (dot && RegExp(r'^\d{1,3}(\.\d{3})+$').hasMatch(s)) {
    // "1.234": ponto = milhares.
    s = s.replaceAll('.', '');
  }
  final m = RegExp(r'^(\d+)(?:\.(\d{1,2}))?$').firstMatch(s);
  if (m == null) return PremiumInput.invalid;
  final euros = int.parse(m.group(1)!);
  final decimals = (m.group(2) ?? '').padRight(2, '0');
  final cents = euros * 100 + int.parse(decimals);
  return cents <= 0 ? PremiumInput.invalid : PremiumInput._(cents);
}

/// Cêntimos -> o que aparece no campo ao editar ("412,30").
String formatPremiumInput(int cents) {
  final euros = cents ~/ 100;
  final rest = (cents % 100).toString().padLeft(2, '0');
  return '$euros,$rest';
}

/// Aparado e com espaços seguidos juntos (como o servidor faz ao nome da
/// seguradora "Outra").
String collapseSpaces(String v) => v.trim().replaceAll(RegExp(r'\s+'), ' ');

DateTime? _parseDate(String day, String month, String year) {
  final d = int.tryParse(day.trim());
  final m = int.tryParse(month.trim());
  final y = int.tryParse(year.trim());
  if (d == null || m == null || y == null) return null;
  if (y < 1 || m < 1 || m > 12 || d < 1) return null;
  final date = DateTime(y, m, d);
  return date.month == m && date.day == d ? date : null;
}

bool _sameDay(DateTime a, DateTime b) =>
    a.year == b.year && a.month == b.month && a.day == b.day;

bool _hasAngle(String v) => v.contains('<') || v.contains('>');

String? _clean(String? v) => v == null || v.trim().isEmpty ? null : v.trim();
