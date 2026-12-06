import 'package:material_ui/material_ui.dart';

import '../../../core/design/tokens.dart';
import '../../../core/design/typography.dart';
import '../../../core/widgets/widgets.dart';
import '../../requests/application/public_request_offers_controller.dart';
import '../../requests/domain/offer_models.dart';
import '../../requests/domain/public_request_models.dart';
import 'offer_sheet_data.dart';
import 'offers_copy.dart';
import 'see_group.dart';

/// "Indicativo | Confirmado" lado a lado (ecrã 9 confirmado e secção
/// "Pedido público" do pedido feito): `larguraFormulario`, rótulo `rotulo`,
/// valor `subtitulo`. Acima do máximo: "{n}% acima do máximo" em `corpoForte`
/// e o motivo; nunca a cor `erro` no número (o aviso é que diz).
class OfferPremiumComparison extends StatelessWidget {
  const OfferPremiumComparison({
    super.key,
    required this.indicative,
    required this.confirmed,
    this.aboveMaxPct,
    this.reason,
  });

  /// "410 a 520 €".
  final String indicative;

  /// "498 €".
  final String confirmed;
  final int? aboveMaxPct;

  /// O rótulo do motivo ("Os dados completos diferem do resumo").
  final String? reason;

  @override
  Widget build(BuildContext context) {
    final muted = AppType.corpoPequeno.copyWith(color: AppColors.tintaMedia);
    final above = aboveMaxPct != null && aboveMaxPct! > 0;
    Widget col(String label, String value) => Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            label,
            style: AppType.rotulo.copyWith(color: AppColors.tintaMedia),
          ),
          const SizedBox(height: AppSpace.s4),
          Text(value, style: AppType.subtitulo),
        ],
      ),
    );
    return Entering(
      child: Semantics(
        container: true,
        label:
            '${OffersCopy.indicative}: $indicative. '
            '${OffersCopy.confirmedLabel}: $confirmed.'
            '${above ? ' ${OffersCopy.aboveMax(aboveMaxPct!)}.' : ''}',
        excludeSemantics: true,
        child: ConstrainedBox(
          constraints: const BoxConstraints(
            maxWidth: AppSize.larguraFormulario,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              const AppRule(),
              const SizedBox(height: AppSpace.s12),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  col(OffersCopy.indicative, indicative),
                  const SizedBox(width: AppSpace.s16),
                  col(OffersCopy.confirmedLabel, confirmed),
                ],
              ),
              const SizedBox(height: AppSpace.s12),
              if (above) ...[
                Text(
                  OffersCopy.aboveMax(aboveMaxPct!),
                  style: AppType.corpoForte,
                ),
                if (reason != null)
                  Text(OffersCopy.reasonOf(reason!), style: muted),
              ] else
                Text(OffersCopy.withinRange, style: muted),
            ],
          ),
        ),
      ),
    );
  }
}

/// Secção Ofertas do pedido público (006b, ecrã 9): régua de secção com a
/// contagem, o apoio, as folhas por ordem de chegada (alinhadas em largo) e,
/// com o pedido terminado sem escolha, "Fazer novo pedido público".
class OffersSection extends StatelessWidget {
  const OffersSection({
    super.key,
    required this.controller,
    required this.onChoose,
    required this.onNewPublic,
  });

  final PublicRequestOffersController controller;

  /// "Escolher esta oferta".
  final ValueChanged<String> onChoose;

  /// "Fazer novo pedido público".
  final VoidCallback onNewPublic;

  /// A secção precisa de mais do que a coluna de leitura (2 ou 3 folhas).
  static bool isWide(PublicRequestOffersController c) =>
      c.load == PublicOffersLoad.ready && c.offers.length >= 2;

