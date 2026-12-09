// QA da 007a (tarefa 3 do 04-plan.md): casos que os testes da tarefa 2 não
// cobrem. Os testes com `skip` descrevem bugs do
// docs/features/007-apagar-conta/05-qa.md (o id está no motivo do skip):
// passam a correr quando o bug for corrigido.
import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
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
import 'package:promediacao/features/auth/data/account_deletion_http_client.dart';
import 'package:promediacao/features/auth/data/deletion_marker_store.dart';
import 'package:promediacao/features/auth/domain/auth_models.dart';
import 'package:promediacao/features/auth/presentation/auth_copy.dart';
import 'package:promediacao/features/auth/data/supabase_auth_repository.dart';
import 'package:supabase_flutter/supabase_flutter.dart'
    show AuthClientOptions, PostgrestException, SupabaseClient;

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

final _scheduled = DateTime.utc(2026, 12, 13, 10, 14);

/// Cliente em carência (o perfil não foi lido).
const _graceClient = AppSession(
  userId: 'u-cliente',
  role: AppRole.cliente,
  email: 'maria.figueiredo@exemplo.pt',
  method: SignInMethod.link,
  deletionPending: true,
);

/// Simula o cliente HTTP do Supabase: o 403 chega ao [target] durante o
/// pedido, antes de o repositório responder (como no
/// `SupabaseAuthRepository`, que termina a sessão local e devolve `null`).
class _GuardedAuth extends FakeAuthRepository {
  _GuardedAuth({super.session});

  SessionController? target;
  AccountGuard? guardOnRestore;
  AccountGuard? guardOnSignOut;

  @override
  Future<AppSession?> restoreSession() async {
    final g = guardOnRestore;
    if (g == null || session == null) return super.restoreSession();
    target?.onAccountGuard(g);
    session = null;
    return null;
  }

