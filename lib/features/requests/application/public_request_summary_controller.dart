import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../../app/connectivity.dart';
import '../domain/public_request_models.dart';
import '../domain/public_requests_repository.dart';

/// Carga do resumo do mediador.
enum PublicSummaryLoad {
  /// Skeleton da folha.
  loading,

  /// A folha + "O que o escritório não vê" (só leitura na 006a).
  ready,

  /// "Este pedido já não está disponível" / "Veja os pedidos públicos
  /// abertos nos seus tipos e distritos." + "Ver pedidos públicos". Todos os
  /// casos sem permissão, sem distinguir.
  unavailable,

  /// "Atingiu o limite de consultas. Tente daqui a pouco." Ver
  /// [PublicRequestSummaryController.retryAt].
  readLimited,

  /// Falha de rede ou outra: "Tentar de novo".
  error,
}

/// Estado do resumo de um pedido público para o mediador (006a, ecrã 8).
/// Cada leitura conta para o limite por hora do escritório: só lê ao abrir
/// e em "Tentar de novo".
class PublicRequestSummaryController extends ChangeNotifier {
  PublicRequestSummaryController(
    this._repo,
    this._connectivity, {
    required this.publicRequestId,
    DateTime Function()? now,
  }) : _now = now ?? DateTime.now {
    _wasOnline = _connectivity.online;
    _connectivity.addListener(_onConnectivity);
  }

  final OfficePublicRequestsRepository _repo;
  final AppConnectivity _connectivity;
  final String publicRequestId;
  final DateTime Function() _now;

  bool _disposed = false;
  late bool _wasOnline;

  PublicSummaryLoad _load = PublicSummaryLoad.loading;
  MediatorPublicRequest? _request;
  DateTime? _retryAt;
  DateTime? _loadedAt;

  PublicSummaryLoad get load => _load;
  MediatorPublicRequest? get request => _request;
  DateTime? get retryAt => _retryAt;

  /// Hora da leitura (faixa offline igual à da lista).
  DateTime? get loadedAt => _loadedAt;
  bool get online => _connectivity.online;

  Future<void> start() => reload();

  /// Lê o resumo (também "Tentar de novo").
  Future<void> reload() async {
    _load = PublicSummaryLoad.loading;
    _emit();
    try {
      final out = await _repo.summary(publicRequestId);
      _connectivity.reportReachable();
      _loadedAt = _now();
      switch (out) {
        case MediatorPublicSummaryFound(:final request):
          _request = request;
          _load = PublicSummaryLoad.ready;
        case MediatorPublicSummaryUnavailable():
          _request = null;
          _load = PublicSummaryLoad.unavailable;
        case MediatorPublicSummaryReadLimited(:final retryAt):
          _retryAt = retryAt;
          _load = PublicSummaryLoad.readLimited;
      }
    } on PublicRequestFailure catch (f) {
      if (f.kind == PublicRequestFailureKind.network) {
        _connectivity.reportNetworkFailure();
      }
      // Com o resumo já à vista fica o que estava (com a faixa offline).
      if (_request == null) {
        _load = PublicSummaryLoad.error;
      } else {
        _load = PublicSummaryLoad.ready;
      }
    }
    _emit();
  }

  void _onConnectivity() {
    final online = _connectivity.online;
    final back = online && !_wasOnline;
    _wasOnline = online;
    if (back && _load == PublicSummaryLoad.error) {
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
