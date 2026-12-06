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
import '../../requests/application/public_request_summary_controller.dart';
import '../../requests/domain/public_request_models.dart';
import 'mediator_copy.dart';
import 'public_requests_copy.dart';
import 'request_parts.dart';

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
    )..start();
  }

  @override
  void dispose() {
    _c?.dispose();
    super.dispose();
  }

  void _toList() => goTo(context, AppRoutes.mediatorPublicRequests);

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
        final session = services.session;
        return MediatorFrame(
          tabLabel: session.session?.officeName ?? MediatorCopy.fallbackOffice,
          accountName: accountNameFor(session.session),
          onSignOut: session.signOut,
          backLabel: MediatorPublicCopy.backToList,
          onBack: _toList,
          maxWidth: AppSize.larguraLeitura,
          banner: OfflineBar(
            visible: !online,
            message: MediatorPublicCopy.offlineSummary(c.loadedAt),
          ),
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
            Text(MediatorPublicCopy.unavailableBody, style: muted),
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
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        title(MediatorPublicCopy.summaryTitle),
        const SizedBox(height: AppSpace.s8),
        Text(MediatorPublicCopy.summaryIntro, style: muted),
        const SizedBox(height: AppSpace.s32),
        _sheet(r),
        const SizedBox(height: AppSpace.s32),
        const SeeGroup(
          icon: Icons.visibility_off,
          title: MediatorPublicCopy.notSeenTitle,
          lines: MediatorPublicCopy.notSeen,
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
