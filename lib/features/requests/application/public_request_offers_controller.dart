import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../../app/connectivity.dart';
import '../../consent/domain/consent_models.dart';
import '../../consent/domain/consent_repository.dart';
import '../domain/offer_models.dart';
import '../domain/offer_rules.dart';
import '../domain/offers_repository.dart';
import '../domain/public_request_models.dart';
import 'public_request_controller.dart';

/// Carga da secção Ofertas.
enum PublicOffersLoad {
  /// Skeleton de 2 folhas.
  loading,

  ready,

  /// "Não foi possível carregar as ofertas. Tente de novo."
  error,
}

/// O pé de uma folha da oferta.
enum OfferChooseAction {
  /// `SecondaryButton` "Escolher esta oferta" ativo.
  choose,

  /// O mesmo botão desativado, com a razão ([OfferChooseDisabled]).
  disabled,

  /// Sem botão (a escolhida, expirada, já não disponível, pedido fechado,
  /// ou confirmado sem escolher outra).
  none,
}

/// Razão do botão desativado.
enum OfferChooseDisabled {
  /// "Sem ligação. Pode escolher quando a ligação voltar."
  offline,

  /// "Já escolheu uma oferta. Pode escolher outra se {escritório} não
  /// confirmar até {data}."
  choicePending,
}

/// O que fazer depois de "Escolher esta oferta".
class ChooseNavigation {
  const ChooseNavigation(this.offerId, {this.previousAccess});

  final String offerId;

  /// A resposta à decisão 3 (vai na rota, `?anterior=`).
  final PreviousAccessDecision? previousAccess;
}

/// "Retirar acesso e voltar às ofertas" (3.9).
enum WithdrawPhase {
  idle,

  /// `ConfirmSheet` "Retirar o acesso a {escritório}?" aberta.
  confirming,

  /// "A retirar…" com "Manter o acesso" desativado.
  withdrawing,
}

/// Secção Ofertas do pedido público da cliente (006b, ecrã 9): as folhas
/// por ordem de chegada, o pé de cada uma, a pergunta da decisão 3 antes
/// de escolher outra, e "Retirar acesso e voltar às ofertas" (3.9, pela
/// retirada da 001).
///
/// Vive ao lado do [PublicRequestController] do mesmo ecrã (o estado da
/// escolha vem de `request.choice`); depois de retirar o acesso relê os
/// dois.
class PublicRequestOffersController extends ChangeNotifier {
  PublicRequestOffersController(
    this._offers,
    this._consent,
    this._connectivity,
    this._parent,
  ) {
    _wasOnline = _connectivity.online;
    _connectivity.addListener(_onConnectivity);
    _parent.addListener(_onParent);
  }

  final ClientOffersRepository _offers;
  final ConsentRepository _consent;
  final AppConnectivity _connectivity;
  final PublicRequestController _parent;

  bool _disposed = false;
  late bool _wasOnline;

  String get publicRequestId => _parent.publicRequestId;
  MyPublicRequest? get request => _parent.detail?.request;
  PublicRequestChoice? get choice => request?.choice;
  bool get online => _connectivity.online;

  // ---- Carga ----------------------------------------------------------------

  PublicOffersLoad _load = PublicOffersLoad.loading;
  List<ClientOffer> _items = const [];

  PublicOffersLoad get load => _load;

  /// Por ordem de chegada (posição 1..3). Nunca ordenadas por preço.
  List<ClientOffer> get offers => _items;

  /// "3 de 3".
  int get count => _items.length;

  Future<void> start() => _loadOffers();

  /// Relê o pedido e as ofertas (também "Tentar de novo").
  Future<void> refresh() async {
    _refreshing = true;
    try {
      await Future.wait([_parent.reload(silent: true), _loadOffers()]);
    } finally {
      _refreshing = false;
    }
  }

  bool _refreshing = false;

  Future<void> _loadOffers({bool silent = false}) async {
    if (!silent || _load != PublicOffersLoad.ready) {
      _load = PublicOffersLoad.loading;
      _emit();
    }
    try {
      _items = [...await _offers.offers(publicRequestId)]
        ..sort((a, b) => a.position.compareTo(b.position));
      _connectivity.reportReachable();
      _load = PublicOffersLoad.ready;
    } on OfferFailure catch (f) {
      _report(f);
      // Com as ofertas à vista fica o que estava (com a faixa offline).
      if (_load != PublicOffersLoad.ready || _items.isEmpty) {
        _load = PublicOffersLoad.error;
      }
    }
    _emit();
  }

  // ---- O pé de cada folha ---------------------------------------------------

  OfferChooseAction actionFor(ClientOffer offer) {
    final r = request;
    if (r == null) return OfferChooseAction.none;
    if (offer.status == ClientOfferStatus.chosen ||
        offer.status == ClientOfferStatus.expired ||
        offer.status == ClientOfferStatus.unavailable ||
        r.phase.isClosed ||
        r.chooseBlock == ChooseBlock.choiceConfirmed ||
        r.chooseBlock == ChooseBlock.closed) {
      return OfferChooseAction.none;
    }
    if (r.chooseBlock == ChooseBlock.choicePending) {
      return OfferChooseAction.disabled;
    }
    if (!offer.canChoose || !r.canChoose) return OfferChooseAction.none;
    if (!_connectivity.online) return OfferChooseAction.disabled;
    return OfferChooseAction.choose;
  }

