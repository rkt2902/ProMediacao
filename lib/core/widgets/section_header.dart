import 'package:material_ui/material_ui.dart';

import '../design/tokens.dart';
import '../design/typography.dart';

/// Cabeça de secção (hierarquia e separação, nível 3): régua de secção
/// `AppStroke.seccao` a `tinta` à largura da coluna, título `subtitulo` a
/// `s16` dela e a contagem em `registo` ao lado. O conteúdo vem a `s24`
/// (quem usa acrescenta o espaço); `s48` antes da régua fica a cargo de quem
/// a coloca.
class SectionHeader extends StatelessWidget {
  const SectionHeader({super.key, required this.title, this.count});

  final String title;

  /// "2", "4 documentos · 2 dados"...
  final String? count;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(height: AppStroke.seccao, color: AppColors.tinta),
        const SizedBox(height: AppSpace.s16),
        Wrap(
          spacing: AppSpace.s12,
          runSpacing: AppSpace.s4,
          crossAxisAlignment: WrapCrossAlignment.end,
          children: [
            Semantics(
              header: true,
              child: Text(title, style: AppType.subtitulo),
            ),
            if (count != null)
              Text(
                count!,
                style: AppType.registo.copyWith(color: AppColors.tintaMedia),
              ),
          ],
        ),
      ],
    );
  }
}
