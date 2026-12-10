// 006a, lado do mediador: lista, resumo e adesão dos pedidos públicos, com os
// estados carregar, vazio, erro, offline e limite.
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:promediacao/app/app_scope.dart';
import 'package:promediacao/app/connectivity.dart';
import 'package:promediacao/app/routes.dart';
import 'package:promediacao/core/design/app_theme.dart';
import 'package:promediacao/features/mediator/presentation/request_parts.dart';
import 'package:promediacao/features/auth/data/password_prompt_store.dart';
import 'package:promediacao/features/mediator/presentation/public_request_summary_page.dart';
import 'package:promediacao/features/mediator/presentation/public_requests_adhesion_sheet.dart';
import 'package:promediacao/features/mediator/presentation/public_requests_copy.dart';
import 'package:promediacao/features/mediator/presentation/public_requests_list_page.dart';
import 'package:promediacao/features/requests/domain/public_request_models.dart';

import '../auth/auth_test_helpers.dart';
import '../notifications/fake_notifications_repository.dart';
import '../requests/fake_public_requests_repository.dart';
import '../requests/fake_requests_repository.dart';
import '../requests/fake_responses_repository.dart';
import 'request_test_helpers.dart';
import '../requests/fake_offers_repository.dart';

Future<(AppServices, GoRouter)> _pump(
  WidgetTester tester,
  Widget page,
  FakePublicRequestsRepository repo, {
  Size size = const Size(1280, 3000),
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final auth = FakeAuthRepository(session: mediatorSession);
  final services = AppServices(
    auth: auth,
    prompts: MemoryPasswordPromptStore(),
    connectivity: AppConnectivity(probe: auth.isReachable),
    requests: FakeRequestsRepository(),
    responses: FakeResponsesRepository(),
    notifications: FakeNotificationsRepository(),
    officePublicRequests: repo,
    officeOffers: FakeOffersRepository(),
  );
  await services.session.start();
  final router = GoRouter(
    initialLocation: '/teste',
    routes: [
      GoRoute(path: '/teste', builder: (_, _) => page),
      GoRoute(
        path: AppRoutes.mediator,
        builder: (_, _) => const Text('LISTA DE CLIENTES'),
      ),
      GoRoute(
        path: AppRoutes.mediatorPublicRequests,
        builder: (_, _) => const Text('LISTA PÚBLICA'),
      ),
      GoRoute(
        path: AppRoutes.mediatorPublicRequestPattern,
        builder: (_, s) => Text('RESUMO ${s.pathParameters.values.first}'),
      ),
    ],
  );
  await tester.pumpWidget(
    AppScope(
      services: services,
      child: MaterialApp.router(
        theme: AppTheme.light(),
        debugShowCheckedModeBanner: false,
        routerConfig: router,
      ),
    ),
  );
  await tester.pumpAndSettle();
  addTearDown(() async {
    await tester.pumpWidget(const SizedBox.shrink());
    services.dispose();
  });
  return (services, router);
}

FakePublicRequestsRepository _enabled() =>
    FakePublicRequestsRepository()
      ..settingsValue = const OfficePublicSettings(
        officeId: 'office-1',
        enabled: true,
        officeDistrict: 'braga',
        asfNumber: '123456',
        typeCodes: ['automovel'],
        districts: ['braga'],
        termsVersion: '2026-12-03',
        termsCurrentVersion: '2026-12-03',
        termsOutdated: false,
      );

void main() {
  group('lista', () {
    testWidgets('com pedidos mostra o resumo e nunca dados do cliente', (
      tester,
    ) async {
      final repo = _enabled()
        ..mediatorItems = [mediatorRequest('a'), mediatorRequest('b')];
      await _pump(tester, const PublicRequestsListPage(), repo);
      expect(find.text(MediatorPublicCopy.listTitle), findsWidgets);
      expect(find.textContaining('Automóvel'), findsWidgets);
      expect(find.textContaining('Braga'), findsWidgets);
      expect(find.textContaining('@'), findsNothing);
    });

    testWidgets('vazio explica que não há pedidos', (tester) async {
      final repo = _enabled();
      await _pump(tester, const PublicRequestsListPage(), repo);
      expect(find.text(MediatorPublicCopy.emptyTitle), findsOneWidget);
    });

    testWidgets('sem adesão diz que ainda não recebe', (tester) async {
      final repo = FakePublicRequestsRepository();
      await _pump(tester, const PublicRequestsListPage(), repo);
      expect(find.text(MediatorPublicCopy.notEnabledTitle), findsOneWidget);
    });

    testWidgets('erro mostra a mensagem e permite tentar de novo', (
      tester,
    ) async {
      final repo = _enabled()
        ..mediatorItems = [mediatorRequest('a')]
        ..failNext['list'] = const PublicRequestFailure(
          PublicRequestFailureKind.unknown,
        );
      await _pump(tester, const PublicRequestsListPage(), repo);
      expect(find.text(MediatorPublicCopy.listError), findsOneWidget);
      await tester.tap(find.text(MediatorPublicCopy.retry));
      await tester.pumpAndSettle();
      expect(find.text(MediatorPublicCopy.listError), findsNothing);
      expect(find.textContaining('Automóvel'), findsWidgets);
    });

    testWidgets('limite por hora mostra o aviso e nenhum pedido', (
      tester,
    ) async {
      final repo = _enabled()
        ..mediatorItems = [mediatorRequest('a')]
        ..readLimitNext = const MediatorPublicReadLimited();
      await _pump(tester, const PublicRequestsListPage(), repo);
      expect(find.text(MediatorPublicCopy.readLimited), findsOneWidget);
    });

    testWidgets('offline mostra a barra de estado', (tester) async {
      final repo = _enabled()..mediatorItems = [mediatorRequest('a')];
      final (services, _) = await _pump(
        tester,
        const PublicRequestsListPage(),
        repo,
      );
      services.connectivity.reportNetworkFailure();
      await tester.pumpAndSettle();
      expect(find.textContaining('Sem ligação à internet'), findsOneWidget);
    });

    testWidgets('tocar numa linha abre o resumo', (tester) async {
      final repo = _enabled()..mediatorItems = [mediatorRequest('a')];
      final (_, router) = await _pump(
        tester,
        const PublicRequestsListPage(),
        repo,
      );
      await tester.tap(find.text('Automóvel').first);
      await tester.pumpAndSettle();
      expect(
        router.routerDelegate.currentConfiguration.last.matchedLocation,
        AppRoutes.mediatorPublicRequest('a'),
      );
    });
  });

  group('resumo', () {
    testWidgets('mostra o resumo e "O que o escritório não vê"', (
      tester,
    ) async {
      final repo = _enabled()..mediatorItems = [mediatorRequest('a')];
      await _pump(
        tester,
        const PublicRequestSummaryPage(publicRequestId: 'a'),
        repo,
      );
      expect(find.text(MediatorPublicCopy.summaryTitle), findsWidgets);
      expect(find.text(MediatorPublicCopy.notSeenTitle), findsOneWidget);
      expect(find.text('Renault Clio'), findsNothing);
      expect(find.text('SUV'), findsWidgets);
    });

    testWidgets('indisponível diz o mesmo para todos os casos', (tester) async {
      final repo = _enabled()..unavailable.add('a');
      await _pump(
        tester,
        const PublicRequestSummaryPage(publicRequestId: 'a'),
        repo,
      );
      expect(find.text(MediatorPublicCopy.unavailableTitle), findsOneWidget);
    });

    testWidgets('erro e limite mostram aviso com nova tentativa', (
      tester,
    ) async {
      final repo = _enabled()
        ..mediatorItems = [mediatorRequest('a')]
        ..failNext['summary'] = const PublicRequestFailure(
          PublicRequestFailureKind.unknown,
        );
      await _pump(
        tester,
        const PublicRequestSummaryPage(publicRequestId: 'a'),
        repo,
      );
      expect(find.text(MediatorPublicCopy.summaryError), findsOneWidget);
      repo.readLimitNext = const MediatorPublicReadLimited();
      await tester.tap(find.text(MediatorPublicCopy.retry));
      await tester.pumpAndSettle();
      expect(find.text(MediatorPublicCopy.readLimited), findsOneWidget);
    });

    testWidgets('offline mostra a barra', (tester) async {
      final repo = _enabled()..mediatorItems = [mediatorRequest('a')];
      final (services, _) = await _pump(
        tester,
        const PublicRequestSummaryPage(publicRequestId: 'a'),
        repo,
      );
      services.connectivity.reportNetworkFailure();
      await tester.pumpAndSettle();
      expect(find.textContaining('Sem ligação à internet'), findsOneWidget);
    });
  });

  group('adesão', () {
    testWidgets('mostra tipos, distritos, ASF e termos', (tester) async {
      final repo = FakePublicRequestsRepository();
      await _pump(
        tester,
        const PublicRequestsAdhesionSheet(asPage: true),
        repo,
      );
      expect(find.text(MediatorPublicCopy.adhesionTitle), findsWidgets);
      expect(find.text(MediatorPublicCopy.sectionTypes), findsOneWidget);
      expect(find.text(MediatorPublicCopy.sectionDistricts), findsOneWidget);
      expect(find.text(MediatorPublicCopy.asfLabel), findsWidgets);
      expect(find.text(MediatorPublicCopy.sectionTerms), findsOneWidget);
    });

    testWidgets('ligada oferece alterar e deixar de receber', (tester) async {
      final repo = _enabled();
      await _pump(
        tester,
        const PublicRequestsAdhesionSheet(asPage: true),
        repo,
      );
      expect(find.text(MediatorPublicCopy.disableAction), findsOneWidget);
      expect(find.text(MediatorPublicCopy.save), findsOneWidget);
    });

    testWidgets('sem escolhas não grava e mostra os erros', (tester) async {
      final repo = FakePublicRequestsRepository();
      await _pump(
        tester,
        const PublicRequestsAdhesionSheet(asPage: true),
        repo,
      );
      await tester.tap(find.text(MediatorPublicCopy.connect));
      await tester.pumpAndSettle();
      expect(repo.saveCalls, isEmpty);
      expect(find.text(MediatorPublicCopy.typesError), findsOneWidget);
    });

    for (final w in [768.0, 1280.0]) {
      testWidgets('abre a folha lateral a ${w.toInt()} sem erros', (
        tester,
      ) async {
        final repo = FakePublicRequestsRepository();
        await _pump(
          tester,
          Builder(
            builder: (context) => TextButton(
              onPressed: () => openPublicRequestsAdhesion(context),
              child: const Text('ABRIR'),
            ),
          ),
          repo,
          size: Size(w, 1400),
        );
        await tester.tap(find.text('ABRIR'));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(find.text(MediatorPublicCopy.sectionTypes), findsOneWidget);
        expect(find.text(MediatorPublicCopy.connect), findsOneWidget);
      });
    }
  });
}
