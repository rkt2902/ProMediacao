// 006b, ecrãs 11 e 12 do cliente: "Pedido feito" com a secção "Pedido
// público" e "Os meus pedidos" com os estados novos, nos três tamanhos e a
// 1.3.
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:promediacao/app/app_scope.dart';
import 'package:promediacao/app/routes.dart';
import 'package:promediacao/features/client_requests/presentation/client_request_page.dart';
import 'package:promediacao/features/client_requests/presentation/my_requests_page.dart';
import 'package:promediacao/features/public_requests/presentation/offers_copy.dart';
import 'package:promediacao/features/requests/domain/offer_models.dart';
import 'package:promediacao/features/requests/domain/public_request_models.dart';
import 'package:promediacao/features/requests/domain/request_models.dart';

import '../requests/fake_offers_repository.dart';
import '../requests/fake_public_requests_repository.dart';
import '../requests/fake_requests_repository.dart';
import '../requests/fake_responses_repository.dart';
import 'client_requests_test_helpers.dart';

const _id = FakeResponsesRepository.requestId;

RequestDetail _byClient() {
  final d = detail(id: _id, message: null, policy: false);
  return RequestDetail(
    id: d.id,
    clientId: d.clientId,
    clientName: d.clientName,
    officeId: d.officeId,
    officeName: d.officeName,
    typeCode: d.typeCode,
    typeName: d.typeName,
    typeNote: d.typeNote,
    origin: RequestOrigin.cliente,
    stage: d.stage,
    allowPolicyConditions: false,
    message: null,
    authorName: d.clientName,
    createdAt: DateTime.utc(2026, 12, 5, 18, 20),
    accessWithdrawn: false,
    items: d.items,
  );
}

const _sizes = {
  'telemóvel': Size(390, 844),
  'tablet': Size(768, 1024),
  'desktop': Size(1280, 800),
};

Future<AppServices> _open(
  WidgetTester tester, {
  required FakeOffersRepository offers,
  required Size size,
  bool chosen = true,
  double scale = 1,
}) async {
  tester.platformDispatcher.textScaleFactorTestValue = scale;
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  final d = _byClient();
  final services = await pumpClient(
    tester,
    requests: FakeRequestsRepository()..details[d.id] = d,
    offers: offers,
    size: size,
  );
  if (chosen) {
    services.offersHandoff.putChosen(
      OfferChoice(
        publicRequestId: 'pr1',
        offerId: 'of1',
        officeId: 'o-ribeira',
        officeName: 'Ribeira Seguros',
        requestId: _id,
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
  return services;
}

String _n(String s) => s.replaceAll('\u00a0', ' ');

/// Texto sem distinguir o espaço que não quebra (as datas usam-no).
Finder _t(String s) => find.byWidgetPredicate(
  (w) => w is Text && _n(w.data ?? w.textSpan?.toPlainText() ?? '') == s,
);

Finder _tc(String s) => find.byWidgetPredicate(
  (w) => w is Text && _n(w.data ?? w.textSpan?.toPlainText() ?? '').contains(s),
);

void main() {
  group('Pedido feito (ecrã 11)', () {
    for (final e in _sizes.entries) {
      for (final scale in [1.0, 1.3]) {
        testWidgets('${e.key} x$scale: aviso e secção "Pedido público"', (
          tester,
        ) async {
          final offers = FakeOffersRepository()
            ..contexts[_id] = requestContext(requestId: _id);
          await _open(tester, offers: offers, size: e.value, scale: scale);
          expect(
            _t('Acesso dado a Ribeira Seguros. Pedido feito.'),
            findsOneWidget,
          );
          final section = _t(OffersCopy.publicRequestTitle);
          await tester.ensureVisible(section);
          await tester.pumpAndSettle();
          expect(section, findsOneWidget);
          expect(_t(OffersCopy.chosenOfferIntro), findsOneWidget);
          expect(_t('Seguradora'), findsOneWidget);
          expect(_t('Coberturas'), findsNothing);
          expect(_t(OffersCopy.viewPublicRequest), findsOneWidget);
          expect(tester.takeException(), isNull);
        });
      }
    }

    testWidgets('com o prémio confirmado mostra Indicativo | Confirmado', (
      tester,
    ) async {
      final offers = FakeOffersRepository()
        ..contexts[_id] = requestContext(
          requestId: _id,
          confirmedPremium: const EuroAmount(49800),
        );
      await _open(
        tester,
        offers: offers,
        size: const Size(390, 844),
        chosen: false,
      );
      await tester.ensureVisible(_t(OffersCopy.publicRequestTitle));
      await tester.pumpAndSettle();
      expect(_t('498 €'), findsOneWidget);
      expect(_t(OffersCopy.withinRange), findsOneWidget);
      // Sem escolha acabada de fazer: sem o aviso.
      expect(_tc('Acesso dado a'), findsNothing);
    });

    testWidgets('pedido que não nasceu de uma escolha: sem a secção', (
      tester,
    ) async {
      await _open(
        tester,
        offers: FakeOffersRepository(),
        size: const Size(390, 844),
        chosen: false,
      );
      expect(_t(OffersCopy.publicRequestTitle), findsNothing);
    });

    testWidgets('"Ver o pedido público" leva ao pedido', (tester) async {
      final offers = FakeOffersRepository()
        ..contexts[_id] = requestContext(requestId: _id);
      await _open(
        tester,
        offers: offers,
        size: const Size(390, 844),
        chosen: false,
      );
      await tester.ensureVisible(_t(OffersCopy.viewPublicRequest));
      await tester.pumpAndSettle();
      await tester.tap(_t(OffersCopy.viewPublicRequest));
      await tester.pumpAndSettle();
      expect(
        GoRouter.of(
          tester.element(find.byType(Navigator).first),
        ).routerDelegate.currentConfiguration.uri.toString(),
        AppRoutes.clientPublicRequest('pr1'),
      );
    });
  });

  group('Os meus pedidos (ecrã 12)', () {
    Future<void> openList(
      WidgetTester tester,
      List<MyPublicRequest> requests, {
      Size size = const Size(390, 1600),
      double scale = 1,
    }) async {
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final repo = FakePublicRequestsRepository();
      for (final r in requests) {
        repo.stored[r.id] = MyPublicRequestDetail(
          request: r,
          consentVersion: 'v0',
          summary: summaryFor(autoAnswers),
        );
      }
      await pumpClient(
        tester,
        requests: FakeRequestsRepository(),
        publicRequests: repo,
        size: size,
      );
    }

    for (final e in _sizes.entries) {
      for (final scale in [1.0, 1.3]) {
        testWidgets('${e.key} x$scale: estados e ações novos', (tester) async {
          await openList(
            tester,
            [
              myRequestWith('p1', offersCount: 2),
              myRequestWith(
                'p2',
                phase: PublicRequestPhase.chosen,
                choice: choiceOf('of1'),
              ),
              myRequestWith(
                'p3',
                phase: PublicRequestPhase.confirmed,
                choice: choiceOf('of1', state: ChoiceState.confirmed),
              ),
            ],
            size: Size(e.value.width, 3000),
            scale: scale,
          );
          expect(_t('2 ofertas. Pode escolher já.'), findsOneWidget);
          expect(
            _t('À espera da confirmação de Ribeira Seguros, até 10 dez 2026'),
            findsOneWidget,
          );
          expect(_tc('Prémio confirmado por Ribeira Seguros'), findsOneWidget);
          expect(_t(OffersCopy.viewOffers), findsOneWidget);
          expect(_t('Ver o pedido'), findsNWidgets(2));
          expect(tester.takeException(), isNull);
        });
      }
    }
  });
}
