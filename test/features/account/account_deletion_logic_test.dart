// Tarefa 2 da 007a: repositório contra o contrato, máquinas de estado
// (pedir, reautenticação, carência, cancelar), sessão em apagamento e o 403
// `account_deletion_pending`.
import 'dart:async';
import 'dart:convert';

import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:promediacao/app/connectivity.dart';
import 'package:promediacao/app/router.dart';
import 'package:promediacao/app/routes.dart';
import 'package:promediacao/features/account/application/account_deletion_handoff.dart';
import 'package:promediacao/features/account/application/delete_account_controller.dart';
import 'package:promediacao/features/account/application/grace_controller.dart';
import 'package:promediacao/features/account/data/supabase_account_deletion_repository.dart';
import 'package:promediacao/features/account/domain/account_deletion_models.dart';
import 'package:promediacao/features/auth/application/session_controller.dart';
import 'package:promediacao/features/auth/data/account_deletion_http_client.dart';
import 'package:promediacao/features/auth/data/deletion_marker_store.dart';
import 'package:promediacao/features/auth/domain/auth_models.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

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

const _wrongWord = 'apagr';

void main() {
  group('Repositório (contrato da migração e da função)', () {
    test('preview, pedir, carência e cancelar lêem as linhas', () async {
      final calls = <String, Map<String, dynamic>?>{};
      final repo = SupabaseAccountDeletionRepository.withCalls((fn, p) async {
        calls[fn] = p;
        return switch (fn) {
          'get_account_deletion_preview' => [
            {
              'email': 'm@exemplo.pt',
              'offices_with_access': 2,
              'files': 17,
              'requests': 3,
              'open_public_requests': 1,
              'public_requests': 1,
              'has_password': false,
              'session_recent': true,
              'session_auth_at': '2026-12-06T10:12:00Z',
              'session_recent_until': '2026-12-06T10:22:00Z',
              'consequences_version': 'v0.1',
              'grace_days': 7,
              'scheduled_for_if_now': '2026-12-13T10:14:00Z',
              'already_pending': false,
            },
          ],
          'request_account_deletion' => [
            {
              'deletion_id': 'd-1',
              'status': 'pendente',
              'requested_at': '2026-12-06T10:14:00Z',
              'scheduled_for': '2026-12-13T10:14:00Z',
              'outcome': 'already_pending',
              'replayed': false,
              'email_status': 'a_enviar',
            },
          ],
          'get_my_account_deletion' => [
            {
              'deletion_id': 'd-1',
              'status': 'pendente',
              'email': 'm@exemplo.pt',
              'requested_at': '2026-12-06T10:14:00Z',
              'scheduled_for': '2026-12-13T10:14:00Z',
              'email_status': 'falhou',
              'offices_withdrawn': 2,
              'public_requests_cancelled': 1,
              'files': 17,
              'requests': 3,
            },
          ],
          'cancel_account_deletion' => [
            {
              'deletion_id': 'd-1',
              'status': 'cancelado',
              'cancelled_at': '2026-12-06T11:00:00Z',
              'replayed': true,
            },
          ],
          _ => null,
        };
      }, (body) async => null);
      final p = await repo.preview();
      expect(p.sessionRecent, isTrue);
      expect(p.scheduledForIfNow, DateTime.utc(2026, 12, 13, 10, 14));
      expect(p.consequencesVersion, 'v0.1');
      expect(p.nothingStored, isFalse);
      final r = await repo.request(
        idempotencyKey: 'k',
        confirmation: ' apagar ',
        consequencesVersion: 'v0.1',
      );
      expect(r.outcome, DeletionRequestOutcome.alreadyPending);
      expect(calls['request_account_deletion'], {
        'p_idempotency_key': 'k',
        'p_confirmation': ' apagar ',
        'p_consequences_version': 'v0.1',
      });
      final d = await repo.mine();
      expect(d!.emailStatus, DeletionEmailStatus.failed);
      expect(d.officesWithdrawn, 2);
      expect((await repo.cancel()).replayed, isTrue);
    });

    test('0 linhas na carência = conta normal', () async {
      final repo = SupabaseAccountDeletionRepository.withCalls(
        (fn, p) async => const [],
        (body) async => null,
      );
      expect(await repo.mine(), isNull);
    });

    test('função: reauth, cancelar pelo link e erros', () async {
      Object? Function(Map<String, dynamic>) reply = (_) => {
        'ok': true,
        'next_allowed_at': '2026-12-06T10:13:00Z',
      };
      final repo = SupabaseAccountDeletionRepository.withCalls(
        (fn, p) async => null,
        (body) async => reply(body),
      );
      expect(
        (await repo.sendReauthLink()).nextAllowedAt,
        DateTime.utc(2026, 12, 6, 10, 13),
      );
      reply = (_) => {'ok': true, 'outcome': 'cancelled', 'email': 'm@e.pt'};
      final ok = await repo.cancelByLink('t');
      expect(ok.outcome, LinkCancelOutcome.cancelled);
      expect(ok.email, 'm@e.pt');
      reply = (_) => {'ok': true, 'outcome': 'invalid'};
      expect((await repo.cancelByLink('t')).outcome, LinkCancelOutcome.invalid);
    });

    test('códigos de erro', () {
      AccountDeletionFailureKind k(Object e) =>
          SupabaseAccountDeletionRepository.mapError(e).kind;
      PostgrestException pg(String m) => PostgrestException(message: m);
      expect(
        k(pg('invalid_confirmation')),
        AccountDeletionFailureKind.invalidConfirmation,
      );
      expect(
        k(pg('reauth_required')),
        AccountDeletionFailureKind.reauthRequired,
      );
      expect(
        k(pg('consequences_outdated')),
        AccountDeletionFailureKind.consequencesOutdated,
      );
      expect(k(pg('invalid_input')), AccountDeletionFailureKind.invalidInput);
      expect(k(pg('not_found')), AccountDeletionFailureKind.notFound);
      expect(k(pg('not_authorized')), AccountDeletionFailureKind.notAuthorized);
      expect(
        k(
          const PostgrestException(
            message: 'account_deletion_pending',
            code: 'account_deletion_pending',
          ),
        ),
        AccountDeletionFailureKind.deletionPending,
      );
      final tooSoon = SupabaseAccountDeletionRepository.mapError(
        const FunctionException(
          status: 429,
          details: {
            'error': {'code': 'too_soon', 'retry_after_seconds': 42},
          },
        ),
      );
      expect(tooSoon.kind, AccountDeletionFailureKind.tooSoon);
      expect(tooSoon.retryAfterSeconds, 42);
      expect(
        k(
          const FunctionException(
            status: 409,
            details: {
              'error': {'code': 'already_pending'},
            },
          ),
        ),
        AccountDeletionFailureKind.alreadyPending,
      );
      expect(
        k(const FunctionException(status: 502)),
        AccountDeletionFailureKind.sendFailed,
      );
      expect(k(http.ClientException('x')), AccountDeletionFailureKind.network);
    });
  });

  group('403 account_deletion_pending em qualquer pedido', () {
    test('o cliente HTTP avisa e devolve o corpo intacto', () async {
      final signal = AccountDeletionSignal();
      var hits = 0;
      final sub = signal.events.listen((_) => hits++);
      addTearDown(sub.cancel);
      final body = jsonEncode({
        'code': 'account_deletion_pending',
        'message': 'account_deletion_pending',
      });
      final inner = _StubClient(
        (req) => req.url.path.endsWith('/x')
            ? http.Response(body, 403)
            : http.Response('{"code":"42501"}', 403),
      );
      final client = AccountDeletionHttpClient(inner: inner, signal: signal);
      final r1 = await client.get(Uri.parse('https://h/rest/v1/x'));
      expect(r1.statusCode, 403);
      expect(r1.body, body);
      expect(hits, 1);
      await client.get(Uri.parse('https://h/rest/v1/y'));
      expect(hits, 1);
    });

    test('a sessão de cliente passa a "em apagamento"', () async {
      final s = await _session();
      expect(s.deletionPending, isFalse);
      s.markDeletionPending();
      expect(s.deletionPending, isTrue);
      expect(
        redirectFor(s, Uri.parse('/cliente/pedidos/r1')),
        AppRoutes.clientDeletionGrace,
      );
      expect(redirectFor(s, Uri.parse(AppRoutes.clientDeletionGrace)), isNull);
      expect(
        redirectFor(s, Uri.parse(AppRoutes.clientDeleteAccount)),
        AppRoutes.clientDeletionGrace,
      );
    });

    test('mediador e admin: nada muda', () async {
      final s = await _session(
        session: const AppSession(
          userId: 'u-m',
          role: AppRole.mediador,
          method: SignInMethod.password,
        ),
      );
      s.markDeletionPending();
      expect(s.deletionPending, isFalse);
      expect(
        redirectFor(s, Uri.parse(AppRoutes.clientDeleteAccount)),
        AppRoutes.mediator,
      );
    });

    test('perfil recusado no arranque: só a carência', () async {
      final s = await _session(session: pendingClient());
      expect(s.deletionPending, isTrue);
      expect(
        redirectFor(s, Uri.parse(AppRoutes.client)),
        AppRoutes.clientDeletionGrace,
      );
      // Sem apagamento, a carência leva a "Com quem partilho".
      final n = await _session();
      expect(
        redirectFor(n, Uri.parse(AppRoutes.clientDeletionGrace)),
        AppRoutes.clientSharing,
      );
    });

    test('o link de cancelar abre com ou sem sessão, com o token', () async {
      final s = await _session();
      final uri = Uri.parse('/cancelar-apagamento#t=abc');
      expect(redirectFor(s, uri), isNull);
      expect(deletionCancelToken(uri), 'abc');
      expect(deletionCancelToken(Uri.parse('/cancelar-apagamento')), isNull);
    });
  });

  group('Conta apagada (data guardada neste navegador)', () {
    test('sessão caída depois da data: "Conta apagada"', () async {
      final repo = FakeAuthRepository(session: pendingClient());
      final marker = MemoryDeletionMarkerStore();
      final s = await _session(
        repo: repo,
        marker: marker,
        now: () => DateTime.utc(2026, 12, 13, 10, 20),
      );
      await s.rememberDeletion(DateTime.utc(2026, 12, 13, 10, 14));
      repo.session = null;
      await s.refresh();
      expect(s.accountDeletedOn, DateTime.utc(2026, 12, 13, 10, 14));
      expect(redirectFor(s, Uri.parse('/cliente')), AppRoutes.accountDeleted);
      expect(redirectFor(s, Uri.parse(AppRoutes.accountDeleted)), isNull);
      expect(redirectFor(s, Uri.parse(AppRoutes.register)), isNull);
      expect(marker.value, isNull);
      s.dismissAccountDeleted();
      expect(redirectFor(s, Uri.parse('/cliente')), AppRoutes.entry);
    });

    test('antes da data (cancelado pelo link): Entrar normal', () async {
      final repo = FakeAuthRepository(session: pendingClient());
      final marker = MemoryDeletionMarkerStore();
      final s = await _session(
        repo: repo,
        marker: marker,
        now: () => DateTime.utc(2026, 12, 8),
      );
      await s.rememberDeletion(DateTime.utc(2026, 12, 13, 10, 14));
      repo.session = null;
      await s.refresh();
      expect(s.accountDeletedOn, isNull);
      expect(marker.value, isNull);
      expect(
        redirectFor(s, Uri.parse(AppRoutes.accountDeleted)),
        AppRoutes.entry,
      );
    });

    test('"Sair" na carência esquece a data', () async {
      final marker = MemoryDeletionMarkerStore();
      final s = await _session(
        session: pendingClient(),
        marker: marker,
        now: () => DateTime.utc(2027),
      );
      await s.rememberDeletion(DateTime.utc(2026, 12, 13));
      await s.signOut();
      expect(s.accountDeletedOn, isNull);
      expect(marker.value, isNull);
    });
  });

  group('Pedir o apagamento', () {
    late FakeAccountDeletionRepository repo;
    late AppConnectivity connectivity;
    late SessionController session;
    late AccountDeletionHandoff handoff;
    late DeleteAccountController c;
    var n = 0;

    setUp(() async {
      repo = FakeAccountDeletionRepository(preview: mariaPreview(recent: true));
      connectivity = AppConnectivity();
      session = await _session();
      handoff = AccountDeletionHandoff();
      n = 0;
      c = DeleteAccountController(
        repo,
        connectivity,
        session,
        handoff,
        newKey: () => 'k${++n}',
      );
      addTearDown(c.dispose);
      await c.start();
    });

    test('passo 2 quando o servidor diz que a sessão é recente', () {
      expect(c.step, DeleteStep.confirm);
    });

    test('sem a palavra: erro no campo e nada enviado', () async {
      expect(await c.request(_wrongWord), isFalse);
      expect(c.fieldError, isTrue);
      expect(repo.calls, isNot(contains('request')));
      c.clearFieldError();
      expect(c.fieldError, isFalse);
    });

    test('duplo toque: um só pedido', () async {
      repo.requestGate = Completer();
      final a = c.request('APAGAR');
      final b = c.request('APAGAR');
      expect(c.requesting, isTrue);
      repo.requestGate!.complete();
      await Future.wait([a, b]);
      expect(repo.calls.where((x) => x == 'request'), hasLength(1));
      expect(session.deletionPending, isTrue);
      expect(handoff.takeArrival(), GraceArrival.requested);
    });

    test('rede: "Tentar de novo" repete a mesma chave', () async {
      repo.requestFailure = const AccountDeletionFailure(
        AccountDeletionFailureKind.network,
      );
      await c.request('APAGAR');
      expect(c.requestError, isTrue);
      expect(connectivity.online, isFalse);
      connectivity.reportReachable();
      repo.requestFailure = null;
      await c.request('APAGAR');
      expect(repo.keys, ['k2', 'k2']);
      expect(c.done, isTrue);
    });

    test('cada toque novo em "Apagar a conta" leva chave nova', () async {
      repo.requestFailure = const AccountDeletionFailure(
        AccountDeletionFailureKind.reauthRequired,
      );
      await c.request('APAGAR');
      expect(c.step, DeleteStep.identify);
      expect(c.expired, isTrue);
      await c.request('APAGAR');
      expect(repo.keys, ['k2', 'k3']);
    });

    test('chave já usada (invalid_input): a seguinte é nova', () async {
      repo.requestFailure = const AccountDeletionFailure(
        AccountDeletionFailureKind.invalidInput,
      );
      await c.request('APAGAR');
      repo.requestFailure = null;
      await c.request('APAGAR');
      expect(repo.keys, ['k2', 'k3']);
    });

    test('a palavra recusada pelo servidor vai para o campo', () async {
      repo.requestFailure = const AccountDeletionFailure(
        AccountDeletionFailureKind.invalidConfirmation,
      );
      expect(await c.request('APAGAR'), isFalse);
      expect(c.fieldError, isTrue);
      expect(c.requestError, isFalse);
    });

    test('texto mudou: lê a página de novo e mostra o erro', () async {
      repo.requestFailure = const AccountDeletionFailure(
        AccountDeletionFailureKind.consequencesOutdated,
      );
      await c.request('APAGAR');
      expect(repo.calls.where((x) => x == 'preview'), hasLength(2));
      expect(c.requestError, isTrue);
    });

    test('offline: nada vai para a fila', () async {
      connectivity.reportNetworkFailure();
      await c.request('APAGAR');
      expect(repo.calls, isNot(contains('request')));
    });

    test('já pedido noutro aparelho', () async {
      repo.outcome = DeletionRequestOutcome.alreadyPending;
      await c.request('apagar');
      expect(handoff.takeArrival(), GraceArrival.alreadyPending);
      expect(session.deletionPending, isTrue);
    });
  });

  group('Confirmar por email', () {
    test('link enviado e espera dita pelo servidor', () {
      fakeAsync((async) {
        final repo = FakeAccountDeletionRepository()
          ..nextAllowedAt = DateTime.utc(2026, 12, 6, 10, 0, 45);
        final session = SessionController(
          FakeAuthRepository(session: linkClient()),
          deletionMarker: MemoryDeletionMarkerStore(),
        );
        final c = DeleteAccountController(
          repo,
          AppConnectivity(),
          session,
          AccountDeletionHandoff(),
          now: () => DateTime.utc(2026, 12, 6, 10),
        );
        c.start();
        async.flushMicrotasks();
        expect(c.step, DeleteStep.identify);
        c.sendLink();
        async.flushMicrotasks();
        expect(c.step, DeleteStep.linkSent);
        expect(c.resendIn, 45);
        c.sendLink();
        async.flushMicrotasks();
        expect(repo.calls.where((x) => x == 'reauth'), hasLength(1));
        async.elapse(const Duration(seconds: 45));
        expect(c.resendIn, 0);
        c.sendLink();
        async.flushMicrotasks();
        expect(repo.calls.where((x) => x == 'reauth'), hasLength(2));
        c.dispose();
        session.dispose();
      });
    });

    test('too_soon: espera o resto; já pedido: carência', () async {
      final repo = FakeAccountDeletionRepository()
        ..reauthFailure = const AccountDeletionFailure(
          AccountDeletionFailureKind.tooSoon,
          retryAfterSeconds: 30,
        );
      final session = await _session();
      final handoff = AccountDeletionHandoff();
      final c = DeleteAccountController(
        repo,
        AppConnectivity(),
        session,
        handoff,
      );
      addTearDown(c.dispose);
      await c.start();
      await c.sendLink();
      expect(c.step, DeleteStep.linkSent);
      expect(c.resendIn, 30);

      final c2 = DeleteAccountController(
        FakeAccountDeletionRepository()
          ..reauthFailure = const AccountDeletionFailure(
            AccountDeletionFailureKind.alreadyPending,
          ),
        AppConnectivity(),
        session,
        handoff,
      );
      addTearDown(c2.dispose);
      await c2.start();
      await c2.sendLink();
      expect(session.deletionPending, isTrue);
      expect(handoff.takeArrival(), GraceArrival.alreadyPending);
    });

    test('envio falhou: erro na folha, passo 1 mantém-se', () async {
      final repo = FakeAccountDeletionRepository()
        ..reauthFailure = const AccountDeletionFailure(
          AccountDeletionFailureKind.sendFailed,
        );
      final c = DeleteAccountController(
        repo,
        AppConnectivity(),
        await _session(),
        AccountDeletionHandoff(),
      );
      addTearDown(c.dispose);
      await c.start();
      await c.sendLink();
      expect(c.reauthError, ReauthError.failed);
      expect(c.step, DeleteStep.identify);
    });

    test('preview recusado com 403: carência', () async {
      final repo = FakeAccountDeletionRepository()
        ..previewFailure = const AccountDeletionFailure(
          AccountDeletionFailureKind.deletionPending,
        );
      final session = await _session();
      final c = DeleteAccountController(
        repo,
        AppConnectivity(),
        session,
        AccountDeletionHandoff(),
      );
      addTearDown(c.dispose);
      await c.start();
      expect(session.deletionPending, isTrue);
    });
  });

  group('Carência e cancelar', () {
    test('lê a data do servidor e guarda-a neste navegador', () async {
      final marker = MemoryDeletionMarkerStore();
      final session = await _session(session: pendingClient(), marker: marker);
      final handoff = AccountDeletionHandoff()
        ..putArrival(GraceArrival.requested);
      final c = GraceController(
        FakeAccountDeletionRepository(
          deletion: mariaDeletion(email: DeletionEmailStatus.failed),
        ),
        AppConnectivity(),
        session,
        handoff,
      );
      addTearDown(c.dispose);
      await c.start();
      expect(c.load, GraceLoad.ready);
      expect(c.arrival, GraceArrival.requested);
      expect(c.emailFailed, isTrue);
      expect(marker.value, DateTime.utc(2026, 12, 13, 10, 14));
    });

    test('cancelar: aviso para "Com quem partilho" e sessão normal', () async {
      final auth = FakeAuthRepository(session: pendingClient());
      final marker = MemoryDeletionMarkerStore();
      final session = await _session(repo: auth, marker: marker);
      final handoff = AccountDeletionHandoff();
      final repo = FakeAccountDeletionRepository(deletion: mariaDeletion())
        ..cancelGate = Completer();
      final c = GraceController(repo, AppConnectivity(), session, handoff);
      addTearDown(c.dispose);
      await c.start();
      auth.session = linkClient();
      final a = c.cancel();
      final b = c.cancel();
      expect(c.cancelling, isTrue);
      repo.cancelGate!.complete();
      await Future.wait([a, b]);
      expect(repo.calls.where((x) => x == 'cancel'), hasLength(1));
      expect(handoff.takeCancelled(), isTrue);
      expect(session.deletionPending, isFalse);
      expect(marker.value, isNull);
    });

    test('erro ao cancelar: a conta continua marcada', () async {
      final session = await _session(session: pendingClient());
      final repo = FakeAccountDeletionRepository(deletion: mariaDeletion())
        ..cancelFailure = const AccountDeletionFailure(
          AccountDeletionFailureKind.network,
        );
      final connectivity = AppConnectivity();
      final c = GraceController(
        repo,
        connectivity,
        session,
        AccountDeletionHandoff(),
      );
      addTearDown(c.dispose);
      await c.start();
      await c.cancel();
      expect(c.cancelError, isTrue);
      expect(session.deletionPending, isTrue);
      expect(connectivity.online, isFalse);
      // Offline: o botão não faz nada.
      await c.cancel();
      expect(repo.calls.where((x) => x == 'cancel'), hasLength(1));
    });

    test('sem pedido no servidor: a conta já está normal', () async {
      final auth = FakeAuthRepository(session: pendingClient());
      final session = await _session(repo: auth);
      auth.session = linkClient();
      final c = GraceController(
        FakeAccountDeletionRepository(),
        AppConnectivity(),
        session,
        AccountDeletionHandoff(),
      );
      addTearDown(c.dispose);
      await c.start();
      expect(session.deletionPending, isFalse);
    });
  });
}

class _StubClient extends http.BaseClient {
  _StubClient(this.reply);

  final http.Response Function(http.BaseRequest) reply;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    final r = reply(request);
    return http.StreamedResponse(
      Stream.value(r.bodyBytes),
      r.statusCode,
      request: request,
    );
  }
}
