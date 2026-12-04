// Tarefa 2 da 006a: rotas novas (escolha do caminho, formulário do pedido
// público com a pré-visualização como rota filha, pedido público do cliente,
// lista, resumo e adesão do mediador, registo sem sessão) e o regresso do
// Novo pedido da 005a pela escolha.
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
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

AppSession _as(AppRole role) => AppSession(
  userId: 'u-${role.name}',
  role: role,
  email: '${role.name}@exemplo.pt',
  method: SignInMethod.password,
);

Future<SessionController> _session(AppRole? role) async {
  final c = SessionController(
    FakeAuthRepository(session: role == null ? null : _as(role)),
  );
  await c.start();
  addTearDown(c.dispose);
  return c;
}

RouteBuilders _builders({
  Widget Function(BuildContext, PublicRequestFormArgs)? form,
}) => RouteBuilders(
  clientHome: (c) => const Text('Os meus pedidos'),
  mediatorHome: (c) => const Text('Clientes'),
  clientNewRequest: (c, a) =>
      Text('novo pedido: ${a.officeId ?? '-'} ${a.fromChoice}'),
  clientRequestChoice: (c) => const Text('escolha'),
  clientPublicRequestForm:
      form ??
      (c, a) => Text('formulário: ${a.typeCode ?? '-'} ${a.fromChoice}'),
  clientPublicRequestPreview: (c, fromChoice) => Text('resumo: $fromChoice'),
  clientPublicRequest: (c, id) => Text('pedido público: $id'),
  mediatorPublicRequests: (c) => const Text('lista'),
  mediatorPublicRequest: (c, id) => Text('resumo mediador: $id'),
  mediatorPublicAdhesion: (c) => const Text('adesão'),
  register: (c) => const Text('criar conta'),
);

Future<GoRouter> _pump(
  WidgetTester tester,
  String location, {
  AppRole? role = AppRole.cliente,
  RouteBuilders? builders,
}) async {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProMediacaoApp(
      services: AppServices(
        auth: FakeAuthRepository(session: role == null ? null : _as(role)),
        prompts: MemoryPasswordPromptStore(),
      ),
      initialLocation: location,
      builders: builders ?? _builders(),
    ),
  );
  await tester.pumpAndSettle();
  addTearDown(() => tester.pumpWidget(const SizedBox.shrink()));
  return GoRouter.of(tester.element(find.byType(Navigator).first));
}

String _location(GoRouter r) =>
    r.routerDelegate.currentConfiguration.uri.toString();

/// Formulário de teste: conta as construções do estado (as respostas têm de
/// sobreviver à pré-visualização por cima).
class _FormProbe extends StatefulWidget {
  const _FormProbe();

  static int created = 0;

  @override
  State<_FormProbe> createState() => _FormProbeState();
}

class _FormProbeState extends State<_FormProbe> {
  int _answers = 0;

  @override
  void initState() {
    super.initState();
    _FormProbe.created++;
  }

  @override
  Widget build(BuildContext context) => Column(
    children: [
      Text('respostas: $_answers'),
      TextButton(
        onPressed: () => setState(() => _answers++),
        child: const Text('Responder'),
      ),
    ],
  );
}

