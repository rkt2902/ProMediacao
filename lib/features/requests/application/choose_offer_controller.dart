import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../../app/connectivity.dart';
import '../../consent/domain/consent_models.dart';
import '../../consent/domain/consent_repository.dart';
import '../domain/offer_models.dart';
import '../domain/offer_rules.dart';
import '../domain/offers_repository.dart';
import '../domain/public_request_models.dart';
import '../domain/public_requests_repository.dart';
import 'client_request_result.dart' show newIdempotencyKey;
import 'offers_handoff.dart';

/// Carga da página "Escolher a oferta de {escritório}".
enum ChooseOfferLoad {
  /// Skeleton da folha e dos grupos; o botão desativado "Pode escolher
  /// quando a oferta estiver carregada."
  loading,

  ready,

  /// A oferta já não pode ser escolhida (expirou, indisponível, o pedido
  /// fechou, ou já há uma escolha à espera): `InlineNotice` "Esta oferta já
  /// não pode ser escolhida." + só "Voltar às ofertas".
  unavailable,

  /// "Tentar de novo".
  error,
}

/// Porque é que "Dar acesso e escolher" está desativado. Nula = pode.
enum ChooseOfferBlock {
  /// "Pode escolher quando a oferta estiver carregada."
  loading,

  /// "Sem ligação. Pode escolher quando a ligação voltar." (sem aviso de
  /// erro).
  offline,

  /// "A partilhar…" com "Cancelar" desativado.
  sharing,

  /// Falta a resposta a "E o acesso de {escritório}?" (decisão 3).
  needsPreviousAccess,

  /// Já não pode ser escolhida: só "Voltar às ofertas".
  unavailable,

  /// Feito (a página está a sair).
  chosen,
}

/// Erro da última tentativa (na barra). Em todos, nada foi partilhado.
enum ChooseOfferError {
  /// "Não foi possível escolher esta oferta. Nada foi partilhado. Tente de
  /// novo." + "Tentar de novo" (a mesma chave: não fica repetido).
  network,

  /// "Esta oferta já não pode ser escolhida." / "Nada foi partilhado. Pode
  /// ter expirado ou deixado de estar disponível." + só "Voltar às
  /// ofertas".
  unavailable,

  /// O texto da autorização mudou: o novo já está à vista; carregar outra
  /// vez aceita o novo.
  consentOutdated,

  /// Email da conta por confirmar.
  emailNotConfirmed,

  /// Sessão sem papel de cliente.
  notAuthorized,

  /// O servidor pede a decisão 3: a pergunta abre ([needsPreviousAccess]).
  previousAccessRequired,

  /// Qualquer outra (genérico, "Tentar de novo").
  unknown,
}

/// Estado da página de consentimento "Escolher a oferta de {escritório}"
/// (006b, ecrã 10). Só o servidor faz a partilha: nada aparece como feito
/// antes de `choose_public_request_offer` responder; a chave de
/// idempotência nasce ao abrir a página e repete-se em "Tentar de novo" e
/// no duplo toque.
///
/// Ordem depois de "Dar acesso e escolher": resposta do servidor -> a
/// escolha vai para o [OffersHandoff] -> [choose] devolve-a -> a página
/// navega para `AppRoutes.clientRequest(choice.requestId)`, que mostra
/// "Acesso dado a {escritório}. Pedido feito."
class ChooseOfferController extends ChangeNotifier {
  ChooseOfferController(
    this._offers,
    this._requests,
    this._consent,
    this._connectivity,
    this._handoff, {
    required this.publicRequestId,
    required this.offerId,
    this._previousAccess,
    String Function()? newKey,
  }) : _newKey = newKey ?? newIdempotencyKey {
    _key = _newKey();
    _wasOnline = _connectivity.online;
    _connectivity.addListener(_onConnectivity);
  }

  final ClientOffersRepository _offers;
  final PublicRequestsRepository _requests;
  final ConsentRepository _consent;
  final AppConnectivity _connectivity;
  final OffersHandoff _handoff;
  final String Function() _newKey;
  final String publicRequestId;
  final String offerId;

  late String _key;
  bool _disposed = false;
  late bool _wasOnline;

  // ---- Carga ----------------------------------------------------------------

  ChooseOfferLoad _load = ChooseOfferLoad.loading;
  ClientOffer? _offer;
  List<ClientOffer> _all = const [];
  MyPublicRequest? _request;
  ConsentText? _text;

  ChooseOfferLoad get load => _load;

  /// A oferta (folha compacta).
  ClientOffer? get offer => _offer;

  /// O pedido público (tipo, prazo e a escolha anterior).
  MyPublicRequest? get request => _request;

  /// O texto completo da 001 em vigor ("Versão do texto: {version}").
  ConsentText? get consentText => _text;
  bool get online => _connectivity.online;

