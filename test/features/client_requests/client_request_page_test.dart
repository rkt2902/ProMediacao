import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:promediacao/app/app_scope.dart';
import 'package:promediacao/app/connectivity.dart';
import 'package:promediacao/core/widgets/widgets.dart';
import 'package:promediacao/features/auth/application/session_controller.dart';
import 'package:promediacao/features/notifications/presentation/notifications_copy.dart';
import 'package:promediacao/features/client_requests/presentation/client_requests_copy.dart';
import 'package:promediacao/features/client_requests/presentation/file_row.dart';
import 'package:promediacao/features/client_requests/presentation/respond_bar.dart';
import 'package:promediacao/features/client_requests/presentation/respond_copy.dart';
import 'package:promediacao/features/client_requests/presentation/respond_skeleton.dart';
import 'package:promediacao/features/client_requests/presentation/upload_controls.dart';
import 'package:promediacao/features/requests/application/file_preparation.dart';
import 'package:promediacao/features/requests/domain/request_models.dart';
import 'package:promediacao/features/requests/domain/response_models.dart';

import '../requests/fake_requests_repository.dart';
import '../requests/fake_responses_repository.dart';
import 'client_requests_test_helpers.dart';
import 'fake_document_picker.dart';

const _id = FakeResponsesRepository.requestId;
const _route = '/cliente/pedidos/$_id';

FakeRequestsRepository _with(RequestDetail d) =>
    FakeRequestsRepository()..details[d.id] = d;

RequestDetail _detail({
  bool withdrawn = false,
  RequestStage stage = RequestStage.created,
}) => detail(id: _id, withdrawn: withdrawn, stage: stage);

ResponseFile _file(
  String link,
  String name, {
  bool sent = false,
  bool archive = false,
}) => ResponseFile(
  linkId: link,
  fileId: 'file-$link',
  name: name,
  mimeType: name.endsWith('.pdf') ? FileMime.pdf : FileMime.jpeg,
  sizeBytes: 820 * 1024,
  addedAt: DateTime.utc(2026, 11, 29, 9),
  fromArchive: archive,
  storagePath: 'u/$link.jpg',
  sent: sent,
);

/// Tudo respondido: dois documentos com ficheiro e a morada escrita.
List<ResponseRow> _answeredRows({bool sent = false}) => [
  ResponseRow(
    kind: ResponseRowKind.item,
    requestItemId: FakeResponsesRepository.itemCc,
    position: 1,
    itemKind: ItemKind.document,
    label: 'Dados do tomador (Cartão de Cidadão)',
    state: ItemResponseState.answered,
    files: [_file('l1', 'cc.jpg', sent: sent)],
  ),
  ResponseRow(
    kind: ResponseRowKind.item,
    requestItemId: FakeResponsesRepository.itemCarta,
    position: 2,
    itemKind: ItemKind.document,
    label: 'Carta de condução',
    state: ItemResponseState.answered,
    files: [_file('l2', 'carta.pdf', sent: sent)],
  ),
  ResponseRow(
    kind: ResponseRowKind.item,
    requestItemId: FakeResponsesRepository.itemMorada,
    position: 3,
    itemKind: ItemKind.data,
    label: 'Morada',
    state: ItemResponseState.answered,
    textValue: 'Rua de Santa Catarina, 312',
    textUpdatedAt: DateTime.utc(2026, 11, 30, 10, 42),
    files: const [],
  ),
];

FakeResponsesRepository _complete({bool sent = false}) =>
    FakeResponsesRepository(
      rows: _answeredRows(sent: sent),
      progressRow: FakeResponsesRepository.sampleProgress(
        answered: 3,
        stage: sent ? RequestStage.documentsSent : RequestStage.created,
        sentAt: sent ? DateTime.utc(2026, 11, 30, 10, 42) : null,
      ),
    );

Future<void> _tap(WidgetTester tester, Finder f) async {
  await tester.ensureVisible(f);
  await tester.pump();
  await tester.tap(f);
}

