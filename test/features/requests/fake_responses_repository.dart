import 'dart:async';
import 'dart:typed_data';

import 'package:promediacao/features/requests/data/image_codec.dart';
import 'package:promediacao/features/requests/domain/file_storage.dart';
import 'package:promediacao/features/requests/domain/reopen_models.dart';
import 'package:promediacao/features/requests/domain/request_models.dart';
import 'package:promediacao/features/requests/domain/response_models.dart';
import 'package:promediacao/features/requests/domain/responses_repository.dart';

/// Respostas em memória para os testes (e para os ecrãs das tarefas 3 e 4).
/// Cada chamada fica em [calls]; [failNext] falha a próxima chamada do nome
/// indicado (uma vez); [gates] seguram uma chamada até `complete()`.
class FakeResponsesRepository implements ResponsesRepository {
  FakeResponsesRepository({
    List<ResponseRow>? rows,
    RequestProgress? progressRow,
    this.suggestions = const [],
  }) : rows = rows ?? sampleRows(),
       progressRow = progressRow ?? sampleProgress();

  static const requestId = 'r-auto';
  static const itemCc = 'i-cc';
  static const itemCarta = 'i-carta';
  static const itemMorada = 'i-morada';

  /// Pedido de Automóvel: 2 documentos e 1 dado, nada respondido.
  static List<ResponseRow> sampleRows() => [
    const ResponseRow(
      kind: ResponseRowKind.item,
      requestItemId: itemCc,
      position: 1,
      itemKind: ItemKind.document,
      label: 'Dados do tomador (Cartão de Cidadão)',
      state: ItemResponseState.toAnswer,
      files: [],
    ),
    const ResponseRow(
      kind: ResponseRowKind.item,
      requestItemId: itemCarta,
      position: 2,
      itemKind: ItemKind.document,
      label: 'Carta de condução',
      state: ItemResponseState.toAnswer,
      files: [],
    ),
    const ResponseRow(
      kind: ResponseRowKind.item,
      requestItemId: itemMorada,
      position: 3,
      itemKind: ItemKind.data,
      label: 'Morada',
      state: ItemResponseState.toAnswer,
      files: [],
    ),
  ];

  static RequestProgress sampleProgress({
    int answered = 0,
    RequestStage stage = RequestStage.created,
    DateTime? sentAt,
  }) => RequestProgress(
    requestId: requestId,
    stage: stage,
    documentsSentAt: sentAt,
    itemCount: 3,
    requiredCount: 3,
    answeredCount: answered,
    covered: false,
  );

  List<ResponseRow> rows;
  RequestProgress progressRow;
  List<ArchiveSuggestion> suggestions;
  StorageUsage usage = const StorageUsage(usedBytes: 0, fileCount: 0);
  List<String> pending = const [];
  List<FileUsage> usages = const [];

  final List<String> calls = [];
  final Map<String, ResponseFailure> failNext = {};
  final Map<String, Completer<void>> gates = {};

  /// `attach_new_file` por objeto (repetir devolve a mesma ligação).
  final Map<String, AttachedFile> attachedByObject = {};
  final Map<String, String> savedText = {};

  // 004a
  List<ReopenedItem> reopened = const [];
  List<String> resubmitDeletePaths = const [];
  RequestContacts? contacts;

  /// `set_file_check`: ligação → tipo (null limpa).
  final Map<String, String?> checkMarks = {};

  /// `record_upload_check`: 'outcome/reason/choice'.
  final List<String> recordedChecks = [];
  int _seq = 0;
  DateTime clock = DateTime.utc(2026, 11, 30, 10, 42);

  Future<void> _step(String name) async {
    calls.add(name);
    final g = gates[name];
    if (g != null) await g.future;
    final f = failNext.remove(name);
    if (f != null) throw f;
  }

  int count(String name) => calls.where((c) => c == name).length;

  ResponseRow? _row(String? itemId) {
    for (final r in rows) {
      if (r.requestItemId == itemId) return r;
    }
    return null;
  }

  void _replaceRow(ResponseRow old, ResponseRow next) {
    rows = [for (final r in rows) identical(r, old) ? next : r];
  }

