import 'dart:async';

import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/app_scope.dart';
import '../../../app/routes.dart';
import '../domain/notification_models.dart';

/// Notificação `pedido_publico` (006a) sobre um `public_request`.
const _kindPublicRequest = 'pedido_publico';
const _objectPublicRequest = 'public_request';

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
  if (n.opensPublicList) {
    // 006c: lote horário, suspensão e reativação levam à lista (sem objeto).
    if (!n.isRead) unawaited(services.notifications.markRead(n.id));
    if (closePanel) Navigator.of(context).pop();
    router.go(AppRoutes.mediatorPublicRequests);
    return;
  }
  if (n.kind == _kindPublicRequest) {
    // 006a: "Novo pedido público" abre o resumo, sem ler a lista por baixo.
    final id = n.objectType == _objectPublicRequest ? n.objectId : null;
    if (!n.isRead) unawaited(services.notifications.markRead(n.id));
    if (closePanel) Navigator.of(context).pop();
    router.go(
      id == null
          ? AppRoutes.mediatorPublicRequests
          : AppRoutes.mediatorPublicRequest(id),
    );
    return;
  }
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
