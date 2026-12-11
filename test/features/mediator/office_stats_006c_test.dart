// 006c2, mediador: "Números do escritório" em "As minhas ofertas", escritório
// suspenso e "Bloquear cliente" pela ficha.
import 'package:flutter_test/flutter_test.dart';
import 'package:promediacao/core/widgets/widgets.dart';
import 'package:promediacao/features/mediator/presentation/client_file_page.dart';
import 'package:promediacao/features/mediator/presentation/stats_copy.dart';
import 'package:promediacao/features/requests/domain/offer_models.dart';
import 'package:promediacao/features/requests/domain/office_stats_models.dart';

import '../requests/fake_offers_repository.dart';
import '../requests/fake_requests_repository.dart';
import 'offers_harness.dart';
import 'request_test_helpers.dart';

const _list = '/mediador/pedidos-publicos?secao=as-minhas-ofertas';

OfficeStats _stats(
  StatsPeriod p, {
  int offers = 18,
  int chosen = 7,
  int confirmed = 5,
  int above = 1,
  int all = 40,
  int? median = 1080,
}) => OfficeStats(
  period: p,
  offers: offers,
  chosen: chosen,
  confirmed: confirmed,
  confirmedAbove: above,
  offersAll: all,
  medianOfferSeconds: median,
  timedOffers: offers,
  since: DateTime(2026, 11, 10),
  until: DateTime(2026, 12, 10),
);

FakeOffersRepository _withOffer() {
  final o = FakeOffersRepository();
  o.officeOffers['p1'] = officeOffer(offerId: 'o1', publicRequestId: 'p1');
  return o;
}

