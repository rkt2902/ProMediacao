import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:promediacao/core/design/tokens.dart';
import 'package:promediacao/core/widgets/widgets.dart';

import '../../features/mediator/presentation/sheet_harness.dart' show tinyPng;
import '../test_app.dart';

DocumentBitmap _bitmap({int turns = 0}) => DocumentBitmap(
  bytes: tinyPng,
  width: 1000,
  height: 600,
  quarterTurns: turns,
);

void main() {
  test('AppSize.recorte são dois alvos de 48', () {
    expect(AppSize.recorte, 2 * AppSize.alvoMinimo);
  });

  test('voltas de 90 graus', () {
    expect(DocumentBitmap.turnsFor(0), 0);
    expect(DocumentBitmap.turnsFor(90), 1);
    expect(DocumentBitmap.turnsFor(-90), 3);
    expect(DocumentBitmap.turnsFor(180), 2);
    expect(_bitmap(turns: 1).uprightWidth, 600);
    expect(_bitmap(turns: 1).uprightHeight, 1000);
  });

  testWidgets('o recorte tem a altura do token e a descrição para a leitura '
      'de ecrã', (tester) async {
    await pumpApp(
      tester,
      SizedBox(
        width: 400,
        child: DocumentCrop(
          bitmap: _bitmap(),
          box: const Rect.fromLTWH(0.1, 0.2, 0.3, 0.1),
          caption: 'Verso · NIF',
          semanticsLabel: 'Recorte do verso do Cartão de Cidadão, NIF',
        ),
      ),
    );
    expect(tester.getSize(find.byType(DocumentCrop)).height, AppSize.recorte);
    expect(find.text('Verso · NIF'), findsOneWidget);
    expect(
      find.bySemanticsLabel('Recorte do verso do Cartão de Cidadão, NIF'),
      findsOneWidget,
    );
  });

  testWidgets('a página inteira vela o resto à volta da caixa', (tester) async {
    await pumpApp(
      tester,
      SizedBox(
        width: 400,
        child: DocumentPage(
          bitmap: _bitmap(),
          box: const Rect.fromLTWH(0.1, 0.2, 0.3, 0.1),
        ),
      ),
    );
    final page = tester.getRect(find.byType(DocumentPage));
    expect(page.width, 400);
    expect(page.height, closeTo(240, 0.5));
    final veils = find.byWidgetPredicate(
      (w) => w is ColoredBox && w.color == AppColors.veu,
    );
    expect(veils, findsNWidgets(4));
  });

  testWidgets('sem caixa a página não leva véu', (tester) async {
    await pumpApp(
      tester,
      SizedBox(width: 300, child: DocumentPage(bitmap: _bitmap())),
    );
    expect(
      find.byWidgetPredicate(
        (w) => w is ColoredBox && w.color == AppColors.veu,
      ),
      findsNothing,
    );
  });
}
