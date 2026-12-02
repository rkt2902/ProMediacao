/// Revisão por item e etapas do mediador (004a). Espelham o contrato no topo
/// de `supabase/migrations/20261201120000_004a_review_sheet.sql`. Os
/// `fromRow` lançam [FormatException] quando falta algo essencial.
library;

import '../../requests/domain/request_models.dart';
import 'model_parsing.dart';

/// Estado da revisão de um item.
enum ReviewStatus {
  porRever('por_rever'),
  aceite('aceite'),
  pedidoDeNovo('pedido_de_novo');

  const ReviewStatus(this.code);
  final String code;

  static ReviewStatus? parse(Object? v) {
    for (final s in values) {
      if (s.code == v) return s;
    }
    return null;
  }
}

/// `review_item.p_action`.
enum ReviewAction {
  aceitar('aceitar'),
  voltarARever('voltar_a_rever'),

  /// Guarda o motivo (ainda não enviado ao cliente); repetir edita-o.
  pedirDeNovo('pedir_de_novo'),

  /// "Não pedir": desfaz um motivo por enviar.
  naoPedir('nao_pedir');

  const ReviewAction(this.code);
  final String code;
}

/// Uma entrada do histórico do item (as notas ficam para sempre).
class ReviewHistoryEntry {
  const ReviewHistoryEntry({
    required this.action,
    required this.createdAt,
    this.note,
    this.actorName,
  });

  /// `aceite`, `voltar_a_rever`, `pedido_de_novo`, `nao_pedir`, `reaberto`,
  /// `reenviado`.
  final String action;
  final String? note;
  final String? actorName;
  final DateTime createdAt;

  static ReviewHistoryEntry? fromJson(Map<String, dynamic> j) {
    final at = parseDate(j['created_at']);
    final action = j['action'];
    if (at == null || action is! String) return null;
    return ReviewHistoryEntry(
      action: action,
      note: parseText(j['note']),
      actorName: parseText(j['actor_name']),
      createdAt: at,
    );
  }
}

/// Linha de `get_request_review`.
class ReviewItemRow {
  const ReviewItemRow({
    required this.requestItemId,
    required this.position,
    required this.label,
    required this.covered,
    required this.answered,
    required this.status,
    required this.round,
    this.kind,
    this.note,
    this.reopenedAt,
    this.decidedByName,
    this.decidedAt,
    this.history = const [],
  });

  final String requestItemId;
  final int position;
  final ItemKind? kind;
  final String label;

  /// Documento coberto pelas condições particulares (não se revê).
  final bool covered;
  final bool answered;
  final ReviewStatus status;

  /// Motivo do pedido de novo.
  final String? note;
  final DateTime? reopenedAt;
  final int round;
  final String? decidedByName;
  final DateTime? decidedAt;
  final List<ReviewHistoryEntry> history;

  /// "Pedir de novo · por enviar ao cliente".
  bool get reopenPending =>
      status == ReviewStatus.pedidoDeNovo && reopenedAt == null;

  /// "Pedido de novo · à espera do cliente".
  bool get awaitingClient =>
      status == ReviewStatus.pedidoDeNovo && reopenedAt != null;

  /// Conta para "Faltam n de N itens por rever".
  bool get toReview => !covered && status == ReviewStatus.porRever;

  /// Entra em "Aceitar os n por rever" (1.5).
  bool get acceptable => toReview && answered;

  ReviewItemRow withDecision(ReviewDecision d) => ReviewItemRow(
    requestItemId: requestItemId,
    position: position,
    kind: kind,
    label: label,
    covered: covered,
    answered: answered,
    status: d.status,
    note: d.note,
    reopenedAt: d.reopenedAt,
    round: round,
    decidedByName: decidedByName,
    decidedAt: d.decidedAt,
    history: history,
  );

  factory ReviewItemRow.fromRow(Map<String, dynamic> row) {
    final id = row['request_item_id'];
    final status = ReviewStatus.parse(row['status']);
    if (id is! String || status == null) {
      throw const FormatException('Revisão inválida');
    }
    return ReviewItemRow(
      requestItemId: id,
      position: parseInt(row['position']) ?? 0,
      kind: ItemKind.parse(row['kind']),
      label: parseText(row['label']) ?? '',
      covered: row['covered'] == true,
      answered: row['answered'] == true,
      status: status,
      note: row['note'] is String ? row['note'] as String : null,
      reopenedAt: parseDate(row['reopened_at']),
      round: parseInt(row['round']) ?? 0,
      decidedByName: parseText(row['decided_by_name']),
      decidedAt: parseDate(row['decided_at']),
      history: [
        for (final h in parseList(row['history']))
          ?ReviewHistoryEntry.fromJson(h),
      ]..sort((a, b) => a.createdAt.compareTo(b.createdAt)),
    );
  }
}

/// Resposta de `review_item`.
class ReviewDecision {
  const ReviewDecision({
    required this.requestItemId,
    required this.status,
    required this.decidedAt,
    this.note,
    this.reopenedAt,
  });

  final String requestItemId;
  final ReviewStatus status;
  final String? note;
  final DateTime? reopenedAt;
  final DateTime decidedAt;

  factory ReviewDecision.fromRow(Map<String, dynamic> row) {
    final id = row['request_item_id'];
    final status = ReviewStatus.parse(row['status']);
    final at = parseDate(row['decided_at']);
    if (id is! String || status == null || at == null) {
      throw const FormatException('Decisão inválida');
    }
    return ReviewDecision(
      requestItemId: id,
      status: status,
      note: row['note'] is String ? row['note'] as String : null,
      reopenedAt: parseDate(row['reopened_at']),
      decidedAt: at,
    );
  }
}

/// Resposta de `send_reopen_requests`.
class ReopenSent {
  const ReopenSent({required this.reopenedCount, required this.notified});

  final int reopenedCount;
  final bool notified;

  factory ReopenSent.fromRow(Map<String, dynamic> row) => ReopenSent(
    reopenedCount: parseInt(row['reopened_count']) ?? 0,
    notified: row['notified'] == true,
  );
}

/// Resposta de `start_review` (2 → 3) e `mark_sent_to_insurers` (3 → 4).
class StageChange {
  const StageChange({
    required this.requestId,
    required this.stage,
    required this.at,
  });

  final String requestId;
  final RequestStage stage;

  /// `review_started_at` ou `sent_to_insurers_at`.
  final DateTime at;

  factory StageChange.fromRow(Map<String, dynamic> row) {
    final id = row['request_id'];
    final stage = RequestStage.parse(row['stage']);
    final at = parseDate(
      row['review_started_at'] ?? row['sent_to_insurers_at'],
    );
    if (id is! String || stage == null || at == null) {
      throw const FormatException('Etapa inválida');
    }
    return StageChange(requestId: id, stage: stage, at: at);
  }
}
