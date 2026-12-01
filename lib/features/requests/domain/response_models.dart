/// Modelos das respostas ao pedido (feature 003). Espelham o contrato das
/// RPC no topo de `supabase/migrations/20261129120000_003_responses.sql`.
/// Os `fromRow` lançam [FormatException] quando falta algo essencial.
library;

import 'request_models.dart';

/// Estado de um item (`state`, strings estáveis do servidor).
enum ItemResponseState {
  toAnswer('por_responder'),
  answered('respondido'),

  /// Documento coberto pelas condições particulares (sai do progresso).
  covered('coberto'),

  /// Pedido enviado cujo ficheiro o cliente apagou do dossiê (4.3).
  removedByClient('removido_pelo_cliente');

  const ItemResponseState(this.code);

  final String code;

  static ItemResponseState? parse(Object? value) {
    for (final s in values) {
      if (s.code == value) return s;
    }
    return null;
  }
}

/// `row_kind`: um item do pedido, ou a linha das condições particulares.
enum ResponseRowKind {
  item('item'),
  conditions('condicoes');

  const ResponseRowKind(this.code);

  final String code;

  static ResponseRowKind? parse(Object? value) => switch (value) {
    'item' => item,
    'condicoes' => conditions,
    _ => null,
  };
}

/// Tipos aceites pelo bucket `request-files`.
abstract final class FileMime {
  static const pdf = 'application/pdf';
  static const jpeg = 'image/jpeg';
  static const png = 'image/png';
}

/// Ficheiro ligado a um item (`get_request_responses.files`).
class ResponseFile {
  const ResponseFile({
    required this.linkId,
    required this.fileId,
    required this.addedAt,
    required this.fromArchive,
    required this.sent,
    this.name,
    this.mimeType,
    this.sizeBytes,
    this.storagePath,
    this.removedAt,
    this.checkKind,
    this.checkedAt,
  });

  final String linkId;
  final String fileId;

  /// Nome original. Nulo quando o cliente o apagou (mediador vê "Removido
  /// pelo cliente").
  final String? name;
  final String? mimeType;
  final int? sizeBytes;
  final DateTime addedAt;
  final bool fromArchive;

  /// Caminho no Storage (só para pedir a URL assinada; nunca mostrar).
  final String? storagePath;

  /// Segue (ou seguiu) para o escritório. Na etapa 1 é sempre `false`.
  final bool sent;
  final DateTime? removedAt;

  /// Marca "Enviado com aviso" (004a, `check_kind`: `desfocada`,
  /// `cc_falta_verso`...). Vive na ligação; substituir o ficheiro tira-a.
  final String? checkKind;
  final DateTime? checkedAt;

  bool get removed => removedAt != null || storagePath == null;
  bool get isPdf => mimeType == FileMime.pdf;

  factory ResponseFile.fromJson(Map<String, dynamic> j) {
    final link = j['link_id'];
    final file = j['file_id'];
    final added = _date(j['added_at']);
    if (link is! String || file is! String || added == null) {
      throw const FormatException('Ficheiro inválido');
    }
    return ResponseFile(
      linkId: link,
      fileId: file,
      name: _text(j['name']),
      mimeType: _text(j['mime_type']),
      sizeBytes: _int(j['size_bytes']),
      addedAt: added,
      fromArchive: j['from_archive'] == true,
      storagePath: _text(j['storage_path']),
      sent: j['sent'] == true,
      removedAt: _date(j['removed_at']),
      checkKind: _text(j['check_kind']),
      checkedAt: _date(j['checked_at']),
    );
  }
}

/// Linha de `get_request_responses`: um item com a sua resposta, ou a linha
/// das condições particulares ([requestItemId] nulo).
class ResponseRow {
  const ResponseRow({
    required this.kind,
    required this.position,
    required this.state,
    required this.files,
    this.requestItemId,
    this.itemKind,
    this.label,
    this.textValue,
    this.textUpdatedAt,
  });

  final ResponseRowKind kind;

  /// Nulo na linha das condições particulares.
  final String? requestItemId;
  final int position;

  /// Documento ou Dado. Nulo na linha das condições.
  final ItemKind? itemKind;
  final String? label;
  final ItemResponseState state;

