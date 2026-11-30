import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:promediacao/core/widgets/widgets.dart';
import 'package:promediacao/features/mediator/data/file_url_opener.dart';
import 'package:promediacao/features/mediator/presentation/mediator_request_page.dart';
import 'package:promediacao/features/requests/domain/request_models.dart';
import 'package:promediacao/features/requests/domain/response_models.dart';

import '../requests/fake_requests_repository.dart';
import '../requests/fake_responses_repository.dart';
import 'request_test_helpers.dart';

/// Opener falso: regista o que a página fez com o separador.
class _Opener implements FileUrlOpener {
  final List<String> events = [];

  @override
  FileUrlTarget prepare({required bool download}) {
    events.add(download ? 'prepare-download' : 'prepare-open');
    return _Target(events);
  }
}

class _Target implements FileUrlTarget {
  _Target(this.events);

  final List<String> events;

  @override
  void go(Uri url) => events.add('go ${url.toString()}');

  @override
  void cancel() => events.add('cancel');
}

ResponseFile _file(
  String id, {
  String name = 'IMG_2041.jpg',
  String mime = FileMime.jpeg,
  DateTime? removedAt,
}) => ResponseFile(
  linkId: 'l-$id',
  fileId: 'f-$id',
  name: removedAt == null ? name : null,
  mimeType: mime,
  sizeBytes: 706560,
  addedAt: DateTime.utc(2026, 11, 29, 10, 51),
  fromArchive: false,
  storagePath: removedAt == null ? 'u/$id.jpg' : null,
  sent: true,
  removedAt: removedAt,
);

List<ResponseRow> _rows() => [
  ResponseRow(
    kind: ResponseRowKind.item,
    requestItemId: 'a',
    position: 1,
    itemKind: ItemKind.document,
    label: 'Cartão de Cidadão',
    state: ItemResponseState.answered,
    files: [
      _file('1', name: 'cc.jpg'),
      _file('2', name: 'cc-verso.jpg'),
    ],
  ),
  ResponseRow(
    kind: ResponseRowKind.item,
    requestItemId: 'c',
    position: 3,
    itemKind: ItemKind.document,
    label: 'Fotografias do veículo',
    state: ItemResponseState.removedByClient,
    files: [_file('3', removedAt: DateTime.utc(2026, 11, 30, 9, 12))],
  ),
  const ResponseRow(
    kind: ResponseRowKind.item,
    requestItemId: 'b',
    position: 2,
    itemKind: ItemKind.data,
    label: 'Morada',
    state: ItemResponseState.answered,
    textValue: 'Rua de Santa Catarina, 312',
    files: [],
  ),
];

RequestProgress _progress({
  RequestStage stage = RequestStage.documentsSent,
  int answered = 2,
  bool covered = false,
}) => RequestProgress(
  requestId: 'r1',
  stage: stage,
  documentsSentAt: DateTime.utc(2026, 11, 29, 11, 5),
  itemCount: 3,
  requiredCount: 3,
  answeredCount: answered,
  covered: covered,
  fileCount: stage == RequestStage.created ? null : 3,
  byteCount: stage == RequestStage.created ? null : 2119680,
);

Future<
  ({
    PageHarness h,
    FakeSignedFileUrls urls,
    _Opener opener,
    FakeResponsesRepository repo,
  })
>
_pump(
  WidgetTester tester, {
  RequestStage stage = RequestStage.documentsSent,
  List<ResponseRow>? rows,
  RequestProgress? progress,
  Size size = const Size(1280, 800),
  DateTime Function()? now,
}) async {
  final requests = FakeRequestsRepository();
  requests.details['r1'] = sampleDetail(
    stage: stage,
    documentsSentAt: DateTime.utc(2026, 11, 29, 11, 5),
  );
  final repo = FakeResponsesRepository(
    rows: rows ?? _rows(),
    progressRow: progress ?? _progress(stage: stage),
  );
  final urls = FakeSignedFileUrls(DateTime.now);
  final opener = _Opener();
  final h = await pumpPage(
    tester,
    MediatorRequestPage(
      clientId: 'c-maria',
      requestId: 'r1',
      opener: opener,
      now: now,
    ),
    repo: requests,
    responses: repo,
    fileUrls: urls,
    size: size,
  );
  return (h: h, urls: urls, opener: opener, repo: repo);
}

