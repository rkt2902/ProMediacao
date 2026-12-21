import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../../app/connectivity.dart';
import '../domain/client_request_models.dart';
import '../domain/client_requests_repository.dart';
import '../domain/request_models.dart';
import '../domain/requests_repository.dart';
import 'client_request_result.dart';
import 'requests_load.dart';

export 'client_request_result.dart';
export 'requests_load.dart';

/// Porque é que "Pedir" está desativado (a razão fica escrita por baixo do
/// botão, 03-design ecrã 2). Nula em [NewClientRequestController.block] =
/// pode pedir.
enum NewClientRequestBlock {
  /// Escritórios ou tipos ainda a carregar (ou falharam): sem razão escrita.
  loading,

  /// Nenhum escritório com acesso ativo: "Ainda não pode pedir: …" (sem
  /// formulário nem barra).
  noActiveOffice,

  /// 5 envios em 24 h: "Atingiu o limite de pedidos por hoje." + aviso na
  /// cabeça. Ver [NewClientRequestController.retryAt].
  dailyLimit,

  /// Pedidos em curso no máximo, ou esta escolha passa o máximo (conta
  /// escritórios × tipos): "Atingiu o limite de pedidos por hoje."
  openLimit,

  /// "Escolha o escritório e pelo menos um seguro."
  chooseOfficeAndType,

  /// Já há tipos, falta o escritório: "Escolha o escritório e pelo menos um
  /// seguro."
  chooseOffice,

  /// "Escolha pelo menos um seguro."
  chooseType,

  /// Nota com mais de [NewClientRequestController.noteMax] caracteres.
  noteTooLong,

  /// "Sem ligação. Pode pedir quando a ligação voltar."
  offline,
}

/// Fase do envio.
enum NewClientRequestPhase {
  /// A escolher (formulário ativo).
  editing,

  /// `ConfirmSheet` aberta. Com [NewClientRequestController.sendError], o
  /// erro aparece dentro da folha.
  confirming,

  /// "A pedir…": botão ocupado, "Rever antes" desativado, escolha inerte.
  sending,

  /// "Pedido feito" (só com `outcome = 'created'`). Ver
  /// [NewClientRequestController.result].
  done,
}

/// Erro mostrado dentro da folha de confirmação. Em todos, nada foi criado.
enum ClientRequestSendError {
  /// "Não foi possível confirmar o pedido. Pode tentar de novo: não fica
  /// repetido." + "Tentar de novo" / "Rever antes". A repetição usa a mesma
  /// chave (não duplica).
  network,

  /// "Atingiu o limite de pedidos por hoje." / "Nada foi enviado. Amanhã
  /// volta a poder pedir." + só "Voltar ao pedido".
  dailyLimit,

  /// Igual a [dailyLimit] (limite de pedidos em curso).
  openLimit,

  /// "Este escritório já não tem acesso aos seus dados." Ver
  /// [NewClientRequestController.lostOffice]; a lista é relida e o
  /// escritório sai da escolha.
  officeUnavailable,

  /// Reservado (005b): "Este escritório não está a aceitar novos pedidos
  /// seus neste momento."
  officeNotAccepting,

  /// Um tipo deixou de estar no catálogo: o catálogo é relido e sai da
  /// escolha.
  catalogChanged,

  /// Email da conta por confirmar (6.4).
  emailNotConfirmed,

  /// Sessão sem papel de cliente.
  notAuthorized,

  /// Qualquer outra falha (genérico, "Tentar de novo").
  unknown,
}

/// Resultado de "Dar acesso de novo" no Novo pedido.
class ReacceptedOutcome {
  const ReacceptedOutcome(this.officeName, {required this.chosen});

  final String officeName;

  /// Ficou escolhido (falso se já havia o máximo de escritórios escolhidos).
  final bool chosen;
}

