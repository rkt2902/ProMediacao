import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../../app/connectivity.dart';
import '../domain/public_request_models.dart';
import '../domain/public_requests_repository.dart';
import 'public_requests_handoff.dart';
import 'requests_load.dart';

export 'requests_load.dart';

/// A linha "Pedidos públicos" no grupo "A sua conta e o escritório" de
/// Clientes e a entrada por baixo da cabeça ("Pedidos públicos · {n}
/// abertos nos seus tipos e distritos"), 006a ecrã 7.
class PublicRequestsEntryController extends ChangeNotifier {
  PublicRequestsEntryController(this._repo, this._connectivity, this._handoff) {
    _wasOnline = _connectivity.online;
    _connectivity.addListener(_onConnectivity);
  }

  final OfficePublicRequestsRepository _repo;
  final AppConnectivity _connectivity;
  final PublicRequestsHandoff _handoff;

  bool _disposed = false;
  late bool _wasOnline;

  RequestsLoad _load = RequestsLoad.loading;
  OfficePublicSettings? _settings;
  int? _openCount;
  bool _highlight = false;

  RequestsLoad get load => _load;

  /// Nula depois de carregar = sem escritório (a linha não aparece).
  OfficePublicSettings? get settings => _settings;

  /// "Ligado · 2 tipos · 3 distritos".
  bool get enabled => _settings?.enabled ?? false;
  int get typeCount => _settings?.typeCodes.length ?? 0;
  int get districtCount => _settings?.districts.length ?? 0;

  /// "{n} abertos nos seus tipos e distritos" (só ligado; nulo se a
  /// contagem falhou).
  int? get openCount => enabled ? _openCount : null;

  /// A entrada por baixo da cabeça de Clientes.
  bool get showListEntry => enabled && !suspended;

  /// 006c: escritório suspenso pela administração (o valor da linha da conta
  /// passa a carimbo "Suspenso", sem "Alterar").
  bool get suspended => _settings?.suspended ?? false;

  /// Fundo `realce` na linha da conta, uma vez, depois de ligar, guardar ou
  /// deixar de receber (`AppMotion.realce`); a página chama
  /// [clearHighlight] no fim.
  bool get highlight => _highlight;

  Future<void> start() => refresh();

  /// Lê a adesão e a contagem. Chamada ao arrancar e quando a folha da
  /// adesão fecha com sucesso (o realce vem do handoff).
  Future<void> refresh() async {
    if (_handoff.takeAdhesionSaved()) _highlight = true;
    if (_settings == null) {
      _load = RequestsLoad.loading;
      _emit();
    }
    try {
      _settings = await _repo.settings();
      _connectivity.reportReachable();
      _load = RequestsLoad.ready;
    } on PublicRequestFailure catch (f) {
      _report(f);
      if (_settings == null) _load = RequestsLoad.error;
      _emit();
      return;
    }
    _emit();
    if (enabled) {
      try {
        _openCount = await _repo.openCount();
      } on PublicRequestFailure catch (f) {
        _report(f);
        _openCount = null;
      }
      _emit();
    }
  }

  void clearHighlight() {
    if (!_highlight) return;
    _highlight = false;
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
    if (back && _load == RequestsLoad.error) {
      unawaited(refresh());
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
