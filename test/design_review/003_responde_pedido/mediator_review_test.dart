@Tags(['design-review'])
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:promediacao/core/widgets/widgets.dart';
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
import '../../features/mediator/request_test_helpers.dart';
import '../../features/notifications/fake_notifications_repository.dart';
import '../../features/requests/fake_requests_repository.dart';
import '../../features/requests/fake_responses_repository.dart';
import 'review_helpers.dart';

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
