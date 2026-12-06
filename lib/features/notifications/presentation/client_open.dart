import '../../../app/routes.dart';
import '../domain/notification_models.dart';

/// Para onde leva uma notificação da cliente: o pedido público (oferta nova,
/// prémio confirmado, pedido recusado de uma escolha) ou o pedido normal.
/// Nulo se a notificação não liga a nada.
String? clientNotificationRoute(AppNotification n) {
  final publicId = n.publicRequestId;
  if (publicId != null) return AppRoutes.clientPublicRequest(publicId);
  final id = n.requestId;
  return id == null ? null : AppRoutes.clientRequest(id);
}
