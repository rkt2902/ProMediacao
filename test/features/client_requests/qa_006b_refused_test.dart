// QA 006b (tarefa 5): pedido recusado pelo escritório (6.3), visto pelo
// cliente no envio da 005a (BUG-6 de docs/features/006-pedido-publico/05-qa-006b.md).
import 'package:flutter/widgets.dart' show Size;
import 'package:material_ui/material_ui.dart' show TextField;
import 'package:flutter_test/flutter_test.dart';
import 'package:promediacao/features/client_requests/presentation/respond_bar.dart';
import 'package:promediacao/features/client_requests/presentation/respond_copy.dart';
import 'package:promediacao/features/requests/domain/client_request_models.dart';
import 'package:promediacao/features/requests/domain/request_models.dart';

import '../requests/fake_client_requests_repository.dart';
import '../requests/fake_requests_repository.dart';
import '../requests/fake_responses_repository.dart';
import 'client_requests_test_helpers.dart';

void main() {
  testWidgets(
    'BUG-6: pedido recusado mostra "não pode aceitar este pedido" e não o '
    'trata como um pedido em curso',
    (tester) async {
      final repo = FakeClientRequestsRepository()
        ..batches['b1'] = [
          ClientRequestBatchRow(
            batchId: 'b1',
            batchCreatedAt: DateTime.utc(2026, 12, 3, 10, 14),
            note: null,
            requestId: 'r1',
            officeId: 'o-r1',
            officeName: 'Ribeira Seguros',
            typeCode: 'vida',
            typeName: 'Vida',
            typeSort: 1,
            stage: RequestStage.created,
            status: ClientRequestStatus.declined,
            accessWithdrawn: false,
            accessWithdrawnAt: null,
            documentsSentAt: null,
            itemCount: 4,
            requiredCount: 4,
            answeredCount: 0,
          ),
        ];
      await pumpClient(
        tester,
        requests: FakeRequestsRepository(),
        clientRequests: repo,
        size: sizes.values.first,
        location: '/cliente/envios/b1/vida',
      );
      expect(find.textContaining('não pode aceitar'), findsOneWidget);
      expect(find.text('Por responder · 4 itens'), findsNothing);
    },
  );

  group('pedido recusado no ecrã de resposta (get_request)', () {
    const route = '/cliente/pedidos/${FakeResponsesRepository.requestId}';
    FakeRequestsRepository repo() => FakeRequestsRepository()
      ..details[FakeResponsesRepository.requestId] = detail(
        id: FakeResponsesRepository.requestId,
        refused: true,
      );

    for (final w in [320.0, 1280.0]) {
      testWidgets(
        'largura $w, texto 1.3: aviso, sem campos nem barra "Enviar"',
        (tester) async {
          tester.platformDispatcher.textScaleFactorTestValue = 1.3;
          addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
          await pumpClient(
            tester,
            requests: repo(),
            location: route,
            size: Size(w, 800),
          );
          expect(find.text(RespondCopy.refusedTitle), findsWidgets);
          expect(find.byType(TextField), findsNothing);
          expect(find.byType(RespondSummaryBar), findsNothing);
          expect(find.text(RespondCopy.send), findsNothing);
          expectNoLayoutErrors(tester);
        },
      );
    }
  });
}
