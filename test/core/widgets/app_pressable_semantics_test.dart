import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:promediacao/core/widgets/widgets.dart';

import '../test_app.dart';

/// Nós de botão na árvore de semântica da app.
List<SemanticsNode> _buttons(WidgetTester tester) {
  final out = <SemanticsNode>[];
  void walk(SemanticsNode n) {
    if (n.getSemanticsData().flagsCollection.isButton) out.add(n);
    n.visitChildren((c) {
      walk(c);
      return true;
    });
  }

  // ignore: deprecated_member_use
  walk(tester.binding.pipelineOwner.semanticsOwner!.rootSemanticsNode!);
  return out;
}

void main() {
  testWidgets('cada AppPressable gera um só nó de botão (bug 16)', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    var taps = 0;
    final focus = FocusNode();
    addTearDown(focus.dispose);
    await pumpApp(
      tester,
      Center(
        child: AppPressable(
          focusNode: focus,
          semanticsLabel: 'Entrar',
          onPressed: () => taps++,
          builder: (context, state) => const SizedBox(
            width: 120,
            height: 48,
            child: Center(child: Text('Entrar')),
          ),
        ),
      ),
    );

    final buttons = _buttons(tester);
    expect(buttons, hasLength(1));
    final data = buttons.single.getSemanticsData();
    expect(data.label, contains('Entrar'));
    expect(data.flagsCollection.isEnabled, ui.Tristate.isTrue);
    expect(data.hasAction(SemanticsAction.tap), isTrue);

    // Teclado: foco e Enter continuam a ativar.
    focus.requestFocus();
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    expect(taps, 1);
    handle.dispose();
  });

  testWidgets('AppPressable desativado: um nó de botão, sem ação de toque', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await pumpApp(
      tester,
      Center(
        child: AppPressable(
          semanticsLabel: 'Enviar',
          onPressed: null,
          builder: (context, state) =>
              const SizedBox(width: 120, height: 48, child: Text('Enviar')),
        ),
      ),
    );
    final buttons = _buttons(tester);
    expect(buttons, hasLength(1));
    final data = buttons.single.getSemanticsData();
    expect(data.label, contains('Enviar'));
    expect(data.flagsCollection.isEnabled, ui.Tristate.isFalse);
    expect(data.hasAction(SemanticsAction.tap), isFalse);
    handle.dispose();
  });
}
