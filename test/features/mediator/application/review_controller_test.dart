// Tarefa 3 da 004a: revisão por item (Aceitar, Voltar a rever, Pedir de
// novo, Aceitar tudo, Pedir de novo ao cliente) e etapas 2 → 3 → 4.
import 'package:flutter_test/flutter_test.dart';
import 'package:promediacao/app/connectivity.dart';
import 'package:promediacao/features/mediator/application/review_controller.dart';
import 'package:promediacao/features/mediator/domain/form_models.dart';
import 'package:promediacao/features/mediator/domain/review_failure.dart';
import 'package:promediacao/features/mediator/domain/review_models.dart';
import 'package:promediacao/features/requests/domain/request_models.dart';

import '../../requests/fake_requests_repository.dart';
import '../../requests/fake_responses_repository.dart';
import 'fake_review_repositories.dart';

const _rid = FakeResponsesRepository.requestId;

RequestDetail _detail(RequestStage stage) => RequestDetail(
  id: _rid,
  clientId: 'c-maria',
  clientName: 'Maria do Carmo Figueiredo',
  officeId: 'o1',
  officeName: 'Ribeira Seguros',
  typeCode: 'automovel',
  typeName: 'Automóvel',
  origin: RequestOrigin.mediador,
  stage: stage,
  allowPolicyConditions: false,
  createdAt: DateTime.utc(2026, 11, 27),
  accessWithdrawn: false,
  items: const [],
);

class _Env {
  _Env({RequestStage stage = RequestStage.documentsSent}) {
    requests.details[_rid] = _detail(stage);
    review = FakeReviewRepository([
      reviewRow('i-cc', 1),
      reviewRow('i-carta', 2),
      reviewRow('i-dua', 3, answered: false),
      reviewRow('i-cond', 4, covered: true),
    ], onStage: (s) => requests.details[_rid] = _detail(s));
    c = ReviewController(
      requestId: _rid,
      requests: requests,
      responses: responses,
      review: review,
      form: form,
      connectivity: connectivity,
    );
  }

  final requests = FakeRequestsRepository();
  final responses = FakeResponsesRepository();
  late final FakeReviewRepository review;
  final form = FakeFormRepository(
    statusRow: const FormStatus(stage: 2, requiredTotal: 12),
  );
  final connectivity = AppConnectivity();
  late final ReviewController c;

  void dispose() {
    c.dispose();
    connectivity.dispose();
  }
}

