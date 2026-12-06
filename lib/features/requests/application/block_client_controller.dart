import 'package:flutter/foundation.dart';

import '../../../app/connectivity.dart';
import '../domain/offer_models.dart';
import '../domain/offers_repository.dart';

/// "Bloquear este cliente" e a confirmação.
enum BlockPhase {
  idle,

  /// `ConfirmSheet` "Bloquear quem publicou este pedido?" aberta.
  confirming,

  /// "A bloquear…" com "Cancelar" desativado.
  blocking,
}

/// Erro dentro da confirmação.
enum BlockError {
  /// "Não foi possível bloquear. Nada foi alterado. Tente de novo."
  failed,

  /// O pedido já não está visível ao escritório: o ecrã passa a "Este
  /// pedido já não está disponível" (sem distinguir).
  unavailable,
}

/// "Bloquear este cliente" no resumo de um pedido público (006b, ecrã 13):
/// sem saber quem é; idempotente. Depois de bloquear, o resumo passa a
/// "Este pedido já não está disponível" com o apoio "Bloqueou quem publicou
/// este pedido. Pode desbloquear em Clientes." ([blocked]).
class BlockClientController extends ChangeNotifier {
  BlockClientController(
    this._repo,
    this._connectivity, {
    required this.publicRequestId,
  }) {
    _connectivity.addListener(_emit);
  }

  final OfficeOffersRepository _repo;
  final AppConnectivity _connectivity;
  final String publicRequestId;

  bool _disposed = false;
  BlockPhase _phase = BlockPhase.idle;
  BlockError? _error;
  PublicRequestBlock? _blocked;

  BlockPhase get phase => _phase;
  BlockError? get error => _error;

  /// Bloqueado, confirmado pelo servidor (referência e tipo; nunca quem).
  PublicRequestBlock? get blocked => _blocked;
  bool get online => _connectivity.online;

  /// "Bloquear este cliente" ativo (offline: desativado com a razão).
  bool get canBlock =>
      _blocked == null && _connectivity.online && _phase == BlockPhase.idle;

  bool openBlock() {
    if (!canBlock) return false;
    _error = null;
    _phase = BlockPhase.confirming;
    _emit();
    return true;
  }

  /// "Cancelar" (nunca enquanto bloqueia).
  void dismissBlock() {
    if (_phase != BlockPhase.confirming) return;
    _phase = BlockPhase.idle;
    _error = null;
    _emit();
  }

  /// "Bloquear" dentro da confirmação. `true` = bloqueado.
  Future<bool> confirmBlock() async {
    if (_phase != BlockPhase.confirming) return false;
    if (!_connectivity.online) {
      _error = BlockError.failed;
      _emit();
      return false;
    }
    _phase = BlockPhase.blocking;
    _error = null;
    _emit();
    try {
      _blocked = await _repo.block(publicRequestId);
      _connectivity.reportReachable();
      _phase = BlockPhase.idle;
      _emit();
      return true;
    } on OfferFailure catch (f) {
      if (f.kind == OfferFailureKind.network) {
        _connectivity.reportNetworkFailure();
      }
      if (f.kind == OfferFailureKind.requestNotFound ||
          f.kind == OfferFailureKind.notAuthorized) {
        _phase = BlockPhase.idle;
        _error = BlockError.unavailable;
      } else {
        _phase = BlockPhase.confirming;
        _error = BlockError.failed;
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