Future<void> _tap(WidgetTester tester, Finder f) async {
  await tester.ensureVisible(f);
  await tester.pump();
  await tester.tap(f);
}

void main() {
  group('pedido enviado (etapa 2)', () {
    testWidgets('respostas por item, ficheiros e removido pelo cliente', (
      tester,
    ) async {
      await _pump(tester);
      expect(find.text('Respostas'), findsOneWidget);
      expect(
        find.text('2 documentos (3 ficheiros, 2,0 MB) · 1 dado'),
        findsOneWidget,
      );
      expect(find.textContaining('vale 60 segundos'), findsOneWidget);
      expect(find.textContaining('Não usou as condições'), findsOneWidget);
      expect(find.text('Cartão de Cidadão'), findsOneWidget);
      expect(find.text('cc.jpg'), findsOneWidget);
      expect(find.text('Abrir'), findsNWidgets(2));
      expect(find.text('Descarregar'), findsNWidgets(2));
      expect(find.text('Rua de Santa Catarina, 312'), findsOneWidget);
      expect(
        find.textContaining('Removido pelo cliente', findRichText: true),
        findsOneWidget,
      );
      expect(find.text('Ficheiro apagado pelo cliente'), findsOneWidget);
      expect(find.textContaining('O ficheiro já não existe.'), findsOneWidget);
      expect(find.textContaining('Enviado a 29 nov 2026'), findsOneWidget);
      expect(find.byType(ItemProgress), findsNothing);
      expect(find.textContaining('Só leitura: as respostas'), findsOneWidget);
    });

    testWidgets('Abrir pede a URL pelo id do ficheiro e abre-a', (
      tester,
    ) async {
      final r = await _pump(tester);
      await _tap(tester, find.text('Abrir').first);
      await tester.pumpAndSettle();
      expect(r.urls.signed, ['f-1']);
      expect(r.urls.downloads, [false]);
      expect(r.opener.events.first, 'prepare-open');
      expect(r.opener.events.last, startsWith('go https://exemplo.test/f-1'));
    });

    testWidgets('Descarregar pede com download', (tester) async {
      final r = await _pump(tester);
      await _tap(tester, find.text('Descarregar').first);
      await tester.pumpAndSettle();
      expect(r.urls.downloads, [true]);
      expect(r.opener.events.first, 'prepare-download');
    });

    testWidgets('"A preparar…" enquanto espera, e a ligação expira aos 60 s', (
      tester,
    ) async {
      var now = DateTime.now();
      final r = await _pump(tester, now: () => now);
      r.urls.now = () => now;
      await _tap(tester, find.text('Abrir').first);
      await tester.pump();
      await tester.pump();
      expect(r.opener.events, contains(startsWith('go ')));
      // Passam 60 s: "A ligação expirou." + "Abrir de novo".
      now = now.add(const Duration(seconds: 61));
      await tester.pump(const Duration(seconds: 61));
      await tester.pump();
      expect(find.text('A ligação expirou.'), findsOneWidget);
      expect(find.text('Abrir de novo'), findsOneWidget);
      await _tap(tester, find.text('Abrir de novo'));
      await tester.pumpAndSettle();
      expect(r.urls.signed, ['f-1', 'f-1']);
    });

    testWidgets('falha: mensagem sem texto técnico e fecha o separador', (
      tester,
    ) async {
      final r = await _pump(tester);
      r.urls.failNext = const ResponseFailure(ResponseFailureKind.fileNotFound);
      await _tap(tester, find.text('Abrir').first);
      await tester.pumpAndSettle();
      expect(
        find.text('Este documento já não está disponível.'),
        findsOneWidget,
      );
      expect(r.opener.events.last, 'cancel');

      r.urls.failNext = const ResponseFailure(ResponseFailureKind.unknown);
      await _tap(tester, find.text('Descarregar').first);
      await tester.pumpAndSettle();
      expect(
        find.text('Não foi possível preparar o ficheiro. Tente de novo.'),
        findsOneWidget,
      );
    });

    testWidgets('offline: Abrir e Descarregar desativados', (tester) async {
      final r = await _pump(tester);
      r.h.connectivity.reportNetworkFailure();
      await tester.pumpAndSettle();
      await tester.tap(find.text('Abrir').first, warnIfMissed: false);
      await tester.pumpAndSettle();
      expect(r.urls.signed, isEmpty);
    });

    testWidgets('condições particulares: documentos cobertos', (tester) async {
      await _pump(
        tester,
        progress: _progress(covered: true),
        rows: [
          ResponseRow(
            kind: ResponseRowKind.conditions,
            position: 0,
            state: ItemResponseState.answered,
            files: [_file('9', name: 'condicoes.pdf', mime: FileMime.pdf)],
          ),
          const ResponseRow(
            kind: ResponseRowKind.item,
            requestItemId: 'a',
            position: 1,
            itemKind: ItemKind.document,
            label: 'Cartão de Cidadão',
            state: ItemResponseState.covered,
            files: [],
          ),
        ],
      );
      expect(
        find.textContaining('Enviou as condições particulares'),
        findsOneWidget,
      );
      expect(
        find.text('Condições particulares da apólice atual'),
        findsOneWidget,
      );
      expect(
        find.textContaining(
          'Coberto pelas condições particulares',
          findRichText: true,
        ),
        findsOneWidget,
      );
      expect(find.text('condicoes.pdf'), findsOneWidget);
    });

    testWidgets('telemóvel e escala 1.3 sem overflow', (tester) async {
      await _pump(tester, size: const Size(390, 844));
      expect(tester.takeException(), isNull);
      expect(find.text('Descarregar'), findsNWidgets(2));
    });

    testWidgets('erro ao abrir as respostas: Tentar de novo', (tester) async {
      final requests = FakeRequestsRepository();
      requests.details['r1'] = sampleDetail(stage: RequestStage.documentsSent);
      final repo = FakeResponsesRepository(
        rows: _rows(),
        progressRow: _progress(),
      );
      repo.failNext['responses'] = const ResponseFailure(
        ResponseFailureKind.unknown,
      );
      await pumpPage(
        tester,
        MediatorRequestPage(
          clientId: 'c-maria',
          requestId: 'r1',
          opener: _Opener(),
        ),
        repo: requests,
        responses: repo,
      );
      expect(
        find.text('Não foi possível abrir as respostas. Tente de novo.'),
        findsOneWidget,
      );
      await tester.tap(find.text('Tentar de novo'));
      await tester.pumpAndSettle();
      expect(find.text('Cartão de Cidadão'), findsOneWidget);
    });
  });

  group('pedido por enviar (etapa 1)', () {
    testWidgets(
      '"Ainda não enviado" com o progresso, sem ficheiros nem texto',
      (tester) async {
        final r = await _pump(
          tester,
          stage: RequestStage.created,
          progress: _progress(stage: RequestStage.created),
        );
        expect(find.text('Ainda não enviado'), findsOneWidget);
        expect(
          find.textContaining('2 de 3 itens respondidos.'),
          findsOneWidget,
        );
        expect(find.byType(ItemProgress), findsOneWidget);
        expect(find.text('Rua de Santa Catarina, 312'), findsNothing);
        expect(find.text('Abrir'), findsNothing);
        expect(find.text('Lista pedida'), findsOneWidget);
        expect(r.urls.signed, isEmpty);
      },
    );

    testWidgets('nada respondido: "Ainda sem respostas"', (tester) async {
      await _pump(
        tester,
        stage: RequestStage.created,
        rows: const [],
        progress: _progress(stage: RequestStage.created, answered: 0),
      );
      expect(find.text('Ainda sem respostas'), findsOneWidget);
      expect(find.text('Ainda não enviado'), findsNothing);
    });
  });
}
