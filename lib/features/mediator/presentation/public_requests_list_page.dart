import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../../app/app_scope.dart';
import '../../../app/routes.dart';
import '../../../core/design/motion.dart';
import '../../../core/design/tokens.dart';
import '../../../core/design/typography.dart';
import '../../../core/widgets/widgets.dart';
import '../../auth/presentation/session_colophon.dart';
import '../../notifications/presentation/mediator_frame.dart';
import '../../requests/application/my_offers_controller.dart';
import '../../requests/application/office_stats_controller.dart';
import '../../requests/application/public_requests_list_controller.dart';
import '../../requests/domain/offer_models.dart';
import '../../requests/domain/public_request_models.dart';
import 'mediator_copy.dart';
import 'my_offers_section.dart';
import 'offers_copy.dart';
import 'public_requests_adhesion_sheet.dart';
import 'public_requests_copy.dart';
import 'stats_copy.dart';
import 'request_parts.dart';

/// "Pedidos públicos" do mediador (006a, ecrã 8): os resumos dos tipos e
/// distritos do escritório, do mais recente, com referência aleatória e
/// nunca nada do cliente. Só lê quando é preciso (cada resumo devolvido
/// conta para o limite por hora).
class PublicRequestsListPage extends StatefulWidget {
  const PublicRequestsListPage({super.key, this.scrollToMyOffers = false});

  /// `?secao=as-minhas-ofertas`: abre a página já na 2.ª secção.
  final bool scrollToMyOffers;

  @override
  State<PublicRequestsListPage> createState() => _PublicRequestsListPageState();
}

/// Composição da tabela.
enum _Layout { table4, table2, stacked }

class _PublicRequestsListPageState extends State<PublicRequestsListPage> {
  PublicRequestsListController? _c;
  MyOffersController? _offers;
  OfficeStatsController? _stats;
  final _offersKey = GlobalKey();
  bool _scrolled = false;

