import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../../app/connectivity.dart';
import '../domain/public_request_models.dart';
import '../domain/public_requests_repository.dart';
import 'public_requests_handoff.dart';
import 'requests_load.dart';

export 'requests_load.dart';

/// Campos da folha "Receber pedidos públicos".
enum AdhesionField {
  /// "Escolha o distrito do escritório."
  officeDistrict,

  /// "Escreva o n.º de registo como aparece no registo da ASF."
  asfNumber,

  /// "Escolha pelo menos um tipo de seguro."
  types,

  /// "Escolha pelo menos um distrito."
  districts,
}

/// Fase da folha.
enum AdhesionPhase {
  /// A preencher.
  editing,

  /// "A ligar…" / "A guardar…" com "Cancelar" desativado.
  saving,

  /// `ConfirmSheet` "Deixar de receber pedidos públicos?".
  confirmingDisable,

  /// A deixar de receber ("Manter ligado" desativado).
  disabling,

  /// O servidor confirmou (a folha fecha; Clientes realça a linha).
  done,
}

/// Erro do último "Ligar"/"Guardar"/"Deixar de receber". Em todos, nada foi
/// alterado.
enum AdhesionError {
  /// "Não foi possível ligar. Nada foi alterado. Tente de novo." + "Tentar
  /// de novo".
  failed,

  /// "A receção de pedidos públicos está suspensa. Fale com a equipa do ProDossier."
  suspended,

  /// Os termos mudaram: o texto novo já foi lido; carregar outra vez aceita
  /// o novo.
  termsOutdated,

  /// Quem está na sessão não é mediador com escritório.
  notAuthorized,
}

/// Porque é que "Ligar e aceitar os termos" / "Guardar alterações" está
/// desativado. Nula = pode carregar (a validação aparece no sítio).
enum AdhesionBlock {
  loading,

  /// Escritório suspenso: não pode religar (4.4, mensagem da 006c).
  suspended,

  /// "Sem ligação. Pode ligar quando a ligação voltar."
  offline,

  /// "A ligar…".
  saving,
}

/// Estado da folha "Receber pedidos públicos" do escritório (006a, ecrã 7):
/// ligar, alterar e deixar de receber. Vale para todo o escritório; tudo só
/// depois da resposta do servidor. Depois de [save] ou [confirmDisable]
/// devolverem `true`, a folha fecha e o [PublicRequestsHandoff] já tem
/// `putAdhesionSaved` (Clientes realça a linha "Pedidos públicos").
class PublicRequestsAdhesionController extends ChangeNotifier {
  PublicRequestsAdhesionController(
    this._repo,
    this._connectivity,
    this._handoff,
  ) {
    _wasOnline = _connectivity.online;
    _connectivity.addListener(_onConnectivity);
  }

  final OfficePublicRequestsRepository _repo;
  final AppConnectivity _connectivity;
  final PublicRequestsHandoff _handoff;

  bool _disposed = false;
  late bool _wasOnline;

  /// N.º de registo ASF: 9 dígitos (os espaços são ignorados, "407 285
  /// 113"). Nulo se não for válido.
  static String? normalizeAsf(String value) {
    final digits = value.replaceAll(RegExp(r'\s'), '');
    return RegExp(r'^[0-9]{9}$').hasMatch(digits) ? digits : null;
  }

  // ---- Carga ----------------------------------------------------------------

  RequestsLoad _load = RequestsLoad.loading;
  OfficePublicSettings? _settings;
  List<PublicDistrict> _districtList = const [];
  List<PublicRequestType> _typeList = const [];
  PublicRequestText? _terms;

  /// "Não foi possível carregar…" + "Tentar de novo".
  RequestsLoad get load => _load;

  /// Nula depois de carregar = quem está na sessão não é mediador com
  /// escritório.
  OfficePublicSettings? get settings => _settings;

  /// Os 20 distritos (2 colunas de `CheckRow`; também o "Distrito do
  /// escritório").
  List<PublicDistrict> get allDistricts => _districtList;

  /// Os tipos com pedido público.
  List<PublicRequestType> get allTypes => _typeList;

  /// Termos dos escritórios em vigor ("Ler os termos completos" + versão).
  PublicRequestText? get termsText => _terms;

  /// Já está ligado: "Guardar alterações" e "Deixar de receber pedidos
  /// públicos"; senão "Ligar e aceitar os termos".
  bool get isEnabled => _settings?.enabled ?? false;
  bool get isSuspended => _settings?.suspended ?? false;

  /// Ao carregar aceita os termos em vigor (ao ligar e quando mudaram).
  bool get acceptsTerms => !isEnabled || (_settings?.termsOutdated ?? true);

  // ---- Formulário -----------------------------------------------------------

  String? _officeDistrict;
  String _asf = '';
  final Set<String> _types = {};
  final Set<String> _districts = {};
  bool _districtsTouched = false;
  bool _showErrors = false;
  AdhesionField? _serverField;

