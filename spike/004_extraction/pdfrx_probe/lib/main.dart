import 'dart:convert';
import 'package:flutter/widgets.dart';
import 'package:http/http.dart' as http;
import 'package:pdfrx/pdfrx.dart';

// Spike descartavel: le o texto de PDFs sinteticos com pdfrx (pdfium wasm) e imprime metricas.
Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  pdfrxFlutterInitialize();
  runApp(const Directionality(textDirection: TextDirection.ltr, child: Text('pdfrx probe')));
  await Future<void>.delayed(const Duration(milliseconds: 500));
  for (final f in ['caderneta', 'cp_small', 'cp_1mb', 'cp_10mb']) {
    for (var i = 0; i < 3; i++) {
      final sw = Stopwatch()..start();
      final res = await http.get(Uri.parse('/data/pdf/$f.pdf'));
      final fetchMs = sw.elapsedMilliseconds;
      sw.reset();
      final doc = await PdfDocument.openData(res.bodyBytes);
      final openMs = sw.elapsedMilliseconds;
      sw.reset();
      var frags = 0;
      String? sample;
      Map<String, dynamic>? box;
      var accents = false;
      for (final p in doc.pages) {
        final t = await p.loadStructuredText();
        frags += t.fragments.length;
        if (t.fullText.contains('Condições') || t.fullText.contains('€')) accents = true;
        if (box == null) {
          for (final fr in t.fragments) {
            if (fr.text.contains('185.000,00')) {
              sample = fr.text;
              box = {'page': p.pageNumber, 'l': fr.bounds.left, 't': fr.bounds.top, 'r': fr.bounds.right, 'b': fr.bounds.bottom};
            }
          }
        }
      }
      final textMs = sw.elapsedMilliseconds;
      // ignore: avoid_print
      print('RESULT ${jsonEncode({'file': f, 'run': i + 1, 'bytes': res.bodyBytes.length, 'pages': doc.pages.length, 'fetchMs': fetchMs, 'openMs': openMs, 'textMs': textMs, 'fragments': frags, 'accents': accents, 'sample': sample, 'box': box})}');
      await doc.dispose();
    }
  }
  // ignore: avoid_print
  print('RESULT DONE');
}