  void _recount() {
    final answered = rows
        .where((r) => !r.isConditions && r.state == ItemResponseState.answered)
        .length;
    progressRow = RequestProgress(
      requestId: progressRow.requestId,
      stage: progressRow.stage,
      documentsSentAt: progressRow.documentsSentAt,
      itemCount: progressRow.itemCount,
      requiredCount: progressRow.requiredCount,
      answeredCount: answered,
      covered: progressRow.covered,
    );
  }

  ResponseRow _withFiles(ResponseRow r, List<ResponseFile> files) =>
      ResponseRow(
        kind: r.kind,
        requestItemId: r.requestItemId,
        position: r.position,
        itemKind: r.itemKind,
        label: r.label,
        state: files.isEmpty
            ? ItemResponseState.toAnswer
            : ItemResponseState.answered,
        textValue: r.textValue,
        textUpdatedAt: r.textUpdatedAt,
        files: files,
      );

  @override
  Future<List<ResponseRow>> responses(String requestId) async {
    await _step('responses');
    return rows;
  }

  @override
  Future<Map<String, RequestProgress>> progress(List<String> ids) async {
    await _step('progress');
    return {
      for (final id in ids)
        if (id == progressRow.requestId) id: progressRow,
    };
  }

  @override
  Future<SavedAnswer> saveItemAnswer(String itemId, String text) async {
    await _step('saveItemAnswer');
    savedText[itemId] = text;
    final r = _row(itemId);
    final answered = text.trim().isNotEmpty;
    if (r != null) {
      _replaceRow(
        r,
        ResponseRow(
          kind: r.kind,
          requestItemId: r.requestItemId,
          position: r.position,
          itemKind: r.itemKind,
          label: r.label,
          state: answered
              ? ItemResponseState.answered
              : ItemResponseState.toAnswer,
          textValue: answered ? text : null,
          textUpdatedAt: answered ? clock : null,
          files: r.files,
        ),
      );
      _recount();
    }
    return SavedAnswer(
      requestItemId: itemId,
      answered: answered,
      updatedAt: answered ? clock : null,
    );
  }

  @override
  Future<AttachedFile> attachNewFile({
    required String requestId,
    required String? requestItemId,
    required String objectName,
    required String originalName,
  }) async {
    await _step('attachNewFile');
    final known = attachedByObject[objectName];
    if (known != null) return known;
    return _link(
      requestItemId,
      fileId: 'f${_seq++}',
      name: originalName,
      path: objectName,
      fromArchive: false,
      key: objectName,
    );
  }

  AttachedFile _link(
    String? itemId, {
    required String fileId,
    required String name,
    required String path,
    required bool fromArchive,
    String? key,
  }) {
    final link = 'l${_seq++}';
    final file = ResponseFile(
      linkId: link,
      fileId: fileId,
      name: name,
      mimeType: path.endsWith('.pdf') ? FileMime.pdf : FileMime.jpeg,
      sizeBytes: 1000,
      addedAt: clock,
      fromArchive: fromArchive,
      storagePath: path,
      sent: false,
    );
    final r = _row(itemId);
    if (r != null) {
      _replaceRow(r, _withFiles(r, [...r.files, file]));
      _recount();
    }
    final a = AttachedFile(
      linkId: link,
      fileId: fileId,
      originalName: name,
      mimeType: file.mimeType!,
      sizeBytes: 1000,
      addedAt: clock,
      fromArchive: fromArchive,
      slotFileCount: (r?.files.length ?? 0) + 1,
      requestBytes: 1000,
      clientBytes: 1000,
    );
    if (key != null) attachedByObject[key] = a;
    return a;
  }

  @override
  Future<AttachedFile> attachArchiveFile({
    required String requestId,
    required String? requestItemId,
    required String fileId,
  }) async {
    await _step('attachArchiveFile');
    final s = suggestions.firstWhere((s) => s.fileId == fileId);
    return _link(
      requestItemId,
      fileId: fileId,
      name: s.originalName,
      path: 'u/$fileId.jpg',
      fromArchive: true,
    );
  }

