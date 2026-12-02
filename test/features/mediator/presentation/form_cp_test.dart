// Condições particulares na ficha (03-design, ecrã 3): seguradora
// reconhecida, coberturas, "Não reconhecida", "Lido sem campo" e ensinar.
import 'package:flutter/gestures.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:promediacao/features/extraction/extraction.dart';
import 'package:promediacao/features/mediator/domain/form_models.dart';
import 'package:promediacao/features/mediator/presentation/coverage_table.dart';
import 'package:promediacao/features/mediator/presentation/form_page.dart';
import 'package:promediacao/features/requests/domain/response_models.dart';

import '../application/fake_review_repositories.dart';
import 'sheet_harness.dart';

SheetEnv cpEnv({bool knownInsurer = true}) {
  final env = SheetEnv();
  env.responses.rows = [
    ResponseRow(
      kind: ResponseRowKind.conditions,
      position: 0,
      state: ItemResponseState.answered,
      files: [
        sheetFile('f-cp', 'Condicoes_Particulares.pdf', mime: FileMime.pdf),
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
      insurerKey: knownInsurer ? 'fidelidade' : null,
      insurerName: knownInsurer ? 'Fidelidade' : null,
      unassigned: const [
        UnassignedPair(label: 'Prémio Total', value: '348,20 €'),
        UnassignedPair(
          label: 'Valor dos Bens Móveis',
          value: '25 000,00 €',
          page: 2,
        ),
      ],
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
    formField(
      'apolice.premio',
      block: FormBlock.seguro,
      label: 'Prémio da apólice atual',
      validator: 'euro',
      value: '348,20 €',
      origin: FieldOrigin.mediador,
      status: FieldStatus.confirmado,
      position: 215,
      candidates: const [
        FormCandidate(
          id: 'c1',
          value: '312,40 €',
          origin: FieldOrigin.documento,
          isValid: true,
          label: 'Prémio Comercial',
          sourceFileId: 'f-cp',
          sourceDocType: 'condicoes_particulares',
          page: 1,
        ),
      ],
    ),
  ];
  env.form.statusRow = const FormStatus(stage: 2, requiredTotal: 0);
  env.form.coverageRows = const [
    FormCoverage(
      id: 'k1',
      canonicalKey: 'incendio',
      readLabel: 'Incêndio, Queda de Raio e Explosão',
      capital: '185000,00',
      origin: FieldOrigin.documento,
      status: CoverageStatus.aConfirmar,
      page: 2,
    ),
    FormCoverage(
      id: 'k2',
      readLabel: 'Fenómenos Sísmicos Plus',
      capital: '185000,00',
      franchise: '5%',
      origin: FieldOrigin.documento,
      status: CoverageStatus.aConfirmar,
      page: 2,
    ),
  ];
  return env;
}

Future<SheetHarness> _pump(
  WidgetTester tester, {
  SheetEnv? env,
  Size size = const Size(1280, 800),
  double textScale = 1,
}) => pumpSheet(
  tester,
  const FormPage(clientId: 'c-maria', requestId: rid),
  env ?? cpEnv(),
  size: size,
  textScale: textScale,
);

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
  test('formatEuro agrupa milhares e põe o €', () {
    expect(formatEuro('185000,00'), '185 000,00 €');
    expect(formatEuro('50000'), '50 000,00 €');
    expect(formatEuro('150,5'), '150,50 €');
    expect(formatEuro(null), '—');
    expect(formatEuro('5%'), '5%');
  });

  testWidgets('seguradora reconhecida, coberturas e não reconhecida', (
    tester,
  ) async {
    await _pump(tester);
    expect(
      find.textContaining(
        'Seguradora reconhecida: Fidelidade',
        findRichText: true,
      ),
      findsOneWidget,
    );
    expect(find.text('Ver regras'), findsOneWidget);
    expect(find.text('Condicoes_Particulares.pdf'), findsWidgets);
    expect(find.text('Coberturas'), findsOneWidget);
    expect(
      find.text('2 lidas · 1 por confirmar · 1 por associar'),
      findsOneWidget,
    );
    expect(find.text('Incêndio, raio e explosão'), findsOneWidget);
    expect(find.text('Não reconhecida'), findsOneWidget);
    expect(find.text('Associar'), findsOneWidget);
    expect(find.text('Ignorar'), findsWidgets);
    expect(find.text('Acrescentar cobertura'), findsOneWidget);
    expect(find.text('185 000,00 €'), findsNWidgets(2));
    expect(find.text('5%'), findsOneWidget);
  });

  testWidgets('"Associar" abre a lista canónica e associa', (tester) async {
    final env = cpEnv();
    await _pump(tester, env: env);
    await _tap(tester, find.text('Associar'));
    expect(find.text('Ignorar esta linha'), findsOneWidget);
    expect(find.text('Responsabilidade civil'), findsOneWidget);
    await _tap(tester, find.text('Furto ou roubo'));
    expect(env.form.count('saveCoverage:confirmar'), 1);
  });

  testWidgets('"Ignorar" e "Confirmar" da cobertura chamam o servidor', (
    tester,
  ) async {
    final env = cpEnv();
    await _pump(tester, env: env);
    await _tap(tester, find.text('Confirmar').first);
    expect(env.form.count('saveCoverage:confirmar'), 1);
    await _tap(tester, find.text('Ignorar').first);
    expect(env.form.count('saveCoverage:ignorar'), 1);
  });

  testWidgets('"Lido sem campo": associa a um campo e ensina o rótulo', (
    tester,
  ) async {
    final env = cpEnv();
    await _pump(tester, env: env);
    expect(find.text('Lido sem campo'), findsOneWidget);
    expect(
      find.textContaining('Só existem enquanto a ficha está aberta.'),
      findsOneWidget,
    );
    expect(find.text('«Valor dos Bens Móveis»'), findsOneWidget);
    await _tap(tester, find.text('Associar a um campo').first);
    expect(find.text('Seguradora atual'), findsWidgets);
  });

  testWidgets('corrigir um valor que está no documento oferece guardar a '
      'regra, e a regra guardada pode apagar-se', (tester) async {
    final env = cpEnv();
    await _pump(tester, env: env);
    expect(
      find.textContaining(
        'Encontrado nas condições particulares como «Prémio Total» (p. 1).',
      ),
      findsOneWidget,
    );
    expect(
      find.textContaining('A app tinha lido «Prémio Comercial».'),
      findsOneWidget,
    );
    await _tap(tester, find.text('Guardar para esta seguradora'));
    expect(env.rules.count('create'), 1);
    expect(env.rules.rules.single.sourceLabel, 'Prémio Total');
    expect(env.rules.rules.single.targetKey, 'apolice.premio');
    expect(find.textContaining('Regra guardada:'), findsOneWidget);
    expect(
      find.textContaining('na Fidelidade, em Automóvel, «Prémio Total» é'),
      findsOneWidget,
    );
    await _tap(tester, find.text('Apagar regra'));
    expect(env.rules.count('delete'), 1);
    expect(find.text('Guardar para esta seguradora'), findsOneWidget);
  });

  testWidgets('seguradora não reconhecida: sem regras para guardar', (
    tester,
  ) async {
    final env = cpEnv(knownInsurer: false);
    env.form.fields = [
      for (final f in env.form.fields)
        if (f.fieldKey == 'apolice.seguradora')
          formField(
            'apolice.seguradora',
            block: FormBlock.seguro,
            label: 'Seguradora atual',
            value: 'Outra Seguros',
            origin: FieldOrigin.mediador,
            position: 211,
          )
        else
          f,
    ];
    await _pump(tester, env: env);
    expect(
      find.textContaining('Seguradora não reconhecida.', findRichText: true),
      findsOneWidget,
    );
    expect(
      find.textContaining('escolha a seguradora no campo «Seguradora»'),
      findsWidgets,
    );
    expect(find.text('Guardar para esta seguradora'), findsOneWidget);
    await tester.tap(
      find.text('Guardar para esta seguradora'),
      warnIfMissed: false,
    );
    await tester.pumpAndSettle();
    expect(env.rules.count('create'), 0);
  });

  for (final size in const [Size(390, 844), Size(768, 1024), Size(1280, 800)]) {
    testWidgets('sem overflow a ${size.width.toInt()} com texto 1.3', (
      tester,
    ) async {
      await _pump(tester, size: size, textScale: 1.3);
      expect(tester.takeException(), isNull);
      expect(find.text('Não reconhecida'), findsOneWidget);
    });
  }
}
