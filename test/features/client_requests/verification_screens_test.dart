// Tarefa 6 da 004a: ecrãs do cliente (verificação no envio, bloqueios,
// confirmação antes de enviar, itens pedidos de novo, coberturas pretendidas).
import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:promediacao/core/widgets/widgets.dart';
import 'package:promediacao/features/client_requests/presentation/coverage_wishes.dart';
import 'package:promediacao/features/client_requests/presentation/respond_copy.dart';
import 'package:promediacao/features/extraction/extraction.dart';
import 'package:promediacao/features/requests/application/file_preparation.dart';
import 'package:promediacao/features/requests/domain/reopen_models.dart';
import 'package:promediacao/features/requests/domain/request_models.dart';
import 'package:promediacao/features/requests/domain/response_models.dart';

import '../requests/fake_extraction_engine.dart';
import '../requests/fake_requests_repository.dart';
import '../requests/fake_responses_repository.dart';
import 'client_requests_test_helpers.dart';
import 'fake_document_picker.dart';

const _id = FakeResponsesRepository.requestId;
const _route = '/cliente/pedidos/$_id';
const _cc = FakeResponsesRepository.itemCc;
const _carta = FakeResponsesRepository.itemCarta;
const _morada = FakeResponsesRepository.itemMorada;
const _wishes = 'i-wishes';

FakeRequestsRepository _with(RequestDetail d) =>
    FakeRequestsRepository()..details[d.id] = d;

RequestDetail _detail({RequestStage stage = RequestStage.created}) =>
    detail(id: _id, stage: stage);

ResponseFile _file(String link, String name, {bool sent = false}) =>
    ResponseFile(
      linkId: link,
      fileId: 'file-$link',
      name: name,
      mimeType: name.endsWith('.pdf') ? FileMime.pdf : FileMime.jpeg,
      sizeBytes: 820 * 1024,
      addedAt: DateTime.utc(2026, 11, 29, 9),
      fromArchive: false,
      storagePath: 'u/$link.jpg',
      sent: sent,
    );

ResponseRow _doc(String id, String label, {List<ResponseFile>? files}) =>
    ResponseRow(
      kind: ResponseRowKind.item,
      requestItemId: id,
      position: 1,
      itemKind: ItemKind.document,
      label: label,
      state: files == null
          ? ItemResponseState.toAnswer
          : ItemResponseState.answered,
      files: files ?? const [],
    );

ResponseRow _data(String id, String label, {String? text}) => ResponseRow(
  kind: ResponseRowKind.item,
  requestItemId: id,
  position: 3,
  itemKind: ItemKind.data,
  label: label,
  state: text == null ? ItemResponseState.toAnswer : ItemResponseState.answered,
  textValue: text,
  textUpdatedAt: text == null ? null : DateTime.utc(2026, 11, 30, 10, 42),
  files: const [],
);

/// Tudo respondido (Dado de coberturas incluído).
FakeResponsesRepository _complete() => FakeResponsesRepository(
  rows: [
    _doc(
      _cc,
      'Dados do tomador (Cartão de Cidadão)',
      files: [_file('p1', 'cc.jpg')],
    ),
    _doc(_carta, 'Carta de condução', files: [_file('p2', 'carta.pdf')]),
    _data(_morada, 'Morada', text: 'Rua de Santa Catarina, 312'),
  ],
  progressRow: FakeResponsesRepository.sampleProgress(answered: 3),
);

Future<void> _tap(WidgetTester tester, Finder f) async {
  await tester.ensureVisible(f);
  await tester.pump();
  await tester.tap(f);
  await tester.pump();
}

Future<void> _upload(
  WidgetTester tester, {
  required FakeExtractionEngine engine,
  required FakeResponsesRepository responses,
  required String name,
  Size size = const Size(390, 844),
  FakeRequestsRepository? requests,
}) async {
  final picker = FakeDocumentPicker()
    ..next = [PickedDocument.bytes(name, jpegBytes())];
  await pumpClient(
    tester,
    requests: requests ?? _with(_detail()),
    location: _route,
    responses: responses,
    picker: picker,
    engine: engine,
    size: size,
  );
  await _tap(tester, find.text(RespondCopy.chooseFile).first);
  await tester.pumpAndSettle();
}

/// Motor cuja verificação rápida só acaba quando o teste deixa, e que diz
/// que demorou mais de 5 s (para o toast).
class _SlowEngine extends FakeExtractionEngine {
  _SlowEngine(this.result);

