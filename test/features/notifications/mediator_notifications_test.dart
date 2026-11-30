import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:promediacao/app/app_scope.dart';
import 'package:promediacao/app/routes.dart';
import 'package:promediacao/core/widgets/widgets.dart';
import 'package:promediacao/features/notifications/domain/notification_models.dart';
import 'package:promediacao/features/notifications/presentation/mediator_notifications_page.dart';
import 'package:promediacao/features/notifications/presentation/mediator_frame.dart';
import 'package:promediacao/features/requests/domain/request_models.dart';

import '../mediator/request_test_helpers.dart';
import '../requests/fake_requests_repository.dart';
import 'fake_notifications_repository.dart';

AppNotification _sent(String id, {bool read = false}) => AppNotification(
  id: id,
  kind: 'pedido_enviado',
  title: 'Maria do Carmo Figueiredo enviou o pedido de Automóvel',
  isRead: read,
  createdAt: DateTime.utc(2026, 11, 29, 11, 5),
  objectType: AppNotification.objectRequest,
  objectId: 'r1',
);

void main() {
  testWidgets('sino do mediador: contador, painel e abrir leva ao pedido', (
    tester,
  ) async {
    final notes = FakeNotificationsRepository([_sent('n1')]);
    final requests = FakeRequestsRepository()
      ..details['r1'] = sampleDetail(stage: RequestStage.documentsSent);
    final h = await pumpPage(
      tester,
      const MediatorNotificationsPage(),
      repo: requests,
      notifications: notes,
    );
    // Ecrã das notificações: o sino aparece aberto e a linha está lá.
    expect(find.byType(NotificationBell), findsOneWidget);
    expect(
      find.text('Maria do Carmo Figueiredo enviou o pedido de Automóvel'),
      findsOneWidget,
    );
    await tester.tap(
      find.text('Maria do Carmo Figueiredo enviou o pedido de Automóvel'),
    );
    await tester.pumpAndSettle();
    expect(notes.readCalls, ['n1']);
    expect(h.location, '/mediador/clientes/c-maria/pedidos/r1');
  });

  testWidgets('vazio do mediador tem a sua frase', (tester) async {
    await pumpPage(tester, const MediatorNotificationsPage());
    expect(
      find.text('Quando um cliente enviar um pedido, o aviso aparece aqui.'),
      findsOneWidget,
    );
  });

  testWidgets('desktop: o sino abre a folha lateral', (tester) async {
    final notes = FakeNotificationsRepository([_sent('n1')]);
    await pumpPage(tester, const _Home(), notifications: notes);
    expect(find.text('1'), findsWidgets);
    await tester.tap(find.byType(NotificationBell));
    await tester.pumpAndSettle();
    expect(
      find.text('Maria do Carmo Figueiredo enviou o pedido de Automóvel'),
      findsOneWidget,
    );
    expect(find.text('Fechar'), findsOneWidget);
  });

  testWidgets('telemóvel: o sino vai ao ecrã inteiro', (tester) async {
    final h = await pumpPage(tester, const _Home(), size: const Size(390, 844));
    await tester.tap(find.byType(NotificationBell));
    await tester.pumpAndSettle();
    expect(h.location, AppRoutes.mediatorNotifications);
  });
}

/// Ecrã mínimo com a moldura do mediador.
class _Home extends StatelessWidget {
  const _Home();

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    return MediatorFrame(
      tabLabel: 'Ribeira Seguros',
      accountName: 'Ana Martins',
      onSignOut: s.session.signOut,
      child: const Text('CLIENTES'),
    );
  }
}
