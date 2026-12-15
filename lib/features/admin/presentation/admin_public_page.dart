import 'dart:async';

import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../app/app_scope.dart';
import '../../../app/routes.dart';
import '../../../core/design/motion.dart';
import '../../../core/design/tokens.dart';
import '../../../core/design/typography.dart';
import '../../../core/widgets/widgets.dart';
import '../../auth/domain/auth_models.dart';
import '../../requests/domain/office_stats_models.dart';
import '../application/admin_public_controller.dart';
import '../data/supabase_admin_repository.dart';
import '../domain/admin_public_models.dart';
import '../domain/admin_repository.dart';
import 'admin_copy.dart';
import 'admin_frame.dart';
import 'admin_public_copy.dart';
import 'admin_public_offices.dart';

/// "Pedidos públicos" do admin (006c, ecrã 21): avisos, mercado em números,
/// escritórios aderentes com "Suspender" / "Reativar", limites e tarefa
/// agendada. Só contagens e nomes de escritórios: nunca resumos, ofertas,
/// pedidos, nomes de pessoas nem emails. [repository] só serve aos testes.
class AdminPublicPage extends StatefulWidget {
  const AdminPublicPage({
    super.key,
    this.repository,
    this.scrollToLimits = false,
    this.now,
  });

  final AdminRepository? repository;

  /// `?secao=limites`: abre a página já em "Limites e tarefa agendada".
  final bool scrollToLimits;
  final DateTime Function()? now;

  @override
  State<AdminPublicPage> createState() => _AdminPublicPageState();
}

class _AdminPublicPageState extends State<AdminPublicPage> {
  AdminPublicController? _c;
  AdminPublicConnectivityBridge? _bridge;
  final _limitsKey = GlobalKey();
  final _officesKey = GlobalKey();
  final Map<String, GlobalKey> _rowKeys = {};
  Timer? _highlightTimer;
  bool _scrolled = false;

