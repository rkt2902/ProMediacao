// Tarefa 2 da 005a: rotas novas do cliente (Novo pedido, "Dar acesso de
// novo" como rota filha, ecrã por pedido) e o destino depois de "Pedido
// feito" (1 escritório: ecrã de resposta com o aviso).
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
import 'package:promediacao/features/requests/application/new_client_request_controller.dart';
import 'package:promediacao/features/requests/domain/client_request_models.dart';

import '../features/auth/auth_test_helpers.dart';
import '../features/requests/fake_client_requests_repository.dart';
import '../features/requests/fake_requests_repository.dart';

const _client = AppSession(
  userId: 'u-maria',
  role: AppRole.cliente,
  email: 'maria@exemplo.pt',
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

ClientRequestResult _result(List<(String office, String type)> rows) =>
    ClientRequestResult([
      for (final (i, (o, t)) in rows.indexed)
        ClientCreatedRequest(
          batchId: 'b 1',
          requestId: 'r$i',
          officeId: o,
          officeName: o == 'o1' ? 'Ribeira Seguros' : 'Atlântico',
          typeCode: t,
          typeName: t,
          createdAt: DateTime.utc(2026, 12, 3),
        ),
    ]);

RouteBuilders _builders({
  Widget Function(BuildContext, ClientNewRequestArgs)? newRequest,
  Widget Function(BuildContext, String)? reaccept,
  Widget Function(BuildContext, String)? clientRequest,
}) => RouteBuilders(
  clientHome: (c) => const Text('cliente: Os meus pedidos'),
  clientNewRequest:
      newRequest ?? (c, a) => Text('novo pedido: ${a.officeId ?? '-'}'),
  clientReaccept: reaccept ?? (c, id) => Text('dar acesso: $id'),
  clientRequestGroup: (c, b, t) => Text('envio: $b $t'),
  clientRequest: clientRequest ?? (c, id) => Text('pedido cliente: $id'),
);

late AppServices _services;

Future<GoRouter> _pump(
  WidgetTester tester,
  String location, {
  RouteBuilders? builders,
}) async {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  _services = AppServices(
    auth: FakeAuthRepository(session: _client),
    prompts: MemoryPasswordPromptStore(),
  );
  await tester.pumpWidget(
    ProMediacaoApp(
      services: _services,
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

/// Novo pedido de teste com o controlador real: conta as construções do
/// estado (a escolha tem de sobreviver a "Dar acesso de novo").
class _NewRequestProbe extends StatefulWidget {
  const _NewRequestProbe(this.repo, this.requests);

  final FakeClientRequestsRepository repo;
  final FakeRequestsRepository requests;

  static int created = 0;

  @override
  State<_NewRequestProbe> createState() => _NewRequestProbeState();
}

class _NewRequestProbeState extends State<_NewRequestProbe> {
  NewClientRequestController? _c;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_c != null) return;
    _NewRequestProbe.created++;
    final s = AppScope.of(context);
    _c = NewClientRequestController(
      widget.requests,
      widget.repo,
      s.connectivity,
      s.clientRequestsHandoff,
    )..addListener(() => setState(() {}));
    _c!.start();
  }

  @override
  void dispose() {
    _c?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = _c!;
    final offices = [for (final o in c.selectedOffices) o.officeId].join(',');
    final types = [for (final t in c.selectedTypes) t.code].join(',');
    return Column(
      children: [
        Text('escolha: $offices / $types'),
        Text('realce: ${c.highlightedOfficeId ?? '-'}'),
        TextButton(
          onPressed: () => c.toggleType('vida'),
          child: const Text('Vida'),
        ),
        TextButton(
          onPressed: () => c.toggleOffice('o-ribeira'),
          child: const Text('Ribeira'),
        ),
        TextButton(
          onPressed: () => context.go(AppRoutes.clientReaccept('o-sintra')),
          child: const Text('Dar acesso de novo'),
        ),
      ],
    );
  }
}

void main() {
  test('caminhos', () {
    expect(AppRoutes.clientNewRequest, '/cliente/novo-pedido');
    expect(
      AppRoutes.clientNewRequestFor(officeId: 'o 1'),
      '/cliente/novo-pedido?escritorio=o+1',
    );
    expect(AppRoutes.clientNewRequestFor(), AppRoutes.clientNewRequest);
    expect(
      AppRoutes.clientReaccept('o/1'),
      '/cliente/novo-pedido/dar-acesso/o%2F1',
    );
    expect(
      AppRoutes.clientRequestGroup('b 1', 'acidentes'),
      '/cliente/envios/b%201/acidentes',
    );
  });

  test('destino depois de "Pedido feito"', () {
    expect(
      AppRoutes.afterClientRequest(_result([('o1', 'vida')])),
      AppRoutes.clientRequest('r0'),
      reason: '1 tipo e 1 escritório: ecrã de resposta',
    );
    expect(
      AppRoutes.afterClientRequest(_result([('o1', 'vida'), ('o2', 'vida')])),
      AppRoutes.clientRequestGroup('b 1', 'vida'),
      reason: '1 tipo e vários escritórios: ecrã por pedido',
    );
    expect(
      AppRoutes.afterClientRequest(_result([('o1', 'vida'), ('o1', 'pets')])),
      AppRoutes.client,
      reason: 'vários tipos: Os meus pedidos',
    );
  });

  test('só o cliente abre as rotas da 005a', () async {
    for (final path in [
      AppRoutes.clientNewRequest,
      AppRoutes.clientNewRequestFor(officeId: 'o1'),
      AppRoutes.clientReaccept('o1'),
      AppRoutes.clientRequestGroup('b1', 'vida'),
    ]) {
      final uri = Uri.parse(path);
      expect(redirectFor(await _session(AppRole.cliente), uri), isNull);
      expect(
        redirectFor(await _session(AppRole.mediador), uri),
        AppRoutes.mediator,
      );
      expect(redirectFor(await _session(AppRole.admin), uri), AppRoutes.admin);
    }
  });

  testWidgets('Novo pedido', (tester) async {
    await _pump(tester, AppRoutes.clientNewRequest);
    expect(find.text('novo pedido: -'), findsOneWidget);
  });

  testWidgets('Novo pedido com o escritório escolhido', (tester) async {
    await _pump(tester, AppRoutes.clientNewRequestFor(officeId: 'o1'));
    expect(find.text('novo pedido: o1'), findsOneWidget);
  });

  testWidgets('"Dar acesso de novo" abre por cima do Novo pedido', (
    tester,
  ) async {
    final router = await _pump(tester, AppRoutes.clientReaccept('o1'));
    expect(find.text('dar acesso: o1'), findsOneWidget);
    router.go(AppRoutes.clientNewRequest);
    await tester.pumpAndSettle();
    expect(find.text('novo pedido: -'), findsOneWidget);
  });

  testWidgets('ecrã por pedido', (tester) async {
    await _pump(tester, AppRoutes.clientRequestGroup('b1', 'vida'));
    expect(find.text('envio: b1 vida'), findsOneWidget);
  });

  testWidgets('ecrãs provisórios até à tarefa 3', (tester) async {
    await _pump(
      tester,
      AppRoutes.clientNewRequest,
      builders: const RouteBuilders(),
    );
    expect(find.text('Novo pedido'), findsOneWidget);
  });

  testWidgets('1 escritório: ecrã de resposta com o aviso, uma vez', (
    tester,
  ) async {
    final router = await _pump(
      tester,
      AppRoutes.clientNewRequest,
      builders: _builders(
        clientRequest: (c, id) {
          final r = AppScope.of(c).clientRequestsHandoff.takeForRequest(id);
          return Text(
            r == null
                ? 'pedido cliente: $id'
                : 'Pedido feito ao escritório ${r.officeNames.single}.',
          );
        },
      ),
    );
    final result = _result([('o1', 'vida')]);
    _services.clientRequestsHandoff.put(result);
    router.go(AppRoutes.afterClientRequest(result));
    await tester.pumpAndSettle();
    expect(_location(router), AppRoutes.clientRequest('r0'));
    expect(
      find.text('Pedido feito ao escritório Ribeira Seguros.'),
      findsOneWidget,
    );
    router.go(AppRoutes.client);
    await tester.pumpAndSettle();
    router.go(AppRoutes.clientRequest('r0'));
    await tester.pumpAndSettle();
    expect(find.text('pedido cliente: r0'), findsOneWidget);
  });

  testWidgets('voltar de "Dar acesso de novo": a escolha fica e o escritório '
      'vem escolhido e realçado', (tester) async {
    _NewRequestProbe.created = 0;
    final repo = FakeClientRequestsRepository();
    final requests = FakeRequestsRepository();
    final router = await _pump(
      tester,
      AppRoutes.clientNewRequest,
      builders: _builders(
        newRequest: (c, a) => _NewRequestProbe(repo, requests),
        reaccept: (c, officeId) => TextButton(
          onPressed: () {
            // Servidor confirmou o reaccept_grant.
            repo.officeList = [
              FakeClientRequestsRepository.ribeira,
              FakeClientRequestsRepository.atlantico,
              FakeClientRequestsRepository.active('o-sintra', 'Sintra'),
            ];
            AppScope.of(c).clientRequestsHandoff.putReaccepted(officeId);
            c.go(AppRoutes.clientNewRequest);
          },
          child: Text('Dar acesso: $officeId'),
        ),
      ),
    );
    await tester.tap(find.text('Vida'));
    await tester.tap(find.text('Ribeira'));
    await tester.pumpAndSettle();
    expect(find.text('escolha: o-ribeira / vida'), findsOneWidget);

    await tester.tap(find.text('Dar acesso de novo'));
    await tester.pumpAndSettle();
    expect(_location(router), AppRoutes.clientReaccept('o-sintra'));
    await tester.tap(find.text('Dar acesso: o-sintra'));
    await tester.pumpAndSettle();

    expect(_location(router), AppRoutes.clientNewRequest);
    expect(find.text('escolha: o-ribeira,o-sintra / vida'), findsOneWidget);
    expect(find.text('realce: o-sintra'), findsOneWidget);
    expect(_NewRequestProbe.created, 1, reason: 'o mesmo ecrã, não um novo');
  });
}
