// AppConnectivity: "voltou" marcado (BUG-5 da 008, R7). Um pedido que só
// ele falha por rede não pode, com o sino a responder, provocar releituras
// sem fim; uma queda real continua a ficar "sem ligação".
import 'package:flutter_test/flutter_test.dart';
import 'package:promediacao/app/connectivity.dart';
import 'package:promediacao/features/notifications/application/notifications_controller.dart';
import 'package:promediacao/features/requests/application/my_public_requests_controller.dart';
import 'package:promediacao/features/requests/domain/public_request_models.dart';

import '../features/notifications/fake_notifications_repository.dart';
import '../features/requests/fake_public_requests_repository.dart';

const _network = PublicRequestFailure(PublicRequestFailureKind.network);

/// "Os meus pedidos públicos" falha por rede enquanto [failing] (a falsa
/// pára às [cap] chamadas, para um ciclo não prender o teste).
class _FailingMine extends FakePublicRequestsRepository {
  bool failing = true;
  int mineCalls = 0;
  static const cap = 300;

  @override
  Future<MyPublicRequestsPage> mine({int limit = 25, int offset = 0}) async {
    mineCalls++;
    if (failing && mineCalls <= cap) throw _network;
    return super.mine(limit: limit, offset: offset);
  }
}

/// O contador do sino responde, mas só depois de a lista falhar (a ordem
/// que fecha o ciclo).
class _SlowCount extends FakeNotificationsRepository {
  @override
  Future<int> unreadCount() async {
    await Future<void>.delayed(Duration.zero);
    return super.unreadCount();
  }
}

class _H {
  _H({Future<bool> Function()? probe}) {
    connectivity = AppConnectivity(
      probe: probe,
      retryEvery: const Duration(milliseconds: 10),
    );
    bell = NotificationsController(_SlowCount(), connectivity);
    mine = MyPublicRequestsController(repo, connectivity);
    addTearDown(() {
      mine.dispose();
      bell.dispose();
      connectivity.dispose();
    });
  }

  late final AppConnectivity connectivity;
  late final NotificationsController bell;
  late final MyPublicRequestsController mine;
  final repo = _FailingMine();

  /// Entrar no ecrã: o sino lê o contador e a secção lê a lista; a lista
  /// falha por rede ("sem rede") e o contador responde ("voltou").
  Future<void> enter() async {
    final count = bell.refreshCount();
    await mine.start();
    await count;
    await pumpEventQueue(times: 50);
  }
}

void main() {
  group('"voltou" marcado (BUG-5, R7)', () {
    test('sem probe: a lista que falha por rede e o sino que responde não '
        'entram num ciclo de releituras', () async {
      final h = _H();
      await h.enter();
      expect(h.repo.mineCalls, lessThan(5));
      expect(h.mine.load, RequestsLoad.error);
    });

    test('com o servidor a responder (probe ok): fica com ligação, uma só '
        'releitura e o erro da secção com "Tentar de novo"', () async {
      var probes = 0;
      final h = _H(
        probe: () async {
          probes++;
          return true;
        },
      );
      await h.enter();
      expect(h.repo.mineCalls, lessThan(5));
      expect(h.connectivity.online, isTrue);
      expect(h.mine.load, RequestsLoad.error);
      expect(probes, lessThan(3));
      // Sem novas mudanças, nada relê sozinho.
      final calls = h.repo.mineCalls;
      await Future<void>.delayed(const Duration(milliseconds: 60));
      expect(h.repo.mineCalls, calls);
    });

    test('queda real logo a seguir ao "voltou" (probe falha): fica "sem '
        'ligação" e o teste periódico relê quando volta', () async {
      var reachable = true;
      final h = _H(probe: () async => reachable);
      final count = h.bell.refreshCount();
      await h.mine.start(); // falha: "sem rede"
      expect(h.connectivity.online, isFalse);
      reachable = false; // a rede cai de vez antes de o sino responder
      await count;
      await pumpEventQueue(times: 50);
      expect(h.connectivity.online, isFalse); // a faixa fica à vista
      // A rede volta: o teste periódico declara "voltou" e a secção relê.
      h.repo.failing = false;
      reachable = true;
      await Future<void>.delayed(const Duration(milliseconds: 40));
      await pumpEventQueue();
      expect(h.connectivity.online, isTrue);
      expect(h.mine.load, RequestsLoad.ready);
    });

    test('releitura provocada pelo "voltou" que falha com a rede em baixo: '
        'confirma pelo probe e fica "sem ligação"', () async {
      var reachable = true;
      final h = _H(probe: () async => reachable);
      await h.mine.start(); // falha: "sem rede", secção em erro
      expect(h.connectivity.online, isFalse);
      reachable = false;
      h.connectivity.reportReachable(); // "voltou" (um pedido respondeu)
      await pumpEventQueue(times: 50);
      expect(h.repo.mineCalls, 2); // releu uma vez
      expect(h.connectivity.online, isFalse);
    });

    test('R8: probe diz "sem servidor" mas o sino responde: sem ciclo de '
        '"voltou" e releituras; um pedido fora do "voltou" ou o probe '
        'recuperam logo', () async {
      var reachable = false;
      var probes = 0;
      final h = _H(
        probe: () async {
          probes++;
          return reachable;
        },
      );
      await h.enter();
      expect(h.repo.mineCalls, lessThan(5));
      expect(probes, lessThan(5));
      expect(h.connectivity.online, isFalse);
      // Entrar noutro ecrã: o sino lê fora do "voltou" e declara "voltou"
      // logo (a primeira recuperação não espera); uma só releitura.
      final before = h.repo.mineCalls;
      await h.bell.refreshCount();
      await pumpEventQueue(times: 50);
      expect(h.repo.mineCalls - before, lessThan(3));
      // O servidor volta de facto: o teste periódico recupera e a secção relê.
      h.repo.failing = false;
      reachable = true;
      await Future<void>.delayed(const Duration(milliseconds: 40));
      await pumpEventQueue();
      expect(h.connectivity.online, isTrue);
      expect(h.mine.load, RequestsLoad.ready);
    });

    test('"Tentar de novo" (fora do "voltou") que falha por rede declara '
        '"sem ligação" logo', () async {
      final h = _H(probe: () async => true);
      await h.enter();
      expect(h.connectivity.online, isTrue);
      await h.mine.reload(); // toque em "Tentar de novo"
      expect(h.connectivity.online, isFalse);
    });

    test('teste periódico: volta sozinho quando o servidor responde', () async {
      var reachable = false;
      final h = _H(probe: () async => reachable);
      h.connectivity.reportNetworkFailure();
      await Future<void>.delayed(const Duration(milliseconds: 30));
      expect(h.connectivity.online, isFalse);
      reachable = true;
      await Future<void>.delayed(const Duration(milliseconds: 30));
      expect(h.connectivity.online, isTrue);
    });
  });
}