  AdminPublicController get c => _c!;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_c != null) return;
    final services = AppScope.of(context);
    final controller = AdminPublicController(
      widget.repository ?? SupabaseAdminRepository(Supabase.instance.client),
      onNetworkFailure: services.connectivity.reportNetworkFailure,
      onReachable: services.connectivity.reportReachable,
      online: () => services.connectivity.online,
      now: widget.now,
    );
    _c = controller;
    _bridge = AdminPublicConnectivityBridge(services.connectivity, controller);
    if (widget.scrollToLimits) controller.addListener(_scrollToLimits);
    controller.start();
  }

  /// Desce a "Limites" quando o mercado chega (uma vez).
  void _scrollToLimits() {
    if (_scrolled || c.marketLoad == PublicSectionLoad.loading) return;
    _scrolled = true;
    c.removeListener(_scrollToLimits);
    WidgetsBinding.instance.addPostFrameCallback((_) => _scrollTo(_limitsKey));
  }

  void _scrollTo(GlobalKey key) {
    final ctx = key.currentContext;
    if (!mounted || ctx == null || !ctx.mounted) return;
    Scrollable.ensureVisible(
      ctx,
      duration: AppMotion.resolve(context, AppMotion.lento),
      curve: AppMotion.mudar,
    );
  }

  @override
  void dispose() {
    _highlightTimer?.cancel();
    _c?.removeListener(_scrollToLimits);
    _bridge?.dispose();
    _c?.dispose();
    super.dispose();
  }

  void _toPlatform() => GoRouter.maybeOf(context)?.go(AppRoutes.admin);

  Future<void> _action(PublicOfficeRow office, bool suspend) async {
    if (!c.openAction(office, suspend: suspend)) return;
    var done = false;
    await showConfirmSheet<void>(
      context,
      builder: (sheet) => ListenableBuilder(
        listenable: c,
        builder: (context, _) {
          final busy = c.phase == OfficeActionPhase.working;
          final failed = c.actionFailed;
          return PopScope(
            canPop: !busy,
            child: suspend
                ? ConfirmSheet(
                    title: AdminPublicCopy.suspendTitle(office.name),
                    message: AdminPublicCopy.suspendBody1,
                    body: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          AdminPublicCopy.suspendBody2(office.pendingOffers),
                          style: AppType.corpo,
                        ),
                        const SizedBox(height: AppSpace.s12),
                        Text(
                          AdminPublicCopy.suspendBody3,
                          style: AppType.corpo,
                        ),
                      ],
                    ),
                    errorMessage: failed ? AdminPublicCopy.suspendFailed : null,
                    confirmLabel: failed
                        ? AdminPublicCopy.retry
                        : AdminPublicCopy.suspendConfirm,
                    loadingLabel: AdminPublicCopy.suspending,
                    loading: busy,
                    cancelLabel: AdminPublicCopy.cancel,
                    onCancel: () => Navigator.of(sheet).pop(),
                    onConfirm: () => _confirm(sheet, (ok) => done = ok),
                  )
                : ConfirmSheet(
                    title: AdminPublicCopy.reactivateTitle(office.name),
                    message: AdminPublicCopy.reactivateBody1,
                    body: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          AdminPublicCopy.reactivateBody2,
                          style: AppType.corpo,
                        ),
                        const SizedBox(height: AppSpace.s12),
                        Text(
                          AdminPublicCopy.reactivateBody3,
                          style: AppType.corpo,
                        ),
                      ],
                    ),
                    destructive: false,
                    errorMessage: failed
                        ? AdminPublicCopy.reactivateFailed
                        : null,
                    confirmLabel: failed
                        ? AdminPublicCopy.retry
                        : AdminPublicCopy.reactivateConfirm,
                    loadingLabel: AdminPublicCopy.reactivating,
                    loading: busy,
                    cancelLabel: AdminPublicCopy.cancel,
                    onCancel: () => Navigator.of(sheet).pop(),
                    onConfirm: () => _confirm(sheet, (ok) => done = ok),
                  ),
          );
        },
      ),
    );
    c.dismissAction();
    if (done && mounted) {
      _highlightTimer?.cancel();
      _highlightTimer = Timer(
        AppMotion.realce + AppMotion.lento,
        () => _c?.clearHighlight(),
      );
    }
  }

  Future<void> _confirm(BuildContext sheet, void Function(bool) done) async {
    final ok = await c.confirmAction();
    done(ok);
    // Sem escritório (já não existe) ou feito: fecha. Com erro: fica.
    if ((ok || c.phase == OfficeActionPhase.idle) && sheet.mounted) {
      Navigator.of(sheet).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final services = AppScope.of(context);
    return ListenableBuilder(
      listenable: Listenable.merge([c, services.connectivity]),
      builder: (context, _) {
        final online = services.connectivity.online;
        return AdminFrame(
          tabLabel: AdminCopy.tab,
          // Sem permissão o botão da página já leva ao sítio certo: o voltar
          // da moldura repetiria o mesmo destino.
          backLabel: c.forbidden ? null : AdminPublicCopy.back,
          onBack: c.forbidden ? null : _toPlatform,
          banner: OfflineBar(
            visible: !online,
            message: AdminPublicCopy.offlineBar(c.loadedAt),
          ),
          child: Padding(
            padding: const EdgeInsets.only(top: PageFrame.contentTop),
            child: c.forbidden
                ? _Forbidden(role: services.session.role, onAdmin: _toPlatform)
                : _content(context, online),
          ),
        );
      },
    );
  }

  Widget _content(BuildContext context, bool online) {
    final bp = AppBreakpoints.fromContext(context);
    final muted = AppType.corpo.copyWith(color: AppColors.tintaMedia);
    final o = c.overview;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Focus(
          autofocus: bp != Breakpoint.compacto,
          child: Semantics(
            header: true,
            child: Text(AdminPublicCopy.title, style: AppType.tituloPara(bp)),
          ),
        ),
        const SizedBox(height: AppSpace.s8),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: AppSize.larguraLeitura),
            child: Text(AdminPublicCopy.identification, style: muted),
          ),
        ),
        ..._notices(o),
        const SizedBox(height: AppSpace.s32),
        _period(bp, online),
        const SizedBox(height: AppSpace.s48),
        _market(bp, online),
        const SizedBox(height: AppSpace.s48),
        KeyedSubtree(key: _officesKey, child: _offices(bp, online)),
        const SizedBox(height: AppSpace.s48),
        KeyedSubtree(key: _limitsKey, child: _limits(o)),
        const SizedBox(height: AppSpace.s48),
      ],
    );
  }

  // ---- Avisos ---------------------------------------------------------------

  List<Widget> _notices(PublicOverview? o) {
    final out = <Widget>[];
    if (o != null) {
      if (o.publishStopped) {
        out.add(_stoppedNotice(o, publish: true));
      }
      if (o.registerStopped) {
        out.add(_stoppedNotice(o, publish: false));
      }
    }
    final flagged = c.flaggedCount;
    if (flagged > 0) {
      out.add(
        _Notice(
          child: InlineNotice(
            kind: NoticeKind.aviso,
            message: AdminPublicCopy.flaggedTitle(flagged),
            detail: AdminPublicCopy.flaggedBody,
            actionLabel: AdminPublicCopy.seeOffice,
            onAction: () {
              final first = c.flaggedOffices.firstOrNull;
              _scrollTo(
                first == null
                    ? _officesKey
                    : (_rowKeys[first.officeId] ?? _officesKey),
              );
            },
          ),
        ),
      );
    }
    if (out.isEmpty) return const [];
    return [const SizedBox(height: AppSpace.s32), ...out];
  }

  Widget _stoppedNotice(PublicOverview o, {required bool publish}) {
    final since = (publish ? o.publishStoppedSince : o.registerStoppedSince)!;
    final refused = publish
        ? o.publishRefusedLastHour
        : o.registerRefusedLastHour;
    return _Notice(
      child: InlineNotice(
        kind: NoticeKind.aviso,
        message: AdminPublicCopy.stoppedTitle(publish),
        detail:
            '${AdminPublicCopy.stoppedBody(publish: publish, since: since, inLastHour: publish ? o.publishLastHour : o.registerLastHour, limit: publish ? o.publishFuseLimit : o.registerFuseLimit)}\n'
            '${AdminPublicCopy.refusedSince(since, refused)}',
        actionLabel: AdminPublicCopy.seeLimits,
        onAction: () => _scrollTo(_limitsKey),
      ),
    );
  }

  // ---- Período ----------------------------------------------------------------

  Widget _period(Breakpoint bp, bool online) {
    final compact = bp == Breakpoint.compacto;
    final field = ChoiceField(
      label: AdminPublicCopy.periodLabel,
      options: [
        for (final p in StatsPeriod.values)
          ChoiceOption(value: p.code, label: p.label),
      ],
      value: c.period.code,
      enabled: online,
      onChanged: (v) => c.setPeriod(
        StatsPeriod.values.firstWhere(
          (p) => p.code == v,
          orElse: () => StatsPeriod.days30,
        ),
      ),
    );
    final range = c.range;
    final text = [
      AdminPublicCopy.range(range?.since, range?.until),
      if (!online && c.loadedAt != null) AdminPublicCopy.numbersOf(c.loadedAt!),
    ].join(' · ');
    final rangeText = Text(
      text,
      style: AppType.registo.copyWith(color: AppColors.tintaMedia),
    );
    if (compact) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          field,
          const SizedBox(height: AppSpace.s8),
          rangeText,
        ],
      );
    }
    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        SizedBox(width: AppSize.colunaData, child: field),
        const SizedBox(width: AppSpace.s16),
        Padding(
          padding: const EdgeInsets.only(bottom: AppSpace.s16),
          child: rangeText,
        ),
      ],
    );
  }

  // ---- Mercado ----------------------------------------------------------------

  /// Largura mínima de cada filtro para ficarem lado a lado (P14).
  static const double _minFilterWidth = 160;

  Widget _market(Breakpoint bp, bool online) {
    final compact = bp == Breakpoint.compacto;
    final loading = c.marketLoad == PublicSectionLoad.loading;
    final o = c.overview;
    final Widget body;
    if (c.marketLoad == PublicSectionLoad.error) {
      body = InlineNotice(
        kind: NoticeKind.erro,
        message: AdminPublicCopy.marketError,
        actionLabel: AdminPublicCopy.retry,
        onAction: online ? c.retryMarket : null,
      );
    } else {
      final t = c.totals;
      final showValues = !loading && o != null;
      String? v(int n) => showValues ? '$n' : null;
      body = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          StatCountStrip(
            loading: !showValues,
            cells: [
              StatCell(
                label: AdminPublicCopy.labelPublished,
                value: v(t.published),
              ),
              StatCell(label: AdminPublicCopy.labelOffers, value: v(t.offers)),
              StatCell(label: AdminPublicCopy.labelChosen, value: v(t.chosen)),
              StatCell(
                label: AdminPublicCopy.labelConfirmed,
                value: v(t.confirmed),
                support: showValues && t.confirmed > 0
                    ? AdminPublicCopy.aboveMax(t.confirmedAbove)
                    : null,
              ),
            ],
          ),
          if (showValues) ...[
            const SizedBox(height: AppSpace.s24),
            _definitions(o, t),
            if (c.byDistrict.isNotEmpty) ...[
              const SizedBox(height: AppSpace.s32),
              _byDistrict(compact),
            ],
          ],
        ],
      );
    }
    final names = c.typeOptions;
    final districts = c.districtOptions;
    final filtersOn = online && c.marketLoad == PublicSectionLoad.ready;
    final type = ChoiceField(
      label: AdminPublicCopy.filterType,
      options: [
        const ChoiceOption(value: '', label: AdminPublicCopy.filterAll),
        for (final t in names) ChoiceOption(value: t.code, label: t.name),
      ],
      value: c.typeFilter ?? '',
      enabled: filtersOn,
      onChanged: (v) => c.setTypeFilter(v.isEmpty ? null : v),
    );
    final district = ChoiceField(
      label: AdminPublicCopy.filterDistrict,
      options: [
        const ChoiceOption(value: '', label: AdminPublicCopy.filterAll),
        for (final d in districts) ChoiceOption(value: d.code, label: d.label),
      ],
      value: c.districtFilter ?? '',
      enabled: filtersOn,
      onChanged: (v) => c.setDistrictFilter(v.isEmpty ? null : v),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        const SectionHeader(title: AdminPublicCopy.marketTitle),
        const SizedBox(height: AppSpace.s16),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              maxWidth: 2 * AppSize.larguraFormulario + AppSpace.s24,
            ),
            child: LayoutBuilder(
              builder: (context, box) {
                // Lado a lado quando cada um tem pelo menos 160.
                // Com texto muito ampliado empilham: o campo não cabe em metade.
                final sideBySide =
                    box.maxWidth >= 2 * _minFilterWidth + AppSpace.s16 &&
                    MediaQuery.textScalerOf(context).scale(1) <= 1.15;
                if (!compact) {
                  return Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SizedBox(width: AppSize.colunaData, child: type),
                      const SizedBox(width: AppSpace.s16),
                      SizedBox(width: AppSize.colunaData, child: district),
                    ],
                  );
                }
                return sideBySide
                    ? Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(child: type),
                          const SizedBox(width: AppSpace.s16),
                          Expanded(child: district),
                        ],
                      )
                    : Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          type,
                          const SizedBox(height: AppSpace.s16),
                          district,
                        ],
                      );
              },
            ),
          ),
        ),
        if (!online) ...[
          const SizedBox(height: AppSpace.s8),
          Text(
            AdminPublicCopy.filtersOffline,
            style: AppType.corpoPequeno.copyWith(color: AppColors.tintaMedia),
          ),
        ],
        const SizedBox(height: AppSpace.s24),
        body,
      ],
    );
  }

  Widget _definitions(PublicOverview o, MarketTotals t) {
    return Align(
      alignment: AlignmentDirectional.centerStart,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: AppSize.larguraLeitura),
        child: RuledList(
          children: [
            _Def(
              label: AdminPublicCopy.defRegistered,
              value: '${o.registered}',
              note: AdminPublicCopy.defRegisteredNote,
            ),
            _Def(
              label: AdminPublicCopy.defWithin,
              value: '${t.confirmedWithin}',
            ),
            _Def(label: AdminPublicCopy.defAbove, value: '${t.confirmedAbove}'),
            _Def(label: AdminPublicCopy.defNoOffers, value: '${t.noOffers}'),
            _Def(label: AdminPublicCopy.defCancelled, value: '${t.cancelled}'),
          ],
        ),
      ),
    );
  }

  Widget _byDistrict(bool compact) {
    final rows = c.byDistrict;
    final style = AppType.rotulo.copyWith(color: AppColors.tintaMedia);
    Widget num(String t, {bool header = false}) => SizedBox(
      width: AppSize.colunaNatureza,
      child: Text(
        t,
        textAlign: TextAlign.end,
        style: header
            ? style
            : AppType.corpo.copyWith(
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
      ),
    );
    return Align(
      alignment: AlignmentDirectional.centerStart,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: AppSize.larguraLeitura),
        child: _byDistrictTable(compact, rows, style, num),
      ),
    );
  }

  Widget _byDistrictTable(
    bool compact,
    List<({String label, int published, int offers, int chosen})> rows,
    TextStyle style,
    Widget Function(String, {bool header}) num,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Wrap(
          spacing: AppSpace.s12,
          crossAxisAlignment: WrapCrossAlignment.end,
          children: [
            Semantics(
              header: true,
              child: Text(AdminPublicCopy.byDistrictTitle, style: style),
            ),
            Text(
              AdminPublicCopy.byDistrictCount(
                rows.length,
                AdminPublicController.districtTotal,
              ),
              style: AppType.registo.copyWith(color: AppColors.tintaMedia),
            ),
          ],
        ),
        const SizedBox(height: AppSpace.s8),
        if (!compact)
          Padding(
            padding: const EdgeInsets.only(bottom: AppSpace.s12),
            child: Row(
              children: [
                Expanded(
                  child: Text(AdminPublicCopy.colDistrict, style: style),
                ),
                num(AdminPublicCopy.labelPublished, header: true),
                num(AdminPublicCopy.labelOffers, header: true),
                num(AdminPublicCopy.labelChosen, header: true),
              ],
            ),
          ),
        RuledList(
          children: [
            for (final d in rows)
              RuledRow(
                padding: const EdgeInsets.symmetric(vertical: AppSpace.s12),
                child: compact
                    ? Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(d.label, style: AppType.corpoForte),
                          Text(
                            AdminPublicCopy.districtLine(
                              d.published,
                              d.offers,
                              d.chosen,
                            ),
                            style: AppType.corpoPequeno.copyWith(
                              color: AppColors.tintaMedia,
                            ),
                          ),
                        ],
                      )
                    : Row(
                        children: [
                          Expanded(
                            child: Text(d.label, style: AppType.corpoForte),
                          ),
                          num('${d.published}'),
                          num('${d.offers}'),
                          num('${d.chosen}'),
                        ],
                      ),
              ),
          ],
        ),
      ],
    );
  }

  // ---- Escritórios aderentes ----------------------------------------------------

  Widget _offices(Breakpoint bp, bool online) {
    final compact = bp == Breakpoint.compacto;
    final muted = AppType.corpoPequeno.copyWith(color: AppColors.tintaMedia);
    final Widget body;
    switch (c.officesLoad) {
      case PublicSectionLoad.loading:
        body = const SkeletonRows(count: 3);
      case PublicSectionLoad.error:
        body = InlineNotice(
          kind: NoticeKind.erro,
          message: AdminPublicCopy.officesError,
          actionLabel: AdminPublicCopy.retry,
          onAction: online ? c.retryOffices : null,
        );
      case PublicSectionLoad.ready:
        body = c.offices.isEmpty
            ? _emptyOffices()
            : Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisSize: MainAxisSize.min,
                children: [
                  AdminOfficesTable(
                    controller: c,
                    rowKeys: _rowKeys,
                    onAction: _action,
                  ),
                  if (!online) ...[
                    const SizedBox(height: AppSpace.s12),
                    Text(AdminPublicCopy.offlineReason, style: muted),
                  ],
                  if (c.moreFailed) ...[
                    const SizedBox(height: AppSpace.s16),
                    InlineNotice(
                      kind: NoticeKind.erro,
                      message: AdminPublicCopy.moreError,
                      actionLabel: AdminPublicCopy.retry,
                      onAction: online ? c.loadMoreOffices : null,
                    ),
                  ],
                  const SizedBox(height: AppSpace.s24),
                  Text(
                    AdminPublicCopy.shown(c.offices.length, c.officesTotal),
                    style: AppType.registo,
                  ),
                  if (c.hasMoreOffices) ...[
                    const SizedBox(height: AppSpace.s12),
                    Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: SecondaryButton(
                        label: AdminPublicCopy.showMore,
                        loadingLabel: AdminPublicCopy.loadingMore,
                        loading: c.loadingMore,
                        expand: compact,
                        onPressed: online ? c.loadMoreOffices : null,
                      ),
                    ),
                  ],
                ],
              );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        SectionHeader(
          title: AdminPublicCopy.officesTitle,
          count:
              c.officesLoad == PublicSectionLoad.ready && c.offices.isNotEmpty
              ? '${c.officesTotal}'
              : null,
        ),
        const SizedBox(height: AppSpace.s12),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: AppSize.larguraLeitura),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(AdminPublicCopy.officesSupport, style: muted),
                const SizedBox(height: AppSpace.s4),
                Text(AdminPublicCopy.officesSupport2, style: muted),
              ],
            ),
          ),
        ),
        const SizedBox(height: AppSpace.s24),
        body,
      ],
    );
  }

  Widget _emptyOffices() => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    mainAxisSize: MainAxisSize.min,
    children: [
      Semantics(
        header: true,
        child: Text(AdminPublicCopy.emptyTitle, style: AppType.corpoForte),
      ),
      const SizedBox(height: AppSpace.s8),
      Align(
        alignment: AlignmentDirectional.centerStart,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: AppSize.larguraLeitura),
          child: Text(
            AdminPublicCopy.emptyBody,
            style: AppType.corpo.copyWith(color: AppColors.tintaMedia),
          ),
        ),
      ),
    ],
  );

  // ---- Limites e tarefa agendada ---------------------------------------------------

  Widget _limits(PublicOverview? o) {
    final loading = c.marketLoad == PublicSectionLoad.loading;
    final Widget body;
    if (c.marketLoad == PublicSectionLoad.error) {
      body = InlineNotice(
        kind: NoticeKind.erro,
        message: AdminPublicCopy.marketError,
        actionLabel: AdminPublicCopy.retry,
        onAction: c.isOnline ? c.retryMarket : null,
      );
    } else if (loading || o == null) {
      body = const SkeletonRows(count: 4);
    } else {
      body = Align(
        alignment: AlignmentDirectional.centerStart,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: AppSize.larguraLeitura),
          child: RuledList(
            children: [
              _limitRow(
                label: AdminPublicCopy.limitPublish,
                stopped: o.publishStoppedSince,
                stoppedLabel: AdminPublicCopy.stoppedSinceLabel,
                stoppedDetail: AdminPublicCopy.stoppedLine(
                  o.publishLastHour,
                  o.publishFuseLimit,
                  o.publishRefusedLastHour,
                ),
                okDetail: AdminPublicCopy.lastHour(
                  o.publishLastHour,
                  o.publishFuseLimit,
                ),
              ),
              _limitRow(
                label: AdminPublicCopy.limitRegister,
                stopped: o.registerStoppedSince,
                stoppedLabel: AdminPublicCopy.stoppedSinceRegisters,
                stoppedDetail: AdminPublicCopy.stoppedLineRegisters(
                  o.registerLastHour,
                  o.registerFuseLimit,
                  o.registerRefusedLastHour,
                ),
                okDetail: AdminPublicCopy.lastHour(
                  o.registerLastHour,
                  o.registerFuseLimit,
                ),
              ),
              _readLimitRow(o),
              _taskRow(o),
            ],
          ),
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        const SectionHeader(title: AdminPublicCopy.limitsTitle),
        const SizedBox(height: AppSpace.s12),
        Text(
          AdminPublicCopy.limitsSupport,
          style: AppType.corpoPequeno.copyWith(color: AppColors.tintaMedia),
        ),
        const SizedBox(height: AppSpace.s24),
        body,
      ],
    );
  }

  Widget _limitRow({
    required String label,
    required DateTime? stopped,
    required String Function(DateTime) stoppedLabel,
    required String stoppedDetail,
    required String okDetail,
  }) {
    final isStopped = stopped != null;
    return _Def(
      label: label,
      icon: isStopped ? Icons.warning_amber : Icons.check_circle_outline,
      iconColor: isStopped ? AppColors.estadoPendente : AppColors.estadoAtivo,
      value: isStopped ? stoppedLabel(stopped) : AdminPublicCopy.working,
      strongValue: isStopped,
      note: isStopped ? stoppedDetail : okDetail,
    );
  }

  Widget _readLimitRow(PublicOverview o) {
    final limited = c.readLimitedOffices;
    if (o.officesReadLimited == 0 && limited.isEmpty) {
      return const _Def(
        label: AdminPublicCopy.limitReads,
        icon: Icons.info_outline,
        iconColor: AppColors.tinta,
        value: AdminPublicCopy.readLimitedNone,
      );
    }
    final first = limited.firstOrNull;
    return _Def(
      label: AdminPublicCopy.limitReads,
      icon: Icons.info_outline,
      iconColor: AppColors.tinta,
      value:
          '${AdminPublicCopy.readLimitedTitle(o.officesReadLimited)}'
          '${first == null ? '' : ': ${AdminPublicCopy.readLimitedWho(first.name, first.readLimited)}'}',
      note: AdminPublicCopy.readLimitedDetail(
        first?.readLimitedLastAt,
        AdminPublicCopy.readLimitPerHour,
      ),
    );
  }

  Widget _taskRow(PublicOverview o) {
    final failed = o.taskFailures24h > 0;
    return _Def(
      label: AdminPublicCopy.limitTask,
      icon: failed ? Icons.warning_amber : Icons.check_circle_outline,
      iconColor: failed ? AppColors.estadoPendente : AppColors.estadoAtivo,
      value: failed
          ? AdminPublicCopy.taskFailures(o.taskFailures24h)
          : AdminPublicCopy.taskOk,
      strongValue: failed,
      note: failed
          ? '${AdminPublicCopy.taskFailuresDetail} '
                '${AdminPublicCopy.taskLast(o.lastTickAt)}'
          : AdminPublicCopy.taskLast(o.lastTickAt),
    );
  }
}