  /// Objetos já trocados (idempotência do servidor: repetir = linkNotFound).
  @override
  Future<ReplacedFile> replaceRequestFile({
    required String linkId,
    required String objectName,
    required String originalName,
  }) async {
    await _step('replaceRequestFile');
    ResponseRow? row;
    ResponseFile? old;
    for (final r in rows) {
      for (final f in r.files) {
        if (f.linkId == linkId) {
          row = r;
          old = f;
        }
      }
    }
    if (row == null || old == null) {
      throw const ResponseFailure(ResponseFailureKind.linkNotFound);
    }
    _replaceRow(row, _withFiles(row, [...row.files]..remove(old)));
    final attached = _link(
      row.requestItemId,
      fileId: 'f${_seq++}',
      name: originalName,
      path: objectName,
      fromArchive: false,
      key: objectName,
    );
    return ReplacedFile(
      attached: attached,
      replacedLinkId: linkId,
      oldFileDeleted: true,
      deleteObjectPath: old.storagePath,
    );
  }

  @override
  Future<RemovedLink> removeRequestFile(String linkId) async {
    await _step('removeRequestFile');
    String? path;
    for (final r in rows) {
      final f = r.files.where((f) => f.linkId == linkId);
      if (f.isEmpty) continue;
      path = f.first.storagePath;
      _replaceRow(r, _withFiles(r, [...r.files]..remove(f.first)));
    }
    if (path == null) {
      throw const ResponseFailure(ResponseFailureKind.linkNotFound);
    }
    _recount();
    return RemovedLink(
      linkId: linkId,
      fileDeleted: true,
      deleteObjectPath: path,
    );
  }

  @override
  Future<DeletedFile> deleteMyFile(String fileId) async {
    await _step('deleteMyFile');
    String? path;
    for (final r in [...rows]) {
      final f = r.files.where((f) => f.fileId == fileId).toList();
      if (f.isEmpty) continue;
      path = f.first.storagePath;
      _replaceRow(
        r,
        _withFiles(r, [
          for (final x in r.files)
            if (x.fileId != fileId) x,
        ]),
      );
    }
    _recount();
    return DeletedFile(
      fileId: fileId,
      deleteObjectPath: path ?? 'u/$fileId.jpg',
      sentRequestCount: 0,
      draftRequestCount: 1,
    );
  }

  // ---- 004a ---------------------------------------------------------------

  @override
  Future<List<ReopenedItem>> reopenedItems(String requestId) async {
    await _step('reopenedItems');
    return reopened;
  }

  @override
  Future<ResubmitResult> resubmit(String requestId) async {
    await _step('resubmit');
    if (reopened.isEmpty) {
      throw const ResponseFailure(ResponseFailureKind.nothingToResubmit);
    }
    final missing = [
      for (final r in reopened)
        if (!r.ready) r.requestItemId,
    ];
    if (missing.isNotEmpty) {
      throw ResponseFailure(ResponseFailureKind.incomplete, itemIds: missing);
    }
    final n = reopened.length;
    reopened = const [];
    return ResubmitResult(
      requestId: requestId,
      itemCount: n,
      notifiedCount: 1,
      deleteObjectPaths: resubmitDeletePaths,
    );
  }

  @override
  Future<FileCheckMark> setFileCheck(String linkId, String? checkKind) async {
    await _step('setFileCheck');
    var found = false;
    for (final r in rows) {
      if (r.files.any((f) => f.linkId == linkId)) found = true;
    }
    if (!found) throw const ResponseFailure(ResponseFailureKind.linkNotFound);
    checkMarks[linkId] = checkKind;
    return FileCheckMark(
      linkId: linkId,
      checkKind: checkKind,
      checkedAt: checkKind == null ? null : clock,
    );
  }

  @override
  Future<bool> recordUploadCheck(
    String requestId,
    UploadCheckOutcome outcome,
    String reason,
    UploadCheckChoice choice,
  ) async {
    await _step('recordUploadCheck');
    recordedChecks.add('${outcome.code}/$reason/${choice.code}');
    return true;
  }

  @override
  Future<RequestContacts?> requestContacts(String requestId) async {
    await _step('requestContacts');
    return contacts;
  }

  @override
  Future<List<FileUsage>> fileUsage(String fileId) async {
    await _step('fileUsage');
    return usages;
  }

  @override
  Future<List<ArchiveSuggestion>> archiveSuggestions(String requestId) async {
    await _step('archiveSuggestions');
    return suggestions;
  }

