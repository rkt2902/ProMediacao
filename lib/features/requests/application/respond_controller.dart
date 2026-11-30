import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../../app/connectivity.dart';
import '../domain/file_storage.dart';
import '../domain/request_models.dart';
import '../domain/requests_repository.dart';
import '../domain/response_models.dart';
import '../domain/responses_repository.dart';
import 'answer_draft.dart';
import 'file_preparation.dart';
import 'file_upload.dart';

enum RespondLoad {
  loading,
  ready,

  /// "Pedido não encontrado": não existe ou não é seu (nunca se distingue).
  notFound,
  error,
}

/// O que interrompeu a resposta a meio (o ecrã passa a só leitura).
enum RespondInterruption {
  none,

  /// "Este escritório já não tem acesso" (retirado a meio).
  accessWithdrawn,

  /// "Este pedido já foi enviado a {data}" (noutro aparelho).
  alreadySent,
}

enum SubmitPhase {
  idle,

  /// "A enviar…" no botão do diálogo; nada mais se pode tocar.
  submitting,

  /// "Enviado ao escritório" ([RespondController.submitResult]).
  submitted,

  /// "Não foi possível enviar. Nada mudou…" ([RespondController.submitFailure]).
  failed,
}

/// Ecrã "Responder ao pedido" do cliente (US 1 a 5): carrega o pedido, as
/// respostas, o progresso e as sugestões; gere os uploads por ficheiro, os
/// Dados com gravação automática, remover, usar do arquivo, apagar do dossiê
/// e o envio. Nada aparece como "Carregado" ou "Enviado" sem a resposta do
/// servidor.
class RespondController extends ChangeNotifier {
  RespondController({
    required this._requests,
    required this._responses,
    required this._storage,
    required this._preparer,
    required this._connectivity,
    required this.userId,
    required this.requestId,
    this.autosaveDelay = const Duration(seconds: 1),
    DateTime Function()? now,
  }) : _now = now ?? DateTime.now;

  final RequestsRepository _requests;
  final ResponsesRepository _responses;
  final RequestFileStorage _storage;
  final FilePreparer _preparer;
  final AppConnectivity _connectivity;
  final DateTime Function() _now;

  /// `auth.uid()` do cliente (primeira pasta do caminho do objeto).
  final String userId;
  final String requestId;
  final Duration autosaveDelay;

  RespondLoad _load = RespondLoad.loading;
  RequestDetail? _detail;
  List<ResponseRow> _rows = const [];
  RequestProgress? _progress;
  StorageUsage? _usage;
  Map<String, ArchiveSuggestion> _suggestions = const {};
  final Set<String> _dismissed = {};
  final List<UploadTask> _tasks = [];
  final Map<String, AnswerDraft> _drafts = {};
  final Set<String> _busyLinks = {};
  RespondInterruption _interruption = RespondInterruption.none;
  DateTime? _sentElsewhereAt;
  SubmitPhase _submit = SubmitPhase.idle;
  SubmitResult? _submitResult;
  ResponseFailure? _submitFailure;
  List<String> _missingItemIds = const [];
  int _taskSeq = 0;
  bool _disposed = false;

  // ---- Leitura --------------------------------------------------------------

  RespondLoad get load => _load;
  RequestDetail? get detail => _detail;

  /// Linhas por ordem: condições particulares (se houver) e itens.
  List<ResponseRow> get rows => _rows;
  RequestProgress? get progress => _progress;
  StorageUsage? get usage => _usage;
  RespondInterruption get interruption => _interruption;
  DateTime? get sentElsewhereAt => _sentElsewhereAt;
  SubmitPhase get submitPhase => _submit;
  SubmitResult? get submitResult => _submitResult;
  ResponseFailure? get submitFailure => _submitFailure;

  /// Itens que o servidor deu em falta no último envio (5.2): a linha de
  /// estado fica a `erro`.
  List<String> get missingItemIds => _missingItemIds;

  ResponseRow? get conditionsRow {
    for (final r in _rows) {
      if (r.isConditions) return r;
    }
    return null;
  }

  ResponseRow? rowFor(String? requestItemId) {
    for (final r in _rows) {
      if (r.requestItemId == requestItemId) return r;
    }
    return null;
  }

