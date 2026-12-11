import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:promediacao/core/design/tokens.dart';
import 'package:promediacao/core/format/sizes.dart';
import 'package:promediacao/core/widgets/widgets.dart';

import '../test_app.dart';

void main() {
  test('AppStroke.seccao é 2', () => expect(AppStroke.seccao, 2));

  test('tamanhos com vírgula decimal', () {
    expect(AppSizes.bytes(512), '512 B');
    expect(AppSizes.bytes(840 * 1024), '840 KB');
    expect(AppSizes.bytes((1.8 * 1024 * 1024).round()), '1,8 MB');
  });

  testWidgets('ItemProgress: segmentos, cores e leitura de ecrã', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await pumpApp(
      tester,
      const ItemProgress(total: 6, done: 3, width: AppSize.colunaEtapa),
    );
    Color colorOf(int i) =>
        (tester
                    .widget<AnimatedContainer>(
                      find.byKey(ValueKey('item-progress-$i')),
                    )
                    .decoration!
                as BoxDecoration)
            .color!;
    for (var i = 0; i < 6; i++) {
      expect(colorOf(i), i < 3 ? AppColors.tinta : AppColors.regua);
    }
    expect(find.bySemanticsLabel('3 de 6 itens respondidos'), findsOneWidget);
    expect(
      tester.getSize(find.byType(ItemProgress)).width,
      AppSize.colunaEtapa,
    );
    handle.dispose();
  });

  testWidgets('ItemProgress sem itens não desenha nada', (tester) async {
    await pumpApp(tester, const ItemProgress(total: 0, done: 0));
    expect(find.byKey(const ValueKey('item-progress-0')), findsNothing);
  });

  testWidgets('SectionHeader: régua de 2 a tinta, título e contagem', (
    tester,
  ) async {
    await pumpApp(
      tester,
      const SectionHeader(title: 'Por responder', count: '2'),
    );
    expect(find.text('Por responder'), findsOneWidget);
    expect(find.text('2'), findsOneWidget);
    final rule = tester.widget<Container>(find.byType(Container).first);
    expect((rule.constraints!.maxHeight), AppStroke.seccao);
  });

  testWidgets('MessageNote: barra cartolina à esquerda, sem ícone', (
    tester,
  ) async {
    await pumpApp(
      tester,
      const MessageNote(
        label: 'Mensagem de Ana Martins',
        dateLabel: '27 nov 2026, 10:14',
        text: 'Bom dia.',
      ),
    );
    expect(find.text('Mensagem de Ana Martins'), findsOneWidget);
    expect(find.text('Bom dia.'), findsOneWidget);
    expect(find.byType(Icon), findsNothing);
  });

  testWidgets('WorkSheet: em compacto sangra até às bordas', (tester) async {
    await pumpApp(
      tester,
      const Padding(
        padding: EdgeInsets.symmetric(horizontal: AppSpace.s16),
        child: WorkSheet(child: SizedBox(height: 40, width: double.infinity)),
      ),
      width: 390,
    );
    expect(tester.takeException(), isNull);
    final rect = tester.getRect(find.byType(WorkSheet));
    expect(rect.width, 390 - 2 * AppSpace.s16);
  });
}
