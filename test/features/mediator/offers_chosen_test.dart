// 006b, pedido nascido da escolha: "Confirmar o prémio" (desvio, motivo e
// confirmação antes), "Pedido público" e "Recusar o pedido" (final).
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:promediacao/core/widgets/widgets.dart';
import 'package:promediacao/features/mediator/presentation/offers_copy.dart';
import 'package:promediacao/features/requests/domain/offer_models.dart';
import 'package:promediacao/features/requests/domain/request_models.dart';

import '../requests/fake_offers_repository.dart';
import '../requests/fake_requests_repository.dart';
import 'offers_harness.dart';
import 'request_test_helpers.dart';

const _route = '/mediador/clientes/c-maria/pedidos/r1';

Future<OffersHarness> _open(
  WidgetTester tester, {
  Size size = const Size(1280, 1000),
  double scale = 1.0,
  RequestPublicContext? context,
  bool fromChoice = true,
  void Function(FakeOffersRepository)? seed,
}) {
  final offers = FakeOffersRepository();
  if (fromChoice) {
    offers.contexts['r1'] = context ?? requestContext(requestId: 'r1');
  }
  seed?.call(offers);
  final requests = FakeRequestsRepository();
  requests.details['r1'] = sampleDetail(
    origin: RequestOrigin.cliente,
    policy: false,
    message: null,
  );
  return pumpOffers(
    tester,
    initial: _route,
    size: size,
    textScale: scale,
    offers: offers,
    requests: requests,
  );
}

Future<void> _type(WidgetTester tester, String value) =>
    typeInField(tester, MediatorOffersCopy.premiumLabel, value);

Future<void> _tap(WidgetTester tester, String text) async {
  final f = find.text(text);
  await tester.ensureVisible(f.first);
  await tester.pumpAndSettle();
  await tester.tap(f.first);
  await tester.pumpAndSettle();
}