  @override
  Future<SubmitResult> submit(String requestId) async {
    await _step('submit');
    if (progressRow.stage != RequestStage.created) {
      throw ResponseFailure(
        ResponseFailureKind.alreadySubmitted,
        sentAt: progressRow.documentsSentAt,
      );
    }
    progressRow = sampleProgress(
      answered: progressRow.answeredCount,
      stage: RequestStage.documentsSent,
      sentAt: clock,
    );
    return SubmitResult(
      requestId: requestId,
      stage: RequestStage.documentsSent,
      documentsSentAt: clock,
      fileCount: 2,
      byteCount: 2000,
      notifiedCount: 1,
    );
  }

  @override
  Future<StorageUsage> storageUsage() async {
    await _step('storageUsage');
    return usage;
  }

  @override
  Future<List<String>> pendingFileDeletions() async {
    await _step('pendingFileDeletions');
    return pending;
  }
}

/// Storage em memória: objetos por caminho, uploads e remoções registados.
class FakeFileStorage implements RequestFileStorage {
  final Map<String, Uint8List> objects = {};
  final List<String> uploads = [];
  final List<List<String>> removals = [];
  ResponseFailure? failNextUpload;

  /// Segura o próximo upload até `complete()`.
  Completer<void>? uploadGate;

  /// O próximo upload chega ao servidor mas a resposta perde-se (rede).
  bool loseNextResponse = false;

  @override
  Future<void> upload(
    String path,
    Uint8List bytes, {
    required String contentType,
    void Function(double progress)? onProgress,
  }) async {
    uploads.add(path);
    onProgress?.call(0);
    final g = uploadGate;
    if (g != null) {
      uploadGate = null;
      await g.future;
    }
    final f = failNextUpload;
    if (f != null) {
      failNextUpload = null;
      throw f;
    }
    // upsert: false + 409 tratado como carregado (ver implementação).
    objects.putIfAbsent(path, () => bytes);
    if (loseNextResponse) {
      loseNextResponse = false;
      throw const ResponseFailure(ResponseFailureKind.network);
    }
    onProgress?.call(1);
  }

  @override
  Future<void> remove(List<String> paths) async {
    removals.add(paths);
    for (final p in paths) {
      objects.remove(p);
    }
  }
}

/// URL assinadas falsas, com relógio controlado.
class FakeSignedFileUrls implements SignedFileUrls {
  FakeSignedFileUrls(this.now);

  DateTime Function() now;
  ResponseFailure? failNext;
  final List<String> signed = [];
  final List<bool> downloads = [];

  @override
  Future<SignedFileUrl> sign(String fileId, {bool download = false}) async {
    signed.add(fileId);
    downloads.add(download);
    final f = failNext;
    if (f != null) {
      failNext = null;
      throw f;
    }
    return SignedFileUrl(
      url: Uri.parse('https://exemplo.test/$fileId?n=${signed.length}'),
      expiresAt: now().add(signedUrlLifetime),
    );
  }
}

/// Codec de imagem instantâneo: devolve um JPEG mínimo (ou falha).
class FakeImageCodec implements ImageCodec {
  bool fail = false;
  Completer<void>? gate;

  @override
  Future<Uint8List> toJpeg(
    Uint8List bytes, {
    required String mimeType,
    required int maxSide,
    required int quality,
  }) async {
    if (gate != null) await gate!.future;
    if (fail) throw const ImageDecodeException('fake');
    return Uint8List.fromList([0xFF, 0xD8, 0xFF, 0xE0, 1, 2, 3]);
  }
}

/// Bytes com a assinatura de cada formato.
Uint8List jpegBytes([int extra = 10]) =>
    Uint8List.fromList([0xFF, 0xD8, 0xFF, 0xE1, ...List.filled(extra, 0)]);

Uint8List pdfBytes([int extra = 10]) => Uint8List.fromList([
  0x25,
  0x50,
  0x44,
  0x46,
  0x2D,
  ...List.filled(extra, 0),
]);

Uint8List heicBytes() =>
    Uint8List.fromList([0, 0, 0, 0x18, ...'ftypheic'.codeUnits, 0, 0, 0, 0]);
