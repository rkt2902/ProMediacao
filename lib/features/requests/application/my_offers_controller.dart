import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../../app/connectivity.dart';
import '../domain/offer_models.dart';
import '../domain/offers_repository.dart';

/// Carga de "As minhas ofertas".
enum MyOffersLoad {
  /// Skeleton na tabela.
  loading,

  ready,

  /// "Não foi possível carregar as suas ofertas. Tente de novo."
  error,
}

/// "As minhas ofertas" (006b, ecrã 15; 2.ª secção de Pedidos públicos):
/// as ofertas do escritório, das mais recentes, com "Mostrar mais".
class MyOffersController extends ChangeNotifier {
  MyOffersController(this._repo, this._connectivity, {this.pageSize = 25}) {
    _wasOnline = _connectivity.online;
    _connectivity.addListener(_onConnectivity);
  }

  final OfficeOffersRepository _repo;
  final AppConnectivity _connectivity;
  final int pageSize;

  bool _disposed = false;
  late bool _wasOnline;

  MyOffersLoad _load = MyOffersLoad.loading;
  List<OfficeOffer> _items = const [];
  int _total = 0;
  bool _loadingMore = false;
  bool _moreFailed = false;

  MyOffersLoad get load => _load;
  List<OfficeOffer> get items => _items;

  /// "As minhas ofertas · {n}" (atalho na cabeça).
  int get totalCount => _total;

  /// "Ainda não deu ofertas."
  bool get isEmpty => _load == MyOffersLoad.ready && _items.isEmpty;
  bool get hasMore => _items.length < _total;
  bool get loadingMore => _loadingMore;

  /// "Não foi possível carregar mais. Tente de novo."
  bool get moreFailed => _moreFailed;

  /// "Mostrar mais" ativo (offline: desativado).
  bool get canLoadMore => hasMore && !_loadingMore && _connectivity.online;
  bool get online => _connectivity.online;

  Future<void> start() => reload();

  Future<void> reload() async {
    _load = MyOffersLoad.loading;
    _moreFailed = false;
    _emit();
    try {
      final page = await _repo.myOffers(limit: pageSize);
      _connectivity.reportReachable();
      _items = page.items;
      _total = page.items.isEmpty ? 0 : page.totalCount;
      _load = MyOffersLoad.ready;
    } on OfferFailure catch (f) {
      _report(f);
      _load = MyOffersLoad.error;
    }
    _emit();
  }

  Future<void> loadMore() async {
    if (!canLoadMore) return;
    _loadingMore = true;
    _moreFailed = false;
    _emit();
    try {
      final page = await _repo.myOffers(limit: pageSize, offset: _items.length);
      _connectivity.reportReachable();
      final seen = {for (final o in _items) o.offerId};
      _items = [
        ..._items,
        for (final o in page.items)
          if (!seen.contains(o.offerId)) o,
      ];
      _total = page.items.isEmpty ? _items.length : page.totalCount;
    } on OfferFailure catch (f) {
      _report(f);
      _moreFailed = true;
    }
    _loadingMore = false;
    _emit();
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
    if (back && _load == MyOffersLoad.error) {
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
