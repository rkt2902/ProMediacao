// QA 005a (tarefa 5): lacunas da tarefa 3 no ecrã de resposta da 003 quando
// o pedido foi feito pela cliente (03-design.md, ecrã 5): cabeça "Pedido ao
// escritório", etiqueta "Pedido por si", "A sua nota" depois da lista, nota de
// privacidade com o escritório, e o aviso "Pedido feito ao escritório …" só na
// chegada depois de pedir (1 tipo, 1 escritório), uma só vez. Nos três
// tamanhos e com o texto a 1.3.
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:promediacao/app/app_scope.dart';
import 'package:promediacao/app/routes.dart';
import 'package:promediacao/core/widgets/widgets.dart';
import 'package:promediacao/features/client_requests/presentation/client_request_page.dart';
import 'package:promediacao/features/client_requests/presentation/my_requests_page.dart';
import 'package:promediacao/features/client_requests/presentation/respond_copy.dart';
import 'package:promediacao/features/requests/application/client_request_result.dart';
import 'package:promediacao/features/requests/domain/client_request_models.dart';
import 'package:promediacao/features/requests/domain/request_models.dart';

import '../requests/fake_requests_repository.dart';
import '../requests/fake_responses_repository.dart';
import 'client_requests_test_helpers.dart';

const _id = FakeResponsesRepository.requestId;
const _note =
    'Comprei uma bicicleta elétrica para ir para o trabalho e adotei um cão. '
    'Gostava de propostas para os dois seguros.';

/// O pedido de exemplo, mas feito pela cliente (origin = cliente; o autor é
/// a própria cliente; a "mensagem" é a nota dela).
RequestDetail _byClient({String? note = _note}) {
  final d = detail(id: _id, message: note, policy: false);
  return RequestDetail(
    id: d.id,
    clientId: d.clientId,
    clientName: d.clientName,
    officeId: d.officeId,
    officeName: d.officeName,
    typeCode: d.typeCode,
    typeName: d.typeName,
    typeNote: d.typeNote,
    origin: RequestOrigin.cliente,
    stage: d.stage,
    allowPolicyConditions: false,
    message: note,
    authorName: d.clientName,
    createdAt: DateTime.utc(2026, 12, 3, 10, 14),
    accessWithdrawn: false,
    items: d.items,
  );
}

ClientRequestResult _made({String requestId = _id}) => ClientRequestResult([
  ClientCreatedRequest(
    batchId: 'b-1',
    requestId: requestId,
    officeId: 'o-ribeira',
    officeName: 'Ribeira Seguros',
    typeCode: 'automovel',
    typeName: 'Automóvel',
    createdAt: DateTime.utc(2026, 12, 3, 10, 14),
  ),
]);

/// Abre "Os meus pedidos" e navega para o pedido; com [made], o resultado do
/// servidor fica no handoff antes de navegar (como o Novo pedido faz).
Future<AppServices> _open(
  WidgetTester tester,
  RequestDetail d, {
  ClientRequestResult? made,
  Size size = const Size(1280, 800),
}) async {
  final services = await pumpClient(
    tester,
    requests: FakeRequestsRepository()..details[d.id] = d,
    size: size,
  );
  if (made != null) services.clientRequestsHandoff.put(made);
  GoRouter.of(
    tester.element(find.byType(MyRequestsPage)),
  ).go(AppRoutes.clientRequest(d.id));
  await tester.pumpAndSettle();
  expect(find.byType(ClientRequestPage), findsOneWidget);
  return services;
}

void _goTo(WidgetTester tester, String location) {
  final context = tester.element(
    find.byType(ClientRequestPage).evaluate().isNotEmpty
        ? find.byType(ClientRequestPage)
        : find.byType(MyRequestsPage),
  );
  GoRouter.of(context).go(location);
}

