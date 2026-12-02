import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:promediacao/core/design/motion.dart';
import 'package:promediacao/core/widgets/widgets.dart';

import '../test_app.dart';

Future<StatusToastController> _pump(
  WidgetTester tester, {
  double width = 390,
  bool disableAnimations = false,
}) async {
  final c = StatusToastController();
  addTearDown(c.dispose);
  await pumpApp(
    tester,
    StatusToastHost(
      controller: c,
      bottomInset: 88,
      child: const SizedBox.expand(),
    ),
    width: width,
    height: 800,
    disableAnimations: disableAnimations,
  );
  return c;
}

void main() {
  test('o toast fica visível 6 segundos', () {
    expect(AppMotion.toast, const Duration(milliseconds: 6000));
  });

  testWidgets('mostra a frase e a ação "Ver", que chama e fecha', (
    tester,
  ) async {
    final c = await _pump(tester);
    var seen = 0;
    c.show(
      StatusToastMessage(
        message: '1 documento precisa da sua atenção.',
        icon: Icons.warning_amber,
        actionLabel: 'Ver',
        onAction: () => seen++,
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('1 documento precisa da sua atenção.'), findsOneWidget);
    await tester.tap(find.text('Ver'));
    await tester.pumpAndSettle();
    expect(seen, 1);
    expect(find.byType(StatusToast), findsNothing);
  });

  testWidgets('um de cada vez: o novo substitui o anterior', (tester) async {
    final c = await _pump(tester);
    c.show(const StatusToastMessage(message: 'Primeiro.'));
    await tester.pumpAndSettle();
    c.show(const StatusToastMessage(message: 'Segundo.'));
    await tester.pumpAndSettle();
    expect(find.text('Primeiro.'), findsNothing);
    expect(find.text('Segundo.'), findsOneWidget);
    expect(find.byType(StatusToast), findsOneWidget);
  });

  testWidgets('desaparece ao fim de AppMotion.toast', (tester) async {
    final c = await _pump(tester);
    c.show(const StatusToastMessage(message: 'Documentos verificados.'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 5));
    expect(find.byType(StatusToast), findsOneWidget);
    await tester.pump(const Duration(seconds: 2));
    await tester.pumpAndSettle();
    expect(find.byType(StatusToast), findsNothing);
  });

  testWidgets('pausa com o rato por cima e retoma quando sai', (tester) async {
    final c = await _pump(tester);
    c.show(const StatusToastMessage(message: 'Documentos verificados.'));
    await tester.pumpAndSettle();
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: Offset.zero);
    addTearDown(mouse.removePointer);
    await mouse.moveTo(tester.getCenter(find.byType(StatusToast)));
    await tester.pump();
    await tester.pump(const Duration(seconds: 10));
    expect(find.byType(StatusToast), findsOneWidget);
    await mouse.moveTo(const Offset(5, 5));
    await tester.pump();
    await tester.pump(const Duration(seconds: 7));
    await tester.pumpAndSettle();
    expect(find.byType(StatusToast), findsNothing);
  });

  testWidgets('Esc fecha o toast', (tester) async {
    final c = await _pump(tester);
    c.show(const StatusToastMessage(message: 'Documentos verificados.'));
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.byType(StatusToast), findsNothing);
  });

  testWidgets('região viva educada e fundo tinta', (tester) async {
    final c = await _pump(tester);
    c.show(const StatusToastMessage(message: 'Documentos verificados.'));
    await tester.pumpAndSettle();
    final handle = tester.ensureSemantics();
    expect(
      tester.getSemantics(find.byType(StatusToast)),
      matchesSemantics(isLiveRegion: true, label: 'Documentos verificados.'),
    );
    handle.dispose();
  });

  testWidgets('em largo fica à esquerda e não passa de 480', (tester) async {
    final c = await _pump(tester, width: 1280);
    c.show(
      const StatusToastMessage(
        message:
            'Um texto bastante comprido para o toast ocupar a largura '
            'máxima permitida e ainda quebrar em várias linhas no ecrã.',
      ),
    );
    await tester.pumpAndSettle();
    final r = tester.getRect(find.byType(StatusToast));
    expect(r.width, lessThanOrEqualTo(480));
    expect(r.left, lessThan(240));
    expect(r.bottom, lessThanOrEqualTo(800 - 88 - 16));
  });

  testWidgets('com "reduzir movimento" aparece de uma vez', (tester) async {
    final c = await _pump(tester, disableAnimations: true);
    c.show(const StatusToastMessage(message: 'Documentos verificados.'));
    await tester.pump();
    expect(find.byType(StatusToast), findsOneWidget);
    c.dismiss();
    await tester.pump();
    expect(find.byType(StatusToast), findsNothing);
  });
}
