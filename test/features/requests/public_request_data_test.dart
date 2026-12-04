// Tarefa 2 da 006a: leitura das linhas das RPC, cada `outcome` e cada código
// de erro do contrato (cabeçalho de
// `supabase/migrations/20261204120000_006a_public_requests.sql`).
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:promediacao/features/requests/data/supabase_public_requests_repository.dart';
import 'package:promediacao/features/requests/domain/public_request_models.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'fake_public_requests_repository.dart';

PublicRequestFailure _pg(String message, {String? code, Object? details}) =>
    SupabasePublicRequestsRepository.mapError(
      PostgrestException(message: message, code: code, details: details),
    );

/// RPC falsa: guarda as chamadas e responde com [reply].
class _Rpc {
  _Rpc(this.reply);

  final Object? Function(String fn, Map<String, dynamic>? params) reply;
  final calls = <({String fn, Map<String, dynamic>? params})>[];

  Future<Object?> call(String fn, Map<String, dynamic>? params) async {
    calls.add((fn: fn, params: params));
    final r = reply(fn, params);
    if (r is Exception) throw r;
    return r;
  }
}

SupabasePublicRequestsRepository _repo(_Rpc rpc) =>
    SupabasePublicRequestsRepository.withRpc(rpc.call);

Map<String, dynamic> _catalogRow() => {
  'type_code': 'multirriscos_habitacao',
  'type_name': 'Multirriscos Habitação',
  'sort_order': 2,
  'fields': [
    {
      'key': 'building_capital',
      'ref': 'M7',
      'position': 7,
      'label': 'Capital do edifício',
      'required': true,
      'default_value': null,
      'only_if': {'field': 'tenure', 'value': 'proprietario'},
      'options': [
        {'value': '150000', 'label': '150.000 €', 'group': null},
      ],
    },
    {
      'key': 'tenure',
      'ref': 'M6',
      'position': 6,
      'label': 'Regime',
      'required': true,
      'default_value': null,
      'only_if': null,
      'options': [
        {'value': 'proprietario', 'label': 'proprietário', 'group': null},
        {'value': 'arrendatario', 'label': 'arrendatário', 'group': null},
      ],
    },
  ],
};

Map<String, dynamic> _settingsRow({bool enabled = true}) => {
  'office_id': 'office-1',
  'enabled': enabled,
  'suspended': false,
  'office_district': 'porto',
  'office_district_label': 'Porto',
  'asf_number': '407285113',
  'type_codes': ['automovel'],
  'districts': ['porto', 'braga'],
  'terms_version': '2026-12-03',
  'terms_current_version': '2026-12-03',
  'terms_outdated': false,
  'enabled_at': '2026-12-04T09:00:00Z',
  'updated_at': '2026-12-04T09:00:00Z',
};

Map<String, dynamic> _mediatorRow(String id) => {
  'outcome': 'ok',
  'public_request_id': id,
  'ref': '7KQ-4M2',
  'type_code': 'automovel',
  'type_name': 'Automóvel',
  'district': 'braga',
  'district_label': 'Braga',
  'summary': [
    {
      'key': 'vehicle',
      'ref': 'A4',
      'label': 'Veículo',
      'value': 'suv',
      'value_label': 'SUV',
      // Nunca deve chegar ao mediador; se chegar, é ignorado.
      'simplified': true,
      'original_label': 'Renault Clio',
    },
  ],
  'published_days_ago': 2,
  'offers_count': 0,
  'offers_max': 3,
  'offers_until': '2026-12-08',
  'total_count': 23,
  'retry_at': null,
};