class _Notice extends StatelessWidget {
  const _Notice({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: AppSpace.s16),
    child: Align(
      alignment: AlignmentDirectional.centerStart,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: AppSize.larguraLeitura),
        child: child,
      ),
    ),
  );
}

/// Linha de lista de definição: rótulo à esquerda (`colunaData`), valor e
/// apoio ao lado; empilha em compacto.
class _Def extends StatelessWidget {
  const _Def({
    required this.label,
    required this.value,
    this.note,
    this.icon,
    this.iconColor,
    this.strongValue = false,
  });

  final String label;
  final String value;
  final String? note;
  final IconData? icon;
  final Color? iconColor;
  final bool strongValue;

  @override
  Widget build(BuildContext context) {
    final compact = AppBreakpoints.fromContext(context) == Breakpoint.compacto;
    final labelText = Text(
      label,
      style: AppType.corpoPequeno.copyWith(color: AppColors.tintaMedia),
    );
    final valueBlock = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (icon != null) ...[
              Padding(
                padding: const EdgeInsets.only(top: 3),
                child: Icon(icon, size: AppSize.iconePequeno, color: iconColor),
              ),
              const SizedBox(width: AppSpace.s8),
            ],
            Expanded(
              child: Text(
                value,
                style: strongValue ? AppType.corpoForte : AppType.corpo,
              ),
            ),
          ],
        ),
        if (note != null)
          Padding(
            padding: EdgeInsets.only(
              top: AppSpace.s4,
              left: icon == null ? 0 : AppSize.iconePequeno + AppSpace.s8,
            ),
            child: Text(
              note!,
              style: AppType.corpoPequeno.copyWith(color: AppColors.tintaMedia),
            ),
          ),
      ],
    );
    return RuledRow(
      padding: const EdgeInsets.symmetric(vertical: AppSpace.s12),
      child: Semantics(
        container: true,
        child: compact
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  labelText,
                  const SizedBox(height: AppSpace.s4),
                  valueBlock,
                ],
              )
            : Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(width: AppSize.colunaData, child: labelText),
                  const SizedBox(width: AppSpace.s16),
                  Expanded(child: valueBlock),
                ],
              ),
      ),
    );
  }
}