  /// A razão do botão desativado (nula quando não está desativado).
  OfferChooseDisabled? disabledReason(ClientOffer offer) {
    if (actionFor(offer) != OfferChooseAction.disabled) return null;
    return request?.chooseBlock == ChooseBlock.choicePending
        ? OfferChooseDisabled.choicePending
        : OfferChooseDisabled.offline;
  }

  // ---- Escolher (com a decisão 3) -----------------------------------------

  String? _asking;

  /// A pergunta "E o acesso de {escritório}?" está aberta (para a oferta
  /// [askingFor]); o escritório é `choice.officeName`.
  bool get askingPreviousAccess => _asking != null;
  String? get askingFor => _asking;

  /// "Escolher esta oferta": devolve para onde ir já (a página de
  /// escolha), ou nulo quando primeiro abre a pergunta da decisão 3
  /// ([askingPreviousAccess]) ou o botão não está ativo.
  ChooseNavigation? startChoose(String offerId) {
    final offer = _items.where((o) => o.offerId == offerId).firstOrNull;
    if (offer == null || actionFor(offer) != OfferChooseAction.choose) {
      return null;
    }
    if (previousAccessDecisionNeeded(choice, _items, offerId)) {
      _asking = offerId;
      _emit();
      return null;
    }
    return ChooseNavigation(offerId);
  }

  /// "Manter o acesso" | "Retirar o acesso" (dois botões iguais): segue
  /// para a página de escolha com a resposta.
  ChooseNavigation? answerPreviousAccess(PreviousAccessDecision decision) {
    final id = _asking;
    if (id == null) return null;
    _asking = null;
    _emit();
    return ChooseNavigation(id, previousAccess: decision);
  }

  /// A pergunta fechou sem resposta.
  void dismissPreviousAccess() {
    if (_asking == null) return;
    _asking = null;
    _emit();
  }

  // ---- Retirar acesso e voltar às ofertas (3.9) ----------------------------

  WithdrawPhase _withdraw = WithdrawPhase.idle;
  bool _withdrawFailed = false;

  WithdrawPhase get withdrawPhase => _withdraw;

  /// "Não foi possível retirar o acesso. Tente de novo." dentro da
  /// confirmação.
  bool get withdrawFailed => _withdrawFailed;

  /// O aviso "O prémio confirmado está {n}% acima do máximo da oferta." com
  /// o botão (só mais de 10% acima, com o acesso ainda ativo).
  bool get showOverThreshold {
    final c = choice;
    return c != null && c.state == ChoiceState.confirmed && c.overThreshold;
  }

  /// "Retirar acesso e voltar às ofertas" ativo (offline: desativado).
  bool get canWithdraw =>
      showOverThreshold &&
      _connectivity.online &&
      _withdraw == WithdrawPhase.idle;

  bool openWithdraw() {
    if (!canWithdraw) return false;
    _withdrawFailed = false;
    _withdraw = WithdrawPhase.confirming;
    _emit();
    return true;
  }

  /// "Manter o acesso" (nunca enquanto retira).
  void dismissWithdraw() {
    if (_withdraw != WithdrawPhase.confirming) return;
    _withdraw = WithdrawPhase.idle;
    _withdrawFailed = false;
    _emit();
  }

  /// "Retirar o acesso": retira a concessão ativa com o escritório
  /// escolhido (como "Com quem partilho") e relê o pedido e as ofertas.
  /// `true` = acesso retirado (as outras ofertas válidas voltam a poder ser
  /// escolhidas, conforme o servidor).
  Future<bool> confirmWithdraw() async {
    final c = choice;
    if (_withdraw != WithdrawPhase.confirming || c == null) return false;
    if (!_connectivity.online) {
      _withdrawFailed = true;
      _emit();
      return false;
    }
    _withdraw = WithdrawPhase.withdrawing;
    _withdrawFailed = false;
    _emit();
    try {
      final grants = await _consent.myConsents();
      final active = grants
          .where(
            (g) => g.officeId == c.officeId && g.status == GrantStatus.ativa,
          )
          .firstOrNull;
      // Sem concessão ativa: já estava retirado (o resultado é o mesmo).
      if (active != null) await _consent.withdraw(active);
      _connectivity.reportReachable();
    } on ConsentFailure catch (f) {
      if (f.kind != ConsentFailureKind.stateChanged) {
        if (f.kind == ConsentFailureKind.network) {
          _connectivity.reportNetworkFailure();
        }
        _withdraw = WithdrawPhase.confirming;
        _withdrawFailed = true;
        _emit();
        return false;
      }
    }
    _withdraw = WithdrawPhase.idle;
    await refresh();
    return true;
  }

  // ---- Auxiliares -----------------------------------------------------------

  void _report(OfferFailure f) {
    if (f.kind == OfferFailureKind.network) {
      _connectivity.reportNetworkFailure();
    }
  }

  String? _parentState;

  void _onParent() {
    // O pedido mudou no servidor (ex.: cancelado, ou relido depois de uma
    // escolha noutro ecrã): as ofertas também.
    final r = request;
    final state = r == null
        ? null
        : '${r.phase}|${r.offersCount}|${r.choice?.offerId}|${r.choice?.state}';
    final changed = _parentState != null && state != _parentState;
    _parentState = state;
    if (changed && !_refreshing && _load != PublicOffersLoad.loading) {
      unawaited(_loadOffers(silent: true));
    } else {
      _emit();
    }
  }

  void _onConnectivity() {
    final online = _connectivity.online;
    final back = online && !_wasOnline;
    _wasOnline = online;
    if (back && _load == PublicOffersLoad.error) {
      unawaited(_loadOffers());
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
    _parent.removeListener(_onParent);
    super.dispose();
  }
}
