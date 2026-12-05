// Tarefa 2 da 006a: registo aberto. Repositório contra o contrato de
// `supabase/functions/register-client/index.ts` (cada código de erro e a
// resposta neutra) e a máquina de estados (aviso, validação, Turnstile de
// uso único, "A enviar…", resposta neutra, "Enviar outra vez", offline).
import 'dart:async';
import 'dart:io';

import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:promediacao/app/connectivity.dart';
import 'package:promediacao/features/auth/application/registration_controller.dart';
import 'package:promediacao/features/auth/data/supabase_registration_repository.dart';
import 'package:promediacao/features/auth/domain/registration_models.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'fake_registration_repository.dart';

RegistrationFailure _fn(int status, Object? details) =>
    SupabaseRegistrationRepository.mapError(
      FunctionException(status: status, details: details),
    );

Map<String, Object> _err(String code, [Map<String, Object> extra = const {}]) =>
    {
      'error': {'code': code, ...extra},
    };

class _H {
  _H() {
    addTearDown(connectivity.dispose);
    c = RegistrationController(repo, connectivity);
    addTearDown(c.dispose);
  }

  final repo = FakeRegistrationRepository();
  final connectivity = AppConnectivity();
  late final RegistrationController c;

  Future<void> filled({String token = '1x-a'}) async {
    await c.start();
    c.setName('Joana Rebelo Antunes');
    c.setEmail(' joana@exemplo.pt ');
    c.setTurnstileToken(token);
  }
}

