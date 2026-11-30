import 'package:flutter/foundation.dart';

import '../../../app/connectivity.dart';
import '../domain/response_models.dart';
import '../domain/responses_repository.dart';
import 'requests_load.dart';

/// Respostas em leitura (vista do mediador, US 6): itens com texto e
/// ficheiros (só etapa 2+ com concessão ativa; senão vazio) e o progresso
/// (etapa 1: "Ainda não enviado" + n de N, sem ficheiros nem texto).
class ResponsesViewController extends ChangeNotifier {
  ResponsesViewController(
    this._repo,
    this._connectivity, {
    required this.requestId,
  });

  final ResponsesRepository _repo;
  final AppConnectivity _connectivity;
  final String requestId;

  RequestsLoad _load = RequestsLoad.loading;
  List<ResponseRow> _rows = const [];
  RequestProgress? _progress;
  bool _disposed = false;

  RequestsLoad get load => _load;
  List<ResponseRow> get rows => _rows;
  RequestProgress? get progress => _progress;

  /// "Ainda sem respostas".
  bool get isEmpty => _load == RequestsLoad.ready && _rows.isEmpty;

  /// Também é o "Tentar de novo".
  Future<void> start() async {
    if (_rows.isEmpty) {
      _load = RequestsLoad.loading;
      _emit();
    }
    try {
      final results = await Future.wait<Object>([
        _repo.progress([requestId]),
        _repo.responses(requestId),
      ]);
      _connectivity.reportReachable();
      _progress = (results[0] as Map<String, RequestProgress>)[requestId];
      _rows = results[1] as List<ResponseRow>;
      _load = RequestsLoad.ready;
    } on ResponseFailure catch (f) {
      if (f.kind == ResponseFailureKind.network) {
        _connectivity.reportNetworkFailure();
      }
      if (_rows.isEmpty) _load = RequestsLoad.error;
    }
    _emit();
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
