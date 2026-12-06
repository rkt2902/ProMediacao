import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../../app/connectivity.dart';
import '../domain/offer_models.dart';
import '../domain/offer_rules.dart';
import '../domain/offers_repository.dart';
import '../domain/public_request_models.dart';
import '../domain/public_requests_repository.dart';
import 'client_request_result.dart' show newIdempotencyKey;
import 'offers_handoff.dart';

/// "Dar oferta" ou "Alterar a oferta" (a mesma página).
enum OfferFormMode {
  /// "Dar oferta" + "Enviar oferta".
  create,

  /// "Alterar a oferta" + `InlineNotice` "Só pode alterar esta oferta uma
  /// vez." + "Guardar alterações".
  edit,
}

/// Carga da página "Dar oferta".
enum OfferFormLoad {
  /// Skeleton nos campos de escolha; o resto preenchível.
  loading,

  ready,

  /// A oferta já foi alterada ou o pedido fechou para este escritório:
  /// "Esta oferta já foi alterada. Nada foi alterado." + "Voltar ao pedido"
  /// (ver [OfferFormController.existing]).
  notEditable,

  /// "Este pedido já não está disponível" (006a, todos os casos).
  unavailable,

  /// "Atingiu o limite de consultas. Tente daqui a pouco."
  readLimited,

  /// "Tentar de novo".
  error,
}

/// Campos do formulário, pela ordem da página (para descer ao primeiro
/// erro).
enum OfferField {
  insurer,
  insurerOther,
  premiumMin,
  premiumMax,
  coverages,
  deductible,
  validDays,
  note,
}

/// Erro de um campo (no sítio).
enum OfferFieldError {
  /// "Escolha a seguradora."
  insurerMissing,

  /// "Escreva o nome da seguradora."
  insurerOtherMissing,

  /// Nome longo demais ou com `<`/`>`.
  insurerOtherInvalid,

  /// "O nome da seguradora não pode ter contactos."
  insurerOtherHasContact,

  /// "Escreva o prémio mínimo."
  minMissing,

  /// Não é um valor em euros com até 2 casas, maior do que 0 (e até ao teto).
  minInvalid,

  /// "Escreva o prémio máximo."
  maxMissing,

  maxInvalid,

  /// "O máximo tem de ser maior do que o mínimo." (igual é permitido, como
  /// no servidor).
  maxBelowMin,

  /// "O máximo não pode passar de {maxAllowed} €." (1,35 x mínimo).
  maxAboveRatio,

  /// "Escolha pelo menos uma cobertura."
  coveragesEmpty,

  /// "Escolha a franquia."
  deductibleMissing,

  /// Fora de 7 a 30 dias.
  validDaysInvalid,

  /// Mais de 200 caracteres ("68 de 200" passa do limite).
  noteTooLong,

  /// `<` ou `>` na nota.
  noteInvalid,

  /// "A nota não pode ter contactos. O cliente vê os seus contactos depois
  /// de escolher a sua oferta." O texto fica na caixa.
  noteHasContact,

  /// O servidor recusou o valor da lista (a lista mudou): escolher de novo.
  rejected,
}

/// Erros que aparecem ao vivo, antes de carregar em "Enviar oferta" (os de
/// campo vazio só aparecem depois de tentar).
const _liveErrors = {
  OfferFieldError.insurerOtherInvalid,
  OfferFieldError.insurerOtherHasContact,
  OfferFieldError.minInvalid,
  OfferFieldError.maxInvalid,
  OfferFieldError.maxBelowMin,
  OfferFieldError.maxAboveRatio,
  OfferFieldError.validDaysInvalid,
  OfferFieldError.noteTooLong,
  OfferFieldError.noteInvalid,
  OfferFieldError.noteHasContact,
  OfferFieldError.rejected,
};

/// Porque é que "Enviar oferta" não faz nada agora (razão por baixo do
/// botão). Nula = pode enviar (os erros de campo aparecem ao carregar).
enum OfferSendBlock {
  /// As listas ainda não chegaram.
  loading,

