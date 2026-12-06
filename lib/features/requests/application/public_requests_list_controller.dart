import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../../app/connectivity.dart';
import '../domain/offer_models.dart';
import '../domain/offers_repository.dart';
import '../domain/public_request_models.dart';
import '../domain/public_requests_repository.dart';

/// Carga da lista "Pedidos públicos" do mediador.
enum PublicListLoad {
  /// Skeleton na tabela (filtros visíveis quando já se conhecem).
  loading,

  /// Com linhas, vazia ("Sem pedidos públicos nos seus tipos e
  /// distritos.") ou com o limite de leitura ([PublicRequestsListController.readLimited]).
  ready,

  /// "Não foi possível carregar os pedidos públicos. Tente de novo." +
  /// "Tentar de novo".
  error,

  /// Sem adesão: "Ainda não recebe pedidos públicos." + "Receber pedidos
  /// públicos".
  notEnabled,
}

/// Uma opção de filtro (código e nome).
class PublicListFilterOption {
  const PublicListFilterOption(this.code, this.label);

  final String code;
  final String label;
}

/// Estado da lista "Pedidos públicos" (006a, ecrã 8): filtros Tipo e
/// Distrito (nulo = "Todos"), do mais recente, 25 de cada vez com "Mostrar
/// mais". Cada resumo devolvido conta para o limite por hora do escritório:
/// a lista só lê quando é preciso (abrir, mudar filtro, "Mostrar mais",
/// "Tentar de novo").
class PublicRequestsListController extends ChangeNotifier {
  PublicRequestsListController(
    this._repo,
    this._connectivity, {
    this.pageSize = 25,
    DateTime Function()? now,
    this._offers,
  }) : _now = now ?? DateTime.now {
    _wasOnline = _connectivity.online;
    _connectivity.addListener(_onConnectivity);
  }

  final OfficePublicRequestsRepository _repo;
  final AppConnectivity _connectivity;
  final int pageSize;
  final DateTime Function() _now;

  /// 006b: "inclui a sua" na coluna Ofertas (`my_office_offer_ids`).
  final OfficeOffersRepository? _offers;
  Map<String, String> _ownOffers = const {};

  /// O escritório já deu oferta neste pedido ("1 de 3 · inclui a sua").
  bool includesOwnOffer(String publicRequestId) =>
      _ownOffers.containsKey(publicRequestId);

  /// Pede as ofertas do escritório para [ids] (falha: sem a marca).
  Future<void> _loadOwnOffers(List<String> ids, {bool replace = false}) async {
    final offers = _offers;
    if (offers == null || ids.isEmpty) {
      if (replace) _ownOffers = const {};
      return;
    }
    try {
      final found = await offers.myOfferIds(ids);
      _ownOffers = {if (!replace) ..._ownOffers, ...found};
    } on OfferFailure catch (f) {
      if (f.kind == OfferFailureKind.network) {
        _connectivity.reportNetworkFailure();
      }
    }
  }

  bool _disposed = false;
  late bool _wasOnline;

  PublicListLoad _load = PublicListLoad.loading;
  OfficePublicSettings? _settings;
  Map<String, String> _typeNames = const {};
  Map<String, String> _districtNames = const {};
  List<MediatorPublicRequest> _items = const [];
  int _total = 0;
  bool _loadingMore = false;
  bool _moreFailed = false;
  bool _readLimited = false;
  DateTime? _retryAt;
  DateTime? _loadedAt;
  String? _type;
  String? _district;

  PublicListLoad get load => _load;

  /// A adesão (cabeça: "{tipos} · {distritos}").
  OfficePublicSettings? get settings => _settings;

  List<MediatorPublicRequest> get items => _items;

  /// "A mostrar {items.length} de {totalCount}".
  int get totalCount => _total;

  bool get isEmpty =>
      _load == PublicListLoad.ready && _items.isEmpty && !_readLimited;
  bool get hasMore => _items.length < _total;
  bool get loadingMore => _loadingMore;
  bool get moreFailed => _moreFailed;

  /// "Mostrar mais" ativo (offline: "Sem ligação. Pode mostrar mais quando a
  /// ligação voltar.").
  bool get canLoadMore =>
      hasMore && !_loadingMore && !_readLimited && _connectivity.online;

  /// "Atingiu o limite de consultas. Tente daqui a pouco." (o que já estava
  /// lido fica à vista).
  bool get readLimited => _readLimited;
  DateTime? get retryAt => _retryAt;