  @override
  Widget build(BuildContext context) {
    final c = controller;
    final r = c.request;
    if (r == null) return const SizedBox.shrink();
    final muted = AppType.corpoPequeno.copyWith(color: AppColors.tintaMedia);
    final ended = r.phase == PublicRequestPhase.expired;
    final choice = r.choice;

    final children = <Widget>[
      SectionHeader(
        title: OffersCopy.offersTitle,
        count: c.load == PublicOffersLoad.ready
            ? OffersCopy.offersCount(c.count, r.offersMax)
            : null,
      ),
      const SizedBox(height: AppSpace.s16),
    ];

    narrow(Widget w) => Align(
      alignment: AlignmentDirectional.centerStart,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: AppSize.larguraLeitura),
        child: w,
      ),
    );

    if (ended) {
      children.addAll([
        narrow(
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(OffersCopy.endedTitle, style: AppType.corpoForte),
              const SizedBox(height: AppSpace.s8),
              Text(OffersCopy.endedDetail, style: AppType.corpo),
              const SizedBox(height: AppSpace.s24),
              SecondaryButton(
                label: OffersCopy.newPublic,
                principal: true,
                expand: true,
                onPressed: onNewPublic,
              ),
            ],
          ),
        ),
        const SizedBox(height: AppSpace.s24),
      ]);
    } else {
      children.addAll([
        narrow(
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(OffersCopy.offersHelp1, style: muted),
              const SizedBox(height: AppSpace.s8),
              Text(OffersCopy.offersHelp2, style: muted),
              if (r.chooseBlock == ChooseBlock.choiceConfirmed &&
                  choice != null) ...[
                const SizedBox(height: AppSpace.s8),
                Text(
                  OffersCopy.offersHelpConfirmed(choice.officeName),
                  style: muted,
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: AppSpace.s24),
      ]);
    }

    switch (c.load) {
      case PublicOffersLoad.loading:
        children.add(
          narrow(
            const Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SummarySheetSkeleton(),
                SizedBox(height: AppSpace.s24),
                SummarySheetSkeleton(),
              ],
            ),
          ),
        );
      case PublicOffersLoad.error:
        children.add(
          narrow(
            InlineNotice(
              kind: NoticeKind.erro,
              message: OffersCopy.offersLoadFailed,
              actionLabel: OffersCopy.retry,
              onAction: c.refresh,
            ),
          ),
        );
      case PublicOffersLoad.ready:
        final total = c.count;
        final group = OfferSheetGroup(
          sheets: [for (final o in c.offers) _sheetFor(o, total, ended, r)],
        );
        children.add(total >= 2 ? group : narrow(group));
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: children,
    );
  }

  OfferSheet _sheetFor(
    ClientOffer o,
    int total,
    bool ended,
    MyPublicRequest r,
  ) {
    final status = switch (o.status) {
      ClientOfferStatus.chosen => OfferSheetStatus.chosen,
      ClientOfferStatus.expired => OfferSheetStatus.expired,
      ClientOfferStatus.unavailable => OfferSheetStatus.unavailable,
      _ => OfferSheetStatus.normal,
    };
    final action = ended ? OfferChooseAction.none : controller.actionFor(o);
    Widget? button;
    if (action != OfferChooseAction.none) {
      final reason = controller.disabledReason(o);
      button = SecondaryButton(
        key: ValueKey('choose-${o.offerId}'),
        label: OffersCopy.chooseOffer,
        principal: true,
        expand: true,
        onPressed: action == OfferChooseAction.choose
            ? () => onChoose(o.offerId)
            : null,
        disabledReason: switch (reason) {
          OfferChooseDisabled.offline => OffersCopy.chooseOffline,
          OfferChooseDisabled.choicePending => OffersCopy.choosePending(
            r.choice?.officeName ?? '',
            r.choice?.confirmUntil,
          ),
          null => null,
        },
      );
    }
    return OfferSheet(
      key: ValueKey(o.offerId),
      data: offerSheetDataFor(o.content, position: o.position, total: total),
      status: status,
      compact: ended,
      chosenLine: o.chosenAt == null
          ? null
          : OffersCopy.chosenLine(o.chosenAt!),
      action: button,
      statusNote: switch (status) {
        OfferSheetStatus.expired => OffersCopy.expiredNote(
          o.content.validUntil,
        ),
        OfferSheetStatus.unavailable => OffersCopy.unavailableNote,
        _ => null,
      },
      semanticsLabel: OffersCopy.sheetLabel(o.position, total, o.officeName),
    );
  }
}
