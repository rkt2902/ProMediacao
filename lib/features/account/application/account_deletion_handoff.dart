/// Como se chegou à carência (aviso à chegada, só uma vez).
enum GraceArrival {
  /// "Apagamento pedido." / "Os escritórios já não veem os seus dados. Vai
  /// receber um email com um link para cancelar."
  requested,

  /// "O apagamento já tinha sido pedido."
  alreadyPending,
}

/// Passagem de avisos entre os ecrãs do apagamento, lidos uma só vez:
/// "Apagar a conta" -> carência, e carência -> "Com quem partilho"
/// ("Apagamento cancelado. A sua conta continua.").
class AccountDeletionHandoff {
  GraceArrival? _arrival;
  bool _cancelled = false;

  void putArrival(GraceArrival arrival) => _arrival = arrival;

  GraceArrival? takeArrival() {
    final a = _arrival;
    _arrival = null;
    return a;
  }

  void putCancelled() => _cancelled = true;

  bool takeCancelled() {
    final c = _cancelled;
    _cancelled = false;
    return c;
  }

  void clear() {
    _arrival = null;
    _cancelled = false;
  }
}
