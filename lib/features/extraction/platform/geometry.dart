// Geometria das vistas do OCR: a imagem (reduzida) é rodada à volta do centro,
// escalada e, no cliente, recortada na faixa de baixo (web/extraction/imaging.js,
// `view`). As caixas do OCR vêm em px da vista; o motor de regras recebe-as em
// fração da vista direita completa, e a ficha guarda-as em fração do original.

import 'dart:math' as math;

import '../rules/rules.dart';

class ViewGeometry {
  const ViewGeometry({
    required this.srcWidth,
    required this.srcHeight,
    required this.angle,
    required this.scale,
    required this.outWidth,
    required this.outHeight,
    this.top = 0,
    int? height,
  }) : height = height ?? outHeight;

  /// Tamanho da imagem rodada (a reduzida, cujas frações são as do original).
  final int srcWidth;
  final int srcHeight;

  /// Graus, no sentido do `rotate` do canvas (horário no ecrã).
  final double angle;
  final double scale;

  /// Tamanho da vista rodada completa, já escalada.
  final int outWidth;
  final int outHeight;

  /// Recorte: primeira linha e altura, em px da vista rodada.
  final int top;
  final int height;

  /// Caixa em px do recorte -> fração da vista direita completa.
  BoxRect toUpright(double x0, double y0, double x1, double y1) {
    final w = outWidth.toDouble();
    final h = outHeight.toDouble();
    return BoxRect(
      (x0 / w).clamp(0.0, 1.0),
      ((y0 + top) / h).clamp(0.0, 1.0),
      ((x1 - x0) / w).clamp(0.0, 1.0),
      ((y1 - y0) / h).clamp(0.0, 1.0),
    );
  }

  /// Fração da vista direita -> fração do original (caixa envolvente dos
  /// quatro cantos rodados de volta).
  BoxRect toSource(BoxRect b) {
    final a = angle * math.pi / 180;
    final c = math.cos(a);
    final s = math.sin(a);
    final cxOut = outWidth / 2;
    final cyOut = outHeight / 2;
    final cxSrc = srcWidth / 2;
    final cySrc = srcHeight / 2;
    var minX = double.infinity, minY = double.infinity;
    var maxX = -double.infinity, maxY = -double.infinity;
    for (final (fx, fy) in [
      (b.x, b.y),
      (b.right, b.y),
      (b.x, b.bottom),
      (b.right, b.bottom),
    ]) {
      final qx = (fx * outWidth - cxOut) / scale;
      final qy = (fy * outHeight - cyOut) / scale;
      // inversa de q = R(a)·p: p = R(-a)·q
      final px = cxSrc + c * qx + s * qy;
      final py = cySrc - s * qx + c * qy;
      minX = math.min(minX, px);
      maxX = math.max(maxX, px);
      minY = math.min(minY, py);
      maxY = math.max(maxY, py);
    }
    final x0 = (minX / srcWidth).clamp(0.0, 1.0);
    final y0 = (minY / srcHeight).clamp(0.0, 1.0);
    final x1 = (maxX / srcWidth).clamp(0.0, 1.0);
    final y1 = (maxY / srcHeight).clamp(0.0, 1.0);
    return BoxRect(x0, y0, x1 - x0, y1 - y0);
  }
}

/// Ângulo para endireitar, a partir da estimativa de orientação: 90° se o
/// texto está na vertical, e a inclinação ao contrário (só acima de 0,3°).
double uprightAngle({required bool rot90, required double skew}) =>
    (rot90 ? 90.0 : 0.0) + (skew.abs() > 0.3 ? -skew : 0.0);

/// Normaliza para ]-180, 180].
double normalizeAngle(double a) {
  var r = a % 360;
  if (r > 180) r -= 360;
  if (r <= -180) r += 360;
  return r;
}