/// Estado do "Novo pedido" do cliente (005a, US 1). Guarda a escolha durante
/// erros e falta de ligação; nada é dado como feito sem
/// `outcome = 'created'`; "Pedir" não duplica (um envio de cada vez, com a
/// mesma chave de idempotência enquanto a escolha não mudar, e nenhum depois
/// do sucesso).
///
/// Ordem depois de "Pedir": resposta do servidor -> o resultado vai para o
/// [ClientRequestsHandoff] -> [confirm] devolve-o -> a página navega para
/// `AppRoutes.afterClientRequest(result)`.
///
/// "Dar acesso de novo": a página abre `AppRoutes.clientReaccept(officeId)`
/// (rota filha: este controlador continua vivo por baixo); quando o
/// consentimento chama `handoff.putReaccepted`, a lista é relida e o
/// escritório fica escolhido e em [highlightedOfficeId].
class NewClientRequestController extends ChangeNotifier {
  NewClientRequestController(
    this._requests,
    this._repo,
    this._connectivity,
    this._handoff, {
    this.preselectedOfficeId,
    this.preselectedTypeCode,
    String Function()? newKey,
  }) : _newKey = newKey ?? newIdempotencyKey,
       _pendingType = preselectedTypeCode {
    _wasOnline = _connectivity.online;
    _connectivity.addListener(_onConnectivity);
    _handoff.addListener(_onHandoff);
  }

  final RequestsRepository _requests;
  final ClientRequestsRepository _repo;
  final AppConnectivity _connectivity;
  final ClientRequestsHandoff _handoff;
  final String Function() _newKey;

  /// Escritório já escolhido à entrada (`?escritorio=`), se for escolhível.
  final String? preselectedOfficeId;

  /// 008: tipo já escolhido à entrada (`?tipo=`, "Novo pedido" a partir de
  /// um seguro, 5.1). Só pré-escolhe, uma vez, na primeira leitura do
  /// catálogo: a cliente pode tirá-lo e os limites são os de sempre (5.3).
  final String? preselectedTypeCode;
  String? _pendingType;

  bool _disposed = false;
  late bool _wasOnline;

  // ---- Cargas ---------------------------------------------------------------

  RequestsLoad _officesLoad = RequestsLoad.loading;
  RequestsLoad _catalogLoad = RequestsLoad.loading;
  List<RequestableOffice> _offices = const [];
  List<InsuranceType> _catalog = const [];
  ClientRequestQuota? _quota;

  RequestsLoad get officesLoad => _officesLoad;

  /// "Não foi possível carregar os tipos de seguro. Tente de novo."
  RequestsLoad get catalogLoad => _catalogLoad;
  List<RequestableOffice> get offices => _offices;
  List<InsuranceType> get catalog => _catalog;

  /// Nula enquanto não chegou (ou se falhou: valem os limites por defeito e
  /// o servidor revalida).
  ClientRequestQuota? get quota => _quota;

  bool get isLoading =>
      _officesLoad == RequestsLoad.loading ||
      _catalogLoad == RequestsLoad.loading;

  int get maxOffices =>
      _quota?.maxOffices ?? ClientRequestQuota.defaultMaxOffices;
  int get maxTypes => _quota?.maxTypes ?? ClientRequestQuota.defaultMaxTypes;
  int get noteMax => _quota?.noteMax ?? ClientRequestQuota.defaultNoteMax;

  // ---- Escritórios ----------------------------------------------------------

  final Set<String> _selectedOffices = {};
  String? _pendingSelect;
  bool _officesApplied = false;
  String? _pendingReaccept;
  ReacceptedOutcome? _reaccepted;
  String? _highlighted;

  /// Escolhíveis (acesso ativo), pela ordem do servidor.
  List<RequestableOffice> get activeOffices => [
    for (final o in _offices)
      if (o.selectable) o,
  ];

  /// Grupo "Sem acesso" (retirado: "Dar acesso de novo"; pendente:
  /// "Responder ao pedido de acesso").
  List<RequestableOffice> get unavailableOffices => [
    for (final o in _offices)
      if (!o.selectable) o,
  ];

  /// "Ainda não pode pedir: nenhum escritório tem acesso aos seus dados."
  bool get hasNoActiveOffice =>
      _officesLoad == RequestsLoad.ready && activeOffices.isEmpty;

  /// Só um escritório com acesso: "1 Escritório", fixo e já escolhido.
  ///
  /// Só se o escritório está escolhido: se o único que resta nunca foi
  /// escolhido (o escolhido perdeu o acesso), a cliente escolhe-o ela.
  bool get singleOffice =>
      activeOffices.length == 1 &&
      _selectedOffices.contains(activeOffices.first.officeId);

  bool isOfficeSelected(String officeId) => _selectedOffices.contains(officeId);

