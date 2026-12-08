import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/app_scope.dart';
import '../../../app/routes.dart';
import '../../../core/design/motion.dart';
import '../../../core/design/tokens.dart';
import '../../../core/design/typography.dart';
import '../../../core/widgets/widgets.dart';
import '../../auth/presentation/session_colophon.dart';
import '../../notifications/presentation/mediator_frame.dart';
import '../../requests/application/public_request_blocks_controller.dart';
import '../../requests/domain/offer_models.dart';
import 'mediator_copy.dart';
import 'offers_copy.dart';

/// Abre "Bloqueados por pedido público": folha lateral em médio e largo,
/// página inteira em compacto ([AppRoutes.mediatorPublicBlocks]). Fecha
/// quando quem chama pode voltar a ler o que mostra.
Future<void> openPublicBlocks(BuildContext context) async {
  final compact = AppBreakpoints.fromContext(context) == Breakpoint.compacto;
  if (compact) {
    final router = GoRouter.maybeOf(context);
    if (router == null) return;
    await router.push<void>(AppRoutes.mediatorPublicBlocks);
    return;
  }
  await showSideSheet<void>(context, builder: (_) => const PublicBlocksView());
}

/// "Bloqueados por pedido público" (006b, ecrã 17): uma linha por bloqueio,
/// só com o tipo, a referência e a data (o escritório nunca soube quem é).
/// "Desbloquear" é imediato, sem confirmação (não tem consequências para
/// ninguém; fica auditado); a linha fica com "Desbloqueado" até fechar.
class PublicBlocksView extends StatefulWidget {
  const PublicBlocksView({super.key, this.asPage = false});

  final bool asPage;

  @override
  State<PublicBlocksView> createState() => _PublicBlocksViewState();
}

class _PublicBlocksViewState extends State<PublicBlocksView> {
  PublicRequestBlocksController? _c;

  PublicRequestBlocksController get c => _c!;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_c != null) return;
    final s = AppScope.of(context);
    _c = PublicRequestBlocksController(s.officeOffers, s.connectivity)..start();
  }

  @override
  void dispose() {
    _c?.dispose();
    super.dispose();
  }

  void _close() {
    if (!mounted) return;
    if (widget.asPage) {
      final router = GoRouter.of(context);
      if (router.canPop()) {
        router.pop();
      } else {
        router.go(AppRoutes.mediator);
      }
    } else {
      Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final services = AppScope.of(context);
    return ListenableBuilder(
      listenable: Listenable.merge([
        c,
        services.connectivity,
        services.session,
      ]),
      builder: (context, _) {
        final online = services.connectivity.online;
        if (widget.asPage) {
          final session = services.session;
          return MediatorFrame(
            tabLabel:
                session.session?.officeName ?? MediatorCopy.fallbackOffice,
            accountName: accountNameFor(session.session),
            onSignOut: session.signOut,
            backLabel: MediatorOffersCopy.backToClients,
            onBack: _close,
            maxWidth: AppSize.larguraLeitura,
            banner: OfflineBar(
              visible: !online,
              message: MediatorOffersCopy.blocksOffline,
            ),
            colophon: const SessionColophon(),
            child: Padding(
              padding: const EdgeInsets.only(top: PageFrame.contentTop),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Semantics(
                    header: true,
                    child: Text(
                      MediatorOffersCopy.blockedTitle,
                      style: AppType.tituloCompacto,
                    ),
                  ),
                  const SizedBox(height: AppSpace.s8),
                  Text(
                    MediatorOffersCopy.blockedRowSupport,
                    style: AppType.corpo.copyWith(color: AppColors.tintaMedia),
                  ),
                  const SizedBox(height: AppSpace.s24),
                  _body(online),
                  const SizedBox(height: AppSpace.s48),
                ],
              ),
            ),
          );
        }
        return Semantics(
          scopesRoute: true,
          namesRoute: true,
          explicitChildNodes: true,
          label: MediatorOffersCopy.blockedTitle,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppSpace.s24,
                  AppSpace.s24,
                  AppSpace.s24,
                  AppSpace.s16,
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Semantics(
                        header: true,
                        child: Text(
                          MediatorOffersCopy.blockedTitle,
                          style: AppType.subtitulo,
                        ),
                      ),
                    ),
                    const SizedBox(width: AppSpace.s16),
                    TextAction(
                      label: MediatorOffersCopy.blockedClose,
                      icon: Icons.close,
                      onPressed: _close,
                    ),
                  ],
                ),
              ),
              const AppRule(),
              OfflineBar(
                visible: !online,
                message: MediatorOffersCopy.blocksOffline,
              ),
              Expanded(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(AppSpace.s24),
                  child: _body(online),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _body(bool online) {
    switch (c.load) {
      case BlocksLoad.loading:
        return const SkeletonRows(count: 3);
      case BlocksLoad.error:
        return InlineNotice(
          kind: NoticeKind.erro,
          message: MediatorOffersCopy.blocksError,
          actionLabel: MediatorOffersCopy.retry,
          onAction: online ? c.reload : null,
        );
      case BlocksLoad.ready:
        break;
    }
    return RuledList(
      // Na folha lateral, a régua do cabeçalho já fecha por cima.
      topRule: widget.asPage,
      children: [
        for (final b in c.items)
          _BlockRow(key: ValueKey(b.blockId), block: b, controller: c),
      ],
    );
  }
}

class _BlockRow extends StatelessWidget {
  const _BlockRow({super.key, required this.block, required this.controller});

  final PublicRequestBlock block;
  final PublicRequestBlocksController controller;

  @override
  Widget build(BuildContext context) {
    final c = controller;
    final state = c.stateOf(block.blockId);
    final muted = AppType.registo.copyWith(color: AppColors.tintaMedia);
    final done = state == BlockRowState.unblocked;
    final failed = state == BlockRowState.failed;
    final busy = state == BlockRowState.unblocking;

    final Widget action = AnimatedSwitcher(
      duration: AppMotion.resolve(context, AppMotion.base),
      child: done
          ? Text(
              MediatorOffersCopy.unblocked,
              key: const ValueKey('done'),
              style: AppType.corpoForte,
            )
          : TextAction(
              key: const ValueKey('action'),
              label: MediatorOffersCopy.unblock,
              loading: busy,
              loadingLabel: MediatorOffersCopy.unblocking,
              onPressed: c.canUnblock(block.blockId)
                  ? () => c.unblock(block.blockId)
                  : null,
              disabledReason: c.online || busy
                  ? null
                  : MediatorOffersCopy.unblockOffline,
              semanticsLabel:
                  '${MediatorOffersCopy.unblock}: ${block.typeName}, '
                  'referência ${block.ref}',
            ),
    );

    return RuledRow(
      padding: const EdgeInsets.symmetric(vertical: AppSpace.s12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            MediatorOffersCopy.blockedRow(block.typeName, block.ref),
            style: AppType.corpoForte,
          ),
          const SizedBox(height: AppSpace.s4),
          Text(MediatorOffersCopy.blockedOn(block.blockedAt), style: muted),
          Align(alignment: AlignmentDirectional.centerStart, child: action),
          if (failed)
            Text(
              MediatorOffersCopy.unblockFailed,
              style: AppType.corpoPequeno.copyWith(color: AppColors.erro),
            ),
        ],
      ),
    );
  }
}
