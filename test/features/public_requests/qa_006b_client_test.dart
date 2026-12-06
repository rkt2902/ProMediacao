// QA 006b (tarefa 5): lado do cliente (BUG-3 a BUG-7 de
// docs/features/006-pedido-publico/05-qa-006b.md).
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:promediacao/app/app_scope.dart';
import 'package:promediacao/app/routes.dart';
import 'package:promediacao/features/public_requests/presentation/offers_copy.dart';
import 'package:promediacao/features/requests/domain/offer_models.dart';
import 'package:promediacao/features/requests/domain/public_request_models.dart';

import '../client_requests/client_requests_test_helpers.dart';
import '../requests/fake_offers_repository.dart';
import '../requests/fake_public_requests_repository.dart';
import '../requests/fake_requests_repository.dart' hide myRequest;

String _loc(WidgetTester t) => GoRouter.of(
  t.element(find.byType(Navigator).first),
).routerDelegate.currentConfiguration.uri.toString();

String _n(String s) => s.replaceAll(' ', ' ');

Finder _t(String s) => find.byWidgetPredicate(
  (w) => w is Text && _n(w.data ?? w.textSpan?.toPlainText() ?? '') == s,
);

Finder _tc(String s) => find.byWidgetPredicate(
  (w) => w is Text && _n(w.data ?? w.textSpan?.toPlainText() ?? '').contains(s),
);

/// Três ofertas com escritórios e seguradoras diferentes (para seguir a
/// ordem de leitura por folha).
List<ClientOffer> _three() => [
  clientOffer('of1'),
  clientOffer(
    'of2',
    position: 2,
    officeId: 'o-vale',
    officeName: 'Vale do Sousa Mediação',
  ),
  clientOffer(
    'of3',
    position: 3,
    officeId: 'o-minho',
    officeName: 'Minho Seguros Mediação',
  ),
];

Future<({FakeOffersRepository offers, AppServices services})> _open(
  WidgetTester tester,
  MyPublicRequest request,
  List<ClientOffer> offers, {
  Size size = const Size(390, 844),
  double scale = 1,
  String? location,
}) async {
  final repo = FakePublicRequestsRepository();
  repo.stored[request.id] = MyPublicRequestDetail(
    request: request,
    consentVersion: 'v0-rascunho',
    summary: summaryFor(autoAnswers),
  );
  final fake = FakeOffersRepository()..clientOffers[request.id] = offers;
  tester.platformDispatcher.textScaleFactorTestValue = scale;
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  final services = await pumpClient(
    tester,
    requests: FakeRequestsRepository(),
    publicRequests: repo,
    offers: fake,
    location: location ?? AppRoutes.clientPublicRequest(request.id),
    size: size,
  );
  return (offers: fake, services: services);
}

