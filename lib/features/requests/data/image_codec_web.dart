import 'dart:async';
import 'dart:js_interop';
import 'dart:typed_data';

import 'package:web/web.dart' as web;

import 'image_codec.dart';
import 'image_codec_dart.dart';

/// Na web: o navegador descodifica (rápido, fora do fio do Dart, aplica a
/// orientação EXIF e lê HEIC no Safari) e a tela volta a codificar em JPEG
/// sem metadados. Se o navegador não ler um JPEG/PNG, tenta o codec em Dart;
/// um HEIC que o navegador não lê é recusado (spec 2.7).
ImageCodec platformImageCodec() => const BrowserImageCodec();

class BrowserImageCodec implements ImageCodec {
  const BrowserImageCodec({this.fallback = const DartImageCodec()});

  final ImageCodec fallback;

  @override
  Future<Uint8List> toJpeg(
    Uint8List bytes, {
    required String mimeType,
    required int maxSide,
    required int quality,
  }) async {
    try {
      return await _browser(bytes, mimeType, maxSide, quality);
    } on Object {
      if (mimeType == 'image/jpeg' || mimeType == 'image/png') {
        return fallback.toJpeg(
          bytes,
          mimeType: mimeType,
          maxSide: maxSide,
          quality: quality,
        );
      }
      throw const ImageDecodeException('browser');
    }
  }

  Future<Uint8List> _browser(
    Uint8List bytes,
    String mimeType,
    int maxSide,
    int quality,
  ) async {
    final blob = web.Blob(
      <JSAny>[bytes.toJS].toJS,
      web.BlobPropertyBag(type: mimeType),
    );
    final bitmap = await web.window
        .createImageBitmap(
          blob,
          web.ImageBitmapOptions(imageOrientation: 'from-image'),
        )
        .toDart;
    try {
      final size = fitWithin(bitmap.width, bitmap.height, maxSide);
      final canvas = web.HTMLCanvasElement()
        ..width = size.width
        ..height = size.height;
      final ctx = canvas.getContext('2d') as web.CanvasRenderingContext2D?;
      if (ctx == null) throw const ImageDecodeException('canvas');
      ctx
        ..fillStyle = '#ffffff'.toJS
        ..fillRect(0, 0, size.width, size.height)
        ..imageSmoothingEnabled = true
        ..imageSmoothingQuality = 'high'
        ..drawImage(bitmap, 0, 0, size.width, size.height);
      final done = Completer<web.Blob?>();
      canvas.toBlob(
        ((web.Blob? b) => done.complete(b)).toJS,
        'image/jpeg',
        (quality / 100).toJS,
      );
      final out = await done.future;
      if (out == null || out.size == 0) {
        throw const ImageDecodeException('encode');
      }
      final buffer = await out.arrayBuffer().toDart;
      return buffer.toDart.asUint8List();
    } finally {
      bitmap.close();
    }
  }
}
