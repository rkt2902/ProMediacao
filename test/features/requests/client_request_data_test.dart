// Tarefa 2 da 005a: leitura das linhas das RPC, cada `outcome` e cada
// código de erro do contrato (cabeçalho de
// `supabase/migrations/20261203120000_005a_client_requests.sql`).
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:promediacao/features/requests/data/supabase_client_requests_repository.dart';
import 'package:promediacao/features/requests/domain/client_request_models.dart';
import 'package:promediacao/features/requests/domain/request_models.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

ClientRequestFailure _pg(String message, {String? code, Object? details}) =>
    SupabaseClientRequestsRepository.mapError(
      PostgrestException(message: message, code: code, details: details),
    );

Map<String, dynamic> _created(
  String requestId, {
  String office = 'o1',
  String officeName = 'Ribeira Seguros',
  String type = 'vida',
  bool replayed = false,
}) => {
  'outcome': 'created',
  'batch_id': 'b1',
  'request_id': requestId,
  'office_id': office,
  'office_name': officeName,
  'type_code': type,
  'type_name': type == 'vida' ? 'Vida' : 'Pets',
  'created_at': '2026-12-03T10:32:00Z',
  'replayed': replayed,
  'retry_at': null,
};

/// RPC falsa: guarda as chamadas e responde com [reply].
class _Rpc {
  _Rpc(this.reply);

  final Object? Function(String fn, Map<String, dynamic>? params) reply;
  final calls = <({String fn, Map<String, dynamic>? params})>[];

  Future<Object?> call(String fn, Map<String, dynamic>? params) async {
    calls.add((fn: fn, params: params));
    return reply(fn, params);
  }
}

