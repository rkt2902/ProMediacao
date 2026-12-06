import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:promediacao/core/widgets/widgets.dart';

import '../test_app.dart';

const _covs = [
  OfferSheetCoverage(label: 'Responsabilidade civil', included: true),
  OfferSheetCoverage(label: 'Quebra de vidros', included: false),
];

OfferSheet _sheet(
  String name, {
  String? note,
  OfferSheetStatus status = OfferSheetStatus.normal,
  bool compact = false,
  Widget? action,
  String? statusNote,
}) => OfferSheet(
  data: OfferSheetData(
    name: name,
    kicker: const ['Oferta 1 de 3', 'Recebida a 4 dez 2026, 11:02'],
    place: 'Porto · N.º ASF 407 285 113',
    premium: '410 a 520 €',
    premiumSub: 'por ano · cerca de 34 a 43 € por mês',
    insurer: 'Fidelidade',
    coverages: _covs,
    deductible: '2% do valor do veículo',
    validUntil: '18 dez 2026',
    note: note,
  ),
  status: status,
  compact: compact,
  action: action,
  statusNote: statusNote,
  semanticsLabel: 'Oferta 1 de 3, $name',
);

Widget _button(String key) => SecondaryButton(
  key: Key(key),
  label: 'Escolher esta oferta',
  onPressed: () {},
);

void main() {
  for (final w in [320.0, 390.0, 768.0, 1280.0]) {
    for (final scale in [1.0, 1.3]) {
      testWidgets('uma folha a $w com texto a $scale', (tester) async {
        await pumpApp(
          tester,
          SingleChildScrollView(
            child: _sheet(
              'Gabinete de Mediação de Seguros Vale do Sousa & Filhos, Lda.',
              note: 'Valor para condutor único com mais de 10 anos de carta.',
              action: _button('b'),
            ),
          ),
          width: w,
          textScale: scale,
        );
        expect(tester.takeException(), isNull);
        expect(find.text('Indicativo'), findsOneWidget);
        expect(find.text('Sem quebra de vidros'), findsOneWidget);
        expect(find.byIcon(Icons.remove_circle_outline), findsOneWidget);
        expect(find.text('Escolher esta oferta'), findsOneWidget);
      });
    }
  }

  testWidgets('sem nota diz "Sem nota."', (tester) async {
    await pumpApp(tester, SingleChildScrollView(child: _sheet('Minho')));
    expect(find.text('Sem nota.'), findsOneWidget);
  });

  testWidgets('modo compacto: só cabeça, prémio e seguradora', (tester) async {
    await pumpApp(
      tester,
      SingleChildScrollView(child: _sheet('Ribeira', compact: true)),
    );
    expect(find.text('Seguradora'), findsOneWidget);
    expect(find.text('Coberturas'), findsNothing);
    expect(find.text('Nota do escritório'), findsNothing);
    expect(find.text('Indicativo'), findsOneWidget);
  });

  testWidgets('expirada tem carimbo e frase; indisponível só a cabeça', (
    tester,
  ) async {
    await pumpApp(
      tester,
      SingleChildScrollView(
        child: Column(
          children: [
            _sheet(
              'A',
              status: OfferSheetStatus.expired,
              statusNote: 'Válida até 12 dez 2026. Já não pode ser escolhida.',
            ),
            _sheet(
              'B',
              status: OfferSheetStatus.unavailable,
              statusNote: 'Esta oferta já não pode ser escolhida.',
            ),
          ],
        ),
      ),
      height: 2400,
    );
    expect(find.text('EXPIRADA'), findsOneWidget);
    expect(find.text('JÁ NÃO DISPONÍVEL'), findsOneWidget);
    expect(
      find.text('Válida até 12 dez 2026. Já não pode ser escolhida.'),
      findsOneWidget,
    );
    // A indisponível não mostra valores.
    expect(find.text('Indicativo'), findsOneWidget);
  });

  group('OfferSheetGroup', () {
    Widget group() => SingleChildScrollView(
      child: OfferSheetGroup(
        sheets: [
          _sheet('Ribeira Seguros', note: 'Nota curta.', action: _button('b1')),
          _sheet(
            'Gabinete de Mediação de Seguros Vale do Sousa & Filhos, Lda.',
            note:
                'Valor para condutor único com mais de 10 anos de carta. '
                'Inclui proteção de bónus; a franquia pode baixar para 2% '
                'com um pequeno acréscimo no prémio, se preferir. Confirmo '
                'depois de ver os dados.',
            action: _button('b2'),
          ),
          _sheet('Minho Seguros Mediação', action: _button('b3')),
        ],
      ),
    );

    testWidgets('em largo as linhas alinham entre folhas', (tester) async {
      await pumpApp(tester, group(), width: 1040, height: 1600);
      expect(tester.takeException(), isNull);
      final tops = [
        for (final k in ['b1', 'b2', 'b3'])
          tester.getTopLeft(find.byKey(Key(k))).dy,
      ];
      expect(tops[1], tops[0]);
      expect(tops[2], tops[0]);
      final seguradoras = find.text('Seguradora');
      expect(seguradoras, findsNWidgets(3));
      final ys = [
        for (var i = 0; i < 3; i++) tester.getTopLeft(seguradoras.at(i)).dy,
      ];
      expect(ys[1], ys[0]);
      expect(ys[2], ys[0]);
      // Lado a lado: x diferentes.
      expect(
        tester.getTopLeft(find.byKey(const Key('b2'))).dx,
        greaterThan(tester.getTopLeft(find.byKey(const Key('b1'))).dx),
      );
    });

    for (final w in [320.0, 390.0, 768.0]) {
      testWidgets('a $w ficam empilhadas', (tester) async {
        await pumpApp(tester, group(), width: w, height: 4000, textScale: 1.3);
        expect(tester.takeException(), isNull);
        final y1 = tester.getTopLeft(find.byKey(const Key('b1'))).dy;
        final y2 = tester.getTopLeft(find.byKey(const Key('b2'))).dy;
        final y3 = tester.getTopLeft(find.byKey(const Key('b3'))).dy;
        expect(y2, greaterThan(y1));
        expect(y3, greaterThan(y2));
      });
    }

    testWidgets('a 1280 com texto a 1.3 não rebenta', (tester) async {
      await pumpApp(tester, group(), width: 1280, height: 2000, textScale: 1.3);
      expect(tester.takeException(), isNull);
    });
  });
}
