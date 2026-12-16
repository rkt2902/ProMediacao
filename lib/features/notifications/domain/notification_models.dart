/// Notificações na app (US 7). Genéricas: [kind] e o objeto ligado
/// ([objectType] + [objectId]) dizem o que abrir. Na 002 só há
/// `pedido_criado` ligado a um `request`.
class AppNotification {
  const AppNotification({
    required this.id,
    required this.kind,
    required this.title,
    required this.isRead,
    required this.createdAt,
    this.body,
    this.objectType,
    this.objectId,
    this.readAt,
  });

  static const kindRequestCreated = 'pedido_criado';
  static const objectRequest = 'request';

  // 006b. Os títulos vêm do servidor e nunca trazem valores, nem nomes de
  // clientes: "Nova oferta no seu pedido público: {tipo}" (cliente),
  // "Prémio confirmado: {tipo}, {escritório}" (cliente), "{escritório} não
  // pode aceitar o seu pedido de {tipo}" (cliente) e "A sua oferta foi
  // escolhida: {tipo}, {distrito}" (mediador; o pedido normal).
  static const kindOfferNew = 'oferta_nova';
  static const kindPremiumConfirmed = 'premio_confirmado';
  static const kindRequestRefused = 'pedido_recusado';
  static const kindOfferChosen = 'oferta_escolhida';
  static const objectPublicRequest = 'public_request';

  // 006c. Os títulos são frases fixas do servidor ("{evento}: {tipo}", datas
  // por extenso, nunca nomes de clientes nem contagens decrescentes). A app
  // só decide para onde cada uma leva.
  // Mediador:
  static const kindPublicBatch = 'pedidos_publicos_novos';
  static const kindConfirmReminder = 'lembrete_confirmacao';
  static const kindOfficeSuspended = 'pedidos_publicos_suspensos';
  static const kindOfficeReactivated = 'pedidos_publicos_reativados';
  // Cliente (todas sobre um `public_request`):
  static const kindPublicClosed = 'pedido_publico_fechado';
  static const kindPublicNoOffers = 'pedido_publico_sem_ofertas';
  static const kindChooseReminder = 'lembrete_escolha';
  static const kindPublicEnded = 'pedido_publico_terminou';
  static const kindOfferUnavailable = 'pedido_publico_oferta_indisponivel';
  // Admin (sem objeto: abrem Pedidos públicos, em Limites):
  static const kindGlobalLimit = 'limite_global';
  static const kindReadLimit = 'limite_consultas';

  // 008. Avisos de renovação de um seguro declarado (cliente). Título e
  // corpo do servidor ("Renovação a {data}: {tipo}"), sem prémio,
  // seguradora nem nota. Abrem o seguro; apagado: "Este seguro já não
  // existe." e a lista (4.5).
  static const kindRenewal60 = 'renovacao_60';
  static const kindRenewal30 = 'renovacao_30';
  static const objectClientInsurance = 'client_insurance';

  /// Avisos do admin (abrem "Pedidos públicos", em "Limites").
  bool get isAdminLimit => kind == kindGlobalLimit || kind == kindReadLimit;

  /// Avisos do mediador que abrem a lista de Pedidos públicos (sem objeto).
  bool get opensPublicList =>
      kind == kindPublicBatch ||
      kind == kindOfficeSuspended ||
      kind == kindOfficeReactivated;

  final String id;
  final String kind;

  /// Texto curto ("Novo pedido: {tipo}").
  final String title;

  /// Linha de apoio (na 002, o nome do escritório).
  final String? body;
  final String? objectType;
  final String? objectId;
  final bool isRead;
  final DateTime? readAt;
  final DateTime createdAt;

  /// Pedido a abrir (`get_request`), se a notificação for de um pedido.
  String? get requestId => objectType == objectRequest ? objectId : null;

  /// Pedido público a abrir (006b: oferta nova, prémio confirmado, pedido
  /// recusado de uma escolha).
  String? get publicRequestId =>
      objectType == objectPublicRequest ? objectId : null;

  /// Seguro a abrir (008: `renovacao_60` / `renovacao_30`).
  String? get clientInsuranceId =>
      objectType == objectClientInsurance ? objectId : null;

  AppNotification withRead({required bool isRead, DateTime? readAt}) =>
      AppNotification(
        id: id,
        kind: kind,
        title: title,
        body: body,
        objectType: objectType,
        objectId: objectId,
        isRead: isRead,
        readAt: readAt,
        createdAt: createdAt,
      );

  /// Linha de `list_my_notifications`. Lança [FormatException] se faltar
  /// algo essencial.
  factory AppNotification.fromRow(Map<String, dynamic> row) {
    final id = row['notification_id'] ?? row['id'];
    final kind = row['kind'];
    final title = row['title'];
    final created = _date(row['created_at']);
    if (id is! String ||
        kind is! String ||
        title is! String ||
        created == null) {
      throw const FormatException('Notificação inválida');
    }
    final body = row['body'];
    return AppNotification(
      id: id,
      kind: kind,
      title: title,
      body: body is String && body.trim().isNotEmpty ? body : null,
      objectType: row['object_type'] as String?,
      objectId: row['object_id'] as String?,
      isRead: row['is_read'] == true,
      readAt: _date(row['read_at']),
      createdAt: created,
    );
  }
}

/// Uma página de notificações com os totais do servidor (todas as páginas).
/// Os totais são nulos quando a página vem vazia depois da primeira.
class NotificationsBatch {
  const NotificationsBatch({
    required this.items,
    this.totalCount,
    this.unreadCount,
  });

  final List<AppNotification> items;
  final int? totalCount;
  final int? unreadCount;
}

/// Estado lida/não lida confirmado pelo servidor (`set_notification_read`).
class NotificationReadState {
  const NotificationReadState({
    required this.id,
    required this.isRead,
    this.readAt,
  });

  final String id;
  final bool isRead;
  final DateTime? readAt;
}

enum NotificationFailureKind {
  /// Sem ligação ou servidor inalcançável.
  network,

  /// Não existe ou não é sua (nunca se distingue).
  notFound,

  /// Qualquer outra falha. Nunca mostrar texto técnico.
  unknown,
}

class NotificationFailure implements Exception {
  const NotificationFailure(this.kind);

  final NotificationFailureKind kind;

  @override
  String toString() => 'NotificationFailure($kind)';
}

DateTime? _date(Object? v) => v == null ? null : DateTime.tryParse('$v');
