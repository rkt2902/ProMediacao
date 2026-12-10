import 'package:material_ui/material_ui.dart';

import '../../../core/design/motion.dart';
import '../../../core/design/tokens.dart';
import '../../../core/design/typography.dart';
import '../../../core/widgets/widgets.dart';
import '../../requests/domain/offer_models.dart';
import '../../requests/domain/public_request_models.dart';
import 'offers_copy.dart';
import 'offers_section.dart';
import 'public_requests_copy.dart';

/// A linha de estado do pedido público (ícone `iconePequeno` + `corpoForte` +
/// apoio `corpoPequeno` `tintaMedia`), com, conforme o estado, "Responder ao
/// pedido" (a única ação principal) e a comparação "Indicativo | Confirmado".
class PublicRequestStatusBlock extends StatelessWidget {
  const PublicRequestStatusBlock({
    super.key,
    required this.request,
    required this.onRespond,
  });

  final MyPublicRequest request;

  /// "Responder ao pedido" (o pedido normal nascido da escolha).
  final ValueChanged<String> onRespond;

  @override
  Widget build(BuildContext context) {
    final r = request;
    final c = r.choice;
    final office = c?.officeName ?? '';
    // O acesso retirado (3.9) vale em qualquer fase: o servidor pode manter
    // `confirmado` ou passar a `para_escolher`.
    final withdrawn = c?.state == ChoiceState.accessWithdrawn;
    final (IconData icon, String title, String? detail, bool strong) = withdrawn
        ? (
            Icons.undo,
            OffersCopy.accessWithdrawn(office),
            OffersCopy.accessWithdrawnDetail(r.chooseUntil),
            false,
          )
        : switch (r.phase) {
            PublicRequestPhase.waiting => (
              Icons.schedule,
              PublicRequestsCopy.waitingUntil(r.openUntil),
              PublicRequestsCopy.closesEarly,
              true,
            ),
            PublicRequestPhase.withOffers => (
              Icons.schedule,
              OffersCopy.withOffers(r.offersCount),
              OffersCopy.withOffersDetail(r.offersUntil),
              true,
            ),
            PublicRequestPhase.toChoose => (
              Icons.schedule,
              OffersCopy.chooseUntilTitle(r.chooseUntil),
              OffersCopy.chooseUntilDetail,
              true,
            ),
            PublicRequestPhase.chosen => switch (c?.state) {
              ChoiceState.deadlinePassed => (
                Icons.schedule,
                OffersCopy.deadlinePassed(office, c?.confirmUntil),
                OffersCopy.deadlinePassedDetail(r.chooseUntil),
                false,
              ),
              ChoiceState.refused => (
                Icons.block,
                OffersCopy.refused(office),
                OffersCopy.refusedDetail(office, r.chooseUntil),
                false,
              ),
              ChoiceState.accessWithdrawn => (
                Icons.undo,
                OffersCopy.accessWithdrawn(office),
                OffersCopy.accessWithdrawnDetail(r.chooseUntil),
                false,
              ),
              _ => (
                Icons.schedule,
                OffersCopy.awaiting(office, c?.confirmUntil),
                OffersCopy.awaitingDetail,
                true,
              ),
            },
            PublicRequestPhase.confirmed => (
              Icons.check_circle_outline,
              OffersCopy.confirmed(office, c?.confirmedAt ?? r.closedAt),
              null,
              true,
            ),
            PublicRequestPhase.expired => (
              Icons.schedule,
              OffersCopy.endedNoChoice(r.chooseUntil ?? r.closedAt),
              null,
              false,
            ),
            PublicRequestPhase.noOffers => (
              Icons.schedule,
              PublicRequestsCopy.endedNoOffers(r.closedAt ?? r.openUntil),
              null,
              false,
            ),
            PublicRequestPhase.cancelled => (
              Icons.block,
              PublicRequestsCopy.cancelledBy(
                r.cancelledAt ?? r.closedAt ?? r.openUntil,
              ),
              null,
              false,
            ),
            PublicRequestPhase.unknown => (
              Icons.schedule,
              PublicRequestsCopy.statusLine(r),
              null,
              false,
            ),
          };
    final color = strong ? AppColors.tinta : AppColors.tintaMedia;
    final requestId = c?.requestId;
    final awaiting =
        r.phase == PublicRequestPhase.chosen &&
        (c == null || c.state == ChoiceState.awaitingConfirmation);

    final line = Semantics(
      container: true,
      label: detail == null ? title : '$title. $detail',
      excludeSemantics: true,
      child: AnimatedSwitcher(
        duration: AppMotion.resolve(context, AppMotion.base),
        switchInCurve: AppMotion.mudar,
        switchOutCurve: AppMotion.mudar,
        child: Column(
          key: ValueKey('$icon|$title'),
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.only(top: AppSpace.s4),
                  child: Icon(icon, size: AppSize.iconePequeno, color: color),
                ),
                const SizedBox(width: AppSpace.s8),
                Expanded(
                  child: Text(
                    title,
                    style: (strong ? AppType.corpoForte : AppType.corpo)
                        .copyWith(color: color),
                  ),
                ),
              ],
            ),
            if (detail != null)
              Padding(
                padding: const EdgeInsetsDirectional.only(
                  start: AppSize.iconePequeno + AppSpace.s8,
                ),
                child: Text(
                  detail,
                  style: AppType.corpoPequeno.copyWith(
                    color: AppColors.tintaMedia,
                  ),
                ),
              ),
          ],
        ),
      ),
    );

    final confirmed =
        !withdrawn &&
        r.phase == PublicRequestPhase.confirmed &&
        c != null &&
        c.confirmedPremium != null &&
        OffersCopy.premiumRange(c) != null;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        line,
        if (awaiting && requestId != null) ...[
          const SizedBox(height: AppSpace.s16),
          // Recuado como o texto da linha de estado (depois do ícone).
          Padding(
            padding: const EdgeInsetsDirectional.only(
              start: AppSize.iconePequeno + AppSpace.s8,
            ),
            child: Align(
              alignment: AlignmentDirectional.centerStart,
              child: PrimaryButton(
                label: OffersCopy.respondRequest,
                icon: Icons.arrow_forward,
                principal: true,
                onPressed: () => onRespond(requestId),
              ),
            ),
          ),
        ],
        if (confirmed) ...[
          const SizedBox(height: AppSpace.s16),
          OfferPremiumComparison(
            indicative: OffersCopy.premiumRange(c)!,
            confirmed: '${c.confirmedPremium!.format()} €',
            aboveMaxPct: c.aboveMaxPct,
            reason: c.confirmReasonLabel,
          ),
        ],
      ],
    );
  }
}
