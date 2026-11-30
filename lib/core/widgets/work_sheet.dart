import 'package:flutter/rendering.dart' show OverflowBoxFit;
import 'package:material_ui/material_ui.dart';

import '../design/tokens.dart';

/// Folha de trabalho (hierarquia e separação): onde o utilizador preenche ou
/// decide. `folha`, régua `fino`, raio `superficie`, sem sombra, padding
/// `s24`. Em compacto sangra até às bordas do ecrã (sem raio nem contorno
/// lateral) e o conteúdo mantém a largura da coluna.
class WorkSheet extends StatelessWidget {
  const WorkSheet({super.key, required this.child, this.vertical});

  final Widget child;

  /// Padding vertical (por defeito `s24` em médio/largo e `s16` em compacto).
  final double? vertical;

  @override
  Widget build(BuildContext context) {
    final bp = AppBreakpoints.fromContext(context);
    if (bp != Breakpoint.compacto) {
      return Container(
        padding: EdgeInsets.symmetric(
          horizontal: AppSpace.s24,
          vertical: vertical ?? AppSpace.s24,
        ),
        decoration: BoxDecoration(
          color: AppColors.folha,
          borderRadius: AppRadius.superficieBorda,
          border: Border.all(color: AppColors.regua, width: AppStroke.fino),
        ),
        child: child,
      );
    }
    final margin = AppBreakpoints.margin(bp);
    return LayoutBuilder(
      builder: (context, box) => OverflowBox(
        fit: OverflowBoxFit.deferToChild,
        minWidth: box.maxWidth + 2 * margin,
        maxWidth: box.maxWidth + 2 * margin,
        child: Container(
          padding: EdgeInsets.symmetric(
            horizontal: margin,
            vertical: vertical ?? AppSpace.s16,
          ),
          decoration: const BoxDecoration(
            color: AppColors.folha,
            border: Border.symmetric(
              horizontal: BorderSide(
                color: AppColors.regua,
                width: AppStroke.fino,
              ),
            ),
          ),
          child: child,
        ),
      ),
    );
  }
}
