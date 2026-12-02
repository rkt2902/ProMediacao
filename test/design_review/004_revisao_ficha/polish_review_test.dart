@Tags(['design-review'])
library;

// Goldens de polimento da 004a (designer, tarefa 8): os estados que faltavam
// nos goldens do QA. Fora da regressão; só correm com `--update-goldens`:
//   flutter test --update-goldens \
//     test/design_review/004_revisao_ficha/polish_review_test.dart
//
// - `ficha-coberturas-*`: condições particulares com coberturas lidas por
//   confirmar, uma confirmada e uma não reconhecida ("Confirmar" por linha,
//   decisão do lead de 02/12, que não está nos renders).
// - `revisao-final-recortes-*`: a revisão final com os recortes desenhados
//   (página sintética de um documento fictício, como nos renders) e um valor
//   lido sem caixa (sem recorte).
// - `pedido-completo-telemovel-1.3`: os botões de decisão a 1.3.
// - `clientes-conta-*`: o grupo "A sua conta e o escritório" no fim de
//   Clientes (P1.6): telemóvel sem telefone e sem regras, desktop com os dois.

import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:promediacao/app/app_scope.dart';
import 'package:promediacao/app/connectivity.dart';
import 'package:promediacao/core/design/app_theme.dart';
import 'package:promediacao/features/auth/data/password_prompt_store.dart';
import 'package:promediacao/features/extraction/extraction.dart';
import 'package:promediacao/features/mediator/domain/form_models.dart';
import 'package:promediacao/features/mediator/presentation/final_review_page.dart';
import 'package:promediacao/features/mediator/presentation/form_page.dart';
import 'package:promediacao/features/mediator/presentation/mediator_home_page.dart';
import 'package:promediacao/features/mediator/presentation/mediator_request_page.dart';
import 'package:promediacao/features/requests/domain/response_models.dart';

import '../../features/auth/auth_test_helpers.dart';
import '../../features/mediator/application/fake_review_repositories.dart';
import '../../features/mediator/request_test_helpers.dart' show mediatorSession;
import '../../features/mediator/mediator_screens_test.dart'
    show FakeMediatorRepository, fixtures;
import '../../features/notifications/fake_notifications_repository.dart';
import '../../features/requests/fake_requests_repository.dart';
import '../../features/mediator/presentation/sheet_harness.dart';
import '../../features/requests/fake_extraction_engine.dart';
import '../003_responde_pedido/review_helpers.dart';

const _sizes = <String, (Size, double)>{
  'telemovel': (Size(390, 844), 1.0),
  'tablet': (Size(768, 1024), 1.0),
  'desktop': (Size(1280, 800), 1.0),
  'telemovel-1.3': (Size(390, 844), 1.3),
};

// --- Documento fictício (cores do próprio documento, não da app) ----------

const _docW = 1200;
const _docH = 760;

void _line(ui.Canvas c, String text, double x, double y, double size) {
  final b =
      ui.ParagraphBuilder(
          ui.ParagraphStyle(
            fontFamily: 'AtkinsonHyperlegibleMono',
            fontSize: size,
          ),
        )
        ..pushStyle(ui.TextStyle(color: const Color(0xFF2B3036)))
        ..addText(text);
  final p = b.build()..layout(const ui.ParagraphConstraints(width: 1200));
  c.drawParagraph(p, Offset(x, y));
}

/// Página de um "Cartão de Cidadão" desenhada à mão, com os valores nas
/// caixas das fixtures (fração da página).
Future<Uint8List> _documentPage() async {
  final rec = ui.PictureRecorder();
  final c = ui.Canvas(rec);
  c.drawRect(
    const Rect.fromLTWH(0, 0, 1200, 760),
    Paint()..color = const Color(0xFFDDE3E6),
  );
  c.drawRect(
    const Rect.fromLTWH(24, 24, 1152, 712),
    Paint()
      ..color = const Color(0xFFB7C2C8)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3,
  );
  _line(c, 'NIF  213456789', 120, 82, 44);
  _line(c, 'NASC.  14 08 1958', 300, 234, 40);
  _line(c, 'I<PRT123456789<ZX49<<<<<<<<<<<', 120, 474, 44);
  _line(c, '5803143F3106213PRT<<<<<<<<<<<6', 120, 618, 44);
  final img = await rec.endRecording().toImage(_docW, _docH);
  final data = await img.toByteData(format: ui.ImageByteFormat.png);
  return data!.buffer.asUint8List();
}

class _PageEngine extends FakeExtractionEngine {
  _PageEngine(this.page);
  final Uint8List page;

  @override
  Future<RenderedPage?> renderPdfPage(
    ExtractionInput input,
    int page, {
    int width = 1200,
  }) async =>
      RenderedPage(jpeg: this.page, width: _docW, height: _docH, pages: 1);
}