void main() {
  group('repositório', () {
    test('aviso e registo: corpo exato e resposta neutra', () async {
      final bodies = <Map<String, Object?>>[];
      final repo = SupabaseRegistrationRepository.withCall((body) async {
        bodies.add(body);
        return body['action'] == 'notice'
            ? {
                'ok': true,
                'notice': {
                  'version': '2026-12-03',
                  'content': 'x',
                  'is_draft': true,
                  'needs_legal_review': true,
                },
              }
            : {'ok': true, 'resend_after_seconds': 45};
      });
      final n = await repo.notice();
      expect(n.version, '2026-12-03');
      expect(n.isDraft, isTrue);
      final r = await repo.register(
        email: ' joana@exemplo.pt ',
        fullName: ' Joana ',
        privacyVersion: '2026-12-03',
        turnstileToken: 'tok',
      );
      expect(r.resendAfterSeconds, 45);
      expect(bodies, [
        {'action': 'notice'},
        {
          'action': 'register',
          'email': 'joana@exemplo.pt',
          'full_name': 'Joana',
          'privacy_version': '2026-12-03',
          'turnstile_token': 'tok',
        },
      ]);
    });

    test('resposta sem ok: nunca "enviado"', () async {
      final repo = SupabaseRegistrationRepository.withCall((b) async => null);
      await expectLater(repo.notice(), throwsA(isA<RegistrationFailure>()));
      await expectLater(
        repo.register(
          email: 'a@b.pt',
          fullName: 'A',
          privacyVersion: 'v',
          turnstileToken: 't',
        ),
        throwsA(isA<RegistrationFailure>()),
      );
    });

    test('cada código de erro do contrato', () {
      expect(
        _fn(403, _err('verification_failed')).kind,
        RegistrationFailureKind.verificationFailed,
      );
      expect(
        _fn(503, _err('verification_unavailable')).kind,
        RegistrationFailureKind.verificationFailed,
        reason: 'a mesma copy de 403',
      );
      final outdated = _fn(
        409,
        _err('notice_outdated', {'current_version': '2026-12-10'}),
      );
      expect(outdated.kind, RegistrationFailureKind.noticeOutdated);
      expect(outdated.currentVersion, '2026-12-10');
      expect(
        _fn(503, _err('notice_unavailable')).kind,
        RegistrationFailureKind.noticeUnavailable,
      );
      expect(
        _fn(400, _err('invalid_input')).kind,
        RegistrationFailureKind.invalidInput,
      );
      expect(
        _fn(413, 'Payload too large').kind,
        RegistrationFailureKind.invalidInput,
      );
      expect(
        _fn(500, _err('server_error')).kind,
        RegistrationFailureKind.unknown,
      );
      expect(
        _fn(405, _err('method_not_allowed')).kind,
        RegistrationFailureKind.unknown,
      );
      expect(
        SupabaseRegistrationRepository.mapError(
          const SocketException('x'),
        ).kind,
        RegistrationFailureKind.network,
      );
    });

    test('configuração do Turnstile: por defeito a chave de teste', () {
      expect(TurnstileConfig.testSiteKey, '1x00000000000000000000AA');
      expect(TurnstileConfig.environment.siteKey, TurnstileConfig.testSiteKey);
      expect(TurnstileConfig.environment.isTestKey, isTrue);
      expect(const TurnstileConfig(siteKey: '0x4AAA').isTestKey, isFalse);
    });
  });

  group('estado', () {
    test('aviso a carregar, erro e Tentar de novo', () async {
      final h = _H();
      expect(h.c.block, RegistrationBlock.loading);
      h.repo.failNext['notice'] = const RegistrationFailure(
        RegistrationFailureKind.noticeUnavailable,
      );
      await h.c.start();
      expect(h.c.noticeLoad, RegistrationNoticeLoad.error);
      expect(h.c.block, RegistrationBlock.loading);
      await h.c.loadNotice();
      expect(h.c.notice?.version, '2026-12-03');
      expect(h.c.block, isNull);
    });

    test('validação no sítio: nome, email e verificação', () async {
      final h = _H();
      await h.c.start();
      expect(await h.c.submit(), isFalse);
      expect(h.c.hasError(RegistrationField.name), isTrue);
      expect(h.c.hasError(RegistrationField.email), isTrue);
      expect(h.c.hasError(RegistrationField.verification), isTrue);
      h.c.setName('<script>');
      expect(h.c.hasError(RegistrationField.name), isTrue);
      h.c.setName('Joana');
      h.c.setEmail('joana@');
      expect(h.c.hasError(RegistrationField.email), isTrue);
      expect(h.repo.registerCalls, isEmpty);
    });

    test('"A enviar…", duplo toque, resposta neutra e "Enviar outra vez" '
        'só depois do tempo e com um token novo', () {
      fakeAsync((async) {
        final h = _H();
        h.filled();
        async.elapse(Duration.zero);
        h.repo.gate = Completer<void>();
        final first = h.c.submit();
        async.elapse(Duration.zero);
        expect(h.c.phase, RegistrationPhase.sending);
        expect(h.c.block, RegistrationBlock.sending);
        h.c.submit();
        h.repo.gate!.complete();
        h.repo.gate = null;
        async.elapse(Duration.zero);
        var ok = false;
        first.then((v) => ok = v);
        async.elapse(Duration.zero);
        expect(ok, isTrue);
        expect(h.repo.registerCalls.length, 1, reason: 'duplo toque');
        expect(h.repo.registerCalls.single.email, 'joana@exemplo.pt');
        expect(h.repo.registerCalls.single.version, '2026-12-03');
        expect(h.c.phase, RegistrationPhase.sent);
        expect(h.c.sentTo, 'joana@exemplo.pt');
        expect(h.c.remaining, 60);
        expect(h.c.verified, isFalse, reason: 'o token já foi usado');
        expect(h.c.widgetGeneration, 1);

        h.c.setTurnstileToken('1x-b');
        expect(h.c.canResend, isFalse, reason: 'ainda não passou 1 minuto');
        async.elapse(const Duration(seconds: 60));
        expect(h.c.remaining, 0);
        expect(h.c.canResend, isTrue);
        h.c.resend();
        async.elapse(Duration.zero);
        expect(h.repo.registerCalls.length, 2);
        expect(h.repo.registerCalls.last.token, '1x-b');
        expect(h.c.remaining, 60);

        h.c.useAnotherEmail();
        expect(h.c.phase, RegistrationPhase.editing);
        expect(h.c.name, 'Joana Rebelo Antunes');
      });
    });

    test(
      'verificação recusada: o widget volta à caixa e pede outro token',
      () async {
        final h = _H();
        await h.filled(token: '2x-falha');
        expect(await h.c.submit(), isFalse);
        expect(h.c.error, RegistrationError.verification);
        expect(h.c.phase, RegistrationPhase.editing);
        expect(h.c.verified, isFalse);
        expect(h.c.widgetGeneration, 1);
        expect(await h.c.submit(), isFalse, reason: 'sem token novo');
        expect(h.repo.registerCalls.length, 1);
        h.c.setTurnstileToken('1x-c');
        expect(h.c.error, isNull);
        expect(await h.c.submit(), isTrue);
      },
    );

    test('rede: nada perdido; "Tentar de novo" com token novo', () async {
      final h = _H();
      await h.filled();
      h.repo.failNext['register'] = const RegistrationFailure(
        RegistrationFailureKind.network,
      );
      expect(await h.c.submit(), isFalse);
      expect(h.c.error, RegistrationError.network);
      expect(h.connectivity.online, isFalse);
      expect(h.c.block, RegistrationBlock.offline);
      expect(h.c.email, ' joana@exemplo.pt ');
      h.connectivity.reportReachable();
      h.c.setTurnstileToken('1x-d');
      expect(await h.c.submit(), isTrue);
    });

    test('aviso mudou: lê o novo e o envio seguinte usa-o', () async {
      final h = _H();
      await h.filled();
      h.repo.current = const PrivacyNotice(version: '2026-12-10', content: 'n');
      expect(await h.c.submit(), isFalse);
      expect(h.c.error, RegistrationError.noticeOutdated);
      expect(h.c.notice?.version, '2026-12-10');
      h.c.setTurnstileToken('1x-e');
      expect(await h.c.submit(), isTrue);
      expect(h.repo.registerCalls.last.version, '2026-12-10');
    });

    test('offline: botão desativado', () async {
      final h = _H();
      await h.filled();
      h.connectivity.reportNetworkFailure();
      expect(h.c.block, RegistrationBlock.offline);
      expect(await h.c.submit(), isFalse);
      expect(h.repo.registerCalls, isEmpty);
    });
  });
}