  /// Texto do Dado (tal como foi gravado, sem aparar).
  final String? textValue;
  final DateTime? textUpdatedAt;

  /// Todos os ficheiros devolvidos, por `added_at`.
  final List<ResponseFile> files;

  bool get isConditions => kind == ResponseRowKind.conditions;

  /// Ficheiros a mostrar: os de um item coberto ficam guardados mas não
  /// seguem, e a app esconde-os (contrato).
  List<ResponseFile> get visibleFiles =>
      state == ItemResponseState.covered ? const [] : files;

  factory ResponseRow.fromRow(Map<String, dynamic> row) {
    final kind = ResponseRowKind.parse(row['row_kind']);
    final state = ItemResponseState.parse(row['state']);
    if (kind == null || state == null) {
      throw const FormatException('Resposta inválida');
    }
    final itemId = row['request_item_id'];
    if (kind == ResponseRowKind.item && itemId is! String) {
      throw const FormatException('Resposta sem item');
    }
    return ResponseRow(
      kind: kind,
      requestItemId: itemId is String ? itemId : null,
      position: _int(row['position']) ?? 0,
      itemKind: ItemKind.parse(row['kind']),
      label: _text(row['label']),
      state: state,
      textValue: row['text_value'] is String
          ? row['text_value'] as String
          : null,
      textUpdatedAt: _date(row['text_updated_at']),
      files: [for (final f in _list(row['files'])) ResponseFile.fromJson(f)]
        ..sort((a, b) => a.addedAt.compareTo(b.addedAt)),
    );
  }
}

/// Progresso de um pedido (`get_requests_progress`).
class RequestProgress {
  const RequestProgress({
    required this.requestId,
    required this.stage,
    required this.itemCount,
    required this.requiredCount,
    required this.answeredCount,
    required this.covered,
    this.documentsSentAt,
    this.fileCount,
    this.byteCount,
  });

  final String requestId;
  final RequestStage stage;
  final DateTime? documentsSentAt;
  final int itemCount;

  /// N de "n de N": exclui os Documentos cobertos (1.2).
  final int requiredCount;
  final int answeredCount;

  /// As condições particulares cobrem os Documentos.
  final bool covered;

  /// Nulos para o mediador na etapa 1 (6.5).
  final int? fileCount;
  final int? byteCount;

  /// "Faltam n itens" (nunca negativo).
  int get missingCount =>
      (requiredCount - answeredCount).clamp(0, requiredCount);

  bool get isComplete => requiredCount > 0 && missingCount == 0;

  factory RequestProgress.fromRow(Map<String, dynamic> row) {
    final id = row['request_id'];
    final stage = RequestStage.parse(row['stage']);
    if (id is! String || stage == null) {
      throw const FormatException('Progresso inválido');
    }
    return RequestProgress(
      requestId: id,
      stage: stage,
      documentsSentAt: _date(row['documents_sent_at']),
      itemCount: _int(row['item_count']) ?? 0,
      requiredCount: _int(row['required_count']) ?? 0,
      answeredCount: _int(row['answered_count']) ?? 0,
      covered: row['covered'] == true,
      fileCount: _int(row['file_count']),
      byteCount: _int(row['byte_count']),
    );
  }
}

/// Uso e limites do armazenamento do cliente (`my_storage_usage`).
class StorageUsage {
  const StorageUsage({
    required this.usedBytes,
    required this.fileCount,
    this.clientLimitBytes = defaultClientLimit,
    this.requestLimitBytes = defaultRequestLimit,
    this.fileLimitBytes = defaultFileLimit,
    this.filesPerItem = defaultFilesPerItem,
  });

  static const defaultClientLimit = 209715200;
  static const defaultRequestLimit = 52428800;
  static const defaultFileLimit = 10485760;
  static const defaultFilesPerItem = 5;

  final int usedBytes;
  final int fileCount;
  final int clientLimitBytes;
  final int requestLimitBytes;
  final int fileLimitBytes;
  final int filesPerItem;

