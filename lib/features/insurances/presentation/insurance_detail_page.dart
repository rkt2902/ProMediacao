import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/app_scope.dart';
import '../../../app/routes.dart';
import '../../../core/design/tokens.dart';
import '../../../core/design/typography.dart';
import '../../../core/format/dates.dart';
import '../../../core/widgets/widgets.dart';
import '../../client_requests/presentation/client_requests_copy.dart';
import '../../notifications/presentation/client_frame.dart';
import '../../public_requests/presentation/offers_copy.dart';
import '../../public_requests/presentation/public_requests_copy.dart';
import '../application/insurance_detail_controller.dart';
import '../domain/insurance_models.dart';
import 'insurance_nav_memory.dart';
import 'insurance_sheet.dart';
import 'insurances_copy.dart';
import 'insurances_page.dart';
import 'renewal_line.dart';

/// Detalhe de um seguro (`/cliente/seguros/:id`; também o sino, 4.5;
/// 03-design, ecrã 3). Compacto: página com colofão. Médio e largo: folha
/// lateral sobre a lista, com o endereço próprio (Esc, véu e "Fechar"
/// voltam à lista).
class InsuranceDetailPage extends StatefulWidget {
  const InsuranceDetailPage({super.key, required this.insuranceId});

  final String insuranceId;

  @override
  State<InsuranceDetailPage> createState() => _InsuranceDetailPageState();
}

class _InsuranceDetailPageState extends State<InsuranceDetailPage> {
  InsuranceDetailController? _c;
  ClientInsurance? _before;
  bool _leaving = false;

