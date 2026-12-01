// Fora do navegador o motor não lê ficheiros: tudo indisponível. A
// orquestração devolve "não verificado" / "não foi possível ler" (2.14, 4.5).

import 'dart:typed_data';

import 'backend.dart';
import 'ocr_text.dart';
import 'quality.dart';

ExtractionBackend createPlatformBackend() => const UnavailableBackend();

class UnavailableBackend implements ExtractionBackend {
  const UnavailableBackend();

  static Never _no() => throw UnsupportedError('extraction_unavailable');

  @override
  Future<bool> get imagesSupported async => false;

  @override
  Future<bool> get ocrSupported async => false;

  @override
  Future<ImageHandle> openImage(
    Uint8List bytes,
    String mimeType, {
    required int maxSide,
  }) async => _no();

  @override
  Future<QualityMetrics> quality(ImageHandle image) async => _no();

  @override
  Future<OrientationEstimate> orientation(ImageHandle image) async => _no();

  @override
  Future<OcrView> view(
    ImageHandle image, {
    required double angle,
    double scale = 1,
    double top = 0,
    double bottom = 1,
  }) async => _no();

  @override
  Future<void> closeImage(ImageHandle image) async {}

  @override
  Future<List<OcrLine>> recognize(
    OcrView view, {
    required int psm,
    String whitelist = '',
  }) async => _no();

  @override
  Future<void> terminateOcr() async {}

  @override
  Future<PdfHandle> openPdf(Uint8List bytes) async => _no();

  @override
  Future<PdfPageItems> pdfPageText(PdfHandle pdf, int page) async => _no();

  @override
  Future<ImageHandle> pdfRenderToImage(
    PdfHandle pdf,
    int page, {
    required int width,
    required int maxSide,
  }) async => _no();

  @override
  Future<EncodedImage> pdfRenderJpeg(
    PdfHandle pdf,
    int page, {
    required int width,
    double quality = 0.85,
  }) async => _no();

  @override
  Future<void> closePdf(PdfHandle pdf) async {}

  @override
  Future<Uint8List> toJpeg(
    Uint8List bytes,
    String mimeType, {
    double quality = 0.92,
  }) async => _no();

  @override
  Future<void> dispose() async {}
}
