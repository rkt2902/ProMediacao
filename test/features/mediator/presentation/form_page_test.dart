import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:promediacao/features/mediator/domain/form_models.dart';
import 'package:promediacao/features/mediator/presentation/document_view.dart';
import 'package:promediacao/features/mediator/presentation/form_page.dart';

import 'sheet_harness.dart';

Future<SheetHarness> _pump(
  WidgetTester tester, {
  SheetEnv? env,
  Size size = const Size(1280, 800),
  double textScale = 1,
}) => pumpSheet(
  tester,
  const FormPage(clientId: 'c-maria', requestId: rid),
  env ?? SheetEnv(),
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
  group('ficha: campos e estados', () {
    testWidgets('lido, cliente, confirmado, inválido, conflito e em falta', (
      tester,
    ) async {
      await _pump(tester);
      expect(find.text('Ficha de Automóvel'), findsOneWidget);
      // Lido por confirmar: sem "Confirmar" na ficha, com "Ver".
      expect(
        find.textContaining('A confirmar', findRichText: true),
        findsWidgets,
      );
      expect(
        find.textContaining(
          'Lido de Cartão de Cidadão (verso)',
          findRichText: true,
        ),
        findsWidgets,
      );
      expect(find.text('Ver'), findsWidgets);
      // Escrito pelo cliente: com "Confirmar".
      expect(
        find.textContaining('Escrito pelo cliente', findRichText: true),
        findsOneWidget,
      );
      expect(find.text('Confirmar'), findsOneWidget);
      // Candidato inválido.
      expect(
        find.text('Valor lido: 213456780 (inválido). O NIF não é válido.'),
        findsOneWidget,
      );
      // Conflito com as duas opções e "Escrever outro valor".
      expect(find.textContaining('Em conflito:'), findsWidgets);
      expect(find.text('14/03/1958'), findsOneWidget);
      expect(find.text('14/08/1958'), findsOneWidget);
      expect(find.text('Escrever outro valor'), findsOneWidget);
      // Confirmado e em falta.
      expect(
        find.textContaining(
          'Confirmado · Editado pelo mediador',
          findRichText: true,
        ),
        findsOneWidget,
      );
      expect(find.text('Em falta'), findsWidgets);
      // Grupos do seguro.
      expect(find.text('Apólice atual'), findsOneWidget);
      expect(find.textContaining('Sem condições particulares'), findsOneWidget);
      expect(find.text('Nenhuma cobertura lida.'), findsOneWidget);
    });

    testWidgets('escolher um valor do conflito confirma-o', (tester) async {
      final env = SheetEnv();
      await _pump(tester, env: env);
      await _tap(tester, find.text('14/03/1958'));
      expect(env.form.count('chooseCandidate'), 1);
      expect(
        find.textContaining('Escolhido pelo mediador', findRichText: true),
        findsOneWidget,
      );
    });

    testWidgets('"Confirmar" do cliente confirma só esse campo', (
      tester,
    ) async {
      final env = SheetEnv();
      await _pump(tester, env: env);
      await _tap(tester, find.text('Confirmar'));
      expect(env.form.count('confirmField'), 1);
    });

    testWidgets('escrever grava sozinho e mostra "Guardado às"', (
      tester,
    ) async {
      final env = SheetEnv();
      await _pump(tester, env: env);
      final field = find.widgetWithText(TextField, 'maria@exemplo.pt');
      await tester.ensureVisible(field);
      await tester.enterText(field, 'maria.f@exemplo.pt');
      await tester.pump(const Duration(milliseconds: 1100));
      await tester.pumpAndSettle();
      expect(env.form.savedFields['tomador.email'], 'maria.f@exemplo.pt');
      expect(find.textContaining('Guardado às'), findsOneWidget);
    });

    testWidgets('sem ligação: "Por guardar" e confirmar desativado', (
      tester,
    ) async {
      final env = SheetEnv();
      final h = await _pump(tester, env: env);
      h.connectivity.reportNetworkFailure();
      await tester.pumpAndSettle();
      final field = find.widgetWithText(TextField, 'maria@exemplo.pt');
      await tester.ensureVisible(field);
      await tester.enterText(field, 'outro@exemplo.pt');
      await tester.pump(const Duration(milliseconds: 1100));
      await tester.pumpAndSettle();
      expect(find.text('Por guardar'), findsOneWidget);
      expect(env.form.savedFields, isEmpty);
      expect(find.textContaining('Sem ligação à internet'), findsOneWidget);
    });

    testWidgets('sem acesso: "Sem acesso" e nada mais', (tester) async {
      final env = SheetEnv();
      env.form.fields = [];
      await _pump(tester, env: env);
      expect(find.text('Sem acesso'), findsOneWidget);
      expect(find.text('Voltar a Clientes'), findsOneWidget);
    });
  });

  group('desktop: margem fixa', () {
    testWidgets('"O que falta" e exportação bloqueada', (tester) async {
      await _pump(tester);
      expect(find.text('Estado da ficha'), findsOneWidget);
      expect(find.text('campos obrigatórios confirmados'), findsOneWidget);
      expect(find.text('Rever o campo lido'), findsOneWidget);
      expect(find.text('Exportar PDF'), findsOneWidget);
      expect(find.text('Exportar Excel'), findsOneWidget);
      expect(
        find.text('Confirme o campo lido para poder exportar.'),
        findsOneWidget,
      );
      expect(find.textContaining('Data de nascimento'), findsWidgets);
    });

    testWidgets('a esquerda faz scroll e a margem fica fixa', (tester) async {
      await _pump(tester);
      final panel = tester.getTopLeft(find.text('Estado da ficha'));
      final export = tester.getTopLeft(find.text('Exportar PDF'));
      await tester.drag(
        find.text('Tomador'),
        const Offset(0, -600),
        kind: PointerDeviceKind.touch,
      );
      await tester.pumpAndSettle();
      expect(tester.getTopLeft(find.text('Estado da ficha')), panel);
      expect(tester.getTopLeft(find.text('Exportar PDF')), export);
      expect(tester.getTopLeft(find.text('Tomador')).dy, lessThan(0));
    });

    testWidgets('janela baixa: a margem rola por dentro e a exportação fica', (
      tester,
    ) async {
      final env = SheetEnv();
      await _pump(tester, env: env, size: const Size(1280, 520));
      final export = tester.getTopLeft(find.text('Exportar PDF'));
      final status = tester.getTopLeft(find.text('Estado da ficha'));
      final panelScroll = find.ancestor(
        of: find.text('Estado da ficha'),
        matching: find.byType(SingleChildScrollView),
      );
      await tester.drag(
        find.text('Estado da ficha'),
        const Offset(0, -300),
        kind: PointerDeviceKind.touch,
      );
      await tester.pumpAndSettle();
      expect(panelScroll, findsOneWidget);
      expect(tester.getTopLeft(find.text('Exportar PDF')), export);
      expect(
        tester.getTopLeft(find.text('Estado da ficha')).dy,
        lessThanOrEqualTo(status.dy),
      );
    });

    testWidgets('"Ver" abre o documento na margem; Esc e "Mostrar" fecham', (
      tester,
    ) async {
      await _pump(tester);
      await _tap(tester, find.text('Ver').first);
      expect(find.byType(DocumentView), findsOneWidget);
      expect(find.text('Fechar'), findsOneWidget);
      expect(find.text('CC verso.jpg'), findsOneWidget);
      expect(find.textContaining('O que falta: '), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(find.byType(DocumentView), findsNothing);
      expect(find.text('Estado da ficha'), findsOneWidget);
      await _tap(tester, find.text('Ver').first);
      await tester.tap(find.text('Mostrar'));
      await tester.pumpAndSettle();
      expect(find.byType(DocumentView), findsNothing);
    });

    testWidgets('o recorte e a página aparecem depois de ler a imagem', (
      tester,
    ) async {
      await _pump(tester);
      await _tap(tester, find.text('Ver').first);
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 200)),
      );
      await tester.pumpAndSettle();
      expect(find.text('Documento inteiro'), findsOneWidget);
      expect(find.text('Página 1 de 1'), findsOneWidget);
      expect(find.text('Abrir o ficheiro'), findsOneWidget);
    });
  });

  group('ficha completa sem lidos por confirmar', () {
    testWidgets('exportar com pontos por resolver pede confirmação', (
      tester,
    ) async {
      final env = SheetEnv();
      env.form.statusRow = const FormStatus(
        stage: 2,
        requiredTotal: 4,
        unresolvedCount: 2,
      );
      env.form.fields = [
        for (final f in env.form.fields)
          if (f.readUnconfirmed)
            f.withStatus(FieldStatus.confirmado, null)
          else
            f,
      ];
      await _pump(tester, env: env);
      await _tap(tester, find.text('Exportar PDF'));
      expect(
        find.text('A ficha tem 2 pontos por resolver. Exportar mesmo assim?'),
        findsOneWidget,
      );
      expect(find.text('Exportar mesmo assim'), findsOneWidget);
      expect(find.text('Resolver primeiro'), findsOneWidget);
      await tester.tap(find.text('Resolver primeiro'));
      await tester.pumpAndSettle();
      expect(env.form.count('registerExport'), 0);
    });
  });

  group('compacto e médio', () {
    testWidgets('telemóvel: barra com "O que falta (n)" e "Ver" leva ao ecrã '
        'do documento', (tester) async {
      final h = await _pump(tester, size: const Size(390, 844));
      expect(find.textContaining('O que falta ('), findsOneWidget);
      expect(find.text('Rever o campo lido'), findsOneWidget);
      expect(find.byType(DocumentView), findsNothing);
      await _tap(tester, find.text('Ver').first);
      expect(h.location, contains('/ficha/documento/'));
    });

    testWidgets('"O que falta" abre a lista numa folha', (tester) async {
      await _pump(tester, size: const Size(390, 844));
      await tester.tap(find.textContaining('O que falta ('));
      await tester.pumpAndSettle();
      expect(find.text('O que falta'), findsOneWidget);
      expect(find.textContaining('em conflito'), findsWidgets);
    });

    testWidgets('tablet: "Ver" abre a folha lateral', (tester) async {
      await _pump(tester, size: const Size(768, 1024));
      await _tap(tester, find.text('Ver').first);
      expect(find.byType(DocumentView), findsOneWidget);
      expect(find.text('Fechar'), findsOneWidget);
    });

    for (final size in const [
      Size(390, 844),
      Size(768, 1024),
      Size(1280, 800),
    ]) {
      testWidgets('sem overflow a ${size.width.toInt()} com texto 1.3', (
        tester,
      ) async {
        await _pump(tester, size: size, textScale: 1.3);
        expect(tester.takeException(), isNull);
        expect(find.text('Ficha de Automóvel'), findsOneWidget);
      });
    }
  });
}