void main() {
  late _Env env;

  tearDown(() => env.dispose());

  test('carga: itens, contagens e ação principal desativada', () async {
    env = _Env();
    await env.c.start();
    expect(env.c.load, ReviewLoad.ready);
    expect(env.c.reviewableCount, 3);
    expect(env.c.toReviewCount, 3);
    expect(env.c.acceptableIds, ['i-cc', 'i-carta']);
    final p = env.c.primary;
    expect(p.kind, ReviewPrimaryKind.startReview);
    expect(p.enabled, isFalse);
    expect(p.count, 3);
    expect(env.c.canRequestAgain, isTrue);
    expect(env.c.formStatus?.requiredTotal, 12);
  });

  test('Aceitar e Voltar a rever (só com a resposta do servidor)', () async {
    env = _Env();
    await env.c.start();
    expect(await env.c.accept('i-cc'), isNull);
    expect(env.c.items.first.status, ReviewStatus.aceite);
    expect(env.c.acceptedCount, 1);
    expect(await env.c.undo('i-cc'), isNull);
    expect(env.c.items.first.status, ReviewStatus.porRever);
    expect(
      env.review.calls,
      containsAll(['reviewItem:aceitar', 'reviewItem:voltar_a_rever']),
    );
  });

  test('Pedir de novo: motivo obrigatório e até 500 caracteres', () async {
    env = _Env();
    await env.c.start();
    final blank = await env.c.requestAgain('i-cc', '   ');
    expect(blank?.kind, ReviewFailureKind.noteRequired);
    expect(env.c.failureOf('i-cc')?.kind, ReviewFailureKind.noteRequired);
    final long = await env.c.requestAgain('i-cc', 'x' * 501);
    expect(long?.kind, ReviewFailureKind.noteTooLong);
    expect(env.review.count('reviewItem:pedir_de_novo'), 0);

    expect(await env.c.requestAgain('i-cc', 'Falta o verso.'), isNull);
    expect(env.c.items.first.reopenPending, isTrue);
    expect(env.c.failureOf('i-cc'), isNull);
    final p = env.c.primary;
    expect(p.kind, ReviewPrimaryKind.sendReopen);
    expect(p.count, 1);

    expect(await env.c.cancelRequest('i-cc'), isNull);
    expect(env.c.reopenPendingCount, 0);
  });

  test('Pedir de novo ao cliente: envia n; review_changed recarrega', () async {
    env = _Env();
    await env.c.start();
    await env.c.requestAgain('i-cc', 'Falta o verso.');
    // Outro mediador pediu de novo outro item entretanto.
    env.review.items = [
      for (final i in env.review.items)
        i.requestItemId == 'i-carta'
            ? reviewRow(
                'i-carta',
                2,
                status: ReviewStatus.pedidoDeNovo,
                note: 'Foto ilegível',
              )
            : i,
    ];
    final f = await env.c.sendReopen();
    expect(f?.kind, ReviewFailureKind.reviewChanged);
    expect(f?.count, 2);
    expect(env.c.reopenPendingCount, 2);

    expect(await env.c.sendReopen(), isNull);
    expect(env.review.lastExpected, 2);
    expect(env.c.notice?.kind, ReviewNoticeKind.reopenSent);
    expect(env.c.notice?.count, 2);
    expect(env.c.items.where((i) => i.awaitingClient), hasLength(2));
  });

  test('Aceitar tudo: só os por rever com resposta (1.5)', () async {
    env = _Env();
    await env.c.start();
    expect(await env.c.acceptAll(), isNull);
    expect(env.review.lastAccepted, ['i-cc', 'i-carta']);
    expect(env.c.toReviewCount, 1);
  });

  test('2 → 3: com itens por rever, recusa com a contagem', () async {
    env = _Env();
    await env.c.start();
    final f = await env.c.startReview();
    expect(f?.kind, ReviewFailureKind.itemsPending);
    expect(f?.count, 3);
  });

  test('2 → 3 e 3 → 4 com exportação', () async {
    env = _Env();
    env.review.items = [
      reviewRow('i-cc', 1, status: ReviewStatus.aceite),
      reviewRow('i-cond', 2, covered: true),
    ];
    await env.c.start();
    expect(env.c.primary.enabled, isTrue);
    expect(await env.c.startReview(), isNull);
    expect(env.c.stage, RequestStage.inReview);
    expect(env.c.notice?.kind, ReviewNoticeKind.movedToReview);
    expect(env.c.primary.kind, ReviewPrimaryKind.openForm);
    expect(env.c.canMarkSent, isFalse);
    expect(env.c.canRequestAgain, isFalse);

    env.form.exportRows = [
      ExportRow(
        id: 'e1',
        format: ExportFormat.pdf,
        exportedAt: DateTime.utc(2026, 12, 1, 15, 42),
        unresolvedCount: 0,
      ),
    ];
    await env.c.refresh();
    expect(env.c.lastExport?.id, 'e1');
    expect(env.c.primary.kind, ReviewPrimaryKind.markSent);
    expect(await env.c.markSentToInsurers(), isNull);
    expect(env.c.stage, RequestStage.sentToInsurers);
    expect(env.c.readOnly, isTrue);
    expect(env.c.primary.kind, ReviewPrimaryKind.none);
    expect(env.c.canDecide, isFalse);
  });

  test(
    'etapa mudou noutro mediador (6.6): aviso e a vista recarrega',
    () async {
      env = _Env();
      env.review.items = [reviewRow('i-cc', 1, status: ReviewStatus.aceite)];
      await env.c.start();
      env.review.failNext['startReview'] = const ReviewFailure(
        ReviewFailureKind.stageChanged,
        stage: 3,
      );
      env.requests.details[_rid] = _detail(RequestStage.inReview);
      final f = await env.c.startReview();
      expect(f?.kind, ReviewFailureKind.stageChanged);
      expect(env.c.notice?.kind, ReviewNoticeKind.stageChanged);
      expect(env.c.stage, RequestStage.inReview);
      env.c.clearNotice();
      expect(env.c.notice, isNull);
    },
  );

  test('3 → 4 sem exportação: export_required', () async {
    env = _Env(stage: RequestStage.inReview);
    await env.c.start();
    env.review.failNext['markSent'] = const ReviewFailure(
      ReviewFailureKind.exportRequired,
    );
    final f = await env.c.markSentToInsurers();
    expect(f?.kind, ReviewFailureKind.exportRequired);
    expect(env.c.actionFailure?.kind, ReviewFailureKind.exportRequired);
  });

  test('sem ligação: decisões desativadas, nada é pedido', () async {
    env = _Env();
    await env.c.start();
    env.connectivity.reportNetworkFailure();
    expect(env.c.canDecide, isFalse);
    expect((await env.c.accept('i-cc'))?.kind, ReviewFailureKind.network);
    expect(env.review.count('reviewItem:aceitar'), 0);
    expect(env.c.primary.enabled, isFalse);
  });

  test('falha de rede numa decisão: nada muda e a ligação cai', () async {
    env = _Env();
    await env.c.start();
    env.review.failNext['reviewItem:aceitar'] = const ReviewFailure(
      ReviewFailureKind.network,
    );
    final f = await env.c.accept('i-cc');
    expect(f?.kind, ReviewFailureKind.network);
    expect(env.c.items.first.status, ReviewStatus.porRever);
    expect(env.connectivity.online, isFalse);
  });

  test('sem acesso: pedido inexistente ou concessão retirada', () async {
    env = _Env();
    env.requests.details.clear();
    await env.c.start();
    expect(env.c.load, ReviewLoad.noAccess);

    env.dispose();
    env = _Env();
    await env.c.start();
    env.review.failNext['reviewItem:aceitar'] = const ReviewFailure(
      ReviewFailureKind.requestNotFound,
    );
    await env.c.accept('i-cc');
    expect(env.c.load, ReviewLoad.noAccess);
  });

  test('etapa 1: sem revisão nem ficha (1.4)', () async {
    env = _Env(stage: RequestStage.created);
    await env.c.start();
    expect(env.c.hasReview, isFalse);
    expect(env.c.items, isEmpty);
    expect(env.review.count('review'), 0);
    expect(env.c.primary.kind, ReviewPrimaryKind.none);
  });
}
