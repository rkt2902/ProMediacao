import 'package:material_ui/material_ui.dart';

import '../../../core/design/tokens.dart';
import '../../../core/widgets/widgets.dart';

/// Esqueleto de "Responder ao pedido" com a forma da página (03-design.md,
/// matriz de estados): título, duas linhas da cabeça, bloco do progresso e
/// itens com quadrado 24, duas linhas e bloco de controlo. Blocos
/// `esqueleto` a pulsar; nunca shimmer.
class RespondSkeleton extends StatelessWidget {
  const RespondSkeleton({super.key, this.items = 3});

  final int items;

  static const _start = AlignmentDirectional.centerStart;

  @override
  Widget build(BuildContext context) {
    return LoadingPulse(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          const LoadingBlock(
            widthFactor: 0.6,
            height: AppSpace.s32,
            alignment: _start,
          ),
          const SizedBox(height: AppSpace.s12),
          const LoadingBlock(
            widthFactor: 0.45,
            height: AppSpace.s16,
            alignment: _start,
          ),
          const SizedBox(height: AppSpace.s8),
          const LoadingBlock(
            widthFactor: 0.35,
            height: AppSpace.s16,
            alignment: _start,
          ),
          const SizedBox(height: AppSpace.s48),
          const LoadingBlock(
            widthFactor: 0.5,
            height: AppSpace.s24,
            alignment: _start,
          ),
          const SizedBox(height: AppSpace.s12),
          const LoadingBlock(width: AppSize.colunaEtapa, height: AppSpace.s8),
          const SizedBox(height: AppSpace.s32),
          for (var i = 0; i < items; i++) ...[
            if (i > 0) const AppRule(),
            const Padding(
              padding: EdgeInsets.symmetric(vertical: AppSpace.s16),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  LoadingBlock(width: AppSpace.s24, height: AppSpace.s24),
                  SizedBox(width: AppSpace.s12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        LoadingBlock(
                          widthFactor: 0.55,
                          height: AppSpace.s16,
                          alignment: _start,
                        ),
                        SizedBox(height: AppSpace.s8),
                        LoadingBlock(
                          widthFactor: 0.35,
                          height: AppSpace.s16,
                          alignment: _start,
                        ),
                        SizedBox(height: AppSpace.s12),
                        LoadingBlock(height: AppSpace.s48),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}
