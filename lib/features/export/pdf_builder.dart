// PDF A4 da ficha (03-design, "O PDF"): papel branco, sem cor, texto
// selecionável, fontes embebidas. Cada linha é um widget próprio: o
// `MultiPage` só parte entre linhas, nunca a meio de uma.
library;

import 'dart:typed_data';

import 'package:flutter/painting.dart' show Color;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../../core/design/tokens.dart';
import '../../core/format/dates.dart';
import 'export_content.dart';
import 'export_fonts.dart';

PdfColor _c(Color c) => PdfColor(c.r, c.g, c.b);

/// Medidas do papel, em pontos (impressão: não são tokens de ecrã).
abstract final class _P {
  static const double marginX = 42;
  static const double marginTop = 40;
  static const double marginBottom = 36;
  static const double labelWidth = 158;
  static const double gap = 12;
  static const double rowPadV = 5;
  static const double title = 16;
  static const double sectionTitle = 12;
  static const double label = 8.5;
  static const double value = 10.5;
  static const double origin = 7;
  static const double small = 8;
  static const double ruleThick = 2;
  static const double rule = 0.75;
  static const double sectionGap = 18;
  // Estimativa de altura para decidir quebras de página entre secções.
  static const double pageBody = 842 - marginTop - marginBottom - 70;
}

Future<Uint8List> renderPdf({
  required ExportContent content,
  required String fileName,
  required DateTime exportedAt,
  String? exportedBy,
}) async {
  final fonts = await ExportFonts.load();
  final doc = pw.Document(
    title: content.title,
    creator: 'ProDossier',
    producer: 'ProDossier',
    compress: true,
  );
  final r = _Render(fonts, content, fileName, exportedAt, exportedBy);
  doc.addPage(
    pw.MultiPage(
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.fromLTRB(
        _P.marginX,
        _P.marginTop,
        _P.marginX,
        _P.marginBottom,
      ),
      maxPages: 20,
      header: r.header,
      footer: (_) => r.footer(),
      build: (_) => r.body(),
    ),
  );
  return doc.save();
}

class _Render {
  _Render(this.f, this.content, this.fileName, this.at, this.by);

  final ExportFonts f;
  final ExportContent content;
  final String fileName;
  final DateTime at;
  final String? by;

  PdfColor get ink => _c(AppColors.tinta);
  PdfColor get mid => _c(AppColors.tintaMedia);
  PdfColor get faint => _c(AppColors.tintaTenue);
  PdfColor get ruleColor => _c(AppColors.regua);

  pw.TextStyle _t(
    pw.Font font,
    double size, {
    PdfColor? color,
    double? height,
    double? letterSpacing,
  }) => pw.TextStyle(
    font: font,
    fontFallback: [f.body],
    fontSize: size,
    color: color ?? ink,
    lineSpacing: height,
    letterSpacing: letterSpacing,
  );

  // ---- Cabeçalho e rodapé ---------------------------------------------------

