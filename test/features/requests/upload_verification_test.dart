// Tarefa 3 da 004a: verificação no envio do cliente ligada ao upload da 003
// (spec 2.6 a 2.20; decisões de 30/11 e 01/12). Upload logo, verificação a
// seguir; bloqueio retira o ficheiro; dúvida fica carregada; Word em JPG;
// lado do CC em falta; confirmação antes de enviar; itens reabertos.
import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:promediacao/app/connectivity.dart';
import 'package:promediacao/features/extraction/extraction.dart';
import 'package:promediacao/features/requests/application/file_preparation.dart';
import 'package:promediacao/features/requests/application/file_upload.dart';
import 'package:promediacao/features/requests/application/respond_controller.dart';
import 'package:promediacao/features/requests/application/upload_verification.dart';
import 'package:promediacao/features/requests/data/file_bytes_loader.dart';
import 'package:promediacao/features/requests/domain/reopen_models.dart';
import 'package:promediacao/features/requests/domain/request_models.dart';
import 'package:promediacao/features/requests/domain/response_models.dart';

import 'fake_extraction_engine.dart';
import 'fake_requests_repository.dart';
import 'fake_responses_repository.dart';

const _uid = '0f6a2c1e-aaaa-4bbb-8ccc-ddddeeeeffff';
const _rid = FakeResponsesRepository.requestId;
const _cc = FakeResponsesRepository.itemCc;
const _carta = FakeResponsesRepository.itemCarta;
const _morada = FakeResponsesRepository.itemMorada;

