// Critérios 4.2, 4.9 e 4.24: leitura campo a campo dos fixtures sintéticos,
// 100% certo. Cada fixture declara os campos esperados.

import 'package:flutter_test/flutter_test.dart';
import 'package:promediacao/features/extraction/rules/rules.dart';

import 'fixture_support.dart';

void main() {
  final all = loadFixtures();

  group('4.2/4.9 leitura campo a campo (100% nos sintéticos)', () {
    for (final f in all.where((f) => f.meta.containsKey('expected'))) {
      test(f.file, () {
        final r = readFixture(f);
        final got = {
          for (final x in r.fields.where((x) => x.valid)) x.key: x.value,
        };
        // Cada campo esperado, com o valor certo.
        for (final e in f.expected.entries) {
          expect(got[e.key], e.value, reason: '${f.file}: ${e.key}');
        }
        // "Exatamente a lista de campos" (4.2): nada a mais.
        if (f.exact) {
          expect(got.keys.toSet(), f.expected.keys.toSet(), reason: f.file);
        }
        // Método de leitura.
        final methods = f.meta['methods'] as String?;
        if (methods != null) {
          for (final x in r.fields.where((x) => x.valid)) {
            expect(x.method.code, methods, reason: '${f.file}: ${x.key}');
          }
        }
        // Sem chaves proibidas (valor recusado ou implausível).
        for (final k in (f.meta['no_keys'] as List? ?? const [])) {
          expect(
            got.containsKey(k),
            isFalse,
            reason: '${f.file}: $k não devia preencher',
          );
        }
        // Avisos.
        for (final w in (f.meta['warnings'] as List? ?? const [])) {
          expect(r.warnings, contains(w), reason: f.file);
        }
        // Estado e tipo.
        expect(r.docType, isNotEmpty);
        expect(RegExp(r'^[a-z0-9_]+$').hasMatch(r.docType), isTrue);
      });
    }
  });

  group('4.3 valor inválido não preenche, fica candidato inválido', () {
    for (final f in all.where((f) => f.meta.containsKey('invalid_keys'))) {
      test(f.file, () {
        final r = readFixture(f);
        for (final k in (f.meta['invalid_keys'] as List)) {
          final fld = r.field(k as String);
          final filled = fld != null && fld.valid;
          expect(filled, isFalse, reason: '${f.file}: $k não pode preencher');
        }
      });
    }

    test('NIF com checksum errado: candidato inválido, vai no payload', () {
      final r = readFixture(fixture('cc_verso_nif_invalido.txt'));
      final nif = r.field('tomador.nif');
      expect(nif, isNotNull);
      expect(nif!.valid, isFalse);
      expect(nif.serverAccepts, isFalse);
      expect(nif.sendable, isTrue);
      final keys = (r.toPayload()['fields'] as List).map(
        (e) => (e as Map)['key'],
      );
      expect(keys, contains('tomador.nif'));
    });

    test('VIN com 15 caracteres: candidato inválido', () {
      final r = readFixture(fixture('dua_foto_vin_invalido.txt'));
      final v = r.field('veiculo.vin');
      expect(v, isNotNull);
      expect(v!.valid, isFalse);
      expect(v.sendable, isTrue);
    });

    test(
      'valores implausíveis que o servidor aceitaria não vão no payload',
      () {
        final r = readFixture(fixture('caderneta_implausivel.txt'));
        final area = r.field('imovel.area_m2');
        expect(area == null || !area.sendable, isTrue);
        // Ano 1700: o servidor recusa -> vai como candidato inválido.
        final ano = r.field('imovel.ano_construcao');
        expect(ano, isNotNull);
        expect(ano!.valid, isFalse);
        expect(ano.sendable, isTrue);
        final dob = readFixture(fixture('carta_frente_dob_implausivel.txt'));
        expect(dob.field('tomador.data_nascimento'), isNull);
      },
    );
  });

  group('4.24 o tipo reconhece-se pelo texto', () {
    final expectedFamily = <String, DocFamily>{
      'cc': DocFamily.cc,
      'cc_verso': DocFamily.cc,
      'cc_frente': DocFamily.cc,
      'caderneta_predial': DocFamily.cadernetaPredial,
      'dua': DocFamily.dua,
      'carta_frente': DocFamily.cartaConducao,
      'carta_verso': DocFamily.cartaConducao,
      'condicoes_particulares': DocFamily.condicoesParticulares,
      'sinistralidade': DocFamily.sinistralidade,
      'domicilio_fiscal': DocFamily.domicilioFiscal,
      'desconhecido': DocFamily.unknown,
    };
    for (final f in all) {
      test(f.file, () {
        final g = recognizeDocType(f.doc, now: testNow);
        expect(
          g.family,
          expectedFamily[f.kind],
          reason: '${f.file} ${g.scores}',
        );
        if (f.kind != 'desconhecido') {
          expect(g.confidence, isNot(Confidence.none), reason: f.file);
        }
      });
    }

    test(
      'alta confiança noutro tipo contradiz o pedido; sem confiança não',
      () {
        final caderneta = recognizeDocType(fixture('caderneta_a.txt').doc);
        expect(caderneta.contradicts(DocFamily.cc), isTrue);
        expect(caderneta.contradicts(DocFamily.cadernetaPredial), isFalse);
        final recibo = recognizeDocType(fixture('recibo_desconhecido.txt').doc);
        expect(recibo.contradicts(DocFamily.cc), isFalse);
      },
    );

    test('tipo desconhecido: sem leitura (4.5), nenhum campo', () {
      final r = readFixture(fixture('recibo_desconhecido.txt'));
      expect(r.status, ReadingStatus.semLeitura);
      expect(r.fields, isEmpty);
      expect(r.docType, 'desconhecido');
    });

    test('documento vazio: sem leitura', () {
      final r = readDocument(DocText.fromPlainText(''));
      expect(r.status, ReadingStatus.semLeitura);
    });

    test('o item não decide: CC no sítio errado lê-se como CC', () {
      final r = readDocument(
        fixture('cc_verso_a.txt').doc,
        hint: DocFamily.dua,
        now: testNow,
      );
      expect(r.docType, 'cc_verso');
    });
  });

  group('4.13 a 4.14 condições particulares', () {
    for (final f in all.where((f) => f.kind == 'condicoes_particulares')) {
      test('${f.file}: seguradora e coberturas canónicas', () {
        final r = readFixture(f);
        expect(r.insurerKey, f.insurer);
        expect(r.status, ReadingStatus.lido);
        final cov = (f.meta['coverages'] as List?) ?? const [];
        expect(r.coverages.length, cov.length, reason: '${r.coverages}');
        for (var i = 0; i < cov.length; i++) {
          final e = cov[i] as Map;
          final c = r.coverages[i];
          expect(
            c.canonicalKey,
            e['canonical_key'],
            reason: '${f.file} #$i $c',
          );
          if (e['read_label'] != null) expect(c.readLabel, e['read_label']);
          expect(c.capital, e['capital'], reason: '${f.file} #$i capital');
          expect(c.franchise, e['franchise'], reason: '${f.file} #$i franquia');
        }
      });
    }

    test('seguradora não reconhecida: aviso e só a camada genérica', () {
      final r = readDocument(
        DocText.fromPlainText(
          'CONDIÇÕES PARTICULARES\nApólice n.º: 123\nPrémio Total: 100,00 €\nData de Início: 01/01/2026',
        ),
        insuranceTypeCode: 'automovel',
        now: testNow,
      );
      expect(r.insurerKey, isNull);
      expect(r.warnings, contains('seguradora_nao_reconhecida'));
      expect(r.valueOf('apolice.premio'), '100,00');
      expect(r.field('apolice.seguradora'), isNull);
    });

    test('só rótulos: valor sem rótulo reconhecível não se atribui', () {
      final r = readDocument(
        DocText.fromPlainText(
          'Fidelidade\nCONDIÇÕES PARTICULARES\nMontante estranho: 99.000,00 €\n99.000,00 €\nOutra coisa 50 €',
        ),
        insuranceTypeCode: 'multirriscos_habitacao',
        now: testNow,
      );
      expect(r.field('imovel.capital_edificio'), isNull);
      expect(r.field('imovel.capital_recheio'), isNull);
      expect(r.field('apolice.premio'), isNull);
    });
  });
}
