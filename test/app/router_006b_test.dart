// Tarefa 2 da 006b: rotas novas (escolher a oferta por cima das ofertas,
// com a resposta da decisão 3; "Dar oferta" por cima do resumo sem o ler
// outra vez; "As minhas ofertas" como secção da lista; bloqueados por
// pedido público sobre Clientes) e o papel de cada uma.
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
import 'package:promediacao/features/requests/domain/offer_models.dart';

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

/// Resumo de teste: conta as construções do estado (o resumo não pode ser
/// lido outra vez por baixo de "Dar oferta").
class _SummaryProbe extends StatefulWidget {
  const _SummaryProbe(this.id);

  final String id;
  static int created = 0;

  @override
  State<_SummaryProbe> createState() => _SummaryProbeState();
}

class _SummaryProbeState extends State<_SummaryProbe> {
  @override
  void initState() {
    super.initState();
    _SummaryProbe.created++;
  }

  @override
  Widget build(BuildContext context) => Text('resumo mediador: ${widget.id}');
}

RouteBuilders _builders() => RouteBuilders(
  clientHome: (c) => const Text('Os meus pedidos'),
  mediatorHome: (c) => const Text('Clientes'),
  clientPublicRequest: (c, id) => Text('pedido público: $id'),
  clientChooseOffer: (c, a) => Text(
    'escolher: ${a.publicRequestId} ${a.offerId} '
    '${a.previousAccess?.code ?? '-'}',
  ),
  mediatorPublicRequests: (c) => const Text('lista'),
  mediatorMyOffers: (c) => const Text('as minhas ofertas'),
  mediatorPublicRequest: (c, id) => _SummaryProbe(id),
  mediatorOfferForm: (c, id) => Text('dar oferta: $id'),
  mediatorPublicBlocks: (c) => const Text('bloqueados'),
);