  /// "Sem ligação. Pode enviar quando a ligação voltar."
  offline,

  /// "A enviar a oferta…" com "Cancelar" desativado.
  sending,

  /// Já enviada (a página está a sair).
  sent,

  /// Recusada pelo servidor: só "Ver pedidos públicos" / "Voltar ao
  /// pedido" (ver [OfferFormController.error]).
  closed,
}

/// Erro do último envio (na barra). Em todos, nada foi enviado e o
/// formulário fica como estava.
enum OfferSendError {
  /// "Não foi possível enviar a oferta. Pode tentar de novo: não fica
  /// repetida." + "Tentar de novo" (a mesma chave).
  network,

  /// `InlineNotice` "Este pedido já não aceita ofertas." / "Pode ter
  /// chegado a 3 ofertas ou fechado entretanto. Nada foi enviado." + só "Ver
  /// pedidos públicos". Inclui o limite de 3 e "já deu uma".
  closed,

  /// "Esta oferta já foi alterada. Nada foi alterado." + "Voltar ao
  /// pedido".
  alreadyEdited,

  /// Há erros nos campos (do servidor): estão no sítio.
  invalid,

  /// Sessão sem escritório.
  notAuthorized,

  /// Qualquer outra (genérico, "Tentar de novo").
  unknown,
}

/// Estado da página "Dar oferta" / "Alterar a oferta" (006b, ecrã 14):
/// validação ao vivo (teto de 1,35x, nota sem contactos), a folha "Assim o
/// cliente vê a sua oferta" a cada campo, e o envio idempotente (um de cada
/// vez, sempre com a chave gerada ao abrir a página).
///
/// Ordem depois de "Enviar oferta": resposta do servidor -> a oferta vai
/// para o [OffersHandoff] -> [submit] devolve-a -> a página volta ao resumo.
class OfferFormController extends ChangeNotifier {
  OfferFormController(
    this._offers,
    this._requests,
    this._connectivity,
    this._handoff, {
    required this.publicRequestId,
    this.officeName = '',
    DateTime Function()? now,
    String Function()? newKey,
  }) : _now = now ?? DateTime.now,
       _newKey = newKey ?? newIdempotencyKey {
    _key = _newKey();
    _wasOnline = _connectivity.online;
    _connectivity.addListener(_onConnectivity);
  }

  final OfficeOffersRepository _offers;
  final OfficePublicRequestsRepository _requests;
  final AppConnectivity _connectivity;
  final OffersHandoff _handoff;
  final DateTime Function() _now;
  final String Function() _newKey;
  final String publicRequestId;

  /// Nome do escritório da sessão (cabeça da folha ao vivo).
  final String officeName;

  late String _key;
  bool _disposed = false;
  late bool _wasOnline;

  /// Validade proposta ao abrir (dentro de 7 a 30).
  static const defaultValidDays = 15;

  // ---- Carga ----------------------------------------------------------------

  OfferFormLoad _load = OfferFormLoad.loading;
  OfferFormMode _mode = OfferFormMode.create;
  MediatorPublicRequest? _request;
  OfferCatalogType? _catalog;
  OfficeOffer? _existing;
  OfficePublicSettings? _settings;
  DateTime? _retryAt;

  OfferFormLoad get load => _load;
  OfferFormMode get mode => _mode;

  /// A cabeça ("Automóvel em Braga · Ref. 7KQ-4M2") e "Ver o resumo". Pode
  /// ser nulo a alterar uma oferta de um pedido que já não aparece.
  MediatorPublicRequest? get request => _request;

  /// Listas e limites do tipo.
  OfferCatalogType? get catalog => _catalog;

  /// A oferta já dada (alterar, ou já não pode alterar).
  OfficeOffer? get existing => _existing;
  DateTime? get retryAt => _retryAt;
  bool get online => _connectivity.online;