  /// Etapa 2 ou mais: só leitura.
  bool get locked =>
      (_progress?.stage ?? _detail?.stage ?? RequestStage.created) !=
          RequestStage.created ||
      _submit == SubmitPhase.submitted ||
      _interruption == RespondInterruption.alreadySent;

  bool get accessWithdrawn =>
      (_detail?.accessWithdrawn ?? false) ||
      _interruption == RespondInterruption.accessWithdrawn;

  /// Controlos de resposta visíveis (1.4).
  bool get canEdit =>
      _load == RespondLoad.ready &&
      !locked &&
      !accessWithdrawn &&
      _submit != SubmitPhase.submitting;

  bool get online => _connectivity.online;

  /// Carregar, remover, usar do arquivo e enviar: só com ligação.
  bool get canChangeFiles => canEdit && online;

  /// Ficheiros em curso ou falhados (os carregados vêm em [rows]).
  List<UploadTask> tasksFor(String? requestItemId) => [
    for (final t in _tasks)
      if (t.requestItemId == requestItemId) t,
  ];

  bool get hasActiveUploads => _tasks.any((t) => t.active);

  int get filesPerItem =>
      _usage?.filesPerItem ?? StorageUsage.defaultFilesPerItem;

  /// "Usar este documento?" para o item (4.1), se não foi recusada.
  ArchiveSuggestion? suggestionFor(String requestItemId) {
    if (_dismissed.contains(requestItemId)) return null;
    final row = rowFor(requestItemId);
    if (row == null || row.visibleFiles.isNotEmpty) return null;
    if (tasksFor(requestItemId).any((t) => t.holdsSlot)) return null;
    return _suggestions[requestItemId];
  }

  /// Texto do Dado com gravação automática (criado na primeira leitura).
  AnswerDraft draftFor(String requestItemId) =>
      _drafts[requestItemId] ??= _newDraft(requestItemId);

  /// "Faltam n de N itens."
  int get missingCount => _progress?.missingCount ?? 0;

  /// "Enviar ao escritório" ativo (5.1): tudo respondido ou coberto, sem
  /// uploads em curso, sem textos por gravar, com ligação.
  bool get canSubmit =>
      canChangeFiles &&
      (_progress?.isComplete ?? false) &&
      !hasActiveUploads &&
      _drafts.values.every((d) => !d.isDirty && !d.isTooLong);

  /// A remover / a usar do arquivo nesta ligação ou item.
  bool isBusy(String id) => _busyLinks.contains(id);

  // ---- Carga ----------------------------------------------------------------

  /// Primeira carga (e "Tentar de novo"). Limpa os objetos por apagar
  /// quando não há uploads em curso.
  Future<void> start() async {
    if (_detail == null) {
      _load = RespondLoad.loading;
      _emit();
    }
    try {
      final detail = await _requests.request(requestId);
      if (detail == null) {
        _load = RespondLoad.notFound;
        _emit();
        return;
      }
      _detail = detail;
      await _reload(withExtras: true);
      _connectivity.reportReachable();
      _load = RespondLoad.ready;
    } on RequestFailure catch (f) {
      if (f.kind == RequestFailureKind.network) {
        _connectivity.reportNetworkFailure();
      }
      if (_detail == null) {
        _load = f.kind == RequestFailureKind.notFound
            ? RespondLoad.notFound
            : RespondLoad.error;
      }
    } on ResponseFailure catch (f) {
      _report(f);
      if (_rows.isEmpty) {
        _load = f.kind == ResponseFailureKind.notFound
            ? RespondLoad.notFound
            : RespondLoad.error;
      }
    }
    _emit();
    if (_load == RespondLoad.ready) unawaited(cleanUpPendingObjects());
  }

  /// Volta a ler respostas e progresso (o servidor é a verdade).
  Future<void> refresh() async {
    try {
      await _reload(withExtras: false);
      _connectivity.reportReachable();
    } on ResponseFailure catch (f) {
      _report(f);
    }
    _emit();
  }

