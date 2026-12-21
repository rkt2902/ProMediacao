import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/app_scope.dart';
import '../../../app/routes.dart';
import '../../../core/design/tokens.dart';
import '../../../core/design/typography.dart';
import '../../../core/widgets/widgets.dart';
import '../../notifications/presentation/client_frame.dart';
import '../../requests/application/public_request_preview_controller.dart';
import 'public_requests_copy.dart';
import 'public_summary_rows.dart';
import 'see_group.dart';

/// Pré-visualização "Assim o veem os escritórios" (006a, ecrã 4): a folha
/// exata gerada no servidor (com o campo simplificado), "Quem vê este
/// resumo", "Fica consigo até escolher", a autorização e a barra com
/// Publicar / Alterar respostas. "Publicado" só com a confirmação do
/// servidor: depois de `publish()` a página vai para o pedido.
class PublicRequestPreviewPage extends StatefulWidget {
  const PublicRequestPreviewPage({super.key, this.fromChoice = false});

  /// Para "Alterar respostas" voltar ao formulário com o mesmo `via`.
  final bool fromChoice;

  @override
  State<PublicRequestPreviewPage> createState() =>
      _PublicRequestPreviewPageState();
}

class _PublicRequestPreviewPageState extends State<PublicRequestPreviewPage> {
  PublicRequestPreviewController? _c;
  late bool _fromChoice = widget.fromChoice;
  bool _redirected = false;

  /// 008: o seguro de onde se partiu (`?seguro=`): "Alterar respostas" volta
  /// ao formulário com ele, para o regresso final ser o seguro.
  String? _insuranceId;

