// QA 008 (Q1): a página "Apagar a conta" (007a) com os seguros (contrato,
// "Alterações à 007a"; texto v0.2 da migração 008b).
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:promediacao/features/account/domain/account_deletion_models.dart';
import 'package:promediacao/features/account/presentation/account_copy.dart';

import '../../account/account_test_helpers.dart';

DeletionPreview _preview(int insurances) => DeletionPreview(
  email: 'maria.figueiredo@exemplo.pt',
  officesWithAccess: 2,
  files: 17,
  requests: 3,
  openPublicRequests: 1,
  publicRequests: 1,
  hasPassword: true,
  sessionRecent: false,
  consequencesVersion: 'v0.2',
  graceDays: 7,
  scheduledForIfNow: DateTime.utc(2026, 12, 13, 10, 14),
  insurances: insurances,
);

void main() {
  for (final size in [const Size(320, 700), const Size(1280, 800)]) {
    final w = size.width.toInt();
    testWidgets('$w: 3 seguros -> "Seguros registados", "3 seguros…", os '
        'avisos param e a versão v0.2', (tester) async {
      final repo = FakeAccountDeletionRepository(preview: _preview(3));
      await pumpDeletionApp(tester, repo, size: size);
      expect(find.text(AccountCopy.erasedInsurances), findsOneWidget);
      expect(find.text(AccountCopy.erasedInsurancesValue(3)), findsOneWidget);
      expect(
        find.textContaining(AccountCopy.whenOnRequestInsurances.trim()),
        findsOneWidget,
      );
      expect(find.text(AccountCopy.version('v0.2')), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('1 seguro: singular', (tester) async {
    final repo = FakeAccountDeletionRepository(preview: _preview(1));
    await pumpDeletionApp(tester, repo);
    expect(find.text(AccountCopy.erasedInsurancesValue(1)), findsOneWidget);
    expect(AccountCopy.erasedInsurancesValue(1), startsWith('1 seguro,'));
  });

  testWidgets('0 seguros: sem a linha nem a frase dos avisos', (tester) async {
    final repo = FakeAccountDeletionRepository(preview: _preview(0));
    await pumpDeletionApp(tester, repo);
    expect(find.text(AccountCopy.erasedInsurances), findsNothing);
    expect(
      find.textContaining(AccountCopy.whenOnRequestInsurances.trim()),
      findsNothing,
    );
  });

  test('a contagem vem da coluna `insurances` do servidor', () {
    final p = DeletionPreview.fromRow({
      'email': 'a@exemplo.pt',
      'offices_with_access': 0,
      'files': 0,
      'requests': 0,
      'open_public_requests': 0,
      'public_requests': 0,
      'has_password': false,
      'session_recent': false,
      'consequences_version': 'v0.2',
      'grace_days': 7,
      'scheduled_for_if_now': '2026-12-13T10:14:00Z',
      'already_pending': false,
      'insurances': 4,
    });
    expect(p.insurances, 4);
  });
}
