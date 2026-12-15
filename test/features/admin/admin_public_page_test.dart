// 006c2, admin: a página "Pedidos públicos" e a entrada na Plataforma, por
// estado do `03-design-006c.md`: a carregar, populado (desktop, tablet,
// telemóvel, telemóvel a 1.3), fusível disparado, assinalado, vazio, erro por
// secção, offline, sem permissão, suspender e reativar (confirmação, erro,
// "A suspender…", realce).
import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:promediacao/app/routes.dart';
import 'package:promediacao/features/notifications/presentation/admin_notifications_page.dart';
import 'package:promediacao/app/app_scope.dart';
import 'package:promediacao/app/connectivity.dart';
import 'package:promediacao/core/design/app_theme.dart';
import 'package:promediacao/core/widgets/widgets.dart';
import 'package:promediacao/features/admin/domain/admin_models.dart';
import 'package:promediacao/features/admin/domain/admin_public_models.dart';
import 'package:promediacao/features/admin/presentation/admin_home_page.dart';
import 'package:promediacao/features/admin/presentation/admin_public_copy.dart';
import 'package:promediacao/features/admin/presentation/admin_public_page.dart';
import 'package:promediacao/features/auth/domain/auth_models.dart';

import '../auth/auth_test_helpers.dart';
import '../notifications/fake_notifications_repository.dart';
import 'admin_public_fixtures.dart';
import 'fake_admin_repository.dart';

const _sizes = <String, Size>{
  'desktop': Size(1280, 800),
  'tablet': Size(768, 1024),
  'telemóvel': Size(390, 844),
};

const _admin = AppSession(
  userId: 'u-admin',
  role: AppRole.admin,
  email: 'admin@exemplo.pt',
  fullName: 'Nome Que Nunca Aparece',
  method: SignInMethod.password,
);

FakeAdminRepository _repo({
  PublicOverview? overview,
  bool valeSuspended = false,
}) => FakeAdminRepository()
  ..overview = overview ?? marketOverview
  ..breakdown = marketBreakdown
  ..publicOfficeRows = marketOffices(valeSuspended: valeSuspended);