  factory StorageUsage.fromRow(Map<String, dynamic> row) => StorageUsage(
    usedBytes: _int(row['used_bytes']) ?? 0,
    fileCount: _int(row['file_count']) ?? 0,
    clientLimitBytes: _int(row['client_limit_bytes']) ?? defaultClientLimit,
    requestLimitBytes: _int(row['request_limit_bytes']) ?? defaultRequestLimit,
    fileLimitBytes: _int(row['file_limit_bytes']) ?? defaultFileLimit,
    filesPerItem: _int(row['files_per_item']) ?? defaultFilesPerItem,
  );
}

/// Sugestão do arquivo para um item Documento de catálogo (4.1).
class ArchiveSuggestion {
  const ArchiveSuggestion({
    required this.requestItemId,
    required this.fileId,
    required this.originalName,
    required this.mimeType,
    required this.sizeBytes,
    required this.uploadedAt,
    this.sourceItemLabel,
    this.sourceTypeName,
    this.sourceSentAt,
  });

  final String requestItemId;
  final String fileId;
  final String originalName;
  final String mimeType;
  final int sizeBytes;
  final DateTime uploadedAt;
  final String? sourceItemLabel;
  final String? sourceTypeName;

  /// "enviado em {data}"; nulo se nunca seguiu num pedido enviado.
  final DateTime? sourceSentAt;

  factory ArchiveSuggestion.fromRow(Map<String, dynamic> row) {
    final item = row['request_item_id'];
    final file = row['file_id'];
    final at = _date(row['uploaded_at']);
    if (item is! String || file is! String || at == null) {
      throw const FormatException('Sugestão inválida');
    }
    return ArchiveSuggestion(
      requestItemId: item,
      fileId: file,
      originalName: _text(row['original_name']) ?? '',
      mimeType: _text(row['mime_type']) ?? '',
      sizeBytes: _int(row['size_bytes']) ?? 0,
      uploadedAt: at,
      sourceItemLabel: _text(row['source_item_label']),
      sourceTypeName: _text(row['source_type_name']),
      sourceSentAt: _date(row['source_sent_at']),
    );
  }
}

/// "Está usado em" (`get_file_usage`).
class FileUsage {
  const FileUsage({
    required this.requestId,
    required this.typeName,
    required this.officeName,
    required this.stage,
    this.documentsSentAt,
  });

  final String requestId;
  final String typeName;
  final String officeName;
  final RequestStage stage;
  final DateTime? documentsSentAt;

  bool get sent => documentsSentAt != null;

  factory FileUsage.fromRow(Map<String, dynamic> row) {
    final id = row['request_id'];
    final stage = RequestStage.parse(row['stage']);
    if (id is! String || stage == null) {
      throw const FormatException('Uso inválido');
    }
    return FileUsage(
      requestId: id,
      typeName: _text(row['type_name']) ?? '',
      officeName: _text(row['office_name']) ?? '',
      stage: stage,
      documentsSentAt: _date(row['documents_sent_at']),
    );
  }
}

/// Resposta de `save_item_answer`.
class SavedAnswer {
  const SavedAnswer({
    required this.requestItemId,
    required this.answered,
    this.updatedAt,
  });

  final String requestItemId;
  final bool answered;

  /// Nulo quando o texto ficou vazio (resposta apagada).
  final DateTime? updatedAt;

  factory SavedAnswer.fromRow(Map<String, dynamic> row) {
    final id = row['request_item_id'];
    if (id is! String) throw const FormatException('Resposta inválida');
    return SavedAnswer(
      requestItemId: id,
      answered: row['answered'] == true,
      updatedAt: _date(row['updated_at']),
    );
  }
}

/// Resposta de `attach_new_file` / `attach_archive_file`. Só esta resposta
/// dá "Carregado".
class AttachedFile {
  const AttachedFile({
    required this.linkId,
    required this.fileId,
    required this.originalName,
    required this.mimeType,
    required this.sizeBytes,
    required this.addedAt,
    required this.fromArchive,
    required this.slotFileCount,
    required this.requestBytes,
    required this.clientBytes,
  });

  final String linkId;
  final String fileId;
  final String originalName;
  final String mimeType;
  final int sizeBytes;
  final DateTime addedAt;
  final bool fromArchive;

