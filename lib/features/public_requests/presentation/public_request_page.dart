import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/app_scope.dart';
import '../../../app/routes.dart';
import '../../../core/design/tokens.dart';
import '../../../core/design/typography.dart';
import '../../../core/widgets/widgets.dart';
import '../../notifications/presentation/client_frame.dart';
import '../../requests/application/public_request_controller.dart';
import '../../requests/domain/public_request_models.dart';
import 'public_requests_copy.dart';
import 'public_summary_rows.dart';
import 'see_group.dart';

/// Pedido público do cliente (006a, ecrã 5; coluna de leitura nos três
/// tamanhos): "À espera de ofertas, até {data}", o aviso "Pedido publicado."
/// lido uma só vez, o lugar das ofertas (vazio na 006a), a mesma folha que o
/// mediador vê (com as marcas de simplificação) e "Cancelar o pedido" com
/// confirmação.
class PublicRequestPage extends StatefulWidget {
  const PublicRequestPage({super.key, required this.publicRequestId});

  final String publicRequestId;

  @override
  State<PublicRequestPage> createState() => _PublicRequestPageState();
}

class _PublicRequestPageState extends State<PublicRequestPage> {
  PublicRequestController? _c;
  bool _hasOffices = false;
  bool _officesAsked = false;

  PublicRequestController get c => _c!;

  /// "Pedir a um escritório": só com escritórios (lido uma vez, só quando o
  /// pedido terminou sem ofertas).
  Future<void> _askOffices() async {
    if (_officesAsked) return;
    _officesAsked = true;
    final s = AppScope.of(context);
    try {
      final offices = await s.clientRequests.offices();
      if (mounted) setState(() => _hasOffices = offices.isNotEmpty);
    } on Object {
      // Sem a lista, só fica "Fazer novo pedido público".
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_c != null) return;
    final s = AppScope.of(context);
    _c = PublicRequestController(
      s.publicRequests,
      s.connectivity,
      s.publicRequestsHandoff,
      publicRequestId: widget.publicRequestId,
    )..start();
  }

  @override
  void dispose() {
    _c?.dispose();
    super.dispose();
  }

  Future<void> _cancel() async {
    if (!c.openCancel()) return;
    final typeName = c.detail?.request.typeName ?? '';
    await showConfirmSheet<void>(
      context,
      builder: (sheet) => ListenableBuilder(
        listenable: c,
        builder: (context, _) {
          final cancelling = c.cancelPhase == PublicCancelPhase.cancelling;
          return PopScope(
            canPop: !cancelling,
            child: ConfirmSheet(
              title: PublicRequestsCopy.cancelTitle(typeName),
              message: PublicRequestsCopy.cancelMessage,
              body: Text(
                PublicRequestsCopy.cancelWarn,
                style: AppType.corpoPequeno.copyWith(
                  color: AppColors.tintaMedia,
                ),
              ),
              errorMessage: c.cancelError == PublicCancelError.failed
                  ? PublicRequestsCopy.cancelFailed
                  : null,
              confirmLabel: PublicRequestsCopy.cancelRequest,
              loadingLabel: PublicRequestsCopy.cancelling,
              loading: cancelling,
              cancelLabel: PublicRequestsCopy.keepRequest,
              onCancel: () => Navigator.of(sheet).pop(),
              onConfirm: () async {
                final ok = await c.confirmCancel();
                if ((ok || c.cancelError == PublicCancelError.closed) &&
                    sheet.mounted) {
                  Navigator.of(sheet).pop();
                }
              },
            ),
          );
        },
      ),
    );
    if (c.cancelPhase == PublicCancelPhase.confirming) c.dismissCancel();
  }

  @override
  Widget build(BuildContext context) {
    final services = AppScope.of(context);
    return ListenableBuilder(
      listenable: Listenable.merge([c, services.connectivity]),
      builder: (context, _) {
        final loadedAt = c.loadedAt;
        return ClientFrame(
          backLabel: PublicRequestsCopy.backToMyRequests,
          backTo: AppRoutes.client,
          offlineMessage: loadedAt == null
              ? null
              : PublicRequestsCopy.offlinePage(loadedAt),
          child: Padding(
            padding: const EdgeInsets.only(top: PageFrame.contentTop),
            child: _body(context),
          ),
        );
      },
    );
  }

