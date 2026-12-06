// QA 006b (tarefa 5): lado do mediador. Os testes com `skip` documentam bugs
// do docs/features/006-pedido-publico/05-qa-006b.md e falham sem o `skip`;
// tirar o `skip` quando o dono corrigir.
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:promediacao/features/mediator/presentation/offers_copy.dart';
import 'package:promediacao/features/requests/domain/request_models.dart';

import '../requests/fake_offers_repository.dart';
import '../requests/fake_requests_repository.dart';
import 'offers_harness.dart';
import 'request_test_helpers.dart';

const _route = '/mediador/clientes/c-maria/pedidos/r1';

Future<OffersHarness> _open(WidgetTester tester, RequestStage stage) {
  final offers = FakeOffersRepository();
  offers.contexts['r1'] = requestContext(requestId: 'r1');
  final requests = FakeRequestsRepository();
  requests.details['r1'] = sampleDetail(
    origin: RequestOrigin.cliente,
    policy: false,
    message: null,
    stage: stage,
    documentsSentAt: stage == RequestStage.created
        ? null
        : DateTime.utc(2026, 12, 6, 9),
  );
  return pumpOffers(
    tester,
    initial: _route,
    size: const Size(1280, 4000),
    offers: offers,
    requests: requests,
  );
}

void main() {
  group('QA 006b, mediador: pedido nascido da escolha', () {
    testWidgets('etapa 1: "Confirmar o prémio", "Pedido público" e Recusar', (
      tester,
    ) async {
      await _open(tester, RequestStage.created);
      expect(find.text(MediatorOffersCopy.premiumTitle), findsOneWidget);
      expect(find.text(MediatorOffersCopy.publicTitle), findsOneWidget);
      expect(find.text(MediatorOffersCopy.refuseAction), findsOneWidget);
    });

    // Spec 6.1 e 6.3 (e o contrato: recusar nas etapas 1 a 3, confirmar sem
    // limite de etapa). O cliente responde ("Documentos enviados") antes de
    // o escritório confirmar com os dados completos: é a etapa em que mais
    // se confirma.
    for (final stage in [RequestStage.documentsSent, RequestStage.inReview]) {
      testWidgets(
        'BUG-1: etapa ${stage.number}: continua a haver "Confirmar o prémio", '
        '"Pedido público" e "Recusar o pedido"',
        (tester) async {
          await _open(tester, stage);
          expect(find.text(MediatorOffersCopy.premiumTitle), findsOneWidget);
          expect(find.text(MediatorOffersCopy.publicTitle), findsOneWidget);
          expect(find.text(MediatorOffersCopy.refuseAction), findsOneWidget);
        },
        skip: true, // BUG-1: mediator_request_page.dart troca para ReviewScreen
      );
    }
  });
}
