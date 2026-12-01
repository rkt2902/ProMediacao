// Critérios 4.15 a 4.17: regras do escritório (só rótulos) e relatório antes
// e depois de ensinar o perfil da seguradora.

import 'package:flutter_test/flutter_test.dart';
import 'package:promediacao/features/extraction/rules/rules.dart';

import 'fixture_support.dart';

const _type = 'multirriscos_habitacao';

double _score(ReadingResult r, Map<String, dynamic> keyFields) {
  var ok = 0;
  keyFields.forEach((k, v) {
    if (r.valueOf(k) == v) ok++;
  });
  return ok / keyFields.length;
}

void main() {
  final cps = loadFixtures().where((f) => f.fixtureIsMrh).toList();
  final insurers = {for (final f in cps) f.insurer!};

  test('há 3 seguradoras com 2 documentos cada', () {
    expect(insurers.length, 3);
    for (final i in insurers) {
      expect(cps.where((f) => f.insurer == i).length, 2);
    }
  });

  group('4.12 só com o dicionário comum', () {
    for (final f in cps) {
      test('${f.file}: tomador, morada, capital do recheio e coberturas', () {
        final r = readFixture(f);
        final exp = Map<String, dynamic>.from(f.meta['expected_dict'] as Map);
        exp.forEach((k, v) => expect(r.valueOf(k), v, reason: '${f.file} $k'));
        expect(r.method, ReadMethod.pdfText);
        for (final x in r.fields) {
          expect(x.method, ReadMethod.pdfText);
          expect(x.page, greaterThanOrEqualTo(1));
        }
      });
    }
  });

  group('4.17 relatório por seguradora (antes e depois do perfil)', () {
    final lines = <String>[];
    for (final ins in insurers) {
      test('$ins: >= 80% só com o dicionário e 100% depois do perfil', () {
        final docs = cps.where((f) => f.insurer == ins).toList();
        final keyFields = Map<String, dynamic>.from(
          docs.first.meta['key_fields'] as Map,
        );
        final before = [
          for (final d in docs)
            _score(
              readFixture(d),
              d.meta['key_fields'] as Map<String, dynamic>,
            ),
        ];
        final avgBefore = before.reduce((a, b) => a + b) / before.length;
        expect(avgBefore, greaterThanOrEqualTo(0.8), reason: ins);

        // O mediador corrige o 1.º documento: "Valor Seguro ... é o capital do edifício".
        final label = docs.first.meta['rule_label'] as String;
        final rule = InsurerRule(
          insurerKey: ins,
          insuranceTypeCode: _type,
          sourceLabel: label,
          targetKind: 'campo',
          targetKey: 'imovel.capital_edificio',
        );
        expect(
          isValidRuleLabel(rule.sourceLabel),
          isTrue,
          reason: 'só rótulo, sem valor',
        );
        expect(keyFields.length, 6);

        final after = [
          for (final d in docs)
            _score(
              readFixture(d, rules: [rule]),
              d.meta['key_fields'] as Map<String, dynamic>,
            ),
        ];
        expect(after, everyElement(1.0), reason: '$ins depois do perfil');
        lines.add('$ins antes ${(avgBefore * 100).round()}% depois 100%');
      });
    }
    tearDownAll(() {
      // ignore: avoid_print
      print(
        'Relatório 4.17 (sintéticas; cobertura real não provada):\n${lines.join('\n')}',
      );
    });
  });

  group('4.16 o 2.º documento da mesma seguradora sai certo', () {
    for (final ins in insurers) {
      test(ins, () {
        final docs = cps.where((f) => f.insurer == ins).toList();
        final rule = InsurerRule(
          insurerKey: ins,
          insuranceTypeCode: _type,
          sourceLabel: docs.first.meta['rule_label'] as String,
          targetKind: 'campo',
          targetKey: 'imovel.capital_edificio',
        );
        final second = docs[1];
        final without = readFixture(second);
        expect(without.valueOf('imovel.capital_edificio'), isNull);
        final r = readFixture(second, rules: [rule]);
        final f = r.field('imovel.capital_edificio')!;
        expect(
          f.value,
          (second.meta['key_fields'] as Map)['imovel.capital_edificio'],
        );
        expect(f.method, ReadMethod.pdfText); // "Lido de <documento>"
        expect(f.label, second.meta['rule_label']);
      });
    }
  });

  group('4.15 regra: só rótulo, sem valor; por seguradora e tipo', () {
    test('rótulos com forma de valor são recusados (espelho do servidor)', () {
      for (final bad in [
        'Capital 185.000,00 €',
        '123456789 NIF',
        '01/02/2026',
        '45-XY-12',
        'PT50000201231234567890154',
        'a@b.pt',
        '412,37',
        '1',
        'x',
      ]) {
        expect(isValidRuleLabel(bad), isFalse, reason: bad);
      }
      for (final ok in [
        'Valor Seguro do Edifício',
        'Capital Seguro Imóvel',
        'Franquia (Danos Próprios)',
      ]) {
        expect(isValidRuleLabel(ok), isTrue, reason: ok);
      }
    });

    test('regra de outra seguradora ou de outro tipo não se aplica', () {
      final f = cps.firstWhere((f) => f.insurer == 'ageas');
      final other = InsurerRule(
        insurerKey: 'allianz',
        insuranceTypeCode: _type,
        sourceLabel: 'Valor Seguro do Edifício',
        targetKind: 'campo',
        targetKey: 'imovel.capital_edificio',
      );
      expect(
        readFixture(f, rules: [other]).field('imovel.capital_edificio'),
        isNull,
      );
      final otherType = InsurerRule(
        insurerKey: 'ageas',
        insuranceTypeCode: 'vida',
        sourceLabel: 'Valor Seguro do Edifício',
        targetKind: 'campo',
        targetKey: 'imovel.capital_edificio',
      );
      expect(
        readFixture(f, rules: [otherType]).field('imovel.capital_edificio'),
        isNull,
      );
    });

    test('regra com rótulo com forma de valor é ignorada pelo motor', () {
      final f = cps.firstWhere((f) => f.insurer == 'ageas');
      final bad = InsurerRule(
        insurerKey: 'ageas',
        insuranceTypeCode: _type,
        sourceLabel: 'Valor Seguro do Edifício 150.000,00 €',
        targetKind: 'campo',
        targetKey: 'imovel.capital_edificio',
      );
      expect(
        readFixture(f, rules: [bad]).field('imovel.capital_edificio'),
        isNull,
      );
    });

    test('regra de cobertura associa a linha não reconhecida', () {
      final f = cps.firstWhere((f) => f.insurer == 'fidelidade');
      final before = readFixture(f).coverages.last;
      expect(before.canonicalKey, isNull);
      expect(before.readLabel, 'Cobertura Especial Lar Plus');
      final rule = InsurerRule(
        insurerKey: 'fidelidade',
        insuranceTypeCode: _type,
        sourceLabel: 'Cobertura Especial Lar Plus',
        targetKind: 'cobertura',
        targetKey: 'assistencia_lar',
      );
      final after = readFixture(f, rules: [rule]).coverages.last;
      expect(after.canonicalKey, 'assistencia_lar');
      expect(after.capital, '10000,00');
    });

    test(
      'a leitura não produz valores nas regras: o resultado só tem o que está no documento',
      () {
        final f = cps.first;
        final r = readFixture(f);
        for (final c in r.coverages) {
          expect(c.readLabel, isNot(matches(RegExp(r'\d{5}'))));
        }
      },
    );
  });
}

extension on Fixture {
  bool get fixtureIsMrh => file.startsWith('cp_mrh_');
}