void main() {
  group('secções do pedido nascido da escolha', () {
    for (final e in offersSizes.entries) {
      testWidgets('${e.key}, texto a 1.3: prémio, pedido público e recusar', (
        tester,
      ) async {
        await _open(tester, size: e.value, scale: 1.3);
        expect(tester.takeException(), isNull);
        expect(find.text('Pedido pelo cliente'), findsOneWidget);
        expect(find.text(MediatorOffersCopy.premiumTitle), findsOneWidget);
        expect(
          find.textContaining('O cliente escolheu a sua oferta'),
          findsOneWidget,
        );
        expect(
          find.textContaining('Tem até 10 dez 2026 (3 dias úteis)'),
          findsOneWidget,
        );
        expect(
          find.text('A sua oferta: 410 a 520 € por ano · Fidelidade'),
          findsOneWidget,
        );
        expect(find.text(MediatorOffersCopy.publicTitle), findsOneWidget);
        expect(find.byType(PublicSummarySheet), findsOneWidget);
        expect(find.byType(OfferSheet), findsOneWidget);
        await tester.scrollUntilVisible(
          find.text(MediatorOffersCopy.refuseAction),
          400,
          scrollable: find.byType(Scrollable).first,
        );
        expect(find.text(MediatorOffersCopy.refuseAction), findsOneWidget);
      });
    }

    testWidgets('pedido que não nasceu de uma escolha: nada disto', (
      tester,
    ) async {
      await _open(tester, fromChoice: false);
      expect(find.text(MediatorOffersCopy.premiumTitle), findsNothing);
      expect(find.text(MediatorOffersCopy.publicTitle), findsNothing);
      expect(find.text(MediatorOffersCopy.refuseAction), findsNothing);
    });
  });

  group('confirmar o prémio', () {
    testWidgets('dentro do intervalo: sem motivo; confirma depois de ver', (
      tester,
    ) async {
      final h = await _open(tester);
      await _type(tester, '498');
      expect(find.text(MediatorOffersCopy.within), findsOneWidget);
      expect(find.text(MediatorOffersCopy.reasonLabel), findsNothing);
      await _tap(tester, MediatorOffersCopy.confirmAction);
      expect(find.text('Confirmar o prémio de 498 €?'), findsOneWidget);
      expect(h.offers.confirmCalls, isEmpty, reason: 'só ao confirmar');
      await tester.tap(find.text(MediatorOffersCopy.confirmAction).last);
      await tester.pumpAndSettle();
      expect(h.offers.confirmCalls.single.premium.cents, 49800);
      expect(h.offers.confirmCalls.single.reason, isNull);
      expect(find.textContaining('Prémio confirmado: 498 €'), findsOneWidget);
      expect(
        find.text('Dentro do intervalo da oferta (410 a 520 €).'),
        findsOneWidget,
      );
      expect(find.text(MediatorOffersCopy.confirmAction), findsNothing);
    });

    testWidgets('acima do máximo: percentagem, motivo obrigatório e resumo', (
      tester,
    ) async {
      final h = await _open(tester);
      await _type(tester, '590');
      expect(
        find.text('14% acima do máximo da oferta (520 €). Indique o motivo.'),
        findsOneWidget,
      );
      expect(find.text(MediatorOffersCopy.reasonLabel), findsOneWidget);
      await _tap(tester, MediatorOffersCopy.confirmAction);
      expect(find.text(MediatorOffersCopy.reasonMissing), findsOneWidget);
      expect(find.text('Confirmar o prémio de 590 €?'), findsNothing);
      await _tap(tester, 'Os dados completos diferem do resumo');
      await _tap(tester, MediatorOffersCopy.confirmAction);
      expect(
        find.textContaining(
          'indicativo 410 a 520 €, confirmado 590 €, 14% acima do máximo, '
          'com o motivo «Os dados completos diferem do resumo». '
          'Só pode confirmar uma vez.',
        ),
        findsOneWidget,
      );
      await tester.tap(find.text(MediatorOffersCopy.confirmAction).last);
      await tester.pumpAndSettle();
      expect(h.offers.confirmCalls.single.reason, 'dados_diferem');
      expect(find.textContaining('Prémio confirmado: 590 €'), findsOneWidget);
      expect(
        find.textContaining('14% acima do máximo da oferta'),
        findsOneWidget,
      );
    });

    testWidgets('"Rever" fecha sem confirmar', (tester) async {
      final h = await _open(tester);
      await _type(tester, '498');
      await _tap(tester, MediatorOffersCopy.confirmAction);
      await tester.tap(find.text(MediatorOffersCopy.review));
      await tester.pumpAndSettle();
      expect(h.offers.confirmCalls, isEmpty);
      expect(find.text(MediatorOffersCopy.confirmAction), findsOneWidget);
    });

    testWidgets('erro no diálogo: nada alterado e pode tentar de novo', (
      tester,
    ) async {
      final h = await _open(tester);
      await _type(tester, '498');
      h.offers.failNext['confirmPremium'] = const OfferFailure(
        OfferFailureKind.unknown,
      );
      await _tap(tester, MediatorOffersCopy.confirmAction);
      await tester.tap(find.text(MediatorOffersCopy.confirmAction).last);
      await tester.pumpAndSettle();
      expect(find.text(MediatorOffersCopy.confirmFailed), findsOneWidget);
      await tester.tap(find.text(MediatorOffersCopy.confirmAction).last);
      await tester.pumpAndSettle();
      expect(h.offers.confirmCalls, hasLength(2));
      expect(find.textContaining('Prémio confirmado: 498 €'), findsOneWidget);
    });

    testWidgets('o cliente escolheu outra: sem formulário, sem dizer qual', (
      tester,
    ) async {
      await _open(
        tester,
        context: requestContext(requestId: 'r1', isCurrent: false),
      );
      expect(find.text(MediatorOffersCopy.superseded), findsOneWidget);
      expect(find.text(MediatorOffersCopy.confirmAction), findsNothing);
    });

    testWidgets('prazo passado: o formulário continua ativo', (tester) async {
      await _open(
        tester,
        context: requestContext(requestId: 'r1', deadlinePassed: true),
      );
      expect(
        find.textContaining('Prazo de confirmação passado a 10 dez 2026.'),
        findsOneWidget,
      );
      expect(
        find.textContaining(MediatorOffersCopy.deadlinePassedNote),
        findsOneWidget,
      );
      expect(find.text(MediatorOffersCopy.confirmAction), findsOneWidget);
    });

    testWidgets('já confirmado: só leitura', (tester) async {
      await _open(
        tester,
        context: requestContext(
          requestId: 'r1',
          confirmedPremium: const EuroAmount(49800),
        ),
      );
      expect(find.textContaining('Prémio confirmado: 498 €'), findsOneWidget);
      expect(find.text(MediatorOffersCopy.confirmAction), findsNothing);
    });

    testWidgets('sem ligação: desativado com a razão', (tester) async {
      final h = await _open(tester);
      h.connectivity.reportNetworkFailure();
      await tester.pumpAndSettle();
      final reason = find.text(MediatorOffersCopy.confirmOffline);
      await tester.ensureVisible(reason);
      expect(reason, findsOneWidget);
    });
  });

  group('recusar o pedido', () {
    testWidgets('é final: confirma e fica "Pedido recusado"', (tester) async {
      final h = await _open(tester);
      await _tap(tester, MediatorOffersCopy.refuseAction);
      expect(find.text(MediatorOffersCopy.refuseTitle), findsOneWidget);
      expect(find.text(MediatorOffersCopy.refuseMessage), findsOneWidget);
      expect(find.text(MediatorOffersCopy.refuseDetail), findsOneWidget);
      expect(h.offers.refused, isEmpty);
      await tester.tap(find.text(MediatorOffersCopy.refuseAction).last);
      await tester.pumpAndSettle();
      expect(h.offers.refused.keys, ['r1']);
      expect(find.textContaining('Pedido recusado a'), findsOneWidget);
      expect(find.text(MediatorOffersCopy.refuseAction), findsNothing);
      // Recusado: já não há prémio a confirmar.
      expect(find.text(MediatorOffersCopy.confirmAction), findsNothing);
    });

    testWidgets('Cancelar não recusa', (tester) async {
      final h = await _open(tester);
      await _tap(tester, MediatorOffersCopy.refuseAction);
      await tester.tap(find.text(MediatorOffersCopy.cancel));
      await tester.pumpAndSettle();
      expect(h.offers.refused, isEmpty);
      expect(find.text(MediatorOffersCopy.refuseAction), findsOneWidget);
    });

    testWidgets('já recusado antes: abre como recusado', (tester) async {
      await _open(
        tester,
        seed: (o) => o.refused['r1'] = DateTime.utc(2026, 12, 6),
      );
      expect(find.textContaining('Pedido recusado a'), findsOneWidget);
      expect(find.text(MediatorOffersCopy.refuseAction), findsNothing);
      expect(find.text(MediatorOffersCopy.confirmAction), findsNothing);
    });

    testWidgets('já não se pode recusar (prémio confirmado)', (tester) async {
      final h = await _open(
        tester,
        seed: (o) =>
            o.refuseNotAllowed['r1'] = OfferFailureKind.premiumConfirmed,
      );
      await _tap(tester, MediatorOffersCopy.refuseAction);
      await tester.tap(find.text(MediatorOffersCopy.refuseAction).last);
      await tester.pumpAndSettle();
      expect(find.text(MediatorOffersCopy.refuseNotAllowed), findsOneWidget);
      expect(h.offers.refused, isEmpty);
    });
  });
}
