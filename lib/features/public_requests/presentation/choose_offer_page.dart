import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/app_scope.dart';
import '../../../app/routes.dart';
import '../../../core/design/tokens.dart';
import '../../../core/design/typography.dart';
import '../../../core/widgets/widgets.dart';
import '../../auth/presentation/session_colophon.dart';
import '../../consent/application/consent_scope.dart';
import '../../requests/application/choose_offer_controller.dart';
import '../../requests/domain/offer_models.dart';
import 'offer_sheet_data.dart';
import 'offers_copy.dart';
import 'see_group.dart';

/// "Escolher a oferta de {escritório}" (006b, ecrã 10): a página de
/// consentimento. Escolher **é** dar acesso: o passo diz quem passa a ver e o
/// que fica com a cliente, com o nome do escritório; só o servidor faz a
/// partilha ("A partilhar…" até ele responder). Coluna de leitura nos três
/// tamanhos; barra fixa com "Cancelar" e "Dar acesso e escolher" iguais.
class ChooseOfferPage extends StatefulWidget {
  const ChooseOfferPage({
    super.key,
    required this.publicRequestId,
    required this.offerId,
    this.previousAccess,
  });

  final String publicRequestId;
  final String offerId;

  /// A resposta à decisão 3, vinda da rota (`?anterior=`).
  final PreviousAccessDecision? previousAccess;

  @override
  State<ChooseOfferPage> createState() => _ChooseOfferPageState();
}

class _ChooseOfferPageState extends State<ChooseOfferPage> {
  ChooseOfferController? _c;

  ChooseOfferController get c => _c!;
  bool _went = false;

