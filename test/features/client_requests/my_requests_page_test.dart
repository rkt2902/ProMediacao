import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:promediacao/app/connectivity.dart';
import 'package:promediacao/core/widgets/widgets.dart';
import 'package:promediacao/features/client_requests/presentation/client_request_page.dart';
import 'package:promediacao/features/client_requests/presentation/client_requests_copy.dart';
import 'package:promediacao/features/client_requests/presentation/respond_copy.dart';
import 'package:promediacao/features/consent/domain/consent_models.dart';
import 'package:promediacao/features/consent/presentation/client_home_page.dart';
import 'package:promediacao/features/consent/presentation/consent_copy.dart';
import 'package:promediacao/features/requests/domain/request_models.dart';
import 'package:promediacao/features/requests/domain/response_models.dart';
import 'package:promediacao/features/notifications/domain/notification_models.dart';

import '../consent/consent_test_helpers.dart';
import '../notifications/fake_notifications_repository.dart';
import '../requests/fake_requests_repository.dart';
import '../requests/fake_responses_repository.dart';
import 'client_requests_test_helpers.dart';

FakeRequestsRepository _populated() {
  final repo = FakeRequestsRepository();
  repo.mine.addAll([
    myRequest('r-1'),
    myRequest('r-2'),
    myRequest('r-3', withdrawn: true),
  ]);
  repo.details['r-1'] = detail();
  return repo;
}

