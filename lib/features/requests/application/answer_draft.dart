import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../../app/connectivity.dart';
import '../domain/response_models.dart';
import '../domain/responses_repository.dart';

/// Estado da gravação de um Dado (3.2 e design: "A guardar…" →
/// "✓ Guardado às 10:42").
enum AnswerSaveStatus {
  /// Como veio do servidor; nada por gravar.
  idle,

  /// A escrever: grava 1 s depois de parar.
  editing,

  /// "A guardar…"
  saving,

  /// "✓ Guardado às {hora}" ([AnswerDraft.savedAt]).
  saved,

  /// Sem ligação: o texto fica no ecrã e grava sozinho quando a ligação
  /// voltar (fila offline).
  waitingConnection,

  /// Mais de 1000 caracteres: "Encurte para 1000 caracteres." Não grava.
  tooLong,

  /// O servidor recusou (pedido já enviado, acesso retirado, outro erro).
  /// Ver [AnswerDraft.failure]. Volta a tentar na próxima edição ou em
  /// [AnswerDraft.flush].
  failed,
}

/// Texto de um item Dado com gravação automática (1 s sem escrever) e fila
/// offline. O texto vai tal como está (sem aparar); vazio apaga a resposta.
class AnswerDraft extends ChangeNotifier {
  AnswerDraft({
    required ResponsesRepository repository,
    required this._connectivity,
    required this.requestItemId,
    String initialText = '',
    this._savedAt,
    this.delay = const Duration(seconds: 1),
    this.onSaved,
    this.onFailure,
    DateTime Function()? now,
  }) : _repo = repository,
       _text = initialText,
       _savedText = initialText,
       _now = now ?? DateTime.now {
    _connectivity.addListener(_onConnectivity);
  }

  static const maxLength = 1000;

  /// O contador aparece a partir daqui ("912 / 1000").
  static const counterFrom = 900;

  final ResponsesRepository _repo;
  final AppConnectivity _connectivity;
  final String requestItemId;
  final Duration delay;

  /// Depois de cada gravação (o controlador atualiza o progresso).
  final void Function(SavedAnswer saved)? onSaved;

  /// Falhas que mudam o ecrã (pedido já enviado, acesso retirado).
  final void Function(ResponseFailure failure)? onFailure;
  final DateTime Function() _now;

  String _text;
  String _savedText;
  DateTime? _savedAt;
  AnswerSaveStatus _status = AnswerSaveStatus.idle;
  ResponseFailure? _failure;
  Timer? _timer;
  Future<void>? _inFlight;
  bool _disposed = false;

  String get text => _text;
  AnswerSaveStatus get status => _status;
  ResponseFailure? get failure => _failure;

  /// Hora da última gravação confirmada pelo servidor.
  DateTime? get savedAt => _savedAt;

  /// Caracteres como o servidor os conta (`char_length`: pontos de código).
  int get length => _text.runes.length;
  bool get showCounter => length >= counterFrom;
  bool get isTooLong => length > maxLength;

  /// Há texto no ecrã que o servidor ainda não tem.
  bool get isDirty => _text != _savedText;

  /// Respondido = texto não vazio (gravado).
  bool get answered => _savedText.trim().isNotEmpty;

  /// Cada tecla. Grava 1 s depois de parar (ou logo que a ligação volte).
  void edit(String value) {
    if (value == _text) return;
    _text = value;
    _timer?.cancel();
    if (isTooLong) {
      _status = AnswerSaveStatus.tooLong;
    } else if (!isDirty && _inFlight == null) {
      _status = _savedAt == null
          ? AnswerSaveStatus.idle
          : AnswerSaveStatus.saved;
    } else {
      _status = AnswerSaveStatus.editing;
      _timer = Timer(delay, _save);
    }
    _emit();
  }

  /// Grava já o que estiver por gravar (sair do ecrã, antes de enviar).
  /// `true` se o servidor ficou com o texto do ecrã.
  Future<bool> flush() async {
    _timer?.cancel();
    if (_inFlight != null) await _inFlight;
    if (isDirty && !isTooLong) await _save();
    return !isDirty;
  }

  Future<void> _save() async {
    _timer?.cancel();
    if (_disposed || isTooLong) return;
    if (_inFlight != null) {
      // Já há uma gravação: a seguinte sai quando esta acabar.
      await _inFlight;
      if (isDirty && !_disposed) return _save();
      return;
    }
    if (!isDirty) return;
    if (!_connectivity.online) {
      _status = AnswerSaveStatus.waitingConnection;
      _emit();
      return;
    }
    final snapshot = _text;
    _status = AnswerSaveStatus.saving;
    _failure = null;
    _emit();
    final done = Completer<void>();
    _inFlight = done.future;
    try {
      final saved = await _repo.saveItemAnswer(requestItemId, snapshot);
      _connectivity.reportReachable();
      _savedText = snapshot;
      _savedAt = saved.updatedAt ?? _now();
      _status = isDirty ? AnswerSaveStatus.editing : AnswerSaveStatus.saved;
      onSaved?.call(saved);
    } on ResponseFailure catch (f) {
      switch (f.kind) {
        case ResponseFailureKind.network:
          _status = AnswerSaveStatus.waitingConnection;
          _connectivity.reportNetworkFailure();
        case ResponseFailureKind.textTooLong:
          _status = AnswerSaveStatus.tooLong;
        default:
          _status = AnswerSaveStatus.failed;
          _failure = f;
          onFailure?.call(f);
      }
    } finally {
      _inFlight = null;
      done.complete();
    }
    _emit();
    if (_status == AnswerSaveStatus.editing && !_disposed) {
      _timer = Timer(delay, _save);
    }
  }

  void _onConnectivity() {
    if (_connectivity.online &&
        _status == AnswerSaveStatus.waitingConnection &&
        isDirty) {
      _save();
    }
  }

  void _emit() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _timer?.cancel();
    // Sair do ecrã: o que estiver por gravar segue na mesma, depois da
    // gravação em curso (ordem preservada). Sem ligação, o texto que só
    // estava no ecrã não fica guardado.
    if (isDirty && !isTooLong && _connectivity.online) {
      final text = _text;
      final previous = _inFlight ?? Future<void>.value();
      unawaited(
        previous
            .then((_) => _repo.saveItemAnswer(requestItemId, text))
            .then((_) {}, onError: (Object _) {}),
      );
    }
    _connectivity.removeListener(_onConnectivity);
    super.dispose();
  }
}
