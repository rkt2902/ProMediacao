// D5 (seguradora escolhida de uma lista) e D6 (telefone do mediador).
import 'package:flutter/gestures.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:promediacao/core/widgets/widgets.dart';
import 'package:promediacao/features/mediator/domain/form_models.dart';
import 'package:promediacao/features/mediator/domain/review_failure.dart';
import 'package:promediacao/features/mediator/presentation/account_group.dart';
import 'package:promediacao/features/mediator/presentation/form_page.dart';
import 'package:promediacao/features/mediator/presentation/sheet_copy.dart';

import '../application/fake_review_repositories.dart';
import 'sheet_harness.dart';

Future<void> _tap(WidgetTester tester, Finder f) async {
  await tester.ensureVisible(f);
  await tester.pump();
  await tester.drag(
    find.byType(Scrollable).first,
    const Offset(0, 120),
    kind: PointerDeviceKind.touch,
  );
  await tester.pumpAndSettle();
  await tester.tap(f);
  await tester.pumpAndSettle();
}

SheetEnv _env() {
  final env = SheetEnv();
  env.form.fields = [
    ...env.form.fields,
    formField(
      'apolice.seguradora',
      block: FormBlock.seguro,
      label: 'Seguradora atual',
      position: 211,
    ),
  ];
  return env;
}

Future<SheetHarness> _pump(
  WidgetTester tester,
  SheetEnv env, {
  Size size = const Size(1280, 800),
}) => pumpSheet(
  tester,
  const FormPage(clientId: 'c-maria', requestId: rid),
  env,
  size: size,
);

