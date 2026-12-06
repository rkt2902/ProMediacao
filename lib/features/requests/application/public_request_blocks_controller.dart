import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../../app/connectivity.dart';
import '../domain/offer_models.dart';
import '../domain/offers_repository.dart';

/// Carga de "Bloqueados por pedido público".
enum BlocksLoad {
  /// Skeleton.
  loading,

  ready,

  /// "Não foi possível carregar. Tente de novo."
  error,
}

/// Estado de uma linha.
enum BlockRowState {
  /// "Desbloquear".
  blocked,

  /// "A desbloquear…".
  unblocking,

  /// "Desbloqueado" no sítio até fechar a folha.
  unblocked,

  /// "Não foi possível desbloquear. Tente de novo."
  failed,
}

/// "Bloqueados por pedido público" (006b, ecrã 17): a lista do escritório
/// (referência e tipo; nunca quem) e "Desbloquear" sem confirmação, linha a
/// linha. A contagem serve a linha do grupo da conta em Clientes (só com
/// 1+).
class PublicRequestBlocksController extends ChangeNotifier {
  PublicRequestBlocksController(this._repo, this._connectivity) {
    _wasOnline = _connectivity.online;
    _connectivity.addListener(_onConnectivity);
  }

  final OfficeOffersRepository _repo;
  final AppConnectivity _connectivity;

  bool _disposed = false;
  late bool _wasOnline;

  BlocksLoad _load = BlocksLoad.loading;
  List<PublicRequestBlock> _items = const [];
  final Map<String, BlockRowState> _rows = {};

  BlocksLoad get load => _load;

  /// Mais recentes primeiro (ficam as desbloqueadas até fechar).
  List<PublicRequestBlock> get items => _items;
  bool get online => _connectivity.online;

  /// Bloqueios ainda ativos (a linha da conta só aparece com 1+).
  int get activeCount =>
      _items.where((b) => stateOf(b.blockId) != BlockRowState.unblocked).length;

  BlockRowState stateOf(String blockId) =>
      _rows[blockId] ?? BlockRowState.blocked;

  /// "Desbloquear" ativo (offline: desativado com a razão).
  bool canUnblock(String blockId) {
    final s = stateOf(blockId);
    return _connectivity.online &&
        (s == BlockRowState.blocked || s == BlockRowState.failed);
  }

  Future<void> start() => reload();

  Future<void> reload() async {
    _load = BlocksLoad.loading;
    _emit();
    try {
      _items = await _repo.blocks();
      _rows.clear();
      _connectivity.reportReachable();
      _load = BlocksLoad.ready;
    } on OfferFailure catch (f) {
      _report(f);
      _load = BlocksLoad.error;
    }
    _emit();
  }

  /// "Desbloquear" (sem confirmação; idempotente). Um toque enquanto
  /// desbloqueia não faz nada.
  Future<bool> unblock(String blockId) async {
    if (!canUnblock(blockId)) return false;
    _rows[blockId] = BlockRowState.unblocking;
    _emit();
    try {
      await _repo.unblock(blockId);
      _connectivity.reportReachable();
      _rows[blockId] = BlockRowState.unblocked;
      _emit();
      return true;
    } on OfferFailure catch (f) {
      _report(f);
      // Já não existe: o resultado é o mesmo.
      _rows[blockId] = f.kind == OfferFailureKind.blockNotFound
          ? BlockRowState.unblocked
          : BlockRowState.failed;
      _emit();
      return _rows[blockId] == BlockRowState.unblocked;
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
    if (back && _load == BlocksLoad.error) {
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
