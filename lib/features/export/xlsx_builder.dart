// Excel (.xlsx) da ficha, escrito à mão em OOXML com `archive` (já no
// projeto): sem pacote de folhas de cálculo, sem rede, e com controlo total
// dos tipos das células (5.4) e da defesa contra fórmulas (5.5).
//
// Folhas: Ficha (Bloco, Campo, Valor, Origem, Estado), Documentos (Item,
// Natureza, Ficheiros, Recebido, Estado, Leitura) e Coberturas (Cobertura,
// Texto lido, Capital, Franquia, Origem, Estado).
library;

import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';

import '../extraction/rules/validators.dart';
import 'export_content.dart';

// Índices de `cellXfs` em styles.xml.
abstract final class _S {
  static const header = 1;
  static const text = 2;
  static const literal = 3; // quotePrefix: texto que parece fórmula
  static const date = 4;
  static const euro = 5;
  static const number = 6;
  static const bold = 7;
  static const percent0 = 8;
  static const percent2 = 9;
}

Uint8List buildXlsx(ExportContent c, {required DateTime exportedAt}) {
  final sheets = <(String, String)>[
    ('Ficha', _fichaSheet(c)),
    ('Documentos', _documentsSheet(c)),
    ('Coberturas', _coveragesSheet(c)),
  ];
  final ar = Archive();
  void add(String name, String xml) {
    final data = utf8.encode(xml);
    ar.addFile(ArchiveFile(name, data.length, data));
  }

  add('[Content_Types].xml', _contentTypes(sheets.length));
  add('_rels/.rels', _rootRels);
  add('xl/workbook.xml', _workbook([for (final s in sheets) s.$1]));
  add('xl/_rels/workbook.xml.rels', _workbookRels(sheets.length));
  add('xl/styles.xml', _styles);
  for (var i = 0; i < sheets.length; i++) {
    add('xl/worksheets/sheet${i + 1}.xml', sheets[i].$2);
  }
  add('docProps/core.xml', _core(c, exportedAt));
  add('docProps/app.xml', _app);
  return Uint8List.fromList(ZipEncoder().encode(ar));
}

// ---- Células ----------------------------------------------------------------

String _col(int i) => String.fromCharCode(65 + i);

String _esc(String v) => v
    .replaceAll('&', '&amp;')
    .replaceAll('<', '&lt;')
    .replaceAll('>', '&gt;')
    .replaceAll('"', '&quot;')
    // Caracteres de controlo não são válidos em XML 1.0.
    .replaceAll(RegExp(r'[\x00-\x08\x0B\x0C\x0E-\x1F]'), '');

String _str(String ref, String v, {int? style, bool forceLiteral = false}) {
  if (v.isEmpty) return '';
  final s =
      style ?? (forceLiteral || looksLikeFormula(v) ? _S.literal : _S.text);
  // inlineStr: texto literal, nunca interpretado como fórmula nem número.
  return '<c r="$ref" s="$s" t="inlineStr"><is>'
      '<t xml:space="preserve">${_esc(v)}</t></is></c>';
}

String _num(String ref, num v, int style) =>
    '<c r="$ref" s="$style"><v>$v</v></c>';

/// Dias desde 1899-12-30 (sistema de datas 1900 do Excel).
int excelSerial(DateTime utcDate) => DateTime.utc(
  utcDate.year,
  utcDate.month,
  utcDate.day,
).difference(DateTime.utc(1899, 12, 30)).inDays;

/// Célula tipada pelo validador do campo (5.4): NIF, telefone e afins como
/// texto; euros como número com formato; datas como data.
String _typed(String ref, String? validator, String raw) {
  switch (validator) {
    case 'euro':
      final n = _euro(raw);
      if (n != null) return _num(ref, n, _S.euro);
    case 'date':
      final d = parseCanonicalDate(raw);
      if (d != null) return _num(ref, excelSerial(d), _S.date);
    case 'int':
    case 'year':
      if (RegExp(r'^[0-9]{1,6}$').hasMatch(raw)) {
        return _num(ref, int.parse(raw), _S.number);
      }
    case 'decimal':
      final n = double.tryParse(raw.replaceAll(',', '.'));
      if (n != null && Validators.decimal(raw)) return _num(ref, n, _S.number);
    case 'sim_nao':
      return _str(ref, displayValue(validator, raw));
  }
  // nif, phone, matrícula, n.º de documentos e texto livre: texto.
  return _str(ref, raw);
}

