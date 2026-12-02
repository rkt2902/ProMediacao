@Tags(['design-review'])
library;

import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:promediacao/app/app_scope.dart';
import 'package:promediacao/app/connectivity.dart';
import 'package:promediacao/app/routes.dart';
import 'package:promediacao/core/design/app_theme.dart';
import 'package:promediacao/core/widgets/widgets.dart';
import 'package:promediacao/features/auth/data/password_prompt_store.dart';
import 'package:promediacao/features/mediator/application/reading_session.dart';
import 'package:promediacao/features/mediator/domain/form_models.dart';
import 'package:promediacao/features/requests/data/file_bytes_loader.dart';
import 'package:promediacao/features/requests/data/fake_request_email_sender.dart';
import 'package:promediacao/features/requests/domain/file_storage.dart';
import 'package:promediacao/features/mediator/data/file_url_opener.dart';
import 'package:promediacao/features/mediator/presentation/mediator_home_page.dart';
import 'package:promediacao/features/mediator/presentation/mediator_request_page.dart';
import 'package:promediacao/features/mediator/presentation/new_request_page.dart';
import 'package:promediacao/features/notifications/domain/notification_models.dart';
import 'package:promediacao/features/notifications/presentation/mediator_notifications_page.dart';
import 'package:promediacao/features/requests/domain/request_models.dart';
import 'package:promediacao/features/requests/domain/response_models.dart';

import '../../features/mediator/mediator_screens_test.dart'
    show FakeMediatorRepository, fixtures;
import '../../features/auth/auth_test_helpers.dart';
import '../../features/mediator/application/fake_review_repositories.dart';
import '../../features/mediator/request_test_helpers.dart' hide pumpPage;
import '../../features/requests/fake_extraction_engine.dart';
import '../../features/notifications/fake_notifications_repository.dart';
import '../../features/requests/fake_requests_repository.dart';
import '../../features/requests/fake_responses_repository.dart';
import 'review_helpers.dart';

class _NoBytes implements FileBytesLoader {
  @override
  Future<Uint8List> load(String fileId) async => Uint8List(0);
}