  Widget _body(BuildContext context) {
    final bp = AppBreakpoints.fromContext(context);
    switch (c.load) {
      case PublicRequestLoad.loading:
        return const Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            LoadingBlock(widthFactor: 0.5, height: AppSpace.s32),
            SizedBox(height: AppSpace.s16),
            LoadingBlock(widthFactor: 0.7, height: AppSpace.s16),
            SizedBox(height: AppSpace.s48),
            SkeletonRows(count: 1),
            SizedBox(height: AppSpace.s48),
            SummarySheetSkeleton(),
            SizedBox(height: AppSpace.s48),
          ],
        );
      case PublicRequestLoad.error:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            InlineNotice(
              kind: NoticeKind.erro,
              message: PublicRequestsCopy.loadFailed,
              actionLabel: PublicRequestsCopy.retry,
              onAction: c.reload,
            ),
            const SizedBox(height: AppSpace.s48),
          ],
        );
      case PublicRequestLoad.notFound:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Semantics(
              header: true,
              child: Text(
                PublicRequestsCopy.notFoundTitle,
                style: AppType.tituloPara(bp),
              ),
            ),
            const SizedBox(height: AppSpace.s8),
            Text(
              PublicRequestsCopy.notFoundBody,
              style: AppType.corpo.copyWith(color: AppColors.tintaMedia),
            ),
            const SizedBox(height: AppSpace.s24),
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: PrimaryButton(
                label: PublicRequestsCopy.viewMyRequests,
                principal: true,
                expand: bp == Breakpoint.compacto,
                onPressed: () => context.go(AppRoutes.client),
              ),
            ),
            const SizedBox(height: AppSpace.s48),
          ],
        );
      case PublicRequestLoad.ready:
        return _ready(context, bp, c.detail!);
    }
  }

  Widget _ready(BuildContext context, Breakpoint bp, MyPublicRequestDetail d) {
    final r = d.request;
    final muted = AppType.corpoPequeno.copyWith(color: AppColors.tintaMedia);
    final published = c.published;
    final status = _StatusLine(request: r);

    final head = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Focus(
          autofocus: bp != Breakpoint.compacto,
          child: Semantics(
            header: true,
            child: Text(r.typeName, style: AppType.tituloPara(bp)),
          ),
        ),
        const SizedBox(height: AppSpace.s8),
        Text(
          PublicRequestsCopy.requestSubtitle(r.districtLabel),
          style: AppType.corpo.copyWith(color: AppColors.tintaMedia),
        ),
        Text(
          PublicRequestsCopy.publishedAt(r.publishedAt),
          style: AppType.registo.copyWith(color: AppColors.tintaMedia),
        ),
        const SizedBox(height: AppSpace.s24),
        status,
      ],
    );

    if (r.status == PublicRequestStatus.noOffers && !_officesAsked) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _askOffices());
    }
    final Widget? offers = switch (r.status) {
      PublicRequestStatus.waiting => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          const SectionHeader(title: PublicRequestsCopy.offersTitle),
          const SizedBox(height: AppSpace.s24),
          Text(PublicRequestsCopy.noOffers, style: AppType.corpoForte),
          const SizedBox(height: AppSpace.s8),
          Text(
            PublicRequestsCopy.noOffersDetail(
              r.openUntil,
              justPublished: published != null,
            ),
            style: AppType.corpo,
          ),
        ],
      ),
      PublicRequestStatus.noOffers => _NoOffers(
        hasOffices: _hasOffices,
        typeCode: r.typeCode,
      ),
      _ => null,
    };

    final sheet = PublicSummarySheet(
      title: r.typeName,
      subtitle: PublicRequestsCopy.publicIn(r.districtLabel),
      reference: r.ref.isEmpty ? null : r.ref,
      referenceFallback: PublicRequestsCopy.refPending,
      rows: summaryRows(d.summary),
      footer: PublicRequestsCopy.sheetFooter(r, DateTime.now()),
      showSimplifications: true,
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        head,
        if (published != null && r.status == PublicRequestStatus.waiting) ...[
          const SizedBox(height: AppSpace.s24),
          const InlineNotice(
            icon: Icons.check_circle_outline,
            message: PublicRequestsCopy.publishedTitle,
            detail: PublicRequestsCopy.publishedDetail,
            messageIsHeader: true,
          ),
        ],
        if (offers != null) ...[const SizedBox(height: AppSpace.s48), offers],
        const SizedBox(height: AppSpace.s48),
        const SectionHeader(title: PublicRequestsCopy.whatOfficesSee),
        const SizedBox(height: AppSpace.s12),
        Text(switch (r.status) {
          PublicRequestStatus.waiting => PublicRequestsCopy.whoSeesRequest(
            r.typeName,
            r.districtLabel,
          ),
          PublicRequestStatus.cancelled => PublicRequestsCopy.notSeenCancelled,
          _ => PublicRequestsCopy.notSeenAnymore,
        }, style: muted),
        const SizedBox(height: AppSpace.s16),
        sheet,
        if (c.showCancel) ...[
          const SizedBox(height: AppSpace.s48),
          const AppRule(),
          const SizedBox(height: AppSpace.s24),
          Text(PublicRequestsCopy.cancelBlock, style: AppType.corpo),
          const SizedBox(height: AppSpace.s16),
          SecondaryButton(
            label: PublicRequestsCopy.cancelRequest,
            danger: true,
            principal: true,
            expand: true,
            onPressed: c.canCancel ? _cancel : null,
            disabledReason: c.online
                ? null
                : PublicRequestsCopy.cancelOfflineReason,
          ),
        ],
        const SizedBox(height: AppSpace.s48),
      ],
    );
  }
}

