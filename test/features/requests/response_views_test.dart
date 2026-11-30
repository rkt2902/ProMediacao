// Tarefa 2 da 003: URL assinada de 60 s ("A preparar…", "A ligação
// expirou" + "Abrir de novo"), leitura das respostas (mediador) e progresso
// em "Os meus pedidos".
import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:promediacao/app/connectivity.dart';
import 'package:promediacao/features/requests/application/file_open_controller.dart';
import 'package:promediacao/features/requests/application/my_requests_controller.dart';
import 'package:promediacao/features/requests/application/requests_load.dart';
import 'package:promediacao/features/requests/application/responses_view_controller.dart';
import 'package:promediacao/features/requests/domain/file_storage.dart';
import 'package:promediacao/features/requests/domain/request_models.dart';
import 'package:promediacao/features/requests/domain/response_models.dart';

import 'fake_requests_repository.dart';
import 'fake_responses_repository.dart';

final _file = ResponseFile(
  linkId: 'l1',
  fileId: 'f1',
  name: 'Condições particulares Fidelidade 2025.pdf',
  mimeType: FileMime.pdf,
  sizeBytes: 2516582,
  addedAt: DateTime.utc(2026, 11, 28),
  fromArchive: false,
  storagePath: 'u/a.pdf',
  sent: true,
);

void main() {
  group('abrir ficheiro (URL de 60 s)', () {
    test('a preparar → pronta → expirada; "Abrir de novo" pede outra', () {
      fakeAsync((async) {
        final start = DateTime.utc(2026, 11, 30, 10);
        DateTime now() => start.add(async.elapsed);
        final urls = FakeSignedFileUrls(now);
        final connectivity = AppConnectivity();
        final c = FileOpenController(urls, connectivity, now: now);
        var notified = 0;
        c.addListener(() => notified++);

        SignedFileUrl? first;
        c.open(_file).then((u) => first = u);
        expect(c.phaseOf('l1'), FileOpenPhase.preparing);
        async.flushMicrotasks();
        expect(c.phaseOf('l1'), FileOpenPhase.ready);
        expect(c.urlFor('l1'), same(first));

        final before = notified;
        async.elapse(const Duration(seconds: 60));
        expect(notified, greaterThan(before));
        expect(c.phaseOf('l1'), FileOpenPhase.expired);
        expect(c.urlFor('l1'), isNull);

        c.open(_file);
        async.flushMicrotasks();
        expect(urls.signed, ['u/a.pdf', 'u/a.pdf']);
        expect(c.urlFor('l1')!.url, isNot(first!.url));
        c.dispose();
        connectivity.dispose();
      });
    });

    test('falha: "Não foi possível preparar o ficheiro"', () async {
      final urls = FakeSignedFileUrls(DateTime.now)
        ..failNext = const ResponseFailure(ResponseFailureKind.unknown);
      final connectivity = AppConnectivity();
      addTearDown(connectivity.dispose);
      final c = FileOpenController(urls, connectivity);
      addTearDown(c.dispose);
      expect(await c.open(_file), isNull);
      expect(c.phaseOf('l1'), FileOpenPhase.failed);
    });

    test('removido pelo cliente: não pede URL', () async {
      final urls = FakeSignedFileUrls(DateTime.now);
      final connectivity = AppConnectivity();
      addTearDown(connectivity.dispose);
      final c = FileOpenController(urls, connectivity);
      addTearDown(c.dispose);
      final removed = ResponseFile(
        linkId: 'l2',
        fileId: 'f2',
        addedAt: DateTime.utc(2026, 11, 28),
        fromArchive: false,
        sent: true,
        removedAt: DateTime.utc(2026, 11, 29),
      );
      expect(await c.open(removed), isNull);
      expect(urls.signed, isEmpty);
    });

    test(
      'mediador sem a função sign-file-url: recusa sem tocar no Storage',
      () async {
        const urls = UnavailableFileUrls(
          ResponseFailure(ResponseFailureKind.unknown),
        );
        final connectivity = AppConnectivity();
        addTearDown(connectivity.dispose);
        final c = FileOpenController(urls, connectivity);
        addTearDown(c.dispose);
        expect(await c.open(_file), isNull);
        expect(c.phaseOf('l1'), FileOpenPhase.failed);
      },
    );
  });

  group('respostas em leitura (mediador)', () {
    test('etapa 1: progresso sem respostas ("Ainda sem respostas")', () async {
      final repo = FakeResponsesRepository(rows: const []);
      final connectivity = AppConnectivity();
      addTearDown(connectivity.dispose);
      final c = ResponsesViewController(
        repo,
        connectivity,
        requestId: FakeResponsesRepository.requestId,
      );
      addTearDown(c.dispose);
      await c.start();
      expect(c.load, RequestsLoad.ready);
      expect(c.isEmpty, isTrue);
      expect(c.progress?.requiredCount, 3);
    });

    test('sem rede: erro e offline', () async {
      final repo = FakeResponsesRepository();
      repo.failNext['progress'] = const ResponseFailure(
        ResponseFailureKind.network,
      );
      final connectivity = AppConnectivity();
      addTearDown(connectivity.dispose);
      final c = ResponsesViewController(
        repo,
        connectivity,
        requestId: FakeResponsesRepository.requestId,
      );
      addTearDown(c.dispose);
      await c.start();
      expect(c.load, RequestsLoad.error);
      expect(connectivity.online, isFalse);
    });
  });

  group('Os meus pedidos: progresso por página', () {
    MyRequest mine(String id) => MyRequest(
      id: id,
      typeCode: 'automovel',
      typeName: 'Automóvel',
      officeId: 'o1',
      officeName: 'Ribeira Seguros',
      stage: RequestStage.created,
      origin: RequestOrigin.mediador,
      allowPolicyConditions: false,
      createdAt: DateTime.utc(2026, 11, 27),
      documentCount: 2,
      dataCount: 1,
      accessWithdrawn: false,
    );

    test('lê o progresso dos pedidos da página', () async {
      final requests = FakeRequestsRepository()
        ..mine.add(mine(FakeResponsesRepository.requestId));
      final responses = FakeResponsesRepository(
        progressRow: FakeResponsesRepository.sampleProgress(answered: 1),
      );
      final connectivity = AppConnectivity();
      addTearDown(connectivity.dispose);
      final c = MyRequestsController(
        requests,
        connectivity,
        responses: responses,
      );
      addTearDown(c.dispose);
      await c.start();
      final p = c.progressFor(FakeResponsesRepository.requestId);
      expect(p?.answeredCount, 1);
      expect(p?.missingCount, 2);
    });

    test('falhar o progresso não impede a lista', () async {
      final requests = FakeRequestsRepository()..mine.add(mine('r1'));
      final responses = FakeResponsesRepository();
      responses.failNext['progress'] = const ResponseFailure(
        ResponseFailureKind.unknown,
      );
      final connectivity = AppConnectivity();
      addTearDown(connectivity.dispose);
      final c = MyRequestsController(
        requests,
        connectivity,
        responses: responses,
      );
      addTearDown(c.dispose);
      await c.start();
      expect(c.load, RequestsLoad.ready);
      expect(c.items, hasLength(1));
      expect(c.progressFor('r1'), isNull);
    });
  });
}
