import 'package:flutter/gestures.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:promediacao/features/mediator/domain/form_models.dart';
import 'package:promediacao/features/mediator/domain/review_failure.dart';
import 'package:promediacao/features/mediator/presentation/document_view.dart';
import 'package:promediacao/features/mediator/presentation/final_review_page.dart';
import 'package:promediacao/features/mediator/presentation/form_document_page.dart';
import 'package:promediacao/features/mediator/presentation/reading_rules_page.dart';

import 'sheet_harness.dart';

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

Future<SheetHarness> _final(
  WidgetTester tester, {
  SheetEnv? env,
  Size size = const Size(1280, 800),
  double textScale = 1,
}) => pumpSheet(
  tester,
  const FinalReviewPage(clientId: 'c-maria', requestId: rid),
  env ?? SheetEnv(),
  size: size,
  textScale: textScale,
);

OfficeRule _rule(
  String id,
  String label,
  String target, {
  String type = 'multirriscos_habitacao',
}) => OfficeRule(
  ruleId: id,
  insurerKey: 'fidelidade',
  insuranceTypeCode: type,
  sourceLabel: label,
  targetKind: 'campo',
  targetKey: target,
  createdByName: 'Ana Martins',
  createdAt: DateTime.utc(2026, 11, 30),
);

void main() {
  group('revisão final', () {
    testWidgets('cada valor lido, o conflito e o que se escreve à mão', (
      tester,
    ) async {
      await _final(tester);
      expect(find.text('Revisão final'), findsOneWidget);
      expect(find.text('Campos lidos dos documentos'), findsOneWidget);
      expect(find.text('0 de 2 confirmados'), findsWidgets);
      expect(find.text('Faltam 1 campo lido e 1 em conflito.'), findsOneWidget);
      expect(find.text('Maria do Carmo Figueiredo'), findsOneWidget);
      expect(find.text('Confirmar'), findsOneWidget);
      expect(find.text('Corrigir'), findsOneWidget);
      expect(find.text('Não entra em «Confirmar todos».'), findsOneWidget);
      expect(find.text('Para completar à mão'), findsOneWidget);
      expect(find.text('Confirmar todos os lidos (1)'), findsOneWidget);
      expect(find.text('Fica de fora 1 campo em conflito.'), findsOneWidget);
    });

    testWidgets('valor lido sem caixa: "Sem recorte" e "Ver o documento" abre '
        'o documento', (tester) async {
      await _final(tester);
      expect(find.text('Sem recorte para este valor.'), findsOneWidget);
      await tester.tap(find.text('Ver o documento'));
      await tester.pumpAndSettle();
      expect(find.byType(DocumentView), findsOneWidget);
    });

    testWidgets('a ligação solta "O meu telefone" já não existe', (
      tester,
    ) async {
      await _final(tester);
      expect(find.text('O meu telefone'), findsNothing);
    });

    testWidgets('"Confirmar todos os lidos" mostra a lista e só depois '
        'confirma', (tester) async {
      final env = SheetEnv();
      await _final(tester, env: env);
      await tester.tap(find.text('Confirmar todos os lidos (1)'));
      await tester.pumpAndSettle();
      expect(find.text('Confirmar 1 campo lido?'), findsOneWidget);
      expect(
        find.textContaining('Confirma que comparou cada valor'),
        findsOneWidget,
      );
      expect(env.form.count('confirmFields'), 0);
      await tester.tap(find.text('Confirmar').last);
      await tester.pumpAndSettle();
      expect(env.form.count('confirmFields'), 1);
      expect(env.form.lastBulk, {
        'tomador.nome_completo': 'Maria do Carmo Figueiredo',
      });
      expect(find.textContaining('Confirmado às'), findsOneWidget);
    });

    testWidgets('falha ao confirmar: erro dentro da folha, que fica aberta', (
      tester,
    ) async {
      final env = SheetEnv();
      await _final(tester, env: env);
      env.form.failNext['confirmFields'] = const ReviewFailure(
        ReviewFailureKind.network,
      );
      await tester.tap(find.text('Confirmar todos os lidos (1)'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Confirmar').last);
      await tester.pumpAndSettle();
      expect(find.text('Confirmar 1 campo lido?'), findsOneWidget);
      expect(find.text('Tentar de novo'), findsOneWidget);
    });

    testWidgets('"Confirmar" de uma linha e o recorte aparece', (tester) async {
      final env = SheetEnv();
      await _final(tester, env: env);
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 200)),
      );
      await tester.pumpAndSettle();
      await _tap(tester, find.text('Confirmar'));
      expect(env.form.count('confirmField'), 1);
    });

    testWidgets('sem ligação: confirmar desativado', (tester) async {
      final env = SheetEnv();
      final h = await _final(tester, env: env);
      h.connectivity.reportNetworkFailure();
      await tester.pumpAndSettle();
      await tester.tap(
        find.text('Confirmar todos os lidos (1)'),
        warnIfMissed: false,
      );
      await tester.pumpAndSettle();
      expect(find.text('Confirmar 1 campo lido?'), findsNothing);
    });

    for (final size in const [
      Size(390, 844),
      Size(768, 1024),
      Size(1280, 800),
    ]) {
      testWidgets('sem overflow a ${size.width.toInt()} com texto 1.3', (
        tester,
      ) async {
        await _final(tester, size: size, textScale: 1.3);
        expect(tester.takeException(), isNull);
        expect(find.text('Revisão final'), findsOneWidget);
      });
    }
  });

  group('documento ao lado (telemóvel)', () {
    testWidgets('nome, recorte e "Voltar à ficha"', (tester) async {
      final h = await pumpSheet(
        tester,
        const FormDocumentPage(
          clientId: 'c-maria',
          requestId: rid,
          fileId: 'f-cc',
          fieldKey: 'tomador.nif',
        ),
        SheetEnv(),
        size: const Size(390, 844),
      );
      expect(find.text('Cartão de Cidadão (verso)'), findsWidgets);
      expect(find.text('CC verso.jpg'), findsOneWidget);
      expect(find.textContaining('valor lido 213456780'), findsOneWidget);
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 200)),
      );
      await tester.pumpAndSettle();
      expect(find.text('Documento inteiro'), findsOneWidget);
      await _tap(tester, find.text('Voltar à ficha'));
      expect(h.location, endsWith('/ficha'));
    });
  });

  group('regras de leitura', () {
    Future<SheetHarness> pumpRules(
      WidgetTester tester,
      SheetEnv env, {
      Size size = const Size(1280, 800),
      double textScale = 1,
    }) => pumpSheet(
      tester,
      const ReadingRulesPage(),
      env,
      size: size,
      textScale: textScale,
    );

    testWidgets('por seguradora e tipo, com "Apagar" e confirmação', (
      tester,
    ) async {
      final env = SheetEnv();
      env.rules.rules = [
        _rule('r1', 'Prémio Total', 'apolice.premio'),
        _rule('r2', 'N.º Apólice', 'apolice.numero'),
      ];
      await pumpRules(tester, env);
      expect(find.text('Regras de leitura'), findsOneWidget);
      expect(find.text('Fidelidade'), findsOneWidget);
      expect(find.text('2 regras'), findsOneWidget);
      expect(find.text('Multirriscos Habitação'), findsOneWidget);
      expect(find.textContaining('«Prémio Total» → '), findsOneWidget);
      expect(find.textContaining('Prémio', findRichText: true), findsWidgets);
      await tester.tap(find.text('Apagar').first);
      await tester.pumpAndSettle();
      expect(find.text('Apagar esta regra?'), findsOneWidget);
      expect(env.rules.count('delete'), 0);
      await tester.tap(find.text('Apagar').last);
      await tester.pumpAndSettle();
      expect(env.rules.count('delete'), 1);
      expect(find.text('1 regra'), findsOneWidget);
    });

    testWidgets('vazio explica como se criam as regras', (tester) async {
      await pumpRules(tester, SheetEnv());
      expect(find.text('Ainda não há regras'), findsOneWidget);
      expect(
        find.textContaining('Guardar para esta seguradora'),
        findsOneWidget,
      );
    });

    testWidgets('erro ao abrir: Tentar de novo', (tester) async {
      final env = SheetEnv();
      env.rules.failNext['list'] = const ReviewFailure(
        ReviewFailureKind.unknown,
      );
      await pumpRules(tester, env);
      expect(
        find.text('Não foi possível abrir as regras. Tente de novo.'),
        findsOneWidget,
      );
      env.rules.rules = [_rule('r1', 'Prémio Total', 'apolice.premio')];
      await tester.tap(find.text('Tentar de novo'));
      await tester.pumpAndSettle();
      expect(find.text('Fidelidade'), findsOneWidget);
    });

    testWidgets('apagar falha: o erro fica dentro da folha', (tester) async {
      final env = SheetEnv();
      env.rules.rules = [_rule('r1', 'Prémio Total', 'apolice.premio')];
      await pumpRules(tester, env);
      env.rules.failNext['delete'] = const ReviewFailure(
        ReviewFailureKind.unknown,
      );
      await tester.tap(find.text('Apagar').first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Apagar').last);
      await tester.pumpAndSettle();
      expect(find.text('Apagar esta regra?'), findsOneWidget);
      expect(
        find.text(
          'Não foi possível apagar a regra. Nada mudou. Tente de novo.',
        ),
        findsWidgets,
      );
    });

    for (final size in const [
      Size(390, 844),
      Size(768, 1024),
      Size(1280, 800),
    ]) {
      testWidgets('sem overflow a ${size.width.toInt()} com texto 1.3', (
        tester,
      ) async {
        final env = SheetEnv();
        env.rules.rules = [
          _rule('r1', 'Prémio Total', 'apolice.premio'),
          _rule('r2', 'N.º Apólice', 'apolice.numero'),
        ];
        await pumpRules(tester, env, size: size, textScale: 1.3);
        expect(tester.takeException(), isNull);
        expect(find.text('Regras de leitura'), findsOneWidget);
      });
    }
  });
}