  InsuranceDetailController get c => _c!;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_c != null) return;
    final s = AppScope.of(context);
    _before = InsuranceNavMemory.takeBefore(widget.insuranceId);
    _c = InsuranceDetailController(
      widget.insuranceId,
      s.insurances,
      s.connectivity,
      requests: s.requests,
      publicRequests: s.publicRequests,
    )..addListener(_maybeLeave);
    c.start();
  }

  /// Não existe: a lista com "Este seguro já não existe." (o aviso já está
  /// no controlador da lista).
  void _maybeLeave() {
    if (_leaving || c.state != InsuranceDetailState.gone) return;
    _leaving = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) context.go(AppRoutes.clientInsurances);
    });
  }

  @override
  void dispose() {
    _c?.removeListener(_maybeLeave);
    _c?.dispose();
    super.dispose();
  }

  void _toList() => context.go(AppRoutes.clientInsurances);

  void _edit(ClientInsurance ins, {bool focusDate = false}) {
    if (focusDate) InsuranceNavMemory.requestDateFocus(ins.id);
    context.go(AppRoutes.clientEditInsurance(ins.id));
  }

  Future<void> _confirmDelete() async {
    c.clearDeleteError();
    await showConfirmSheet<void>(
      context,
      builder: (ctx) => ListenableBuilder(
        listenable: c,
        builder: (ctx, _) => ConfirmSheet(
          title: InsurancesCopy.deleteTitle,
          message: InsurancesCopy.deleteBody,
          confirmLabel: InsurancesCopy.deleteAction,
          loadingLabel: InsurancesCopy.deleting,
          loading: c.deletePhase == InsuranceDeletePhase.deleting,
          errorMessage: c.deletePhase == InsuranceDeletePhase.failed
              ? InsurancesCopy.deleteFailed
              : null,
          onConfirm: () async {
            final ok = await c.delete();
            if (ok && ctx.mounted) Navigator.of(ctx).pop();
          },
          onCancel: () {
            c.clearDeleteError();
            Navigator.of(ctx).pop();
          },
        ),
      ),
    );
    if (mounted && c.deletePhase == InsuranceDeletePhase.done) _toList();
  }

  @override
  Widget build(BuildContext context) {
    final services = AppScope.of(context);
    final bp = AppBreakpoints.fromContext(context);
    final compact = bp == Breakpoint.compacto;
    return ListenableBuilder(
      listenable: Listenable.merge([c, services.connectivity]),
      builder: (context, _) {
        final ins = c.insurance;
        if (!compact) {
          return InsurancesPage(
            overlay: InsuranceSheet(
              title: ins?.typeName ?? InsurancesCopy.title,
              onClose: _toList,
              body: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: _content(context, bp, inSheet: true),
              ),
              bar: ins != null && c.state == InsuranceDetailState.ready
                  ? _actions(ins)
                  : null,
            ),
          );
        }
        return ClientFrame(
          backLabel: InsurancesCopy.backToInsurances,
          backTo: AppRoutes.clientInsurances,
          child: Padding(
            padding: const EdgeInsets.only(top: PageFrame.contentTop),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                ..._content(context, bp, inSheet: false),
                const SizedBox(height: AppSpace.s48),
              ],
            ),
          ),
        );
      },
    );
  }

  /// "Editar" e "Apagar": par igual (barra da folha, ou no fluxo em
  /// compacto).
  Widget _actions(ClientInsurance ins) {
    final reason = c.canChange ? null : InsurancesCopy.offlineChange;
    // A razão aparece uma só vez, por baixo do par, a toda a largura.
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: SecondaryButton(
                label: InsurancesCopy.editAction,
                expand: true,
                disabledReason: reason,
                showReason: false,
                onPressed: reason != null ? null : () => _edit(ins),
              ),
            ),
            const SizedBox(width: AppSpace.s12),
            Expanded(
              child: SecondaryButton(
                label: InsurancesCopy.deleteAction,
                danger: true,
                expand: true,
                disabledReason: reason,
                showReason: false,
                onPressed: reason != null ? null : _confirmDelete,
              ),
            ),
          ],
        ),
        if (reason != null) ...[
          const SizedBox(height: AppSpace.s8),
          ExcludeSemantics(
            child: Text(
              reason,
              style: AppType.corpoPequeno.copyWith(color: AppColors.tintaMedia),
            ),
          ),
        ],
      ],
    );
  }

  List<Widget> _content(
    BuildContext context,
    Breakpoint bp, {
    required bool inSheet,
  }) {
    switch (c.state) {
      case InsuranceDetailState.loading || InsuranceDetailState.gone:
        return const [SkeletonRows(count: 3)];
      case InsuranceDetailState.error:
        return [
          InlineNotice(
            kind: NoticeKind.erro,
            message: InsurancesCopy.readError,
            actionLabel: InsurancesCopy.retry,
            onAction: c.load,
          ),
        ];
      case InsuranceDetailState.ready:
        break;
    }
    final ins = c.insurance;
    if (ins == null) return const [];
    final before = _before;
    final dateChanged = before != null && before.renewalDate != ins.renewalDate;
    final premiumChanged =
        before != null && before.annualPremiumCents != ins.annualPremiumCents;
    final noteChanged = before != null && before.note != ins.note;
    final created = ins.createdAt;
    final updated = ins.updatedAt;
    final wasChanged =
        created != null &&
        updated != null &&
        updated.difference(created).inMinutes >= 1;
    final reason = c.canChange ? null : InsurancesCopy.offlineChange;

    return [
      if (!inSheet) ...[
        Semantics(
          header: true,
          child: Text(ins.typeName, style: AppType.tituloPara(bp)),
        ),
        const SizedBox(height: AppSpace.s8),
      ],
      Text(
        ins.insurerLabel,
        style: AppType.corpo.copyWith(color: AppColors.tintaMedia),
      ),
      const SizedBox(height: AppSpace.s12),
      Align(
        alignment: AlignmentDirectional.centerStart,
        child: RenewalLine(
          insurance: ins,
          style: AppType.corpo,
          alwaysIcon: true,
        ),
      ),
      if (ins.needsUpdate) ...[
        const SizedBox(height: AppSpace.s24),
        InlineNotice(
          kind: NoticeKind.aviso,
          message: InsurancesCopy.dateUpdateTitle,
          detail: InsurancesCopy.dateUpdateBody,
          actions: SecondaryButton(
            label: InsurancesCopy.updateDate,
            disabledReason: reason,
            onPressed: reason != null
                ? null
                : () => _edit(ins, focusDate: true),
          ),
        ),
      ],
      const SizedBox(height: AppSpace.s24),
      RuledList(
        children: [
          _DataRow(
            label: InsurancesCopy.dataRenewal,
            value: AppDates.date(ins.renewalDate),
            note: InsurancesCopy.dateNote,
            highlight: dateChanged,
          ),
          _DataRow(
            label: InsurancesCopy.dataPremium,
            value: ins.annualPremiumCents == null
                ? InsurancesCopy.notIndicated
                : InsurancesCopy.premium(ins.annualPremiumCents!),
            muted: ins.annualPremiumCents == null,
            highlight: premiumChanged,
          ),
          _DataRow(
            label: InsurancesCopy.dataNote,
            value: ins.note ?? InsurancesCopy.noNote,
            muted: ins.note == null,
            highlight: noteChanged,
          ),
        ],
      ),
      if (created != null) ...[
        const SizedBox(height: AppSpace.s12),
        Text.rich(
          TextSpan(
            children: [
              TextSpan(text: InsurancesCopy.registered(created)),
              if (wasChanged) ...[
                const TextSpan(text: ' · '),
                TextSpan(text: InsurancesCopy.changed(updated)),
              ],
            ],
          ),
          style: AppType.registo.copyWith(color: AppColors.tintaTenue),
        ),
      ],
      if (!inSheet) ...[const SizedBox(height: AppSpace.s24), _actions(ins)],
      const SizedBox(height: AppSpace.s48),
      ..._sameType(context, ins),
    ];
  }

  List<Widget> _sameType(BuildContext context, ClientInsurance ins) {
    final rows = <({DateTime date, Widget row})>[];
    for (final r in c.sameTypeRequests) {
      rows.add((
        date: r.createdAt,
        row: _RequestLine(
          key: ValueKey('pedido-${r.id}'),
          title: InsurancesCopy.requestToOffice(r.officeName),
          status: ClientRequestsCopy.stageName(r.stage),
          date: InsurancesCopy.requestedOn(r.createdAt),
          onTap: () => context.go(AppRoutes.clientRequest(r.id)),
        ),
      ));
    }
    for (final r in c.sameTypePublic) {
      rows.add((
        date: r.publishedAt,
        row: _RequestLine(
          key: ValueKey('publico-${r.id}'),
          title: InsurancesCopy.requestPublicIn(r.districtLabel),
          status: OffersCopy.statusLine(r),
          date: PublicRequestsCopy.publishedOn(r.publishedAt),
          onTap: () => context.go(AppRoutes.clientPublicRequest(r.id)),
        ),
      ));
    }
    rows.sort((a, b) => b.date.compareTo(a.date));
    final publicToo =
        AppScope.of(
          context,
        ).insurances.options?.type(ins.typeCode)?.publicRequest ??
        false;
    return [
      SectionHeader(
        title: InsurancesCopy.sameTypeTitle,
        count: c.sameTypeLoad == SameTypeLoad.ready && rows.isNotEmpty
            ? '${rows.length}'
            : null,
      ),
      const SizedBox(height: AppSpace.s16),
      switch (c.sameTypeLoad) {
        SameTypeLoad.idle ||
        SameTypeLoad.loading => const SkeletonRows(count: 1),
        SameTypeLoad.error => InlineNotice(
          kind: NoticeKind.erro,
          message: InsurancesCopy.sameTypeError,
          actionLabel: InsurancesCopy.retry,
          onAction: c.loadSameType,
        ),
        SameTypeLoad.ready =>
          rows.isEmpty
              ? Text(
                  InsurancesCopy.sameTypeEmpty(ins.typeName),
                  style: AppType.corpo.copyWith(color: AppColors.tintaMedia),
                )
              : RuledList(children: [for (final r in rows) r.row]),
      },
      const SizedBox(height: AppSpace.s24),
      Text(
        publicToo ? InsurancesCopy.neutralBoth : InsurancesCopy.neutralAccess,
        style: AppType.corpoPequeno.copyWith(color: AppColors.tintaMedia),
      ),
      const SizedBox(height: AppSpace.s16),
      Align(
        alignment: AlignmentDirectional.centerStart,
        child: SecondaryButton(
          label: InsurancesCopy.newRequest,
          expand: AppBreakpoints.fromContext(context) == Breakpoint.compacto,
          icon: Icons.arrow_forward,
          onPressed: () => context.go(
            AppRoutes.clientRequestChoiceFor(
              typeCode: ins.typeCode,
              insuranceId: ins.id,
            ),
          ),
        ),
      ),
    ];
  }
}