  /// Ficheiros no item (ou nas condições) depois desta ligação.
  final int slotFileCount;
  final int requestBytes;
  final int clientBytes;

  factory AttachedFile.fromRow(Map<String, dynamic> row) {
    final link = row['link_id'];
    final file = row['file_id'];
    final at = _date(row['added_at']);
    if (link is! String || file is! String || at == null) {
      throw const FormatException('Ligação inválida');
    }
    return AttachedFile(
      linkId: link,
      fileId: file,
      originalName: _text(row['original_name']) ?? '',
      mimeType: _text(row['mime_type']) ?? '',
      sizeBytes: _int(row['size_bytes']) ?? 0,
      addedAt: at,
      fromArchive: row['from_archive'] == true,
      slotFileCount: _int(row['slot_file_count']) ?? 0,
      requestBytes: _int(row['request_bytes']) ?? 0,
      clientBytes: _int(row['client_bytes']) ?? 0,
    );
  }
}

/// Resposta de `replace_request_file`: a ligação nova mais o que saiu.
class ReplacedFile {
  const ReplacedFile({
    required this.attached,
    required this.replacedLinkId,
    required this.oldFileDeleted,
    this.deleteObjectPath,
  });

  /// A ligação nova (mesmos campos de `attach_new_file`).
  final AttachedFile attached;
  final String replacedLinkId;
  final bool oldFileDeleted;

  /// Objeto antigo a apagar no Storage; nulo se continua usado noutro lado.
  final String? deleteObjectPath;

  factory ReplacedFile.fromRow(Map<String, dynamic> row) => ReplacedFile(
    attached: AttachedFile.fromRow(row),
    replacedLinkId: '${row['replaced_link_id'] ?? ''}',
    oldFileDeleted: row['old_file_deleted'] == true,
    deleteObjectPath: _text(row['delete_object_path']),
  );
}

/// Resposta de `remove_request_file`.
class RemovedLink {
  const RemovedLink({
    required this.linkId,
    required this.fileDeleted,
    this.deleteObjectPath,
  });

  final String linkId;
  final bool fileDeleted;

  /// Objeto a apagar no Storage (o ficheiro já não está ligado a nada).
  final String? deleteObjectPath;

  factory RemovedLink.fromRow(Map<String, dynamic> row) => RemovedLink(
    linkId: '${row['link_id'] ?? ''}',
    fileDeleted: row['file_deleted'] == true,
    deleteObjectPath: _text(row['delete_object_path']),
  );
}

/// Resposta de `delete_my_file`.
class DeletedFile {
  const DeletedFile({
    required this.fileId,
    required this.sentRequestCount,
    required this.draftRequestCount,
    this.deleteObjectPath,
  });

  final String fileId;
  final String? deleteObjectPath;
  final int sentRequestCount;
  final int draftRequestCount;

  factory DeletedFile.fromRow(Map<String, dynamic> row) => DeletedFile(
    fileId: '${row['file_id'] ?? ''}',
    deleteObjectPath: _text(row['delete_object_path']),
    sentRequestCount: _int(row['sent_request_count']) ?? 0,
    draftRequestCount: _int(row['draft_request_count']) ?? 0,
  );
}

/// Resposta de `submit_request`.
class SubmitResult {
  const SubmitResult({
    required this.requestId,
    required this.stage,
    required this.documentsSentAt,
    required this.fileCount,
    required this.byteCount,
    required this.notifiedCount,
  });

  final String requestId;
  final RequestStage stage;
  final DateTime documentsSentAt;
  final int fileCount;
  final int byteCount;
  final int notifiedCount;

  factory SubmitResult.fromRow(Map<String, dynamic> row) {
    final id = row['request_id'];
    final stage = RequestStage.parse(row['stage']);
    final at = _date(row['documents_sent_at']);
    if (id is! String || stage == null || at == null) {
      throw const FormatException('Envio inválido');
    }
    return SubmitResult(
      requestId: id,
      stage: stage,
      documentsSentAt: at,
      fileCount: _int(row['file_count']) ?? 0,
      byteCount: _int(row['byte_count']) ?? 0,
      notifiedCount: _int(row['notified_count']) ?? 0,
    );
  }
}

