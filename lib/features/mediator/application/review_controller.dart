// Pedido do mediador com a revisão por item e as etapas (004a, US 1 e 6;
// 03-design ecrã 1). Nada aparece como feito sem a resposta do servidor.

import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../../app/connectivity.dart';
import '../../requests/domain/request_models.dart';
import '../../requests/domain/requests_repository.dart';
import '../../requests/domain/response_models.dart';
import '../../requests/domain/responses_repository.dart';
import '../domain/form_models.dart';
import '../domain/review_failure.dart';
import '../domain/review_models.dart';
import '../domain/review_repository.dart';
import 'reading_session.dart';

enum ReviewLoad {
  loading,
  ready,

  /// "Sem acesso": outro escritório, concessão retirada, pedido inexistente.
  noAccess,
  error,
}

/// Ação principal da barra / margem (03-design, "Ação principal por
/// estado").
enum ReviewPrimaryKind {
  /// Etapa 4 (ou etapa 1): sem ação principal.
  none,

  /// "Pedir de novo ao cliente (n)".
  sendReopen,

  /// "Passar a em análise" (desativado com "Faltam n itens por rever.").
  startReview,

  /// Etapa 3 sem exportação: "Abrir a ficha" (e "Marcar como enviado"
  /// desativado com "Exporte a ficha primeiro.").
  openForm,

  /// "Marcar como enviado às seguradoras" (com confirmação).
  markSent,
}

class ReviewPrimaryAction {
  const ReviewPrimaryAction(this.kind, {this.enabled = true, this.count = 0});

  final ReviewPrimaryKind kind;
  final bool enabled;

  /// n de "Pedir de novo ao cliente (n)" ou "Faltam n itens por rever."
  final int count;
}

/// Aviso no topo do pedido depois de uma ação confirmada pelo servidor.
enum ReviewNoticeKind {
  /// "O pedido passou a «Em análise» a {data, hora}."
  movedToReview,

  /// "Enviado às seguradoras a {data}."
  sentToInsurers,

  /// "Pedido de novo ao cliente: n itens."
  reopenSent,

  /// "O pedido já mudou de estado." (6.6, a vista foi recarregada).
  stageChanged,
}

class ReviewNotice {
  const ReviewNotice(this.kind, {this.at, this.count = 0});

  final ReviewNoticeKind kind;
  final DateTime? at;
  final int count;
}

class ReviewController extends ChangeNotifier {
  ReviewController({
    required this.requestId,
    required this._requests,
    required this._responses,
    required this._review,
    required this._form,
    required this._connectivity,
    this.reading,
  }) {
    _connectivity.addListener(_emit);
    reading?.addListener(_onReading);
  }

  final String requestId;
  final RequestsRepository _requests;
  final ResponsesRepository _responses;
  final ReviewRepository _review;
  final FormRepository _form;
  final AppConnectivity _connectivity;

  /// Leitura dos documentos (estado por ficheiro, "Ler de novo").
  final ReadingSession? reading;

  /// Máximo do motivo (1.3).
  static const noteMax = 500;

  ReviewLoad _load = ReviewLoad.loading;
  RequestDetail? _detail;
  List<ReviewItemRow> _items = const [];
  Map<String, ResponseRow> _rows = const {};
  ResponseRow? _conditions;
  FormStatus? _status;
  ExportRow? _lastExport;
  final Set<String> _busy = {};
  final Map<String, ReviewFailure> _failures = {};
  bool _bulkBusy = false;
  bool _stageBusy = false;
  ReviewFailure? _actionFailure;
  ReviewNotice? _notice;
  int _seenRevision = 0;
  bool _disposed = false;

  ReviewLoad get load => _load;
  RequestDetail? get detail => _detail;
  RequestStage? get stage => _detail?.stage;

  /// Itens pela ordem do pedido, com o estado da revisão.
  List<ReviewItemRow> get items => _items;

  /// Resposta do item (texto e ficheiros com a marca "Enviado com aviso").
  ResponseRow? responseOf(String requestItemId) => _rows[requestItemId];

  /// Linha das condições particulares (se houver).
  ResponseRow? get conditions => _conditions;

  /// Topo da ficha na margem ("3 de 12 campos obrigatórios confirmados").
  FormStatus? get formStatus => _status;

  /// "Exportado em {data} · PDF e Excel".
  ExportRow? get lastExport => _lastExport;

  ReviewNotice? get notice => _notice;

  /// Falha da última ação de página (aceitar tudo, pedir de novo, etapa).
  ReviewFailure? get actionFailure => _actionFailure;

  bool get online => _connectivity.online;

