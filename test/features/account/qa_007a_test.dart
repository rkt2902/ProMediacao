// QA da 007a (tarefa 3 do 04-plan.md): casos que os testes da tarefa 2 não
// cobrem. Os testes com `skip` descrevem bugs do
// docs/features/007-apagar-conta/05-qa.md (o id está no motivo do skip):
// passam a correr quando o bug for corrigido.
import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:promediacao/app/connectivity.dart';
import 'package:promediacao/app/router.dart';
import 'package:promediacao/app/route_builders.dart';
import 'package:promediacao/app/routes.dart';
import 'package:promediacao/core/widgets/widgets.dart';
import 'package:promediacao/features/account/application/account_deletion_handoff.dart';
import 'package:promediacao/features/account/application/grace_controller.dart';
import 'package:promediacao/features/account/domain/account_deletion_models.dart';
import 'package:promediacao/features/account/presentation/account_copy.dart';
import 'package:promediacao/features/auth/application/session_controller.dart';
import 'package:promediacao/features/auth/data/deletion_marker_store.dart';
import 'package:promediacao/features/auth/domain/auth_models.dart';

import '../auth/auth_test_helpers.dart';
import 'account_test_helpers.dart';

Future<SessionController> _session({
  AppSession? session,
  DeletionMarkerStore? marker,
  DateTime Function()? now,
  FakeAuthRepository? repo,
}) async {
  final c = SessionController(
    repo ?? FakeAuthRepository(session: session ?? linkClient()),
    deletionMarker: marker ?? MemoryDeletionMarkerStore(),
    now: now,
  );
  await c.start();
  addTearDown(c.dispose);
  return c;
}

final _delBtn = find.descendant(
  of: find.byType(DestructiveButton),
  matching: find.text(AccountCopy.deleteAccount),
);

Future<void> _tap(WidgetTester tester, Finder f) async {
  await tester.pumpAndSettle();
  await tester.ensureVisible(f);
  await tester.pumpAndSettle();
  await tester.tap(f);
}

