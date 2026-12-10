import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:promediacao/features/auth/application/session_controller.dart';
import 'package:promediacao/features/mediator/application/reading_session.dart';
import 'package:promediacao/features/requests/data/file_bytes_loader.dart';
import 'dart:typed_data';
import 'package:go_router/go_router.dart';
import 'package:promediacao/app/app_scope.dart';
import 'package:promediacao/app/connectivity.dart';
import 'package:promediacao/app/routes.dart';
import 'package:promediacao/core/design/app_theme.dart';
import 'package:promediacao/core/widgets/widgets.dart';
import 'package:promediacao/features/auth/data/password_prompt_store.dart';
import 'package:promediacao/features/mediator/presentation/mediator_request_page.dart';
import 'package:promediacao/features/mediator/presentation/offer_form_page.dart';
import 'package:promediacao/features/mediator/presentation/public_blocks_view.dart';
import 'package:promediacao/features/mediator/presentation/public_request_summary_page.dart';
import 'package:promediacao/features/mediator/presentation/public_requests_list_page.dart';
import 'package:promediacao/features/requests/domain/public_request_models.dart';

import '../auth/auth_test_helpers.dart';
import '../notifications/fake_notifications_repository.dart';
import '../requests/fake_extraction_engine.dart';
import 'application/fake_review_repositories.dart';
import '../requests/fake_offers_repository.dart';
import '../requests/fake_public_requests_repository.dart';
import '../requests/fake_requests_repository.dart';
import '../requests/fake_responses_repository.dart';
import 'request_test_helpers.dart';

/// Os quatro tamanhos dos testes da 006b (320, 390, 768, 1280).
const offersSizes = <String, Size>{
  '320': Size(320, 900),
  '390': Size(390, 900),
  '768': Size(768, 1000),
  '1280': Size(1280, 1000),
};

class _NoBytes implements FileBytesLoader {
  @override
  Future<Uint8List> load(String fileId) async => Uint8List(0);
}

class OffersHarness {
  OffersHarness(this.services, this.offers, this.publicRepo, this.router);

  final AppServices services;
  final FakeOffersRepository offers;
  final FakePublicRequestsRepository publicRepo;
  final GoRouter router;

  AppConnectivity get connectivity => services.connectivity;

  String get location =>
      router.routerDelegate.currentConfiguration.last.matchedLocation;
}

/// Pedido público de teste, aberto nos tipos e distritos do escritório.
FakePublicRequestsRepository publicRepoWith(
  List<MediatorPublicRequest> items,
) => FakePublicRequestsRepository()
  ..settingsValue = const OfficePublicSettings(
    officeId: 'office-1',
    enabled: true,
    officeDistrict: 'porto',
    asfNumber: '407285113',
    typeCodes: ['automovel'],
    districts: ['braga'],
    termsVersion: '2026-12-03',
    termsCurrentVersion: '2026-12-03',
    termsOutdated: false,
  )
  ..mediatorItems = items;