  /// Revisão e ficha só na etapa 2 ou 3 (1.4); a 4 é só leitura (6.3).
  bool get hasReview =>
      stage == RequestStage.documentsSent || stage == RequestStage.inReview;

  bool get readOnly => stage == RequestStage.sentToInsurers;

  /// Aceitar / Voltar a rever / Pedir de novo: etapa 2 ou 3, com ligação.
  bool get canDecide => _load == ReviewLoad.ready && hasReview && online;

  /// "Pedir de novo" só na etapa 2 (decisão do gate 3).
  bool get canRequestAgain => canDecide && stage == RequestStage.documentsSent;

  bool isBusy(String requestItemId) => _busy.contains(requestItemId);
  ReviewFailure? failureOf(String requestItemId) => _failures[requestItemId];
  bool get bulkBusy => _bulkBusy;
  bool get stageBusy => _stageBusy;

  /// Itens que se reveem (sem os cobertos).
  List<ReviewItemRow> get reviewable => [
    for (final i in _items)
      if (!i.covered) i,
  ];

  /// "Faltam n de N itens por rever."
  int get toReviewCount => reviewable.where((i) => i.toReview).length;
  int get reviewableCount => reviewable.length;

  /// "2 de 6 · itens aceites".
  int get acceptedCount =>
      reviewable.where((i) => i.status == ReviewStatus.aceite).length;

  /// "Aceitar os n por rever" (1.5): por rever e com resposta.
  List<String> get acceptableIds => [
    for (final i in _items)
      if (i.acceptable) i.requestItemId,
  ];

  /// "Pedir de novo ao cliente (n)".
  int get reopenPendingCount => _items.where((i) => i.reopenPending).length;

  /// "Por rever" na margem (até 3).
  List<ReviewItemRow> get firstToReview =>
      reviewable.where((i) => i.toReview).take(3).toList();

  ReviewPrimaryAction get primary {
    if (_load != ReviewLoad.ready) {
      return const ReviewPrimaryAction(ReviewPrimaryKind.none, enabled: false);
    }
    switch (stage) {
      case RequestStage.documentsSent:
        if (reopenPendingCount > 0) {
          return ReviewPrimaryAction(
            ReviewPrimaryKind.sendReopen,
            enabled: online,
            count: reopenPendingCount,
          );
        }
        final pending = reviewable
            .where((i) => i.status != ReviewStatus.aceite)
            .length;
        return ReviewPrimaryAction(
          ReviewPrimaryKind.startReview,
          enabled: pending == 0 && online,
          count: pending,
        );
      case RequestStage.inReview:
        final exported = (_status?.exportCount ?? 0) > 0 || _lastExport != null;
        return exported
            ? ReviewPrimaryAction(ReviewPrimaryKind.markSent, enabled: online)
            : const ReviewPrimaryAction(ReviewPrimaryKind.openForm);
      default:
        return const ReviewPrimaryAction(ReviewPrimaryKind.none);
    }
  }

  /// "Marcar como enviado às seguradoras" ativo (6.2).
  bool get canMarkSent =>
      stage == RequestStage.inReview &&
      ((_status?.exportCount ?? 0) > 0 || _lastExport != null) &&
      online;

  /// Validação local do motivo (1.3): "Escreva o motivo para o cliente."
  static ReviewFailureKind? validateNote(String note) {
    if (note.trim().isEmpty) return ReviewFailureKind.noteRequired;
    if (note.length > noteMax) return ReviewFailureKind.noteTooLong;
    return null;
  }

  /// 4.20: algum ficheiro do item é um CC com a faixa MRZ por ler: o motivo
  /// vem sugerido ("Não conseguimos ler a foto do verso…").
  bool suggestsIllegiblePhoto(String requestItemId) {
    final r = reading;
    final row = _rows[requestItemId];
    if (r == null || row == null) return false;
    return row.visibleFiles.any(
      (f) => r.stateOf(f.fileId)?.mrzUnreadable ?? false,
    );
  }

  // ---- Carga ----------------------------------------------------------------

