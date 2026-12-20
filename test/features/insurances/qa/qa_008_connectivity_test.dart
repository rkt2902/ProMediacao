// QA 008 (reteste, R7): a correção central de `AppConnectivity` em ecrãs
// fora dos seguros. Um pedido que só ele falha por rede, com o sino a
// responder, não gera releituras em ciclo; numa queda real a faixa "sem
// ligação" aparece no ecrã (widget, não só o estado).
import 'package:flutter_test/flutter_test.dart';
import 'package:promediacao/app/connectivity.dart';
import 'package:promediacao/core/widgets/offline_bar.dart';
import 'package:promediacao/features/requests/domain/client_request_models.dart';
import 'package:promediacao/features/requests/domain/public_request_models.dart';

import '../../client_requests/client_requests_test_helpers.dart';
import '../../notifications/fake_notifications_repository.dart';
import 'package:promediacao/features/notifications/domain/notification_models.dart';
import '../../requests/fake_client_requests_repository.dart';
import '../../requests/fake_public_requests_repository.dart';
import '../../requests/fake_requests_repository.dart';

/// Queda real: o sino também falha por rede (o servidor não responde a nada).
FakeNotificationsRepository _downBell() =>
    FakeNotificationsRepository()
      ..failure = const NotificationFailure(NotificationFailureKind.network);

const _pubNetwork = PublicRequestFailure(PublicRequestFailureKind.network);

class _FailingMine extends FakePublicRequestsRepository {
  int mineCalls = 0;
  bool failing = true;

  @override
  Future<MyPublicRequestsPage> mine({int limit = 25, int offset = 0}) async {
    mineCalls++;
    if (failing && mineCalls <= 300) throw _pubNetwork;
    return super.mine(limit: limit, offset: offset);
  }
}

class _FailingBatch extends FakeClientRequestsRepository {
  int mineCalls = 0;
  bool failing = true;

  @override
  Future<List<ClientRequestBatchRow>> batch(
    String batchId, {
    String? typeCode,
  }) async {
    mineCalls++;
    if (failing && mineCalls <= 300) {
      throw const ClientRequestFailure(ClientRequestFailureKind.network);
    }
    return super.batch(batchId, typeCode: typeCode);
  }
}

bool _barVisible(WidgetTester t) {
  final bars = t.widgetList<OfflineBar>(find.byType(OfflineBar));
  return bars.any((b) => b.visible);
}

void main() {
  group('R7: sem ciclo de releituras (ecrãs fora dos seguros)', () {
    testWidgets('lista dos pedidos públicos do cliente (Os meus pedidos), '
        'servidor a responder ao probe', (tester) async {
      final repo = _FailingMine();
      final connectivity = AppConnectivity(probe: () async => true);
      await pumpClient(
        tester,
        requests: FakeRequestsRepository(),
        publicRequests: repo,
        connectivity: connectivity,
      );
      await tester.pump(const Duration(seconds: 1));
      expect(repo.mineCalls, inInclusiveRange(1, 4));
      expect(connectivity.online, isTrue);
      expect(_barVisible(tester), isFalse);
    });

    testWidgets('lista dos pedidos públicos, sem probe', (tester) async {
      final repo = _FailingMine();
      await pumpClient(
        tester,
        requests: FakeRequestsRepository(),
        publicRequests: repo,
      );
      await tester.pump(const Duration(seconds: 1));
      expect(repo.mineCalls, inInclusiveRange(1, 4));
    });

    testWidgets('grupo de pedidos (/cliente/envios/b1/vida), servidor a '
        'responder', (tester) async {
      final repo = _FailingBatch();
      final connectivity = AppConnectivity(probe: () async => true);
      await pumpClient(
        tester,
        requests: FakeRequestsRepository(),
        clientRequests: repo,
        connectivity: connectivity,
        location: '/cliente/envios/b1/vida',
      );
      await tester.pump(const Duration(seconds: 1));
      expect(repo.mineCalls, inInclusiveRange(1, 4));
      expect(connectivity.online, isTrue);
      expect(_barVisible(tester), isFalse);
    });

    testWidgets('grupo de pedidos, sem probe', (tester) async {
      final repo = _FailingBatch();
      await pumpClient(
        tester,
        requests: FakeRequestsRepository(),
        clientRequests: repo,
        location: '/cliente/envios/b1/vida',
      );
      await tester.pump(const Duration(seconds: 1));
      expect(repo.mineCalls, inInclusiveRange(1, 4));
    });
  });

  group('R7: queda real mostra a faixa "sem ligação" no ecrã', () {
    testWidgets('lista dos pedidos públicos: o probe falha, a faixa fica '
        'visível; ao voltar, a faixa sai e a lista relê', (tester) async {
      final repo = _FailingMine();
      var reachable = false;
      final connectivity = AppConnectivity(
        probe: () async => reachable,
        retryEvery: const Duration(milliseconds: 200),
      );
      final bell = _downBell();
      await pumpClient(
        tester,
        notifications: bell,
        requests: FakeRequestsRepository(),
        publicRequests: repo,
        connectivity: connectivity,
      );
      await tester.pump(const Duration(milliseconds: 100));
      expect(connectivity.online, isFalse);
      expect(_barVisible(tester), isTrue);
      expect(find.textContaining('Sem ligação à internet'), findsWidgets);
      final calls = repo.mineCalls;
      await tester.pump(const Duration(milliseconds: 100));
      expect(repo.mineCalls, calls); // offline: não relê sem fim

      repo.failing = false;
      bell.failure = null;
      reachable = true;
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pumpAndSettle();
      expect(connectivity.online, isTrue);
      expect(_barVisible(tester), isFalse);
      expect(repo.mineCalls, greaterThan(calls));
    });

    testWidgets('grupo de pedidos: a faixa fica visível numa queda real', (
      tester,
    ) async {
      final repo = _FailingBatch();
      final connectivity = AppConnectivity(
        probe: () async => false,
        retryEvery: const Duration(milliseconds: 200),
      );
      final bell = _downBell();
      await pumpClient(
        tester,
        notifications: bell,
        requests: FakeRequestsRepository(),
        clientRequests: repo,
        connectivity: connectivity,
        location: '/cliente/envios/b1/vida',
      );
      await tester.pump(const Duration(milliseconds: 100));
      expect(connectivity.online, isFalse);
      expect(_barVisible(tester), isTrue);
      expect(find.textContaining('Sem ligação à internet'), findsWidgets);
    });
  });
}