void main() {
  group('modelos', () {
    test('escritório ativo, retirado e pendente', () {
      final a = RequestableOffice.fromRow({
        'office_id': 'o1',
        'office_name': 'Ribeira Seguros',
        'access': 'ativa',
        'selectable': true,
        'unavailable_reason': null,
        'grant_id': 'g1',
        'access_since': '2026-11-12T10:00:00Z',
        'open_type_codes': ['vida'],
        'previous_type_names': <String>[],
      });
      expect(a.selectable, isTrue);
      expect(a.access, OfficeAccess.active);
      expect(a.openTypeCodes, ['vida']);
      expect(a.accessSince, DateTime.utc(2026, 11, 12, 10));

      final w = RequestableOffice.fromRow({
        'office_id': 'o2',
        'office_name': 'Sintra',
        'access': 'retirada',
        'selectable': false,
        'unavailable_reason': 'retirada',
        'grant_id': 'g2',
        'withdrawn_at': '2026-11-20T09:00:00Z',
        'previous_type_names': ['Multirriscos Habitação'],
      });
      expect(w.selectable, isFalse);
      expect(w.unavailableReason, OfficeUnavailableReason.withdrawn);
      expect(w.previousTypeNames, ['Multirriscos Habitação']);

      final p = RequestableOffice.fromRow({
        'office_id': 'o3',
        'office_name': 'Porto',
        'access': 'pendente',
        'selectable': false,
        'unavailable_reason': 'pendente',
        'grant_id': 'g3',
        'requested_at': '2026-12-01T09:00:00Z',
      });
      expect(p.unavailableReason, OfficeUnavailableReason.pending);
      expect(p.requestedAt, isNotNull);
    });

    test('nunca escolhível sem acesso ativo; 005b reservado', () {
      final o = RequestableOffice.fromRow({
        'office_id': 'o1',
        'access': 'retirada',
        'selectable': true,
        'grant_id': 'g1',
      });
      expect(o.selectable, isFalse);
      expect(
        OfficeUnavailableReason.parse('not_accepting'),
        OfficeUnavailableReason.notAccepting,
      );
      expect(
        () => RequestableOffice.fromRow({'office_id': 'o1', 'access': 'x'}),
        throwsFormatException,
      );
    });

    test('quota e limites antes de pedir', () {
      final q = ClientRequestQuota.fromRow({
        'max_offices': 3,
        'max_types': 5,
        'max_sends_24h': 5,
        'sends_24h': 5,
        'sends_retry_at': '2026-12-04T08:00:00Z',
        'max_open': 10,
        'open_count': 8,
        'note_max': 500,
        'can_send': false,
      });
      expect(q.dailyLimitReached, isTrue);
      expect(q.openLimitReached, isFalse);
      expect(q.canSend, isFalse);
      expect(q.sendsRetryAt, DateTime.utc(2026, 12, 4, 8));
      expect(q.exceedsOpen(2), isFalse);
      expect(q.exceedsOpen(4), isTrue, reason: '2 tipos x 2 escritórios = 4');
      final d = const ClientRequestQuota().withDailyLimit(null);
      expect(d.dailyLimitReached, isTrue);
      expect(d.canSend, isFalse);
    });

    test('linha do envio: estado, e sem estado com acesso retirado', () {
      final r = ClientRequestBatchRow.fromRow({
        'batch_id': 'b1',
        'batch_created_at': '2026-12-03T10:32:00Z',
        'note': 'Tenho um cão',
        'request_id': 'r1',
        'office_id': 'o1',
        'office_name': 'Ribeira Seguros',
        'type_code': 'pets',
        'type_name': 'Pets',
        'type_sort': 12,
        'added_via': 'pedido',
        'stage': 2,
        'status': 'documentos_enviados',
        'access_withdrawn': false,
        'documents_sent_at': '2026-12-03T12:00:00Z',
        'item_count': 4,
        'required_count': 3,
        'answered_count': 4,
        'reopened_count': 1,
      });
      expect(r.status, ClientRequestStatus.documentsSent);
      expect(r.stage, RequestStage.documentsSent);
      expect(r.showsStatus, isTrue);
      expect(r.answeredCount, 4);
      expect(r.reopenedCount, 1);
      expect(r.note, 'Tenho um cão');

      final w = ClientRequestBatchRow.fromRow({
        'batch_id': 'b1',
        'batch_created_at': '2026-12-03T10:32:00Z',
        'request_id': 'r2',
        'office_id': 'o2',
        'type_code': 'pets',
        'stage': 1,
        'status': 'sem_acesso',
        'access_withdrawn': true,
        'access_withdrawn_at': '2026-12-03T11:00:00Z',
      });
      expect(w.status, ClientRequestStatus.noAccess);
      expect(w.showsStatus, isFalse);
      expect(
        ClientRequestStatus.parse('recusado'),
        ClientRequestStatus.declined,
      );
      for (final (s, st) in [
        ('por_responder', ClientRequestStatus.awaitingAnswer),
        ('em_analise', ClientRequestStatus.inReview),
        ('enviado_seguradoras', ClientRequestStatus.sentToInsurers),
      ]) {
        expect(ClientRequestStatus.parse(s), st);
      }
    });

    test('ligação ao envio', () {
      final l = MyRequestBatchLink.fromRow({
        'request_id': 'r1',
        'batch_id': 'b1',
        'batch_created_at': '2026-12-03T10:32:00Z',
        'type_code': 'vida',
        'group_office_count': 2,
        'batch_type_count': 3,
      });
      expect(l.groupKey, 'b1|vida');
      expect(l.groupOfficeCount, 2);
      expect(l.batchTypeCount, 3);
    });
  });

  group('outcome de create_client_requests', () {
    test('created: linhas pela ordem do servidor', () {
      final o = SupabaseClientRequestsRepository.parseCreateRows([
        _created('r1'),
        _created('r2', office: 'o2', officeName: 'Sintra'),
      ]);
      expect(o, isA<ClientRequestsCreated>());
      final c = o as ClientRequestsCreated;
      expect(c.replayed, isFalse);
      expect(c.batchId, 'b1');
      expect([for (final r in c.requests) r.requestId], ['r1', 'r2']);
    });

    test('created com replayed (mesma chave)', () {
      final c =
          SupabaseClientRequestsRepository.parseCreateRows([
                _created('r1', replayed: true),
              ])
              as ClientRequestsCreated;
      expect(c.replayed, isTrue);
    });

    test('daily_limit traz o retry_at; open_limit sem', () {
      final d = SupabaseClientRequestsRepository.parseCreateRows([
        {
          'outcome': 'daily_limit',
          'batch_id': null,
          'request_id': null,
          'retry_at': '2026-12-04T08:00:00Z',
        },
      ]);
      expect(d, isA<ClientRequestsLimited>());
      expect((d as ClientRequestsLimited).limit, ClientRequestLimit.daily);
      expect(d.retryAt, DateTime.utc(2026, 12, 4, 8));

      final o =
          SupabaseClientRequestsRepository.parseCreateRows([
                {'outcome': 'open_limit', 'retry_at': null},
              ])
              as ClientRequestsLimited;
      expect(o.limit, ClientRequestLimit.open);
      expect(o.retryAt, isNull);
    });

    test('sem linhas, outcome desconhecido ou misturado: nunca "feito"', () {
      for (final rows in [
        <Map<String, dynamic>>[],
        [
          {'outcome': 'blocked'},
        ],
        [
          _created('r1'),
          {'outcome': 'daily_limit'},
        ],
        [
          _created('r1'),
          {..._created('r2'), 'batch_id': 'b2'},
        ],
      ]) {
        expect(
          () => SupabaseClientRequestsRepository.parseCreateRows(rows),
          throwsA(
            isA<ClientRequestFailure>().having(
              (f) => f.kind,
              'kind',
              ClientRequestFailureKind.unknown,
            ),
          ),
        );
      }
    });
  });

  group('erros (código estável em message)', () {
    test('cada código do contrato', () {
      expect(
        _pg('not_authorized', code: '42501').kind,
        ClientRequestFailureKind.notAuthorized,
      );
      expect(
        _pg('email_not_confirmed', code: '42501').kind,
        ClientRequestFailureKind.emailNotConfirmed,
      );
      final offices = _pg('invalid_input', code: '22023', details: 'offices');
      expect(offices.kind, ClientRequestFailureKind.invalidInput);
      expect(offices.detail, 'offices');
      expect(
        _pg('invalid_input', code: '22023', details: 'pets').detail,
        'pets',
      );
      final note = _pg('note_too_long', code: '22001', details: '500');
      expect(note.kind, ClientRequestFailureKind.noteTooLong);
      expect(note.detail, '500');
      final lost = _pg('office_not_available', code: '42501', details: 'o2');
      expect(lost.kind, ClientRequestFailureKind.officeNotAvailable);
      expect(lost.officeId, 'o2');
      final blocked = _pg('office_not_accepting', code: '42501', details: 'o3');
      expect(blocked.kind, ClientRequestFailureKind.officeNotAccepting);
      expect(blocked.officeId, 'o3');
      expect(
        _pg('idempotency_key_reused', code: '22023').kind,
        ClientRequestFailureKind.idempotencyKeyReused,
      );
    });

    test('mensagem desconhecida: genérico (42501 = sem autorização)', () {
      final u = _pg('relation "x" does not exist', code: '42P01', details: 'x');
      expect(u.kind, ClientRequestFailureKind.unknown);
      expect(u.detail, isNull, reason: 'nada técnico passa');
      expect(
        _pg('permission denied for function', code: '42501').kind,
        ClientRequestFailureKind.notAuthorized,
      );
      expect(
        _pg('x', code: '22023').officeId,
        isNull,
        reason: 'officeId só nos erros de escritório',
      );
    });

    test('sem rede e falhas de formato', () {
      expect(
        SupabaseClientRequestsRepository.mapError(
          const SocketException('offline'),
        ).kind,
        ClientRequestFailureKind.network,
      );
      expect(
        SupabaseClientRequestsRepository.mapError(
          AuthRetryableFetchException(),
        ).kind,
        ClientRequestFailureKind.network,
      );
      expect(
        SupabaseClientRequestsRepository.mapError(
          const FormatException('x'),
        ).kind,
        ClientRequestFailureKind.unknown,
      );
    });
  });

  group('chamadas às RPC', () {
    test('pedir: chave, listas e nota aparada (vazia = nula)', () async {
      final rpc = _Rpc((fn, p) => [_created('r1')]);
      final repo = SupabaseClientRequestsRepository.withRpc(rpc.call);
      final o = await repo.create(
        idempotencyKey: 'k1',
        officeIds: ['o1'],
        typeCodes: ['vida'],
        note: '   ',
      );
      expect(o, isA<ClientRequestsCreated>());
      expect(rpc.calls.single.fn, 'create_client_requests');
      expect(rpc.calls.single.params, {
        'p_idempotency_key': 'k1',
        'p_office_ids': ['o1'],
        'p_type_codes': ['vida'],
        'p_note': null,
      });
      await repo.create(
        idempotencyKey: 'k2',
        officeIds: ['o1'],
        typeCodes: ['vida'],
        note: '  Tenho um cão  ',
      );
      expect(rpc.calls.last.params!['p_note'], 'Tenho um cão');
    });

    test('erro do servidor chega classificado', () async {
      final repo = SupabaseClientRequestsRepository.withRpc(
        (fn, p) async => throw const PostgrestException(
          message: 'office_not_available',
          code: '42501',
          details: 'o1',
        ),
      );
      await expectLater(
        repo.create(idempotencyKey: 'k', officeIds: ['o1'], typeCodes: ['x']),
        throwsA(
          isA<ClientRequestFailure>().having(
            (f) => f.officeId,
            'officeId',
            'o1',
          ),
        ),
      );
    });

    test(
      'leituras: escritórios, quota (vazia = por defeito) e envio',
      () async {
        final rpc = _Rpc(
          (fn, p) => switch (fn) {
            'client_request_offices' => [
              {
                'office_id': 'o1',
                'office_name': 'Ribeira',
                'access': 'ativa',
                'selectable': true,
                'grant_id': 'g1',
              },
            ],
            'client_request_quota' => <Object>[],
            _ => <Object>[],
          },
        );
        final repo = SupabaseClientRequestsRepository.withRpc(rpc.call);
        expect((await repo.offices()).single.officeId, 'o1');
        expect((await repo.quota()).maxOffices, 3);
        expect(await repo.batch('b1', typeCode: 'vida'), isEmpty);
        expect(rpc.calls.last.params, {
          'p_batch_id': 'b1',
          'p_type_code': 'vida',
        });
      },
    );

    test('envios de "Os meus pedidos" em blocos de 200 ids', () async {
      final rpc = _Rpc((fn, p) {
        final ids = (p!['p_request_ids'] as List).cast<String>();
        return [
          for (final id in ids)
            {
              'request_id': id,
              'batch_id': 'b1',
              'batch_created_at': '2026-12-03T10:32:00Z',
              'type_code': 'vida',
              'group_office_count': 2,
              'batch_type_count': 1,
            },
        ];
      });
      final repo = SupabaseClientRequestsRepository.withRpc(rpc.call);
      final ids = [for (var i = 0; i < 450; i++) 'r$i'];
      final links = await repo.myRequestBatches(ids);
      expect(links.length, 450);
      expect(
        [
          for (final c in rpc.calls)
            (c.params!['p_request_ids'] as List).length,
        ],
        [200, 200, 50],
      );
    });
  });
}
