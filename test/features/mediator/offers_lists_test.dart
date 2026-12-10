// 006b, lado do mediador: "As minhas ofertas" (2.ª secção de Pedidos
// públicos) e "Bloqueados por pedido público" (Clientes, grupo da conta).
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:promediacao/app/app_scope.dart';
import 'package:promediacao/core/design/tokens.dart';
import 'package:promediacao/features/mediator/presentation/account_group.dart';
import 'package:promediacao/features/mediator/presentation/offer_stamp.dart';
import 'package:promediacao/features/mediator/presentation/offers_copy.dart';
import 'package:promediacao/features/mediator/presentation/stats_copy.dart';
import 'package:promediacao/features/mediator/presentation/public_blocks_view.dart';
import 'package:promediacao/features/requests/application/public_requests_entry_controller.dart';
import 'package:promediacao/features/requests/domain/offer_models.dart';

import '../requests/fake_offers_repository.dart';
import '../requests/fake_public_requests_repository.dart';
import 'offers_harness.dart';

const _list = '/mediador/pedidos-publicos?secao=as-minhas-ofertas';

OfficeOffer _offer(
  String n,
  OfficeOfferStatus status, {
  String? requestId,
  OfferContent? content,
}) => officeOffer(
  offerId: 'o$n',
  publicRequestId: 'p$n',
  status: status,
  requestId: requestId,
  content: content,
);

FakeOffersRepository _five() {
  final o = FakeOffersRepository();
  o.officeOffers['p1'] = _offer('1', OfficeOfferStatus.sent);
  o.officeOffers['p2'] = _offer('2', OfficeOfferStatus.chosen, requestId: 'q2');
  o.officeOffers['p3'] = _offer('3', OfficeOfferStatus.notChosen);
  o.officeOffers['p4'] = _offer('4', OfficeOfferStatus.expired);
  o.officeOffers['p5'] = _offer('5', OfficeOfferStatus.cancelled);
  return o;
}

PublicRequestBlock _block() => PublicRequestBlock(
  blockId: 'bl1',
  ref: '7KQ-4M2',
  typeCode: 'automovel',
  typeName: 'Automóvel',
  blockedAt: DateTime.utc(2026, 12, 4, 12),
);

