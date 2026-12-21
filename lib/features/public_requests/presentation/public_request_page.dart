import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/app_scope.dart';
import '../../../app/routes.dart';
import '../../../core/design/tokens.dart';
import '../../../core/design/typography.dart';
import '../../../core/widgets/widgets.dart';
import '../../consent/application/consent_scope.dart';
import '../../notifications/presentation/client_frame.dart';
import '../../requests/application/public_request_controller.dart';
import '../../requests/application/public_request_offers_controller.dart';
import '../../requests/domain/offer_models.dart';
import '../../requests/domain/public_request_models.dart';
import '../../insurances/presentation/insurance_shortcut.dart';
import 'offers_copy.dart';
import 'offers_dialogs.dart';
import 'offers_section.dart';
import 'public_request_status.dart';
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
  PublicRequestOffersController? _offers;
  bool _offersStarted = false;
  bool _hasOffices = false;
  bool _officesAsked = false;

  PublicRequestController get c => _c!;
  PublicRequestOffersController get offers => _ensureOffers();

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

  /// Só os pedidos com ofertas precisam das ofertas e do consentimento (a
  /// retirada do acesso): criado ao primeiro uso.
  PublicRequestOffersController _ensureOffers() =>
      _offers ??= PublicRequestOffersController(
        AppScope.of(context).clientOffers,
        ConsentScope.of(context),
        AppScope.of(context).connectivity,
        c,
      );

  @override
  void dispose() {
    _offers?.dispose();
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
              message: c.detail?.request.phase == PublicRequestPhase.waiting
                  ? PublicRequestsCopy.cancelMessage
                  : OffersCopy.cancelMessageWithOffers,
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

  /// 008, "Já tenho este seguro" (6.1): só na escolha confirmada (006b).
  bool _showShortcut(MyPublicRequest r, bool withOffers) =>
      r.phase == PublicRequestPhase.confirmed &&
      r.choice?.state != ChoiceState.accessWithdrawn;

  /// Código da seguradora da oferta escolhida (se as ofertas já foram lidas).
  String? _chosenInsurer(MyPublicRequest r) => _chosenOffer(r)?.insurer;

  /// O nome escrito na oferta escolhida quando a seguradora é "Outra" (para o
  /// atalho 6.1 não perguntar por um seguro de outra seguradora).
  String? _chosenInsurerOther(MyPublicRequest r) {
    final content = _chosenOffer(r);
    if (content == null || content.insurer != 'outra') return null;
    return content.insurerLabel;
  }

  OfferContent? _chosenOffer(MyPublicRequest r) {
    final id = r.choice?.offerId;
    if (id == null || _offers == null) return null;
    for (final o in _offers!.offers) {
      if (o.offerId == id) return o.content;
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final services = AppScope.of(context);
    return ListenableBuilder(
      listenable: Listenable.merge([c, services.connectivity]),
      builder: (context, _) {
        // As ofertas só existem a partir do primeiro estado com ofertas.
        if (c.detail?.request.phase.hasOffersSection ?? false) _ensureOffers();
        return ListenableBuilder(listenable: _offers ?? c, builder: _frame);
      },
    );
  }

  Widget _frame(BuildContext context, Widget? _) {
    final loadedAt = c.loadedAt;
    return ClientFrame(
      backLabel: PublicRequestsCopy.backToMyRequests,
      backTo: AppRoutes.client,
      maxWidth: _wide() ? AppSize.larguraLista : AppSize.larguraLeitura,
      offlineMessage: loadedAt == null
          ? null
          : (c.detail?.request.phase.hasOffersSection ?? false)
          ? OffersCopy.offlinePage(loadedAt)
          : PublicRequestsCopy.offlinePage(loadedAt),
      child: Padding(
        padding: const EdgeInsets.only(top: PageFrame.contentTop),
        child: _body(context),
      ),
    );
  }

  /// A secção Ofertas alarga a página (só em largo, com 2 ou 3 folhas).
  bool _wide() =>
      AppBreakpoints.fromContext(context) == Breakpoint.largo &&
      c.load == PublicRequestLoad.ready &&
      (c.detail?.request.phase.hasOffersSection ?? false) &&
      OffersSection.isWide(offers);

  Future<void> _choose(String offerId) async {
    final nav = offers.startChoose(offerId);
    if (nav != null) {
      _goChoose(nav);
      return;
    }
    if (!offers.askingPreviousAccess) return;
    final next = await showPreviousAccessSheet(context, offers);
    if (next != null && mounted) _goChoose(next);
  }

  void _goChoose(ChooseNavigation nav) => context.go(
    AppRoutes.clientChooseOffer(
      widget.publicRequestId,
      nav.offerId,
      previousAccess: nav.previousAccess,
    ),
  );

  Future<void> _withdraw() => showWithdrawAccessSheet(context, offers);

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
    final withOffers = r.phase.hasOffersSection;

    if (withOffers && !_offersStarted) {
      _offersStarted = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) offers.start();
      });
    }

    Widget narrow(Widget w) => Align(
      alignment: AlignmentDirectional.centerStart,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: AppSize.larguraLeitura),
        child: w,
      ),
    );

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
          withOffers && r.offersCount > 0
              ? '${PublicRequestsCopy.publishedAt(r.publishedAt)} · '
                    '${OffersCopy.subtitleOffers(r.offersCount)}'
              : PublicRequestsCopy.publishedAt(r.publishedAt),
          style: AppType.registo.copyWith(color: AppColors.tintaMedia),
        ),
        const SizedBox(height: AppSpace.s24),
        PublicRequestStatusBlock(
          request: r,
          onRespond: (id) => context.go(AppRoutes.clientRequest(id)),
        ),
        if (_showShortcut(r, withOffers)) ...[
          const SizedBox(height: AppSpace.s24),
          narrow(
            InsuranceShortcut(
              typeCode: r.typeCode,
              insurer: _chosenInsurer(r),
              insurerOther: _chosenInsurerOther(r),
            ),
          ),
        ],
        if (withOffers && offers.showOverThreshold && r.choice != null) ...[
          const SizedBox(height: AppSpace.s24),
          InlineNotice(
            kind: NoticeKind.aviso,
            icon: Icons.warning_amber,
            message: OffersCopy.overThresholdTitle(r.choice!.aboveMaxPct ?? 0),
            detail: OffersCopy.overThresholdBody(r.choice!.officeName),
            actions: SecondaryButton(
              label: OffersCopy.withdrawAndBack,
              danger: true,
              principal: true,
              expand: true,
              onPressed: offers.canWithdraw ? _withdraw : null,
              disabledReason: c.online ? null : OffersCopy.withdrawOffline,
            ),
          ),
        ],
      ],
    );

    if (r.status == PublicRequestStatus.noOffers && !_officesAsked) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _askOffices());
    }
    final Widget? waitingOrNone = switch (r.phase) {
      PublicRequestPhase.waiting => Column(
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
      PublicRequestPhase.noOffers => _NoOffers(
        hasOffices: _hasOffices,
        typeCode: r.typeCode,
      ),
      _ => null,
    };
    final Widget? offersBlock = withOffers
        ? OffersSection(
            controller: offers,
            onChoose: _choose,
            onNewPublic: () => context.go(
              AppRoutes.clientPublicRequestFormFor(typeCode: r.typeCode),
            ),
          )
        : waitingOrNone == null
        ? null
        : narrow(waitingOrNone);

    final sheet = PublicSummarySheet(
      title: r.typeName,
      subtitle: PublicRequestsCopy.publicIn(r.districtLabel),
      reference: r.ref.isEmpty ? null : r.ref,
      referenceFallback: PublicRequestsCopy.refPending,
      rows: summaryRows(d.summary),
      footer: withOffers
          ? OffersCopy.sheetFooter(r, DateTime.now())
          : PublicRequestsCopy.sheetFooter(r, DateTime.now()),
      showSimplifications: true,
      // Por baixo da página de escolha (rota filha) este ecrã fica fora do
      // layout; uma área de seleção aí rebenta ao ordenar os seus textos.
      selectable: ModalRoute.of(context)?.isCurrent ?? true,
    );

    final seeText = switch (r.phase) {
      PublicRequestPhase.waiting || PublicRequestPhase.withOffers =>
        PublicRequestsCopy.whoSeesRequest(r.typeName, r.districtLabel),
      PublicRequestPhase.toChoose => OffersCopy.notSeenThree(r.offersCount),
      PublicRequestPhase.chosen ||
      PublicRequestPhase.confirmed => OffersCopy.notSeenChose,
      PublicRequestPhase.cancelled => PublicRequestsCopy.notSeenCancelled,
      _ => PublicRequestsCopy.notSeenAnymore,
    };

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        narrow(head),
        if (published != null && r.phase == PublicRequestPhase.waiting) ...[
          const SizedBox(height: AppSpace.s24),
          narrow(
            const InlineNotice(
              icon: Icons.check_circle_outline,
              message: PublicRequestsCopy.publishedTitle,
              detail: PublicRequestsCopy.publishedDetail,
              messageIsHeader: true,
            ),
          ),
        ],
        if (offersBlock != null) ...[
          const SizedBox(height: AppSpace.s48),
          offersBlock,
        ],
        const SizedBox(height: AppSpace.s48),
        narrow(
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              const SectionHeader(title: PublicRequestsCopy.whatOfficesSee),
              const SizedBox(height: AppSpace.s12),
              Text(seeText, style: muted),
              const SizedBox(height: AppSpace.s16),
              sheet,
              if (c.showCancel) ...[
                const SizedBox(height: AppSpace.s48),
                const AppRule(),
                const SizedBox(height: AppSpace.s24),
                Text(
                  withOffers
                      ? OffersCopy.cancelBlockWithOffers
                      : PublicRequestsCopy.cancelBlock,
                  style: AppType.corpo,
                ),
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
            ],
          ),
        ),
        const SizedBox(height: AppSpace.s48),
      ],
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
