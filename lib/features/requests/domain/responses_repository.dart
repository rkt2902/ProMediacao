import 'response_models.dart';

/// Contrato das respostas ao pedido (feature 003). A UI e os controladores
/// só falam com esta interface (os testes usam um fake). Todas as falhas
/// chegam como [ResponseFailure]. A identidade vem sempre da sessão no
/// servidor: nenhum método recebe o utilizador.
///
/// "Sem acesso" nas leituras = lista vazia (nunca erro).
abstract interface class ResponsesRepository {
  // ---- Cliente e mediador: ler ---------------------------------------------

  /// Itens com a resposta (`get_request_responses`). Mediador: só etapa 2+
  /// com concessão ativa; senão lista vazia.
  Future<List<ResponseRow>> responses(String requestId);

  /// Progresso por pedido (`get_requests_progress`), por `request_id`.
  /// Máximo de 200 ids por chamada (a implementação divide).
  Future<Map<String, RequestProgress>> progress(List<String> requestIds);

  // ---- Cliente: responder (etapa 1, com concessão ativa) --------------------

  /// Dado (`save_item_answer`). Texto só de espaços ou vazio apaga a
  /// resposta. O texto vai tal como está (sem aparar).
  Future<SavedAnswer> saveItemAnswer(String requestItemId, String text);

  /// Regista o objeto já carregado e liga-o ao item (`attach_new_file`).
  /// [requestItemId] nulo = condições particulares. Repetir com o mesmo
  /// [objectName] devolve a mesma ligação.
  Future<AttachedFile> attachNewFile({
    required String requestId,
    required String? requestItemId,
    required String objectName,
    required String originalName,
  });

  /// "Usar este documento" (`attach_archive_file`): 0 bytes novos.
  Future<AttachedFile> attachArchiveFile({
    required String requestId,
    required String? requestItemId,
    required String fileId,
  });

  /// "Substituir" (`replace_request_file`): desliga a ligação antiga e liga
  /// o objeto novo na mesma transação. `link_not_found` = já substituída
  /// ou não é sua (recarregar).
  Future<ReplacedFile> replaceRequestFile({
    required String linkId,
    required String objectName,
    required String originalName,
  });

  /// "Remover" na etapa 1 (`remove_request_file`).
  Future<RemovedLink> removeRequestFile(String linkId);

  /// "Apagar do dossiê" (`delete_my_file`), em qualquer etapa.
  Future<DeletedFile> deleteMyFile(String fileId);

  /// "Está usado em" (`get_file_usage`).
  Future<List<FileUsage>> fileUsage(String fileId);

  /// Sugestões do arquivo (`list_archive_suggestions`), por item.
  Future<List<ArchiveSuggestion>> archiveSuggestions(String requestId);

  /// "Enviar ao escritório" (`submit_request`).
  Future<SubmitResult> submit(String requestId);

  /// Uso e limites (`my_storage_usage`).
  Future<StorageUsage> storageUsage();

  /// Objetos do próprio por apagar no Storage (`my_pending_file_deletions`).
  Future<List<String>> pendingFileDeletions();
}
