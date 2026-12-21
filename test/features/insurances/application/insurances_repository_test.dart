// 008 F1: modelos e repositório Supabase (linhas e erros do 04-contract.md).
import 'package:flutter_test/flutter_test.dart';
import 'package:promediacao/features/insurances/data/supabase_insurances_repository.dart';
import 'package:promediacao/features/insurances/domain/insurance_models.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

Map<String, dynamic> _row({
  String id = 'i1',
  int days = 24,
  bool? needsUpdate,
  Object? premium = 412.3,
  String insurer = 'fidelidade',
  String? other,
}) => {
  'insurance_id': id,
  'type_code': 'automovel',
  'type_name': 'Automóvel',
  'insurer': insurer,
  'insurer_label': other ?? 'Fidelidade',
  'insurer_other': other,
  'renewal_date': '2027-01-09',
  'days_left': days,
  'needs_update': needsUpdate ?? days < 0,
  'annual_premium': premium,
  'note': '  ',
  'created_at': '2026-11-12T10:00:00Z',
  'updated_at': '2026-12-02T10:00:00Z',
};

void main() {
  group('ClientInsurance.fromRow', () {
    test('lê a linha do contrato (prémio em cêntimos, nota vazia = nula)', () {
      final i = ClientInsurance.fromRow(_row());
      expect(i.id, 'i1');
      expect(i.typeName, 'Automóvel');
      expect(i.renewalDate, DateTime(2027, 1, 9));
      expect(i.daysLeft, 24);
      expect(i.needsUpdate, isFalse);
      expect(i.renewsSoon, isTrue);
      expect(i.annualPremiumCents, 41230);
      expect(i.note, isNull);
    });

    test('prémio em texto e "Outra" mostra o nome escrito', () {
      final i = ClientInsurance.fromRow(
        _row(
          premium: '99999.99',
          insurer: 'outra',
          other: 'Mútua dos Pescadores',
        ),
      );
      expect(i.annualPremiumCents, 9999999);
      expect(i.insurerLabel, 'Mútua dos Pescadores');
      expect(i.insurerOther, 'Mútua dos Pescadores');
    });

    test('sem colunas essenciais: FormatException', () {
      expect(
        () => ClientInsurance.fromRow({'insurance_id': 'x'}),
        throwsFormatException,
      );
    });

    test('ordem da lista (2.2): próximas primeiro, passadas no fim', () {
      ClientInsurance at(String id, int d) =>
          ClientInsurance.fromRow(_row(id: id, days: d));
      final list = [at('a', -40), at('b', 90), at('c', 3), at('d', -2)]
        ..sort(ClientInsurance.compare);
      expect([for (final i in list) i.id], ['c', 'b', 'd', 'a']);
    });
  });

  test('InsuranceInput.toParams: datas, prémio e "Outra" só com outra', () {
    final p = InsuranceInput(
      typeCode: 'saude',
      insurer: 'medis',
      insurerOther: 'ignorado',
      renewalDate: DateTime(2027, 4, 1),
      annualPremiumCents: 41230,
    ).toParams();
    expect(p['p_renewal_date'], '2027-04-01');
    expect(p['p_annual_premium'], 412.3);
    expect(p['p_insurer_other'], isNull);
    expect(p['p_note'], isNull);
  });

  test('InsuranceOptions.fromRow: tipos públicos e limites', () {
    final o = InsuranceOptions.fromRow({
      'types': [
        {'value': 'automovel', 'label': 'Automóvel', 'public_request': true},
        {'value': 'saude', 'label': 'Saúde', 'public_request': false},
      ],
      'insurers': [
        {'value': 'fidelidade', 'label': 'Fidelidade'},
        {'value': 'outra', 'label': 'Outra'},
      ],
      'max_insurances': 30,
      'insurances_count': 5,
      'insurer_other_max': 60,
      'note_max': 200,
      'premium_max': 99999.99,
      'today': '2026-12-16',
      'renewal_min': '2025-12-16',
      'renewal_max': '2028-12-16',
    });
    expect(o.type('saude')?.publicRequest, isFalse);
    expect([for (final t in o.publicTypes) t.label], ['Automóvel']);
    expect(o.insurers.last.isOther, isTrue);
    expect(o.premiumMaxCents, 9999999);
    expect(o.insurancesCount, 5);
    expect(o.renewalMax, DateTime(2028, 12, 16));
  });

  group('SupabaseInsurancesRepository', () {
    test('chama as RPCs do contrato com os parâmetros certos', () async {
      final calls = <(String, Map<String, dynamic>?)>[];
      final repo = SupabaseInsurancesRepository.withCall((fn, params) async {
        calls.add((fn, params));
        return switch (fn) {
          'create_client_insurance' => [
            {..._row(), 'replayed': true},
          ],
          'update_client_insurance' => [
            {..._row(), 'date_changed': true},
          ],
          'delete_client_insurance' => [
            {'insurance_id': 'i1', 'deleted': true, 'notifications_deleted': 2},
          ],
          _ => [_row()],
        };
      });
      final input = InsuranceInput(
        typeCode: 'automovel',
        insurer: 'fidelidade',
        renewalDate: DateTime(2027, 1, 9),
      );
      final created = await repo.create(idempotencyKey: 'k1', input: input);
      expect(created.replayed, isTrue);
      final updated = await repo.update('i1', input);
      expect(updated.dateChanged, isTrue);
      final deleted = await repo.delete('i1');
      expect(deleted.notificationsDeleted, 2);
      await repo.get('i1');
      await repo.find(typeCode: 'automovel');
      expect(
        [for (final c in calls) c.$1],
        [
          'create_client_insurance',
          'update_client_insurance',
          'delete_client_insurance',
          'get_my_client_insurance',
          'find_my_client_insurances',
        ],
      );
      expect(calls[0].$2!['p_idempotency_key'], 'k1');
      expect(calls[1].$2!['p_id'], 'i1');
      expect(calls[3].$2, {'p_id': 'i1'});
      expect(calls[4].$2!['p_insurer'], isNull);
    });

    test('BUG-1: id que não é uuid (22P02) = "já não existe" em ler, '
        'editar e apagar; 22P02 noutras RPCs continua desconhecido', () async {
      final repo = SupabaseInsurancesRepository.withCall(
        (fn, p) async => throw const PostgrestException(
          message: 'invalid input syntax for type uuid: "abc"',
          code: '22P02',
        ),
      );
      final input = InsuranceInput(
        typeCode: 'automovel',
        insurer: 'fidelidade',
        renewalDate: DateTime(2027, 1, 9),
      );
      Matcher kind(InsuranceFailureKind k) =>
          throwsA(isA<InsuranceFailure>().having((f) => f.kind, 'kind', k));
      await expectLater(repo.get('abc'), kind(InsuranceFailureKind.notFound));
      await expectLater(
        repo.update('abc', input),
        kind(InsuranceFailureKind.notFound),
      );
      await expectLater(
        repo.delete('abc'),
        kind(InsuranceFailureKind.notFound),
      );
      await expectLater(repo.list(), kind(InsuranceFailureKind.unknown));
    });

    test(
      'get sem linhas: not_found; opções sem linhas: not_authorized',
      () async {
        final repo = SupabaseInsurancesRepository.withCall((fn, p) async => []);
        await expectLater(
          repo.get('x'),
          throwsA(
            isA<InsuranceFailure>().having(
              (f) => f.kind,
              'kind',
              InsuranceFailureKind.notFound,
            ),
          ),
        );
        await expectLater(
          repo.options(),
          throwsA(
            isA<InsuranceFailure>().having(
              (f) => f.kind,
              'kind',
              InsuranceFailureKind.notAuthorized,
            ),
          ),
        );
      },
    );

    test('erros: message estável -> tipo de falha', () {
      InsuranceFailure map(String message, {String? code, Object? details}) =>
          SupabaseInsurancesRepository.mapError(
            PostgrestException(message: message, code: code, details: details),
          );
      expect(
        map('not_found', code: 'P0002').kind,
        InsuranceFailureKind.notFound,
      );
      final invalid = map('invalid_input', details: 'renewal_date');
      expect(invalid.kind, InsuranceFailureKind.invalidInput);
      expect(invalid.field, InsuranceField.renewalDate);
      final limit = map('insurance_limit', code: '54000', details: '30');
      expect(limit.kind, InsuranceFailureKind.limit);
      expect(limit.limit, 30);
      expect(
        map('idempotency_key_reused').kind,
        InsuranceFailureKind.keyReused,
      );
      expect(
        map('account_deletion_pending', code: '42501').kind,
        InsuranceFailureKind.deletionPending,
      );
      expect(
        map('not_authorized', code: '42501').kind,
        InsuranceFailureKind.notAuthorized,
      );
      expect(map('boom').kind, InsuranceFailureKind.unknown);
      expect(
        SupabaseInsurancesRepository.mapError(Exception('socket')).kind,
        InsuranceFailureKind.network,
      );
    });
  });
}
