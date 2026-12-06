// QA 006a (tarefa 5): entrada "Pedidos públicos" por baixo da cabeça de
// Clientes e o sino do mediador com "Novo pedido público" (a tarefa 4 não
// deixou testes destes dois pontos). Também 320/390/768/1280 e texto a 1.3.
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:promediacao/app/app.dart';
import 'package:promediacao/app/app_scope.dart';
import 'package:promediacao/app/connectivity.dart';
import 'package:promediacao/app/route_builders.dart';
import 'package:promediacao/app/routes.dart';
import 'package:promediacao/core/widgets/widgets.dart';
import 'package:promediacao/features/auth/data/password_prompt_store.dart';
import 'package:promediacao/features/mediator/presentation/mediator_home_page.dart';
import 'package:promediacao/features/mediator/presentation/public_requests_copy.dart';
import 'package:promediacao/features/notifications/domain/notification_models.dart';
import 'package:promediacao/features/requests/domain/public_request_models.dart';

import '../auth/auth_test_helpers.dart';
import '../notifications/fake_notifications_repository.dart';
import '../requests/fake_public_requests_repository.dart';
import '../requests/fake_requests_repository.dart';
import 'application/fake_review_repositories.dart';
import 'mediator_screens_test.dart' as ms;
import 'request_test_helpers.dart';
import '../requests/fake_offers_repository.dart';

const _on = OfficePublicSettings(
  officeId: 'office-1',
  enabled: true,
  officeDistrict: 'braga',
  asfNumber: '407285113',
  typeCodes: ['automovel', 'multirriscos_habitacao'],
  districts: ['braga', 'porto', 'viana_do_castelo'],
  termsVersion: '2026-12-03',
  termsCurrentVersion: '2026-12-03',
);

AppNotification _publicNote(String id, {String? objectId = 'pr-7'}) =>
    AppNotification(
      id: id,
      kind: 'pedido_publico',
      title: 'Novo pedido público: Automóvel, Braga',
      isRead: false,
      createdAt: DateTime.now().subtract(const Duration(minutes: 3)),
      objectType: objectId == null ? null : 'public_request',
      objectId: objectId,
    );

class _H {
  _H(this.services, this.public, this.notes);
  final AppServices services;
  final FakePublicRequestsRepository public;
  final FakeNotificationsRepository notes;

  GoRouter router(WidgetTester t) =>
      GoRouter.of(t.element(find.byType(Navigator).first));

  String location(WidgetTester t) =>
      router(t).routerDelegate.currentConfiguration.uri.toString();
}