/// O `SheetEnv` com os ficheiros do CC em PDF (o recorte vem do motor).
class _CropEnv extends SheetEnv {
  _CropEnv(this._engine);
  final _PageEngine _engine;

  @override
  FakeExtractionEngine get engine => _engine;
}

_CropEnv _cropEnv(Uint8List page) {
  final env = _CropEnv(_PageEngine(page));
  env.responses.rows = [
    for (final r in env.responses.rows)
      if (r.requestItemId == 'a')
        ResponseRow(
          kind: r.kind,
          requestItemId: r.requestItemId,
          position: r.position,
          itemKind: r.itemKind,
          label: r.label,
          state: r.state,
          files: [
            sheetFile('f-cc', 'CC verso.pdf', mime: FileMime.pdf),
            sheetFile('f-cc2', 'CC frente.pdf', mime: FileMime.pdf),
          ],
        )
      else
        r,
  ];
  env.form.fields = [
    ...env.form.fields,
    const FormFieldRow(
      fieldKey: 'tomador.numero_documento',
      block: FormBlock.tomador,
      label: 'N.º do documento',
      required: true,
      maxLen: 500,
      position: 102,
      status: FieldStatus.aConfirmar,
      chosen: false,
      inConflict: false,
      value: '12345678 9 ZX4',
      valueValid: true,
      origin: FieldOrigin.documento,
      sourceMethod: SourceMethod.ocrMrz,
      sourceDocType: 'cc_verso',
      sourceFileId: 'f-cc',
      sourcePage: 1,
      box: FieldBox(0.18, 0.6, 0.58, 0.1),
    ),
  ];
  env.form.statusRow = const FormStatus(
    stage: 2,
    itemsTotal: 3,
    requiredTotal: 5,
    readUnconfirmed: 2,
    conflicts: 1,
    unresolvedCount: 4,
  );
  return env;
}

/// Deixa acabar a descodificação das imagens (fora do relógio falso).
Future<void> _settleImages(WidgetTester tester) async {
  for (var i = 0; i < 4; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 150)),
    );
    await tester.pump();
  }
  await tester.runAsync(() async {
    for (final e in find.byType(Image).evaluate()) {
      await precacheImage((e.widget as Image).image, e);
    }
  });
  await tester.pumpAndSettle();
}

// --- Condições particulares com coberturas ---------------------------------

SheetEnv _coverageEnv() {
  final env = SheetEnv();
  env.responses.rows = [
    ResponseRow(
      kind: ResponseRowKind.conditions,
      position: 0,
      state: ItemResponseState.answered,
      files: [
        sheetFile(
          'f-cp',
          'Condicoes_Particulares_Auto_Fidelidade_2025.pdf',
          mime: FileMime.pdf,
        ),
      ],
    ),
  ];
  env.review.items = [];
  env.engine.readings.clear();
  env.engine.readings['f-cp'] = DocumentReading(
    result: ReadingResult(
      docType: 'condicoes_particulares',
      status: ReadingStatus.lido,
      method: ReadMethod.pdfText,
      insurerKey: 'fidelidade',
      insurerName: 'Fidelidade',
    ),
    kind: FileKind.pdf,
  );
  env.form.fields = [
    formField(
      'apolice.seguradora',
      block: FormBlock.seguro,
      label: 'Seguradora atual',
      value: 'Fidelidade',
      origin: FieldOrigin.documento,
      method: SourceMethod.pdfText,
      fileId: 'f-cp',
      docType: 'condicoes_particulares',
      position: 211,
    ),
  ];
  env.form.statusRow = const FormStatus(
    stage: 2,
    requiredTotal: 0,
    readUnconfirmed: 4,
    coveragesUnassociated: 1,
    unresolvedCount: 5,
  );
  FormCoverage cov(
    String id,
    String? key,
    String read,
    String capital, {
    String? franchise,
    CoverageStatus status = CoverageStatus.aConfirmar,
  }) => FormCoverage(
    id: id,
    canonicalKey: key,
    readLabel: read,
    capital: capital,
    franchise: franchise,
    origin: FieldOrigin.documento,
    status: status,
    sourceFileId: 'f-cp',
    page: 2,
    box: const FieldBox(0.1, 0.3, 0.6, 0.04),
  );
  env.form.coverageRows = [
    cov(
      'k1',
      'responsabilidade_civil',
      'Responsabilidade Civil Obrigatória',
      '7750000,00',
      status: CoverageStatus.confirmado,
    ),
    cov(
      'k2',
      'danos_proprios',
      'Choque, Colisão e Capotamento',
      '18500,00',
      franchise: '2%',
    ),
    cov('k3', 'vidros', 'Quebra Isolada de Vidros', '1500,00'),
    cov(
      'k4',
      'assistencia_viagem',
      'Assistência em Viagem e Reboque',
      '2500,00',
    ),
    cov('k5', null, 'Privação de Uso Plus', '30,00'),
  ];
  return env;
}

