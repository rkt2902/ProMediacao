// Fila das verificações pesadas do cliente (2.18): no máximo 2 em simultâneo,
// a mais demorada primeiro, para o conjunto acabar o mais cedo possível.

import 'dart:async';
import 'dart:collection';

class ExtractionCancelled implements Exception {
  const ExtractionCancelled();

  @override
  String toString() => 'ExtractionCancelled';
}

class _Job<T> {
  _Job(this.task, this.cost, this.seq);

  final Future<T> Function() task;
  final int cost;
  final int seq;
  final Completer<T> completer = Completer<T>();
}

class ExtractionQueue {
  ExtractionQueue({this.maxConcurrent = 2}) : assert(maxConcurrent > 0);

  final int maxConcurrent;
  final List<_Job<Object?>> _pending = [];
  final Set<_Job<Object?>> _running = HashSet.identity();
  var _seq = 0;

  int get pending => _pending.length;
  int get running => _running.length;

  /// Junta uma tarefa com o custo estimado (`estimateCost`). Custos iguais
  /// seguem a ordem de chegada.
  Future<T> add<T>(Future<T> Function() task, {required int cost}) {
    final job = _Job<T>(task, cost, _seq++);
    _pending.add(job);
    _pending.sort((a, b) {
      final c = b.cost.compareTo(a.cost);
      return c != 0 ? c : a.seq.compareTo(b.seq);
    });
    _pump();
    return job.completer.future;
  }

  /// Cancela as que ainda não começaram (o cliente saiu do ecrã, 2.19).
  void cancelPending() {
    final jobs = List.of(_pending);
    _pending.clear();
    for (final j in jobs) {
      j.completer.completeError(const ExtractionCancelled());
    }
  }

  void _pump() {
    while (_running.length < maxConcurrent && _pending.isNotEmpty) {
      final job = _pending.removeAt(0);
      _running.add(job);
      Future<Object?>.sync(job.task)
          .then(
            (v) => job.completer.complete(v),
            onError: (Object e, StackTrace s) =>
                job.completer.completeError(e, s),
          )
          .whenComplete(() {
            _running.remove(job);
            _pump();
          });
    }
  }
}
