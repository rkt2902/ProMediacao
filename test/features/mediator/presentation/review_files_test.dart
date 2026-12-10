// Ficheiros do pedido nas etapas 2 a 4: "Abrir" e "Descarregar" por URL de 60
// s, removidos pelo cliente e condições particulares (antes viviam em
// `request_responses_test.dart`, quando o pedido só mostrava respostas).
import 'package:flutter/gestures.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:promediacao/core/widgets/widgets.dart';
import 'package:promediacao/features/mediator/domain/review_failure.dart';
import 'package:promediacao/features/mediator/data/file_url_opener.dart';
import 'package:promediacao/features/mediator/presentation/mediator_request_page.dart';
import 'package:promediacao/features/requests/domain/request_models.dart';
import 'package:promediacao/features/requests/domain/response_models.dart';

import '../application/fake_review_repositories.dart';
import 'sheet_harness.dart';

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
  void go(Uri url) => events.add('go $url');

  @override
  void cancel() => events.add('cancel');
}

SheetEnv _env() {
  final env = SheetEnv();
  env.responses.rows = [
    ResponseRow(
      kind: ResponseRowKind.item,
      requestItemId: 'a',
      position: 1,
      itemKind: ItemKind.document,
      label: 'Cartão de Cidadão',
      state: ItemResponseState.answered,
      files: [sheetFile('1', 'cc.jpg'), sheetFile('2', 'cc-verso.jpg')],
    ),
    ResponseRow(
      kind: ResponseRowKind.item,
      requestItemId: 'c',
      position: 3,
      itemKind: ItemKind.document,
      label: 'Fotografias do veículo',
      state: ItemResponseState.removedByClient,
      files: [
        ResponseFile(
          linkId: 'l-3',
          fileId: '3',
          name: null,
          mimeType: FileMime.jpeg,
          addedAt: DateTime.utc(2026, 11, 29, 10, 51),
          fromArchive: false,
          sent: true,
          removedAt: DateTime.utc(2026, 11, 30, 9, 12),
        ),
      ],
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
  env.review.items = [
    reviewRow('a', 1, label: 'Cartão de Cidadão'),
    reviewRow('b', 2, label: 'Morada', kind: ItemKind.data),
    reviewRow('c', 3, label: 'Fotografias do veículo', answered: false),
  ];
  return env;
}

Future<({SheetHarness h, SheetEnv env, _Opener opener})> _pump(
  WidgetTester tester, {
  SheetEnv? env,
  Size size = const Size(1280, 800),
  double textScale = 1,
  DateTime Function()? now,
}) async {
  final e = env ?? _env();
  final opener = _Opener();
  final h = await pumpSheet(
    tester,
    MediatorRequestPage(
      clientId: 'c-maria',
      requestId: rid,
      opener: opener,
      now: now,
    ),
    e,
    size: size,
    textScale: textScale,
  );
  return (h: h, env: e, opener: opener);
}

Future<void> _tap(WidgetTester tester, Finder f) async {
  await tester.ensureVisible(f);
  await tester.pump();
  await tester.drag(
    find.byType(Scrollable).first,
    const Offset(0, 200),
    kind: PointerDeviceKind.touch,
  );
  await tester.pumpAndSettle();
  await tester.tap(f);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('itens com ficheiros, dado e removido pelo cliente', (
    tester,
  ) async {
    await _pump(tester);
    expect(find.text('cc.jpg'), findsOneWidget);
    expect(find.text('Abrir'), findsNWidgets(2));
    expect(find.text('Descarregar'), findsNWidgets(2));
    expect(find.text('Rua de Santa Catarina, 312'), findsOneWidget);
    expect(find.text('Ficheiro apagado pelo cliente'), findsOneWidget);
    expect(find.textContaining('O ficheiro já não existe.'), findsOneWidget);
    expect(find.textContaining('Enviado a 29 nov 2026'), findsOneWidget);
    expect(find.byType(ItemProgress), findsWidgets);
  });

  testWidgets('Abrir pede a URL pelo id do ficheiro e abre-a', (tester) async {
    final r = await _pump(tester);
    await _tap(tester, find.text('Abrir').first);
    expect(r.env.urls.signed, ['1']);
    expect(r.env.urls.downloads, [false]);
    expect(r.opener.events.first, 'prepare-open');
    expect(r.opener.events.last, startsWith('go https://exemplo.test/1'));
  });

  testWidgets('Descarregar pede com download', (tester) async {
    final r = await _pump(tester);
    await _tap(tester, find.text('Descarregar').first);
    expect(r.env.urls.downloads, [true]);
    expect(r.opener.events.first, 'prepare-download');
  });

  testWidgets('a ligação expira aos 60 s e "Abrir de novo" pede outra', (
    tester,
  ) async {
    var now = DateTime.now();
    final env = _env();
    env.urls.now = () => now;
    final r = await _pump(tester, env: env, now: () => now);
    await _tap(tester, find.text('Abrir').first);
    expect(r.opener.events, contains(startsWith('go ')));
    now = now.add(const Duration(seconds: 61));
    await tester.pump(const Duration(seconds: 61));
    await tester.pump();
    expect(find.text('A ligação expirou.'), findsOneWidget);
    expect(find.text('Abrir de novo'), findsOneWidget);
    await _tap(tester, find.text('Abrir de novo'));
    expect(env.urls.signed, ['1', '1']);
  });

  testWidgets('falha: mensagem sem texto técnico e fecha o separador', (
    tester,
  ) async {
    final r = await _pump(tester);
    r.env.urls.failNext = const ResponseFailure(
      ResponseFailureKind.fileNotFound,
    );
    await _tap(tester, find.text('Abrir').first);
    expect(find.text('Este documento já não está disponível.'), findsOneWidget);
    expect(r.opener.events.last, 'cancel');
    r.env.urls.failNext = const ResponseFailure(ResponseFailureKind.unknown);
    await _tap(tester, find.text('Descarregar').first);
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
    expect(r.env.urls.signed, isEmpty);
  });

  testWidgets('condições particulares: documentos cobertos', (tester) async {
    final env = SheetEnv();
    env.responses.rows = [
      ResponseRow(
        kind: ResponseRowKind.conditions,
        position: 0,
        state: ItemResponseState.answered,
        files: [sheetFile('9', 'condicoes.pdf', mime: FileMime.pdf)],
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
    ];
    env.review.items = [
      reviewRow('a', 1, label: 'Cartão de Cidadão', covered: true),
    ];
    await _pump(tester, env: env);
    expect(
      find.text('Condições particulares da apólice atual'),
      findsOneWidget,
    );
    expect(find.text('condicoes.pdf'), findsOneWidget);
    expect(
      find.textContaining(
        'Coberto pelas condições particulares',
        findRichText: true,
      ),
      findsOneWidget,
    );
    // O coberto não se revê: sem Aceitar nem Pedir de novo.
    expect(find.text('Aceitar'), findsNothing);
  });

  testWidgets('erro ao abrir o pedido: Tentar de novo', (tester) async {
    final env = _env();
    env.review.failNext['review'] = const ReviewFailure(
      ReviewFailureKind.unknown,
    );
    await _pump(tester, env: env);
    expect(
      find.text('Não foi possível abrir este pedido. Tente de novo.'),
      findsOneWidget,
    );
    await tester.tap(find.text('Tentar de novo'));
    await tester.pumpAndSettle();
    expect(find.text('Cartão de Cidadão'), findsWidgets);
  });

  testWidgets('sem acesso: "Sem acesso"', (tester) async {
    final env = _env();
    env.requests.details.clear();
    await _pump(tester, env: env);
    expect(find.text('Sem acesso'), findsOneWidget);
  });

  testWidgets('telemóvel e escala 1.3 sem overflow', (tester) async {
    await _pump(tester, size: const Size(390, 844), textScale: 1.3);
    expect(tester.takeException(), isNull);
    expect(find.text('Descarregar'), findsNWidgets(2));
  });
}
