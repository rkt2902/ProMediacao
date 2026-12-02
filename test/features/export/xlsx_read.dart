// Leitor mínimo de .xlsx para os testes: descompacta com `archive` e lê o
// XML com `xml`, como um leitor de folhas de cálculo o faria.
import 'dart:convert';

import 'package:archive/archive.dart';
import 'package:xml/xml.dart';

class Cell {
  Cell(this.ref, this.type, this.value, this.style);

  final String ref;

  /// `inlineStr`, `n` (número) ...
  final String type;
  final String value;
  final int style;

  num? get number => type == 'n' ? num.tryParse(value) : null;
}

class Sheet {
  Sheet(this.name, this.doc);

  final String name;
  final XmlDocument doc;

  List<List<Cell>> get rows => [
    for (final r in doc.findAllElements('row'))
      [
        for (final c in r.findElements('c'))
          Cell(
            c.getAttribute('r')!,
            c.getAttribute('t') ?? 'n',
            c.getAttribute('t') == 'inlineStr'
                ? c.findAllElements('t').map((t) => t.innerText).join()
                : (c.getElement('v')?.innerText ?? ''),
            int.parse(c.getAttribute('s') ?? '0'),
          ),
      ],
  ];

  List<String> get header => [for (final c in rows.first) c.value];

  Cell? cell(String ref) {
    for (final r in rows) {
      for (final c in r) {
        if (c.ref == ref) return c;
      }
    }
    return null;
  }

  /// Linha cuja coluna B (ou A) tem este texto.
  List<Cell>? rowWhere(String col, String text) {
    for (final r in rows) {
      for (final c in r) {
        if (c.ref.startsWith(col) &&
            RegExp('^$col\\d+\$').hasMatch(c.ref) &&
            c.value == text) {
          return r;
        }
      }
    }
    return null;
  }
}

/// Célula de uma linha pela letra da coluna (as vazias não existem no XML).
Cell? col(List<Cell> row, String letter) {
  for (final c in row) {
    if (c.ref.replaceAll(RegExp(r'\d'), '') == letter) return c;
  }
  return null;
}

class Workbook {
  Workbook(this.archive, this.sheets, this.styles);

  final Archive archive;
  final List<Sheet> sheets;
  final XmlDocument styles;

  Sheet sheet(String name) => sheets.firstWhere((s) => s.name == name);

  XmlElement xf(int index) => styles
      .findAllElements('cellXfs')
      .first
      .findElements('xf')
      .elementAt(index);

  /// Código do formato numérico de um estilo (predefinidos: 9, 10, 49…).
  String numFmt(int style) {
    final id = xf(style).getAttribute('numFmtId')!;
    for (final n in styles.findAllElements('numFmt')) {
      if (n.getAttribute('numFmtId') == id) {
        return n.getAttribute('formatCode')!;
      }
    }
    return id;
  }

  bool quotePrefix(int style) => xf(style).getAttribute('quotePrefix') == '1';
}

Workbook readXlsx(List<int> bytes) {
  final a = ZipDecoder().decodeBytes(bytes);
  XmlDocument doc(String name) {
    final f = a.findFile(name);
    if (f == null) throw StateError('Falta $name no .xlsx');
    return XmlDocument.parse(utf8.decode(f.content as List<int>));
  }

  final wb = doc('xl/workbook.xml');
  final rels = doc('xl/_rels/workbook.xml.rels');
  final targets = {
    for (final r in rels.findAllElements('Relationship'))
      r.getAttribute('Id')!: r.getAttribute('Target')!,
  };
  final sheets = <Sheet>[];
  for (final s in wb.findAllElements('sheet')) {
    final rid = s.attributes.firstWhere((x) => x.name.local == 'id').value;
    sheets.add(Sheet(s.getAttribute('name')!, doc('xl/${targets[rid]}')));
  }
  return Workbook(a, sheets, doc('xl/styles.xml'));
}