/// Router com as rotas reais do mediador da 006b: resumo, "Dar oferta"
/// (filha do resumo), lista, bloqueados e o pedido do mediador.
Future<OffersHarness> pumpOffers(
  WidgetTester tester, {
  String initial = '/mediador/pedidos-publicos/pr1',
  Size size = const Size(1280, 1000),
  double textScale = 1.0,
  FakeOffersRepository? offers,
  FakePublicRequestsRepository? publicRepo,
  FakeRequestsRepository? requests,
  FakeNotificationsRepository? notifications,
  bool accountFakes = false,
  Widget Function(BuildContext)? home,
  bool settle = true,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final fakeOffers = offers ?? FakeOffersRepository();
  final fakePublic = publicRepo ?? publicRepoWith([mediatorRequest('pr1')]);
  final auth = FakeAuthRepository(session: mediatorSession);
  final connectivity = AppConnectivity(probe: auth.isReachable);
  // A sessão já iniciada: senão o `AppServices` descarta o `readingHub`.
  final session = SessionController(auth, prompts: MemoryPasswordPromptStore());
  await session.start();
  final fakeRequests = requests ?? FakeRequestsRepository();
  final fakeResponses = FakeResponsesRepository();
  final fakeForm = FakeFormRepository();
  final fakeRules = FakeInsurerRulesRepository();
  final services = AppServices(
    auth: auth,
    session: session,
    prompts: MemoryPasswordPromptStore(),
    connectivity: connectivity,
    requests: fakeRequests,
    responses: fakeResponses,
    // O pedido nas etapas 2 a 4 abre a revisão da 004a.
    mediatorFileUrls: FakeSignedFileUrls(DateTime.now),
    review: FakeReviewRepository([]),
    form: fakeForm,
    readingHub: ReadingHub(
      (id) => ReadingSession(
        requestId: id,
        requests: fakeRequests,
        responses: fakeResponses,
        form: fakeForm,
        rules: fakeRules,
        loader: _NoBytes(),
        engine: FakeExtractionEngine(),
        connectivity: connectivity,
      ),
      grace: Duration.zero,
    ),
    notifications: notifications ?? FakeNotificationsRepository(),
    officePublicRequests: fakePublic,
    officeOffers: fakeOffers,
    mediatorProfile: accountFakes ? FakeMediatorProfileRepository() : null,
    insurerRules: accountFakes ? fakeRules : null,
  );
  await services.session.start();
  final router = GoRouter(
    initialLocation: initial,
    routes: [
      GoRoute(
        path: AppRoutes.mediator,
        builder: (c, _) => home?.call(c) ?? const Text('LISTA DE CLIENTES'),
      ),
      GoRoute(
        path: AppRoutes.mediatorNotifications,
        builder: (_, _) => const Text('NOTIFICAÇÕES'),
      ),
      GoRoute(
        path: AppRoutes.mediatorPublicRequests,
        builder: (_, s) => PublicRequestsListPage(
          scrollToMyOffers:
              s.uri.queryParameters[AppRoutes.sectionParam] ==
              AppRoutes.myOffersSection,
        ),
      ),
      GoRoute(
        path: AppRoutes.mediatorPublicRequestPattern,
        builder: (_, s) => PublicRequestSummaryPage(
          publicRequestId: s.pathParameters['publicRequestId']!,
        ),
        routes: [
          GoRoute(
            path: 'dar-oferta',
            builder: (_, s) => OfferFormPage(
              publicRequestId: s.pathParameters['publicRequestId']!,
            ),
          ),
        ],
      ),
      GoRoute(
        path: AppRoutes.mediatorPublicBlocks,
        builder: (_, _) => const PublicBlocksView(asPage: true),
      ),
      GoRoute(
        path: AppRoutes.mediatorClientPattern,
        builder: (_, s) => Text('FICHA ${s.pathParameters['clientId']}'),
        routes: [
          GoRoute(
            path: 'pedidos/:requestId',
            builder: (_, s) => MediatorRequestPage(
              clientId: s.pathParameters['clientId']!,
              requestId: s.pathParameters['requestId']!,
            ),
          ),
        ],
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
        builder: (context, c) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.linear(textScale)),
          child: c!,
        ),
      ),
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
  return OffersHarness(services, fakeOffers, fakePublic, router);
}

/// Abre o campo de escolha pelo rótulo e escolhe a opção.
Future<void> pickChoice(
  WidgetTester tester,
  String label,
  String option,
) async {
  final field = find.byWidgetPredicate(
    (w) => w is ChoiceField && w.label == label,
  );
  await tester.ensureVisible(field);
  await tester.pumpAndSettle();
  final open = find.descendant(
    of: field,
    matching: find.byWidgetPredicate(
      (w) => w is Text && (w.data == 'Escolher' || w.data == 'Alterar'),
    ),
  );
  await tester.tap(open.first);
  await tester.pumpAndSettle();
  await tester.tap(find.text(option).last);
  await tester.pumpAndSettle();
}

/// Escreve no campo de texto com este rótulo.
Future<void> typeInField(WidgetTester tester, String label, String text) async {
  final field = find.byWidgetPredicate(
    (w) => w is LabeledField && w.label == label,
  );
  await tester.ensureVisible(field);
  await tester.pumpAndSettle();
  await tester.enterText(
    find.descendant(of: field, matching: find.byType(EditableText)),
    text,
  );
  await tester.pump();
}

/// Texto que contém [s], ignorando os espaços não separáveis das datas.
Finder findTextNorm(String s) => find.byWidgetPredicate(
  (w) => w is Text && (w.data ?? '').replaceAll(' ', ' ').contains(s),
);