  String? get typeCode =>
      _request?.typeCode ?? _existing?.typeCode ?? _catalog?.typeCode;

  // ---- Campos ---------------------------------------------------------------

  String? _insurer;
  String _insurerOther = '';
  String _min = '';
  String _max = '';
  final Set<String> _coverages = {};
  String? _deductible;
  int _validDays = defaultValidDays;
  String _note = '';
  bool _submitted = false;
  final Map<OfferField, OfferFieldError> _serverErrors = {};

  String? get insurer => _insurer;
  String get insurerOther => _insurerOther;
  bool get needsInsurerOther => _insurer == OfferCatalogType.otherInsurer;
  String get premiumMinText => _min;
  String get premiumMaxText => _max;
  Set<String> get coverages => Set.unmodifiable(_coverages);
  String? get deductible => _deductible;
  int get validDays => _validDays;
  String get note => _note;

  /// "4 de 5".
  int get coverageCount => _coverages.length;
  int get coverageTotal => _catalog?.coverages.length ?? 0;

  /// "68 de 200".
  int get noteLength => _note.trim().length;
  int get noteMax => _catalog?.noteMax ?? 200;

  /// As validades escolhíveis (7 a 30).
  List<int> get validDayOptions {
    final c = _catalog;
    final min = c?.validDaysMin ?? 7;
    final max = c?.validDaysMax ?? 30;
    return [for (var d = min; d <= max; d++) d];
  }

  /// "15 dias · até {data}" (hoje + dias).
  DateTime validUntilFor(int days) {
    final n = _now();
    return DateTime(n.year, n.month, n.day + days);
  }

  EuroAmount? get premiumMin => EuroAmount.parse(_min);
  EuroAmount? get premiumMax => EuroAmount.parse(_max);

  /// "O máximo pode ir até {valor} €" para o mínimo escrito (nulo sem
  /// mínimo válido).
  EuroAmount? get maxAllowed {
    final min = premiumMin;
    if (min == null || min.cents <= 0) return null;
    return offerMaxAllowed(
      min,
      ratioHundredths: _catalog?.ratioMaxHundredths ?? 135,
    );
  }

  void setInsurer(String? code) {
    if (code == _insurer || !_editable) return;
    _insurer = code;
    _serverErrors
      ..remove(OfferField.insurer)
      ..remove(OfferField.insurerOther);
    _emit();
  }

  void setInsurerOther(String v) => _set(OfferField.insurerOther, () {
    _insurerOther = v;
  });

  void setPremiumMin(String v) => _set(OfferField.premiumMin, () {
    _min = v;
    // A ordem e o teto dependem dos dois.
    _serverErrors.remove(OfferField.premiumMax);
  });

  void setPremiumMax(String v) => _set(OfferField.premiumMax, () {
    _max = v;
  });

  void toggleCoverage(String code) => _set(OfferField.coverages, () {
    if (!_coverages.remove(code)) _coverages.add(code);
  });

  void setDeductible(String? code) => _set(OfferField.deductible, () {
    _deductible = code;
  });

  void setValidDays(int days) => _set(OfferField.validDays, () {
    _validDays = days;
  });

  void setNote(String v) => _set(OfferField.note, () {
    _note = v;
  });

  void _set(OfferField field, void Function() change) {
    if (!_editable) return;
    change();
    _serverErrors.remove(field);
    if (_error == OfferSendError.invalid && _serverErrors.isEmpty) {
      _error = null;
    }
    _emit();
  }

  bool get _editable => !_sending && _result == null;

  // ---- Validação ------------------------------------------------------------