  Future<void> _reload({required bool withExtras}) async {
    final results = await Future.wait<Object?>([
      _responses.responses(requestId),
      _responses.progress([requestId]),
      if (withExtras) _optional(_responses.archiveSuggestions(requestId)),
      if (withExtras) _optional(_responses.storageUsage()),
    ]);
    final before = _progress?.stage ?? _detail?.stage;
    _rows = results[0]! as List<ResponseRow>;
    _progress = (results[1]! as Map<String, RequestProgress>)[requestId];
    _reconcileTasks();
    if (withExtras) {
      final suggestions = results[2] as List<ArchiveSuggestion>?;
      if (suggestions != null) {
        _suggestions = {for (final s in suggestions) s.requestItemId: s};
      }
      _usage = results[3] as StorageUsage? ?? _usage;
    }
    final after = _progress?.stage;
    if (before == RequestStage.created &&
        after != null &&
        after != RequestStage.created &&
        _submit != SubmitPhase.submitted &&
        _interruption == RespondInterruption.none) {
      // Estava por enviar e foi enviado entretanto (outro aparelho).
      _interruption = RespondInterruption.alreadySent;
      _sentElsewhereAt = _progress!.documentsSentAt;
    }
  }

  /// Leituras secundárias: falhar não impede o ecrã.
  Future<T?> _optional<T>(Future<T> f) async {
    try {
      return await f;
    } on ResponseFailure {
      return null;
    }
  }

  /// `my_pending_file_deletions` + apagar no Storage. Só sem uploads em
  /// curso; falhas ficam para a próxima vez.
  Future<void> cleanUpPendingObjects() async {
    if (hasActiveUploads || !online) return;
    try {
      final paths = await _responses.pendingFileDeletions();
      if (paths.isEmpty || hasActiveUploads) return;
      await _storage.remove(paths);
    } on ResponseFailure {
      // Fica para a próxima abertura.
    }
  }

  // ---- Ficheiros ------------------------------------------------------------

  /// "Escolher ficheiro" / "Tirar foto" / largar: um [UploadTask] por
  /// ficheiro. Os que passam do limite de 5 por item ficam recusados
  /// ([FileRejection.tooManyFiles]); sem ligação, todos ([FileRejection.offline]).
  List<UploadTask> addFiles(
    String? requestItemId,
    List<PickedDocument> files, {
    String? replacesLinkId,
  }) {
    if (!canEdit || files.isEmpty) return const [];
    final row = rowFor(requestItemId);
    var used =
        (row?.visibleFiles.length ?? 0) +
        tasksFor(requestItemId).where((t) => t.holdsSlot).length;
    // Substituir liberta o lugar do ficheiro antigo.
    if (replacesLinkId != null) used -= 1;
    final created = <UploadTask>[];
    for (final f in files) {
      final t = UploadTask(
        localId: 'u${_taskSeq++}',
        requestItemId: requestItemId,
        picked: f,
        replacesLinkId: replacesLinkId,
      );
      created.add(t);
      _tasks.add(t);
      if (!online) {
        _reject(t, FileRejection.offline);
      } else if (used >= filesPerItem) {
        _reject(t, FileRejection.tooManyFiles);
      } else {
        used++;
        unawaited(_run(t));
      }
    }
    _emit();
    return created;
  }

  /// "Substituir" (2.11): carrega o novo e só depois remove o antigo.
  UploadTask? replaceFile(ResponseFile old, PickedDocument file) {
    final row = _rows.where((r) => r.files.any((f) => f.linkId == old.linkId));
    if (row.isEmpty) return null;
    final t = addFiles(row.first.requestItemId, [
      file,
    ], replacesLinkId: old.linkId);
    return t.isEmpty ? null : t.first;
  }

  /// "Tentar novamente" (sem duplicados: mesmo caminho, e o registo é
  /// idempotente).
  Future<void> retry(UploadTask task) async {
    if (!task.canRetry || !canEdit) return;
    if (!online) {
      task.failure = ResponseFailureKind.network;
      _emit();
      return;
    }
    await _run(task);
  }

  /// "Cancelar" durante a preparação ou o envio. Se o objeto já chegou ao
  /// Storage, é apagado; se o servidor já o tinha ligado, a ligação sai.
  void cancel(UploadTask task) {
    if (!task.active) return;
    task.cancelRequested = true;
    task.phase = UploadPhase.cancelled;
    _tasks.remove(task);
    _emit();
  }

  /// Tira da lista um ficheiro recusado, falhado ou cancelado ("Remover"
  /// num ficheiro que não chegou a ser carregado).
  void dismiss(UploadTask task) {
    if (task.active) return cancel(task);
    _tasks.remove(task);
    final path = task.objectPath;
    if (task.uploaded && path != null && task.attached == null) {
      // Objeto carregado mas não registado: apaga-se (o dono pode).
      unawaited(_removeObjects([path]));
    }
    _emit();
  }