  String get officeName => _offer?.officeName ?? '';

  /// Variante "voltar a dar acesso": "Retirou o acesso a este escritório a
  /// {accessWithdrawnAt}. Ao escolher, volta a ter acesso."
  bool get reaccess => _offer?.access == OfferAccess.withdrawn;
  DateTime? get accessWithdrawnAt => _offer?.accessWithdrawnAt;

  /// Passo 3: "O escritório confirma o prémio até {data} (3 dias úteis)."
  DateTime? get confirmUntil => _request?.confirmUntilIfChosenNow;

  // ---- Decisão 3 ------------------------------------------------------------

  PreviousAccessDecision? _previousAccess;
  bool _askPrevious = false;

  /// A resposta a "E o acesso de {escritório}?" (da rota ou da pergunta).
  PreviousAccessDecision? get previousAccess => _previousAccess;

  /// O escritório escolhido antes (para a pergunta e para a linha "{nome}
  /// deixa de ver os seus dados ao mesmo tempo.").
  PublicRequestChoice? get previousChoice {
    final c = _request?.choice;
    return c != null && c.offerId != offerId ? c : null;
  }

  /// Linha "Retira o acesso a {escritório} ao mesmo tempo." no grupo "Quem
  /// passa a ver".
  bool get withdrawsPrevious =>
      _previousAccess == PreviousAccessDecision.withdraw &&
      previousChoice != null;

  /// A pergunta tem de ser respondida antes de escolher.
  bool get needsPreviousAccess =>
      _previousAccess == null &&
      (_askPrevious ||
          previousAccessDecisionNeeded(_request?.choice, _all, offerId));

  /// A pergunta fica visível depois de respondida, para a pessoa poder mudar
  /// a resposta antes de escolher (a resposta que veio da rota não a mostra).
  bool get showPreviousAccessQuestion =>
      _askPrevious ||
      previousAccessDecisionNeeded(_request?.choice, _all, offerId);

  /// "Manter o acesso" | "Retirar o acesso" (a pergunta da decisão 3). Uma
  /// resposta diferente da anterior leva uma chave nova (são outros
  /// parâmetros).
  void setPreviousAccess(PreviousAccessDecision decision) {
    if (_sharing || _result != null || decision == _previousAccess) return;
    if (_previousAccess != null) _key = _newKey();
    if (needsPreviousAccess) _askPrevious = true;
    _previousAccess = decision;
    if (_error == ChooseOfferError.previousAccessRequired) _error = null;
    _emit();
  }

  // ---- Escolher -------------------------------------------------------------

  bool _sharing = false;
  ChooseOfferError? _error;
  OfferChoice? _result;

  bool get sharing => _sharing;
  ChooseOfferError? get error => _error;

  /// "Acesso dado a {escritório}. Pedido feito.", confirmado pelo servidor.
  OfferChoice? get result => _result;

  ChooseOfferBlock? get block {
    if (_result != null) return ChooseOfferBlock.chosen;
    if (_sharing) return ChooseOfferBlock.sharing;
    if (_load == ChooseOfferLoad.loading || _load == ChooseOfferLoad.error) {
      return ChooseOfferBlock.loading;
    }
    if (_load == ChooseOfferLoad.unavailable ||
        _error == ChooseOfferError.unavailable) {
      return ChooseOfferBlock.unavailable;
    }
    if (needsPreviousAccess) return ChooseOfferBlock.needsPreviousAccess;
    if (!_connectivity.online) return ChooseOfferBlock.offline;
    return null;
  }

  bool get canChoose => block == null;

  /// "Cancelar" (nunca enquanto partilha).
  bool get canCancel => !_sharing;

  // ---- Ações ----------------------------------------------------------------

  /// Lê a oferta, o pedido público e o texto da 001 em vigor.
  Future<void> start() async {
    _load = ChooseOfferLoad.loading;
    _emit();
    try {
      final results = await Future.wait<Object?>([
        _offers.offers(publicRequestId),
        _requests.mineById(publicRequestId),
        _loadConsent(),
      ]);
      _connectivity.reportReachable();
      _all = results[0]! as List<ClientOffer>;
      _request = (results[1] as MyPublicRequestDetail?)?.request;
      _text = results[2] as ConsentText?;
      _offer = _all.where((o) => o.offerId == offerId).firstOrNull;
      final ok =
          _offer != null && _offer!.canChoose && (_request?.canChoose ?? false);
      _load = ok ? ChooseOfferLoad.ready : ChooseOfferLoad.unavailable;
    } on OfferFailure catch (f) {
      if (f.kind == OfferFailureKind.network) {
        _connectivity.reportNetworkFailure();
      }
      _load = ChooseOfferLoad.error;
    } on PublicRequestFailure catch (f) {
      if (f.kind == PublicRequestFailureKind.network) {
        _connectivity.reportNetworkFailure();
      }
      _load = ChooseOfferLoad.error;
    } on ConsentFailure catch (f) {
      if (f.kind == ConsentFailureKind.network) {
        _connectivity.reportNetworkFailure();
      }
      _load = ChooseOfferLoad.error;
    }
    _emit();
  }

