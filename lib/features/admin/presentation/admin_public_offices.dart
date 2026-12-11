import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../../core/design/tokens.dart';
import '../../../core/design/typography.dart';
import '../../../core/widgets/widgets.dart';
import '../../requests/domain/office_stats_models.dart';
import '../application/admin_public_controller.dart';
import '../domain/admin_public_models.dart';
import 'admin_public_copy.dart';

/// Tabela de escritórios aderentes (006c, ecrã 21): nome, contagens do
/// período, mediana e estado com a ação "Suspender" / "Reativar". Largo: 6
/// colunas com números à direita; médio e compacto: Escritório | Pedidos
/// públicos, e as contagens numa lista 2 x 2 dentro da linha. Nomes a
/// quebrar em 2 ou 3 linhas, nunca reticências.
class AdminOfficesTable extends StatelessWidget {
  const AdminOfficesTable({
    super.key,
    required this.controller,
    required this.rowKeys,
    required this.onAction,
  });

  final AdminPublicController controller;

  /// Âncora "Ver o escritório" (uma chave por escritório).
  final Map<String, GlobalKey> rowKeys;

  /// Abre a confirmação de suspender (true) ou reativar (false).
  final void Function(PublicOfficeRow office, bool suspend) onAction;

  @override
  Widget build(BuildContext context) {
    final c = controller;
    final bp = AppBreakpoints.fromContext(context);
    final scale = math.max(1.0, MediaQuery.textScalerOf(context).scale(1));
    return LayoutBuilder(
      builder: (context, box) {
        final fixed =
            (4 * AppSize.colunaNatureza + AppSize.colunaAcao) * scale +
            5 * AppSpace.s16;
        final wide =
            bp == Breakpoint.largo &&
            box.maxWidth - fixed >= AppSize.textoMinimo;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            if (wide) _Header(scale: scale),
            RuledList(
              children: [
                for (final o in c.offices)
                  KeyedSubtree(
                    key: rowKeys.putIfAbsent(o.officeId, GlobalKey.new),
                    child: RuledRow(
                      key: ValueKey(o.officeId),
                      highlight: o.officeId == c.highlightId,
                      padding: const EdgeInsets.symmetric(
                        vertical: AppSpace.s16,
                      ),
                      child: wide
                          ? _WideRow(
                              office: o,
                              scale: scale,
                              online: c.isOnline,
                              onAction: onAction,
                            )
                          : _StackedRow(
                              office: o,
                              online: c.isOnline,
                              onAction: onAction,
                            ),
                    ),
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
  const _Header({required this.scale});

  final double scale;

  @override
  Widget build(BuildContext context) {
    final style = AppType.rotulo.copyWith(color: AppColors.tintaMedia);
    const gap = SizedBox(width: AppSpace.s16);
    Widget num(String t) => SizedBox(
      width: AppSize.colunaNatureza * scale,
      child: Text(t, style: style, textAlign: TextAlign.end),
    );
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpace.s12),
      child: Row(
        children: [
          Expanded(child: Text(AdminPublicCopy.colOffice, style: style)),
          gap,
          num(AdminPublicCopy.colOffers),
          gap,
          num(AdminPublicCopy.colChosen),
          gap,
          num(AdminPublicCopy.colAbove),
          gap,
          num(AdminPublicCopy.colMedian),
          gap,
          SizedBox(
            width: AppSize.colunaAcao * scale,
            child: Text(AdminPublicCopy.colState, style: style),
          ),
        ],
      ),
    );
  }
}

String _median(PublicOfficeRow o) {
  final m = formatMedian(o.medianOfferSeconds);
  return m == null ? AdminPublicCopy.noValue : '${m.value} ${m.unit}';
}

class _WideRow extends StatelessWidget {
  const _WideRow({
    required this.office,
    required this.scale,
    required this.online,
    required this.onAction,
  });

  final PublicOfficeRow office;
  final double scale;
  final bool online;
  final void Function(PublicOfficeRow, bool) onAction;

  @override
  Widget build(BuildContext context) {
    final o = office;
    const gap = SizedBox(width: AppSpace.s16);
    Widget num(String t, {String? spoken}) => SizedBox(
      width: AppSize.colunaNatureza * scale,
      child: Semantics(
        label: spoken ?? t,
        excludeSemantics: true,
        child: Text(
          t,
          textAlign: TextAlign.end,
          style: AppType.corpo.copyWith(
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
      ),
    );
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(child: OfficeIdentity(office: o)),
        gap,
        num('${o.offers}', spoken: '${o.offers} ofertas'),
        gap,
        num('${o.chosen}', spoken: '${o.chosen} escolhidas'),
        gap,
        num(
          AdminPublicCopy.aboveOf(o.confirmedAbove, o.confirmed),
          spoken: AdminPublicCopy.aboveOfSpoken(o.confirmedAbove, o.confirmed),
        ),
        gap,
        num(
          _median(o),
          spoken: o.medianOfferSeconds == null
              ? 'mediana sem valor'
              : 'mediana ${_median(o)}',
        ),
        gap,
        SizedBox(
          width: AppSize.colunaAcao * scale,
          child: OfficeState(office: o, online: online, onAction: onAction),
        ),
      ],
    );
  }
}

class _StackedRow extends StatelessWidget {
  const _StackedRow({
    required this.office,
    required this.online,
    required this.onAction,
  });

  final PublicOfficeRow office;
  final bool online;
  final void Function(PublicOfficeRow, bool) onAction;

  @override
  Widget build(BuildContext context) {
    final o = office;
    Widget def(String label, String value, {String? spoken}) => Semantics(
      container: true,
      label: '$label: ${spoken ?? value}',
      excludeSemantics: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            label,
            style: AppType.rotulo.copyWith(color: AppColors.tintaMedia),
          ),
          Text(value, style: AppType.corpo),
        ],
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        OfficeIdentity(office: o),
        const SizedBox(height: AppSpace.s12),
        Wrap(
          spacing: AppSpace.s24,
          runSpacing: AppSpace.s12,
          children: [
            SizedBox(
              width: 140,
              child: def(AdminPublicCopy.colOffers, '${o.offers}'),
            ),
            SizedBox(
              width: 140,
              child: def(AdminPublicCopy.colChosen, '${o.chosen}'),
            ),
            SizedBox(
              width: 140,
              child: def(
                AdminPublicCopy.colAboveFull,
                AdminPublicCopy.aboveOf(o.confirmedAbove, o.confirmed),
                spoken: AdminPublicCopy.aboveOfSpoken(
                  o.confirmedAbove,
                  o.confirmed,
                ),
              ),
            ),
            SizedBox(
              width: 140,
              child: def(AdminPublicCopy.colMedianFull, _median(o)),
            ),
          ],
        ),
        const SizedBox(height: AppSpace.s12),
        OfficeState(office: o, online: online, onAction: onAction),
      ],
    );
  }
}

/// Nome (quebra, nunca corta), distrito e n.º ASF, âmbito e a marca
/// "Assinalado" (texto a `tinta`; a cor só no ícone).
class OfficeIdentity extends StatelessWidget {
  const OfficeIdentity({super.key, required this.office});