/// A linha de estado: ícone + frase (como a `StageTrack` sem trilho).
class _StatusLine extends StatelessWidget {
  const _StatusLine({required this.request});

  final MyPublicRequest request;

  @override
  Widget build(BuildContext context) {
    final r = request;
    final (IconData icon, String text, bool strong) = switch (r.status) {
      PublicRequestStatus.waiting => (
        Icons.schedule,
        PublicRequestsCopy.waitingUntil(r.openUntil),
        true,
      ),
      PublicRequestStatus.noOffers => (
        Icons.schedule,
        PublicRequestsCopy.endedNoOffers(r.closedAt ?? r.openUntil),
        false,
      ),
      PublicRequestStatus.cancelled => (
        Icons.block,
        PublicRequestsCopy.cancelledBy(
          r.cancelledAt ?? r.closedAt ?? r.openUntil,
        ),
        false,
      ),
      PublicRequestStatus.closed => (
        Icons.schedule,
        PublicRequestsCopy.statusLine(r),
        false,
      ),
    };
    final color = strong ? AppColors.tinta : AppColors.tintaMedia;
    return Semantics(
      container: true,
      label: text,
      excludeSemantics: true,
      child: Column(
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
                  text,
                  style: (strong ? AppType.corpoForte : AppType.corpo).copyWith(
                    color: color,
                  ),
                ),
              ),
            ],
          ),
          if (r.status == PublicRequestStatus.waiting)
            Padding(
              padding: const EdgeInsetsDirectional.only(
                start: AppSize.iconePequeno + AppSpace.s8,
              ),
              child: Text(
                PublicRequestsCopy.closesEarly,
                style: AppType.corpoPequeno.copyWith(
                  color: AppColors.tintaMedia,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// "Nenhum escritório deu uma oferta." com as duas saídas iguais.
class _NoOffers extends StatelessWidget {
  const _NoOffers({required this.hasOffices, required this.typeCode});

  final bool hasOffices;
  final String typeCode;

  @override
  Widget build(BuildContext context) {
    final newPublic = SecondaryButton(
      label: PublicRequestsCopy.newPublic,
      principal: true,
      expand: true,
      onPressed: () =>
          context.go(AppRoutes.clientPublicRequestFormFor(typeCode: typeCode)),
    );
    final askOffice = SecondaryButton(
      label: PublicRequestsCopy.askAccessOffice,
      principal: true,
      expand: true,
      onPressed: () => context.go(AppRoutes.clientNewRequest),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        const SectionHeader(title: PublicRequestsCopy.offersTitle),
        const SizedBox(height: AppSpace.s24),
        Text(PublicRequestsCopy.endedTitle, style: AppType.corpoForte),
        const SizedBox(height: AppSpace.s8),
        Text(PublicRequestsCopy.endedDetail, style: AppType.corpo),
        const SizedBox(height: AppSpace.s24),
        if (hasOffices)
          ButtonPair(fill: true, first: newPublic, second: askOffice)
        else
          newPublic,
        const SizedBox(height: AppSpace.s16),
        Text(
          PublicRequestsCopy.newCountsLimit,
          style: AppType.corpoPequeno.copyWith(color: AppColors.tintaMedia),
        ),
      ],
    );
  }
}
