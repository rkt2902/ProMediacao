import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../../app/connectivity.dart';
import '../../auth/application/session_controller.dart';
import '../domain/account_deletion_models.dart';
import '../domain/account_deletion_repository.dart';
import 'account_deletion_handoff.dart';

enum GraceLoad {
  /// O ecrã só abre com o estado do servidor: até lá, papel vazio.
  loading,
  ready,
  error,
}

/// Estado do ecrã da carência (007a, ecrã 3). Só o servidor diz a data e o
/// estado do email; cancelar só muda alguma coisa depois de o servidor
/// confirmar.
///
/// Ordem depois de "Cancelar o apagamento": resposta do servidor -> aviso
/// "Apagamento cancelado." no [AccountDeletionHandoff] ->
/// `session.clearDeletionPending()` (o router leva a "Com quem partilho",
/// que lê o aviso).
class GraceController extends ChangeNotifier {
  GraceController(
    this._repo,
    this._connectivity,
    this._session,
    this._handoff,
  ) {
    _arrival = _handoff.takeArrival();
    _wasOnline = _connectivity.online;
    _connectivity.addListener(_onConnectivity);
  }

  final AccountDeletionRepository _repo;
  final AppConnectivity _connectivity;
  final SessionController _session;
  final AccountDeletionHandoff _handoff;
  bool _disposed = false;
  late bool _wasOnline;

  GraceLoad _load = GraceLoad.loading;
  AccountDeletion? _deletion;
  GraceArrival? _arrival;

  GraceLoad get load => _load;
  AccountDeletion? get deletion => _deletion;
  bool get online => _connectivity.online;

  /// Aviso de chegada ("Apagamento pedido." ou "O apagamento já tinha sido
  /// pedido."). Sai na próxima ação do utilizador, nunca por tempo.
  GraceArrival? get arrival => _arrival;

  /// "Não conseguimos enviar o email com o link para cancelar."
  bool get emailFailed =>
      _deletion?.emailStatus == DeletionEmailStatus.failed;

  Future<void> start() async {
    _load = GraceLoad.loading;
    _emit();
    try {
      final d = await _repo.mine();
      _connectivity.reportReachable();
      if (d == null) {
        // Já não está em apagamento (cancelado noutro aparelho).
        _deletion = null;
        await _session.clearDeletionPending();
        return;
      }
      _deletion = d;
      _load = GraceLoad.ready;
      unawaited(_session.rememberDeletion(d.scheduledFor));
    } on AccountDeletionFailure catch (f) {
      if (f.kind == AccountDeletionFailureKind.network) {
        _connectivity.reportNetworkFailure();
      }
      _load = GraceLoad.error;
    }
    _emit();
  }

  Future<void> retry() => start();

  bool _cancelling = false;
  bool _cancelError = false;

  bool get cancelling => _cancelling;

  /// "Não foi possível cancelar. A conta continua marcada para apagar.
  /// Tente de novo."
  bool get cancelError => _cancelError;

  /// "Cancelar o apagamento". Um toque enquanto cancela não faz nada.
  Future<void> cancel() async {
    if (_cancelling || !online || _load != GraceLoad.ready) return;
    _arrival = null;
    _cancelling = true;
    _cancelError = false;
    _emit();
    try {
      await _repo.cancel();
      _connectivity.reportReachable();
      _handoff.putCancelled();
      await _session.clearDeletionPending();
    } on AccountDeletionFailure catch (f) {
      switch (f.kind) {
        case AccountDeletionFailureKind.notFound:
          // Não há pedido para cancelar: a conta já está normal.
          await _session.clearDeletionPending();
        case AccountDeletionFailureKind.network:
          _connectivity.reportNetworkFailure();
          _cancelError = true;
        default:
          _cancelError = true;
      }
    }
    _cancelling = false;
    _emit();
  }

  void _onConnectivity() {
    final online = _connectivity.online;
    final back = online && !_wasOnline;
    _wasOnline = online;
    if (back && _load == GraceLoad.error) {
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
