import 'package:material_ui/material_ui.dart';

import '../../../app/app_scope.dart';
import '../../../app/routes.dart';
import '../../../core/design/tokens.dart';
import '../../../core/design/typography.dart';
import '../../../core/widgets/widgets.dart';
import '../../auth/presentation/session_colophon.dart';
import '../../notifications/presentation/mediator_frame.dart';
import '../../public_requests/presentation/public_requests_copy.dart';
import '../../public_requests/presentation/public_summary_rows.dart';
import '../../public_requests/presentation/see_group.dart';
import '../../requests/application/block_client_controller.dart';
import '../../requests/application/public_request_summary_controller.dart';
import '../../requests/domain/public_request_models.dart';
import 'mediator_copy.dart';
import 'offers_copy.dart';
import 'public_requests_copy.dart';
import 'request_parts.dart';
import 'summary_offer_group.dart';

/// Resumo de um pedido público para o mediador (006a, ecrã 8): a mesma folha
/// do cliente, sem as marcas de simplificação e sem selecionar o texto, e o
/// bloco "O que o escritório não vê". Só leitura. Nunca mostra nada do
/// cliente, e todos os casos sem permissão dizem o mesmo.
class PublicRequestSummaryPage extends StatefulWidget {
  const PublicRequestSummaryPage({super.key, required this.publicRequestId});

  final String publicRequestId;

  @override
  State<PublicRequestSummaryPage> createState() =>
      _PublicRequestSummaryPageState();
}

class _PublicRequestSummaryPageState extends State<PublicRequestSummaryPage> {
  PublicRequestSummaryController? _c;
  BlockClientController? _block;