  /// A escolha chegou ao servidor depois de um erro de rede (a releitura do
  /// controlador): segue para o pedido como se tivesse acabado de escolher.
  void _onChoice() {
    final r = c.result;
    if (r == null || _went || !mounted) return;
    _went = true;
    context.go(AppRoutes.clientRequest(r.requestId));
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_c != null) return;
    final s = AppScope.of(context);
    _c = ChooseOfferController(
      s.clientOffers,
      s.publicRequests,
      ConsentScope.of(context),
      s.connectivity,
      s.offersHandoff,
      publicRequestId: widget.publicRequestId,
      offerId: widget.offerId,
      previousAccess: widget.previousAccess,
    )..start();
    _c!.addListener(_onChoice);
  }

  @override
  void dispose() {
    _c?.dispose();
    super.dispose();
  }

  void _back() =>
      context.go(AppRoutes.clientPublicRequest(widget.publicRequestId));

  Future<void> _choose() async {
    final choice = await c.choose();
    if (choice != null && mounted && !_went) {
      _went = true;
      context.go(AppRoutes.clientRequest(choice.requestId));
    }
  }

  @override
  Widget build(BuildContext context) {
    final services = AppScope.of(context);
    return ListenableBuilder(
      listenable: Listenable.merge([c, services.connectivity]),
      builder: (context, _) => PopScope(
        canPop: !c.sharing,
        child: PageFrame(
          tabLabel: OffersCopy.chooseTab,
          maxWidth: AppSize.larguraLeitura,
          onSignOut: c.sharing ? null : services.session.signOut,
          topAction: TextAction(
            label: OffersCopy.backToOffers,
            icon: Icons.arrow_back,
            onPressed: c.sharing ? null : _back,
          ),
          banner: OfflineBar(
            visible: !services.connectivity.online,
            message: OffersCopy.chooseOfflineBar,
          ),
          colophon: const SessionColophon(),
          bottom: _bar(context),
          child: Padding(
            padding: const EdgeInsets.only(top: PageFrame.contentTop),
            child: _content(context),
          ),
        ),
      ),
    );
  }

  Widget _content(BuildContext context) {
    final bp = AppBreakpoints.fromContext(context);
    final muted = AppType.corpo.copyWith(color: AppColors.tintaMedia);
    final office = c.officeName;

    if (c.load == ChooseOfferLoad.loading) {
      return const Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          LoadingBlock(widthFactor: 0.7, height: AppSpace.s32),
          SizedBox(height: AppSpace.s16),
          LoadingBlock(widthFactor: 0.9, height: AppSpace.s16),
          SizedBox(height: AppSpace.s32),
          SummarySheetSkeleton(),
          SizedBox(height: AppSpace.s48),
          SkeletonRows(count: 3),
          SizedBox(height: AppSpace.s48),
        ],
      );
    }
    if (c.load == ChooseOfferLoad.error) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          InlineNotice(
            kind: NoticeKind.erro,
            message: OffersCopy.loadFailed,
            actionLabel: OffersCopy.retry,
            onAction: c.retry,
          ),
          const SizedBox(height: AppSpace.s48),
        ],
      );
    }
    final offer = c.offer;
    final typeName = c.request?.typeName ?? '';
    final text = c.consentText;
    final previous = c.previousChoice;
    final total = c.request?.offersCount;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Focus(
          autofocus: bp != Breakpoint.compacto,
          child: Semantics(
            header: true,
            child: Text(
              office.isEmpty
                  ? OffersCopy.backToOffers
                  : OffersCopy.chooseTitle(office),
              style: AppType.tituloPara(bp),
            ),
          ),
        ),
        const SizedBox(height: AppSpace.s8),
        Text(OffersCopy.chooseIntro, style: muted),
        if (c.reaccess && c.accessWithdrawnAt != null) ...[
          const SizedBox(height: AppSpace.s8),
          Text(OffersCopy.reaccess(c.accessWithdrawnAt!), style: muted),
        ],
        if (offer != null) ...[
          const SizedBox(height: AppSpace.s32),
          OfferSheet(
            data: offerSheetDataFor(
              offer.content,
              position: offer.position,
              total: total,
            ),
            compact: true,
            semanticsLabel: OffersCopy.sheetLabel(
              offer.position,
              total ?? offer.position,
              office,
            ),
          ),
        ],
        if (c.showPreviousAccessQuestion && previous != null) ...[
          const SizedBox(height: AppSpace.s32),
          _PreviousAccessQuestion(
            office: previous.officeName,
            onKeep: () => c.setPreviousAccess(PreviousAccessDecision.keep),
            onWithdraw: () =>
                c.setPreviousAccess(PreviousAccessDecision.withdraw),
          ),
        ],
        if (offer != null) ...[
          const SizedBox(height: AppSpace.s48),
          SeeGroup(
            icon: Icons.visibility,
            title: OffersCopy.whoWillSee,
            lines: [
              if (c.withdrawsPrevious)
                OffersCopy.stopsSeeing(previous!.officeName),
              OffersCopy.sees1(office),
              OffersCopy.sees2,
              OffersCopy.sees3,
            ],
          ),
          const SizedBox(height: AppSpace.s32),
          const SeeGroup(
            icon: Icons.visibility_off,
            title: OffersCopy.staysWithYou,
            lines: [OffersCopy.stays1, OffersCopy.stays2, OffersCopy.stays3],
          ),
          const SizedBox(height: AppSpace.s48),
          const SectionHeader(title: OffersCopy.nextTitle),
          const SizedBox(height: AppSpace.s16),
          RuledList(
            children: [
              _Step(1, OffersCopy.next1(office, typeName)),
              const _Step(2, OffersCopy.next2),
              _Step(3, OffersCopy.next3(c.confirmUntil)),
            ],
          ),
          if (text != null) ...[
            const SizedBox(height: AppSpace.s48),
            const SectionHeader(title: OffersCopy.fullTextTitle),
            const SizedBox(height: AppSpace.s16),
            Text(text.content, style: AppType.corpo),
            const SizedBox(height: AppSpace.s12),
            Text(
              OffersCopy.textVersion(text.version),
              style: AppType.registo.copyWith(color: AppColors.tintaMedia),
            ),
          ],
        ],
        const SizedBox(height: AppSpace.s48),
      ],
    );
  }

  // ---- Barra fixa -----------------------------------------------------------

  String? _errorText() => switch (c.error) {
    ChooseOfferError.network => OffersCopy.errNetwork,
    ChooseOfferError.consentOutdated => OffersCopy.errConsent,
    ChooseOfferError.emailNotConfirmed => OffersCopy.errEmail,
    ChooseOfferError.notAuthorized => OffersCopy.errNotAuthorized,
    ChooseOfferError.unknown => OffersCopy.errUnknown,
    _ => null,
  };

  Widget? _bar(BuildContext context) {
    if (c.load == ChooseOfferLoad.error) return null;
    final compact = AppBreakpoints.fromContext(context) == Breakpoint.compacto;
    final office = c.officeName;
    final unavailable =
        c.load == ChooseOfferLoad.unavailable ||
        c.error == ChooseOfferError.unavailable;
    final backButton = SecondaryButton(
      label: OffersCopy.backToOffersButton,
      principal: true,
      expand: true,
      onPressed: _back,
    );
    if (unavailable) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          const InlineNotice(
            kind: NoticeKind.erro,
            message: OffersCopy.errUnavailable,
            detail: OffersCopy.errUnavailableDetail,
          ),
          const SizedBox(height: AppSpace.s12),
          backButton,
        ],
      );
    }

    final error = _errorText();
    final offline = !AppScope.of(context).connectivity.online;
    final retryLabel =
        c.error == ChooseOfferError.network ||
        c.error == ChooseOfferError.unknown;
    final reason = switch (c.block) {
      ChooseOfferBlock.loading => OffersCopy.blockLoading,
      ChooseOfferBlock.offline => OffersCopy.blockOffline,
      ChooseOfferBlock.needsPreviousAccess => OffersCopy.blockPrevious,
      _ => null,
    };
    final cancel = SecondaryButton(
      label: OffersCopy.cancel,
      principal: true,
      expand: true,
      onPressed: c.canCancel ? _back : null,
    );
    final choose = Semantics(
      hint: OffersCopy.barLine(office),
      child: PrimaryButton(
        label: retryLabel && !offline
            ? OffersCopy.retry
            : OffersCopy.giveAccessAndChoose,
        loadingLabel: OffersCopy.sharing,
        loading: c.sharing,
        principal: true,
        expand: true,
        disabledReason: reason,
        onPressed: c.canChoose || c.sharing ? _choose : null,
      ),
    );
    final line = compact
        ? Text(
            OffersCopy.barSub,
            style: AppType.corpoPequeno.copyWith(color: AppColors.tintaMedia),
          )
        : Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(OffersCopy.barLine(office), style: AppType.corpoForte),
              Text(
                OffersCopy.barSub,
                style: AppType.corpoPequeno.copyWith(
                  color: AppColors.tintaMedia,
                ),
              ),
            ],
          );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (error != null && !offline) ...[
          InlineNotice(kind: NoticeKind.erro, message: error),
          const SizedBox(height: AppSpace.s12),
        ],
        line,
        const SizedBox(height: AppSpace.s12),
        if (compact)
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              cancel,
              const SizedBox(height: AppSpace.s8),
              choose,
            ],
          )
        else
          ButtonPair(fill: true, first: cancel, second: choose),
      ],
    );
  }
}

