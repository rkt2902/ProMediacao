import 'package:material_ui/material_ui.dart';

import '../design/tokens.dart';

/// Caixa de contorno tracejado `reguaForte` 1: marca o lugar vazio onde a
/// folha vai aparecer (única exceção ao contorno contínuo).
class DashedBox extends StatelessWidget {
  const DashedBox({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      painter: _DashedPainter(),
      child: Padding(padding: const EdgeInsets.all(AppSpace.s24), child: child),
    );
  }
}

class _DashedPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = AppColors.reguaForte
      ..style = PaintingStyle.stroke
      ..strokeWidth = AppStroke.fino;
    final path = Path()
      ..addRRect(
        RRect.fromRectAndRadius(
          Offset.zero & size,
          const Radius.circular(AppRadius.superficie),
        ),
      );
    const dash = AppSpace.s8;
    const gap = AppSpace.s4;
    for (final metric in path.computeMetrics()) {
      var d = 0.0;
      while (d < metric.length) {
        canvas.drawPath(
          metric.extractPath(d, (d + dash).clamp(0, metric.length)),
          paint,
        );
        d += dash + gap;
      }
    }
  }

  @override
  bool shouldRepaint(_DashedPainter old) => false;
}
