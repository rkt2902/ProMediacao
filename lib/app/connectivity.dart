import 'dart:async';

import 'package:flutter/foundation.dart';

/// Estado de ligação. Sem plugin de rede: fica offline quando um pedido
/// falha por rede e volta a ficar online quando o servidor responde (teste
/// periódico enquanto offline).
///
/// "Voltou" marcado: os ouvintes são avisados de que a ligação voltou dentro
/// de uma zona marcada, por isso as releituras que esse aviso provoca (e só
/// essas) correm marcadas. Se uma delas falhar por rede, não declara logo
/// "sem rede": o servidor respondeu há instantes (foi isso que declarou o
/// "voltou"), e declarar provocaria outro "voltou" ao próximo pedido que
/// responda, nova releitura, nova falha... sem fim (BUG-5 da 008, R7). Em
/// vez disso confirma com [probe]: se o servidor não responder, é uma queda
/// real e fica offline (faixa "sem ligação" e teste periódico); se responder,
/// o problema é só daquele pedido e o ecrã mostra o seu erro com "Tentar de
/// novo". Sem [probe] (testes) a falha marcada é ignorada.
class AppConnectivity extends ChangeNotifier {
  AppConnectivity({this.probe, this.retryEvery = const Duration(seconds: 5)});

  final Future<bool> Function()? probe;
  final Duration retryEvery;

  static final Object _reconnectZoneKey = Object();

  bool _online = true;
  Timer? _timer;
  bool _verifying = false;
  bool _disposed = false;

  bool get online => _online;

  void reportNetworkFailure() {
    if (!_online) return;
    if (Zone.current[_reconnectZoneKey] == true) {
      _verify();
      return;
    }
    _goOffline();
  }

  void reportReachable() {
    if (_online) return;
    _online = true;
    _timer?.cancel();
    _timer = null;
    runZoned(notifyListeners, zoneValues: {_reconnectZoneKey: true});
  }

  /// Uma releitura provocada pelo "voltou" falhou por rede: confirma com o
  /// [probe] (uma confirmação de cada vez) antes de declarar "sem rede".
  void _verify() {
    final p = probe;
    if (p == null || _verifying) return;
    _verifying = true;
    p().then(
      (reachable) {
        _verifying = false;
        if (!reachable) _goOffline();
      },
      onError: (Object _) {
        _verifying = false;
        _goOffline();
      },
    );
  }

  void _goOffline() {
    if (!_online || _disposed) return;
    _online = false;
    notifyListeners();
    if (probe != null) {
      _timer = Timer.periodic(retryEvery, (_) async {
        if (await probe!()) reportReachable();
      });
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _timer?.cancel();
    super.dispose();
  }
}
