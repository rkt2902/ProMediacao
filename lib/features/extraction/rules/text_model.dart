// Tipos de entrada do motor de regras: texto e caixas por página.
// Dart puro, sem UI. A tarefa 2b (plataforma) converte a saída do pdf.js e do
// OCR para estes tipos.

/// Retângulo em fração da página (0..1), com origem no canto superior esquerdo.
class BoxRect {
  const BoxRect(this.x, this.y, this.w, this.h);

  final double x;
  final double y;
  final double w;
  final double h;

  double get right => x + w;
  double get bottom => y + h;
  double get centerX => x + w / 2;
  double get centerY => y + h / 2;

  BoxRect union(BoxRect o) {
    final l = x < o.x ? x : o.x;
    final t = y < o.y ? y : o.y;
    final r = right > o.right ? right : o.right;
    final b = bottom > o.bottom ? bottom : o.bottom;
    return BoxRect(l, t, r - l, b - t);
  }

  Map<String, double> toJson() => {'x': x, 'y': y, 'w': w, 'h': h};

  @override
  String toString() => 'BoxRect($x, $y, $w, $h)';
}

/// Um fragmento de texto (palavra, troço ou linha) com a sua caixa, se existir.
class TextItem {
  const TextItem(this.text, [this.box]);

  final String text;
  final BoxRect? box;
}

/// Uma linha de texto: itens ordenados da esquerda para a direita.
class TextLine {
  TextLine(List<TextItem> items) : items = List.unmodifiable(items) {
    final buf = StringBuffer();
    final starts = <int>[];
    for (var i = 0; i < this.items.length; i++) {
      if (i > 0) buf.write(' ');
      starts.add(buf.length);
      buf.write(this.items[i].text);
    }
    text = buf.toString();
    _starts = starts;
  }

  factory TextLine.plain(String text, {BoxRect? box}) =>
      TextLine([TextItem(text, box)]);

  final List<TextItem> items;
  late final String text;
  late final List<int> _starts;

  BoxRect? get box {
    BoxRect? r;
    for (final it in items) {
      if (it.box == null) continue;
      r = r == null ? it.box : r.union(it.box!);
    }
    return r;
  }

  /// Caixa do intervalo [start, end) do texto da linha (proporcional ao
  /// comprimento dentro de cada item). Null se os itens não têm caixa.
  BoxRect? boxForRange(int start, int end) {
    BoxRect? r;
    for (var i = 0; i < items.length; i++) {
      final b = items[i].box;
      if (b == null) continue;
      final s = _starts[i];
      final e = s + items[i].text.length;
      final a = start > s ? start : s;
      final z = end < e ? end : e;
      if (z <= a) continue;
      final len = items[i].text.length;
      final x0 = b.x + b.w * (a - s) / len;
      final x1 = b.x + b.w * (z - s) / len;
      final part = BoxRect(x0, b.y, x1 - x0, b.h);
      r = r == null ? part : r.union(part);
    }
    return r;
  }

  /// Texto dos itens cujo centro horizontal está em [x0, x1). Null sem caixas.
  String? textInXRange(double x0, double x1) {
    final parts = <String>[];
    var any = false;
    for (final it in items) {
      final b = it.box;
      if (b == null) continue;
      any = true;
      if (b.centerX >= x0 && b.centerX < x1) parts.add(it.text);
    }
    return any ? parts.join(' ') : null;
  }
}

/// Uma página. `number` começa em 1.
class PageText {
  PageText(this.number, List<TextLine> lines)
    : lines = List.unmodifiable(lines);

  /// Agrupa itens soltos (p. ex. do pdf.js) em linhas pela posição vertical.
  /// Itens sem caixa ficam cada um na sua linha, pela ordem recebida.
  factory PageText.fromItems(int number, List<TextItem> items) {
    final boxed = items.where((i) => i.box != null).toList();
    final unboxed = items.where((i) => i.box == null).toList();
    boxed.sort((a, b) => a.box!.centerY.compareTo(b.box!.centerY));
    final groups = <List<TextItem>>[];
    final centers = <double>[];
    for (final it in boxed) {
      final b = it.box!;
      var placed = false;
      for (var g = groups.length - 1; g >= 0 && g >= groups.length - 3; g--) {
        final ref = groups[g].first.box!;
        final tol = (ref.h < b.h ? ref.h : b.h) * 0.5;
        if ((b.centerY - centers[g]).abs() <= tol) {
          groups[g].add(it);
          placed = true;
          break;
        }
      }
      if (!placed) {
        groups.add([it]);
        centers.add(b.centerY);
      }
    }
    final lines = <TextLine>[];
    for (final g in groups) {
      g.sort((a, b) => a.box!.x.compareTo(b.box!.x));
      lines.add(TextLine(g));
    }
    for (final it in unboxed) {
      lines.add(TextLine([it]));
    }
    return PageText(number, lines);
  }

  /// Uma linha de texto por entrada, com caixas sintéticas (útil em testes e
  /// quando o OCR só devolve linhas).
  factory PageText.fromLines(int number, List<String> rawLines) {
    final n = rawLines.length;
    final lines = <TextLine>[];
    for (var i = 0; i < n; i++) {
      final t = rawLines[i];
      lines.add(
        TextLine.plain(
          t,
          box: BoxRect(0.05, 0.04 + 0.9 * i / (n + 1), 0.9, 0.9 / (n + 2)),
        ),
      );
    }
    return PageText(number, lines);
  }

  final int number;
  final List<TextLine> lines;
}

/// De onde vem o texto: camada de texto de um PDF ou OCR.
enum TextSource { pdfText, ocr }

/// O texto de um ficheiro, por página.
class DocText {
  DocText(List<PageText> pages, {this.source = TextSource.pdfText})
    : pages = List.unmodifiable(pages);

  /// Texto simples: páginas separadas por `\f`, uma linha por `\n`. Nas linhas
  /// de valores em colunas (CC), separar as colunas com 2 ou mais espaços.
  factory DocText.fromPlainText(
    String text, {
    TextSource source = TextSource.pdfText,
  }) {
    final pages = text.split('\f');
    return DocText([
      for (var i = 0; i < pages.length; i++)
        _plainPage(
          i + 1,
          pages[i].split('\n').where((l) => l.trim().isNotEmpty).toList(),
        ),
    ], source: source);
  }

  // Cada troço separado por 2+ espaços é um item; a caixa vem da posição dos
  // caracteres (o alinhamento do texto simples vale como alinhamento de colunas).
  static PageText _plainPage(int number, List<String> raw) {
    final n = raw.length;
    var maxLen = 1;
    for (final l in raw) {
      if (l.length > maxLen) maxLen = l.length;
    }
    final lines = <TextLine>[];
    for (var i = 0; i < n; i++) {
      final y = 0.04 + 0.9 * i / (n + 1);
      final h = 0.9 / (n + 2);
      final items = <TextItem>[];
      for (final m in RegExp(r'\S+(?: \S+)*').allMatches(raw[i])) {
        items.add(
          TextItem(
            m[0]!,
            BoxRect(
              0.05 + 0.9 * m.start / maxLen,
              y,
              0.9 * (m.end - m.start) / maxLen,
              h,
            ),
          ),
        );
      }
      if (items.isEmpty) continue;
      lines.add(TextLine(items));
    }
    return PageText(number, lines);
  }

  final List<PageText> pages;
  final TextSource source;

  Iterable<TextLine> get allLines sync* {
    for (final p in pages) {
      yield* p.lines;
    }
  }

  String get fullText => allLines.map((l) => l.text).join('\n');
  bool get isEmpty => allLines.every((l) => l.text.trim().isEmpty);
}