  /// Escolhidos, pela ordem da lista.
  List<RequestableOffice> get selectedOffices => [
    for (final o in activeOffices)
      if (_selectedOffices.contains(o.officeId)) o,
  ];

  /// "Pode pedir a até 3 escritórios de cada vez." (os outros desativam).
  bool get officeLimitReached => _selectedOffices.length >= maxOffices;

  /// Não pode ser escolhido agora (limite de 3, escritório fixo, ou a
  /// confirmação aberta).
  bool officeDisabled(String officeId) {
    if (!isEditing || singleOffice) return true;
    return officeLimitReached && !_selectedOffices.contains(officeId);
  }

  /// Como ficou o escritório a quem a cliente voltou a dar acesso: a página
  /// anuncia-o uma vez com [takeReaccepted]. Se já havia [maxOffices]
  /// escolhidos, volta realçado mas não escolhido ([ReacceptedOutcome.chosen]
  /// falso) e a explicação fica visível em [reacceptedNotChosen] até a
  /// escolha mudar.
  ReacceptedOutcome? takeReaccepted() {
    final r = _reaccepted;
    _reaccepted = null;
    return r;
  }

  /// Escritório que voltou a ter acesso mas ficou por escolher (limite).
  ReacceptedOutcome? get reacceptedNotChosen => _reacceptedNotChosen;
  ReacceptedOutcome? _reacceptedNotChosen;

  /// "Dar acesso de novo" e "Responder ao pedido de acesso" (offline:
  /// desativados).
  bool get canGrantAccess => _connectivity.online && isEditing;

  /// Escritório a quem voltou a dar acesso: fundo `realce` uma vez
  /// (`AppMotion.realce`); a página chama [clearHighlight] no fim.
  String? get highlightedOfficeId => _highlighted;

  // ---- Tipos ----------------------------------------------------------------

  final Set<String> _selectedTypes = {};

  bool isTypeSelected(String code) => _selectedTypes.contains(code);

  /// Escolhidos, pela ordem do catálogo ("O que lhe vão pedir").
  List<InsuranceType> get selectedTypes => [
    for (final t in _catalog)
      if (_selectedTypes.contains(t.code)) t,
  ];

  /// "Já escolheu 5 seguros. Para pedir mais, faça outro pedido."
  bool get typeLimitReached => _selectedTypes.length >= maxTypes;

  bool typeDisabled(String code) {
    if (!isEditing) return true;
    return typeLimitReached && !_selectedTypes.contains(code);
  }

  /// "Em curso com {escritório}": escritórios com acesso que já têm um
  /// pedido em curso deste tipo. Só informação (não bloqueia).
  List<String> openWith(String typeCode) => [
    for (final o in activeOffices)
      if (o.openTypeCodes.contains(typeCode)) o.officeName,
  ];

  // ---- Nota -----------------------------------------------------------------

  String _note = '';

  String get note => _note;

  /// "n / 500" (caracteres depois de aparar, como o servidor).
  int get noteLength => _note.trim().runes.length;
  bool get noteTooLong => noteLength > noteMax;

  // ---- Resumo ---------------------------------------------------------------

  /// Pedidos que vão ser criados ("Responde depois a 4 listas").
  int get requestCount => _selectedOffices.length * _selectedTypes.length;

  /// O que foi pedido ao abrir a confirmação: a folha mostra isto, não a
  /// escolha ao vivo (que muda se um escritório perde o acesso).
  List<RequestableOffice> _askedOffices = const [];
  List<InsuranceType> _askedTypes = const [];

  List<RequestableOffice> get askedOffices => _askedOffices;
  List<InsuranceType> get askedTypes => _askedTypes;
  int get askedCount => _askedOffices.length * _askedTypes.length;

  // ---- Envio ----------------------------------------------------------------

  NewClientRequestPhase _phase = NewClientRequestPhase.editing;
  ClientRequestSendError? _sendError;
  DateTime? _sendRetryAt;
  String? _lostOfficeId;
  String? _lostOfficeName;
  ClientRequestResult? _result;
  String? _key;
  String? _keyFingerprint;

  NewClientRequestPhase get phase => _phase;
  bool get isEditing => _phase == NewClientRequestPhase.editing;
  bool get sending => _phase == NewClientRequestPhase.sending;

