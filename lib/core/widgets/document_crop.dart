import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import '../design/tokens.dart';
import '../design/typography.dart';
import 'app_buttons.dart';

/// Imagem de um documento em memória (bytes de uma foto ou JPEG de uma página
/// de PDF) com as dimensões e as voltas de 90 graus para ficar direita.
/// Nada disto é guardado: vive só enquanto o ecrã está aberto (4.22).
class DocumentBitmap {
  const DocumentBitmap({
    required this.bytes,
    required this.width,
    required this.height,
    this.quarterTurns = 0,
  });

  final Uint8List bytes;

  /// Dimensões da imagem como está nos bytes.
  final int width;
  final int height;

  /// Voltas de 90 graus no sentido horário para ficar direita.
  final int quarterTurns;

  bool get _swap => quarterTurns.isOdd;

  /// Dimensões depois de a endireitar (as da caixa do campo).
  double get uprightWidth => (_swap ? height : width).toDouble();
  double get uprightHeight => (_swap ? width : height).toDouble();

  /// Graus (da leitura) em voltas de 90.
  static int turnsFor(double degrees) => (((degrees / 90).round() % 4) + 4) % 4;

  /// Lê as dimensões dos bytes. Nulo se não for uma imagem.
  static Future<DocumentBitmap?> decode(
    Uint8List bytes, {
    double upright = 0,
  }) async {
    try {
      final codec = await ui.instantiateImageCodec(bytes);
      final frame = await codec.getNextFrame();
      final image = frame.image;
      final out = DocumentBitmap(
        bytes: bytes,
        width: image.width,
        height: image.height,
        quarterTurns: turnsFor(upright),
      );
      image.dispose();
      codec.dispose();
      return out;
    } on Object {
      return null;
    }
  }
}

/// Imagem endireitada para preencher a caixa `w` x `h`.
Widget _upright(DocumentBitmap b, double w, double h, String? label) {
  final image = Image.memory(
    b.bytes,
    fit: BoxFit.fill,
    gaplessPlayback: true,
    excludeFromSemantics: true,
  );
  return SizedBox(
    width: w,
    height: h,
    child: b.quarterTurns == 0
        ? image
        : RotatedBox(quarterTurns: b.quarterTurns, child: image),
  );
}

/// Caixa do valor lido, contornada a `tinta` ([AppStroke.foco]).
class _BoxOutline extends StatelessWidget {
  const _BoxOutline();

  @override
  Widget build(BuildContext context) => const DecoratedBox(
    decoration: BoxDecoration(
      borderRadius: AppRadius.carimboBorda,
      border: Border.fromBorderSide(
        BorderSide(color: AppColors.tinta, width: AppStroke.foco),
      ),
    ),
  );
}

/// Recorte do documento à volta do valor (004a, 4.19 e margem): altura
/// [AppSize.recorte], o valor ampliado e contornado a `tinta`. Redesenhado a
/// partir da caixa guardada (fração 0..1 da página); nada se grava.
class DocumentCrop extends StatelessWidget {
  const DocumentCrop({
    super.key,
    required this.bitmap,
    required this.box,
    this.caption,
    this.semanticsLabel,
  });

  final DocumentBitmap bitmap;

  /// Caixa do valor em fração da página (x, y, largura, altura).
  final Rect box;

  /// "Verso · faixa de baixo, linha 3" (canto de cima).
  final String? caption;

