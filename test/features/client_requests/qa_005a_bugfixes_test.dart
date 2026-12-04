// Correções do QA da 005a (BUG-3, BUG-4, BUG-5 e BUG-6 no Novo pedido): a
// ordem e as contagens de "Os meus pedidos" depois de pedir, o anúncio ao
// voltar de "Dar acesso de novo" e o foco da folha de confirmação.
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:promediacao/features/client_requests/presentation/client_new_request_page.dart';
import 'package:promediacao/features/client_requests/presentation/client_requests_copy.dart';
import 'package:promediacao/features/client_requests/presentation/respond_copy.dart';
import 'package:promediacao/features/requests/domain/client_request_models.dart';
import 'package:promediacao/features/requests/domain/request_models.dart';

import '../consent/consent_test_helpers.dart';
import '../requests/fake_client_requests_repository.dart';
import '../requests/fake_requests_repository.dart';
import 'client_requests_test_helpers.dart';

typedef _Fake = FakeClientRequestsRepository;

Future<void> _tap(WidgetTester tester, String text) async {
  final f = find.text(text).last;
  await tester.ensureVisible(f);
  await tester.pumpAndSettle();
  await tester.tap(f, warnIfMissed: false);
  await tester.pumpAndSettle();
}

/// 2 tipos x 2 escritórios: 4 pedidos em 2 linhas agrupadas.
(FakeRequestsRepository, _Fake) _twoByTwo() {
  final requests = FakeRequestsRepository();
  final repo = _Fake(offices: [_Fake.ribeira, _Fake.atlantico]);
  final created = DateTime.utc(2026, 12, 3, 10, 14);
  for (final (type, name) in [('vida', 'Vida'), ('automovel', 'Automóvel')]) {
    for (final (office, officeName) in [
      ('o-ribeira', 'Ribeira Seguros'),
      ('o-atlantico', 'Atlântico Mediação'),
    ]) {
      final id = '$type-$office';
      requests.mine.add(
        MyRequest(
          id: id,
          typeCode: type,
          typeName: name,
          officeId: office,
          officeName: officeName,
          origin: RequestOrigin.cliente,
          stage: RequestStage.created,
          allowPolicyConditions: false,
          createdAt: created,
          documentCount: 3,
          dataCount: 1,
          accessWithdrawn: false,
        ),
      );
      repo.links[id] = MyRequestBatchLink(
        requestId: id,
        batchId: 'b1',
        batchCreatedAt: created,
        typeCode: type,
        groupOfficeCount: 2,
        batchTypeCount: 2,
      );
    }
  }
  return (requests, repo);
}

Future<void> _makeRequest(WidgetTester tester, Size size) async {
  final (requests, repo) = _twoByTwo();
  await pumpClient(
    tester,
    requests: requests,
    clientRequests: repo,
    size: size,
    location: '/cliente/novo-pedido',
  );
  await _tap(tester, 'Ribeira Seguros');
  await _tap(tester, 'Atlântico Mediação');
  await _tap(tester, 'Vida');
  await _tap(tester, 'Automóvel');
  await _tap(tester, 'Pedir a 2 escritórios');
  await _tap(tester, 'Pedir');
}

