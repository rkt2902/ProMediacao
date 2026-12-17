// QA 008 (Q1): regras da app contra o servidor ao vivo
// (supabase/tests/008_qa_extra.sql) e o contrato (04-contract.md).
//
// Os testes com `skip` são bugs do 05-qa.md (BUG-1 e BUG-2): falham sem o
// `skip`. Tirar o `skip` quando o dono corrigir.
import 'package:flutter_test/flutter_test.dart';
import 'package:promediacao/app/connectivity.dart';
import 'package:promediacao/features/insurances/application/insurance_form_controller.dart';
import 'package:promediacao/features/insurances/application/insurances_controller.dart';
import 'package:promediacao/features/insurances/data/supabase_insurances_repository.dart';
import 'package:promediacao/features/insurances/domain/insurance_models.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../application/fake_insurances_repository.dart';

class _H {
  _H() {
    list = InsurancesController(repo, connectivity);
    addTearDown(list.dispose);
    addTearDown(connectivity.dispose);
  }

  final repo = FakeInsurancesRepository();
  final connectivity = AppConnectivity();
  late final InsurancesController list;

  Future<InsuranceFormController> form() async {
    await list.ensureOptions();
    final c = InsuranceFormController.create(list, connectivity);
    addTearDown(c.dispose);
    c
      ..setType('automovel')
      ..setInsurer('fidelidade')
      ..setDay('9')
      ..setMonth('1')
      ..setYear('2027');
    return c;
  }
}

void main() {
  group('3.4: id adivinhado que não é uuid', () {
    // Ao vivo (G02): get_my_client_insurance('abc') responde 22P02
    // ("invalid input syntax for type uuid"), não not_found. Quem escreve
    // /cliente/seguros/abc devia ver "Este seguro já não existe" como com um
    // id de outro cliente; hoje vê o erro de leitura com "Tentar de novo".
    test('BUG-1: 22P02 do servidor = "já não existe" (notFound)', () async {
      final repo = SupabaseInsurancesRepository.withCall(
        (fn, params) async => throw const PostgrestException(
          message: 'invalid input syntax for type uuid: "abc"',
          code: '22P02',
        ),
      );
      await expectLater(
        repo.get('abc'),
        throwsA(
          isA<InsuranceFailure>().having(
            (f) => f.kind,
            'kind',
            InsuranceFailureKind.notFound,
          ),
        ),
      );
    }, skip: 'BUG-1 (05-qa.md): 22P02 vira "unknown"');

    test('id de outro cliente e inexistente: a mesma falha (notFound)', () {
      // Ao vivo (G01) as duas respostas são idênticas: not_found/P0002.
      const e = PostgrestException(message: 'not_found', code: 'P0002');
      expect(
        SupabaseInsurancesRepository.mapError(e).kind,
        InsuranceFailureKind.notFound,
      );
    });
  });

  group('contagem de caracteres igual à do servidor', () {
    // Ao vivo (M03, M05): o servidor conta caracteres (char_length): 200
    // emojis na nota e 60 no nome de "Outra" gravam. A app conta unidades
    // UTF-16 (String.length): um emoji conta 2.
    test(
      'BUG-2: nota com 150 emojis (150 caracteres) não é "longa demais"',
      () async {
        final h = _H();
        final c = await h.form();
        c.setNote('🐶' * 150);
        expect(c.validate()[InsuranceFormField.note], isNull);
      },
      skip: 'BUG-2 (05-qa.md): a app conta unidades UTF-16',
    );

    test(
      'BUG-2: nome de "Outra" com 40 emojis (40 caracteres) é aceite',
      () async {
        final h = _H();
        final c = await h.form();
        c
          ..setInsurer(otherInsurerCode)
          ..setInsurerOther('😀' * 40);
        expect(c.validate()[InsuranceFormField.insurerOther], isNull);
      },
      skip: 'BUG-2 (05-qa.md): a app conta unidades UTF-16',
    );

    test(
      'texto simples: 200 na nota e 60 no nome passam, 201 e 61 não',
      () async {
        final h = _H();
        final c = await h.form();
        c.setNote('a' * 200);
        expect(c.validate()[InsuranceFormField.note], isNull);
        c.setNote('a' * 201);
        expect(
          c.validate()[InsuranceFormField.note],
          InsuranceFieldError.noteTooLong,
        );
        c
          ..setNote('')
          ..setInsurer(otherInsurerCode)
          ..setInsurerOther('b' * 60);
        expect(c.validate()[InsuranceFormField.insurerOther], isNull);
        c.setInsurerOther('b' * 61);
        expect(
          c.validate()[InsuranceFormField.insurerOther],
          InsuranceFieldError.insurerOtherTooLong,
        );
      },
    );
  });

  group('mesmas regras do servidor (ao vivo M01, V04 a V06)', () {
    test('prémio: 0,01 grava; 3 casas, zero e negativo não', () {
      expect(parsePremiumInput('0,01').cents, 1);
      expect(parsePremiumInput('99 999,99 €').cents, 9999999);
      expect(parsePremiumInput('99999,994'), PremiumInput.invalid);
      expect(parsePremiumInput('1,001'), PremiumInput.invalid);
      expect(parsePremiumInput('0'), PremiumInput.invalid);
      expect(parsePremiumInput('-1'), PremiumInput.invalid);
      expect(parsePremiumInput('NaN'), PremiumInput.invalid);
    });

    test('nome de "Outra": aparado e espaços juntos como no servidor', () {
      // Servidor (V06): '  Seguros \n  Açor  ' -> 'Seguros Açor'.
      expect(collapseSpaces('  Seguros \n  Açor  '), 'Seguros Açor');
    });

    test('nota com < ou > recusada na app antes do servidor', () async {
      final h = _H();
      final c = await h.form();
      c.setNote('<b>olá</b>');
      expect(
        c.validate()[InsuranceFormField.note],
        InsuranceFieldError.noteInvalid,
      );
    });

    test('mensagens do contrato -> falhas (nunca mostradas)', () {
      InsuranceFailure m(String msg, {String code = '22023', String? d}) =>
          SupabaseInsurancesRepository.mapError(
            PostgrestException(message: msg, code: code, details: d),
          );
      expect(m('insurance_limit', code: '54000', d: '30').limit, 30);
      expect(
        m('invalid_input', d: 'renewal_date').field,
        InsuranceField.renewalDate,
      );
      expect(
        m('account_deletion_pending', code: '42501').kind,
        InsuranceFailureKind.deletionPending,
      );
      expect(
        m('not_authorized', code: '42501').kind,
        InsuranceFailureKind.notAuthorized,
      );
      expect(m('idempotency_key_reused').kind, InsuranceFailureKind.keyReused);
    });
  });
}
