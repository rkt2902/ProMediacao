import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../../app/connectivity.dart';
import '../../extraction/extraction.dart';
import '../data/file_bytes_loader.dart';
import '../domain/document_hints.dart';
import '../domain/file_storage.dart';
import '../domain/reopen_models.dart';
import '../domain/request_models.dart';
import '../domain/requests_repository.dart';
import '../domain/response_models.dart';
import '../domain/responses_repository.dart';
import 'answer_draft.dart';
import 'file_preparation.dart';
import 'file_upload.dart';
import 'upload_verification.dart';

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
///
/// 004a (com [ClientUploadVerifier]): verificação no envio (2.6 a 2.20). O
/// upload começa logo; a verificação rápida corre em paralelo sobre os bytes
/// originais e a pesada entra na fila depois de "Carregado". Bloqueio retira
/// o ficheiro do servidor ([withdrawnFor]); dúvida fica carregada
/// ([keepFile] / [replaceFile]); o lado do CC em falta é um aviso do item
/// ([itemFlagOf]); [sendFlags] é a lista da confirmação antes de enviar.
/// Etapa 2 com itens pedidos de novo ([reopenMode]): só esses itens se
/// editam e "Enviar ao escritório" faz o novo envio (`resubmit_request`).
/// Sem verificador, tudo fica como na 003.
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
    this._verifier,
  }) : _now = now ?? DateTime.now {
    _connectivity.addListener(_onConnectivity);
  }

  final RequestsRepository _requests;
  final ResponsesRepository _responses;
  final RequestFileStorage _storage;
  final FilePreparer _preparer;
  final AppConnectivity _connectivity;
  final DateTime Function() _now;
  final ClientUploadVerifier? _verifier;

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

  // 004a
  List<ReopenedItem> _reopened = const [];
  ResubmitResult? _resubmitResult;
  final Map<String, FileVerification> _verifications = {};
  final List<WithdrawnFile> _withdrawn = [];
  final Map<String, _Withdrawal> _pendingWithdrawals = {};
  final Map<String, ItemFlag> _itemFlags = {};
  final Map<String, WordOrigin> _wordOrigins = {};
  final Set<String> _reverified = {};
  RequestContacts? _contacts;
  bool _contactsLoaded = false;
  final StreamController<VerificationBatchDone> _batchDone =
      StreamController<VerificationBatchDone>.broadcast();
  final List<String> _batchLinks = [];
  Duration _batchLongest = Duration.zero;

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

  RequestStage get _stage =>
      _progress?.stage ?? _detail?.stage ?? RequestStage.created;

  /// Etapa 2 ou mais: só leitura (exceto os itens pedidos de novo).
  bool get locked =>
      (_stage != RequestStage.created && !reopenMode) ||
      _submit == SubmitPhase.submitted ||
      _interruption == RespondInterruption.alreadySent;

  /// 004a: etapa 2 com itens pedidos de novo pelo mediador (2.2): só esses
  /// se editam e o envio é o novo envio.
  bool get reopenMode =>
      _stage == RequestStage.documentsSent &&
      _reopened.isNotEmpty &&
      _submit != SubmitPhase.submitted;

  /// Itens pedidos de novo, à espera do cliente, por ordem.
  List<ReopenedItem> get reopenedItems => _reopened;

  ReopenedItem? reopenedItem(String? requestItemId) {
    for (final r in _reopened) {
      if (r.requestItemId == requestItemId) return r;
    }
    return null;
  }

  /// Resultado do novo envio (etapa 2).
  ResubmitResult? get resubmitResult => _resubmitResult;

  /// O item aceita respostas agora: etapa 1, ou item reaberto na etapa 2.
  bool isItemEditable(String? requestItemId) =>
      canEdit && _answerable(requestItemId);

  /// Como [isItemEditable], mas sem olhar para o envio em curso (as flags
  /// marcam-se durante o envio).
  bool _answerable(String? requestItemId) =>
      _load == RespondLoad.ready &&
      !locked &&
      !accessWithdrawn &&
      !refused &&
      (!reopenMode || reopenedItem(requestItemId) != null);

  bool get accessWithdrawn =>
      (_detail?.accessWithdrawn ?? false) ||
      _interruption == RespondInterruption.accessWithdrawn;

  /// O escritório recusou o pedido (6.3): nada para responder.
  bool get refused => _detail?.refused ?? false;

  /// Controlos de resposta visíveis (1.4).
  bool get canEdit =>
      _load == RespondLoad.ready &&
      !locked &&
      !accessWithdrawn &&
      !refused &&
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

  // ---- 004a: verificação no envio -------------------------------------------

  /// Há verificação no envio (motor disponível neste ecrã).
  bool get verifies => _verifier != null;

  /// Estado da verificação de um ficheiro carregado; null = sem verificação
  /// (como na 003, ou ficheiro do arquivo).
  FileVerification? verificationOf(String linkId) => _verifications[linkId];

  /// Imagem convertida de um Word ("Imagem 1 · frente").
  WordOrigin? wordOriginOf(String linkId) => _wordOrigins[linkId];

  /// Ficheiros retirados por bloqueio no item (linha riscada, "Retirado").
  List<WithdrawnFile> withdrawnFor(String? requestItemId) => [
    for (final w in _withdrawn)
      if (w.requestItemId == requestItemId) w,
  ];

  /// Aviso destacado do item (lado do CC em falta, 2.10).
  ItemFlag? itemFlagOf(String? requestItemId) =>
      requestItemId == null ? null : _itemFlags[requestItemId];

  /// Ficheiros na fila ou a verificar.
  bool get hasPendingVerifications =>
      _verifications.values.any((v) => v.pending) ||
      _pendingWithdrawals.isNotEmpty ||
      _verifications.values.any(
        (v) => v.phase == VerificationPhase.withdrawing,
      );

  /// "A enviar {n} ficheiros" (a preparar ou a enviar).
  int get uploadingFileCount => _tasks.where((t) => t.active).length;

  /// "a verificar {n} ficheiros…" (na fila ou a verificar).
  int get verifyingFileCount => _verifications.values
      .where((v) => v.pending || v.phase == VerificationPhase.withdrawing)
      .length;

  /// Itens sem resposta por causa de um bloqueio ("O Cartão de Cidadão
  /// precisa de outro ficheiro.").
  List<String> get blockedItemIds => [
    for (final r in _rows)
      if (r.requestItemId != null &&
          withdrawnFor(r.requestItemId).isNotEmpty &&
          r.visibleFiles.isEmpty &&
          !tasksFor(r.requestItemId).any((t) => t.holdsSlot))
        r.requestItemId!,
  ];

  /// Linha de estado do item ("A verificar · 1 de 2 verificados").
  ItemVerificationSummary summaryFor(String? requestItemId) {
    final row = rowFor(requestItemId);
    final vs = [
      for (final f in row?.visibleFiles ?? const <ResponseFile>[])
        if (_verifications[f.linkId] != null) _verifications[f.linkId]!,
    ];
    final flag = itemFlagOf(requestItemId);
    return ItemVerificationSummary(
      uploading: tasksFor(requestItemId).where((t) => t.active).length,
      queued: vs.where((v) => v.phase == VerificationPhase.queued).length,
      verifying: vs
          .where(
            (v) =>
                v.phase == VerificationPhase.verifying ||
                v.phase == VerificationPhase.withdrawing,
          )
          .length,
      verified: vs.where((v) => !v.pending).length,
      total: vs.length,
      withWarning:
          flag != null ||
          vs.any(
            (v) =>
                v.phase == VerificationPhase.doubt ||
                v.phase == VerificationPhase.kept,
          ),
      withdrawn: withdrawnFor(requestItemId).length,
    );
  }

  /// Documentos que entram na confirmação antes de enviar (2.20), pela
  /// ordem do pedido. Vazio = envia com a confirmação da 003.
  List<SendFlag> get sendFlags {
    final out = <SendFlag>[];
    for (final r in _rows) {
      final id = r.requestItemId;
      if (!_answerable(id)) continue;
      final flag = itemFlagOf(id);
      if (flag != null) {
        out.add(
          SendFlag(
            requestItemId: id,
            reason: SendFlagReason.itemFlag,
            checkKind: flag.checkKind,
          ),
        );
      }
      for (final f in r.visibleFiles) {
        if (f.sent) continue;
        final v = _verifications[f.linkId];
        if (v == null) continue;
        final reason = switch (v.phase) {
          VerificationPhase.doubt => SendFlagReason.doubt,
          VerificationPhase.kept => SendFlagReason.kept,
          VerificationPhase.notRun => SendFlagReason.notRun,
          _ => null,
        };
        if (reason == null) continue;
        out.add(
          SendFlag(
            requestItemId: id,
            reason: reason,
            checkKind: reason == SendFlagReason.notRun
                ? CheckKind.verificacaoNaoCorreu
                : (v.markedKind ??
                      v.doubtKind ??
                      CheckKind.verificacaoNaoCorreu),
            linkId: f.linkId,
            fileName: f.name ?? v.name,
          ),
        );
      }
    }
    return out;
  }

  /// No fim de cada conjunto de verificações (para o toast, 2.18).
  Stream<VerificationBatchDone> get verificationsDone => _batchDone.stream;

  /// Contactos do mediador para "Fale com o seu mediador" (carregados no
  /// primeiro bloqueio que os oferece, ou por [loadContacts]).
  RequestContacts? get contacts => _contacts;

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

  /// "Faltam n de N itens." (etapa 2: itens reabertos sem resposta nova).
  int get missingCount => reopenMode
      ? _reopened.where((r) => !r.ready).length
      : _progress?.missingCount ?? 0;

  /// "Enviar ao escritório" ativo (5.1): tudo respondido ou coberto (ou,
  /// na etapa 2, todos os reabertos com resposta nova), sem uploads nem
  /// verificações em curso, sem textos por gravar, com ligação.
  bool get canSubmit =>
      canChangeFiles &&
      (reopenMode
          ? _reopened.every((r) => r.ready)
          : (_progress?.isComplete ?? false)) &&
      !hasActiveUploads &&
      !hasPendingVerifications &&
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
      _reverifyLoaded();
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
    await _loadReopened();
    _pruneVerifications();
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
    _recheckAllSides();
    _reverifyLoaded();
  }

  /// Etapa 2: itens pedidos de novo (vazio noutras etapas).
  Future<void> _loadReopened() async {
    if (_stage != RequestStage.documentsSent) {
      _reopened = const [];
      return;
    }
    final r = await _optional(_responses.reopenedItems(requestId));
    if (r != null) _reopened = r;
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
    if (!isItemEditable(requestItemId) || files.isEmpty) return const [];
    _onNewFilesInItem(requestItemId);
    final created = _spawn(
      requestItemId,
      files,
      replacesLinkId: replacesLinkId,
    );
    _emit();
    return created;
  }

  /// Uma tarefa por ficheiro (só o primeiro substitui [replacesLinkId]).
  List<UploadTask> _spawn(
    String? requestItemId,
    List<PickedDocument> files, {
    String? replacesLinkId,
    String? wordName,
  }) {
    final row = rowFor(requestItemId);
    var used =
        (row?.visibleFiles.length ?? 0) +
        tasksFor(requestItemId).where((t) => t.holdsSlot).length;
    // Substituir liberta o lugar do ficheiro antigo.
    if (replacesLinkId != null) used -= 1;
    final created = <UploadTask>[];
    for (var i = 0; i < files.length; i++) {
      final f = files[i];
      final t = UploadTask(
        localId: 'u${_taskSeq++}',
        requestItemId: requestItemId,
        picked: f,
        replacesLinkId: i == 0 ? replacesLinkId : null,
        wordOrigin: wordName == null
            ? null
            : WordOrigin(wordName: wordName, index: i, count: files.length),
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
    return created;
  }

  /// "Substituir" (2.11): carrega o novo e troca-o pelo antigo no servidor
  /// (`replace_request_file`, atómico).
  UploadTask? replaceFile(ResponseFile old, PickedDocument file) {
    final row = _rows.where((r) => r.files.any((f) => f.linkId == old.linkId));
    if (row.isEmpty) return null;
    final v = _verifications[old.linkId];
    final kind = v?.doubtKind;
    if (v != null && v.phase == VerificationPhase.doubt && kind != null) {
      // "Carregar outra" numa dúvida (2.17).
      _recordCheck(
        UploadCheckOutcome.aviso,
        kind,
        UploadCheckChoice.carregarOutra,
      );
    }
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
    task
      ..checkBytes = null
      ..quickCheck = null;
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
          var source = t.picked;
          final v = _verifier;
          if (v != null && t.originalSize! <= FilePreparer.maxInputBytes) {
            // 004a: os bytes originais servem a verificação (antes da
            // compressão, 2.7) e o Word converte-se aqui (2.16).
            final bytes = await t.picked.read();
            if (t.cancelRequested) return;
            final kind = detectFileKind(
              bytes,
              mimeType: t.picked.mimeType ?? '',
              fileName: t.picked.name,
            );
            if (kind == FileKind.word || kind == FileKind.legacyWord) {
              await _convertWord(t, bytes, kind);
              return;
            }
            source = PickedDocument(
              name: t.picked.name,
              mimeType: t.picked.mimeType,
              length: () async => bytes.length,
              read: () async => bytes,
            );
            final mime = _checkMime(kind, bytes);
            if (mime != null) {
              t
                ..checkBytes = bytes
                ..checkMime = mime
                ..quickCheck = v.quick(
                  t.localId,
                  bytes,
                  mime,
                  t.picked.name,
                  _expectedFor(t.requestItemId),
                );
            }
          }
          t.prepared = await _preparer.prepare(source);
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
      final replaced = t.replacesLinkId;
      final AttachedFile attached;
      try {
        if (replaced != null) {
          // Troca atómica no servidor: o antigo só sai se o novo entrar.
          final r = await _responses.replaceRequestFile(
            linkId: replaced,
            objectName: path,
            originalName: t.name,
          );
          attached = r.attached;
          final old = r.deleteObjectPath;
          if (old != null) await _removeObjects([old]);
        } else {
          attached = await _responses.attachNewFile(
            requestId: requestId,
            requestItemId: t.requestItemId,
            objectName: path,
            originalName: t.name,
          );
        }
      } on ResponseFailure catch (f) {
        if (f.kind == ResponseFailureKind.linkNotFound && replaced != null) {
          // Já substituída (resposta perdida numa repetição) ou já não é
          // sua: recarregar; o objeto novo pode estar registado, fica.
          t.phase = UploadPhase.done;
          _tasks.remove(t);
          await refresh();
          return;
        }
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
      if (t.cancelRequested && replaced == null) {
        // Cancelado enquanto o servidor registava: desfaz a ligação (numa
        // substituição o antigo já saiu, o novo fica).
        t
          ..checkBytes = null
          ..quickCheck = null;
        await _undoAttach(attached);
        return;
      }
      t.phase = UploadPhase.done;
      _tasks.remove(t);
      if (replaced != null) _verifications.remove(replaced);
      final origin = t.wordOrigin;
      if (origin != null) _wordOrigins[attached.linkId] = origin;
      _startVerification(t, attached);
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
  /// [sendAnyway]: "Enviar assim" na confirmação com flags (2.20, conta na
  /// métrica). Na etapa 2 é o novo envio (`resubmit_request`).
  Future<bool> submit({bool sendAnyway = false}) async {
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
      // 004a: as flags seguem como "Enviado com aviso" (2.12, 2.20).
      await _markFlagsForSending();
      if (sendAnyway) {
        await _recordCheckNow(
          UploadCheckOutcome.confirmacao,
          'antes_de_enviar',
          UploadCheckChoice.enviarAssim,
        );
      }
      if (reopenMode) {
        final r = await _responses.resubmit(requestId);
        _connectivity.reportReachable();
        _resubmitResult = r;
        if (r.deleteObjectPaths.isNotEmpty) {
          await _removeObjects(r.deleteObjectPaths);
        }
        _submit = SubmitPhase.submitted;
        _emit();
        await _refreshAfterSubmit();
        return true;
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
      } else if (f.kind == ResponseFailureKind.nothingToResubmit) {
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

  // ---- 004a: verificação no envio (ações) -------------------------------

  /// "Manter esta" / "Manter este" numa dúvida (2.12): marca "Enviado com
  /// aviso" no servidor. `null` = marcado; senão a falha para o item.
  Future<ResponseFailure?> keepFile(String linkId) async {
    final v = _verifications[linkId];
    final kind = v?.doubtKind;
    if (v == null || kind == null || v.phase != VerificationPhase.doubt) {
      return null;
    }
    if (v.marking) return null;
    if (!canChangeFiles) {
      return const ResponseFailure(ResponseFailureKind.network);
    }
    v.marking = true;
    _emit();
    try {
      final m = await _responses.setFileCheck(linkId, kind);
      _connectivity.reportReachable();
      v
        ..markedKind = m.checkKind ?? kind
        ..phase = VerificationPhase.kept;
      _recordCheck(UploadCheckOutcome.aviso, kind, UploadCheckChoice.manter);
      return null;
    } on ResponseFailure catch (f) {
      _report(f);
      if (f.kind == ResponseFailureKind.linkNotFound) await refresh();
      return f;
    } finally {
      v.marking = false;
      _emit();
    }
  }

  /// "Manter assim" no aviso do item (lado do CC): fica na confirmação antes
  /// de enviar e segue marcado com "Enviar assim".
  void keepItemFlag(String requestItemId) {
    final flag = _itemFlags[requestItemId];
    if (flag == null || flag.kept) return;
    flag.kept = true;
    _recordCheck(
      UploadCheckOutcome.aviso,
      flag.checkKind,
      UploadCheckChoice.manter,
    );
    _emit();
  }

  /// "Acha que está correto? Fale com o seu mediador" num bloqueio: conta
  /// na métrica e devolve os contactos (D6).
  Future<RequestContacts?> contactMediator(String? requestItemId) async {
    final w = withdrawnFor(requestItemId);
    if (w.isNotEmpty) {
      _recordCheck(
        UploadCheckOutcome.bloqueio,
        w.last.issue.code,
        UploadCheckChoice.falarMediador,
      );
    }
    return loadContacts();
  }

  /// Telefone e email do mediador do pedido (uma vez por ecrã).
  Future<RequestContacts?> loadContacts() async {
    if (_contactsLoaded) return _contacts;
    try {
      _contacts = await _responses.requestContacts(requestId);
      _contactsLoaded = true;
      _emit();
    } on ResponseFailure catch (f) {
      _report(f);
    }
    return _contacts;
  }

  /// "Rever documentos" na confirmação antes de enviar (2.20): só a métrica
  /// (o ecrã leva ao primeiro item da lista).
  void chooseReviewDocuments() => _recordCheck(
    UploadCheckOutcome.confirmacao,
    'antes_de_enviar',
    UploadCheckChoice.reverDocumentos,
  );

  /// Volta a tentar retirar os ficheiros bloqueados cuja remoção falhou.
  Future<void> retryWithdrawals() async {
    for (final w in List.of(_pendingWithdrawals.values)) {
      await _withdraw(w.verification, w.issue, w.recognized);
    }
  }

  // ---- 004a: verificação no envio (interno) -----------------------------

  void _onConnectivity() {
    if (_disposed || !online || _pendingWithdrawals.isEmpty) return;
    unawaited(retryWithdrawals());
  }

  DocFamily? _expectedFor(String? requestItemId) {
    final row = rowFor(requestItemId);
    return docFamilyForItem(
      row?.label,
      isConditions: row?.isConditions ?? false,
    );
  }

  static String? _checkMime(FileKind kind, Uint8List bytes) {
    if (kind == FileKind.pdf) return FileMime.pdf;
    if (kind != FileKind.image) return null;
    return switch (FilePreparer.formatFromBytes(bytes)) {
      DetectedFormat.png => FileMime.png,
      DetectedFormat.heic => 'image/heic',
      _ => FileMime.jpeg,
    };
  }

  /// O cliente escolheu outro ficheiro para o item: as linhas retiradas e
  /// os Word recusados saem (contam como "Carregar outra"); o aviso do item
  /// conta como "Carregar outra" e volta a ser avaliado no fim.
  void _onNewFilesInItem(String? requestItemId) {
    for (final w in withdrawnFor(requestItemId)) {
      _recordCheck(
        UploadCheckOutcome.bloqueio,
        w.issue.code,
        UploadCheckChoice.carregarOutra,
      );
    }
    _withdrawn.removeWhere((w) => w.requestItemId == requestItemId);
    final words = [
      for (final t in tasksFor(requestItemId))
        if (t.phase == UploadPhase.rejected &&
            (t.rejection == FileRejection.legacyWord ||
                t.rejection == FileRejection.wordWithoutImages))
          t,
    ];
    for (final t in words) {
      _recordCheck(
        UploadCheckOutcome.bloqueio,
        t.rejection == FileRejection.legacyWord
            ? CheckIssue.docAntigo.code
            : CheckIssue.docxSemImagens.code,
        UploadCheckChoice.carregarOutra,
      );
      _tasks.remove(t);
    }
    final flag = itemFlagOf(requestItemId);
    if (flag != null && !flag.kept) {
      _recordCheck(
        UploadCheckOutcome.aviso,
        flag.checkKind,
        UploadCheckChoice.carregarOutra,
      );
    }
  }

  /// Word: `.doc` recusado; `.docx` passa a uma tarefa por imagem (JPG),
  /// cada uma comprimida e verificada como foto (2.16).
  Future<void> _convertWord(
    UploadTask t,
    Uint8List bytes,
    FileKind kind,
  ) async {
    if (kind == FileKind.legacyWord) {
      _reject(t, FileRejection.legacyWord);
      return;
    }
    final conv = await _verifier!.convertWord(t.localId, bytes, t.picked.name);
    if (t.cancelRequested || _disposed) return;
    if (conv.block == CheckIssue.docAntigo) {
      _reject(t, FileRejection.legacyWord);
      return;
    }
    if (conv.block != null || conv.images.isEmpty) {
      _reject(t, FileRejection.wordWithoutImages);
      return;
    }
    _tasks.remove(t);
    final dot = t.picked.name.lastIndexOf('.');
    final base = dot > 0 ? t.picked.name.substring(0, dot) : t.picked.name;
    final n = conv.images.length;
    _spawn(
      t.requestItemId,
      [
        for (var i = 0; i < n; i++)
          PickedDocument.bytes(
            n == 1 ? '$base.jpg' : '$base (imagem ${i + 1}).jpg',
            conv.images[i].jpeg,
            mime: FileMime.jpeg,
          ),
      ],
      replacesLinkId: t.replacesLinkId,
      wordName: t.picked.name,
    );
    _emit();
  }

  /// Depois de "Carregado": a verificação rápida (já a correr) e, se for
  /// preciso, a pesada na fila.
  void _startVerification(UploadTask t, AttachedFile attached) {
    final bytes = t.checkBytes;
    final quick = t.quickCheck;
    final mime = t.checkMime;
    t
      ..checkBytes = null
      ..quickCheck = null;
    if (_verifier == null || bytes == null || quick == null || mime == null) {
      return;
    }
    final v =
        FileVerification(
            linkId: attached.linkId,
            requestItemId: t.requestItemId,
            name: attached.originalName.isEmpty
                ? t.name
                : attached.originalName,
            isPhoto: mime != FileMime.pdf,
            wordOrigin: t.wordOrigin,
            sizeBytes: bytes.length,
          )
          ..bytes = bytes
          ..mime = mime;
    _verifications[v.linkId] = v;
    _batchLinks.add(v.linkId);
    unawaited(_verify(v, quick));
  }

  Future<void> _verify(FileVerification v, Future<FileCheck> quick) async {
    final sw = Stopwatch()..start();
    final expected = _expectedFor(v.requestItemId);
    var check = await quick;
    if (_disposed) return;
    final heavy = check.heavy;
    final bytes = v.bytes;
    if (check.block == null &&
        check.completed &&
        heavy != null &&
        bytes != null &&
        _verifications[v.linkId] == v) {
      v.phase = VerificationPhase.queued;
      _emit();
      final deep = await _verifier!.deep(
        v.linkId,
        bytes,
        v.mime ?? FileMime.jpeg,
        v.name,
        expected,
        heavy,
        onStart: () {
          if (v.phase == VerificationPhase.queued) {
            v.phase = VerificationPhase.verifying;
            _emit();
          }
        },
      );
      if (_disposed) return;
      check = check.merge(deep);
    }
    v
      ..elapsed = sw.elapsed
      ..bytes = null;
    // Removido ou substituído entretanto: o resultado já não interessa.
    if (_verifications[v.linkId] != v) {
      _batchLinks.remove(v.linkId);
      return;
    }
    final block = check.block;
    if (block != null) {
      await _withdraw(v, block, check.recognized);
    } else {
      v
        ..reading = check.reading
        ..sidesReliable = check.sidesReliable
        ..scannedPdf = check.issues.contains(CheckIssue.pdfDigitalizado)
        ..warnings = [
          for (final i in check.warnings)
            if (i.serverCode) i,
        ];
      v.phase = v.warnings.isNotEmpty
          ? VerificationPhase.doubt
          : check.completed
          ? VerificationPhase.verified
          : VerificationPhase.notRun;
    }
    _checkItemSides(v.requestItemId);
    _maybeFinishBatch(v);
    _emit();
  }

  /// Bloqueio (defeito certo): a app retira o ficheiro do servidor; só
  /// depois de o servidor confirmar aparece "Retirado".
  Future<void> _withdraw(
    FileVerification v,
    CheckIssue issue,
    DocFamily? recognized,
  ) async {
    v.phase = VerificationPhase.withdrawing;
    _pendingWithdrawals.remove(v.linkId);
    _emit();
    try {
      final removed = await _responses.removeRequestFile(v.linkId);
      _connectivity.reportReachable();
      final path = removed.deleteObjectPath;
      if (path != null) await _removeObjects([path]);
    } on ResponseFailure catch (f) {
      if (f.kind != ResponseFailureKind.linkNotFound) {
        _report(f);
        if (f.kind == ResponseFailureKind.network ||
            f.kind == ResponseFailureKind.unknown) {
          // Fica por retirar: "Enviar ao escritório" espera (nunca segue).
          _pendingWithdrawals[v.linkId] = _Withdrawal(v, issue, recognized);
        }
        _emit();
        return;
      }
    }
    _verifications.remove(v.linkId);
    _withdrawn.add(
      WithdrawnFile(
        requestItemId: v.requestItemId,
        name: v.name,
        issue: issue,
        at: _now(),
        sizeBytes: v.sizeBytes,
        recognized: recognized,
        expected: _expectedFor(v.requestItemId),
        wordOrigin: v.wordOrigin,
      ),
    );
    final w = _withdrawn.last;
    if (w.offersMediator) unawaited(loadContacts());
    await _afterChange();
  }

  /// Lado do CC em falta pelos campos esperados (2.10), depois de todos os
  /// ficheiros do item verificados; só com ficheiros `sidesReliable`.
  void _checkItemSides(String? requestItemId) {
    if (requestItemId == null || _verifier == null) return;
    final row = rowFor(requestItemId);
    if (row == null || docFamilyForItem(row.label) != DocFamily.cc) return;
    if (tasksFor(requestItemId).any((t) => t.active)) return;
    final live = {for (final f in row.visibleFiles) f.linkId};
    final vs = [
      for (final v in _verifications.values)
        if (v.requestItemId == requestItemId && live.contains(v.linkId)) v,
    ];
    if (vs.any((v) => v.pending || v.phase == VerificationPhase.withdrawing)) {
      return;
    }
    final readings = [
      for (final v in vs)
        if (v.sidesReliable && v.reading != null) v.reading!,
    ];
    final kind = readings.isEmpty ? null : checkCcSides(readings).checkKind;
    if (kind == null) {
      _itemFlags.remove(requestItemId);
    } else if (_itemFlags[requestItemId]?.checkKind != kind) {
      _itemFlags[requestItemId] = ItemFlag(
        requestItemId: requestItemId,
        checkKind: kind,
      );
    }
  }

  void _recheckAllSides() {
    for (final r in _rows) {
      if (r.requestItemId != null) _checkItemSides(r.requestItemId);
    }
  }

  /// Ficheiros que saíram do servidor (removidos, substituídos) deixam de
  /// ter verificação.
  void _pruneVerifications() {
    final live = {
      for (final r in _rows)
        for (final f in r.visibleFiles) f.linkId,
    };
    _verifications.removeWhere(
      (id, v) =>
          !live.contains(id) &&
          v.phase != VerificationPhase.withdrawing &&
          !_pendingWithdrawals.containsKey(id),
    );
    _wordOrigins.removeWhere((id, _) => !live.contains(id));
  }

  /// 2.19: ficheiros carregados noutra visita (sem resultado em memória)
  /// voltam a ser verificados; os já marcados ficam "Com aviso".
  void _reverifyLoaded() {
    final verifier = _verifier;
    if (verifier == null) return;
    for (final r in _rows) {
      if (!_answerable(r.requestItemId)) continue;
      for (final f in r.visibleFiles) {
        if (f.sent || f.fromArchive || f.removed) continue;
        if (_verifications.containsKey(f.linkId)) continue;
        if (!_reverified.add(f.linkId)) continue;
        final v = FileVerification(
          linkId: f.linkId,
          requestItemId: r.requestItemId,
          name: f.name ?? '',
          isPhoto: !f.isPdf,
          sizeBytes: f.sizeBytes,
          phase: VerificationPhase.queued,
        )..mime = f.mimeType;
        if (f.checkKind != null) {
          v
            ..markedKind = f.checkKind
            ..warnings = const []
            ..phase = VerificationPhase.kept;
          _verifications[f.linkId] = v;
          continue;
        }
        final loader = verifier.loader;
        if (loader == null) continue;
        _verifications[f.linkId] = v;
        _batchLinks.add(f.linkId);
        unawaited(_reverify(v, f.fileId, loader));
      }
    }
  }

  Future<void> _reverify(
    FileVerification v,
    String fileId,
    FileBytesLoader loader,
  ) async {
    Uint8List bytes;
    try {
      bytes = await loader.load(fileId);
    } on ResponseFailure {
      if (_disposed || _verifications[v.linkId] != v) return;
      v.phase = VerificationPhase.notRun;
      _checkItemSides(v.requestItemId);
      _maybeFinishBatch(v);
      _emit();
      return;
    }
    if (_disposed || _verifications[v.linkId] != v) return;
    final mime =
        v.mime ??
        _checkMime(detectFileKind(bytes, fileName: v.name), bytes) ??
        FileMime.jpeg;
    v
      ..bytes = bytes
      ..mime = mime
      ..phase = VerificationPhase.verifying;
    _emit();
    await _verify(
      v,
      _verifier!.quick(
        v.linkId,
        bytes,
        mime,
        v.name,
        _expectedFor(v.requestItemId),
      ),
    );
  }

  /// Quando não há mais nada a enviar nem a verificar, avisa o ecrã uma vez
  /// (toast só se demorou mais de 5 s e o ficheiro está fora da janela).
  void _maybeFinishBatch(FileVerification v) {
    if (v.elapsed > _batchLongest) _batchLongest = v.elapsed;
    if (hasActiveUploads || _verifications.values.any((x) => x.pending)) {
      return;
    }
    if (_batchLinks.isEmpty || _batchDone.isClosed) return;
    final attention = <String?>[
      for (final r in _rows)
        if (_needsAttention(r.requestItemId)) r.requestItemId,
    ];
    _batchDone.add(
      VerificationBatchDone(
        linkIds: List.of(_batchLinks),
        attentionItemIds: attention,
        longest: _batchLongest,
      ),
    );
    _batchLinks.clear();
    _batchLongest = Duration.zero;
  }

  bool _needsAttention(String? requestItemId) {
    if (withdrawnFor(requestItemId).isNotEmpty) return true;
    final flag = itemFlagOf(requestItemId);
    if (flag != null && !flag.kept) return true;
    final row = rowFor(requestItemId);
    return row != null &&
        row.visibleFiles.any(
          (f) => _verifications[f.linkId]?.phase == VerificationPhase.doubt,
        );
  }

  /// Antes do envio: cada flag sem marca fica marcada na ligação (o mediador
  /// vê "Enviado com aviso"). O aviso do item vai para o primeiro ficheiro
  /// do item ainda sem marca.
  Future<void> _markFlagsForSending() async {
    if (_verifier == null) return;
    for (final f in sendFlags) {
      String? link;
      switch (f.reason) {
        case SendFlagReason.kept:
          continue;
        case SendFlagReason.doubt:
        case SendFlagReason.notRun:
          link = f.linkId;
        case SendFlagReason.itemFlag:
          final row = rowFor(f.requestItemId);
          for (final file in row?.visibleFiles ?? const <ResponseFile>[]) {
            if (file.sent) continue;
            final v = _verifications[file.linkId];
            if (v?.markedKind != null || file.checkKind != null) continue;
            link = file.linkId;
            break;
          }
      }
      if (link == null) continue;
      final v = _verifications[link];
      if (v?.markedKind != null) continue;
      final m = await _responses.setFileCheck(link, f.checkKind);
      v?.markedKind = m.checkKind ?? f.checkKind;
    }
  }

  /// Métrica só com contagens (2.17); falhar não muda nada no ecrã.
  void _recordCheck(
    UploadCheckOutcome outcome,
    String reason,
    UploadCheckChoice choice,
  ) => unawaited(_recordCheckNow(outcome, reason, choice));

  Future<void> _recordCheckNow(
    UploadCheckOutcome outcome,
    String reason,
    UploadCheckChoice choice,
  ) async {
    if (_verifier == null) return;
    try {
      await _responses.recordUploadCheck(requestId, outcome, reason, choice);
    } on ResponseFailure {
      // Só métrica.
    }
  }

  // ---- Interno --------------------------------------------------------------

  AnswerDraft _newDraft(String requestItemId) {
    final row = rowFor(requestItemId);
    final reopened = reopenMode ? reopenedItem(requestItemId) : null;
    return AnswerDraft(
      repository: _responses,
      connectivity: _connectivity,
      requestItemId: requestItemId,
      // Item reaberto: o texto novo é um rascunho (o enviado fica no
      // histórico do mediador).
      initialText: reopened != null
          ? reopened.draftText ?? ''
          : row?.textValue ?? '',
      savedAt: reopened != null ? reopened.draftUpdatedAt : row?.textUpdatedAt,
      delay: autosaveDelay,
      now: _now,
      onSaved: (saved) {
        if (_disposed) return;
        final before = rowFor(requestItemId)?.state;
        final now = saved.answered
            ? ItemResponseState.answered
            : ItemResponseState.toAnswer;
        // Só o progresso muda quando o item passa a (ou deixa de estar)
        // respondido. Na etapa 2 muda o "pronto" do item reaberto.
        if (before != now || reopenMode) unawaited(_refreshProgress());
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
      await _loadReopened();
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
    _verifier?.queue.cancelPending();
  }

  void _emit() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _connectivity.removeListener(_onConnectivity);
    _verifier?.leave([
      for (final t in _tasks) t.localId,
      ..._verifications.keys,
    ]);
    unawaited(_batchDone.close());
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

/// Ficheiro bloqueado cuja remoção falhou (repete com a ligação).
class _Withdrawal {
  const _Withdrawal(this.verification, this.issue, this.recognized);

  final FileVerification verification;
  final CheckIssue issue;
  final DocFamily? recognized;
}
