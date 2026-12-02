import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/app_scope.dart';
import '../../../app/routes.dart';
import '../../../core/design/tokens.dart';
import '../../../core/design/typography.dart';
import '../../../core/widgets/widgets.dart';
import '../../auth/presentation/session_colophon.dart';
import '../../mediator/presentation/mediator_copy.dart';
import '../domain/notification_models.dart';
import 'mediator_frame.dart';
import 'mediator_open.dart';
import 'notifications_body.dart';
import 'notifications_copy.dart';

/// Notificações do mediador em ecrã inteiro (compacto; rota
/// [AppRoutes.mediatorNotifications]). Em médio/largo o sino abre a folha
/// lateral; quem chegar aqui (link, janela redimensionada) vê a mesma lista.
/// O sino aparece "aberto"; o regresso é "Clientes".
class MediatorNotificationsPage extends StatefulWidget {
  const MediatorNotificationsPage({super.key});

  @override
  State<MediatorNotificationsPage> createState() =>
      _MediatorNotificationsPageState();
}

class _MediatorNotificationsPageState extends State<MediatorNotificationsPage> {
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    final controller = AppScope.of(context).notifications;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      controller.loadFirstPage();
    });
  }

  void _open(AppNotification n) => openMediatorNotification(context, n);

  @override
  Widget build(BuildContext context) {
    final services = AppScope.of(context);
    final controller = services.notifications;
    final bp = AppBreakpoints.fromContext(context);
    final session = services.session;
    return ListenableBuilder(
      listenable: Listenable.merge([
        session,
        services.connectivity,
        controller,
      ]),
      builder: (context, _) => MediatorFrame(
        notificationsScreen: true,
        tabLabel: session.session?.officeName ?? MediatorCopy.fallbackOffice,
        accountName: accountNameFor(session.session),
        onSignOut: session.signOut,
        backLabel: NotificationsCopy.backToClients,
        onBack: () => context.go(AppRoutes.mediator),
        banner: notificationsOfflineMessage(controller) == null
            ? OfflineBar(visible: !services.connectivity.online)
            : OfflineBar(
                visible: !services.connectivity.online,
                message: notificationsOfflineMessage(controller)!,
              ),
        child: Padding(
          padding: const EdgeInsets.only(top: AppSpace.s32),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              Wrap(
                crossAxisAlignment: WrapCrossAlignment.end,
                spacing: AppSpace.s12,
                children: [
                  Semantics(
                    header: true,
                    child: Text(
                      NotificationsCopy.title,
                      style: AppType.tituloPara(bp),
                    ),
                  ),
                  ListenableBuilder(
                    listenable: controller,
                    builder: (context, _) {
                      final summary = notificationsSummary(controller);
                      return summary == null
                          ? const SizedBox.shrink()
                          : Padding(
                              padding: const EdgeInsets.only(
                                bottom: AppSpace.s8,
                              ),
                              child: Text(
                                summary,
                                style: AppType.registo.copyWith(
                                  color: AppColors.tintaMedia,
                                ),
                              ),
                            );
                    },
                  ),
                ],
              ),
              const SizedBox(height: AppSpace.s24),
              NotificationsBody(
                controller: controller,
                onOpen: _open,
                emptyHelp: NotificationsCopy.emptyHelpMediator,
              ),
              const SizedBox(height: AppSpace.s48),
            ],
          ),
        ),
      ),
    );
  }
}
