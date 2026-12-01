/// Falhas da revisão, da ficha, das regras e das etapas (004a). Cada código
/// estável do contrato tem o seu tipo; a UI nunca vê a `message` do
/// servidor.
library;

enum ReviewFailureKind {
  /// Sem ligação ou servidor inalcançável.
  network,

  /// `request_not_found`: outro escritório, concessão retirada, admin,
  /// cliente, pedido inexistente ("Sem acesso", nunca se distingue).
  requestNotFound,

  /// `item_not_found` (também em `copy_client_answers`).
  itemNotFound,

  /// `wrong_stage` ([ReviewFailure.stage] = etapa atual).
  wrongStage,

  /// `item_not_reviewable`: coberto pelas condições particulares.
  itemNotReviewable,

  /// `item_not_answered`: aceitar sem resposta.
  itemNotAnswered,

  /// `item_awaiting_client`: já pedido ao cliente.
  itemAwaitingClient,

  /// `invalid_action`.
  invalidAction,

  /// `note_required`: "Escreva o motivo para o cliente."
  noteRequired,

  /// `note_too_long` ([ReviewFailure.limit] = 500).
  noteTooLong,

  /// `invalid_input`.
  invalidInput,

  /// `nothing_to_send`: sem motivos por enviar.
  nothingToSend,

  /// `review_changed` ([ReviewFailure.count] = n real).
  reviewChanged,

  /// `file_not_found`.
  fileNotFound,

  /// `health_document`: itens de saúde nunca são lidos (4.23).
  healthDocument,

  /// `invalid_field` ([ReviewFailure.key] = chave ou índice).
  invalidField,

  /// `value_too_long` ([ReviewFailure.limit] = máximo).
  valueTooLong,

  /// `candidate_not_found`.
  candidateNotFound,

  /// `invalid_candidate`: valor lido inválido não se escolhe.
  invalidCandidate,

  /// `field_empty`: sem valor ou em conflito.
  fieldEmpty,

  /// `field_changed`: o valor já não é o que o mediador viu.
  fieldChanged,

  /// `coverage_not_found`.
  coverageNotFound,

  /// `unconfirmed_read_fields` ([ReviewFailure.count] = n lidos).
  unconfirmedReadFields,

  /// `form_changed` ([ReviewFailure.count] = pontos do servidor).
  formChanged,

  /// `not_authorized`.
  notAuthorized,

  /// `label_looks_like_value`: a regra só guarda rótulos.
  labelLooksLikeValue,

  /// `rule_not_found`.
  ruleNotFound,

  /// `stage_changed` ([ReviewFailure.stage] = etapa atual): "O pedido já
  /// mudou de estado" e a vista recarrega (6.6).
  stageChanged,

  /// `items_pending` ([ReviewFailure.count] = itens não aceites).
  itemsPending,

  /// `export_required`: "Exporte a ficha primeiro."
  exportRequired,

  /// `invalid_phone`.
  invalidPhone,

  /// Qualquer outra falha. Nunca mostrar texto técnico.
  unknown,
}

class ReviewFailure implements Exception {
  const ReviewFailure(
    this.kind, {
    this.stage,
    this.count,
    this.key,
    this.limit,
  });

  final ReviewFailureKind kind;

  /// Etapa atual (`wrong_stage`, `stage_changed`).
  final int? stage;

  /// Contagem de `details` (`review_changed`, `items_pending`,
  /// `unconfirmed_read_fields`, `form_changed`).
  final int? count;

  /// Chave ou índice de `invalid_field`.
  final String? key;

  /// Limite (`note_too_long`, `value_too_long`).
  final int? limit;

  /// O mediador perdeu o acesso ao pedido ("Sem acesso").
  bool get noAccess => kind == ReviewFailureKind.requestNotFound;

  @override
  String toString() => 'ReviewFailure($kind, $stage, $count, $key)';
}
