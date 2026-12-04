import 'package:material_ui/material_ui.dart';

import '../../../core/design/tokens.dart';
import '../../../core/design/typography.dart';
import '../../../core/widgets/widgets.dart';

/// Grupo "Quem vê / Fica consigo" (006a): ícone `visibility` /
/// `visibility_off` + rótulo com régua e uma frase por linha. É o padrão
/// fixo ao lado de qualquer dado que sai do cliente.
class SeeGroup extends StatelessWidget {
  const SeeGroup({
    super.key,
    required this.icon,
    required this.title,
    required this.lines,
  });

  final IconData icon;
  final String title;
  final List<String> lines;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Semantics(
          header: true,
          child: Row(
            children: [
              ExcludeSemantics(
                child: Icon(
                  icon,
                  size: AppSize.iconePequeno,
                  color: AppColors.tintaMedia,
                ),
              ),
              const SizedBox(width: AppSpace.s8),
              Expanded(
                child: Text(
                  title,
                  style: AppType.rotulo.copyWith(color: AppColors.tintaMedia),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: AppSpace.s8),
        RuledList(
          topRule: true,
          children: [
            for (final l in lines)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: AppSpace.s12),
                child: Text(l, style: AppType.corpo),
              ),
          ],
        ),
      ],
    );
  }
}

/// Linha `visibility_off` com uma frase ("Os escritórios veem só estas
/// respostas. Nunca veem…"), para compacto e médio.
class NeverSeeLine extends StatelessWidget {
  const NeverSeeLine({super.key, required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Padding(
          padding: EdgeInsets.only(top: AppSpace.s4 / 2),
          child: ExcludeSemantics(
            child: Icon(
              Icons.visibility_off,
              size: AppSize.iconePequeno,
              color: AppColors.tintaMedia,
            ),
          ),
        ),
        const SizedBox(width: AppSpace.s8),
        Expanded(
          child: Text(
            text,
            style: AppType.corpoPequeno.copyWith(color: AppColors.tintaMedia),
          ),
        ),
      ],
    );
  }
}

/// A folha à espera do servidor: um skeleton do papel que vai aparecer
/// (`pulsar`, nunca shimmer).
class SummarySheetSkeleton extends StatelessWidget {
  const SummarySheetSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    return LoadingPulse(
      child: Container(
        padding: const EdgeInsets.all(AppSpace.s24),
        decoration: BoxDecoration(
          color: AppColors.folha,
          borderRadius: AppRadius.superficieBorda,
          border: Border.all(color: AppColors.regua, width: AppStroke.fino),
        ),
        child: const Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            LoadingBlock(widthFactor: 0.4, height: AppSpace.s24),
            SizedBox(height: AppSpace.s12),
            LoadingBlock(widthFactor: 0.6, height: AppSpace.s16),
            SizedBox(height: AppSpace.s24),
            LoadingBlock(height: AppSpace.s16),
            SizedBox(height: AppSpace.s16),
            LoadingBlock(height: AppSpace.s16),
            SizedBox(height: AppSpace.s16),
            LoadingBlock(height: AppSpace.s16),
            SizedBox(height: AppSpace.s16),
            LoadingBlock(height: AppSpace.s16),
          ],
        ),
      ),
    );
  }
}
