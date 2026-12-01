import 'form_models.dart';
import 'review_models.dart';

/// Contratos da 004a do mediador. A UI e os controladores só falam com estas
/// interfaces (os testes usam fakes). Todas as falhas chegam como
/// `ReviewFailure`. A identidade vem sempre da sessão no servidor.
/// Leituras sem acesso = lista vazia (nunca erro).

/// Revisão por item, pedidos de novo e etapas.
abstract interface class ReviewRepository {
  /// `get_request_review`: vazio na etapa 1 ou sem acesso.
  Future<List<ReviewItemRow>> review(String requestId);

  /// `review_item` (Aceitar, Voltar a rever, Pedir de novo, Não pedir).
  Future<ReviewDecision> reviewItem(
    String requestItemId,
    ReviewAction action, {
    String? note,
  });

  /// `accept_pending_items` ("Aceitar os n por rever"): os aceites agora.
  Future<List<String>> acceptPending(String requestId, List<String> itemIds);

  /// `send_reopen_requests` ("Pedir de novo ao cliente (n)").
  Future<ReopenSent> sendReopenRequests(String requestId, int expectedCount);

  /// `start_review` (2 → 3, "Passar a em análise").
  Future<StageChange> startReview(String requestId);

  /// `mark_sent_to_insurers` (3 → 4).
  Future<StageChange> markSentToInsurers(String requestId);
}

/// Ficha, leituras, coberturas, exportação e métricas.
abstract interface class FormRepository {
  /// `get_form`: uma linha por campo do tipo, por posição.
  Future<List<FormFieldRow>> form(String requestId);

  /// `get_form_status`; null sem acesso.
  Future<FormStatus?> status(String requestId);

  /// `form_coverages` (leitura direta), por data.
  Future<List<FormCoverage>> coverages(String requestId);

  /// `file_readings` (leitura direta).
  Future<List<FileReadingRow>> readings(String requestId);

  /// `form_exports` (leitura direta), mais recente primeiro.
  Future<List<ExportRow>> exports(String requestId);

  /// `save_document_reading` ([reading] = `p_reading`).
  Future<SavedReading> saveDocumentReading(
    String requestId,
    String fileId,
    Map<String, Object?> reading,
  );

  /// `copy_client_answers` (3.5): o servidor copia o texto.
  Future<List<CopiedAnswer>> copyClientAnswers(
    String requestId,
    List<ClientAnswerMapping> map,
  );

  /// `save_form_field` (3.2): vazio = sem valor.
  Future<SavedField> saveField(String requestId, String fieldKey, String value);

  /// `choose_form_candidate` (3.8).
  Future<SavedField> chooseCandidate(String candidateId);

  /// `confirm_form_field`: [seenValue] = o valor que o mediador viu.
  Future<ConfirmedField> confirmField(
    String requestId,
    String fieldKey,
    String seenValue,
  );

  /// `confirm_form_fields_bulk` ([seen]: chave → valor visto, máx. 300).
  Future<List<BulkConfirmResult>> confirmFields(
    String requestId,
    Map<String, String> seen,
  );

  /// `save_form_coverage`.
  Future<SavedCoverage> saveCoverage(
    String requestId, {
    required CoverageAction action,
    String? coverageId,
    String? canonicalKey,
    String? capital,
    String? franchise,
  });

  /// `register_form_export` (antes de descarregar o ficheiro gerado).
  Future<ExportRecord> registerExport(
    String requestId,
    ExportFormat format,
    int expectedUnresolved,
  );

  /// `get_form_metrics` (contagens por tipo de documento e método).
  Future<List<FormMetric>> metrics(String requestId);
}

/// Regras de leitura do escritório (só rótulos, decisão 12 A).
abstract interface class InsurerRulesRepository {
  /// `list_insurer_rules`.
  Future<List<OfficeRule>> list();

  /// `create_insurer_rule` (mesmo rótulo, seguradora e tipo = atualiza).
  Future<OfficeRule> create({
    required String insurerKey,
    required String insuranceTypeCode,
    required String sourceLabel,
    required String targetKind,
    required String targetKey,
  });

  /// `delete_insurer_rule`.
  Future<bool> delete(String ruleId);
}

/// Perfil do mediador: telefone (D6).
abstract interface class MediatorProfileRepository {
  /// O próprio telefone (`profiles.phone`), ou null.
  Future<String?> myPhone();

  /// `set_my_phone`: vazio apaga; devolve o guardado.
  Future<String?> setMyPhone(String phone);
}
