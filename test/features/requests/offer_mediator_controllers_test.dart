// Tarefa 2 da 006b: máquinas de estado do mediador. "Dar oferta" (validação
// ao vivo, teto de 1,35x, nota sem contactos, folha ao vivo, "A enviar…",
// duplo toque, offline, idempotência, alterar uma vez), o resumo e a lista
// com a sua oferta, confirmar o prémio (desvio, motivo acima do máximo),
// recusar, bloquear, os bloqueados e "As minhas ofertas".
import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:promediacao/app/connectivity.dart';
import 'package:promediacao/features/requests/application/block_client_controller.dart';
import 'package:promediacao/features/requests/application/my_offers_controller.dart';
import 'package:promediacao/features/requests/application/offer_form_controller.dart';
import 'package:promediacao/features/requests/application/offers_handoff.dart';
import 'package:promediacao/features/requests/application/premium_confirm_controller.dart';
import 'package:promediacao/features/requests/application/public_request_blocks_controller.dart';
import 'package:promediacao/features/requests/application/public_request_summary_controller.dart';
import 'package:promediacao/features/requests/application/public_requests_list_controller.dart';
import 'package:promediacao/features/requests/application/refuse_request_controller.dart';
import 'package:promediacao/features/requests/domain/offer_models.dart';
import 'package:promediacao/features/requests/domain/offer_rules.dart';
import 'package:promediacao/features/requests/domain/public_request_models.dart';

import 'fake_offers_repository.dart';
import 'fake_public_requests_repository.dart';

const _settings = OfficePublicSettings(
  officeId: 'office-1',
  enabled: true,
  officeDistrict: 'porto',
  officeDistrictLabel: 'Porto',
  asfNumber: '407285113',
  typeCodes: ['automovel'],
  districts: ['porto', 'braga'],
  termsVersion: '2026-12-03',
  termsCurrentVersion: '2026-12-03',
  termsOutdated: false,
);

class _H {
  _H() {
    addTearDown(connectivity.dispose);
    addTearDown(handoff.dispose);
    requests
      ..settingsValue = _settings
      ..mediatorItems = [mediatorRequest('pr1'), mediatorRequest('pr2')];
  }

  final offers = FakeOffersRepository();
  final requests = FakePublicRequestsRepository();
  final connectivity = AppConnectivity();
  final handoff = OffersHandoff();
  var _keys = 0;

  OfferFormController form({String id = 'pr1'}) {
    final c = OfferFormController(
      offers,
      requests,
      connectivity,
      handoff,
      publicRequestId: id,
      officeName: 'Ribeira Seguros',
      now: () => DateTime(2026, 12, 4, 11),
      newKey: () => 'k${++_keys}',
    );
    addTearDown(c.dispose);
    return c;
  }

  PublicRequestSummaryController summary({String id = 'pr1'}) {
    final c = PublicRequestSummaryController(
      requests,
      connectivity,
      publicRequestId: id,
      offers: offers,
      offersHandoff: handoff,
    );
    addTearDown(c.dispose);
    return c;
  }

  PremiumConfirmController premium({String id = 'q1'}) {
    final c = PremiumConfirmController(offers, connectivity, requestId: id);
    addTearDown(c.dispose);
    return c;
  }
}

/// Preenche um formulário válido (410 a 520 €).
void _fill(OfferFormController c, {String max = '520'}) {
  c
    ..setInsurer('fidelidade')
    ..setPremiumMin('410')
    ..setPremiumMax(max)
    ..toggleCoverage('rc')
    ..toggleCoverage('danos_proprios')
    ..setDeductible('pct_2')
    ..setNote('Com garagem, o valor deve ficar perto do mínimo.');
}