  /// Todos os erros atuais (locais e do servidor), por campo.
  Map<OfferField, OfferFieldError> get errors {
    final e = <OfferField, OfferFieldError>{};
    final c = _catalog;
    if (_insurer == null) {
      e[OfferField.insurer] = OfferFieldError.insurerMissing;
    } else if (needsInsurerOther) {
      final other = _insurerOther.trim();
      if (other.isEmpty) {
        e[OfferField.insurerOther] = OfferFieldError.insurerOtherMissing;
      } else if (other.length > (c?.insurerOtherMax ?? 60) ||
          offerTextHasMarkup(other)) {
        e[OfferField.insurerOther] = OfferFieldError.insurerOtherInvalid;
      } else if (offerTextHasContact(other)) {
        e[OfferField.insurerOther] = OfferFieldError.insurerOtherHasContact;
      }
    }

    final cap = c?.premiumCap;
    bool valid(EuroAmount? v) =>
        v != null && v.cents > 0 && (cap == null || v <= cap);
    final min = premiumMin;
    final max = premiumMax;
    if (_min.trim().isEmpty) {
      e[OfferField.premiumMin] = OfferFieldError.minMissing;
    } else if (!valid(min)) {
      e[OfferField.premiumMin] = OfferFieldError.minInvalid;
    }
    if (_max.trim().isEmpty) {
      e[OfferField.premiumMax] = OfferFieldError.maxMissing;
    } else if (!valid(max)) {
      e[OfferField.premiumMax] = OfferFieldError.maxInvalid;
    } else if (valid(min)) {
      if (max! < min!) {
        e[OfferField.premiumMax] = OfferFieldError.maxBelowMin;
      } else if (max > maxAllowed!) {
        e[OfferField.premiumMax] = OfferFieldError.maxAboveRatio;
      }
    }

    if (_coverages.isEmpty) {
      e[OfferField.coverages] = OfferFieldError.coveragesEmpty;
    }
    if (_deductible == null) {
      e[OfferField.deductible] = OfferFieldError.deductibleMissing;
    }
    if (c != null &&
        (_validDays < c.validDaysMin || _validDays > c.validDaysMax)) {
      e[OfferField.validDays] = OfferFieldError.validDaysInvalid;
    }
    final note = _note.trim();
    if (note.length > noteMax) {
      e[OfferField.note] = OfferFieldError.noteTooLong;
    } else if (offerTextHasMarkup(note)) {
      e[OfferField.note] = OfferFieldError.noteInvalid;
    } else if (offerTextHasContact(note)) {
      e[OfferField.note] = OfferFieldError.noteHasContact;
    }
    // O servidor manda sobre o que a app não viu.
    for (final MapEntry(:key, :value) in _serverErrors.entries) {
      e.putIfAbsent(key, () => value);
    }
    return e;
  }

  /// Os erros a mostrar agora: os de campo vazio só depois de carregar em
  /// "Enviar oferta"; os outros ao vivo.
  Map<OfferField, OfferFieldError> get visibleErrors {
    final all = errors;
    if (_submitted) return all;
    return {
      for (final MapEntry(:key, :value) in all.entries)
        if (_liveErrors.contains(value)) key: value,
    };
  }

  /// O primeiro campo com erro, pela ordem da página (para descer até ele).
  OfferField? get firstErrorField {
    final v = visibleErrors;
    for (final f in OfferField.values) {
      if (v.containsKey(f)) return f;
    }
    return null;
  }

  /// O que vai ser enviado (nulo com erros).
  OfferInput? get input {
    if (errors.isNotEmpty) return null;
    final note = _note.trim();
    return OfferInput(
      insurer: _insurer!,
      insurerOther: needsInsurerOther ? _insurerOther.trim() : null,
      premiumMin: premiumMin!,
      premiumMax: premiumMax!,
      coverages: [
        for (final o in _catalog?.coverages ?? const <PublicRequestOption>[])
          if (_coverages.contains(o.value)) o.value,
      ],
      deductible: _deductible!,
      validDays: _validDays,
      note: note.isEmpty ? null : note,
    );
  }

  // ---- "Assim o cliente vê a sua oferta" -------------------------------------

