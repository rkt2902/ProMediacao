import 'dart:async';

import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/app_scope.dart';
import '../../../app/routes.dart';
import '../domain/notification_models.dart';

/// Abre uma notificação do admin (006c): o fusível global e o limite de
/// consultas levam a "Pedidos públicos", em "Limites e tarefa agendada".
/// Marca-a como lida sem esperar. [closePanel] fecha antes a folha lateral.
Future<void> openAdminNotification(
  BuildContext context,
  AppNotification n, {
  bool closePanel = false,
}) async {
  final services = AppScope.of(context);
  final router = GoRouter.of(context);
  if (!n.isRead) unawaited(services.notifications.markRead(n.id));
  if (!n.isAdminLimit) return;
  if (closePanel) Navigator.of(context).pop();
  router.go(AppRoutes.adminPublicLimits);
}
