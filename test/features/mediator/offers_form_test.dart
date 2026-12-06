// 006b, "Dar oferta" / "Alterar a oferta": validação ao vivo, pré-visualização
// "Assim o cliente vê a sua oferta", envio idempotente e a edição única.
import 'dart:async';
import 'package:material_ui/material_ui.dart';

import 'package:flutter_test/flutter_test.dart';
import 'package:promediacao/core/widgets/widgets.dart';
import 'package:promediacao/features/mediator/presentation/offers_copy.dart';
import 'package:promediacao/features/requests/domain/offer_models.dart';

import '../requests/fake_offers_repository.dart';
import 'offers_harness.dart';

const _form = '/mediador/pedidos-publicos/pr1/dar-oferta';

Future<OffersHarness> _open(
  WidgetTester tester, {
  Size size = const Size(1280, 1000),
  double scale = 1.0,
  FakeOffersRepository? offers,
}) => pumpOffers(
  tester,
  initial: _form,
  size: size,
  textScale: scale,
  offers: offers,
);

Future<void> _fillAll(WidgetTester tester) async {
  await pickChoice(tester, 'Seguradora', 'Fidelidade');
  await typeInField(tester, 'Mínimo', '410');
  await typeInField(tester, 'Máximo', '520');
  for (final c in ['Responsabilidade civil', 'Danos próprios']) {
    final row = find.text(c);
    await tester.ensureVisible(row.first);
    await tester.pumpAndSettle();
    await tester.tap(row.first);
    await tester.pumpAndSettle();
  }
  await pickChoice(tester, 'Franquia', '2% do valor do veículo');
}

Finder _send() => find.text(MediatorOffersCopy.send);

Future<void> _tapSend(WidgetTester tester) async {
  await tester.ensureVisible(_send());
  await tester.pumpAndSettle();
  await tester.tap(_send());
  await tester.pumpAndSettle();
}

