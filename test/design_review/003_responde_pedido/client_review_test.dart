@Tags(['design-review'])
library;

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:promediacao/app/app_scope.dart';
import 'package:promediacao/app/connectivity.dart';
import 'package:promediacao/core/widgets/widgets.dart';
import 'package:promediacao/features/client_requests/presentation/respond_copy.dart';
import 'package:promediacao/features/requests/application/file_preparation.dart';
import 'package:promediacao/features/requests/domain/request_models.dart';
import 'package:promediacao/features/requests/domain/response_models.dart';

import '../../features/client_requests/client_requests_test_helpers.dart';
import '../../features/client_requests/fake_document_picker.dart';
import '../../features/consent/consent_test_helpers.dart';
import '../../features/notifications/fake_notifications_repository.dart';
import '../../features/requests/fake_requests_repository.dart';
import '../../features/requests/fake_responses_repository.dart';
import 'review_helpers.dart';

// --- Os meus pedidos ------------------------------------------------------

MyRequest _mine(
  String id,
  String code,
  String name,
  String office,
  DateTime at, {
  int docs = 4,
  int data = 2,
  RequestStage stage = RequestStage.created,
  DateTime? withdrawnAt,
}) => MyRequest(
  id: id,
  typeCode: code,
  typeName: name,
  officeId: 'o-${office.hashCode}',
  officeName: office,
  stage: stage,
  origin: RequestOrigin.mediador,
  allowPolicyConditions: false,
  createdAt: at,
  documentCount: docs,
  dataCount: data,
  accessWithdrawn: withdrawnAt != null,
  accessWithdrawnAt: withdrawnAt,
);

const _vale = 'Gabinete de Mediação de Seguros Vale do Sousa & Filhos, Lda.';

List<MyRequest> _mine003() => [
  _mine(
    'r-auto',
    'automovel',
    'Automóvel',
    'Ribeira Seguros',
    DateTime.utc(2026, 11, 27, 10, 14),
  ),
  _mine(
    'r-saude',
    'saude',
    'Saúde',
    _vale,
    DateTime.utc(2026, 11, 25, 9, 30),
    docs: 1,
    data: 3,
  ),
  _mine(
    'r-vida',
    'vida',
    'Vida',
    'Ribeira Seguros',
    DateTime.utc(2026, 11, 27, 10, 14),
    docs: 1,
    data: 4,
    stage: RequestStage.documentsSent,
  ),
  _mine(
    'r-mh',
    'multirriscos_habitacao',
    'Multirriscos Habitação',
    'Seguros Lima & Viana (exemplo)',
    DateTime.utc(2026, 11, 20, 16, 40),
    docs: 2,
    data: 6,
    withdrawnAt: DateTime.utc(2026, 11, 26, 15, 2),
  ),
];

RequestProgress _p(String id, int answered, int count, {DateTime? sentAt}) =>
    RequestProgress(
      requestId: id,
      stage: sentAt == null ? RequestStage.created : RequestStage.documentsSent,
      documentsSentAt: sentAt,
      itemCount: count,
      requiredCount: count,
      answeredCount: answered,
      covered: false,
    );

MultiProgressResponses _listResponses() => MultiProgressResponses({
  'r-auto': _p('r-auto', 3, 6),
  'r-saude': _p('r-saude', 0, 4),
  'r-vida': _p('r-vida', 5, 5, sentAt: DateTime.utc(2026, 11, 28, 18, 20)),
});

FakeConsentRepository _consent() => FakeConsentRepository(
  grants: [
    activeGrant(),
    activeGrant(id: 'g-vale', office: _vale),
    withdrawnGrant(),
  ],
);

FakeNotificationsRepository _notes() =>
    FakeNotificationsRepository([notification('n1'), notification('n2')]);

// --- Responder ------------------------------------------------------------

const _route = '/cliente/pedidos/r-auto';

FakeRequestsRepository _requests({
  RequestStage stage = RequestStage.created,
  bool withdrawn = false,
}) => FakeRequestsRepository()
  ..mine.addAll(_mine003())
  ..details['r-auto'] = automovelDetail(stage: stage, withdrawn: withdrawn);

FakeResponsesRepository _responses(String stage) => FakeResponsesRepository(
  rows: automovelRows(stage),
  progressRow: automovelProgress(stage),
  suggestions: stage == 'inicio' ? [ccSuggestion()] : const [],
);