Future<AppConnectivity> pumpAdminPublic(
  WidgetTester tester,
  FakeAdminRepository repo, {
  Size size = const Size(1280, 800),
  double textScale = 1.0,
  bool settle = true,
  Widget? page,
  FakeNotificationsRepository? notifications,
  AppSession? session,

  /// Com router: o sino em compacto abre o ecrã de notificações do admin.
  bool withRouter = false,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final connectivity = AppConnectivity();
  final services = AppServices(
    auth: FakeAuthRepository(session: session ?? _admin),
    connectivity: connectivity,
    notifications: notifications ?? FakeNotificationsRepository(),
  );
  await services.session.start();
  final home = Scaffold(
    body:
        page ??
        AdminPublicPage(
          repository: repo,
          now: () => DateTime(2026, 12, 10, 15, 4),
        ),
  );
  Widget scoped(BuildContext context, Widget? child) => AppScope(
    services: services,
    child: MediaQuery(
      data: MediaQuery.of(
        context,
      ).copyWith(textScaler: TextScaler.linear(textScale)),
      child: child!,
    ),
  );
  await tester.pumpWidget(
    withRouter
        ? MaterialApp.router(
            theme: AppTheme.light(),
            debugShowCheckedModeBanner: false,
            builder: scoped,
            routerConfig: GoRouter(
              routes: [
                GoRoute(path: '/', builder: (_, _) => home),
                GoRoute(
                  path: AppRoutes.adminNotifications,
                  builder: (_, _) =>
                      const Scaffold(body: AdminNotificationsPage()),
                ),
                GoRoute(
                  path: AppRoutes.admin,
                  builder: (_, _) => const Text('PLATAFORMA'),
                ),
              ],
            ),
          )
        : MaterialApp(
            theme: AppTheme.light(),
            debugShowCheckedModeBanner: false,
            builder: scoped,
            home: home,
          ),
  );
  if (settle) {
    await tester.pumpAndSettle();
  } else {
    await tester.pump();
  }
  addTearDown(() async {
    await tester.pumpWidget(const SizedBox.shrink());
    services.dispose();
  });
  return connectivity;
}

Finder adminRowAction(String label, String officeName) =>
    find.byWidgetPredicate(
      (w) =>
          w is TextAction &&
          w.label == label &&
          w.semanticsLabel ==
              (label == AdminPublicCopy.suspend
                  ? AdminPublicCopy.suspendFor(officeName)
                  : AdminPublicCopy.reactivateFor(officeName)),
      description: '$label de $officeName',
    );

Future<void> _tap(WidgetTester tester, Finder f) async {
  await tester.ensureVisible(f);
  await tester.pumpAndSettle();
  await tester.tap(f);
  await tester.pumpAndSettle();
}

void main() {
  for (final e in _sizes.entries) {
    testWidgets('populado em ${e.key}: mercado, escritórios e limites', (
      tester,
    ) async {
      await pumpAdminPublic(tester, _repo(), size: e.value);
      expect(tester.takeException(), isNull);
      expect(find.text('Pedidos públicos'), findsWidgets);
      expect(find.textContaining('Só contagens'), findsOneWidget);
      // A faixa do mercado, em funil.
      for (final label in [
        'Publicações',
        'Ofertas',
        'Escolhas',
        'Confirmações',
      ]) {
        expect(find.text(label), findsWidgets);
      }
      expect(find.text('38'), findsOneWidget);
      expect(find.text('61'), findsOneWidget);
      expect(find.text('14'), findsWidgets);
      expect(find.text('11'), findsWidgets);
      expect(find.text('4\u00A0acima do máximo'), findsOneWidget);
      expect(find.text('52'), findsOneWidget); // registos
      expect(
        find.text('Não se dividem por tipo nem por distrito.'),
        findsOneWidget,
      );
      // Por distrito: 6 de 20.
      expect(find.text('6 de 20 com publicações'), findsOneWidget);
      expect(find.text('Viana do Castelo'), findsWidgets);
      // Os 5 escritórios, nomes inteiros (nunca reticências).
      expect(find.text(valeName), findsOneWidget);
      expect(find.text('Ribeira Seguros'), findsWidgets);
      expect(find.text('Mediação Norte Exemplo'), findsOneWidget);
      expect(find.text('SUSPENSO'), findsOneWidget);
      expect(find.text('Desligado'), findsOneWidget);
      // Assinalado.
      expect(
        find.text('1 escritório assinalado: confirmações acima do máximo.'),
        findsOneWidget,
      );
      expect(
        find.textContaining('Acima do máximo em 4 de 11 confirmações (36%)'),
        findsOneWidget,
      );
      // Limites e tarefa.
      expect(find.text('Limites e tarefa agendada'), findsOneWidget);
      expect(find.text('A funcionar'), findsNWidgets(2));
      expect(find.text('Sem falhas nas últimas 24 h'), findsOneWidget);
      // Nunca pessoas.
      expect(find.textContaining('@'), findsNothing);
      expect(find.textContaining('Nome Que Nunca Aparece'), findsNothing);
    });
  }

  testWidgets('telemóvel a 1.3: sem overflow', (tester) async {
    await pumpAdminPublic(
      tester,
      _repo(),
      size: const Size(390, 844),
      textScale: 1.3,
    );
    expect(tester.takeException(), isNull);
    expect(find.text(valeName), findsOneWidget);
  });

  testWidgets('a carregar: blocos com rótulos, nunca "0" provisório', (
    tester,
  ) async {
    final repo = _repo();
    final gate = Completer<void>();
    repo.marketGate = gate;
    await pumpAdminPublic(tester, repo, settle: false);
    await tester.pump();
    expect(find.text('Publicações'), findsOneWidget);
    expect(find.text('Confirmações'), findsOneWidget);
    expect(find.text('0'), findsNothing);
    expect(find.text('38'), findsNothing);
    expect(find.byType(NumberSkeleton), findsWidgets);
    gate.complete();
    await tester.pumpAndSettle();
    expect(find.text('38'), findsOneWidget);
  });

  testWidgets('fusível disparado: aviso, recusadas e limites', (tester) async {
    await pumpAdminPublic(tester, _repo(overview: stoppedOverview()));
    expect(
      find.text('As publicações estão paradas pelo limite global.'),
      findsOneWidget,
    );
    expect(
      find.textContaining('Desde as 14:20: 23 publicações'),
      findsOneWidget,
    );
    expect(find.textContaining('Recusadas desde as 14:20: 6.'), findsOneWidget);
    expect(find.text('Paradas desde as 14:20'), findsOneWidget);
    expect(find.text('2 falhas nas últimas 24 h'), findsOneWidget);
    expect(find.text('Ver limites'), findsOneWidget);
  });

  testWidgets('limite de consultas e nenhum limitado', (tester) async {
    await pumpAdminPublic(tester, _repo());
    expect(
      find.textContaining(
        '1 escritório limitado no período: Ribeira Seguros, 1 vez',
      ),
      findsOneWidget,
    );
    expect(
      find.textContaining('limite 300 por hora, por escritório'),
      findsOneWidget,
    );
  });

  testWidgets('vazio: sem escritórios aderentes e zeros', (tester) async {
    final repo = FakeAdminRepository()
      ..overview = const PublicOverview()
      ..breakdown = const []
      ..publicOfficeRows = const [];
    await pumpAdminPublic(tester, repo);
    expect(find.text('Ainda sem escritórios aderentes.'), findsOneWidget);
    expect(find.textContaining('Receber pedidos públicos'), findsOneWidget);
    expect(find.text('Por distrito'), findsNothing);
    expect(find.text('0'), findsWidgets);
  });

  testWidgets('erro do mercado: no sítio, com Tentar de novo', (tester) async {
    final repo = _repo();
    repo.failNext['publicOverview'] = const AdminFailure(
      AdminFailureKind.unknown,
    );
    await pumpAdminPublic(tester, repo);
    expect(
      find.text(
        'Não foi possível carregar os números do mercado. Tente de novo.',
      ),
      findsWidgets,
    );
    // Os escritórios carregaram à parte.
    expect(find.text(valeName), findsOneWidget);
    await _tap(tester, find.text('Tentar de novo').first);
    expect(find.text('38'), findsOneWidget);
  });

  testWidgets('offline: faixa, Suspender e filtros desativados com a razão', (
    tester,
  ) async {
    final c = await pumpAdminPublic(tester, _repo());
    c.reportNetworkFailure();
    await tester.pumpAndSettle();
    expect(find.textContaining('Sem ligação à internet'), findsWidgets);
    expect(find.text(AdminPublicCopy.offlineReason), findsOneWidget);
    final suspend = tester.widget<TextAction>(
      adminRowAction('Suspender', valeName),
    );
    expect(suspend.onPressed, isNull);
    expect(find.textContaining('números de'), findsOneWidget);
  });

  testWidgets('sem permissão: "Esta página não está disponível"', (
    tester,
  ) async {
    final repo = _repo();
    repo.failNext['publicOverview'] = const AdminFailure(
      AdminFailureKind.forbidden,
    );
    await pumpAdminPublic(tester, repo);
    expect(find.text('Esta página não está disponível'), findsOneWidget);
    expect(find.textContaining('ligação antiga'), findsOneWidget);
    expect(find.text('38'), findsNothing);
    expect(find.text(valeName), findsNothing);
    expect(find.textContaining('admin'), findsNothing);
  });

  group('Suspender e reativar', () {
    testWidgets(
      'suspender: o diálogo diz o que acontece e depois a linha muda',
      (tester) async {
        final repo = _repo();
        await pumpAdminPublic(tester, repo);
        await _tap(tester, adminRowAction('Suspender', valeName));
        expect(find.text('Suspender o escritório $valeName?'), findsOneWidget);
        expect(
          find.textContaining('Os mediadores deixam de ver pedidos públicos'),
          findsOneWidget,
        );
        expect(
          find.textContaining(
            'As 3 ofertas do escritório que ainda não foram escolhidas',
          ),
          findsOneWidget,
        );
        expect(
          find.textContaining('As escolhas em curso seguem'),
          findsOneWidget,
        );
        expect(
          find.textContaining('Fica registado quem suspendeu'),
          findsOneWidget,
        );
        expect(find.text('Cancelar'), findsOneWidget);
        await _tap(tester, find.widgetWithText(DestructiveButton, 'Suspender'));
        expect(repo.suspended, ['o-vale']);
        expect(find.text('Suspender o escritório $valeName?'), findsNothing);
        expect(find.text('SUSPENSO'), findsNWidgets(2));
        expect(
          find.text('A 10\u00A0dez\u00A02026,\u00A015:02'),
          findsOneWidget,
        );
        expect(adminRowAction('Reativar', valeName), findsOneWidget);
        // O aviso "assinalado" sai com a suspensão.
        expect(find.textContaining('escritório assinalado'), findsNothing);
      },
    );

    testWidgets('cancelar não suspende', (tester) async {
      final repo = _repo();
      await pumpAdminPublic(tester, repo);
      await _tap(tester, adminRowAction('Suspender', valeName));
      await _tap(tester, find.text('Cancelar'));
      expect(repo.suspended, isEmpty);
      expect(find.text('Suspender o escritório $valeName?'), findsNothing);
    });

    testWidgets('"A suspender…" bloqueia o diálogo até o servidor responder', (
      tester,
    ) async {
      final repo = _repo();
      final gate = Completer<void>();
      repo.actionGate = gate;
      await pumpAdminPublic(tester, repo);
      await _tap(tester, adminRowAction('Suspender', valeName));
      await tester.tap(find.widgetWithText(DestructiveButton, 'Suspender'));
      await tester.pump();
      await tester.pump();
      expect(find.text('A suspender…'), findsOneWidget);
      final cancel = tester.widget<SecondaryButton>(
        find.widgetWithText(SecondaryButton, 'Cancelar'),
      );
      expect(cancel.onPressed, isNull);
      gate.complete();
      await tester.pumpAndSettle();
      expect(find.text('A suspender…'), findsNothing);
      expect(find.text('SUSPENSO'), findsNWidgets(2));
    });

    testWidgets('erro: dentro do diálogo, nada alterado, tentar de novo', (
      tester,
    ) async {
      final repo = _repo();
      repo.failNext['suspendOffice'] = const AdminFailure(
        AdminFailureKind.unknown,
      );
      await pumpAdminPublic(tester, repo);
      await _tap(tester, adminRowAction('Suspender', valeName));
      await _tap(tester, find.widgetWithText(DestructiveButton, 'Suspender'));
      expect(
        find.text(
          'Não foi possível suspender. Nada foi alterado. Tente de novo.',
        ),
        findsOneWidget,
      );
      expect(find.text('SUSPENSO'), findsOneWidget);
      await _tap(
        tester,
        find.widgetWithText(DestructiveButton, 'Tentar de novo'),
      );
      expect(find.text('SUSPENSO'), findsNWidgets(2));
    });

    testWidgets('reativar: o diálogo diz que as ofertas voltam', (
      tester,
    ) async {
      final repo = _repo(valeSuspended: true);
      await pumpAdminPublic(tester, repo);
      await _tap(tester, adminRowAction('Reativar', valeName));
      expect(find.text('Reativar o escritório $valeName?'), findsOneWidget);
      expect(
        find.textContaining('voltam a ver os pedidos públicos'),
        findsOneWidget,
      );
      expect(find.textContaining('voltam a estar disponíveis'), findsOneWidget);
      expect(find.textContaining('não voltam'), findsNothing);
      await _tap(tester, find.widgetWithText(PrimaryButton, 'Reativar'));
      expect(repo.reactivated, ['o-vale']);
      expect(find.text('Ligado'), findsWidgets);
      expect(adminRowAction('Suspender', valeName), findsOneWidget);
    });
  });

  group('Entrada na Plataforma', () {
    testWidgets('mostra os escritórios aderentes e as publicações', (
      tester,
    ) async {
      final repo = _repo();
      await pumpAdminPublic(
        tester,
        repo,
        page: AdminHomePage(repository: repo),
      );
      expect(find.text('Pedidos públicos'), findsOneWidget);
      expect(
        find.text(
          '4 escritórios aderentes · 38 publicações nos últimos 30 dias',
        ),
        findsOneWidget,
      );
      expect(find.text('Ver pedidos públicos'), findsOneWidget);
    });

    testWidgets('fusível disparado: o apoio avisa', (tester) async {
      final repo = _repo(overview: stoppedOverview());
      await pumpAdminPublic(
        tester,
        repo,
        page: AdminHomePage(repository: repo),
      );
      expect(
        find.text('Publicações paradas pelo limite global'),
        findsOneWidget,
      );
      expect(find.textContaining('escritórios aderentes'), findsNothing);
    });

    testWidgets('sem os números da entrada: só a ligação', (tester) async {
      final repo = _repo();
      repo.failNext['publicOverview'] = const AdminFailure(
        AdminFailureKind.unknown,
      );
      await pumpAdminPublic(
        tester,
        repo,
        page: AdminHomePage(repository: repo),
      );
      expect(find.text('Pedidos públicos'), findsOneWidget);
      expect(find.text('Ver pedidos públicos'), findsOneWidget);
      expect(find.textContaining('escritórios aderentes'), findsNothing);
    });

    testWidgets('o sino está à esquerda de Sair', (tester) async {
      await pumpAdminPublic(
        tester,
        _repo(),
        page: AdminHomePage(repository: _repo()),
      );
      expect(find.text('Sair'), findsOneWidget);
      expect(find.byType(NotificationBell), findsOneWidget);
    });
  });
}
