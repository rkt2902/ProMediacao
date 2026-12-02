// Ligação ao motor do navegador (web/extraction/engine.js) por JS interop.
// O módulo carrega-se a pedido, no primeiro uso, a partir da própria origem
// da app: nenhum pedido a terceiros.

import 'dart:async';
import 'dart:js_interop';
import 'dart:typed_data';

import 'package:web/web.dart' as web;

import 'backend.dart';
import 'ocr_text.dart';
import 'quality.dart';

ExtractionBackend createPlatformBackend() => BrowserBackend();

extension type _Engine._(JSObject _) implements JSObject {
  external _Support support();
  external JSPromise<_ImageInfo> imageOpen(
    JSUint8Array bytes,
    String mime,
    int maxSide,
  );
  external JSPromise<_Quality> imageQuality(int id);
  external JSPromise<_Orientation> imageOrientation(int id);
  external JSPromise<_View> imageView(
    int id,
    double angle,
    double scale,
    double y0,
    double y1,
  );
  external JSPromise<JSAny?> imageClose(int id);
  external JSPromise<JSUint8Array> toJpeg(
    JSUint8Array bytes,
    String mime,
    double quality,
  );
  external JSPromise<_OcrResult> ocrRecognize(
    int viewId,
    int psm,
    String whitelist,
  );
  external JSPromise<JSAny?> ocrTerminate();
  external JSPromise<_PdfInfo> pdfOpen(JSUint8Array bytes);
  external JSPromise<_PdfText> pdfPageText(int id, int page);
  external JSPromise<_ImageInfo> pdfRenderToImage(
    int id,
    int page,
    int width,
    int maxSide,
  );
  external JSPromise<_Encoded> pdfRenderJpeg(
    int id,
    int page,
    int width,
    double quality,
  );
  external JSPromise<JSAny?> pdfClose(int id);
  external JSPromise<JSAny?> disposeAll();
}

extension type _Support._(JSObject _) implements JSObject {
  external bool get images;
  external bool get ocr;
}

extension type _ImageInfo._(JSObject _) implements JSObject {
  external int get id;
  external int get srcW;
  external int get srcH;
  external int get w;
  external int get h;
}

extension type _Quality._(JSObject _) implements JSObject {
  external double get mean;
  external double get std;
  external double get pDark;
  external double get pBright;
  external double get lapP90;
}

extension type _Orientation._(JSObject _) implements JSObject {
  external bool get rot90;
  external double get skew;
}

extension type _View._(JSObject _) implements JSObject {
  external int get viewId;
  external int get outW;
  external int get outH;
  external int get top;
  external int get height;
}

extension type _Word._(JSObject _) implements JSObject {
  external String get t;
  external double get x0;
  external double get y0;
  external double get x1;
  external double get y1;
}

extension type _Line._(JSObject _) implements JSObject {
  external JSArray<_Word> get words;
}

extension type _OcrResult._(JSObject _) implements JSObject {
  external JSArray<_Line> get lines;
}

extension type _PdfInfo._(JSObject _) implements JSObject {
  external int get id;
  external int get pages;
  external String get failure;
}

extension type _PdfText._(JSObject _) implements JSObject {
  external JSArray<JSString> get strs;
  external JSFloat64Array get boxes;
  external int get chars;
}

extension type _Encoded._(JSObject _) implements JSObject {
  external JSUint8Array get bytes;
  external int get w;
  external int get h;
}

class BrowserBackend implements ExtractionBackend {
  BrowserBackend({this.moduleUrl});

  /// URL do engine.js; por omissão, `extraction/engine.js` na base da app.
  final String? moduleUrl;
  Future<_Engine>? _engine;

  Future<_Engine> get _js => _engine ??= _load();

  Future<_Engine> _load() async {
    final url =
        moduleUrl ??
        Uri.parse(
          web.document.baseURI,
        ).resolve('extraction/engine.js').toString();
    final module = await importModule(url.toJS).toDart;
    return module as _Engine;
  }

  Future<_Support> get _support async => (await _js).support();

  @override
  Future<bool> get imagesSupported async {
    try {
      return (await _support).images;
    } on Object {
      return false;
    }
  }

  @override
  Future<bool> get ocrSupported async {
    try {
      final s = await _support;
      return s.images && s.ocr;
    } on Object {
      return false;
    }
  }