Future<GoRouter> _pump(
  WidgetTester tester,
  String location, {
  AppRole role = AppRole.cliente,
  RouteBuilders? builders,
}) async {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProMediacaoApp(
      services: AppServices(
        auth: FakeAuthRepository(session: _as(role)),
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

void main() {
  test('caminhos', () {
    expect(
      AppRoutes.clientChooseOffer('p1', 'o/1'),
      '/cliente/pedidos-publicos/p1/escolher/o%2F1',
    );
    expect(
      AppRoutes.clientChooseOffer(
        'p1',
        'of2',
        previousAccess: PreviousAccessDecision.withdraw,
      ),
      '/cliente/pedidos-publicos/p1/escolher/of2?anterior=retirar',
    );
    expect(
      AppRoutes.clientChooseOffer(
        'p1',
        'of2',
        previousAccess: PreviousAccessDecision.keep,
      ),
      '/cliente/pedidos-publicos/p1/escolher/of2?anterior=manter',
    );
    expect(
      AppRoutes.mediatorOfferForm('p 1'),
      '/mediador/pedidos-publicos/p%201/dar-oferta',
    );
    expect(
      AppRoutes.mediatorMyOffers,
      '/mediador/pedidos-publicos?secao=as-minhas-ofertas',
    );
    expect(
      AppRoutes.mediatorPublicBlocks,
      '/mediador/bloqueados-por-pedido-publico',
    );
  });

  test('cada rota só abre para o seu papel', () async {
    final cliente = await _session(AppRole.cliente);
    final mediador = await _session(AppRole.mediador);
    final admin = await _session(AppRole.admin);
    final nobody = await _session(null);
    for (final path in [
      AppRoutes.clientChooseOffer('p1', 'of1'),
      AppRoutes.clientChooseOffer(
        'p1',
        'of1',
        previousAccess: PreviousAccessDecision.keep,
      ),
    ]) {
      final uri = Uri.parse(path);
      expect(redirectFor(cliente, uri), isNull, reason: path);
      expect(redirectFor(mediador, uri), AppRoutes.mediator, reason: path);
      expect(redirectFor(admin, uri), AppRoutes.admin, reason: path);
      expect(redirectFor(nobody, uri), AppRoutes.entry, reason: path);
    }
    for (final path in [
      AppRoutes.mediatorOfferForm('p1'),
      AppRoutes.mediatorMyOffers,
      AppRoutes.mediatorPublicBlocks,
    ]) {
      final uri = Uri.parse(path);
      expect(redirectFor(mediador, uri), isNull, reason: path);
      expect(redirectFor(cliente, uri), AppRoutes.client, reason: path);
      expect(redirectFor(admin, uri), AppRoutes.admin, reason: path);
      expect(redirectFor(nobody, uri), AppRoutes.entry, reason: path);
    }
  });

  testWidgets('cliente: escolher por cima das ofertas, com a decisão 3', (
    tester,
  ) async {
    final router = await _pump(tester, AppRoutes.clientPublicRequest('p1'));
    expect(find.text('pedido público: p1'), findsOneWidget);
    router.go(AppRoutes.clientChooseOffer('p1', 'of1'));
    await tester.pumpAndSettle();
    expect(find.text('escolher: p1 of1 -'), findsOneWidget);
    expect(
      find.text('pedido público: p1', skipOffstage: false),
      findsOneWidget,
      reason: 'as ofertas ficam por baixo',
    );
    router.go(
      AppRoutes.clientChooseOffer(
        'p1',
        'of2',
        previousAccess: PreviousAccessDecision.withdraw,
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('escolher: p1 of2 retirar'), findsOneWidget);
    router.go('/cliente/pedidos-publicos/p1/escolher/of2?anterior=x');
    await tester.pumpAndSettle();
    expect(find.text('escolher: p1 of2 -'), findsOneWidget);
  });

  testWidgets('mediador: "Dar oferta" por cima do resumo, sem o ler outra '
      'vez', (tester) async {
    _SummaryProbe.created = 0;
    final router = await _pump(
      tester,
      AppRoutes.mediatorPublicRequest('p1'),
      role: AppRole.mediador,
    );
    expect(find.text('resumo mediador: p1'), findsOneWidget);
    router.go(AppRoutes.mediatorOfferForm('p1'));
    await tester.pumpAndSettle();
    expect(find.text('dar oferta: p1'), findsOneWidget);
    router.go(AppRoutes.mediatorPublicRequest('p1'));
    await tester.pumpAndSettle();
    expect(find.text('resumo mediador: p1'), findsOneWidget);
    expect(_SummaryProbe.created, 1, reason: 'o mesmo resumo, não um novo');
  });

  testWidgets('mediador: "As minhas ofertas" e a lista na mesma rota', (
    tester,
  ) async {
    final router = await _pump(
      tester,
      AppRoutes.mediatorMyOffers,
      role: AppRole.mediador,
    );
    expect(find.text('as minhas ofertas'), findsOneWidget);
    router.go(AppRoutes.mediatorPublicRequests);
    await tester.pumpAndSettle();
    expect(find.text('lista'), findsOneWidget);
  });

  testWidgets('mediador: bloqueados sobre Clientes', (tester) async {
    final router = await _pump(
      tester,
      AppRoutes.mediatorPublicBlocks,
      role: AppRole.mediador,
    );
    expect(_location(router), AppRoutes.mediatorPublicBlocks);
    expect(find.text('bloqueados'), findsOneWidget);
    expect(find.text('Clientes', skipOffstage: false), findsOneWidget);
  });

  testWidgets('ecrãs provisórios até às tarefas 3 e 4', (tester) async {
    await _pump(
      tester,
      AppRoutes.mediatorPublicBlocks,
      role: AppRole.mediador,
      builders: RouteBuilders(mediatorHome: (c) => const Text('Clientes')),
    );
    expect(find.text('Em preparação'), findsOneWidget);
  });
}