  Future<void> _run(UploadTask t) async {
    try {
      // 1. Validar e reduzir (só da primeira vez).
      if (t.prepared == null) {
        t.phase = UploadPhase.preparing;
        _emit();
        try {
          t.originalSize = await t.picked.length();
          _emit();
          t.prepared = await _preparer.prepare(t.picked);
        } on FileRejectedException catch (e) {
          if (!t.cancelRequested) _reject(t, e.reason);
          return;
        }
        t.name = t.prepared!.originalName;
        t.objectPath = newObjectPath(userId, t.prepared!.extension);
      }
      if (t.cancelRequested) return;
      final p = t.prepared!;
      final path = t.objectPath!;

      // 2. Carregar (upsert: false; repetir o mesmo caminho é seguro).
      if (!t.uploaded) {
        t
          ..phase = UploadPhase.uploading
          ..progress = 0
          ..failure = null;
        _emit();
        await _storage.upload(
          path,
          p.bytes,
          contentType: p.contentType,
          onProgress: (v) {
            t.progress = v.clamp(0, 1).toDouble();
            _emit();
          },
        );
        t.uploaded = true;
      }
      if (t.cancelRequested) {
        await _removeObjects([path]);
        return;
      }

      // 3. Registar e ligar: só esta resposta dá "Carregado".
      t
        ..phase = UploadPhase.attaching
        ..progress = 1;
      _emit();
      // Substituir com o item cheio: o servidor conta as ligações antes de
      // inserir (too_many_files), por isso o antigo sai já, com o novo
      // objeto no Storage (o que mais falha, rede e tipo, já passou).
      final replaced = t.replacesLinkId;
      if (replaced != null && !t.replacedRemoved && _itemIsFull(t)) {
        final failure = await _removeLink(replaced, silent: true);
        if (failure != null) throw failure;
        t.replacedRemoved = true;
        if (t.cancelRequested) {
          await _removeObjects([path]);
          return;
        }
      }
      final AttachedFile attached;
      try {
        attached = await _responses.attachNewFile(
          requestId: requestId,
          requestItemId: t.requestItemId,
          objectName: path,
          originalName: t.name,
        );
      } on ResponseFailure catch (f) {
        if (f.kind == ResponseFailureKind.fileNotFound) {
          // O objeto não está lá (apagado ou upload por terminar): a nova
          // tentativa carrega de novo no mesmo caminho.
          t.uploaded = false;
        } else if (f.kind != ResponseFailureKind.network) {
          // Limite, tipo, acesso ou pedido fechado: o objeto não fica.
          t.uploaded = false;
          await _removeObjects([path]);
        }
        rethrow;
      }
      _connectivity.reportReachable();
      t.attached = attached;
      if (t.cancelRequested) {
        // Cancelado enquanto o servidor registava: desfaz a ligação.
        await _undoAttach(attached);
        return;
      }
      t.phase = UploadPhase.done;
      _tasks.remove(t);
      final old = t.replacesLinkId;
      if (old != null && !t.replacedRemoved) {
        await _removeLink(old, silent: true);
      }
      await _afterChange();
    } on ResponseFailure catch (f) {
      if (t.cancelRequested) return;
      t
        ..phase = UploadPhase.failed
        ..failure = f.kind;
      _report(f);
      _emit();
    }
  }

  /// Com o novo ficheiro, o item passaria do limite se o antigo ficasse.
  bool _itemIsFull(UploadTask t) {
    final visible = rowFor(t.requestItemId)?.visibleFiles.length ?? 0;
    final others = tasksFor(
      t.requestItemId,
    ).where((o) => o != t && o.holdsSlot).length;
    return visible + others >= filesPerItem;
  }

  /// Uma tarefa "Falhou" cujo objeto o servidor já tem registado (resposta
  /// perdida) é o mesmo ficheiro que "Carregado": sai da lista de tarefas.
  void _reconcileTasks() {
    final registered = {
      for (final r in _rows)
        for (final f in r.files)
          if (f.storagePath != null) f.storagePath!,
    };
    _tasks.removeWhere(
      (t) =>
          t.phase == UploadPhase.failed &&
          t.objectPath != null &&
          registered.contains(t.objectPath),
    );
  }

