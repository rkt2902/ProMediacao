import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../../app/connectivity.dart';
import '../../requests/domain/office_stats_models.dart' show StatsPeriod;
import '../domain/admin_models.dart';
import '../domain/admin_public_models.dart';
import '../domain/admin_repository.dart';

/// Carga de uma secção (cada uma falha e tenta de novo no sítio).
enum PublicSectionLoad { loading, ready, error }

/// Fase de "Suspender" e "Reativar".
enum OfficeActionPhase {
  idle,

  /// `ConfirmSheet` aberta.
  confirming,

  /// "A suspender…" / "A reativar…" com "Cancelar" desativado.
  working,
}

/// "Pedidos públicos" do admin (006c, ecrã 21): mercado, escritórios
/// aderentes, limites e tarefa agendada. Só contagens e nomes de
/// escritórios. Vive só enquanto a página existe; nada fica em cache fora
/// dela.
class AdminPublicController extends ChangeNotifier {
  AdminPublicController(
    this._repo, {
    this.onNetworkFailure,
    this.onReachable,
    this.online = _alwaysOnline,
    DateTime Function()? now,
    this.pageSize = 25,
  }) : _now = now ?? DateTime.now;

  static bool _alwaysOnline() => true;

  final AdminRepository _repo;
  final VoidCallback? onNetworkFailure;
  final VoidCallback? onReachable;

  /// Estado da ligação (offline: Suspender, Reativar e filtros desativados).
  final bool Function() online;
  final DateTime Function() _now;
  final int pageSize;

  /// Distritos e regiões do país ("6 de 20 com publicações").
  static const districtTotal = 20;

  bool _disposed = false;
  int _epoch = 0;
  int _officesEpoch = 0;

  StatsPeriod _period = StatsPeriod.days30;
  String? _typeFilter;
  String? _districtFilter;

  bool _forbidden = false;
  PublicSectionLoad _market = PublicSectionLoad.loading;
  PublicOverview? _overview;
  List<PublicBreakdownRow> _rows = const [];
  List<PublicOfficeRow> _readLimited = const [];
  DateTime? _loadedAt;

  PublicSectionLoad _officesLoad = PublicSectionLoad.loading;
  List<PublicOfficeRow> _offices = const [];
  int _officesTotal = 0;
  bool _loadingMore = false;
  bool _moreFailed = false;

  // Suspender / reativar.
  OfficeActionPhase _phase = OfficeActionPhase.idle;
  PublicOfficeRow? _target;
  bool _suspending = true;
  bool _actionFailed = false;
  String? _highlightId;

  StatsPeriod get period => _period;
  String? get typeFilter => _typeFilter;
  String? get districtFilter => _districtFilter;

  /// Sem permissão: a página diz "Esta página não está disponível".
  bool get forbidden => _forbidden;
  PublicSectionLoad get marketLoad => _market;
  PublicOverview? get overview => _overview;
  DateTime? get loadedAt => _loadedAt;
  PublicSectionLoad get officesLoad => _officesLoad;
  List<PublicOfficeRow> get offices => _offices;
  int get officesTotal => _officesTotal;
  bool get hasMoreOffices => _offices.length < _officesTotal;
  bool get loadingMore => _loadingMore;
  bool get moreFailed => _moreFailed;

  /// Escritórios limitados nas consultas no período (com o nome, as vezes e
  /// a última).
  List<PublicOfficeRow> get readLimitedOffices => _readLimited;

  OfficeActionPhase get phase => _phase;
  PublicOfficeRow? get target => _target;
  bool get suspending => _suspending;
  bool get actionFailed => _actionFailed;
  String? get highlightId => _highlightId;

  bool get isOnline => online();

  /// Sem escritórios aderentes.
  bool get empty =>
      _market == PublicSectionLoad.ready &&
      _officesLoad == PublicSectionLoad.ready &&
      _offices.isEmpty &&
      (_overview?.officesAdhering ?? 0) == 0;

  // ---- Intervalo do período --------------------------------------------------

  /// Intervalo mostrado ao lado do período (dias de hoje para trás). Nulo em
  /// "Desde o início".
  ({DateTime since, DateTime until})? get range {
    final n = _now();
    final today = DateTime(n.year, n.month, n.day);
    return switch (_period) {
      StatsPeriod.days7 => (
        since: today.subtract(const Duration(days: 6)),
        until: today,
      ),
      StatsPeriod.days30 => (
        since: today.subtract(const Duration(days: 29)),
        until: today,
      ),
      StatsPeriod.all => null,
    };
  }

  // ---- Mercado (derivado) ----------------------------------------------------

  bool get filtered => _typeFilter != null || _districtFilter != null;

  Iterable<PublicBreakdownRow> get _filteredRows => _rows.where(
    (r) =>
        (_typeFilter == null || r.typeCode == _typeFilter) &&
        (_districtFilter == null || r.district == _districtFilter),
  );