void main() {
  test('caminhos', () {
    expect(AppRoutes.register, '/criar-conta');
    expect(AppRoutes.clientRequestChoice, '/cliente/pedir');
    expect(AppRoutes.clientPublicRequestFormFor(), '/cliente/pedido-publico');
    expect(
      AppRoutes.clientPublicRequestFormFor(
        typeCode: 'automovel',
        fromChoice: true,
      ),
      '/cliente/pedido-publico?tipo=automovel&via=escolha',
    );
    expect(
      AppRoutes.clientPublicRequestPreviewFor(fromChoice: true),
      '/cliente/pedido-publico/resumo?via=escolha',
    );
    expect(
      AppRoutes.clientPublicRequestPreviewFor(),
      AppRoutes.clientPublicRequestPreview,
    );
    expect(
      AppRoutes.clientPublicRequest('p/1'),
      '/cliente/pedidos-publicos/p%2F1',
    );
    expect(
      AppRoutes.mediatorPublicRequest('p 1'),
      '/mediador/pedidos-publicos/p%201',
    );
    expect(
      AppRoutes.mediatorPublicAdhesion,
      '/mediador/receber-pedidos-publicos',
    );
    // 005a: igual sem a escolha; com ela, o regresso volta à escolha.
    expect(
      AppRoutes.clientNewRequestFor(officeId: 'o 1'),
      '/cliente/novo-pedido?escritorio=o+1',
    );
    expect(
      AppRoutes.clientNewRequestFor(fromChoice: true),
      '/cliente/novo-pedido?via=escolha',
    );
    expect(
      AppRoutes.clientNewRequestBack(fromChoice: true),
      AppRoutes.clientRequestChoice,
    );
    expect(AppRoutes.clientNewRequestBack(fromChoice: false), AppRoutes.client);
    expect(
      AppRoutes.clientPublicRequestFormBack(fromChoice: true),
      AppRoutes.clientRequestChoice,
    );
    expect(
      AppRoutes.clientPublicRequestFormBack(fromChoice: false),
      AppRoutes.client,
    );
  });

  test('cada rota só abre para o seu papel', () async {
    final cliente = await _session(AppRole.cliente);
    final mediador = await _session(AppRole.mediador);
    final admin = await _session(AppRole.admin);
    for (final path in [
      AppRoutes.clientRequestChoice,
      AppRoutes.clientPublicRequestFormFor(typeCode: 'automovel'),
      AppRoutes.clientPublicRequestPreview,
      AppRoutes.clientPublicRequest('p1'),
    ]) {
      final uri = Uri.parse(path);
      expect(redirectFor(cliente, uri), isNull, reason: path);
      expect(redirectFor(mediador, uri), AppRoutes.mediator, reason: path);
      expect(redirectFor(admin, uri), AppRoutes.admin, reason: path);
    }
    for (final path in [
      AppRoutes.mediatorPublicRequests,
      AppRoutes.mediatorPublicRequest('p1'),
      AppRoutes.mediatorPublicAdhesion,
    ]) {
      final uri = Uri.parse(path);
      expect(redirectFor(mediador, uri), isNull, reason: path);
      expect(redirectFor(cliente, uri), AppRoutes.client, reason: path);
      expect(redirectFor(admin, uri), AppRoutes.admin, reason: path);
    }
  });

  test('registo: aberto sem sessão; com sessão vai ao ecrã inicial', () async {
    final uri = Uri.parse(AppRoutes.register);
    expect(redirectFor(await _session(null), uri), isNull);
    expect(redirectFor(await _session(AppRole.cliente), uri), AppRoutes.client);
    expect(
      redirectFor(await _session(AppRole.mediador), uri),
      AppRoutes.mediator,
    );
    // As rotas do cliente continuam fechadas sem sessão.
    expect(
      redirectFor(
        await _session(null),
        Uri.parse(AppRoutes.clientRequestChoice),
      ),
      AppRoutes.entry,
    );
  });

  testWidgets('registo sem sessão', (tester) async {
    await _pump(tester, AppRoutes.register, role: null);
    expect(find.text('criar conta'), findsOneWidget);
  });

  testWidgets('escolha, formulário com o tipo e o via, pedido público', (
    tester,
  ) async {
    final router = await _pump(tester, AppRoutes.clientRequestChoice);
    expect(find.text('escolha'), findsOneWidget);
    router.go(
      AppRoutes.clientPublicRequestFormFor(
        typeCode: 'automovel',
        fromChoice: true,
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('formulário: automovel true'), findsOneWidget);
    router.go(AppRoutes.clientPublicRequestPreviewFor(fromChoice: true));
    await tester.pumpAndSettle();
    expect(find.text('resumo: true'), findsOneWidget);
    router.go(AppRoutes.clientPublicRequest('p1'));
    await tester.pumpAndSettle();
    expect(find.text('pedido público: p1'), findsOneWidget);
  });

  testWidgets('formulário sem tipo nem via', (tester) async {
    await _pump(tester, AppRoutes.clientPublicRequestForm);
    expect(find.text('formulário: - false'), findsOneWidget);
  });

  testWidgets('a pré-visualização abre por cima e o formulário fica', (
    tester,
  ) async {
    _FormProbe.created = 0;
    final router = await _pump(
      tester,
      AppRoutes.clientPublicRequestForm,
      builders: _builders(form: (c, a) => const _FormProbe()),
    );
    await tester.tap(find.text('Responder'));
    await tester.pumpAndSettle();
    expect(find.text('respostas: 1'), findsOneWidget);
    router.go(AppRoutes.clientPublicRequestPreview);
    await tester.pumpAndSettle();
    expect(find.text('resumo: false'), findsOneWidget);
    router.go(AppRoutes.clientPublicRequestForm);
    await tester.pumpAndSettle();
    expect(find.text('respostas: 1'), findsOneWidget);
    expect(_FormProbe.created, 1, reason: 'o mesmo ecrã, não um novo');
  });

  testWidgets('Novo pedido da 005a pela escolha recebe o via', (tester) async {
    final router = await _pump(
      tester,
      AppRoutes.clientNewRequestFor(officeId: 'o1', fromChoice: true),
    );
    expect(find.text('novo pedido: o1 true'), findsOneWidget);
    router.go(AppRoutes.clientNewRequest);
    await tester.pumpAndSettle();
    expect(find.text('novo pedido: - false'), findsOneWidget);
  });

  testWidgets('mediador: lista, resumo e adesão sobre Clientes', (
    tester,
  ) async {
    final router = await _pump(
      tester,
      AppRoutes.mediatorPublicRequests,
      role: AppRole.mediador,
    );
    expect(find.text('lista'), findsOneWidget);
    router.go(AppRoutes.mediatorPublicRequest('p1'));
    await tester.pumpAndSettle();
    expect(find.text('resumo mediador: p1'), findsOneWidget);
    expect(
      find.text('lista', skipOffstage: false),
      findsNothing,
      reason: 'o resumo não lê a lista por baixo',
    );
    router.go(AppRoutes.mediatorPublicAdhesion);
    await tester.pumpAndSettle();
    expect(_location(router), AppRoutes.mediatorPublicAdhesion);
    expect(find.text('adesão'), findsOneWidget);
    expect(find.text('Clientes', skipOffstage: false), findsOneWidget);
  });

  testWidgets('placeholders do mediador por omissão até à tarefa 4', (
    tester,
  ) async {
    await _pump(
      tester,
      AppRoutes.mediatorPublicRequest('p1'),
      role: AppRole.mediador,
      builders: RouteBuilders(clientHome: (c) => const Text('Os meus pedidos')),
    );
    expect(find.text('Pedido público: p1'), findsOneWidget);
    expect(find.byType(AppScope), findsOneWidget);
  });
}
