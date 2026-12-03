import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../../app/connectivity.dart';
import '../domain/client_request_models.dart';
import '../domain/client_requests_repository.dart';
import 'requests_load.dart';

export 'requests_load.dart';

/// Ecrã por pedido do cliente (005a, US 5; só com 2+ escritórios): um envio
/// e um tipo, uma linha por escritório (`get_client_request_batch`).
///
/// * A carregar: skeleton por linha. Erro: "Não foi possível abrir este
///   pedido." + [retry]. Não encontrado ([notFound], 0 linhas): "Pedido não
///   encontrado" (não diz se existe).
/// * Offline com linhas já lidas: ficam no ecrã e [loadedAt] dá o "carregado
///   às 10:32"; volta a ler quando a ligação volta.
/// * Abrir uma linha: `AppRoutes.clientRequest(row.requestId)` (ecrã de
///   resposta da 003).
class ClientRequestGroupController extends ChangeNotifier {
  ClientRequestGroupController(
    this._repo,
    this._connectivity, {
    required this.batchId,
    required this.typeCode,
    DateTime Function()? now,
  }) : _now = now ?? DateTime.now {
    _wasOnline = _connectivity.online;
    _connectivity.addListener(_onConnectivity);
  }

  final ClientRequestsRepository _repo;
  final AppConnectivity _connectivity;
  final String batchId;
  final String typeCode;
  final DateTime Function() _now;

  bool _disposed = false;
  late bool _wasOnline;

  RequestsLoad _load = RequestsLoad.loading;
  List<ClientRequestBatchRow> _rows = const [];
  DateTime? _loadedAt;
  bool _refreshing = false;

  RequestsLoad get load => _load;

  /// Pela ordem do servidor (escritório por nome).
  List<ClientRequestBatchRow> get rows => _rows;

  /// 0 linhas: "Pedido não encontrado" (nunca se distingue de "não é seu").
  bool get notFound => _load == RequestsLoad.ready && _rows.isEmpty;

  /// Hora da última leitura com sucesso (texto do `OfflineBar`).
  DateTime? get loadedAt => _loadedAt;

  // ---- Cabeça ---------------------------------------------------------------

  String? get typeName => _rows.isEmpty ? null : _rows.first.typeName;

  /// Data do envio.
  DateTime? get createdAt => _rows.isEmpty ? null : _rows.first.batchCreatedAt;

  /// "A sua nota" (depois dos escritórios).
  String? get note => _rows.isEmpty ? null : _rows.first.note;

  /// "Pedido por si a {n} escritórios" / "ao escritório {nome}".
  int get officeCount => {for (final r in _rows) r.officeId}.length;

  /// Primeira carga (ou "Tentar de novo"). Ao reler com linhas no ecrã,
  /// falhar não as apaga.
  Future<void> start() async {
    if (_refreshing) return;
    _refreshing = true;
    final hadRows = _rows.isNotEmpty;
    if (!hadRows) {
      _load = RequestsLoad.loading;
      _emit();
    }
    try {
      _rows = await _repo.batch(batchId, typeCode: typeCode);
      _connectivity.reportReachable();
      _loadedAt = _now();
      _load = RequestsLoad.ready;
    } on ClientRequestFailure catch (f) {
      if (f.kind == ClientRequestFailureKind.network) {
        _connectivity.reportNetworkFailure();
      }
      if (!hadRows) _load = RequestsLoad.error;
    }
    _refreshing = false;
    _emit();
  }

  Future<void> retry() => start();

  void _onConnectivity() {
    final online = _connectivity.online;
    final back = online && !_wasOnline;
    _wasOnline = online;
    if (back) {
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