  /// Totais do mercado: os do `overview` sem filtros, ou somados das linhas
  /// filtradas.
  MarketTotals get totals {
    final o = _overview;
    if (o == null) return const MarketTotals();
    return filtered
        ? MarketTotals.ofRows(_filteredRows)
        : MarketTotals.ofOverview(o);
  }

  /// Tipos que aparecem nas linhas (código, nome), por nome.
  List<({String code, String name})> get typeOptions {
    final seen = <String, String>{};
    for (final r in _rows) {
      seen.putIfAbsent(r.typeCode, () => r.typeName);
    }
    return [for (final e in seen.entries) (code: e.key, name: e.value)]
      ..sort((a, b) => a.name.compareTo(b.name));
  }

  List<({String code, String label})> get districtOptions {
    final seen = <String, String>{};
    for (final r in _rows) {
      seen.putIfAbsent(r.district, () => r.districtLabel);
    }
    return [for (final e in seen.entries) (code: e.key, label: e.value)]
      ..sort((a, b) => a.label.compareTo(b.label));
  }

  /// "Por distrito": só os distritos com publicações, do maior para o
  /// menor.
  List<({String label, int published, int offers, int chosen})> get byDistrict {
    final acc =
        <String, ({String label, int published, int offers, int chosen})>{};
    for (final r in _filteredRows) {
      final prev = acc[r.district];
      acc[r.district] = (
        label: r.districtLabel,
        published: (prev?.published ?? 0) + r.published,
        offers: (prev?.offers ?? 0) + r.offers,
        chosen: (prev?.chosen ?? 0) + r.chosen,
      );
    }
    return [
      for (final v in acc.values)
        if (v.published > 0) v,
    ]..sort((a, b) {
      final c = b.published.compareTo(a.published);
      return c != 0 ? c : a.label.compareTo(b.label);
    });
  }

  /// Escritórios assinalados e por suspender.
  List<PublicOfficeRow> get flaggedOffices => [
    for (final o in _offices)
      if (o.flagged && !o.suspended) o,
  ];

  /// "N escritórios assinalados": das linhas carregadas, ou do `overview`
  /// se ainda há por carregar.
  int get flaggedCount =>
      _officesLoad == PublicSectionLoad.ready && !hasMoreOffices
      ? flaggedOffices.length
      : (_overview?.officesFlagged ?? flaggedOffices.length);

  // ---- Carga ------------------------------------------------------------------

  Future<void> start() => _loadAll();

  /// Outro período: recarrega mercado e escritórios (os limites são sempre
  /// "na última hora").
  Future<void> setPeriod(StatsPeriod p) async {
    if (p == _period || !isOnline) return;
    _period = p;
    _typeFilter = null;
    _districtFilter = null;
    await _loadAll();
  }

  void setTypeFilter(String? code) {
    if (!isOnline) return;
    _typeFilter = code;
    _emit();
  }

  void setDistrictFilter(String? code) {
    if (!isOnline) return;
    _districtFilter = code;
    _emit();
  }

  Future<void> retryMarket() => _loadMarket();
  Future<void> retryOffices() => _loadOffices();

  Future<void> _loadAll() async {
    await Future.wait([_loadMarket(), _loadOffices()]);
  }

  Future<void> _loadMarket({bool quiet = false}) async {
    final epoch = ++_epoch;
    if (!quiet) {
      _market = PublicSectionLoad.loading;
      _emit();
    }
    try {
      final results = await Future.wait<Object>([
        _repo.publicOverview(_period),
        _repo.publicBreakdown(_period),
        _repo
            .publicOffices(_period, limit: 5, onlyReadLimited: true)
            .catchError((_) => const PublicOfficesPage()),
      ]);
      if (_disposed || epoch != _epoch) return;
      onReachable?.call();
      _overview = results[0] as PublicOverview;
      _rows = results[1] as List<PublicBreakdownRow>;
      _readLimited = (results[2] as PublicOfficesPage).items;
      _market = PublicSectionLoad.ready;
      _forbidden = false;
      _loadedAt = _now();
    } on AdminFailure catch (f) {
      if (_disposed || epoch != _epoch) return;
      if (f.kind == AdminFailureKind.forbidden) {
        _forbidden = true;
      } else {
        if (f.kind == AdminFailureKind.network) onNetworkFailure?.call();
        if (!quiet || _market != PublicSectionLoad.ready) {
          _market = PublicSectionLoad.error;
        }
      }
    }
    _emit();
  }

