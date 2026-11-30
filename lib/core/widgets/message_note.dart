import 'package:material_ui/material_ui.dart';

import '../design/tokens.dart';
import '../design/typography.dart';

/// Mensagem de uma pessoa (hierarquia e separação, nível 2): fundo `folha`,
/// barra à esquerda de `AppStroke.etapa` a `cartolina`, rótulo e data em
/// `registo`, texto em `corpo`. É a voz do escritório: nunca leva ícone.
class MessageNote extends StatelessWidget {
  const MessageNote({
    super.key,
    required this.label,
    required this.text,
    this.dateLabel,
  });

  final String label;
  final String text;

  /// Data já formatada ("27 nov 2026, 10:14").
  final String? dateLabel;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      container: true,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(AppSpace.s16),
        decoration: const BoxDecoration(
          color: AppColors.folha,
          border: Border(
            left: BorderSide(
              color: AppColors.cartolina,
              width: AppStroke.etapa,
            ),
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(
              spacing: AppSpace.s12,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(
                  label,
                  style: AppType.rotulo.copyWith(color: AppColors.tintaMedia),
                ),
                if (dateLabel != null)
                  Text(
                    dateLabel!,
                    style: AppType.registo.copyWith(
                      color: AppColors.tintaMedia,
                    ),
                  ),
              ],
            ),
            const SizedBox(height: AppSpace.s8),
            SelectableText(text, style: AppType.corpo),
          ],
        ),
      ),
    );
  }
}
