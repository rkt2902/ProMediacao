import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:promediacao/app/app_scope.dart';
import 'package:promediacao/app/connectivity.dart';
import 'package:promediacao/app/routes.dart';
import 'package:promediacao/core/design/app_theme.dart';
import 'package:promediacao/features/auth/application/session_controller.dart';
import 'package:promediacao/features/auth/data/password_prompt_store.dart';
import 'package:promediacao/features/extraction/extraction.dart';
import 'package:promediacao/features/mediator/application/reading_session.dart';
import 'package:promediacao/features/mediator/domain/form_models.dart';
import 'package:promediacao/features/requests/data/file_bytes_loader.dart';
import 'package:promediacao/features/requests/domain/request_models.dart';
import 'package:promediacao/features/requests/domain/response_models.dart';

import '../../auth/auth_test_helpers.dart';
import '../../notifications/fake_notifications_repository.dart';
import '../../requests/fake_extraction_engine.dart';
import '../../requests/fake_public_requests_repository.dart';
import '../../requests/fake_requests_repository.dart';
import '../../requests/fake_responses_repository.dart';
import '../application/fake_review_repositories.dart';
import '../request_test_helpers.dart';
import '../../requests/fake_offers_repository.dart';

/// PNG de 1x1 (para o recorte e a página inteira).
final Uint8List tinyPng = Uint8List.fromList(const [
  0x89,
  0x50,
  0x4E,
  0x47,
  0x0D,
  0x0A,
  0x1A,
  0x0A,
  0x00,
  0x00,
  0x00,
  0x0D,
  0x49,
  0x48,
  0x44,
  0x52,
  0x00,
  0x00,
  0x00,
  0x01,
  0x00,
  0x00,
  0x00,
  0x01,
  0x08,
  0x06,
  0x00,
  0x00,
  0x00,
  0x1F,
  0x15,
  0xC4,
  0x89,
  0x00,
  0x00,
  0x00,
  0x0D,
  0x49,
  0x44,
  0x41,
  0x54,
  0x78,
  0x9C,
  0x63,
  0xF8,
  0xCF,
  0xC0,
  0xF0,
  0x1F,
  0x00,
  0x05,
  0x00,
  0x01,
  0xFF,
  0x89,
  0x99,
  0x3D,
  0x1D,
  0x00,
  0x00,
  0x00,
  0x00,
  0x49,
  0x45,
  0x4E,
  0x44,
  0xAE,
  0x42,
  0x60,
  0x82,
]);

class _Loader implements FileBytesLoader {
  @override
  Future<Uint8List> load(String fileId) async => tinyPng;
}

const rid = 'r1';

ResponseFile sheetFile(
  String id,
  String name, {
  String mime = FileMime.jpeg,
  String? checkKind,
}) => ResponseFile(
  linkId: 'l-$id',
  fileId: id,
  name: name,
  mimeType: mime,
  sizeBytes: 1000000,
  addedAt: DateTime.utc(2026, 11, 29, 10, 51),
  fromArchive: false,
  storagePath: 'u/$id',
  sent: true,
  checkKind: checkKind,
  checkedAt: checkKind == null ? null : DateTime.utc(2026, 11, 29, 10, 53),
);

