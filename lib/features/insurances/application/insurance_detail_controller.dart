import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../../app/connectivity.dart';
import '../../requests/domain/public_request_models.dart';
import '../../requests/domain/public_requests_repository.dart';
import '../../requests/domain/request_models.dart';
import '../../requests/domain/requests_repository.dart';
import '../domain/insurance_models.dart';
import 'insurances_controller.dart';

enum InsuranceDetailState {
  /// Esqueleto de uma folha.
  loading,

  /// [InsuranceDetailController.insurance] à vista (com [stale] se veio da
  /// lista lida antes, sem ligação).
  ready,

  /// Falha de rede sem nada lido: o padrão de erro da lista.
  error,

  /// Não existe ou é de outro cliente (3.4, 4.5): a página vai para a lista
  /// com "Este seguro já não existe." (o aviso já está no
  /// [InsurancesController]).
  gone,
}

enum InsuranceDeletePhase { idle, deleting, failed, done }

enum SameTypeLoad { idle, loading, ready, error }

/// Detalhe de um seguro (3.1), com "Apagar" (3.3) e "Pedidos do mesmo tipo".
///
/// Abre logo com a linha da lista, se já foi lida (a folha lateral não
/// pisca), e confirma no servidor. Sem ligação fica a linha da lista
/// ([stale]); Editar e Apagar desativados ([canChange]).
class InsuranceDetailController extends ChangeNotifier {
  InsuranceDetailController(
    this.id,
    this._list,
    this._connectivity, {
    this._requests,
    this._publicRequests,
    this.sameTypePageSize = 50,
    this.sameTypeMaxPages = 4,
  }) {
    _wasOnline = _connectivity.online;
    _connectivity.addListener(_onConnectivity);
  }

  final String id;
  final InsurancesController _list;
  final AppConnectivity _connectivity;
  final RequestsRepository? _requests;
  final PublicRequestsRepository? _publicRequests;
  final int sameTypePageSize;
  final int sameTypeMaxPages;

  bool _disposed = false;
  late bool _wasOnline;

  InsuranceDetailState _state = InsuranceDetailState.loading;
  ClientInsurance? _insurance;
  bool _stale = false;
  InsuranceDeletePhase _deletePhase = InsuranceDeletePhase.idle;

  SameTypeLoad _sameTypeLoad = SameTypeLoad.idle;
  List<MyRequest> _sameTypeRequests = const [];
  List<MyPublicRequest> _sameTypePublic = const [];

  InsuranceDetailState get state => _state;
  ClientInsurance? get insurance => _insurance;

  /// Os dados são os da lista lida antes (sem ligação ou erro a confirmar).
  bool get stale => _stale;

  /// Editar e Apagar só com ligação ("Novo pedido" segue).
  bool get canChange =>
      _connectivity.online && _state == InsuranceDetailState.ready;

  InsuranceDeletePhase get deletePhase => _deletePhase;

  /// "Pedidos do mesmo tipo": pedidos a escritórios e pedidos públicos do
  /// cliente com o `type_code` do seguro (abrem os ecrãs que já existem).
  SameTypeLoad get sameTypeLoad => _sameTypeLoad;
  List<MyRequest> get sameTypeRequests => _sameTypeRequests;
  List<MyPublicRequest> get sameTypePublic => _sameTypePublic;
  int get sameTypeCount => _sameTypeRequests.length + _sameTypePublic.length;

  Future<void> start() {
    final cached = _list.byId(id);
    if (cached != null) {
      _insurance = cached;
      _state = InsuranceDetailState.ready;
    }
    return load();
  }

  /// Lê o seguro (também "Tentar de novo").
  Future<void> load() => _load(afterReconnect: false);

  /// [afterReconnect]: releitura automática quando a ligação volta. Se falhar
  /// por rede não declara "sem rede" outra vez (ver
  /// `InsurancesController._read`, BUG-5).
  Future<void> _load({required bool afterReconnect}) async {
    if (_insurance == null) {
      _state = InsuranceDetailState.loading;
      _emit();
    }
    try {
      final ins = await _list.repository.get(id);
      if (_disposed) return;
      _insurance = ins;
      _stale = false;
      _state = InsuranceDetailState.ready;
      _connectivity.reportReachable();
    } on InsuranceFailure catch (f) {
      if (_disposed) return;
      switch (f.kind) {
        case InsuranceFailureKind.notFound:
          _toGone();
        case InsuranceFailureKind.network:
          if (!afterReconnect) _connectivity.reportNetworkFailure();
          _failRead();
        default:
          _failRead();
      }
    }
    _emit();
    if (_state == InsuranceDetailState.ready &&
        _sameTypeLoad == SameTypeLoad.idle) {
      unawaited(loadSameType());
    }
  }

