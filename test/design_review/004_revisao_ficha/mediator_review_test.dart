@Tags(['design-review'])
library;

// Goldens de revisão de design da 004a (QA, tarefa 7): ecrãs do mediador com
// as fontes reais, nos três tamanhos e na escala 1.3, para comparar com
// `docs/features/004-revisao-ficha/renders/`. Fora da regressão: só correm
// com `--update-goldens`:
//   flutter test --update-goldens test/design_review/004_revisao_ficha
// Fixtures: as dos widget tests da tarefa 4 (`sheet_harness.dart`), mais
// pequenas que as dos renders (3 itens), mas com os mesmos estados (lido a
// confirmar, cliente, conflito, candidato inválido, em falta, aviso).

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:promediacao/features/mediator/presentation/final_review_page.dart';
import 'package:promediacao/features/mediator/presentation/form_page.dart';
import 'package:promediacao/features/mediator/presentation/mediator_request_page.dart';
import 'package:promediacao/features/mediator/presentation/reading_rules_page.dart';

import '../../features/mediator/presentation/sheet_harness.dart';
import '../003_responde_pedido/review_helpers.dart';

const _variants = <String, (Size, double)>{
  'telemovel': (Size(390, 844), 1.0),
  'tablet': (Size(768, 1024), 1.0),
  'desktop': (Size(1280, 800), 1.0),
  'telemovel-1.3': (Size(390, 844), 1.3),
  'desktop-1.3': (Size(1280, 800), 1.3),
};

Future<void> _shot(
  WidgetTester tester,
  Widget page,
  String name,
  Size size,
  double scale, {
  bool full = false,
}) async {
  await loadReviewFonts();
  await pumpSheet(tester, page, SheetEnv(), size: size, textScale: scale);
  await tester.pump(const Duration(seconds: 2));
  await tester.pumpAndSettle();
  if (full) await growToFullPage(tester);
  await shoot(tester, name);
}

void main() {
  final pages = <String, Widget>{
    'pedido': const MediatorRequestPage(clientId: 'c-maria', requestId: rid),
    'ficha': const FormPage(clientId: 'c-maria', requestId: rid),
    'revisao-final': const FinalReviewPage(clientId: 'c-maria', requestId: rid),
  };
  for (final p in pages.entries) {
    for (final v in _variants.entries) {
      testWidgets('${p.key}-${v.key}', skip: skipReview, (tester) async {
        await _shot(
          tester,
          p.value,
          '${p.key}-${v.key}',
          v.value.$1,
          v.value.$2,
        );
      });
    }
    for (final v in ['telemovel', 'desktop']) {
      testWidgets('${p.key}-completo-$v', skip: skipReview, (tester) async {
        final (size, scale) = _variants[v]!;
        await _shot(
          tester,
          p.value,
          '${p.key}-completo-$v',
          size,
          scale,
          full: true,
        );
      });
    }
  }
  for (final v in ['telemovel', 'desktop']) {
    testWidgets('regras-vazio-$v', skip: skipReview, (tester) async {
      final (size, scale) = _variants[v]!;
      await _shot(
        tester,
        const ReadingRulesPage(),
        'regras-vazio-$v',
        size,
        scale,
      );
    });
  }
}
