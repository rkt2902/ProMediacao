// Tarefa 2 da 005a: máquina de estados do "Novo pedido" do cliente (escolha,
// confirmar, a pedir, pedido feito, limites antes e no servidor, rede com a
// escolha mantida, offline, duplo toque e repetição com `replayed`).
import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:promediacao/app/connectivity.dart';
import 'package:promediacao/features/requests/application/new_client_request_controller.dart';
import 'package:promediacao/features/requests/domain/client_request_models.dart';
import 'package:promediacao/features/requests/domain/request_models.dart';

import 'fake_client_requests_repository.dart';
import 'fake_requests_repository.dart';

typedef _Fake = FakeClientRequestsRepository;

List<InsuranceType> _catalog(int n) => [
  for (var i = 1; i <= n; i++)
    InsuranceType(code: 't$i', name: 'Tipo $i', sortOrder: i, items: const []),
];

class _Harness {
  _Harness({
    List<RequestableOffice>? offices,
    ClientRequestQuota quota = const ClientRequestQuota(),
    int types = 6,
    String? preselected,
    ClientRequestsHandoff? handoff,
  }) : repo = _Fake(offices: offices, quotaValue: quota),
       requests = FakeRequestsRepository(catalog: _catalog(types)),
       handoff = handoff ?? ClientRequestsHandoff() {
    c = NewClientRequestController(
      requests,
      repo,
      connectivity,
      this.handoff,
      preselectedOfficeId: preselected,
      newKey: () => 'k${++keys}',
    );
    addTearDown(c.dispose);
    addTearDown(connectivity.dispose);
  }

  final _Fake repo;
  final FakeRequestsRepository requests;
  final AppConnectivity connectivity = AppConnectivity();
  final ClientRequestsHandoff handoff;
  late final NewClientRequestController c;
  int keys = 0;

  Future<NewClientRequestController> started() async {
    await c.start();
    return c;
  }
}