/// Tudo o que os ecrãs da 004a usam, em memória.
class SheetEnv {
  SheetEnv({RequestStage stage = RequestStage.documentsSent}) {
    requests.details[rid] = sampleDetail(
      stage: stage,
      documentsSentAt: DateTime.utc(2026, 11, 29, 11, 5),
    );
    responses = FakeResponsesRepository(
      rows: [
        ResponseRow(
          kind: ResponseRowKind.item,
          requestItemId: 'a',
          position: 1,
          itemKind: ItemKind.document,
          label: 'Cartão de Cidadão',
          state: ItemResponseState.answered,
          files: [
            sheetFile('f-cc', 'CC verso.jpg'),
            sheetFile('f-cc2', 'CC frente.jpg'),
          ],
        ),
        ResponseRow(
          kind: ResponseRowKind.item,
          requestItemId: 'c',
          position: 3,
          itemKind: ItemKind.document,
          label: 'Fotografias do veículo',
          state: ItemResponseState.answered,
          files: [sheetFile('f-foto', 'Traseira.jpg', checkKind: 'desfocada')],
        ),
        const ResponseRow(
          kind: ResponseRowKind.item,
          requestItemId: 'b',
          position: 2,
          itemKind: ItemKind.data,
          label: 'Morada',
          state: ItemResponseState.answered,
          textValue: 'Rua de Santa Catarina, 312',
          files: [],
        ),
      ],
      progressRow: RequestProgress(
        requestId: rid,
        stage: stage,
        itemCount: 3,
        requiredCount: 3,
        answeredCount: 3,
        covered: false,
        documentsSentAt: DateTime.utc(2026, 11, 29, 11, 5),
        fileCount: 3,
        byteCount: 3000000,
      ),
    );
    review = FakeReviewRepository([
      reviewRow('a', 1, label: 'Cartão de Cidadão'),
      reviewRow('b', 2, label: 'Morada', kind: ItemKind.data),
      reviewRow('c', 3, label: 'Fotografias do veículo'),
    ]);
    form = FakeFormRepository(
      fields: [
        formField(
          'tomador.nome_completo',
          label: 'Nome completo',
          required: true,
          value: 'Maria do Carmo Figueiredo',
          origin: FieldOrigin.documento,
          method: SourceMethod.ocrMrz,
          fileId: 'f-cc',
          docType: 'cc_verso',
          position: 101,
        ),
        formField(
          'tomador.nif',
          label: 'NIF',
          required: true,
          validator: 'nif',
          position: 104,
          candidates: [
            const FormCandidate(
              id: 'cand-nif',
              value: '213456780',
              origin: FieldOrigin.documento,
              isValid: false,
              sourceFileId: 'f-cc',
              sourceDocType: 'cc_verso',
              page: 1,
              box: FieldBox(0.1, 0.1, 0.4, 0.1),
            ),
          ],
        ),
        formField(
          'tomador.data_nascimento',
          label: 'Data de nascimento',
          required: true,
          validator: 'date',
          position: 105,
          inConflict: true,
          candidates: [
            const FormCandidate(
              id: 'cand-a',
              value: '14/03/1958',
              origin: FieldOrigin.documento,
              isValid: true,
              sourceFileId: 'f-cc',
              sourceDocType: 'cc_verso',
              page: 1,
              box: FieldBox(0.1, 0.8, 0.5, 0.1),
            ),
            const FormCandidate(
              id: 'cand-b',
              value: '14/08/1958',
              origin: FieldOrigin.documento,
              isValid: true,
              sourceFileId: 'f-cc2',
              sourceDocType: 'cc_frente',
              page: 1,
              box: FieldBox(0.3, 0.3, 0.3, 0.1),
            ),
          ],
        ),
        formField(
          'tomador.morada',
          label: 'Morada',
          required: true,
          value: 'Rua de Santa Catarina, 312',
          origin: FieldOrigin.cliente,
          method: SourceMethod.client,
          position: 106,
        ),
        formField(
          'tomador.email',
          label: 'Email',
          value: 'maria@exemplo.pt',
          origin: FieldOrigin.mediador,
          status: FieldStatus.confirmado,
          position: 111,
        ),
        formField(
          'seguro.data_inicio_pretendida',
          label: 'Data de início pretendida',
          block: FormBlock.seguro,
          required: true,
          validator: 'date',
          position: 201,
        ),
        formField(
          'apolice.premio',
          label: 'Prémio da apólice atual',
          block: FormBlock.seguro,
          validator: 'euro',
          position: 215,
        ),
      ],
      statusRow: const FormStatus(
        stage: 2,
        itemsTotal: 3,
        itemsAccepted: 0,
        requiredTotal: 4,
        requiredConfirmed: 0,
        readUnconfirmed: 1,
        conflicts: 1,
        unresolvedCount: 3,
      ),
    );
    engine.readings['f-cc'] = DocumentReading(
      result: ReadingResult(
        docType: 'cc_verso',
        status: ReadingStatus.lido,
        method: ReadMethod.ocrMrz,
        fields: const [
          ExtractedField(
            key: 'tomador.nome_completo',
            value: 'Maria do Carmo Figueiredo',
            method: ReadMethod.ocrMrz,
          ),
        ],
      ),
      kind: FileKind.image,
    );
  }

