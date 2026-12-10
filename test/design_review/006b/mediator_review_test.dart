@Tags(['design-review'])
library;

// Goldens de revisão de design da 006b (tarefa 6, designer), lado do
// mediador: o resumo com "Dar oferta" (antes, enviada, alterada, bloquear),
// a página "Dar oferta" (início, preenchida, erro, alterar), "As minhas
// ofertas" (5 carimbos, vazio), o pedido nascido da escolha (confirmar o
// prémio dentro e acima, a confirmação, confirmado, prazo, recusar) e
// "Bloqueados por pedido público". Nomes iguais aos de
// `docs/features/006-pedido-publico/renders/006b/`. Fora da regressão:
//   flutter test --tags design-review test/design_review/006b --update-goldens

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:promediacao/app/app_scope.dart';
import 'package:promediacao/core/widgets/widgets.dart';
import 'package:promediacao/features/mediator/presentation/account_group.dart';
import 'package:promediacao/features/mediator/presentation/offers_copy.dart';
import 'package:promediacao/features/requests/application/public_requests_entry_controller.dart';
import 'package:promediacao/features/requests/domain/offer_models.dart';
import 'package:promediacao/features/requests/domain/public_request_models.dart';
import 'package:promediacao/features/requests/domain/request_models.dart';

import '../../features/mediator/offers_harness.dart';
import '../../features/mediator/request_test_helpers.dart';
import '../../features/requests/fake_offers_repository.dart';
import '../../features/requests/fake_public_requests_repository.dart';
import '../../features/requests/fake_requests_repository.dart';
import 'review_fixtures.dart';

Future<void> _shot(WidgetTester t, String name, {bool full = false}) async {
  if (full) await growToFullPage(t);
  await shoot(t, name);
}

const _summary = '/mediador/pedidos-publicos/pr1';
const _form = '/mediador/pedidos-publicos/pr1/dar-oferta';
const _list = '/mediador/pedidos-publicos?secao=as-minhas-ofertas';
const _request = '/mediador/clientes/c-maria/pedidos/r1';

MediatorPublicRequest _joana({int offers = 1}) => MediatorPublicRequest(
  id: 'pr1',
  ref: '7KQ-4M2',
  typeCode: 'automovel',
  typeName: 'Automóvel',
  district: 'braga',
  districtLabel: 'Braga',
  summary: summaryFor(autoAnswers, withMarks: false),
  publishedDaysAgo: 1,
  offersCount: offers,
  offersMax: 3,
  offersUntil: DateTime(2026, 12, 8),
);

/// O harness da 006b com as fontes reais e a plataforma de desktop em largo.
Future<OffersHarness> _pump(
  WidgetTester tester,
  (Size, double) variant, {
  required String initial,
  FakeOffersRepository? offers,
  FakePublicRequestsRepository? publicRepo,
  FakeRequestsRepository? requests,
  bool accountFakes = false,
  Widget Function(BuildContext)? home,
}) async {
  await prepare(tester, variant.$1, 1.0);
  return pumpOffers(
    tester,
    initial: initial,
    size: variant.$1,
    textScale: variant.$2,
    offers: offers,
    publicRepo: publicRepo ?? publicRepoWith([_joana()]),
    requests: requests,
    accountFakes: accountFakes,
    home: home,
  );
}

Future<void> _tap(WidgetTester tester, Finder f) async {
  await tester.ensureVisible(f);
  await tester.pumpAndSettle();
  await tester.tap(f, warnIfMissed: false);
  await tester.pumpAndSettle();
}

FakeOffersRepository _given({bool edited = false}) => FakeOffersRepository()
  ..officeOffers['pr1'] = officeOffer(
    content: ribeira(editedAt: edited ? DateTime.utc(2026, 12, 5, 9) : null),
    canEdit: !edited,
  );