  String? get officeDistrict => _officeDistrict;
  String get asfNumber => _asf;

  bool isTypeSelected(String code) => _types.contains(code);
  bool isDistrictSelected(String code) => _districts.contains(code);

  /// Pela ordem do catálogo.
  List<String> get selectedTypes => [
    for (final t in _typeList)
      if (_types.contains(t.code)) t.code,
  ];

  /// Pela ordem dos distritos ("3 escolhidos").
  List<String> get selectedDistricts => [
    for (final d in _districtList)
      if (_districts.contains(d.code)) d.code,
  ];

  /// Campos inválidos agora (independente de já os mostrar).
  Set<AdhesionField> get invalidFields => {
    if (_officeDistrict == null) AdhesionField.officeDistrict,
    if (normalizeAsf(_asf) == null) AdhesionField.asfNumber,
    if (_types.isEmpty) AdhesionField.types,
    if (_districts.isEmpty) AdhesionField.districts,
  };

  /// O campo mostra o erro (depois de carregar no botão, ou recusado pelo
  /// servidor).
  bool hasError(AdhesionField field) =>
      (_showErrors && invalidFields.contains(field)) || _serverField == field;

  void setOfficeDistrict(String code) {
    if (!_editable || !_districtList.any((d) => d.code == code)) return;
    final previous = _officeDistrict;
    _officeDistrict = code;
    // "Por omissão, o distrito do escritório": segue-o enquanto não mexer
    // nos distritos.
    if (!_districtsTouched &&
        (_districts.isEmpty ||
            (_districts.length == 1 && _districts.contains(previous)))) {
      _districts
        ..clear()
        ..add(code);
    }
    _changed(AdhesionField.officeDistrict);
  }

  void setAsfNumber(String value) {
    if (!_editable || value == _asf) return;
    _asf = value;
    _changed(AdhesionField.asfNumber);
  }

  void toggleType(String code) {
    if (!_editable) return;
    if (!_types.remove(code)) {
      if (!_typeList.any((t) => t.code == code)) return;
      _types.add(code);
    }
    _changed(AdhesionField.types);
  }

  void toggleDistrict(String code) {
    if (!_editable) return;
    _districtsTouched = true;
    if (!_districts.remove(code)) {
      if (!_districtList.any((d) => d.code == code)) return;
      _districts.add(code);
    }
    _changed(AdhesionField.districts);
  }

  // ---- Envio ----------------------------------------------------------------

  AdhesionPhase _phase = AdhesionPhase.editing;
  AdhesionError? _error;

  AdhesionPhase get phase => _phase;
  AdhesionError? get error => _error;

  bool get _editable => _phase == AdhesionPhase.editing;

  AdhesionBlock? get block {
    if (_load != RequestsLoad.ready || _settings == null) {
      return AdhesionBlock.loading;
    }
    if (isSuspended) return AdhesionBlock.suspended;
    if (_phase == AdhesionPhase.saving || _phase == AdhesionPhase.disabling) {
      return AdhesionBlock.saving;
    }
    if (!_connectivity.online) return AdhesionBlock.offline;
    return null;
  }

  /// "Cancelar" da folha (nunca enquanto liga).
  bool get canClose =>
      _phase != AdhesionPhase.saving && _phase != AdhesionPhase.disabling;

  // ---- Ações ----------------------------------------------------------------

  Future<void> start() => reload();

  /// Lê a adesão, os distritos, os tipos e os termos (também "Tentar de
  /// novo").
  Future<void> reload() async {
    _load = RequestsLoad.loading;
    _emit();
    try {
      final results = await Future.wait<Object?>([
        _repo.settings(),
        _repo.districts(),
        _repo.catalog(),
        _repo.texts(),
      ]);
      _connectivity.reportReachable();
      _settings = results[0] as OfficePublicSettings?;
      _districtList = results[1]! as List<PublicDistrict>;
      _typeList = results[2]! as List<PublicRequestType>;
      _terms = _officeTerms(results[3]! as List<PublicRequestText>);
      _prefill();
      _load = RequestsLoad.ready;
    } on PublicRequestFailure catch (f) {
      _report(f);
      _load = RequestsLoad.error;
    }
    _emit();
  }