  /// A folha ao vivo, com "—" (nulo) no que ainda não está preenchido.
  OfferContent get preview {
    final c = _catalog;
    final min = premiumMin;
    final max = premiumMax;
    final okMin = min != null && min.cents > 0 ? min : null;
    final okMax = max != null && max.cents > 0 ? max : null;
    final note = _note.trim();
    return OfferContent(
      officeName: _existing?.content.officeName ?? officeName,
      officeDistrictLabel:
          _existing?.content.officeDistrictLabel ??
          _settings?.officeDistrictLabel,
      asfNumber: _existing?.content.asfNumber ?? _settings?.asfNumber,
      insurer: _insurer,
      insurerLabel: needsInsurerOther
          ? (_insurerOther.trim().isEmpty ? null : _insurerOther.trim())
          : c?.insurerLabel(_insurer),
      premiumMin: okMin,
      premiumMax: okMax,
      monthlyMin: okMin == null ? null : offerMonthly(okMin),
      monthlyMax: okMax == null ? null : offerMonthly(okMax),
      coverages: [
        for (final o in c?.coverages ?? const <PublicRequestOption>[])
          OfferCoverage(
            value: o.value,
            label: o.label,
            included: _coverages.contains(o.value),
          ),
      ],
      deductible: _deductible,
      deductibleLabel: c?.deductibleLabel(_deductible),
      validUntil: validUntilFor(_validDays),
      note: note.isEmpty ? null : note,
      createdAt: _existing?.content.createdAt,
      editedAt: _existing?.content.editedAt,
    );
  }

  /// Nada preenchido: "Preencha o formulário para ver a oferta como o
  /// cliente a vê."
  bool get previewEmpty =>
      _insurer == null &&
      _min.trim().isEmpty &&
      _max.trim().isEmpty &&
      _coverages.isEmpty &&
      _deductible == null &&
      _note.trim().isEmpty;

  /// Alterar: algo mudou desde a oferta enviada.
  bool get hasChanges {
    final o = _existing;
    final i = input;
    if (o == null || i == null) return true;
    return i.fingerprint != _inputOf(o).fingerprint;
  }

  // ---- Enviar ---------------------------------------------------------------

  bool _sending = false;
  OfferSendError? _error;
  OfficeOfferSaved? _result;

  bool get sending => _sending;
  OfferSendError? get error => _error;

  /// "Oferta enviada", confirmada pelo servidor.
  OfficeOfferSaved? get result => _result;

  /// Já carregou em "Enviar oferta" pelo menos uma vez.
  bool get submitted => _submitted;

  OfferSendBlock? get block {
    if (_result != null) return OfferSendBlock.sent;
    if (_sending) return OfferSendBlock.sending;
    if (_load != OfferFormLoad.ready) return OfferSendBlock.loading;
    if (_error == OfferSendError.closed ||
        _error == OfferSendError.alreadyEdited) {
      return OfferSendBlock.closed;
    }
    if (!_connectivity.online) return OfferSendBlock.offline;
    return null;
  }

  bool get canSend => block == null;

  /// "Cancelar" (nunca enquanto envia).
  bool get canCancel => !_sending;

  // ---- Ações ----------------------------------------------------------------