double? _euro(String raw) =>
    Validators.euro(raw) ? double.parse(raw.replaceAll(',', '.')) : null;

/// Franquia: euros, percentagem ("5%") ou texto.
String _franchise(String ref, String raw) {
  final e = _euro(raw);
  if (e != null) return _num(ref, e, _S.euro);
  final m = RegExp(r'^([0-9]+(?:,[0-9]+)?)\s*%$').firstMatch(raw.trim());
  if (m != null) {
    final n = double.parse(m[1]!.replaceAll(',', '.'));
    final whole = n == n.roundToDouble();
    return _num(ref, n / 100, whole ? _S.percent0 : _S.percent2);
  }
  return _str(ref, raw);
}

// ---- Folhas ------------------------------------------------------------------

String _sheet({
  required List<String> headers,
  required List<double> widths,
  required List<List<String>> rows,
}) {
  final last = _col(headers.length - 1);
  final b = StringBuffer()
    ..write('<?xml version="1.0" encoding="UTF-8" standalone="yes"?>')
    ..write(
      '<worksheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">',
    )
    ..write(
      '<sheetViews><sheetView workbookViewId="0">'
      '<pane ySplit="1" topLeftCell="A2" activePane="bottomLeft" state="frozen"/>'
      '<selection pane="bottomLeft" activeCell="A2" sqref="A2"/>'
      '</sheetView></sheetViews>',
    )
    ..write('<sheetFormatPr defaultRowHeight="15"/>')
    ..write('<cols>');
  for (var i = 0; i < widths.length; i++) {
    b.write(
      '<col min="${i + 1}" max="${i + 1}" width="${widths[i]}" customWidth="1"/>',
    );
  }
  b.write('</cols><sheetData><row r="1">');
  for (var i = 0; i < headers.length; i++) {
    b.write(_str('${_col(i)}1', headers[i], style: _S.header));
  }
  b.write('</row>');
  for (var r = 0; r < rows.length; r++) {
    b.write('<row r="${r + 2}">${rows[r].join()}</row>');
  }
  b.write('</sheetData>');
  b.write('<autoFilter ref="A1:$last${rows.length + 1}"/>');
  b.write(
    '<pageMargins left="0.7" right="0.7" top="0.75" bottom="0.75" '
    'header="0.3" footer="0.3"/>',
  );
  b.write('<pageSetup paperSize="9" orientation="landscape" fitToHeight="0"/>');
  b.write('</worksheet>');
  return b.toString();
}

String _fichaSheet(ExportContent c) {
  final rows = <List<String>>[];
  var n = 2;
  for (final s in c.sections) {
    for (final r in s.rows) {
      final row = n++;
      rows.add([
        _str('A$row', r.block),
        _str('B$row', r.label),
        if (r.hasValue)
          _typed('C$row', r.validator, r.raw!)
        else if (r.note != null)
          _str('C$row', r.note!)
        else
          '',
        _str('D$row', r.origin),
        _str('E$row', r.state.label, style: r.state.isFlag ? _S.bold : _S.text),
      ]);
    }
  }
  return _sheet(
    headers: const ['Bloco', 'Campo', 'Valor', 'Origem', 'Estado'],
    widths: const [16, 38, 48, 44, 16],
    rows: rows,
  );
}

String _documentsSheet(ExportContent c) {
  final rows = <List<String>>[];
  for (var i = 0; i < c.documents.length; i++) {
    final d = c.documents[i];
    final row = i + 2;
    rows.add([
      _str('A$row', d.item),
      _str('B$row', d.nature),
      _str('C$row', d.files.join('; ')),
      if (d.received != null)
        _num('D$row', excelSerial(d.received!.toLocal()), _S.date)
      else
        '',
      _str('E$row', d.state),
      _str('F$row', d.reading),
    ]);
  }
  return _sheet(
    headers: const [
      'Item',
      'Natureza',
      'Ficheiros',
      'Recebido',
      'Estado',
      'Leitura',
    ],
    widths: const [42, 14, 60, 14, 30, 28],
    rows: rows,
  );
}