Future<_H> _pumpHome(
  WidgetTester tester, {
  OfficePublicSettings? settings,
  int openCount = 4,
  List<AppNotification>? notes,
  Size size = const Size(1280, 900),
  double textScale = 1,
  bool failCount = false,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  tester.platformDispatcher.textScaleFactorTestValue = textScale;
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  final public = FakePublicRequestsRepository()
    ..settingsValue = settings
    ..openCountValue = openCount;
  if (failCount) {
    public.failNext['openCount'] = const PublicRequestFailure(
      PublicRequestFailureKind.unknown,
    );
  }
  final notifications = FakeNotificationsRepository(notes);
  final auth = FakeAuthRepository(session: mediatorSession);
  final services = AppServices(
    auth: auth,
    prompts: MemoryPasswordPromptStore(),
    connectivity: AppConnectivity(probe: auth.isReachable),
    requests: FakeRequestsRepository(),
    notifications: notifications,
    mediatorProfile: FakeMediatorProfileRepository(),
    insurerRules: FakeInsurerRulesRepository(),
    officePublicRequests: public,
    officeOffers: FakeOffersRepository(),
  );
  await tester.pumpWidget(
    ProMediacaoApp(
      services: services,
      initialLocation: AppRoutes.mediator,
      builders: RouteBuilders(
        mediatorHome: (c) => MediatorHomePage(
          repository: ms.FakeMediatorRepository(DateTime.now),
        ),
        mediatorPublicRequests: (c) => const Text('LISTA PÚBLICA'),
        mediatorPublicRequest: (c, id) => Text('RESUMO $id'),
      ),
    ),
  );
  await tester.pumpAndSettle();
  addTearDown(() => tester.pumpWidget(const SizedBox.shrink()));
  return _H(services, public, notifications);
}

void main() {
  group('entrada por baixo da cabeça', () {
    testWidgets('desligado: só a linha da conta, sem entrada nem contagem', (
      tester,
    ) async {
      final h = await _pumpHome(
        tester,
        settings: const OfficePublicSettings(officeId: 'office-1'),
      );
      expect(find.text(MediatorPublicCopy.entryView), findsNothing);
      expect(find.text(MediatorPublicCopy.accountOff), findsOneWidget);
      expect(find.text(MediatorPublicCopy.accountReceive), findsOneWidget);
      // Desligado: a contagem nem é pedida ao servidor.
      expect(h.public.calls, isNot(contains('openCount')));
    });

    testWidgets('ligado: "{n} abertos" e "Ver pedidos públicos" leva à lista', (
      tester,
    ) async {
      await _pumpHome(tester, settings: _on);
      expect(
        find.text(MediatorPublicCopy.entryOpen(4)),
        findsOneWidget,
        reason: '4 abertos nos seus tipos e distritos',
      );
      expect(find.text(MediatorPublicCopy.accountOn(2, 3)), findsOneWidget);
      await tester.tap(find.text(MediatorPublicCopy.entryView));
      await tester.pumpAndSettle();
      expect(find.text('LISTA PÚBLICA'), findsOneWidget);
    });

    testWidgets('1 aberto no singular; contagem falhada sem número', (
      tester,
    ) async {
      await _pumpHome(tester, settings: _on, openCount: 1);
      expect(find.text('1 aberto nos seus tipos e distritos'), findsOneWidget);
    });

    testWidgets('contagem falhada: a entrada fica, sem número inventado', (
      tester,
    ) async {
      await _pumpHome(tester, settings: _on, failCount: true);
      expect(find.text(MediatorPublicCopy.entryView), findsOneWidget);
      expect(find.text(MediatorPublicCopy.entryOpen(null)), findsOneWidget);
      expect(find.textContaining('abertos'), findsNothing);
    });

    testWidgets('suspenso: sem entrada por baixo da cabeça', (tester) async {
      await _pumpHome(
        tester,
        settings: const OfficePublicSettings(
          officeId: 'office-1',
          enabled: true,
          suspended: true,
          officeDistrict: 'braga',
          asfNumber: '407285113',
          typeCodes: ['automovel'],
          districts: ['braga'],
          termsVersion: '2026-12-03',
          termsCurrentVersion: '2026-12-03',
        ),
      );
      expect(find.text(MediatorPublicCopy.entryView), findsNothing);
    });

    for (final size in const [
      Size(320, 800),
      Size(390, 844),
      Size(768, 1024),
      Size(1280, 900),
    ]) {
      testWidgets(
        'sem erros de layout a ${size.width.toInt()} com texto a 1.3',
        (tester) async {
          await _pumpHome(tester, settings: _on, size: size, textScale: 1.3);
          expect(tester.takeException(), isNull);
          expect(find.text(MediatorPublicCopy.entryView), findsOneWidget);
          expect(find.text(MediatorPublicCopy.entryOpen(4)), findsOneWidget);
        },
      );
    }
  });

  group('sino: "Novo pedido público"', () {
    testWidgets('desktop: a folha lateral mostra só o título e abre o resumo '
        '(marca como lida)', (tester) async {
      final h = await _pumpHome(
        tester,
        settings: _on,
        notes: [_publicNote('n1')],
      );
      await tester.tap(find.byType(NotificationBell));
      await tester.pumpAndSettle();
      expect(
        find.text('Novo pedido público: Automóvel, Braga'),
        findsOneWidget,
      );
      await tester.tap(find.text('Novo pedido público: Automóvel, Braga'));
      await tester.pumpAndSettle();
      expect(find.text('RESUMO pr-7'), findsOneWidget);
      expect(h.location(tester), AppRoutes.mediatorPublicRequest('pr-7'));
      expect(h.notes.readCalls, ['n1']);
    });

    testWidgets('telemóvel: ecrã das notificações e abrir leva ao resumo', (
      tester,
    ) async {
      final h = await _pumpHome(
        tester,
        settings: _on,
        notes: [_publicNote('n1')],
        size: const Size(390, 844),
      );
      await tester.tap(find.byType(NotificationBell));
      await tester.pumpAndSettle();
      expect(h.location(tester), AppRoutes.mediatorNotifications);
      await tester.tap(find.text('Novo pedido público: Automóvel, Braga'));
      await tester.pumpAndSettle();
      expect(h.location(tester), AppRoutes.mediatorPublicRequest('pr-7'));
    });

    testWidgets('sem objeto: abre a lista dos pedidos públicos', (
      tester,
    ) async {
      final h = await _pumpHome(
        tester,
        settings: _on,
        notes: [_publicNote('n2', objectId: null)],
      );
      await tester.tap(find.byType(NotificationBell));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Novo pedido público: Automóvel, Braga'));
      await tester.pumpAndSettle();
      expect(h.location(tester), AppRoutes.mediatorPublicRequests);
      expect(find.text('LISTA PÚBLICA'), findsOneWidget);
    });
  });
}
