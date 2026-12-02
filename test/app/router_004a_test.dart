// Tarefa 3 da 004a: rotas novas do mediador (ficha, revisão final, documento
// ao lado no telemóvel, regras de leitura). Só o mediador as abre; cada uma
// chega ao seu ecrã com os argumentos certos.
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:promediacao/app/app.dart';
import 'package:promediacao/app/app_scope.dart';
import 'package:promediacao/app/route_builders.dart';
import 'package:promediacao/app/router.dart';
import 'package:promediacao/app/routes.dart';
import 'package:promediacao/features/auth/application/session_controller.dart';
import 'package:promediacao/features/auth/data/password_prompt_store.dart';
import 'package:promediacao/features/auth/domain/auth_models.dart';

import '../features/auth/auth_test_helpers.dart';

const _mediator = AppSession(
  userId: 'u-ana',
  role: AppRole.mediador,
  email: 'ana@ribeira.pt',
  method: SignInMethod.password,
);

Future<SessionController> _session(AppRole role) async {
  final c = SessionController(
    FakeAuthRepository(
      session: AppSession(
        userId: 'u-${role.name}',
        role: role,
        email: '${role.name}@exemplo.pt',
        method: SignInMethod.password,
      ),
    ),
  );
  await c.start();
  addTearDown(c.dispose);
  return c;
}

RouteBuilders _builders() => RouteBuilders(
  mediatorHome: (c) => const Text('mediador: Clientes'),
  mediatorRequest: (c, cid, rid) => Text('pedido: $cid $rid'),
  mediatorForm: (c, cid, rid) => Text('ficha: $cid $rid'),
  mediatorFinalReview: (c, cid, rid) => Text('revisão final: $cid $rid'),
  mediatorFormDocument: (c, a) =>
      Text('documento: ${a.clientId} ${a.requestId} ${a.fileId} ${a.fieldKey}'),
  readingRules: (c) => const Text('regras de leitura'),
);

Future<void> _pump(WidgetTester tester, String location) async {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final services = AppServices(
    auth: FakeAuthRepository(session: _mediator),
    prompts: MemoryPasswordPromptStore(),
  );
  await tester.pumpWidget(
    ProMediacaoApp(
      services: services,
      initialLocation: location,
      builders: _builders(),
    ),
  );
  await tester.pumpAndSettle();
  addTearDown(() => tester.pumpWidget(const SizedBox.shrink()));
}

void main() {
  test('caminhos', () {
    expect(
      AppRoutes.mediatorForm('c1', 'r1'),
      '/mediador/clientes/c1/pedidos/r1/ficha',
    );
    expect(
      AppRoutes.mediatorFinalReview('c1', 'r1'),
      '/mediador/clientes/c1/pedidos/r1/ficha/revisao-final',
    );
    expect(
      AppRoutes.mediatorFormDocument(
        'c1',
        'r1',
        'f 1',
        fieldKey: 'tomador.nif',
      ),
      '/mediador/clientes/c1/pedidos/r1/ficha/documento/f%201?campo=tomador.nif',
    );
  });

  test('só o mediador abre as rotas da 004a', () async {
    for (final path in [
      AppRoutes.mediatorForm('c1', 'r1'),
      AppRoutes.mediatorFinalReview('c1', 'r1'),
      AppRoutes.mediatorReadingRules,
    ]) {
      final uri = Uri.parse(path);
      expect(redirectFor(await _session(AppRole.mediador), uri), isNull);
      expect(
        redirectFor(await _session(AppRole.cliente), uri),
        AppRoutes.client,
      );
      expect(redirectFor(await _session(AppRole.admin), uri), AppRoutes.admin);
    }
  });

  testWidgets('ficha', (tester) async {
    await _pump(tester, AppRoutes.mediatorForm('c1', 'r1'));
    expect(find.text('ficha: c1 r1'), findsOneWidget);
  });

  testWidgets('revisão final', (tester) async {
    await _pump(tester, AppRoutes.mediatorFinalReview('c1', 'r1'));
    expect(find.text('revisão final: c1 r1'), findsOneWidget);
  });

  testWidgets('documento ao lado com o campo de onde se veio', (tester) async {
    await _pump(
      tester,
      AppRoutes.mediatorFormDocument('c1', 'r1', 'f1', fieldKey: 'tomador.nif'),
    );
    expect(find.text('documento: c1 r1 f1 tomador.nif'), findsOneWidget);
  });

  testWidgets('regras de leitura', (tester) async {
    await _pump(tester, AppRoutes.mediatorReadingRules);
    expect(find.text('regras de leitura'), findsOneWidget);
  });

  testWidgets('o pedido continua no seu sítio', (tester) async {
    await _pump(tester, AppRoutes.mediatorRequest('c1', 'r1'));
    expect(find.text('pedido: c1 r1'), findsOneWidget);
  });
}
