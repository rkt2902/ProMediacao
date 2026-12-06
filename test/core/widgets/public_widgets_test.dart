import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:promediacao/core/widgets/widgets.dart';

import '../test_app.dart';

const _opts = [
  ChoiceOption(value: 'a', label: 'Alfa'),
  ChoiceOption(value: 'b', label: 'Beta'),
  ChoiceOption(value: 'c', label: 'Gama'),
];

void main() {
  group('CheckRow em modo radio', () {
    testWidgets('só recebe true e tocar no escolhido não faz nada', (
      tester,
    ) async {
      final calls = <bool>[];
      var checked = false;
      await pumpApp(
        tester,
        StatefulBuilder(
          builder: (context, set) => CheckRow(
            label: 'Opção',
            checked: checked,
            radio: true,
            onChanged: (v) {
              calls.add(v);
              set(() => checked = v);
            },
          ),
        ),
      );
      expect(find.byIcon(Icons.radio_button_unchecked), findsOneWidget);
      await tester.tap(find.text('Opção'));
      await tester.pump();
      expect(calls, [true]);
      expect(find.byIcon(Icons.radio_button_checked), findsOneWidget);
      await tester.tap(find.text('Opção'));
      await tester.pump();
      expect(calls, [true]);
    });
  });

  group('ChoiceField', () {
    Widget field({
      String? value,
      ValueChanged<String>? onChanged,
      VoidCallback? onClear,
      bool searchable = false,
    }) => ChoiceField(
      label: 'Distrito',
      options: _opts,
      value: value,
      onChanged: onChanged ?? (_) {},
      onClear: onClear,
      searchable: searchable,
    );

    for (final w in [320.0, 800.0]) {
      testWidgets('escolher abre a lista e devolve o valor ($w)', (
        tester,
      ) async {
        String? got;
        await pumpApp(
          tester,
          Padding(
            padding: const EdgeInsets.all(16),
            child: field(onChanged: (v) => got = v),
          ),
          width: w,
        );
        expect(find.text('Escolher'), findsOneWidget);
        await tester.tap(find.text('Escolher'));
        await tester.pumpAndSettle();
        expect(find.text('Beta'), findsOneWidget);
        await tester.tap(find.text('Beta'));
        await tester.pumpAndSettle();
        expect(got, 'b');
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('com valor mostra-o e "Alterar"', (tester) async {
      await pumpApp(
        tester,
        Padding(
          padding: const EdgeInsets.all(16),
          child: field(value: 'c'),
        ),
      );
      expect(find.text('Gama'), findsOneWidget);
      expect(find.text('Alterar'), findsOneWidget);
    });

    testWidgets('procurar filtra a lista', (tester) async {
      await pumpApp(
        tester,
        Padding(
          padding: const EdgeInsets.all(16),
          child: field(searchable: true),
        ),
      );
      await tester.tap(find.text('Escolher'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(EditableText).last, 'gam');
      await tester.pumpAndSettle();
      expect(find.text('Gama'), findsOneWidget);
      expect(find.text('Alfa'), findsNothing);
    });

    testWidgets('"Sem indicar" limpa o valor', (tester) async {
      var cleared = false;
      await pumpApp(
        tester,
        Padding(
          padding: const EdgeInsets.all(16),
          child: field(value: 'a', onClear: () => cleared = true),
        ),
      );
      await tester.tap(find.text('Alterar'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Sem indicar'));
      await tester.pumpAndSettle();
      expect(cleared, isTrue);
    });
  });

  group('PublicSummarySheet', () {
    const rows = [
      SummarySheetRow(label: 'Distrito', value: 'Braga'),
      SummarySheetRow(
        label: 'Idade',
        value: '30-39',
        simplifiedFrom: '34 anos',
      ),
    ];
    Widget sheet({required bool marks, bool selectable = true}) =>
        PublicSummarySheet(
          title: 'Pedido público',
          subtitle: 'Automóvel',
          rows: rows,
          showSimplifications: marks,
          selectable: selectable,
        );

    testWidgets('cliente vê a marca de simplificação', (tester) async {
      await pumpApp(tester, SingleChildScrollView(child: sheet(marks: true)));
      expect(find.textContaining('Simplificámos isto'), findsOneWidget);
      expect(find.textContaining('34 anos'), findsOneWidget);
    });

    testWidgets('mediador nunca vê a marca', (tester) async {
      await pumpApp(
        tester,
        SingleChildScrollView(child: sheet(marks: false, selectable: false)),
      );
      expect(find.textContaining('Simplificámos'), findsNothing);
      expect(find.textContaining('34 anos'), findsNothing);
      expect(find.byType(SelectionArea), findsNothing);
    });

    testWidgets('selecionável por omissão', (tester) async {
      await pumpApp(tester, SingleChildScrollView(child: sheet(marks: true)));
      expect(find.byType(SelectionArea), findsOneWidget);
    });

    for (final w in [320.0, 390.0, 800.0]) {
      testWidgets('sem overflow a $w com escala 1.3', (tester) async {
        await pumpApp(
          tester,
          SingleChildScrollView(child: sheet(marks: true)),
          width: w,
          textScale: 1.3,
        );
        expect(tester.takeException(), isNull);
      });
    }
  });
}
