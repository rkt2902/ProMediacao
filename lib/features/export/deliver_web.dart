import 'dart:js_interop';

import 'package:web/web.dart' as web;

import 'export_file.dart';

/// Descarrega o ficheiro no navegador (Blob local, sem rede).
Future<void> deliverExport(ExportFile f) async {
  final blob = web.Blob(
    <JSAny>[f.bytes.toJS].toJS,
    web.BlobPropertyBag(type: f.mimeType),
  );
  final url = web.URL.createObjectURL(blob);
  try {
    final a = web.document.createElement('a') as web.HTMLAnchorElement
      ..href = url
      ..download = f.fileName
      ..rel = 'noopener';
    web.document.body?.append(a);
    a.click();
    a.remove();
  } finally {
    // O clique já pediu a descarga; liberta-se a seguir.
    Future<void>.delayed(
      const Duration(seconds: 30),
      () => web.URL.revokeObjectURL(url),
    );
  }
}
