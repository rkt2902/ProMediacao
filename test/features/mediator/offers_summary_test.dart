// 006b, lado do mediador: o resumo com "Dar oferta" / "Oferta enviada" e
// "Bloquear este cliente". O mediador nunca vê as ofertas dos outros nem
// quem é o cliente.
import 'package:flutter_test/flutter_test.dart';
import 'package:promediacao/core/widgets/widgets.dart';
import 'package:promediacao/features/mediator/presentation/offers_copy.dart';
import 'package:promediacao/features/requests/domain/offer_models.dart';
import 'package:promediacao/features/requests/domain/public_request_models.dart';

import '../requests/fake_offers_repository.dart';
import '../requests/fake_public_requests_repository.dart';
import 'offers_harness.dart';

void main() {
  group('antes de dar oferta', () {
    for (final e in offersSizes.entries) {
      for (final scale in [1.0, 1.3]) {
        testWidgets('${e.key}, texto a $scale: sem overflow e "Dar oferta"', (
          tester,
        ) async {
          await pumpOffers(tester, size: e.value, textScale: scale);
          expect(tester.takeException(), isNull);
          expect(find.text(MediatorOffersCopy.give), findsOneWidget);
          if (e.key == '1280') {
            // Coluna "A sua oferta" ao lado da folha, sem barra.
            expect(find.text(MediatorOffersCopy.groupTitle), findsOneWidget);
            expect(find.text('Ofertas: 0 de 3'), findsWidgets);
            expect(find.text('Aceita ofertas até 8 dez 2026'), findsOneWidget);
            expect(find.text(MediatorOffersCopy.giveSupport), findsOneWidget);
          } else {
            // Barra fixa com a contagem e o prazo.
            expect(
              find.text('Ofertas: 0 de 3 · até 8 dez 2026'),
              findsOneWidget,
            );
            expect(find.text(MediatorOffersCopy.groupTitle), findsNothing);
          }
          expect(find.byType(OfferSheet), findsNothing);
        });
      }
    }

    testWidgets('"Dar oferta" abre a página própria', (tester) async {
      final h = await pumpOffers(tester, size: offersSizes['390']!);
      await tester.tap(find.text(MediatorOffersCopy.give));
      await tester.pumpAndSettle();
      expect(h.location, '/mediador/pedidos-publicos/pr1/dar-oferta');
      expect(find.text(MediatorOffersCopy.formTitleCreate), findsWidgets);
    });

    testWidgets('sem ligação: "Dar oferta" desativado com a razão', (
      tester,
    ) async {
      final h = await pumpOffers(tester, size: offersSizes['390']!);
      h.connectivity.reportNetworkFailure();
      await tester.pumpAndSettle();
      expect(find.text(MediatorOffersCopy.giveOffline), findsOneWidget);
      await tester.tap(find.text(MediatorOffersCopy.give), warnIfMissed: false);
      await tester.pumpAndSettle();
      expect(h.location, '/mediador/pedidos-publicos/pr1');
    });

    testWidgets('3 de 3: "Dar oferta" desativado com a razão', (tester) async {
      final full = mediatorRequest('pr1');
      final repo = publicRepoWith([
        MediatorPublicRequest(
          id: full.id,
          ref: full.ref,
          typeCode: full.typeCode,
          typeName: full.typeName,
          district: full.district,
          districtLabel: full.districtLabel,
          summary: full.summary,
          publishedDaysAgo: 1,
          offersCount: 3,
          offersMax: 3,
          offersUntil: full.offersUntil,
        ),
      ]);
      await pumpOffers(tester, publicRepo: repo);
      expect(find.text(MediatorOffersCopy.closedTitle), findsOneWidget);
      expect(find.text('Ofertas: 3 de 3'), findsWidgets);
    });
  });

  group('depois de dar oferta', () {
    FakeOffersRepository given({bool edited = false}) {
      final offers = FakeOffersRepository();
      offers.officeOffers['pr1'] = officeOffer(
        content: ribeiraContent(
          editedAt: edited ? DateTime.utc(2026, 12, 5, 9) : null,
        ),
        canEdit: !edited,
      );
      return offers;
    }

    for (final e in offersSizes.entries) {
      testWidgets('${e.key}: "Oferta enviada" por cima da folha, sem barra', (
        tester,
      ) async {
        await pumpOffers(
          tester,
          size: e.value,
          textScale: 1.3,
          offers: given(),
        );
        expect(tester.takeException(), isNull);
        expect(
          find.textContaining('Oferta enviada a 4 dez 2026'),
          findsOneWidget,
        );
        expect(find.text(MediatorOffersCopy.canEditNote), findsOneWidget);
        expect(find.text(MediatorOffersCopy.edit), findsOneWidget);
        expect(find.text(MediatorOffersCopy.give), findsNothing);
        // A folha é a do escritório: "Enviada a", só uma oferta.
        expect(find.byType(OfferSheet), findsOneWidget);
        expect(findTextNorm('Enviada a 4 dez 2026'), findsOneWidget);
        expect(find.text('410 a 520 €'), findsOneWidget);
        expect(find.textContaining('Oferta 1 de'), findsNothing);
      });
    }

    testWidgets('já alterada: "Alterada a …" e sem "Alterar a oferta"', (
      tester,
    ) async {
      await pumpOffers(tester, offers: given(edited: true));
      expect(
        find.text('Alterada a 5 dez 2026 · já não pode alterar'),
        findsOneWidget,
      );
      expect(find.text(MediatorOffersCopy.edit), findsNothing);
    });

    testWidgets('"Alterar a oferta" abre a mesma página', (tester) async {
      final h = await pumpOffers(tester, offers: given());
      await tester.tap(find.text(MediatorOffersCopy.edit));
      await tester.pumpAndSettle();
      expect(h.location, '/mediador/pedidos-publicos/pr1/dar-oferta');
      expect(find.text(MediatorOffersCopy.formTitleEdit), findsWidgets);
    });
  });

  group('Bloquear este cliente', () {
    testWidgets('o diálogo não revela quem é e bloquear fecha o pedido', (
      tester,
    ) async {
      final h = await pumpOffers(tester, size: offersSizes['390']!);
      final block = find.text(MediatorOffersCopy.blockAction);
      await tester.ensureVisible(block);
      await tester.pumpAndSettle();
      await tester.tap(block);
      await tester.pumpAndSettle();
      expect(find.text(MediatorOffersCopy.blockTitle), findsOneWidget);
      expect(find.text(MediatorOffersCopy.blockMessage), findsOneWidget);
      expect(find.text(MediatorOffersCopy.blockDetail), findsOneWidget);
      expect(h.offers.activeBlocks, isEmpty, reason: 'só ao confirmar');
      await tester.tap(find.text(MediatorOffersCopy.blockConfirm));
      await tester.pumpAndSettle();
      expect(h.offers.activeBlocks, hasLength(1));
      expect(find.text('Este pedido já não está disponível'), findsOneWidget);
      expect(find.text(MediatorOffersCopy.blockedSupport), findsOneWidget);
      expect(find.text('Ver pedidos públicos'), findsOneWidget);
    });

    testWidgets('Cancelar não bloqueia', (tester) async {
      final h = await pumpOffers(tester, size: offersSizes['768']!);
      final block = find.text(MediatorOffersCopy.blockAction);
      await tester.ensureVisible(block);
      await tester.pumpAndSettle();
      await tester.tap(block);
      await tester.pumpAndSettle();
      await tester.tap(find.text(MediatorOffersCopy.cancel));
      await tester.pumpAndSettle();
      expect(h.offers.activeBlocks, isEmpty);
      expect(find.text(MediatorOffersCopy.blockAction), findsOneWidget);
    });

    testWidgets('falha de rede: erro na folha e nada bloqueado', (
      tester,
    ) async {
      final h = await pumpOffers(tester);
      h.offers.failNext['block'] = const OfferFailure(OfferFailureKind.network);
      final block = find.text(MediatorOffersCopy.blockAction);
      await tester.ensureVisible(block);
      await tester.pumpAndSettle();
      await tester.tap(block);
      await tester.pumpAndSettle();
      await tester.tap(find.text(MediatorOffersCopy.blockConfirm));
      await tester.pumpAndSettle();
      expect(find.text(MediatorOffersCopy.blockFailed), findsOneWidget);
      expect(h.offers.activeBlocks, isEmpty);
    });

    testWidgets('sem ligação: botão desativado com a razão', (tester) async {
      final h = await pumpOffers(tester);
      h.connectivity.reportNetworkFailure();
      await tester.pumpAndSettle();
      final block = find.text(MediatorOffersCopy.blockOffline);
      await tester.ensureVisible(block);
      expect(block, findsOneWidget);
    });
  });
}