void main() {
  group('cabeça de um pedido feito pela cliente', () {
    for (final e in sizes.entries) {
      testWidgets('${e.key}: "Pedido ao escritório", etiqueta, nota depois', (
        tester,
      ) async {
        await _open(tester, _byClient(), size: e.value);
        expect(
          find.text(RespondCopy.toOffice('Ribeira Seguros')),
          findsOneWidget,
        );
        expect(
          find.text(RespondCopy.fromOffice('Ribeira Seguros')),
          findsNothing,
        );
        expect(
          find.widgetWithText(TagLabel, RespondCopy.byYou),
          findsOneWidget,
        );
        // Sem a linha do mediador ("Ana Martins") nem "Mensagem de …".
        expect(find.text('Ana Martins'), findsNothing);
        expect(find.textContaining('Mensagem de'), findsNothing);
        // A nota da cliente vem depois de "O que lhe pedem".
        expect(find.text(RespondCopy.yourNote), findsOneWidget);
        final asked = tester.getTopLeft(find.text('O que lhe pedem')).dy;
        final note = tester.getTopLeft(find.text(RespondCopy.yourNote)).dy;
        expect(note, greaterThan(asked));
        // A nota de privacidade diz o escritório deste pedido.
        expect(find.text(RespondCopy.whoSees('Ribeira Seguros')), findsWidgets);
        // Sem chegar de "Pedir": sem aviso de "Pedido feito".
        expect(
          find.text(RespondCopy.madeTitle('Ribeira Seguros')),
          findsNothing,
        );
        expectNoLayoutErrors(tester);
      });
    }

    testWidgets('sem nota: sem "A sua nota"', (tester) async {
      await _open(tester, _byClient(note: null));
      expect(find.text(RespondCopy.yourNote), findsNothing);
      expect(find.byType(MessageNote), findsNothing);
    });

    testWidgets('pedido do escritório: cabeça da 003 sem mudanças', (
      tester,
    ) async {
      await _open(tester, detail(id: _id));
      expect(
        find.text(RespondCopy.fromOffice('Ribeira Seguros')),
        findsOneWidget,
      );
      expect(find.widgetWithText(TagLabel, RespondCopy.byYou), findsNothing);
      expect(find.text('Mensagem de Ana Martins'), findsOneWidget);
      final asked = tester.getTopLeft(find.text('O que lhe pedem')).dy;
      final msg = tester.getTopLeft(find.text('Mensagem de Ana Martins')).dy;
      expect(msg, lessThan(asked), reason: 'a mensagem vem antes da lista');
    });
  });

  group('aviso "Pedido feito" na chegada (1 tipo, 1 escritório)', () {
    for (final e in sizes.entries) {
      testWidgets('${e.key}: aparece depois de pedir, por baixo da cabeça', (
        tester,
      ) async {
        await _open(tester, _byClient(), made: _made(), size: e.value);
        final title = find.text(RespondCopy.madeTitle('Ribeira Seguros'));
        expect(title, findsOneWidget);
        expect(find.text(RespondCopy.madeDetail), findsOneWidget);
        expect(
          find.ancestor(of: title, matching: find.byType(InlineNotice)),
          findsOneWidget,
        );
        // Depois da cabeça e antes de "O que lhe pedem".
        final head = tester.getTopLeft(
          find.text(RespondCopy.toOffice('Ribeira Seguros')),
        );
        final notice = tester.getTopLeft(title);
        final asked = tester.getTopLeft(find.text('O que lhe pedem'));
        expect(notice.dy, greaterThan(head.dy));
        expect(notice.dy, lessThan(asked.dy));
        expectNoLayoutErrors(tester);
      });
    }

    testWidgets('uma só vez: ao voltar ao pedido já não aparece', (
      tester,
    ) async {
      final services = await _open(tester, _byClient(), made: _made());
      expect(
        find.text(RespondCopy.madeTitle('Ribeira Seguros')),
        findsOneWidget,
      );
      _goTo(tester, AppRoutes.client);
      await tester.pumpAndSettle();
      _goTo(tester, AppRoutes.clientRequest(_id));
      await tester.pumpAndSettle();
      expect(find.text(RespondCopy.madeTitle('Ribeira Seguros')), findsNothing);
      expect(services.clientRequestsHandoff.takeForRequest(_id), isNull);
    });

    testWidgets('resultado de outro pedido: não aparece e não se gasta', (
      tester,
    ) async {
      final services = await _open(
        tester,
        _byClient(),
        made: _made(requestId: 'outro'),
      );
      expect(find.text(RespondCopy.madeTitle('Ribeira Seguros')), findsNothing);
      expect(services.clientRequestsHandoff.takeForRequest('outro'), isNotNull);
    });

    testWidgets('num pedido do escritório nunca aparece', (tester) async {
      await _open(tester, detail(id: _id), made: _made());
      expect(find.text(RespondCopy.madeTitle('Ribeira Seguros')), findsNothing);
    });
  });

  group('texto a 1.3', () {
    for (final size in const [
      Size(390, 844),
      Size(320, 700),
      Size(768, 1024),
    ]) {
      testWidgets('${size.width.toInt()}: cabeça, aviso e nota sem erros', (
        tester,
      ) async {
        tester.platformDispatcher.textScaleFactorTestValue = 1.3;
        addTearDown(tester.platformDispatcher.clearAllTestValues);
        await _open(tester, _byClient(), made: _made(), size: size);
        expect(
          find.text(RespondCopy.madeTitle('Ribeira Seguros')),
          findsOneWidget,
        );
        await tester.scrollUntilVisible(
          find.text(RespondCopy.yourNote),
          300,
          scrollable: find.byType(Scrollable).first,
        );
        expect(find.text(RespondCopy.yourNote), findsOneWidget);
        expectNoLayoutErrors(tester);
      });
    }
  });
}