  ImageHandle _handle(_ImageInfo i) => ImageHandle(
    id: i.id,
    srcWidth: i.srcW,
    srcHeight: i.srcH,
    width: i.w,
    height: i.h,
  );

  @override
  Future<ImageHandle> openImage(
    Uint8List bytes,
    String mimeType, {
    required int maxSide,
  }) async {
    final e = await _js;
    return _handle(await e.imageOpen(bytes.toJS, mimeType, maxSide).toDart);
  }

  @override
  Future<QualityMetrics> quality(ImageHandle image) async {
    final q = await (await _js).imageQuality(image.id).toDart;
    return QualityMetrics(
      srcWidth: image.srcWidth,
      srcHeight: image.srcHeight,
      mean: q.mean,
      std: q.std,
      lapP90: q.lapP90,
      pDark: q.pDark,
      pBright: q.pBright,
    );
  }

  @override
  Future<OrientationEstimate> orientation(ImageHandle image) async {
    final o = await (await _js).imageOrientation(image.id).toDart;
    return OrientationEstimate(rot90: o.rot90, skew: o.skew);
  }

  @override
  Future<OcrView> view(
    ImageHandle image, {
    required double angle,
    double scale = 1,
    double top = 0,
    double bottom = 1,
  }) async {
    final v = await (await _js)
        .imageView(image.id, angle, scale, top, bottom)
        .toDart;
    return OcrView(
      id: v.viewId,
      outWidth: v.outW,
      outHeight: v.outH,
      top: v.top,
      height: v.height,
    );
  }

  @override
  Future<void> closeImage(ImageHandle image) async {
    await (await _js).imageClose(image.id).toDart;
  }

  @override
  Future<List<OcrLine>> recognize(
    OcrView view, {
    required int psm,
    String whitelist = '',
  }) async {
    final r = await (await _js).ocrRecognize(view.id, psm, whitelist).toDart;
    return [
      for (final l in r.lines.toDart)
        OcrLine([
          for (final w in l.words.toDart) OcrWord(w.t, w.x0, w.y0, w.x1, w.y1),
        ]),
    ];
  }

  @override
  Future<void> terminateOcr() async {
    final e = _engine;
    if (e == null) return;
    await (await e).ocrTerminate().toDart;
  }

  @override
  Future<PdfHandle> openPdf(Uint8List bytes) async {
    final i = await (await _js).pdfOpen(bytes.toJS).toDart;
    switch (i.failure) {
      case '':
        return PdfHandle(i.id, i.pages);
      case 'protected':
        throw const PdfOpenException(PdfOpenFailure.protected);
      default:
        throw const PdfOpenException(PdfOpenFailure.invalid);
    }
  }

  @override
  Future<PdfPageItems> pdfPageText(PdfHandle pdf, int page) async {
    final t = await (await _js).pdfPageText(pdf.id, page).toDart;
    return PdfPageItems(
      [for (final s in t.strs.toDart) s.toDart],
      t.boxes.toDart,
      t.chars,
    );
  }

  @override
  Future<ImageHandle> pdfRenderToImage(
    PdfHandle pdf,
    int page, {
    required int width,
    required int maxSide,
  }) async {
    final e = await _js;
    return _handle(
      await e.pdfRenderToImage(pdf.id, page, width, maxSide).toDart,
    );
  }

  @override
  Future<EncodedImage> pdfRenderJpeg(
    PdfHandle pdf,
    int page, {
    required int width,
    double quality = 0.85,
  }) async {
    final r = await (await _js)
        .pdfRenderJpeg(pdf.id, page, width, quality)
        .toDart;
    return EncodedImage(r.bytes.toDart, r.w, r.h);
  }

  @override
  Future<void> closePdf(PdfHandle pdf) async {
    await (await _js).pdfClose(pdf.id).toDart;
  }

  @override
  Future<Uint8List> toJpeg(
    Uint8List bytes,
    String mimeType, {
    double quality = 0.92,
  }) async {
    final r = await (await _js).toJpeg(bytes.toJS, mimeType, quality).toDart;
    return r.toDart;
  }

  @override
  Future<void> dispose() async {
    final e = _engine;
    if (e == null) return;
    try {
      await (await e).disposeAll().toDart;
    } on Object {
      // nada a libertar
    }
  }
}
