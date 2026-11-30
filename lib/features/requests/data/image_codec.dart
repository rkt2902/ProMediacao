import 'dart:typed_data';

export 'image_codec_io.dart'
    if (dart.library.js_interop) 'image_codec_web.dart';

/// Converte uma imagem (JPEG, PNG ou HEIC) num JPEG reduzido: orientação
/// EXIF aplicada, lado maior até [maxSide] (nunca amplia), fundo branco onde
/// havia transparência, sem metadados (EXIF, GPS, ICC, texto).
abstract interface class ImageCodec {
  Future<Uint8List> toJpeg(
    Uint8List bytes, {
    required String mimeType,
    required int maxSide,
    required int quality,
  });
}

/// A imagem não se conseguiu ler (formato que este aparelho não descodifica,
/// por exemplo HEIC fora do Safari, ou ficheiro estragado).
class ImageDecodeException implements Exception {
  const ImageDecodeException([this.reason = '']);

  final String reason;

  @override
  String toString() => 'ImageDecodeException($reason)';
}

/// Tamanho final mantendo a proporção: o lado maior passa a [maxSide] se o
/// ultrapassar; nunca amplia.
({int width, int height}) fitWithin(int width, int height, int maxSide) {
  final long = width > height ? width : height;
  if (long <= maxSide || long == 0) return (width: width, height: height);
  final scale = maxSide / long;
  int side(int v) {
    final r = (v * scale).round();
    return r < 1 ? 1 : r;
  }

  return width >= height
      ? (width: maxSide, height: side(height))
      : (width: side(width), height: maxSide);
}
