import 'package:flutter/painting.dart' show Size;
import 'package:flutter_test/flutter_test.dart';
import 'package:promediacao/core/widgets/widgets.dart';
import 'package:promediacao/features/mediator/presentation/client_file_page.dart';
import 'package:promediacao/features/mediator/presentation/mediator_request_page.dart';
import 'package:promediacao/features/mediator/presentation/request_copy.dart';
import 'package:promediacao/features/requests/domain/request_models.dart';

import '../auth/auth_test_helpers.dart';
import '../requests/fake_requests_repository.dart';
import 'request_test_helpers.dart';

OfficeRequest _req(String id, String type, RequestOrigin o) => OfficeRequest(
  id: id,
  typeCode: type.toLowerCase(),
  typeName: type,
  stage: RequestStage.created,
  origin: o,
  allowPolicyConditions: false,
  createdAt: DateTime(2026, 12, 3, 10, 14),
  documentCount: 1,
  dataCount: 3,
  authorName: o == RequestOrigin.cliente
      ? 'Maria do Carmo Figueiredo'
      : 'Ana Martins',
);

void main() {
  test('copy da etiqueta de origem', () {
    expect(RequestCopy.originClient, 'Pedido pelo cliente');
  });

  group('ficha do cliente com pedido do cliente', () {
    for (final e in testSizes.entries) {
      testWidgets('etiqueta e Criado só com a data, ${e.key}', (tester) async {
        final repo = FakeRequestsRepository();
        repo.officeRequests['c-maria'] = [
          _req('r-ap', 'Acidentes Pessoais', RequestOrigin.cliente),
          _req('r-vida', 'Vida', RequestOrigin.mediador),
        ];
        await pumpPage(
          tester,
          const ClientFilePage(clientId: 'c-maria'),
          repo: repo,
          size: e.value,
        );
        expect(tester.takeException(), isNull);
        expect(find.text('Pedido pelo cliente'), findsOneWidget);
        expect(find.byType(TagLabel), findsOneWidget);
        // Só o pedido do mediador diz quem criou.
        expect(find.text('Mediador · Ana Martins'), findsOneWidget);
        expect(find.text('Cliente · Maria do Carmo Figueiredo'), findsNothing);
        expect(find.text('Reenviar email'), findsNothing);
      });
    }
  });

  group('pedido aberto de origem cliente', () {
    const page = MediatorRequestPage(clientId: 'c-maria', requestId: 'r1');

    for (final e in testSizes.entries) {
      testWidgets('cabeça "De", etiqueta e nota da cliente, ${e.key}', (
        tester,
      ) async {
        final repo = FakeRequestsRepository();
        repo.details['r1'] = sampleDetail(
          origin: RequestOrigin.cliente,
          policy: false,
          message: 'Comprei uma bicicleta elétrica e gostava de propostas.',
        );
        await pumpPage(tester, page, repo: repo, size: e.value);
        expect(tester.takeException(), isNull);
        expect(find.text('De Maria do Carmo Figueiredo'), findsOneWidget);
        expect(find.text('Para Maria do Carmo Figueiredo'), findsNothing);
        expect(find.text('Pedido pelo cliente'), findsOneWidget);
        expect(find.text('Origem: mediador'), findsNothing);
        expect(find.textContaining('Criado por'), findsNothing);
        expect(find.text('Nota de Maria do Carmo Figueiredo'), findsOneWidget);
        expect(find.textContaining('bicicleta elétrica'), findsOneWidget);
        expect(
          find.textContaining('num pedido feito pelo cliente'),
          findsOneWidget,
        );
        // Nada de ações de reenvio nem de outros destinatários.
        expect(find.text('Reenviar email'), findsNothing);
        expect(find.byType(PrimaryButton), findsNothing);
      });
    }

    testWidgets('sem nota: sem MessageNote', (tester) async {
      final repo = FakeRequestsRepository();
      repo.details['r1'] = sampleDetail(
        origin: RequestOrigin.cliente,
        message: null,
      );
      await pumpPage(tester, page, repo: repo);
      expect(find.textContaining('Nota de'), findsNothing);
      expect(find.text('De Maria do Carmo Figueiredo'), findsOneWidget);
    });

    for (final e in const {
      '320': Size(320, 640),
      '1280': Size(1280, 800),
    }.entries) {
      for (final withEmail in [true, false]) {
        testWidgets(
          'email do cliente ${withEmail ? "por baixo do nome" : "ausente"}, '
          '${e.key} texto 1.3',
          (tester) async {
            final repo = FakeRequestsRepository();
            repo.details['r1'] = sampleDetail(
              origin: RequestOrigin.cliente,
              clientEmail: withEmail ? 'maria.figueiredo@exemplo.pt' : null,
            );
            await pumpPage(
              tester,
              page,
              repo: repo,
              size: e.value,
              textScale: 1.3,
            );
            expect(tester.takeException(), isNull);
            expect(
              find.text('maria.figueiredo@exemplo.pt'),
              withEmail ? findsOneWidget : findsNothing,
            );
          },
        );
      }
    }
  });
}
