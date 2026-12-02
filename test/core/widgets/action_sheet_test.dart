import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:promediacao/core/widgets/widgets.dart';

import '../test_app.dart';

Future<void> _open(
  WidgetTester tester,
  Future<String?> Function() action, {
  double width = 800,
  void Function(bool)? onResult,
}) async {
  await pumpApp(
    tester,
    Builder(
      builder: (context) => TextButton(
        onPressed: () async {
          final ok = await showActionSheet(
            context,
            title: 'Aceitar 3 itens?',
            message: 'Aceitar não confirma campos.',
            confirmLabel: 'Aceitar',
            loadingLabel: 'A aceitar…',
            action: action,
          );
          onResult?.call(ok);
        },
        child: const Text('abrir'),
      ),
    ),
    width: width,
  );
  await tester.tap(find.text('abrir'));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('sucesso fecha a folha e devolve true', (tester) async {
    bool? result;
    await _open(tester, () async => null, onResult: (v) => result = v);
    expect(find.text('Aceitar 3 itens?'), findsOneWidget);
    await tester.tap(find.text('Aceitar'));
    await tester.pumpAndSettle();
    expect(find.text('Aceitar 3 itens?'), findsNothing);
    expect(result, isTrue);
  });

  testWidgets('erro fica dentro da folha, com "Tentar de novo"', (
    tester,
  ) async {
    var calls = 0;
    bool? result;
    await _open(tester, () async {
      calls++;
      return calls == 1 ? 'Nada mudou. Tente de novo.' : null;
    }, onResult: (v) => result = v);
    await tester.tap(find.text('Aceitar'));
    await tester.pumpAndSettle();
    expect(find.text('Aceitar 3 itens?'), findsOneWidget);
    expect(find.text('Nada mudou. Tente de novo.'), findsOneWidget);
    expect(find.text('Tentar de novo'), findsOneWidget);
    expect(result, isNull);
    await tester.tap(find.text('Tentar de novo'));
    await tester.pumpAndSettle();
    expect(calls, 2);
    expect(find.text('Aceitar 3 itens?'), findsNothing);
    expect(result, isTrue);
  });

  testWidgets('cancelar devolve false; compacto também funciona', (
    tester,
  ) async {
    bool? result;
    await _open(
      tester,
      () async => null,
      width: 390,
      onResult: (v) => result = v,
    );
    await tester.tap(find.text('Cancelar'));
    await tester.pumpAndSettle();
    expect(result, isFalse);
  });
}
