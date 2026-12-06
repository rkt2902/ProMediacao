import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../../app/connectivity.dart';
import '../domain/offer_models.dart';
import 'offers_handoff.dart';

/// Carga da secção "Pedido público" de um pedido normal.
enum RequestContextLoad {
  loading,

  /// O pedido não nasceu de uma escolha: sem a secção.
  none,

  ready,

  /// A secção fica de fora com "Tentar de novo" (o resto do ecrã não
  /// depende dela).
  error,
}

/// Secção "Pedido público" do ecrã de resposta da cliente (006b, ecrã 11):
/// "A oferta que escolheu", "Indicativo | Confirmado" e "Ver o pedido
/// público"; e o aviso "Acesso dado a {escritório}. Pedido feito." uma vez,
/// a partir do [OffersHandoff].
class RequestPublicContextController extends ChangeNotifier {
  RequestPublicContextController(
    this._load,
    this._connectivity, {
    required this.requestId,
    this._handoff,
  }) {
    _wasOnline = _connectivity.online;
    _connectivity.addListener(_onConnectivity);
  }

  /// `ClientOffersRepository.requestContext` (ou o do mediador).
  final Future<RequestPublicContext?> Function(String requestId) _load;
  final AppConnectivity _connectivity;
  final OffersHandoff? _handoff;
  final String requestId;

  bool _disposed = false;
  late bool _wasOnline;

  RequestContextLoad _state = RequestContextLoad.loading;
  RequestPublicContext? _context;
  OfferChoice? _chosen;

  RequestContextLoad get load => _state;
  RequestPublicContext? get context => _context;

  /// Acabou de escolher: "Acesso dado a {officeName}. Pedido feito." /
  /// "…confirma o prémio até {confirmUntil}." (uma vez por escolha).
  OfferChoice? get chosen => _chosen;

  Future<void> start() async {
    _chosen = _handoff?.takeChosenForRequest(requestId);
    await reload();
  }

  Future<void> reload() async {
    _state = RequestContextLoad.loading;
    _emit();
    try {
      _context = await _load(requestId);
      _connectivity.reportReachable();
      _state = _context == null
          ? RequestContextLoad.none
          : RequestContextLoad.ready;
    } on OfferFailure catch (f) {
      if (f.kind == OfferFailureKind.network) {
        _connectivity.reportNetworkFailure();
      }
      _state = RequestContextLoad.error;
    }
    _emit();
  }

  void _onConnectivity() {
    final online = _connectivity.online;
    final back = online && !_wasOnline;
    _wasOnline = online;
    if (back && _state == RequestContextLoad.error) {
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
