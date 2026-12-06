import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/routes.dart';
import '../../../core/design/tokens.dart';
import '../../../core/design/typography.dart';
import '../../../core/widgets/widgets.dart';
import '../../public_requests/presentation/offer_sheet_data.dart';
import '../../public_requests/presentation/offers_copy.dart';
import '../../public_requests/presentation/offers_section.dart';
import '../../requests/application/request_public_context_controller.dart';

/// Secção "Pedido público" do ecrã de resposta da cliente (006b, ecrã 11), no
/// sítio onde estava "Propostas": "A oferta que escolheu" (folha compacta),
/// "Indicativo | Confirmado" com o prémio confirmado e "Ver o pedido
/// público". Só existe se o pedido nasceu de uma escolha.
class RequestPublicSection extends StatelessWidget {
  const RequestPublicSection({super.key, required this.controller});

  final RequestPublicContextController controller;

  /// O aviso "Acesso dado a {escritório}. Pedido feito." (uma vez).
  static Widget? madeNotice(RequestPublicContextController c) {
    final chosen = c.chosen;
    if (chosen == null) return null;
    return InlineNotice(
      icon: Icons.check_circle_outline,
      message: OffersCopy.madeTitle(chosen.officeName),
      detail: OffersCopy.madeDetail(chosen.confirmUntil),
      messageIsHeader: true,
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = controller;
    switch (c.load) {
      case RequestContextLoad.none:
        return const SizedBox.shrink();
      case RequestContextLoad.loading:
        // Sem o contexto ainda (ou a reler): nada a mostrar até haver.
        if (c.context == null) return const SizedBox.shrink();
      case RequestContextLoad.error:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            const SectionHeader(title: OffersCopy.publicRequestTitle),
            const SizedBox(height: AppSpace.s16),
            InlineNotice(
              kind: NoticeKind.erro,
              message: OffersCopy.contextFailed,
              actionLabel: OffersCopy.retry,
              onAction: c.reload,
            ),
            const SizedBox(height: AppSpace.s48),
          ],
        );
      case RequestContextLoad.ready:
        break;
    }
    final ctx = c.context!;
    final offer = ctx.offer;
    final premium = offerPremiumText(offer);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        const SectionHeader(title: OffersCopy.publicRequestTitle),
        const SizedBox(height: AppSpace.s16),
        Text(
          OffersCopy.chosenOfferIntro,
          style: AppType.corpo.copyWith(color: AppColors.tintaMedia),
        ),
        if (ctx.confirmed && premium != null) ...[
          const SizedBox(height: AppSpace.s24),
          OfferPremiumComparison(
            indicative: premium,
            confirmed: '${ctx.confirmedPremium!.format()} €',
            aboveMaxPct: ctx.aboveMaxPct,
            reason: ctx.confirmReasonLabel,
          ),
        ],
        const SizedBox(height: AppSpace.s24),
        OfferSheet(
          data: offerSheetDataFor(offer),
          status: OfferSheetStatus.chosen,
          compact: true,
          chosenLine: ctx.chosenAt == null
              ? null
              : OffersCopy.chosenLine(ctx.chosenAt!),
          semanticsLabel: offer.officeName,
        ),
        const SizedBox(height: AppSpace.s16),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: TextAction(
            label: OffersCopy.viewPublicRequest,
            icon: Icons.arrow_forward,
            onPressed: () =>
                context.go(AppRoutes.clientPublicRequest(ctx.publicRequestId)),
          ),
        ),
        const SizedBox(height: AppSpace.s48),
      ],
    );
  }
}
