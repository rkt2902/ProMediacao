import 'package:material_ui/material_ui.dart';

import '../../../core/design/motion.dart';
import '../../../core/design/tokens.dart';
import '../../../core/design/typography.dart';
import '../../../core/widgets/widgets.dart';
import '../../requests/application/client_block_controller.dart';
import 'stats_copy.dart';

/// "Bloquear cliente" no fim da ficha (006c, ecrã 20): o mesmo desenho do
/// "Bloquear este cliente" do resumo. Nunca na cabeça, ao lado de "Novo
/// pedido". A confirmação diz o que pára (pedidos diretos e pedidos públicos
/// publicados a partir de agora) e o que se mantém (pedidos em curso, acesso
/// aos dados, ofertas já dadas); não promete que as ofertas já dadas deixam
/// de poder ser escolhidas.
class ClientBlockBlock extends StatelessWidget {
  const ClientBlockBlock({
    super.key,
    required this.controller,
    required this.clientName,
  });

  final ClientBlockController controller;

  /// "Bloquear {nome}?" (o mediador já sabe quem é).
  final String clientName;

  Future<void> _open(BuildContext context) async {
    final c = controller;
    if (!c.openBlock()) return;
    await showConfirmSheet<void>(
      context,
      builder: (sheet) => ListenableBuilder(
        listenable: c,
        builder: (context, _) {
          final busy = c.phase == ClientBlockPhase.blocking;
          final failed = c.error == ClientBlockError.blockFailed;
          return PopScope(
            canPop: !busy,
            child: ConfirmSheet(
              title: MediatorStatsCopy.blockTitle(clientName),
              message: MediatorStatsCopy.blockMessage,
              body: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(MediatorStatsCopy.blockPublic, style: AppType.corpo),
                  const SizedBox(height: AppSpace.s12),
                  Text(MediatorStatsCopy.blockKeeps, style: AppType.corpo),
                ],
              ),
              errorMessage: failed ? MediatorStatsCopy.blockFailed : null,
              confirmLabel: failed
                  ? MediatorStatsCopy.blockRetry
                  : MediatorStatsCopy.blockConfirm,
              loadingLabel: MediatorStatsCopy.blocking,
              loading: busy,
              cancelLabel: MediatorStatsCopy.cancel,
              onCancel: () => Navigator.of(sheet).pop(),
              onConfirm: () async {
                final ok = await c.confirmBlock();
                if ((ok || c.error == ClientBlockError.noGrant) &&
                    sheet.mounted) {
                  Navigator.of(sheet).pop();
                }
              },
            ),
          );
        },
      ),
    );
    c.dismissBlock();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final c = controller;
        if (!c.visible) return const SizedBox.shrink();
        final compact =
            AppBreakpoints.fromContext(context) == Breakpoint.compacto;
        final online = c.online;
        final dur = AppMotion.resolve(context, AppMotion.base);
        final Widget content = c.blocked
            ? _blocked(context, c, compact, online)
            : _idle(context, c, compact, online);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            const AppRule(),
            const SizedBox(height: AppSpace.s24),
            AnimatedSwitcher(
              duration: dur,
              switchInCurve: AppMotion.mudar,
              switchOutCurve: AppMotion.mudar,
              layoutBuilder: (current, previous) => Stack(
                alignment: AlignmentDirectional.topStart,
                children: [...previous, ?current],
              ),
              child: KeyedSubtree(
                key: ValueKey(c.blocked),
                child: _Highlight(on: c.justChanged, child: content),
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _idle(
    BuildContext context,
    ClientBlockController c,
    bool compact,
    bool online,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: AppSize.larguraLeitura),
            child: Text(
              MediatorStatsCopy.blockSupport,
              style: AppType.corpo.copyWith(color: AppColors.tintaMedia),
            ),
          ),
        ),
        const SizedBox(height: AppSpace.s16),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: SecondaryButton(
            label: MediatorStatsCopy.blockAction,
            danger: true,
            expand: compact,
            onPressed: c.canAct ? () => _open(context) : null,
            disabledReason: online ? null : MediatorStatsCopy.blockOffline,
          ),
        ),
      ],
    );
  }

  Widget _blocked(
    BuildContext context,
    ClientBlockController c,
    bool compact,
    bool online,
  ) {
    final at = c.blockedAt;
    final busy = c.phase == ClientBlockPhase.unblocking;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Padding(
              padding: EdgeInsets.only(top: AppSpace.s4),
              child: Icon(
                Icons.block,
                size: AppSize.iconePequeno,
                color: AppColors.tintaTenue,
              ),
            ),
            const SizedBox(width: AppSpace.s8),
            Expanded(
              child: Text(
                at == null
                    ? 'Bloqueou este cliente.'
                    : MediatorStatsCopy.blockedOn(at),
                style: AppType.corpoForte,
              ),
            ),
          ],
        ),
        const SizedBox(height: AppSpace.s8),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: AppSize.larguraLeitura),
            child: Text(
              MediatorStatsCopy.blockedSupport,
              style: AppType.corpo.copyWith(color: AppColors.tintaMedia),
            ),
          ),
        ),
        const SizedBox(height: AppSpace.s16),
        if (c.error == ClientBlockError.unblockFailed) ...[
          const InlineNotice(
            kind: NoticeKind.erro,
            message: MediatorStatsCopy.unblockFailed,
          ),
          const SizedBox(height: AppSpace.s16),
        ],
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: SecondaryButton(
            label: MediatorStatsCopy.unblock,
            loadingLabel: MediatorStatsCopy.unblocking,
            loading: busy,
            expand: compact,
            onPressed: c.canAct ? c.unblock : null,
            disabledReason: online ? null : MediatorStatsCopy.blockOffline,
          ),
        ),
      ],
    );
  }
}