  void _reject(UploadTask t, FileRejection reason) {
    t
      ..phase = UploadPhase.rejected
      ..rejection = reason;
    _emit();
  }

  Future<void> _undoAttach(AttachedFile a) async {
    try {
      final removed = await _responses.removeRequestFile(a.linkId);
      final path = removed.deleteObjectPath;
      if (path != null) await _removeObjects([path]);
    } on ResponseFailure {
      // Fica ligado: aparece como carregado e o cliente pode remover.
    }
    await _afterChange();
  }

  Future<void> _removeObjects(List<String> paths) async {
    try {
      await _storage.remove(paths);
    } on ResponseFailure {
      // `my_pending_file_deletions` repete na próxima abertura.
    }
  }

  /// "Remover" na etapa 1 (sem diálogo). `null` = removido; senão a falha
  /// para o aviso no item.
  Future<ResponseFailure?> removeFile(ResponseFile file) =>
      _removeLink(file.linkId);

  Future<ResponseFailure?> _removeLink(
    String linkId, {
    bool silent = false,
  }) async {
    if (!silent && !canChangeFiles) {
      return const ResponseFailure(ResponseFailureKind.network);
    }
    if (_busyLinks.contains(linkId)) return null;
    _busyLinks.add(linkId);
    _emit();
    try {
      final removed = await _responses.removeRequestFile(linkId);
      _connectivity.reportReachable();
      final path = removed.deleteObjectPath;
      if (path != null) await _removeObjects([path]);
      await _afterChange();
      return null;
    } on ResponseFailure catch (f) {
      _report(f);
      if (f.kind == ResponseFailureKind.linkNotFound) await refresh();
      return f;
    } finally {
      _busyLinks.remove(linkId);
      _emit();
    }
  }

  /// "Usar este documento" (4.1). `null` = ligado.
  Future<ResponseFailure?> useSuggestion(String requestItemId) async {
    final s = _suggestions[requestItemId];
    if (s == null) return null;
    if (!canChangeFiles) {
      return const ResponseFailure(ResponseFailureKind.network);
    }
    if (_busyLinks.contains(requestItemId)) return null;
    _busyLinks.add(requestItemId);
    _emit();
    try {
      await _responses.attachArchiveFile(
        requestId: requestId,
        requestItemId: requestItemId,
        fileId: s.fileId,
      );
      _connectivity.reportReachable();
      _suggestions = {..._suggestions}..remove(requestItemId);
      await _afterChange();
      return null;
    } on ResponseFailure catch (f) {
      _report(f);
      if (f.kind == ResponseFailureKind.fileNotFound) {
        _suggestions = {..._suggestions}..remove(requestItemId);
      }
      return f;
    } finally {
      _busyLinks.remove(requestItemId);
      _emit();
    }
  }

  /// "Carregar outro": recusa a sugestão (só neste ecrã).
  void dismissSuggestion(String requestItemId) {
    _dismissed.add(requestItemId);
    _emit();
  }

  /// "Está usado em" (diálogo de apagar).
  Future<List<FileUsage>> fileUsage(String fileId) =>
      _responses.fileUsage(fileId);

  /// "Apagar documento" (4.3): em qualquer etapa e mesmo com acesso
  /// retirado. `null` = apagado; senão "Não foi possível apagar…".
  Future<ResponseFailure?> deleteFromDossier(String fileId) async {
    if (!online) return const ResponseFailure(ResponseFailureKind.network);
    if (_busyLinks.contains(fileId)) return null;
    _busyLinks.add(fileId);
    _emit();
    try {
      final deleted = await _responses.deleteMyFile(fileId);
      _connectivity.reportReachable();
      final path = deleted.deleteObjectPath;
      if (path != null) await _removeObjects([path]);
      _suggestions = {
        for (final e in _suggestions.entries)
          if (e.value.fileId != fileId) e.key: e.value,
      };
      await _afterChange();
      return null;
    } on ResponseFailure catch (f) {
      _report(f);
      return f;
    } finally {
      _busyLinks.remove(fileId);
      _emit();
    }
  }

  // ---- Envio ----------------------------------------------------------------