Future<void> _fill(WidgetTester tester) async {
  await pickChoice(tester, 'Seguradora', 'Fidelidade');
  await typeInField(tester, 'Mínimo', '410');
  await typeInField(tester, 'Máximo', '520');
  for (final c in [
    'Responsabilidade civil',
    'Danos próprios',
    'Quebra de vidros',
    'Assistência em viagem',
  ]) {
    await _tap(tester, find.text(c).first);
  }
  await pickChoice(tester, 'Franquia', '2% do valor do veículo');
  final box = find.descendant(
    of: find.byType(AppTextBox),
    matching: find.byType(EditableText),
  );
  await tester.ensureVisible(box);
  await tester.enterText(
    box,
    'Com garagem e sem sinistros, o valor final deve ficar perto do mínimo.',
  );
  await tester.pumpAndSettle();
  FocusManager.instance.primaryFocus?.unfocus();
  await tester.pumpAndSettle();
}

// --- Pedido nascido da escolha -----------------------------------------------

Future<OffersHarness> _openRequest(
  WidgetTester tester,
  (Size, double) variant, {
  RequestPublicContext? context,
}) {
  final offers = FakeOffersRepository()
    ..contexts['r1'] = context ?? requestContext(requestId: 'r1');
  final requests = FakeRequestsRepository();
  final d = sampleDetail(
    origin: RequestOrigin.cliente,
    policy: false,
    message: null,
  );
  requests.details['r1'] = RequestDetail(
    id: d.id,
    clientId: d.clientId,
    clientName: 'Joana Rebelo Antunes',
    officeId: d.officeId,
    officeName: d.officeName,
    typeCode: d.typeCode,
    typeName: d.typeName,
    typeNote: d.typeNote,
    origin: d.origin,
    stage: d.stage,
    allowPolicyConditions: false,
    message: null,
    authorName: 'Joana Rebelo Antunes',
    clientEmail: 'joana.antunes@exemplo.pt',
    createdAt: chosenAt,
    accessWithdrawn: false,
    items: d.items,
  );
  return _pump(
    tester,
    variant,
    initial: _request,
    offers: offers,
    requests: requests,
  );
}

Future<void> _typePremium(WidgetTester tester, String v) =>
    typeInField(tester, MediatorOffersCopy.premiumLabel, v);

