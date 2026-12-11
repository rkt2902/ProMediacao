import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../../app/connectivity.dart';
import '../domain/office_stats_models.dart';
import '../domain/offer_models.dart';
import '../domain/offers_repository.dart';

/// Carga dos números do escritório.
enum OfficeStatsLoad {
  /// Blocos `esqueleto` com os rótulos já escritos (nunca "0" provisório).
  loading,

  ready,

  /// "Não foi possível carregar os números. Tente de novo."
  error,
}

/// "Números do escritório" (006c, ecrã 19), grupo de "As minhas ofertas":
/// os números do período escolhido e o estado de suspensão do escritório
/// (aviso no lugar da lista e "Já não disponível" nas ofertas por escolher).
/// Só contagens do escritório de quem pede.
class OfficeStatsController extends ChangeNotifier {
  OfficeStatsController(
    this._repo,
    this._connectivity, {
    DateTime Function()? now,
  }) : _now = now ?? DateTime.now {
    _wasOnline = _connectivity.online;
    _connectivity.addListener(_onConnectivity);
  }

  final OfficeOffersRepository _repo;
  final AppConnectivity _connectivity;
  final DateTime Function() _now;

  bool _disposed = false;
  late bool _wasOnline;
  int _epoch = 0;

  OfficeStatsLoad _load = OfficeStatsLoad.loading;
  StatsPeriod _period = StatsPeriod.days30;
  OfficeStats? _stats;
  DateTime? _loadedAt;
  OfficeSuspension _suspension = const OfficeSuspension();

  OfficeStatsLoad get load => _load;
  StatsPeriod get period => _period;

  /// Os números do período (nulos enquanto carrega ou sem linha).
  OfficeStats? get stats => _stats;

  /// Quando os números chegaram ("Números de 10 dez 2026, 09:12").
  DateTime? get loadedAt => _loadedAt;
  OfficeSuspension get suspension => _suspension;
  bool get suspended => _suspension.suspended;
  bool get online => _connectivity.online;

  /// Há números a mostrar (o escritório já deu ofertas).
  bool get hasNumbers =>
      _load == OfficeStatsLoad.ready && _stats != null && !_stats!.neverOffered;

  /// "Alterar" o período (offline: desativado com a razão).
  bool get canChangePeriod => _connectivity.online;

  Future<void> start() => reload();

  /// Carrega números e suspensão. Falhar a suspensão não esconde os números
  /// (o estado anterior mantém-se).
  Future<void> reload() async {
    final epoch = ++_epoch;
    _load = OfficeStatsLoad.loading;
    _emit();
    final results = await Future.wait<Object?>([
      _fetchStats(_period),
      _fetchSuspension(),
    ]);
    if (_disposed || epoch != _epoch) return;
    final failure = results[0] as OfferFailure?;
    if (failure == null) {
      _load = OfficeStatsLoad.ready;
    } else {
      _load = OfficeStatsLoad.error;
    }
    _emit();
  }

  /// Escolhe outro período: os números trocam sem voltar ao skeleton; se
  /// falhar, a faixa passa ao erro com "Tentar de novo".
  Future<void> setPeriod(StatsPeriod period) async {
    if (period == _period || !canChangePeriod) return;
    final epoch = ++_epoch;
    _period = period;
    _emit();
    final failure = await _fetchStats(period);
    if (_disposed || epoch != _epoch) return;
    _load = failure == null ? OfficeStatsLoad.ready : OfficeStatsLoad.error;
    _emit();
  }

  Future<OfferFailure?> _fetchStats(StatsPeriod period) async {
    try {
      final s = await _repo.officeStats(period);
      _connectivity.reportReachable();
      _stats = s;
      _loadedAt = _now();
      return null;
    } on OfferFailure catch (f) {
      if (f.kind == OfferFailureKind.network) {
        _connectivity.reportNetworkFailure();
      }
      return f;
    }
  }

  Future<void> _fetchSuspension() async {
    try {
      _suspension = await _repo.officeSuspension();
    } on OfferFailure catch (f) {
      if (f.kind == OfferFailureKind.network) {
        _connectivity.reportNetworkFailure();
      }
    }
    return;
  }

  void _onConnectivity() {
    final online = _connectivity.online;
    final back = online && !_wasOnline;
    _wasOnline = online;
    if (back && _load == OfficeStatsLoad.error) {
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
