import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../../app/connectivity.dart';
import '../domain/office_stats_models.dart';
import '../domain/offer_models.dart';
import '../domain/offers_repository.dart';

/// Carga do estado de bloqueio da ficha.
enum ClientBlockLoad { loading, ready, error }

/// Fase de "Bloquear cliente" e "Desbloquear".
enum ClientBlockPhase {
  idle,

  /// `ConfirmSheet` "Bloquear {nome}?" aberta.
  confirming,

  /// "A bloquear…" com "Cancelar" desativado.
  blocking,

  /// "A desbloquear…" no botão (sem confirmação).
  unblocking,
}

/// Erro de uma ação.
enum ClientBlockError {
  /// "Não foi possível bloquear. Nada foi alterado. Tente de novo." (dentro
  /// da confirmação).
  blockFailed,

  /// "Não foi possível desbloquear. Tente de novo." (no bloco).
  unblockFailed,

  /// Sem concessão com este escritório: o bloco deixa de se mostrar.
  noGrant,
}

/// "Bloquear cliente" na ficha (006c, ecrã 20). O bloqueio só vale para os
/// pedidos públicos que a pessoa publicar a partir de agora; os pedidos em
/// curso e o acesso aos dados mantêm-se. Nunca mostra o bloqueio feito pelo
/// resumo (6.2).
class ClientBlockController extends ChangeNotifier {
  ClientBlockController(
    this._repo,
    this._connectivity, {
    required this.clientId,
  }) {
    _wasOnline = _connectivity.online;
    _connectivity.addListener(_onConnectivity);
  }

  final OfficeOffersRepository _repo;
  final AppConnectivity _connectivity;
  final String clientId;

  bool _disposed = false;
  late bool _wasOnline;

  ClientBlockLoad _load = ClientBlockLoad.loading;
  ClientBlockPhase _phase = ClientBlockPhase.idle;
  ClientBlockError? _error;
  ClientBlock? _state;

  /// `true` quando o servidor devolveu o estado (sem concessão: 0 linhas e o
  /// bloco não se mostra).
  bool _hasGrant = true;
  bool _changed = false;

  ClientBlockLoad get load => _load;
  ClientBlockPhase get phase => _phase;
  ClientBlockError? get error => _error;
  bool get online => _connectivity.online;

  /// Acabou de mudar nesta sessão (fundo `realce` que desvanece, uma vez).
  bool get justChanged => _changed;

  /// O bloco só existe com concessão e com o estado conhecido.
  bool get visible =>
      _load == ClientBlockLoad.ready &&
      _hasGrant &&
      _error != ClientBlockError.noGrant;
  bool get blocked => _state?.blocked ?? false;

  /// Quando foi bloqueado (pela ficha).
  DateTime? get blockedAt => blocked ? _state?.at : null;

  /// "Bloquear cliente" / "Desbloquear" ativos.
  bool get canAct =>
      visible && _connectivity.online && _phase == ClientBlockPhase.idle;

  Future<void> start() async {
    _load = ClientBlockLoad.loading;
    _emit();
    try {
      final s = await _repo.clientBlock(clientId);
      _connectivity.reportReachable();
      _hasGrant = s != null;
      _state = s;
      _load = ClientBlockLoad.ready;
    } on OfferFailure catch (f) {
      _report(f);
      _load = ClientBlockLoad.error;
    }
    _emit();
  }

  bool openBlock() {
    if (!canAct || blocked) return false;
    _error = null;
    _phase = ClientBlockPhase.confirming;
    _emit();
    return true;
  }

  /// "Cancelar" (nunca enquanto bloqueia).
  void dismissBlock() {
    if (_phase != ClientBlockPhase.confirming) return;
    _phase = ClientBlockPhase.idle;
    _error = null;
    _emit();
  }

  /// "Bloquear" dentro da confirmação. `true` = bloqueado.
  Future<bool> confirmBlock() async {
    if (_phase != ClientBlockPhase.confirming) return false;
    if (!_connectivity.online) {
      _error = ClientBlockError.blockFailed;
      _emit();
      return false;
    }
    _phase = ClientBlockPhase.blocking;
    _error = null;
    _emit();
    try {
      _state = await _repo.blockClient(clientId);
      _connectivity.reportReachable();
      _changed = true;
      _phase = ClientBlockPhase.idle;
      _emit();
      return _state?.blocked ?? false;
    } on OfferFailure catch (f) {
      _report(f);
      if (f.kind == OfferFailureKind.clientNotFound ||
          f.kind == OfferFailureKind.notAuthorized) {
        _phase = ClientBlockPhase.idle;
        _error = ClientBlockError.noGrant;
      } else {
        _phase = ClientBlockPhase.confirming;
        _error = ClientBlockError.blockFailed;
      }
      _emit();
      return false;
    }
  }

  /// "Desbloquear": imediato, sem confirmação (desfazer não tem
  /// consequências para ninguém; fica auditado).
  Future<bool> unblock() async {
    if (!canAct || !blocked) return false;
    _phase = ClientBlockPhase.unblocking;
    _error = null;
    _emit();
    try {
      _state = await _repo.unblockClient(clientId);
      _connectivity.reportReachable();
      _changed = true;
      _phase = ClientBlockPhase.idle;
      _emit();
      return true;
    } on OfferFailure catch (f) {
      _report(f);
      _phase = ClientBlockPhase.idle;
      _error = f.kind == OfferFailureKind.clientNotFound
          ? ClientBlockError.noGrant
          : ClientBlockError.unblockFailed;
      _emit();
      return false;
    }
  }

  void _report(OfferFailure f) {
    if (f.kind == OfferFailureKind.network) {
      _connectivity.reportNetworkFailure();
    }
  }

  void _onConnectivity() {
    final online = _connectivity.online;
    final back = online && !_wasOnline;
    _wasOnline = online;
    if (back && _load == ClientBlockLoad.error) {
      unawaited(start());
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
