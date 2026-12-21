// 008 F1: rotas `/cliente/seguros*` e as suas guardas ("Sem permissão"),
// 3.4 e 4.5 de ponta a ponta com as páginas mínimas, e o parâmetro `tipo`
// na escolha do caminho (006a) e no Novo pedido (005a): 5.1 e 5.3.
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:promediacao/app/app.dart';
import 'package:promediacao/app/app_scope.dart';
import 'package:promediacao/app/connectivity.dart';
import 'package:promediacao/app/route_builders.dart';
import 'package:promediacao/app/routes.dart';
import 'package:promediacao/features/auth/data/password_prompt_store.dart';
import 'package:promediacao/features/auth/domain/auth_models.dart';
import 'package:promediacao/features/insurances/domain/insurance_models.dart';
import 'package:promediacao/features/insurances/presentation/insurances_copy.dart';
import 'package:promediacao/features/notifications/domain/notification_models.dart';
import 'package:promediacao/features/notifications/presentation/client_open.dart';
import 'package:promediacao/features/requests/application/new_client_request_controller.dart';
import 'package:promediacao/features/requests/application/new_request_choice_controller.dart';

import '../../auth/auth_test_helpers.dart';
import '../../notifications/fake_notifications_repository.dart';
import '../../requests/fake_client_requests_repository.dart';
import '../../requests/fake_public_requests_repository.dart';
import '../../requests/fake_requests_repository.dart';
import 'fake_insurances_repository.dart';

AppSession _as(AppRole role, {bool deletionPending = false}) => AppSession(
  userId: 'u-${role.name}',
  role: role,
  email: '${role.name}@exemplo.pt',
  method: SignInMethod.password,
  deletionPending: deletionPending,
);

RouteBuilders _builders() => RouteBuilders(
  clientHome: (c) => const Text('Os meus pedidos'),
  mediatorHome: (c) => const Text('Clientes'),
  adminHome: (c) => const Text('Plataforma'),
  clientDeletionGrace: (c) => const Text('carência'),
  clientInsurances: (c) => const Text('lista de seguros'),
  clientNewInsurance: (c, a) =>
      Text('novo seguro: ${a.typeCode ?? '-'} ${a.insurer ?? '-'}'),
  clientInsurance: (c, id) => Text('seguro: $id'),
  clientEditInsurance: (c, id) => Text('editar seguro: $id'),
  clientRequestChoice: (c) => const Text('escolha'),
  clientRequestChoiceForType: (c, a) =>
      Text('escolha com tipo: ${a.typeCode} ${a.insuranceId ?? '-'}'),
  clientNewRequest: (c, a) => Text(
    'novo pedido: ${a.typeCode ?? '-'} ${a.insuranceId ?? '-'} '
    '${a.fromChoice}',
  ),
  clientPublicRequestForm: (c, a) => Text(
    'formulário: ${a.typeCode ?? '-'} ${a.insuranceId ?? '-'} '
    '${a.fromChoice}',
  ),
);