  Future<void> _loadOffices() async {
    final epoch = ++_officesEpoch;
    _officesLoad = PublicSectionLoad.loading;
    _moreFailed = false;
    _emit();
    try {
      final page = await _repo.publicOffices(_period, limit: pageSize);
      if (_disposed || epoch != _officesEpoch) return;
      onReachable?.call();
      _offices = page.items;
      _officesTotal = page.totalCount;
      _officesLoad = PublicSectionLoad.ready;
    } on AdminFailure catch (f) {
      if (_disposed || epoch != _officesEpoch) return;
      if (f.kind == AdminFailureKind.forbidden) {
        _forbidden = true;
      } else if (f.kind == AdminFailureKind.network) {
        onNetworkFailure?.call();
      }
      _officesLoad = PublicSectionLoad.error;
    }
    _emit();
  }

  Future<void> loadMoreOffices() async {
    if (_loadingMore || !hasMoreOffices || !isOnline) return;
    _loadingMore = true;
    _moreFailed = false;
    _emit();
    try {
      final page = await _repo.publicOffices(
        _period,
        limit: pageSize,
        offset: _offices.length,
      );
      if (_disposed) return;
      onReachable?.call();
      final seen = {for (final o in _offices) o.officeId};
      _offices = [
        ..._offices,
        for (final o in page.items)
          if (!seen.contains(o.officeId)) o,
      ];
      _officesTotal = page.items.isEmpty ? _offices.length : page.totalCount;
    } on AdminFailure catch (f) {
      if (_disposed) return;
      if (f.kind == AdminFailureKind.network) onNetworkFailure?.call();
      _moreFailed = true;
    }
    _loadingMore = false;
    _emit();
  }

  // ---- Suspender e reativar -------------------------------------------------

  /// Abre a confirmação. `false` offline ou com outra ação em curso.
  bool openAction(PublicOfficeRow office, {required bool suspend}) {
    if (!isOnline || _phase != OfficeActionPhase.idle) return false;
    _target = office;
    _suspending = suspend;
    _actionFailed = false;
    _phase = OfficeActionPhase.confirming;
    _emit();
    return true;
  }

  /// "Cancelar" (nunca enquanto trabalha).
  void dismissAction() {
    if (_phase != OfficeActionPhase.confirming) return;
    _phase = OfficeActionPhase.idle;
    _target = null;
    _actionFailed = false;
    _emit();
  }

  /// "Suspender" / "Reativar" dentro da confirmação. `true` = feito, já
  /// confirmado pelo servidor.
  Future<bool> confirmAction() async {
    final office = _target;
    if (_phase != OfficeActionPhase.confirming || office == null) return false;
    if (!isOnline) {
      _actionFailed = true;
      _emit();
      return false;
    }
    _phase = OfficeActionPhase.working;
    _actionFailed = false;
    _emit();
    try {
      final r = _suspending
          ? await _repo.suspendOffice(office.officeId)
          : await _repo.reactivateOffice(office.officeId);
      if (_disposed) return false;
      onReachable?.call();
      _offices = [
        for (final o in _offices)
          if (o.officeId == office.officeId)
            o.withSuspension(
              suspended: r.suspended,
              at: r.suspendedAt ?? _now(),
            )
          else
            o,
      ];
      _highlightId = office.officeId;
      _phase = OfficeActionPhase.idle;
      _target = null;
      _emit();
      // Refresca contagens (suspensos, assinalados) sem voltar ao skeleton.
      unawaited(_loadMarket(quiet: true));
      return true;
    } on AdminFailure catch (f) {
      if (_disposed) return false;
      if (f.kind == AdminFailureKind.network) onNetworkFailure?.call();
      if (f.kind == AdminFailureKind.officeNotFound ||
          f.kind == AdminFailureKind.forbidden) {
        // O escritório já não está na lista (ou a sessão mudou): fecha e
        // recarrega para dizer a verdade.
        _phase = OfficeActionPhase.idle;
        _target = null;
        _emit();
        unawaited(_loadAll());
        return false;
      }
      _phase = OfficeActionPhase.confirming;
      _actionFailed = true;
      _emit();
      return false;
    }
  }

  /// Esquece o realce depois de desvanecer.
  void clearHighlight() {
    if (_highlightId == null) return;
    _highlightId = null;
    _emit();
  }

  /// Notifica que a ligação mudou (offline/online).
  void connectivityChanged() => _emit();

  void _emit() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}

/// Liga a ligação da app ao controlador (recarrega ao voltar a ligação se
/// uma secção falhou).
class AdminPublicConnectivityBridge {
  AdminPublicConnectivityBridge(this._connectivity, this._c) {
    _was = _connectivity.online;
    _connectivity.addListener(_on);
  }

  final AppConnectivity _connectivity;
  final AdminPublicController _c;
  late bool _was;

  void _on() {
    final back = _connectivity.online && !_was;
    _was = _connectivity.online;
    if (back) {
      if (_c.marketLoad == PublicSectionLoad.error) unawaited(_c.retryMarket());
      if (_c.officesLoad == PublicSectionLoad.error) {
        unawaited(_c.retryOffices());
      }
    }
    _c.connectivityChanged();
  }

  void dispose() => _connectivity.removeListener(_on);
}