  PublicRequestsListController get c => _c!;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_c != null) return;
    final s = AppScope.of(context);
    _c = PublicRequestsListController(
      s.officePublicRequests,
      s.connectivity,
      offers: s.officeOffers,
    )..start();
    _offers = MyOffersController(s.officeOffers, s.connectivity)..start();
    _stats = OfficeStatsController(s.officeOffers, s.connectivity)..start();
    if (widget.scrollToMyOffers) _offers!.addListener(_scrollToOffers);
  }

  /// Desce à 2.ª secção quando as ofertas chegam (uma vez).
  void _scrollToOffers() {
    if (_scrolled || _offers!.load == MyOffersLoad.loading) return;
    _scrolled = true;
    _offers!.removeListener(_scrollToOffers);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final ctx = _offersKey.currentContext;
      if (!mounted || ctx == null || !ctx.mounted) return;
      Scrollable.ensureVisible(
        ctx,
        duration: AppMotion.resolve(context, AppMotion.lento),
        curve: AppMotion.mudar,
      );
    });
  }

  @override
  void dispose() {
    _offers?.removeListener(_scrollToOffers);
    _offers?.dispose();
    _stats?.dispose();
    _c?.dispose();
    super.dispose();
  }

  void _open(MediatorPublicRequest r) =>
      goTo(context, AppRoutes.mediatorPublicRequest(r.id));

  // O pedido nascido da escolha abre-se como qualquer pedido; o cliente do
  // regresso vem do próprio pedido (`-` = ainda não sabido).
  void _openRequest(OfficeOffer o) {
    final id = o.requestId;
    if (id != null) goTo(context, AppRoutes.mediatorRequest('-', id));
  }

  void _scrollNow() {
    final ctx = _offersKey.currentContext;
    if (ctx == null) return;
    Scrollable.ensureVisible(
      ctx,
      duration: AppMotion.resolve(context, AppMotion.lento),
      curve: AppMotion.mudar,
    );
  }

  Future<void> _adhesion() async {
    final saved = await openPublicRequestsAdhesion(context);
    if (saved && mounted) await c.start();
  }

  @override
  Widget build(BuildContext context) {
    final services = AppScope.of(context);
    return ListenableBuilder(
      listenable: Listenable.merge([
        c,
        _offers!,
        _stats!,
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
          backLabel: MediatorPublicCopy.backToClients,
          onBack: () => goTo(context, AppRoutes.mediator),
          banner: OfflineBar(
            visible: !online,
            message:
                (_stats != null &&
                    (c.load != PublicListLoad.notEnabled ||
                        _offers!.items.isNotEmpty))
                ? MediatorPublicCopy.offlineListWithNumbers(c.loadedAt)
                : MediatorPublicCopy.offlineList(c.loadedAt),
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
    final muted = AppType.corpo.copyWith(color: AppColors.tintaMedia);
    final enabled = c.load != PublicListLoad.notEnabled;
    final suspended = _stats!.suspended;
    final settingsKnown = c.settings != null;
    final names = [for (final t in c.typeOptions) t.label];
    final districts = [for (final d in c.districtOptions) d.label];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Focus(
          autofocus: bp != Breakpoint.compacto,
          child: Semantics(
            header: true,
            child: Text(
              MediatorPublicCopy.listTitle,
              style: AppType.tituloPara(bp),
            ),
          ),
        ),
        const SizedBox(height: AppSpace.s8),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: AppSize.larguraLeitura),
            child: Text(
              enabled
                  ? MediatorPublicCopy.listIntro
                  : MediatorPublicCopy.notEnabledBody,
              style: muted,
            ),
          ),
        ),
        if (_offers!.load == MyOffersLoad.ready) ...[
          const SizedBox(height: AppSpace.s8),
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: TextAction(
              label: MediatorStatsCopy.myOffersShortcut(_offers!.totalCount),
              icon: Icons.arrow_downward,
              onPressed: _scrollNow,
            ),
          ),
        ],
        if (enabled && settingsKnown && names.isNotEmpty) ...[
          const SizedBox(height: AppSpace.s8),
          Text(
            '${_join(names)} · ${_join(districts)}',
            style: AppType.registo.copyWith(color: AppColors.tintaMedia),
          ),
          if (!suspended) ...[
            const SizedBox(height: AppSpace.s8),
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: TextAction(
                label: MediatorPublicCopy.listChange,
                onPressed: online ? _adhesion : null,
              ),
            ),
          ],
        ],
        const SizedBox(height: AppSpace.s32),
        if (suspended)
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: ConstrainedBox(
              constraints: const BoxConstraints(
                maxWidth: AppSize.larguraLeitura,
              ),
              child: InlineNotice(
                icon: Icons.block,
                message: MediatorStatsCopy.suspendedTitle,
                detail: MediatorStatsCopy.suspendedBody(
                  _stats!.suspension.suspendedAt,
                ),
                messageIsHeader: true,
              ),
            ),
          )
        else if (!enabled)
          _notEnabled(online)
        else ...[
          _filters(),
          const SizedBox(height: AppSpace.s24),
          _body(context, online),
        ],
        if (enabled || _offers!.items.isNotEmpty) ...[
          const SizedBox(height: AppSpace.s48),
          KeyedSubtree(
            key: _offersKey,
            child: MyOffersSection(
              controller: _offers!,
              stats: _stats,
              online: online,
              onOpenPublic: (o) => goTo(
                context,
                AppRoutes.mediatorPublicRequest(o.publicRequestId),
              ),
              onOpenRequest: _openRequest,
            ),
          ),
          const SizedBox(height: AppSpace.s48),
        ],
      ],
    );
  }

  static String _join(List<String> items) {
    if (items.length < 2) return items.join();
    return '${items.sublist(0, items.length - 1).join(', ')} e ${items.last}';
  }

  Widget _notEnabled(bool online) {
    final compact = AppBreakpoints.fromContext(context) == Breakpoint.compacto;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Semantics(
          header: true,
          child: Text(
            MediatorPublicCopy.notEnabledTitle,
            style: AppType.corpoForte,
          ),
        ),
        const SizedBox(height: AppSpace.s24),
        PrimaryButton(
          label: MediatorPublicCopy.accountReceive,
          principal: compact,
          expand: compact,
          onPressed: online ? _adhesion : null,
          disabledReason: online ? null : MediatorPublicCopy.needsConnection,
        ),
      ],
    );
  }

  Widget _filters() {
    final compact = AppBreakpoints.fromContext(context) == Breakpoint.compacto;
    final loadingNames = c.typeOptions.isEmpty && c.settings == null;
    final type = ChoiceField(
      label: MediatorPublicCopy.filterType,
      options: [
        const ChoiceOption(value: '', label: MediatorPublicCopy.filterAll),
        for (final o in c.typeOptions)
          ChoiceOption(value: o.code, label: o.label),
      ],
      value: c.typeFilter ?? '',
      enabled: !loadingNames,
      onChanged: (v) => c.setTypeFilter(v.isEmpty ? null : v),
    );
    final district = ChoiceField(
      label: MediatorPublicCopy.filterDistrict,
      options: [
        const ChoiceOption(value: '', label: MediatorPublicCopy.filterAll),
        for (final o in c.districtOptions)
          ChoiceOption(value: o.code, label: o.label),
      ],
      value: c.districtFilter ?? '',
      enabled: !loadingNames,
      onChanged: (v) => c.setDistrictFilter(v.isEmpty ? null : v),
    );
    return Align(
      alignment: AlignmentDirectional.centerStart,
      child: ConstrainedBox(
        constraints: const BoxConstraints(
          maxWidth: 2 * AppSize.larguraFormulario + AppSpace.s24,
        ),
        child: compact
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  type,
                  const SizedBox(height: AppSpace.s16),
                  district,
                ],
              )
            : Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: type),
                  const SizedBox(width: AppSpace.s16),
                  Expanded(child: district),
                ],
              ),
      ),
    );
  }

  Widget _body(BuildContext context, bool online) {
    switch (c.load) {
      case PublicListLoad.loading:
        return const SkeletonRows(count: 6);
      case PublicListLoad.error:
        return InlineNotice(
          kind: NoticeKind.erro,
          message: MediatorPublicCopy.listError,
          actionLabel: MediatorPublicCopy.retry,
          onAction: online ? c.retry : null,
        );
      case PublicListLoad.notEnabled:
        return const SizedBox.shrink();
      case PublicListLoad.ready:
        break;
    }
    final compact = AppBreakpoints.fromContext(context) == Breakpoint.compacto;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (c.readLimited) ...[
          const InlineNotice(
            kind: NoticeKind.aviso,
            message: MediatorPublicCopy.readLimited,
          ),
          const SizedBox(height: AppSpace.s24),
        ],
        if (c.isEmpty)
          _empty(online, compact)
        else if (c.items.isNotEmpty) ...[
          _table(context),
          if (c.moreFailed) ...[
            const SizedBox(height: AppSpace.s16),
            InlineNotice(
              kind: NoticeKind.erro,
              message: MediatorPublicCopy.moreError,
              actionLabel: MediatorPublicCopy.retry,
              onAction: online ? c.loadMore : null,
            ),
          ],
          const SizedBox(height: AppSpace.s24),
          Text(
            MediatorPublicCopy.shown(c.items.length, c.totalCount),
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
                expand: compact,
                onPressed: c.canLoadMore ? c.loadMore : null,
                disabledReason: online || c.readLimited
                    ? null
                    : MediatorPublicCopy.showMoreOffline,
              ),
            ),
          ],
        ],
        const SizedBox(height: AppSpace.s48),
      ],
    );
  }

  Widget _empty(bool online, bool compact) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Semantics(
          header: true,
          child: Text(MediatorPublicCopy.emptyTitle, style: AppType.corpoForte),
        ),
        const SizedBox(height: AppSpace.s8),
        Text(
          MediatorPublicCopy.emptyBody,
          style: AppType.corpo.copyWith(color: AppColors.tintaMedia),
        ),
        const SizedBox(height: AppSpace.s24),
        SecondaryButton(
          label: MediatorPublicCopy.listChange,
          expand: compact,
          onPressed: online ? _adhesion : null,
          disabledReason: online ? null : MediatorPublicCopy.needsConnection,
        ),
      ],
    );
  }

  // ---- Tabela -----------------------------------------------------------------

  _Layout _layout(double width, Breakpoint bp, double scale) {
    const gap = AppSpace.s16;
    final s = math.max(1.0, scale);
    final four =
        width -
        (AppSize.colunaAcao + AppSize.colunaEstado + AppSize.colunaEtapa) * s -
        3 * gap;
    final two = width - AppSize.colunaEstado * s - gap;
    var level = switch (bp) {
      Breakpoint.largo => 4,
      Breakpoint.medio => 2,
      Breakpoint.compacto => 1,
    };
    if (level == 4 && four < AppSize.textoMinimo) level = 2;
    if (level == 2 && two < AppSize.textoMinimo) level = 1;
    return switch (level) {
      4 => _Layout.table4,
      2 => _Layout.table2,
      _ => _Layout.stacked,
    };
  }

  Widget _table(BuildContext context) {
    final bp = AppBreakpoints.fromContext(context);
    final scale = MediaQuery.textScalerOf(context).scale(1);
    return LayoutBuilder(
      builder: (context, box) {
        final layout = _layout(box.maxWidth, bp, scale);
        final s = math.max(1.0, scale);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            if (layout != _Layout.stacked) _Header(layout: layout, scale: s),
            RuledList(
              children: [
                for (final r in c.items)
                  _RequestRow(
                    key: ValueKey(r.id),
                    request: r,
                    layout: layout,
                    scale: s,
                    ownOffer: c.includesOwnOffer(r.id),
                    onOpen: () => _open(r),
                  ),
              ],
            ),
          ],
        );
      },
    );
  }
}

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
          Expanded(child: Text(MediatorPublicCopy.colRequest, style: style)),
          gap,
          if (layout == _Layout.table4) ...[
            col(MediatorPublicCopy.colDistrict, AppSize.colunaAcao * scale),
            gap,
          ],
          col(MediatorPublicCopy.colOffers, AppSize.colunaEstado * scale),
          if (layout == _Layout.table4) ...[
            gap,
            col(MediatorPublicCopy.colPublished, AppSize.colunaEtapa * scale),
          ],
        ],
      ),
    );
  }
}