  final FileCheck result;
  final gate = Completer<void>();

  @override
  Future<FileCheck> quickCheck(
    ExtractionInput input, {
    DocFamily? expected,
  }) async {
    await gate.future;
    return result;
  }
}

void main() {
  group('Coberturas: compor e reconstruir', () {
    final types = {
      'automovel': ('Coberturas pretendidas', 10),
      'acidentes_pessoais': ('Coberturas pretendidas', 8),
      'saude': ('Coberturas e capitais pretendidos', 8),
    };
    for (final e in types.entries) {
      test('${e.key}: compor e reconstruir devolve o mesmo', () {
        final set = CoverageWishes.forItem(typeCode: e.key, label: e.value.$1)!;
        expect(set.options, hasLength(e.value.$2));
        for (final o in set.options) {
          expect(o.name, isNot(contains(';')));
          expect(o.name.endsWith('.'), isFalse);
        }
        // Escolhas fora de ordem: o texto leva-as pela ordem da lista.
        final ids = {set.options.last.id, set.options.first.id};
        final text = CoverageWishes.compose(set, ids, 'Quem conduz sou eu.');
        expect(
          text,
          'Escolhas da lista: ${set.options.first.name}; '
          '${set.options.last.name}.\nQuem conduz sou eu.',
        );
        final back = CoverageWishes.parse(set, text);
        expect(back.ids, ids);
        expect(back.free, 'Quem conduz sou eu.');
        // Todas as opções, sem texto livre.
        final all = {for (final o in set.options) o.id};
        final onlyLine = CoverageWishes.compose(set, all, '');
        expect(onlyLine.contains('\n'), isFalse);
        expect(CoverageWishes.parse(set, onlyLine).ids, all);
      });
    }

    test('"Não sei…" é exclusiva e texto da 003 fica todo no campo', () {
      final set = CoverageWishes.forItem(
        typeCode: 'automovel',
        label: 'Coberturas pretendidas',
      )!;
      final t = CoverageWishes.compose(set, {'nao_sei', 'vidros'}, 'Obrigado');
      expect(
        t,
        'Escolhas da lista: Não sei, quero que me aconselhem.\nObrigado',
      );
      expect(CoverageWishes.parse(set, t).ids, {'nao_sei'});
      const legacy = 'Danos próprios com franquia de 2%.';
      final r = CoverageWishes.parse(set, legacy);
      expect(r.ids, isEmpty);
      expect(r.free, legacy);
      // Uma parte desconhecida: nada se marca e nada se perde.
      const odd = 'Escolhas da lista: Vidros partidos; Coisa antiga.\nTexto';
      final o = CoverageWishes.parse(set, odd);
      expect(o.ids, isEmpty);
      expect(o.free, odd);
      // Fora dos tipos com lista não há campo de coberturas.
      expect(
        CoverageWishes.forItem(
          typeCode: 'habitacao',
          label: 'Coberturas pretendidas',
        ),
        isNull,
      );
    });

    testWidgets('marcar grava o texto; "Não sei…" desmarca as outras', (
      tester,
    ) async {
      final responses = FakeResponsesRepository(
        rows: [_data(_wishes, 'Coberturas pretendidas')],
        progressRow: FakeResponsesRepository.sampleProgress(),
      );
      await pumpClient(
        tester,
        requests: _with(_detail()),
        location: _route,
        responses: responses,
        size: const Size(390, 844),
      );
      expect(find.text('Ideias para decidir'), findsOneWidget);
      await _tap(tester, find.text('Assistência em viagem'));
      await _tap(tester, find.text('Vidros partidos'));
      await tester.pump(const Duration(seconds: 2));
      expect(
        responses.savedText[_wishes],
        'Escolhas da lista: Vidros partidos; Assistência em viagem.',
      );
      await _tap(tester, find.text('Não sei, quero que me aconselhem'));
      await tester.pump(const Duration(seconds: 2));
      expect(
        responses.savedText[_wishes],
        'Escolhas da lista: Não sei, quero que me aconselhem.',
      );
      bool checked(String id) =>
          tester.widget<CheckRow>(find.byKey(ValueKey('wish-$id'))).checked;
      expect(checked('vidros'), isFalse);
      expect(checked('nao_sei'), isTrue);
      await _tap(tester, find.text('Furto ou roubo'));
      expect(checked('nao_sei'), isFalse);
      await tester.enterText(find.byType(TextField), 'Quem conduz sou eu.');
      await tester.pump(const Duration(seconds: 2));
      expect(
        responses.savedText[_wishes],
        'Escolhas da lista: Furto ou roubo.\nQuem conduz sou eu.',
      );
      expect(find.textContaining('Guardado às'), findsOneWidget);
    });

    testWidgets('ao reabrir, reconstrói as escolhas e o texto', (tester) async {
      final responses = FakeResponsesRepository(
        rows: [
          _data(
            _wishes,
            'Coberturas pretendidas',
            text:
                'Escolhas da lista: Furto ou roubo; Incêndio.\nPago menos por mês.',
          ),
        ],
        progressRow: FakeResponsesRepository.sampleProgress(answered: 1),
      );
      await pumpClient(
        tester,
        requests: _with(_detail()),
        location: _route,
        responses: responses,
        size: const Size(390, 844),
      );
      bool checked(String id) =>
          tester.widget<CheckRow>(find.byKey(ValueKey('wish-$id'))).checked;
      expect(checked('furto_roubo'), isTrue);
      expect(checked('incendio'), isTrue);
      expect(checked('vidros'), isFalse);
      expect(find.text('Pago menos por mês.'), findsOneWidget);
    });

    testWidgets('falha ao guardar: Não guardado com Tentar de novo', (
      tester,
    ) async {
      final responses =
          FakeResponsesRepository(
              rows: [_data(_wishes, 'Coberturas pretendidas')],
              progressRow: FakeResponsesRepository.sampleProgress(),
            )
            ..failNext['saveItemAnswer'] = const ResponseFailure(
              ResponseFailureKind.storageRejected,
            );
      await pumpClient(
        tester,
        requests: _with(_detail()),
        location: _route,
        responses: responses,
        size: const Size(390, 844),
      );
      await _tap(tester, find.text('Vidros partidos'));
      await tester.pump(const Duration(seconds: 2));
      await tester.pumpAndSettle();
      expect(find.text(RespondCopy.wishesNotSaved), findsOneWidget);
      expect(find.textContaining('Não guardado'), findsWidgets);
      await _tap(tester, find.text(RespondCopy.retry));
      await tester.pumpAndSettle();
      expect(
        responses.savedText[_wishes],
        'Escolhas da lista: Vidros partidos.',
      );
      expect(find.text(RespondCopy.wishesNotSaved), findsNothing);
    });
  });

  group('Verificação no envio', () {
    testWidgets(
      'dúvida: "Carregar outra" e "Manter esta"; manter dá Com aviso',
      (tester) async {
        final engine = FakeExtractionEngine()
          ..quick['Traseira.jpg'] = const FileCheck(
            issues: [CheckIssue.desfocada],
          );
        final responses = FakeResponsesRepository();
        await _upload(
          tester,
          engine: engine,
          responses: responses,
          name: 'Traseira.jpg',
        );
        expect(
          find.textContaining(
            'Carregado · à espera da sua escolha',
            findRichText: true,
          ),
          findsOneWidget,
        );
        expect(find.text('A foto parece desfocada.'), findsOneWidget);
        expect(find.text('Carregar outra'), findsOneWidget);
        // A dúvida não desativa o envio por si só (D14): falta só o resto.
        await _tap(tester, find.text('Manter esta'));
        await tester.pumpAndSettle();
        expect(
          find.textContaining('Com aviso', findRichText: true),
          findsOneWidget,
        );
        expect(
          find.text('A foto parece desfocada. Manteve esta foto.'),
          findsOneWidget,
        );
        expect(find.textContaining('· com aviso'), findsOneWidget);
        expect(responses.checkMarks.values, contains(CheckKind.desfocada));
      },
    );

    testWidgets('bloqueio: Retirado, sem Manter e o envio diz porquê', (
      tester,
    ) async {
      final engine = FakeExtractionEngine()
        ..quick['Pequena.jpg'] = const FileCheck(
          issues: [CheckIssue.resolucao],
        );
      await _upload(
        tester,
        engine: engine,
        responses: FakeResponsesRepository(),
        name: 'Pequena.jpg',
      );
      expect(
        find.textContaining('Retirado', findRichText: true),
        findsOneWidget,
      );
      expect(
        find.text('A foto tem pouca resolução para se ler.'),
        findsOneWidget,
      );
      expect(find.textContaining('Retirámos este ficheiro'), findsOneWidget);
      expect(find.text('Carregar outro'), findsOneWidget);
      expect(find.text('Manter esta'), findsNothing);
      // Resolução não depende do documento: sem saída para o mediador.
      expect(find.textContaining('Fale com o seu mediador'), findsNothing);
      expect(find.textContaining('precisa de outro ficheiro'), findsOneWidget);
      final send = tester.widget<PrimaryButton>(
        find.widgetWithText(PrimaryButton, RespondCopy.send),
      );
      expect(send.onPressed, isNull);
      final nameText = tester.widget<Text>(find.text('Pequena.jpg'));
      expect(nameText.style?.decoration, TextDecoration.lineThrough);
    });

    testWidgets('bloqueio por validade: saída com telefone e email', (
      tester,
    ) async {
      final engine = FakeExtractionEngine()
        ..quick['CC.jpg'] = const FileCheck(
          issues: [CheckIssue.ccForaValidade],
        );
      final responses = FakeResponsesRepository()
        ..contacts = const RequestContacts(
          officeName: 'Ribeira Seguros',
          mediatorName: 'Ana Martins',
          mediatorEmail: 'ana.martins@ribeira.exemplo.pt',
          mediatorPhone: '912 345 678',
        );
      await _upload(
        tester,
        engine: engine,
        responses: responses,
        name: 'CC.jpg',
      );
      expect(
        find.text(
          'Acha que está correto? Fale com Ana Martins, do escritório Ribeira Seguros.',
        ),
        findsOneWidget,
      );
      expect(find.text('912 345 678'), findsOneWidget);
      expect(
        tester.getSemantics(find.text('912 345 678')).flagsCollection.isLink,
        isTrue,
      );
      expect(find.text('ana.martins@ribeira.exemplo.pt'), findsOneWidget);
    });

    testWidgets('CC: o lado lido aparece no metadado', (tester) async {
      final engine = FakeExtractionEngine()
        ..quick['CC frente.jpg'] = FileCheck(
          sidesReliable: true,
          reading: ReadingResult(
            docType: 'cc_frente',
            status: ReadingStatus.lido,
            ccEvidence: const CcEvidence(
              frontName: true,
              frontBirth: true,
              frontDocNumber: true,
              frontWords: 5,
            ),
          ),
        );
      await _upload(
        tester,
        engine: engine,
        responses: FakeResponsesRepository(),
        name: 'CC frente.jpg',
      );
      expect(
        find.textContaining(RegExp(r'^JPG.*frente'), findRichText: true),
        findsOneWidget,
      );
      expect(
        find.textContaining('Verificado', findRichText: true),
        findsOneWidget,
      );
    });

    testWidgets('.doc antigo: Não carregado, sem subir nada', (tester) async {
      final picker = FakeDocumentPicker()
        ..next = [PickedDocument.bytes('CC Maria.doc', docBytes())];
      await pumpClient(
        tester,
        requests: _with(_detail()),
        location: _route,
        responses: FakeResponsesRepository(),
        picker: picker,
        size: const Size(390, 844),
      );
      await _tap(tester, find.text(RespondCopy.chooseFile).first);
      await tester.pumpAndSettle();
      expect(
        find.textContaining('Não carregado', findRichText: true),
        findsOneWidget,
      );
      expect(
        find.text('Os ficheiros .doc antigos não se abrem aqui.'),
        findsOneWidget,
      );
      expect(
        find.text('Guarde como PDF ou .docx e volte a carregar.'),
        findsOneWidget,
      );
      expect(find.text('Carregar outro'), findsOneWidget);
    });

    testWidgets('Word convertido: uma linha com as imagens', (tester) async {
      final engine = FakeExtractionEngine()
        ..word['CC Maria.docx'] = WordConversion(
          completed: true,
          images: [
            ConvertedImage(name: 'word/media/image1.png', jpeg: jpegBytes()),
            ConvertedImage(name: 'word/media/image2.png', jpeg: jpegBytes(20)),
          ],
        );
      final picker = FakeDocumentPicker()
        ..next = [PickedDocument.bytes('CC Maria.docx', docxBytes())];
      await pumpClient(
        tester,
        requests: _with(_detail()),
        location: _route,
        responses: FakeResponsesRepository(),
        picker: picker,
        engine: engine,
        size: const Size(390, 844),
      );
      await _tap(tester, find.text(RespondCopy.chooseFile).first);
      await tester.pumpAndSettle();
      expect(find.text('CC Maria.docx'), findsOneWidget);
      expect(
        find.textContaining('Convertido de Word: 2 imagens'),
        findsOneWidget,
      );
      expect(find.textContaining('Imagem 1'), findsOneWidget);
      expect(find.textContaining('Imagem 2'), findsOneWidget);
    });

    testWidgets('confirmação antes de enviar: lista, Rever e Enviar assim', (
      tester,
    ) async {
      final engine = FakeExtractionEngine()
        ..quick['Traseira.jpg'] = const FileCheck(
          issues: [CheckIssue.desfocada],
        );
      final responses = _complete();
      await _upload(
        tester,
        engine: engine,
        responses: responses,
        name: 'Traseira.jpg',
      );
      // Dúvida por decidir: o botão fica ativo (D14).
      final send = find.widgetWithText(PrimaryButton, RespondCopy.send);
      expect(tester.widget<PrimaryButton>(send).onPressed, isNotNull);
      await _tap(tester, send);
      await tester.pumpAndSettle();
      expect(
        find.text('Tem a certeza de que enviou todos os documentos?'),
        findsOneWidget,
      );
      expect(
        find.textContaining('Traseira.jpg: a foto parece desfocada.'),
        findsOneWidget,
      );
      // Um diálogo só: a confirmação da 003 não aparece.
      expect(find.textContaining('Enviar ao escritório Ribeira'), findsNothing);
      await tester.tap(find.text('Rever documentos'));
      await tester.pumpAndSettle();
      expect(find.text('Rever documentos'), findsNothing);
      expect(responses.count('submit'), 0);

      await _tap(tester, send);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Enviar assim'));
      await tester.pumpAndSettle();
      expect(responses.count('submit'), 1);
      expect(find.textContaining('Enviado ao escritório'), findsWidgets);
    });

    testWidgets('sem avisos, a confirmação é a da 003', (tester) async {
      await pumpClient(
        tester,
        requests: _with(_detail()),
        location: _route,
        responses: _complete(),
        size: const Size(390, 844),
      );
      await _tap(tester, find.widgetWithText(PrimaryButton, RespondCopy.send));
      await tester.pumpAndSettle();
      expect(
        find.text(RespondCopy.confirmTitle('Ribeira Seguros')),
        findsOneWidget,
      );
      expect(find.text('Rever documentos'), findsNothing);
    });
  });

  group('Itens pedidos de novo', () {
    testWidgets('motivo, enviado antes e botão desativado a contar', (
      tester,
    ) async {
      final responses =
          FakeResponsesRepository(
              rows: [
                _doc(
                  _cc,
                  'Dados do tomador (Cartão de Cidadão)',
                  files: [_file('p1', 'CC verso.jpg', sent: true)],
                ),
                _doc(
                  _carta,
                  'Carta de condução',
                  files: [_file('p2', 'carta.pdf', sent: true)],
                ),
                _data(_morada, 'Morada', text: 'Rua de Santa Catarina'),
              ],
              progressRow: FakeResponsesRepository.sampleProgress(
                answered: 3,
                stage: RequestStage.documentsSent,
                sentAt: DateTime.utc(2026, 11, 29, 11, 5),
              ),
            )
            ..reopened = [
              ReopenedItem(
                requestItemId: _cc,
                position: 1,
                kind: ItemKind.document,
                label: 'Dados do tomador (Cartão de Cidadão)',
                note: 'Não conseguimos ler a foto do verso.',
                requestedByName: 'Ana Martins',
                reopenedAt: DateTime.utc(2026, 11, 30, 15, 10),
                newFileCount: 0,
                ready: false,
              ),
            ];
      await pumpClient(
        tester,
        requests: _with(_detail(stage: RequestStage.documentsSent)),
        location: _route,
        responses: responses,
        size: const Size(390, 844),
      );
      expect(
        find.text('O escritório Ribeira Seguros pediu de novo 1 item.'),
        findsOneWidget,
      );
      expect(find.text('Pedido de novo'), findsOneWidget);
      expect(find.text('Motivo de Ana Martins'), findsOneWidget);
      expect(find.text('Não conseguimos ler a foto do verso.'), findsOneWidget);
      expect(
        find.textContaining('Enviado antes: CC verso.jpg'),
        findsOneWidget,
      );
      expect(find.text('Documento · Por enviar de novo'), findsOneWidget);
      expect(find.text('Já enviado'), findsOneWidget);
      expect(find.text('0 de 1 enviados de novo'), findsOneWidget);
      expect(find.text('Faltam 1 itens.'), findsNothing);
      expect(find.text('Falta 1\u00A0item.'), findsOneWidget);
      final send = tester.widget<PrimaryButton>(
        find.widgetWithText(PrimaryButton, RespondCopy.send),
      );
      expect(send.onPressed, isNull);
    });
  });

  group('Toast do fim das verificações', () {
    Future<_SlowEngine> run(WidgetTester tester, FileCheck result) async {
      final engine = _SlowEngine(result);
      final picker = FakeDocumentPicker()
        ..next = [PickedDocument.bytes('carta.jpg', jpegBytes())];
      await pumpClient(
        tester,
        requests: _with(_detail()),
        location: _route,
        responses: FakeResponsesRepository(),
        picker: picker,
        engine: engine,
        size: const Size(390, 420),
      );
      await _tap(tester, find.text(RespondCopy.chooseFile).at(1));
      await tester.pump();
      await tester.pump();
      // O cliente volta ao topo: o ficheiro fica fora da janela.
      tester
          .state<ScrollableState>(find.byType(Scrollable).first)
          .position
          .jumpTo(0);
      await tester.pump();
      // O tempo conta-se com o relógio real: a verificação demora > 5 s.
      if (result.elapsed > const Duration(seconds: 5)) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 5100)),
        );
      }
      engine.gate.complete();
      await tester.pumpAndSettle(const Duration(milliseconds: 100));
      return engine;
    }

    testWidgets('mais de 5 s e fora da janela: um toast', (tester) async {
      await run(tester, const FileCheck(elapsed: Duration(seconds: 6)));
      expect(find.byType(StatusToast), findsOneWidget);
      expect(find.text('Documentos verificados.'), findsOneWidget);
    });

    testWidgets('com atenção: aponta com Ver', (tester) async {
      await run(
        tester,
        const FileCheck(
          issues: [CheckIssue.desfocada],
          elapsed: Duration(seconds: 6),
        ),
      );
      expect(find.text('1 documento precisa da sua atenção.'), findsOneWidget);
      expect(find.text('Ver'), findsOneWidget);
    });

    testWidgets('rápida (menos de 5 s): sem toast', (tester) async {
      await run(tester, const FileCheck(elapsed: Duration(seconds: 1)));
      expect(find.byType(StatusToast), findsNothing);
    });
  });

  group('Tamanhos e escala 1.3', () {
    for (final e in sizes.entries) {
      for (final scale in [1.0, 1.3]) {
        testWidgets('dúvida, bloqueio e coberturas em ${e.key} x$scale', (
          tester,
        ) async {
          tester.platformDispatcher.textScaleFactorTestValue = scale;
          addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
          final engine = FakeExtractionEngine()
            ..quick['a.jpg'] = const FileCheck(issues: [CheckIssue.desfocada])
            ..quick['b.jpg'] = const FileCheck(
              issues: [CheckIssue.ccForaValidade],
            );
          final responses =
              FakeResponsesRepository(
                  rows: [
                    _doc(_cc, 'Dados do tomador (Cartão de Cidadão)'),
                    _doc(_carta, 'Carta de condução'),
                    _data(_wishes, 'Coberturas pretendidas'),
                  ],
                  progressRow: FakeResponsesRepository.sampleProgress(),
                )
                ..contacts = const RequestContacts(
                  officeName: 'Ribeira Seguros',
                  mediatorName: 'Ana Martins',
                  mediatorEmail: 'ana.martins@ribeira.exemplo.pt',
                  mediatorPhone: '912 345 678',
                );
          final picker = FakeDocumentPicker()
            ..next = [PickedDocument.bytes('a.jpg', jpegBytes())];
          await pumpClient(
            tester,
            requests: _with(_detail()),
            location: _route,
            responses: responses,
            picker: picker,
            engine: engine,
            size: e.value,
          );
          await _tap(tester, find.text(RespondCopy.chooseFile).first);
          await tester.pumpAndSettle();
          picker.next = [PickedDocument.bytes('b.jpg', jpegBytes())];
          await _tap(tester, find.text(RespondCopy.chooseFile).at(1));
          await tester.pumpAndSettle();
          expect(find.text('Manter esta'), findsOneWidget);
          expect(
            find.textContaining('Retirado', findRichText: true),
            findsOneWidget,
          );
          await _tap(tester, find.text('Não sei, quero que me aconselhem'));
          await tester.pumpAndSettle();
          expectNoLayoutErrors(tester);
        });
      }
    }
  });
}