/// Linha de dados: rótulo de categoria curta | valor (em compacto, o rótulo
/// por cima). [highlight]: mudou agora (desvanece em `realce`).
class _DataRow extends StatelessWidget {
  const _DataRow({
    required this.label,
    required this.value,
    this.note,
    this.muted = false,
    this.highlight = false,
  });

  final String label;
  final String value;
  final String? note;
  final bool muted;
  final bool highlight;

  @override
  Widget build(BuildContext context) {
    final compact = AppBreakpoints.fromContext(context) == Breakpoint.compacto;
    final l = Text(
      label,
      style: AppType.rotulo.copyWith(color: AppColors.tintaMedia),
    );
    final v = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          value,
          style: AppType.corpo.copyWith(
            color: muted ? AppColors.tintaMedia : AppColors.tinta,
          ),
        ),
        if (note != null) ...[
          const SizedBox(height: AppSpace.s4),
          Text(
            note!,
            style: AppType.corpoPequeno.copyWith(color: AppColors.tintaMedia),
          ),
        ],
      ],
    );
    return RuledRow(
      highlight: highlight,
      padding: const EdgeInsets.symmetric(vertical: AppSpace.s12),
      semanticsLabel: '$label. $value${note == null ? '' : '. $note'}',
      child: compact
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                l,
                const SizedBox(height: AppSpace.s4),
                v,
              ],
            )
          : Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width:
                      AppSize.colunaNatureza *
                      MediaQuery.textScalerOf(context).scale(1),
                  child: Padding(
                    padding: const EdgeInsetsDirectional.only(
                      end: AppSpace.s12,
                      top: AppSpace.s4,
                    ),
                    child: l,
                  ),
                ),
                Expanded(child: v),
              ],
            ),
    );
  }
}

/// Um pedido do mesmo tipo: destino, estado e data; abre o ecrã que já
/// existe.
class _RequestLine extends StatelessWidget {
  const _RequestLine({
    super.key,
    required this.title,
    required this.status,
    required this.date,
    required this.onTap,
  });

  final String title;
  final String status;
  final String date;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return RuledRow(
      onTap: onTap,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: AppType.corpoForte),
                const SizedBox(height: AppSpace.s4),
                Text(
                  status,
                  style: AppType.corpoPequeno.copyWith(
                    color: AppColors.tintaMedia,
                  ),
                ),
                const SizedBox(height: AppSpace.s4),
                Text(
                  date,
                  style: AppType.registo.copyWith(color: AppColors.tintaTenue),
                ),
              ],
            ),
          ),
          const SizedBox(width: AppSpace.s16),
          const ExcludeSemantics(
            child: Icon(
              Icons.chevron_right,
              size: AppSize.iconePequeno,
              color: AppColors.tintaMedia,
            ),
          ),
        ],
      ),
    );
  }
}
