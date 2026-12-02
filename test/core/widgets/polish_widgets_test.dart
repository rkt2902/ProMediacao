// Polimento da 004a: botões que nunca quebram, ButtonPair, ação de texto
// inline e recorte sem caixa.
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:promediacao/core/design/app_theme.dart';
import 'package:promediacao/core/design/tokens.dart';
import 'package:promediacao/core/design/typography.dart';
import 'package:promediacao/core/widgets/widgets.dart';
import 'package:promediacao/features/mediator/presentation/form_parts.dart';

Future<void> _pump(WidgetTester tester, Widget child, {double width = 360}) {
  tester.view.physicalSize = Size(width, 800);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  return tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.light(),
      home: Scaffold(
        body: Align(
          alignment: Alignment.topLeft,
          child: SizedBox(width: width, child: child),
        ),
      ),
    ),
  );
}

void main() {
  testWidgets('texto de botão nunca quebra (uma linha só)', (tester) async {
    await _pump(
      tester,
      const Row(
        children: [
          Flexible(
            child: SecondaryButton(
              label: 'Pedir de novo',
              icon: Icons.replay,
              tight: true,
              onPressed: null,
            ),
          ),
        ],
      ),
      width: 200,
    );
    expect(tester.getSize(find.text('Pedir de novo')).height, lessThan(30));
  });

  testWidgets('PrimaryButton aceita ícone', (tester) async {
    await _pump(
      tester,
      PrimaryButton(
        label: 'Exportar PDF',
        icon: Icons.picture_as_pdf,
        onPressed: () {},
      ),
    );
    expect(find.byIcon(Icons.picture_as_pdf), findsOneWidget);
  });

  group('ButtonPair', () {
    Widget pair() => ButtonPair(
      first: SecondaryButton(label: 'Aceitar', onPressed: () {}),
      second: SecondaryButton(label: 'Pedir de novo', onPressed: () {}),
    );

    testWidgets('lado a lado quando as larguras próprias cabem', (
      tester,
    ) async {
      await _pump(tester, pair(), width: 700);
      final a = tester.getRect(find.widgetWithText(SecondaryButton, 'Aceitar'));
      final b = tester.getRect(
        find.widgetWithText(SecondaryButton, 'Pedir de novo'),
      );
      expect(a.top, b.top);
      expect(b.left - a.right, AppSpace.s12);
    });

    testWidgets('empilha à largura da coluna quando não cabem', (tester) async {
      await _pump(tester, pair(), width: 250);
      final a = tester.getRect(find.widgetWithText(SecondaryButton, 'Aceitar'));
      final b = tester.getRect(
        find.widgetWithText(SecondaryButton, 'Pedir de novo'),
      );
      expect(b.top - a.bottom, AppSpace.s8);
      expect(a.width, 250);
      expect(b.width, 250);
      expect(tester.takeException(), isNull);
    });
  });

  testWidgets('ButtonPair fill: larguras iguais lado a lado', (tester) async {
    await _pump(
      tester,
      ButtonPair(
        fill: true,
        first: const PrimaryButton(label: 'Exportar PDF', onPressed: null),
        second: const SecondaryButton(label: 'Exportar Excel', onPressed: null),
      ),
      width: 700,
    );
    final a = tester.getRect(find.byType(PrimaryButton));
    final b = tester.getRect(find.byType(SecondaryButton));
    expect(a.width, b.width);
    expect(b.right, 700);
    expect(a.top, b.top);
  });

  testWidgets('ação inline que parte a linha começa sem recuo', (tester) async {
    await _pump(
      tester,
      Text.rich(
        TextSpan(
          children: [
            const TextSpan(text: 'Lido como choque colisão e capotamento'),
            inlineActionSpan(
              TextAction(label: 'Ler', inline: true, onPressed: () {}),
            ),
          ],
        ),
      ),
      width: 200,
    );
    final r = tester.getRect(find.widgetWithText(TextAction, 'Ler'));
    expect(r.top, greaterThan(20));
    final label = tester.getRect(find.text('Ler'));
    expect(label.left, lessThan(AppSpace.s8 + 1));
  });

  group('TextAction inline', () {
    testWidgets(
      'altura de layout da linha (não soma ao texto) e toque no centro',
      (tester) async {
        var taps = 0;
        await _pump(
          tester,
          Text.rich(
            TextSpan(
              children: [
                const TextSpan(text: 'A confirmar · p. 2'),
                WidgetSpan(
                  alignment: PlaceholderAlignment.baseline,
                  baseline: TextBaseline.alphabetic,
                  child: TextAction(
                    label: 'Ver',
                    inline: true,
                    onPressed: () => taps++,
                  ),
                ),
              ],
            ),
          ),
        );
        final r = tester.getRect(find.widgetWithText(TextAction, 'Ver'));
        expect(r.height, lessThan(30));
        await tester.tapAt(r.center);
        expect(taps, 1);
      },
    );
  });

  testWidgets('TextAction inline a 1.3: escala aplicada uma só vez', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: const TextScaler.linear(1.3)),
          child: child!,
        ),
        home: const Scaffold(
          body: Text.rich(
            TextSpan(
              children: [
                TextSpan(text: 'Lido '),
                WidgetSpan(
                  alignment: PlaceholderAlignment.baseline,
                  baseline: TextBaseline.alphabetic,
                  child: TextAction(
                    label: 'Ver',
                    inline: true,
                    onPressed: null,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    final h = tester.getRect(find.widgetWithText(TextAction, 'Ver')).height;
    final expected =
        AppType.corpoPequeno.height! * AppType.corpoPequeno.fontSize! * 1.3;
    expect(h, closeTo(expected, 1));
  });

  testWidgets('DocumentCropMissing: frase e "Ver o documento"', (tester) async {
    var views = 0;
    await _pump(
      tester,
      DocumentCropMissing(
        message: 'Sem recorte para este valor.',
        actionLabel: 'Ver o documento',
        onView: () => views++,
      ),
    );
    expect(find.text('Sem recorte para este valor.'), findsOneWidget);
    await tester.tap(find.text('Ver o documento'));
    expect(views, 1);
    expect(
      tester.getSize(find.byType(DocumentCropMissing)).height,
      AppSize.recorte,
    );
  });
}
