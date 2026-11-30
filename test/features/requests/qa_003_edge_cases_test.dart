// QA da 003 (tarefa 5): casos-limite que faltavam nos testes da tarefa 2.
// Limites exatos (25 MB de entrada, 10 MB de PDF), 5 por item com o limite
// do servidor, substituir num item cheio, duplo toque em remover e usar do
// arquivo, retirada a meio de um Dado, resposta perdida no registo, formato
// pelos bytes. Os testes saltados documentam bugs do 05-qa.md.
import 'dart:async';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:promediacao/app/connectivity.dart';
import 'package:promediacao/features/requests/application/answer_draft.dart';
import 'package:promediacao/features/requests/application/file_preparation.dart';
import 'package:promediacao/features/requests/application/file_upload.dart';
import 'package:promediacao/features/requests/application/respond_controller.dart';
import 'package:promediacao/features/requests/data/image_codec_dart.dart';
import 'package:promediacao/features/requests/domain/request_models.dart';
import 'package:promediacao/features/requests/domain/response_models.dart';

import 'fake_requests_repository.dart';
import 'fake_responses_repository.dart';

const _uid = '0f6a2c1e-aaaa-4bbb-8ccc-ddddeeeeffff';
const _rid = FakeResponsesRepository.requestId;
const _cc = FakeResponsesRepository.itemCc;
const _morada = FakeResponsesRepository.itemMorada;
const _mib = 1024 * 1024;

/// Fake com a regra do servidor de `private.link_file`: no máximo 5 ligações
/// por item, contadas ANTES de inserir (a ligação antiga de "Substituir"
/// ainda lá está). Opcionalmente regista e perde a resposta (rede).
class _ServerRulesRepository extends FakeResponsesRepository {
  bool commitThenLoseResponse = false;

  @override
  Future<AttachedFile> attachNewFile({
    required String requestId,
    required String? requestItemId,
    required String objectName,
    required String originalName,
  }) async {
    final known = attachedByObject.containsKey(objectName);
    if (!known) {
      final row = rows.where((r) => r.requestItemId == requestItemId);
      if (row.isNotEmpty && row.first.files.length >= 5) {
        calls.add('attachNewFile');
        throw const ResponseFailure(ResponseFailureKind.tooManyFiles);
      }
    }
    final a = await super.attachNewFile(
      requestId: requestId,
      requestItemId: requestItemId,
      objectName: objectName,
      originalName: originalName,
    );
    if (commitThenLoseResponse) {
      commitThenLoseResponse = false;
      throw const ResponseFailure(ResponseFailureKind.network);
    }
    return a;
  }
}

RequestDetail _detail() => RequestDetail(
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
  accessWithdrawn: false,
  items: const [],
);

class _Env {
  _Env() {
    requests.details[_rid] = _detail();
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
  final responses = _ServerRulesRepository();
  final storage = FakeFileStorage();
  final codec = FakeImageCodec();
  final connectivity = AppConnectivity();
  late final RespondController controller;

  void dispose() {
    controller.dispose();
    connectivity.dispose();
  }
}

PickedDocument _photo([String name = 'IMG.jpg']) =>
    PickedDocument.bytes(name, jpegBytes());

/// Ficheiro com o tamanho anunciado, sem bytes lidos (conta se `read` corre).
class _Sized {
  _Sized(this.name, this.size, this.head);
  final String name;
  final int size;
  final Uint8List head;
  int reads = 0;