void main() {
  group('Números do escritório', () {
    for (final e in offersSizes.entries) {
      testWidgets('${e.key}, texto a 1.3: números e regra dos 30%', (
        tester,
      ) async {
        final o = _withOffer()
          ..stats[StatsPeriod.days30] = _stats(StatsPeriod.days30);
        await pumpOffers(
          tester,
          initial: _list,
          size: e.value,
          textScale: 1.3,
          offers: o,
        );
        expect(tester.takeException(), isNull);
        expect(find.text(MediatorStatsCopy.groupTitle), findsOneWidget);
        expect(find.text('18'), findsWidgets);
        expect(find.text(MediatorStatsCopy.labelMedian), findsOneWidget);
        expect(find.text(MediatorStatsCopy.rule30), findsOneWidget);
        expect(find.text(MediatorStatsCopy.fewData(18)), findsNothing);
      });
    }

    testWidgets('menos de 5 ofertas: nota de poucos dados', (tester) async {
      final o = _withOffer()
        ..stats[StatsPeriod.days30] = _stats(
          StatsPeriod.days30,
          offers: 3,
          chosen: 1,
          confirmed: 0,
          above: 0,
          median: null,
        );
      await pumpOffers(tester, initial: _list, offers: o);
      expect(find.text(MediatorStatsCopy.fewData(3)), findsOneWidget);
      expect(find.text(MediatorStatsCopy.medianNoData), findsOneWidget);
    });

    testWidgets('mudar o período volta a pedir os números', (tester) async {
      final o = _withOffer()
        ..stats[StatsPeriod.days30] = _stats(StatsPeriod.days30)
        ..stats[StatsPeriod.days7] = _stats(StatsPeriod.days7, offers: 6);
      await pumpOffers(tester, initial: _list, offers: o);
      expect(find.text('18'), findsWidgets);
      await tester.tap(find.text(StatsPeriod.days30.label).first);
      await tester.pumpAndSettle();
      await tester.tap(find.text(StatsPeriod.days7.label).last);
      await tester.pumpAndSettle();
      expect(find.text('6'), findsWidgets);
    });

    testWidgets('nunca deu ofertas: a frase, não zeros', (tester) async {
      await pumpOffers(tester, initial: _list);
      expect(find.text(MediatorStatsCopy.neverTitle), findsOneWidget);
      expect(find.text(MediatorStatsCopy.rule30), findsOneWidget);
      expect(find.text(MediatorStatsCopy.labelOffers), findsNothing);
    });

    testWidgets('erro com "Tentar de novo"', (tester) async {
      final o = _withOffer()
        ..stats[StatsPeriod.days30] = _stats(StatsPeriod.days30)
        ..failNext['officeStats'] = const OfferFailure(
          OfferFailureKind.unknown,
        );
      await pumpOffers(tester, initial: _list, offers: o);
      expect(find.text(MediatorStatsCopy.statsError), findsOneWidget);
      await tester.tap(find.text(MediatorStatsCopy.retry));
      await tester.pumpAndSettle();
      expect(find.text(MediatorStatsCopy.statsError), findsNothing);
      expect(find.text('18'), findsWidgets);
    });

    testWidgets('escritório suspenso: aviso e "Já não disponível"', (
      tester,
    ) async {
      final o = _withOffer()
        ..stats[StatsPeriod.days30] = _stats(StatsPeriod.days30)
        ..suspension = OfficeSuspension(
          suspended: true,
          suspendedAt: DateTime(2026, 12, 10, 15, 2),
        );
      await pumpOffers(
        tester,
        initial: '/mediador/pedidos-publicos',
        offers: o,
      );
      expect(find.text(MediatorStatsCopy.suspendedTitle), findsOneWidget);
      expect(
        find.textContaining('Fale com a equipa do ProDossier'),
        findsOneWidget,
      );
    });

    testWidgets('suspenso: as ofertas enviadas passam a "Já não disponível"', (
      tester,
    ) async {
      final o = _withOffer()
        ..suspension = OfficeSuspension(
          suspended: true,
          suspendedAt: DateTime(2026, 12, 10, 15, 2),
        );
      await pumpOffers(tester, initial: _list, offers: o);
      expect(find.textContaining('Desde a suspensão'), findsWidgets);
    });
  });

  group('Bloquear cliente pela ficha', () {
    const file = ClientFilePage(clientId: 'c-maria');

    testWidgets('confirmação não promete que as ofertas deixam de contar', (
      tester,
    ) async {
      final repo = FakeRequestsRepository();
      late FakeOffersRepository offers;
      await pumpPage(
        tester,
        file,
        repo: repo,
        beforePump: (s) => offers = s.officeOffers as FakeOffersRepository,
      );
      await tester.ensureVisible(find.text(MediatorStatsCopy.blockAction));
      await tester.tap(find.text(MediatorStatsCopy.blockAction));
      await tester.pumpAndSettle();
      expect(find.text(MediatorStatsCopy.blockPublic), findsOneWidget);
      expect(
        find.textContaining('deixam de poder ser escolhidas'),
        findsNothing,
      );
      await tester.tap(find.widgetWithText(DestructiveButton, 'Bloquear'));
      await tester.pumpAndSettle();
      expect(offers.clientBlocks.keys, ['c-maria']);
      expect(find.text('Desbloquear'), findsOneWidget);
      expect(
        find.textContaining('Bloqueado por este escritório'),
        findsOneWidget,
      );
    });

    testWidgets('erro dentro do diálogo e tentar de novo', (tester) async {
      await pumpPage(
        tester,
        file,
        repo: FakeRequestsRepository(),
        beforePump: (s) =>
            (s.officeOffers as FakeOffersRepository).failNext['blockClient'] =
                const OfferFailure(OfferFailureKind.unknown),
      );
      await tester.ensureVisible(find.text(MediatorStatsCopy.blockAction));
      await tester.tap(find.text(MediatorStatsCopy.blockAction));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(DestructiveButton, 'Bloquear'));
      await tester.pumpAndSettle();
      expect(find.text(MediatorStatsCopy.blockFailed), findsOneWidget);
      await tester.tap(find.text(MediatorStatsCopy.blockRetry));
      await tester.pumpAndSettle();
      expect(find.text('Desbloquear'), findsOneWidget);
    });

    testWidgets('sem concessão: nada de bloquear', (tester) async {
      await pumpPage(
        tester,
        file,
        repo: FakeRequestsRepository(),
        beforePump: (s) =>
            (s.officeOffers as FakeOffersRepository).noGrant.add('c-maria'),
      );
      expect(find.text(MediatorStatsCopy.blockAction), findsNothing);
      expect(find.text('Desbloquear'), findsNothing);
    });

    testWidgets('acesso retirado com bloqueio pela ficha: Desbloquear fica', (
      tester,
    ) async {
      late FakeOffersRepository offers;
      await pumpPage(
        tester,
        const ClientFilePage(clientId: 'c-x'),
        beforePump: (s) {
          offers = s.officeOffers as FakeOffersRepository;
          offers.clientBlocks['c-x'] = DateTime.utc(2026, 12, 9, 10);
        },
      );
      expect(find.text('Sem acesso'), findsOneWidget);
      await tester.ensureVisible(find.text('Desbloquear'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Desbloquear'));
      await tester.pumpAndSettle();
      expect(offers.clientBlocks, isEmpty);
      expect(find.text('Desbloquear'), findsNothing);
      // Sem bloqueio e sem acesso: nada de "Bloquear cliente".
      expect(find.text(MediatorStatsCopy.blockAction), findsNothing);
    });

    testWidgets('acesso retirado sem bloqueio: só "Sem acesso"', (
      tester,
    ) async {
      await pumpPage(tester, const ClientFilePage(clientId: 'c-x'));
      expect(find.text('Sem acesso'), findsOneWidget);
      expect(find.text(MediatorStatsCopy.blockAction), findsNothing);
      expect(find.text('Desbloquear'), findsNothing);
    });

    testWidgets('já bloqueado: Desbloquear devolve o botão', (tester) async {
      await pumpPage(
        tester,
        file,
        repo: FakeRequestsRepository(),
        beforePump: (s) =>
            (s.officeOffers as FakeOffersRepository).clientBlocks['c-maria'] =
                DateTime.utc(2026, 12, 9, 10),
      );
      await tester.ensureVisible(find.text('Desbloquear'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Desbloquear'));
      await tester.pumpAndSettle();
      expect(find.text(MediatorStatsCopy.blockAction), findsOneWidget);
    });
  });
}