  /// Erro do último "Pedir" (dentro da folha); nulo se não houve.
  ClientRequestSendError? get sendError => _sendError;

  /// Escritório recusado pelo servidor (`office_not_available`).
  String? get lostOfficeId => _lostOfficeId;
  String? get lostOfficeName => _lostOfficeName;

  /// Quando volta a poder pedir (limite diário), se se sabe.
  DateTime? get retryAt => _sendRetryAt ?? _quota?.sendsRetryAt;

  /// "Pedido feito", confirmado pelo servidor.
  ClientRequestResult? get result => _result;

  /// Chave de idempotência do pedido em curso (para teste e diagnóstico).
  String? get idempotencyKey => _key;

  /// Razão de "Pedir" estar desativado; nula se pode pedir.
  NewClientRequestBlock? get block {
    if (hasNoActiveOffice) return NewClientRequestBlock.noActiveOffice;
    if (_officesLoad != RequestsLoad.ready ||
        _catalogLoad != RequestsLoad.ready) {
      return NewClientRequestBlock.loading;
    }
    final q = _quota;
    if (q != null && q.dailyLimitReached) {
      return NewClientRequestBlock.dailyLimit;
    }
    if (q != null && q.openLimitReached) return NewClientRequestBlock.openLimit;
    final noOffice = _selectedOffices.isEmpty;
    if (_selectedTypes.isEmpty) {
      return noOffice
          ? NewClientRequestBlock.chooseOfficeAndType
          : NewClientRequestBlock.chooseType;
    }
    if (noOffice) return NewClientRequestBlock.chooseOffice;
    if (noteTooLong) return NewClientRequestBlock.noteTooLong;
    if (q != null && q.exceedsOpen(requestCount)) {
      return NewClientRequestBlock.openLimit;
    }
    if (!_connectivity.online) return NewClientRequestBlock.offline;
    return null;
  }

  /// "Pedir…" abre a confirmação.
  bool get canConfirm => block == null && isEditing;

  // ---- Ações: cargas --------------------------------------------------------

  /// Primeira carga: escritórios, catálogo e limites.
  Future<void> start() async {
    // Voltou de "Dar acesso de novo" com o ecrã construído de novo (ex.:
    // recarregar a página): o escritório fica escolhido e realçado.
    final reaccepted = _handoff.takeReaccepted();
    _highlighted = reaccepted;
    _pendingReaccept = reaccepted;
    _pendingSelect = reaccepted ?? preselectedOfficeId;
    await Future.wait([loadOffices(), loadCatalog(), loadQuota()]);
  }

  /// "Tentar de novo" de qualquer carga que falhou.
  Future<void> retry() => Future.wait([
    if (_officesLoad == RequestsLoad.error) loadOffices(),
    if (_catalogLoad == RequestsLoad.error) loadCatalog(),
    if (_quota == null) loadQuota(),
  ]);

  /// [silent]: relê sem voltar a "a carregar" (a escolha não pisca).
  Future<void> loadOffices({bool silent = false}) async {
    if (!silent) {
      _officesLoad = RequestsLoad.loading;
      _emit();
    }
    try {
      _offices = await _repo.offices();
      _connectivity.reportReachable();
      _officesLoad = RequestsLoad.ready;
      _applyOffices();
    } on ClientRequestFailure catch (f) {
      _report(f);
      if (!silent || _officesLoad != RequestsLoad.ready) {
        _officesLoad = RequestsLoad.error;
      }
    }
    _emit();
  }

  Future<void> loadCatalog({bool silent = false}) async {
    if (!silent) {
      _catalogLoad = RequestsLoad.loading;
      _emit();
    }
    try {
      _catalog = await _requests.catalog();
      _connectivity.reportReachable();
      _catalogLoad = RequestsLoad.ready;
      final codes = {for (final t in _catalog) t.code};
      _selectedTypes.removeWhere((c) => !codes.contains(c));
      final want = _pendingType;
      _pendingType = null;
      if (want != null && codes.contains(want) && !typeLimitReached) {
        _selectedTypes.add(want);
      }
    } on RequestFailure catch (f) {
      if (f.kind == RequestFailureKind.network) {
        _connectivity.reportNetworkFailure();
      }
      if (!silent || _catalogLoad != RequestsLoad.ready) {
        _catalogLoad = RequestsLoad.error;
      }
    }
    _emit();
  }

