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

void main() {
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