RequestDetail _detail({RequestStage stage = RequestStage.created}) =>
    RequestDetail(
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

class _Loader implements FileBytesLoader {
  final List<String> loaded = [];
  bool fail = false;

  @override
  Future<Uint8List> load(String fileId) async {
    loaded.add(fileId);
    if (fail) throw const ResponseFailure(ResponseFailureKind.network);
    return jpegBytes();
  }
}

class _Env {
  _Env({RequestStage stage = RequestStage.created, bool loader = false}) {
    requests.details[_rid] = _detail(stage: stage);
    verifier = ClientUploadVerifier(
      engine: engine,
      loader: loader ? bytesLoader : null,
    );
    controller = RespondController(
      requests: requests,
      responses: responses,
      storage: storage,
      preparer: FilePreparer(codec: FakeImageCodec()),
      connectivity: connectivity,
      userId: _uid,
      requestId: _rid,
      autosaveDelay: const Duration(milliseconds: 20),
      verifier: verifier,
    );
  }

  final requests = FakeRequestsRepository();
  final responses = FakeResponsesRepository();
  final storage = FakeFileStorage();
  final engine = FakeExtractionEngine();
  final bytesLoader = _Loader();
  final connectivity = AppConnectivity();
  late final ClientUploadVerifier verifier;
  late final RespondController controller;

  RespondController get c => controller;

  /// Ficheiros do item no servidor.
  List<ResponseFile> files(String item) =>
      responses.rows.firstWhere((r) => r.requestItemId == item).files;

  void dispose() {
    controller.dispose();
    connectivity.dispose();
  }
}

PickedDocument _photo(String name) => PickedDocument.bytes(name, jpegBytes());

/// Deixa correr os passos assíncronos dos fakes.
Future<void> _settle([int rounds = 12]) async {
  for (var i = 0; i < rounds; i++) {
    await Future<void>.delayed(Duration.zero);
  }
}

ReadingResult _ccFront() => ReadingResult(
  docType: 'cc_frente',
  status: ReadingStatus.lido,
  ccEvidence: const CcEvidence(
    frontName: true,
    frontBirth: true,
    frontDocNumber: true,
    frontWords: 5,
  ),
);

ReadingResult _ccBack() => ReadingResult(
  docType: 'cc_verso',
  status: ReadingStatus.lido,
  ccEvidence: const CcEvidence(mrzSeen: true, mrzValid: true, nif: true),
);

void main() {
  late _Env env;

  tearDown(() => env.dispose());

  group('ficheiro: carregar e verificar', () {
    test('foto boa: verifica os bytes originais com o tipo pedido', () async {
      env = _Env();
      await env.c.start();
      env.c.addFiles(_cc, [_photo('CC.jpg')]);
      await _settle();
      final link = env.files(_cc).single.linkId;
      expect(env.c.verificationOf(link)?.phase, VerificationPhase.verified);
      expect(env.engine.calls, contains('quick:CC.jpg:cc'));
      expect(env.c.sendFlags, isEmpty);
      expect(env.c.summaryFor(_cc).verified, 1);
      expect(env.c.hasPendingVerifications, isFalse);
    });

    test('dúvida: fica carregada; "Manter esta" marca e conta', () async {
      env = _Env();
      env.engine.quick['Traseira.jpg'] = const FileCheck(
        issues: [CheckIssue.desfocada],
      );
      await env.c.start();
      env.c.addFiles(_carta, [_photo('Traseira.jpg')]);
      await _settle();
      final link = env.files(_carta).single.linkId;
      final v = env.c.verificationOf(link)!;
      expect(v.phase, VerificationPhase.doubt);
      expect(v.isPhoto, isTrue);
      expect(env.c.summaryFor(_carta).withWarning, isTrue);
      expect(env.c.sendFlags.single.reason, SendFlagReason.doubt);

      expect(await env.c.keepFile(link), isNull);
      await _settle();
      expect(v.phase, VerificationPhase.kept);
      expect(env.responses.checkMarks[link], CheckKind.desfocada);
      expect(env.responses.recordedChecks, contains('aviso/desfocada/manter'));
      expect(env.c.sendFlags.single.reason, SendFlagReason.kept);
    });

    test('"Carregar outra" numa dúvida substitui e conta na métrica', () async {
      env = _Env();
      env.engine.quick['Escura.jpg'] = const FileCheck(
        issues: [CheckIssue.escura],
      );
      await env.c.start();
      env.c.addFiles(_carta, [_photo('Escura.jpg')]);
      await _settle();
      final old = env.files(_carta).single;
      env.c.replaceFile(old, _photo('Nova.jpg'));
      await _settle();
      final now = env.files(_carta).single;
      expect(now.linkId, isNot(old.linkId));
      expect(env.c.verificationOf(old.linkId), isNull);
      expect(
        env.c.verificationOf(now.linkId)?.phase,
        VerificationPhase.verified,
      );
      expect(
        env.responses.recordedChecks,
        contains('aviso/escura/carregar_outra'),
      );
    });

    test(
      'bloqueio: retira o ficheiro do servidor; item sem resposta',
      () async {
        env = _Env();
        env.engine.quick['Pequena.jpg'] = const FileCheck(
          issues: [CheckIssue.resolucao],
        );
        await env.c.start();
        env.c.addFiles(_cc, [_photo('Pequena.jpg')]);
        await _settle();
        expect(env.responses.count('removeRequestFile'), 1);
        expect(env.files(_cc), isEmpty);
        expect(env.storage.removals, isNotEmpty);
        final w = env.c.withdrawnFor(_cc).single;
        expect(w.issue, CheckIssue.resolucao);
        expect(w.offersMediator, isFalse);
        expect(env.c.blockedItemIds, [_cc]);
        expect(env.c.sendFlags, isEmpty);

        // Carregar outro: a linha retirada sai e conta na métrica.
        env.c.addFiles(_cc, [_photo('Boa.jpg')]);
        await _settle();
        expect(env.c.withdrawnFor(_cc), isEmpty);
        expect(
          env.responses.recordedChecks,
          contains('bloqueio/resolucao/carregar_outra'),
        );
      },
    );

    test('bloqueio que depende do documento oferece o mediador', () async {
      env = _Env();
      env.responses.contacts = const RequestContacts(
        officeName: 'Ribeira Seguros',
        mediatorName: 'Ana Martins',
        mediatorEmail: 'ana@ribeira.pt',
        mediatorPhone: '912345678',
      );
      env.engine.quick['Recibo.pdf'] = const FileCheck(
        issues: [CheckIssue.outroDocumento],
        recognized: DocFamily.condicoesParticulares,
      );
      await env.c.start();
      env.c.addFiles(_cc, [PickedDocument.bytes('Recibo.pdf', pdfBytes())]);
      await _settle();
      final w = env.c.withdrawnFor(_cc).single;
      expect(w.offersMediator, isTrue);
      expect(w.recognized, DocFamily.condicoesParticulares);
      expect(w.expected, DocFamily.cc);
      expect(env.c.contacts?.mediatorPhone, '912345678');
      await env.c.contactMediator(_cc);
      await _settle();
      expect(
        env.responses.recordedChecks,
        contains('bloqueio/outro_documento/falar_mediador'),
      );
    });

    test('pesada na fila: Na fila → A verificar → resultado', () async {
      env = _Env();
      env.engine.quick['Verso.jpg'] = const FileCheck(
        heavy: HeavyKind.ocrPhoto,
      );
      env.engine.deepGates['Verso.jpg'] = Completer<void>();
      env.engine.deep['Verso.jpg'] = const FileCheck(
        issues: [CheckIssue.ccForaValidade],
      );
      await env.c.start();
      env.c.addFiles(_cc, [_photo('Verso.jpg')]);
      await _settle();
      final link = env.files(_cc).single.linkId;
      expect(env.c.verificationOf(link)?.phase, VerificationPhase.verifying);
      expect(env.c.verifyingFileCount, 1);
      expect(env.c.hasPendingVerifications, isTrue);
      env.engine.deepGates['Verso.jpg']!.complete();
      await _settle();
      expect(env.c.withdrawnFor(_cc).single.issue, CheckIssue.ccForaValidade);
      expect(env.c.verifyingFileCount, 0);
    });

    test('a fila corre no máximo 2 de cada vez', () async {
      env = _Env();
      for (final n in ['A.jpg', 'B.jpg', 'C.jpg']) {
        env.engine.quick[n] = const FileCheck(heavy: HeavyKind.ocrPhoto);
        env.engine.deepGates[n] = Completer<void>();
      }
      await env.c.start();
      env.c.addFiles(_cc, [_photo('A.jpg'), _photo('B.jpg'), _photo('C.jpg')]);
      await _settle(20);
      final phases = [
        for (final f in env.files(_cc)) env.c.verificationOf(f.linkId)!.phase,
      ];
      expect(
        phases.where((p) => p == VerificationPhase.verifying),
        hasLength(2),
      );
      expect(phases.where((p) => p == VerificationPhase.queued), hasLength(1));
      for (final g in env.engine.deepGates.values) {
        g.complete();
      }
      await _settle(20);
      expect(env.c.hasPendingVerifications, isFalse);
    });

    test(
      'verificação que não correu: "Carregado", entra na confirmação',
      () async {
        env = _Env();
        env.engine.quick['Lenta.jpg'] = const FileCheck.notRun();
        await env.c.start();
        env.c.addFiles(_carta, [_photo('Lenta.jpg')]);
        await _settle();
        final link = env.files(_carta).single.linkId;
        expect(env.c.verificationOf(link)?.phase, VerificationPhase.notRun);
        expect(env.c.withdrawnFor(_carta), isEmpty);
        final f = env.c.sendFlags.single;
        expect(f.reason, SendFlagReason.notRun);
        expect(f.checkKind, CheckKind.verificacaoNaoCorreu);
      },
    );

    test('PDF digitalizado: só informativo, sem marca', () async {
      env = _Env();
      env.engine.quick['Carta.pdf'] = const FileCheck(
        issues: [CheckIssue.pdfDigitalizado],
      );
      await env.c.start();
      env.c.addFiles(_carta, [PickedDocument.bytes('Carta.pdf', pdfBytes())]);
      await _settle();
      final v = env.c.verificationOf(env.files(_carta).single.linkId)!;
      expect(v.phase, VerificationPhase.verified);
      expect(v.scannedPdf, isTrue);
      expect(v.isPhoto, isFalse);
      expect(env.c.sendFlags, isEmpty);
    });

    test('no fim do conjunto, um só aviso para o toast', () async {
      env = _Env();
      env.engine.quick['B.jpg'] = const FileCheck(
        issues: [CheckIssue.desfocada],
      );
      await env.c.start();
      final events = <VerificationBatchDone>[];
      final sub = env.c.verificationsDone.listen(events.add);
      env.c.addFiles(_carta, [_photo('A.jpg'), _photo('B.jpg')]);
      await _settle(20);
      await sub.cancel();
      expect(events, hasLength(1));
      expect(events.single.linkIds, hasLength(2));
      expect(events.single.attentionItemIds, [_carta]);
      expect(events.single.wasLong, isFalse);
    });
  });

  group('Word (2.16)', () {
    test('.docx: uma imagem JPG por imagem do Word, verificada', () async {
      env = _Env();
      env.engine.word['CC.docx'] = WordConversion(
        images: [
          ConvertedImage(name: 'word/media/image1.png', jpeg: jpegBytes()),
          ConvertedImage(name: 'word/media/image2.png', jpeg: jpegBytes(20)),
        ],
      );
      await env.c.start();
      env.c.addFiles(_cc, [PickedDocument.bytes('CC.docx', docxBytes())]);
      await _settle(20);
      final files = env.files(_cc);
      expect(
        [for (final f in files) f.name],
        ['CC (imagem 1).jpg', 'CC (imagem 2).jpg'],
      );
      expect(env.c.wordOriginOf(files.first.linkId)?.count, 2);
      expect(env.c.wordOriginOf(files.last.linkId)?.index, 1);
      expect(env.engine.calls, contains('quick:CC (imagem 2).jpg:cc'));
      expect(env.c.tasksFor(_cc), isEmpty);
    });

    test('.doc antigo e .docx sem imagens: não carregados', () async {
      env = _Env();
      await env.c.start();
      final t = env.c.addFiles(_cc, [
        PickedDocument.bytes('velho.doc', docBytes()),
        PickedDocument.bytes('vazio.docx', docxBytes()),
      ]);
      await _settle();
      expect(t[0].phase, UploadPhase.rejected);
      expect(t[0].rejection, FileRejection.legacyWord);
      expect(t[1].rejection, FileRejection.wordWithoutImages);
      expect(env.storage.uploads, isEmpty);

      // Carregar outro no item: as linhas saem e contam na métrica.
      env.c.addFiles(_cc, [_photo('CC.jpg')]);
      await _settle();
      expect(
        env.c.tasksFor(_cc).where((t) => t.phase == UploadPhase.rejected),
        isEmpty,
      );
      expect(env.responses.recordedChecks, [
        'bloqueio/doc_antigo/carregar_outra',
        'bloqueio/docx_sem_imagens/carregar_outra',
      ]);
    });
  });

  group('Cartão de Cidadão: lados (2.10) e confirmação (2.20)', () {
    test('só a frente: aviso do item; com o verso desaparece', () async {
      env = _Env();
      env.engine.quick['Frente.jpg'] = FileCheck(
        reading: _ccFront(),
        sidesReliable: true,
      );
      env.engine.quick['Verso.jpg'] = FileCheck(
        reading: _ccBack(),
        sidesReliable: true,
      );
      await env.c.start();
      env.c.addFiles(_cc, [_photo('Frente.jpg')]);
      await _settle();
      final flag = env.c.itemFlagOf(_cc)!;
      expect(flag.missingVerso, isTrue);
      expect(env.c.sendFlags.single.reason, SendFlagReason.itemFlag);

      env.c.addFiles(_cc, [_photo('Verso.jpg')]);
      await _settle();
      expect(env.c.itemFlagOf(_cc), isNull);
      expect(
        env.responses.recordedChecks,
        contains('aviso/cc_falta_verso/carregar_outra'),
      );
    });

    test('ficheiros sem lados fiáveis não concluem nada', () async {
      env = _Env();
      env.engine.quick['Frente.jpg'] = FileCheck(reading: _ccFront());
      await env.c.start();
      env.c.addFiles(_cc, [_photo('Frente.jpg')]);
      await _settle();
      expect(env.c.itemFlagOf(_cc), isNull);
    });

    test('"Enviar assim" marca as flags e envia', () async {
      env = _Env();
      env.engine.quick['Frente.jpg'] = FileCheck(
        reading: _ccFront(),
        sidesReliable: true,
      );
      env.engine.quick['Carta.jpg'] = const FileCheck.notRun();
      await env.c.start();
      env.c.addFiles(_cc, [_photo('Frente.jpg')]);
      env.c.addFiles(_carta, [_photo('Carta.jpg')]);
      env.c.draftFor(_morada).edit('Rua das Flores, 12, Porto');
      await Future<void>.delayed(const Duration(milliseconds: 60));
      await _settle(20);
      env.c.keepItemFlag(_cc);
      expect(env.c.itemFlagOf(_cc)!.kept, isTrue);
      expect(env.c.sendFlags, hasLength(2));
      expect(env.c.canSubmit, isTrue);

      env.c.chooseReviewDocuments();
      expect(await env.c.submit(sendAnyway: true), isTrue);
      final cc = env.files(_cc).single.linkId;
      final carta = env.files(_carta).single.linkId;
      expect(env.responses.checkMarks, {
        cc: CheckKind.ccFaltaVerso,
        carta: CheckKind.verificacaoNaoCorreu,
      });
      expect(env.responses.recordedChecks, [
        'aviso/cc_falta_verso/manter',
        'confirmacao/antes_de_enviar/rever_documentos',
        'confirmacao/antes_de_enviar/enviar_assim',
      ]);
      expect(env.c.submitPhase, SubmitPhase.submitted);
    });

    test('marcar falha: o envio não segue e o erro fica na folha', () async {
      env = _Env();
      env.engine.quick['Carta.jpg'] = const FileCheck.notRun();
      await env.c.start();
      env.c.addFiles(_cc, [_photo('CC.jpg')]);
      env.c.addFiles(_carta, [_photo('Carta.jpg')]);
      env.c.draftFor(_morada).edit('Rua das Flores');
      await Future<void>.delayed(const Duration(milliseconds: 60));
      await _settle(20);
      env.responses.failNext['setFileCheck'] = const ResponseFailure(
        ResponseFailureKind.network,
      );
      expect(await env.c.submit(sendAnyway: true), isFalse);
      expect(env.c.submitPhase, SubmitPhase.failed);
      expect(env.responses.count('submit'), 0);
    });
  });

  group('voltar ao ecrã (2.19)', () {
    test('ficheiros carregados antes voltam a ser verificados', () async {
      env = _Env(loader: true);
      env.responses.rows = [
        for (final r in FakeResponsesRepository.sampleRows())
          r.requestItemId == _cc
              ? ResponseRow(
                  kind: r.kind,
                  requestItemId: r.requestItemId,
                  position: r.position,
                  itemKind: r.itemKind,
                  label: r.label,
                  state: ItemResponseState.answered,
                  files: [
                    ResponseFile(
                      linkId: 'l-old',
                      fileId: 'f-old',
                      name: 'Antes.jpg',
                      mimeType: FileMime.jpeg,
                      addedAt: DateTime.utc(2026, 11, 29),
                      fromArchive: false,
                      storagePath: '$_uid/a.jpg',
                      sent: false,
                    ),
                    ResponseFile(
                      linkId: 'l-kept',
                      fileId: 'f-kept',
                      name: 'Mantida.jpg',
                      mimeType: FileMime.jpeg,
                      addedAt: DateTime.utc(2026, 11, 29),
                      fromArchive: false,
                      storagePath: '$_uid/b.jpg',
                      sent: false,
                      checkKind: CheckKind.desfocada,
                    ),
                  ],
                )
              : r,
      ];
      env.engine.quick['Antes.jpg'] = const FileCheck(
        issues: [CheckIssue.escura],
      );
      await env.c.start();
      await _settle();
      expect(env.bytesLoader.loaded, ['f-old']);
      expect(env.c.verificationOf('l-old')?.phase, VerificationPhase.doubt);
      expect(env.c.verificationOf('l-kept')?.phase, VerificationPhase.kept);
      expect(env.c.verificationOf('l-kept')?.markedKind, CheckKind.desfocada);
    });

    test('sair do ecrã liberta o OCR e cancela a fila', () async {
      env = _Env();
      await env.c.start();
      env.c.addFiles(_cc, [_photo('CC.jpg')]);
      await _settle();
      env.controller.dispose();
      expect(env.engine.releaseOcrCount, 1);
      env = _Env(); // o tearDown descarta este
    });
  });

  group('itens pedidos de novo (etapa 2)', () {
    List<ResponseRow> sentRows() => [
      for (final r in FakeResponsesRepository.sampleRows())
        ResponseRow(
          kind: r.kind,
          requestItemId: r.requestItemId,
          position: r.position,
          itemKind: r.itemKind,
          label: r.label,
          state: ItemResponseState.answered,
          textValue: r.itemKind == ItemKind.data ? 'Rua antiga' : null,
          files: r.itemKind == ItemKind.document
              ? [
                  ResponseFile(
                    linkId: 'sent-${r.requestItemId}',
                    fileId: 'fs-${r.requestItemId}',
                    name: 'enviado.jpg',
                    mimeType: FileMime.jpeg,
                    addedAt: DateTime.utc(2026, 11, 29),
                    fromArchive: false,
                    storagePath: '$_uid/s-${r.requestItemId}.jpg',
                    sent: true,
                  ),
                ]
              : const [],
        ),
    ];

    ReopenedItem reopened({bool ready = false}) => ReopenedItem(
      requestItemId: _cc,
      position: 1,
      kind: ItemKind.document,
      label: 'Dados do tomador (Cartão de Cidadão)',
      note: 'Falta o verso.',
      requestedByName: 'Ana Martins',
      reopenedAt: DateTime.utc(2026, 12, 1),
      newFileCount: ready ? 1 : 0,
      ready: ready,
    );

    test('só os reabertos se editam; novo envio apaga os antigos', () async {
      env = _Env(stage: RequestStage.documentsSent);
      env.responses.rows = sentRows();
      env.responses.progressRow = FakeResponsesRepository.sampleProgress(
        answered: 3,
        stage: RequestStage.documentsSent,
        sentAt: DateTime.utc(2026, 11, 29),
      );
      env.responses.reopened = [reopened()];
      env.responses.resubmitDeletePaths = ['$_uid/s-$_cc.jpg'];
      await env.c.start();
      expect(env.c.reopenMode, isTrue);
      expect(env.c.locked, isFalse);
      expect(env.c.isItemEditable(_cc), isTrue);
      expect(env.c.isItemEditable(_carta), isFalse);
      expect(env.c.addFiles(_carta, [_photo('X.jpg')]), isEmpty);
      expect(env.c.missingCount, 1);
      expect(env.c.canSubmit, isFalse);

      env.c.addFiles(_cc, [_photo('Verso.jpg')]);
      await _settle();
      env.responses.reopened = [reopened(ready: true)];
      await env.c.refresh();
      expect(env.c.canSubmit, isTrue);
      expect(await env.c.submit(), isTrue);
      expect(env.responses.count('resubmit'), 1);
      expect(env.responses.count('submit'), 0);
      expect(env.c.resubmitResult?.itemCount, 1);
      expect(env.storage.removals.last, ['$_uid/s-$_cc.jpg']);
      expect(env.c.reopenMode, isFalse);
      expect(env.c.locked, isTrue);
    });

    test('etapa 2 sem itens reabertos: só leitura (como na 003)', () async {
      env = _Env(stage: RequestStage.documentsSent);
      env.responses.rows = sentRows();
      env.responses.progressRow = FakeResponsesRepository.sampleProgress(
        answered: 3,
        stage: RequestStage.documentsSent,
      );
      await env.c.start();
      expect(env.c.reopenMode, isFalse);
      expect(env.c.locked, isTrue);
      expect(env.c.canEdit, isFalse);
    });

    test('novo envio incompleto marca os itens em falta', () async {
      env = _Env(stage: RequestStage.documentsSent);
      env.responses.rows = sentRows();
      env.responses.progressRow = FakeResponsesRepository.sampleProgress(
        answered: 3,
        stage: RequestStage.documentsSent,
      );
      env.responses.reopened = [reopened(ready: true)];
      await env.c.start();
      env.responses.reopened = [reopened()];
      expect(await env.c.submit(), isFalse);
      expect(env.c.submitFailure?.kind, ResponseFailureKind.incomplete);
      expect(env.c.missingItemIds, [_cc]);
    });
  });
}