void main() {
  group('modelos', () {
    test('catálogo: campos pela ordem do resumo, condição e opções', () {
      final t = PublicRequestType.fromRow(_catalogRow());
      expect([for (final f in t.fields) f.ref], ['M6', 'M7']);
      final m7 = t.field('building_capital')!;
      expect(m7.onlyIf?.field, 'tenure');
      expect(m7.appliesTo({'tenure': 'proprietario'}), isTrue);
      expect(m7.appliesTo({'tenure': 'arrendatario'}), isFalse);
      expect(m7.allows('150000'), isTrue);
      expect(m7.allows('texto livre'), isFalse);
    });

    test('respostas limpas: sem campos com condição falsa nem valores fora '
        'da lista', () {
      final t = multirriscos;
      final clean = t.cleanAnswers({
        'tenure': 'arrendatario',
        'building_capital': '150000',
        'zone': 'inventado',
        'desconhecido': 'x',
      });
      expect(clean, {'tenure': 'arrendatario'});
      expect(
        [for (final f in t.missing(clean)) f.key],
        isNot(contains('building_capital')),
        reason: 'M7 não existe para arrendatários',
      );
      expect([
        for (final f in t.missing({'tenure': 'proprietario'})) f.key,
      ], contains('building_capital'));
      expect(
        [for (final f in automovel.missing(autoAnswers)) f.key],
        isEmpty,
        reason: 'A11 é opcional',
      );
    });

    test(
      'estados: os reservados e desconhecidos ficam fechados, sem ações',
      () {
        expect(PublicRequestStatus.parse('a_espera').canCancel, isTrue);
        for (final s in [
          'sem_ofertas',
          'cancelado',
          'com_ofertas',
          'escolhido',
          'xyz',
          null,
        ]) {
          expect(PublicRequestStatus.parse(s).canCancel, isFalse, reason: '$s');
        }
        expect(
          PublicRequestStatus.parse('com_ofertas'),
          PublicRequestStatus.closed,
        );
      },
    );

    test('textos: kinds conhecidos; os outros ignorados', () {
      expect(
        PublicRequestText.fromRow({
          'kind': 'publicacao',
          'version': '2026-12-03',
          'content': 'x',
          'is_draft': true,
          'needs_legal_review': true,
        })?.kind,
        PublicRequestTextKind.publication,
      );
      expect(
        PublicRequestText.fromRow({'kind': 'outro', 'version': '1'}),
        isNull,
      );
    });

    test('quota: limite por tipo, por 30 dias e recusa no servidor', () {
      final q = PublicRequestQuota.fromRow({
        'type_code': 'automovel',
        'type_name': 'Automóvel',
        'max_open_per_type': 2,
        'open_count': 2,
        'max_per_30d': 5,
        'count_30d': 1,
        'retry_at': '2026-12-09T10:00:00Z',
        'can_publish': false,
        'email_confirmed': true,
      });
      expect(q.limitReached, isTrue);
      expect(q.retryAt, DateTime.utc(2026, 12, 9, 10));
      const ok = PublicRequestQuota(typeCode: 'a', typeName: 'A');
      expect(ok.limitReached, isFalse);
      expect(ok.limited(DateTime.utc(2026, 12, 20)).limitReached, isTrue);
    });

    test('mediador: nunca as marcas de simplificação; prazo só a data', () {
      final r = MediatorPublicRequest.fromRow(_mediatorRow('p1'));
      expect(r.summary.single.simplified, isFalse);
      expect(r.summary.single.originalLabel, isNull);
      expect(r.offersUntil, DateTime(2026, 12, 8));
      expect(r.publishedDaysAgo, 2);
    });

    test('missing_answers: as chaves por ordem', () {
      final f = _pg(
        'missing_answers',
        code: '22023',
        details: 'plate_year,fuel',
      );
      expect(f.kind, PublicRequestFailureKind.missingAnswers);
      expect(f.fieldKeys, ['plate_year', 'fuel']);
      expect(f.answersRejected, isTrue);
    });
  });

  group('erros do contrato', () {
    test('cada código estável', () {
      final cases = {
        ('not_authorized', '42501'): PublicRequestFailureKind.notAuthorized,
        ('invalid_type', '22023'): PublicRequestFailureKind.invalidType,
        ('missing_answers', '22023'): PublicRequestFailureKind.missingAnswers,
        ('invalid_answer', '22023'): PublicRequestFailureKind.invalidAnswer,
        ('email_not_confirmed', '42501'):
            PublicRequestFailureKind.emailNotConfirmed,
        ('invalid_input', '22023'): PublicRequestFailureKind.invalidInput,
        ('consent_outdated', '23514'): PublicRequestFailureKind.consentOutdated,
        ('idempotency_key_reused', '22023'):
            PublicRequestFailureKind.idempotencyKeyReused,
        ('not_found', 'P0002'): PublicRequestFailureKind.notFound,
        ('request_closed', '55000'): PublicRequestFailureKind.requestClosed,
        ('office_suspended', '42501'): PublicRequestFailureKind.officeSuspended,
        ('invalid_asf_number', '22023'):
            PublicRequestFailureKind.invalidAsfNumber,
        ('terms_outdated', '23514'): PublicRequestFailureKind.termsOutdated,
      };
      for (final MapEntry(key: (message, code), :value) in cases.entries) {
        expect(_pg(message, code: code).kind, value, reason: message);
      }
    });

    test('details só como contexto; desconhecido sem details', () {
      expect(_pg('invalid_input', details: 'districts').detail, 'districts');
      expect(_pg('invalid_answer', details: 'fuel').detail, 'fuel');
      final u = _pg(
        'permission denied for table x',
        code: '42P01',
        details: 'segredo',
      );
      expect(u.kind, PublicRequestFailureKind.unknown);
      expect(u.detail, isNull);
      expect(
        _pg('permission denied', code: '42501').kind,
        PublicRequestFailureKind.notAuthorized,
      );
    });

    test('rede e falhas sem resposta', () {
      PublicRequestFailureKind k(Object e) =>
          SupabasePublicRequestsRepository.mapError(e).kind;
      expect(k(const SocketException('x')), PublicRequestFailureKind.network);
      expect(
        k(AuthRetryableFetchException()),
        PublicRequestFailureKind.network,
      );
      expect(k(const FormatException('x')), PublicRequestFailureKind.unknown);
      expect(k(const AuthException('x')), PublicRequestFailureKind.unknown);
    });

    test('o repositório traduz a exceção da RPC', () async {
      final rpc = _Rpc(
        (fn, p) =>
            const PostgrestException(message: 'request_closed', code: '55000'),
      );
      await expectLater(
        _repo(rpc).cancel('p1'),
        throwsA(
          isA<PublicRequestFailure>().having(
            (f) => f.kind,
            'kind',
            PublicRequestFailureKind.requestClosed,
          ),
        ),
      );
    });
  });

  group('cliente', () {
    test('catálogo, distritos e textos', () async {
      final rpc = _Rpc(
        (fn, p) => switch (fn) {
          'get_public_request_catalog' => [_catalogRow()],
          'public_request_districts' => [
            {'code': 'braga', 'name': 'Braga', 'sort_order': 3},
          ],
          'get_public_request_texts' => [
            {'kind': 'publicacao', 'version': 'v1', 'content': 'x'},
            {'kind': 'termos_escritorio', 'version': 'v2', 'content': 'y'},
          ],
          _ => null,
        },
      );
      final repo = _repo(rpc);
      expect((await repo.catalog()).single.code, 'multirriscos_habitacao');
      expect((await repo.districts()).single.name, 'Braga');
      expect([for (final t in await repo.texts()) t.version], ['v1', 'v2']);
      expect(
        [for (final c in rpc.calls) c.params],
        [null, null, null],
        reason: 'sem parâmetros',
      );
    });

    test('pré-visualização: parâmetros, ordem e marcas', () async {
      final rpc = _Rpc(
        (fn, p) => [
          {
            'field_position': 4,
            'field_key': 'vehicle',
            'ref': 'A4',
            'label': 'Veículo',
            'value': 'suv',
            'value_label': 'SUV',
            'simplified': true,
            'original_value': 'renault_clio',
            'original_label': 'Renault Clio',
          },
          {
            'field_position': 1,
            'field_key': 'district',
            'ref': 'A1',
            'label': 'Distrito',
            'value': 'braga',
            'value_label': 'Braga',
            'simplified': false,
            'original_value': null,
            'original_label': null,
          },
        ],
      );
      final lines = await _repo(
        rpc,
      ).preview(typeCode: 'automovel', answers: {'district': 'braga'});
      expect(rpc.calls.single.fn, 'preview_public_request');
      expect(rpc.calls.single.params, {
        'p_type_code': 'automovel',
        'p_answers': {'district': 'braga'},
      });
      expect([for (final l in lines) l.key], ['district', 'vehicle']);
      expect(lines.last.simplified, isTrue);
      expect(lines.last.originalLabel, 'Renault Clio');
    });

    test(
      'pré-visualização sem linhas: falha (nunca uma folha vazia)',
      () async {
        await expectLater(
          _repo(
            _Rpc((fn, p) => <Object>[]),
          ).preview(typeCode: 'automovel', answers: const {}),
          throwsA(isA<PublicRequestFailure>()),
        );
      },
    );

    test('publicar: parâmetros e cada outcome', () async {
      final rpc = _Rpc(
        (fn, p) => [
          {
            'outcome': 'created',
            'public_request_id': 'p1',
            'ref': '7KQ-4M2',
            'status': 'a_espera',
            'published_at': '2026-12-04T10:00:00Z',
            'open_until': '2026-12-09T10:00:00Z',
            'replayed': true,
            'retry_at': null,
          },
        ],
      );
      final out = await _repo(rpc).publish(
        idempotencyKey: 'k1',
        typeCode: 'automovel',
        answers: autoAnswers,
        consentVersion: '2026-12-03',
      );
      expect(rpc.calls.single.fn, 'publish_public_request');
      expect(rpc.calls.single.params, {
        'p_idempotency_key': 'k1',
        'p_type_code': 'automovel',
        'p_answers': autoAnswers,
        'p_consent_version': '2026-12-03',
      });
      expect(out, isA<PublicRequestPublished>());
      out as PublicRequestPublished;
      expect(out.replayed, isTrue);
      expect(out.status, PublicRequestStatus.waiting);
      expect(out.openUntil, DateTime.utc(2026, 12, 9, 10));

      PublishPublicRequestOutcome parse(Map<String, dynamic> r) =>
          SupabasePublicRequestsRepository.parsePublishRows([r]);
      for (final (outcome, limit) in [
        ('type_limit', PublicRequestLimit.type),
        ('monthly_limit', PublicRequestLimit.monthly),
        ('global_limit', PublicRequestLimit.global),
      ]) {
        final l = parse({
          'outcome': outcome,
          'retry_at': '2026-12-18T09:00:00Z',
        });
        expect(l, isA<PublicRequestLimited>());
        expect((l as PublicRequestLimited).limit, limit);
        expect(l.retryAt, DateTime.utc(2026, 12, 18, 9));
      }
    });

    test('publicar sem linhas, com outcome estranho ou incompleto: nunca '
        '"Pedido publicado"', () {
      for (final rows in [
        <Map<String, dynamic>>[],
        [
          {'outcome': 'xyz'},
        ],
        [
          {'outcome': 'created', 'public_request_id': 'p1'},
        ],
      ]) {
        expect(
          () => SupabasePublicRequestsRepository.parsePublishRows(rows),
          throwsA(isA<PublicRequestFailure>()),
        );
      }
    });

    test('cancelar, os meus pedidos, o pedido e os limites', () async {
      final row = {
        'public_request_id': 'p1',
        'ref': '7KQ-4M2',
        'type_code': 'automovel',
        'type_name': 'Automóvel',
        'district': 'braga',
        'district_label': 'Braga',
        'status': 'sem_ofertas',
        'published_at': '2026-12-01T10:00:00Z',
        'open_until': '2026-12-06T10:00:00Z',
        'cancelled_at': null,
        'closed_at': '2026-12-06T10:00:00Z',
        'offers_count': 0,
        'offers_max': 3,
        'total_count': 7,
        'ongoing_count': 1,
        'consent_version': '2026-12-03',
        'summary': [
          {
            'key': 'vehicle',
            'ref': 'A4',
            'label': 'Veículo',
            'value': 'suv',
            'value_label': 'SUV',
            'simplified': true,
            'original_label': 'Renault Clio',
          },
        ],
      };
      final rpc = _Rpc(
        (fn, p) => switch (fn) {
          'cancel_public_request' => [
            {
              'public_request_id': 'p1',
              'status': 'cancelado',
              'cancelled_at': '2026-12-04T11:00:00Z',
              'replayed': true,
            },
          ],
          'list_my_public_requests' => [row],
          'get_my_public_request' =>
            p!['p_public_request_id'] == 'p1' ? [row] : <Object>[],
          'public_request_quota' => [
            {'type_code': 'automovel', 'can_publish': true},
          ],
          _ => null,
        },
      );
      final repo = _repo(rpc);
      final c = await repo.cancel('p1');
      expect(c.replayed, isTrue);
      expect(c.status, PublicRequestStatus.cancelled);

      final page = await repo.mine(limit: 10, offset: 20);
      expect(rpc.calls[1].params, {'p_limit': 10, 'p_offset': 20});
      expect(page.totalCount, 7);
      expect(page.ongoingCount, 1);
      expect(page.items.single.status, PublicRequestStatus.noOffers);
      expect(page.items.single.closedAt, DateTime.utc(2026, 12, 6, 10));

      final d = await repo.mineById('p1');
      expect(d!.summary.single.simplified, isTrue, reason: 'só o cliente');
      expect(d.consentVersion, '2026-12-03');
      expect(await repo.mineById('outro'), isNull, reason: 'não encontrado');
      expect((await repo.quota()).single.canPublish, isTrue);
      expect((await _repo(_Rpc((fn, p) => <Object>[])).mine()).totalCount, 0);
    });
  });

  group('mediador', () {
    test('adesão: ler, ligar, deixar de receber', () async {
      final rpc = _Rpc(
        (fn, p) => switch (fn) {
          'get_office_public_settings' => <Object>[],
          'save_office_public_settings' => [_settingsRow()],
          'disable_office_public_requests' => [_settingsRow(enabled: false)],
          _ => null,
        },
      );
      final repo = _repo(rpc);
      expect(await repo.settings(), isNull, reason: 'outro papel');
      final s = await repo.saveSettings(
        officeDistrict: 'porto',
        asfNumber: '407285113',
        typeCodes: ['automovel'],
        districts: ['porto', 'braga'],
        termsVersion: '2026-12-03',
      );
      expect(rpc.calls[1].params, {
        'p_office_district': 'porto',
        'p_asf_number': '407285113',
        'p_type_codes': ['automovel'],
        'p_districts': ['porto', 'braga'],
        'p_terms_version': '2026-12-03',
      });
      expect(s.enabled, isTrue);
      expect(s.districts, ['porto', 'braga']);
      expect(s.termsOutdated, isFalse);
      expect((await repo.disable()).enabled, isFalse);
    });

    test('contagem (escalar)', () async {
      expect(await _repo(_Rpc((fn, p) => 6)).openCount(), 6);
      expect(await _repo(_Rpc((fn, p) => '6')).openCount(), 6);
    });

    test('lista: ok, vazia e limite de leitura; sempre por POST', () async {
      var reply = <Object>[_mediatorRow('p1'), _mediatorRow('p2')];
      final rpc = _Rpc((fn, p) => reply);
      final repo = _repo(rpc);
      final ok = await repo.list(typeCode: 'automovel', offset: 25);
      expect(rpc.calls.single.params, {
        'p_type_code': 'automovel',
        'p_district': null,
        'p_limit': 25,
        'p_offset': 25,
      });
      expect(ok, isA<MediatorPublicRequestsPage>());
      ok as MediatorPublicRequestsPage;
      expect(ok.items.length, 2);
      expect(ok.totalCount, 23);

      reply = [];
      final empty = await repo.list();
      expect((empty as MediatorPublicRequestsPage).items, isEmpty);

      reply = [
        {'outcome': 'read_limit', 'retry_at': '2026-12-04T11:00:00Z'},
      ];
      final limited = await repo.list();
      expect(limited, isA<MediatorPublicReadLimited>());
      expect(
        (limited as MediatorPublicReadLimited).retryAt,
        DateTime.utc(2026, 12, 4, 11),
      );
    });

    test('resumo: encontrado, indisponível e limite', () async {
      var reply = <Object>[_mediatorRow('p1')];
      final repo = _repo(_Rpc((fn, p) => reply));
      final found = await repo.summary('p1');
      expect(found, isA<MediatorPublicSummaryFound>());
      reply = [];
      expect(await repo.summary('p1'), isA<MediatorPublicSummaryUnavailable>());
      reply = [
        {'outcome': 'read_limit', 'retry_at': null},
      ];
      expect(await repo.summary('p1'), isA<MediatorPublicSummaryReadLimited>());
    });
  });
}
