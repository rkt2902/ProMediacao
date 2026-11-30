// Tarefa 2 da 003: máquina de estados por ficheiro, Dados com gravação
// automática e fila offline, remover, usar do arquivo, apagar do dossiê e
// envio. "Carregado" e "Enviado" só com a resposta do servidor.
import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:promediacao/app/connectivity.dart';
import 'package:promediacao/features/requests/application/answer_draft.dart';
import 'package:promediacao/features/requests/application/file_preparation.dart';
import 'package:promediacao/features/requests/application/file_upload.dart';
import 'package:promediacao/features/requests/application/respond_controller.dart';
import 'package:promediacao/features/requests/domain/request_models.dart';
import 'package:promediacao/features/requests/domain/response_models.dart';

import 'fake_requests_repository.dart';
import 'fake_responses_repository.dart';

const _uid = '0f6a2c1e-aaaa-4bbb-8ccc-ddddeeeeffff';
const _rid = FakeResponsesRepository.requestId;
const _cc = FakeResponsesRepository.itemCc;
const _morada = FakeResponsesRepository.itemMorada;

RequestDetail _detail({bool withdrawn = false}) => RequestDetail(
  id: _rid,
  clientId: 'c-maria',
  clientName: 'Maria do Carmo Figueiredo',
  officeId: 'o1',
  officeName: 'Ribeira Seguros',
  typeCode: 'automovel',
  typeName: 'Automóvel',
  origin: RequestOrigin.mediador,
  stage: RequestStage.created,
  allowPolicyConditions: false,
  createdAt: DateTime.utc(2026, 11, 27),
  accessWithdrawn: withdrawn,
  items: const [],
);

class _Env {
  _Env({bool withdrawn = false}) {
    requests.details[_rid] = _detail(withdrawn: withdrawn);
    controller = RespondController(
      requests: requests,
      responses: responses,
      storage: storage,
      preparer: FilePreparer(codec: codec),
      connectivity: connectivity,
      userId: _uid,
      requestId: _rid,
      autosaveDelay: const Duration(milliseconds: 20),
    );
  }

  final requests = FakeRequestsRepository();
  final responses = FakeResponsesRepository();
  final storage = FakeFileStorage();
  final codec = FakeImageCodec();
  final connectivity = AppConnectivity();
  late final RespondController controller;

  Future<void> start() => controller.start();

  void dispose() {
    controller.dispose();
    connectivity.dispose();
  }
}

PickedDocument _photo([String name = 'IMG_2041.jpg']) =>
    PickedDocument.bytes(name, jpegBytes());

/// Deixa correr as microtarefas (os passos assíncronos do fake).
Future<void> _settle() => Future<void>.delayed(Duration.zero);