  /// "Enviar" no diálogo de confirmação (5.2 e 5.3). Um só envio de cada
  /// vez (duplo toque não envia duas vezes; o servidor também o garante).
  Future<bool> submit() async {
    if (_submit == SubmitPhase.submitting || !canSubmit) return false;
    _submit = SubmitPhase.submitting;
    _submitFailure = null;
    _missingItemIds = const [];
    _emit();
    try {
      for (final d in _drafts.values) {
        if (!await d.flush()) {
          throw d.failure ?? const ResponseFailure(ResponseFailureKind.network);
        }
      }
      final result = await _responses.submit(requestId);
      _connectivity.reportReachable();
      _submitResult = result;
      _submit = SubmitPhase.submitted;
      _emit();
      await _refreshAfterSubmit();
      return true;
    } on ResponseFailure catch (f) {
      _report(f);
      _submitFailure = f;
      _submit = SubmitPhase.failed;
      if (f.kind == ResponseFailureKind.incomplete ||
          f.kind == ResponseFailureKind.fileMissing) {
        _missingItemIds = f.itemIds;
        await refresh();
      }
      _emit();
      return false;
    }
  }

  Future<void> _refreshAfterSubmit() async {
    try {
      final d = await _requests.request(requestId);
      if (d != null) _detail = d;
      await _reload(withExtras: false);
    } on Object {
      // O envio está feito; a leitura fica para "Tentar de novo".
    }
    _emit();
  }

  // ---- Interno --------------------------------------------------------------

  AnswerDraft _newDraft(String requestItemId) {
    final row = rowFor(requestItemId);
    return AnswerDraft(
      repository: _responses,
      connectivity: _connectivity,
      requestItemId: requestItemId,
      initialText: row?.textValue ?? '',
      savedAt: row?.textUpdatedAt,
      delay: autosaveDelay,
      now: _now,
      onSaved: (saved) {
        if (_disposed) return;
        final before = rowFor(requestItemId)?.state;
        final now = saved.answered
            ? ItemResponseState.answered
            : ItemResponseState.toAnswer;
        // Só o progresso muda quando o item passa a (ou deixa de estar)
        // respondido.
        if (before != now) unawaited(_refreshProgress());
        _emit();
      },
      onFailure: _report,
    )..addListener(_emit);
  }

  Future<void> _refreshProgress() async {
    try {
      final p = await _responses.progress([requestId]);
      _progress = p[requestId] ?? _progress;
      _rows = await _responses.responses(requestId);
      _reconcileTasks();
    } on ResponseFailure catch (f) {
      _report(f);
    }
    _emit();
  }

  /// Depois de uma mudança confirmada: respostas e progresso do servidor.
  Future<void> _afterChange() async {
    try {
      await _reload(withExtras: false);
      _usage = await _optional(_responses.storageUsage()) ?? _usage;
    } on ResponseFailure catch (f) {
      _report(f);
    }
    _emit();
  }

  void _report(ResponseFailure f) {
    switch (f.kind) {
      case ResponseFailureKind.network:
        _connectivity.reportNetworkFailure();
      case ResponseFailureKind.accessWithdrawn:
        _interruption = RespondInterruption.accessWithdrawn;
        _failActiveUploads();
      case ResponseFailureKind.requestLocked:
      case ResponseFailureKind.alreadySubmitted:
        if (_submit != SubmitPhase.submitted) {
          _interruption = RespondInterruption.alreadySent;
          _sentElsewhereAt = f.sentAt ?? _progress?.documentsSentAt;
          _failActiveUploads();
          unawaited(_refreshAfterSubmit());
        }
      default:
        break;
    }
  }

  /// O pedido fechou ou o acesso saiu: os uploads em curso não chegam a
  /// "Carregado" (o servidor recusaria o registo) e o ecrã fica só com os
  /// estados. Os objetos já carregados são apagados pelo próprio upload
  /// cancelado ou pela limpeza seguinte.
  void _failActiveUploads() {
    for (final t in _tasks) {
      if (t.active) t.cancelRequested = true;
    }
    _tasks.clear();
  }

  void _emit() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    for (final d in _drafts.values) {
      // Sair do ecrã grava o que estiver por gravar (ver AnswerDraft.dispose).
      d.removeListener(_emit);
      d.dispose();
    }
    for (final t in _tasks) {
      t.cancelRequested = true;
    }
    super.dispose();
  }
}
