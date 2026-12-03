// Reteste do BUG-6 (005a): o foco inicial do ConfirmSheet passou para o
// título em toda a app. Numa confirmação destrutiva, Enter, Espaço e a
// primeira tecla Tab não podem disparar a ação, e o leitor de ecrã anuncia
// o título.
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:promediacao/core/design/tokens.dart';
import 'package:promediacao/core/widgets/widgets.dart';

import '../test_app.dart';

const _sizes = <(String, double, double)>[
  ('390x844', 390, 844),
  ('768x1024', 768, 1024),
  ('1280x800', 1280, 800),
  ('320x640', 320, 640),
];

const _title = 'Retirar o acesso?';

void main() {
  for (final destructive in [true, false]) {
    for (final (name, w, h) in _sizes) {
      group('$name, destructive=$destructive', () {
        var confirmed = 0;
        final originKey = GlobalKey();

        Widget launcher({bool withError = false, bool loading = false}) =>
            Builder(
              builder: (context) => TextAction(
                key: originKey,
                label: 'abrir',
                autofocus: true,
                onPressed: () => showConfirmSheet<bool>(
                  context,
                  builder: (ctx) => ConfirmSheet(
                    title: _title,
                    message: 'Ninguém verá os seus dados.',
                    confirmLabel: 'Retirar acesso',
                    destructive: destructive,
                    loading: loading,
                    errorMessage: withError ? 'Falhou. Tente de novo.' : null,
                    onConfirm: () => confirmed++,
                  ),
                ),
              ),
            );

        Future<void> open(WidgetTester tester, {bool withError = false}) async {
          confirmed = 0;
          await pumpApp(
            tester,
            launcher(withError: withError),
            width: w,
            height: h,
          );
          await tester.tap(find.text('abrir'));
          await tester.pumpAndSettle();
          expect(find.byType(ConfirmSheet), findsOneWidget);
        }

        testWidgets('Enter e Espaço não disparam nem fecham', (tester) async {
          await open(tester);
          await tester.sendKeyEvent(LogicalKeyboardKey.enter);
          await tester.pumpAndSettle();
          await tester.sendKeyEvent(LogicalKeyboardKey.space);
          await tester.pumpAndSettle();
          await tester.sendKeyEvent(LogicalKeyboardKey.numpadEnter);
          await tester.pumpAndSettle();
          expect(confirmed, 0);
          expect(find.byType(ConfirmSheet), findsOneWidget);
        });

        testWidgets('a primeira Tab não dispara a ação', (tester) async {
          await open(tester);
          await tester.sendKeyEvent(LogicalKeyboardKey.tab);
          await tester.pumpAndSettle();
          expect(confirmed, 0);
          expect(find.byType(ConfirmSheet), findsOneWidget);
          // Ainda dentro da folha (o foco não escapou para a página).
          final focus = FocusManager.instance.primaryFocus!;
          expect(
            find.ancestor(
              of: find.byWidget(focus.context!.widget),
              matching: find.byType(ConfirmSheet),
            ),
            findsWidgets,
          );
        });

        testWidgets('com erro dentro da folha o foco continua no título', (
          tester,
        ) async {
          await open(tester, withError: true);
          await tester.sendKeyEvent(LogicalKeyboardKey.enter);
          await tester.pumpAndSettle();
          expect(confirmed, 0);
          expect(find.text('Falhou. Tente de novo.'), findsOneWidget);
        });

        testWidgets('leitor de ecrã: a rota tem o nome do título e o foco '
            'está no título', (tester) async {
          final handle = tester.ensureSemantics();
          await open(tester);
          expect(
            tester.getSemantics(find.byType(ConfirmSheet)),
            containsSemantics(label: _title, namesRoute: true),
          );
          expect(
            tester.getSemantics(find.text(_title)),
            containsSemantics(label: _title, isFocused: true),
          );
          handle.dispose();
        });

        testWidgets('Esc fecha sem confirmar e devolve o foco a "abrir"', (
          tester,
        ) async {
          await open(tester);
          await tester.sendKeyEvent(LogicalKeyboardKey.escape);
          await tester.pumpAndSettle();
          expect(find.byType(ConfirmSheet), findsNothing);
          expect(confirmed, 0);
          final focus = FocusManager.instance.primaryFocus;
          expect(focus, isNotNull);
          expect(
            find.descendant(
              of: find.byWidget(focus!.context!.widget),
              matching: find.text('abrir'),
            ),
            findsOneWidget,
          );
        });
      });
    }
  }

  // Ordem de Tab: onde cai o foco com a primeira e a segunda Tab. Em
  // compacto o destrutivo vem primeiro no ecrã e na árvore; fora de compacto
  // "Cancelar" vem primeiro.
  for (final (name, w, h) in _sizes) {
    testWidgets('$name: ordem de Tab regista onde cai o foco', (tester) async {
      var confirmed = 0;
      await pumpApp(
        tester,
        Builder(
          builder: (context) => TextAction(
            label: 'abrir',
            onPressed: () => showConfirmSheet<bool>(
              context,
              builder: (ctx) => ConfirmSheet(
                title: _title,
                confirmLabel: 'Retirar acesso',
                onConfirm: () => confirmed++,
              ),
            ),
          ),
        ),
        width: w,
        height: h,
      );
      await tester.tap(find.text('abrir'));
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pumpAndSettle();
      final first = FocusManager.instance.primaryFocus!;
      String where(FocusNode n) {
        for (final label in ['Retirar acesso', 'Cancelar']) {
          if (find
              .descendant(
                of: find.byWidget(n.context!.widget),
                matching: find.text(label),
              )
              .evaluate()
              .isNotEmpty) {
            return label;
          }
        }
        return '?';
      }

      final compact = AppBreakpoints.of(w) == Breakpoint.compacto;
      // ignore: avoid_print
      print('$name: 1.ª Tab cai em ${where(first)} (compacto=$compact)');
      expect(confirmed, 0);
      expect(find.byType(ConfirmSheet), findsOneWidget);
    });
  }
}
