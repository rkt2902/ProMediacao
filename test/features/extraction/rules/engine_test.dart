// Texto e caixas: agrupar itens em linhas, caixas dos valores, valor na linha
// de baixo por posição, payload do `save_document_reading`.

import 'package:flutter_test/flutter_test.dart';
import 'package:promediacao/features/extraction/rules/rules.dart';

import 'fixture_support.dart';

TextItem _i(String t, double x, double y, double w, {double h = 0.02}) =>
    TextItem(t, BoxRect(x, y, w, h));

void main() {
  group('PageText.fromItems', () {
    test('agrupa por posição vertical e ordena da esquerda para a direita', () {
      final p = PageText.fromItems(1, [
        _i('412,37 €', 0.5, 0.101, 0.1),
        _i('Prémio Total', 0.1, 0.1, 0.2),
        _i('Apólice', 0.1, 0.2, 0.1),
      ]);
      expect(p.lines.length, 2);
      expect(p.lines[0].text, 'Prémio Total 412,37 €');
      expect(p.lines[1].text, 'Apólice');
    });

    test('itens sem caixa ficam cada um na sua linha', () {
      final p = PageText.fromItems(1, [
        const TextItem('a'),
        const TextItem('b'),
      ]);
      expect(p.lines.length, 2);
    });
  });

  group('caixas', () {
    test('a caixa do valor sai da posição do troço do valor', () {
      final doc = DocText([
        PageText.fromItems(2, [
          _i('Prémio Total', 0.1, 0.4, 0.2),
          _i('412,37 €', 0.6, 0.4, 0.1),
        ]),
      ]);
      final r = readDocument(
        DocText([
          PageText(1, [TextLine.plain('Fidelidade CONDIÇÕES PARTICULARES')]),
          doc.pages.single,
        ]),
        insuranceTypeCode: 'automovel',
        now: testNow,
      );
      final f = r.field('apolice.premio')!;
      expect(f.value, '412,37');
      expect(f.page, 2);
      expect(f.box!.x, closeTo(0.6, 0.02));
      expect(f.box!.w, closeTo(0.1, 0.02));
      final json = f.toJson();
      expect((json['box'] as Map)['x'], isA<double>());
    });

    test('valor na linha de baixo, por posição horizontal (colunas do CC)', () {
      final doc = DocText([
        PageText.fromItems(1, [
          _i('CARTÃO DE CIDADÃO', 0.05, 0.05, 0.4),
          _i('Sexo / Sex', 0.05, 0.3, 0.12),
          _i('Nacionalidade', 0.30, 0.3, 0.15),
          _i('Data de nascimento', 0.55, 0.3, 0.2),
          _i('F', 0.06, 0.34, 0.02),
          _i('PRT', 0.31, 0.34, 0.05),
          _i('30 07 1995', 0.56, 0.34, 0.12),
        ]),
      ], source: TextSource.ocr);
      final r = readDocument(doc, hint: DocFamily.cc, now: testNow);
      expect(r.valueOf('tomador.sexo'), 'F');
      expect(r.valueOf('tomador.nacionalidade'), 'PRT');
      expect(r.valueOf('tomador.data_nascimento'), '30/07/1995');
      // Sem MRZ validada, texto de OCR é ocr_photo.
      expect(r.field('tomador.sexo')!.method, ReadMethod.ocrPhoto);
    });
  });

  group('payload de save_document_reading', () {
    test('forma do contrato e limites', () {
      final r = readFixture(fixture('cp_auto_fidelidade.txt'));
      final p = r.toPayload();
      expect(p['status'], 'lido');
      expect(p['doc_type'], 'condicoes_particulares');
      expect(p['method'], 'pdf_text');
      final fields = p['fields'] as List;
      expect(fields.length, lessThanOrEqualTo(200));
      for (final f in fields.cast<Map>()) {
        expect(f['key'], isA<String>());
        expect(f['value'], isA<String>());
        expect(f['page'], isA<int>());
        expect(f['method'], isIn(['pdf_text', 'ocr_mrz', 'ocr_photo']));
        expect((f['label'] as String?)?.length ?? 0, lessThanOrEqualTo(100));
      }
      final cov = p['coverages'] as List;
      expect(cov.length, 5);
      expect((cov.first as Map)['canonical_key'], 'responsabilidade_civil');
      expect((cov.first as Map)['capital'], '50000000,00');
    });

    test('só valores e rótulos: nenhum valor vai como rótulo de cobertura', () {
      final r = readFixture(fixture('cp_mrh_allianz_1.txt'));
      for (final c in r.coverages) {
        expect(labelLooksLikeValue(c.readLabel), isFalse, reason: c.readLabel);
      }
    });

    test('documento sem leitura: sem campos', () {
      final p = readFixture(fixture('recibo_desconhecido.txt')).toPayload();
      expect(p['status'], 'sem_leitura');
      expect(p['fields'], isEmpty);
    });

    test(
      'formatos canónicos: todos os campos enviados passam o validador do servidor',
      () {
        var n = 0;
        for (final f in loadFixtures()) {
          final r = readFixture(f);
          for (final x in r.fields.where((x) => x.valid)) {
            expect(
              Validators.serverAccepts(x.validator, x.value, now: testNow),
              isTrue,
              reason: '${f.file} ${x.key}=${x.value}',
            );
            n++;
          }
        }
        expect(n, greaterThan(150));
      },
    );

    test('método ocr_photo: carta e DUA em foto, sempre', () {
      for (final f in loadFixtures().where(
        (f) =>
            f.kind.startsWith('carta') ||
            (f.kind == 'dua' && f.meta['source'] == 'ocr'),
      )) {
        final r = readFixture(f);
        expect(r.fields, isNotEmpty, reason: f.file);
        expect(
          r.fields.every((x) => x.method == ReadMethod.ocrPhoto),
          isTrue,
          reason: f.file,
        );
        expect(r.toPayload()['method'], 'ocr_photo');
      }
    });
  });

  group('regras gerais', () {
    test('nunca preenche saúde nem lê filiação', () {
      final r = readFixture(fixture('cc_verso_a.txt'));
      for (final x in r.fields) {
        expect(x.value.toLowerCase(), isNot(contains('fictício pai')));
      }
      expect(r.fields.map((f) => f.key), isNot(contains('vida.nota_saude')));
    });

    test('toda a chave lida existe no catálogo de campos da 004a', () {
      const catalog = {
        'tomador.nome_completo',
        'tomador.sexo',
        'tomador.nacionalidade',
        'tomador.nif',
        'tomador.data_nascimento',
        'tomador.morada',
        'tomador.doc_numero',
        'tomador.doc_validade',
        'tomador.seguranca_social',
        'tomador.utente_saude',
        'apolice.seguradora',
        'apolice.numero',
        'apolice.data_inicio',
        'apolice.data_fim',
        'apolice.premio',
        'veiculo.matricula',
        'veiculo.vin',
        'veiculo.marca_modelo',
        'veiculo.data_matricula',
        'carta.numero',
        'carta.data_emissao',
        'carta.validade',
        'carta.data_categoria_b',
        'sinistralidade.seguradora_anterior',
        'sinistralidade.anos_sem_sinistros',
        'sinistralidade.sinistros_culpa',
        'sinistralidade.data_emissao',
        'imovel.morada_risco',
        'imovel.area_m2',
        'imovel.ano_construcao',
        'imovel.artigo_matricial',
        'imovel.capital_edificio',
        'imovel.capital_recheio',
        'vida.capital',
        'vida.prazo_anos',
      };
      for (final f in loadFixtures()) {
        for (final x in readFixture(f).fields) {
          expect(catalog, contains(x.key), reason: '${f.file}: ${x.key}');
        }
      }
    });
  });
}