  /// Primeira carga e "Tentar de novo".
  Future<void> start() async {
    if (_detail == null) {
      _load = ReviewLoad.loading;
      _emit();
    }
    try {
      final d = await _requests.request(requestId);
      if (d == null) {
        _load = ReviewLoad.noAccess;
        _emit();
        return;
      }
      _detail = d;
      await _reload();
      _connectivity.reportReachable();
      _load = ReviewLoad.ready;
      if (hasReview) unawaited(reading?.start());
    } on RequestFailure catch (f) {
      if (f.kind == RequestFailureKind.network) {
        _connectivity.reportNetworkFailure();
      }
      if (_items.isEmpty) {
        _load = f.kind == RequestFailureKind.notFound
            ? ReviewLoad.noAccess
            : ReviewLoad.error;
      }
    } on ReviewFailure catch (f) {
      _report(f);
      if (_load != ReviewLoad.noAccess && _items.isEmpty) {
        _load = ReviewLoad.error;
      }
    } on ResponseFailure catch (f) {
      if (f.kind == ResponseFailureKind.network) {
        _connectivity.reportNetworkFailure();
      }
      if (_items.isEmpty) _load = ReviewLoad.error;
    }
    _emit();
  }

  Future<void> _reload() async {
    final stageNow = _detail!.stage;
    if (stageNow == RequestStage.created) {
      _items = const [];
      _rows = const {};
      return;
    }
    final results = await Future.wait<Object?>([
      _review.review(requestId),
      _responses.responses(requestId),
      _optional(_form.status(requestId)),
      _optional(_form.exports(requestId)),
    ]);
    _items = results[0]! as List<ReviewItemRow>;
    final rows = results[1]! as List<ResponseRow>;
    _rows = {
      for (final r in rows)
        if (r.requestItemId != null) r.requestItemId!: r,
    };
    _conditions = rows.where((r) => r.isConditions).firstOrNull;
    _status = results[2] as FormStatus? ?? _status;
    final exports = results[3] as List<ExportRow>?;
    if (exports != null) _lastExport = exports.firstOrNull;
  }

  Future<T?> _optional<T extends Object>(Future<T?> f) async {
    try {
      return await f;
    } on ReviewFailure catch (e) {
      if (e.kind == ReviewFailureKind.requestNotFound) rethrow;
      return null;
    }
  }

  /// Volta a ler tudo (pedido, revisão, respostas e ficha).
  Future<void> refresh() async {
    try {
      final d = await _requests.request(requestId);
      if (d == null) {
        _load = ReviewLoad.noAccess;
        _emit();
        return;
      }
      _detail = d;
      await _reload();
      _connectivity.reportReachable();
    } on ReviewFailure catch (f) {
      _report(f);
    } on RequestFailure catch (f) {
      if (f.kind == RequestFailureKind.network) {
        _connectivity.reportNetworkFailure();
      }
    } on ResponseFailure catch (f) {
      if (f.kind == ResponseFailureKind.network) {
        _connectivity.reportNetworkFailure();
      }
    }
    _emit();
  }

  void _onReading() {
    final r = reading;
    if (r == null || _disposed) return;
    if (r.noAccess) {
      _load = ReviewLoad.noAccess;
    } else if (r.revision != _seenRevision) {
      _seenRevision = r.revision;
      unawaited(_refreshStatus());
    }
    _emit();
  }

  Future<void> _refreshStatus() async {
    try {
      _status = await _form.status(requestId) ?? _status;
    } on ReviewFailure catch (f) {
      _report(f);
    }
    _emit();
  }

  // ---- Decisões por item ----------------------------------------------------

  /// "Aceitar" (1.2). `null` = aceite.
  Future<ReviewFailure?> accept(String requestItemId) =>
      _decide(requestItemId, ReviewAction.aceitar);

  /// "Voltar a rever" (até ao envio às seguradoras).
  Future<ReviewFailure?> undo(String requestItemId) =>
      _decide(requestItemId, ReviewAction.voltarARever);

  /// "Guardar motivo" (1.3): fica "por enviar ao cliente"; repetir edita.
  Future<ReviewFailure?> requestAgain(String requestItemId, String note) {
    final invalid = validateNote(note);
    if (invalid != null) {
      final f = ReviewFailure(
        invalid,
        limit: invalid == ReviewFailureKind.noteTooLong ? noteMax : null,
      );
      _failures[requestItemId] = f;
      _emit();
      return Future.value(f);
    }
    return _decide(requestItemId, ReviewAction.pedirDeNovo, note: note);
  }

  /// "Não pedir": desfaz o motivo por enviar.
  Future<ReviewFailure?> cancelRequest(String requestItemId) =>
      _decide(requestItemId, ReviewAction.naoPedir);

  Future<ReviewFailure?> _decide(
    String requestItemId,
    ReviewAction action, {
    String? note,
  }) async {
    if (!canDecide) {
      return const ReviewFailure(ReviewFailureKind.network);
    }
    if (_busy.contains(requestItemId)) return null;
    _busy.add(requestItemId);
    _failures.remove(requestItemId);
    _emit();
    try {
      final d = await _review.reviewItem(requestItemId, action, note: note);
      _connectivity.reportReachable();
      _items = [
        for (final i in _items)
          i.requestItemId == requestItemId ? i.withDecision(d) : i,
      ];
      unawaited(_refreshStatus());
      return null;
    } on ReviewFailure catch (f) {
      _failures[requestItemId] = f;
      await _afterFailure(f);
      return f;
    } finally {
      _busy.remove(requestItemId);
      _emit();
    }
  }