/// Linha de resumo: valores que dizem o tipo de risco, sem o distrito (que
/// tem coluna) e nunca nada do cliente (o servidor só devolve o resumo).
String requestSummaryLine(MediatorPublicRequest r) {
  const preferred = {
    'automovel': ['vehicle', 'plate_year', 'fuel', 'cover', 'age'],
    'multirriscos_habitacao': [
      'property_type',
      'area',
      'build_year',
      'tenure',
      'age',
    ],
  };
  final byKey = {for (final l in r.summary) l.key: l.valueLabel};
  final keys = preferred[r.typeCode] ?? const <String>[];
  var values = [
    for (final k in keys)
      if (byKey[k] != null && byKey[k]!.isNotEmpty) byKey[k]!,
  ];
  if (values.isEmpty) {
    values = [
      for (final l in r.summary)
        if (l.key != 'district' && l.valueLabel.isNotEmpty) l.valueLabel,
    ].take(5).toList();
  }
  return values.join(' · ');
}

class _RequestRow extends StatelessWidget {
  const _RequestRow({
    super.key,
    required this.request,
    required this.layout,
    required this.scale,
    required this.onOpen,
    this.ownOffer = false,
  });

  /// O escritório já deu oferta a este pedido: "inclui a sua".
  final bool ownOffer;
  final MediatorPublicRequest request;
  final _Layout layout;
  final double scale;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final r = request;
    final muted = AppType.registo.copyWith(color: AppColors.tintaMedia);
    final stacked = layout == _Layout.stacked;
    final wide = layout == _Layout.table4;
    final summary = requestSummaryLine(r);