/// Fundo `realce` que desvanece uma vez quando o bloco acaba de mudar.
class _Highlight extends StatelessWidget {
  const _Highlight({required this.on, required this.child});

  final bool on;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (!on) return child;
    return TweenAnimationBuilder<Color?>(
      tween: ColorTween(begin: AppColors.realce, end: AppColors.nenhuma),
      duration: AppMotion.resolve(context, AppMotion.realce),
      curve: AppMotion.sair,
      builder: (context, color, child) =>
          ColoredBox(color: color ?? AppColors.nenhuma, child: child),
      child: child,
    );
  }
}

/// Linha de estado na cabeça da ficha, por baixo do carimbo "Ativo":
/// "Bloqueado por este escritório a {data}". É o que um colega vê ao abrir a
/// ficha depois.
class ClientBlockedHeadLine extends StatelessWidget {
  const ClientBlockedHeadLine({super.key, required this.controller});

  final ClientBlockController controller;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final at = controller.blockedAt;
        final show = controller.visible && controller.blocked && at != null;
        final dur = AppMotion.resolve(context, AppMotion.base);
        return AnimatedSize(
          duration: dur,
          curve: AppMotion.entrar,
          alignment: Alignment.topLeft,
          child: AnimatedOpacity(
            opacity: show ? 1 : 0,
            duration: dur,
            curve: AppMotion.entrar,
            child: show
                ? Padding(
                    padding: const EdgeInsets.only(top: AppSpace.s12),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Padding(
                          padding: EdgeInsets.only(top: AppSpace.s4),
                          child: Icon(
                            Icons.block,
                            size: AppSize.iconePequeno,
                            color: AppColors.tintaTenue,
                          ),
                        ),
                        const SizedBox(width: AppSpace.s8),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                MediatorStatsCopy.headBlocked(at),
                                style: AppType.corpoForte,
                              ),
                              Text(
                                MediatorStatsCopy.headBlockedSupport,
                                style: AppType.corpoPequeno.copyWith(
                                  color: AppColors.tintaMedia,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  )
                : const SizedBox(width: double.infinity),
          ),
        );
      },
    );
  }
}