  PublicRequestSummaryController get c => _c!;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_c != null) return;
    final s = AppScope.of(context);
    _c = PublicRequestSummaryController(
      s.officePublicRequests,
      s.connectivity,
      publicRequestId: widget.publicRequestId,
      offers: s.officeOffers,
      offersHandoff: s.offersHandoff,
    )..start();
    _block = BlockClientController(
      s.officeOffers,
      s.connectivity,
      publicRequestId: widget.publicRequestId,
    );
  }

  @override
  void dispose() {
    _block?.dispose();
    _c?.dispose();
    super.dispose();
  }

  void _toList() => goTo(context, AppRoutes.mediatorPublicRequests);

  void _giveOffer() =>
      goTo(context, AppRoutes.mediatorOfferForm(widget.publicRequestId));

  @override
  Widget build(BuildContext context) {
    final services = AppScope.of(context);
    final wide = AppBreakpoints.fromContext(context) == Breakpoint.largo;
    return ListenableBuilder(
      listenable: Listenable.merge([
        c,
        services.connectivity,
        services.session,
      ]),
      builder: (context, _) {
        final online = services.connectivity.online;
        final session = services.session;
        final r = c.request;
        final showBar =
            !wide &&
            c.load == PublicSummaryLoad.ready &&
            r != null &&
            c.myOfferLoaded &&
            c.myOffer == null;
        return MediatorFrame(
          tabLabel: session.session?.officeName ?? MediatorCopy.fallbackOffice,
          accountName: accountNameFor(session.session),
          onSignOut: session.signOut,
          backLabel: MediatorPublicCopy.backToList,
          onBack: _toList,
          maxWidth: wide ? AppSize.larguraLista : AppSize.larguraLeitura,
          banner: OfflineBar(
            visible: !online,
            message: MediatorPublicCopy.offlineSummary(c.loadedAt),
          ),
          bottom: showBar
              ? GiveOfferBar(
                  request: r,
                  reason: giveOfferBlockReason(c, r),
                  onGive: _giveOffer,
                )
              : null,
          colophon: const SessionColophon(),
          child: Padding(
            padding: const EdgeInsets.only(top: PageFrame.contentTop),
            child: _content(context, online),
          ),
        );
      },
    );
  }

  Widget _content(BuildContext context, bool online) {
    final bp = AppBreakpoints.fromContext(context);
    final compact = bp == Breakpoint.compacto;
    Widget title(String text) => Focus(
      autofocus: !compact,
      child: Semantics(
        header: true,
        child: Text(text, style: AppType.tituloPara(bp)),
      ),
    );
    final muted = AppType.corpo.copyWith(color: AppColors.tintaMedia);

    switch (c.load) {
      case PublicSummaryLoad.loading:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            title(MediatorPublicCopy.summaryTitle),
            const SizedBox(height: AppSpace.s8),
            Text(MediatorPublicCopy.summaryIntro, style: muted),
            const SizedBox(height: AppSpace.s32),
            const SkeletonRows(count: 6),
          ],
        );
      case PublicSummaryLoad.unavailable:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            title(MediatorPublicCopy.unavailableTitle),
            const SizedBox(height: AppSpace.s8),
            Text(
              c.blocked
                  ? MediatorOffersCopy.blockedSupport
                  : MediatorPublicCopy.unavailableBody,
              style: muted,
            ),
            const SizedBox(height: AppSpace.s24),
            PrimaryButton(
              label: MediatorPublicCopy.entryView,
              principal: compact,
              expand: compact,
              onPressed: _toList,
            ),
          ],
        );
      case PublicSummaryLoad.readLimited:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            title(MediatorPublicCopy.summaryTitle),
            const SizedBox(height: AppSpace.s32),
            InlineNotice(
              kind: NoticeKind.aviso,
              message: MediatorPublicCopy.readLimited,
              actionLabel: MediatorPublicCopy.retry,
              onAction: online ? c.reload : null,
            ),
          ],
        );
      case PublicSummaryLoad.error:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            title(MediatorPublicCopy.summaryTitle),
            const SizedBox(height: AppSpace.s32),
            InlineNotice(
              kind: NoticeKind.erro,
              message: MediatorPublicCopy.summaryError,
              actionLabel: MediatorPublicCopy.retry,
              onAction: online ? c.reload : null,
            ),
          ],
        );
      case PublicSummaryLoad.ready:
        break;
    }
    final r = c.request;
    if (r == null) return const SizedBox.shrink();
    final wide = bp == Breakpoint.largo;
    final group = YourOfferGroup(
      controller: c,
      request: r,
      showGiveButton: wide,
      onGive: _giveOffer,
      onEdit: _giveOffer,
    );
    final notSeen = const SeeGroup(
      icon: Icons.visibility_off,
      title: MediatorPublicCopy.notSeenTitle,
      lines: MediatorPublicCopy.notSeen,
    );
    final sheet = _sheet(r);
    final Widget main;
    if (wide) {
      main = Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: AppSize.larguraLeitura,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                sheet,
                const SizedBox(height: AppSpace.s32),
                notSeen,
              ],
            ),
          ),
          const SizedBox(width: AppSpace.s48),
          Expanded(child: group),
        ],
      );
    } else {
      main = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          sheet,
          if (c.myOffer != null) ...[
            const SizedBox(height: AppSpace.s32),
            group,
          ],
          const SizedBox(height: AppSpace.s32),
          notSeen,
        ],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        title(MediatorPublicCopy.summaryTitle),
        const SizedBox(height: AppSpace.s8),
        Text(MediatorPublicCopy.summaryIntro, style: muted),
        const SizedBox(height: AppSpace.s32),
        main,
        const SizedBox(height: AppSpace.s48),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: AppSize.larguraLeitura),
            child: BlockClientBlock(
              controller: _block!,
              onBlocked: c.markBlocked,
            ),
          ),
        ),
        const SizedBox(height: AppSpace.s48),
      ],
    );
  }

  Widget _sheet(MediatorPublicRequest r) {
    return PublicSummarySheet(
      title: r.typeName,
      subtitle: PublicRequestsCopy.publicIn(
        summaryDistrict(r.summary) ?? r.districtLabel,
      ),
      reference: r.ref.isEmpty ? null : r.ref,
      rows: summaryRows(r.summary),
      footer: [
        MediatorPublicCopy.sheetPublished(r.publishedDaysAgo),
        MediatorPublicCopy.offersLine(r.offersCount, r.offersMax),
        if (r.offersUntil != null)
          MediatorPublicCopy.sheetOffersUntil(r.offersUntil!),
      ],
      showSimplifications: false,
      selectable: false,
    );
  }
}