/// Sem permissão (mediador ou cliente no endereço do admin): a página não
/// diz que é do admin.
class _Forbidden extends StatelessWidget {
  const _Forbidden({required this.role, required this.onAdmin});

  final AppRole? role;
  final VoidCallback onAdmin;

  @override
  Widget build(BuildContext context) {
    final (label, route) = switch (role) {
      AppRole.mediador => (
        AdminPublicCopy.forbiddenMediator,
        AppRoutes.mediator,
      ),
      AppRole.cliente => (AdminPublicCopy.forbiddenClient, AppRoutes.client),
      _ => (AdminPublicCopy.back, AppRoutes.admin),
    };

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Semantics(
          header: true,
          child: Text(
            AdminPublicCopy.forbiddenTitle,
            style: AppType.tituloPara(AppBreakpoints.fromContext(context)),
          ),
        ),
        const SizedBox(height: AppSpace.s12),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: AppSize.larguraLeitura),
            child: Text(
              AdminPublicCopy.forbiddenBody,
              style: AppType.corpo.copyWith(color: AppColors.tintaMedia),
            ),
          ),
        ),
        const SizedBox(height: AppSpace.s24),
        SecondaryButton(
          label: label,
          onPressed: () => GoRouter.maybeOf(context)?.go(route),
        ),
        const SizedBox(height: AppSpace.s48),
      ],
    );
  }
}