  PublicRequestPreviewController get c => _c!;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final seguro = GoRouterState.of(
      context,
    ).uri.queryParameters[AppRoutes.insuranceParam];
    if (seguro != null && seguro.isNotEmpty) _insuranceId = seguro;
    if (_c != null) return;
    final s = AppScope.of(context);
    final controller = PublicRequestPreviewController(
      s.publicRequests,
      s.publicRequestDrafts,
      s.connectivity,
      s.publicRequestsHandoff,
    );
    _c = controller;
    controller
      ..addListener(_maybeRedirect)
      ..start();
  }

  @override
  void didUpdateWidget(PublicRequestPreviewPage old) {
    super.didUpdateWidget(old);
    if (widget.fromChoice) _fromChoice = true;
  }

  String get _formRoute => AppRoutes.clientPublicRequestFormFor(
    fromChoice: _fromChoice,
    insuranceId: _insuranceId,
  );

  /// Sem respostas submetidas (abriu o endereço diretamente): volta ao
  /// formulário.
  void _maybeRedirect() {
    if (_redirected || !mounted || c.load != PublicPreviewLoad.noSubmission) {
      return;
    }
    _redirected = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) context.go(_formRoute);
    });
  }

  @override
  void dispose() {
    _c?.removeListener(_maybeRedirect);
    _c?.dispose();
    super.dispose();
  }

  Future<void> _publish() async {
    final r = await c.publish();
    if (r != null && mounted) {
      context.go(AppRoutes.clientPublicRequest(r.publicRequestId));
    }
  }

  Future<void> _readText() async {
    final text = c.consentText;
    if (text == null) return;
    await showConfirmSheet<void>(
      context,
      readOnly: true,
      builder: (_) => ConfirmSheet(
        title: PublicRequestsCopy.authorization,
        body: SelectableText(text.content, style: AppType.corpo),
        cancelLabel: 'Fechar',
        destructive: false,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final services = AppScope.of(context);
    final bp = AppBreakpoints.fromContext(context);
    return ListenableBuilder(
      listenable: Listenable.merge([c, services.connectivity]),
      builder: (context, _) => ClientFrame(
        backLabel: PublicRequestsCopy.previewBack,
        backTo: _formRoute,
        offlineMessage: PublicRequestsCopy.offlinePreviewBar,
        maxWidth: bp == Breakpoint.largo
            ? AppSize.larguraLista
            : AppSize.larguraLeitura,
        bottom: _bar(context),
        canLeave: () async => !c.publishing,
        child: Padding(
          padding: const EdgeInsets.only(top: PageFrame.contentTop),
          child: _content(context, bp),
        ),
      ),
    );
  }

  Widget _content(BuildContext context, Breakpoint bp) {
    final wide = bp == Breakpoint.largo;
    final typeName = c.typeName ?? '';
    final district = c.districtLabel;
    final code = c.submission?.typeCode;

    final head = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Focus(
          autofocus: bp != Breakpoint.compacto,
          child: Semantics(
            header: true,
            child: Text(
              PublicRequestsCopy.previewTitle,
              style: AppType.tituloPara(bp),
            ),
          ),
        ),
        const SizedBox(height: AppSpace.s8),
        Text(
          PublicRequestsCopy.previewIntro,
          style: AppType.corpo.copyWith(color: AppColors.tintaMedia),
        ),
      ],
    );

    final Widget sheet;
    switch (c.load) {
      case PublicPreviewLoad.loading || PublicPreviewLoad.noSubmission:
        sheet = const SummarySheetSkeleton();
      case PublicPreviewLoad.error:
        sheet = InlineNotice(
          kind: NoticeKind.erro,
          message: PublicRequestsCopy.generateError,
          actionLabel: c.error == PublicPublishError.answersRejected
              ? PublicRequestsCopy.previewBack
              : PublicRequestsCopy.retry,
          onAction: c.error == PublicPublishError.answersRejected
              ? () => context.go(_formRoute)
              : c.retry,
        );
      case PublicPreviewLoad.ready:
        sheet = PublicSummarySheet(
          title: typeName,
          subtitle: PublicRequestsCopy.publicIn(district ?? ''),
          referenceFallback: PublicRequestsCopy.refPending,
          rows: summaryRows(c.lines),
          showSimplifications: true,
        );
    }

    final ready = c.load == PublicPreviewLoad.ready;
    final groups = ready
        ? Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              SeeGroup(
                icon: Icons.visibility,
                title: PublicRequestsCopy.whoSeesSummary,
                lines: [
                  PublicRequestsCopy.sees1(typeName, district),
                  PublicRequestsCopy.sees2,
                  PublicRequestsCopy.sees3,
                ],
              ),
              const SizedBox(height: AppSpace.s32),
              const SeeGroup(
                icon: Icons.visibility_off,
                title: PublicRequestsCopy.staysWithYou,
                lines: [
                  PublicRequestsCopy.stays1,
                  PublicRequestsCopy.stays2,
                  PublicRequestsCopy.stays3,
                ],
              ),
            ],
          )
        : null;

    final authorization = ready ? _authorization(typeName, district) : null;

    final Widget body;
    if (wide) {
      body = Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: AppSize.larguraLeitura,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                sheet,
                if (authorization != null) ...[
                  const SizedBox(height: AppSpace.s48),
                  authorization,
                ],
              ],
            ),
          ),
          const SizedBox(width: AppSpace.s48),
          Expanded(child: groups ?? const SizedBox.shrink()),
        ],
      );
    } else {
      body = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (ready) ...[
            NeverSeeLine(
              text:
                  'Os escritórios veem só este resumo. '
                  '${PublicRequestsCopy.neverSee(code ?? '')}',
            ),
            const SizedBox(height: AppSpace.s16),
          ],
          sheet,
          if (groups != null) ...[const SizedBox(height: AppSpace.s48), groups],
          if (authorization != null) ...[
            const SizedBox(height: AppSpace.s48),
            authorization,
          ],
        ],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        head,
        const SizedBox(height: AppSpace.s32),
        if (c.load == PublicPreviewLoad.loading)
          Padding(
            padding: const EdgeInsets.only(bottom: AppSpace.s16),
            child: Semantics(
              liveRegion: true,
              child: Text(
                PublicRequestsCopy.generating,
                style: AppType.corpo.copyWith(color: AppColors.tintaMedia),
              ),
            ),
          ),
        body,
        const SizedBox(height: AppSpace.s48),
      ],
    );
  }

  Widget _authorization(String typeName, String? district) {
    final text = c.consentText;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        const SectionHeader(title: PublicRequestsCopy.authorization),
        const SizedBox(height: AppSpace.s24),
        Text(
          PublicRequestsCopy.authorizationText(typeName, district),
          style: AppType.corpo,
        ),
        const SizedBox(height: AppSpace.s16),
        Wrap(
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: AppSpace.s16,
          children: [
            TextAction(
              label: PublicRequestsCopy.readFullText,
              onPressed: text == null ? null : _readText,
            ),
            if (text != null)
              Text(
                PublicRequestsCopy.textVersion(
                  text.version,
                  draft: text.isDraft,
                ),
                style: AppType.registo.copyWith(color: AppColors.tintaMedia),
              ),
          ],
        ),
      ],
    );
  }

  // ---- Barra fixa -----------------------------------------------------------

  String? get _errorText => switch (c.error) {
    PublicPublishError.network => PublicRequestsCopy.publishNetwork,
    PublicPublishError.limit => PublicRequestsCopy.limitTitle(c.retryAt),
    PublicPublishError.globalLimit => PublicRequestsCopy.globalLimit,
    PublicPublishError.consentOutdated => PublicRequestsCopy.publishConsent,
    PublicPublishError.emailNotConfirmed => PublicRequestsCopy.publishEmail,
    PublicPublishError.notAuthorized => PublicRequestsCopy.publishNotAuthorized,
    PublicPublishError.answersRejected =>
      c.load == PublicPreviewLoad.error
          ? null
          : PublicRequestsCopy.publishAnswers,
    PublicPublishError.unknown => PublicRequestsCopy.publishUnknown,
    null => null,
  };

  Widget _bar(BuildContext context) {
    final compact = AppBreakpoints.fromContext(context) == Breakpoint.compacto;
    final limited = c.block == PublicPublishBlock.limit;
    final error = _errorText;

    final offline = !AppScope.of(context).connectivity.online;
    final network = c.error == PublicPublishError.network;
    final globalLimit = c.error == PublicPublishError.globalLimit;
    final notice = error == null
        ? null
        : InlineNotice(
            kind: NoticeKind.erro,
            message: network && offline
                ? PublicRequestsCopy.publishOffline
                : error,
            detail: c.error == PublicPublishError.limit
                ? PublicRequestsCopy.limitSaved
                : (c.error == PublicPublishError.globalLimit
                      ? PublicRequestsCopy.globalLimitDetail
                      : null),
            actionLabel: (network || globalLimit) && !offline
                ? PublicRequestsCopy.retry
                : null,
            onAction: (network || globalLimit) && !offline ? _publish : null,
          );

    if (limited) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (notice != null) ...[notice, const SizedBox(height: AppSpace.s12)],
          Align(
            alignment: compact
                ? AlignmentDirectional.center
                : AlignmentDirectional.centerEnd,
            child: SecondaryButton(
              label: PublicRequestsCopy.viewMyRequests,
              principal: true,
              expand: compact,
              onPressed: () => context.go(AppRoutes.client),
            ),
          ),
        ],
      );
    }

    final reason = switch (c.block) {
      PublicPublishBlock.loading => PublicRequestsCopy.blockLoading,
      PublicPublishBlock.noSummary => PublicRequestsCopy.blockNoSummary,
      PublicPublishBlock.offline => PublicRequestsCopy.blockPublishOffline,
      _ => null,
    };
    final publish = Semantics(
      hint: PublicRequestsCopy.barAuth,
      child: PrimaryButton(
        label: PublicRequestsCopy.publish,
        loadingLabel: PublicRequestsCopy.publishing,
        loading: c.publishing,
        principal: true,
        expand: true,
        disabledReason: reason,
        onPressed: c.canPublish || c.publishing ? _publish : null,
      ),
    );
    final edit = SecondaryButton(
      label: PublicRequestsCopy.previewBack,
      principal: true,
      expand: true,
      onPressed: c.canEdit ? () => context.go(_formRoute) : null,
    );

    final text = compact
        ? Text(
            PublicRequestsCopy.barAuth,
            style: AppType.corpoPequeno.copyWith(color: AppColors.tintaMedia),
          )
        : Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(PublicRequestsCopy.barAuth, style: AppType.corpoForte),
              Text(
                PublicRequestsCopy.barAuthSub,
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
        if (notice != null) ...[notice, const SizedBox(height: AppSpace.s12)],
        if (compact) ...[
          text,
          const SizedBox(height: AppSpace.s12),
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              edit,
              const SizedBox(height: AppSpace.s8),
              publish,
            ],
          ),
        ] else
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: text),
              const SizedBox(width: AppSpace.s24),
              SizedBox(
                width: AppSize.larguraFormulario,
                child: ButtonPair(fill: true, first: edit, second: publish),
              ),
            ],
          ),
      ],
    );
  }
}
