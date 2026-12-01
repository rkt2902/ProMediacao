// Cruzamento entre documentos e conflitos (4.18, 4.25, 3.8).

import 'package:flutter_test/flutter_test.dart';
import 'package:promediacao/features/extraction/rules/rules.dart';

import 'fixture_support.dart';

ReadingResult _r(String f) => readFixture(fixture(f));

void main() {
  group('carta <-> CC (nome e data de nascimento)', () {
    test(
      'iguais (acentos e ordem ignorados): sem conflito, texto uniformizado',
      () {
        final out = crossCheck([
          _r('carta_frente_b.txt'),
          _r('cc_ambos_b.txt'),
        ]);
        expect(out.hasConflicts, isFalse);
        // O servidor compara por minúsculas: o texto da carta passa a ser o do CC.
        expect(
          out.harmonized[0].valueOf('tomador.nome_completo'),
          'ANA GONÇALVES',
        );
        expect(
          out.harmonized[1].valueOf('tomador.nome_completo'),
          'ANA GONÇALVES',
        );
        expect(
          out.harmonized[0].valueOf('tomador.data_nascimento'),
          '30/07/1995',
        );
      },
    );

    test('nome diferente: conflito visível, nada é escolhido', () {
      final out = crossCheck([_r('carta_frente_a.txt'), _r('cc_ambos_a.txt')]);
      expect(out.conflicts.map((c) => c.key), ['tomador.nome_completo']);
      final c = out.conflicts.single;
      expect(
        c.values.map((v) => v.value),
        containsAll(['JOAO PEDRO TESTE FERREIRA', 'JOÃO PEDRO FERREIRA']),
      );
      expect(
        c.values.map((v) => v.docType),
        containsAll(['carta_frente', 'cc']),
      );
      // Os valores originais ficam como estavam.
      expect(
        out.harmonized[0].valueOf('tomador.nome_completo'),
        'JOAO PEDRO TESTE FERREIRA',
      );
    });

    test('data de nascimento diferente: conflito', () {
      final carta = readDocument(
        DocText.fromPlainText(
          'CARTA DE CONDUÇÃO\n1. GONCALVES\n2. ANA\n3. 31.07.1995  LISBOA\n4a. 22.01.2023  4b. 22.01.2038\n5. P-3456789 4',
          source: TextSource.ocr,
        ),
        now: testNow,
      );
      final out = crossCheck([carta, _r('cc_ambos_b.txt')]);
      expect(out.conflicts.map((c) => c.key), ['tomador.data_nascimento']);
    });

    test('só a carta (sem CC): nada a cruzar', () {
      expect(
        crossCheck([
          _r('carta_frente_a.txt'),
          _r('carta_verso_a.txt'),
        ]).hasConflicts,
        isFalse,
      );
    });
  });

  group('DUA <-> CP e texto do cliente (matrícula, VIN, marca/modelo)', () {
    test('DUA em foto e CP iguais: sem conflito', () {
      final out = crossCheck([
        _r('dua_foto_a.txt'),
        _r('cp_auto_fidelidade.txt'),
      ]);
      expect(out.hasConflicts, isFalse);
    });

    test('matrícula diferente no texto do cliente: conflito', () {
      final cliente = clientFieldsResult({'veiculo.matricula': '11-AA-22'});
      final out = crossCheck([_r('dua_foto_a.txt'), cliente]);
      expect(out.conflicts.single.key, 'veiculo.matricula');
      expect(
        out.conflicts.single.values.map((v) => v.docType),
        containsAll(['dua', 'cliente']),
      );
    });

    test('matrícula igual escrita de outra forma: sem conflito', () {
      final cliente = clientFieldsResult({'veiculo.matricula': '78 12 zz'});
      // O texto livre do cliente tem de estar normalizado para entrar: aqui o
      // valor não é matrícula canónica, por isso não conta como valor válido.
      final out = crossCheck([_r('dua_foto_a.txt'), cliente]);
      expect(out.hasConflicts, isFalse);
    });

    test('marca e modelo e VIN diferentes: conflitos', () {
      final cliente = clientFieldsResult({
        'veiculo.marca_modelo': 'Renault Clio',
        'veiculo.vin': 'VF15RJL0H12345678',
      });
      final out = crossCheck([_r('dua_foto_a.txt'), cliente]);
      expect(out.conflicts.map((c) => c.key).toSet(), {
        'veiculo.marca_modelo',
        'veiculo.vin',
      });
    });

    test('marca e modelo iguais com outras maiúsculas: sem conflito', () {
      final cliente = clientFieldsResult({
        'veiculo.marca_modelo': 'Peugeot 208',
      });
      expect(crossCheck([_r('dua_foto_a.txt'), cliente]).hasConflicts, isFalse);
    });

    test(
      'DUA <-> carta não se cruza (o condutor pode não ser o proprietário)',
      () {
        final out = crossCheck([
          _r('dua_foto_a.txt'),
          _r('carta_frente_a.txt'),
        ]);
        expect(out.hasConflicts, isFalse);
      },
    );
  });

  group('CC: frente <-> MRZ (4.18)', () {
    test('conflito dentro do mesmo ficheiro: os dois valores seguem', () {
      final r = _r('cc_ambos_conflito.txt');
      expect(r.warnings, contains('conflito:tomador.nome_completo'));
      final names = r.fields
          .where((f) => f.key == 'tomador.nome_completo')
          .toList();
      expect(names.map((f) => f.value), [
        'JOAO PEDRO FERREIRA',
        'JOÃO PEDRO FERNANDES',
      ]);
      // As datas e o n.º do documento batem: um só valor cada.
      expect(
        r.fields.where((f) => f.key == 'tomador.data_nascimento').length,
        1,
      );
      expect(r.fields.where((f) => f.key == 'tomador.doc_numero').length, 1);
      // E o cruzamento vê o conflito.
      expect(crossCheck([r]).conflicts.map((c) => c.key), [
        'tomador.nome_completo',
      ]);
    });

    test('frente e verso em ficheiros separados: acentos não dão conflito', () {
      final out = crossCheck([_r('cc_frente_b.txt'), _r('cc_verso_b.txt')]);
      expect(out.hasConflicts, isFalse);
      expect(
        out.harmonized[1].valueOf('tomador.nome_completo'),
        'ANA GONÇALVES',
      );
      expect(out.harmonized[0].valueOf('tomador.doc_numero'), isNotNull);
    });

    test('CC <-> domicílio fiscal: NIF igual não é conflito, diferente é', () {
      final ok = crossCheck([_r('cc_verso_a.txt'), _r('domicilio_a.txt')]);
      expect(ok.hasConflicts, isFalse);
      final other = crossCheck([_r('cc_verso_b.txt'), _r('domicilio_a.txt')]);
      expect(other.conflicts.map((c) => c.key), contains('tomador.nif'));
    });

    test('valores inválidos não entram no cruzamento', () {
      final out = crossCheck([
        _r('cc_verso_nif_invalido.txt'),
        _r('domicilio_a.txt'),
      ]);
      expect(out.hasConflicts, isFalse);
    });
  });
}
