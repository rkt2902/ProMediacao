import 'package:material_ui/material_ui.dart';

import '../design/tokens.dart';
import '../design/typography.dart';

/// Motivo do pedido de novo (004a): variante da `MessageNote` para dentro de
/// uma `WorkSheet`. Fundo `papel`, barra à esquerda `cartolina`; é a voz do
/// mediador (sem ícone). Rótulo e data em `registo`.
class ReasonNote extends StatelessWidget {
  const ReasonNote({
    super.key,
    required this.label,
    required this.text,
    this.dateLabel,
  });

  /// "Motivo de Ana Martins" / "O seu motivo".
  final String label;
  final String text;
  final String? dateLabel;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      container: true,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(AppSpace.s12),
        decoration: const BoxDecoration(
          color: AppColors.papel,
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
            const SizedBox(height: AppSpace.s4),
            SelectableText(text, style: AppType.corpo),
          ],
        ),
      ),
    );
  }
}