/// O `pumpPage` dos testes do mediador com os serviços que os ecrãs ganharam
/// na 004a (revisão, ficha, leitura, telefone e regras), em memória. Sem
/// isto o `AppServices` vai ao Supabase e o golden sai com o ecrã de erro.
Future<void> pumpPage(
  WidgetTester tester,
  Widget page, {
  FakeRequestsRepository? repo,
  FakeResponsesRepository? responses,
  FakeNotificationsRepository? notifications,
  SignedFileUrls? fileUrls,
  Size size = const Size(1280, 800),
  double textScale = 1.0,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final requests = repo ?? FakeRequestsRepository();
  final answers = responses ?? FakeResponsesRepository();
  final auth = FakeAuthRepository(session: mediatorSession);
  final connectivity = AppConnectivity(probe: auth.isReachable);
  final form = FakeFormRepository(
    statusRow: const FormStatus(stage: 2, itemsTotal: 6, requiredTotal: 12),
  );
  final rules = FakeInsurerRulesRepository();
  final services = AppServices(
    auth: auth,
    prompts: MemoryPasswordPromptStore(),
    connectivity: connectivity,
    requests: requests,
    requestEmail: FakeRequestEmailSender(recipientEmail: null),
    responses: answers,
    notifications: notifications ?? FakeNotificationsRepository(),
    mediatorFileUrls: fileUrls ?? FakeSignedFileUrls(DateTime.now),
    review: FakeReviewRepository([
      for (final r in answers.rows)
        if (r.requestItemId != null)
          reviewRow(
            r.requestItemId!,
            r.position,
            label: r.label,
            kind: r.itemKind ?? ItemKind.document,
          ),
    ]),
    form: form,
    insurerRules: rules,
    mediatorProfile: FakeMediatorProfileRepository(),
    readingHub: ReadingHub(
      (id) => ReadingSession(
        requestId: id,
        requests: requests,
        responses: answers,
        form: form,
        rules: rules,
        loader: _NoBytes(),
        engine: FakeExtractionEngine(),
        connectivity: connectivity,
      ),
      grace: Duration.zero,
    ),
  );
  await services.session.start();
  final router = GoRouter(
    initialLocation: '/teste',
    routes: [
      GoRoute(path: '/teste', builder: (_, _) => page),
      GoRoute(path: AppRoutes.mediator, builder: (_, _) => const Text('')),
      GoRoute(
        path: AppRoutes.mediatorNotifications,
        builder: (_, _) => const Text(''),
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
  await tester.pumpAndSettle();
  addTearDown(() async {
    await tester.pumpWidget(const SizedBox.shrink());
    services.dispose();
  });
}

class _Opener implements FileUrlOpener {
  @override
  FileUrlTarget prepare({required bool download}) => _Target();
}

class _Target implements FileUrlTarget {
  @override
  void go(Uri url) {}

  @override
  void cancel() {}
}

/// Linhas do pedido enviado, com os ficheiros vistos pelo mediador
/// (só os enviados) e, se [removed], as fotos de trás apagadas pelo cliente.
List<ResponseRow> _sentRows({bool removed = false}) => [
  for (final r in automovelRows('enviado'))
    if (removed && r.requestItemId == 'i4')
      ResponseRow(
        kind: r.kind,
        requestItemId: r.requestItemId,
        position: r.position,
        itemKind: r.itemKind,
        label: r.label,
        state: ItemResponseState.removedByClient,
        files: [
          file(
            'l-dua1',
            '',
            size: 0,
            sent: true,
            removedAt: DateTime.utc(2026, 11, 30, 9, 12),
          ),
        ],
      )
    else
      r,
];

Future<void> _pumpRequest(
  WidgetTester tester,
  Size size, {
  double scale = 1.0,
  RequestStage stage = RequestStage.documentsSent,
  bool removed = false,
  String progress = 'enviado',
}) async {
  await loadReviewFonts();
  final requests = FakeRequestsRepository()
    ..details['r-auto'] = automovelDetail(stage: stage);
  final sent = stage == RequestStage.documentsSent;
  await pumpPage(
    tester,
    MediatorRequestPage(
      clientId: 'c-maria',
      requestId: 'r-auto',
      opener: _Opener(),
    ),
    repo: requests,
    responses: FakeResponsesRepository(
      rows: sent ? _sentRows(removed: removed) : const [],
      progressRow: automovelProgress(progress),
    ),
    fileUrls: FakeSignedFileUrls(DateTime.now),
    size: size,
    textScale: scale,
  );
}

AppNotification _n(
  String id,
  String who,
  String type,
  DateTime at, {
  bool read = false,
}) => AppNotification(
  id: id,
  kind: 'pedido_enviado',
  title: '$who enviou o pedido de $type',
  isRead: read,
  createdAt: at,
  objectType: AppNotification.objectRequest,
  objectId: 'r-auto',
);

FakeNotificationsRepository _notes() => FakeNotificationsRepository([
  _n(
    'n1',
    'Maria do Carmo Figueiredo',
    'Automóvel',
    DateTime.utc(2026, 11, 29, 11, 5),
  ),
  _n(
    'n2',
    'Rui Teixeira Lopes',
    'Vida',
    DateTime.utc(2026, 11, 28, 18, 20),
    read: true,
  ),
  _n(
    'n3',
    'Construções Vale Verde, Lda.',
    'Acidentes de Trabalho (prémio variável)',
    DateTime.utc(2026, 11, 27, 9, 2),
    read: true,
  ),
]);

DateTime _now() => DateTime(2026, 11, 30, 10, 15);

void main() {
  for (final v in mainVariants.entries) {
    testWidgets('mediador-pedido-enviado-${v.key}', (tester) async {
      await _pumpRequest(tester, v.value.$1, scale: v.value.$2);
      await shoot(tester, 'mediador-pedido-enviado-${v.key}');
    }, skip: skipReview);
  }

  for (final k in ['telemovel', 'desktop']) {
    testWidgets('mediador-pedido-enviado-completo-$k', (tester) async {
      await _pumpRequest(tester, reviewSizes[k]!, removed: true);
      await growToFullPage(tester);
      await shoot(tester, 'mediador-pedido-enviado-completo-$k');
    }, skip: skipReview);

    testWidgets('mediador-por-enviar-$k', (tester) async {
      await _pumpRequest(
        tester,
        reviewSizes[k]!,
        stage: RequestStage.created,
        progress: 'meio',
      );
      await shoot(tester, 'mediador-por-enviar-$k');
    }, skip: skipReview);

    testWidgets('mediador-sem-respostas-$k', (tester) async {
      await _pumpRequest(
        tester,
        reviewSizes[k]!,
        stage: RequestStage.created,
        progress: 'inicio',
      );
      await shoot(tester, 'mediador-sem-respostas-$k');
    }, skip: skipReview);
  }

  // Sino na linha da conta do mediador (Clientes) e o painel aberto.
  for (final v in {
    'desktop': (reviewSizes['desktop']!, 1.0),
    'tablet': (reviewSizes['tablet']!, 1.0),
    'telemovel': (reviewSizes['telemovel']!, 1.0),
    '320': (smallSize, 1.0),
    'telemovel-1.3': (reviewSizes['telemovel']!, 1.3),
  }.entries) {
    testWidgets('mediador-sino-${v.key}', (tester) async {
      await loadReviewFonts();
      await pumpPage(
        tester,
        MediatorHomePage(
          repository: FakeMediatorRepository(_now, fixtures()),
          now: _now,
        ),
        notifications: _notes(),
        size: v.value.$1,
        textScale: v.value.$2,
      );
      await shoot(tester, 'mediador-sino-${v.key}');
    }, skip: skipReview);
  }

  for (final k in ['tablet', 'desktop']) {
    testWidgets('mediador-notificacoes-$k', (tester) async {
      await loadReviewFonts();
      await pumpPage(
        tester,
        MediatorHomePage(
          repository: FakeMediatorRepository(_now, fixtures()),
          now: _now,
        ),
        notifications: _notes(),
        size: reviewSizes[k]!,
      );
      await tester.tap(find.byType(NotificationBell));
      await tester.pumpAndSettle();
      await shoot(tester, 'mediador-notificacoes-$k');
    }, skip: skipReview);
  }

  testWidgets('mediador-notificacoes-telemovel', (tester) async {
    await loadReviewFonts();
    await pumpPage(
      tester,
      const MediatorNotificationsPage(),
      notifications: _notes(),
      size: reviewSizes['telemovel']!,
    );
    await shoot(tester, 'mediador-notificacoes-telemovel');
  }, skip: skipReview);

  // Pendente M9 da 002: saída de um item do Novo pedido (ExitingList), com
  // a página inteira para o scroll não a esconder.
  for (final ms in [80, 160]) {
    testWidgets('novo-pedido-tirar-$ms-desktop', (tester) async {
      await loadReviewFonts();
      await pumpPage(
        tester,
        const NewRequestPage(clientId: 'c-maria', fromClientFile: true),
        repo: newRequestRepo(),
        size: reviewSizes['desktop']!,
      );
      final type = find.byKey(const ValueKey('tipo-automovel'));
      await tester.ensureVisible(type);
      await tester.pumpAndSettle();
      await tester.tap(type);
      await tester.pumpAndSettle();
      await growToFullPage(tester);
      await tester.tap(
        find.bySemanticsLabel(
          'Tirar Coberturas pretendidas do pedido de Automóvel',
        ),
      );
      await tester.pump();
      await tester.pump(Duration(milliseconds: ms));
      await shoot(tester, 'novo-pedido-tirar-$ms-desktop');
      await tester.pumpAndSettle();
    }, skip: skipReview);
  }
}