void main() {
  group('D5: seguradora escolhida de uma lista', () {
    testWidgets('lista as seguradoras conhecidas e "Outra"', (tester) async {
      await _pump(tester, _env());
      await _tap(tester, find.text('Escolher seguradora'));
      expect(find.text('Fidelidade'), findsOneWidget);
      expect(find.text('Tranquilidade'), findsOneWidget);
      expect(find.text('Outra'), findsOneWidget);
    });

    testWidgets('escolher guarda o nome e dá a seguradora por reconhecida', (
      tester,
    ) async {
      final env = _env();
      await _pump(tester, env);
      await _tap(tester, find.text('Escolher seguradora'));
      await _tap(tester, find.text('Fidelidade'));
      expect(env.form.savedFields['apolice.seguradora'], 'Fidelidade');
      expect(find.text('Fidelidade'), findsOneWidget);
      expect(find.text('Escolher seguradora'), findsNothing);
    });

    testWidgets('"Outra" passa a texto livre e volta à lista', (tester) async {
      final env = _env();
      await _pump(tester, env);
      await _tap(tester, find.text('Escolher seguradora'));
      await _tap(tester, find.text('Outra'));
      expect(find.text('Escolher da lista'), findsOneWidget);
      final box = find.widgetWithText(TextField, '');
      expect(box, findsWidgets);
      await _tap(tester, find.text('Escolher da lista'));
      expect(find.text('Escolher seguradora'), findsOneWidget);
    });
  });

  group('D6: telefone do mediador (grupo A sua conta e o escritório)', () {
    Future<SheetHarness> pumpGroup(
      WidgetTester tester,
      SheetEnv env, {
      Size size = const Size(1280, 800),
    }) => pumpSheet(
      tester,
      const Scaffold(
        body: SingleChildScrollView(
          padding: EdgeInsets.all(16),
          child: AccountOfficeGroup(),
        ),
      ),
      env,
      size: size,
    );

    Future<void> openDialog(WidgetTester tester) async {
      await tester.tap(find.text('Acrescentar').first);
      await tester.pumpAndSettle();
      expect(find.text(SheetCopy.phoneTitle), findsWidgets);
    }

    testWidgets('o grupo mostra o telefone e as regras de leitura', (
      tester,
    ) async {
      final env = SheetEnv();
      env.profile.phone = '912345678';
      await pumpGroup(tester, env);
      expect(find.text(SheetCopy.accountGroup), findsOneWidget);
      expect(find.text('912 345 678'), findsOneWidget);
      expect(find.text(SheetCopy.phoneChange), findsOneWidget);
      expect(find.text(SheetCopy.rulesTitle), findsOneWidget);
      expect(find.text('Nenhuma'), findsOneWidget);
    });

    testWidgets('sem telefone: "Por preencher" e "Acrescentar"', (
      tester,
    ) async {
      await pumpGroup(tester, SheetEnv());
      expect(find.text(SheetCopy.phoneUnset), findsOneWidget);
      expect(find.text(SheetCopy.phoneAdd), findsOneWidget);
    });

    testWidgets('formato inválido: erro dentro do diálogo, que fica aberto', (
      tester,
    ) async {
      final env = SheetEnv();
      await pumpGroup(tester, env);
      await openDialog(tester);
      await tester.enterText(find.byType(TextField).last, '123');
      await tester.tap(find.text('Guardar'));
      await tester.pumpAndSettle();
      expect(find.text(SheetCopy.phoneInvalid), findsOneWidget);
      expect(env.profile.phone, isNull);
      expect(env.profile.count('setMyPhone'), 0);
    });

    testWidgets('guarda, e o valor muda na linha (sem toast)', (tester) async {
      final env = SheetEnv();
      await pumpGroup(tester, env);
      await openDialog(tester);
      await tester.enterText(find.byType(TextField).last, '+351 912 345 678');
      await tester.tap(find.text('Guardar'));
      await tester.pumpAndSettle();
      expect(env.profile.phone, '+351912345678');
      expect(find.text('+351 912 345 678'), findsOneWidget);
      expect(find.text(SheetCopy.phoneChange), findsOneWidget);
      expect(find.byType(StatusToast), findsNothing);
    });

    testWidgets('abre com o número atual e vazio apaga-o', (tester) async {
      final env = SheetEnv();
      env.profile.phone = '912345678';
      await pumpGroup(tester, env);
      await tester.tap(find.text(SheetCopy.phoneChange));
      await tester.pumpAndSettle();
      expect(find.widgetWithText(TextField, '912345678'), findsOneWidget);
      await tester.enterText(find.byType(TextField).last, '');
      await tester.tap(find.text('Guardar'));
      await tester.pumpAndSettle();
      expect(env.profile.phone, isNull);
      expect(find.text(SheetCopy.phoneUnset), findsOneWidget);
    });

    testWidgets(
      'falha do servidor: erro dentro do diálogo e "Tentar de novo"',
      (tester) async {
        final env = SheetEnv();
        await pumpGroup(tester, env);
        await openDialog(tester);
        await tester.enterText(find.byType(TextField).last, '912345678');
        env.profile.failNext['setMyPhone'] = const ReviewFailure(
          ReviewFailureKind.unknown,
        );
        await tester.tap(find.text('Guardar'));
        await tester.pumpAndSettle();
        expect(find.text(SheetCopy.phoneFailed), findsOneWidget);
        expect(find.text('Tentar de novo'), findsOneWidget);
        await tester.tap(find.text('Tentar de novo'));
        await tester.pumpAndSettle();
        expect(env.profile.phone, '912345678');
      },
    );

    testWidgets('telemóvel: a entrada existe e o diálogo é folha', (
      tester,
    ) async {
      await pumpGroup(tester, SheetEnv(), size: const Size(390, 844));
      await tester.tap(find.text(SheetCopy.phoneAdd));
      await tester.pumpAndSettle();
      expect(find.text('Guardar'), findsOneWidget);
    });

    testWidgets('as regras de leitura levam à página das regras', (
      tester,
    ) async {
      await pumpGroup(tester, SheetEnv());
      await tester.tap(find.text(SheetCopy.rulesView));
      await tester.pumpAndSettle();
      expect(find.text('REGRAS'), findsOneWidget);
    });

    testWidgets('a ficha já não tem a ligação solta "O meu telefone"', (
      tester,
    ) async {
      await _pump(tester, _env());
      expect(find.text('O meu telefone'), findsNothing);
    });

    test('validação do formato canónico', () {
      expect(SheetCopy.phoneIsValid(''), isTrue);
      expect(SheetCopy.phoneIsValid('912345678'), isTrue);
      expect(SheetCopy.phoneIsValid('+351912345678'), isTrue);
      expect(SheetCopy.phoneIsValid('+351 912 345 678'), isTrue);
      expect(SheetCopy.phoneIsValid('12345'), isFalse);
      expect(SheetCopy.phoneIsValid('91234567a'), isFalse);
    });
  });
}
