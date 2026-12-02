import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/app_scope.dart';
import '../../../app/routes.dart';
import '../../../core/design/tokens.dart';
import '../domain/review_failure.dart';
import '../../../core/widgets/widgets.dart';
import '../../auth/presentation/session_colophon.dart';
import '../application/insurer_rules_controller.dart';
import '../../notifications/presentation/notifications_panel.dart';
import 'mediator_copy.dart';
import 'sheet_copy.dart';

/// Moldura dos ecrãs da revisão e da ficha: como a `MediatorFrame` (conta,
/// sino de notificações) e, em largo, duas colunas com o painel da direita
/// fixo (pedido do Henrique no gate 2): a coluna da esquerda faz scroll e o
/// painel tem scroll interno próprio.
///
/// Em compacto e médio, [panel] não existe: o resumo vai em [bottomBar].
class SheetFrame extends StatefulWidget {
  const SheetFrame({
    super.key,
    required this.content,
    this.panel,
    this.panelWidth = AppSize.folhaLateral,
    this.leftWidth,
    this.bottomBar,
    this.tabLabel,
    this.accountName,
    this.onSignOut,
    this.backLabel,
    this.onBack,
    this.banner,
    this.columnWidth = AppSize.larguraLeitura,
    this.leftController,
    this.toast,
  });

  /// Coluna principal (sem colofão: o frame acrescenta-o).
  final Widget content;

  /// Painel fixo (só em largo).
  final Widget? panel;
  final double panelWidth;

  /// Largura da coluna da esquerda em largo; nulo = o que sobra.
  final double? leftWidth;
  final Widget? bottomBar;
  final String? tabLabel;
  final String? accountName;
  final VoidCallback? onSignOut;
  final String? backLabel;
  final VoidCallback? onBack;
  final Widget? banner;

  /// Largura da coluna em compacto e médio.
  final double columnWidth;
  final ScrollController? leftController;
  final StatusToastController? toast;

  @override
  State<SheetFrame> createState() => _SheetFrameState();
}

class _SheetFrameState extends State<SheetFrame> {
  bool _panelOpen = false;
  bool _started = false;
  final StatusToastController _ownToast = StatusToastController();

  @override
  void dispose() {
    _ownToast.dispose();
    super.dispose();
  }

  StatusToastController get _toast => widget.toast ?? _ownToast;

  /// "O meu telefone" (D6): opcional, no perfil do mediador. O erro fica
  /// dentro do diálogo; o sucesso fecha-o e o toast confirma (não deixa
  /// rasto no ecrã de trás).
  Future<void> _editPhone() async {
    final s = AppScope.of(context);
    final phone = MediatorPhoneController(s.mediatorProfile, s.connectivity);
    await phone.start();
    if (!mounted) return;
    var text = phone.phone ?? '';
    final ok = await showActionSheet(
      context,
      title: SheetCopy.phoneTitle,
      message: SheetCopy.phoneBody,
      confirmLabel: SheetCopy.phoneSave,
      loadingLabel: SheetCopy.saving,
      body: _PhoneField(initial: text, onChanged: (t) => text = t),
      action: () async {
        if (!SheetCopy.phoneIsValid(text)) return SheetCopy.phoneInvalid;
        final f = await phone.save(text);
        if (f == null) return null;
        return f.kind == ReviewFailureKind.invalidPhone
            ? SheetCopy.phoneInvalid
            : SheetCopy.failure(f, fallback: SheetCopy.phoneFailed);
      },
    );
    phone.dispose();
    if (ok && mounted) {
      _toast.show(const StatusToastMessage(message: SheetCopy.phoneSaved));
    }
  }

