import 'package:material_ui/material_ui.dart';

import '../../../app/app_scope.dart';
import '../../../core/widgets/widgets.dart';
import '../../auth/presentation/session_colophon.dart';
import '../../notifications/presentation/notifications_panel.dart';

/// Moldura dos ecrãs do admin (006c): `PageFrame` com o sino de
/// notificações à esquerda de "Sair". É a única forma de o aviso do fusível
/// e do limite de consultas chegar sem o admin abrir a página. O sino abre a
/// folha lateral em todos os tamanhos (o admin é desktop e um tamanho
/// pequeno).
class AdminFrame extends StatefulWidget {
  const AdminFrame({
    super.key,
    required this.child,
    required this.tabLabel,
    this.backLabel,
    this.onBack,
    this.banner,
  });

  final Widget child;
  final String tabLabel;
  final String? backLabel;
  final VoidCallback? onBack;
  final Widget? banner;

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

  Future<void> _bell() async {
    if (_panelOpen) return;
    setState(() => _panelOpen = true);
    await showNotificationsPanel(context, admin: true);
    if (mounted) setState(() => _panelOpen = false);
  }

  @override
  Widget build(BuildContext context) {
    final services = AppScope.of(context);
    return ListenableBuilder(
      listenable: services.notifications,
      builder: (context, _) => PageFrame(
        tabLabel: widget.tabLabel,
        onSignOut: services.session.signOut,
        onNotifications: _bell,
        unreadNotifications: services.notifications.unread,
        notificationsOpen: _panelOpen,
        backLabel: widget.backLabel,
        onBack: widget.onBack,
        banner: widget.banner,
        colophon: const SessionColophon(),
        child: widget.child,
      ),
    );
  }
}
