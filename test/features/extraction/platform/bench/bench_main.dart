// Medição do motor num build web (tarefa 2b), como no spike. Não é um teste
// do `flutter test`: é o ponto de entrada de um build web à parte.
//
//   flutter build web -t test/features/extraction/platform/bench/bench_main.dart \
//     -o <pasta> --no-web-resources-cdn
//   node test/features/extraction/platform/bench/run_bench.mjs <pasta> <dados>
//
// Expõe `window.pmBench(json)` e devolve só resumos (códigos, valores
// sintéticos, tempos). Os dados vêm dos geradores do spike
// (spike/004_extraction/tools/gen_*.py): sintéticos, nunca reais.

import 'dart:convert';
import 'dart:js_interop';
import 'dart:typed_data';

import 'package:promediacao/features/extraction/extraction.dart';
import 'package:web/web.dart' as web;

@JS('pmBench')
external set _pmBench(JSFunction f);

@JS('pmReady')
external set _pmReady(bool v);

ExtractionEngine _engine = ExtractionEngine();

// Só a MRZ (sem a passagem de texto da frente): comparável com o spike.
ExtractionEngine _mrzOnly = ExtractionEngine(
  limits: const ExtractionLimits(clientTextPassMin: Duration(days: 1)),
);

void main() {
  _pmBench = ((JSString req) => _run(req.toDart).then((s) => s.toJS).toJS).toJS;
  _pmReady = true;
}

Future<Uint8List> _fetch(String url) async {
  final r = await web.window.fetch(url.toJS).toDart;
  final b = await r.arrayBuffer().toDart;
  return b.toDart.asUint8List();
}

DocFamily? _family(Object? name) =>
    name == null ? null : DocFamily.values.firstWhere((f) => f.name == name);

Map<String, Object?> _check(FileCheck c) => {
  'issues': [for (final i in c.issues) i.code],
  'completed': c.completed,
  'heavy': c.heavy?.name,
  'recognized': c.recognized?.name,
  'sidesReliable': c.sidesReliable,
  if (c.reading != null) 'reading': _reading(c.reading!),
};

Map<String, Object?> _reading(ReadingResult r) {
  final e = r.ccEvidence;
  return {
    'status': r.status.code,
    'docType': r.docType,
    'fields': {
      for (final f in r.fields)
        f.key: {
          'v': f.value,
          'valid': f.valid,
          'm': f.method.code,
          'p': f.page,
          if (f.box != null) 'box': f.box!.toJson(),
        },
    },
    'coverages': r.coverages.length,
    'warnings': r.warnings,
    if (e != null)
      'cc': {
        'mrzSeen': e.mrzSeen,
        'mrzValid': e.mrzValid,
        'mrzExpired': e.mrzExpired,
        'nif': e.nif,
        'frontFields': e.frontFields,
        'frontWords': e.frontWords,
      },
  };
}

Future<String> _run(String json) async {
  final q = jsonDecode(json) as Map<String, Object?>;
  final op = q['op']! as String;
  if (op == 'dispose') {
    await _engine.dispose();
    await _mrzOnly.dispose();
    _engine = ExtractionEngine();
    _mrzOnly = ExtractionEngine(
      limits: const ExtractionLimits(clientTextPassMin: Duration(days: 1)),
    );
    return '{}';
  }
  if (op == 'releaseOcr') {
    await _engine.releaseOcr();
    return '{}';
  }
  final url = q['url']! as String;
  final bytes = await _fetch(url);
  final input = ExtractionInput(
    key: (q['key'] as String?) ?? url,
    bytes: bytes,
    mimeType: (q['mime'] as String?) ?? '',
    fileName: url.split('/').last,
  );
  final expected = _family(q['expected']);
  final sw = Stopwatch()..start();
  final Map<String, Object?> out;
  switch (op) {
    case 'quick':
      out = _check(await _engine.quickCheck(input, expected: expected));
    case 'deep':
      out = _check(await _engine.deepCheck(input, expected: expected));
    case 'mrz':
      out = _check(await _mrzOnly.deepCheck(input, expected: expected));
    case 'client':
      // Fluxo do cliente: rápida e, se for preciso, a pesada.
      final quick = await _engine.quickCheck(input, expected: expected);
      final quickMs = sw.elapsedMilliseconds;
      var all = quick;
      if (quick.block == null && quick.heavy != null) {
        all = quick.merge(await _engine.deepCheck(input, expected: expected));
      }
      out = {..._check(all), 'quickMs': quickMs};
    case 'read':
      final r = await _engine.read(
        input,
        options: ReadOptions(
          hint: _family(q['hint']),
          refresh: q['refresh'] == true,
        ),
      );
      out = {
        ..._reading(r.result),
        'pages': r.pages,
        'angles': {
          for (final e in r.uprightAngles.entries) '${e.key}': e.value,
        },
        'fromCache': r.fromCache,
      };
    case 'word':
      final w = await _engine.convertWord(input);
      out = {
        'block': w.block?.code,
        'images': [for (final i in w.images) i.jpeg.length],
        'skipped': w.skipped,
        'completed': w.completed,
      };
    case 'render':
      final p = await _engine.renderPdfPage(input, (q['page'] as int?) ?? 1);
      out = {'jpeg': p?.jpeg.length, 'w': p?.width, 'h': p?.height};
    default:
      throw ArgumentError(op);
  }
  return jsonEncode({...out, 'ms': sw.elapsedMilliseconds});
}
