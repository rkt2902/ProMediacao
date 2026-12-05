import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:promediacao/app/app_scope.dart';
import 'package:promediacao/app/connectivity.dart';
import 'package:promediacao/features/auth/presentation/auth_copy.dart';
import 'package:promediacao/features/auth/presentation/public_registration_page.dart';
import 'package:promediacao/features/auth/presentation/registration_copy.dart';
import 'package:promediacao/features/auth/data/password_prompt_store.dart';
import 'package:promediacao/core/design/app_theme.dart';

import 'auth_test_helpers.dart';
import 'fake_registration_repository.dart';

/// Widget de verificação falso: um botão que entrega o token.
Widget _fakeTurnstile(
  BuildContext context, {
  required String siteKey,
  required int generation,
  required ValueChanged<String> onToken,
  required VoidCallback onExpired,
  required VoidCallback onError,
}) => TextButton(
  key: ValueKey('turnstile-$generation'),
  onPressed: () => onToken('tok-$generation'),
  child: const Text('Verificar'),
);

Future<FakeRegistrationRepository> _pump(
  WidgetTester tester, {
  double width = 390,
  double textScale = 1.0,
  AppConnectivity? connectivity,
  FakeRegistrationRepository? repo,
}) async {
  final registration = repo ?? FakeRegistrationRepository();
  tester.view.physicalSize = Size(width, 900);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final services = AppServices(
    auth: FakeAuthRepository(),
    prompts: MemoryPasswordPromptStore(),
    connectivity: connectivity ?? AppConnectivity(),
    registration: registration,
  );
  await tester.pumpWidget(
    AppScope(
      services: services,
      child: MaterialApp(
        theme: AppTheme.light(),
        builder: (context, c) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.linear(textScale)),
          child: c!,
        ),
        home: const PublicRegistrationPage(turnstileBuilder: _fakeTurnstile),
      ),
    ),
  );
  await tester.pumpAndSettle();
  addTearDown(() => tester.pumpWidget(const SizedBox.shrink()));
  return registration;
}

void main() {
  for (final w in [320.0, 390.0, 1280.0]) {
    testWidgets('mostra os 3 passos, o formulário e o aviso ($w)', (
      tester,
    ) async {
      await _pump(tester, width: w);
      expect(find.text(RegistrationCopy.title), findsWidgets);
      expect(find.text(RegistrationCopy.howTitle), findsOneWidget);
      expect(find.text(RegistrationCopy.readNotice), findsOneWidget);
      expect(find.textContaining('rascunho'), findsWidgets);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('escala 1.3 a 320 sem overflow', (tester) async {
    await _pump(tester, width: 320, textScale: 1.3);
    expect(tester.takeException(), isNull);
  });

  testWidgets('envia com o token e mostra a resposta neutra', (tester) async {
    final repo = await _pump(tester);
    final fields = find.byType(EditableText);
    await tester.enterText(fields.at(0), 'Ana Silva');
    await tester.enterText(fields.at(1), 'ana@exemplo.pt');
    await tester.ensureVisible(find.text('Verificar'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Verificar'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text(RegistrationCopy.submit));
    await tester.pumpAndSettle();
    await tester.tap(find.text(RegistrationCopy.submit));
    await tester.pumpAndSettle();
    expect(repo.registerCalls, hasLength(1));
    expect(repo.registerCalls.single.token, 'tok-0');
    expect(repo.registerCalls.single.email, 'ana@exemplo.pt');
    expect(find.textContaining(RegistrationCopy.sentBefore), findsOneWidget);
  });

  testWidgets('sem verificação não envia e diz porquê', (tester) async {
    final repo = await _pump(tester);
    final fields = find.byType(EditableText);
    await tester.enterText(fields.at(0), 'Ana Silva');
    await tester.enterText(fields.at(1), 'ana@exemplo.pt');
    await tester.ensureVisible(find.text(RegistrationCopy.submit));
    await tester.pumpAndSettle();
    await tester.tap(find.text(RegistrationCopy.submit));
    await tester.pumpAndSettle();
    expect(repo.registerCalls, isEmpty);
    expect(tester.takeException(), isNull);
  });

  testWidgets('o aviso de privacidade abre só para leitura', (tester) async {
    await _pump(tester);
    await tester.ensureVisible(find.text(RegistrationCopy.readNotice));
    await tester.pumpAndSettle();
    await tester.tap(find.text(RegistrationCopy.readNotice));
    await tester.pumpAndSettle();
    expect(find.text('Aviso'), findsOneWidget);
    expect(find.text(RegistrationCopy.closeNotice), findsOneWidget);
  });

  testWidgets('"Entrar" pertence ao link para quem já tem conta', (
    tester,
  ) async {
    await _pump(tester);
    expect(find.text(RegistrationCopy.haveAccount), findsOneWidget);
    expect(AuthCopy.createAccount, isNotEmpty);
  });
}
