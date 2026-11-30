// Tarefa 2 da 003: rota nova das notificações do mediador (só o mediador a
// abre; os outros papéis vão ao seu ecrã inicial).
import 'package:flutter_test/flutter_test.dart';
import 'package:promediacao/app/router.dart';
import 'package:promediacao/app/routes.dart';
import 'package:promediacao/features/auth/application/session_controller.dart';
import 'package:promediacao/features/auth/domain/auth_models.dart';

import '../features/auth/auth_test_helpers.dart';

Future<SessionController> _session(AppRole role) async {
  final c = SessionController(
    FakeAuthRepository(
      session: AppSession(
        userId: 'u-${role.name}',
        role: role,
        email: '${role.name}@exemplo.pt',
        method: SignInMethod.password,
      ),
    ),
  );
  await c.start();
  addTearDown(c.dispose);
  return c;
}

void main() {
  test('/mediador/notificacoes: só o mediador', () async {
    final uri = Uri.parse(AppRoutes.mediatorNotifications);
    expect(redirectFor(await _session(AppRole.mediador), uri), isNull);
    expect(redirectFor(await _session(AppRole.cliente), uri), AppRoutes.client);
    expect(redirectFor(await _session(AppRole.admin), uri), AppRoutes.admin);
  });

  test('Responder ao pedido usa a rota do pedido do cliente', () async {
    final s = await _session(AppRole.cliente);
    expect(redirectFor(s, Uri.parse(AppRoutes.clientRequest('r1'))), isNull);
  });
}