  // ---- Ações de página ------------------------------------------------------

  /// "Aceitar os n por rever" depois da confirmação "Aceitar n itens?".
  Future<ReviewFailure?> acceptAll() async {
    final ids = acceptableIds;
    if (ids.isEmpty || _bulkBusy) return null;
    if (!canDecide) return const ReviewFailure(ReviewFailureKind.network);
    _bulkBusy = true;
    _actionFailure = null;
    _emit();
    try {
      await _review.acceptPending(requestId, ids);
      _connectivity.reportReachable();
      await _reload();
      return null;
    } on ReviewFailure catch (f) {
      _actionFailure = f;
      await _afterFailure(f);
      return f;
    } finally {
      _bulkBusy = false;
      _emit();
    }
  }

  /// "Pedir de novo ao cliente (n)" depois da confirmação. Com
  /// `review_changed`, a vista recarrega e o diálogo mostra o n real.
  Future<ReviewFailure?> sendReopen() async {
    final n = reopenPendingCount;
    if (n == 0 || _bulkBusy) return null;
    if (!canRequestAgain) return const ReviewFailure(ReviewFailureKind.network);
    _bulkBusy = true;
    _actionFailure = null;
    _emit();
    try {
      final r = await _review.sendReopenRequests(requestId, n);
      _connectivity.reportReachable();
      _notice = ReviewNotice(
        ReviewNoticeKind.reopenSent,
        count: r.reopenedCount,
      );
      await _reload();
      return null;
    } on ReviewFailure catch (f) {
      _actionFailure = f;
      if (f.kind == ReviewFailureKind.reviewChanged ||
          f.kind == ReviewFailureKind.nothingToSend) {
        await refresh();
      } else {
        await _afterFailure(f);
      }
      return f;
    } finally {
      _bulkBusy = false;
      _emit();
    }
  }

  /// "Passar a em análise" (6.1, sem confirmação).
  Future<ReviewFailure?> startReview() =>
      _changeStage(() => _review.startReview(requestId));

  /// "Marcar como enviado às seguradoras" depois da confirmação (6.2).
  Future<ReviewFailure?> markSentToInsurers() =>
      _changeStage(() => _review.markSentToInsurers(requestId));

  Future<ReviewFailure?> _changeStage(
    Future<StageChange> Function() call,
  ) async {
    if (_stageBusy) return null;
    if (!online) return const ReviewFailure(ReviewFailureKind.network);
    _stageBusy = true;
    _actionFailure = null;
    _emit();
    try {
      final c = await call();
      _connectivity.reportReachable();
      _notice = ReviewNotice(
        c.stage == RequestStage.sentToInsurers
            ? ReviewNoticeKind.sentToInsurers
            : ReviewNoticeKind.movedToReview,
        at: c.at,
      );
      await refresh();
      return null;
    } on ReviewFailure catch (f) {
      _actionFailure = f;
      await _afterFailure(f);
      return f;
    } finally {
      _stageBusy = false;
      _emit();
    }
  }

  /// Esquece o aviso do topo (próxima ação do utilizador).
  void clearNotice() {
    if (_notice == null && _actionFailure == null) return;
    _notice = null;
    _actionFailure = null;
    _emit();
  }

  Future<void> _afterFailure(ReviewFailure f) async {
    _report(f);
    switch (f.kind) {
      case ReviewFailureKind.stageChanged:
      case ReviewFailureKind.wrongStage:
        _notice = const ReviewNotice(ReviewNoticeKind.stageChanged);
        await refresh();
      case ReviewFailureKind.itemAwaitingClient:
      case ReviewFailureKind.itemNotAnswered:
      case ReviewFailureKind.itemNotReviewable:
      case ReviewFailureKind.invalidAction:
      case ReviewFailureKind.itemsPending:
        await refresh();
      default:
        break;
    }
  }

  void _report(ReviewFailure f) {
    if (f.kind == ReviewFailureKind.network) {
      _connectivity.reportNetworkFailure();
    } else if (f.kind == ReviewFailureKind.requestNotFound) {
      _load = ReviewLoad.noAccess;
    }
  }

  void _emit() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _connectivity.removeListener(_emit);
    reading?.removeListener(_onReading);
    super.dispose();
  }
}