  pw.Widget header(pw.Context ctx) {
    final who = [
      content.officeName,
      if (by != null && by!.trim().isNotEmpty) by!,
      'exportada a ${AppDates.dateTime(at)}',
    ].join(' · ');
    return pw.Container(
      margin: const pw.EdgeInsets.only(bottom: 14),
      padding: const pw.EdgeInsets.only(bottom: 8),
      decoration: pw.BoxDecoration(
        border: pw.Border(
          bottom: pw.BorderSide(color: ink, width: _P.ruleThick),
        ),
      ),
      child: pw.Row(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.Expanded(
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Text(content.title, style: _t(f.serif, _P.title)),
                pw.SizedBox(height: 3),
                pw.Text(who, style: _t(f.body, 9, color: mid)),
              ],
            ),
          ),
          pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.end,
            children: [
              pw.Text(fileName, style: _t(f.mono, _P.small, color: mid)),
              pw.SizedBox(height: 2),
              pw.Text(
                'Página ${ctx.pageNumber} de ${ctx.pagesCount}',
                style: _t(f.mono, _P.small, color: mid),
              ),
            ],
          ),
        ],
      ),
    );
  }

  pw.Widget footer() => pw.Container(
    margin: const pw.EdgeInsets.only(top: 10),
    padding: const pw.EdgeInsets.only(top: 6),
    decoration: pw.BoxDecoration(
      border: pw.Border(
        top: pw.BorderSide(color: ruleColor, width: _P.rule),
      ),
    ),
    child: pw.Row(
      mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
      children: [
        pw.RichText(
          text: pw.TextSpan(
            children: [
              pw.TextSpan(
                text: 'Pro',
                style: _t(f.serifItalic, 9, color: mid),
              ),
              pw.TextSpan(text: 'Dossier', style: _t(f.serif, 9)),
              pw.TextSpan(
                text:
                    ' · Ficha gerada no navegador do mediador; '
                    'não fica guardada.',
                style: _t(f.body, _P.small, color: mid),
              ),
            ],
          ),
        ),
        pw.Text(
          'Origem e estado de cada valor por baixo dele.',
          style: _t(f.body, _P.small, color: mid),
        ),
      ],
    ),
  );

  // ---- Corpo ----------------------------------------------------------------

  List<pw.Widget> body() {
    final out = <pw.Widget>[];
    double used = 0;
    void place(List<pw.Widget> block, double height) {
      // Uma secção que não cabe no que resta da página começa na seguinte
      // (como no render); se for maior do que uma página, corre natural.
      final atTop = used == 0;
      if (!atTop && used + height > _P.pageBody && height <= _P.pageBody) {
        out.add(pw.NewPage());
        used = 0;
      } else if (!atTop) {
        out.add(pw.SizedBox(height: _P.sectionGap));
      }
      out.addAll(block);
      used += height + _P.sectionGap;
    }

    if (content.unresolvedCount > 0) {
      out.add(_notice());
      used += 48;
      out.add(pw.SizedBox(height: _P.sectionGap));
    }
    for (final s in content.sections) {
      final rows = _sectionRows(s);
      if (rows.isEmpty) continue;
      final h = 38 + rows.fold<double>(0, (a, r) => a + r.height);
      place([
        pw.SizedBox(height: _P.sectionGap),
        _sectionTitle(s, rows.first.widget),
        ...rows.skip(1).map((r) => r.widget),
      ], h);
    }
    if (content.documents.isNotEmpty) {
      final docs = _documents();
      place(docs.widgets, docs.height);
    }
    return out;
  }

  pw.Widget _notice() {
    final n = content.unresolvedCount;
    final list = content.unresolved.join('; ');
    return pw.Container(
      padding: const pw.EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: pw.BoxDecoration(border: pw.Border.all(color: ink, width: 1)),
      child: pw.RichText(
        text: pw.TextSpan(
          style: _t(f.body, 9),
          children: [
            pw.TextSpan(
              text: '$n ${n == 1 ? 'ponto' : 'pontos'} por resolver. ',
              style: _t(f.bodyStrong, 9),
            ),
            if (list.isNotEmpty) pw.TextSpan(text: '$list. '),
            if (by != null && by!.trim().isNotEmpty)
              pw.TextSpan(text: 'Exportado mesmo assim por $by.'),
          ],
        ),
      ),
    );
  }

  pw.Widget _sectionTitle(ExportSection s, pw.Widget firstRow) {
    final total = s.requiredTotal;
    return pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        pw.Container(
          padding: const pw.EdgeInsets.only(bottom: 4),
          decoration: pw.BoxDecoration(
            border: pw.Border(bottom: pw.BorderSide(color: ink, width: 1)),
          ),
          child: pw.Row(
            crossAxisAlignment: pw.CrossAxisAlignment.end,
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            children: [
              pw.Text(s.title, style: _t(f.serif, _P.sectionTitle)),
              if (total > 0)
                pw.Text(
                  '${s.requiredConfirmed} de $total obrigatórios confirmados',
                  style: _t(f.mono, _P.small, color: mid),
                ),
            ],
          ),
        ),
        firstRow,
      ],
    );
  }

  // Linha com a altura estimada (só para decidir quebras de página).
  List<({pw.Widget widget, double height})> _sectionRows(ExportSection s) {
    final out = <({pw.Widget widget, double height})>[];
    final apoliceEmpty = s.rows
        .where((r) => r.isApolice)
        .every((r) => !r.hasValue && r.note == null);
    var apoliceDone = false;
    var coveragesDone = s.coverages == null;
    void coverages() {
      if (coveragesDone) return;
      coveragesDone = true;
      out.addAll(_coverageRows(s.coverages!));
    }

    for (final r in s.rows) {
      if (r.label == 'Observações') coverages();
      if (r.isApolice && apoliceEmpty) {
        if (apoliceDone) continue;
        apoliceDone = true;
        out.add(
          _row(
            'Apólice atual',
            null,
            note: 'Não preenchida: sem condições particulares neste pedido.',
          ),
        );
        continue;
      }
      out.add(_fieldRow(r));
    }
    coverages();
    return out;
  }

  List<({pw.Widget widget, double height})> _coverageRows(
    List<ExportCoverage> cov,
  ) {
    if (cov.isEmpty) {
      return [_row('Coberturas', null, note: 'Sem coberturas lidas.')];
    }
    return [
      for (var i = 0; i < cov.length; i++)
        _row(
          i == 0 ? 'Coberturas' : '',
          [
            cov[i].name,
            if (cov[i].capital != null)
              'Capital ${formatEuro(cov[i].capital!)}',
            if (cov[i].franchise != null)
              'Franquia ${_franchise(cov[i].franchise!)}',
          ].join(' · '),
          note: [
            cov[i].origin,
            if (cov[i].readLabel != null && cov[i].readLabel != cov[i].name)
              'lido como «${cov[i].readLabel}»',
            cov[i].state == ExportState.missing
                ? 'por associar'
                : cov[i].state.suffix,
          ].join(' · '),
          flag: cov[i].state == ExportState.missing ? 'POR ASSOCIAR' : null,
        ),
    ];
  }

  String _franchise(String v) {
    final f = formatEuro(v);
    return f == v && !v.contains('%') ? v : f;
  }

  ({pw.Widget widget, double height}) _fieldRow(ExportRow r) {
    final flag = switch (r.state) {
      ExportState.missing => 'EM FALTA',
      ExportState.conflict => 'EM CONFLITO',
      _ => null,
    };
    final origin = [
      if (r.origin.isNotEmpty) r.origin,
      if (r.hasValue && r.state.suffix.isNotEmpty) r.state.suffix,
    ].join(' · ');
    final note = r.note ?? (origin.isEmpty ? null : origin);
    return _row(r.label, r.hasValue ? r.display : null, note: note, flag: flag);
  }

  /// Linha de duas colunas: rótulo | valor (e origem por baixo).
  ({pw.Widget widget, double height}) _row(
    String label,
    String? value, {
    String? note,
    String? flag,
  }) {
    final valueCol = pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        if (flag != null)
          pw.Container(
            padding: const pw.EdgeInsets.symmetric(
              horizontal: 4,
              vertical: 1.5,
            ),
            decoration: pw.BoxDecoration(
              border: pw.Border.all(color: ink, width: 1),
            ),
            child: pw.Text(
              flag,
              style: _t(f.bodyStrong, _P.small, letterSpacing: 0.6),
            ),
          )
        else
          pw.Text(
            (value == null || value.isEmpty) ? '—' : value,
            style: _t(f.body, _P.value, height: 2),
          ),
        if (note != null && note.isNotEmpty) ...[
          pw.SizedBox(height: 2),
          pw.Text(note, style: _t(f.body, _P.origin, color: mid)),
        ],
      ],
    );
    final widget = pw.Container(
      padding: const pw.EdgeInsets.symmetric(vertical: _P.rowPadV),
      decoration: pw.BoxDecoration(
        border: pw.Border(
          bottom: pw.BorderSide(color: ruleColor, width: _P.rule),
        ),
      ),
      child: pw.Row(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.SizedBox(
            width: _P.labelWidth,
            child: pw.Text(
              label,
              style: _t(f.bodyStrong, _P.label, color: mid),
            ),
          ),
          pw.SizedBox(width: _P.gap),
          pw.Expanded(child: valueCol),
        ],
      ),
    );
    final lines = ((value?.length ?? 0) / 68).ceil().clamp(1, 20);
    final height =
        2 * _P.rowPadV + lines * 15 + ((note ?? '').isEmpty ? 0 : 11);
    return (widget: widget, height: height);
  }

  // ---- Documentos recebidos -------------------------------------------------

  ({List<pw.Widget> widgets, double height}) _documents() {
    final docs = content.documents;
    const wItem = 3.0, wFiles = 3.4, wDate = 1.6, wState = 1.9;
    pw.Widget cell(double flex, pw.Widget child) =>
        pw.Expanded(flex: (flex * 10).round(), child: child);
    final nDocs = docs.where((d) => d.nature == 'Documento').length;
    final nData = docs.length - nDocs;
    final head = pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        pw.Container(
          padding: const pw.EdgeInsets.only(bottom: 4),
          child: pw.Row(
            crossAxisAlignment: pw.CrossAxisAlignment.end,
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            children: [
              pw.Text(
                'Documentos recebidos',
                style: _t(f.serif, _P.sectionTitle),
              ),
              pw.Text(
                '$nDocs ${nDocs == 1 ? 'documento' : 'documentos'}'
                ' · $nData ${nData == 1 ? 'dado' : 'dados'}',
                style: _t(f.mono, _P.small, color: mid),
              ),
            ],
          ),
        ),
        pw.Container(
          padding: const pw.EdgeInsets.symmetric(vertical: 4),
          decoration: pw.BoxDecoration(
            border: pw.Border(
              top: pw.BorderSide(color: ink, width: 1),
              bottom: pw.BorderSide(color: ink, width: 1),
            ),
          ),
          child: pw.Row(
            children: [
              for (final (flex, text) in [
                (wItem, 'Item'),
                (wFiles, 'Ficheiros'),
                (wDate, 'Recebido'),
                (wState, content.stateHeader),
              ])
                cell(
                  flex,
                  pw.Text(text, style: _t(f.bodyStrong, _P.label, color: mid)),
                ),
            ],
          ),
        ),
      ],
    );
    var height = 70.0;
    final widgets = <pw.Widget>[head];
    for (final d in docs) {
      final files = d.files.isEmpty
          ? (d.nature == 'Dado' ? '(dado)' : '—')
          : d.files.join(', ');
      final lines = (files.length / 40).ceil().clamp(1, 20);
      height += 2 * _P.rowPadV + lines * 12;
      widgets.add(
        pw.Container(
          padding: const pw.EdgeInsets.symmetric(vertical: _P.rowPadV),
          decoration: pw.BoxDecoration(
            border: pw.Border(
              bottom: pw.BorderSide(color: ruleColor, width: _P.rule),
            ),
          ),
          child: pw.Row(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              cell(
                wItem,
                pw.Padding(
                  padding: const pw.EdgeInsets.only(right: 6),
                  child: pw.Text(d.item, style: _t(f.body, 9)),
                ),
              ),
              cell(
                wFiles,
                pw.Padding(
                  padding: const pw.EdgeInsets.only(right: 6),
                  child: pw.Text(files, style: _t(f.body, 9)),
                ),
              ),
              cell(
                wDate,
                pw.Text(
                  d.received == null ? '—' : AppDates.date(d.received!),
                  style: _t(f.mono, _P.small),
                ),
              ),
              cell(wState, pw.Text(d.state, style: _t(f.body, 9))),
            ],
          ),
        ),
      );
    }
    return (widgets: widgets, height: height);
  }
}
