import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../app/app_scope.dart';
import '../../../app/routes.dart';
import '../../../core/design/tokens.dart';
import '../../../core/design/typography.dart';
import '../../../core/widgets/widgets.dart';
import '../application/admin_controller.dart';
import '../data/supabase_admin_repository.dart';
import '../domain/admin_models.dart';
import '../domain/admin_repository.dart';
import 'admin_copy.dart';
import 'admin_forms.dart';
import 'admin_public_copy.dart';
import 'admin_frame.dart';

/// Painel do admin (03-design.md, ecrã 6): 4 contagens, escritórios, criar
/// escritório e convidar mediador. Nunca lê nem mostra nomes ou emails de
/// pessoas. [repository] só serve aos testes; por defeito usa o Supabase.
class AdminHomePage extends StatefulWidget {
  const AdminHomePage({super.key, this.repository});

  final AdminRepository? repository;

  @override
  State<AdminHomePage> createState() => _AdminHomePageState();
}

class _AdminHomePageState extends State<AdminHomePage> {
  AdminController? _controller;
  String? _notice;
  String? _noticeOfficeId;
  String? _highlightId;
  final StatusToastController _toast = StatusToastController();

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_controller != null) return;
    final services = AppScope.of(context);
    final c = AdminController(
      widget.repository ?? SupabaseAdminRepository(Supabase.instance.client),
      onNetworkFailure: services.connectivity.reportNetworkFailure,
      onReachable: services.connectivity.reportReachable,
    );
    _controller = c;
    c.load();
  }

  @override
  void dispose() {
    _controller?.dispose();
    _toast.dispose();
    super.dispose();
  }

  Future<void> _create() async {
    final services = AppScope.of(context);
    final c = _controller!;
    final before = c.offices.length;
    final ok = await showAdminForm(
      context,
      builder: (_) => CreateOfficeForm(
        controller: c,
        connectivity: services.connectivity,
        onSignOut: services.session.signOut,
      ),
    );
    if (ok == true && mounted && c.offices.length > before) {
      setState(() {
        _notice = AdminCopy.officeCreated;
        _noticeOfficeId = c.offices.first.id;
        _highlightId = c.offices.first.id;
      });
    }
  }

  Future<void> _invite(OfficeSummary office) async {
    final services = AppScope.of(context);
    final ok = await showAdminForm(
      context,
      builder: (_) => InviteMediatorForm(
        controller: _controller!,
        connectivity: services.connectivity,
        office: office,
        onSignOut: services.session.signOut,
      ),
    );
    if (ok == true && mounted) {
      // A folha fechou e o convite não deixa rasto no ecrã (as contagens só
      // mudam quando o mediador aceita): toast, com o `realce` na linha.
      setState(() {
        _notice = null;
        _noticeOfficeId = null;
        _highlightId = office.id;
      });
      _toast.show(const StatusToastMessage(message: AdminCopy.inviteSent));
    }
  }

  @override
  Widget build(BuildContext context) {
    final services = AppScope.of(context);
    final c = _controller!;
    final bp = AppBreakpoints.fromContext(context);
    return StatusToastHost(
      controller: _toast,
      child: ListenableBuilder(
        listenable: Listenable.merge([c, services.connectivity]),
        builder: (context, _) {
          final online = services.connectivity.online;
          return AdminFrame(
            tabLabel: AdminCopy.tab,
            banner: OfflineBar(visible: !online),
            child: Padding(
              padding: const EdgeInsets.only(top: PageFrame.contentTop),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Semantics(
                    header: true,
                    child: Text(AdminCopy.title, style: AppType.tituloPara(bp)),
                  ),
                  if (_notice != null) ...[
                    const SizedBox(height: AppSpace.s32),
                    _successNotice(c),
                  ],
                  SizedBox(
                    height: _notice != null ? AppSpace.s32 : AppSpace.s24,
                  ),
                  if (c.state == AdminLoad.failed)
                    InlineNotice(
                      kind: NoticeKind.erro,
                      message: AdminCopy.loadError,
                      actionLabel: AdminCopy.retry,
                      onAction: c.load,
                    )
                  else ...[
                    _countsStrip(c.counts),
                    const SizedBox(height: AppSpace.s8),
                    Text(
                      AdminCopy.privacyNote,
                      style: AppType.corpoPequeno.copyWith(
                        color: AppColors.tintaMedia,
                      ),
                    ),
                    if (c.state == AdminLoad.ready) ...[
                      const SizedBox(height: AppSpace.s32),
                      _publicEntry(c, bp),
                    ],
                    const SizedBox(height: AppSpace.s48),
                    _officesSection(c, bp, online),
                    const SizedBox(height: AppSpace.s48),
                  ],
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  /// Entrada "Pedidos públicos" (006c): a linha de entrada da 006a. Com o
  /// fusível disparado, o apoio passa a "Publicações paradas pelo limite
  /// global".
  Widget _publicEntry(AdminController c, Breakpoint bp) {
    final o = c.publicEntry;
    final compact = bp == Breakpoint.compacto;
    final stopped = o?.publishStopped ?? false;
    final support = stopped
        ? Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.warning_amber,
                size: AppSize.iconePequeno,
                color: AppColors.estadoPendente,
              ),
              const SizedBox(width: AppSpace.s8),
              Flexible(
                child: Text(AdminPublicCopy.entryStopped, style: AppType.corpo),
              ),
            ],
          )
        : (o == null
              ? null
              : Text(
                  AdminPublicCopy.entrySupport(o.officesAdhering, o.published),
                  style: AppType.corpo.copyWith(color: AppColors.tintaMedia),
                ));
    final title = Semantics(
      header: true,
      child: Text(AdminPublicCopy.entryTitle, style: AppType.corpoForte),
    );
    final text = compact
        ? Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              title,
              if (support != null) ...[
                const SizedBox(height: AppSpace.s4),
                support,
              ],
            ],
          )
        : Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: AppSpace.s16,
            runSpacing: AppSpace.s4,
            children: [title, ?support],
          );
    final action = TextAction(
      label: AdminPublicCopy.entryView,
      icon: Icons.arrow_forward,
      onPressed: () =>
          GoRouter.maybeOf(context)?.go(AppRoutes.adminPublicRequests),
    );
    return RuledList(
      children: [
        RuledRow(
          padding: const EdgeInsets.symmetric(vertical: AppSpace.s12),
          child: compact
              ? Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    text,
                    const SizedBox(height: AppSpace.s8),
                    action,
                  ],
                )
              : Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Expanded(child: text),
                    const SizedBox(width: AppSpace.s16),
                    action,
                  ],
                ),
        ),
      ],
    );
  }

  /// Faixa de 4 contagens (não 3 cartões). Sem dados: blocos `esqueleto`.
  Widget _countsStrip(AdminCounts? c) => StatCountStrip(
    loading: c == null,
    cells: [
      StatCell(label: AdminCopy.offices, value: c?.offices.toString()),
      StatCell(label: AdminCopy.mediators, value: c?.mediators.toString()),
      StatCell(label: AdminCopy.clients, value: c?.clients.toString()),
      StatCell(label: AdminCopy.requests, value: c?.requests.toString()),
    ],
  );

  Widget _successNotice(AdminController c) {
    OfficeSummary? office;
    for (final o in c.offices) {
      if (o.id == _noticeOfficeId) office = o;
    }
    final target = office;
    return InlineNotice(
      message: _notice!,
      icon: Icons.check_circle_outline,
      actionLabel: target == null ? null : AdminCopy.inviteMediator,
      onAction: target == null ? null : () => _invite(target),
    );
  }

  Widget _officesSection(AdminController c, Breakpoint bp, bool online) {
    final compact = bp == Breakpoint.compacto;
    final loading = c.state == AdminLoad.loading;
    final empty = !loading && c.offices.isEmpty;

    final createButton = PrimaryButton(
      label: AdminCopy.createOffice,
      principal: compact,
      expand: compact,
      onPressed: online && !loading ? _create : null,
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionHeader(
          title: AdminCopy.offices,
          count: loading || empty ? null : '${c.offices.length}',
          action: empty ? null : createButton,
        ),
        if (!online) ...[
          const SizedBox(height: AppSpace.s12),
          Text(
            AdminCopy.offlineReason,
            style: AppType.corpoPequeno.copyWith(color: AppColors.tintaMedia),
          ),
        ],
        SizedBox(height: !loading && !empty ? AppSpace.s16 : AppSpace.s24),
        if (loading)
          const SkeletonRows(count: 3)
        else if (empty)
          _emptyBlock(compact, online)
        else
          _list(c, online),
      ],
    );
  }

  Widget _emptyBlock(bool compact, bool online) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(AdminCopy.emptyTitle, style: AppType.corpoForte),
        const SizedBox(height: AppSpace.s8),
        Text(
          AdminCopy.emptyBody,
          style: AppType.corpo.copyWith(color: AppColors.tintaMedia),
        ),
        const SizedBox(height: AppSpace.s24),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: PrimaryButton(
            label: AdminCopy.createOffice,
            principal: compact,
            expand: compact,
            onPressed: online ? _create : null,
          ),
        ),
      ],
    );
  }

  Widget _list(AdminController c, bool online) {
    final compact = AppBreakpoints.fromContext(context) == Breakpoint.compacto;
    return RuledList(
      children: [
        for (final o in c.offices)
          RuledRow(
            key: ValueKey(o.id),
            highlight: o.id == _highlightId,
            padding: EdgeInsets.symmetric(
              vertical: compact ? AppSpace.s16 : AppSpace.s12,
            ),
            child: ConstrainedBox(
              constraints: BoxConstraints(
                minHeight: compact ? 0 : AppSize.linhaTabela - 2 * AppSpace.s12,
              ),
              child: _OfficeRow(
                office: o,
                onInvite: online ? () => _invite(o) : null,
              ),
            ),
          ),
      ],
    );
  }
}

/// Linha de escritório: nome, nº de mediadores e "Convidar mediador".
/// Empilha quando a largura não chega.
class _OfficeRow extends StatelessWidget {
  const _OfficeRow({required this.office, required this.onInvite});

  final OfficeSummary office;
  final VoidCallback? onInvite;

  @override
  Widget build(BuildContext context) {
    final name = Text(office.name, style: AppType.corpoForte);
    final count = Text(
      AdminCopy.mediatorCount(office.mediatorCount),
      style: AppType.registo.copyWith(color: AppColors.tintaTenue),
    );
    final action = TextAction(
      label: AdminCopy.inviteMediator,
      semanticsLabel: '${AdminCopy.inviteMediator} para ${office.name}',
      onPressed: onInvite,
    );
    return LayoutBuilder(
      builder: (context, c) {
        if (c.maxWidth < 720) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              name,
              const SizedBox(height: AppSpace.s4),
              count,
              const SizedBox(height: AppSpace.s8),
              action,
            ],
          );
        }
        return Row(
          children: [
            Expanded(child: name),
            const SizedBox(width: AppSpace.s24),
            SizedBox(width: AppSize.colunaEstado + AppSpace.s24, child: count),
            action,
          ],
        );
      },
    );
  }
}
