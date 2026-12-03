import 'package:flutter/foundation.dart';

import '../../../app/connectivity.dart';
import '../domain/client_request_models.dart';
import '../domain/client_requests_repository.dart';
import '../domain/request_models.dart';
import '../domain/requests_repository.dart';
import '../domain/response_models.dart';
import '../domain/responses_repository.dart';
import 'requests_load.dart';

/// Uma linha de "Os meus pedidos": um pedido solto, ou (005a, spec 5.4) os
/// pedidos do mesmo envio e tipo a 2+ escritórios numa só linha.
class MyRequestEntry {
  const MyRequestEntry.single(MyRequest this.request) : group = null;
  const MyRequestEntry.group(MyRequestGroup this.group) : request = null;

  /// Linha solta (abre `AppRoutes.clientRequest(id)`).
  final MyRequest? request;

  /// Linha agrupada (abre `AppRoutes.clientRequestGroup(batchId, typeCode)`).
  final MyRequestGroup? group;

  bool get isGroup => group != null;

  /// Vai para "Com o acesso retirado" (no grupo: todos os escritórios).
  bool get accessWithdrawn => request?.accessWithdrawn ?? group!.allWithdrawn;

  /// Chave estável (para widgets).
  String get key => request?.id ?? '${group!.batchId}|${group!.typeCode}';
}

/// "Os meus pedidos" do cliente (US 4.2 e 4.3): paginada em 25, por grupos
/// "Em curso" e "Com o acesso retirado". Só leitura. Com [responses] (003),
/// lê também o progresso de cada página ("3 de 6 itens respondidos"). Com
/// [clientRequests] (005a), junta os pedidos do mesmo envio e tipo em
/// [entries] (um grupo partido entre páginas é completado com
/// `get_client_request_batch`).
class MyRequestsController extends ChangeNotifier {
  MyRequestsController(
    this._repo,
    this._connectivity, {
    this.pageSize = 25,
    this._responses,
    this._clientRequests,
  });

  final RequestsRepository _repo;
  final AppConnectivity _connectivity;
  final int pageSize;
  final ResponsesRepository? _responses;
  final ClientRequestsRepository? _clientRequests;

  /// Ligação ao envio, por pedido (005a).
  final Map<String, MyRequestBatchLink> _links = {};
  final Set<String> _linksAsked = {};

  /// Linhas de grupos que não estavam todos nas páginas lidas.
  final Map<String, List<ClientRequestBatchRow>> _groupRows = {};
  Map<String, RequestProgress> _progress = const {};

  /// Progresso do pedido (003); `null` enquanto não chegou ou se falhou.
  RequestProgress? progressFor(String requestId) => _progress[requestId];

  RequestsLoad _load = RequestsLoad.loading;
  List<MyRequest> _items = const [];
  int? _total;
  int? _open;
  bool _hasMore = false;
  bool _loadingMore = false;
  bool _loadMoreFailed = false;
  bool _disposed = false;

  RequestsLoad get load => _load;

  /// Todos os carregados, mais recentes primeiro.
  List<MyRequest> get items => _items;

  /// Grupo "Em curso" (acesso não retirado).
  List<MyRequest> get active => [
    for (final r in _items)
      if (!r.accessWithdrawn) r,
  ];

  /// Grupo "Com o acesso retirado".
  List<MyRequest> get withdrawn => [
    for (final r in _items)
      if (r.accessWithdrawn) r,
  ];

  /// Linhas do ecrã, mais recentes primeiro, com os envios a vários
  /// escritórios agrupados por tipo (sem [clientRequests], ou se a leitura
  /// dos envios falhar, todas soltas).
  List<MyRequestEntry> get entries {
    final byKey = <String, List<MyRequest>>{};
    for (final r in _items) {
      final link = _links[r.id];
      if (link != null && link.groupOfficeCount >= 2) {
        byKey.putIfAbsent(link.groupKey, () => []).add(r);
      }
    }
    final out = <MyRequestEntry>[];
    final emitted = <String>{};
    for (final r in _items) {
      final link = _links[r.id];
      if (link == null || link.groupOfficeCount < 2) {
        out.add(MyRequestEntry.single(r));
        continue;
      }
      if (!emitted.add(link.groupKey)) continue;
      final loaded = byKey[link.groupKey]!;
      final rows = _groupRows[link.groupKey];
      final members =
          [
            if (loaded.length < link.groupOfficeCount && rows != null)
              for (final row in rows) ClientRequestGroupMember.fromBatchRow(row)
            else
              for (final m in loaded) ClientRequestGroupMember.fromMyRequest(m),
          ]..sort(
            (a, b) => a.officeName.toLowerCase().compareTo(
              b.officeName.toLowerCase(),
            ),
          );
      out.add(
        MyRequestEntry.group(
          MyRequestGroup(
            batchId: link.batchId,
            typeCode: link.typeCode,
            typeName: r.typeName,
            createdAt: link.batchCreatedAt,
            officeCount: link.groupOfficeCount,
            members: List.unmodifiable(members),
          ),
        ),
      );
    }
    return out;
  }

  /// [entries] do grupo "Em curso".
  List<MyRequestEntry> get activeEntries => [
    for (final e in entries)
      if (!e.accessWithdrawn) e,
  ];

