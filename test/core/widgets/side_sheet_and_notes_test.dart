import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:promediacao/core/design/tokens.dart';
import 'package:promediacao/core/widgets/widgets.dart';

import '../test_app.dart';

void main() {
  testWidgets('folha lateral de 440 à direita, Esc fecha', (tester) async {
    await pumpApp(
      tester,
      Builder(
        builder: (context) => TextButton(
          onPressed: () => showSideSheet<void>(
            context,
            builder: (_) => const Text('conteúdo da folha'),
          ),
          child: const Text('abrir'),
        ),
      ),
      width: 1000,
    );
    await tester.tap(find.text('abrir'));
    await tester.pumpAndSettle();
    expect(find.text('conteúdo da folha'), findsOneWidget);
    final r = tester.getRect(
      find
          .ancestor(
            of: find.text('conteúdo da folha'),
            matching: find.byType(SizedBox),
          )
          .first,
    );
    expect(r.width, AppSize.folhaLateral);
    expect(r.right, 1000);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.text('conteúdo da folha'), findsNothing);
  });

  testWidgets('ReasonNote: voz do mediador sobre papel, com barra cartolina', (
    tester,
  ) async {
    await pumpApp(
      tester,
      const ReasonNote(
        label: 'Motivo de Ana Martins',
        text: 'Não conseguimos ler a foto.',
        dateLabel: '30 nov 2026',
      ),
    );
    expect(find.text('Motivo de Ana Martins'), findsOneWidget);
    expect(find.text('Não conseguimos ler a foto.'), findsOneWidget);
    final box = tester.widget<Container>(
      find.descendant(
        of: find.byType(ReasonNote),
        matching: find.byType(Container),
      ),
    );
    final deco = box.decoration! as BoxDecoration;
    expect(deco.color, AppColors.papel);
  });

  testWidgets('AppTextBox: realce, erro e uma linha sem sair do campo', (
    tester,
  ) async {
    final c = TextEditingController(text: '213456789');
    addTearDown(c.dispose);
    await pumpApp(
      tester,
      AppTextBox(
        controller: c,
        semanticsLabel: 'NIF',
        fill: AppColors.realce,
        error: true,
      ),
    );
    expect(find.byType(TextField), findsOneWidget);
    expect(
      tester.getSize(find.byType(AppTextBox)).height,
      greaterThanOrEqualTo(AppSize.campo),
    );
    await tester.enterText(find.byType(TextField), '5');
    expect(c.text, '5');
  });
}
