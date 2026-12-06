// Tarefa 2 da 006b: máquinas de estado da cliente. A secção Ofertas (o pé
// de cada folha, a pergunta da decisão 3, "Retirar acesso e voltar às
// ofertas"), a página de escolha ("A partilhar…", duplo toque, offline,
// idempotência, texto da 001 mudado, decisão 3) e o contexto do pedido
// nascido da escolha (o aviso uma vez).
import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:promediacao/app/connectivity.dart';
import 'package:promediacao/features/consent/domain/consent_models.dart';
import 'package:promediacao/features/requests/application/choose_offer_controller.dart';
import 'package:promediacao/features/requests/application/offers_handoff.dart';
import 'package:promediacao/features/requests/application/public_request_controller.dart';
import 'package:promediacao/features/requests/application/public_request_offers_controller.dart';
import 'package:promediacao/features/requests/application/public_requests_handoff.dart';
import 'package:promediacao/features/requests/application/request_public_context_controller.dart';
import 'package:promediacao/features/requests/domain/offer_models.dart';
import 'package:promediacao/features/requests/domain/public_request_models.dart';

import '../consent/consent_test_helpers.dart';
import 'fake_offers_repository.dart';
import 'fake_public_requests_repository.dart';

class _H {
  _H() {
    addTearDown(connectivity.dispose);
    addTearDown(handoff.dispose);
    // A escolha muda o pedido público, como no servidor.
    offers.onChosen = (c) => put(
      myRequestWith(
        c.publicRequestId,
        phase: PublicRequestPhase.chosen,
        canChoose: false,
        chooseBlock: ChooseBlock.choicePending,
        choice: choiceOf(c.offerId, officeName: c.officeName),
      ),
    );
  }

  final offers = FakeOffersRepository();
  final requests = FakePublicRequestsRepository();
  final consent = FakeConsentRepository();
  final connectivity = AppConnectivity();
  final handoff = OffersHandoff();
  var _keys = 0;

  void put(MyPublicRequest r) => requests.stored[r.id] = MyPublicRequestDetail(
    request: r,
    consentVersion: 'v0',
    summary: summaryFor(autoAnswers),
  );

  ChooseOfferController choose(
    String offerId, {
    String pr = 'pr1',
    PreviousAccessDecision? previousAccess,
  }) {
    final c = ChooseOfferController(
      offers,
      requests,
      consent,
      connectivity,
      handoff,
      publicRequestId: pr,
      offerId: offerId,
      previousAccess: previousAccess,
      newKey: () => 'k${++_keys}',
    );
    addTearDown(c.dispose);
    return c;
  }

  Future<PublicRequestOffersController> section({String pr = 'pr1'}) async {
    final parent = PublicRequestController(
      requests,
      connectivity,
      PublicRequestsHandoff(),
      publicRequestId: pr,
    );
    addTearDown(parent.dispose);
    final c = PublicRequestOffersController(
      offers,
      consent,
      connectivity,
      parent,
    );
    addTearDown(c.dispose);
    await parent.start();
    await c.start();
    return c;
  }
}

/// Duas ofertas disponíveis no pedido 'pr1'.
void _twoOffers(_H h, {PublicRequestChoice? choice}) {
  h.offers.clientOffers['pr1'] = [
    clientOffer('of1'),
    clientOffer('of2', position: 2, officeId: 'o-sol', officeName: 'Sol'),
  ];
  h.put(myRequestWith('pr1', offersCount: 2, choice: choice));
}

/// A escolha anterior ('of1', Ribeira) passou o prazo, com o acesso ativo.
void _deadlinePassed(_H h) {
  h.offers.clientOffers['pr1'] = [
    clientOffer('of1', canChoose: false, access: OfferAccess.active),
    clientOffer('of2', position: 2, officeId: 'o-sol', officeName: 'Sol'),
  ];
  h.put(
    myRequestWith(
      'pr1',
      offersCount: 2,
      choice: choiceOf('of1', state: ChoiceState.deadlinePassed),
    ),
  );
}

