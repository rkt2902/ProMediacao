import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:promediacao/app/app_scope.dart';
import 'package:promediacao/app/routes.dart';
import 'package:promediacao/core/widgets/widgets.dart';
import 'package:promediacao/features/public_requests/presentation/offers_copy.dart';
import 'package:promediacao/features/requests/domain/offer_models.dart';
import 'package:promediacao/features/requests/domain/public_request_models.dart';

import '../client_requests/client_requests_test_helpers.dart';
import '../requests/fake_offers_repository.dart';
import '../requests/fake_public_requests_repository.dart';
import '../requests/fake_requests_repository.dart' hide myRequest;

const _sizes = [
  Size(320, 900),
  Size(390, 844),
  Size(768, 1024),
  Size(1280, 800),
];

String _loc(WidgetTester t) => GoRouter.of(
  t.element(find.byType(Navigator).first),
).routerDelegate.currentConfiguration.uri.toString();

List<ClientOffer> _three({
  ClientOfferStatus s1 = ClientOfferStatus.available,
  ClientOfferStatus s2 = ClientOfferStatus.available,
  DateTime? chosenAt,
  OfferAccess? access1,
}) => [
  clientOffer(
    'of1',
    status: s1,
    chosenAt: chosenAt,
    access: access1,
    canChoose: s1 == ClientOfferStatus.available,
  ),
  clientOffer(
    'of2',
    position: 2,
    officeId: 'o-vale',
    officeName: 'Gabinete de Mediação de Seguros Vale do Sousa & Filhos, Lda.',
    status: s2,
    canChoose: s2 == ClientOfferStatus.available,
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

String _n(String s) => s.replaceAll('\u00a0', ' ');

/// Texto sem distinguir o espaço que não quebra (as datas usam-no).
Finder _t(String s) => find.byWidgetPredicate(
  (w) => w is Text && _n(w.data ?? w.textSpan?.toPlainText() ?? '') == s,
);

Finder _tc(String s) => find.byWidgetPredicate(
  (w) => w is Text && _n(w.data ?? w.textSpan?.toPlainText() ?? '').contains(s),
);

void main() {
  group('Pedido público com ofertas', () {
    testWidgets('uma oferta: "1 oferta. Pode escolher já."', (tester) async {
      await _open(tester, myRequestWith('pr1'), [clientOffer('of1')]);
      expect(_t('1 oferta. Pode escolher já.'), findsOneWidget);
      expect(_t('Oferta 1 de 1'), findsOneWidget);
      expect(_t(OffersCopy.chooseOffer), findsOneWidget);
      expect(_t('Indicativo'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    for (final size in _sizes) {
      for (final scale in [1.0, 1.3]) {
        testWidgets('três ofertas a ${size.width.toInt()} com texto a $scale', (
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
            size: size,
            scale: scale,
          );
          expect(_t('Escolha até 19 dez 2026'), findsOneWidget);
          expect(_t(OffersCopy.chooseOffer), findsNWidgets(3));
          expect(_t('Oferta 2 de 3'), findsOneWidget);
          expect(_t('Cancelar o pedido'), findsOneWidget);
          expect(tester.takeException(), isNull);
          final b = [
            for (final id in ['of1', 'of2', 'of3'])
              tester.getTopLeft(find.byKey(ValueKey('choose-$id'))),
          ];
          if (size.width > 1100) {
            // Lado a lado, com os botões à mesma altura.
            expect(b[1].dy, b[0].dy);
            expect(b[2].dy, b[0].dy);
            expect(b[1].dx, greaterThan(b[0].dx));
          } else {
            expect(b[1].dy, greaterThan(b[0].dy));
            expect(b[2].dy, greaterThan(b[1].dy));
          }
        });
      }
    }

    testWidgets('expirada e já não disponível, sem botão', (tester) async {
      await _open(
        tester,
        myRequestWith(
          'pr1',
          phase: PublicRequestPhase.toChoose,
          offersCount: 3,
        ),
        _three(
          s1: ClientOfferStatus.expired,
          s2: ClientOfferStatus.unavailable,
        ),
        size: const Size(390, 6000),
      );
      expect(_t('EXPIRADA'), findsOneWidget);
      expect(_t('JÁ NÃO DISPONÍVEL'), findsOneWidget);
      expect(_t(OffersCopy.chooseOffer), findsOneWidget);
      expect(_t(OffersCopy.unavailableNote), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('escolhida: à espera da confirmação e outras desativadas', (
      tester,
    ) async {
      await _open(
        tester,
        myRequestWith(
          'pr1',
          phase: PublicRequestPhase.chosen,
          offersCount: 3,
          canChoose: false,
          chooseBlock: ChooseBlock.choicePending,
          choice: choiceOf('of1'),
        ),
        _three(
          s1: ClientOfferStatus.chosen,
          chosenAt: DateTime.utc(2026, 12, 5, 18, 20),
          access1: OfferAccess.active,
        ),
        size: const Size(390, 6000),
      );
      expect(
        _t('À espera da confirmação de Ribeira Seguros, até 10 dez 2026'),
        findsOneWidget,
      );
      expect(_t(OffersCopy.respondRequest), findsOneWidget);
      expect(_tc('Escolheu esta oferta a'), findsOneWidget);
      final disabled = _tc('Já escolheu uma oferta');
      expect(disabled, findsNWidgets(2));
      expect(_t('Cancelar o pedido'), findsNothing);
      await tester.tap(_t(OffersCopy.respondRequest));
      await tester.pumpAndSettle();
      expect(_loc(tester), AppRoutes.clientRequest('q-of1'));
    });

    testWidgets('prazo passado: pode escolher outra e pergunta pelo acesso', (
      tester,
    ) async {
      await _open(
        tester,
        myRequestWith(
          'pr1',
          phase: PublicRequestPhase.chosen,
          offersCount: 3,
          choice: choiceOf('of1', state: ChoiceState.deadlinePassed),
        ),
        _three(
          s1: ClientOfferStatus.chosen,
          chosenAt: DateTime.utc(2026, 12, 5, 18, 20),
          access1: OfferAccess.active,
        ),
        size: const Size(390, 6000),
      );
      expect(
        _t('Ribeira Seguros não confirmou até 10 dez 2026'),
        findsOneWidget,
      );
      await tester.ensureVisible(find.byKey(const ValueKey('choose-of2')));
      await tester.tap(find.byKey(const ValueKey('choose-of2')));
      await tester.pumpAndSettle();
      expect(_t('E o acesso de Ribeira Seguros?'), findsOneWidget);
      expect(_t(OffersCopy.keepAccess), findsOneWidget);
      expect(_t(OffersCopy.withdrawAccess), findsOneWidget);
      await tester.tap(_t(OffersCopy.withdrawAccess));
      await tester.pumpAndSettle();
      expect(_loc(tester), contains('/escolher/of2'));
      expect(_loc(tester), contains('anterior=retirar'));
      // A linha do grupo "Quem passa a ver".
      expect(
        _t('Ribeira Seguros deixa de ver os seus dados ao mesmo tempo.'),
        findsOneWidget,
      );
    });

    testWidgets('recusado: texto e "continua com acesso"', (tester) async {
      await _open(
        tester,
        myRequestWith(
          'pr1',
          phase: PublicRequestPhase.chosen,
          offersCount: 3,
          choice: choiceOf('of1', state: ChoiceState.refused),
        ),
        _three(s1: ClientOfferStatus.chosen),
        size: const Size(390, 6000),
      );
      expect(
        _t('Ribeira Seguros não pode aceitar este pedido'),
        findsOneWidget,
      );
      expect(_tc('continua com acesso'), findsOneWidget);
    });

    testWidgets('confirmado dentro do intervalo', (tester) async {
      await _open(
        tester,
        myRequestWith(
          'pr1',
          phase: PublicRequestPhase.confirmed,
          offersCount: 3,
          canChoose: false,
          chooseBlock: ChooseBlock.choiceConfirmed,
          choice: choiceOf(
            'of1',
            state: ChoiceState.confirmed,
            confirmedPremium: const EuroAmount(49800),
          ),
        ),
        _three(s1: ClientOfferStatus.chosen),
        size: const Size(390, 6000),
      );
      expect(_t('410 a 520 €'), findsWidgets);
      expect(_t('498 €'), findsOneWidget);
      expect(_t(OffersCopy.withinRange), findsOneWidget);
      expect(_tc('retire primeiro o acesso'), findsOneWidget);
      expect(_t(OffersCopy.chooseOffer), findsNothing);
    });

    testWidgets('acima do máximo: 14% e o aviso com "Retirar acesso"', (
      tester,
    ) async {
      final fakes = await _open(
        tester,
        myRequestWith(
          'pr1',
          phase: PublicRequestPhase.confirmed,
          offersCount: 3,
          canChoose: false,
          chooseBlock: ChooseBlock.choiceConfirmed,
          choice: PublicRequestChoice(
            offerId: 'of1',
            officeId: 'o-ribeira',
            officeName: 'Ribeira Seguros',
            state: ChoiceState.confirmed,
            confirmUntil: DateTime(2026, 12, 10),
            requestId: 'q-of1',
            premiumMin: const EuroAmount(41000),
            premiumMax: const EuroAmount(52000),
            confirmedPremium: const EuroAmount(59000),
            confirmedAt: DateTime.utc(2026, 12, 7, 16, 5),
            aboveMaxPct: 14,
            overThreshold: true,
            confirmReasonLabel: 'Os dados completos diferem do resumo',
          ),
        ),
        _three(s1: ClientOfferStatus.chosen, access1: OfferAccess.active),
        size: const Size(390, 6000),
      );
      expect(_t('590 €'), findsOneWidget);
      expect(_t('14% acima do máximo'), findsOneWidget);
      expect(
        _t('Motivo do escritório: Os dados completos diferem do resumo.'),
        findsOneWidget,
      );
      expect(
        _t('O prémio confirmado está 14% acima do máximo da oferta.'),
        findsOneWidget,
      );
      await tester.tap(_t(OffersCopy.withdrawAndBack));
      await tester.pumpAndSettle();
      expect(_t('Retirar o acesso a Ribeira Seguros?'), findsOneWidget);
      expect(_t(OffersCopy.keepAccess), findsOneWidget);
      expect(fakes.offers.calls, isNot(contains('choose')));
    });

    testWidgets('terminou sem escolha: folhas compactas e novo pedido', (
      tester,
    ) async {
      await _open(
        tester,
        myRequestWith(
          'pr1',
          phase: PublicRequestPhase.expired,
          offersCount: 3,
          canChoose: false,
          chooseBlock: ChooseBlock.closed,
        ),
        _three(),
        size: const Size(390, 6000),
      );
      expect(_t('Terminou sem escolha a 19 dez 2026'), findsOneWidget);
      expect(_t(OffersCopy.endedTitle), findsOneWidget);
      expect(_t(OffersCopy.newPublic), findsOneWidget);
      expect(_t(OffersCopy.chooseOffer), findsNothing);
      expect(_t('Franquia'), findsNothing);
      expect(_t('Cancelar o pedido'), findsNothing);
    });

    testWidgets('sem ligação: "Escolher" desativado com a razão', (
      tester,
    ) async {
      final r = await _open(
        tester,
        myRequestWith(
          'pr1',
          phase: PublicRequestPhase.toChoose,
          offersCount: 3,
        ),
        _three(),
        size: const Size(390, 6000),
      );
      r.services.connectivity.reportNetworkFailure();
      await tester.pumpAndSettle();
      expect(_t(OffersCopy.chooseOffline), findsNWidgets(3));
      expect(_t(OffersCopy.respondRequest), findsNothing);
      expect(tester.takeException(), isNull);
    });
  });

  group('Escolher a oferta', () {
    late AppServices services;

    Future<FakeOffersRepository> openChoose(
      WidgetTester tester, {
      Size size = const Size(390, 844),
      double scale = 1,
      String suffix = '',
    }) async {
      final r = await _open(
        tester,
        myRequestWith('pr1', offersCount: 3),
        _three(),
        size: size,
        scale: scale,
        location: '${AppRoutes.clientPublicRequest('pr1')}/escolher/of1$suffix',
      );
      services = r.services;
      return r.offers;
    }

    for (final size in _sizes) {
      for (final scale in [1.0, 1.3]) {
        testWidgets('consentimento a ${size.width.toInt()} x$scale', (
          tester,
        ) async {
          await openChoose(tester, size: size, scale: scale);
          expect(_t('Escolher a oferta de Ribeira Seguros'), findsOneWidget);
          expect(_t(OffersCopy.whoWillSee), findsOneWidget);
          expect(_t(OffersCopy.staysWithYou), findsOneWidget);
          expect(_t(OffersCopy.nextTitle), findsOneWidget);
          expect(_t(OffersCopy.cancel), findsOneWidget);
          expect(_t(OffersCopy.giveAccessAndChoose), findsOneWidget);
          // Dois botões do mesmo tamanho.
          expect(
            tester.getSize(find.byType(SecondaryButton).last).height,
            tester.getSize(find.byType(PrimaryButton).last).height,
          );
          expect(tester.takeException(), isNull);
        });
      }
    }

    testWidgets('escolher mostra "A partilhar…" e vai ao pedido feito', (
      tester,
    ) async {
      final fake = await openChoose(tester);
      final gate = Completer<void>();
      fake.gate = gate;
      await tester.tap(_t(OffersCopy.giveAccessAndChoose));
      await tester.pump();
      await tester.pump();
      expect(_t(OffersCopy.sharing), findsOneWidget);
      gate.complete();
      await tester.pumpAndSettle();
      expect(fake.chooseCalls, hasLength(1));
      expect(_loc(tester), AppRoutes.clientRequest('q-of1'));
    });

    testWidgets('cancelar volta às ofertas sem partilhar', (tester) async {
      final fake = await openChoose(tester);
      await tester.tap(_t(OffersCopy.cancel));
      await tester.pumpAndSettle();
      expect(_loc(tester), AppRoutes.clientPublicRequest('pr1'));
      expect(fake.chooseCalls, isEmpty);
    });

    testWidgets('falha de rede: nada partilhado e "Tentar de novo"', (
      tester,
    ) async {
      final fake = await openChoose(tester);
      fake.failNext['choose'] = const OfferFailure(OfferFailureKind.network);
      await tester.tap(_t(OffersCopy.giveAccessAndChoose));
      await tester.pumpAndSettle();
      // A falha de rede põe a faixa offline: sem aviso de erro e o botão
      // desativado com a razão.
      expect(_t(OffersCopy.chooseOfflineBar), findsOneWidget);
      expect(_t(OffersCopy.errNetwork), findsNothing);
      services.connectivity.reportReachable();
      await tester.pumpAndSettle();
      // Com a ligação de volta, o aviso e "Tentar de novo" com a mesma chave.
      expect(_t(OffersCopy.errNetwork), findsOneWidget);
      await tester.tap(_t(OffersCopy.retry));
      await tester.pumpAndSettle();
      expect(fake.chooseCalls, hasLength(2));
      expect(fake.chooseCalls[1].key, fake.chooseCalls[0].key);
    });

    testWidgets('oferta já não disponível: só "Voltar às ofertas"', (
      tester,
    ) async {
      await _open(
        tester,
        myRequestWith('pr1', offersCount: 3),
        _three(s1: ClientOfferStatus.expired),
        location: '${AppRoutes.clientPublicRequest('pr1')}/escolher/of1',
      );
      expect(_t(OffersCopy.errUnavailable), findsOneWidget);
      expect(_t(OffersCopy.backToOffersButton), findsOneWidget);
      expect(_t(OffersCopy.giveAccessAndChoose), findsNothing);
    });
  });
}