  /// Limites "antes". Falhar não impede pedir (o servidor revalida).
  Future<void> loadQuota() async {
    try {
      _quota = await _repo.quota();
      _connectivity.reportReachable();
    } on ClientRequestFailure catch (f) {
      _report(f);
    }
    _emit();
  }

  // ---- Ações: escolha -------------------------------------------------------

  void toggleOffice(String officeId) {
    if (!isEditing || singleOffice) return;
    if (!_selectedOffices.remove(officeId)) {
      if (officeLimitReached ||
          !activeOffices.any((o) => o.officeId == officeId)) {
        return;
      }
      _selectedOffices.add(officeId);
    }
    _afterChoice();
  }

  void toggleType(String code) {
    if (!isEditing) return;
    if (!_selectedTypes.remove(code)) {
      if (typeLimitReached || !_catalog.any((t) => t.code == code)) return;
      _selectedTypes.add(code);
    }
    _afterChoice();
  }

  void setNote(String value) {
    if (!isEditing || value == _note) return;
    _note = value;
    _afterChoice();
  }

  void clearHighlight() {
    if (_highlighted == null) return;
    _highlighted = null;
    _emit();
  }

  void _afterChoice() {
    _sendError = null;
    _lostOfficeId = null;
    _lostOfficeName = null;
    _reacceptedNotChosen = null;
    _emit();
  }

  // ---- Ações: pedir ---------------------------------------------------------

  /// "Pedir a N escritórios": abre a confirmação. A chave de idempotência
  /// nasce aqui e só muda quando a escolha muda.
  bool openConfirmation() {
    if (!canConfirm) return false;
    _ensureKey();
    _askedOffices = selectedOffices;
    _askedTypes = selectedTypes;
    _sendError = null;
    _phase = NewClientRequestPhase.confirming;
    _emit();
    return true;
  }

  /// "Rever antes" / "Voltar ao pedido": fecha a folha com a escolha
  /// intacta (nunca enquanto pede).
  void cancelConfirmation() {
    if (_phase != NewClientRequestPhase.confirming) return;
    _phase = NewClientRequestPhase.editing;
    _sendError = null;
    _emit();
  }

  /// "Pedir" (e "Tentar de novo") dentro da folha. Devolve o resultado (já
  /// no handoff) ou nulo se nada foi feito (a razão fica em [sendError]; a
  /// escolha mantém-se). Um toque enquanto pede não faz nada.
  Future<ClientRequestResult?> confirm() async {
    if (_phase != NewClientRequestPhase.confirming) return null;
    final key = _ensureKey();
    final officeIds = [for (final o in selectedOffices) o.officeId];
    final typeCodes = [for (final t in selectedTypes) t.code];
    if (officeIds.isEmpty || typeCodes.isEmpty) return null;
    _phase = NewClientRequestPhase.sending;
    _sendError = null;
    _sendRetryAt = null;
    _lostOfficeId = null;
    _lostOfficeName = null;
    _emit();

    final CreateClientRequestsOutcome outcome;
    try {
      outcome = await _repo.create(
        idempotencyKey: key,
        officeIds: officeIds,
        typeCodes: typeCodes,
        note: _note,
      );
    } on ClientRequestFailure catch (f) {
      _report(f);
      _phase = NewClientRequestPhase.confirming;
      _onSendFailure(f);
      _emit();
      return null;
    }
    _connectivity.reportReachable();

    switch (outcome) {
      case ClientRequestsLimited(:final limit, :final retryAt):
        // Nada foi criado; a recusa ficou registada no servidor.
        _phase = NewClientRequestPhase.confirming;
        if (limit == ClientRequestLimit.daily) {
          _sendError = ClientRequestSendError.dailyLimit;
          _sendRetryAt = retryAt;
          _quota = (_quota ?? const ClientRequestQuota()).withDailyLimit(
            retryAt,
          );
        } else {
          _sendError = ClientRequestSendError.openLimit;
        }
        _emit();
        unawaited(loadQuota());
        return null;
      case ClientRequestsCreated(:final requests, :final replayed):
        final result = ClientRequestResult(requests, replayed: replayed);
        _handoff.put(result);
        _result = result;
        _phase = NewClientRequestPhase.done;
        _emit();
        return result;
    }
  }