  /// Texto alternativo ("Recorte do verso do Cartão de Cidadão, NIF").
  final String? semanticsLabel;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      image: true,
      label: semanticsLabel,
      child: ExcludeSemantics(
        child: Container(
          height: AppSize.recorte,
          width: double.infinity,
          decoration: BoxDecoration(
            color: AppColors.papel,
            borderRadius: AppRadius.controloBorda,
            border: Border.all(color: AppColors.regua, width: AppStroke.fino),
          ),
          child: ClipRRect(
            borderRadius: AppRadius.controloBorda,
            child: LayoutBuilder(
              builder: (context, c) {
                final w = c.maxWidth;
                // A legenda ocupa a sua faixa; o valor centra-se por baixo.
                const strip = AppSpace.s24;
                const h = AppSize.recorte - strip;
                final iw = bitmap.uprightWidth;
                final ih = bitmap.uprightHeight;
                final bw = (box.width * iw).clamp(1.0, double.infinity);
                final bh = (box.height * ih).clamp(1.0, double.infinity);
                // O valor ocupa até 70% do recorte, sem ampliar demasiado.
                final s =
                    (0.7 * w / bw < 0.7 * h / bh ? 0.7 * w / bw : 0.7 * h / bh)
                        .clamp(0.05, 4.0);
                final dw = iw * s;
                final dh = ih * s;
                final cx = (box.left + box.width / 2) * dw;
                final cy = (box.top + box.height / 2) * dh;
                final dx = w / 2 - cx;
                final dy = strip + h / 2 - cy;
                return Stack(
                  clipBehavior: Clip.hardEdge,
                  children: [
                    Positioned(
                      left: dx,
                      top: dy,
                      width: dw,
                      height: dh,
                      child: _upright(bitmap, dw, dh, null),
                    ),
                    Positioned(
                      left: dx + box.left * dw,
                      top: dy + box.top * dh,
                      width: box.width * dw,
                      height: box.height * dh,
                      child: const _BoxOutline(),
                    ),
                    if (caption != null)
                      Positioned(
                        left: 0,
                        top: 0,
                        right: 0,
                        height: strip,
                        child: ColoredBox(
                          color: AppColors.papel,
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: AppSpace.s8,
                            ),
                            child: Align(
                              alignment: AlignmentDirectional.centerStart,
                              child: Text(
                                caption!,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: AppType.registo.copyWith(
                                  color: AppColors.tintaMedia,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}

/// Recorte sem caixa guardada: a mesma caixa, uma frase e a ação de abrir o
/// documento inteiro. Nunca um espaço vazio onde devia estar o recorte.
class DocumentCropMissing extends StatelessWidget {
  const DocumentCropMissing({
    super.key,
    required this.message,
    required this.actionLabel,
    required this.onView,
  });

  final String message;
  final String actionLabel;
  final VoidCallback? onView;

  @override
  Widget build(BuildContext context) => Container(
    height: AppSize.recorte,
    width: double.infinity,
    padding: const EdgeInsets.symmetric(horizontal: AppSpace.s8),
    decoration: BoxDecoration(
      color: AppColors.papel,
      borderRadius: AppRadius.controloBorda,
      border: Border.all(color: AppColors.regua, width: AppStroke.fino),
    ),
    child: Center(
      // Com texto grande a frase pode ocupar duas linhas: nunca sai da caixa.
      child: SingleChildScrollView(
        physics: const NeverScrollableScrollPhysics(),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              message,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: AppType.corpoPequeno.copyWith(color: AppColors.tintaMedia),
            ),
            TextAction(
              label: actionLabel,
              icon: Icons.visibility_outlined,
              inline: true,
              onPressed: onView,
            ),
          ],
        ),
      ),
    ),
  );
}

/// Página inteira reduzida à largura disponível, com o resto velado (`veu`)
/// à volta da caixa do valor.
class DocumentPage extends StatelessWidget {
  const DocumentPage({
    super.key,
    required this.bitmap,
    this.box,
    this.semanticsLabel,
  });

  final DocumentBitmap bitmap;
  final Rect? box;
  final String? semanticsLabel;

  @override
  Widget build(BuildContext context) {
    final aspect = bitmap.uprightWidth / bitmap.uprightHeight;
    return Semantics(
      image: true,
      label: semanticsLabel,
      child: ExcludeSemantics(
        child: ClipRRect(
          borderRadius: AppRadius.controloBorda,
          child: AspectRatio(
            aspectRatio: aspect,
            child: LayoutBuilder(
              builder: (context, c) {
                final w = c.maxWidth;
                final h = c.maxHeight;
                final b = box;
                final box0 = b == null
                    ? null
                    : Rect.fromLTWH(
                        b.left * w,
                        b.top * h,
                        b.width * w,
                        b.height * h,
                      );
                return Stack(
                  children: [
                    Positioned.fill(child: _upright(bitmap, w, h, null)),
                    if (box0 != null) ...[
                      Positioned(
                        left: 0,
                        top: 0,
                        right: 0,
                        height: box0.top,
                        child: const ColoredBox(color: AppColors.veu),
                      ),
                      Positioned(
                        left: 0,
                        top: box0.bottom,
                        right: 0,
                        bottom: 0,
                        child: const ColoredBox(color: AppColors.veu),
                      ),
                      Positioned(
                        left: 0,
                        top: box0.top,
                        width: box0.left,
                        height: box0.height,
                        child: const ColoredBox(color: AppColors.veu),
                      ),
                      Positioned(
                        left: box0.right,
                        top: box0.top,
                        right: 0,
                        height: box0.height,
                        child: const ColoredBox(color: AppColors.veu),
                      ),
                      Positioned.fromRect(
                        rect: box0,
                        child: const _BoxOutline(),
                      ),
                    ],
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}