void main() {
  group('dar oferta', () {
    test('abre com o resumo já lido (sem nova leitura), listas e adesão; '
        'validade por omissão de 15 dias', () async {
      final h = _H();
      h.handoff.rememberSummary(mediatorRequest('pr1'));
      final c = h.form();
      expect(c.load, OfferFormLoad.loading);
      expect(c.canSend, isFalse);
      await c.start();
      expect(c.load, OfferFormLoad.ready);
      expect(c.mode, OfferFormMode.create);
      expect(c.request?.id, 'pr1');
      expect(c.catalog?.typeCode, 'automovel');
      expect(h.requests.calls, isNot(contains('summary')));
      expect(c.validDays, OfferFormController.defaultValidDays);
      expect(c.validUntilFor(15), DateTime(2026, 12, 19));
      expect(c.validDayOptions.first, 7);
      expect(c.validDayOptions.last, 30);
      expect(c.coverageTotal, 5);
    });

    test('sem resumo guardado lê-o e guarda-o; indisponível; limite', () async {
      final h = _H();
      final c = h.form();
      await c.start();
      expect(c.load, OfferFormLoad.ready);
      expect(h.requests.calls.where((x) => x == 'summary'), hasLength(1));
      expect(h.handoff.summaryFor('pr1')?.id, 'pr1');

      final gone = h.form(id: 'pr9');
      await gone.start();
      expect(gone.load, OfferFormLoad.unavailable);

      h.requests.readLimitNext = MediatorPublicReadLimited(
        retryAt: DateTime.utc(2026, 12, 4, 12),
      );
      final limited = h.form(id: 'pr2');
      await limited.start();
      expect(limited.load, OfferFormLoad.readLimited);
      expect(limited.retryAt, DateTime.utc(2026, 12, 4, 12));
    });

    test(
      'falha de rede ao abrir: erro, e volta sozinho com a ligação',
      () async {
        final h = _H();
        h.offers.failNext['offerCatalog'] = const OfferFailure(
          OfferFailureKind.network,
        );
        final c = h.form();
        await c.start();
        expect(c.load, OfferFormLoad.error);
        expect(h.connectivity.online, isFalse);
        h.connectivity.reportReachable();
        await pumpEventQueue();
        expect(c.load, OfferFormLoad.ready);
      },
    );

    test('validação ao vivo: teto de 1,35x, máximo igual ao mínimo, nota '
        'com contactos; os de campo vazio só depois de tentar', () async {
      final h = _H();
      final c = h.form();
      await c.start();
      expect(c.visibleErrors, isEmpty);
      expect(c.errors[OfferField.insurer], OfferFieldError.insurerMissing);

      c.setPremiumMin('410');
      expect(c.maxAllowed, const EuroAmount(55350));
      c.setPremiumMax('560');
      expect(
        c.visibleErrors[OfferField.premiumMax],
        OfferFieldError.maxAboveRatio,
      );
      c.setPremiumMax('553,50');
      expect(c.visibleErrors[OfferField.premiumMax], isNull);
      c.setPremiumMax('400');
      expect(
        c.visibleErrors[OfferField.premiumMax],
        OfferFieldError.maxBelowMin,
      );
      c.setPremiumMax('410');
      expect(c.visibleErrors[OfferField.premiumMax], isNull);
      c.setPremiumMin('abc');
      expect(
        c.visibleErrors[OfferField.premiumMin],
        OfferFieldError.minInvalid,
      );
      c.setPremiumMin('410');

      c.setNote('Ligue para 912 345 678');
      expect(c.visibleErrors[OfferField.note], OfferFieldError.noteHasContact);
      c.setNote('Envie para geral@ribeira.pt');
      expect(c.visibleErrors[OfferField.note], OfferFieldError.noteHasContact);
      c.setNote('Valor <b>');
      expect(c.visibleErrors[OfferField.note], OfferFieldError.noteInvalid);
      c.setNote('x' * 201);
      expect(c.visibleErrors[OfferField.note], OfferFieldError.noteTooLong);
      c.setNote('');

      c.setInsurer(OfferCatalogType.otherInsurer);
      expect(c.needsInsurerOther, isTrue);
      c.setInsurerOther('Seguradora 912345678');
      expect(
        c.visibleErrors[OfferField.insurerOther],
        OfferFieldError.insurerOtherHasContact,
      );
      c.setInsurer(null);

      expect(await c.submit(), isNull);
      expect(h.offers.offerCalls, isEmpty);
      expect(c.submitted, isTrue);
      expect(c.firstErrorField, OfferField.insurer);
      expect(
        c.visibleErrors[OfferField.coverages],
        OfferFieldError.coveragesEmpty,
      );
      expect(
        c.visibleErrors[OfferField.deductible],
        OfferFieldError.deductibleMissing,
      );
    });

    test('a folha ao vivo: vazia, depois com o que está escrito', () async {
      final h = _H();
      final c = h.form();
      await c.start();
      expect(c.previewEmpty, isTrue);
      expect(c.preview.officeName, 'Ribeira Seguros');
      expect(c.preview.officeDistrictLabel, 'Porto');
      expect(c.preview.asfNumber, '407285113');
      expect(c.preview.premiumMin, isNull);

      _fill(c);
      final p = c.preview;
      expect(c.previewEmpty, isFalse);
      expect(p.insurerLabel, 'Fidelidade');
      expect(p.premiumMin, const EuroAmount(41000));
      expect(p.monthlyMin, offerMonthly(const EuroAmount(41000)));
      expect(p.coverages.where((x) => x.included), hasLength(2));
      expect(p.deductibleLabel, '2% do valor do veículo');
      expect(p.validUntil, DateTime(2026, 12, 19));

      c
        ..setInsurer(OfferCatalogType.otherInsurer)
        ..setInsurerOther('Allianz');
      expect(c.preview.insurerLabel, 'Allianz');
      expect(c.input?.insurerOther, 'Allianz');
    });

    test('enviar: "A enviar…", duplo toque, depois o handoff', () async {
      final h = _H();
      final c = h.form();
      await c.start();
      _fill(c);
      h.offers.gate = Completer<void>();
      final first = c.submit();
      await pumpEventQueue();
      expect(c.sending, isTrue);
      expect(c.block, OfferSendBlock.sending);
      expect(c.canCancel, isFalse);
      expect(await c.submit(), isNull);
      c.setNote('mudou');
      expect(c.note, isNot('mudou'));
      h.offers.gate!.complete();
      final saved = await first;
      expect(saved?.offer.publicRequestId, 'pr1');
      expect(h.offers.offerCalls, hasLength(1));
      expect(h.offers.offerCalls.single.input.coverages, [
        'rc',
        'danos_proprios',
      ]);
      expect(c.block, OfferSendBlock.sent);
      expect(h.handoff.takeOfferSent('pr1')?.offerId, saved?.offer.offerId);
      expect(h.handoff.takeOfferSent('pr1'), isNull);
    });

    test('offline: desativado, nada é enviado', () async {
      final h = _H();
      final c = h.form();
      await c.start();
      _fill(c);
      h.connectivity.reportNetworkFailure();
      expect(c.block, OfferSendBlock.offline);
      expect(await c.submit(), isNull);
      expect(h.offers.offerCalls, isEmpty);
    });

    test('resposta perdida: "Tentar de novo" com a mesma chave não repete; '
        'com o formulário mudado, vê que a oferta chegou', () async {
      final h = _H();
      final c = h.form();
      await c.start();
      _fill(c);
      h.offers.loseNextResponse.add('createOffer');
      expect(await c.submit(), isNull);
      expect(c.error, OfferSendError.network);
      h.connectivity.reportReachable();
      final again = await c.submit();
      expect(again?.replayed, isTrue);
      expect(h.offers.offerCalls.map((x) => x.key).toSet(), {'k1'});
      expect(h.offers.officeOffers, hasLength(1));

      final h2 = _H();
      final c2 = h2.form();
      await c2.start();
      _fill(c2);
      h2.offers.loseNextResponse.add('createOffer');
      await c2.submit();
      h2.connectivity.reportReachable();
      c2.setNote('Outra nota');
      final landed = await c2.submit();
      expect(landed?.replayed, isTrue);
      expect(landed?.offer.content.note, startsWith('Com garagem'));
      expect(h2.offers.officeOffers, hasLength(1));
    });

    test(
      'pedido fechado entretanto: só sair; erros do servidor no campo',
      () async {
        final h = _H();
        final c = h.form();
        await c.start();
        _fill(c);
        h.offers.failNext['createOffer'] = const OfferFailure(
          OfferFailureKind.invalidPremium,
          detail: 'ratio',
        );
        expect(await c.submit(), isNull);
        expect(c.error, OfferSendError.invalid);
        expect(
          c.visibleErrors[OfferField.premiumMax],
          OfferFieldError.maxAboveRatio,
        );
        c.setPremiumMax('500');
        expect(c.visibleErrors[OfferField.premiumMax], isNull);
        expect(c.error, isNull);

        h.offers.closedRequests.add('pr1');
        expect(await c.submit(), isNull);
        expect(c.error, OfferSendError.closed);
        expect(c.block, OfferSendBlock.closed);
        expect(await c.submit(), isNull);
        expect(h.offers.offerCalls, hasLength(2));
      },
    );

    test('alterar: preenchido, mudanças, uma só vez', () async {
      final h = _H();
      h.offers.officeOffers['pr1'] = officeOffer();
      final c = h.form();
      await c.start();
      expect(c.mode, OfferFormMode.edit);
      expect(c.load, OfferFormLoad.ready);
      expect(c.insurer, 'fidelidade');
      expect(c.premiumMinText, '410');
      expect(c.coverageCount, 4);
      expect(c.validDays, 14);
      expect(c.hasChanges, isFalse);
      c.setPremiumMax('500');
      expect(c.hasChanges, isTrue);
      final saved = await c.submit();
      expect(h.offers.offerCalls.single.fn, 'update');
      expect(h.offers.offerCalls.single.target, 'of1');
      expect(saved?.offer.edited, isTrue);
      expect(saved?.offer.canEdit, isFalse);

      final again = h.form();
      await again.start();
      expect(again.load, OfferFormLoad.notEditable);
      expect(again.existing?.edited, isTrue);
    });

    test('alterar: já alterada noutro sítio', () async {
      final h = _H();
      h.offers.officeOffers['pr1'] = officeOffer();
      final c = h.form();
      await c.start();
      h.offers.failNext['updateOffer'] = const OfferFailure(
        OfferFailureKind.offerAlreadyEdited,
      );
      c.setPremiumMax('500');
      expect(await c.submit(), isNull);
      expect(c.error, OfferSendError.alreadyEdited);
      expect(c.block, OfferSendBlock.closed);
    });
  });

  group('resumo com a sua oferta', () {
    test('sem oferta: "Dar oferta" ativo; o resumo fica guardado', () async {
      final h = _H();
      final c = h.summary();
      await c.start();
      expect(c.myOfferLoaded, isTrue);
      expect(c.myOffer, isNull);
      expect(c.canGiveOffer, isTrue);
      expect(h.handoff.summaryFor('pr1')?.id, 'pr1');
      h.connectivity.reportNetworkFailure();
      expect(c.canGiveOffer, isFalse);
    });

    test('com oferta: "A sua oferta"; enviada agora entra com realce, sem '
        'ler o resumo outra vez', () async {
      final h = _H();
      final c = h.summary();
      await c.start();
      final form = h.form();
      await form.start();
      _fill(form);
      await form.submit();
      expect(c.myOffer?.publicRequestId, 'pr1');
      expect(c.justSent, isTrue);
      expect(c.canGiveOffer, isFalse);
      expect(c.canEditOffer, isTrue);
      c.consumeJustSent();
      expect(c.justSent, isFalse);
      expect(h.requests.calls.where((x) => x == 'summary'), hasLength(1));

      final other = h.summary();
      await other.start();
      expect(other.myOffer?.offerId, c.myOffer?.offerId);
      expect(other.justSent, isFalse);
    });

    test('bloqueado: indisponível com o apoio', () async {
      final h = _H();
      final c = h.summary();
      await c.start();
      c.markBlocked();
      expect(c.blocked, isTrue);
      expect(c.load, PublicSummaryLoad.unavailable);
      expect(c.request, isNull);
      expect(c.canGiveOffer, isFalse);
    });
  });

  test('lista: "inclui a sua"', () async {
    final h = _H();
    h.offers.officeOffers['pr2'] = officeOffer(publicRequestId: 'pr2');
    final c = PublicRequestsListController(
      h.requests,
      h.connectivity,
      offers: h.offers,
    );
    addTearDown(c.dispose);
    await c.start();
    expect(c.includesOwnOffer('pr2'), isTrue);
    expect(c.includesOwnOffer('pr1'), isFalse);
    expect(h.offers.myOfferIdsCalls.single, ['pr1', 'pr2']);
  });

  group('confirmar o prémio', () {
    test('sem contexto: sem as secções', () async {
      final h = _H();
      final c = h.premium();
      await c.start();
      expect(c.load, PremiumLoad.none);
    });

    test('desvio ao vivo; % acima arredondada para cima; motivo '
        'obrigatório acima do máximo', () async {
      final h = _H();
      h.offers.contexts['q1'] = requestContext();
      final c = h.premium();
      await c.start();
      expect(c.load, PremiumLoad.ready);
      expect(c.reasons, hasLength(4));
      expect(c.canConfirm, isTrue);

      c.setPremium('480');
      expect(c.deviation, PremiumDeviation.within);
      expect(c.reasonRequired, isFalse);
      c.setPremium('390');
      expect(c.deviation, PremiumDeviation.belowMin);
      c.setPremium('590');
      expect(c.deviation, PremiumDeviation.aboveMax);
      expect(c.aboveMaxPct, 14);
      expect(c.overThreshold, isTrue);
      expect(c.reasonRequired, isTrue);
      c.setPremium('572');
      expect(c.aboveMaxPct, 10);
      expect(c.overThreshold, isFalse);
      c.setPremium('572,01');
      expect(c.aboveMaxPct, 11);
      expect(c.overThreshold, isTrue);

      expect(c.openConfirm(), isFalse);
      expect(c.fieldError, PremiumFieldError.reasonMissing);
      c.setReason('sinistros');
      expect(c.openConfirm(), isTrue);
      expect(c.phase, PremiumPhase.confirming);
      c.dismissConfirm();
      expect(c.phase, PremiumPhase.idle);

      c.setPremium('');
      expect(c.openConfirm(), isFalse);
      expect(c.fieldError, PremiumFieldError.premiumMissing);
    });

    test('confirmar: "A confirmar…", uma vez, só leitura depois', () async {
      final h = _H();
      h.offers.contexts['q1'] = requestContext();
      final c = h.premium();
      await c.start();
      c
        ..setPremium('590')
        ..setReason('sinistros');
      c.openConfirm();
      h.offers.gate = Completer<void>();
      final done = c.confirm();
      await pumpEventQueue();
      expect(c.phase, PremiumPhase.sending);
      expect(await c.confirm(), isFalse);
      h.offers.gate!.complete();
      expect(await done, isTrue);
      expect(c.justConfirmed, isTrue);
      expect(c.readOnly, isTrue);
      expect(c.context?.confirmedPremium, const EuroAmount(59000));
      expect(c.context?.aboveMaxPct, 14);
      expect(h.offers.confirmCalls.single.reason, 'sinistros');
      expect(c.canConfirm, isFalse);
    });

    test('dentro do intervalo: sem motivo', () async {
      final h = _H();
      h.offers.contexts['q1'] = requestContext();
      final c = h.premium();
      await c.start();
      c
        ..setReason('sinistros')
        ..setPremium('500');
      c.openConfirm();
      expect(await c.confirm(), isTrue);
      expect(h.offers.confirmCalls.single.reason, isNull);
    });

    test(
      'falha de rede: fica na confirmação; o cliente escolheu outra',
      () async {
        final h = _H();
        h.offers.contexts['q1'] = requestContext();
        final c = h.premium();
        await c.start();
        c.setPremium('500');
        c.openConfirm();
        h.offers.failNext['confirmPremium'] = const OfferFailure(
          OfferFailureKind.network,
        );
        expect(await c.confirm(), isFalse);
        expect(c.error, PremiumError.failed);
        expect(c.phase, PremiumPhase.confirming);
        h.connectivity.reportReachable();

        h.offers.contexts['q1'] = requestContext(isCurrent: false);
        expect(await c.confirm(), isFalse);
        expect(c.error, PremiumError.superseded);
        expect(c.readOnly, isTrue);
        expect(c.canConfirm, isFalse);
      },
    );

    test('offline: "Confirmar prémio" desativado', () async {
      final h = _H();
      h.offers.contexts['q1'] = requestContext();
      final c = h.premium();
      await c.start();
      c.setPremium('500');
      h.connectivity.reportNetworkFailure();
      expect(c.canConfirm, isFalse);
      expect(c.openConfirm(), isFalse);
    });
  });

  group('recusar', () {
    RefuseRequestController refuse(_H h, {String id = 'q1'}) {
      final c = RefuseRequestController(
        h.offers,
        h.connectivity,
        requestId: id,
      );
      addTearDown(c.dispose);
      return c;
    }

    test('confirmar: "A recusar…", depois "Recusado"', () async {
      final h = _H();
      final c = refuse(h);
      await c.start();
      expect(c.showRefuse, isTrue);
      expect(c.openRefuse(), isTrue);
      h.offers.gate = Completer<void>();
      final done = c.confirmRefuse();
      await pumpEventQueue();
      expect(c.phase, RefusePhase.refusing);
      expect(await c.confirmRefuse(), isFalse);
      c.dismissRefuse();
      expect(c.phase, RefusePhase.refusing);
      h.offers.gate!.complete();
      expect(await done, isTrue);
      expect(c.refused, isTrue);
      expect(c.refusedAt, DateTime.utc(2026, 12, 6, 10));
      expect(c.showRefuse, isFalse);

      final later = refuse(h);
      await later.start();
      expect(later.refused, isTrue);
    });

    test(
      'falha de rede: fica na confirmação; já não se pode recusar',
      () async {
        final h = _H();
        final c = refuse(h);
        await c.start();
        c.openRefuse();
        h.offers.failNext['refuse'] = const OfferFailure(
          OfferFailureKind.network,
        );
        expect(await c.confirmRefuse(), isFalse);
        expect(c.error, RefuseError.failed);
        expect(c.phase, RefusePhase.confirming);
        h.connectivity.reportReachable();
        h.offers.refuseNotAllowed['q1'] = OfferFailureKind.premiumConfirmed;
        expect(await c.confirmRefuse(), isFalse);
        expect(c.error, RefuseError.notAllowed);
        expect(c.showRefuse, isFalse);
        expect(c.phase, RefusePhase.idle);
      },
    );
  });

  group('bloquear', () {
    BlockClientController block(_H h, {String id = 'pr1'}) {
      final c = BlockClientController(
        h.offers,
        h.connectivity,
        publicRequestId: id,
      );
      addTearDown(c.dispose);
      return c;
    }

    test('confirmar: "A bloquear…", depois bloqueado (idempotente)', () async {
      final h = _H();
      final c = block(h);
      expect(c.openBlock(), isTrue);
      h.offers.gate = Completer<void>();
      final done = c.confirmBlock();
      await pumpEventQueue();
      expect(c.phase, BlockPhase.blocking);
      expect(await c.confirmBlock(), isFalse);
      h.offers.gate!.complete();
      expect(await done, isTrue);
      expect(c.blocked?.ref, '7KQ-4M2');
      expect(c.canBlock, isFalse);

      final again = block(h);
      again.openBlock();
      expect(await again.confirmBlock(), isTrue);
      expect(again.blocked?.replayed, isTrue);
      expect(h.offers.activeBlocks, hasLength(1));
    });

    test('falha de rede: fica; pedido já não visível: indisponível', () async {
      final h = _H();
      final c = block(h);
      c.openBlock();
      h.offers.failNext['block'] = const OfferFailure(OfferFailureKind.network);
      expect(await c.confirmBlock(), isFalse);
      expect(c.error, BlockError.failed);
      expect(c.phase, BlockPhase.confirming);
      h.connectivity.reportReachable();
      h.offers.notVisible.add('pr1');
      expect(await c.confirmBlock(), isFalse);
      expect(c.error, BlockError.unavailable);
      expect(c.phase, BlockPhase.idle);
    });

    test('offline: desativado', () {
      final h = _H();
      final c = block(h);
      h.connectivity.reportNetworkFailure();
      expect(c.canBlock, isFalse);
      expect(c.openBlock(), isFalse);
    });
  });

  group('bloqueados por pedido público', () {
    test('desbloquear sem confirmação; contagem; já desbloqueado', () async {
      final h = _H();
      await h.offers.block('pr1');
      await h.offers.block('pr2');
      final c = PublicRequestBlocksController(h.offers, h.connectivity);
      addTearDown(c.dispose);
      await c.start();
      expect(c.load, BlocksLoad.ready);
      expect(c.items, hasLength(2));
      expect(c.activeCount, 2);

      final id = c.items.first.blockId;
      h.offers.gate = Completer<void>();
      final done = c.unblock(id);
      await pumpEventQueue();
      expect(c.stateOf(id), BlockRowState.unblocking);
      expect(await c.unblock(id), isFalse);
      h.offers.gate!.complete();
      expect(await done, isTrue);
      expect(c.stateOf(id), BlockRowState.unblocked);
      expect(c.activeCount, 1);
      h.offers.gate = null;

      final other = c.items.last.blockId;
      h.offers.failNext['unblock'] = const OfferFailure(
        OfferFailureKind.network,
      );
      expect(await c.unblock(other), isFalse);
      expect(c.stateOf(other), BlockRowState.failed);
      expect(c.canUnblock(other), isFalse);
      h.connectivity.reportReachable();
      expect(c.canUnblock(other), isTrue);
      h.offers.failNext['unblock'] = const OfferFailure(
        OfferFailureKind.blockNotFound,
      );
      expect(await c.unblock(other), isTrue);
      expect(c.activeCount, 0);
    });

    test('erro ao carregar', () async {
      final h = _H();
      h.offers.failNext['blocks'] = const OfferFailure(
        OfferFailureKind.unknown,
      );
      final c = PublicRequestBlocksController(h.offers, h.connectivity);
      addTearDown(c.dispose);
      await c.start();
      expect(c.load, BlocksLoad.error);
    });
  });

  group('as minhas ofertas', () {
    test('vazia, páginas e "Mostrar mais"', () async {
      final h = _H();
      final c = MyOffersController(h.offers, h.connectivity, pageSize: 2);
      addTearDown(c.dispose);
      await c.start();
      expect(c.isEmpty, isTrue);
      expect(c.totalCount, 0);

      for (final id in ['pr1', 'pr2', 'pr3']) {
        h.offers.officeOffers[id] = officeOffer(
          offerId: 'o-$id',
          publicRequestId: id,
        );
      }
      await c.reload();
      expect(c.items, hasLength(2));
      expect(c.totalCount, 3);
      expect(c.hasMore, isTrue);
      h.offers.failNext['myOffers'] = const OfferFailure(
        OfferFailureKind.network,
      );
      await c.loadMore();
      expect(c.moreFailed, isTrue);
      expect(c.canLoadMore, isFalse);
      h.connectivity.reportReachable();
      await c.loadMore();
      expect(c.items, hasLength(3));
      expect(c.hasMore, isFalse);
    });
  });
}
