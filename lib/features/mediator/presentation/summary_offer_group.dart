import 'package:material_ui/material_ui.dart';

import '../../../core/design/motion.dart';
import '../../../core/design/tokens.dart';
import '../../../core/design/typography.dart';
import '../../../core/widgets/widgets.dart';
import '../../public_requests/presentation/offer_sheet_data.dart';
import '../../requests/application/block_client_controller.dart';
import '../../requests/application/public_request_summary_controller.dart';
import '../../requests/domain/public_request_models.dart';
import 'offers_copy.dart';

/// Porque é que "Dar oferta" não está disponível agora (razão por baixo do
/// botão); nulo = disponível.
String? giveOfferBlockReason(
  PublicRequestSummaryController c,
  MediatorPublicRequest r,
) {
  if (!c.online) return MediatorOffersCopy.giveOffline;
  if (r.offersCount >= r.offersMax) return MediatorOffersCopy.closedTitle;
  return null;
}

/// O grupo "A sua oferta" do resumo (ecrã 13): antes de dar, a contagem, o
/// apoio e "Dar oferta" (em largo; em médio e compacto o botão vai na barra,
/// [GiveOfferBar]); depois de dar, a confirmação por cima da folha da oferta
/// "Enviada a …", com "Alterar a oferta" se ainda pode. Nunca mostra
/// ofertas de outros escritórios.
class YourOfferGroup extends StatelessWidget {
  const YourOfferGroup({
    super.key,
    required this.controller,
    required this.request,
    required this.onGive,
    required this.onEdit,
    this.showGiveButton = false,
  });

  final PublicRequestSummaryController controller;
  final MediatorPublicRequest request;
  final VoidCallback onGive;
  final VoidCallback onEdit;

  /// Largo: o botão "Dar oferta" vive aqui (senão está na barra fixa).
  final bool showGiveButton;

  @override
  Widget build(BuildContext context) {
    final c = controller;
    final r = request;
    final muted = AppType.corpoPequeno.copyWith(color: AppColors.tintaMedia);
    final offer = c.myOffer;

    final Widget body;
    if (!c.myOfferLoaded) {
      body = const SkeletonRows(count: 2);
    } else if (offer == null) {
      final reason = giveOfferBlockReason(c, r);
      body = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            MediatorOffersCopy.offersLine(r.offersCount, r.offersMax),
            style: AppType.corpoForte,
          ),
          const SizedBox(height: AppSpace.s8),
          ItemProgress(total: r.offersMax, done: r.offersCount),
          if (r.offersUntil != null) ...[
            const SizedBox(height: AppSpace.s8),
            Text(
              MediatorOffersCopy.acceptsUntil(r.offersUntil!),
              style: AppType.registo,
            ),
          ],
          const SizedBox(height: AppSpace.s12),
          Text(MediatorOffersCopy.giveSupport, style: muted),
          if (showGiveButton) ...[
            const SizedBox(height: AppSpace.s24),
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: PrimaryButton(
                label: MediatorOffersCopy.give,
                icon: Icons.arrow_forward,
                onPressed: reason == null ? onGive : null,
                disabledReason: reason,
              ),
            ),
          ],
        ],
      );
    } else {
      final sentAt = offer.content.createdAt;
      body = _Realce(
        active: c.justSent,
        onDone: c.consumeJustSent,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Padding(
                  padding: EdgeInsets.only(top: AppSpace.s4 / 2),
                  child: ExcludeSemantics(
                    child: Icon(
                      Icons.check_circle_outline,
                      size: AppSize.icone,
                      color: AppColors.tinta,
                    ),
                  ),
                ),
                const SizedBox(width: AppSpace.s8),
                Expanded(
                  child: Semantics(
                    liveRegion: true,
                    child: Text(
                      sentAt == null
                          ? 'Oferta enviada'
                          : MediatorOffersCopy.sentOn(sentAt),
                      style: AppType.corpoForte,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpace.s8),
            if (c.canEditOffer) ...[
              Text(MediatorOffersCopy.canEditNote, style: muted),
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: TextAction(
                  label: MediatorOffersCopy.edit,
                  onPressed: c.online ? onEdit : null,
                  disabledReason: c.online
                      ? null
                      : MediatorOffersCopy.giveOffline,
                ),
              ),
            ] else if (offer.content.editedAt != null)
              Text(
                MediatorOffersCopy.editedNoMore(offer.content.editedAt!),
                style: muted,
              ),
            const SizedBox(height: AppSpace.s16),
            OfferSheet(
              data: offerSheetDataFor(
                offer.content,
                receivedLabel: MediatorOffersCopy.sentSheetKicker,
              ),
              semanticsLabel: 'Oferta enviada, ${offer.content.officeName}',
            ),
          ],
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Wrap(
          spacing: AppSpace.s12,
          crossAxisAlignment: WrapCrossAlignment.end,
          children: [
            Semantics(
              header: true,
              child: Text(
                MediatorOffersCopy.groupTitle,
                style: AppType.rotulo.copyWith(color: AppColors.tintaMedia),
              ),
            ),
            if (offer != null)
              Text(
                MediatorOffersCopy.groupHint,
                style: AppType.registo.copyWith(color: AppColors.tintaMedia),
              ),
          ],
        ),
        const SizedBox(height: AppSpace.s8),
        const AppRule(),
        const SizedBox(height: AppSpace.s12),
        body,
      ],
    );
  }
}