/// Passo numerado de "O que acontece a seguir" (número Source Serif em
/// `tintaTenue`, como os passos do registo).
class _Step extends StatelessWidget {
  const _Step(this.n, this.text);

  final int n;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      container: true,
      label: '$n. $text',
      excludeSemantics: true,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: AppSpace.s12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: AppSpace.s32,
              child: Text(
                '$n',
                style: AppType.subtitulo.copyWith(color: AppColors.tintaTenue),
              ),
            ),
            Expanded(child: Text(text, style: AppType.corpo)),
          ],
        ),
      ),
    );
  }
}

/// A pergunta da decisão 3 quando a rota não trouxe a resposta (ou o
/// servidor a pediu): "E o acesso de {escritório}?".
class _PreviousAccessQuestion extends StatelessWidget {
  const _PreviousAccessQuestion({
    required this.office,
    required this.onKeep,
    required this.onWithdraw,
  });

  final String office;
  final VoidCallback onKeep;
  final VoidCallback onWithdraw;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Semantics(
          header: true,
          child: Text(
            OffersCopy.previousAccessTitle(office),
            style: AppType.corpoForte,
          ),
        ),
        const SizedBox(height: AppSpace.s12),
        ButtonPair(
          fill: true,
          first: SecondaryButton(
            label: OffersCopy.keepAccess,
            principal: true,
            expand: true,
            onPressed: onKeep,
          ),
          second: SecondaryButton(
            label: OffersCopy.withdrawAccess,
            principal: true,
            expand: true,
            onPressed: onWithdraw,
          ),
        ),
      ],
    );
  }
}