void main() {
  group('QA 006b, cliente', () {
    testWidgets(
      'BUG-3: em largo a leitura de ecrã percorre uma folha inteira antes '
      'da seguinte',
      (tester) async {
        final handle = tester.ensureSemantics();
        await _open(
          tester,
          myRequestWith(
            'pr1',
            phase: PublicRequestPhase.toChoose,
            offersCount: 3,
          ),
          _three(),
          size: const Size(1280, 3000),
        );
        final labels = [
          for (final n in tester.semantics.simulatedAccessibilityTraversal())
            _n(n.label),
        ];
        int first(String s) => labels.indexWhere((l) => l.contains(s));
        // A 2.ª folha só começa depois do fim da 1.ª: o botão "Escolher esta
        // oferta" da 1.ª (último elemento dela) vem antes do nome da 2.ª.
        final firstButton = first(OffersCopy.chooseOffer);
        final secondHead = first('Vale do Sousa Mediação');
        expect(firstButton, greaterThanOrEqualTo(0));
        expect(secondHead, greaterThanOrEqualTo(0));
        expect(firstButton, lessThan(secondHead));
        handle.dispose();
      },
    );

    testWidgets('em largo a ordem de Tab segue as folhas (1, 2, 3)', (
      tester,
    ) async {
      await _open(
        tester,
        myRequestWith(
          'pr1',
          phase: PublicRequestPhase.toChoose,
          offersCount: 3,
        ),
        _three(),
        size: const Size(1280, 3000),
      );
      final xs = <double>[];
      // Só os botões das folhas recebem foco: confirma que a ordem é 1, 2, 3.
      for (var i = 0; i < 40 && xs.length < 3; i++) {
        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await tester.pump();
        final f = FocusManager.instance.primaryFocus?.context;
        if (f == null) continue;
        for (final id in ['of1', 'of2', 'of3']) {
          final key = find.byKey(ValueKey('choose-$id'));
          if (key.evaluate().isEmpty) continue;
          final inside = find.descendant(
            of: key,
            matching: find.byWidget(f.widget),
          );
          if (inside.evaluate().isNotEmpty &&
              !xs.contains(tester.getTopLeft(key).dx)) {
            xs.add(tester.getTopLeft(key).dx);
          }
        }
      }
      expect(xs, hasLength(3));
      expect(xs[0], lessThan(xs[1]));
      expect(xs[1], lessThan(xs[2]));
    });

    testWidgets('BUG-4: resposta perdida na escolha não pode afirmar "Nada foi '
        'partilhado"', (tester) async {
      final r = await _open(
        tester,
        myRequestWith('pr1', offersCount: 3),
        _three(),
        location: '${AppRoutes.clientPublicRequest('pr1')}/escolher/of1',
      );
      // O servidor pode ter feito a partilha e a resposta perder-se.
      r.offers.failNext['choose'] = const OfferFailure(
        OfferFailureKind.network,
      );
      await tester.tap(_t(OffersCopy.giveAccessAndChoose));
      await tester.pumpAndSettle();
      r.services.connectivity.reportReachable();
      await tester.pumpAndSettle();
      expect(_tc('Não foi possível'), findsOneWidget);
      expect(_tc('Nada foi partilhado'), findsNothing);
    });

    testWidgets(
      'BUG-5: prémio confirmado e acesso retirado (3.9): a linha de estado '
      'diz que retirou o acesso e que pode escolher outra',
      (tester) async {
        await _open(
          tester,
          myRequestWith(
            'pr1',
            phase: PublicRequestPhase.confirmed,
            offersCount: 3,
            choice: choiceOf(
              'of1',
              state: ChoiceState.accessWithdrawn,
              confirmedPremium: const EuroAmount(59000),
              aboveMaxPct: 14,
              overThreshold: true,
            ),
          ),
          [
            clientOffer(
              'of1',
              status: ClientOfferStatus.chosen,
              canChoose: false,
              access: OfferAccess.withdrawn,
            ),
            ..._three().skip(1),
          ],
          size: const Size(390, 6000),
        );
        expect(_t(OffersCopy.accessWithdrawn('Ribeira Seguros')), findsWidgets);
        expect(_tc('Prémio confirmado por'), findsNothing);
      },
    );

    testWidgets(
      'escolha por ligação direta com ?anterior=retirar: diz quem deixa de '
      'ver e o voltar leva às ofertas',
      (tester) async {
        await _open(
          tester,
          myRequestWith(
            'pr1',
            phase: PublicRequestPhase.chosen,
            offersCount: 3,
            choice: choiceOf('of1', state: ChoiceState.refused),
          ),
          [
            clientOffer(
              'of1',
              status: ClientOfferStatus.chosen,
              canChoose: false,
              access: OfferAccess.active,
            ),
            ..._three().skip(1),
          ],
          location:
              '${AppRoutes.clientPublicRequest('pr1')}/escolher/of2'
              '?${AppRoutes.previousAccessParam}=retirar',
          size: const Size(390, 4000),
        );
        expect(
          _t('Escolher a oferta de Vale do Sousa Mediação'),
          findsOneWidget,
        );
        expect(_t(OffersCopy.stopsSeeing('Ribeira Seguros')), findsOneWidget);
        expect(tester.takeException(), isNull);
        await tester.tap(_t(OffersCopy.cancel));
        await tester.pumpAndSettle();
        expect(_loc(tester), AppRoutes.clientPublicRequest('pr1'));
      },
    );

    testWidgets(
      'BUG-7: depois de "Manter" a pessoa ainda pode mudar para "Retirar" '
      'antes de escolher',
      (tester) async {
        final r = await _open(
          tester,
          myRequestWith(
            'pr1',
            phase: PublicRequestPhase.chosen,
            offersCount: 3,
            choice: choiceOf('of1', state: ChoiceState.refused),
          ),
          [
            clientOffer(
              'of1',
              status: ClientOfferStatus.chosen,
              canChoose: false,
              access: OfferAccess.active,
            ),
            ..._three().skip(1),
          ],
          location: '${AppRoutes.clientPublicRequest('pr1')}/escolher/of2',
          size: const Size(390, 4000),
        );
        await tester.tap(_t(OffersCopy.keepAccess));
        await tester.pumpAndSettle();
        expect(_t(OffersCopy.withdrawAccess), findsOneWidget);
        await tester.tap(_t(OffersCopy.withdrawAccess));
        await tester.pumpAndSettle();
        expect(_t(OffersCopy.keepAccess), findsOneWidget);
        expect(_t(OffersCopy.stopsSeeing('Ribeira Seguros')), findsOneWidget);
        await tester.tap(_t(OffersCopy.giveAccessAndChoose));
        await tester.pumpAndSettle();
        expect(r.offers.chooseCalls, hasLength(1));
      },
    );

    testWidgets('duplo toque em "Dar acesso e escolher" escolhe uma vez', (
      tester,
    ) async {
      final r = await _open(
        tester,
        myRequestWith('pr1', offersCount: 3),
        _three(),
        location: '${AppRoutes.clientPublicRequest('pr1')}/escolher/of1',
      );
      await tester.tap(_t(OffersCopy.giveAccessAndChoose));
      await tester.tap(_t(OffersCopy.giveAccessAndChoose), warnIfMissed: false);
      await tester.pumpAndSettle();
      expect(r.offers.chooseCalls, hasLength(1));
      expect(_loc(tester), AppRoutes.clientRequest('q-of1'));
    });
  });
}