  /// Lê as listas, a oferta já dada (se houver), a adesão (distrito e ASF
  /// do escritório) e o pedido (do resumo já lido, se houver).
  Future<void> start() async {
    _load = OfferFormLoad.loading;
    _emit();
    try {
      final cached = _handoff.summaryFor(publicRequestId);
      final results = await Future.wait<Object?>([
        _offers.offerCatalog(),
        _offers.myOffer(publicRequestId),
        _requests.settings().catchError((Object _) => null),
      ]);
      final catalogs = results[0]! as List<OfferCatalogType>;
      _existing = results[1] as OfficeOffer?;
      _settings = results[2] as OfficePublicSettings?;
      _connectivity.reportReachable();

      MediatorPublicRequest? request = cached;
      if (request == null) {
        final out = await _requests.summary(publicRequestId);
        switch (out) {
          case MediatorPublicSummaryFound(request: final r):
            request = r;
            _handoff.rememberSummary(r);
          case MediatorPublicSummaryReadLimited(:final retryAt):
            if (_existing == null) {
              _retryAt = retryAt;
              _load = OfferFormLoad.readLimited;
              _emit();
              return;
            }
          case MediatorPublicSummaryUnavailable():
            if (_existing == null) {
              _load = OfferFormLoad.unavailable;
              _emit();
              return;
            }
        }
      }
      _request = request;
      final code = request?.typeCode ?? _existing?.typeCode;
      _catalog = catalogs.where((c) => c.typeCode == code).firstOrNull;
      if (_catalog == null) {
        _load = OfferFormLoad.error;
        _emit();
        return;
      }
      final existing = _existing;
      if (existing == null) {
        _mode = OfferFormMode.create;
        _validDays = _validDays.clamp(
          _catalog!.validDaysMin,
          _catalog!.validDaysMax,
        );
      } else {
        _mode = OfferFormMode.edit;
        _fill(existing);
        if (!existing.canEdit) {
          _load = OfferFormLoad.notEditable;
          _emit();
          return;
        }
      }
      _load = OfferFormLoad.ready;
    } on OfferFailure catch (f) {
      _reportOffer(f);
      _load = OfferFormLoad.error;
    } on PublicRequestFailure catch (f) {
      if (f.kind == PublicRequestFailureKind.network) {
        _connectivity.reportNetworkFailure();
      }
      _load = OfferFormLoad.error;
    }
    _emit();
  }

  /// "Tentar de novo" (a carga falhou).
  Future<void> retry() => start();

  void _fill(OfficeOffer o) {
    _insurer = o.content.insurer;
    _insurerOther = o.insurerOther ?? '';
    _min = o.content.premiumMin?.format() ?? '';
    _max = o.content.premiumMax?.format() ?? '';
    _coverages
      ..clear()
      ..addAll([
        for (final c in o.content.coverages)
          if (c.included) c.value,
      ]);
    _deductible = o.content.deductible;
    _validDays = o.validDays;
    _note = o.content.note ?? '';
  }

  static OfferInput _inputOf(OfficeOffer o) => OfferInput(
    insurer: o.content.insurer ?? '',
    insurerOther: o.insurerOther,
    premiumMin: o.content.premiumMin ?? const EuroAmount(0),
    premiumMax: o.content.premiumMax ?? const EuroAmount(0),
    coverages: [
      for (final c in o.content.coverages)
        if (c.included) c.value,
    ],
    deductible: o.content.deductible ?? '',
    validDays: o.validDays,
    note: o.content.note,
  );

  /// "Enviar oferta" / "Guardar alterações" (e "Tentar de novo"). Devolve a
  /// oferta (já no handoff) ou nulo se nada foi enviado: com erros nos
  /// campos ([firstErrorField]) ou com a razão em [error]. Um toque
  /// enquanto envia não faz nada.
  Future<OfficeOfferSaved?> submit() async {
    if (_sending || _result != null) return null;
    _submitted = true;
    if (!canSend) {
      _emit();
      return null;
    }
    final data = input;
    if (data == null) {
      _emit();
      return null;
    }
    _sending = true;
    _error = null;
    _emit();
    try {
      final saved = _mode == OfferFormMode.edit
          ? await _offers.updateOffer(
              idempotencyKey: _key,
              offerId: _existing!.offerId,
              input: data,
            )
          : await _offers.createOffer(
              idempotencyKey: _key,
              publicRequestId: publicRequestId,
              input: data,
            );
      _connectivity.reportReachable();
      return _done(saved);
    } on OfferFailure catch (f) {
      _reportOffer(f);
      final recovered = await _onFailure(f);
      if (recovered != null) return _done(recovered);
      _sending = false;
      _emit();
      return null;
    }
  }

  OfficeOfferSaved _done(OfficeOfferSaved saved) {
    _handoff.putOfferSent(saved.offer);
    _result = saved;
    _existing = saved.offer;
    _sending = false;
    _emit();
    return saved;
  }

