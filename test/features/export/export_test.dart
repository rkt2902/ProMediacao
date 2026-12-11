import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:promediacao/features/export/export.dart';
import 'package:promediacao/features/export/export_content.dart';
import 'package:promediacao/features/export/xlsx_builder.dart' show excelSerial;
import 'package:promediacao/features/mediator/application/form_controller.dart';

import 'package:xml/xml.dart';

import 'fixtures.dart';
import 'pdf_text.dart';
import 'xlsx_read.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('nome do ficheiro (5.1)', () {
    test('tipo e data, sem dados pessoais', () async {
      final s = sampleSnapshot();
      final pdf = await buildFormPdf(s, now: exportedAt);
      final xlsx = await buildFormXlsx(s, now: exportedAt);
      expect(pdf.fileName, 'automovel-2026-11-30.pdf');
      expect(xlsx.fileName, 'automovel-2026-11-30.xlsx');
      expect(pdf.mimeType, 'application/pdf');
      expect(xlsx.mimeType, contains('spreadsheetml.sheet'));
      for (final f in [pdf, xlsx]) {
        expect(f.fileName.toLowerCase(), isNot(contains('maria')));
        expect(f.fileName.toLowerCase(), isNot(contains('ribeira')));
        expect(f.fileName.toLowerCase(), isNot(contains('martins')));
      }
    });

    test('sem código de tipo usa o nome, sem acentos', () {
      final d = detail(typeCode: '', typeName: 'Multirriscos Habitação');
      expect(
        exportFileName(d, DateTime(2026, 1, 5), 'pdf'),
        'multirriscos-habitacao-2026-01-05.pdf',
      );
    });
  });

  group('formatos', () {
    test('euros como nos portais', () {
      expect(formatEuro('185000,00'), '185\u00A0000,00\u00A0€');
      expect(formatEuro('185000'), '185\u00A0000,00\u00A0€');
      expect(formatEuro('50,5'), '50,50\u00A0€');
      expect(formatEuro('150'), '150,00\u00A0€');
      expect(formatEuro('1234567,89'), '1\u00A0234\u00A0567,89\u00A0€');
      expect(formatEuro('abc'), 'abc');
    });

    test('fórmulas (5.5)', () {
      for (final v in ['=1+1', '+351912345678', '-5', '@SOMA(A1)', '\t=x']) {
        expect(looksLikeFormula(v), isTrue, reason: v);
      }
      expect(looksLikeFormula('Rua 5'), isFalse);
      expect(looksLikeFormula(''), isFalse);
    });

    test('data de série do Excel', () {
      expect(excelSerial(DateTime.utc(1958, 3, 14)), 21258);
      expect(excelSerial(DateTime.utc(2026, 11, 29)), 46355);
    });
  });

  group('PDF', () {
    late ExportFile file;
    late PdfText text;
    setUpAll(() async {
      file = await buildFormPdf(
        sampleSnapshot(withCoverages: true),
        exportedBy: 'Ana Martins',
        now: exportedAt,
      );
      text = extractPdfText(file.bytes);
    });

    test('A4 de 2 páginas, com fontes embebidas', () {
      expect(String.fromCharCodes(file.bytes.take(5)), '%PDF-');
      expect(text.pages, hasLength(2));
      expect(text.raw, contains('/MediaBox[0 0 595.27559 841.88976]'));
      expect(
        RegExp('/FontFile2').allMatches(text.raw).length,
        greaterThanOrEqualTo(4),
      );
      // Só fontes embebidas: nada das 14 fontes base do PDF.
      expect(text.raw, isNot(contains('/Type1')));
    });

    test('cabeçalho, nota e rodapé', () {
      final p1 = text.flatPages[0].replaceAll('\u00A0', ' ');
      expect(p1, contains('Ficha de Automóvel'));
      expect(
        p1,
        contains(
          'Ribeira Seguros · Ana Martins · exportada a 30 nov 2026, 15:42',
        ),
      );
      expect(p1, contains('automovel-2026-11-30.pdf'));
      expect(p1, contains('Página 1 de 2'));
      expect(text.flatPages[1], contains('Página 2 de 2'));
      expect(p1, contains('2 pontos por resolver.'));
      expect(p1, contains('Data de início pretendida: em falta'));
      expect(p1, contains('Exportado mesmo assim por Ana Martins.'));
      expect(text.flat, contains('Ficha gerada no navegador do mediador'));
      expect(text.flat, contains('não fica guardada'));
    });

    test('valores, acentos, euros, datas e origem', () {
      final t = text.flat;
      for (final s in [
        'Tomador',
        'Maria do Carmo Figueiredo',
        'Lido de Cartão de Cidadão · confirmado',
        '013456789', // zeros à esquerda
        '14/03/1958',
        'Escolhido pelo mediador · confirmado',
        'Rua de Santa Catarina, 312, 3.º Esq.',
        '4000-447 Porto',
        'Escrito pelo cliente · confirmado',
        'EM FALTA',
        'Não preenchida: sem condições particulares neste pedido.',
        'Capital 185 000,00 € · Franquia 150,00 €',
        'Vidros · Capital 50 000,00 € · Franquia 5%',
        'POR ASSOCIAR',
        'Lido de Certificado de matrícula, p. 1',
        '15/05/2019',
        'Preço máximo: 450 €.',
        'assistência em viagem',
        'Não', // sim/nao
        '1 de 2 obrigatórios confirmados',
      ]) {
        expect(t, contains(s), reason: s);
      }
    });

    test('texto que parece fórmula sai tal como está', () {
      expect(text.flat, contains('=HYPERLINK("http://x")'));
    });

    test('documentos recebidos, com nomes longos inteiros', () {
      final t = text.flatPages[1].replaceAll('\u00A0', ' ');
      expect(t, contains('Documentos recebidos'));
      expect(t, contains('3 documentos · 1 dado'));
      expect(t, contains('Dados do tomador (Cartão de Cidadão)'));
      expect(t, contains('CC frente.jpg, CC verso.jpg'));
      expect(t, contains('29 nov 2026'));
      expect(t, contains('Respondido'));
      // Quebra em qualquer carácter, sem cortar: junto, o nome está completo.
      expect(t.replaceAll(' ', ''), contains(longName));
    });
  });

  test(
    'PDF sem nada preenchido nem coberturas: 1 página e frases de vazio',
    () async {
      final s = FormSnapshot(
        detail: detail(),
        fields: const [],
        coverages: const [],
        documents: const [],
        status: null,
      );
      final f = await buildFormPdf(s, now: exportedAt);
      final t = extractPdfText(f.bytes);
      expect(t.pages, hasLength(1));
      expect(t.flat, contains('Ficha de Automóvel'));
      expect(t.flat, contains('Sem coberturas lidas.'));
      expect(t.flat, isNot(contains('por resolver')));
      expect(t.flat, isNot(contains('Exportado mesmo assim')));
    },
  );

  group('Excel', () {
    late ExportFile file;
    late Workbook wb;
    setUpAll(() async {
      file = await buildFormXlsx(
        sampleSnapshot(withCoverages: true),
        now: exportedAt,
      );
      wb = readXlsx(file.bytes);
    });

    test('3 folhas, pela ordem, com cabeçalhos', () {
      expect(
        [for (final s in wb.sheets) s.name],
        ['Ficha', 'Documentos', 'Coberturas'],
      );
      expect(wb.sheet('Ficha').header, [
        'Bloco',
        'Campo',
        'Valor',
        'Origem',
        'Estado',
      ]);
      expect(wb.sheet('Documentos').header, [
        'Item',
        'Natureza',
        'Ficheiros',
        'Recebido',
        'Estado',
        'Leitura',
      ]);
      expect(wb.sheet('Coberturas').header, [
        'Cobertura',
        'Texto lido',
        'Capital',
        'Franquia',
        'Origem',
        'Estado',
      ]);
    });

    test('cabeçalho fixo e filtro automático', () {
      for (final s in wb.sheets) {
        final pane = s.doc.findAllElements('pane').single;
        expect(pane.getAttribute('state'), 'frozen');
        expect(pane.getAttribute('ySplit'), '1');
        expect(s.doc.findAllElements('autoFilter'), hasLength(1));
      }
    });

    test('Ficha: uma linha por campo, pela ordem da ficha', () {
      final f = wb.sheet('Ficha');
      final labels = [for (final r in f.rows.skip(1)) col(r, 'B')!.value];
      expect(labels.take(6), [
        'Nome completo',
        'NIF',
        'Data de nascimento',
        'Morada',
        'Telefone',
        'Tipo',
      ]);
      final nome = f.rowWhere('B', 'Nome completo')!;
      expect(col(nome, 'A')!.value, 'Tomador');
      expect(col(nome, 'C')!.value, 'Maria do Carmo Figueiredo');
      expect(col(nome, 'D')!.value, 'Lido de Cartão de Cidadão');
      expect(col(nome, 'E')!.value, 'Confirmado');
      // Campos vazios e em falta ficam com Estado e sem valor.
      final falta = f.rowWhere('B', 'Data de início pretendida')!;
      expect(col(falta, 'E')!.value, 'Em falta');
      expect(
        wb.xf(col(falta, 'E')!.style).getAttribute('fontId'),
        '1',
        reason: 'negrito',
      );
      // Sem valor nem origem: só bloco, campo e estado.
      expect(falta, hasLength(3));
      expect(col(f.rowWhere('B', 'Telefone')!, 'E')!.value, 'Vazio');
    });

    test('NIF como texto, sem perder zeros (5.4)', () {
      final c = col(wb.sheet('Ficha').rowWhere('B', 'NIF')!, 'C')!;
      expect(c.type, 'inlineStr');
      expect(c.value, '013456789');
    });

    test('datas como data e euros como número com formato (5.4)', () {
      final nasc = wb.sheet('Ficha').rowWhere('B', 'Data de nascimento')![2];
      expect(nasc.type, 'n');
      expect(nasc.number, 21258); // 14/03/1958
      expect(wb.numFmt(nasc.style), 'dd/mm/yyyy');

      final cob = wb.sheet('Coberturas');
      final danos = cob.rows[1];
      expect(col(danos, 'A')!.value, 'Danos próprios');
      expect(col(danos, 'B')!.value, 'Choque, Colisão e Capotamento');
      expect(col(danos, 'C')!.number, 185000);
      expect(wb.numFmt(col(danos, 'C')!.style), contains('€'));
      expect(wb.numFmt(col(danos, 'C')!.style), contains('0.00'));
      expect(col(danos, 'D')!.number, 150);
      expect(col(danos, 'E')!.value, 'Lido de Condições particulares, p. 2');
      expect(col(danos, 'F')!.value, 'Confirmado');

      final vidros = cob.rows[2];
      expect(col(vidros, 'C')!.number, 50000); // "50000" sem cêntimos
      expect(col(vidros, 'D')!.number, closeTo(0.05, 1e-9)); // 5%
      expect(wb.numFmt(col(vidros, 'D')!.style), '9');

      final sismos = cob.rows[3];
      expect(col(sismos, 'A')!.value, 'Não reconhecida');
      expect(col(sismos, 'F')!.value, 'Por associar');

      final docs = wb.sheet('Documentos');
      final carta = docs.rowWhere('A', 'Carta de condução')!;
      expect(col(carta, 'D')!.number, 46355); // 29/11/2026
      expect(wb.numFmt(col(carta, 'D')!.style), 'dd/mm/yyyy');
    });

    test('texto que começa por = + - @ é literal (5.5)', () {
      final c = col(wb.sheet('Ficha').rowWhere('B', 'Observações')!, 'C')!;
      expect(c.type, 'inlineStr');
      expect(c.value, '=HYPERLINK("http://x")');
      expect(wb.quotePrefix(c.style), isTrue);
      for (final s in wb.sheets) {
        expect(s.doc.findAllElements('f'), isEmpty, reason: 'sem fórmulas');
      }
    });

    test('acentos, º e € intactos; sim/não por extenso', () {
      final f = wb.sheet('Ficha');
      expect(col(f.rowWhere('B', 'Morada')!, 'C')!.value, contains('3.º Esq.'));
      expect(
        col(f.rowWhere('B', 'Coberturas pretendidas')!, 'C')!.value,
        contains('assistência em viagem'),
      );
      expect(
        col(f.rowWhere('B', 'Coberturas pretendidas')!, 'C')!.value,
        contains('450 €'),
      );
      expect(
        col(f.rowWhere('B', 'Condutor diferente do tomador')!, 'C')!.value,
        'Não',
      );
    });

    test('Documentos: ficheiros, leitura e dados', () {
      final d = wb.sheet('Documentos');
      expect(d.rows, hasLength(5));
      final cc = d.rowWhere('A', 'Dados do tomador (Cartão de Cidadão)')!;
      expect(col(cc, 'B')!.value, 'Documento');
      expect(col(cc, 'C')!.value, 'CC frente.jpg; CC verso.jpg');
      expect(col(cc, 'E')!.value, 'Respondido');
      expect(col(cc, 'F')!.value, 'Lido · 1 campo');
      final dua = d.rowWhere('A', 'Documento Único Automóvel (DUA / livrete)')!;
      expect(col(dua, 'F')!.value, 'Lido · 2 campos');
      expect(
        col(d.rowWhere('A', 'Carta de condução')!, 'F')!.value,
        'Não lido automaticamente',
      );
      expect(
        col(d.rowWhere('A', 'Coberturas pretendidas')!, 'B')!.value,
        'Dado',
      );
      expect(col(d.rowWhere('A', 'Carta de condução')!, 'C')!.value, longName);
    });

    test('é um .xlsx válido: partes e relações todas presentes', () {
      final names = {for (final f in wb.archive.files) f.name};
      expect(
        names,
        containsAll([
          '[Content_Types].xml',
          '_rels/.rels',
          'xl/workbook.xml',
          'xl/_rels/workbook.xml.rels',
          'xl/styles.xml',
          'xl/worksheets/sheet1.xml',
          'xl/worksheets/sheet2.xml',
          'xl/worksheets/sheet3.xml',
        ]),
      );
      // Todos os estilos usados existem.
      final xfs = wb.styles
          .findAllElements('cellXfs')
          .first
          .findElements('xf')
          .length;
      for (final s in wb.sheets) {
        for (final r in s.rows) {
          for (final c in r) {
            expect(c.style, lessThan(xfs));
          }
        }
      }
    });
  });

  group('revisão por item', () {
    const reviews = {
      'i1': ExportReview.accepted,
      'i2': ExportReview.reopened,
      'i3': ExportReview.toReview,
    };

    test('com mapa: coluna Revisão no PDF e no Excel', () async {
      final s = sampleSnapshot();
      final pdf = await buildFormPdf(s, reviews: reviews, now: exportedAt);
      final t = extractPdfText(pdf.bytes).flat;
      expect(t, contains('Item Ficheiros Recebido Revisão'));
      expect(t, contains('Aceite'));
      expect(t, contains('Pedido de novo'));
      expect(t, contains('Por rever'));
      // O item 'i4' não está no mapa: cai no estado da resposta.
      expect('Respondido'.allMatches(t).length, 1);

      final x = await buildFormXlsx(s, reviews: reviews, now: exportedAt);
      final d = readXlsx(x.bytes).sheet('Documentos');
      expect(d.header[4], 'Revisão');
      expect(
        col(
          d.rowWhere('A', 'Dados do tomador (Cartão de Cidadão)')!,
          'E',
        )!.value,
        'Aceite',
      );
      expect(
        col(d.rowWhere('A', 'Carta de condução')!, 'E')!.value,
        'Pedido de novo',
      );
      expect(
        col(
          d.rowWhere('A', 'Documento Único Automóvel (DUA / livrete)')!,
          'E',
        )!.value,
        'Por rever',
      );
      // Item sem decisão no mapa: cai no estado da resposta.
      expect(
        col(d.rowWhere('A', 'Coberturas pretendidas')!, 'E')!.value,
        'Respondido',
      );
    });

    test('sem mapa: coluna Estado', () async {
      final s = sampleSnapshot();
      final pdf = await buildFormPdf(s, now: exportedAt);
      expect(
        extractPdfText(pdf.bytes).flat,
        contains('Item Ficheiros Recebido Estado'),
      );
      final x = await buildFormXlsx(s, now: exportedAt);
      expect(readXlsx(x.bytes).sheet('Documentos').header[4], 'Estado');
    });
  });

  test('gera exemplos em test/features/export/out/', () async {
    final dir = Directory('test/features/export/out')
      ..createSync(recursive: true);
    final s = sampleSnapshot(withCoverages: true);
    final pdf = await buildFormPdf(
      s,
      exportedBy: 'Ana Martins',
      now: exportedAt,
    );
    final xlsx = await buildFormXlsx(
      s,
      exportedBy: 'Ana Martins',
      now: exportedAt,
    );
    File('${dir.path}/${pdf.fileName}').writeAsBytesSync(pdf.bytes);
    File('${dir.path}/${xlsx.fileName}').writeAsBytesSync(xlsx.bytes);
  });
}