bool _isDesktop(Size s) => s.width > 1100;

Future<AppServices> _pump(
  WidgetTester tester,
  Size size, {
  double scale = 1.0,
  String location = _route,
  FakeRequestsRepository? requests,
  FakeResponsesRepository? responses,
  FakeDocumentPicker? picker,
  FakeFileStorage? storage,
  FakeImageCodec? codec,
  AppConnectivity? connectivity,
  FakeConsentRepository? consent,
  bool settle = true,
}) async {
  await loadReviewFonts();
  if (scale != 1.0) setTextScale(tester, scale);
  // Desktop: sem câmara, com zona de largar (como no navegador do PC).
  if (_isDesktop(size)) {
    debugDefaultTargetPlatformOverride = TargetPlatform.macOS;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
  }
  return pumpClient(
    tester,
    requests: requests ?? _requests(),
    notifications: _notes(),
    consent: consent ?? _consent(),
    size: size,
    location: location,
    responses: responses ?? _responses('meio'),
    picker: picker,
    storage: storage,
    preparer: codec == null ? null : FilePreparer(codec: codec),
    connectivity: connectivity,
    settle: settle,
  );
}

/// Põe [text] no topo da janela (como as âncoras dos renders).
Future<void> _scrollTo(WidgetTester tester, Finder f) async {
  await tester.ensureVisible(f.first);
  await tester.pumpAndSettle();
  Scrollable.ensureVisible(tester.element(f.first));
  await tester.pumpAndSettle();
}

Finder _inItem(String id, String text) => find.descendant(
  of: find.byKey(ValueKey('item-$id')),
  matching: find.text(text),
);

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 6; i++) {
    await tester.pump(const Duration(milliseconds: 300));
  }
}

/// "A meio": 3 de 6, IMG_2041.jpg a enviar (45%) e IMG_2042.HEIC a reduzir
/// nas fotografias.
Future<(HeldStorage, FakeImageCodec)> _pumpUploads(
  WidgetTester tester,
  Size size, {
  double scale = 1.0,
}) async {
  final storage = HeldStorage();
  final codec = FakeImageCodec();
  final picker = FakeDocumentPicker()
    ..next = [PickedDocument.bytes('IMG_2041.jpg', jpegBytes())];
  await loadReviewFonts();
  if (scale != 1.0) setTextScale(tester, scale);
  if (_isDesktop(size)) {
    debugDefaultTargetPlatformOverride = TargetPlatform.macOS;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
  }
  await pumpClient(
    tester,
    requests: _requests(),
    notifications: _notes(),
    consent: _consent(),
    size: size,
    location: _route,
    responses: _responses('meio'),
    storage: storage,
    preparer: FilePreparer(codec: codec),
    picker: picker,
  );
  final choose = _inItem('i6', RespondCopy.chooseFile);
  await tester.ensureVisible(choose.first);
  await tester.pump();
  await tester.tap(choose.first);
  await _settle(tester);
  codec.gate = Completer<void>();
  picker.next = [
    PickedDocument(
      name: 'IMG_2042.HEIC',
      length: () async => 5347737,
      read: () async => heicBytes(),
    ),
  ];
  final again = _inItem('i6', RespondCopy.chooseFile);
  await tester.ensureVisible(again.first);
  await tester.pump();
  await tester.tap(again.first);
  await _settle(tester);
  await scrollToTop(tester);
  return (storage, codec);
}