  final requests = FakeRequestsRepository();
  late FakeResponsesRepository responses;
  late FakeReviewRepository review;
  late FakeFormRepository form;
  final rules = FakeInsurerRulesRepository();
  final profile = FakeMediatorProfileRepository();
  final engine = FakeExtractionEngine();
  final urls = FakeSignedFileUrls(DateTime.now);
}

class SheetHarness {
  SheetHarness(this.services, this.env, this.router);

  final AppServices services;
  final SheetEnv env;
  final GoRouter router;

  AppConnectivity get connectivity => services.connectivity;

  String get location =>
      router.routerDelegate.currentConfiguration.last.matchedLocation;
}

/// Monta [page] com os serviços da 004a em memória.
Future<SheetHarness> pumpSheet(
  WidgetTester tester,
  Widget page,
  SheetEnv env, {
  Size size = const Size(1280, 800),
  double textScale = 1.0,
  bool settle = true,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final auth = FakeAuthRepository(session: mediatorSession);
  final connectivity = AppConnectivity(probe: auth.isReachable);
  // A sessão já iniciada: senão o `AppServices` descarta o `readingHub` ao
  // ver "outra pessoa" a entrar.
  final session = SessionController(auth, prompts: MemoryPasswordPromptStore());
  await session.start();
  final services = AppServices(
    auth: auth,
    session: session,
    prompts: MemoryPasswordPromptStore(),
    connectivity: connectivity,
    requests: env.requests,
    responses: env.responses,
    notifications: FakeNotificationsRepository(),
    mediatorFileUrls: env.urls,
    review: env.review,
    form: env.form,
    insurerRules: env.rules,
    mediatorProfile: env.profile,
    officePublicRequests: FakePublicRequestsRepository(),
    officeOffers: FakeOffersRepository(),
    readingHub: ReadingHub(
      (id) => ReadingSession(
        requestId: id,
        requests: env.requests,
        responses: env.responses,
        form: env.form,
        rules: env.rules,
        loader: _Loader(),
        engine: env.engine,
        connectivity: connectivity,
      ),
      grace: Duration.zero,
    ),
  );
  GoRoute marker(String path, String text) =>
      GoRoute(path: path, builder: (_, _) => Text(text));
  final router = GoRouter(
    initialLocation: '/teste',
    routes: [
      GoRoute(path: '/teste', builder: (_, _) => page),
      marker(AppRoutes.mediator, 'LISTA DE CLIENTES'),
      marker(AppRoutes.mediatorNotifications, 'NOTIFICAÇÕES'),
      marker(AppRoutes.mediatorClientPattern, 'FICHA DO CLIENTE'),
      marker(AppRoutes.mediatorRequestPattern, 'PEDIDO'),
      marker(AppRoutes.mediatorFormPattern, 'FICHA'),
      marker(AppRoutes.mediatorFinalReviewPattern, 'REVISÃO FINAL'),
      marker(AppRoutes.mediatorFormDocumentPattern, 'DOCUMENTO'),
      marker(AppRoutes.mediatorReadingRules, 'REGRAS'),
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
  return SheetHarness(services, env, router);
}
