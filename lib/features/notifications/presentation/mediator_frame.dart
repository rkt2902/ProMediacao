import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/app_scope.dart';
import '../../../app/routes.dart';
import '../../../core/design/tokens.dart';
import '../../../core/widgets/widgets.dart';
import 'notifications_panel.dart';

/// Moldura dos ecrãs do mediador (003): `PageFrame` com o sino de
/// notificações antes de "Sair" na linha da conta (contador do servidor).
/// O sino abre o painel lateral em médio/largo e o ecrã inteiro
/// [AppRoutes.mediatorNotifications] em compacto; aberto, fica com o fundo
/// `cartolina`. O resto dos parâmetros segue para o [PageFrame].
class MediatorFrame extends StatefulWidget {
  const MediatorFrame({
    super.key,
    required this.child,
    this.tabLabel,
    this.accountName,
    this.onSignOut,
    this.backLabel,
    this.onBack,
    this.banner,
    this.bottom,
    this.colophon,
    this.maxWidth = AppSize.larguraLista,
    this.notificationsScreen = false,
  });

  final Widget child;
  final String? tabLabel;
  final String? accountName;
  final VoidCallback? onSignOut;
  final String? backLabel;
  final VoidCallback? onBack;
  final Widget? banner;
  final Widget? bottom;
  final Widget? colophon;
  final double maxWidth;

  /// Este é o ecrã de notificações: o sino aparece aberto e fecha-o.
  final bool notificationsScreen;

  @override
  State<MediatorFrame> createState() => _MediatorFrameState();
}

class _MediatorFrameState extends State<MediatorFrame> {
  bool _panelOpen = false;
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    // Contador do sino: lê o servidor ao entrar em cada ecrã do mediador.
    AppScope.of(context).notifications.refreshCount();
  }

  Future<void> _bell() async {
    if (widget.notificationsScreen) {
      context.go(AppRoutes.mediator);
      return;
    }
    if (AppBreakpoints.fromContext(context) == Breakpoint.compacto) {
      context.go(AppRoutes.mediatorNotifications);
      return;
    }
    if (_panelOpen) return;
    setState(() => _panelOpen = true);
    await showNotificationsPanel(context, mediator: true);
    if (mounted) setState(() => _panelOpen = false);
  }

  @override
  Widget build(BuildContext context) {
    final services = AppScope.of(context);
    return ListenableBuilder(
      listenable: services.notifications,
      builder: (context, _) => PageFrame(
        tabLabel: widget.tabLabel,
        accountName: widget.accountName,
        onSignOut: widget.onSignOut,
        onNotifications: widget.onSignOut == null ? null : _bell,
        unreadNotifications: services.notifications.unread,
        notificationsOpen: _panelOpen || widget.notificationsScreen,
        backLabel: widget.backLabel,
        onBack: widget.onBack,
        banner: widget.banner,
        bottom: widget.bottom,
        colophon: widget.colophon,
        maxWidth: widget.maxWidth,
        child: widget.child,
      ),
    );
  }
}
