// Extrator mínimo de texto de PDFs gerados pelo pacote `pdf` (fontes
// TrueType Identity-H com ToUnicode), só para os testes: prova que o texto é
// selecionável e correto sem depender de ferramentas externas.
import 'dart:convert';
import 'dart:io';

class PdfText {
  PdfText(this.pages, this.raw);

  /// Texto de cada página (uma linha por corrida de texto).
  final List<String> pages;

  /// Bytes do PDF como latin1, para procurar marcas (MediaBox, FontFile2).
  final String raw;

  String get all => pages.join('\n');

  /// Texto de cada página, normalizado como [flat].
  List<String> get flatPages => [for (final p in pages) _flat(p)];

  /// Texto com espaços não separáveis e quebras normalizados.
  String get flat => _flat(all);
}

String _flat(String s) =>
    s.replaceAll('\u00A0', ' ').replaceAll(RegExp(r'\s+'), ' ');

PdfText extractPdfText(List<int> bytes) {
  final raw = latin1.decode(bytes);
  final objs = <int, String>{};
  for (final m in RegExp(
    r'(\d+) 0 obj(.*?)endobj',
    dotAll: true,
  ).allMatches(raw)) {
    objs[int.parse(m[1]!)] = m[2]!;
  }

  String? stream(String body) {
    final m = RegExp(
      r'stream\r?\n(.*?)\r?\nendstream',
      dotAll: true,
    ).firstMatch(body);
    if (m == null) return null;
    final data = m[1]!.codeUnits;
    try {
      return latin1.decode(ZLibDecoder().convert(data));
    } on Object {
      return latin1.decode(data);
    }
  }

  // Nome do tipo de letra -> mapa glifo -> unicode.
  final cmaps = <String, Map<int, String>>{};
  for (final body in objs.values) {
    final name = RegExp(r'/Subtype/Type0/Name/(\w+)').firstMatch(body)?[1];
    final tu = RegExp(r'/ToUnicode (\d+) 0 R').firstMatch(body)?[1];
    if (name == null || tu == null) continue;
    final cm = stream(objs[int.parse(tu)]!) ?? '';
    final map = <int, String>{};
    for (final m in RegExp(
      r'<([0-9A-Fa-f]{4})> <([0-9A-Fa-f]+)>',
    ).allMatches(cm)) {
      final u = m[2]!;
      map[int.parse(m[1]!, radix: 16)] = String.fromCharCodes([
        for (var i = 0; i < u.length; i += 4)
          int.parse(u.substring(i, i + 4), radix: 16),
      ]);
    }
    cmaps[name] = map;
  }

  final pageIds = [
    for (final e in objs.entries)
      if (e.value.contains('/Type/Page/') ||
          RegExp(r'/Type/Page[^s]').hasMatch(e.value))
        e.key,
  ]..sort();

  final pages = <String>[];
  for (final id in pageIds) {
    final c = RegExp(r'/Contents (\d+) 0 R').firstMatch(objs[id]!)?[1];
    if (c == null) continue;
    final content = stream(objs[int.parse(c)]!) ?? '';
    final lines = <String>[];
    var font = '';
    for (final m in RegExp(
      r'/(F\d+) [\d.]+ Tf|\[(.*?)\]\s*TJ|<([0-9A-Fa-f]+)>\s*Tj',
      dotAll: true,
      caseSensitive: false,
    ).allMatches(content)) {
      if (m[1] != null) {
        font = m[1]!;
        continue;
      }
      final hex = m[2] ?? m[3]!;
      final map = cmaps[font] ?? const {};
      final b = StringBuffer();
      for (final h in RegExp(
        r'<([0-9A-Fa-f]+)>',
      ).allMatches(m[2] != null ? hex : '<$hex>')) {
        final s = h[1]!;
        for (var i = 0; i + 4 <= s.length; i += 4) {
          b.write(map[int.parse(s.substring(i, i + 4), radix: 16)] ?? '?');
        }
      }
      lines.add(b.toString());
    }
    pages.add(lines.join('\n'));
  }
  return PdfText(pages, raw);
}