void main() {
  group('secção Ofertas', () {
    test('por ordem de chegada; o pé de cada folha', () async {
      final h = _H();
      h.offers.clientOffers['pr1'] = [
        clientOffer('of2', position: 2),
        clientOffer('of1'),
        clientOffer('of3', position: 3, status: ClientOfferStatus.expired),
      ];
      h.put(myRequestWith('pr1', offersCount: 3));
      final c = await h.section();
      expect(c.load, PublicOffersLoad.ready);
      expect(c.offers.map((o) => o.offerId), ['of1', 'of2', 'of3']);
      expect(c.count, 3);
      expect(c.actionFor(c.offers[0]), OfferChooseAction.choose);
      expect(c.actionFor(c.offers[2]), OfferChooseAction.none);

      h.connectivity.reportNetworkFailure();
      expect(c.actionFor(c.offers[0]), OfferChooseAction.disabled);
      expect(c.disabledReason(c.offers[0]), OfferChooseDisabled.offline);
      expect(c.startChoose('of1'), isNull);
    });

    test(
      'escolha à espera: desativado com a razão; a escolhida sem botão',
      () async {
        final h = _H();
        h.offers.clientOffers['pr1'] = [
          clientOffer(
            'of1',
            status: ClientOfferStatus.chosen,
            canChoose: false,
          ),
          clientOffer('of2', position: 2, canChoose: false),
        ];
        h.put(
          myRequestWith(
            'pr1',
            phase: PublicRequestPhase.chosen,
            canChoose: false,
            chooseBlock: ChooseBlock.choicePending,
            choice: choiceOf('of1'),
          ),
        );
        final c = await h.section();
        expect(c.actionFor(c.offers[0]), OfferChooseAction.none);
        expect(c.actionFor(c.offers[1]), OfferChooseAction.disabled);
        expect(
          c.disabledReason(c.offers[1]),
          OfferChooseDisabled.choicePending,
        );
      },
    );

    test('pedido fechado: sem botões', () async {
      final h = _H();
      h.offers.clientOffers['pr1'] = [clientOffer('of1')];
      h.put(
        myRequestWith(
          'pr1',
          phase: PublicRequestPhase.cancelled,
          canChoose: false,
          chooseBlock: ChooseBlock.closed,
        ),
      );
      final c = await h.section();
      expect(c.actionFor(c.offers.single), OfferChooseAction.none);
    });

    test('sem escolha anterior: segue logo para a página de escolha', () async {
      final h = _H();
      _twoOffers(h);
      final c = await h.section();
      final nav = c.startChoose('of2');
      expect(nav?.offerId, 'of2');
      expect(nav?.previousAccess, isNull);
      expect(c.askingPreviousAccess, isFalse);
    });

    test('decisão 3: pergunta antes de escolher outra; a resposta vai na '
        'rota; fechar sem resposta', () async {
      final h = _H();
      _deadlinePassed(h);
      final c = await h.section();
      expect(c.startChoose('of2'), isNull);
      expect(c.askingPreviousAccess, isTrue);
      expect(c.askingFor, 'of2');
      expect(c.choice?.officeName, 'Ribeira Seguros');
      final nav = c.answerPreviousAccess(PreviousAccessDecision.withdraw);
      expect(nav?.offerId, 'of2');
      expect(nav?.previousAccess, PreviousAccessDecision.withdraw);
      expect(c.askingPreviousAccess, isFalse);

      c.startChoose('of2');
      c.dismissPreviousAccess();
      expect(c.askingPreviousAccess, isFalse);
      expect(c.answerPreviousAccess(PreviousAccessDecision.keep), isNull);
    });

    test('decisão 3: acesso anterior já retirado, sem pergunta', () async {
      final h = _H();
      h.offers.clientOffers['pr1'] = [
        clientOffer('of1', canChoose: false, access: OfferAccess.withdrawn),
        clientOffer('of2', position: 2),
      ];
      h.put(
        myRequestWith(
          'pr1',
          choice: choiceOf('of1', state: ChoiceState.deadlinePassed),
        ),
      );
      final c = await h.section();
      expect(c.startChoose('of2')?.previousAccess, isNull);
    });

    test('3.9: retirar o acesso acima de 10% e voltar às ofertas', () async {
      final h = _H();
      h.offers.clientOffers['pr1'] = [
        clientOffer('of1', status: ClientOfferStatus.chosen, canChoose: false),
        clientOffer('of2', position: 2, canChoose: false),
      ];
      h.put(
        myRequestWith(
          'pr1',
          phase: PublicRequestPhase.confirmed,
          canChoose: false,
          chooseBlock: ChooseBlock.choiceConfirmed,
          choice: choiceOf(
            'of1',
            state: ChoiceState.confirmed,
            confirmedPremium: const EuroAmount(59000),
            aboveMaxPct: 14,
            overThreshold: true,
          ),
        ),
      );
      h.consent.grants = [activeGrant(id: 'ribeira')];
      final c = await h.section();
      expect(c.showOverThreshold, isTrue);
      expect(c.actionFor(c.offers[1]), OfferChooseAction.none);

      expect(c.openWithdraw(), isTrue);
      h.consent.writeFailure = const ConsentFailure(ConsentFailureKind.network);
      expect(await c.confirmWithdraw(), isFalse);
      expect(c.withdrawFailed, isTrue);
      expect(c.withdrawPhase, WithdrawPhase.confirming);
      h.connectivity.reportReachable();
      h.consent.writeFailure = null;

      // O servidor reabre a escolha depois da retirada.
      h.offers.clientOffers['pr1'] = [
        clientOffer(
          'of1',
          canChoose: false,
          access: OfferAccess.withdrawn,
          status: ClientOfferStatus.superseded,
        ),
        clientOffer('of2', position: 2),
      ];
      h.put(
        myRequestWith(
          'pr1',
          choice: choiceOf('of1', state: ChoiceState.accessWithdrawn),
        ),
      );
      final offersBefore = h.offers.calls.where((x) => x == 'offers').length;
      h.consent.writeGate = Completer<void>();
      final done = c.confirmWithdraw();
      await pumpEventQueue();
      expect(c.withdrawPhase, WithdrawPhase.withdrawing);
      c.dismissWithdraw();
      expect(c.withdrawPhase, WithdrawPhase.withdrawing);
      h.consent.writeGate!.complete();
      expect(await done, isTrue);
      expect(h.consent.calls, contains('retirada:ribeira'));
      expect(c.withdrawPhase, WithdrawPhase.idle);
      expect(
        h.offers.calls.where((x) => x == 'offers').length,
        greaterThan(offersBefore),
      );
      expect(c.showOverThreshold, isFalse);
      expect(c.actionFor(c.offers[1]), OfferChooseAction.choose);
    });

    test('3.9: já retirado noutro sítio conta como feito', () async {
      final h = _H();
      h.offers.clientOffers['pr1'] = [clientOffer('of1')];
      h.put(
        myRequestWith(
          'pr1',
          choice: choiceOf(
            'of1',
            state: ChoiceState.confirmed,
            overThreshold: true,
          ),
        ),
      );
      final c = await h.section();
      c.openWithdraw();
      expect(await c.confirmWithdraw(), isTrue);
      expect(h.consent.calls, isNot(contains(startsWith('retirada'))));
    });

    test('erro ao carregar e volta sozinho com a ligação', () async {
      final h = _H();
      _twoOffers(h);
      h.offers.failNext['offers'] = const OfferFailure(
        OfferFailureKind.network,
      );
      final c = await h.section();
      expect(c.load, PublicOffersLoad.error);
      h.connectivity.reportReachable();
      await pumpEventQueue();
      expect(c.load, PublicOffersLoad.ready);
      expect(c.count, 2);
    });
  });

  group('escolher a oferta', () {
    test('abre com a oferta, o texto da 001 e o prazo', () async {
      final h = _H();
      _twoOffers(h);
      final c = h.choose('of1');
      expect(c.block, ChooseOfferBlock.loading);
      await c.start();
      expect(c.load, ChooseOfferLoad.ready);
      expect(c.officeName, 'Ribeira Seguros');
      expect(c.consentText?.version, 'v0');
      expect(c.confirmUntil, DateTime(2026, 12, 10));
      expect(c.reaccess, isFalse);
      expect(c.needsPreviousAccess, isFalse);
      expect(c.canChoose, isTrue);
    });

    test('já não pode ser escolhida: só voltar', () async {
      final h = _H();
      h.offers.clientOffers['pr1'] = [
        clientOffer('of1', status: ClientOfferStatus.expired, canChoose: false),
      ];
      h.put(myRequestWith('pr1'));
      final c = h.choose('of1');
      await c.start();
      expect(c.load, ChooseOfferLoad.unavailable);
      expect(c.block, ChooseOfferBlock.unavailable);
      expect(await c.choose(), isNull);
      expect(h.offers.chooseCalls, isEmpty);
    });

    test('"A partilhar…", duplo toque, depois o handoff', () async {
      final h = _H();
      _twoOffers(h);
      final c = h.choose('of1');
      await c.start();
      h.offers.gate = Completer<void>();
      final first = c.choose();
      await pumpEventQueue();
      expect(c.sharing, isTrue);
      expect(c.block, ChooseOfferBlock.sharing);
      expect(c.canCancel, isFalse);
      expect(await c.choose(), isNull);
      h.offers.gate!.complete();
      final choice = await first;
      expect(choice?.requestId, 'q-of1');
      expect(h.offers.chooseCalls, hasLength(1));
      expect(h.offers.chooseCalls.single.consentVersion, 'v0');
      expect(c.block, ChooseOfferBlock.chosen);
      expect(h.handoff.takeChosenForRequest('q-of1')?.offerId, 'of1');
    });

    test('offline: desativado sem erro', () async {
      final h = _H();
      _twoOffers(h);
      final c = h.choose('of1');
      await c.start();
      h.connectivity.reportNetworkFailure();
      expect(c.block, ChooseOfferBlock.offline);
      expect(c.error, isNull);
      expect(await c.choose(), isNull);
      expect(h.offers.chooseCalls, isEmpty);
    });

    test('resposta perdida: "Tentar de novo" com a mesma chave', () async {
      final h = _H();
      _twoOffers(h);
      final c = h.choose('of1');
      await c.start();
      h.offers.loseNextResponse.add('choose');
      expect(await c.choose(), isNull);
      expect(c.error, ChooseOfferError.network);
      h.connectivity.reportReachable();
      final again = await c.choose();
      expect(again?.replayed, isTrue);
      expect(h.offers.chooseCalls.map((x) => x.key).toSet(), {'k1'});
    });

    test(
      'resposta perdida e a oferta já escolhida: vê a escolha no pedido',
      () async {
        final h = _H();
        _twoOffers(h);
        final c = h.choose('of1');
        await c.start();
        h.offers.loseNextResponse.add('choose');
        await c.choose();
        h.connectivity.reportReachable();
        h.offers.failNext['choose'] = const OfferFailure(
          OfferFailureKind.offerNotAvailable,
        );
        final landed = await c.choose();
        expect(landed?.replayed, isTrue);
        expect(landed?.requestId, 'q-of1');
        expect(c.result, isNotNull);
      },
    );

    test('indisponível entretanto: nada foi partilhado', () async {
      final h = _H();
      _twoOffers(h);
      final c = h.choose('of1');
      await c.start();
      h.offers.failNext['choose'] = const OfferFailure(
        OfferFailureKind.offerNotAvailable,
      );
      expect(await c.choose(), isNull);
      expect(c.error, ChooseOfferError.unavailable);
      expect(c.block, ChooseOfferBlock.unavailable);
    });

    test('texto da 001 mudou: o novo fica à vista e escolhe com ele', () async {
      final h = _H();
      _twoOffers(h);
      final c = h.choose('of1');
      await c.start();
      h.offers.consentVersion = 'v1';
      h.consent
        ..version = 'v1'
        ..texts['v1'] = 'Autorização de acesso (nova).';
      expect(await c.choose(), isNull);
      expect(c.error, ChooseOfferError.consentOutdated);
      expect(c.consentText?.version, 'v1');
      expect(await c.choose(), isNotNull);
      expect(h.offers.chooseCalls.last.consentVersion, 'v1');
    });

    test('voltar a dar acesso a quem já o tinha retirado', () async {
      final h = _H();
      h.offers.clientOffers['pr1'] = [
        clientOffer(
          'of1',
          access: OfferAccess.withdrawn,
          accessWithdrawnAt: DateTime.utc(2026, 12, 6, 9),
        ),
      ];
      h.put(myRequestWith('pr1'));
      final c = h.choose('of1');
      await c.start();
      expect(c.reaccess, isTrue);
      expect(c.accessWithdrawnAt, DateTime.utc(2026, 12, 6, 9));
      expect((await c.choose())?.reaccess, isTrue);
    });

    test('decisão 3: sem resposta não escolhe; com ela vai numa só '
        'operação; mudar a resposta muda a chave', () async {
      final h = _H();
      _deadlinePassed(h);
      h.offers.needsPreviousAccess.add('pr1');
      final c = h.choose('of2');
      await c.start();
      expect(c.previousChoice?.officeName, 'Ribeira Seguros');
      expect(c.needsPreviousAccess, isTrue);
      expect(c.block, ChooseOfferBlock.needsPreviousAccess);
      expect(await c.choose(), isNull);

      c.setPreviousAccess(PreviousAccessDecision.keep);
      expect(c.withdrawsPrevious, isFalse);
      c.setPreviousAccess(PreviousAccessDecision.withdraw);
      expect(c.withdrawsPrevious, isTrue);
      expect(c.canChoose, isTrue);
      final choice = await c.choose();
      expect(choice?.previousAccess, PreviousAccessDecision.withdraw);
      expect(h.offers.chooseCalls.single.key, 'k2');
      expect(
        h.offers.chooseCalls.single.previousAccess,
        PreviousAccessDecision.withdraw,
      );
    });

    test('decisão 3 pela rota: sem pergunta', () async {
      final h = _H();
      _deadlinePassed(h);
      final c = h.choose('of2', previousAccess: PreviousAccessDecision.keep);
      await c.start();
      expect(c.needsPreviousAccess, isFalse);
      await c.choose();
      expect(
        h.offers.chooseCalls.single.previousAccess,
        PreviousAccessDecision.keep,
      );
    });

    test('decisão 3 pedida pelo servidor: a pergunta abre', () async {
      final h = _H();
      _twoOffers(h);
      h.offers.needsPreviousAccess.add('pr1');
      final c = h.choose('of2');
      await c.start();
      expect(c.needsPreviousAccess, isFalse);
      expect(await c.choose(), isNull);
      expect(c.error, ChooseOfferError.previousAccessRequired);
      expect(c.needsPreviousAccess, isTrue);
      c.setPreviousAccess(PreviousAccessDecision.keep);
      expect(c.error, isNull);
      expect(await c.choose(), isNotNull);
    });
  });

  group('contexto do pedido nascido da escolha', () {
    RequestPublicContextController context(_H h, {String id = 'q-of1'}) {
      final c = RequestPublicContextController(
        h.offers.requestContext,
        h.connectivity,
        requestId: id,
        handoff: h.handoff,
      );
      addTearDown(c.dispose);
      return c;
    }

    test('o aviso "Pedido feito" uma vez; a oferta escolhida', () async {
      final h = _H();
      _twoOffers(h);
      h.offers.contexts['q-of1'] = requestContext(requestId: 'q-of1');
      final choose = h.choose('of1');
      await choose.start();
      await choose.choose();

      final c = context(h);
      await c.start();
      expect(c.chosen?.officeName, 'Ribeira Seguros');
      expect(c.load, RequestContextLoad.ready);
      expect(c.context?.offer.insurerLabel, 'Fidelidade');

      final again = context(h);
      await again.start();
      expect(again.chosen, isNull);
    });

    test('pedido que não nasceu de uma escolha; erro e volta', () async {
      final h = _H();
      final c = context(h, id: 'q9');
      await c.start();
      expect(c.load, RequestContextLoad.none);

      h.offers.failNext['requestContext'] = const OfferFailure(
        OfferFailureKind.network,
      );
      await c.reload();
      expect(c.load, RequestContextLoad.error);
      h.offers.contexts['q9'] = requestContext(requestId: 'q9');
      h.connectivity.reportReachable();
      await pumpEventQueue();
      expect(c.load, RequestContextLoad.ready);
    });
  });
}
