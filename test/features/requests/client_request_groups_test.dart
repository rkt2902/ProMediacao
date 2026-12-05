// Tarefa 2 da 005a: ecrã por pedido (estado da leitura do envio) e
// agrupamento de "Os meus pedidos" (spec 5.4), incluindo um grupo partido
// entre páginas.
import 'package:flutter_test/flutter_test.dart';
import 'package:promediacao/app/connectivity.dart';
import 'package:promediacao/features/requests/application/client_request_group_controller.dart';
import 'package:promediacao/features/requests/application/my_requests_controller.dart';
import 'package:promediacao/features/requests/domain/client_request_models.dart';
import 'package:promediacao/features/requests/domain/request_models.dart';

import 'fake_client_requests_repository.dart';
import 'fake_requests_repository.dart';

final _at = DateTime.utc(2026, 12, 3, 10, 32);

MyRequest _mine(
  String id, {
  String office = 'o-ribeira',
  String officeName = 'Ribeira Seguros',
  String type = 'vida',
  RequestStage stage = RequestStage.created,
  RequestOrigin origin = RequestOrigin.cliente,
  bool withdrawn = false,
}) => MyRequest(
  id: id,
  typeCode: type,
  typeName: type == 'vida' ? 'Vida' : 'Pets',
  officeId: office,
  officeName: officeName,
  stage: stage,
  origin: origin,
  allowPolicyConditions: false,
  createdAt: _at,
  documentCount: 1,
  dataCount: 1,
  accessWithdrawn: withdrawn,
);

ClientRequestBatchRow _row(
  String id, {
  String office = 'o-ribeira',
  String officeName = 'Ribeira Seguros',
  String type = 'vida',
  ClientRequestStatus status = ClientRequestStatus.awaitingAnswer,
  RequestStage stage = RequestStage.created,
  bool withdrawn = false,
}) => ClientRequestBatchRow(
  batchId: 'b1',
  batchCreatedAt: _at,
  note: 'Tenho um cão',
  requestId: id,
  officeId: office,
  officeName: officeName,
  typeCode: type,
  typeName: type == 'vida' ? 'Vida' : 'Pets',
  typeSort: 1,
  stage: stage,
  status: status,
  accessWithdrawn: withdrawn,
);

MyRequestBatchLink _link(String id, {String type = 'vida', int offices = 2}) =>
    MyRequestBatchLink(
      requestId: id,
      batchId: 'b1',
      batchCreatedAt: _at,
      typeCode: type,
      groupOfficeCount: offices,
      batchTypeCount: 1,
    );