String _coveragesSheet(ExportContent c) {
  final rows = <List<String>>[];
  for (var i = 0; i < c.coverages.length; i++) {
    final v = c.coverages[i];
    final row = i + 2;
    rows.add([
      _str('A$row', v.name),
      _str('B$row', v.readLabel ?? ''),
      if (v.capital != null) _franchise('C$row', v.capital!) else '',
      if (v.franchise != null) _franchise('D$row', v.franchise!) else '',
      _str('E$row', v.origin),
      _str(
        'F$row',
        v.state == ExportState.missing ? 'Por associar' : v.state.label,
        style: v.state.isFlag ? _S.bold : _S.text,
      ),
    ]);
  }
  return _sheet(
    headers: const [
      'Cobertura',
      'Texto lido',
      'Capital',
      'Franquia',
      'Origem',
      'Estado',
    ],
    widths: const [34, 38, 18, 14, 34, 16],
    rows: rows,
  );
}

// ---- Partes fixas do pacote -----------------------------------------------------

const _xmlHead = '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>';

String _contentTypes(int sheets) =>
    '$_xmlHead<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">'
    '<Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>'
    '<Default Extension="xml" ContentType="application/xml"/>'
    '<Override PartName="/xl/workbook.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.sheet.main+xml"/>'
    '${[for (var i = 1; i <= sheets; i++) '<Override PartName="/xl/worksheets/sheet$i.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml"/>'].join()}'
    '<Override PartName="/xl/styles.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.styles+xml"/>'
    '<Override PartName="/docProps/core.xml" ContentType="application/vnd.openxmlformats-package.core-properties+xml"/>'
    '<Override PartName="/docProps/app.xml" ContentType="application/vnd.openxmlformats-officedocument.extended-properties+xml"/>'
    '</Types>';

const _rootRels =
    '$_xmlHead<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
    '<Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="xl/workbook.xml"/>'
    '<Relationship Id="rId2" Type="http://schemas.openxmlformats.org/package/2006/relationships/metadata/core-properties" Target="docProps/core.xml"/>'
    '<Relationship Id="rId3" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/extended-properties" Target="docProps/app.xml"/>'
    '</Relationships>';

String _workbook(List<String> names) =>
    '$_xmlHead<workbook xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main" '
    'xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships">'
    '<bookViews><workbookView xWindow="0" yWindow="0" windowWidth="24000" windowHeight="12000"/></bookViews>'
    '<sheets>${[for (var i = 0; i < names.length; i++) '<sheet name="${_esc(names[i])}" sheetId="${i + 1}" r:id="rId${i + 1}"/>'].join()}</sheets>'
    '</workbook>';

String _workbookRels(int sheets) =>
    '$_xmlHead<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
    '${[for (var i = 1; i <= sheets; i++) '<Relationship Id="rId$i" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/worksheet" Target="worksheets/sheet$i.xml"/>'].join()}'
    '<Relationship Id="rId${sheets + 1}" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/styles" Target="styles.xml"/>'
    '</Relationships>';

String _core(ExportContent c, DateTime at) {
  final u = at.toUtc();
  final iso =
      '${u.year}-${two(u.month)}-${two(u.day)}T${two(u.hour)}:${two(u.minute)}:${two(u.second)}Z';
  return '$_xmlHead<cp:coreProperties '
      'xmlns:cp="http://schemas.openxmlformats.org/package/2006/metadata/core-properties" '
      'xmlns:dc="http://purl.org/dc/elements/1.1/" '
      'xmlns:dcterms="http://purl.org/dc/terms/" '
      'xmlns:xsi="http://www.w3.org/2001/XMLSchema-instance">'
      '<dc:title>${_esc(c.title)}</dc:title><dc:creator>ProDossier</dc:creator>'
      '<dcterms:created xsi:type="dcterms:W3CDTF">$iso</dcterms:created>'
      '</cp:coreProperties>';
}

