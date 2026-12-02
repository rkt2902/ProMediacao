import 'package:flutter/gestures.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:promediacao/core/widgets/widgets.dart';

import '../test_app.dart';

void main() {
  Widget layout({int panelRows = 3}) => StickyPanelLayout(
    leftWidth: 640,
    panelWidth: 352,
    left: Column(
      children: [
        for (var i = 0; i < 40; i++)
          SizedBox(height: 100, child: Text('linha $i')),
      ],
    ),
    panel: PanelScroll(
      body: Column(
        children: [
          for (var i = 0; i < panelRows; i++)
            SizedBox(height: 120, child: Text('ponto $i')),
        ],
      ),
      footer: const SizedBox(height: 80, child: Text('rodapé')),
    ),
  );

  testWidgets('a esquerda faz scroll e o painel fica onde está', (
    tester,
  ) async {
    await pumpApp(tester, layout(), width: 1280, height: 700);
    final panel = tester.getTopLeft(find.text('ponto 0'));
    await tester.drag(
      find.text('linha 0'),
      const Offset(0, -900),
      kind: PointerDeviceKind.touch,
    );
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(find.text('ponto 0')), panel);
    expect(find.text('linha 0').hitTestable(), findsNothing);
  });

  testWidgets('painel mais alto que a janela: scroll interno e rodapé fixo', (
    tester,
  ) async {
    await pumpApp(tester, layout(panelRows: 12), width: 1280, height: 500);
    final footer = tester.getTopLeft(find.text('rodapé'));
    expect(footer.dy + 80, lessThanOrEqualTo(500));
    await tester.drag(
      find.text('ponto 0'),
      const Offset(0, -400),
      kind: PointerDeviceKind.touch,
    );
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(find.text('rodapé')), footer);
    expect(find.text('ponto 0').hitTestable(), findsNothing);
    expect(find.text('ponto 8'), findsOneWidget);
  });

  testWidgets('painel curto não ocupa a altura toda', (tester) async {
    await pumpApp(tester, layout(panelRows: 1), width: 1280, height: 700);
    expect(tester.getRect(find.byType(PanelScroll)).height, lessThan(300));
  });
}
