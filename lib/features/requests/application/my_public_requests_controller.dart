import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../../app/connectivity.dart';
import '../domain/public_request_models.dart';
import '../domain/public_requests_repository.dart';
import 'requests_load.dart';

export 'requests_load.dart';

/// Secção "Pedidos públicos" de "Os meus pedidos" (006a, ecrã 6): os
/// pedidos públicos do cliente, mais recentes primeiro, com "Mostrar mais".
/// Sem pedidos públicos a secção não aparece ([isEmpty]).
class MyPublicRequestsController extends ChangeNotifier {
  MyPublicRequestsController(
    this._repo,
    this._connectivity, {
    this.pageSize = 25,
  }) {
    _wasOnline = _connectivity.online;
    _connectivity.addListener(_onConnectivity);
  }

  final PublicRequestsRepository _repo;
  final AppConnectivity _connectivity;
  final int pageSize;

  bool _disposed = false;
  late bool _wasOnline;

  RequestsLoad _load = RequestsLoad.loading;
  List<MyPublicRequest> _items = const [];
  int _total = 0;
  int _ongoing = 0;
  bool _loadingMore = false;
  bool _moreFailed = false;

  RequestsLoad get load => _load;
  List<MyPublicRequest> get items => _items;

  /// "Pedidos públicos · {n}".
  int get totalCount => _total;

  /// Em curso (à espera de ofertas).
  int get ongoingCount => _ongoing;

  bool get isEmpty => _load == RequestsLoad.ready && _items.isEmpty;
  bool get hasMore => _items.length < _total;
  bool get loadingMore => _loadingMore;

  /// "Mostrar mais" falhou (fica o que já estava).
  bool get moreFailed => _moreFailed;

  /// "Mostrar mais" ativo.
  bool get canLoadMore => hasMore && !_loadingMore && _connectivity.online;

  Future<void> start() => reload();

  /// Lê a primeira página (de novo).
  Future<void> reload() async {
    if (_items.isEmpty) {
      _load = RequestsLoad.loading;
      _emit();
    }
    try {
      final page = await _repo.mine(limit: pageSize);
      _connectivity.reportReachable();
      _items = page.items;
      _total = page.totalCount;
      _ongoing = page.ongoingCount;
      _moreFailed = false;
      _load = RequestsLoad.ready;
    } on PublicRequestFailure catch (f) {
      _report(f);
      if (_items.isEmpty) _load = RequestsLoad.error;
    }
    _emit();
  }

  /// "Mostrar mais".
  Future<void> loadMore() async {
    if (!canLoadMore) return;
    _loadingMore = true;
    _moreFailed = false;
    _emit();
    try {
      final page = await _repo.mine(limit: pageSize, offset: _items.length);
      _connectivity.reportReachable();
      final seen = {for (final r in _items) r.id};
      _items = [
        ..._items,
        for (final r in page.items)
          if (!seen.contains(r.id)) r,
      ];
      if (page.items.isNotEmpty) {
        _total = page.totalCount;
        _ongoing = page.ongoingCount;
      } else {
        _total = _items.length;
      }
    } on PublicRequestFailure catch (f) {
      _report(f);
      _moreFailed = true;
    }
    _loadingMore = false;
    _emit();
  }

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