  /// [entries] do grupo "Com o acesso retirado".
  List<MyRequestEntry> get withdrawnEntries => [
    for (final e in entries)
      if (e.accessWithdrawn) e,
  ];

  /// Ligação do pedido ao envio do cliente (005a), se houver.
  MyRequestBatchLink? batchLinkFor(String requestId) => _links[requestId];

  /// "Tem {n} pedidos em curso." (em curso e com acesso).
  int get openCount =>
      _open ?? _items.where((r) => r.stage.isOpen && !r.accessWithdrawn).length;

  int get totalCount => _total ?? _items.length;

  /// "Ainda não tem pedidos."
  bool get isEmpty => _load == RequestsLoad.ready && _items.isEmpty;
  bool get hasMore => _hasMore;
  bool get loadingMore => _loadingMore;
  bool get loadMoreFailed => _loadMoreFailed;

  /// Primeira carga (ou "Tentar de novo"). Ao voltar a carregar com
  /// pedidos no ecrã, falhar não os apaga.
  Future<void> start() async {
    final hadItems = _items.isNotEmpty;
    if (!hadItems) {
      _load = RequestsLoad.loading;
      _emit();
    }
    try {
      final page = await _repo.myRequests(limit: pageSize + 1, offset: 0);
      _connectivity.reportReachable();
      _hasMore = page.items.length > pageSize;
      _items = _hasMore ? page.items.sublist(0, pageSize) : page.items;
      _total = page.totalCount;
      _open = page.openCount;
      _loadMoreFailed = false;
      _load = RequestsLoad.ready;
    } on RequestFailure catch (f) {
      _report(f);
      if (!hadItems) _load = RequestsLoad.error;
    }
    _emit();
    if (_load == RequestsLoad.ready) {
      _groupRows.clear();
      await Future.wait([_loadProgress(_items), _loadGroups(_items)]);
    }
  }

  /// Envios dos pedidos da cliente (005a) e grupos partidos entre páginas.
  /// Falhar não impede a lista (as linhas ficam soltas).
  Future<void> _loadGroups(List<MyRequest> page) async {
    final repo = _clientRequests;
    if (repo == null) return;
    final ask = [
      for (final r in page)
        if (r.origin == RequestOrigin.cliente && !_linksAsked.contains(r.id))
          r.id,
    ];
    try {
      if (ask.isNotEmpty) {
        final links = await repo.myRequestBatches(ask);
        _linksAsked.addAll(ask);
        _links.addAll(links);
      }
      final counts = <String, int>{};
      final groups = <String, MyRequestBatchLink>{};
      for (final r in _items) {
        final link = _links[r.id];
        if (link == null || link.groupOfficeCount < 2) continue;
        counts[link.groupKey] = (counts[link.groupKey] ?? 0) + 1;
        groups[link.groupKey] = link;
      }
      final missing = [
        for (final e in groups.entries)
          if (counts[e.key]! < e.value.groupOfficeCount &&
              !_groupRows.containsKey(e.key))
            e.value,
      ];
      _emit();
      await Future.wait([
        for (final link in missing)
          repo
              .batch(link.batchId, typeCode: link.typeCode)
              .then((rows) => _groupRows[link.groupKey] = rows)
              .then<void>((_) {}, onError: (Object _) {}),
      ]);
      _emit();
    } on ClientRequestFailure catch (f) {
      if (f.kind == ClientRequestFailureKind.network) {
        _connectivity.reportNetworkFailure();
      }
    }
  }

  /// Progresso dos pedidos da página. Falhar não impede a lista (as linhas
  /// ficam sem "n de N").
  Future<void> _loadProgress(List<MyRequest> page) async {
    final repo = _responses;
    if (repo == null || page.isEmpty) return;
    try {
      final p = await repo.progress([for (final r in page) r.id]);
      _progress = {..._progress, ...p};
      _emit();
    } on ResponseFailure catch (f) {
      if (f.kind == ResponseFailureKind.network) {
        _connectivity.reportNetworkFailure();
      }
    }
  }

  Future<void> loadMore() async {
    if (_loadingMore || !_hasMore) return;
    _loadingMore = true;
    _loadMoreFailed = false;
    _emit();
    try {
      final page = await _repo.myRequests(
        limit: pageSize + 1,
        offset: _items.length,
      );
      _connectivity.reportReachable();
      final more = page.items.length > pageSize;
      final known = {for (final r in _items) r.id};
      _items = [
        ..._items,
        for (final r in (more ? page.items.sublist(0, pageSize) : page.items))
          if (!known.contains(r.id)) r,
      ];
      _hasMore = more;
      _total = page.totalCount ?? _total;
      _open = page.openCount ?? _open;
      _loadingMore = false;
      _emit();
      await Future.wait([
        _loadProgress([
          for (final r in _items)
            if (!_progress.containsKey(r.id)) r,
        ]),
        _loadGroups(_items),
      ]);
      return;
    } on RequestFailure catch (f) {
      _report(f);
      _loadMoreFailed = true;
    }
    _loadingMore = false;
    _emit();
  }

  void _report(RequestFailure f) {
    if (f.kind == RequestFailureKind.network) {
      _connectivity.reportNetworkFailure();
    }
  }

  void _emit() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