void main() {
  group('QA 007a: folha de confirmação', () {
    testWidgets(
      'Enter no campo não pede o apagamento (sem botão por defeito)',
      (tester) async {
        final repo = FakeAccountDeletionRepository(
          preview: mariaPreview(recent: true),
        );
        await pumpDeletionApp(tester, repo);
        await tester.enterText(find.byType(TextField), 'APAGAR');
        await tester.testTextInput.receiveAction(TextInputAction.done);
        await tester.pumpAndSettle();
        expect(repo.calls, isNot(contains('request')));
        expect(find.text(AccountCopy.confirmTitle), findsOneWidget);
      },
    );

    testWidgets('o botão final está sempre ativo, também sem a palavra', (
      tester,
    ) async {
      final repo = FakeAccountDeletionRepository(
        preview: mariaPreview(recent: true),
      );
      await pumpDeletionApp(tester, repo);
      final del = tester.widget<DestructiveButton>(
        find.byType(DestructiveButton),
      );
      expect(del.onPressed, isNotNull);
    });

    testWidgets('campo sem autocorreção nem sugestões, teclado em maiúsculas', (
      tester,
    ) async {
      final repo = FakeAccountDeletionRepository(
        preview: mariaPreview(recent: true),
      );
      await pumpDeletionApp(tester, repo);
      final field = tester.widget<TextField>(find.byType(TextField));
      expect(field.autocorrect, isFalse);
      expect(field.enableSuggestions, isFalse);
      expect(field.textCapitalization, TextCapitalization.characters);
    });

    testWidgets(
      'o texto vai ao servidor como foi escrito (o servidor valida)',
      (tester) async {
        final repo = FakeAccountDeletionRepository(
          preview: mariaPreview(recent: true),
        );
        await pumpDeletionApp(tester, repo);
        await tester.enterText(find.byType(TextField), '  Apagar ');
        await _tap(tester, _delBtn);
        await tester.pumpAndSettle();
        expect(repo.confirmations, ['  Apagar ']);
      },
    );

    for (final size in const [Size(320, 700), Size(390, 844)]) {
      testWidgets(
        'email muito longo numa linha com reticências (${size.width.toInt()})',
        (tester) async {
          const long =
              'maria.do.carmo.figueiredo.rebelo.antunes.da.silva@exemplo-muito-longo.pt';
          final p = mariaPreview(recent: true);
          final repo = FakeAccountDeletionRepository(
            preview: DeletionPreview(
              email: long,
              officesWithAccess: p.officesWithAccess,
              files: 12345,
              requests: 999,
              openPublicRequests: 1,
              publicRequests: 3,
              hasPassword: true,
              sessionRecent: true,
              sessionAuthAt: p.sessionAuthAt,
              sessionRecentUntil: p.sessionRecentUntil,
              consequencesVersion: 'v0.1',
              graceDays: 7,
              scheduledForIfNow: p.scheduledForIfNow,
            ),
          );
          await pumpDeletionApp(tester, repo, size: size, textScale: 1.3);
          expect(tester.takeException(), isNull);
          final email = tester.widget<Text>(find.text(long).first);
          expect(email.maxLines, 1);
          expect(email.overflow, TextOverflow.ellipsis);
        },
      );
    }
  });

  group('QA 007a: carência', () {
    test('sem pedido no servidor (cancelado noutro aparelho): sem aviso '
        '"Apagamento cancelado." inventado', () async {
      final auth = FakeAuthRepository(session: pendingClient());
      final session = await _session(repo: auth);
      final handoff = AccountDeletionHandoff();
      final c = GraceController(
        FakeAccountDeletionRepository(),
        AppConnectivity(),
        session,
        handoff,
      );
      addTearDown(c.dispose);
      auth.session = linkClient();
      await c.start();
      expect(session.deletionPending, isFalse);
      expect(handoff.takeCancelled(), isFalse);
    });

    testWidgets('dois toques em "Cancelar o apagamento" = um pedido', (
      tester,
    ) async {
      final repo = FakeAccountDeletionRepository(deletion: mariaDeletion())
        ..cancelGate = Completer();
      final services = await pumpDeletionApp(
        tester,
        repo,
        session: pendingClient(),
        location: AppRoutes.clientDeletionGrace,
        builders: RouteBuilders(
          clientSharing: (c) => const Text('Com quem partilho'),
        ),
      );
      (services.auth as FakeAuthRepository).session = linkClient();
      await _tap(tester, find.text(AccountCopy.cancelDeletion));
      await tester.pump();
      await tester.tap(find.text(AccountCopy.cancelling), warnIfMissed: false);
      await tester.pump();
      repo.cancelGate!.complete();
      await tester.pumpAndSettle();
      expect(repo.calls.where((x) => x == 'cancel'), hasLength(1));
      expect(find.text('Com quem partilho'), findsOneWidget);
    });

    test('em carência todos os endereços levam à carência; o link de '
        'cancelar não', () async {
      final s = await _session(session: pendingClient());
      for (final p in [
        '/',
        AppRoutes.client,
        AppRoutes.clientSharing,
        AppRoutes.clientDeleteAccount,
        AppRoutes.mediator,
        AppRoutes.accountDeleted,
        AppRoutes.entry,
        '/rota/que/nao/existe',
      ]) {
        expect(
          redirectFor(s, Uri.parse(p)),
          AppRoutes.clientDeletionGrace,
          reason: p,
        );
      }
      expect(
        redirectFor(s, Uri.parse('${AppRoutes.deletionCancelLink}#t=x')),
        isNull,
      );
    });

    test('admin não vê a página Apagar a conta', () async {
      final s = await _session(
        session: const AppSession(
          userId: 'u-a',
          role: AppRole.admin,
          method: SignInMethod.password,
        ),
      );
      expect(
        redirectFor(s, Uri.parse(AppRoutes.clientDeleteAccount)),
        isNot(isNull),
      );
      expect(
        redirectFor(s, Uri.parse(AppRoutes.clientDeletionGrace)),
        isNot(AppRoutes.clientDeletionGrace),
      );
    });

    test('token do link: fragmento com outros parâmetros e query', () {
      expect(
        deletionCancelToken(Uri.parse('/cancelar-apagamento#t=abc&x=1')),
        'abc',
      );
      expect(deletionCancelToken(Uri.parse('/cancelar-apagamento?t=q1')), 'q1');
      expect(deletionCancelToken(Uri.parse('/cancelar-apagamento#t=')), isNull);
    });

    test(
      'BUG-4: a carência não diz que as ofertas já foram apagadas (o servidor '
      'só cancela o pedido público no início; as ofertas saem no fim)',
      () {
        expect(AccountCopy.donePublic, isNot(contains('foram apagadas')));
      },
      skip:
          'BUG-4 (05-qa.md): copy afirma um apagamento que só acontece no fim',
    );
  });

  group('QA 007a: fim da carência', () {
    test(
      'BUG-2: sessão ainda válida depois da data não apaga a data guardada; '
      'quando a sessão cai, "Conta apagada"',
      () async {
        // O servidor já apagou a conta (data passada) mas o token de acesso
        // ainda vale: o perfil anonimizado volta como cliente normal.
        final auth = FakeAuthRepository(
          session: const AppSession(
            userId: 'u-cliente',
            role: AppRole.cliente,
            email: 'maria.figueiredo@exemplo.pt',
            fullName: 'Conta apagada',
            method: SignInMethod.link,
          ),
        );
        final marker = MemoryDeletionMarkerStore(
          DateTime.utc(2026, 12, 13, 10, 14),
        );
        final s = await _session(
          repo: auth,
          marker: marker,
          now: () => DateTime.utc(2026, 12, 13, 10, 30),
        );
        // Desejado: a app não trata a conta apagada como uma conta normal.
        expect(s.status == SessionStatus.signedIn, isFalse);
        // E a data guardada não se perde antes de a sessão cair.
        expect(marker.value, isNotNull);
        auth.session = null;
        await s.refresh();
        expect(s.accountDeletedOn, DateTime.utc(2026, 12, 13, 10, 14));
      },
      skip:
          'BUG-2 (05-qa.md): depende do BUG-1 (servidor deixa passar o token '
          'de uma conta apagada); hoje a app mostra a conta "Conta apagada" '
          'como cliente normal e apaga a data guardada',
    );
  });

  group('QA 007a: link de cancelar com sessão de outra pessoa', () {
    testWidgets(
      'BUG-5: abrir o link de outra conta não termina a sessão de quem está '
      'neste navegador',
      (tester) async {
        final repo = FakeAccountDeletionRepository()
          ..linkGate = Completer()
          ..linkResult = const LinkCancelResult(
            LinkCancelOutcome.cancelled,
            email: 'outra.pessoa@exemplo.pt',
          );
        final services = await pumpDeletionApp(
          tester,
          repo,
          location: '${AppRoutes.deletionCancelLink}?t=abc',
        );
        // A resposta do servidor chega depois de a sessão deste navegador
        // (Maria) estar restaurada.
        expect(services.session.status, SessionStatus.signedIn);
        repo.linkGate!.complete();
        await tester.pumpAndSettle();
        expect(find.text(AccountCopy.linkCancelledTitle), findsOneWidget);
        expect(services.session.status, SessionStatus.signedIn);
      },
      // BUG-5 (05-qa.md): a página termina a sessão de quem estiver neste
      // navegador, mesmo que seja outra conta.
      skip: true,
    );
  });
}
