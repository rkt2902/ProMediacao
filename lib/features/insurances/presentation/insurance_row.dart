import 'package:material_ui/material_ui.dart';

import '../../../core/design/tokens.dart';
import '../../../core/design/typography.dart';
import '../../../core/format/dates.dart';
import '../../../core/widgets/widgets.dart';
import '../domain/insurance_models.dart';
import 'insurances_copy.dart';
import 'renewal_line.dart';

/// Uma linha da lista "Os meus seguros" (03-design, ecrã 2): toda a linha é
/// o alvo (>= `linhaTabela` 72), réguas finas, sem raio.
///
/// Médio e largo: grelha `1fr | colunaData | seta`. Compacto, ou com a zona
/// de texto abaixo de `textoMinimo` (escala 1.3): tipo, seguradora e, por
/// baixo, a frase e a data. A data nunca se parte (espaços não separáveis).
class InsuranceRow extends StatelessWidget {
  const InsuranceRow({
    super.key,
    required this.insurance,
    required this.onTap,
    this.highlight = false,
  });

  final ClientInsurance insurance;
  final VoidCallback onTap;
  final bool highlight;

  @override
  Widget build(BuildContext context) {
    final i = insurance;
    final compact = AppBreakpoints.fromContext(context) == Breakpoint.compacto;
    final date = Text(
      AppDates.date(i.renewalDate),
      style: AppType.registo.copyWith(color: AppColors.tintaTenue),
    );
    final type = Tooltip(
      message: '${i.typeName}, ${i.insurerLabel}',
      child: Text(
        i.typeName,
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
        style: AppType.corpoForte,
      ),
    );
    final insurer = Text(
      i.insurerLabel,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: AppType.corpo.copyWith(color: AppColors.tintaMedia),
    );
    final chevron = const ExcludeSemantics(
      child: Icon(
        Icons.chevron_right,
        size: AppSize.iconePequeno,
        color: AppColors.tintaMedia,
      ),
    );

    return RuledRow(
      highlight: highlight,
      onTap: onTap,
      semanticsLabel: InsurancesCopy.rowSpoken(i),
      padding: const EdgeInsets.symmetric(vertical: AppSpace.s16),
      child: ConstrainedBox(
        constraints: const BoxConstraints(
          minHeight: AppSize.linhaTabela - 2 * AppSpace.s16,
        ),
        child: LayoutBuilder(
          builder: (context, c) {
            final side =
                !compact &&
                c.maxWidth -
                        AppSize.colunaData -
                        AppSize.iconePequeno -
                        2 * AppSpace.s16 >=
                    AppSize.textoMinimo;
            if (side) {
              return Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [type, insurer],
                    ),
                  ),
                  const SizedBox(width: AppSpace.s16),
                  SizedBox(
                    width: AppSize.colunaData,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        RenewalLine(insurance: i),
                        const SizedBox(height: AppSpace.s4),
                        date,
                      ],
                    ),
                  ),
                  const SizedBox(width: AppSpace.s16),
                  chevron,
                ],
              );
            }
            return Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      type,
                      insurer,
                      const SizedBox(height: AppSpace.s8),
                      Wrap(
                        spacing: AppSpace.s12,
                        runSpacing: AppSpace.s4,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          RenewalLine(insurance: i),
                          date,
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: AppSpace.s16),
                chevron,
              ],
            );
          },
        ),
      ),
    );
  }
}
