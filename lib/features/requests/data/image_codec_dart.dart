import 'package:flutter/foundation.dart';
import 'package:image/image.dart' as img;

import 'image_codec.dart';

/// Codec em Dart puro (`package:image`): JPEG e PNG. Não lê HEIC. Corre
/// noutro isolate fora da web (na web `compute` corre no mesmo fio, por isso
/// lá só é a alternativa ao codec do navegador).
class DartImageCodec implements ImageCodec {
  const DartImageCodec();

  @override
  Future<Uint8List> toJpeg(
    Uint8List bytes, {
    required String mimeType,
    required int maxSide,
    required int quality,
  }) async {
    final out = await compute(_encode, (bytes, maxSide, quality));
    if (out == null) throw const ImageDecodeException('dart');
    return out;
  }
}

/// Pública só para o `compute` (função de topo) e para teste.
Uint8List? encodeJpegForUpload((Uint8List, int, int) args) => _encode(args);

Uint8List? _encode((Uint8List, int, int) args) {
  final (bytes, maxSide, quality) = args;
  final img.Image? decoded;
  try {
    decoded = img.decodeImage(bytes);
  } on Object {
    return null;
  }
  if (decoded == null) return null;
  // Só a primeira imagem (PNG animado, por exemplo).
  var image = img.bakeOrientation(decoded.frames.first);
  final size = fitWithin(image.width, image.height, maxSide);
  if (size.width != image.width || size.height != image.height) {
    image = img.copyResize(
      image,
      width: size.width,
      height: size.height,
      interpolation: img.Interpolation.average,
    );
  }
  // Tela nova de 8 bits RGB em branco: tira a transparência (PNG) e não
  // leva nenhum metadado da original (EXIF, GPS, ICC, texto).
  final flat = img.Image(width: image.width, height: image.height)
    ..clear(img.ColorRgb8(255, 255, 255));
  img.compositeImage(flat, image);
  flat.exif = img.ExifData();
  return img.encodeJpg(flat, quality: quality);
}