  /// Entrada do telefone ao lado da identidade do colofão.
  Widget _withPhone(Widget colophon) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    mainAxisSize: MainAxisSize.min,
    children: [
      Align(
        alignment: AlignmentDirectional.centerStart,
        child: TextAction(
          label: SheetCopy.phoneAction,
          icon: Icons.phone_outlined,
          onPressed: _editPhone,
        ),
      ),
      colophon,
    ],
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    AppScope.of(context).notifications.refreshCount();
  }

  Future<void> _bell() async {
    if (AppBreakpoints.fromContext(context) == Breakpoint.compacto) {
      context.go(AppRoutes.mediatorNotifications);
      return;
    }
    if (_panelOpen) return;
    setState(() => _panelOpen = true);
    await showNotificationsPanel(context, mediator: true);
    if (mounted) setState(() => _panelOpen = false);
  }

  /// O colofão mede-se pela largura da moldura: na coluna da esquerda
  /// dizemos-lhe a largura dela (e não a da janela).
  Widget _leftColophon(BuildContext context, Widget colophon) {
    final mq = MediaQuery.of(context);
    final margin = AppBreakpoints.margin(Breakpoint.largo);
    final left =
        widget.leftWidth ??
        AppSize.larguraLista - widget.panelWidth - AppSpace.s48;
    return MediaQuery(
      data: mq.copyWith(size: Size(left + 2 * margin, mq.size.height)),
      child: colophon,
    );
  }

  @override
  Widget build(BuildContext context) {
    final services = AppScope.of(context);
    final session = services.session;
    final bp = AppBreakpoints.fromContext(context);
    final split = bp == Breakpoint.largo && widget.panel != null;
    return ListenableBuilder(
      listenable: Listenable.merge([services.notifications, session]),
      builder: (context, _) {
        final colophon = _withPhone(const SessionColophon());
        final Widget frame;
        if (split) {
          frame = PageFrame(
            tabLabel:
                session.session?.officeName ?? MediatorCopy.fallbackOffice,
            accountName: widget.accountName,
            onSignOut: widget.onSignOut,
            onNotifications: _bell,
            unreadNotifications: services.notifications.unread,
            notificationsOpen: _panelOpen,
            backLabel: widget.backLabel,
            onBack: widget.onBack,
            banner: widget.banner,
            scrollable: false,
            maxWidth: AppSize.larguraLista,
            child: StickyPanelLayout(
              leftController: widget.leftController,
              leftWidth: widget.leftWidth,
              panelWidth: widget.panelWidth,
              left: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Padding(
                    padding: const EdgeInsets.only(top: PageFrame.contentTop),
                    child: widget.content,
                  ),
                  _leftColophon(context, colophon),
                ],
              ),
              panel: widget.panel!,
            ),
          );
        } else {
          frame = PageFrame(
            tabLabel:
                session.session?.officeName ?? MediatorCopy.fallbackOffice,
            accountName: widget.accountName,
            onSignOut: widget.onSignOut,
            onNotifications: _bell,
            unreadNotifications: services.notifications.unread,
            notificationsOpen: _panelOpen,
            backLabel: widget.backLabel,
            onBack: widget.onBack,
            banner: widget.banner,
            bottom: widget.bottomBar,
            colophon: colophon,
            maxWidth: widget.columnWidth,
            child: Padding(
              padding: const EdgeInsets.only(top: PageFrame.contentTop),
              child: widget.content,
            ),
          );
        }
        return StatusToastHost(
          controller: _toast,
          bottomInset: widget.bottomBar == null
              ? 0
              : AppSize.alvoPrincipal + 2 * AppSpace.s16 + AppSpace.s8,
          child: frame,
        );
      },
    );
  }
}

/// Campo do telefone: o controlador vive no estado do campo, que sai com a
/// folha (nunca antes da animação de saída).
class _PhoneField extends StatefulWidget {
  const _PhoneField({required this.initial, required this.onChanged});

  final String initial;
  final ValueChanged<String> onChanged;

  @override
  State<_PhoneField> createState() => _PhoneFieldState();
}

class _PhoneFieldState extends State<_PhoneField> {
  late final TextEditingController _c = TextEditingController(
    text: widget.initial,
  );

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        FieldLabel(SheetCopy.phoneLabel),
        const SizedBox(height: AppSpace.s8),
        AppTextBox(
          controller: _c,
          semanticsLabel: SheetCopy.phoneLabel,
          autofocus: true,
          onChanged: widget.onChanged,
        ),
      ],
    );
  }
}
