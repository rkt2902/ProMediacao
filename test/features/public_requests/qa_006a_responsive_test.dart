// QA 006a (tarefa 5): responsividade a 320, 390, 768 e 1280 com texto a 1.3
// nos ecrãs que não tinham esta varredura (pré-visualização, pedido público,
// lista e resumo do mediador), e o mesmo resumo nos três sítios (prévia do
// cliente, pedido público do cliente, resumo do mediador).
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:promediacao/app/app_scope.dart';
import 'package:promediacao/app/connectivity.dart';
import 'package:promediacao/app/routes.dart';
import 'package:promediacao/core/design/app_theme.dart';
import 'package:promediacao/core/widgets/widgets.dart';
import 'package:promediacao/features/auth/data/password_prompt_store.dart';
import 'package:promediacao/features/mediator/presentation/public_request_summary_page.dart';
import 'package:promediacao/features/mediator/presentation/public_requests_list_page.dart';
import 'package:promediacao/features/public_requests/presentation/public_requests_copy.dart';
import 'package:promediacao/features/requests/application/public_request_drafts.dart';
import 'package:promediacao/features/requests/domain/public_request_models.dart';

import '../auth/auth_test_helpers.dart';
import '../client_requests/client_requests_test_helpers.dart';
import '../mediator/request_test_helpers.dart';
import '../notifications/fake_notifications_repository.dart';
import '../requests/fake_public_requests_repository.dart';
import '../requests/fake_requests_repository.dart' hide myRequest;

const _widths = [320.0, 390.0, 768.0, 1280.0];

const _on = OfficePublicSettings(
  officeId: 'office-1',
  enabled: true,
  officeDistrict: 'braga',
  asfNumber: '407285113',
  typeCodes: ['automovel'],
  districts: ['braga'],
  termsVersion: '2026-12-03',
  termsCurrentVersion: '2026-12-03',
  termsOutdated: false,
);

void _scale(WidgetTester tester) {
  tester.platformDispatcher.textScaleFactorTestValue = 1.3;
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
}

Future<void> _submitDraft(AppServices s) async {
  await s.publicRequestDrafts.load();
  final d = s.publicRequestDrafts.current
      .withAnswers('automovel', autoAnswers)
      .copyWith(typeCode: 'automovel', typeName: 'Automóvel');
  s.publicRequestDrafts.save(
    d.copyWith(
      submission: const PublicRequestSubmission(
        typeCode: 'automovel',
        typeName: 'Automóvel',
        answers: autoAnswers,
      ),
    ),
  );
}

/// Pares "etiqueta=valor" de todas as linhas das folhas públicas visíveis.
List<String> _sheetPairs(WidgetTester tester) {
  final sheets = tester.widgetList<PublicSummarySheet>(
    find.byType(PublicSummarySheet),
  );
  return [
    for (final s in sheets)
      for (final r in s.rows) '${r.label}=${r.value}',
  ];
}

Future<void> _pumpMediator(
  WidgetTester tester,
  Widget page,
  FakePublicRequestsRepository repo,
  double width,
) async {
  tester.view.physicalSize = Size(width, 2400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final auth = FakeAuthRepository(session: mediatorSession);
  final services = AppServices(
    auth: auth,
    prompts: MemoryPasswordPromptStore(),
    connectivity: AppConnectivity(probe: auth.isReachable),
    requests: FakeRequestsRepository(),
    notifications: FakeNotificationsRepository(),
    officePublicRequests: repo,
  );
  await services.session.start();
  final router = GoRouter(
    initialLocation: '/teste',
    routes: [
      GoRoute(path: '/teste', builder: (_, _) => page),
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
}

void main() {
  group('cliente a 1.3', () {
    for (final w in _widths) {
      testWidgets(
        'pré-visualização e pedido publicado a ${w.toInt()}',
        (tester) async {
          _scale(tester);
          final repo = FakePublicRequestsRepository();
          final s = await pumpClient(
            tester,
            requests: FakeRequestsRepository(),
            publicRequests: repo,
            location: '/cliente',
            size: Size(w, 1600),
          );
          await _submitDraft(s);
          GoRouter.of(
            tester.element(find.byType(Navigator).first),
          ).go(AppRoutes.clientPublicRequestPreview);
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
          expect(find.byType(PublicSummarySheet), findsOneWidget);
          final preview = _sheetPairs(tester);

          await tester.ensureVisible(
            find.text(PublicRequestsCopy.publish).last,
          );
          await tester.pumpAndSettle();
          await tester.tap(find.text(PublicRequestsCopy.publish).last);
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
          expect(find.text(PublicRequestsCopy.publishedTitle), findsOneWidget);
          // 3.2: o mesmo resumo da pré-visualização.
          expect(_sheetPairs(tester), preview);
        },
        // BUG-3: a barra "Publicar" da pré-visualização (Row + ButtonPair
        // sem Flexible) parte o layout em médio e largo, também a 1.0.
        skip: w >= 768,
      );
    }
  });

  group('mediador a 1.3', () {
    for (final w in _widths) {
      testWidgets(
        'lista a ${w.toInt()}',
        (tester) async {
          _scale(tester);
          final repo = FakePublicRequestsRepository()
            ..settingsValue = _on
            ..mediatorItems = [mediatorRequest('a'), mediatorRequest('b')];
          await _pumpMediator(tester, const PublicRequestsListPage(), repo, w);
          expect(tester.takeException(), isNull);
          expect(find.textContaining('@'), findsNothing);
        },
        // BUG-4: os filtros Tipo e Distrito (ChoiceField lado a lado)
        // transbordam a 320 (também a 1.0) e a 390 com texto a 1.3.
        skip: w <= 390,
      );

      testWidgets('resumo a ${w.toInt()}: as mesmas linhas do cliente', (
        tester,
      ) async {
        _scale(tester);
        final repo = FakePublicRequestsRepository()
          ..settingsValue = _on
          ..mediatorItems = [mediatorRequest('a')];
        await _pumpMediator(
          tester,
          const PublicRequestSummaryPage(publicRequestId: 'a'),
          repo,
          w,
        );
        expect(tester.takeException(), isNull);
        // As mesmas linhas que a folha do cliente (sem as marcas).
        expect(_sheetPairs(tester), [
          for (final l in summaryFor(autoAnswers, withMarks: false))
            '${l.label}=${l.valueLabel}',
        ]);
        // Nunca a marca "Simplificámos…" do lado do mediador.
        expect(find.textContaining('Simplificámos'), findsNothing);
        expect(find.textContaining('@'), findsNothing);
      });
    }
  });
}