void main() {
  // --- Os meus pedidos ----------------------------------------------------
  for (final v in mainVariants.entries) {
    testWidgets('meus-pedidos-${v.key}', (tester) async {
      await _pump(
        tester,
        v.value.$1,
        scale: v.value.$2,
        location: '/cliente',
        responses: _listResponses(),
      );
      await shoot(tester, 'meus-pedidos-${v.key}');
    }, skip: skipReview);
  }

  for (final k in ['telemovel', 'desktop']) {
    testWidgets('meus-pedidos-completo-$k', (tester) async {
      await _pump(
        tester,
        reviewSizes[k]!,
        location: '/cliente',
        responses: _listResponses(),
      );
      await growToFullPage(tester);
      await shoot(tester, 'meus-pedidos-completo-$k');
    }, skip: skipReview);
  }

  // Pedido de acesso pendente por cima do título (tarefa 7, P1b).
  for (final k in ['telemovel', 'desktop']) {
    testWidgets('meus-pedidos-acesso-pendente-$k', (tester) async {
      await _pump(
        tester,
        reviewSizes[k]!,
        location: '/cliente',
        responses: _listResponses(),
        consent: FakeConsentRepository(
          grants: [
            pendingGrant(),
            activeGrant(id: 'g-vale', office: _vale),
          ],
        ),
      );
      await shoot(tester, 'meus-pedidos-acesso-pendente-$k');
    }, skip: skipReview);
  }

  // --- Responder: a meio (com uploads) -----------------------------------
  for (final v in mainVariants.entries) {
    testWidgets('responder-${v.key}', (tester) async {
      final (storage, codec) = await _pumpUploads(
        tester,
        v.value.$1,
        scale: v.value.$2,
      );
      await _scrollTo(tester, find.text(RespondCopy.asked));
      await shoot(tester, 'responder-${v.key}');
      codec.gate!.complete();
      storage.gate.complete();
      await _settle(tester);
    }, skip: skipReview);

    testWidgets('responder-topo-${v.key}', (tester) async {
      await _pump(tester, v.value.$1, scale: v.value.$2);
      await shoot(tester, 'responder-topo-${v.key}');
    }, skip: skipReview);
  }

  for (final k in ['telemovel', 'desktop']) {
    testWidgets('responder-completo-$k', (tester) async {
      final (storage, codec) = await _pumpUploads(tester, reviewSizes[k]!);
      await growToFullPage(tester);
      await shoot(tester, 'responder-completo-$k');
      codec.gate!.complete();
      storage.gate.complete();
      await _settle(tester);
    }, skip: skipReview);
  }

  // --- Outros estados ------------------------------------------------------
  for (final e in reviewSizes.entries) {
    testWidgets('responder-inicio-${e.key}', (tester) async {
      await _pump(tester, e.value, responses: _responses('inicio'));
      await _scrollTo(tester, find.text(RespondCopy.asked));
      await shoot(tester, 'responder-inicio-${e.key}');
    }, skip: skipReview);

    testWidgets('responder-enviado-${e.key}', (tester) async {
      await _pump(
        tester,
        e.value,
        requests: _requests(stage: RequestStage.documentsSent),
        responses: _responses('enviado'),
      );
      await shoot(tester, 'responder-enviado-${e.key}');
    }, skip: skipReview);
  }

  for (final k in ['telemovel', 'desktop']) {
    testWidgets('responder-condicoes-$k', (tester) async {
      await _pump(tester, reviewSizes[k]!, responses: _responses('condicoes'));
      await _scrollTo(tester, find.text(RespondCopy.asked));
      await shoot(tester, 'responder-condicoes-$k');
    }, skip: skipReview);

    testWidgets('responder-confirmar-$k', (tester) async {
      await _pump(tester, reviewSizes[k]!, responses: _responses('tudo'));
      final send = find.widgetWithText(PrimaryButton, RespondCopy.send);
      await tester.tap(send.first);
      await tester.pumpAndSettle();
      await shoot(tester, 'responder-confirmar-$k');
    }, skip: skipReview);

    testWidgets('responder-tudo-$k', (tester) async {
      await _pump(tester, reviewSizes[k]!, responses: _responses('tudo'));
      await shoot(tester, 'responder-tudo-$k');
    }, skip: skipReview);

    testWidgets('responder-acesso-retirado-$k', (tester) async {
      await _pump(
        tester,
        reviewSizes[k]!,
        requests: _requests(withdrawn: true),
      );
      await shoot(tester, 'responder-acesso-retirado-$k');
    }, skip: skipReview);

    testWidgets('responder-a-carregar-$k', (tester) async {
      final repo = _requests()..gate = Completer<void>();
      await _pump(tester, reviewSizes[k]!, requests: repo, settle: false);
      // Depois da passagem da porta de sessão (fade `base`): só o skeleton,
      // sem as duas páginas sobrepostas.
      await tester.pump(const Duration(milliseconds: 600));
      await shoot(tester, 'responder-a-carregar-$k');
      repo.gate!.complete();
      await tester.pumpAndSettle();
    }, skip: skipReview);
  }

  for (final e in {
    'telemovel': reviewSizes['telemovel']!,
    'desktop': reviewSizes['desktop']!,
    '320': smallSize,
  }.entries) {
    testWidgets('responder-sugestao-${e.key}', (tester) async {
      await _pump(tester, e.value, responses: _responses('inicio'));
      await _scrollTo(tester, find.byKey(const ValueKey('item-i1')));
      await shoot(tester, 'responder-sugestao-${e.key}');
    }, skip: skipReview);

    testWidgets('responder-ficheiros-${e.key}', (tester) async {
      final (storage, codec) = await _pumpUploads(tester, e.value);
      await _scrollTo(tester, find.byKey(const ValueKey('item-i3')));
      await shoot(tester, 'responder-ficheiros-${e.key}');
      codec.gate!.complete();
      storage.gate.complete();
      await _settle(tester);
    }, skip: skipReview);
  }

  testWidgets('responder-enviado-completo-desktop', (tester) async {
    await _pump(
      tester,
      reviewSizes['desktop']!,
      requests: _requests(stage: RequestStage.documentsSent),
      responses: _responses('enviado'),
    );
    await growToFullPage(tester);
    await shoot(tester, 'responder-enviado-completo-desktop');
  }, skip: skipReview);

  testWidgets('responder-enviado-completo-telemovel', (tester) async {
    await _pump(
      tester,
      reviewSizes['telemovel']!,
      requests: _requests(stage: RequestStage.documentsSent),
      responses: _responses('enviado'),
    );
    await growToFullPage(tester);
    await shoot(tester, 'responder-enviado-completo-telemovel');
  }, skip: skipReview);

  // Erros: formato recusado na carta e falha de rede no DUA.
  testWidgets('responder-erros-telemovel', (tester) async {
    final picker = FakeDocumentPicker();
    final storage = FakeFileStorage();
    final services = await _pump(
      tester,
      reviewSizes['telemovel']!,
      responses: _responses('inicio'),
      picker: picker,
      storage: storage,
    );
    picker.next = [
      PickedDocument.bytes('notas.txt', Uint8List.fromList([1, 2])),
    ];
    var f = _inItem('i3', RespondCopy.chooseFile);
    await tester.ensureVisible(f.first);
    await tester.pump();
    await tester.tap(f.first);
    await tester.pumpAndSettle();
    storage.failNextUpload = const ResponseFailure(ResponseFailureKind.network);
    picker.next = [PickedDocument.bytes('IMG_2043.jpg', jpegBytes())];
    f = _inItem('i4', RespondCopy.chooseFile);
    await tester.ensureVisible(f.first);
    await tester.pump();
    await tester.tap(f.first);
    await tester.pumpAndSettle();
    services.connectivity.reportReachable();
    await tester.pumpAndSettle();
    await _scrollTo(tester, find.textContaining('notas.txt'));
    await shoot(tester, 'responder-erros-telemovel');
  }, skip: skipReview);

  testWidgets('responder-offline-telemovel', (tester) async {
    final connectivity = AppConnectivity();
    await _pump(tester, reviewSizes['telemovel']!, connectivity: connectivity);
    connectivity.reportNetworkFailure();
    await tester.pumpAndSettle();
    await shoot(tester, 'responder-offline-telemovel');
  }, skip: skipReview);

  // Motion: "Remover" a meio da saída (ExitingList dentro da caixa).
  for (final (name, link, ms) in [
    ('responder-remover-um-0-telemovel', 'l-dua2', 0),
    ('responder-remover-um-100-telemovel', 'l-dua2', 100),
    ('responder-remover-ultimo-0-telemovel', 'l-carta', 0),
    ('responder-remover-ultimo-100-telemovel', 'l-carta', 100),
  ]) {
    testWidgets(name, (tester) async {
      await _pump(
        tester,
        reviewSizes['telemovel']!,
        responses: _responses('tudo'),
      );
      final row = find.byKey(ValueKey(link)).first;
      final remove = find.descendant(
        of: row,
        matching: find.text(RespondCopy.remove),
      );
      await growToFullPage(tester);
      await tester.tap(remove.first);
      await tester.pump();
      await tester.pump(Duration(milliseconds: ms));
      await shoot(tester, name);
      await tester.pumpAndSettle();
    }, skip: skipReview);
  }
}
