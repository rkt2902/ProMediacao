import 'package:supabase_flutter/supabase_flutter.dart';

import '../domain/review_failure.dart';

/// Classificação das falhas das RPC da 004a pelo código estável em
/// `message` (contrato no topo da migração 004a). `details` traz a etapa, a
/// contagem, a chave ou o limite, conforme o código.
ReviewFailure mapReviewError(Object e) {
  if (e is ReviewFailure) return e;
  if (e is PostgrestException) {
    final details = e.details is String
        ? (e.details as String).trim()
        : e.details?.toString().trim();
    final n = int.tryParse(details ?? '');
    ReviewFailure k(ReviewFailureKind kind) => ReviewFailure(kind);
    return switch (e.message) {
      'request_not_found' => k(ReviewFailureKind.requestNotFound),
      'item_not_found' => k(ReviewFailureKind.itemNotFound),
      'wrong_stage' => ReviewFailure(ReviewFailureKind.wrongStage, stage: n),
      'item_not_reviewable' => k(ReviewFailureKind.itemNotReviewable),
      'item_not_answered' => k(ReviewFailureKind.itemNotAnswered),
      'item_awaiting_client' => k(ReviewFailureKind.itemAwaitingClient),
      'invalid_action' => k(ReviewFailureKind.invalidAction),
      'note_required' => k(ReviewFailureKind.noteRequired),
      'note_too_long' => ReviewFailure(
        ReviewFailureKind.noteTooLong,
        limit: n ?? 500,
      ),
      'invalid_input' => k(ReviewFailureKind.invalidInput),
      'nothing_to_send' => k(ReviewFailureKind.nothingToSend),
      'review_changed' => ReviewFailure(
        ReviewFailureKind.reviewChanged,
        count: n,
      ),
      'file_not_found' => k(ReviewFailureKind.fileNotFound),
      'health_document' => k(ReviewFailureKind.healthDocument),
      'invalid_field' => ReviewFailure(
        ReviewFailureKind.invalidField,
        key: details == null || details.isEmpty ? null : details,
      ),
      'value_too_long' => ReviewFailure(
        ReviewFailureKind.valueTooLong,
        limit: n,
      ),
      'candidate_not_found' => k(ReviewFailureKind.candidateNotFound),
      'invalid_candidate' => k(ReviewFailureKind.invalidCandidate),
      'field_empty' => k(ReviewFailureKind.fieldEmpty),
      'field_changed' => k(ReviewFailureKind.fieldChanged),
      'coverage_not_found' => k(ReviewFailureKind.coverageNotFound),
      'unconfirmed_read_fields' => ReviewFailure(
        ReviewFailureKind.unconfirmedReadFields,
        count: n,
      ),
      'form_changed' => ReviewFailure(ReviewFailureKind.formChanged, count: n),
      'not_authorized' => k(ReviewFailureKind.notAuthorized),
      'label_looks_like_value' => k(ReviewFailureKind.labelLooksLikeValue),
      'rule_not_found' => k(ReviewFailureKind.ruleNotFound),
      'stage_changed' => ReviewFailure(
        ReviewFailureKind.stageChanged,
        stage: n,
      ),
      'items_pending' => ReviewFailure(
        ReviewFailureKind.itemsPending,
        count: n,
      ),
      'export_required' => k(ReviewFailureKind.exportRequired),
      'invalid_phone' => k(ReviewFailureKind.invalidPhone),
      _ => k(ReviewFailureKind.unknown),
    };
  }
  if (e is AuthRetryableFetchException) {
    return const ReviewFailure(ReviewFailureKind.network);
  }
  if (e is AuthException ||
      e is FormatException ||
      e is TypeError ||
      e is ArgumentError) {
    return const ReviewFailure(ReviewFailureKind.unknown);
  }
  // ClientException, SocketException, TimeoutException...: sem rede.
  return const ReviewFailure(ReviewFailureKind.network);
}

/// Linhas de uma resposta de RPC (lista, uma linha, ou nada).
List<Map<String, dynamic>> rpcRows(Object? v) => [
  if (v is List)
    for (final e in v)
      if (e is Map) Map<String, dynamic>.from(e),
  if (v is Map) Map<String, dynamic>.from(v),
];

/// Corre [body] e traduz qualquer falha para [ReviewFailure].
Future<T> guardReview<T>(Future<T> Function() body) async {
  try {
    return await body();
  } on ReviewFailure {
    rethrow;
  } on Object catch (e) {
    throw mapReviewError(e);
  }
}

/// Uma linha (RPC de escrita): sem linhas não se sabe o que aconteceu.
Map<String, dynamic> oneRow(Object? v) {
  final rows = rpcRows(v);
  if (rows.isEmpty) throw const ReviewFailure(ReviewFailureKind.unknown);
  return rows.first;
}