void main() {
  group('As minhas ofertas', () {
    for (final e in offersSizes.entries) {
      testWidgets('${e.key}, texto a 1.3: os cinco carimbos', (tester) async {
        await pumpOffers(
          tester,
          initial: _list,
          size: e.value,
          textScale: 1.3,
          offers: _five(),
        );
        expect(tester.takeException(), isNull);
        expect(find.text(MediatorOffersCopy.myOffersTitle), findsOneWidget);
        expect(find.text(MediatorStatsCopy.offersGroupSupport), findsOneWidget);
        expect(find.byType(OfferStamp), findsNWidgets(5));
        for (final s in [
          'ENVIADA',
          'ESCOLHIDA',
          'NÃO ESCOLHIDA',
          'EXPIRADA',
          'CANCELADO',
        ]) {
          expect(find.text(s), findsOneWidget);
        }
        expect(find.textContaining('Pelo cliente, a '), findsOneWidget);
        // Só a Escolhida abre o pedido; nunca diz quem foi escolhido.
        expect(find.text(MediatorOffersCopy.openRequest), findsOneWidget);
        expect(find.text('410 a 520 €'), findsWidgets);
      });
    }

    testWidgets('atalho na cabeça com a contagem', (tester) async {
      await pumpOffers(
        tester,
        initial: '/mediador/pedidos-publicos',
        offers: _five(),
      );
      expect(find.text('As minhas ofertas e os números · 5'), findsOneWidget);
      await tester.tap(find.text('As minhas ofertas e os números · 5'));
      await tester.pumpAndSettle();
      expect(find.text(MediatorOffersCopy.myOffersTitle), findsOneWidget);
    });

    testWidgets('"Escolhida" a verde (estadoAtivo), as outras não', (
      tester,
    ) async {
      await pumpOffers(tester, initial: _list, offers: _five());
      Color? border(OfficeOfferStatus s) {
        final stamp = find.byWidgetPredicate(
          (w) => w is OfferStamp && w.status == s,
        );
        final box = tester.widget<Container>(
          find.descendant(of: stamp, matching: find.byType(Container)).first,
        );
        return ((box.decoration! as BoxDecoration).border! as Border).top.color;
      }

      expect(border(OfficeOfferStatus.chosen), AppColors.estadoAtivo);
      expect(border(OfficeOfferStatus.sent), AppColors.estadoPendente);
      expect(border(OfficeOfferStatus.notChosen), AppColors.estadoInativo);
    });

    testWidgets('"Abrir o pedido" leva ao pedido normal', (tester) async {
      final h = await pumpOffers(tester, initial: _list, offers: _five());
      await tester.ensureVisible(find.text(MediatorOffersCopy.openRequest));
      await tester.pumpAndSettle();
      await tester.tap(find.text(MediatorOffersCopy.openRequest));
      await tester.pumpAndSettle();
      expect(h.location, '/mediador/clientes/-/pedidos/q2');
    });

    testWidgets('vazio', (tester) async {
      await pumpOffers(tester, initial: _list);
      expect(find.text(MediatorStatsCopy.neverTitle), findsOneWidget);
      expect(find.text(MediatorStatsCopy.neverBody), findsOneWidget);
    });

    testWidgets('erro com "Tentar de novo"', (tester) async {
      final o = _five()
        ..failNext['myOffers'] = const OfferFailure(OfferFailureKind.unknown);
      await pumpOffers(tester, initial: _list, offers: o);
      expect(find.text(MediatorOffersCopy.myOffersError), findsOneWidget);
      await tester.tap(find.text(MediatorOffersCopy.retry));
      await tester.pumpAndSettle();
      expect(find.byType(OfferStamp), findsNWidgets(5));
    });

    testWidgets('a lista marca "inclui a sua" só onde o escritório deu', (
      tester,
    ) async {
      final o = FakeOffersRepository();
      o.officeOffers['a'] = officeOffer(publicRequestId: 'a');
      await pumpOffers(
        tester,
        initial: '/mediador/pedidos-publicos',
        offers: o,
        publicRepo: publicRepoWith([
          mediatorRequest('a'),
          mediatorRequest('b'),
        ]),
      );
      expect(find.text(MediatorOffersCopy.includesYours), findsOneWidget);
    });
  });

  group('Bloqueados por pedido público', () {
    Future<OffersHarness> pumpClients(
      WidgetTester tester, {
      required FakeOffersRepository offers,
      Size size = const Size(1280, 1000),
      double scale = 1.0,
    }) => pumpOffers(
      tester,
      initial: '/mediador',
      size: size,
      textScale: scale,
      offers: offers,
      accountFakes: true,
      home: (c) {
        final s = AppScope.of(c);
        return Scaffold(
          body: SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: AccountOfficeGroup(
              publicEntry: PublicRequestsEntryController(
                s.officePublicRequests,
                s.connectivity,
                s.publicRequestsHandoff,
              )..start(),
            ),
          ),
        );
      },
    );

    testWidgets('sem bloqueios a linha não aparece', (tester) async {
      await pumpClients(tester, offers: FakeOffersRepository());
      expect(find.text(MediatorOffersCopy.blockedTitle), findsNothing);
    });

    testWidgets('com um bloqueio: linha, folha, desbloquear e a linha sai', (
      tester,
    ) async {
      final o = FakeOffersRepository()..activeBlocks.add(_block());
      await pumpClients(tester, offers: o);
      expect(find.text(MediatorOffersCopy.blockedTitle), findsOneWidget);
      expect(find.text(MediatorOffersCopy.blockedRowSupport), findsOneWidget);
      await tester.ensureVisible(
        find.text(MediatorOffersCopy.blockedView).last,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text(MediatorOffersCopy.blockedView).last);
      await tester.pumpAndSettle();
      // Só o tipo, a referência e a data: nunca quem é.
      expect(find.text('Automóvel · Ref. 7KQ-4M2'), findsOneWidget);
      expect(find.text('Bloqueado a 4 dez 2026'), findsOneWidget);
      await tester.tap(find.text(MediatorOffersCopy.unblock));
      await tester.pumpAndSettle();
      expect(o.activeBlocks, isEmpty);
      expect(find.text(MediatorOffersCopy.unblocked), findsOneWidget);
      await tester.tap(find.text(MediatorOffersCopy.blockedClose));
      await tester.pumpAndSettle();
      expect(find.text(MediatorOffersCopy.blockedTitle), findsNothing);
    });

    testWidgets('compacto: página inteira, texto a 1.3', (tester) async {
      final o = FakeOffersRepository()..activeBlocks.add(_block());
      await pumpClients(
        tester,
        offers: o,
        size: const Size(320, 800),
        scale: 1.3,
      );
      await tester.ensureVisible(
        find.text(MediatorOffersCopy.blockedView).last,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text(MediatorOffersCopy.blockedView).last);
      await tester.pumpAndSettle();
      expect(find.byType(PublicBlocksView), findsOneWidget);
      expect(find.text(MediatorOffersCopy.blockedClose), findsNothing);
      expect(tester.takeException(), isNull);
      await tester.tap(find.text(MediatorOffersCopy.unblock));
      await tester.pumpAndSettle();
      expect(o.activeBlocks, isEmpty);
      expect(find.text(MediatorOffersCopy.unblocked), findsOneWidget);
    });

    testWidgets('sem ligação: "Desbloquear" desativado com a razão', (
      tester,
    ) async {
      final o = FakeOffersRepository()..activeBlocks.add(_block());
      final h = await pumpClients(tester, offers: o);
      await tester.ensureVisible(
        find.text(MediatorOffersCopy.blockedView).last,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text(MediatorOffersCopy.blockedView).last);
      await tester.pumpAndSettle();
      h.connectivity.reportNetworkFailure();
      await tester.pumpAndSettle();
      expect(find.text(MediatorOffersCopy.unblockOffline), findsOneWidget);
      expect(o.activeBlocks, hasLength(1));
    });

    testWidgets('falha ao desbloquear: erro e pode tentar de novo', (
      tester,
    ) async {
      final o = FakeOffersRepository()..activeBlocks.add(_block());
      await pumpClients(tester, offers: o);
      await tester.ensureVisible(
        find.text(MediatorOffersCopy.blockedView).last,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text(MediatorOffersCopy.blockedView).last);
      await tester.pumpAndSettle();
      o.failNext['unblock'] = const OfferFailure(OfferFailureKind.unknown);
      await tester.tap(find.text(MediatorOffersCopy.unblock));
      await tester.pumpAndSettle();
      expect(find.text(MediatorOffersCopy.unblockFailed), findsOneWidget);
      await tester.tap(find.text(MediatorOffersCopy.unblock));
      await tester.pumpAndSettle();
      expect(o.activeBlocks, isEmpty);
    });
  });
}
