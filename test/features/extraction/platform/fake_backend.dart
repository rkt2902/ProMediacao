// Backend falso para testar a orquestração do motor fora do navegador.

import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:promediacao/features/extraction/platform/backend.dart';
import 'package:promediacao/features/extraction/platform/ocr_text.dart';
import 'package:promediacao/features/extraction/platform/quality.dart';

const goodMetrics = QualityMetrics(
  srcWidth: 1600,
  srcHeight: 1000,
  mean: 150,
  std: 50,
  lapP90: 2000,
);

class FakeViewInfo {
  FakeViewInfo(this.angle, this.scale, this.top);
  final double angle;
  final double scale;
  final double top;
}

/// Linhas de texto como o OCR as devolve: uma palavra por linha (ou várias,
/// separadas por 2+ espaços), em px de uma vista de `w` x `h`.
List<OcrLine> ocrLines(List<String> lines, {int w = 1000, int h = 600}) {
  final out = <OcrLine>[];
  final step = h / (lines.length + 1);
  for (var i = 0; i < lines.length; i++) {
    final parts = lines[i].split(RegExp(r'\s{2,}'));
    final words = <OcrWord>[];
    var x = 20.0;
    for (final p in parts) {
      final wd = p.length * 12.0;
      words.add(OcrWord(p, x, step * i + 5, x + wd, step * i + 5 + step * 0.6));
      x += wd + 40;
    }
    out.add(OcrLine(words));
  }
  return out;
}

class FakePdf {
  FakePdf(this.pages, {this.scanned = false});

  /// Texto por página (vazio = digitalizada).
  final List<List<String>> pages;
  final bool scanned;
}

class FakeBackend implements ExtractionBackend {
  bool images = true;
  bool ocr = true;
  QualityMetrics Function(Uint8List bytes) metrics = (_) => goodMetrics;
  QualityMetrics renderMetrics = goodMetrics;
  OrientationEstimate orient = const OrientationEstimate(rot90: false, skew: 0);

  /// Resposta do OCR para cada vista.
  Future<List<OcrLine>> Function(FakeViewInfo v, int psm, String whitelist)
  onRecognize = (_, _, _) async => const [];

  FakePdf? pdf;
  PdfOpenFailure? pdfFailure;

  final calls = <String>[];
  int terminated = 0;
  int disposed = 0;
  int openImages = 0;
  int openPdfs = 0;
  final _views = <int, FakeViewInfo>{};
  var _id = 0;

  ImageHandle _handle() {
    openImages++;
    return ImageHandle(
      id: ++_id,
      srcWidth: 1600,
      srcHeight: 1000,
      width: 1600,
      height: 1000,
    );
  }

  @override
  Future<bool> get imagesSupported async => images;

  @override
  Future<bool> get ocrSupported async => images && ocr;

  final _bytesById = <int, Uint8List>{};

  @override
  Future<ImageHandle> openImage(
    Uint8List bytes,
    String mimeType, {
    required int maxSide,
  }) async {
    calls.add('openImage');
    final h = _handle();
    _bytesById[h.id] = bytes;
    return h;
  }

  @override
  Future<QualityMetrics> quality(ImageHandle image) async {
    final b = _bytesById[image.id];
    return b == null ? renderMetrics : metrics(b);
  }

  @override
  Future<OrientationEstimate> orientation(ImageHandle image) async => orient;

  @override
  Future<OcrView> view(
    ImageHandle image, {
    required double angle,
    double scale = 1,
    double top = 0,
    double bottom = 1,
  }) async {
    final a = angle * math.pi / 180;
    final c = math.cos(a).abs(), s = math.sin(a).abs();
    final w = ((image.width * c + image.height * s) * scale).round();
    final h = ((image.width * s + image.height * c) * scale).round();
    final t = (h * top).round();
    final id = ++_id;
    _views[id] = FakeViewInfo(angle, scale, top);
    return OcrView(id: id, outWidth: w, outHeight: h, top: t, height: h - t);
  }

  @override
  Future<void> closeImage(ImageHandle image) async {
    openImages--;
    _bytesById.remove(image.id);
  }

  @override
  Future<List<OcrLine>> recognize(
    OcrView view, {
    required int psm,
    String whitelist = '',
  }) {
    final v = _views.remove(view.id)!;
    calls.add(
      'ocr:${v.angle.round()}:$psm:${whitelist.isEmpty ? 'all' : 'mrz'}',
    );
    return onRecognize(v, psm, whitelist);
  }

  @override
  Future<void> terminateOcr() async => terminated++;

  @override
  Future<PdfHandle> openPdf(Uint8List bytes) async {
    calls.add('openPdf');
    if (pdfFailure != null) throw PdfOpenException(pdfFailure!);
    openPdfs++;
    return PdfHandle(++_id, pdf!.pages.length);
  }

  @override
  Future<PdfPageItems> pdfPageText(PdfHandle h, int page) async {
    final lines = pdf!.pages[page - 1];
    final boxes = <double>[];
    for (var i = 0; i < lines.length; i++) {
      boxes.addAll([0.1, 0.05 + i * 0.03, 0.6, 0.02]);
    }
    return PdfPageItems(
      lines,
      boxes,
      lines.fold(0, (a, l) => a + l.trim().length),
    );
  }

  @override
  Future<ImageHandle> pdfRenderToImage(
    PdfHandle pdf,
    int page, {
    required int width,
    required int maxSide,
  }) async {
    calls.add('render:$page');
    return _handle();
  }

  @override
  Future<EncodedImage> pdfRenderJpeg(
    PdfHandle pdf,
    int page, {
    required int width,
    double quality = 0.85,
  }) async => EncodedImage(Uint8List.fromList([0xFF, 0xD8, 0xFF]), width, 100);

  @override
  Future<void> closePdf(PdfHandle pdf) async => openPdfs--;

  @override
  Future<Uint8List> toJpeg(
    Uint8List bytes,
    String mimeType, {
    double quality = 0.92,
  }) async {
    calls.add('toJpeg:$mimeType');
    return Uint8List.fromList([0xFF, 0xD8, 0xFF, ...bytes.take(4)]);
  }

  @override
  Future<void> dispose() async => disposed++;
}