  void _onSendFailure(ClientRequestFailure f) {
    switch (f.kind) {
      case ClientRequestFailureKind.network:
        _sendError = ClientRequestSendError.network;
      case ClientRequestFailureKind.officeNotAvailable ||
          ClientRequestFailureKind.officeNotAccepting:
        _sendError = f.kind == ClientRequestFailureKind.officeNotAvailable
            ? ClientRequestSendError.officeUnavailable
            : ClientRequestSendError.officeNotAccepting;
        _lostOfficeId = f.officeId;
        _lostOfficeName = [
          for (final o in _offices)
            if (o.officeId == f.officeId) o.officeName,
        ].firstOrNull;
        // A lista passa a mostrar o escritório em "Sem acesso" e ele sai da
        // escolha (o resto mantém-se).
        unawaited(loadOffices(silent: true));
      case ClientRequestFailureKind.invalidInput
          when f.detail != 'offices' && f.detail != 'idempotency_key':
        // Um tipo saiu do catálogo entre abrir e pedir.
        _sendError = ClientRequestSendError.catalogChanged;
        unawaited(loadCatalog(silent: true));
      case ClientRequestFailureKind.idempotencyKeyReused:
        // Não devia acontecer (a chave muda com a escolha): a próxima
        // tentativa leva uma chave nova.
        _key = null;
        _keyFingerprint = null;
        _sendError = ClientRequestSendError.unknown;
      case ClientRequestFailureKind.emailNotConfirmed:
        _sendError = ClientRequestSendError.emailNotConfirmed;
      case ClientRequestFailureKind.notAuthorized:
        _sendError = ClientRequestSendError.notAuthorized;
      default:
        _sendError = ClientRequestSendError.unknown;
    }
  }

  /// A chave da escolha atual: a mesma enquanto o conteúdo (escritórios,
  /// tipos e nota, sem ordem) não mudar; uma nova quando muda.
  String _ensureKey() {
    final fp = _fingerprint();
    if (_key == null || _keyFingerprint != fp) {
      _key = _newKey();
      _keyFingerprint = fp;
    }
    return _key!;
  }

  String _fingerprint() {
    final offices = [..._selectedOffices]..sort();
    final types = [..._selectedTypes]..sort();
    return '${offices.join(',')}|${types.join(',')}|${_note.trim()}';
  }

  // ---- Auxiliares -----------------------------------------------------------

  /// Depois de ler os escritórios: tira da escolha os que deixaram de ser
  /// escolhíveis, escolhe o único e o pedido à entrada ou depois de "Dar
  /// acesso de novo".
  void _applyOffices() {
    final active = {for (final o in activeOffices) o.officeId};
    _selectedOffices.removeWhere((id) => !active.contains(id));
    // O único escritório escolhe-se sozinho só na primeira carga: depois,
    // nada é escolhido em nome da cliente.
    if (!_officesApplied && active.length == 1) {
      _selectedOffices
        ..clear()
        ..addAll(active);
    }
    _officesApplied = true;
    final want = _pendingSelect;
    if (want != null && active.contains(want)) {
      _pendingSelect = null;
      if (!_selectedOffices.contains(want) &&
          _selectedOffices.length < maxOffices) {
        _selectedOffices.add(want);
      }
      if (want == _pendingReaccept) {
        _pendingReaccept = null;
        final name = [
          for (final o in _offices)
            if (o.officeId == want) o.officeName,
        ].firstOrNull;
        if (name != null) {
          final chosen = _selectedOffices.contains(want);
          _reaccepted = ReacceptedOutcome(name, chosen: chosen);
          _reacceptedNotChosen = chosen ? null : _reaccepted;
        }
      }
    }
  }

  void _onHandoff() {
    final id = _handoff.takeReaccepted();
    if (id == null || _disposed) return;
    _pendingSelect = id;
    _pendingReaccept = id;
    _highlighted = id;
    unawaited(loadOffices(silent: _officesLoad == RequestsLoad.ready));
  }

  void _report(ClientRequestFailure f) {
    if (f.kind == ClientRequestFailureKind.network) {
      _connectivity.reportNetworkFailure();
    }
  }

  void _onConnectivity() {
    final online = _connectivity.online;
    final back = online && !_wasOnline;
    _wasOnline = online;
    if (back) {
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
    _handoff.removeListener(_onHandoff);
    super.dispose();
  }
}
