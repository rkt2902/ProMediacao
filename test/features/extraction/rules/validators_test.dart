// Critérios 4.3 e formatos canónicos do servidor: NIF, IBAN, matrícula, VIN,
// MRZ TD1, datas, euros e decimais.

import 'package:flutter_test/flutter_test.dart';
import 'package:promediacao/features/extraction/rules/rules.dart';

void main() {
  group('NIF (mod 11)', () {
    test('válidos', () {
      expect(Validators.nif('123456789'), isTrue);
      expect(Validators.nif('234567899'), isTrue);
    });
    test('inválidos', () {
      for (final n in [
        '123456780',
        '12345678',
        '1234567890',
        'abcdefghi',
        '',
      ]) {
        expect(Validators.nif(n), isFalse, reason: n);
      }
    });
    test('o motor e o servidor aceitam o mesmo', () {
      expect(Validators.serverAccepts('nif', '123456789'), isTrue);
      expect(Validators.serverAccepts('nif', '123456788'), isFalse);
    });
  });

  group('IBAN (mod 97)', () {
    test('válidos', () {
      expect(Validators.iban('PT50000201231234567890154'), isTrue);
      expect(Validators.iban('PT50 0002 0123 1234 5678 9015 4'), isTrue);
      expect(Validators.iban('GB82WEST12345698765432'), isTrue);
    });
    test('inválidos', () {
      expect(Validators.iban('PT50000201231234567890155'), isFalse);
      expect(Validators.iban('PT5000020123123456789015'), isFalse);
      expect(Validators.iban('XX'), isFalse);
    });
  });

  group('matrícula portuguesa', () {
    test('os 4 formatos', () {
      for (final m in ['AA-00-00', '00-00-AA', '00-AA-00', 'AA-00-AA']) {
        expect(Validators.matricula(m), isTrue, reason: m);
      }
      expect(normalizeMatricula('45 xy 12'), '45-XY-12');
      expect(normalizeMatricula('ab12cd'), 'AB-12-CD');
      expect(findMatricula('Matrícula 78-12-ZZ do veículo'), '78-12-ZZ');
    });
    test('inválidas', () {
      for (final m in [
        'A-00-000',
        '00-00-00',
        'AA-AA-AA',
        '45XY12',
        '45-XYZ-12',
      ]) {
        expect(Validators.matricula(m), isFalse, reason: m);
      }
      expect(normalizeMatricula('123456'), isNull);
    });
  });

  group('VIN', () {
    test('17 caracteres sem I, O, Q', () {
      expect(Validators.vin('VF15RJL0H12345678'), isTrue);
      expect(Validators.vin('WVWZZZAUZNP123456'), isTrue);
    });
    test('inválidos (4.25)', () {
      expect(Validators.vin('VF15RJL0H1234567'), isFalse);
      expect(Validators.vin('VF15RJL0H1234567I'), isFalse);
      expect(Validators.vin('VF15RJL0H1234567O'), isFalse);
      expect(Validators.vin('VF15RJL0H1234567Q'), isFalse);
      expect(Validators.vin('VF15RJL0H123456789'), isFalse);
    });
  });

  group('datas', () {
    test('canónica dd/mm/aaaa', () {
      expect(Validators.date('01/12/1975'), isTrue);
      expect(Validators.date('29/02/1988'), isTrue);
      expect(Validators.date('29/02/1987'), isFalse);
      expect(Validators.date('31/04/2020'), isFalse);
      expect(Validators.date('01/13/2020'), isFalse);
      expect(Validators.date('1/12/1975'), isFalse);
      expect(Validators.date('01/12/1899'), isFalse);
      expect(Validators.date('01/12/2101'), isFalse);
    });
    test('findDate lê vários formatos e devolve o canónico', () {
      expect(findDate('Início: 01/02/2026')!.value, '01/02/2026');
      expect(findDate('01-02-2026')!.value, '01/02/2026');
      expect(findDate('01.02.2026')!.value, '01/02/2026');
      expect(findDate('2026-02-01')!.value, '01/02/2026');
      expect(findDate('30 07 1995')!.value, '30/07/1995');
      expect(findDate('1/2/2026')!.value, '01/02/2026');
      expect(findDate('sem data'), isNull);
    });
    test('data impossível: lida mas inválida', () {
      final d = findDate('31/02/2026')!;
      expect(d.value, '31/02/2026');
      expect(d.valid, isFalse);
    });
  });

  group('euros e decimais no formato canónico', () {
    test('euros', () {
      final cases = {
        '185.000,00 €': '185000,00',
        '412,37 €': '412,37',
        '185 000 €': '185000',
        '185.000 €': '185000',
        '50.000.000,00 €': '50000000,00',
        '1.500,5 €': '1500,5',
        '412.37 €': '412,37',
        '25 €': '25',
      };
      cases.forEach(
        (raw, want) => expect(findEuro(raw)!.value, want, reason: raw),
      );
      expect(Validators.euro('185000,00'), isTrue);
      expect(Validators.euro('185000'), isTrue);
      expect(Validators.euro('1500,5'), isFalse);
      expect(Validators.euro('185.000,00'), isFalse);
      expect(findEuro('sem montante'), isNull);
    });
    test('decimais (área)', () {
      expect(normalizeDecimal('85,50 m2'), '85,5');
      expect(normalizeDecimal('85 m²'), '85');
      expect(normalizeDecimal('85.5'), '85,5');
      expect(normalizeDecimal('120,00'), '120');
      expect(Validators.decimal('85,5'), isTrue);
      expect(Validators.decimal('85,555'), isFalse);
    });
    test('inteiros e ano', () {
      expect(Validators.integer('123456'), isTrue);
      expect(Validators.integer('1234567'), isFalse);
      expect(Validators.year('1998', now: DateTime(2026)), isTrue);
      expect(Validators.year('2027', now: DateTime(2026)), isTrue);
      expect(Validators.year('2028', now: DateTime(2026)), isFalse);
      expect(Validators.year('1700', now: DateTime(2026)), isFalse);
    });
    test('espelho do servidor para os restantes validadores', () {
      expect(Validators.serverAccepts('sim_nao', 'sim'), isTrue);
      expect(Validators.serverAccepts('sim_nao', 'Sim'), isFalse);
      expect(Validators.serverAccepts('email', 'a@b.pt'), isTrue);
      expect(Validators.serverAccepts('phone', '+351912345678'), isTrue);
      expect(Validators.serverAccepts('phone', '12345'), isFalse);
      expect(Validators.serverAccepts(null, 'qualquer coisa'), isTrue);
    });
  });

  group('MRZ TD1', () {
    const l1 = 'I<UTOD231458907<<<<<<<<<<<<<<<';
    const l2 = '7408122F1204159UTO<<<<<<<<<<<6';
    const l3 = 'ERIKSSON<<ANNA<MARIA<<<<<<<<<<';

    test('dígito de controlo 7-3-1 (exemplos ICAO)', () {
      expect(checkDigit('L898902C3'), '6');
      expect(checkDigit('740812'), '2');
      expect(checkDigit('120415'), '9');
    });

    test('exemplo ICAO: válida, strict, campos', () {
      final m = parseTd1([l1, l2, l3], now: DateTime(2026, 12, 1))!;
      expect(m.valid, isTrue);
      expect(m.strict, isTrue);
      expect(m.docNumber, 'D23145890');
      expect(m.birthDate, '12/08/1974');
      expect(m.expiryDate, '15/04/2012');
      expect(m.sex, 'F');
      expect(m.nationality, 'UTO');
      expect(m.surname, 'ERIKSSON');
      expect(m.givenNames, 'ANNA MARIA');
      expect(m.fullName, 'ANNA MARIA ERIKSSON');
      expect(m.isExpired(DateTime(2026, 12, 1)), isTrue);
      expect(m.isExpired(DateTime(2011, 1, 1)), isFalse);
    });

    test('corrige confusões do OCR por posição (O/0, I/1, S/5)', () {
      final noisy2 = '74O8122F12O4159UTO<<<<<<<<<<<6';
      final m = parseTd1([l1, noisy2, l3], now: DateTime(2026, 12, 1))!;
      expect(m.valid, isTrue);
      expect(m.birthDate, '12/08/1974');
    });

    test('dígito de controlo errado: não valida, não dá campos (4.3)', () {
      final bad = '7408123F1204159UTO<<<<<<<<<<<6';
      final m = parseTd1([l1, bad, l3], now: DateTime(2026, 12, 1))!;
      expect(m.valid, isFalse);
      expect(m.birthDate, isNull);
      expect(m.docNumber, isNull);
      expect(m.fullName, isNull);
    });

    test('menos de 3 linhas: nada', () {
      expect(parseTd1([l1, l2]), isNull);
      expect(parseTd1(['texto qualquer', 'outra linha']), isNull);
    });

    test('linhas com ruído à volta são ignoradas', () {
      final m = parseTd1([
        'Número de Identificação Fiscal',
        '123456789',
        l1,
        l2,
        l3,
        'Rua Exemplo 1',
      ], now: DateTime(2026, 12, 1))!;
      expect(m.valid, isTrue);
    });

    test('século do nascimento', () {
      // Nascido em 2015 (15 < 26): 20xx.
      const a = 'I<PRT1234567819ZZ4<<<<<<<<<<<<';
      final l2b =
          '150101${checkDigit('150101')}M340911${checkDigit('340911')}PRT<<<<<<<<<<<';
      final comp = checkDigit(
        a.substring(5, 30) +
            l2b.substring(0, 7) +
            l2b.substring(8, 15) +
            l2b.substring(18, 29),
      );
      final m = parseTd1([
        a,
        l2b + comp,
        'DOE<<JANE<<<<<<<<<<<<<<<<<<<<<',
      ], now: DateTime(2026, 12, 1))!;
      expect(m.valid, isTrue);
      expect(m.birthDate, '01/01/2015');
    });
  });
}