  Future<ConsentText> _loadConsent() async {
    final version = await _consent.currentVersion();
    return _consent.text(version);
  }

  /// "Tentar de novo" (a carga falhou).
  Future<void> retry() => start();

  /// "Dar acesso e escolher" (e "Tentar de novo"). Devolve a escolha (já no
  /// handoff) ou nulo se nada foi partilhado (a razão fica em [error]). Um
  /// toque enquanto partilha não faz nada.
  Future<OfferChoice?> choose() async {
    final text = _text;
    if (!canChoose || text == null) return null;
    _sharing = true;
    _error = null;
    _emit();
    try {
      final choice = await _offers.choose(
        idempotencyKey: _key,
        offerId: offerId,
        consentVersion: text.version,
        previousAccess: _previousAccess,
      );
      _connectivity.reportReachable();
      return _done(choice);
    } on OfferFailure catch (f) {
      if (f.kind == OfferFailureKind.network) {
        _connectivity.reportNetworkFailure();
      }
      final landed = await _onFailure(f);
      if (landed != null) return _done(landed);
      _sharing = false;
      _emit();
      return null;
    }
  }

  OfferChoice _done(OfferChoice choice) {
    _handoff.putChosen(choice);
    _result = choice;
    _sharing = false;
    _emit();
    return choice;
  }

  Future<OfferChoice?> _onFailure(OfferFailure f) async {
    switch (f.kind) {
      case OfferFailureKind.network:
        _error = ChooseOfferError.network;
      case OfferFailureKind.offerNotAvailable ||
          OfferFailureKind.choicePending ||
          OfferFailureKind.choiceConfirmed:
        // Uma tentativa anterior (perdida pela rede) pode ter escolhido.
        final landed = await _landedEarlier();
        if (landed != null) return landed;
        _error = ChooseOfferError.unavailable;
      case OfferFailureKind.idempotencyKeyReused:
        final landed = await _landedEarlier();
        if (landed != null) return landed;
        _key = _newKey();
        _error = ChooseOfferError.unknown;
      case OfferFailureKind.previousAccessRequired:
        _askPrevious = true;
        _previousAccess = null;
        _error = ChooseOfferError.previousAccessRequired;
      case OfferFailureKind.consentOutdated:
        _error = ChooseOfferError.consentOutdated;
        await _reloadConsent();
      case OfferFailureKind.emailNotConfirmed:
        _error = ChooseOfferError.emailNotConfirmed;
      case OfferFailureKind.notAuthorized:
        _error = ChooseOfferError.notAuthorized;
      default:
        _error = ChooseOfferError.unknown;
    }
    return null;
  }

  /// A escolha desta oferta já existe no servidor (de uma tentativa cuja
  /// resposta se perdeu): o resultado a partir do pedido público.
  Future<OfferChoice?> _landedEarlier() async {
    try {
      final d = await _requests.mineById(publicRequestId);
      final c = d?.request.choice;
      if (c == null ||
          c.offerId != offerId ||
          c.requestId == null ||
          c.batchId == null) {
        return null;
      }
      return OfferChoice(
        publicRequestId: publicRequestId,
        offerId: offerId,
        officeId: c.officeId,
        officeName: c.officeName,
        requestId: c.requestId!,
        batchId: c.batchId!,
        chosenAt: c.chosenAt,
        confirmUntil: c.confirmUntil,
        reaccess: reaccess,
        previousAccess: _previousAccess,
        replayed: true,
      );
    } on PublicRequestFailure {
      return null;
    }
  }

  Future<void> _reloadConsent() async {
    try {
      _text = await _loadConsent();
    } on ConsentFailure catch (f) {
      if (f.kind == ConsentFailureKind.network) {
        _connectivity.reportNetworkFailure();
      }
    }
  }

  // ---- Auxiliares -----------------------------------------------------------

  void _onConnectivity() {
    final online = _connectivity.online;
    final back = online && !_wasOnline;
    _wasOnline = online;
    if (back && _load == ChooseOfferLoad.error) {
      unawaited(retry());
    } else if (back && _error == ChooseOfferError.network && !_sharing) {
      // A resposta perdeu-se: a escolha pode ter chegado ao servidor.
      unawaited(_recheckAfterNetworkError());
      _emit();
    } else {
      _emit();
    }
  }

  Future<void> _recheckAfterNetworkError() async {
    final landed = await _landedEarlier();
    if (_disposed || landed == null || _result != null) return;
    _done(landed);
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