void main() {
  group('carga e escolha', () {
    test(
      'escritórios com acesso e grupo "Sem acesso"; nada escolhido',
      () async {
        final h = _Harness(
          offices: [_Fake.ribeira, _Fake.atlantico, _Fake.sintra, _Fake.porto],
        );
        final c = await h.started();
        expect(c.officesLoad, RequestsLoad.ready);
        expect(c.catalogLoad, RequestsLoad.ready);
        expect(
          [for (final o in c.activeOffices) o.officeId],
          ['o-ribeira', 'o-atlantico'],
        );
        expect(
          [for (final o in c.unavailableOffices) o.officeId],
          ['o-sintra', 'o-porto'],
        );
        expect(c.singleOffice, isFalse);
        expect(c.selectedOffices, isEmpty);
        expect(c.block, NewClientRequestBlock.chooseOfficeAndType);
        expect(c.canConfirm, isFalse);
        expect(h.repo.quotaCalls, 1);
      },
    );

    test('a carregar: "Pedir" desativado sem razão', () async {
      final h = _Harness();
      expect(h.c.isLoading, isTrue);
      expect(h.c.block, NewClientRequestBlock.loading);
    });

    test('um só escritório com acesso: fixo e já escolhido', () async {
      final h = _Harness(offices: [_Fake.ribeira, _Fake.sintra]);
      final c = await h.started();
      expect(c.singleOffice, isTrue);
      expect(c.isOfficeSelected('o-ribeira'), isTrue);
      expect(c.officeDisabled('o-ribeira'), isTrue);
      c.toggleOffice('o-ribeira');
      expect(c.isOfficeSelected('o-ribeira'), isTrue, reason: 'não se tira');
      expect(c.block, NewClientRequestBlock.chooseType);
    });

    test('nenhum escritório com acesso: sem formulário', () async {
      final h = _Harness(offices: [_Fake.sintra, _Fake.porto]);
      final c = await h.started();
      expect(c.hasNoActiveOffice, isTrue);
      expect(c.block, NewClientRequestBlock.noActiveOffice);
    });

    test('até 3 escritórios: os outros desativam', () async {
      final h = _Harness(
        offices: [
          for (var i = 1; i <= 4; i++) _Fake.active('o$i', 'Escritório $i'),
        ],
      );
      final c = await h.started();
      for (final id in ['o1', 'o2', 'o3']) {
        c.toggleOffice(id);
      }
      expect(c.officeLimitReached, isTrue);
      expect(c.officeDisabled('o4'), isTrue);
      expect(c.officeDisabled('o1'), isFalse, reason: 'pode tirar');
      c.toggleOffice('o4');
      expect(c.isOfficeSelected('o4'), isFalse);
      c.toggleOffice('o1');
      expect(c.officeDisabled('o4'), isFalse);
      c.toggleOffice('sintra-sem-acesso');
      expect(c.selectedOffices.length, 2);
    });

    test('até 5 tipos, pela ordem do catálogo', () async {
      final c = await _Harness().started();
      for (final code in ['t5', 't1', 't3', 't2', 't4']) {
        c.toggleType(code);
      }
      expect(c.typeLimitReached, isTrue);
      expect(c.typeDisabled('t6'), isTrue);
      c.toggleType('t6');
      expect(c.isTypeSelected('t6'), isFalse);
      expect(
        [for (final t in c.selectedTypes) t.code],
        ['t1', 't2', 't3', 't4', 't5'],
      );
      c.toggleType('nao-existe');
      expect(c.selectedTypes.length, 5);
    });

    test('nota: conta depois de aparar; mais de 500 bloqueia', () async {
      final c = await _Harness().started();
      c
        ..toggleOffice('o-ribeira')
        ..toggleType('t1')
        ..setNote('  olá  ');
      expect(c.noteLength, 3);
      expect(c.block, isNull);
      c.setNote('a' * 501);
      expect(c.noteTooLong, isTrue);
      expect(c.block, NewClientRequestBlock.noteTooLong);
    });

    test('"Em curso com {escritório}" só informa', () async {
      final h = _Harness(
        offices: [
          _Fake.active('o1', 'Ribeira Seguros', openTypes: ['t1']),
          _Fake.active('o2', 'Atlântico', openTypes: ['t1', 't2']),
        ],
      );
      final c = await h.started();
      expect(c.openWith('t1'), ['Ribeira Seguros', 'Atlântico']);
      expect(c.openWith('t3'), isEmpty);
      c
        ..toggleOffice('o1')
        ..toggleType('t1');
      expect(c.block, isNull);
    });

    test('resumo: pedidos = escritórios x tipos', () async {
      final c = await _Harness().started();
      c
        ..toggleOffice('o-ribeira')
        ..toggleOffice('o-atlantico')
        ..toggleType('t1')
        ..toggleType('t2');
      expect(c.requestCount, 4);
    });

    test('escritório pedido à entrada (?escritorio=)', () async {
      final c = await _Harness(preselected: 'o-atlantico').started();
      expect(c.isOfficeSelected('o-atlantico'), isTrue);
      expect(c.highlightedOfficeId, isNull);
    });

    test('tipos que falham: erro e "Tentar de novo"', () async {
      final h = _Harness();
      h.requests.failNext = const RequestFailure(RequestFailureKind.unknown);
      // A 1.ª leitura a falhar é a do catálogo (os escritórios vêm do outro
      // repositório).
      await h.c.start();
      expect(h.c.catalogLoad, RequestsLoad.error);
      expect(h.c.block, NewClientRequestBlock.loading);
      await h.c.retry();
      expect(h.c.catalogLoad, RequestsLoad.ready);
    });
  });

  group('limites antes de pedir', () {
    test('limite diário: bloqueia com a hora a que volta', () async {
      final at = DateTime.utc(2026, 12, 4, 8);
      final c = await _Harness(
        quota: ClientRequestQuota(sends24h: 5, sendsRetryAt: at),
      ).started();
      c
        ..toggleOffice('o-ribeira')
        ..toggleType('t1');
      expect(c.block, NewClientRequestBlock.dailyLimit);
      expect(c.retryAt, at);
      expect(c.openConfirmation(), isFalse);
    });

    test('pedidos em curso no máximo', () async {
      final c = await _Harness(
        quota: const ClientRequestQuota(openCount: 10),
      ).started();
      expect(c.block, NewClientRequestBlock.openLimit);
    });

    test('esta escolha passa o máximo (2 tipos x 2 escritórios)', () async {
      final c = await _Harness(
        quota: const ClientRequestQuota(openCount: 8),
      ).started();
      c
        ..toggleOffice('o-ribeira')
        ..toggleType('t1')
        ..toggleType('t2');
      expect(c.block, isNull, reason: '8 + 2 = 10');
      c.toggleOffice('o-atlantico');
      expect(c.block, NewClientRequestBlock.openLimit);
    });

    test('quota que falha não impede pedir (o servidor revalida)', () async {
      final h = _Harness();
      h.repo.quotaFailure = const ClientRequestFailure(
        ClientRequestFailureKind.unknown,
      );
      await h.c.start();
      expect(h.c.quota, isNull);
      expect(h.c.maxOffices, 3);
      h.c
        ..toggleOffice('o-ribeira')
        ..toggleType('t1');
      expect(h.c.block, isNull);
    });
  });

  group('offline', () {
    test('escolher funciona; pedir e dar acesso não', () async {
      final h = _Harness();
      final c = await h.started();
      h.connectivity.reportNetworkFailure();
      c
        ..toggleOffice('o-ribeira')
        ..toggleType('t1');
      expect(c.isOfficeSelected('o-ribeira'), isTrue);
      expect(c.block, NewClientRequestBlock.offline);
      expect(c.canGrantAccess, isFalse);
      expect(c.openConfirmation(), isFalse);
      h.connectivity.reportReachable();
      expect(c.block, isNull);
      expect(c.canGrantAccess, isTrue);
    });

    test('a ligação volta: relê o que falhou', () async {
      final h = _Harness();
      await h.c.start();
      h.requests.failNext = const RequestFailure(RequestFailureKind.network);
      await h.c.loadCatalog();
      expect(h.c.catalogLoad, RequestsLoad.error);
      expect(h.connectivity.online, isFalse);
      h.connectivity.reportReachable();
      await pumpEventQueue();
      expect(h.c.catalogLoad, RequestsLoad.ready);
    });
  });

  group('pedir', () {
    Future<_Harness> ready({
      List<String> offices = const ['o-ribeira'],
      List<String> types = const ['t1'],
      String note = '',
    }) async {
      final h = _Harness();
      final c = await h.started();
      for (final o in offices) {
        c.toggleOffice(o);
      }
      for (final t in types) {
        c.toggleType(t);
      }
      c.setNote(note);
      return h;
    }

    test('1 tipo, 1 escritório: feito, no handoff, destino resposta', () async {
      final h = await ready(note: ' Tenho um cão ');
      final c = h.c;
      expect(c.openConfirmation(), isTrue);
      expect(c.phase, NewClientRequestPhase.confirming);
      expect(c.idempotencyKey, 'k1');
      final phases = <NewClientRequestPhase>[];
      c.addListener(() => phases.add(c.phase));
      final r = await c.confirm();
      expect(phases.first, NewClientRequestPhase.sending);
      expect(c.phase, NewClientRequestPhase.done);
      expect(r, isNotNull);
      expect(r!.destination, ClientRequestDestinationKind.respond);
      expect(r.replayed, isFalse);
      expect(c.result, same(r));
      final call = h.repo.createCalls.single;
      expect(call.idempotencyKey, 'k1');
      expect(call.officeIds, ['o-ribeira']);
      expect(call.typeCodes, ['t1']);
      expect(call.note, ' Tenho um cão ');
      // O ecrã de destino lê o aviso uma só vez.
      expect(h.handoff.takeForRequest('other'), isNull);
      expect(h.handoff.takeForRequest(r.singleRequestId!), same(r));
      expect(h.handoff.takeForRequest(r.singleRequestId!), isNull);
    });

    test('1 tipo, 2 escritórios: ecrã por pedido', () async {
      final h = await ready(offices: ['o-ribeira', 'o-atlantico']);
      h.c.openConfirmation();
      final r = (await h.c.confirm())!;
      expect(r.destination, ClientRequestDestinationKind.group);
      expect(r.officeCount, 2);
      expect(h.repo.createCalls.single.officeIds, ['o-ribeira', 'o-atlantico']);
      expect(h.handoff.takeForMyRequests(), isNull);
      expect(h.handoff.takeForGroup(r.batchId, 't1'), same(r));
    });

    test('vários tipos: "Os meus pedidos"', () async {
      final h = await ready(types: ['t2', 't1']);
      h.c.openConfirmation();
      final r = (await h.c.confirm())!;
      expect(r.destination, ClientRequestDestinationKind.myRequests);
      expect(h.repo.createCalls.single.typeCodes, ['t1', 't2']);
      expect(r.typeNames, ['t1', 't2']);
      expect(h.handoff.takeForMyRequests(), same(r));
    });

    test('duplo toque não duplica', () async {
      final h = await ready();
      h.repo.createGate = Completer<void>();
      h.c.openConfirmation();
      final first = h.c.confirm();
      expect(h.c.phase, NewClientRequestPhase.sending);
      expect(await h.c.confirm(), isNull, reason: 'o 2.º toque não faz nada');
      // Enquanto pede, nada muda nem fecha.
      h.c
        ..cancelConfirmation()
        ..toggleType('t2')
        ..setNote('outra');
      expect(h.c.phase, NewClientRequestPhase.sending);
      expect(h.c.isTypeSelected('t2'), isFalse);
      h.repo.createGate!.complete();
      expect(await first, isNotNull);
      expect(h.repo.createCalls, hasLength(1));
      expect(await h.c.confirm(), isNull, reason: 'nada depois do sucesso');
      expect(h.c.openConfirmation(), isFalse);
      expect(h.repo.createCalls, hasLength(1));
    });

    test('rede: nada feito, escolha mantida; "Tentar de novo" com a mesma '
        'chave devolve replayed', () async {
      final h = await ready(offices: ['o-ribeira', 'o-atlantico']);
      h.repo.loseNextResponse = true; // o servidor cria, a resposta perde-se
      h.c.openConfirmation();
      expect(await h.c.confirm(), isNull);
      expect(h.c.phase, NewClientRequestPhase.confirming);
      expect(h.c.sendError, ClientRequestSendError.network);
      expect(h.c.result, isNull, reason: 'sem confirmação, nada de "feito"');
      expect(h.connectivity.online, isFalse);
      expect(h.c.selectedOffices.length, 2);
      expect(h.c.isTypeSelected('t1'), isTrue);

      final r = await h.c.confirm(); // "Tentar de novo"
      expect(r, isNotNull);
      expect(r!.replayed, isTrue);
      expect(h.c.phase, NewClientRequestPhase.done);
      expect(h.connectivity.online, isTrue);
      expect(
        [for (final c in h.repo.createCalls) c.idempotencyKey],
        ['k1', 'k1'],
      );
      expect(h.repo.sent, hasLength(1), reason: 'um só envio no servidor');
    });

    test('rede sem criar: a repetição cria com a mesma chave', () async {
      final h = await ready();
      h.repo.createFailure = const ClientRequestFailure(
        ClientRequestFailureKind.network,
      );
      h.c.openConfirmation();
      expect(await h.c.confirm(), isNull);
      final r = await h.c.confirm();
      expect(r!.replayed, isFalse);
      expect(h.repo.createCalls.map((c) => c.idempotencyKey).toSet(), {'k1'});
    });

    test('"Rever antes": mesma escolha, mesma chave; outra escolha, chave '
        'nova', () async {
      final h = await ready();
      h.repo.createFailure = const ClientRequestFailure(
        ClientRequestFailureKind.network,
      );
      h.c.openConfirmation();
      await h.c.confirm();
      h.c.cancelConfirmation();
      expect(h.c.phase, NewClientRequestPhase.editing);
      expect(h.c.sendError, isNull);
      h.connectivity.reportReachable();
      h.c.openConfirmation();
      expect(h.c.idempotencyKey, 'k1');
      h.c.cancelConfirmation();
      h.c.toggleType('t2');
      h.c.openConfirmation();
      expect(h.c.idempotencyKey, 'k2');
      h.c.cancelConfirmation();
      h.c.toggleType('t2');
      h.c.openConfirmation();
      expect(h.c.idempotencyKey, 'k3', reason: 'cada mudança é outra intenção');
    });

    test('limite diário recusado pelo servidor', () async {
      final h = await ready();
      final at = DateTime.utc(2026, 12, 4, 8);
      h.repo.limitNext = ClientRequestsLimited(
        ClientRequestLimit.daily,
        retryAt: at,
      );
      h.repo.quotaValue = ClientRequestQuota(sends24h: 5, sendsRetryAt: at);
      h.c.openConfirmation();
      expect(await h.c.confirm(), isNull);
      expect(h.c.phase, NewClientRequestPhase.confirming);
      expect(h.c.sendError, ClientRequestSendError.dailyLimit);
      expect(h.c.retryAt, at);
      expect(h.c.result, isNull);
      h.c.cancelConfirmation(); // "Voltar ao pedido"
      expect(h.c.block, NewClientRequestBlock.dailyLimit);
      await pumpEventQueue();
      expect(h.repo.quotaCalls, 2, reason: 'relê os limites');
      expect(h.c.isTypeSelected('t1'), isTrue);
    });

    test('limite de pedidos em curso recusado pelo servidor', () async {
      final h = await ready();
      h.repo.limitNext = const ClientRequestsLimited(ClientRequestLimit.open);
      h.c.openConfirmation();
      expect(await h.c.confirm(), isNull);
      expect(h.c.sendError, ClientRequestSendError.openLimit);
      expect(h.c.result, isNull);
    });

    test('escritório sem acesso: sai da escolha, o resto fica', () async {
      final h = await ready(offices: ['o-ribeira', 'o-atlantico']);
      h.repo.createFailure = const ClientRequestFailure(
        ClientRequestFailureKind.officeNotAvailable,
        detail: 'o-atlantico',
      );
      h.repo.officeList = [
        _Fake.ribeira,
        _Fake.withdrawn('o-atlantico', 'Atlântico Mediação'),
      ];
      h.c.openConfirmation();
      expect(await h.c.confirm(), isNull);
      expect(h.c.sendError, ClientRequestSendError.officeUnavailable);
      expect(h.c.lostOfficeId, 'o-atlantico');
      expect(h.c.lostOfficeName, 'Atlântico Mediação');
      await pumpEventQueue();
      expect([for (final o in h.c.selectedOffices) o.officeId], ['o-ribeira']);
      expect(h.c.isTypeSelected('t1'), isTrue);
      expect(
        h.c.unavailableOffices.map((o) => o.officeId),
        contains('o-atlantico'),
      );
    });

    test('005b reservado: escritório que não aceita pedidos', () async {
      final h = await ready();
      h.repo.createFailure = const ClientRequestFailure(
        ClientRequestFailureKind.officeNotAccepting,
        detail: 'o-ribeira',
      );
      h.c.openConfirmation();
      await h.c.confirm();
      expect(h.c.sendError, ClientRequestSendError.officeNotAccepting);
      expect(h.c.lostOfficeId, 'o-ribeira');
    });

    test('tipo que saiu do catálogo: relê e tira-o', () async {
      final h = await ready(types: ['t1', 't2']);
      h.repo.createFailure = const ClientRequestFailure(
        ClientRequestFailureKind.invalidInput,
        detail: 't2',
      );
      h.requests.catalogTypes.removeWhere((t) => t.code != 't1');
      h.c.openConfirmation();
      await h.c.confirm();
      expect(h.c.sendError, ClientRequestSendError.catalogChanged);
      await pumpEventQueue();
      expect([for (final t in h.c.selectedTypes) t.code], ['t1']);
    });

    test('chave reutilizada: a tentativa seguinte leva chave nova', () async {
      final h = await ready();
      h.repo.createFailure = const ClientRequestFailure(
        ClientRequestFailureKind.idempotencyKeyReused,
      );
      h.c.openConfirmation();
      await h.c.confirm();
      expect(h.c.sendError, ClientRequestSendError.unknown);
      expect(await h.c.confirm(), isNotNull);
      expect(
        [for (final c in h.repo.createCalls) c.idempotencyKey],
        ['k1', 'k2'],
      );
    });

    test('email por confirmar, sem autorização e genérico', () async {
      for (final (kind, error) in [
        (
          ClientRequestFailureKind.emailNotConfirmed,
          ClientRequestSendError.emailNotConfirmed,
        ),
        (
          ClientRequestFailureKind.notAuthorized,
          ClientRequestSendError.notAuthorized,
        ),
        (ClientRequestFailureKind.noteTooLong, ClientRequestSendError.unknown),
        (ClientRequestFailureKind.unknown, ClientRequestSendError.unknown),
        (ClientRequestFailureKind.invalidInput, ClientRequestSendError.unknown),
      ]) {
        final h = await ready();
        h.repo.createFailure = ClientRequestFailure(
          kind,
          detail: kind == ClientRequestFailureKind.invalidInput
              ? 'offices'
              : null,
        );
        h.c.openConfirmation();
        expect(await h.c.confirm(), isNull);
        expect(h.c.sendError, error, reason: '$kind');
        expect(h.c.phase, NewClientRequestPhase.confirming);
      }
    });
  });

  group('dar acesso de novo', () {
    test(
      'volta ao Novo pedido com o escritório escolhido e realçado',
      () async {
        final h = _Harness();
        final c = await h.started();
        c.toggleType('t1');
        expect(c.unavailableOffices.single.officeId, 'o-sintra');
        h.repo.officeList = [
          _Fake.ribeira,
          _Fake.atlantico,
          _Fake.active('o-sintra', 'Sintra Seguros'),
        ];
        h.handoff.putReaccepted('o-sintra');
        await pumpEventQueue();
        expect(c.isOfficeSelected('o-sintra'), isTrue);
        expect(c.highlightedOfficeId, 'o-sintra');
        expect(c.unavailableOffices, isEmpty);
        expect(c.isTypeSelected('t1'), isTrue, reason: 'a escolha fica');
        expect(h.handoff.takeReaccepted(), isNull, reason: 'lido uma vez');
        c.clearHighlight();
        expect(c.highlightedOfficeId, isNull);
      },
    );

    test('com o ecrã construído de novo, lê a passagem ao arrancar', () async {
      final handoff = ClientRequestsHandoff()..putReaccepted('o-sintra');
      final h = _Harness(
        handoff: handoff,
        offices: [_Fake.ribeira, _Fake.active('o-sintra', 'Sintra Seguros')],
      );
      final c = await h.started();
      expect(c.isOfficeSelected('o-sintra'), isTrue);
      expect(c.highlightedOfficeId, 'o-sintra');
    });
  });

  group('correções do QA da 005a', () {
    test(
      'BUG-1: a confirmação guarda o que foi pedido, não a releitura',
      () async {
        final h = _Harness(
          offices: [
            _Fake.ribeira,
            _Fake.atlantico,
            _Fake.active('o-l', 'Lima'),
          ],
        );
        final c = await h.started();
        c.toggleOffice('o-atlantico');
        c.toggleType('t1');
        h.repo
          ..createFailure = const ClientRequestFailure(
            ClientRequestFailureKind.officeNotAvailable,
            detail: 'o-atlantico',
          )
          ..officeList = [
            _Fake.ribeira,
            _Fake.active('o-l', 'Lima'),
            _Fake.withdrawn('o-atlantico', 'Atlântico Mediação'),
          ];
        c.openConfirmation();
        expect(await c.confirm(), isNull);
        await pumpEventQueue();
        expect(c.selectedOffices, isEmpty, reason: 'a escolha ao vivo mudou');
        expect([for (final o in c.askedOffices) o.officeId], ['o-atlantico']);
        expect(c.askedTypes.map((t) => t.code), ['t1']);
        expect(c.askedCount, 1);
      },
    );

    test('BUG-2: o único que resta não é escolhido em silêncio, mas pode '
        'ser escolhido', () async {
      final h = _Harness(offices: [_Fake.ribeira, _Fake.atlantico]);
      final c = await h.started();
      c.toggleOffice('o-atlantico');
      c.toggleType('t1');
      h.repo
        ..createFailure = const ClientRequestFailure(
          ClientRequestFailureKind.officeNotAvailable,
          detail: 'o-atlantico',
        )
        ..officeList = [
          _Fake.ribeira,
          _Fake.withdrawn('o-atlantico', 'Atlântico Mediação'),
        ];
      c.openConfirmation();
      await c.confirm();
      await pumpEventQueue();
      expect(c.isOfficeSelected('o-ribeira'), isFalse);
      expect(c.selectedOffices, isEmpty);
      expect(c.block, NewClientRequestBlock.chooseOffice);
      expect(c.singleOffice, isFalse, reason: 'tem de poder escolher');
      c.cancelConfirmation();
      c.toggleOffice('o-ribeira');
      expect(c.isOfficeSelected('o-ribeira'), isTrue);
      expect(c.block, isNull);
    });

    test(
      'BUG-2: só um escritório desde o início: escolhido na 1.ª carga',
      () async {
        final h = _Harness(offices: [_Fake.ribeira, _Fake.sintra]);
        final c = await h.started();
        expect(c.isOfficeSelected('o-ribeira'), isTrue);
        expect(c.singleOffice, isTrue);
      },
    );

    test(
      'BUG-5: ao voltar, o escritório fica escolhido e é anunciado',
      () async {
        final h = _Harness();
        final c = await h.started();
        h.repo.officeList = [
          _Fake.ribeira,
          _Fake.atlantico,
          _Fake.active('o-sintra', 'Sintra Seguros'),
        ];
        h.handoff.putReaccepted('o-sintra');
        await pumpEventQueue();
        final r = c.takeReaccepted()!;
        expect(r.officeName, 'Sintra Seguros');
        expect(r.chosen, isTrue);
        expect(c.reacceptedNotChosen, isNull);
        expect(c.takeReaccepted(), isNull, reason: 'anunciado uma só vez');
      },
    );

    test('BUG-5: com 3 escritórios já escolhidos, volta por escolher e '
        'explica-se', () async {
      final h = _Harness(
        offices: [
          _Fake.ribeira,
          _Fake.atlantico,
          _Fake.active('o-a', 'A Seguros'),
          _Fake.sintra,
        ],
      );
      final c = await h.started();
      for (final id in ['o-ribeira', 'o-atlantico', 'o-a']) {
        c.toggleOffice(id);
      }
      expect(c.officeLimitReached, isTrue);
      h.repo.officeList = [
        _Fake.ribeira,
        _Fake.atlantico,
        _Fake.active('o-a', 'A Seguros'),
        _Fake.active('o-sintra', 'Sintra Seguros'),
      ];
      h.handoff.putReaccepted('o-sintra');
      await pumpEventQueue();
      expect(c.highlightedOfficeId, 'o-sintra');
      expect(c.isOfficeSelected('o-sintra'), isFalse);
      final r = c.takeReaccepted()!;
      expect(r.chosen, isFalse);
      expect(c.reacceptedNotChosen?.officeName, 'Sintra Seguros');
      c.toggleOffice('o-a');
      expect(c.reacceptedNotChosen, isNull, reason: 'a escolha mudou');
    });
  });
}