    final offersText = MediatorPublicCopy.offersOf(r.offersCount, r.offersMax);
    final offers = Semantics(
      container: true,
      label:
          '${MediatorPublicCopy.offersLine(r.offersCount, r.offersMax)}'
          '${ownOffer ? ', ${MediatorOffersCopy.includesYours}' : ''}',
      excludeSemantics: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            stacked
                ? MediatorPublicCopy.offersLine(r.offersCount, r.offersMax)
                : offersText,
            style: AppType.corpo,
          ),
          if (ownOffer) Text(MediatorOffersCopy.includesYours, style: muted),
          const SizedBox(height: AppSpace.s8),
          ItemProgress(total: r.offersMax, done: r.offersCount),
        ],
      ),
    );

    final published = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          MediatorPublicCopy.published(r.publishedDaysAgo),
          style: AppType.corpo,
        ),
        if (r.offersUntil != null) ...[
          const SizedBox(height: AppSpace.s4),
          Text(MediatorPublicCopy.offersUntil(r.offersUntil!), style: muted),
        ],
      ],
    );

    final line2 = [
      if (!wide) r.districtLabel,
      if (!wide) MediatorPublicCopy.publishedLower(r.publishedDaysAgo),
    ].join(' · ');

    // Tipo, referência, resumo e distrito num único alvo (mín. 48), com o
    // distrito a s4 do tipo: o alvo mínimo não empurra o texto de baixo.
    final target = AppPressable(
      onPressed: onOpen,
      semanticsLabel: '${r.typeName}, referência ${r.ref}, ${r.districtLabel}',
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
                      r.typeName,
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
                    Text('Ref. ${r.ref}', style: muted),
                  ],
                ),
                if (summary.isNotEmpty) ...[
                  const SizedBox(height: AppSpace.s4),
                  Text(summary, style: AppType.corpo),
                ],
                if (line2.isNotEmpty) ...[
                  const SizedBox(height: AppSpace.s4),
                  Text(line2, style: muted),
                ],
              ],
            ),
          ),
        );
      },
    );

    final request0 = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        target,
        if (stacked) ...[
          const SizedBox(height: AppSpace.s12),
          offers,
          if (r.offersUntil != null) ...[
            const SizedBox(height: AppSpace.s8),
            Text(MediatorPublicCopy.offersUntil(r.offersUntil!), style: muted),
          ],
        ],
      ],
    );

    const gap = SizedBox(width: AppSpace.s16);
    return RuledRow(
      padding: const EdgeInsets.symmetric(vertical: AppSpace.s12),
      child: stacked
          ? request0
          : Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(child: request0),
                gap,
                if (wide) ...[
                  SizedBox(
                    width: AppSize.colunaAcao * scale,
                    child: Text(r.districtLabel, style: AppType.corpo),
                  ),
                  gap,
                ],
                SizedBox(width: AppSize.colunaEstado * scale, child: offers),
                if (wide) ...[
                  gap,
                  SizedBox(
                    width: AppSize.colunaEtapa * scale,
                    child: published,
                  ),
                ],
              ],
            ),
    );
  }
}
