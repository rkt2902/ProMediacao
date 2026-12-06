import 'package:flutter/foundation.dart';

import '../../../app/connectivity.dart';
import '../domain/offer_models.dart';
import '../domain/offers_repository.dart';

/// "Recusar o pedido" e a confirmação.
enum RefusePhase {
  idle,

  /// `ConfirmSheet` "Recusar este pedido?" aberta.
  confirming,

  /// "A recusar…" com "Cancelar" desativado.
  refusing,
}

/// Erro dentro da confirmação.
enum RefuseError {
  /// "Não foi possível recusar o pedido. Nada foi alterado. Tente de novo."
  failed,

  /// O pedido já não pode ser recusado (etapa 4, prémio confirmado, pedido
  /// do mediador, ou já não o vê): a folha fecha e o bloco sai.
  notAllowed,
}

/// "Recusar o pedido" do mediador (005 2.5 e 6.3; 006b, ecrã 16): final,
/// sem motivo; o acesso aos dados mantém-se. Só com a resposta do servidor
/// aparece "Recusado"; repetir é idempotente.
class RefuseRequestController extends ChangeNotifier {
  RefuseRequestController(
    this._repo,
    this._connectivity, {
    required this.requestId,
    this._refusedAt,
  }) {
    _connectivity.addListener(_emit);
  }

  final OfficeOffersRepository _repo;
  final AppConnectivity _connectivity;
  final String requestId;

  bool _disposed = false;
  DateTime? _refusedAt;
  bool _refused = false;
  bool _allowed = true;
  RefusePhase _phase = RefusePhase.idle;
  RefuseError? _error;

  /// "Recusado" (com a data, se o servidor a deu).
  bool get refused => _refused || _refusedAt != null;
  DateTime? get refusedAt => _refusedAt;
  RefusePhase get phase => _phase;
  RefuseError? get error => _error;
  bool get online => _connectivity.online;

  /// O bloco "Recusar o pedido" existe.
  bool get showRefuse => !refused && _allowed;

  /// "Recusar o pedido" ativo (offline: desativado com a razão).
  bool get canRefuse =>
      showRefuse && _connectivity.online && _phase == RefusePhase.idle;

  /// Lê se o pedido já foi recusado (`get_request_refusals`). Uma falha
  /// deixa o bloco como está (o servidor revalida ao recusar).
  Future<void> start() async {
    try {
      final r = await _repo.refusals([requestId]);
      _connectivity.reportReachable();
      if (r.containsKey(requestId)) {
        _refused = true;
        _refusedAt = r[requestId];
      }
    } on OfferFailure catch (f) {
      if (f.kind == OfferFailureKind.network) {
        _connectivity.reportNetworkFailure();
      }
    }
    _emit();
  }

  bool openRefuse() {
    if (!canRefuse) return false;
    _error = null;
    _phase = RefusePhase.confirming;
    _emit();
    return true;
  }

  /// "Cancelar" (nunca enquanto recusa).
  void dismissRefuse() {
    if (_phase != RefusePhase.confirming) return;
    _phase = RefusePhase.idle;
    _error = null;
    _emit();
  }

  /// "Recusar o pedido" dentro da confirmação. `true` = recusado.
  Future<bool> confirmRefuse() async {
    if (_phase != RefusePhase.confirming) return false;
    if (!_connectivity.online) {
      _error = RefuseError.failed;
      _emit();
      return false;
    }
    _phase = RefusePhase.refusing;
    _error = null;
    _emit();
    try {
      final r = await _repo.refuse(requestId);
      _connectivity.reportReachable();
      _refused = true;
      _refusedAt = r.refusedAt;
      _phase = RefusePhase.idle;
      _emit();
      return true;
    } on OfferFailure catch (f) {
      if (f.kind == OfferFailureKind.network) {
        _connectivity.reportNetworkFailure();
      }
      switch (f.kind) {
        case OfferFailureKind.requestClosed ||
            OfferFailureKind.premiumConfirmed ||
            OfferFailureKind.requestNotFound ||
            OfferFailureKind.invalidInput ||
            OfferFailureKind.notAuthorized:
          _allowed = false;
          _phase = RefusePhase.idle;
          _error = RefuseError.notAllowed;
        default:
          _phase = RefusePhase.confirming;
          _error = RefuseError.failed;
      }
      _emit();
      return false;
    }
  }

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
