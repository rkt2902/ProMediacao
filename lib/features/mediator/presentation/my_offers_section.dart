import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../../core/design/tokens.dart';
import '../../../core/design/typography.dart';
import '../../../core/widgets/widgets.dart';
import '../../requests/application/my_offers_controller.dart';
import '../../requests/application/office_stats_controller.dart';
import '../../requests/domain/offer_models.dart';
import 'offer_stamp.dart';
import 'office_stats_group.dart';
import 'offers_copy.dart';
import 'public_requests_copy.dart';
import 'stats_copy.dart';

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
    this.stats,
  });

  final MyOffersController controller;

  /// 006c: os números do escritório (grupo por cima da lista) e o estado de
  /// suspensão. Nulo: só a lista, como na 006b.
  final OfficeStatsController? stats;
  final bool online;

  /// Abre o resumo do pedido público.
  final void Function(OfficeOffer offer) onOpenPublic;

  /// "Abrir o pedido" (a Escolhida): o pedido normal.
  final void Function(OfficeOffer offer) onOpenRequest;

  @override
  Widget build(BuildContext context) {
    final stats = this.stats;
    if (stats == null) return _section(context, null);
    return ListenableBuilder(
      listenable: Listenable.merge([controller, stats]),
      builder: (context, _) => _section(context, stats),
    );
  }

  Widget _section(BuildContext context, OfficeStatsController? stats) {
    final c = controller;
    final muted = AppType.corpo.copyWith(color: AppColors.tintaMedia);
    // Nunca deu ofertas: a secção inteira é um estado vazio (sem faixa de
    // zeros), com a nota dos 30%.
    final never =
        stats != null &&
        stats.load == OfficeStatsLoad.ready &&
        (stats.stats?.neverOffered ?? false) &&
        c.isEmpty;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        SectionHeader(
          title: MediatorOffersCopy.myOffersTitle,
          count: c.load == MyOffersLoad.ready && c.totalCount > 0
              ? '${c.totalCount}'
              : null,
        ),
        const SizedBox(height: AppSpace.s12),
        if (never)
          _neverOffered()
        else ...[
          if (stats == null) ...[
            Text(MediatorOffersCopy.myOffersSupport, style: muted),
            const SizedBox(height: AppSpace.s24),
          ] else ...[
            OfficeStatsGroup(controller: stats),
            const SizedBox(height: AppSpace.s32),
            GroupHeader(
              title: c.load == MyOffersLoad.ready
                  ? '${MediatorStatsCopy.offersGroupTitle} · ${c.totalCount}'
                  : MediatorStatsCopy.offersGroupTitle,
            ),
            const SizedBox(height: AppSpace.s12),
            Text(MediatorStatsCopy.offersGroupSupport, style: muted),
            const SizedBox(height: AppSpace.s24),
          ],
          _body(context),
        ],
      ],
    );
  }

  Widget _neverOffered() => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    mainAxisSize: MainAxisSize.min,
    children: [
      Semantics(
        header: true,
        child: Text(MediatorStatsCopy.neverTitle, style: AppType.corpoForte),
      ),
      const SizedBox(height: AppSpace.s8),
      Align(
        alignment: AlignmentDirectional.centerStart,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: AppSize.larguraLeitura),
          child: Text(
            MediatorStatsCopy.neverBody,
            style: AppType.corpo.copyWith(color: AppColors.tintaMedia),
          ),
        ),
      ),
      const SizedBox(height: AppSpace.s16),
      const StatsRuleNote(),
    ],
  );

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
                    suspended: stats?.suspended ?? false,
                    suspendedAt: stats?.suspension.suspendedAt,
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
        width - (AppSize.colunaEtapa + AppSize.colunaData) * scale - 2 * gap;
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
    Widget col(String text, double width) => SizedBox(
      width: width,
      child: Text(text, style: style),
    );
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
    this.suspended = false,
    this.suspendedAt,
  });

  /// Escritório suspenso: as ofertas por escolher estão "Já não disponível".
  final bool suspended;
  final DateTime? suspendedAt;

  final OfficeOffer offer;
  final _Layout layout;
  final double scale;
  final VoidCallback onOpenPublic;
  final VoidCallback onOpenRequest;

  /// A linha de data por baixo do carimbo, com o verbo de cada estado.
  /// `statusAt` é o envio, a escolha, o fecho, o fim da validade ou o
  /// cancelamento, conforme o estado.
  String? get _whenLine {
    final c = offer.content;
    final at = offer.statusAt ?? c.createdAt;
    switch (offer.status) {
      case OfficeOfferStatus.sent:
        if (suspended) return MediatorStatsCopy.unavailableSince(suspendedAt);
        final until = c.validUntil;
        if (until != null) return MediatorOffersCopy.validUntilOn(until);
        final sent = c.createdAt ?? at;
        return sent == null ? null : MediatorOffersCopy.sentOnDay(sent);
      case OfficeOfferStatus.chosen:
        return at == null ? null : MediatorOffersCopy.chosenOn(at);
      case OfficeOfferStatus.notChosen:
        return at == null ? null : MediatorOffersCopy.requestClosedOn(at);
      case OfficeOfferStatus.expired:
        final until = at ?? c.validUntil;
        return until == null ? null : MediatorOffersCopy.validUntilOn(until);
      case OfficeOfferStatus.cancelled:
        return at == null ? null : MediatorOffersCopy.byClient(at);
    }
  }

  @override
  Widget build(BuildContext context) {
    final o = offer;
    final muted = AppType.registo.copyWith(color: AppColors.tintaMedia);
    final mutedSmall = AppType.corpoPequeno.copyWith(
      color: AppColors.tintaMedia,
    );
    final wide = layout == _Layout.table3;
    final stacked = layout == _Layout.stacked;
    final when = _whenLine;

    final request = AppPressable(
      onPressed: onOpenPublic,
      semanticsLabel: '${o.typeName}, referência ${o.ref}, ${o.districtLabel}',
      builder: (context, s) {
        final strong = s.hovered || s.focused || s.pressed;
        return ConstrainedBox(
          constraints: const BoxConstraints(minHeight: AppSize.alvoMinimo),
          child: Align(
            alignment: AlignmentDirectional.centerStart,
            widthFactor: 1,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Wrap(
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: AppSpace.s12,
                  children: [
                    Text(
                      o.typeName,
                      style: AppType.corpoForte.copyWith(
                        decoration: TextDecoration.underline,
                        decorationColor: strong
                            ? AppColors.tinta
                            : AppColors.reguaForte,
                        decorationThickness: strong
                            ? AppStroke.foco
                            : AppStroke.fino,
                      ),
                    ),
                    Text('Ref. ${o.ref}', style: muted),
                  ],
                ),
                const SizedBox(height: AppSpace.s4),
                Text(o.districtLabel, style: AppType.corpo),
              ],
            ),
          ),
        );
      },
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
          Text(o.content.insurerLabel!, style: mutedSmall),
      ],
    );

    final state = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        OfferStamp(status: o.status, unavailable: suspended),
        if (when != null) ...[
          const SizedBox(height: AppSpace.s4),
          Text(when, style: muted),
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
        if (!wide) ...[const SizedBox(height: AppSpace.s8), premium],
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
