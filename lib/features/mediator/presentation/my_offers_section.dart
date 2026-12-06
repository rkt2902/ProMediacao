import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../../core/design/tokens.dart';
import '../../../core/design/typography.dart';
import '../../../core/format/dates.dart';
import '../../../core/widgets/widgets.dart';
import '../../requests/application/my_offers_controller.dart';
import '../../requests/domain/offer_models.dart';
import 'offer_stamp.dart';
import 'offers_copy.dart';
import 'public_requests_copy.dart';
import 'request_parts.dart';

/// "As minhas ofertas" (006b, ecrã 15): 2.ª secção de Pedidos públicos. Só
/// as ofertas deste escritório, das mais recentes, com o carimbo do estado.
/// Nunca diz quem foi escolhido nem porquê, e nunca nada do cliente.
class MyOffersSection extends StatelessWidget {
  const MyOffersSection({
    super.key,
    required this.controller,
    required this.online,
    required this.onOpenPublic,
    required this.onOpenRequest,
  });

  final MyOffersController controller;
  final bool online;

  /// Abre o resumo do pedido público.
  final void Function(OfficeOffer offer) onOpenPublic;

  /// "Abrir o pedido" (a Escolhida): o pedido normal.
  final void Function(OfficeOffer offer) onOpenRequest;

  @override
  Widget build(BuildContext context) {
    final c = controller;
    final muted = AppType.corpo.copyWith(color: AppColors.tintaMedia);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        SectionHeader(
          title: MediatorOffersCopy.myOffersTitle,
          count: c.load == MyOffersLoad.ready ? '${c.totalCount}' : null,
        ),
        const SizedBox(height: AppSpace.s12),
        Text(MediatorOffersCopy.myOffersSupport, style: muted),
        const SizedBox(height: AppSpace.s24),
        _body(context),
      ],
    );
  }

  Widget _body(BuildContext context) {
    final c = controller;
    switch (c.load) {
      case MyOffersLoad.loading:
        return const SkeletonRows(count: 4);
      case MyOffersLoad.error:
        return InlineNotice(
          kind: NoticeKind.erro,
          message: MediatorOffersCopy.myOffersError,
          actionLabel: MediatorOffersCopy.retry,
          onAction: online ? c.reload : null,
        );
      case MyOffersLoad.ready:
        break;
    }
    if (c.isEmpty) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Semantics(
            header: true,
            child: Text(
              MediatorOffersCopy.myOffersEmptyTitle,
              style: AppType.corpoForte,
            ),
          ),
          const SizedBox(height: AppSpace.s8),
          Text(
            MediatorOffersCopy.myOffersEmptyBody,
            style: AppType.corpo.copyWith(color: AppColors.tintaMedia),
          ),
        ],
      );
    }
    final bp = AppBreakpoints.fromContext(context);
    final scale = math.max(1.0, MediaQuery.textScalerOf(context).scale(1));
    return LayoutBuilder(
      builder: (context, box) {
        final layout = _layout(box.maxWidth, bp, scale);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            if (layout != _Layout.stacked)
              _Header(layout: layout, scale: scale),
            RuledList(
              children: [
                for (final o in c.items)
                  _OfferRow(
                    key: ValueKey(o.offerId),
                    offer: o,
                    layout: layout,
                    scale: scale,
                    onOpenPublic: () => onOpenPublic(o),
                    onOpenRequest: () => onOpenRequest(o),
                  ),
              ],
            ),
            if (c.moreFailed) ...[
              const SizedBox(height: AppSpace.s16),
              InlineNotice(
                kind: NoticeKind.erro,
                message: MediatorOffersCopy.myOffersMoreError,
                actionLabel: MediatorOffersCopy.retry,
                onAction: online ? c.loadMore : null,
              ),
            ],
            const SizedBox(height: AppSpace.s24),
            Text(
              MediatorOffersCopy.myOffersShown(c.items.length, c.totalCount),
              style: AppType.registo,
            ),
            if (c.hasMore) ...[
              const SizedBox(height: AppSpace.s12),
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: SecondaryButton(
                  label: MediatorPublicCopy.showMore,
                  loadingLabel: MediatorPublicCopy.loadingMore,
                  loading: c.loadingMore,
                  expand: bp == Breakpoint.compacto,
                  onPressed: c.canLoadMore ? c.loadMore : null,
                  disabledReason: online
                      ? null
                      : MediatorPublicCopy.showMoreOffline,
                ),
              ),
            ],
          ],
        );
      },
    );
  }

  _Layout _layout(double width, Breakpoint bp, double scale) {
    const gap = AppSpace.s16;
    final three =
        width -
        (AppSize.colunaEtapa + AppSize.colunaData) * scale -
        2 * gap;
    final two = width - AppSize.colunaData * scale - gap;
    var level = switch (bp) {
      Breakpoint.largo => 3,
      Breakpoint.medio => 2,
      Breakpoint.compacto => 1,
    };
    if (level == 3 && three < AppSize.textoMinimo) level = 2;
    if (level == 2 && two < AppSize.textoMinimo) level = 1;
    return switch (level) {
      3 => _Layout.table3,
      2 => _Layout.table2,
      _ => _Layout.stacked,
    };
  }
}

