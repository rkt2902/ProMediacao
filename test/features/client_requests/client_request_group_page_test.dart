import 'package:flutter_test/flutter_test.dart';
import 'package:promediacao/features/client_requests/presentation/client_request_group_page.dart';
import 'package:promediacao/features/requests/domain/client_request_models.dart';
import 'package:promediacao/features/requests/domain/request_models.dart';

import '../requests/fake_client_requests_repository.dart';
import '../requests/fake_requests_repository.dart';
import 'client_requests_test_helpers.dart';

ClientRequestBatchRow _row(
  String id,
  String office, {
  RequestStage stage = RequestStage.created,
  int answered = 0,
  bool withdrawn = false,
}) => ClientRequestBatchRow(
  batchId: 'b1',
  batchCreatedAt: DateTime.utc(2026, 12, 3, 10, 14),
  note: 'Comprei uma bicicleta elétrica.',
  requestId: id,
  officeId: 'o-$id',
  officeName: office,
  typeCode: 'vida',
  typeName: 'Vida',
  typeSort: 1,
  stage: stage,
  status: ClientRequestStatus.fromStage(stage),
  accessWithdrawn: withdrawn,
  accessWithdrawnAt: withdrawn ? DateTime.utc(2026, 12, 2, 9) : null,
  documentsSentAt: stage == RequestStage.created
      ? null
      : DateTime.utc(2026, 12, 3, 12),
  itemCount: 4,
  requiredCount: 4,
  answeredCount: answered,
);

void main() {
  for (final e in sizes.entries) {
    testWidgets('ecrã por pedido em ${e.key}', (tester) async {
      final repo = FakeClientRequestsRepository()
        ..batches['b1'] = [
          _row('r1', 'Ribeira Seguros', answered: 2),
          _row(
            'r2',
            'Gabinete de Mediação de Seguros Vale do Sousa & Filhos, Lda.',
          ),
          _row('r3', 'Atlântico', stage: RequestStage.documentsSent),
          _row('r4', 'Lima', withdrawn: true),
        ];
      await pumpClient(
        tester,
        requests: FakeRequestsRepository(),
        clientRequests: repo,
        size: e.value,
        location: '/cliente/envios/b1/vida',
      );
      expect(find.byType(ClientRequestGroupPage), findsOneWidget);
      expect(find.text('Pedido por si a 4 escritórios'), findsOneWidget);
      expect(find.text('2 de 4 itens respondidos'), findsOneWidget);
      expect(find.text('Continuar'), findsOneWidget);
      expect(find.text('Responder'), findsOneWidget);
      expect(find.text('Por responder · 4 itens'), findsOneWidget);
      expect(find.text('A sua nota'), findsOneWidget);
      expect(find.text('Propostas'), findsNothing);
      expect(find.textContaining('ACESSO RETIRADO'), findsOneWidget);
      expectNoLayoutErrors(tester);
    });
  }

  testWidgets('não encontrado', (tester) async {
    await pumpClient(
      tester,
      requests: FakeRequestsRepository(),
      location: '/cliente/envios/xx/vida',
    );
    expect(find.text('Pedido não encontrado'), findsOneWidget);
  });

  testWidgets('erro: Tentar de novo', (tester) async {
    final repo = FakeClientRequestsRepository()
      ..batches['b1'] = [_row('r1', 'A'), _row('r2', 'B')]
      ..failNext = const ClientRequestFailure(ClientRequestFailureKind.unknown);
    await pumpClient(
      tester,
      requests: FakeRequestsRepository(),
      clientRequests: repo,
      location: '/cliente/envios/b1/vida',
    );
    expect(find.text('Tentar de novo'), findsOneWidget);
    await tester.tap(find.text('Tentar de novo'));
    await tester.pumpAndSettle();
    expect(find.text('Pedido por si a 2 escritórios'), findsOneWidget);
  });
}