/// O fundo `realce` que desvanece uma vez ("Oferta enviada": o resultado
/// está no sítio, sem toast). Com "reduzir movimento", corte direto.
class _Realce extends StatelessWidget {
  const _Realce({
    required this.active,
    required this.onDone,
    required this.child,
  });

  final bool active;
  final VoidCallback onDone;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (!active) return child;
    return TweenAnimationBuilder<Color?>(
      tween: ColorTween(begin: AppColors.realce, end: AppColors.nenhuma),
      duration: AppMotion.resolve(context, AppMotion.realce),
      curve: AppMotion.sair,
      onEnd: onDone,
      builder: (context, color, child) => DecoratedBox(
        decoration: BoxDecoration(color: color),
        child: child,
      ),
      child: child,
    );
  }
}

/// A barra fixa "Ofertas: 1 de 3 · até 8 dez 2026" + "Dar oferta" (médio e
/// compacto, antes de dar).
class GiveOfferBar extends StatelessWidget {
  const GiveOfferBar({
    super.key,
    required this.request,
    required this.reason,
    required this.onGive,
  });

  final MediatorPublicRequest request;
  final String? reason;
  final VoidCallback onGive;

  @override
  Widget build(BuildContext context) {
    final compact = AppBreakpoints.fromContext(context) == Breakpoint.compacto;
    final r = request;
    final line = Text(
      r.offersUntil == null
          ? MediatorOffersCopy.offersLine(r.offersCount, r.offersMax)
          : MediatorOffersCopy.offersLineUntil(
              r.offersCount,
              r.offersMax,
              r.offersUntil!,
            ),
      style: AppType.corpoForte,
    );
    final button = PrimaryButton(
      label: MediatorOffersCopy.give,
      icon: Icons.arrow_forward,
      principal: compact,
      expand: compact,
      reasonAlignEnd: !compact,
      disabledReason: reason,
      onPressed: reason == null ? onGive : null,
    );
    if (compact) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          line,
          const SizedBox(height: AppSpace.s12),
          button,
        ],
      );
    }
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(child: line),
        const SizedBox(width: AppSpace.s24),
        button,
      ],
    );
  }
}

/// "Bloquear este cliente" no fim do resumo, sem revelar quem é.
class BlockClientBlock extends StatelessWidget {
  const BlockClientBlock({
    super.key,
    required this.controller,
    required this.onBlocked,
  });

  final BlockClientController controller;

  /// Depois de o servidor confirmar: o ecrã passa a "já não está
  /// disponível".
  final VoidCallback onBlocked;

  Future<void> _open(BuildContext context) async {
    final c = controller;
    if (!c.openBlock()) return;
    var done = false;
    await showConfirmSheet<void>(
      context,
      builder: (sheet) => ListenableBuilder(
        listenable: c,
        builder: (context, _) {
          final busy = c.phase == BlockPhase.blocking;
          return PopScope(
            canPop: !busy,
            child: ConfirmSheet(
              title: MediatorOffersCopy.blockTitle,
              message: MediatorOffersCopy.blockMessage,
              body: Text(
                MediatorOffersCopy.blockDetail,
                style: AppType.corpoPequeno.copyWith(
                  color: AppColors.tintaMedia,
                ),
              ),
              errorMessage: c.error == BlockError.failed
                  ? MediatorOffersCopy.blockFailed
                  : null,
              confirmLabel: MediatorOffersCopy.blockConfirm,
              loadingLabel: MediatorOffersCopy.blocking,
              loading: busy,
              cancelLabel: MediatorOffersCopy.cancel,
              onCancel: () => Navigator.of(sheet).pop(),
              onConfirm: () async {
                final ok = await c.confirmBlock();
                if (ok) done = true;
                if ((ok || c.error == BlockError.unavailable) &&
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
    if (done || c.blocked != null || c.error == BlockError.unavailable) {
      onBlocked();
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final online = controller.online;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            const AppRule(),
            const SizedBox(height: AppSpace.s24),
            Text(
              MediatorOffersCopy.blockSupport,
              style: AppType.corpo.copyWith(color: AppColors.tintaMedia),
            ),
            const SizedBox(height: AppSpace.s16),
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: SecondaryButton(
                label: MediatorOffersCopy.blockAction,
                danger: true,
                onPressed: online ? () => _open(context) : null,
                disabledReason: online ? null : MediatorOffersCopy.blockOffline,
              ),
            ),
          ],
        );
      },
    );
  }
}
