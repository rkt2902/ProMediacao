import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/app_scope.dart';
import '../../../app/routes.dart';
import '../domain/notification_models.dart';

/// Abre uma notificação do mediador (`pedido_enviado`): marca-a como lida sem
/// esperar e leva ao pedido. O cliente do pedido vem de `get_request` (a
/// notificação só traz o pedido); se não der para o saber, abre-se na mesma e
/// o próprio ecrã mostra "Sem acesso" ou o erro. [closePanel] fecha antes a
/// folha lateral.
Future<void> openMediatorNotification(
  BuildContext context,
  AppNotification n, {
  bool closePanel = false,
}) async {
  final services = AppScope.of(context);
  final router = GoRouter.of(context);
  final id = services.notifications.open(n);
  if (id == null) return;
  if (closePanel) Navigator.of(context).pop();
  var clientId = '-';
  try {
    clientId = (await services.requests.request(id))?.clientId ?? clientId;
  } on Object {
    // O pedido abre à mesma: o ecrã trata o erro.
  }
  router.go(AppRoutes.mediatorRequest(clientId, id));
}
