import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/app_scope.dart';
import '../../../app/routes.dart';
import '../../../core/design/tokens.dart';
import '../../../core/widgets/widgets.dart';
import '../../auth/domain/auth_models.dart';
import '../../auth/presentation/session_colophon.dart';
import '../../mediator/presentation/mediator_copy.dart';
import '../../notifications/presentation/notifications_panel.dart';

/// Moldura dos ecrãs do admin (006c): `PageFrame` com o sino de
/// notificações à esquerda de "Sair". É a única forma de o aviso do fusível
/// e do limite de consultas chegar sem o admin abrir a página. O sino abre a
/// folha lateral em médio/largo e o ecrã inteiro
/// [AppRoutes.adminNotifications] em compacto (como no mediador e no cliente).
class AdminFrame extends StatefulWidget {
  const AdminFrame({
    super.key,
    required this.child,
    required this.tabLabel,
    this.backLabel,
    this.onBack,
    this.banner,
    this.notificationsScreen = false,
  });

  final Widget child;
  final String tabLabel;
  final String? backLabel;
  final VoidCallback? onBack;
  final Widget? banner;

  /// Este é o ecrã de notificações: o sino aparece aberto e fecha-o.
  final bool notificationsScreen;

  @override
  State<AdminFrame> createState() => _AdminFrameState();
}

class _AdminFrameState extends State<AdminFrame> {
  bool _panelOpen = false;
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    // Contador do sino: lê o servidor ao entrar em cada ecrã do admin.
    AppScope.of(context).notifications.refreshCount();
  }

  /// Mediador ou cliente no endereço do admin: o sino é o do próprio perfil.
  Future<void> _foreignBell(AppRole role) async {
    final mediator = role == AppRole.mediador;
    if (AppBreakpoints.fromContext(context) == Breakpoint.compacto) {
      context.go(
        mediator
            ? AppRoutes.mediatorNotifications
            : AppRoutes.clientNotifications,
      );
      return;
    }
    if (_panelOpen) return;
    setState(() => _panelOpen = true);
    await showNotificationsPanel(context, mediator: mediator);
    if (mounted) setState(() => _panelOpen = false);
  }

  Future<void> _bell() async {
    if (widget.notificationsScreen) {
      context.go(AppRoutes.admin);
      return;
    }
    if (AppBreakpoints.fromContext(context) == Breakpoint.compacto) {
      context.go(AppRoutes.adminNotifications);
      return;
    }
    if (_panelOpen) return;
    setState(() => _panelOpen = true);
    await showNotificationsPanel(context, admin: true);
    if (mounted) setState(() => _panelOpen = false);
  }

  @override
  Widget build(BuildContext context) {
    final services = AppScope.of(context);
    final session = services.session.session;
    final role = session?.role;
    // Mediador ou cliente no endereço do admin: o separador do próprio
    // perfil e sem o sino do admin (a página não diz que é do admin).
    final foreign = role == AppRole.mediador || role == AppRole.cliente;
    return ListenableBuilder(
      listenable: services.notifications,
      builder: (context, _) => PageFrame(
        tabLabel: !foreign
            ? widget.tabLabel
            : (role == AppRole.mediador
                  ? (session?.officeName ?? MediatorCopy.fallbackOffice)
                  : 'Os meus dados'),
        accountName: foreign ? accountNameFor(session) : null,
        onSignOut: services.session.signOut,
        onNotifications: foreign ? () => _foreignBell(role!) : _bell,
        unreadNotifications: services.notifications.unread,
        notificationsOpen: _panelOpen || widget.notificationsScreen,
        backLabel: widget.backLabel,
        onBack: widget.onBack,
        banner: widget.banner,
        colophon: const SessionColophon(),
        child: widget.child,
      ),
    );
  }
}
