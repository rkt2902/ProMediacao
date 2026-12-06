import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../../app/connectivity.dart';
import '../domain/client_request_models.dart';
import '../domain/client_requests_repository.dart';

/// O que "Novo pedido" mostra (decisão do gate: a escolha do caminho numa
/// página própria, também para quem só tem acessos retirados ou pendentes).
enum NewRequestChoice {
  /// Skeleton por caminho.
  loading,

  /// Os escritórios não carregaram: o erro da 005a + "Tentar de novo".
  error,

  /// Tem (ou teve) escritórios: os dois caminhos. O caminho A leva ao Novo
  /// pedido da 005a (com acesso retirado ou pendente e nenhum ativo, ao
  /// estado "sem escritórios" dela).
  choose,

  /// Nunca partilhou dados com nenhum escritório: esta página não existe; a
  /// página vai logo para o formulário do pedido público
  /// (`AppRoutes.clientPublicRequestFormFor()`, com `go`, sem `via`).
  publicOnly,
}

/// Estado da página "Novo pedido: escolher o caminho" (006a, ecrã 2). Sem
/// ligação os dois caminhos abrem na mesma (só o carregamento falha).
class NewRequestChoiceController extends ChangeNotifier {
  NewRequestChoiceController(this._repo, this._connectivity) {
    _wasOnline = _connectivity.online;
    _connectivity.addListener(_onConnectivity);
  }

  final ClientRequestsRepository _repo;
  final AppConnectivity _connectivity;

  bool _disposed = false;
  late bool _wasOnline;

  NewRequestChoice _state = NewRequestChoice.loading;
  List<RequestableOffice> _offices = const [];

  NewRequestChoice get state => _state;

  /// Todos os escritórios do cliente (ativos, pendentes, retirados).
  List<RequestableOffice> get offices => _offices;

  /// "Quem vê: {nomes}" do caminho A: os escritórios com acesso ativo.
  List<String> get activeOfficeNames => [
    for (final o in _offices)
      if (o.selectable) o.officeName,
  ];

  /// Nenhum ativo (só retirados ou pendentes): o caminho A leva ao estado
  /// "sem escritórios" da 005a.
  bool get hasNoActiveOffice =>
      _state == NewRequestChoice.choose && activeOfficeNames.isEmpty;

  Future<void> start() => load();

  /// Lê os escritórios (também "Tentar de novo").
  Future<void> load() async {
    _state = NewRequestChoice.loading;
    _emit();
    try {
      _offices = await _repo.offices();
      _connectivity.reportReachable();
      _state = _offices.isEmpty
          ? NewRequestChoice.publicOnly
          : NewRequestChoice.choose;
    } on ClientRequestFailure catch (f) {
      if (f.kind == ClientRequestFailureKind.network) {
        _connectivity.reportNetworkFailure();
      }
      _state = NewRequestChoice.error;
    }
    _emit();
  }

  void _onConnectivity() {
    final online = _connectivity.online;
    final back = online && !_wasOnline;
    _wasOnline = online;
    if (back && _state == NewRequestChoice.error) {
      unawaited(load());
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
