import 'package:material_ui/material_ui.dart';

import '../../../core/design/tokens.dart';

/// Linha de pedido com ação: em médio e largo o texto à esquerda e a ação
/// à direita, no topo; em compacto (ou se o texto ficar abaixo de
/// `textoMinimo`) a ação desce para baixo do texto, a toda a largura.
/// Sem réguas próprias: vai dentro de uma `RuledList`.
class RequestActionRow extends StatelessWidget {
  const RequestActionRow({
    super.key,
    required this.text,
    required this.button,
  });

  final Widget text;

  /// A ação; recebe `true` quando tem de ocupar a largura toda.
  final Widget Function(bool expand) button;

  @override
  Widget build(BuildContext context) {
    final compact = AppBreakpoints.fromContext(context) == Breakpoint.compacto;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpace.s16),
      child: LayoutBuilder(
        builder: (context, c) {
          final sideBySide =
              !compact &&
              c.maxWidth - AppSize.colunaAcao - AppSpace.s24 >=
                  AppSize.textoMinimo;
          if (!sideBySide) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                text,
                const SizedBox(height: AppSpace.s16),
                button(true),
              ],
            );
          }
          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: text),
              const SizedBox(width: AppSpace.s24),
              button(false),
            ],
          );
        },
      ),
    );
  }
}
