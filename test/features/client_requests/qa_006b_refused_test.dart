// QA 006b (tarefa 5): pedido recusado pelo escritório (6.3), visto pelo
// cliente no envio da 005a. O teste com `skip` documenta o BUG-6 do
// docs/features/006-pedido-publico/05-qa-006b.md e falha sem o `skip`.
import 'package:flutter_test/flutter_test.dart';
import 'package:promediacao/features/requests/domain/client_request_models.dart';
import 'package:promediacao/features/requests/domain/request_models.dart';

import '../requests/fake_client_requests_repository.dart';
import '../requests/fake_requests_repository.dart';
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
    skip: true, // BUG-6: o estado `declined` não é desenhado
  );
}
