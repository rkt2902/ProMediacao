import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:promediacao/core/widgets/widgets.dart';

import '../test_app.dart';

void main() {
  testWidgets('showReason false: razão só na etiqueta falada, não desenhada', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await pumpApp(
      tester,
      const Center(
        child: PrimaryButton(
          label: 'Adicionar seguro',
          onPressed: null,
          disabledReason: 'Sem ligação.',
          showReason: false,
        ),
      ),
    );
    expect(find.text('Sem ligação.'), findsNothing);
    expect(
      find.bySemanticsLabel('Adicionar seguro. Sem ligação.'),
      findsOneWidget,
    );
    handle.dispose();
  });

  testWidgets('showReason true (por defeito): razão desenhada', (tester) async {
    await pumpApp(
      tester,
      const Center(
        child: SecondaryButton(
          label: 'Editar',
          onPressed: null,
          disabledReason: 'Sem ligação.',
        ),
      ),
    );
    expect(find.text('Sem ligação.'), findsOneWidget);
  });

  testWidgets('FieldError: frase desenhada e anunciada', (tester) async {
    final handle = tester.ensureSemantics();
    await pumpApp(tester, const Center(child: FieldError('Escolha o ano.')));
    expect(find.text('Escolha o ano.'), findsOneWidget);
    expect(find.byIcon(Icons.error_outline), findsOneWidget);
    handle.dispose();
  });
}