// ---------------------------------------------------------------------------
// Falhas
// ---------------------------------------------------------------------------

enum ResponseFailureKind {
  /// Sem ligação ou servidor inalcançável.
  network,

  /// Pedido ou item não existe / não é seu (nunca se distingue).
  notFound,

  /// Etapa >= 2: o pedido já foi enviado (noutro aparelho, por exemplo).
  requestLocked,

  /// O escritório já não tem concessão ativa.
  accessWithdrawn,

  /// O item não é da natureza certa (Dado / Documento).
  wrongItemKind,

  /// Texto com mais de 1000 caracteres. [ResponseFailure.limit] = 1000.
  textTooLong,

  /// Ficheiro para as condições particulares sem elas estarem ativas.
  policyConditionsNotAllowed,

  /// Objeto inexistente, de outro, upload por terminar ou já apagado.
  fileNotFound,

  /// Ligação (link) que já não existe.
  linkNotFound,

  /// Tipo do Storage não é PDF/JPEG/PNG ou não bate com a extensão.
  invalidFileType,

  /// Mais de 10 MiB. [ResponseFailure.limit] = 10485760.
  fileTooLarge,

  /// Já há 5 ficheiros no item. [ResponseFailure.limit] = 5.
  tooManyFiles,

  /// Mais de 50 MiB no pedido. [ResponseFailure.limit] = 52428800.
  requestQuotaExceeded,

  /// Mais de 200 MiB no dossiê. [ResponseFailure.limit] = 209715200.
  clientQuotaExceeded,

  /// A Storage API recusou o upload pela política (quota ou demasiados
  /// uploads por registar): "Não foi possível guardar o ficheiro agora…".
  storageRejected,

  /// Envio com itens por responder. [ResponseFailure.itemIds] = em falta.
  incomplete,

  /// Envio com ficheiros cujo objeto já não existe. [ResponseFailure.itemIds]
  /// = itens (ou `condicoes`).
  fileMissing,

  /// O pedido já tinha sido enviado. [ResponseFailure.sentAt] = quando.
  alreadySubmitted,

  /// 004a: ligar a um item reaberto um ficheiro que já seguiu nesse item.
  fileAlreadySent,

  /// 004a: "Enviar ao escritório" na etapa 2 sem itens à espera do cliente.
  nothingToResubmit,

  /// 004a: `set_file_check` com um tipo de aviso fora da lista.
  invalidCheckKind,

  /// 004a: parâmetros recusados (`record_upload_check`).
  invalidInput,

  /// Qualquer outra falha. Nunca mostrar texto técnico.
  unknown;

  /// Erros de limite do `attach_new_file`: o objeto carregado deve ser
  /// apagado e "Tentar novamente" não resolve.
  bool get isLimit => switch (this) {
    invalidFileType ||
    fileTooLarge ||
    tooManyFiles ||
    requestQuotaExceeded ||
    clientQuotaExceeded ||
    policyConditionsNotAllowed => true,
    _ => false,
  };
}

/// Falha já classificada: a UI só vê o tipo (nunca a `message` do servidor).
class ResponseFailure implements Exception {
  const ResponseFailure(
    this.kind, {
    this.itemIds = const [],
    this.limit,
    this.sentAt,
  });

  final ResponseFailureKind kind;

  /// Itens em falta (`incomplete`, `file_missing`), pela ordem do servidor.
  final List<String> itemIds;

  /// Limite indicado em `details` (bytes, ficheiros ou caracteres).
  final int? limit;

  /// `already_submitted`: data do envio.
  final DateTime? sentAt;

  @override
  String toString() => 'ResponseFailure($kind, $itemIds, $limit)';
}

// ---------------------------------------------------------------------------
// Auxiliares de leitura
// ---------------------------------------------------------------------------

DateTime? _date(Object? v) => v == null ? null : DateTime.tryParse('$v');

int? _int(Object? v) => v is num ? v.toInt() : int.tryParse('${v ?? ''}');

String? _text(Object? v) => v is String && v.trim().isNotEmpty ? v : null;

List<Map<String, dynamic>> _list(Object? v) => [
  if (v is List)
    for (final e in v)
      if (e is Map) Map<String, dynamic>.from(e),
];