const _app =
    '$_xmlHead<Properties xmlns="http://schemas.openxmlformats.org/officeDocument/2006/extended-properties">'
    '<Application>ProDossier</Application></Properties>';

// Estilos: 0 padrão, 1 cabeçalho, 2 texto, 3 texto literal (quotePrefix),
// 4 data, 5 euro, 6 número, 7 negrito, 8 e 9 percentagem.
const _styles =
    '$_xmlHead<styleSheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">'
    '<numFmts count="2">'
    '<numFmt numFmtId="164" formatCode="dd/mm/yyyy"/>'
    '<numFmt numFmtId="165" formatCode="#,##0.00\\ &quot;€&quot;"/>'
    '</numFmts>'
    '<fonts count="2">'
    '<font><sz val="11"/><name val="Calibri"/><family val="2"/></font>'
    '<font><b/><sz val="11"/><name val="Calibri"/><family val="2"/></font>'
    '</fonts>'
    '<fills count="3"><fill><patternFill patternType="none"/></fill>'
    '<fill><patternFill patternType="gray125"/></fill>'
    '<fill><patternFill patternType="solid"><fgColor rgb="FFF1EDE2"/><bgColor indexed="64"/></patternFill></fill>'
    '</fills>'
    '<borders count="2"><border><left/><right/><top/><bottom/><diagonal/></border>'
    '<border><left/><right/><top/><bottom style="thin"><color rgb="FF1B1E24"/></bottom><diagonal/></border>'
    '</borders>'
    '<cellStyleXfs count="1"><xf numFmtId="0" fontId="0" fillId="0" borderId="0"/></cellStyleXfs>'
    '<cellXfs count="10">'
    '<xf numFmtId="0" fontId="0" fillId="0" borderId="0" xfId="0"/>'
    '<xf numFmtId="49" fontId="1" fillId="2" borderId="1" xfId="0" applyNumberFormat="1" applyFont="1" applyFill="1" applyBorder="1"><alignment vertical="top" wrapText="1"/></xf>'
    '<xf numFmtId="49" fontId="0" fillId="0" borderId="0" xfId="0" applyNumberFormat="1" applyAlignment="1"><alignment vertical="top" wrapText="1"/></xf>'
    '<xf numFmtId="49" fontId="0" fillId="0" borderId="0" xfId="0" quotePrefix="1" applyNumberFormat="1" applyAlignment="1"><alignment vertical="top" wrapText="1"/></xf>'
    '<xf numFmtId="164" fontId="0" fillId="0" borderId="0" xfId="0" applyNumberFormat="1" applyAlignment="1"><alignment horizontal="left" vertical="top"/></xf>'
    '<xf numFmtId="165" fontId="0" fillId="0" borderId="0" xfId="0" applyNumberFormat="1" applyAlignment="1"><alignment horizontal="right" vertical="top"/></xf>'
    '<xf numFmtId="0" fontId="0" fillId="0" borderId="0" xfId="0" applyAlignment="1"><alignment horizontal="left" vertical="top"/></xf>'
    '<xf numFmtId="49" fontId="1" fillId="0" borderId="0" xfId="0" applyNumberFormat="1" applyFont="1" applyAlignment="1"><alignment vertical="top" wrapText="1"/></xf>'
    '<xf numFmtId="9" fontId="0" fillId="0" borderId="0" xfId="0" applyNumberFormat="1" applyAlignment="1"><alignment horizontal="right" vertical="top"/></xf>'
    '<xf numFmtId="10" fontId="0" fillId="0" borderId="0" xfId="0" applyNumberFormat="1" applyAlignment="1"><alignment horizontal="right" vertical="top"/></xf>'
    '</cellXfs>'
    '<cellStyles count="1"><cellStyle name="Normal" xfId="0" builtinId="0"/></cellStyles>'
    '</styleSheet>';