  PickedDocument get doc => PickedDocument(
    name: name,
    length: () async => size,
    read: () async {
      reads++;
      return head;
    },
  );
}

void main() {
  group('limites de entrada (2.6 e 2.8)', () {
    final preparer = FilePreparer(codec: FakeImageCodec());

    test('imagem com 25 MiB exatos passa; 25 MiB + 1 byte é recusada sem '
        'ler', () async {
      final ok = _Sized('foto.jpg', 25 * _mib, jpegBytes());
      final p = await preparer.prepare(ok.doc);
      expect(p.contentType, FileMime.jpeg);

      final big = _Sized('foto.jpg', 25 * _mib + 1, jpegBytes());
      await expectLater(
        preparer.prepare(big.doc),
        throwsA(
          isA<FileRejectedException>().having(
            (e) => e.reason,
            'reason',
            FileRejection.inputTooLarge,
          ),
        ),
      );
      expect(big.reads, 0);
    });

    test('PDF com 10 MiB exatos passa; 10 MiB + 1 byte dá a mensagem do PDF '
        '(não a dos 25 MB)', () async {
      final ok = Uint8List.fromList([
        ...pdfBytes(),
        ...List.filled(10 * _mib - pdfBytes().length, 0),
      ]);
      final p = await preparer.prepare(PickedDocument.bytes('apolice.pdf', ok));
      expect(p.bytes.length, 10 * _mib);
      expect(identical(p.bytes, ok), isTrue, reason: 'PDF sem alterações');

      final big = _Sized('apolice.pdf', 10 * _mib + 1, pdfBytes());
      await expectLater(
        preparer.prepare(big.doc),
        throwsA(
          isA<FileRejectedException>().having(
            (e) => e.reason,
            'reason',
            FileRejection.pdfTooLarge,
          ),
        ),
      );
      expect(big.reads, 0);
    });

    test(
      'PDF com nome .jpg e 12 MiB: recusado como PDF (pelos bytes)',
      () async {
        final bytes = Uint8List.fromList([
          ...pdfBytes(),
          ...List.filled(12 * _mib, 0),
        ]);
        await expectLater(
          preparer.prepare(PickedDocument.bytes('digitalizacao.jpg', bytes)),
          throwsA(
            isA<FileRejectedException>().having(
              (e) => e.reason,
              'reason',
              FileRejection.pdfTooLarge,
            ),
          ),
        );
      },
    );

    test(
      'GIF com extensão .png é recusado (2.1: só PDF, JPG, PNG, HEIC)',
      () async {
        final gif = img.encodeGif(img.Image(width: 20, height: 20));
        final real = FilePreparer(codec: const DartImageCodec());
        await expectLater(
          real.prepare(PickedDocument.bytes('foto.png', gif)),
          throwsA(
            isA<FileRejectedException>().having(
              (e) => e.reason,
              'reason',
              FileRejection.unsupportedFormat,
            ),
          ),
        );
      },
    );
  });

  group('compressão: pior caso (2.4)', () {
    test('foto de 12 MP com muito detalhe: 2000 px e mede-se o tamanho', () {
      // Ruído de alta frequência: pior caso para o JPEG (não é uma foto
      // real; a medida vai para o 05-qa.md).
      final r = Random(3);
      final photo = img.Image(width: 4032, height: 3024);
      for (final p in photo) {
        final v = 90 + r.nextInt(120);
        p
          ..r = v
          ..g = (v + r.nextInt(30)) % 256
          ..b = (v + r.nextInt(60)) % 256;
      }
      final out = encodeJpegForUpload((
        img.encodeJpg(photo, quality: 92),
        2000,
        80,
      ))!;
      final d = img.decodeJpg(out)!;
      expect(max(d.width, d.height), 2000);
      // Medido a 30/11: 1,19 MiB. O código não impõe os 2 MB (só os
      // 10 MiB do bucket), mas nem o pior caso sintético lá chega.
      expect(out.length, lessThanOrEqualTo(2 * _mib));
    }, timeout: const Timeout(Duration(minutes: 2)));
  });

  group('5 por item com a regra do servidor (2.2 e 2.11)', () {
    late _Env env;
    tearDown(() => env.dispose());

    Future<void> fill(int n) async {
      env.controller.addFiles(_cc, [
        for (var i = 0; i < n; i++) _photo('IMG_$i.jpg'),
      ]);
      await pumpEventQueue();
      expect(env.controller.rowFor(_cc)!.files, hasLength(n));
    }

    test(
      'com 4 ficheiros, 2 escolhidos de uma vez: 1 entra, 1 recusado',
      () async {
        env = _Env();
        await env.controller.start();
        await fill(4);
        final t = env.controller.addFiles(_cc, [
          _photo('a.jpg'),
          _photo('b.jpg'),
        ]);
        expect(t.last.rejection, FileRejection.tooManyFiles);
        await pumpEventQueue();
        expect(env.controller.rowFor(_cc)!.files, hasLength(5));
        expect(env.responses.count('attachNewFile'), 5);
      },
    );

    test('substituir num item com 5 ficheiros fica com 5 (o novo no lugar do '
        'antigo)', () async {
      env = _Env();
      await env.controller.start();
      await fill(5);
      final old = env.controller.rowFor(_cc)!.files.first;
      final t = env.controller.replaceFile(old, _photo('novo.jpg'))!;
      await pumpEventQueue();
      expect(t.phase, isNot(UploadPhase.failed));
      final names = [for (final f in env.controller.rowFor(_cc)!.files) f.name];
      expect(names, hasLength(5));
      expect(names, contains('novo.jpg'));
      expect(names, isNot(contains(old.name)));
    });
  });

  group('duplo toque', () {
    late _Env env;
    tearDown(() => env.dispose());

    test('"Remover" duas vezes: uma só chamada', () async {
      env = _Env();
      await env.controller.start();
      env.controller.addFiles(_cc, [_photo()]);
      await pumpEventQueue();
      final f = env.controller.rowFor(_cc)!.files.single;
      final gate = env.responses.gates['removeRequestFile'] = Completer();
      final a = env.controller.removeFile(f);
      final b = env.controller.removeFile(f);
      gate.complete();
      expect(await a, isNull);
      expect(await b, isNull);
      expect(env.responses.count('removeRequestFile'), 1);
    });

    test('"Usar este documento" duas vezes: uma só ligação', () async {
      env = _Env();
      env.responses.suggestions = [
        ArchiveSuggestion(
          requestItemId: _cc,
          fileId: 'f-arq',
          originalName: 'cc.jpg',
          mimeType: FileMime.jpeg,
          sizeBytes: 1000,
          uploadedAt: DateTime.utc(2026, 11, 1),
        ),
      ];
      await env.controller.start();
      final gate = env.responses.gates['attachArchiveFile'] = Completer();
      final a = env.controller.useSuggestion(_cc);
      final b = env.controller.useSuggestion(_cc);
      gate.complete();
      await a;
      await b;
      expect(env.responses.count('attachArchiveFile'), 1);
      expect(env.controller.rowFor(_cc)!.files, hasLength(1));
    });
  });

  group('retirada e rede a meio', () {
    late _Env env;
    tearDown(() => env.dispose());

    test(
      'acesso retirado ao gravar um Dado: o ecrã passa a só estados',
      () async {
        env = _Env();
        await env.controller.start();
        env.responses.failNext['saveItemAnswer'] = const ResponseFailure(
          ResponseFailureKind.accessWithdrawn,
        );
        final d = env.controller.draftFor(_morada)..edit('Rua do Almada, 10');
        await d.flush();
        await pumpEventQueue();
        expect(d.status, AnswerSaveStatus.failed);
        expect(
          env.controller.interruption,
          RespondInterruption.accessWithdrawn,
        );
        expect(env.controller.canEdit, isFalse);
        expect(env.controller.canSubmit, isFalse);
      },
    );

    test('registo feito mas resposta perdida: "Tentar novamente" não '
        'duplica', () async {
      env = _Env();
      await env.controller.start();
      env.responses.commitThenLoseResponse = true;
      final t = env.controller.addFiles(_cc, [_photo()]).single;
      await pumpEventQueue();
      expect(t.phase, UploadPhase.failed);
      expect(t.canRetry, isTrue);
      env.connectivity.reportReachable();
      await env.controller.retry(t);
      await pumpEventQueue();
      expect(t.phase, UploadPhase.done);
      expect(env.controller.rowFor(_cc)!.files, hasLength(1));
      expect(env.storage.uploads, hasLength(1));
    });

    test('registo feito mas resposta perdida, e o ecrã recarrega: o ficheiro '
        'não aparece duas vezes (Carregado e Falhou)', () async {
      env = _Env();
      await env.controller.start();
      env.responses.commitThenLoseResponse = true;
      env.controller.addFiles(_cc, [_photo()]);
      await pumpEventQueue();
      env.connectivity.reportReachable();
      await env.controller.refresh();
      final loaded = env.controller.rowFor(_cc)!.files.length;
      final failed = env.controller
          .tasksFor(_cc)
          .where((t) => t.phase == UploadPhase.failed)
          .length;
      expect(loaded + failed, 1);
    });

    test('offline: remover, usar do arquivo e apagar do dossiê ficam '
        'bloqueados sem chamar o servidor', () async {
      env = _Env();
      await env.controller.start();
      env.controller.addFiles(_cc, [_photo()]);
      await pumpEventQueue();
      final f = env.controller.rowFor(_cc)!.files.single;
      env.connectivity.reportNetworkFailure();
      expect(
        (await env.controller.removeFile(f))?.kind,
        ResponseFailureKind.network,
      );
      expect(
        (await env.controller.deleteFromDossier(f.fileId))?.kind,
        ResponseFailureKind.network,
      );
      expect(env.controller.canSubmit, isFalse);
      expect(env.responses.count('removeRequestFile'), 0);
      expect(env.responses.count('deleteMyFile'), 0);
    });

    test('envio com texto por gravar: grava primeiro, depois envia', () async {
      env = _Env();
      await env.controller.start();
      final c = env.controller;
      c.addFiles(_cc, [_photo()]);
      c.addFiles(FakeResponsesRepository.itemCarta, [_photo('carta.jpg')]);
      await pumpEventQueue();
      c.draftFor(_morada).edit('Porto');
      await c.draftFor(_morada).flush();
      await pumpEventQueue();
      expect(c.canSubmit, isTrue);
      c.draftFor(_morada).edit('Porto, 4000');
      // Texto por gravar: o botão fica desativado até gravar.
      expect(c.canSubmit, isFalse);
      await c.draftFor(_morada).flush();
      expect(c.canSubmit, isTrue);
      expect(await c.submit(), isTrue);
      final i = env.responses.calls.lastIndexOf('saveItemAnswer');
      expect(i, lessThan(env.responses.calls.indexOf('submit')));
    });
  });

  group('substituir (003c): cancelar e repetir', () {
    late _Env env;
    tearDown(() => env.dispose());

    test('cancelar enquanto o servidor troca: a troca é atómica e fica feita '
        '(sem duplicados nem remoção extra)', () async {
      env = _Env();
      await env.controller.start();
      env.controller.addFiles(_cc, [_photo('antigo.jpg')]);
      await pumpEventQueue();
      final old = env.controller.rowFor(_cc)!.files.single;
      final gate = env.responses.gates['replaceRequestFile'] =
          Completer<void>();
      final t = env.controller.replaceFile(old, _photo('novo.jpg'))!;
      await pumpEventQueue();
      expect(t.phase, UploadPhase.attaching);
      env.controller.cancel(t);
      gate.complete();
      await pumpEventQueue();
      expect(env.responses.count('removeRequestFile'), 0);
      expect(env.controller.tasksFor(_cc), isEmpty);
      expect(
        [for (final f in env.controller.rowFor(_cc)!.files) f.name],
        ['novo.jpg'],
      );
      expect(env.storage.objects, hasLength(1));
    });

    test('substituir sem ligação: recusado sem chamar o servidor', () async {
      env = _Env();
      await env.controller.start();
      env.controller.addFiles(_cc, [_photo('antigo.jpg')]);
      await pumpEventQueue();
      final old = env.controller.rowFor(_cc)!.files.single;
      env.connectivity.reportNetworkFailure();
      final t = env.controller.replaceFile(old, _photo('novo.jpg'))!;
      await pumpEventQueue();
      expect(t.rejection, FileRejection.offline);
      expect(env.responses.count('replaceRequestFile'), 0);
      expect(env.controller.rowFor(_cc)!.files, hasLength(1));
    });
  });
}