void main() {
  // --- 13. Resumo com "Dar oferta" -------------------------------------------

  for (final v in sizes3.entries) {
    testWidgets('mediador-resumo-${v.key}', (tester) async {
      await _pump(tester, v.value, initial: _summary);
      await _shot(tester, 'mediador-resumo-${v.key}');
    }, skip: skipReview);

    testWidgets('mediador-resumo-enviada-${v.key}', (tester) async {
      await _pump(tester, v.value, initial: _summary, offers: _given());
      await _shot(tester, 'mediador-resumo-enviada-${v.key}');
    }, skip: skipReview);
  }

  for (final v in sizes2.entries) {
    testWidgets('mediador-resumo-completo-${v.key}', (tester) async {
      await _pump(tester, v.value, initial: _summary);
      await _shot(tester, 'mediador-resumo-completo-${v.key}', full: true);
    }, skip: skipReview);

    testWidgets('mediador-resumo-enviada-completo-${v.key}', (tester) async {
      await _pump(tester, v.value, initial: _summary, offers: _given());
      await _shot(
        tester,
        'mediador-resumo-enviada-completo-${v.key}',
        full: true,
      );
    }, skip: skipReview);

    testWidgets('mediador-resumo-alterada-${v.key}', (tester) async {
      await _pump(
        tester,
        v.value,
        initial: _summary,
        offers: _given(edited: true),
      );
      await _shot(tester, 'mediador-resumo-alterada-${v.key}');
    }, skip: skipReview);

    testWidgets('mediador-resumo-bloquear-${v.key}', (tester) async {
      await _pump(tester, v.value, initial: _summary);
      await _tap(tester, find.text(MediatorOffersCopy.blockAction));
      await _shot(tester, 'mediador-resumo-bloquear-${v.key}');
    }, skip: skipReview);
  }

  testWidgets('mediador-resumo-telemovel-1.3', (tester) async {
    await _pump(tester, sizes3plus['telemovel-1.3']!, initial: _summary);
    await _shot(tester, 'mediador-resumo-telemovel-1.3', full: true);
  }, skip: skipReview);

  // --- 14. Dar oferta ---------------------------------------------------------

  for (final v in sizes3.entries) {
    testWidgets('mediador-oferta-inicio-${v.key}', (tester) async {
      await _pump(tester, v.value, initial: _form);
      await _shot(tester, 'mediador-oferta-inicio-${v.key}');
    }, skip: skipReview);
  }

  for (final v in {
    ...sizes2,
    'telemovel-1.3': sizes3plus['telemovel-1.3']!,
  }.entries) {
    testWidgets('mediador-oferta-completo-${v.key}', (tester) async {
      await _pump(tester, v.value, initial: _form);
      await _fill(tester);
      await _shot(tester, 'mediador-oferta-completo-${v.key}', full: true);
    }, skip: skipReview);
  }

  for (final v in sizes2.entries) {
    testWidgets('mediador-oferta-erro-${v.key}', (tester) async {
      await _pump(tester, v.value, initial: _form);
      await typeInField(tester, 'Mínimo', '410');
      await typeInField(tester, 'Máximo', '600');
      await _tap(tester, find.text(MediatorOffersCopy.send));
      await _shot(tester, 'mediador-oferta-erro-${v.key}');
    }, skip: skipReview);

    testWidgets('mediador-oferta-alterar-${v.key}', (tester) async {
      await _pump(tester, v.value, initial: _form, offers: _given());
      await _shot(tester, 'mediador-oferta-alterar-${v.key}');
    }, skip: skipReview);
  }

  // --- 15. As minhas ofertas --------------------------------------------------

  OfficeOffer mine(
    String n,
    String ref,
    OfficeOfferStatus status,
    OfferContent content, {
    String type = 'automovel',
    String district = 'Braga',
    String? requestId,
    DateTime? at,
  }) => OfficeOffer(
    offerId: 'o$n',
    publicRequestId: 'p$n',
    ref: ref,
    typeCode: type,
    typeName: type == 'automovel' ? 'Automóvel' : 'Multirriscos Habitação',
    district: district.toLowerCase(),
    districtLabel: district,
    content: content,
    validDays: 14,
    canEdit: status == OfficeOfferStatus.sent,
    status: status,
    statusAt: at ?? DateTime.utc(2026, 12, 4, 11, 2),
    requestId: requestId,
  );

  FakeOffersRepository five() {
    final r = ribeira();
    OfferContent v(int min, int max, String insurer) => OfferContent(
      officeName: r.officeName,
      insurerLabel: insurer,
      premiumMin: EuroAmount(min * 100),
      premiumMax: EuroAmount(max * 100),
      coverages: r.coverages,
      createdAt: r.createdAt,
    );
    return FakeOffersRepository()
      ..officeOffers['p1'] = mine('1', '7KQ-4M2', OfficeOfferStatus.sent, r)
      ..officeOffers['p2'] = mine(
        '2',
        'H3T-9PA',
        OfficeOfferStatus.chosen,
        v(395, 480, 'Ageas'),
        district: 'Porto',
        requestId: 'q2',
        at: DateTime.utc(2026, 12, 2, 17, 40),
      )
      ..officeOffers['p3'] = mine(
        '3',
        'M8C-2RZ',
        OfficeOfferStatus.notChosen,
        v(210, 280, 'Tranquilidade'),
        type: 'multirriscos_habitacao',
        district: 'Viana do Castelo',
        at: DateTime.utc(2026, 12, 1, 9, 15),
      )
      ..officeOffers['p4'] = mine(
        '4',
        'Q5V-7KD',
        OfficeOfferStatus.expired,
        v(520, 610, 'Fidelidade'),
        at: DateTime.utc(2026, 11, 28, 14, 30),
      )
      ..officeOffers['p5'] = mine(
        '5',
        'Z4N-8QE',
        OfficeOfferStatus.cancelled,
        v(180, 240, 'Ageas'),
        type: 'multirriscos_habitacao',
        district: 'Porto',
        at: DateTime.utc(2026, 11, 25, 18, 3),
      );
  }

  for (final v in {...sizes3, 'desktop-1.3': sizes5['desktop-1.3']!}.entries) {
    testWidgets('mediador-ofertas-${v.key}', (tester) async {
      await _pump(tester, v.value, initial: _list, offers: five());
      await _shot(tester, 'mediador-ofertas-${v.key}');
    }, skip: skipReview);
  }

  for (final v in sizes2.entries) {
    testWidgets('mediador-ofertas-completo-${v.key}', (tester) async {
      await _pump(tester, v.value, initial: _list, offers: five());
      await _shot(tester, 'mediador-ofertas-completo-${v.key}', full: true);
    }, skip: skipReview);

    testWidgets('mediador-ofertas-vazio-${v.key}', (tester) async {
      await _pump(tester, v.value, initial: _list);
      await _shot(tester, 'mediador-ofertas-vazio-${v.key}');
    }, skip: skipReview);
  }

  // --- 16. Pedido nascido da escolha: confirmar o prémio ----------------------

  for (final v in sizes3.entries) {
    testWidgets('mediador-pedido-${v.key}', (tester) async {
      await _openRequest(tester, v.value);
      await _shot(tester, 'mediador-pedido-${v.key}');
    }, skip: skipReview);

    testWidgets('mediador-pedido-acima-${v.key}', (tester) async {
      await _openRequest(tester, v.value);
      await _typePremium(tester, '590');
      FocusManager.instance.primaryFocus?.unfocus();
      await tester.pumpAndSettle();
      await _shot(tester, 'mediador-pedido-acima-${v.key}');
    }, skip: skipReview);
  }

  for (final v in sizes2.entries) {
    testWidgets('mediador-pedido-completo-${v.key}', (tester) async {
      await _openRequest(tester, v.value);
      await _shot(tester, 'mediador-pedido-completo-${v.key}', full: true);
    }, skip: skipReview);

    testWidgets('mediador-pedido-confirmar-${v.key}', (tester) async {
      await _openRequest(tester, v.value);
      await _typePremium(tester, '590');
      await _tap(tester, find.text('Os dados completos diferem do resumo'));
      await _tap(tester, find.text(MediatorOffersCopy.confirmAction).first);
      await _shot(tester, 'mediador-pedido-confirmar-${v.key}');
    }, skip: skipReview);

    testWidgets('mediador-pedido-confirmado-${v.key}', (tester) async {
      await _openRequest(
        tester,
        v.value,
        context: requestContext(
          requestId: 'r1',
          confirmedPremium: const EuroAmount(49800),
        ),
      );
      await _shot(tester, 'mediador-pedido-confirmado-${v.key}');
    }, skip: skipReview);

    testWidgets('mediador-pedido-prazo-${v.key}', (tester) async {
      await _openRequest(
        tester,
        v.value,
        context: requestContext(requestId: 'r1', deadlinePassed: true),
      );
      await _shot(tester, 'mediador-pedido-prazo-${v.key}');
    }, skip: skipReview);

    testWidgets('mediador-pedido-recusar-${v.key}', (tester) async {
      await _openRequest(tester, v.value);
      await _tap(tester, find.text(MediatorOffersCopy.refuseAction));
      await _shot(tester, 'mediador-pedido-recusar-${v.key}');
    }, skip: skipReview);
  }

  testWidgets('mediador-pedido-acima-telemovel-1.3', (tester) async {
    await _openRequest(tester, sizes3plus['telemovel-1.3']!);
    await _typePremium(tester, '590');
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pumpAndSettle();
    await _shot(tester, 'mediador-pedido-acima-telemovel-1.3', full: true);
  }, skip: skipReview);

  // --- 17. Bloqueados por pedido público ---------------------------------------

  for (final v in sizes3.entries) {
    testWidgets('mediador-bloqueados-${v.key}', (tester) async {
      final o = FakeOffersRepository()
        ..activeBlocks.add(
          PublicRequestBlock(
            blockId: 'bl1',
            ref: '7KQ-4M2',
            typeCode: 'automovel',
            typeName: 'Automóvel',
            blockedAt: DateTime.utc(2026, 12, 4, 12),
          ),
        );
      await _pump(
        tester,
        v.value,
        initial: '/mediador',
        offers: o,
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
      await _tap(tester, find.text(MediatorOffersCopy.blockedView).last);
      await _shot(tester, 'mediador-bloqueados-${v.key}');
    }, skip: skipReview);
  }
}