  /// "Está a ver a lista carregada às {hora}; pode não estar atualizada."
  DateTime? get loadedAt => _loadedAt;
  bool get online => _connectivity.online;

  /// Filtro Tipo (nulo = "Todos").
  String? get typeFilter => _type;

  /// Filtro Distrito (nulo = "Todos").
  String? get districtFilter => _district;

  /// Os tipos da adesão, pela ordem do catálogo.
  List<PublicListFilterOption> get typeOptions => [
    for (final code in _settings?.typeCodes ?? const <String>[])
      PublicListFilterOption(code, _typeNames[code] ?? code),
  ];

  /// Os distritos da adesão, pela ordem dos distritos.
  List<PublicListFilterOption> get districtOptions => [
    for (final code in _settings?.districts ?? const <String>[])
      PublicListFilterOption(code, _districtNames[code] ?? code),
  ];

  // ---- Ações ----------------------------------------------------------------

  /// Lê a adesão e os nomes dos filtros; com a adesão ligada, a primeira
  /// página.
  Future<void> start() async {
    _load = PublicListLoad.loading;
    _emit();
    try {
      _settings = await _repo.settings();
      _connectivity.reportReachable();
    } on PublicRequestFailure catch (f) {
      _report(f);
      _load = PublicListLoad.error;
      _emit();
      return;
    }
    if (!(_settings?.enabled ?? false)) {
      _load = PublicListLoad.notEnabled;
      _emit();
      return;
    }
    unawaited(_loadNames());
    await reload();
  }

  /// "Tentar de novo".
  Future<void> retry() => _settings == null ? start() : reload();

  /// Lê a primeira página com os filtros atuais.
  Future<void> reload() async {
    _load = PublicListLoad.loading;
    _readLimited = false;
    _retryAt = null;
    _moreFailed = false;
    _emit();
    try {
      final out = await _repo.list(
        typeCode: _type,
        district: _district,
        limit: pageSize,
      );
      _connectivity.reportReachable();
      _loadedAt = _now();
      switch (out) {
        case MediatorPublicRequestsPage(:final items, :final totalCount):
          _items = items;
          _total = items.isEmpty ? 0 : totalCount;
          await _loadOwnOffers([for (final r in items) r.id], replace: true);
        case MediatorPublicReadLimited(:final retryAt):
          _items = const [];
          _total = 0;
          _readLimited = true;
          _retryAt = retryAt;
      }
      _load = PublicListLoad.ready;
    } on PublicRequestFailure catch (f) {
      _report(f);
      _load = PublicListLoad.error;
    }
    _emit();
  }

  void setTypeFilter(String? code) {
    if (code == _type || _load == PublicListLoad.notEnabled) return;
    _type = code;
    unawaited(reload());
  }

  void setDistrictFilter(String? code) {
    if (code == _district || _load == PublicListLoad.notEnabled) return;
    _district = code;
    unawaited(reload());
  }

  /// "Mostrar mais".
  Future<void> loadMore() async {
    if (!canLoadMore) return;
    _loadingMore = true;
    _moreFailed = false;
    _emit();
    try {
      final out = await _repo.list(
        typeCode: _type,
        district: _district,
        limit: pageSize,
        offset: _items.length,
      );
      _connectivity.reportReachable();
      switch (out) {
        case MediatorPublicRequestsPage(:final items, :final totalCount):
          final seen = {for (final r in _items) r.id};
          final added = [
            for (final r in items)
              if (!seen.contains(r.id)) r,
          ];
          _items = [..._items, ...added];
          await _loadOwnOffers([for (final r in added) r.id]);
          _total = items.isEmpty ? _items.length : totalCount;
        case MediatorPublicReadLimited(:final retryAt):
          _readLimited = true;
          _retryAt = retryAt;
      }
    } on PublicRequestFailure catch (f) {
      _report(f);
      _moreFailed = true;
    }
    _loadingMore = false;
    _emit();
  }

  // ---- Auxiliares -----------------------------------------------------------

  /// Nomes dos filtros (sem eles ficam os códigos; não bloqueia a lista).
  Future<void> _loadNames() async {
    try {
      final results = await Future.wait<Object>([
        _repo.catalog(),
        _repo.districts(),
      ]);
      _typeNames = {
        for (final t in results[0] as List<PublicRequestType>) t.code: t.name,
      };
      _districtNames = {
        for (final d in results[1] as List<PublicDistrict>) d.code: d.name,
      };
    } on PublicRequestFailure catch (f) {
      _report(f);
    }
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
    if (back && _load == PublicListLoad.error) {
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