enum _Layout { table3, table2, stacked }

class _Header extends StatelessWidget {
  const _Header({required this.layout, required this.scale});

  final _Layout layout;
  final double scale;

  @override
  Widget build(BuildContext context) {
    final style = AppType.rotulo.copyWith(color: AppColors.tintaMedia);
    const gap = SizedBox(width: AppSpace.s16);
    Widget col(String text, double width) =>
        SizedBox(width: width, child: Text(text, style: style));
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpace.s12),
      child: Row(
        children: [
          Expanded(child: Text(MediatorOffersCopy.colRequest, style: style)),
          gap,
          if (layout == _Layout.table3) ...[
            col(MediatorOffersCopy.colOffer, AppSize.colunaEtapa * scale),
            gap,
          ],
          col(MediatorOffersCopy.colState, AppSize.colunaData * scale),
        ],
      ),
    );
  }
}

class _OfferRow extends StatelessWidget {
  const _OfferRow({
    super.key,
    required this.offer,
    required this.layout,
    required this.scale,
    required this.onOpenPublic,
    required this.onOpenRequest,
  });

  final OfficeOffer offer;
  final _Layout layout;
  final double scale;
  final VoidCallback onOpenPublic;
  final VoidCallback onOpenRequest;

  DateTime? get _when =>
      offer.status == OfficeOfferStatus.sent
      ? (offer.content.createdAt ?? offer.statusAt)
      : (offer.statusAt ?? offer.content.createdAt);

  @override
  Widget build(BuildContext context) {
    final o = offer;
    final muted = AppType.registo.copyWith(color: AppColors.tintaMedia);
    final wide = layout == _Layout.table3;
    final stacked = layout == _Layout.stacked;
    final when = _when;

    final request = Wrap(
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: AppSpace.s12,
      children: [
        NameLink(
          label: o.typeName,
          onPressed: onOpenPublic,
          semanticsLabel:
              '${o.typeName}, referência ${o.ref}, ${o.districtLabel}',
        ),
        Text('Ref. ${o.ref}', style: muted),
      ],
    );

    final premium = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          MediatorOffersCopy.offerPremium(o),
          style: AppType.corpo.copyWith(
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
        if (o.content.insurerLabel != null)
          Text(o.content.insurerLabel!, style: muted),
      ],
    );

    final state = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        OfferStamp(status: o.status),
        if (when != null) ...[
          const SizedBox(height: AppSpace.s4),
          Text(
            o.status == OfficeOfferStatus.cancelled
                ? MediatorOffersCopy.byClient(when)
                : AppDates.date(when),
            style: muted,
          ),
        ],
        if (o.status == OfficeOfferStatus.chosen && o.requestId != null)
          TextAction(
            label: MediatorOffersCopy.openRequest,
            onPressed: onOpenRequest,
            semanticsLabel:
                '${MediatorOffersCopy.openRequest}: ${o.typeName}, '
                'referência ${o.ref}',
          ),
      ],
    );

    final left = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        request,
        const SizedBox(height: AppSpace.s4),
        Text(o.districtLabel, style: AppType.corpo),
        if (!wide) ...[
          const SizedBox(height: AppSpace.s8),
          premium,
        ],
        if (stacked) ...[const SizedBox(height: AppSpace.s12), state],
      ],
    );

    const gap = SizedBox(width: AppSpace.s16);
    return RuledRow(
      padding: const EdgeInsets.symmetric(vertical: AppSpace.s12),
      child: stacked
          ? left
          : Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(child: left),
                gap,
                if (wide) ...[
                  SizedBox(width: AppSize.colunaEtapa * scale, child: premium),
                  gap,
                ],
                SizedBox(width: AppSize.colunaData * scale, child: state),
              ],
            ),
    );
  }
}