void main() {
  group('BUG-3 e BUG-4: Os meus pedidos depois de pedir', () {
    for (final e in sizes.entries) {
      testWidgets('${e.key}: título, "Novo pedido" e um só aviso; contagens '
          'em pedidos', (tester) async {
        await _makeRequest(tester, e.value);
        final title = find.text(ClientRequestsCopy.title);
        final newRequest = find.text(ClientRequestsCopy.newRequest);
        final made = find.textContaining('Pedido feito:');
        expect(title, findsOneWidget);
        expect(made, findsOneWidget);
        // Ordem vertical: título, "Novo pedido", aviso.
        final yTitle = tester.getTopLeft(title).dy;
        final yButton = tester.getTopLeft(newRequest).dy;
        final yMade = tester.getTopLeft(made).dy;
        expect(yTitle, lessThan(yButton));
        expect(yButton, lessThan(yMade));
        // O "à espera da sua resposta" não aparece ao lado do "Pedido feito".
        expect(find.textContaining('à espera da sua resposta'), findsNothing);
        expect(find.text(RespondCopy.waitingDetail), findsNothing);
        // "Por responder 4": 4 pedidos, não 2 linhas.
        final header = find.text(RespondCopy.groupToAnswer);
        expect(header, findsOneWidget);
        expect(find.text('4'), findsOneWidget);
        expect(find.text('2'), findsNothing);
        expectNoLayoutErrors(tester);
      });
    }

    testWidgets('sem "Pedido feito": o aviso "à espera" conta pedidos', (
      tester,
    ) async {
      final (requests, repo) = _twoByTwo();
      await pumpClient(tester, requests: requests, clientRequests: repo);
      expect(find.text(RespondCopy.waitingTitle(4)), findsOneWidget);
      expect(find.text(RespondCopy.waitingTitle(2)), findsNothing);
    });
  });

  group('BUG-5: voltar de "Dar acesso de novo"', () {
    testWidgets('anuncia o escritório escolhido', (tester) async {
      final announced = <String>[];
      tester.binding.defaultBinaryMessenger
          .setMockDecodedMessageHandler<dynamic>(SystemChannels.accessibility, (
            message,
          ) async {
            final m = message as Map?;
            final data = m?['data'] as Map?;
            final text = data?['message'];
            if (text is String) announced.add(text);
            return null;
          });
      addTearDown(
        () => tester.binding.defaultBinaryMessenger
            .setMockDecodedMessageHandler<dynamic>(
              SystemChannels.accessibility,
              null,
            ),
      );
      final consent = FakeConsentRepository(grants: [activeGrant()]);
      final repo = _Fake();
      await pumpClient(
        tester,
        requests: FakeRequestsRepository(),
        clientRequests: repo,
        consent: consent,
        location: '/cliente/novo-pedido',
      );
      await _tap(tester, NewClientRequestCopy.grantAgain);
      repo.officeList = [
        _Fake.ribeira,
        _Fake.atlantico,
        _Fake.active('o-sintra', 'Sintra Seguros'),
      ];
      await tester.tap(find.text('Dar acesso').last);
      await tester.pumpAndSettle();
      expect(find.byType(ClientNewRequestPage), findsOneWidget);
      expect(
        announced,
        contains(NewClientRequestCopy.accessAgainAnnounce('Sintra Seguros')),
      );
    });

    testWidgets('com 3 escritórios escolhidos, explica porque não ficou '
        'escolhido', (tester) async {
      final consent = FakeConsentRepository(grants: [activeGrant()]);
      final repo = _Fake(
        offices: [
          _Fake.ribeira,
          _Fake.atlantico,
          _Fake.active('o-lima', 'Lima Seguros'),
          _Fake.withdrawn('o-sintra', 'Sintra Seguros'),
        ],
      );
      await pumpClient(
        tester,
        requests: FakeRequestsRepository(),
        clientRequests: repo,
        consent: consent,
        location: '/cliente/novo-pedido',
      );
      await _tap(tester, 'Ribeira Seguros');
      await _tap(tester, 'Atlântico Mediação');
      await _tap(tester, 'Lima Seguros');
      await _tap(tester, NewClientRequestCopy.grantAgain);
      repo.officeList = [
        _Fake.ribeira,
        _Fake.atlantico,
        _Fake.active('o-lima', 'Lima Seguros'),
        _Fake.active('o-sintra', 'Sintra Seguros'),
      ];
      await tester.tap(find.text('Dar acesso').last);
      await tester.pumpAndSettle();
      expect(
        find.text(
          NewClientRequestCopy.accessAgainNotChosen('Sintra Seguros', 3),
        ),
        findsOneWidget,
      );
      expect(find.text('Pedir a 4 escritórios'), findsNothing);
    });
  });

  group('BUG-6: foco da confirmação do Novo pedido', () {
    testWidgets('abre no título e "Rever antes" devolve o foco a "Pedir"', (
      tester,
    ) async {
      final repo = _Fake();
      await pumpClient(
        tester,
        requests: FakeRequestsRepository(),
        clientRequests: repo,
        location: '/cliente/novo-pedido',
      );
      await _tap(tester, 'Ribeira Seguros');
      await _tap(tester, 'Vida');
      final ask = find.text('Pedir ao escritório');
      await tester.ensureVisible(ask);
      await tester.pumpAndSettle();
      // Teclado ou leitor de ecrã: o foco está no botão que abre a folha.
      Focus.of(tester.element(ask)).requestFocus();
      await tester.pump();
      final originNode = FocusManager.instance.primaryFocus!;
      await tester.tap(ask, warnIfMissed: false);
      await tester.pumpAndSettle();
      final focused = FocusManager.instance.primaryFocus!;
      expect(
        find.descendant(
          of: find.byWidget(focused.context!.widget),
          matching: find.textContaining('Pedir Vida'),
        ),
        findsOneWidget,
        reason: 'o foco inicial é o título',
      );
      await tester.tap(find.text(NewClientRequestCopy.review));
      await tester.pumpAndSettle();
      expect(find.text(NewClientRequestCopy.confirmAsk), findsNothing);
      expect(
        FocusManager.instance.primaryFocus,
        originNode,
        reason: 'o foco volta ao botão de origem',
      );
    });
  });
}
