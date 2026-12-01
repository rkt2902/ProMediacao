// Motor genérico de pares rótulo-valor sobre texto e caixas.
// - procura rótulos (dicionário) no início de qualquer troço da linha;
// - o valor é o texto até ao rótulo seguinte da mesma linha;
// - se não há valor na linha, lê da linha de baixo (por posição horizontal
//   quando há caixas, senão por ordem das colunas);
// - só lê rótulos: nunca atribui um valor sem rótulo reconhecível (4.14).

import 'text_model.dart';
import 'validators.dart';

/// Um rótulo do dicionário. `key` é o identificador do destino (campo,
/// cobertura ou intermédio); `key` vazio = rótulo só para delimitar valores.
class LabelEntry {
  LabelEntry(String label, this.key) : folded = _normLabel(label);

  final String folded;
  final String key;
}

String _normLabel(String s) => fold(s).replaceAll(RegExp(r'\s+'), ' ').trim();

class LabelHit {
  const LabelHit({
    required this.key,
    required this.label,
    required this.value,
    required this.page,
    required this.lineIndex,
    this.valueBox,
    this.labelBox,
    this.fromBelow = false,
  });

  final String key;

  /// Rótulo tal como está no documento.
  final String label;

  /// Texto do valor (por normalizar). Vazio se não se encontrou.
  final String value;
  final int page;
  final int lineIndex;
  final BoxRect? valueBox;
  final BoxRect? labelBox;
  final bool fromBelow;
}

bool _isWord(String c) => RegExp(r'[a-z0-9]').hasMatch(c);

class LabelEngine {
  LabelEngine(List<LabelEntry> entries, {Set<String> multiLineKeys = const {}})
    : _entries = ([...entries]
        ..sort((a, b) => b.folded.length.compareTo(a.folded.length))),
      _multi = multiLineKeys;

  final List<LabelEntry> _entries;
  final Set<String> _multi;

  List<LabelHit> scan(DocText doc) {
    final out = <LabelHit>[];
    for (final page in doc.pages) {
      for (var li = 0; li < page.lines.length; li++) {
        out.addAll(_scanLine(page, li));
      }
    }
    return out;
  }

  List<_Raw> _find(String folded) {
    final raws = <_Raw>[];
    var p = 0;
    while (p < folded.length) {
      if (p > 0 && _isWord(folded[p - 1]) && _isWord(folded[p])) {
        p++;
        continue;
      }
      LabelEntry? hit;
      for (final e in _entries) {
        if (!folded.startsWith(e.folded, p)) continue;
        final end = p + e.folded.length;
        if (end < folded.length &&
            _isWord(folded[end - 1]) &&
            _isWord(folded[end])) {
          continue;
        }
        hit = e;
        break;
      }
      if (hit == null) {
        p++;
      } else {
        raws.add(_Raw(hit, p, p + hit.folded.length));
        p += hit.folded.length;
      }
    }
    return raws;
  }

  List<LabelHit> _scanLine(PageText page, int li) {
    final line = page.lines[li];
    final text = line.text;
    final folded = fold(text);
    if (folded.length != text.length) return const [];
    final raws = _find(folded);
    if (raws.isEmpty) return const [];
    final hits = <LabelHit>[];
    final empties = <int>[]; // posições em `raws` sem valor na linha
    final values = <String>[];
    final spans = <(int, int)>[];
    for (var i = 0; i < raws.length; i++) {
      final r = raws[i];
      final next = i + 1 < raws.length ? raws[i + 1].start : text.length;
      var vs = r.end;
      var ve = next;
      final seg = text.substring(vs, ve);
      final lead = RegExp(r'^[\s:.\-–—_]*').firstMatch(seg)![0]!.length;
      vs += lead;
      final trail = RegExp(
        r'[\s:;,\-–—_]*$',
      ).firstMatch(text.substring(vs, ve))![0]!.length;
      ve -= trail;
      if (ve < vs) ve = vs;
      values.add(text.substring(vs, ve));
      spans.add((vs, ve));
      if (ve == vs) empties.add(i);
    }
    final below = li + 1 < page.lines.length ? page.lines[li + 1] : null;
    final belowHasLabel =
        below != null && _find(fold(below.text)).any((r) => r.start == 0);
    final belowGroups = (below == null || belowHasLabel)
        ? const <String>[]
        : below.items.map((e) => e.text).toList();

    for (var i = 0; i < raws.length; i++) {
      final r = raws[i];
      if (r.entry.key.isEmpty) continue;
      var value = values[i];
      BoxRect? vbox = value.isEmpty
          ? null
          : line.boxForRange(spans[i].$1, spans[i].$2);
      var fromBelow = false;
      final lbox = line.boxForRange(r.start, r.end);
      if (value.isEmpty && below != null && !belowHasLabel) {
        String? got;
        if (lbox != null) {
          final x0 = lbox.x - 0.015;
          double x1 = 1.0;
          if (i + 1 < raws.length) {
            final nb = line.boxForRange(raws[i + 1].start, raws[i + 1].end);
            if (nb != null) x1 = nb.x - 0.015;
          }
          got = below.textInXRange(x0, x1);
          if (got != null && got.trim().isEmpty) got = null;
        }
        if (got == null && empties.length == belowGroups.length) {
          got = belowGroups[empties.indexOf(i)];
        }
        if (got == null && empties.length == 1 && belowGroups.isNotEmpty) {
          got = below.text;
        }
        if (got != null) {
          value = got.trim();
          vbox = lbox == null ? null : below.box;
          fromBelow = true;
        }
      }
      if (_multi.contains(r.entry.key) && value.isNotEmpty) {
        final nl = li + 1 + (fromBelow ? 1 : 0);
        if (nl < page.lines.length) {
          final l2 = page.lines[nl];
          if (RegExp(r'^\d{4}-\d{3}\b').hasMatch(l2.text.trim()) &&
              !_find(fold(l2.text)).any((x) => x.start == 0)) {
            value = '$value, ${l2.text.trim()}';
            if (vbox != null && l2.box != null) vbox = vbox.union(l2.box!);
          }
        }
      }
      hits.add(
        LabelHit(
          key: r.entry.key,
          label: text.substring(r.start, r.end),
          value: value,
          page: page.number,
          lineIndex: li,
          valueBox: vbox,
          labelBox: lbox,
          fromBelow: fromBelow,
        ),
      );
    }
    return hits;
  }
}

class _Raw {
  _Raw(this.entry, this.start, this.end);
  final LabelEntry entry;
  final int start;
  final int end;
}