  @override
  Future<void> signOut() async {
    await super.signOut();
    final g = guardOnSignOut;
    if (g != null) target?.onAccountGuard(g);
  }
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
    );
  });

  group('QA 007a: fim da carência', () {
    test('BUG-2: reabrir com o token de uma conta apagada leva a "Conta '
        'apagada" e não apaga a data guardada', () async {
      // O servidor já apagou a conta e o token ainda vale: o perfil é
      // recusado com 403 `account_deleted` (o cliente HTTP avisa a sessão)
      // e o repositório termina a sessão local.
      final auth = _GuardedAuth(session: _graceClient);
      final marker = MemoryDeletionMarkerStore(_scheduled);
      final s = SessionController(
        auth,
        deletionMarker: marker,
        now: () => DateTime.utc(2026, 12, 13, 10, 30),
      );
      addTearDown(s.dispose);
      auth
        ..target = s
        ..guardOnRestore = AccountGuard.accountDeleted;
      await s.start();
      await pumpEventQueue();
      expect(s.status, SessionStatus.signedOut);
      expect(s.accountDeletedOn, _scheduled);
      expect(marker.value, _scheduled);
      expect(
        redirectFor(s, Uri.parse(AppRoutes.clientSharing)),
        AppRoutes.accountDeleted,
      );
      // Voltar a ler (ex.: reabrir) continua em "Conta apagada".
      auth.guardOnRestore = null;
      await s.refresh();
      expect(s.accountDeletedOn, _scheduled);
      expect(marker.value, _scheduled);
    });
  });

  group('QA 007a2: 403 account_deleted e session_not_found', () {
    test('o cliente HTTP avisa o código certo e só da API de dados', () async {
      final signal = AccountDeletionSignal();
      final hits = <AccountGuard>[];
      final sub = signal.events.listen(hits.add);
      addTearDown(sub.cancel);
      String body(String code) =>
          jsonEncode({'code': code, 'message': code, 'details': null});
      final client = AccountDeletionHttpClient(
        signal: signal,
        inner: MockClient((req) async {
          final code = req.url.queryParameters['c']!;
          return http.Response(body(code), 403);
        }),
      );
      addTearDown(client.close);
      Future<http.Response> get(String path, String code) =>
          client.get(Uri.parse('https://h$path?c=$code'));

      final r = await get('/rest/v1/profiles', 'account_deleted');
      expect(r.body, body('account_deleted'));
      await get('/rest/v1/rpc/cancel_account_deletion', 'session_not_found');
      await get('/rest/v1/rpc/x', 'account_deletion_pending');
      expect(hits, [
        AccountGuard.accountDeleted,
        AccountGuard.sessionNotFound,
        AccountGuard.deletionPending,
      ]);
      // O logout do signOut (Auth) e o Storage nunca avisam: sem ciclos.
      await get('/auth/v1/logout', 'session_not_found');
      await get('/storage/v1/object/request-files/a', 'account_deleted');
      await get('/rest/v1/x', '42501');
      expect(hits, hasLength(3));
    });

    test('account_deleted a meio da sessão: termina a sessão local e mostra '
        '"Conta apagada" sem limpar a data guardada', () async {
      final auth = FakeAuthRepository(session: _graceClient);
      final marker = MemoryDeletionMarkerStore(_scheduled);
      final s = await _session(
        repo: auth,
        marker: marker,
        // O relógio deste aparelho ainda não chegou à data: conta na mesma
        // (quem decide é o servidor).
        now: () => DateTime.utc(2026, 12, 13, 9),
      );
      expect(s.deletionPending, isTrue);
      s.onAccountGuard(AccountGuard.accountDeleted);
      await pumpEventQueue();
      expect(auth.signOuts, 1);
      expect(s.status, SessionStatus.signedOut);
      expect(s.accountDeletedOn, _scheduled);
      expect(marker.value, _scheduled);
      // "Conta apagada" já diz que a sessão terminou: sem o aviso de Entrar.
      expect(s.sessionEnded, isFalse);
      expect(
        redirectFor(s, Uri.parse(AppRoutes.clientDeletionGrace)),
        AppRoutes.accountDeleted,
      );
      // "Criar conta": a página não volta.
      s.dismissAccountDeleted();
      await pumpEventQueue();
      expect(s.accountDeletedOn, isNull);
      expect(marker.value, isNull);
    });

    test('um 403 durante o signOut não volta a disparar', () async {
      final auth = _GuardedAuth(session: _graceClient)
        ..guardOnSignOut = AccountGuard.accountDeleted;
      final s = await _session(
        repo: auth,
        marker: MemoryDeletionMarkerStore(_scheduled),
      );
      auth.target = s;
      s.onAccountGuard(AccountGuard.accountDeleted);
      // Outros avisos que cheguem enquanto termina também não contam.
      s.onAccountGuard(AccountGuard.sessionNotFound);
      s.onAccountGuard(AccountGuard.deletionPending);
      await pumpEventQueue();
      expect(auth.signOuts, 1);
      expect(s.status, SessionStatus.signedOut);
      expect(s.accountDeletedOn, _scheduled);
      // Já sem sessão: nada acontece.
      s.onAccountGuard(AccountGuard.accountDeleted);
      s.onAccountGuard(AccountGuard.sessionNotFound);
      await pumpEventQueue();
      expect(auth.signOuts, 1);
    });

    test('account_deleted sem data guardada (outro navegador): Entrar '
        'normal', () async {
      final auth = FakeAuthRepository(session: linkClient());
      final s = await _session(repo: auth);
      s.onAccountGuard(AccountGuard.accountDeleted);
      await pumpEventQueue();
      expect(s.status, SessionStatus.signedOut);
      expect(s.accountDeletedOn, isNull);
      expect(
        redirectFor(s, Uri.parse(AppRoutes.clientSharing)),
        AppRoutes.entry,
      );
    });

    test('session_not_found: termina a sessão local e vai para Entrar, sem '
        'erro', () async {
      final auth = FakeAuthRepository(session: _graceClient);
      final marker = MemoryDeletionMarkerStore(_scheduled);
      final s = await _session(
        repo: auth,
        marker: marker,
        now: () => DateTime.utc(2026, 12, 8, 9),
      );
      s.onAccountGuard(AccountGuard.sessionNotFound);
      await pumpEventQueue();
      expect(auth.signOuts, 1);
      expect(s.status, SessionStatus.signedOut);
      expect(s.accountDeletedOn, isNull);
      expect(s.takeNotice(), isNull);
      expect(s.lastEmail, _graceClient.email);
      expect(
        redirectFor(s, Uri.parse(AppRoutes.clientDeletionGrace)),
        AppRoutes.entry,
      );
    });

    test('session_not_found ao reabrir: Entrar, não "Não foi possível '
        'ligar"', () async {
      final auth = _GuardedAuth(session: _graceClient);
      final s = SessionController(
        auth,
        deletionMarker: MemoryDeletionMarkerStore(_scheduled),
        now: () => DateTime.utc(2026, 12, 8, 9),
      );
      addTearDown(s.dispose);
      auth
        ..target = s
        ..guardOnRestore = AccountGuard.sessionNotFound;
      await s.start();
      await pumpEventQueue();
      expect(s.status, SessionStatus.signedOut);
      expect(s.accountDeletedOn, isNull);
      expect(s.sessionEnded, isFalse);
    });

    testWidgets('na app: account_deleted mostra o ecrã 5', (tester) async {
      final signal = AccountDeletionSignal();
      final marker = MemoryDeletionMarkerStore(_scheduled);
      await pumpDeletionApp(
        tester,
        FakeAccountDeletionRepository(deletion: mariaDeletion()),
        session: _graceClient,
        location: AppRoutes.clientDeletionGrace,
        marker: marker,
        signal: signal,
      );
      signal.notify(AccountGuard.accountDeleted);
      await tester.pumpAndSettle();
      expect(find.text(AccountCopy.deletedTitle), findsOneWidget);
      expect(marker.value, _scheduled);
    });

    testWidgets('na app: session_not_found leva a Entrar sem mensagem de '
        'erro', (tester) async {
      final signal = AccountDeletionSignal();
      final services = await pumpDeletionApp(
        tester,
        FakeAccountDeletionRepository(deletion: mariaDeletion()),
        session: _graceClient,
        location: AppRoutes.clientDeletionGrace,
        signal: signal,
      );
      signal.notify(AccountGuard.sessionNotFound);
      await tester.pumpAndSettle();
      expect(services.session.status, SessionStatus.signedOut);
      expect(find.text(AuthCopy.title), findsWidgets);
      final errors = tester
          .widgetList<InlineNotice>(find.byType(InlineNotice))
          .where((n) => n.kind == NoticeKind.erro);
      expect(errors, isEmpty);
      expect(find.text(AccountCopy.deletedTitle), findsNothing);
    });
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
    );
  });

  group('QA 007a2 (reteste 09/12): o 403 pelo cliente real do Supabase', () {
    // Corpo exato que guard.pre_request() devolve (cabeçalho da 007a2).
    String body(String code) => jsonEncode({
      'code': code,
      'message': code,
      'details': null,
      'hint': null,
    });

    /// Cliente do Supabase com o [AccountDeletionHttpClient] da app; a API
    /// de dados responde [status] com [raw] (ou o corpo do pré-pedido).
    SupabaseClient client(
      AccountDeletionSignal signal,
      String code, {
      int status = 403,
      String? raw,
    }) {
      final sb = SupabaseClient(
        'https://qa.supabase.co',
        'anon',
        httpClient: AccountDeletionHttpClient(
          signal: signal,
          inner: MockClient(
            (req) async => http.Response(
              raw ?? body(code),
              status,
              request: req,
              headers: {'content-type': 'application/json; charset=utf-8'},
            ),
          ),
        ),
        authOptions: const AuthClientOptions(autoRefreshToken: false),
      );
      addTearDown(sb.dispose);
      return sb;
    }

    AccountDeletionSignal listen(List<AccountGuard> hits) {
      final signal = AccountDeletionSignal();
      final sub = signal.events.listen(hits.add);
      addTearDown(sub.cancel);
      return signal;
    }

    Future<Object?> caught(Future<Object?> Function() f) async {
      try {
        await f();
      } on Object catch (e) {
        return e;
      }
      return null;
    }

    const guards = [
      ('account_deleted', AccountGuard.accountDeleted),
      ('session_not_found', AccountGuard.sessionNotFound),
      ('account_deletion_pending', AccountGuard.deletionPending),
    ];

    for (final (code, guard) in guards) {
      test(
        '$code: RPC e select dão o motivo na exceção e avisam uma vez',
        () async {
          for (final rpc in [true, false]) {
            final hits = <AccountGuard>[];
            final sb = client(listen(hits), code);
            final e = await caught(
              () async => rpc
                  ? await sb.rpc('get_my_account_deletion')
                  : await sb.from('requests').select('id'),
            );
            expect(e, isA<PostgrestException>());
            expect(accountGuardOf(e!), guard);
            expect(hits, [guard]);
          }
        },
      );

      test(
        '$code: o aviso do cliente HTTP chega também num maybeSingle()',
        () async {
          final hits = <AccountGuard>[];
          final sb = client(listen(hits), code);
          await caught(
            () async => await sb.from('profiles').select('role').maybeSingle(),
          );
          expect(hits, [guard]);
        },
      );
    }

    test('outros 403, corpo que não é JSON e o mesmo código fora de um 403 '
        'não avisam', () async {
      final hits = <AccountGuard>[];
      final signal = listen(hits);
      var e = await caught(() async => await client(signal, '42501').rpc('x'));
      expect(accountGuardOf(e!), isNull);
      e = await caught(
        () async =>
            await client(signal, 'x', raw: '<html>Forbidden</html>').rpc('x'),
      );
      expect(e, isNotNull);
      await caught(
        () async =>
            await client(signal, 'x', raw: '["account_deleted"]').rpc('x'),
      );
      await caught(
        () async =>
            await client(signal, 'account_deleted', status: 401).rpc('x'),
      );
      expect(hits, isEmpty);
      expect(accountGuardOf(StateError('account_deleted')), isNull);
    });

    // BUG-6: o postgrest 2.9.1 perde o código num erro de .maybeSingle()
    // (o `throw` de _handleMaybeSingleError é apanhado pelo próprio
    // try/catch e o erro é refeito com code '403' e o corpo cru como
    // message). O _loadSession lê o perfil com .maybeSingle().
    test('BUG-6: accountGuardOf reconhece o 403 de um maybeSingle() (como o '
        'perfil em _loadSession)', () async {
      for (final (code, guard) in guards) {
        final sb = client(AccountDeletionSignal(), code);
        final e = await caught(
          () async => await sb.from('profiles').select('role').maybeSingle(),
        );
        expect(e, isA<PostgrestException>());
        expect(accountGuardOf(e!), guard, reason: code);
      }
    });

    for (final (code, guard) in guards) {
      test('BUG-6: accountGuardOf lê $code dentro do message (corpo cru)', () {
        // Como o postgrest 2.9.1 refaz o erro de um maybeSingle().
        expect(
          accountGuardOf(PostgrestException(message: body(code), code: '403')),
          guard,
        );
        // E também no details, para outras versões do cliente.
        expect(
          accountGuardOf(
            PostgrestException(message: 'x', code: '403', details: body(code)),
          ),
          guard,
        );
      });
    }

    test('BUG-6: um message JSON sem um destes códigos não é uma recusa', () {
      for (final message in [
        body('42501'),
        '["account_deleted"]',
        '{account_deleted',
        'Forbidden',
      ]) {
        expect(
          accountGuardOf(PostgrestException(message: message, code: '403')),
          isNull,
          reason: message,
        );
      }
    });

    /// JWT sem assinatura (o cliente só lê o payload).
    String jwt(Map<String, Object?> claims) {
      String part(Object o) =>
          base64Url.encode(utf8.encode(jsonEncode(o))).replaceAll('=', '');
      return '${part({'alg': 'HS256', 'typ': 'JWT'})}.${part(claims)}.sig';
    }

    Future<SupabaseClient> signedIn(
      AccountDeletionSignal signal,
      String code,
    ) async {
      final sb = client(signal, code);
      final now = DateTime.now().millisecondsSinceEpoch ~/ 1000;
      final token = jwt({
        'sub': 'u-cliente',
        'role': 'authenticated',
        'session_id': '00000000-0000-4000-8000-000000000001',
        'iat': now - 60,
        'exp': now + 3000,
        'amr': [
          {'method': 'otp', 'timestamp': now - 60},
        ],
      });
      await sb.auth.recoverSession(
        jsonEncode({
          'access_token': token,
          'token_type': 'bearer',
          'expires_in': 3000,
          'expires_at': now + 3000,
          'refresh_token': 'r',
          'user': {
            'id': 'u-cliente',
            'aud': 'authenticated',
            'created_at': '2026-11-01T10:00:00Z',
            'email': 'maria.figueiredo@exemplo.pt',
            'app_metadata': <String, Object?>{},
            'user_metadata': <String, Object?>{},
          },
        }),
      );
      expect(sb.auth.currentSession, isNotNull);
      return sb;
    }

    test('BUG-6: reabrir a app em carência (perfil com 403 '
        'account_deletion_pending) leva ao ecrã da carência, não a "Não foi '
        'possível ligar"', () async {
      final signal = AccountDeletionSignal();
      final sb = await signedIn(signal, 'account_deletion_pending');
      final s = SessionController(
        SupabaseAuthRepository(sb),
        deletionMarker: MemoryDeletionMarkerStore(_scheduled),
      );
      addTearDown(s.dispose);
      final sub = signal.events.listen(s.onAccountGuard);
      addTearDown(sub.cancel);
      await s.start();
      await pumpEventQueue();
      expect(s.status, SessionStatus.signedIn);
      expect(s.deletionPending, isTrue);
    });

    test(
      'reabrir com o token de uma conta apagada (perfil com 403 '
      'account_deleted) acaba em "Conta apagada" com a data guardada',
      () async {
        final signal = AccountDeletionSignal();
        final sb = await signedIn(signal, 'account_deleted');
        final marker = MemoryDeletionMarkerStore(_scheduled);
        final s = SessionController(
          SupabaseAuthRepository(sb),
          deletionMarker: marker,
        );
        addTearDown(s.dispose);
        final sub = signal.events.listen(s.onAccountGuard);
        addTearDown(sub.cancel);
        await s.start();
        await pumpEventQueue();
        expect(s.status, SessionStatus.signedOut);
        expect(s.accountDeletedOn, _scheduled);
        expect(marker.value, _scheduled);
        expect(sb.auth.currentSession, isNull);
      },
    );
  });
}
