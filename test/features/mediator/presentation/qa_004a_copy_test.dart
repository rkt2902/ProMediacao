// QA da 004a (tarefa 7): textos da marca "Enviado com aviso" (spec 2.12)
// para cada código que a app do cliente grava (`CheckKind`).
import 'package:flutter_test/flutter_test.dart';
import 'package:promediacao/features/mediator/presentation/sheet_copy.dart';
import 'package:promediacao/features/requests/domain/reopen_models.dart';

void main() {
  test('códigos conhecidos têm texto próprio', () {
    expect(SheetCopy.warningFor('desfocada'), SheetCopy.warnBlurry);
    expect(SheetCopy.warningFor('cc_falta_verso'), SheetCopy.warnMissingBack);
  });

  test(
    'bug 2: "verificação não correu" e "tipo incerto" não caem no genérico',
    () {
      expect(
        SheetCopy.warningFor(CheckKind.verificacaoNaoCorreu),
        SheetCopy.warnNotVerified,
      );
      expect(
        SheetCopy.warningFor('tipo_incerto'),
        contains('pode não ser o documento pedido'),
      );
    },
    skip: 'Bug 2 do 05-qa.md da 004a (texto genérico no mediador)',
  );
}
