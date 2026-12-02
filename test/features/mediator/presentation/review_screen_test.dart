import 'package:flutter/gestures.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:promediacao/core/widgets/widgets.dart';
import 'package:promediacao/features/mediator/presentation/mediator_request_page.dart';
import 'package:promediacao/features/mediator/presentation/review_screen.dart';
import 'package:promediacao/features/mediator/domain/review_failure.dart';
import 'package:promediacao/features/requests/domain/request_models.dart';

import 'sheet_harness.dart';

Future<SheetHarness> _pump(
  WidgetTester tester, {
  SheetEnv? env,
  Size size = const Size(1280, 800),
  double textScale = 1,
}) => pumpSheet(
  tester,
  const MediatorRequestPage(clientId: 'c-maria', requestId: rid),
  env ?? SheetEnv(),
  size: size,
  textScale: textScale,
);

Future<void> _tap(WidgetTester tester, Finder f) async {
  await tester.ensureVisible(f);
  await tester.pump();
  // O item fica colado ao topo da janela: desce-o um pouco antes de tocar.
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
  group('revisão dos documentos (etapa 2)', () {
    testWidgets('mostra os itens por rever, a leitura por ficheiro e a marca', (
      tester,
    ) async {
      await _pump(tester);
      expect(find.byType(ReviewScreen), findsOneWidget);
      expect(find.text('Revisão dos documentos'), findsOneWidget);
      expect(find.text('Faltam 3 de 3 itens por rever.'), findsOneWidget);
      expect(find.text('Aceitar os 3 por rever'), findsOneWidget);
      expect(find.text('Cartão de Cidadão'), findsWidgets);
      expect(
        find.textContaining('Lido · 1 campo', findRichText: true),
        findsOneWidget,
      );
      expect(find.textContaining('Enviado com aviso:'), findsOneWidget);
      expect(
        find.textContaining('a foto pode estar desfocada'),
        findsOneWidget,
      );
      expect(find.text('Vai para a ficha: Morada'), findsOneWidget);
      expect(find.text('Aceitar'), findsNWidgets(3));
      expect(find.text('Pedir de novo'), findsNWidgets(3));
    });

    testWidgets('Aceitar muda o estado só quando o servidor responde', (
      tester,
    ) async {
      final env = SheetEnv();
      await _pump(tester, env: env);
      await _tap(tester, find.text('Aceitar').first);
      expect(env.review.count('reviewItem:aceitar'), 1);
      expect(find.text('Faltam 2 de 3 itens por rever.'), findsOneWidget);
      expect(find.text('Voltar a rever'), findsOneWidget);
    });

    testWidgets('Pedir de novo: motivo vazio é recusado, depois guarda', (
      tester,
    ) async {
      final env = SheetEnv();
      await _pump(tester, env: env);
      await _tap(tester, find.text('Pedir de novo').first);
      expect(find.text('Motivo para o cliente'), findsOneWidget);
      await _tap(tester, find.text('Guardar motivo'));
      expect(find.text('Escreva o motivo para o cliente.'), findsOneWidget);
      expect(env.review.count('reviewItem:pedir_de_novo'), 0);
      await tester.enterText(
        find.byType(TextField),
        'Foto ilegível, tire outra.',
      );
      await _tap(tester, find.text('Guardar motivo'));
      expect(env.review.count('reviewItem:pedir_de_novo'), 1);
      expect(
        find.textContaining('por enviar ao cliente', findRichText: true),
        findsOneWidget,
      );
      expect(find.text('Foto ilegível, tire outra.'), findsOneWidget);
      expect(find.text('Pedir de novo ao cliente (1)'), findsWidgets);
    });

    testWidgets('"Passar a em análise" desativado com a razão; ativo com tudo '
        'aceite', (tester) async {
      final env = SheetEnv();
      await _pump(tester, env: env);
      expect(find.text('Passar a em análise'), findsWidgets);
      expect(find.text('Faltam 3 itens por rever.'), findsWidgets);
      await _tap(tester, find.text('Aceitar os 3 por rever'));
      expect(find.text('Aceitar 3 itens?'), findsOneWidget);
      await _tap(tester, find.text('Aceitar').last);
      expect(env.review.count('acceptPending'), 1);
      expect(find.text('Faltam 3 itens por rever.'), findsNothing);
      await _tap(tester, find.text('Passar a em análise').first);
      expect(env.review.count('startReview'), 1);
      expect(
        find.textContaining('O pedido passou a «Em análise»'),
        findsOneWidget,
      );
    });

    testWidgets('falha ao aceitar: erro dentro da folha, com Tentar de novo', (
      tester,
    ) async {
      final env = SheetEnv();
      await _pump(tester, env: env);
      env.review.failNext['acceptPending'] = const ReviewFailure(
        ReviewFailureKind.network,
      );
      await _tap(tester, find.text('Aceitar os 3 por rever'));
      await _tap(tester, find.text('Aceitar').last);
      expect(find.textContaining('Nada mudou'), findsWidgets);
      expect(find.text('Tentar de novo'), findsWidgets);
    });

    testWidgets('"Ler de novo" pede nova leitura do ficheiro', (tester) async {
      final env = SheetEnv();
      await _pump(tester, env: env);
      await _tap(tester, find.text('Ler de novo').first);
      expect(env.engine.calls.where((c) => c.contains(':refresh')), isNotEmpty);
    });

    testWidgets('offline: decisões desativadas', (tester) async {
      final env = SheetEnv();
      final h = await _pump(tester, env: env);
      h.connectivity.reportNetworkFailure();
      await tester.pumpAndSettle();
      await tester.tap(find.text('Aceitar').first, warnIfMissed: false);
      await tester.pumpAndSettle();
      expect(env.review.count('reviewItem:aceitar'), 0);
      expect(find.textContaining('Sem ligação à internet'), findsOneWidget);
    });
  });

  group('etapas 3 e 4', () {
    testWidgets('etapa 3: "Abrir a ficha" principal e enviado bloqueado', (
      tester,
    ) async {
      await _pump(tester, env: SheetEnv(stage: RequestStage.inReview));
      expect(find.text('Abrir a ficha'), findsWidgets);
      expect(find.text('Marcar como enviado às seguradoras'), findsWidgets);
      expect(find.text('Exporte a ficha primeiro.'), findsWidgets);
    });

    testWidgets('etapa 4: só leitura, sem decisões', (tester) async {
      await _pump(tester, env: SheetEnv(stage: RequestStage.sentToInsurers));
      expect(find.text('Aceitar'), findsNothing);
      expect(find.text('Abrir a ficha (só leitura)'), findsWidgets);
      expect(find.text('Ler de novo'), findsNothing);
    });
  });

  group('desktop: margem fixa', () {
    testWidgets('a esquerda faz scroll e a margem não se mexe', (tester) async {
      await _pump(tester);
      final margin = find.text('Revisão').first;
      final before = tester.getTopLeft(margin);
      await tester.drag(
        find.text('Revisão dos documentos'),
        const Offset(0, -500),
        kind: PointerDeviceKind.touch,
      );
      await tester.pumpAndSettle();
      expect(tester.getTopLeft(margin), before);
      // O conteúdo da esquerda subiu.
      expect(
        tester.getTopLeft(find.text('Revisão dos documentos')).dy,
        lessThan(300),
      );
      expect(find.byType(StickyPanelLayout), findsOneWidget);
    });
  });

  group('tamanhos e escala de texto', () {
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
        expect(find.text('Revisão dos documentos'), findsOneWidget);
      });
    }
  });
}