  /// "Ligar e aceitar os termos" / "Guardar alterações". `true` = o
  /// servidor confirmou (a folha fecha). Com campos inválidos mostra os
  /// erros no sítio e devolve `false`. Um toque enquanto liga não faz nada.
  Future<bool> save() async {
    if (_phase != AdhesionPhase.editing || block != null) return false;
    final asf = normalizeAsf(_asf);
    if (invalidFields.isNotEmpty || asf == null) {
      _showErrors = true;
      _emit();
      return false;
    }
    _phase = AdhesionPhase.saving;
    _error = null;
    _serverField = null;
    _emit();
    try {
      final saved = await _repo.saveSettings(
        officeDistrict: _officeDistrict!,
        asfNumber: asf,
        typeCodes: selectedTypes,
        districts: selectedDistricts,
        termsVersion: acceptsTerms ? _termsVersion : null,
      );
      _connectivity.reportReachable();
      _settings = saved;
      _handoff.putAdhesionSaved();
      _phase = AdhesionPhase.done;
      _emit();
      return true;
    } on PublicRequestFailure catch (f) {
      _report(f);
      _phase = AdhesionPhase.editing;
      await _onFailure(f);
      _emit();
      return false;
    }
  }

  /// "Deixar de receber pedidos públicos": abre a confirmação.
  bool openDisable() {
    if (!isEnabled || _phase != AdhesionPhase.editing || block != null) {
      return false;
    }
    _error = null;
    _phase = AdhesionPhase.confirmingDisable;
    _emit();
    return true;
  }

  /// "Manter ligado".
  void dismissDisable() {
    if (_phase != AdhesionPhase.confirmingDisable) return;
    _phase = AdhesionPhase.editing;
    _error = null;
    _emit();
  }

  /// "Deixar de receber" dentro da confirmação. `true` = desligado no
  /// servidor (efeito imediato).
  Future<bool> confirmDisable() async {
    if (_phase != AdhesionPhase.confirmingDisable) return false;
    if (!_connectivity.online) {
      _error = AdhesionError.failed;
      _emit();
      return false;
    }
    _phase = AdhesionPhase.disabling;
    _error = null;
    _emit();
    try {
      _settings = await _repo.disable();
      _connectivity.reportReachable();
      _handoff.putAdhesionSaved();
      _phase = AdhesionPhase.done;
      _emit();
      return true;
    } on PublicRequestFailure catch (f) {
      _report(f);
      _phase = AdhesionPhase.confirmingDisable;
      _error = f.kind == PublicRequestFailureKind.notAuthorized
          ? AdhesionError.notAuthorized
          : AdhesionError.failed;
      _emit();
      return false;
    }
  }

  // ---- Auxiliares -----------------------------------------------------------

  String? get _termsVersion =>
      _terms?.version ?? _settings?.termsCurrentVersion;

  Future<void> _onFailure(PublicRequestFailure f) async {
    switch (f.kind) {
      case PublicRequestFailureKind.officeSuspended:
        _error = AdhesionError.suspended;
        // O estado real (suspenso) bloqueia a folha.
        await _refreshSettings();
      case PublicRequestFailureKind.termsOutdated:
        _error = AdhesionError.termsOutdated;
        await _refreshSettings(withTerms: true);
      case PublicRequestFailureKind.invalidAsfNumber:
        _serverField = AdhesionField.asfNumber;
      case PublicRequestFailureKind.invalidInput:
        _serverField = switch (f.detail) {
          'office_district' => AdhesionField.officeDistrict,
          'types' => AdhesionField.types,
          'districts' => AdhesionField.districts,
          _ => null,
        };
        if (_serverField == null) _error = AdhesionError.failed;
      case PublicRequestFailureKind.notAuthorized:
        _error = AdhesionError.notAuthorized;
      default:
        _error = AdhesionError.failed;
    }
  }

  Future<void> _refreshSettings({bool withTerms = false}) async {
    try {
      final results = await Future.wait<Object?>([
        _repo.settings(),
        if (withTerms) _repo.texts(),
      ]);
      _settings = results[0] as OfficePublicSettings? ?? _settings;
      if (withTerms) {
        _terms = _officeTerms(results[1]! as List<PublicRequestText>) ?? _terms;
      }
    } on PublicRequestFailure catch (f) {
      _report(f);
    }
  }

  void _prefill() {
    final s = _settings;
    if (s == null) return;
    _officeDistrict = s.officeDistrict;
    _asf = s.asfNumber ?? '';
    _types
      ..clear()
      ..addAll(s.typeCodes);
    _districts
      ..clear()
      ..addAll(s.districts);
    _districtsTouched = s.districts.isNotEmpty;
    _showErrors = false;
    _serverField = null;
  }

  void _changed(AdhesionField field) {
    if (_serverField == field) _serverField = null;
    if (_error != AdhesionError.suspended) _error = null;
    _emit();
  }

  static PublicRequestText? _officeTerms(List<PublicRequestText> texts) => texts
      .where((t) => t.kind == PublicRequestTextKind.officeTerms)
      .firstOrNull;

  void _report(PublicRequestFailure f) {
    if (f.kind == PublicRequestFailureKind.network) {
      _connectivity.reportNetworkFailure();
    }
  }

  void _onConnectivity() {
    final online = _connectivity.online;
    final back = online && !_wasOnline;
    _wasOnline = online;
    if (back && _load == RequestsLoad.error) {
      unawaited(reload());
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