Future<GoRouter> _pump(
  WidgetTester tester,
  String location, {
  AppRole? role = AppRole.cliente,
  bool deletionPending = false,
  RouteBuilders? builders,
  FakeInsurancesRepository? insurances,
  FakeClientRequestsRepository? clientRequests,
}) async {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProMediacaoApp(
      services: AppServices(
        auth: FakeAuthRepository(
          session: role == null
              ? null
              : _as(role, deletionPending: deletionPending),
        ),
        prompts: MemoryPasswordPromptStore(),
        notifications: FakeNotificationsRepository(),
        requests: FakeRequestsRepository(),
        publicRequests: FakePublicRequestsRepository(),
        clientRequests: clientRequests ?? FakeClientRequestsRepository(),
        insurancesRepo: insurances ?? FakeInsurancesRepository(),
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
  group('rotas e guardas', () {
    testWidgets('cliente abre lista, novo (com tipo e seguradora), detalhe e '
        'edição', (tester) async {
      final r = await _pump(tester, AppRoutes.clientInsurances);
      expect(find.text('lista de seguros'), findsOneWidget);

      r.go(
        AppRoutes.clientNewInsuranceFor(
          typeCode: 'automovel',
          insurer: 'fidelidade',
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('novo seguro: automovel fidelidade'), findsOneWidget);
      expect(
        _location(r),
        '/cliente/seguros/novo?tipo=automovel&seguradora=fidelidade',
      );

      r.go(AppRoutes.clientInsurance('i1'));
      await tester.pumpAndSettle();
      expect(find.text('seguro: i1'), findsOneWidget);

      r.go(AppRoutes.clientEditInsurance('i1'));
      await tester.pumpAndSettle();
      expect(find.text('editar seguro: i1'), findsOneWidget);
    });

    testWidgets('sem sessão: Entrar e volta ao seguro', (tester) async {
      final r = await _pump(
        tester,
        AppRoutes.clientInsurance('i1'),
        role: null,
      );
      expect(r.routerDelegate.currentConfiguration.uri.path, AppRoutes.entry);
      expect(
        r.routerDelegate.currentConfiguration.uri.queryParameters['de'],
        '/cliente/seguros/i1',
      );
    });

    for (final (role, home, label) in [
      (AppRole.mediador, AppRoutes.mediator, 'Clientes'),
      (AppRole.admin, AppRoutes.admin, 'Plataforma'),
    ]) {
      testWidgets('${role.name}: a rota não existe (o seu início)', (
        tester,
      ) async {
        final r = await _pump(
          tester,
          AppRoutes.clientInsurance('i1'),
          role: role,
        );
        expect(_location(r), home);
        expect(find.text(label), findsOneWidget);
      });
    }

    testWidgets('conta em carência: só o ecrã da carência', (tester) async {
      final r = await _pump(
        tester,
        AppRoutes.clientInsurances,
        deletionPending: true,
      );
      expect(_location(r), AppRoutes.clientDeletionGrace);
      expect(find.text('carência'), findsOneWidget);
    });
  });

  group('3.4 e 4.5 com as páginas mínimas', () {
    testWidgets('seguro de outro cliente: lista com "Este seguro já não '
        'existe."', (tester) async {
      final repo = FakeInsurancesRepository()
        ..sample(id: 'auto', renewal: DateTime(2027, 1, 9));
      final r = await _pump(
        tester,
        AppRoutes.clientInsurance('seguro-de-outro'),
        builders: const RouteBuilders(),
        insurances: repo,
      );
      expect(_location(r), AppRoutes.clientInsurances);
      expect(find.text(InsurancesCopy.gone), findsOneWidget);
      expect(find.textContaining('sem permissão'), findsNothing);
      expect(find.text('Automóvel'), findsOneWidget);
    });

    testWidgets('notificação de renovação abre o seguro', (tester) async {
      final repo = FakeInsurancesRepository()
        ..sample(id: 'auto', renewal: DateTime(2027, 1, 9));
      final n = AppNotification(
        id: 'n1',
        kind: AppNotification.kindRenewal30,
        title: 'Renovação a 9 jan 2027: Automóvel',
        isRead: false,
        createdAt: DateTime(2026, 12, 10, 8, 7),
        objectType: AppNotification.objectClientInsurance,
        objectId: 'auto',
      );
      final route = clientNotificationRoute(n);
      expect(route, AppRoutes.clientInsurance('auto'));
      final r = await _pump(
        tester,
        route!,
        builders: const RouteBuilders(),
        insurances: repo,
      );
      expect(_location(r), AppRoutes.clientInsurance('auto'));
      expect(find.text('Automóvel'), findsWidgets);
      expect(find.text(InsurancesCopy.gone), findsNothing);
    });

    testWidgets('notificação de um seguro já apagado: lista com o aviso', (
      tester,
    ) async {
      final r = await _pump(
        tester,
        AppRoutes.clientInsurance('apagado'),
        builders: const RouteBuilders(),
        insurances: FakeInsurancesRepository(),
      );
      expect(_location(r), AppRoutes.clientInsurances);
      expect(find.text(InsurancesCopy.gone), findsOneWidget);
    });
  });

  group('kinds do sino', () {
    test('renovacao_60/30 ligam ao seguro; os outros não mudam', () {
      AppNotification n(String kind, String type, String id) => AppNotification(
        id: 'n',
        kind: kind,
        title: 't',
        isRead: false,
        createdAt: DateTime(2026, 12, 16),
        objectType: type,
        objectId: id,
      );
      expect(
        clientNotificationRoute(
          n(
            AppNotification.kindRenewal60,
            AppNotification.objectClientInsurance,
            'i9',
          ),
        ),
        '/cliente/seguros/i9',
      );
      expect(
        clientNotificationRoute(
          n(
            AppNotification.kindRequestCreated,
            AppNotification.objectRequest,
            'r1',
          ),
        ),
        AppRoutes.clientRequest('r1'),
      );
    });
  });

  group('tipo na escolha (006a) e no Novo pedido (005a)', () {
    testWidgets('`/cliente/pedir?tipo=&seguro=` usa a escolha com tipo; sem '
        'tipo, a da 006a', (tester) async {
      final r = await _pump(
        tester,
        AppRoutes.clientRequestChoiceFor(typeCode: 'saude', insuranceId: 'i1'),
      );
      expect(find.text('escolha com tipo: saude i1'), findsOneWidget);
      r.go(AppRoutes.clientRequestChoiceFor());
      await tester.pumpAndSettle();
      expect(find.text('escolha'), findsOneWidget);
    });

    testWidgets('Novo pedido e pedido público recebem tipo, seguro e via', (
      tester,
    ) async {
      final r = await _pump(
        tester,
        AppRoutes.clientNewRequestFor(
          fromChoice: true,
          typeCode: 'saude',
          insuranceId: 'i1',
        ),
      );
      expect(find.text('novo pedido: saude i1 true'), findsOneWidget);
      r.go(
        AppRoutes.clientPublicRequestFormFor(
          typeCode: 'automovel',
          insuranceId: 'i2',
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('formulário: automovel i2 false'), findsOneWidget);
    });

    testWidgets('escolha com Saúde e escritórios: só o caminho dos '
        'escritórios, frase neutra e regresso ao seguro', (tester) async {
      final repo = FakeInsurancesRepository()
        ..sample(
          id: 'i1',
          typeCode: 'saude',
          insurer: 'medis',
          renewal: DateTime(2027, 4, 1),
        );
      final r = await _pump(
        tester,
        AppRoutes.clientRequestChoiceFor(typeCode: 'saude', insuranceId: 'i1'),
        builders: const RouteBuilders(),
        insurances: repo,
      );
      expect(find.text('Saúde'), findsWidgets);
      expect(find.text(InsurancesCopy.typeChosen), findsOneWidget);
      expect(find.text(InsurancesCopy.neutralAccess), findsOneWidget);
      expect(find.text('Pedido público, sem se identificar'), findsNothing);
      expect(
        find.text(
          InsurancesCopy.publicOnlyFor(['Automóvel', 'Multirriscos Habitação']),
        ),
        findsOneWidget,
      );
      expect(_location(r), '/cliente/pedir?tipo=saude&seguro=i1');
    });

    testWidgets('escolha com Saúde e sem escritórios: "Voltar ao seguro"', (
      tester,
    ) async {
      final repo = FakeInsurancesRepository()
        ..sample(
          id: 'i1',
          typeCode: 'saude',
          insurer: 'medis',
          renewal: DateTime(2027, 4, 1),
        );
      final r = await _pump(
        tester,
        AppRoutes.clientRequestChoiceFor(typeCode: 'saude', insuranceId: 'i1'),
        builders: const RouteBuilders(),
        insurances: repo,
        clientRequests: FakeClientRequestsRepository(offices: []),
      );
      expect(
        find.text(
          'Para Saúde, precisa de dar acesso a um escritório primeiro.',
        ),
        findsOneWidget,
      );
      expect(find.text(InsurancesCopy.neutralAccess), findsNothing);
      await tester.tap(find.text(InsurancesCopy.backToInsurance));
      await tester.pumpAndSettle();
      expect(_location(r), AppRoutes.clientInsurance('i1'));
    });

    test('regressos: pela escolha volta à escolha com o tipo; sem ela, ao '
        'seguro; sem seguro, como na 006a', () {
      expect(
        AppRoutes.clientNewRequestBack(
          fromChoice: true,
          typeCode: 'saude',
          insuranceId: 'i1',
        ),
        '/cliente/pedir?tipo=saude&seguro=i1',
      );
      expect(
        AppRoutes.clientNewRequestBack(fromChoice: false, insuranceId: 'i1'),
        '/cliente/seguros/i1',
      );
      expect(
        AppRoutes.clientNewRequestBack(fromChoice: true),
        AppRoutes.clientRequestChoice,
      );
      expect(
        AppRoutes.clientPublicRequestFormBack(
          fromChoice: false,
          typeCode: 'automovel',
          insuranceId: 'i2',
        ),
        '/cliente/seguros/i2',
      );
      expect(
        AppRoutes.clientPublicRequestFormBack(fromChoice: false),
        AppRoutes.client,
      );
    });

    group('NewRequestChoiceController com tipo (5.1)', () {
      Future<NewRequestChoiceController> start(
        String? type, {
        bool offices = true,
        FakeInsurancesRepository? insurances,
      }) async {
        final connectivity = AppConnectivity();
        addTearDown(connectivity.dispose);
        final c = NewRequestChoiceController(
          FakeClientRequestsRepository(offices: offices ? null : []),
          connectivity,
          typeCode: type,
          insurances: insurances ?? FakeInsurancesRepository(),
        );
        addTearDown(c.dispose);
        await c.start();
        return c;
      }

      test('tipo com pedido público: os dois caminhos', () async {
        final c = await start('automovel');
        expect(c.state, NewRequestChoice.choose);
        expect(c.type?.label, 'Automóvel');
      });

      test('tipo sem pedido público: só o caminho dos escritórios', () async {
        final c = await start('saude');
        expect(c.state, NewRequestChoice.accessOnly);
        expect(c.publicTypeNames, ['Automóvel', 'Multirriscos Habitação']);
        expect(
          InsurancesCopy.publicOnlyFor(c.publicTypeNames),
          'O pedido público ainda só existe para Automóvel e Multirriscos '
          'Habitação.',
        );
      });

      test(
        'sem escritório e tipo sem pedido público: o estado próprio',
        () async {
          final c = await start('saude', offices: false);
          expect(c.state, NewRequestChoice.noOffice);
          expect(
            InsurancesCopy.noOfficeTitle(c.type!.label),
            'Para Saúde, precisa de dar acesso a um escritório primeiro.',
          );
        },
      );

      test(
        'sem escritório e tipo público: vai ao pedido público (006a)',
        () async {
          final c = await start('automovel', offices: false);
          expect(c.state, NewRequestChoice.publicOnly);
        },
      );

      test(
        'tipo que não existe é ignorado; sem tipo não lê as opções',
        () async {
          final unknown = await start('nao-existe');
          expect(unknown.type, isNull);
          expect(unknown.state, NewRequestChoice.choose);
          final repo = FakeInsurancesRepository();
          final none = await start(null, insurances: repo);
          expect(none.state, NewRequestChoice.choose);
          expect(repo.calls, isEmpty);
        },
      );

      test('falha a ler o tipo: o erro da página', () async {
        final repo = FakeInsurancesRepository();
        repo.failNext['options'] = const InsuranceFailure(
          InsuranceFailureKind.network,
        );
        final c = await start('saude', insurances: repo);
        expect(c.state, NewRequestChoice.error);
      });
    });

    group('Novo pedido (005a) com tipo: só pré-escolhe (5.3)', () {
      Future<NewClientRequestController> start(String? type) async {
        final connectivity = AppConnectivity();
        addTearDown(connectivity.dispose);
        final c = NewClientRequestController(
          FakeRequestsRepository(),
          FakeClientRequestsRepository(),
          connectivity,
          ClientRequestsHandoff(),
          preselectedTypeCode: type,
        );
        addTearDown(c.dispose);
        await c.start();
        return c;
      }

      test('o tipo fica escolhido e pode ser tirado', () async {
        final c = await start('automovel');
        expect(c.isTypeSelected('automovel'), isTrue);
        expect(c.selectedTypes, hasLength(1));
        c.toggleType('automovel');
        expect(c.isTypeSelected('automovel'), isFalse);
        await c.loadCatalog(silent: true);
        expect(c.isTypeSelected('automovel'), isFalse); // só uma vez
      });

      test('tipo fora do catálogo: nada escolhido', () async {
        final c = await start('nao-existe');
        expect(c.selectedTypes, isEmpty);
      });
    });
  });
}