void main() {
  group('estado inicial', () {
    for (final e in offersSizes.entries) {
      for (final scale in [1.0, 1.3]) {
        testWidgets('${e.key}, texto a $scale: cinco secções e folha vazia', (
          tester,
        ) async {
          await _open(tester, size: e.value, scale: scale);
          expect(tester.takeException(), isNull);
          expect(find.text(MediatorOffersCopy.formTitleCreate), findsOneWidget);
          expect(find.text('Automóvel em Braga · Ref. R-pr1'), findsOneWidget);
          for (final t in [
            MediatorOffersCopy.sectionInsurer,
            MediatorOffersCopy.sectionPremium,
            MediatorOffersCopy.sectionCoverages,
            MediatorOffersCopy.sectionDeductible,
            MediatorOffersCopy.sectionNote,
          ]) {
            expect(find.text(t), findsWidgets);
          }
          expect(find.text(MediatorOffersCopy.previewTitle), findsOneWidget);
          expect(find.text(MediatorOffersCopy.previewEmpty), findsOneWidget);
          expect(find.text(MediatorOffersCopy.barLine), findsOneWidget);
          expect(find.text(MediatorOffersCopy.send), findsOneWidget);
          // Só o nome do escritório da sessão; nada de outras ofertas.
          expect(find.byType(OfferSheet), findsOneWidget);
          expect(find.text('Oferta de Ribeira Seguros'), findsOneWidget);
        });
      }
    }

    testWidgets('em largo a folha fica ao lado e no resto no fim', (
      tester,
    ) async {
      await _open(tester);
      final form = tester.getTopLeft(find.text('Mínimo')).dy;
      final preview = tester
          .getTopLeft(find.text(MediatorOffersCopy.previewTitle))
          .dy;
      expect(
        (preview - form).abs() < 800,
        isTrue,
        reason: 'lado a lado: a folha não está no fim da página',
      );
      expect(
        tester.getTopLeft(find.text(MediatorOffersCopy.previewTitle)).dx,
        greaterThan(tester.getTopLeft(find.text('Mínimo')).dx + 300),
      );
    });
  });

  group('validação', () {
    testWidgets('teto de 1,35x calculado no sítio', (tester) async {
      await _open(tester);
      await typeInField(tester, 'Mínimo', '410');
      await typeInField(tester, 'Máximo', '600');
      expect(
        find.text('O máximo não pode passar de 553,50 €.'),
        findsOneWidget,
      );
    });

    testWidgets('máximo abaixo do mínimo', (tester) async {
      await _open(tester);
      await typeInField(tester, 'Mínimo', '500');
      await typeInField(tester, 'Máximo', '400');
      expect(
        find.text('O máximo tem de ser maior do que o mínimo.'),
        findsOneWidget,
      );
    });

    testWidgets('nota com contactos: erro no campo e o texto fica', (
      tester,
    ) async {
      await _open(tester);
      final note = find.byType(AppTextBox);
      await tester.ensureVisible(note);
      await tester.pumpAndSettle();
      await tester.enterText(
        find.descendant(of: note, matching: find.byType(EditableText)),
        'Ligue-me para 912 345 678',
      );
      await tester.pump();
      expect(
        find.textContaining('A nota não pode ter contactos'),
        findsOneWidget,
      );
      expect(find.text('Ligue-me para 912 345 678'), findsWidgets);
      expect(find.text('25 de 200'), findsOneWidget);
    });

    testWidgets('"Outra" pede o nome da seguradora', (tester) async {
      await _open(tester);
      await pickChoice(tester, 'Seguradora', 'Outra');
      expect(find.text(MediatorOffersCopy.insurerOtherLabel), findsOneWidget);
    });

    testWidgets('enviar vazio mostra os erros no sítio e não envia', (
      tester,
    ) async {
      final h = await _open(tester);
      await _tapSend(tester);
      expect(find.text('Escolha a seguradora.'), findsOneWidget);
      expect(find.text('Escreva o prémio mínimo.'), findsOneWidget);
      expect(find.text('Escolha pelo menos uma cobertura.'), findsOneWidget);
      expect(find.text('Escolha a franquia.'), findsOneWidget);
      expect(h.offers.offerCalls, isEmpty);
      expect(h.location, _form);
    });
  });

  group('pré-visualização ao vivo', () {
    testWidgets('acompanha o que o mediador escreve', (tester) async {
      await _open(tester);
      await _fillAll(tester);
      expect(
        find.text(
          'O cliente vê: 410 a 520 € por ano, cerca de 34 a 43 € por mês.',
        ),
        findsOneWidget,
      );
      expect(find.text('410 a 520 €'), findsOneWidget);
      expect(find.text('Fidelidade'), findsWidgets);
      expect(find.text(MediatorOffersCopy.previewEmpty), findsNothing);
      expect(find.text('2 de 5'), findsOneWidget);
    });
  });

  group('enviar', () {
    testWidgets('sucesso: volta ao resumo com "Oferta enviada"', (
      tester,
    ) async {
      final h = await _open(tester);
      await _fillAll(tester);
      await _tapSend(tester);
      expect(h.offers.offerCalls, hasLength(1));
      expect(h.offers.offerCalls.single.fn, 'create');
      expect(h.offers.offerCalls.single.input.premiumMax.cents, 52000);
      expect(h.location, '/mediador/pedidos-publicos/pr1');
      expect(find.textContaining('Oferta enviada a'), findsOneWidget);
      expect(find.text(MediatorOffersCopy.edit), findsOneWidget);
    });

    testWidgets('"A enviar a oferta…" e duplo toque envia uma só vez', (
      tester,
    ) async {
      final h = await _open(tester, size: const Size(390, 900));
      await _fillAll(tester);
      final gate = Completer<void>();
      h.offers.gate = gate;
      await tester.ensureVisible(_send());
      await tester.pumpAndSettle();
      await tester.tap(_send());
      await tester.pump();
      await tester.pump();
      expect(find.text(MediatorOffersCopy.sending), findsOneWidget);
      // Cancelar desativado enquanto envia.
      final cancel = tester.widget<SecondaryButton>(
        find.widgetWithText(SecondaryButton, MediatorOffersCopy.cancel),
      );
      expect(cancel.onPressed, isNull);
      await tester.tap(
        find.text(MediatorOffersCopy.sending),
        warnIfMissed: false,
      );
      await tester.pump();
      gate.complete();
      await tester.pumpAndSettle();
      expect(h.offers.offerCalls, hasLength(1));
      expect(h.location, '/mediador/pedidos-publicos/pr1');
    });

    testWidgets('erro de rede: "Tentar de novo" com a mesma chave', (
      tester,
    ) async {
      final h = await _open(tester);
      await _fillAll(tester);
      h.offers.failNext['createOffer'] = const OfferFailure(
        OfferFailureKind.network,
      );
      await _tapSend(tester);
      expect(find.text(MediatorOffersCopy.sendNetworkError), findsOneWidget);
      expect(h.location, _form);
      // A rede voltou (a ligação é reavaliada): já se pode tentar de novo.
      h.connectivity.reportReachable();
      await tester.pumpAndSettle();
      await tester.tap(find.text(MediatorOffersCopy.retry));
      await tester.pumpAndSettle();
      expect(h.offers.offerCalls, hasLength(2));
      expect(h.offers.offerCalls[0].key, h.offers.offerCalls[1].key);
      expect(h.location, '/mediador/pedidos-publicos/pr1');
    });

    testWidgets('pedido fechado: só "Ver pedidos públicos"', (tester) async {
      final h = await _open(tester);
      await _fillAll(tester);
      h.offers.closedRequests.add('pr1');
      await _tapSend(tester);
      expect(find.text(MediatorOffersCopy.closedTitle), findsOneWidget);
      expect(find.text(MediatorOffersCopy.closedBody), findsOneWidget);
      expect(find.text(MediatorOffersCopy.viewPublicRequests), findsOneWidget);
      expect(find.text(MediatorOffersCopy.send), findsNothing);
    });

    testWidgets('sem ligação: pode preencher, enviar desativado com a razão', (
      tester,
    ) async {
      final h = await _open(tester);
      h.connectivity.reportNetworkFailure();
      await tester.pumpAndSettle();
      expect(find.text(MediatorOffersCopy.formOffline), findsOneWidget);
      expect(find.text(MediatorOffersCopy.sendOffline), findsOneWidget);
      await typeInField(tester, 'Mínimo', '410');
      expect(h.offers.offerCalls, isEmpty);
    });

    testWidgets('cancelar volta ao resumo sem enviar', (tester) async {
      final h = await _open(tester);
      await tester.tap(find.text(MediatorOffersCopy.cancel));
      await tester.pumpAndSettle();
      expect(h.location, '/mediador/pedidos-publicos/pr1');
      expect(h.offers.offerCalls, isEmpty);
    });
  });

  group('alterar (edição única)', () {
    FakeOffersRepository given() {
      final o = FakeOffersRepository();
      o.officeOffers['pr1'] = officeOffer();
      return o;
    }

    testWidgets('traz a oferta, o aviso e "Guardar alterações" desativado', (
      tester,
    ) async {
      await _open(tester, offers: given());
      expect(find.text(MediatorOffersCopy.formTitleEdit), findsOneWidget);
      expect(find.text(MediatorOffersCopy.editNoticeTitle), findsOneWidget);
      expect(find.text(MediatorOffersCopy.saveChanges), findsOneWidget);
      expect(find.text(MediatorOffersCopy.noChanges), findsOneWidget);
      expect(find.text('410 a 520 €'), findsWidgets);
    });

    testWidgets('alterar ativa o botão e guarda uma vez', (tester) async {
      final h = await _open(tester, offers: given());
      await typeInField(tester, 'Máximo', '500');
      expect(find.text(MediatorOffersCopy.noChanges), findsNothing);
      await tester.ensureVisible(find.text(MediatorOffersCopy.saveChanges));
      await tester.pumpAndSettle();
      await tester.tap(find.text(MediatorOffersCopy.saveChanges));
      await tester.pumpAndSettle();
      expect(h.offers.offerCalls.single.fn, 'update');
      expect(h.location, '/mediador/pedidos-publicos/pr1');
      expect(find.textContaining('Alterada a'), findsWidgets);
      expect(find.text(MediatorOffersCopy.edit), findsNothing);
    });

    testWidgets('já alterada: "Esta oferta já foi alterada"', (tester) async {
      final o = FakeOffersRepository();
      o.officeOffers['pr1'] = officeOffer(
        content: ribeiraContent(editedAt: DateTime.utc(2026, 12, 5)),
        canEdit: false,
      );
      final h = await _open(tester, offers: o);
      expect(find.text(MediatorOffersCopy.alreadyEdited), findsOneWidget);
      expect(find.text(MediatorOffersCopy.backToRequest), findsOneWidget);
      await tester.tap(find.text(MediatorOffersCopy.backToRequest));
      await tester.pumpAndSettle();
      expect(h.location, '/mediador/pedidos-publicos/pr1');
    });
  });
}