void main() {
  group('Os meus pedidos: tamanhos', () {
    for (final e in sizes.entries) {
      testWidgets('populado em ${e.key}', (tester) async {
        await pumpClient(
          tester,
          requests: _populated(),
          notifications: FakeNotificationsRepository([
            notification('n1'),
            notification('n2'),
          ]),
          size: e.value,
        );
        expect(find.text('Os meus dados'), findsOneWidget);
        expect(find.text(ClientRequestsCopy.title), findsOneWidget);
        expect(find.text(RespondCopy.waitingTitle(2)), findsOneWidget);
        expect(find.text(RespondCopy.waitingDetail), findsOneWidget);
        expect(find.text(RespondCopy.groupToAnswer), findsOneWidget);
        expect(find.text(ClientRequestsCopy.groupWithdrawn), findsOneWidget);
        expect(find.text(ClientRequestsCopy.withdrawnHelp), findsOneWidget);
        expect(find.text('Etapa 1 de 4: Pedido criado'), findsNothing);
        expect(find.text('Pedido a 27 nov 2026'), findsNWidgets(3));
        expect(find.text('ACESSO RETIRADO'), findsOneWidget);
        expect(find.text('4 documentos e 2 dados pedidos'), findsOneWidget);
        expect(find.text('Responder'), findsNWidgets(2));
        expect(find.text('Ver o pedido'), findsOneWidget);
        expect(find.text('Do escritório Ribeira Seguros'), findsNWidgets(2));
        expect(find.text('2'), findsNWidgets(2)); // sino e contagem da secção
        await tester.ensureVisible(find.text(ClientRequestsCopy.viewSharing));
        await tester.pumpAndSettle();
        expect(
          find.text('Partilha os seus dados com 1 escritório.'),
          findsOneWidget,
        );
        expectNoLayoutErrors(tester);
      });
    }

    testWidgets('compacto: "Ver o pedido" a toda a largura; largo: à direita', (
      tester,
    ) async {
      await pumpClient(
        tester,
        requests: _populated(),
        size: const Size(390, 844),
      );
      final compact = tester.getRect(
        find.widgetWithText(SecondaryButton, 'Responder').first,
      );
      expect(compact.width, greaterThan(300));
      await tester.pumpWidget(const SizedBox.shrink());

      await pumpClient(tester, requests: _populated());
      final wide = tester.getRect(
        find.widgetWithText(SecondaryButton, 'Responder').first,
      );
      expect(wide.width, lessThan(260));
    });

    testWidgets('texto ampliado a 1.3 em 390 não rebenta', (tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = 1.3;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await pumpClient(
        tester,
        requests: _populated(),
        size: const Size(390, 844),
      );
      expect(tester.takeException(), isNull);
    });
  });

  group('Os meus pedidos: estados', () {
    testWidgets('vazio', (tester) async {
      await pumpClient(tester, requests: FakeRequestsRepository());
      expect(find.text(ClientRequestsCopy.emptyTitle), findsOneWidget);
      expect(find.text(ClientRequestsCopy.emptyHelp), findsOneWidget);
      expect(find.text(RespondCopy.waitingDetail), findsNothing);
      // Sem contador quando nada está por ler.
      expect(find.text(ClientRequestsCopy.viewSharing), findsOneWidget);
    });

    testWidgets('a carregar: esqueleto e passagem já visível', (tester) async {
      final repo = _populated()..gate = Completer<void>();
      await pumpClient(tester, requests: repo, settle: false);
      expect(find.byType(SkeletonRows), findsOneWidget);
      expect(find.text(ClientRequestsCopy.title), findsOneWidget);
      repo.gate!.complete();
      await tester.pumpAndSettle();
      expect(find.byType(SkeletonRows), findsNothing);
      expect(find.text('Responder'), findsNWidgets(2));
      expect(find.text('Ver o pedido'), findsOneWidget);
    });

    testWidgets('erro: mensagem e Tentar de novo', (tester) async {
      final repo = _populated()
        ..failNext = const RequestFailure(RequestFailureKind.unknown);
      await pumpClient(tester, requests: repo);
      expect(find.text(ClientRequestsCopy.loadFailed), findsOneWidget);
      await tester.tap(find.text(ClientRequestsCopy.retry));
      await tester.pumpAndSettle();
      expect(find.text(ClientRequestsCopy.loadFailed), findsNothing);
      expect(find.text('Responder'), findsNWidgets(2));
      expect(find.text('Ver o pedido'), findsOneWidget);
    });

    testWidgets('offline: faixa e a lista fica', (tester) async {
      final connectivity = AppConnectivity();
      await pumpClient(
        tester,
        requests: _populated(),
        connectivity: connectivity,
      );
      connectivity.reportNetworkFailure();
      await tester.pump();
      expect(find.textContaining('Sem ligação à internet'), findsOneWidget);
      expect(find.text('Responder'), findsNWidgets(2));
      expect(find.text('Ver o pedido'), findsOneWidget);
    });

    testWidgets('pedido de acesso pendente fica acima de tudo', (tester) async {
      await pumpClient(
        tester,
        requests: _populated(),
        consent: FakeConsentRepository(grants: [pendingGrant(), activeGrant()]),
      );
      expect(find.text(ConsentCopy.pendingTitle), findsOneWidget);
      expect(
        tester.getTopLeft(find.text(ConsentCopy.pendingTitle)).dy,
        lessThan(tester.getTopLeft(find.text(ClientRequestsCopy.title)).dy),
      );
    });

    testWidgets('sem a lista de consentimentos: sem bloco nem frase', (
      tester,
    ) async {
      final consent = FakeConsentRepository(grants: [pendingGrant()])
        ..listFailure = const ConsentFailure(ConsentFailureKind.unknown);
      await pumpClient(tester, requests: _populated(), consent: consent);
      expect(find.text(ConsentCopy.pendingTitle), findsNothing);
      expect(find.textContaining('Partilha os seus dados'), findsNothing);
      expect(find.text(ClientRequestsCopy.viewSharing), findsOneWidget);
    });

    testWidgets('Mostrar mais quando há mais de 25', (tester) async {
      final repo = FakeRequestsRepository();
      for (var i = 0; i < 30; i++) {
        repo.mine.add(myRequest('r-$i'));
      }
      await pumpClient(tester, requests: repo);
      await tester.ensureVisible(find.text(ClientRequestsCopy.showMore));
      await tester.pumpAndSettle();
      await tester.tap(find.text(ClientRequestsCopy.showMore));
      await tester.pumpAndSettle();
      expect(find.text(ClientRequestsCopy.showMore), findsNothing);
    });
  });

  group('Os meus pedidos: navegação', () {
    testWidgets('Ver o pedido abre o detalhe', (tester) async {
      await pumpClient(tester, requests: _populated());
      await tester.tap(find.text('Responder').first);
      await tester.pumpAndSettle();
      expect(find.byType(ClientRequestPage), findsOneWidget);
      expect(find.text('Pedido do escritório Ribeira Seguros'), findsOneWidget);
    });

    testWidgets('Ver com quem partilho abre o ecrã da 001, com regresso', (
      tester,
    ) async {
      await pumpClient(tester, requests: _populated());
      await tester.ensureVisible(find.text(ClientRequestsCopy.viewSharing));
      await tester.pumpAndSettle();
      await tester.tap(find.text(ClientRequestsCopy.viewSharing));
      await tester.pumpAndSettle();
      expect(find.byType(ClientHomePage), findsOneWidget);
      expect(find.text('Os meus pedidos'), findsOneWidget); // regresso
      await tester.tap(find.text('Os meus pedidos'));
      await tester.pumpAndSettle();
      expect(find.text(RespondCopy.waitingTitle(2)), findsOneWidget);
    });

    testWidgets('em Com quem partilho há sino', (tester) async {
      await pumpClient(
        tester,
        requests: _populated(),
        notifications: FakeNotificationsRepository([notification('n1')]),
        location: '/cliente/partilhas',
      );
      expect(find.byType(ClientHomePage), findsOneWidget);
      expect(find.byType(NotificationBell), findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(NotificationBell),
          matching: find.text('1'),
        ),
        findsOneWidget,
      );
    });
  });

  testWidgets('contador 9+ no sino', (tester) async {
    await pumpClient(
      tester,
      requests: _populated(),
      notifications: FakeNotificationsRepository([
        for (var i = 0; i < 12; i++) notification('n$i'),
      ]),
    );
    expect(find.text('9+'), findsOneWidget);
    expect(AppNotification.kindRequestCreated, isNotEmpty);
  });

  group('Os meus pedidos: progresso (003)', () {
    RequestProgress progress(
      String id, {
      int answered = 3,
      RequestStage stage = RequestStage.created,
    }) => RequestProgress(
      requestId: id,
      stage: stage,
      documentsSentAt: stage == RequestStage.created
          ? null
          : DateTime.utc(2026, 11, 28, 18, 20),
      itemCount: 6,
      requiredCount: 6,
      answeredCount: answered,
      covered: false,
    );

    for (final e in sizes.entries) {
      testWidgets('por responder com "3 de 6" em ${e.key}', (tester) async {
        await pumpClient(
          tester,
          requests: _populated(),
          responses: FakeResponsesRepository(progressRow: progress('r-1')),
          size: e.value,
        );
        expect(find.text('3 de 6 itens respondidos'), findsOneWidget);
        expect(find.text(RespondCopy.keepGoing), findsOneWidget);
        expect(find.byType(ItemProgress), findsOneWidget);
        expectNoLayoutErrors(tester);
      });
    }

    testWidgets('nada respondido: "Ainda não respondeu" e Responder', (
      tester,
    ) async {
      await pumpClient(
        tester,
        requests: _populated(),
        responses: FakeResponsesRepository(
          progressRow: progress('r-1', answered: 0),
        ),
      );
      expect(find.text('Ainda não respondeu · 6 itens'), findsOneWidget);
      expect(find.text(RespondCopy.respond), findsNWidgets(2));
    });

    testWidgets('enviado: etapa 2, "Enviado a" e Ver o pedido', (tester) async {
      final repo = FakeRequestsRepository()
        ..mine.add(
          MyRequest(
            id: 'r-1',
            typeCode: 'vida',
            typeName: 'Vida',
            officeId: 'o',
            officeName: 'Ribeira Seguros',
            stage: RequestStage.documentsSent,
            origin: RequestOrigin.mediador,
            allowPolicyConditions: false,
            createdAt: DateTime.utc(2026, 11, 27, 10, 14),
            documentCount: 4,
            dataCount: 2,
            accessWithdrawn: false,
          ),
        );
      await pumpClient(
        tester,
        requests: repo,
        responses: FakeResponsesRepository(
          progressRow: progress('r-1', stage: RequestStage.documentsSent),
        ),
      );
      expect(find.text(RespondCopy.groupSent), findsOneWidget);
      expect(find.text('Etapa 2 de 4: Documentos enviados'), findsOneWidget);
      expect(find.textContaining('Enviado a 28 nov 2026'), findsOneWidget);
      expect(find.text('Ver o pedido'), findsOneWidget);
      expect(find.text(RespondCopy.groupToAnswer), findsNothing);
    });
  });
}