  /// Classifica a recusa. Devolve uma oferta quando, afinal, o envio
  /// anterior chegou ao servidor (a mesma chave com o formulário mudado
  /// depois de uma falha de rede).
  Future<OfficeOfferSaved?> _onFailure(OfferFailure f) async {
    switch (f.kind) {
      case OfferFailureKind.network:
        _error = OfferSendError.network;
      case OfferFailureKind.offersClosed || OfferFailureKind.offerNotFound:
        _error = OfferSendError.closed;
      case OfferFailureKind.offerAlreadyEdited:
        _error = OfferSendError.alreadyEdited;
      case OfferFailureKind.notAuthorized:
        _error = OfferSendError.notAuthorized;
      case OfferFailureKind.idempotencyKeyReused:
        final landed = await _landedEarlier();
        if (landed != null) return landed;
        _key = _newKey();
        _error = OfferSendError.unknown;
      case OfferFailureKind.invalidPremium:
        _serverErrors[f.detail == 'min'
            ? OfferField.premiumMin
            : OfferField.premiumMax] = switch (f.detail) {
          'min' => OfferFieldError.minInvalid,
          'order' => OfferFieldError.maxBelowMin,
          'ratio' => OfferFieldError.maxAboveRatio,
          _ => OfferFieldError.maxInvalid,
        };
        _error = OfferSendError.invalid;
      case OfferFailureKind.noteTooLong:
        _serverErrors[OfferField.note] = OfferFieldError.noteTooLong;
        _error = OfferSendError.invalid;
      case OfferFailureKind.noteHasContact:
        if (f.detail == 'insurer_other') {
          _serverErrors[OfferField.insurerOther] =
              OfferFieldError.insurerOtherHasContact;
        } else {
          _serverErrors[OfferField.note] = OfferFieldError.noteHasContact;
        }
        _error = OfferSendError.invalid;
      case OfferFailureKind.invalidInput:
        final field = switch (f.detail) {
          'insurer' => OfferField.insurer,
          'insurer_other' => OfferField.insurerOther,
          'coverages' => OfferField.coverages,
          'deductible' => OfferField.deductible,
          'valid_days' => OfferField.validDays,
          'note' => OfferField.note,
          _ => null,
        };
        if (field == null) {
          _error = OfferSendError.unknown;
        } else {
          _serverErrors[field] = switch (field) {
            OfferField.insurerOther => OfferFieldError.insurerOtherInvalid,
            OfferField.validDays => OfferFieldError.validDaysInvalid,
            OfferField.note => OfferFieldError.noteInvalid,
            _ => OfferFieldError.rejected,
          };
          _error = OfferSendError.invalid;
        }
      default:
        _error = OfferSendError.unknown;
    }
    return null;
  }

  /// Depois de `idempotency_key_reused`: a oferta (ou a alteração) já
  /// existe no servidor com o conteúdo do envio anterior.
  Future<OfficeOfferSaved?> _landedEarlier() async {
    try {
      final mine = await _offers.myOffer(publicRequestId);
      if (mine == null) return null;
      final landed = _mode == OfferFormMode.create || mine.edited;
      return landed ? OfficeOfferSaved(mine, replayed: true) : null;
    } on OfferFailure catch (f) {
      _reportOffer(f);
      return null;
    }
  }

  // ---- Auxiliares -----------------------------------------------------------

  void _reportOffer(OfferFailure f) {
    if (f.kind == OfferFailureKind.network) {
      _connectivity.reportNetworkFailure();
    }
  }

  void _onConnectivity() {
    final online = _connectivity.online;
    final back = online && !_wasOnline;
    _wasOnline = online;
    if (back && _load == OfferFormLoad.error) {
      unawaited(retry());
    } else {
      _emit();
    }
  }

  void _emit() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _connectivity.removeListener(_onConnectivity);
    super.dispose();
  }
}
