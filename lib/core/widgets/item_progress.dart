import 'package:material_ui/material_ui.dart';

import '../design/motion.dart';
import '../design/tokens.dart';

/// Progresso de um pedido (003): um segmento por item, `AppStroke.etapa` de
/// altura, `s4` entre eles; os respondidos a `tinta`, os outros a `regua`.
/// Nunca sozinho: o texto "n de N" está sempre ao lado ou por cima. A largura
/// é a do pai (ou [width]). Os itens cobertos não contam (o N já os exclui).
class ItemProgress extends StatelessWidget {
  const ItemProgress({
    super.key,
    required this.total,
    required this.done,
    this.width,
  });

  final int total;
  final int done;

  /// `colunaEtapa` 200, `larguraFormulario` 400 ou nulo (largura disponível).
  final double? width;

  @override
  Widget build(BuildContext context) {
    if (total <= 0) return const SizedBox.shrink();
    final dur = AppMotion.resolve(context, AppMotion.base);
    final bar = Semantics(
      container: true,
      label: '$done de $total itens respondidos',
      excludeSemantics: true,
      child: Row(
        children: [
          for (var i = 0; i < total; i++) ...[
            if (i > 0) const SizedBox(width: AppSpace.s4),
            Expanded(
              child: AnimatedContainer(
                key: ValueKey('item-progress-$i'),
                duration: dur,
                curve: AppMotion.mudar,
                height: AppStroke.etapa,
                color: i < done ? AppColors.tinta : AppColors.regua,
              ),
            ),
          ],
        ],
      ),
    );
    return width == null ? bar : SizedBox(width: width, child: bar);
  }
}
