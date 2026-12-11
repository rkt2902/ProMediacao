import 'package:material_ui/material_ui.dart';

import '../../../core/design/tokens.dart';
import '../../../core/design/typography.dart';
import '../../../core/widgets/widgets.dart';
import '../../requests/application/office_stats_controller.dart';
import '../../requests/domain/office_stats_models.dart';
import 'stats_copy.dart';

/// Grupo "Números do escritório" dentro de "As minhas ofertas" (006c, ecrã
/// 19): a faixa em funil (dadas, escolhidas, confirmadas, acima do máximo) e
/// o tempo mediano, o período e as notas de apoio. Só contagens do
/// escritório; nunca percentagens na faixa nem cor nos números.
class OfficeStatsGroup extends StatelessWidget {
  const OfficeStatsGroup({super.key, required this.controller});

  final OfficeStatsController controller;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) => _build(context),
    );
  }

  Widget _build(BuildContext context) {
    final c = controller;
    final online = c.online;
    final muted = AppType.corpoPequeno.copyWith(color: AppColors.tintaMedia);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        GroupHeader(
          title: MediatorStatsCopy.groupTitle,
          trailing: !online && c.loadedAt != null
              ? _OfflineStamp(at: c.loadedAt!)
              : null,
        ),
        const SizedBox(height: AppSpace.s16),
        _period(context, online),
        const SizedBox(height: AppSpace.s16),
        if (c.load == OfficeStatsLoad.error)
          InlineNotice(
            kind: NoticeKind.erro,
            message: MediatorStatsCopy.statsError,
            actionLabel: MediatorStatsCopy.retry,
            onAction: online ? c.reload : null,
          )
        else ...[
          StatCountStrip(
            loading: c.load == OfficeStatsLoad.loading && c.stats == null,
            cells: _cells(c.stats),
          ),
          const SizedBox(height: AppSpace.s12),
          if (c.stats != null) ..._notes(c.stats!, muted),
        ],
      ],
    );
  }

  Widget _period(BuildContext context, bool online) {
    final c = controller;
    final compact = AppBreakpoints.fromContext(context) == Breakpoint.compacto;
    final field = ChoiceField(
      label: MediatorStatsCopy.periodLabel,
      options: [
        for (final p in StatsPeriod.values)
          ChoiceOption(value: p.code, label: p.label),
      ],
      value: c.period.code,
      enabled: c.canChangePeriod,
      helperText: online ? null : MediatorStatsCopy.periodOffline,
      helperBelow: true,
      onChanged: (v) => c.setPeriod(
        StatsPeriod.values.firstWhere(
          (p) => p.code == v,
          orElse: () => StatsPeriod.days30,
        ),
      ),
    );
    final s = c.stats;
    final range = c.load == OfficeStatsLoad.ready && s != null
        ? Text(
            MediatorStatsCopy.range(s.since, s.until),
            style: AppType.registo.copyWith(color: AppColors.tintaMedia),
          )
        : null;
    if (compact) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          field,
          if (range != null) ...[const SizedBox(height: AppSpace.s8), range],
        ],
      );
    }
    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        SizedBox(width: AppSize.colunaData, child: field),
        if (range != null) ...[
          const SizedBox(width: AppSpace.s16),
          Padding(
            padding: const EdgeInsets.only(bottom: AppSpace.s16),
            child: range,
          ),
        ],
      ],
    );
  }

  List<StatCell> _cells(OfficeStats? s) {
    final median = formatMedian(s?.medianOfferSeconds);
    return [
      StatCell(
        label: MediatorStatsCopy.labelOffers,
        value: s?.offers.toString(),
      ),
      StatCell(
        label: MediatorStatsCopy.labelChosen,
        value: s?.chosen.toString(),
        support: s == null ? null : MediatorStatsCopy.ofGiven(s.offers),
      ),
      StatCell(
        label: MediatorStatsCopy.labelConfirmed,
        value: s?.confirmed.toString(),
        support: s == null ? null : MediatorStatsCopy.ofChosen(s.chosen),
      ),
      StatCell(
        label: MediatorStatsCopy.labelAbove,
        value: s?.confirmedAbove.toString(),
        support: s == null ? null : MediatorStatsCopy.ofConfirmed(s.confirmed),
      ),
      StatCell(
        label: MediatorStatsCopy.labelMedian,
        value: median?.value,
        unit: median?.unit,
        support: s == null
            ? null
            : (median != null
                  ? MediatorStatsCopy.medianSupport
                  : (s.offers == 0
                        ? MediatorStatsCopy.medianNoOffers
                        : MediatorStatsCopy.medianNoData)),
        semanticsLabel: median == null
            ? null
            : 'Tempo mediano ${median.value} ${median.unit}, '
                  '${MediatorStatsCopy.medianSupport}',
      ),
    ];
  }

  List<Widget> _notes(OfficeStats s, TextStyle style) {
    final first = s.offers > 0 && s.fewData
        ? MediatorStatsCopy.fewData(s.offers)
        : MediatorStatsCopy.countsNote;
    return [
      for (final (i, t) in [first, MediatorStatsCopy.rule30].indexed) ...[
        if (i > 0) const SizedBox(height: AppSpace.s8),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: AppSize.larguraLeitura),
            child: Text(t, style: style),
          ),
        ),
      ],
    ];
  }
}

/// A nota da regra dos 30%, para o estado "nunca deu ofertas".
class StatsRuleNote extends StatelessWidget {
  const StatsRuleNote({super.key});

  @override
  Widget build(BuildContext context) => Align(
    alignment: AlignmentDirectional.centerStart,
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: AppSize.larguraLeitura),
      child: Text(
        MediatorStatsCopy.rule30,
        style: AppType.corpoPequeno.copyWith(color: AppColors.tintaMedia),
      ),
    ),
  );
}

/// Título de grupo (nível 4): `rotulo` `tintaMedia` e régua `fino` por baixo.
class GroupHeader extends StatelessWidget {
  const GroupHeader({super.key, required this.title, this.trailing});

  final String title;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: AppSpace.s16,
          children: [
            Semantics(
              header: true,
              child: Text(
                title,
                style: AppType.rotulo.copyWith(color: AppColors.tintaMedia),
              ),
            ),
            ?trailing,
          ],
        ),
        const SizedBox(height: AppSpace.s8),
        const AppRule(),
      ],
    );
  }
}

class _OfflineStamp extends StatelessWidget {
  const _OfflineStamp({required this.at});

  final DateTime at;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      const Icon(
        Icons.cloud_off,
        size: AppSize.iconePequeno,
        color: AppColors.tintaTenue,
      ),
      const SizedBox(width: AppSpace.s4),
      Text(
        MediatorStatsCopy.statsAsOf(at),
        style: AppType.registo.copyWith(color: AppColors.tintaMedia),
      ),
    ],
  );
}
