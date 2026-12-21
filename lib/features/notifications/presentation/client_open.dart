import '../../../app/routes.dart';
import '../domain/notification_models.dart';

/// Para onde leva uma notificação da cliente: o seguro (008, avisos de
/// renovação), o pedido público (oferta nova, prémio confirmado, pedido
/// recusado de uma escolha) ou o pedido normal. Nulo se a notificação não
/// liga a nada.
String? clientNotificationRoute(AppNotification n) {
  // 008 (4.5): o detalhe trata o seguro apagado ("Este seguro já não
  // existe." e a lista).
  final insuranceId = n.clientInsuranceId;
  if (insuranceId != null) return AppRoutes.clientInsurance(insuranceId);
  final publicId = n.publicRequestId;
  if (publicId != null) return AppRoutes.clientPublicRequest(publicId);
  final id = n.requestId;
  return id == null ? null : AppRoutes.clientRequest(id);
}