  final PublicOfficeRow office;

  @override
  Widget build(BuildContext context) {
    final o = office;
    final meta = AdminPublicCopy.officeMeta(o.districtLabel, o.asfNumber);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(o.name, style: AppType.corpoForte),
        if (meta.isNotEmpty) ...[
          const SizedBox(height: AppSpace.s4),
          Text(
            meta,
            style: AppType.registo.copyWith(color: AppColors.tintaMedia),
          ),
        ],
        const SizedBox(height: AppSpace.s4),
        Text(
          AdminPublicCopy.officeScope(o.typeCodes, o.districts.length),
          style: AppType.corpoPequeno.copyWith(color: AppColors.tintaMedia),
        ),
        if (o.flagged && !o.suspended) ...[
          const SizedBox(height: AppSpace.s8),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Padding(
                padding: EdgeInsets.only(top: 1),
                child: Icon(
                  Icons.warning_amber,
                  size: AppSize.iconePequeno,
                  color: AppColors.estadoPendente,
                ),
              ),
              const SizedBox(width: AppSpace.s8),
              Expanded(
                child: Text.rich(
                  TextSpan(
                    children: [
                      TextSpan(
                        text: '${AdminPublicCopy.flagged} ',
                        style: AppType.corpoPequeno.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      TextSpan(
                        text: AdminPublicCopy.flaggedLine(
                          o.confirmedAboveAll,
                          o.confirmedAll,
                          o.aboveMaxPctAll,
                        ),
                        style: AppType.corpoPequeno,
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ],
      ],
    );
  }
}

/// "Ligado" / "Desligado" / carimbo "Suspenso", desde quando, e a ação.
class OfficeState extends StatelessWidget {
  const OfficeState({
    super.key,
    required this.office,
    required this.online,
    required this.onAction,
  });

  final PublicOfficeRow office;
  final bool online;
  final void Function(PublicOfficeRow, bool) onAction;

  @override
  Widget build(BuildContext context) {
    final o = office;
    final since = o.suspended ? o.suspendedAt : o.stateSince;
    final suspendedAt = o.suspendedAt;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (o.suspended)
          const StatusStamp(status: StampStatus.suspenso)
        else
          Text(
            o.enabled ? AdminPublicCopy.stateOn : AdminPublicCopy.stateOff,
            style: AppType.corpoForte,
          ),
        if (since != null)
          Padding(
            padding: const EdgeInsets.only(top: AppSpace.s4),
            child: Text(
              o.suspended
                  ? AdminPublicCopy.on(suspendedAt ?? since)
                  : AdminPublicCopy.since(since),
              style: AppType.registo.copyWith(color: AppColors.tintaMedia),
            ),
          ),
        TextAction(
          label: o.suspended
              ? AdminPublicCopy.reactivate
              : AdminPublicCopy.suspend,
          semanticsLabel: o.suspended
              ? AdminPublicCopy.reactivateFor(o.name)
              : AdminPublicCopy.suspendFor(o.name),
          onPressed: online ? () => onAction(o, !o.suspended) : null,
        ),
      ],
    );
  }
}
