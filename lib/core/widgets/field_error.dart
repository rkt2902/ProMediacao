import 'package:material_ui/material_ui.dart';

import '../design/tokens.dart';
import '../design/typography.dart';

/// Frase de erro de um campo: `error_outline` pequeno e texto
/// `corpoPequeno` a 600 em `erro`, anunciada pelo leitor de ecrã.
/// O espaço por cima fica a cargo de quem a usa (`s8`).
class FieldError extends StatelessWidget {
  const FieldError(this.text, {super.key, this.container = false});

  final String text;

  /// Isola a frase como nó próprio na árvore de semântica.
  final bool container;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      liveRegion: true,
      container: container,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const ExcludeSemantics(
            child: Icon(
              Icons.error_outline,
              size: AppSize.iconePequeno,
              color: AppColors.erro,
            ),
          ),
          const SizedBox(width: AppSpace.s8),
          Expanded(
            child: Text(
              text,
              style: AppType.corpoPequeno.copyWith(
                fontWeight: FontWeight.w600,
                color: AppColors.erro,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
