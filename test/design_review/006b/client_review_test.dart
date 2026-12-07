@Tags(['design-review'])
library;

// Goldens de revisão de design da 006b (tarefa 6, designer), lado do
// cliente: o pedido público com ofertas (1, 3, indisponível, escolhida,
// prazo, trocar, recusado, confirmado, acima, retirar, terminou, offline),
// "Escolher a oferta de {escritório}" (consentimento, a partilhar, erro,
// escolher outra, indisponível, offline), o pedido feito com a secção
// "Pedido público", Os meus pedidos e o pedido recusado da 005a. Nomes iguais
// aos de `docs/features/006-pedido-publico/renders/006b/` (sem sufixo: a
// janela; `-completo`: a página inteira). Fora da regressão:
//   flutter test --tags design-review test/design_review/006b --update-goldens

import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:promediacao/app/app_scope.dart';
import 'package:promediacao/app/routes.dart';
import 'package:promediacao/features/client_requests/presentation/client_request_page.dart';
import 'package:promediacao/features/client_requests/presentation/my_requests_page.dart';
import 'package:promediacao/features/public_requests/presentation/offers_copy.dart';
import 'package:promediacao/features/requests/domain/client_request_models.dart';
import 'package:promediacao/features/requests/domain/offer_models.dart';
import 'package:promediacao/features/requests/domain/public_request_models.dart';
import 'package:promediacao/features/requests/domain/request_models.dart';

import '../../features/client_requests/client_requests_test_helpers.dart'
    show detail;
import '../../features/requests/fake_client_requests_repository.dart';
import '../../features/requests/fake_offers_repository.dart';
import '../../features/requests/fake_requests_repository.dart';
import '../../features/requests/fake_responses_repository.dart';
import 'review_fixtures.dart';

const _pr = 'pr1';
String get _page => AppRoutes.clientPublicRequest(_pr);

Future<void> _shot(WidgetTester t, String name, {bool full = false}) async {
  if (full) await growToFullPage(t);
  await shoot(t, name);
}

/// Abre o pedido público com [request] e [offers].
Future<({FakeOffersRepository offers, AppServices services})> _open(
  WidgetTester tester,
  (Size, double) variant,
  MyPublicRequest request,
  List<ClientOffer> offers, {
  String? location,
}) async {
  final fake = FakeOffersRepository()..clientOffers[request.id] = offers;
  final s = await pumpClient006b(
    tester,
    variant: variant,
    publicRequests: publicRepo(request),
    offers: fake,
    location: location ?? _page,
  );
  return (offers: fake, services: s);
}

MyPublicRequest _req({
  PublicRequestPhase phase = PublicRequestPhase.toChoose,
  int count = 3,
  bool canChoose = true,
  ChooseBlock? block,
  PublicRequestChoice? choice,
}) => myRequestWith(
  _pr,
  phase: phase,
  offersCount: count,
  canChoose: canChoose,
  chooseBlock: block,
  choice: choice,
);

Future<void> _tap(WidgetTester tester, Finder f) async {
  await tester.ensureVisible(f);
  await tester.pumpAndSettle();
  await tester.tap(f, warnIfMissed: false);
  await tester.pumpAndSettle();
}

