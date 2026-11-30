import 'package:material_ui/material_ui.dart';

import '../design/tokens.dart';
import '../design/typography.dart';

/// Cabeça de secção (hierarquia e separação, nível 3): régua de secção
/// `AppStroke.seccao` a `tinta` à largura da coluna, título `subtitulo` a
/// `s16` dela e a contagem em `registo` ao lado. O conteúdo vem a `s24`
/// (quem usa acrescenta o espaço); `s48` antes da régua fica a cargo de quem
/// a coloca.
///
/// `number` põe o número de passo à esquerda do título; `action` põe uma ação
/// à direita da linha do título (em compacto, por baixo dele a `s16`).
class SectionHeader extends StatelessWidget {
  const SectionHeader({
    super.key,
    required this.title,
    this.count,
    this.number,
    this.action,
  });

  final String title;

  /// "2", "4 documentos · 2 dados"...
  final String? count;

  /// Número do passo ("1", "2"...), à esquerda do título.
  final int? number;

  /// Ação à direita do título (ex.: "Criar escritório").
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final compact = AppBreakpoints.fromContext(context) == Breakpoint.compacto;

    final titleLine = Wrap(
      spacing: AppSpace.s12,
      runSpacing: AppSpace.s4,
      crossAxisAlignment: WrapCrossAlignment.end,
      children: [
        Semantics(
          header: true,
          label: number == null ? null : '$number, $title',
          excludeSemantics: number != null,
          child: Text(title, style: AppType.subtitulo),
        ),
        if (count != null)
          Text(
            count!,
            style: AppType.registo.copyWith(color: AppColors.tintaMedia),
          ),
      ],
    );

    Widget line = titleLine;
    if (number != null) {
      line = Row(
        crossAxisAlignment: CrossAxisAlignment.baseline,
        textBaseline: TextBaseline.alphabetic,
        children: [
          ExcludeSemantics(
            child: SizedBox(
              width: AppSpace.s16 + AppSpace.s12,
              child: Text(
                '$number',
                style: AppType.subtitulo.copyWith(color: AppColors.tintaTenue),
              ),
            ),
          ),
          Expanded(child: titleLine),
        ],
      );
    }

    if (action != null) {
      line = compact
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                line,
                const SizedBox(height: AppSpace.s16),
                action!,
              ],
            )
          : Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Expanded(child: line),
                const SizedBox(width: AppSpace.s16),
                action!,
              ],
            );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(height: AppStroke.seccao, color: AppColors.tinta),
        const SizedBox(height: AppSpace.s16),
        line,
      ],
    );
  }
}