// --- Clientes com o grupo da conta e do escritório ------------------------

DateTime _now() => DateTime(2026, 12, 2, 10, 15);

Future<void> _pumpClients(
  WidgetTester tester, {
  required Size size,
  required double scale,
  String? phone,
  List<OfficeRule> rules = const [],
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final auth = FakeAuthRepository(session: mediatorSession);
  final services = AppServices(
    auth: auth,
    prompts: MemoryPasswordPromptStore(),
    connectivity: AppConnectivity(probe: auth.isReachable),
    requests: FakeRequestsRepository(),
    notifications: FakeNotificationsRepository(),
    mediatorProfile: FakeMediatorProfileRepository()..phone = phone,
    insurerRules: FakeInsurerRulesRepository()..rules = rules,
  );
  await services.session.start();
  await tester.pumpWidget(
    AppScope(
      services: services,
      child: MaterialApp(
        theme: AppTheme.light(),
        debugShowCheckedModeBanner: false,
        builder: (context, c) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.linear(scale)),
          child: c!,
        ),
        home: MediatorHomePage(
          repository: FakeMediatorRepository(_now, fixtures()),
          now: _now,
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  addTearDown(() async {
    await tester.pumpWidget(const SizedBox.shrink());
    services.dispose();
  });
}

OfficeRule _rule(String id, String label, String target) => OfficeRule(
  ruleId: id,
  insurerKey: 'fidelidade',
  insuranceTypeCode: 'multirriscos_habitacao',
  sourceLabel: label,
  targetKind: 'campo',
  targetKey: target,
  createdByName: 'Ana Martins',
  createdAt: DateTime.utc(2026, 11, 30, 15, 40),
);

void main() {
  for (final v in ['telemovel', 'desktop', 'telemovel-1.3']) {
    testWidgets('clientes-conta-completo-$v', skip: skipReview, (tester) async {
      final (size, scale) = _sizes[v]!;
      final filled = v == 'desktop';
      await loadReviewFonts();
      await _pumpClients(
        tester,
        size: size,
        scale: scale,
        phone: filled ? '912345678' : null,
        rules: filled
            ? [
                _rule('r1', 'Prémio Total', 'apolice.premio'),
                _rule('r2', 'Início da Anuidade', 'apolice.inicio'),
                _rule('r3', 'Termo', 'apolice.fim'),
              ]
            : const [],
      );
      await growToFullPage(tester);
      await shoot(tester, 'clientes-conta-completo-$v');
    });
  }

  for (final v in ['telemovel', 'tablet', 'desktop']) {
    testWidgets('ficha-coberturas-completo-$v', skip: skipReview, (
      tester,
    ) async {
      final (size, scale) = _sizes[v]!;
      await loadReviewFonts();
      await pumpSheet(
        tester,
        const FormPage(clientId: 'c-maria', requestId: rid),
        _coverageEnv(),
        size: size,
        textScale: scale,
      );
      await tester.pump(const Duration(seconds: 2));
      await tester.pumpAndSettle();
      await growToFullPage(tester);
      await shoot(tester, 'ficha-coberturas-completo-$v');
    });
  }

  for (final v in ['telemovel', 'tablet', 'desktop']) {
    testWidgets('revisao-final-recortes-$v', skip: skipReview, (tester) async {
      final (size, scale) = _sizes[v]!;
      await loadReviewFonts();
      final page = (await tester.runAsync(_documentPage))!;
      await pumpSheet(
        tester,
        const FinalReviewPage(clientId: 'c-maria', requestId: rid),
        _cropEnv(page),
        size: size,
        textScale: scale,
      );
      await tester.pump(const Duration(seconds: 2));
      await _settleImages(tester);
      await growToFullPage(tester);
      await _settleImages(tester);
      await shoot(tester, 'revisao-final-recortes-$v');
    });
  }

  testWidgets('pedido-completo-telemovel-1.3', skip: skipReview, (
    tester,
  ) async {
    final (size, scale) = _sizes['telemovel-1.3']!;
    await loadReviewFonts();
    await pumpSheet(
      tester,
      const MediatorRequestPage(clientId: 'c-maria', requestId: rid),
      SheetEnv(),
      size: size,
      textScale: scale,
    );
    await tester.pump(const Duration(seconds: 2));
    await tester.pumpAndSettle();
    await growToFullPage(tester);
    await shoot(tester, 'pedido-completo-telemovel-1.3');
  });
}