void main() {
  // --- 9. Pedido público com ofertas ----------------------------------------

  for (final v in sizes2.entries) {
    testWidgets('ofertas-uma-${v.key}', (tester) async {
      await _open(
        tester,
        v.value,
        _req(phase: PublicRequestPhase.withOffers, count: 1),
        [offer(1)],
      );
      await _shot(tester, 'ofertas-uma-${v.key}', full: true);
    }, skip: skipReview);
  }

  for (final v in sizes5.entries) {
    testWidgets('ofertas-${v.key}', (tester) async {
      await _open(tester, v.value, _req(), three());
      await _shot(tester, 'ofertas-${v.key}');
    }, skip: skipReview);
  }

  for (final v in {...sizes2, 'desktop-1.3': sizes5['desktop-1.3']!}.entries) {
    testWidgets('ofertas-completo-${v.key}', (tester) async {
      await _open(tester, v.value, _req(), three());
      await _shot(tester, 'ofertas-completo-${v.key}', full: true);
    }, skip: skipReview);
  }

  for (final v in sizes2.entries) {
    testWidgets('ofertas-indisponivel-${v.key}', (tester) async {
      await _open(
        tester,
        v.value,
        _req(),
        three(s1: ClientOfferStatus.expired, s2: ClientOfferStatus.unavailable),
      );
      await _shot(tester, 'ofertas-indisponivel-${v.key}', full: true);
    }, skip: skipReview);
  }

  for (final v in sizes3.entries) {
    testWidgets('ofertas-escolhida-${v.key}', (tester) async {
      await _open(
        tester,
        v.value,
        _req(
          phase: PublicRequestPhase.chosen,
          canChoose: false,
          block: ChooseBlock.choicePending,
          choice: choice(),
        ),
        three(chosen: true),
      );
      await _shot(tester, 'ofertas-escolhida-${v.key}', full: true);
    }, skip: skipReview);
  }

  for (final v in sizes2.entries) {
    testWidgets('ofertas-prazo-${v.key}', (tester) async {
      await _open(
        tester,
        v.value,
        _req(
          phase: PublicRequestPhase.chosen,
          choice: choice(state: ChoiceState.deadlinePassed),
        ),
        three(chosen: true, othersChoosable: true),
      );
      await _shot(tester, 'ofertas-prazo-${v.key}');
    }, skip: skipReview);

    testWidgets('ofertas-trocar-${v.key}', (tester) async {
      await _open(
        tester,
        v.value,
        _req(
          phase: PublicRequestPhase.chosen,
          choice: choice(state: ChoiceState.deadlinePassed),
        ),
        three(chosen: true, othersChoosable: true),
      );
      await _tap(tester, find.byKey(const ValueKey('choose-of2')));
      await _shot(tester, 'ofertas-trocar-${v.key}');
    }, skip: skipReview);

    testWidgets('ofertas-recusado-${v.key}', (tester) async {
      await _open(
        tester,
        v.value,
        _req(
          phase: PublicRequestPhase.chosen,
          choice: choice(state: ChoiceState.refused),
        ),
        three(chosen: true, othersChoosable: true),
      );
      await _shot(tester, 'ofertas-recusado-${v.key}');
    }, skip: skipReview);

    testWidgets('ofertas-confirmado-${v.key}', (tester) async {
      await _open(
        tester,
        v.value,
        _req(
          phase: PublicRequestPhase.confirmed,
          canChoose: false,
          block: ChooseBlock.choiceConfirmed,
          choice: choice(
            state: ChoiceState.confirmed,
            confirmed: const EuroAmount(49800),
          ),
        ),
        three(chosen: true),
      );
      await _shot(tester, 'ofertas-confirmado-${v.key}');
    }, skip: skipReview);

    testWidgets('ofertas-terminou-${v.key}', (tester) async {
      await _open(
        tester,
        v.value,
        _req(
          phase: PublicRequestPhase.expired,
          canChoose: false,
          block: ChooseBlock.closed,
        ),
        three(),
      );
      await _shot(tester, 'ofertas-terminou-${v.key}', full: true);
    }, skip: skipReview);

    testWidgets('ofertas-offline-${v.key}', (tester) async {
      final r = await _open(tester, v.value, _req(), three());
      r.services.connectivity.reportNetworkFailure();
      await tester.pumpAndSettle();
      await _shot(tester, 'ofertas-offline-${v.key}');
    }, skip: skipReview);
  }

  MyPublicRequest above() => _req(
    phase: PublicRequestPhase.confirmed,
    canChoose: false,
    block: ChooseBlock.choiceConfirmed,
    choice: choice(
      state: ChoiceState.confirmed,
      confirmed: const EuroAmount(59000),
      pct: 14,
      over: true,
      reason: 'Os dados completos diferem do resumo',
    ),
  );

  for (final v in sizes3plus.entries) {
    testWidgets('ofertas-acima-${v.key}', (tester) async {
      await _open(tester, v.value, above(), three(chosen: true));
      await _shot(tester, 'ofertas-acima-${v.key}');
    }, skip: skipReview);
  }

  testWidgets('ofertas-acima-completo-telemovel', (tester) async {
    await _open(tester, sizes2['telemovel']!, above(), three(chosen: true));
    await _shot(tester, 'ofertas-acima-completo-telemovel', full: true);
  }, skip: skipReview);

  for (final v in sizes2.entries) {
    testWidgets('ofertas-retirar-${v.key}', (tester) async {
      await _open(tester, v.value, above(), three(chosen: true));
      await _tap(tester, find.text(OffersCopy.withdrawAndBack));
      await _shot(tester, 'ofertas-retirar-${v.key}');
    }, skip: skipReview);
  }

  // --- 10. Escolher a oferta --------------------------------------------------

  String choose(String id, [String q = '']) => '$_page/escolher/$id$q';

  for (final v in sizes5.entries) {
    testWidgets('escolher-${v.key}', (tester) async {
      await _open(tester, v.value, _req(), three(), location: choose('of1'));
      await _shot(tester, 'escolher-${v.key}');
    }, skip: skipReview);
  }

  for (final v in sizes2.entries) {
    testWidgets('escolher-completo-${v.key}', (tester) async {
      await _open(tester, v.value, _req(), three(), location: choose('of1'));
      await _shot(tester, 'escolher-completo-${v.key}', full: true);
    }, skip: skipReview);

    testWidgets('escolher-a-partilhar-${v.key}', (tester) async {
      final r = await _open(
        tester,
        v.value,
        _req(),
        three(),
        location: choose('of1'),
      );
      final gate = Completer<void>();
      releaseAtEnd(gate);
      r.offers.gate = gate;
      await tester.tap(find.text(OffersCopy.giveAccessAndChoose));
      await pumpFrames(tester);
      await _shot(tester, 'escolher-a-partilhar-${v.key}');
    }, skip: skipReview);

    testWidgets('escolher-erro-${v.key}', (tester) async {
      final r = await _open(
        tester,
        v.value,
        _req(),
        three(),
        location: choose('of1'),
      );
      r.offers.failNext['choose'] = const OfferFailure(
        OfferFailureKind.network,
      );
      await tester.tap(find.text(OffersCopy.giveAccessAndChoose));
      await tester.pumpAndSettle();
      r.services.connectivity.reportReachable();
      await tester.pumpAndSettle();
      await _shot(tester, 'escolher-erro-${v.key}');
    }, skip: skipReview);

    testWidgets('escolher-outra-${v.key}', (tester) async {
      await _open(
        tester,
        v.value,
        _req(
          phase: PublicRequestPhase.chosen,
          choice: choice(state: ChoiceState.refused),
        ),
        three(chosen: true, othersChoosable: true),
        location: choose('of3', '?anterior=retirar'),
      );
      await _shot(tester, 'escolher-outra-${v.key}', full: true);
    }, skip: skipReview);

    testWidgets('escolher-indisponivel-${v.key}', (tester) async {
      await _open(
        tester,
        v.value,
        _req(),
        three(s1: ClientOfferStatus.expired),
        location: choose('of1'),
      );
      await _shot(tester, 'escolher-indisponivel-${v.key}');
    }, skip: skipReview);

    testWidgets('escolher-offline-${v.key}', (tester) async {
      final r = await _open(
        tester,
        v.value,
        _req(),
        three(),
        location: choose('of1'),
      );
      r.services.connectivity.reportNetworkFailure();
      await tester.pumpAndSettle();
      await _shot(tester, 'escolher-offline-${v.key}');
    }, skip: skipReview);
  }

  // --- 11. Pedido feito ao escritório escolhido -------------------------------

  const id = FakeResponsesRepository.requestId;
  RequestDetail byClient() {
    final d = detail(id: id, message: null, policy: false);
    return RequestDetail(
      id: d.id,
      clientId: d.clientId,
      clientName: 'Joana Rebelo Antunes',
      officeId: d.officeId,
      officeName: d.officeName,
      typeCode: d.typeCode,
      typeName: d.typeName,
      typeNote: d.typeNote,
      origin: RequestOrigin.cliente,
      stage: d.stage,
      allowPolicyConditions: false,
      message: null,
      authorName: 'Joana Rebelo Antunes',
      createdAt: chosenAt,
      accessWithdrawn: false,
      items: d.items,
    );
  }

  Future<void> openMade(
    WidgetTester tester,
    (Size, double) variant, {
    EuroAmount? confirmed,
  }) async {
    final d = byClient();
    final offers = FakeOffersRepository()
      ..contexts[id] = requestContext(
        requestId: id,
        confirmedPremium: confirmed,
      );
    final s = await pumpClient006b(
      tester,
      variant: variant,
      requests: FakeRequestsRepository()..details[d.id] = d,
      offers: offers,
    );
    if (confirmed == null) {
      s.offersHandoff.putChosen(
        OfferChoice(
          publicRequestId: _pr,
          offerId: 'of1',
          officeId: 'o-ribeira',
          officeName: 'Ribeira Seguros',
          requestId: id,
          batchId: 'b1',
          confirmUntil: DateTime(2026, 12, 10),
        ),
      );
    }
    GoRouter.of(
      tester.element(find.byType(MyRequestsPage)),
    ).go(AppRoutes.clientRequest(d.id));
    await tester.pumpAndSettle();
    expect(find.byType(ClientRequestPage), findsOneWidget);
  }

  for (final v in sizes3plus.entries) {
    testWidgets('pedido-feito-${v.key}', (tester) async {
      await openMade(tester, v.value);
      await _shot(tester, 'pedido-feito-${v.key}');
    }, skip: skipReview);
  }

  testWidgets('pedido-feito-completo-telemovel', (tester) async {
    await openMade(tester, sizes2['telemovel']!);
    await _shot(tester, 'pedido-feito-completo-telemovel', full: true);
  }, skip: skipReview);

  testWidgets('pedido-feito-confirmado-completo-desktop', (tester) async {
    await openMade(
      tester,
      sizes2['desktop']!,
      confirmed: const EuroAmount(49800),
    );
    await _shot(tester, 'pedido-feito-confirmado-completo-desktop', full: true);
  }, skip: skipReview);

  // --- 12. Os meus pedidos ----------------------------------------------------

  for (final v in sizes3.entries) {
    testWidgets('meus-pedidos-ofertas-${v.key}', (tester) async {
      final repo = publicRepo(
        myRequestWith(
          'p-a',
          phase: PublicRequestPhase.chosen,
          offersCount: 3,
          canChoose: false,
          chooseBlock: ChooseBlock.choicePending,
          choice: choice(),
        ),
      );
      final b = myRequestWith('p-b', offersCount: 2);
      repo.stored['p-b'] = MyPublicRequestDetail(
        request: MyPublicRequest(
          id: b.id,
          ref: 'B6W-7LD',
          typeCode: 'multirriscos_habitacao',
          typeName: 'Multirriscos Habitação',
          district: 'porto',
          districtLabel: 'Porto',
          status: b.status,
          publishedAt: b.publishedAt,
          openUntil: b.openUntil,
          offersCount: 2,
          phase: PublicRequestPhase.withOffers,
          offersUntil: b.offersUntil,
          chooseUntil: b.chooseUntil,
          canChoose: true,
          confirmUntilIfChosenNow: b.confirmUntilIfChosenNow,
        ),
        consentVersion: 'v0-rascunho',
        summary: const [],
      );
      final d = byClient();
      final requests = FakeRequestsRepository()
        ..mine.add(
          MyRequest(
            id: d.id,
            typeCode: 'automovel',
            typeName: 'Automóvel',
            officeId: 'o-ribeira',
            officeName: 'Ribeira Seguros',
            stage: RequestStage.created,
            origin: RequestOrigin.cliente,
            allowPolicyConditions: false,
            createdAt: chosenAt,
            documentCount: 1,
            dataCount: 1,
            accessWithdrawn: false,
          ),
        );
      await pumpClient006b(
        tester,
        variant: v.value,
        publicRequests: repo,
        requests: requests,
      );
      await _shot(tester, 'meus-pedidos-ofertas-${v.key}', full: true);
    }, skip: skipReview);
  }

  // --- Recusado pelo escritório (6.3, envio da 005a e ecrã de resposta) -------

  for (final v in sizes2.entries) {
    testWidgets('envio-recusado-${v.key}', (tester) async {
      final repo = FakeClientRequestsRepository()
        ..batches['b1'] = [
          ClientRequestBatchRow(
            batchId: 'b1',
            batchCreatedAt: DateTime.utc(2026, 12, 3, 10, 14),
            note: null,
            requestId: 'r1',
            officeId: 'o-r1',
            officeName: 'Ribeira Seguros',
            typeCode: 'automovel',
            typeName: 'Automóvel',
            typeSort: 1,
            stage: RequestStage.created,
            status: ClientRequestStatus.declined,
            accessWithdrawn: false,
            accessWithdrawnAt: null,
            documentsSentAt: null,
            itemCount: 4,
            requiredCount: 4,
            answeredCount: 0,
          ),
        ];
      await pumpClient006b(
        tester,
        variant: v.value,
        clientRequests: repo,
        location: '/cliente/envios/b1/automovel',
      );
      await _shot(tester, 'envio-recusado-${v.key}', full: true);
    }, skip: skipReview);

    testWidgets('resposta-recusado-${v.key}', (tester) async {
      await pumpClient006b(
        tester,
        variant: v.value,
        requests: FakeRequestsRepository()
          ..details[id] = detail(id: id, refused: true),
        location: '/cliente/pedidos/$id',
      );
      await _shot(tester, 'resposta-recusado-${v.key}', full: true);
    }, skip: skipReview);
  }
}
