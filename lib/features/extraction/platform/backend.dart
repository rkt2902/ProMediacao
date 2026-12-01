// Fronteira entre a orquestração (Dart, testável fora do navegador) e o que
// só o navegador faz (web/extraction/engine.js): descodificar, medir, rodar,
// OCR, pdf.js. Implementações: `backend_web.dart` e `backend_stub.dart`.

import 'dart:typed_data';

import 'ocr_text.dart';
import 'quality.dart';

/// Imagem aberta no worker de imagem, reduzida a `width` x `height`.
class ImageHandle {
  const ImageHandle({
    required this.id,
    required this.srcWidth,
    required this.srcHeight,
    required this.width,
    required this.height,
  });

  final int id;
  final int srcWidth;
  final int srcHeight;
  final int width;
  final int height;
}

class OrientationEstimate {
  const OrientationEstimate({required this.rot90, required this.skew});

  final bool rot90;
  final double skew;
}

/// Vista preparada para o OCR (fica no navegador até ser lida).
class OcrView {
  const OcrView({
    required this.id,
    required this.outWidth,
    required this.outHeight,
    required this.top,
    required this.height,
  });

  final int id;
  final int outWidth;
  final int outHeight;
  final int top;
  final int height;
}

class PdfHandle {
  const PdfHandle(this.id, this.pages);

  final int id;
  final int pages;
}

class PdfPageItems {
  const PdfPageItems(this.strings, this.boxes, this.chars);

  final List<String> strings;

  /// x, y, w, h por item, em fração da página.
  final List<double> boxes;
  final int chars;
}

enum PdfOpenFailure { protected, invalid }

class PdfOpenException implements Exception {
  const PdfOpenException(this.failure);

  final PdfOpenFailure failure;

  @override
  String toString() => 'PdfOpenException(${failure.name})';
}

class EncodedImage {
  const EncodedImage(this.bytes, this.width, this.height);

  final Uint8List bytes;
  final int width;
  final int height;
}

abstract interface class ExtractionBackend {
  /// Imagens (worker de imagem com OffscreenCanvas).
  Future<bool> get imagesSupported;

  /// OCR (WebAssembly com SIMD).
  Future<bool> get ocrSupported;

  Future<ImageHandle> openImage(
    Uint8List bytes,
    String mimeType, {
    required int maxSide,
  });
  Future<QualityMetrics> quality(ImageHandle image);
  Future<OrientationEstimate> orientation(ImageHandle image);
  Future<OcrView> view(
    ImageHandle image, {
    required double angle,
    double scale = 1,
    double top = 0,
    double bottom = 1,
  });
  Future<void> closeImage(ImageHandle image);

  /// Lê e liberta a vista. `whitelist` vazia = todos os caracteres.
  Future<List<OcrLine>> recognize(
    OcrView view, {
    required int psm,
    String whitelist = '',
  });

  /// Termina o worker do OCR (limite de tempo, fechar). O próximo
  /// `recognize` cria outro.
  Future<void> terminateOcr();

  /// Lança [PdfOpenException].
  Future<PdfHandle> openPdf(Uint8List bytes);
  Future<PdfPageItems> pdfPageText(PdfHandle pdf, int page);
  Future<ImageHandle> pdfRenderToImage(
    PdfHandle pdf,
    int page, {
    required int width,
    required int maxSide,
  });
  Future<EncodedImage> pdfRenderJpeg(
    PdfHandle pdf,
    int page, {
    required int width,
    double quality = 0.85,
  });
  Future<void> closePdf(PdfHandle pdf);

  Future<Uint8List> toJpeg(
    Uint8List bytes,
    String mimeType, {
    double quality = 0.92,
  });

  /// Liberta tudo (workers, PDFs, imagens).
  Future<void> dispose();
}