void main() {
  group('Responder: tamanhos', () {
    for (final e in sizes.entries) {
      testWidgets('nada respondido em ${e.key}', (tester) async {
        await pumpClient(
          tester,
          requests: _with(_detail()),
          location: _route,
          size: e.value,
        );
        expect(find.text('Automóvel'), findsOneWidget);
        expect(
          find.text('Pedido do escritório Ribeira Seguros'),
          findsOneWidget,
        );
        expect(find.text('Ana Martins'), findsOneWidget);
        expect(find.text('Etapa 1 de 4: Pedido criado'), findsOneWidget);
        expect(find.text('Mensagem de Ana Martins'), findsOneWidget);
        expect(find.textContaining('Bom dia, D. Maria'), findsOneWidget);
        expect(find.text('O que lhe pedem'), findsOneWidget);
        expect(find.text('Faltam os 3 itens.'), findsOneWidget);
        expect(find.text(RespondCopy.documents), findsOneWidget);
        expect(find.text(RespondCopy.dataGroup), findsOneWidget);
        expect(find.text('Carta de condução'), findsWidgets);
        expect(find.text('Morada'), findsWidgets);
        expect(find.textContaining('Documento · Por responder'), findsWidgets);
        expect(find.byType(StageStrip), findsOneWidget);
        expect(find.byType(MessageNote), findsOneWidget);
        // Enviar desativado, com a razão escrita.
        expect(find.text('Faltam 3\u00A0itens.'), findsOneWidget);
        final send = tester.widget<PrimaryButton>(
          find.widgetWithText(PrimaryButton, RespondCopy.send),
        );
        expect(send.onPressed, isNull);
        expectNoLayoutErrors(tester);
      });
    }

    testWidgets('largo: margem lateral com o progresso, sem barra fixa', (
      tester,
    ) async {
      await pumpClient(tester, requests: _with(_detail()), location: _route);
      expect(find.text(RespondCopy.yourProgress), findsOneWidget);
      expect(find.text('0 de 3'), findsOneWidget);
      expect(find.text(RespondCopy.missingHeader), findsOneWidget);
      expect(find.byType(RespondSideMargin), findsOneWidget);
      expect(find.text('0 de 3 respondidos'), findsNothing);
      // A margem fica à direita da coluna de 640.
      final margin = tester.getTopLeft(find.byType(RespondSideMargin));
      expect(margin.dx, greaterThan(640));
    });

    // C1: num navegador de PC o Flutter não liga o PrimaryScrollController ao
    // scroll; a margem lateral tem de ficar fixa na mesma.
    testWidgets('largo em Windows: a margem fica fixa ao descer', (
      tester,
    ) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.windows;
      try {
        await pumpClient(tester, requests: _with(_detail()), location: _route);
        final send = find.widgetWithText(PrimaryButton, RespondCopy.send);
        final scrollable = find.ancestor(
          of: find.byType(RespondSideMargin),
          matching: find.byWidgetPredicate(
            (w) => w is Scrollable && w.axis == Axis.vertical,
          ),
        );
        final position = tester
            .state<ScrollableState>(scrollable.first)
            .position;
        final top = tester.getTopLeft(scrollable.first).dy;
        final before = tester.getTopLeft(send).dy;
        position.jumpTo(800);
        await tester.pump();
        await tester.pump();
        final after = tester.getTopLeft(send).dy;
        expect(position.pixels, 800);
        // Continua dentro da janela e não desceu com o conteúdo (-800).
        expect(after, greaterThanOrEqualTo(top));
        expect(after, lessThan(tester.view.physicalSize.height));
        expect(after, greaterThan(before - 800));
      } finally {
        debugDefaultTargetPlatformOverride = null;
      }
    });

    testWidgets('compacto e médio: barra fixa com resumo e Enviar', (
      tester,
    ) async {
      await pumpClient(
        tester,
        requests: _with(_detail()),
        location: _route,
        size: const Size(390, 844),
      );
      expect(find.text('0 de 3 respondidos'), findsOneWidget);
      expect(find.byType(RespondSummaryBar), findsOneWidget);
      expect(find.byType(RespondSideMargin), findsNothing);
      final bar = tester.getRect(find.byType(RespondSummaryBar));
      expect(bar.bottom, greaterThan(700));
    });

    testWidgets('escala 1.3 em 390 e 320: sem erros de layout', (tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = 1.3;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      for (final w in [390.0, 320.0]) {
        await pumpClient(
          tester,
          requests: _with(_detail()),
          location: _route,
          size: Size(w, 800),
        );
        expectNoLayoutErrors(tester);
        await tester.pumpWidget(const SizedBox.shrink());
      }
    });
  });

  group('Responder: Dados', () {
    testWidgets('escrever grava sozinho, mostra "Guardado às" e o progresso', (
      tester,
    ) async {
      final responses = FakeResponsesRepository();
      await pumpClient(
        tester,
        requests: _with(_detail()),
        location: _route,
        responses: responses,
        size: const Size(390, 844),
      );
      await tester.ensureVisible(find.byType(TextField));
      await tester.enterText(find.byType(TextField), 'Rua do Teste, 1');
      await tester.pump();
      expect(find.text(RespondCopy.saving), findsOneWidget);
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpAndSettle();
      expect(
        responses.savedText[FakeResponsesRepository.itemMorada],
        isNotNull,
      );
      expect(find.textContaining('Guardado às'), findsOneWidget);
      expect(find.text('1 de 3 respondidos'), findsOneWidget);
      expect(find.text('Faltam 2 de 3 itens.'), findsOneWidget);
    });

    testWidgets('contador só a partir de 900 caracteres', (tester) async {
      await pumpClient(
        tester,
        requests: _with(_detail()),
        location: _route,
        size: const Size(390, 844),
      );
      await tester.ensureVisible(find.byType(TextField));
      await tester.enterText(find.byType(TextField), 'a' * 899);
      await tester.pump();
      expect(find.textContaining(' / 1000'), findsNothing);
      await tester.enterText(find.byType(TextField), 'a' * 912);
      await tester.pump();
      expect(find.text('912 / 1000'), findsOneWidget);
      await tester.enterText(find.byType(TextField), 'a' * 1001);
      await tester.pump();
      expect(find.text(RespondCopy.tooLong), findsOneWidget);
      await tester.pumpAndSettle();
    });

    testWidgets('Enter no campo não envia nada', (tester) async {
      final responses = _complete();
      await pumpClient(
        tester,
        requests: _with(_detail()),
        location: _route,
        responses: responses,
        size: const Size(390, 844),
      );
      await tester.ensureVisible(find.byType(TextField));
      await tester.tap(find.byType(TextField));
      await tester.testTextInput.receiveAction(TextInputAction.newline);
      await tester.pumpAndSettle();
      expect(responses.count('submit'), 0);
    });
  });

  group('Responder: ficheiros', () {
    testWidgets('"Carregado" só com a confirmação do servidor', (tester) async {
      final gate = Completer<void>();
      final storage = FakeFileStorage()..uploadGate = gate;
      final picker = FakeDocumentPicker()
        ..next = [PickedDocument.bytes('cc.jpg', jpegBytes())];
      final responses = FakeResponsesRepository();
      await pumpClient(
        tester,
        requests: _with(_detail()),
        location: _route,
        responses: responses,
        storage: storage,
        picker: picker,
        size: const Size(390, 844),
      );
      await _tap(tester, find.text(RespondCopy.chooseFile).first);
      await tester.pump();
      await tester.pump();
      expect(find.text('cc.jpg'), findsOneWidget);
      expect(find.textContaining('A enviar ·'), findsOneWidget);
      expect(find.text('Carregado'), findsNothing);
      expect(find.textContaining('A enviar 1 ficheiro'), findsWidgets);
      expect(find.text(RespondCopy.cancel), findsOneWidget);
      expect(find.text('A enviar 1 ficheiro…'), findsOneWidget);

      gate.complete();
      await tester.pumpAndSettle();
      expect(
        find.textContaining('Verificado', findRichText: true),
        findsOneWidget,
      );
      expect(find.textContaining('Respondido · 1 ficheiro'), findsOneWidget);
      expect(find.text(RespondCopy.replace), findsOneWidget);
      expect(find.text(RespondCopy.remove), findsOneWidget);
      expect(find.text('1 de 5 respondidos'), findsNothing);
      expect(find.text('1 de 3 respondidos'), findsOneWidget);
      expect(storage.uploads, hasLength(1));
      expect(responses.count('attachNewFile'), 1);
    });

    testWidgets('a falhar a ligação: Falhou com Tentar novamente', (
      tester,
    ) async {
      final storage = FakeFileStorage()
        ..failNextUpload = const ResponseFailure(ResponseFailureKind.network);
      final picker = FakeDocumentPicker()
        ..next = [PickedDocument.bytes('cc.jpg', jpegBytes())];
      final services = await pumpClient(
        tester,
        requests: _with(_detail()),
        location: _route,
        storage: storage,
        picker: picker,
        size: const Size(390, 844),
      );
      await _tap(tester, find.text(RespondCopy.chooseFile).first);
      await tester.pumpAndSettle();
      expect(find.textContaining('Não foi carregado'), findsOneWidget);
      expect(find.text('Carregado'), findsNothing);
      services.connectivity.reportReachable();
      await _tap(tester, find.text(RespondCopy.retry));
      await tester.pumpAndSettle();
      expect(
        find.textContaining('Verificado', findRichText: true),
        findsOneWidget,
      );
      expect(find.textContaining('Não foi carregado'), findsNothing);
    });

    testWidgets('formato recusado: mensagem com o nome e nada na caixa', (
      tester,
    ) async {
      final picker = FakeDocumentPicker()
        ..next = [
          PickedDocument.bytes('notas.txt', Uint8List.fromList([1])),
        ];
      await pumpClient(
        tester,
        requests: _with(_detail()),
        location: _route,
        picker: picker,
        size: const Size(390, 844),
      );
      await _tap(tester, find.text(RespondCopy.chooseFile).first);
      await tester.pumpAndSettle();
      expect(
        find.text(
          'notas.txt: formato não suportado. Use PDF, JPG, PNG ou HEIC.',
        ),
        findsOneWidget,
      );
      expect(find.byType(FileBox), findsNothing);
    });

    testWidgets('Remover sem diálogo apaga o ficheiro', (tester) async {
      final responses = _complete();
      final storage = FakeFileStorage();
      await pumpClient(
        tester,
        requests: _with(_detail()),
        location: _route,
        responses: responses,
        storage: storage,
        size: const Size(390, 844),
      );
      expect(find.text('cc.jpg'), findsOneWidget);
      await tester.ensureVisible(find.text(RespondCopy.remove).first);
      await _tap(tester, find.text(RespondCopy.remove).first);
      await tester.pumpAndSettle();
      expect(responses.count('removeRequestFile'), 1);
      expect(find.text('cc.jpg'), findsNothing);
      expect(storage.removals, isNotEmpty);
      expect(find.text('2 de 3 respondidos'), findsOneWidget);
    });

    testWidgets('sugestão do arquivo: Usar este documento', (tester) async {
      final responses = FakeResponsesRepository(
        suggestions: [
          ArchiveSuggestion(
            requestItemId: FakeResponsesRepository.itemCc,
            fileId: 'f-arq',
            originalName: 'Cartão de Cidadão - frente e verso.jpg',
            mimeType: FileMime.jpeg,
            sizeBytes: 800000,
            uploadedAt: DateTime.utc(2026, 11, 24),
            sourceTypeName: 'Saúde',
            sourceSentAt: DateTime.utc(2026, 11, 24),
          ),
        ],
      );
      await pumpClient(
        tester,
        requests: _with(_detail()),
        location: _route,
        responses: responses,
        size: const Size(390, 844),
      );
      expect(find.text(RespondCopy.suggestionTitle), findsOneWidget);
      expect(
        find.textContaining('enviado a 24 nov 2026 no pedido de Saúde'),
        findsOneWidget,
      );
      await _tap(tester, find.text(RespondCopy.useSuggestion));
      await tester.pumpAndSettle();
      expect(responses.count('attachArchiveFile'), 1);
      expect(find.textContaining('do seu dossiê'), findsOneWidget);
      expect(find.text(RespondCopy.suggestionTitle), findsNothing);
    });

    testWidgets('"Carregar outro" troca a sugestão pelos controlos', (
      tester,
    ) async {
      final responses = FakeResponsesRepository(
        suggestions: [
          ArchiveSuggestion(
            requestItemId: FakeResponsesRepository.itemCc,
            fileId: 'f-arq',
            originalName: 'cc.jpg',
            mimeType: FileMime.jpeg,
            sizeBytes: 1,
            uploadedAt: DateTime.utc(2026, 11, 24),
          ),
        ],
      );
      await pumpClient(
        tester,
        requests: _with(_detail()),
        location: _route,
        responses: responses,
        size: const Size(390, 844),
      );
      await _tap(tester, find.text(RespondCopy.uploadAnother));
      await tester.pumpAndSettle();
      expect(find.text(RespondCopy.suggestionTitle), findsNothing);
      expect(find.text(RespondCopy.chooseFile), findsNWidgets(2));
      expect(responses.count('attachArchiveFile'), 0);
    });

    testWidgets('câmara negada: aviso e Escolher ficheiro continua', (
      tester,
    ) async {
      final picker = FakeDocumentPicker()..cameraDenied = true;
      await pumpClient(
        tester,
        requests: _with(_detail()),
        location: _route,
        picker: picker,
        size: const Size(390, 844),
      );
      await _tap(tester, find.text(RespondCopy.takePhoto).first);
      await tester.pumpAndSettle();
      expect(find.text(RespondCopy.cameraDenied), findsOneWidget);
      expect(find.text(RespondCopy.chooseFile), findsWidgets);
    });

    testWidgets('desktop sem câmara: zona de largar', (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.macOS;
      addTearDown(() => debugDefaultTargetPlatformOverride = null);
      await pumpClient(tester, requests: _with(_detail()), location: _route);
      expect(find.text(RespondCopy.dropHere), findsNWidgets(2));
      expect(find.text(RespondCopy.takePhoto), findsNothing);
      expect(find.byType(UploadControls), findsNWidgets(2));
    });

    testWidgets('condições particulares cobrem os documentos', (tester) async {
      final rows = [
        const ResponseRow(
          kind: ResponseRowKind.conditions,
          position: 0,
          state: ItemResponseState.answered,
          files: [],
        ),
        ..._answeredRows().skip(0),
      ];
      // Condições com ficheiro; os dois documentos ficam cobertos.
      final cond = ResponseRow(
        kind: ResponseRowKind.conditions,
        position: 0,
        state: ItemResponseState.answered,
        files: [_file('lc', 'Condições particulares 2025.pdf')],
      );
      final covered = [
        for (final r in rows.skip(1))
          if (r.itemKind == ItemKind.document)
            ResponseRow(
              kind: r.kind,
              requestItemId: r.requestItemId,
              position: r.position,
              itemKind: r.itemKind,
              label: r.label,
              state: ItemResponseState.covered,
              files: r.files,
            )
          else
            r,
      ];
      await pumpClient(
        tester,
        requests: _with(_detail()),
        location: _route,
        responses: FakeResponsesRepository(
          rows: [cond, ...covered],
          progressRow: FakeResponsesRepository.sampleProgress(answered: 1),
        ),
        size: const Size(390, 844),
      );
      expect(find.text(RespondCopy.conditionsTitle), findsOneWidget);
      expect(find.textContaining(RespondCopy.covered), findsNWidgets(2));
      expect(find.text('Condições particulares 2025.pdf'), findsOneWidget);
      expect(find.textContaining('ficam cobertos'), findsOneWidget);
      // Os ficheiros dos itens cobertos ficam escondidos.
      expect(find.text('cc.jpg'), findsNothing);
      expectNoLayoutErrors(tester);
    });
  });

  group('Responder: enviar', () {
    testWidgets('tudo respondido: confirmar e passar a Enviado', (
      tester,
    ) async {
      final responses = _complete();
      await pumpClient(
        tester,
        requests: _with(_detail()),
        location: _route,
        responses: responses,
        size: const Size(390, 844),
      );
      expect(
        find.text('Tem tudo respondido. Reveja e envie ao escritório.'),
        findsOneWidget,
      );
      final send = find.widgetWithText(PrimaryButton, RespondCopy.send);
      expect(tester.widget<PrimaryButton>(send).onPressed, isNotNull);
      await tester.tap(send);
      await tester.pumpAndSettle();
      expect(
        find.text('Enviar ao escritório Ribeira Seguros?'),
        findsOneWidget,
      );
      expect(
        find.text(
          'Vai enviar o pedido de Automóvel: 2\u00A0documentos '
          '(2\u00A0ficheiros) e 1\u00A0dado.',
        ),
        findsOneWidget,
      );
      // "Rever antes" fecha sem enviar.
      await tester.tap(find.text(RespondCopy.review));
      await tester.pumpAndSettle();
      expect(responses.count('submit'), 0);

      await tester.tap(send);
      await tester.pumpAndSettle();
      await tester.tap(find.text(RespondCopy.confirmSend));
      await tester.pumpAndSettle();
      expect(responses.count('submit'), 1);
      expect(
        find.textContaining('Enviado ao escritório Ribeira Seguros a '),
        findsOneWidget,
      );
      expect(find.text(RespondCopy.sentDetail), findsOneWidget);
      expect(find.text('Etapa 2 de 4: Documentos enviados'), findsOneWidget);
      expect(find.text(RespondCopy.whatYouSent), findsOneWidget);
      // Leitura: sem controlos nem barra.
      expect(find.text(RespondCopy.chooseFile), findsNothing);
      expect(find.byType(RespondSummaryBar), findsNothing);
      expect(find.byType(TextField), findsNothing);
      expect(find.text(RespondCopy.delete), findsNWidgets(2));
      expect(find.text('Rua de Santa Catarina, 312'), findsOneWidget);
    });

    testWidgets('duplo toque em Enviar não envia duas vezes', (tester) async {
      final responses = _complete()..gates['submit'] = Completer<void>();
      await pumpClient(
        tester,
        requests: _with(_detail()),
        location: _route,
        responses: responses,
        size: const Size(390, 844),
      );
      await tester.tap(find.widgetWithText(PrimaryButton, RespondCopy.send));
      await tester.pumpAndSettle();
      await tester.tap(find.text(RespondCopy.confirmSend));
      await tester.pump();
      await tester.pump();
      expect(find.text(RespondCopy.confirmSending), findsOneWidget);
      expect(find.text(RespondCopy.review), findsOneWidget);
      // A folha não fecha enquanto o servidor não responde.
      await tester.tap(find.text(RespondCopy.confirmSending));
      await tester.pump();
      expect(responses.count('submit'), 1);
      responses.gates['submit']!.complete();
      await tester.pumpAndSettle();
      expect(responses.count('submit'), 1);
      expect(find.textContaining('Enviado ao escritório'), findsWidgets);
    });

    testWidgets('falha ao enviar: nada muda e Tentar de novo', (tester) async {
      final responses = _complete()
        ..failNext['submit'] = const ResponseFailure(
          ResponseFailureKind.unknown,
        );
      await pumpClient(
        tester,
        requests: _with(_detail()),
        location: _route,
        responses: responses,
        size: const Size(390, 844),
      );
      await tester.tap(find.widgetWithText(PrimaryButton, RespondCopy.send));
      await tester.pumpAndSettle();
      await tester.tap(find.text(RespondCopy.confirmSend));
      await tester.pumpAndSettle();
      // F2: a folha continua aberta, com o erro dentro e "Tentar de novo"
      // no botão de confirmar; nenhum aviso na cabeça da página.
      expect(find.byType(ConfirmSheet), findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(ConfirmSheet),
          matching: find.text(RespondCopy.submitFailed),
        ),
        findsOneWidget,
      );
      expect(find.text(RespondCopy.submitFailed), findsOneWidget);
      expect(find.text(RespondCopy.retry), findsOneWidget);
      expect(find.text(RespondCopy.confirmSend), findsNothing);
      // Nada mudou: o pedido continua por enviar, com os controlos.
      expect(find.text(RespondCopy.chooseFile), findsNWidgets(2));
      expect(find.text('3 de 3 respondidos'), findsOneWidget);

      // "Tentar de novo" repete o envio; com sucesso a folha fecha (F3: o
      // aviso "Enviado" fica à vista, não no topo fora da janela).
      await tester.tap(find.text(RespondCopy.retry));
      await tester.pumpAndSettle();
      expect(find.byType(ConfirmSheet), findsNothing);
      expect(find.text(RespondCopy.submitFailed), findsNothing);
      final sent = tester.getRect(
        find.textContaining('Enviado ao escritório').first,
      );
      expect(sent.top, greaterThanOrEqualTo(0));
      expect(sent.bottom, lessThanOrEqualTo(844));
    });

    testWidgets('servidor dá um item em falta: "Falta responder a …"', (
      tester,
    ) async {
      final responses = _complete()
        ..failNext['submit'] = const ResponseFailure(
          ResponseFailureKind.incomplete,
          itemIds: [FakeResponsesRepository.itemMorada],
        );
      await pumpClient(
        tester,
        requests: _with(_detail()),
        location: _route,
        responses: responses,
        size: const Size(390, 844),
      );
      await tester.tap(find.widgetWithText(PrimaryButton, RespondCopy.send));
      await tester.pumpAndSettle();
      await tester.tap(find.text(RespondCopy.confirmSend));
      await tester.pumpAndSettle();
      expect(find.text('Falta responder a Morada.'), findsOneWidget);
      expect(find.text(RespondCopy.goToItem), findsOneWidget);
    });

    testWidgets('já enviado noutro aparelho: passa a Enviado', (tester) async {
      final responses = _complete()
        ..failNext['submit'] = ResponseFailure(
          ResponseFailureKind.alreadySubmitted,
          sentAt: DateTime.utc(2026, 11, 30, 10, 42),
        );
      await pumpClient(
        tester,
        requests: _with(_detail()),
        location: _route,
        responses: responses,
        size: const Size(390, 844),
      );
      await tester.tap(find.widgetWithText(PrimaryButton, RespondCopy.send));
      await tester.pumpAndSettle();
      await tester.tap(find.text(RespondCopy.confirmSend));
      await tester.pumpAndSettle();
      expect(
        find.textContaining('Este pedido já foi enviado a'),
        findsOneWidget,
      );
      expect(find.text(RespondCopy.chooseFile), findsNothing);
    });

    testWidgets('acesso retirado ao enviar: "O pedido não foi enviado"', (
      tester,
    ) async {
      final responses = _complete()
        ..failNext['submit'] = const ResponseFailure(
          ResponseFailureKind.accessWithdrawn,
        );
      await pumpClient(
        tester,
        requests: _with(_detail()),
        location: _route,
        responses: responses,
        size: const Size(390, 844),
      );
      await tester.tap(find.widgetWithText(PrimaryButton, RespondCopy.send));
      await tester.pumpAndSettle();
      await tester.tap(find.text(RespondCopy.confirmSend));
      await tester.pumpAndSettle();
      expect(
        find.text(RespondCopy.notSentTitle('Ribeira Seguros')),
        findsOneWidget,
      );
      expect(find.text(RespondCopy.seeSharing), findsOneWidget);
      expect(find.text(RespondCopy.chooseFile), findsNothing);
      expect(find.byType(RespondSummaryBar), findsNothing);
    });
  });

  group('Responder: leitura, retirado e apagar', () {
    testWidgets('acesso retirado: carimbo, aviso e só estados', (tester) async {
      await pumpClient(
        tester,
        requests: _with(_detail(withdrawn: true)),
        location: _route,
        size: const Size(390, 844),
      );
      expect(find.text('ACESSO RETIRADO'), findsOneWidget);
      expect(find.text('Retirado a 26 nov 2026, 15:02'), findsOneWidget);
      expect(
        find.text(RespondCopy.withdrawnTitle('Ribeira Seguros')),
        findsOneWidget,
      );
      expect(find.text(RespondCopy.withdrawnDetail), findsOneWidget);
      expect(find.text(RespondCopy.seeSharing), findsOneWidget);
      expect(find.text(RespondCopy.chooseFile), findsNothing);
      expect(find.byType(TextField), findsNothing);
      expect(find.byType(RespondSummaryBar), findsNothing);
      expect(find.text('Carta de condução'), findsOneWidget);
      expect(find.textContaining('Etapa 1 de 4: Pedido criado'), findsNothing);
    });

    testWidgets('enviado: Apagar mostra "Está usado em" e apaga', (
      tester,
    ) async {
      final responses = _complete(sent: true)
        ..usages = [
          FileUsage(
            requestId: _id,
            typeName: 'Automóvel',
            officeName: 'Ribeira Seguros',
            stage: RequestStage.documentsSent,
            documentsSentAt: DateTime.utc(2026, 11, 30, 10, 42),
          ),
          const FileUsage(
            requestId: 'outro',
            typeName: 'Saúde',
            officeName: 'Gabinete Vale do Sousa',
            stage: RequestStage.created,
          ),
        ];
      final storage = FakeFileStorage();
      await pumpClient(
        tester,
        requests: _with(_detail(stage: RequestStage.documentsSent)),
        location: _route,
        responses: responses,
        storage: storage,
        size: const Size(390, 844),
      );
      expect(find.textContaining('Enviado ao escritório'), findsOneWidget);
      await tester.ensureVisible(find.text(RespondCopy.delete).first);
      await _tap(tester, find.text(RespondCopy.delete).first);
      await tester.pumpAndSettle();
      expect(find.text(RespondCopy.deleteTitle), findsOneWidget);
      expect(find.text(RespondCopy.usedIn), findsOneWidget);
      expect(find.text('Automóvel, Ribeira Seguros'), findsOneWidget);
      expect(find.text('Saúde, Gabinete Vale do Sousa'), findsOneWidget);
      expect(find.text('Por enviar'), findsWidgets);
      expect(find.text(RespondCopy.deleteWarning), findsOneWidget);
      await tester.tap(find.text(RespondCopy.deleteConfirm));
      await tester.pumpAndSettle();
      expect(responses.count('deleteMyFile'), 1);
      expect(storage.removals, isNotEmpty);
      expect(find.text(RespondCopy.deleteTitle), findsNothing);
    });

    testWidgets('apagar falhou: o documento continua e há mensagem', (
      tester,
    ) async {
      final responses = _complete(sent: true)
        ..failNext['deleteMyFile'] = const ResponseFailure(
          ResponseFailureKind.unknown,
        );
      await pumpClient(
        tester,
        requests: _with(_detail(stage: RequestStage.documentsSent)),
        location: _route,
        responses: responses,
        size: const Size(390, 844),
      );
      await tester.ensureVisible(find.text(RespondCopy.delete).first);
      await _tap(tester, find.text(RespondCopy.delete).first);
      await tester.pumpAndSettle();
      await tester.tap(find.text(RespondCopy.deleteConfirm));
      await tester.pumpAndSettle();
      expect(find.text(RespondCopy.deleteFailed), findsOneWidget);
      expect(find.text(RespondCopy.deleteTitle), findsOneWidget);
    });
  });

  group('Responder: estados', () {
    testWidgets('offline: razão, controlos desativados e escrever continua', (
      tester,
    ) async {
      final connectivity = AppConnectivity();
      await pumpClient(
        tester,
        requests: _with(_detail()),
        location: _route,
        responses: _complete(),
        connectivity: connectivity,
        size: const Size(390, 844),
      );
      connectivity.reportNetworkFailure();
      await tester.pump();
      expect(find.textContaining('Sem ligação à internet'), findsOneWidget);
      expect(find.text(RespondCopy.reasonOffline), findsOneWidget);
      expect(
        tester
            .widget<PrimaryButton>(
              find.widgetWithText(PrimaryButton, RespondCopy.send),
            )
            .onPressed,
        isNull,
      );
      // O campo de texto continua a aceitar escrita.
      await tester.ensureVisible(find.byType(TextField));
      await tester.enterText(find.byType(TextField), 'Outra morada');
      await tester.pump();
      expect(find.text('Outra morada'), findsOneWidget);
      await tester.pump(const Duration(seconds: 2));
      // F6: "Por guardar" com ícone, sem a palavra "grava".
      expect(find.text(RespondCopy.waitingConnection), findsOneWidget);
      expect(find.byIcon(Icons.cloud_off), findsWidgets);
    });

    testWidgets('F6: gravação falhada: erro com ícone, campo a erro e '
        'Tentar de novo', (tester) async {
      final responses = _complete();
      await pumpClient(
        tester,
        requests: _with(_detail()),
        location: _route,
        responses: responses,
        size: const Size(390, 844),
      );
      responses.failNext['saveItemAnswer'] = const ResponseFailure(
        ResponseFailureKind.unknown,
      );
      await tester.ensureVisible(find.byType(TextField));
      await tester.enterText(find.byType(TextField), 'Outra morada');
      await tester.pump(const Duration(seconds: 2));
      await tester.pumpAndSettle();
      expect(find.text(RespondCopy.dataNotSaved), findsOneWidget);
      expect(find.byIcon(Icons.error_outline), findsWidgets);
      expect(find.text(RespondCopy.retry), findsOneWidget);
      await tester.tap(find.text(RespondCopy.retry));
      await tester.pumpAndSettle();
      expect(find.text(RespondCopy.dataNotSaved), findsNothing);
      expect(find.textContaining('Guardado às'), findsWidgets);
    });

    testWidgets('a carregar: esqueleto', (tester) async {
      final repo = _with(_detail())..gate = Completer<void>();
      await pumpClient(tester, requests: repo, location: _route, settle: false);
      expect(find.byType(RespondSkeleton), findsOneWidget);
      repo.gate!.complete();
      await tester.pumpAndSettle();
      expect(find.byType(RespondSkeleton), findsNothing);
    });

    testWidgets('erro: mensagem e Tentar de novo', (tester) async {
      final repo = _with(_detail())
        ..failNext = const RequestFailure(RequestFailureKind.unknown);
      await pumpClient(tester, requests: repo, location: _route);
      expect(find.text(RespondCopy.loadFailed), findsOneWidget);
      await tester.tap(find.text(RespondCopy.loadRetry));
      await tester.pumpAndSettle();
      expect(find.text(RespondCopy.loadFailed), findsNothing);
      expect(find.text('Carta de condução'), findsWidgets);
    });

    testWidgets('não encontrado: explica e leva a Os meus pedidos', (
      tester,
    ) async {
      final repo = FakeRequestsRepository()..mine.add(myRequest('r-9'));
      await pumpClient(
        tester,
        requests: repo,
        location: '/cliente/pedidos/nao-existe',
      );
      expect(find.text(ClientRequestsCopy.notFoundTitle), findsOneWidget);
      await tester.tap(find.text(ClientRequestsCopy.seeMyRequests));
      await tester.pumpAndSettle();
      expect(find.text(RespondCopy.waitingTitle(1)), findsOneWidget);
    });

    testWidgets('regresso volta a Os meus pedidos', (tester) async {
      final repo = _with(_detail())..mine.add(myRequest(_id));
      await pumpClient(tester, requests: repo, location: _route);
      await tester.tap(find.text(RespondCopy.backToRequests));
      await tester.pumpAndSettle();
      expect(find.text(RespondCopy.waitingTitle(1)), findsOneWidget);
    });

    group('aviso de saída com uploads em curso', () {
      /// Pedido com um upload parado (o "Carregado" só chega com o gate).
      Future<(AppServices, Completer<void>, FakeFileStorage)> start(
        WidgetTester tester,
      ) async {
        final gate = Completer<void>();
        final storage = FakeFileStorage()..uploadGate = gate;
        final picker = FakeDocumentPicker()
          ..next = [PickedDocument.bytes('cc.jpg', jpegBytes())];
        final services = await pumpClient(
          tester,
          requests: _with(_detail())..mine.add(myRequest(_id)),
          location: _route,
          storage: storage,
          picker: picker,
          size: const Size(390, 844),
        );
        await _tap(tester, find.text(RespondCopy.chooseFile).first);
        await tester.pump();
        await tester.pump();
        expect(find.textContaining('A enviar ·'), findsOneWidget);
        return (services, gate, storage);
      }

      Future<void> settleSheet(WidgetTester tester) async {
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));
      }

      /// "Ficar" mantém o upload; depois o ponto de saída é repetido e
      /// "Sair" segue.
      Future<void> run(
        WidgetTester tester,
        Future<void> Function() exit,
        void Function(AppServices s) expectLeft,
      ) async {
        final (services, gate, storage) = await start(tester);
        await exit();
        await settleSheet(tester);
        expect(find.text(RespondCopy.leaveTitle), findsOneWidget);
        await tester.tap(find.text(RespondCopy.leaveStay));
        await settleSheet(tester);
        expect(find.text(RespondCopy.leaveTitle), findsNothing);
        expect(find.text(RespondCopy.cancel), findsOneWidget);
        expect(services.session.status, SessionStatus.signedIn);

        await exit();
        await settleSheet(tester);
        await tester.tap(
          find.descendant(
            of: find.byType(ConfirmSheet),
            matching: find.text(RespondCopy.leaveConfirm),
          ),
        );
        await tester.pumpAndSettle();
        expectLeft(services);
        if (!gate.isCompleted) gate.complete();
        await tester.pumpAndSettle();
        expect(storage.objects, isEmpty);
      }

      testWidgets('"Os meus pedidos"', (tester) async {
        await run(
          tester,
          () => _tap(tester, find.text(RespondCopy.backToRequests)),
          (_) => expect(find.text(RespondCopy.waitingTitle(1)), findsOneWidget),
        );
      });

      testWidgets('sino', (tester) async {
        await run(
          tester,
          () => _tap(tester, find.byType(NotificationBell)),
          (_) => expect(find.text(NotificationsCopy.title), findsWidgets),
        );
      });

      testWidgets('"Sair" da conta', (tester) async {
        await run(
          tester,
          () => _tap(tester, find.text('Sair').first),
          (s) => expect(s.session.status, isNot(SessionStatus.signedIn)),
        );
      });
    });

    testWidgets('limite de 5: texto em vez de acrescentar', (tester) async {
      final rows = [
        ResponseRow(
          kind: ResponseRowKind.item,
          requestItemId: FakeResponsesRepository.itemCc,
          position: 1,
          itemKind: ItemKind.document,
          label: 'Fotografias',
          state: ItemResponseState.answered,
          files: [for (var i = 0; i < 5; i++) _file('l$i', 'foto$i.jpg')],
        ),
      ];
      await pumpClient(
        tester,
        requests: _with(_detail()),
        location: _route,
        responses: FakeResponsesRepository(rows: rows),
        size: const Size(390, 844),
      );
      expect(find.text(RespondCopy.maxReached(5)), findsOneWidget);
      expect(find.text(RespondCopy.takePhoto), findsNothing);
    });
  });
}
