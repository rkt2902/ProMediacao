import 'dart:async';

import 'package:promediacao/features/auth/domain/registration_models.dart';
import 'package:promediacao/features/auth/domain/registration_repository.dart';

/// Registo aberto em memória (testes e ecrãs da tarefa 3). Como o servidor:
/// a resposta é sempre a mesma, cada token só serve uma vez, e o aviso tem
/// de ser o em vigor.
class FakeRegistrationRepository implements RegistrationRepository {
  PrivacyNotice current = const PrivacyNotice(
    version: '2026-12-03',
    content: 'Aviso',
    isDraft: true,
  );

  /// Falha na próxima chamada de cada ação (`notice`, `register`), uma vez.
  final Map<String, RegistrationFailure> failNext = {};

  /// Se não nulo, `register` espera por ele.
  Completer<void>? gate;

  final usedTokens = <String>{};
  final registerCalls =
      <({String email, String name, String version, String token})>[];
  int noticeCalls = 0;

  @override
  Future<PrivacyNotice> notice() async {
    noticeCalls++;
    await Future<void>.delayed(Duration.zero);
    final f = failNext.remove('notice');
    if (f != null) throw f;
    return current;
  }

  @override
  Future<RegistrationAccepted> register({
    required String email,
    required String fullName,
    required String privacyVersion,
    required String turnstileToken,
  }) async {
    registerCalls.add((
      email: email,
      name: fullName,
      version: privacyVersion,
      token: turnstileToken,
    ));
    await Future<void>.delayed(Duration.zero);
    if (gate != null) await gate!.future;
    final f = failNext.remove('register');
    if (f != null) throw f;
    if (!usedTokens.add(turnstileToken) || turnstileToken.startsWith('2x')) {
      throw const RegistrationFailure(
        RegistrationFailureKind.verificationFailed,
      );
    }
    if (privacyVersion != current.version) {
      throw RegistrationFailure(
        RegistrationFailureKind.noticeOutdated,
        currentVersion: current.version,
      );
    }
    return const RegistrationAccepted();
  }
}
