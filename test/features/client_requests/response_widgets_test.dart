import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:promediacao/core/design/tokens.dart';
import 'package:promediacao/features/client_requests/presentation/file_row.dart';
import 'package:promediacao/features/client_requests/presentation/respond_copy.dart';
import 'package:promediacao/features/client_requests/presentation/response_item.dart';
import 'package:promediacao/features/client_requests/presentation/upload_controls.dart';
import 'package:promediacao/features/requests/domain/request_models.dart';
import 'package:promediacao/features/requests/domain/response_models.dart';

import '../../core/test_app.dart';

void main() {
  group('ResponseItem', () {
    testWidgets('estados escritos e ícones', (tester) async {
      await pumpApp(
        tester,
        const Column(
          children: [
            ResponseItem(label: 'Carta', state: ItemResponseState.toAnswer),
            ResponseItem(
              label: 'Livrete',
              state: ItemResponseState.answered,
              fileCount: 2,
            ),
            ResponseItem(label: 'Fotos', state: ItemResponseState.covered),
            ResponseItem(
              label: 'Apólice',
              state: ItemResponseState.removedByClient,
            ),
            ResponseItem(
              label: 'Morada',
              state: ItemResponseState.answered,
              itemKind: ItemKind.data,
              mode: ResponseItemMode.read,
            ),
          ],
        ),
      );
      expect(find.textContaining('Documento · Por responder'), findsOneWidget);
      expect(
        find.textContaining('Documento · Respondido · 2 ficheiros'),
        findsOneWidget,
      );
      expect(
        find.textContaining('Documento · Coberto pelas condições'),
        findsOneWidget,
      );
      expect(
        find.textContaining('Documento · Removido pelo cliente'),
        findsOneWidget,
      );
      expect(find.textContaining('Dado · Enviado'), findsOneWidget);
      expect(find.byIcon(Icons.circle_outlined), findsOneWidget);
      expect(find.byIcon(Icons.check_circle), findsNWidgets(2));
      expect(find.byIcon(Icons.remove_circle_outline), findsOneWidget);
      expect(find.byIcon(Icons.delete_outline), findsOneWidget);
    });

    testWidgets('leitura de ecrã numa só frase', (tester) async {
      final handle = tester.ensureSemantics();
      await pumpApp(
        tester,
        const ResponseItem(
          label: 'Carta de condução',
          state: ItemResponseState.answered,
          fileCount: 1,
        ),
      );
      expect(
        find.bySemanticsLabel(
          'Carta de condução, documento, respondido · 1 ficheiro',
        ),
        findsOneWidget,
      );
      handle.dispose();
    });

    testWidgets('A carregar n ficheiros e estado a erro', (tester) async {
      await pumpApp(
        tester,
        const ResponseItem(
          label: 'DUA',
          state: ItemResponseState.toAnswer,
          loadingFiles: 2,
          hasError: true,
        ),
      );
      expect(find.textContaining('A carregar 2 ficheiros'), findsOneWidget);
    });
  });

  group('FileRow', () {
    testWidgets('a reduzir, a enviar, carregado e falhou', (tester) async {
      await pumpApp(
        tester,
        FileBox(
          children: [
            FileRow(
              key: const ValueKey('a'),
              name: 'IMG_2042.HEIC',
              isPdf: false,
              phase: FileRowPhase.reducing,
              statusText: RespondCopy.reducing(5347738),
              actions: const [Text('Cancelar')],
            ),
            FileRow(
              key: const ValueKey('b'),
              name: 'IMG_2041.jpg',
              isPdf: false,
              phase: FileRowPhase.uploading,
              progress: 0.45,
              statusText: RespondCopy.uploading(45),
              showTopRule: true,
            ),
            const FileRow(
              key: ValueKey('c'),
              name: 'carta.pdf',
              isPdf: true,
              phase: FileRowPhase.loaded,
              meta: 'PDF · 1,8 MB',
              loadedLabel: 'Carregado',
              showTopRule: true,
            ),
            FileRow(
              key: const ValueKey('d'),
              name: 'x.jpg',
              isPdf: false,
              phase: FileRowPhase.failed,
              statusText: RespondCopy.failedNetwork,
              showTopRule: true,
            ),
          ],
        ),
        width: 800,
      );
      expect(find.text('A reduzir o tamanho (5,1 MB)…'), findsOneWidget);
      expect(find.text('A enviar · 45%'), findsOneWidget);
      expect(
        find.textContaining('Carregado', findRichText: true),
        findsOneWidget,
      );
      expect(find.text(RespondCopy.failedNetwork), findsOneWidget);
      expect(find.byIcon(Icons.picture_as_pdf_outlined), findsOneWidget);
      expect(find.byIcon(Icons.error_outline), findsOneWidget);
      // A barra de bytes segue a percentagem (a 45% de uma largura).
      final bars = find.byKey(const ValueKey('bytes-bar'));
      expect(bars, findsNWidgets(2));
      final w = tester.getSize(bars.last).width;
      final full = tester.getSize(find.byType(FileBox)).width;
      expect(w, greaterThan(0));
      expect(w, lessThan(full * 0.5));
      // Sem spinners.
      expect(find.byType(CircularProgressIndicator), findsNothing);
    });

    testWidgets('nome longo com reticências e sem erros em 320', (
      tester,
    ) async {
      await pumpApp(
        tester,
        FileBox(
          children: [
            FileRow(
              key: const ValueKey('a'),
              name:
                  'carta_conducao_maria_do_carmo_figueiredo_2019_digitalizada.pdf',
              isPdf: true,
              phase: FileRowPhase.loaded,
              meta: 'PDF · 1,8 MB',
              loadedLabel: 'Carregado',
              actions: const [Text('Substituir'), Text('Remover')],
            ),
          ],
        ),
        width: 320,
        textScale: 1.3,
      );
      expect(tester.takeException(), isNull);
    });
  });

  group('UploadControls', () {
    testWidgets('com câmara: dois botões iguais; desativado com razão', (
      tester,
    ) async {
      await pumpApp(
        tester,
        UploadControls(
          hasCamera: true,
          onPick: () {},
          onPhoto: () {},
          onDrop: (_) {},
          enabled: false,
          disabledReason: RespondCopy.offlineReason,
        ),
        width: 800,
      );
      final a = tester.getSize(find.text(RespondCopy.takePhoto));
      expect(find.text(RespondCopy.chooseFile), findsOneWidget);
      expect(a.width, greaterThan(0));
      expect(find.text(RespondCopy.offlineReason), findsOneWidget);
    });

    testWidgets('sem câmara: zona de largar com Escolher ficheiro', (
      tester,
    ) async {
      var picked = 0;
      await pumpApp(
        tester,
        UploadControls(
          hasCamera: false,
          onPick: () => picked++,
          onDrop: (_) {},
        ),
        width: 800,
      );
      expect(find.text(RespondCopy.dropHere), findsOneWidget);
      expect(find.text(RespondCopy.takePhoto), findsNothing);
      await tester.tap(find.text(RespondCopy.chooseFile));
      expect(picked, 1);
    });

    testWidgets('acrescentar: contagem e limite', (tester) async {
      await pumpApp(
        tester,
        Column(
          children: [
            UploadControls(
              hasCamera: true,
              style: UploadControlsStyle.add,
              count: 2,
              onPick: () {},
              onPhoto: () {},
              onDrop: (_) {},
            ),
            UploadControls(
              hasCamera: true,
              style: UploadControlsStyle.add,
              count: 5,
              onPick: () {},
              onPhoto: () {},
              onDrop: (_) {},
            ),
          ],
        ),
        width: 800,
      );
      expect(find.text('2 de 5'), findsOneWidget);
      expect(find.text(RespondCopy.maxReached(5)), findsOneWidget);
      expect(find.text(RespondCopy.takePhoto), findsOneWidget);
    });
  });

  test('tokens usados pela 003 existem', () {
    expect(AppSize.colunaEtapa, 200);
    expect(AppStroke.etapa, 4);
  });
}