  void _failRead() {
    if (_insurance != null) {
      _stale = true;
      _state = InsuranceDetailState.ready;
    } else {
      _state = InsuranceDetailState.error;
    }
  }

  void _toGone() {
    _insurance = null;
    _state = InsuranceDetailState.gone;
    _list.applyGone(id);
  }

  /// "Pedidos do mesmo tipo" (3.1): só leitura, pelas RPCs que já existem.
  Future<void> loadSameType() async {
    final type = _insurance?.typeCode;
    final requests = _requests;
    final public = _publicRequests;
    if (type == null || (requests == null && public == null)) return;
    _sameTypeLoad = SameTypeLoad.loading;
    _emit();
    try {
      final results = await Future.wait([
        requests == null ? Future.value(<MyRequest>[]) : _allRequests(requests),
        public == null ? Future.value(<MyPublicRequest>[]) : _allPublic(public),
      ]);
      if (_disposed) return;
      _sameTypeRequests = [
        for (final r in results[0] as List<MyRequest>)
          if (r.typeCode == type) r,
      ];
      _sameTypePublic = [
        for (final r in results[1] as List<MyPublicRequest>)
          if (r.typeCode == type) r,
      ];
      _sameTypeLoad = SameTypeLoad.ready;
    } on Object {
      if (_disposed) return;
      _sameTypeLoad = SameTypeLoad.error;
    }
    _emit();
  }

  Future<List<MyRequest>> _allRequests(RequestsRepository repo) async {
    final all = <MyRequest>[];
    for (var page = 0; page < sameTypeMaxPages; page++) {
      final p = await repo.myRequests(
        limit: sameTypePageSize,
        offset: page * sameTypePageSize,
      );
      all.addAll(p.items);
      if (p.items.length < sameTypePageSize) break;
    }
    return all;
  }

  Future<List<MyPublicRequest>> _allPublic(
    PublicRequestsRepository repo,
  ) async {
    final all = <MyPublicRequest>[];
    for (var page = 0; page < sameTypeMaxPages; page++) {
      final p = await repo.mine(
        limit: sameTypePageSize,
        offset: page * sameTypePageSize,
      );
      all.addAll(p.items);
      if (p.items.length < sameTypePageSize) break;
    }
    return all;
  }

  /// "Apagar" confirmado na folha (3.3). Uma só vez: toques seguidos não
  /// repetem o pedido. `not_found` depois de "Apagar" (toque duplo, rede) é
  /// sucesso. Devolve `true` quando o seguro já não existe.
  Future<bool> delete() async {
    final ins = _insurance;
    if (ins == null || _deletePhase == InsuranceDeletePhase.deleting) {
      return false;
    }
    if (_deletePhase == InsuranceDeletePhase.done) return true;
    if (!_connectivity.online) return false;
    _deletePhase = InsuranceDeletePhase.deleting;
    _emit();
    var ok = false;
    try {
      await _list.repository.delete(id);
      ok = true;
      _connectivity.reportReachable();
    } on InsuranceFailure catch (f) {
      if (f.kind == InsuranceFailureKind.notFound) {
        ok = true;
      } else if (f.kind == InsuranceFailureKind.network) {
        _connectivity.reportNetworkFailure();
      }
    }
    if (_disposed) return ok;
    if (ok) {
      _deletePhase = InsuranceDeletePhase.done;
      _list.applyDeleted(id, ins.typeName);
    } else {
      _deletePhase = InsuranceDeletePhase.failed;
    }
    _emit();
    return ok;
  }

  /// Fechar a folha de apagar depois de um erro.
  void clearDeleteError() {
    if (_deletePhase != InsuranceDeletePhase.failed) return;
    _deletePhase = InsuranceDeletePhase.idle;
    _emit();
  }

  /// Voltou do formulário de edição: a linha guardada já está na lista.
  void refreshFromList() {
    final ins = _list.byId(id);
    if (ins == null || _disposed) return;
    _insurance = ins;
    _stale = false;
    _state = InsuranceDetailState.ready;
    _emit();
  }

  void _onConnectivity() {
    final online = _connectivity.online;
    final back = online && !_wasOnline;
    _wasOnline = online;
    if (back && (_stale || _state == InsuranceDetailState.error)) {
      unawaited(_load(afterReconnect: true));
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