void main() {
  late _Env env;

  tearDown(() => env.dispose());

  group('carga', () {
    test(
      'lê pedido, respostas, progresso e limpa objetos por apagar',
      () async {
        env = _Env();
        env.responses.pending = ['$_uid/velho.jpg'];
        await env.start();
        await _settle();
        final c = env.controller;
        expect(c.load, RespondLoad.ready);
        expect(c.rows, hasLength(3));
        expect(c.missingCount, 3);
        expect(c.canEdit, isTrue);
        expect(c.canSubmit, isFalse);
        expect(env.storage.removals, [
          ['$_uid/velho.jpg'],
        ]);
      },
    );

    test('pedido que não é seu: "Pedido não encontrado"', () async {
      env = _Env();
      env.requests.details.clear();
      await env.start();
      expect(env.controller.load, RespondLoad.notFound);
    });

    test('acesso retirado: só estados, sem controlos (1.4)', () async {
      env = _Env(withdrawn: true);
      await env.start();
      expect(env.controller.canEdit, isFalse);
      expect(env.controller.addFiles(_cc, [_photo()]), isEmpty);
    });
  });

  group('upload por ficheiro (2.10)', () {
    test('a reduzir → a enviar → a registar → carregado', () async {
      env = _Env();
      await env.start();
      final c = env.controller;
      env.codec.gate = Completer<void>();
      final uploadGate = env.storage.uploadGate = Completer<void>();
      final attachGate = env.responses.gates['attachNewFile'] =
          Completer<void>();
      final t = c.addFiles(_cc, [_photo()]).single;
      await _settle();
      expect(t.phase, UploadPhase.preparing);
      expect(t.originalSize, isNotNull);
      expect(c.hasActiveUploads, isTrue);

      env.codec.gate!.complete();
      env.codec.gate = null;
      await _settle();
      await _settle();
      expect(t.phase, UploadPhase.uploading);
      expect(t.objectPath, startsWith('$_uid/'));
      expect(t.objectPath, endsWith('.jpg'));

      uploadGate.complete();
      await _settle();
      await _settle();
      expect(t.phase, UploadPhase.attaching);
      // Ainda não é "Carregado": falta a resposta do servidor.
      expect(c.rowFor(_cc)!.files, isEmpty);

      attachGate.complete();
      await _settle();
      await _settle();
      await _settle();
      expect(t.phase, UploadPhase.done);
      expect(c.tasksFor(_cc), isEmpty);
      expect(c.rowFor(_cc)!.files.single.name, 'IMG_2041.jpg');
      expect(c.rowFor(_cc)!.state, ItemResponseState.answered);
      expect(c.missingCount, 2);
    });

    test('falha no upload: "Tentar novamente" usa o mesmo caminho', () async {
      env = _Env();
      await env.start();
      final c = env.controller;
      env.storage.failNextUpload = const ResponseFailure(
        ResponseFailureKind.network,
      );
      final t = c.addFiles(_cc, [_photo()]).single;
      await pumpEventQueue();
      expect(t.phase, UploadPhase.failed);
      expect(t.canRetry, isTrue);
      expect(env.connectivity.online, isFalse);
      env.connectivity.reportReachable();

      await c.retry(t);
      expect(t.phase, UploadPhase.done);
      expect(env.storage.uploads, [t.objectPath, t.objectPath]);
      expect(env.storage.objects.keys, [t.objectPath]);
      expect(c.rowFor(_cc)!.files, hasLength(1));
    });

    test('resposta perdida depois de chegar: sem duplicados', () async {
      env = _Env();
      await env.start();
      final c = env.controller;
      env.storage.loseNextResponse = true;
      final t = c.addFiles(_cc, [_photo()]).single;
      await pumpEventQueue();
      expect(t.phase, UploadPhase.failed);
      env.connectivity.reportReachable();
      await c.retry(t);
      expect(t.phase, UploadPhase.done);
      expect(env.storage.objects, hasLength(1));
      expect(c.rowFor(_cc)!.files, hasLength(1));
    });

    test(
      'registo falha por rede: a nova tentativa só repete o registo',
      () async {
        env = _Env();
        await env.start();
        final c = env.controller;
        env.responses.failNext['attachNewFile'] = const ResponseFailure(
          ResponseFailureKind.network,
        );
        final t = c.addFiles(_cc, [_photo()]).single;
        await pumpEventQueue();
        expect(t.phase, UploadPhase.failed);
        expect(t.uploaded, isTrue);
        env.connectivity.reportReachable();
        await c.retry(t);
        expect(t.phase, UploadPhase.done);
        expect(env.storage.uploads, hasLength(1));
        expect(env.responses.count('attachNewFile'), 2);
      },
    );

    test(
      'erro de limite no registo: apaga o objeto e não deixa repetir',
      () async {
        env = _Env();
        await env.start();
        final c = env.controller;
        env.responses.failNext['attachNewFile'] = const ResponseFailure(
          ResponseFailureKind.clientQuotaExceeded,
          limit: 209715200,
        );
        final t = c.addFiles(_cc, [_photo()]).single;
        await pumpEventQueue();
        expect(t.phase, UploadPhase.failed);
        expect(t.failure, ResponseFailureKind.clientQuotaExceeded);
        expect(t.canRetry, isFalse);
        expect(env.storage.objects, isEmpty);
        expect(env.storage.removals.last, [t.objectPath]);
      },
    );

    test(
      'objeto não encontrado no registo: a nova tentativa carrega de novo',
      () async {
        env = _Env();
        await env.start();
        final c = env.controller;
        env.responses.failNext['attachNewFile'] = const ResponseFailure(
          ResponseFailureKind.fileNotFound,
        );
        final t = c.addFiles(_cc, [_photo()]).single;
        await pumpEventQueue();
        expect(t.canRetry, isTrue);
        expect(t.uploaded, isFalse);
        await c.retry(t);
        expect(t.phase, UploadPhase.done);
        expect(env.storage.uploads, [t.objectPath, t.objectPath]);
      },
    );

    test('recusa da Storage (quota/uploads por registar)', () async {
      env = _Env();
      await env.start();
      env.storage.failNextUpload = const ResponseFailure(
        ResponseFailureKind.storageRejected,
      );
      final t = env.controller.addFiles(_cc, [_photo()]).single;
      await pumpEventQueue();
      expect(t.failure, ResponseFailureKind.storageRejected);
      expect(t.canRetry, isFalse);
    });

    test('cancelar a enviar: o objeto é apagado e nada fica ligado', () async {
      env = _Env();
      await env.start();
      final c = env.controller;
      final uploadGate = env.storage.uploadGate = Completer<void>();
      final t = c.addFiles(_cc, [_photo()]).single;
      await pumpEventQueue();
      expect(t.phase, UploadPhase.uploading);
      c.cancel(t);
      expect(t.phase, UploadPhase.cancelled);
      expect(c.tasksFor(_cc), isEmpty);
      uploadGate.complete();
      await pumpEventQueue();
      expect(env.storage.objects, isEmpty);
      expect(env.responses.count('attachNewFile'), 0);
      expect(c.rowFor(_cc)!.files, isEmpty);
    });

    test('cancelar durante o registo desfaz a ligação', () async {
      env = _Env();
      await env.start();
      final c = env.controller;
      final gate = env.responses.gates['attachNewFile'] = Completer<void>();
      final t = c.addFiles(_cc, [_photo()]).single;
      await pumpEventQueue();
      expect(t.phase, UploadPhase.attaching);
      c.cancel(t);
      gate.complete();
      await pumpEventQueue();
      expect(env.responses.count('removeRequestFile'), 1);
      expect(env.storage.objects, isEmpty);
      expect(c.rowFor(_cc)!.files, isEmpty);
    });

    test('2.2 o 6.º ficheiro do item é recusado', () async {
      env = _Env();
      await env.start();
      final tasks = env.controller.addFiles(_cc, [
        for (var i = 0; i < 6; i++) _photo('IMG_$i.jpg'),
      ]);
      expect(tasks.last.phase, UploadPhase.rejected);
      expect(tasks.last.rejection, FileRejection.tooManyFiles);
      await pumpEventQueue();
      expect(env.controller.rowFor(_cc)!.files, hasLength(5));
    });

    test('formato recusado antes do upload', () async {
      env = _Env();
      await env.start();
      final t = env.controller.addFiles(_cc, [
        PickedDocument.bytes('nota.docx', pdfBytes().sublist(1)),
      ]).single;
      await pumpEventQueue();
      expect(t.phase, UploadPhase.rejected);
      expect(t.rejection, FileRejection.unsupportedFormat);
      expect(env.storage.uploads, isEmpty);
      env.controller.dismiss(t);
      expect(env.controller.tasksFor(_cc), isEmpty);
    });

    test('offline: carregar fica bloqueado', () async {
      env = _Env();
      await env.start();
      env.connectivity.reportNetworkFailure();
      final t = env.controller.addFiles(_cc, [_photo()]).single;
      expect(t.rejection, FileRejection.offline);
      expect(env.controller.canChangeFiles, isFalse);
    });

    test('acesso retirado a meio: o upload não fica "Carregado"', () async {
      env = _Env();
      await env.start();
      final c = env.controller;
      env.responses.failNext['attachNewFile'] = const ResponseFailure(
        ResponseFailureKind.accessWithdrawn,
      );
      c.addFiles(_cc, [_photo()]);
      await pumpEventQueue();
      expect(c.interruption, RespondInterruption.accessWithdrawn);
      expect(c.canEdit, isFalse);
      expect(c.tasksFor(_cc), isEmpty);
      expect(env.storage.objects, isEmpty);
    });
  });

  group('remover, substituir, arquivo e dossiê', () {
    test('remover apaga o objeto devolvido pelo servidor (2.11)', () async {
      env = _Env();
      await env.start();
      final c = env.controller;
      c.addFiles(_cc, [_photo()]);
      await pumpEventQueue();
      final f = c.rowFor(_cc)!.files.single;
      expect(await c.removeFile(f), isNull);
      expect(env.storage.objects, isEmpty);
      expect(c.rowFor(_cc)!.files, isEmpty);
      expect(c.missingCount, 3);
    });

    test(
      'substituir: uma só chamada atómica e o objeto antigo sai do Storage',
      () async {
        env = _Env();
        await env.start();
        final c = env.controller;
        c.addFiles(_cc, [_photo('antigo.jpg')]);
        await pumpEventQueue();
        final old = c.rowFor(_cc)!.files.single;
        c.replaceFile(old, _photo('novo.jpg'));
        await pumpEventQueue();
        expect(env.responses.count('replaceRequestFile'), 1);
        expect(env.responses.count('removeRequestFile'), 0);
        expect(env.storage.objects, isNot(contains(old.storagePath)));
        expect(env.storage.objects, hasLength(1));
      },
    );

    test(
      'substituir recusado: o antigo fica e o objeto novo é apagado',
      () async {
        env = _Env();
        await env.start();
        final c = env.controller;
        c.addFiles(_cc, [_photo('antigo.jpg')]);
        await pumpEventQueue();
        final old = c.rowFor(_cc)!.files.single;
        env.responses.failNext['replaceRequestFile'] = const ResponseFailure(
          ResponseFailureKind.requestQuotaExceeded,
        );
        final t = c.replaceFile(old, _photo('novo.jpg'))!;
        await pumpEventQueue();
        expect(t.phase, UploadPhase.failed);
        expect([for (final f in c.rowFor(_cc)!.files) f.name], ['antigo.jpg']);
        expect(env.storage.objects.keys, [old.storagePath]);
      },
    );

    test(
      'substituir com link_not_found: recarrega e não apaga o novo',
      () async {
        env = _Env();
        await env.start();
        final c = env.controller;
        c.addFiles(_cc, [_photo('antigo.jpg')]);
        await pumpEventQueue();
        final old = c.rowFor(_cc)!.files.single;
        env.responses.failNext['replaceRequestFile'] = const ResponseFailure(
          ResponseFailureKind.linkNotFound,
        );
        final loads = env.responses.count('responses');
        final t = c.replaceFile(old, _photo('novo.jpg'))!;
        await pumpEventQueue();
        expect(c.tasksFor(_cc), isNot(contains(t)));
        expect(env.responses.count('responses'), greaterThan(loads));
        expect(env.storage.objects, hasLength(2));
      },
    );

    test('substituir: carrega o novo e só depois remove o antigo', () async {
      env = _Env();
      await env.start();
      final c = env.controller;
      c.addFiles(_cc, [_photo('antigo.jpg')]);
      await pumpEventQueue();
      final old = c.rowFor(_cc)!.files.single;
      c.replaceFile(old, _photo('novo.jpg'));
      await pumpEventQueue();
      expect([for (final f in c.rowFor(_cc)!.files) f.name], ['novo.jpg']);
      expect(env.storage.objects, hasLength(1));
    });

    test('usar sugestão do arquivo (4.1) e recusar', () async {
      env = _Env();
      env.responses.suggestions = [
        ArchiveSuggestion(
          requestItemId: _cc,
          fileId: 'f-cc',
          originalName: 'Cartão de Cidadão - frente e verso.jpg',
          mimeType: FileMime.jpeg,
          sizeBytes: 839680,
          uploadedAt: DateTime.utc(2026, 11, 24),
          sourceItemLabel: 'Cartão de Cidadão',
          sourceTypeName: 'Saúde',
          sourceSentAt: DateTime.utc(2026, 11, 24),
        ),
      ];
      await env.start();
      final c = env.controller;
      expect(c.suggestionFor(_cc)?.fileId, 'f-cc');
      expect(await c.useSuggestion(_cc), isNull);
      expect(c.rowFor(_cc)!.files.single.fromArchive, isTrue);
      expect(c.suggestionFor(_cc), isNull);
      expect(env.storage.uploads, isEmpty);
    });

    test('"Carregar outro" esconde a sugestão', () async {
      env = _Env();
      env.responses.suggestions = [
        ArchiveSuggestion(
          requestItemId: _cc,
          fileId: 'f-cc',
          originalName: 'cc.jpg',
          mimeType: FileMime.jpeg,
          sizeBytes: 1,
          uploadedAt: DateTime.utc(2026, 11, 24),
        ),
      ];
      await env.start();
      env.controller.dismissSuggestion(_cc);
      expect(env.controller.suggestionFor(_cc), isNull);
    });

    test(
      'apagar do dossiê apaga o objeto, mesmo com acesso retirado',
      () async {
        env = _Env();
        await env.start();
        final c = env.controller;
        c.addFiles(_cc, [_photo()]);
        await pumpEventQueue();
        final f = c.rowFor(_cc)!.files.single;
        env.requests.details[_rid] = _detail(withdrawn: true);
        expect(await c.deleteFromDossier(f.fileId), isNull);
        expect(env.storage.objects, isEmpty);
        expect(c.rowFor(_cc)!.files, isEmpty);
      },
    );

    test('apagar falhou: devolve a falha e nada muda', () async {
      env = _Env();
      await env.start();
      env.responses.failNext['deleteMyFile'] = const ResponseFailure(
        ResponseFailureKind.unknown,
      );
      final f = await env.controller.deleteFromDossier('f-x');
      expect(f?.kind, ResponseFailureKind.unknown);
    });
  });

  group('Dados (3.1 e 3.2)', () {
    test('grava 1 s depois de parar, com "Guardado às"', () async {
      env = _Env();
      await env.start();
      final d = env.controller.draftFor(_morada);
      d.edit('Rua de Santa');
      d.edit('Rua de Santa Catarina, 312');
      expect(d.status, AnswerSaveStatus.editing);
      expect(env.responses.count('saveItemAnswer'), 0);
      await Future<void>.delayed(const Duration(milliseconds: 60));
      await pumpEventQueue();
      expect(env.responses.count('saveItemAnswer'), 1);
      expect(env.responses.savedText[_morada], 'Rua de Santa Catarina, 312');
      expect(d.status, AnswerSaveStatus.saved);
      expect(d.savedAt, env.responses.clock);
      expect(env.controller.missingCount, 2);
    });

    test('offline: o texto fica e grava quando a ligação volta', () async {
      env = _Env();
      await env.start();
      final d = env.controller.draftFor(_morada);
      env.connectivity.reportNetworkFailure();
      d.edit('Porto');
      await Future<void>.delayed(const Duration(milliseconds: 60));
      expect(d.status, AnswerSaveStatus.waitingConnection);
      expect(env.responses.count('saveItemAnswer'), 0);
      env.connectivity.reportReachable();
      await pumpEventQueue();
      expect(env.responses.savedText[_morada], 'Porto');
      expect(d.status, AnswerSaveStatus.saved);
    });

    test('falha de rede a gravar: fica na fila', () async {
      env = _Env();
      await env.start();
      final d = env.controller.draftFor(_morada);
      env.responses.failNext['saveItemAnswer'] = const ResponseFailure(
        ResponseFailureKind.network,
      );
      d.edit('Porto');
      await Future<void>.delayed(const Duration(milliseconds: 60));
      await pumpEventQueue();
      expect(d.status, AnswerSaveStatus.waitingConnection);
      expect(env.connectivity.online, isFalse);
      env.connectivity.reportReachable();
      await pumpEventQueue();
      expect(d.status, AnswerSaveStatus.saved);
    });

    test(
      'mais de 1000 caracteres não grava; contador a partir de 900',
      () async {
        env = _Env();
        await env.start();
        final d = env.controller.draftFor(_morada);
        d.edit('a' * 900);
        expect(d.showCounter, isTrue);
        d.edit('a' * 1001);
        expect(d.status, AnswerSaveStatus.tooLong);
        await Future<void>.delayed(const Duration(milliseconds: 60));
        expect(env.responses.count('saveItemAnswer'), 0);
      },
    );

    test('pedido enviado noutro aparelho ao gravar: só leitura', () async {
      env = _Env();
      await env.start();
      final d = env.controller.draftFor(_morada);
      env.responses.failNext['saveItemAnswer'] = const ResponseFailure(
        ResponseFailureKind.requestLocked,
      );
      d.edit('Porto');
      await Future<void>.delayed(const Duration(milliseconds: 60));
      await pumpEventQueue();
      expect(d.status, AnswerSaveStatus.failed);
      expect(env.controller.interruption, RespondInterruption.alreadySent);
      expect(env.controller.canEdit, isFalse);
    });

    test('sair do ecrã grava o que estava por gravar', () async {
      env = _Env();
      await env.start();
      env.controller.draftFor(_morada).edit('Porto');
      env.controller.dispose();
      await pumpEventQueue();
      expect(env.responses.savedText[_morada], 'Porto');
      // O tearDown volta a chamar dispose; um controlador novo evita o erro.
      env = _Env();
    });
  });

  group('enviar (5.1 a 5.4)', () {
    Future<void> answerAll() async {
      final c = env.controller;
      c.addFiles(_cc, [_photo()]);
      c.addFiles(FakeResponsesRepository.itemCarta, [_photo('carta.jpg')]);
      await pumpEventQueue();
      c.draftFor(_morada).edit('Porto');
      await c.draftFor(_morada).flush();
      await pumpEventQueue();
    }

    test('só ativo com tudo respondido e sem uploads em curso', () async {
      env = _Env();
      await env.start();
      expect(env.controller.canSubmit, isFalse);
      await answerAll();
      expect(env.controller.missingCount, 0);
      expect(env.controller.canSubmit, isTrue);
      final uploadGate = env.storage.uploadGate = Completer<void>();
      env.controller.addFiles(_cc, [_photo('mais.jpg')]);
      await pumpEventQueue();
      expect(env.controller.canSubmit, isFalse);
      uploadGate.complete();
      await pumpEventQueue();
    });

    test(
      'enviado só com a resposta do servidor; duplo toque envia uma vez',
      () async {
        env = _Env();
        await env.start();
        await answerAll();
        final c = env.controller;
        final gate = env.responses.gates['submit'] = Completer<void>();
        final first = c.submit();
        final second = c.submit();
        expect(c.submitPhase, SubmitPhase.submitting);
        expect(c.canEdit, isFalse);
        gate.complete();
        expect(await first, isTrue);
        expect(await second, isFalse);
        expect(env.responses.count('submit'), 1);
        expect(c.submitPhase, SubmitPhase.submitted);
        expect(c.locked, isTrue);
        expect(c.interruption, RespondInterruption.none);
      },
    );

    test('item em falta no servidor: nada muda e marca o item', () async {
      env = _Env();
      await env.start();
      await answerAll();
      env.responses.failNext['submit'] = const ResponseFailure(
        ResponseFailureKind.incomplete,
        itemIds: [_cc],
      );
      expect(await env.controller.submit(), isFalse);
      expect(env.controller.submitPhase, SubmitPhase.failed);
      expect(env.controller.missingItemIds, [_cc]);
      expect(env.controller.locked, isFalse);
    });

    test('já enviado noutro aparelho', () async {
      env = _Env();
      await env.start();
      await answerAll();
      final at = DateTime.utc(2026, 11, 28, 18, 20);
      env.responses.failNext['submit'] = ResponseFailure(
        ResponseFailureKind.alreadySubmitted,
        sentAt: at,
      );
      expect(await env.controller.submit(), isFalse);
      expect(env.controller.interruption, RespondInterruption.alreadySent);
      expect(env.controller.sentElsewhereAt, at);
      expect(env.controller.canEdit, isFalse);
    });

    test('acesso retirado ao enviar', () async {
      env = _Env();
      await env.start();
      await answerAll();
      env.responses.failNext['submit'] = const ResponseFailure(
        ResponseFailureKind.accessWithdrawn,
      );
      expect(await env.controller.submit(), isFalse);
      expect(env.controller.interruption, RespondInterruption.accessWithdrawn);
    });

    test('sem rede: falha e pode tentar de novo', () async {
      env = _Env();
      await env.start();
      await answerAll();
      env.responses.failNext['submit'] = const ResponseFailure(
        ResponseFailureKind.network,
      );
      expect(await env.controller.submit(), isFalse);
      expect(env.controller.submitFailure?.kind, ResponseFailureKind.network);
      env.connectivity.reportReachable();
      expect(await env.controller.submit(), isTrue);
    });
  });
}
