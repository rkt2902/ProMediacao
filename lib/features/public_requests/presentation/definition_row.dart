import 'package:material_ui/material_ui.dart';

import '../../../core/design/tokens.dart';
import '../../../core/design/typography.dart';

/// Linha de definição rótulo | texto (`colunaNatureza` + resto; em compacto
/// o rótulo fica por cima). Sem réguas: vai dentro de uma `RuledList`.
class DefinitionRow extends StatelessWidget {
  const DefinitionRow({super.key, required this.label, required this.text});

  final String label;
  final String text;

  @override
  Widget build(BuildContext context) {
    final compact = AppBreakpoints.fromContext(context) == Breakpoint.compacto;
    final l = Text(
      label,
      style: AppType.rotulo.copyWith(color: AppColors.tintaMedia),
    );
    final t = Text(text, style: AppType.corpo);
    return Semantics(
      container: true,
      label: '$label. $text',
      excludeSemantics: true,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: AppSpace.s12),
        child: compact
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisSize: MainAxisSize.min,
                children: [
                  l,
                  const SizedBox(height: AppSpace.s4),
                  t,
                ],
              )
            : Row(
                crossAxisAlignment: CrossAxisAlignment.baseline,
                textBaseline: TextBaseline.alphabetic,
                children: [
                  SizedBox(
                    width: AppSize.colunaNatureza,
                    child: Padding(
                      padding: const EdgeInsetsDirectional.only(
                        end: AppSpace.s12,
                      ),
                      child: l,
                    ),
                  ),
                  Expanded(child: t),
                ],
              ),
      ),
    );
  }
}