void main() {
  group('ecrã por pedido', () {
    late FakeClientRequestsRepository repo;
    late AppConnectivity net;

    setUp(() {
      repo = FakeClientRequestsRepository();
      net = AppConnectivity();
      addTearDown(net.dispose);
    });

    ClientRequestGroupController make({DateTime Function()? now}) {
      final c = ClientRequestGroupController(
        repo,
        net,
        batchId: 'b1',
        typeCode: 'vida',
        now: now,
      );
      addTearDown(c.dispose);
      return c;
    }

    test(
      'uma linha por escritório, cabeça do envio, filtro pelo tipo',
      () async {
        repo.batches['b1'] = [
          _row('r1'),
          _row(
            'r2',
            office: 'o-sintra',
            officeName: 'Sintra Seguros',
            status: ClientRequestStatus.noAccess,
            withdrawn: true,
          ),
          _row('r3', type: 'pets'),
        ];
        final c = make(now: () => _at);
        expect(c.load, RequestsLoad.loading);
        await c.start();
        expect(c.load, RequestsLoad.ready);
        expect(c.notFound, isFalse);
        expect([for (final r in c.rows) r.requestId], ['r1', 'r2']);
        expect(repo.batchCalls.single, (batchId: 'b1', typeCode: 'vida'));
        expect(c.typeName, 'Vida');
        expect(c.createdAt, _at);
        expect(c.note, 'Tenho um cão');
        expect(c.officeCount, 2);
        expect(c.rows.last.showsStatus, isFalse, reason: 'acesso retirado');
        expect(c.loadedAt, _at);
      },
    );

    test('0 linhas: "Pedido não encontrado"', () async {
      final c = make();
      await c.start();
      expect(c.notFound, isTrue);
    });

    test('erro e "Tentar de novo"', () async {
      repo.batches['b1'] = [_row('r1')];
      repo.failNext = const ClientRequestFailure(
        ClientRequestFailureKind.unknown,
      );
      final c = make();
      await c.start();
      expect(c.load, RequestsLoad.error);
      await c.retry();
      expect(c.load, RequestsLoad.ready);
    });

    test('offline com linhas: ficam, e relê quando a ligação volta', () async {
      repo.batches['b1'] = [_row('r1')];
      var clock = _at;
      final c = make(now: () => clock);
      await c.start();
      repo.failNext = const ClientRequestFailure(
        ClientRequestFailureKind.network,
      );
      clock = _at.add(const Duration(minutes: 5));
      await c.start();
      expect(net.online, isFalse);
      expect(c.load, RequestsLoad.ready);
      expect(c.rows, hasLength(1));
      expect(c.loadedAt, _at, reason: '"carregado às 10:32"');
      repo.batches['b1'] = [
        _row(
          'r1',
          stage: RequestStage.documentsSent,
          status: ClientRequestStatus.documentsSent,
        ),
      ];
      net.reportReachable();
      await pumpEventQueue();
      expect(c.rows.single.status, ClientRequestStatus.documentsSent);
      expect(c.loadedAt, clock);
    });
  });

  group('"Os meus pedidos" agrupados', () {
    late FakeRequestsRepository requests;
    late FakeClientRequestsRepository client;
    late AppConnectivity net;

    setUp(() {
      requests = FakeRequestsRepository();
      client = FakeClientRequestsRepository();
      net = AppConnectivity();
      addTearDown(net.dispose);
    });

    MyRequestsController make({int pageSize = 25, bool withClient = true}) {
      final c = MyRequestsController(
        requests,
        net,
        pageSize: pageSize,
        clientRequests: withClient ? client : null,
      );
      addTearDown(c.dispose);
      return c;
    }

    test('mesmo envio e tipo a 2 escritórios: uma linha', () async {
      requests.mine.addAll([
        _mine('r1'),
        _mine(
          'r2',
          office: 'o-atl',
          officeName: 'Atlântico',
          stage: RequestStage.documentsSent,
        ),
        _mine('r3', type: 'pets', officeName: 'Ribeira Seguros'),
        _mine('m1', origin: RequestOrigin.mediador),
      ]);
      client.links.addAll({
        'r1': _link('r1'),
        'r2': _link('r2'),
        'r3': _link('r3', type: 'pets', offices: 1),
      });
      final c = make();
      await c.start();
      expect(client.linkCalls.single, ['r1', 'r2', 'r3'], reason: 'só cliente');
      final e = c.entries;
      expect(e, hasLength(3));
      final g = e.first.group!;
      expect(g.batchId, 'b1');
      expect(g.typeName, 'Vida');
      expect(g.officeCount, 2);
      expect(g.officeNames, ['Atlântico', 'Ribeira Seguros']);
      expect(g.awaitingCount, 1, reason: '"Por responder em 1 de 2"');
      expect(g.createdAt, _at);
      expect(e[1].request!.id, 'r3', reason: '1 escritório: linha solta');
      expect(e[2].request!.id, 'm1');
      expect(c.activeEntries, hasLength(3));
      expect(c.batchLinkFor('r3')!.groupOfficeCount, 1);
      expect(client.batchCalls, isEmpty, reason: 'grupo completo na página');
    });

    test('grupo partido entre páginas: completa com o envio', () async {
      requests.mine.addAll([
        _mine('r1'),
        _mine('x1', origin: RequestOrigin.mediador),
        _mine('r2', office: 'o-atl', officeName: 'Atlântico'),
      ]);
      client.links.addAll({'r1': _link('r1'), 'r2': _link('r2')});
      client.batches['b1'] = [
        _row('r2', office: 'o-atl', officeName: 'Atlântico'),
        _row('r1'),
      ];
      final c = make(pageSize: 2);
      await c.start();
      expect(client.batchCalls.single, (batchId: 'b1', typeCode: 'vida'));
      var g = c.entries.first.group!;
      expect(g.members.map((m) => m.requestId), ['r2', 'r1']);
      expect(c.entries, hasLength(2));

      await c.loadMore();
      expect(c.items, hasLength(3));
      expect(c.entries, hasLength(2), reason: 'r2 não aparece solto');
      g = c.entries.first.group!;
      expect(g.members, hasLength(2));
    });

    test(
      'todos os escritórios com acesso retirado: "Com o acesso retirado"',
      () async {
        requests.mine.addAll([
          _mine('r1', withdrawn: true),
          _mine(
            'r2',
            office: 'o-atl',
            officeName: 'Atlântico',
            withdrawn: true,
          ),
          _mine('r3', type: 'pets', office: 'o-x'),
          _mine('r4', type: 'pets', office: 'o-y', withdrawn: true),
        ]);
        client.links.addAll({
          'r1': _link('r1'),
          'r2': _link('r2'),
          'r3': _link('r3', type: 'pets'),
          'r4': _link('r4', type: 'pets'),
        });
        final c = make();
        await c.start();
        expect(c.withdrawnEntries.single.group!.typeCode, 'vida');
        final pets = c.activeEntries.single.group!;
        expect(pets.allWithdrawn, isFalse);
        expect(pets.isOpen, isTrue);
      },
    );

    test('sem o repositório da 005a, ou se falhar: linhas soltas', () async {
      requests.mine.addAll([_mine('r1'), _mine('r2', office: 'o-atl')]);
      client.links.addAll({'r1': _link('r1'), 'r2': _link('r2')});
      final plain = make(withClient: false);
      await plain.start();
      expect(plain.entries.every((e) => !e.isGroup), isTrue);

      final failing = make();
      client.failNext = const ClientRequestFailure(
        ClientRequestFailureKind.network,
      );
      await failing.start();
      expect(failing.load, RequestsLoad.ready);
      expect(failing.entries, hasLength(2));
      expect(failing.entries.every((e) => !e.isGroup), isTrue);
    });
  });
}
