import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../../app/connectivity.dart';
import '../domain/file_storage.dart';
import '../domain/response_models.dart';

/// Estado de "Abrir" / "Descarregar" de um ficheiro.
enum FileOpenPhase {
  idle,

  /// "A preparar…"
  preparing,

  /// URL válida ([FileOpenController.urlFor]).
  ready,

  /// "A ligação expirou." + "Abrir de novo" (passaram 60 s).
  expired,

  /// "Não foi possível preparar o ficheiro. Tente de novo."
  failed,
}

/// URL assinadas de 60 s por ficheiro (cliente e mediador). A URL nunca se
/// reutiliza depois de expirar: a fase passa a [FileOpenPhase.expired] e
/// "Abrir de novo" pede outra.
class FileOpenController extends ChangeNotifier {
  FileOpenController(this._urls, this._connectivity, {DateTime Function()? now})
    : _now = now ?? DateTime.now;

  final SignedFileUrls _urls;
  final AppConnectivity _connectivity;
  final DateTime Function() _now;

  final Map<String, FileOpenPhase> _phase = {};
  final Map<String, SignedFileUrl> _signed = {};
  final Map<String, ResponseFailureKind> _failure = {};
  final Map<String, Timer> _expiry = {};
  bool _disposed = false;

  FileOpenPhase phaseOf(String linkId) {
    final p = _phase[linkId] ?? FileOpenPhase.idle;
    if (p == FileOpenPhase.ready &&
        (_signed[linkId]?.isExpired(_now()) ?? true)) {
      return FileOpenPhase.expired;
    }
    return p;
  }

  ResponseFailureKind? failureOf(String linkId) => _failure[linkId];

  /// URL ainda válida, ou `null`.
  SignedFileUrl? urlFor(String linkId) =>
      phaseOf(linkId) == FileOpenPhase.ready ? _signed[linkId] : null;

  /// Pede uma URL nova (sempre: "Abrir" e "Abrir de novo"). `null` se falhou
  /// ou se o ficheiro foi removido.
  Future<SignedFileUrl?> open(
    ResponseFile file, {
    bool download = false,
  }) async {
    final path = file.storagePath;
    final id = file.linkId;
    if (path == null || file.removed) return null;
    if (_phase[id] == FileOpenPhase.preparing) return null;
    _phase[id] = FileOpenPhase.preparing;
    _failure.remove(id);
    _emit();
    try {
      final signed = await _urls.sign(
        path,
        download: download,
        fileName: download ? file.name : null,
      );
      _connectivity.reportReachable();
      _signed[id] = signed;
      _phase[id] = FileOpenPhase.ready;
      _expiry[id]?.cancel();
      final left = signed.expiresAt.difference(_now());
      _expiry[id] = Timer(left.isNegative ? Duration.zero : left, _emit);
      _emit();
      return signed;
    } on ResponseFailure catch (f) {
      if (f.kind == ResponseFailureKind.network) {
        _connectivity.reportNetworkFailure();
      }
      _signed.remove(id);
      _failure[id] = f.kind;
      _phase[id] = FileOpenPhase.failed;
      _emit();
      return null;
    }
  }

  void _emit() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    for (final t in _expiry.values) {
      t.cancel();
    }
    super.dispose();
  }
}
