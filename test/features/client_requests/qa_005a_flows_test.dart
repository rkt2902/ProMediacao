// QA 005a (tarefa 5): fluxos do Novo pedido e do ecrã por pedido que os
// testes das tarefas 2 e 3 não cobrem: duplo toque e "voltar" durante "A
// pedir…" (nada aparece como feito antes da resposta do servidor), escritório
// que perde o acesso a meio da confirmação, nomes longos com o texto a 1.3, e
// abrir a linha de um escritório no ecrã por pedido (5.2).
//
// Os testes com `skip:` descrevem bugs abertos no 05-qa.md (BUG-n): passam a
// correr quando o dono os corrigir.
import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:promediacao/core/widgets/widgets.dart';
import 'package:promediacao/features/client_requests/presentation/client_new_request_page.dart';
import 'package:promediacao/features/client_requests/presentation/client_request_group_page.dart';
import 'package:promediacao/features/client_requests/presentation/client_request_page.dart';
import 'package:promediacao/features/client_requests/presentation/client_requests_copy.dart';
import 'package:promediacao/features/client_requests/presentation/my_requests_page.dart';
import 'package:promediacao/features/requests/domain/client_request_models.dart';
import 'package:promediacao/features/requests/domain/request_models.dart';

import '../requests/fake_client_requests_repository.dart';
import '../requests/fake_requests_repository.dart';
import 'client_requests_test_helpers.dart';

typedef _Fake = FakeClientRequestsRepository;

const _route = '/cliente/novo-pedido';
const _long = 'Gabinete de Mediação de Seguros Vale do Sousa & Filhos, Lda.';

Future<void> _tap(
  WidgetTester tester,
  String text, {
  bool settle = true,
}) async {
  final f = find.text(text).last;
  await tester.ensureVisible(f);
  await tester.pumpAndSettle();
  await tester.tap(f, warnIfMissed: false);
  if (settle) {
    await tester.pumpAndSettle();
  } else {
    await tester.pump();
  }
}

Future<void> _pump(
  WidgetTester tester,
  _Fake repo, {
  Size size = const Size(390, 844),
  String location = _route,
  FakeRequestsRepository? requests,
}) => pumpClient(
  tester,
  requests: requests ?? FakeRequestsRepository(),
  clientRequests: repo,
  size: size,
  location: location,
);

ClientRequestBatchRow _row(
  String id,
  String office, {
  bool withdrawn = false,
  RequestStage stage = RequestStage.created,
}) => ClientRequestBatchRow(
  batchId: 'b1',
  batchCreatedAt: DateTime.utc(2026, 12, 3, 10, 14),
  note:
      'Comprei uma bicicleta elétrica para ir para o trabalho e adotei um '
      'cão. Gostava de propostas para os dois seguros.',
  requestId: id,
  officeId: 'o-$id',
  officeName: office,
  typeCode: 'vida',
  typeName: 'Vida',
  typeSort: 1,
  stage: stage,
  status: withdrawn
      ? ClientRequestStatus.noAccess
      : ClientRequestStatus.fromStage(stage),
  accessWithdrawn: withdrawn,
  accessWithdrawnAt: withdrawn ? DateTime.utc(2026, 12, 2, 9) : null,
  itemCount: 4,
  requiredCount: 4,
);

void main() {
  group('confirmação: só o servidor dá o pedido como feito', () {
    for (final size in const [Size(390, 844), Size(1280, 800)]) {
      testWidgets(
        '${size.width.toInt()}: duplo toque em "Pedir" faz uma só chamada',
        (tester) async {
          final repo = _Fake()
            ..createGate = Completer<void>()
            // O 1.º envio do fake é 'b1': linhas para o ecrã por pedido.
            ..batches['b1'] = [
              _row('b1-r1', 'Atlântico Mediação'),
              _row('b1-r2', 'Ribeira Seguros'),
            ];
          await _pump(tester, repo, size: size);
          await _tap(tester, 'Ribeira Seguros');
          await _tap(tester, 'Atlântico Mediação');
          await _tap(tester, 'Vida');
          await _tap(tester, 'Pedir a 2 escritórios');
          await _tap(tester, 'Pedir', settle: false);
          // A pedir: o botão fica ocupado; um 2.º toque não chama de novo.
          expect(find.text(NewClientRequestCopy.asking), findsOneWidget);
          final review = tester.widget<SecondaryButton>(
            find.widgetWithText(SecondaryButton, NewClientRequestCopy.review),
          );
          expect(review.onPressed, isNull, reason: '"Rever antes" desativado');
          await tester.tap(
            find.text(NewClientRequestCopy.asking),
            warnIfMissed: false,
          );
          await tester.pump();
          expect(repo.createCalls, hasLength(1));
          // Nada aparece como feito antes da resposta.
          expect(find.byType(ClientRequestGroupPage), findsNothing);
          expect(find.textContaining('Pedido feito'), findsNothing);
          repo.createGate!.complete();
          await tester.pumpAndSettle();
          expect(repo.createCalls, hasLength(1));
          expect(repo.sent, hasLength(1));
          expect(find.byType(ClientRequestGroupPage), findsOneWidget);
          expect(find.textContaining('Pedido feito: Vida'), findsOneWidget);
        },
      );
    }

    testWidgets('"voltar" (Esc e botão do sistema) durante "A pedir…" não '
        'fecha a folha', (tester) async {
      final repo = _Fake(offices: [_Fake.ribeira, _Fake.atlantico])
        ..createGate = Completer<void>();
      await _pump(tester, repo, size: const Size(1280, 800));
      await _tap(tester, 'Ribeira Seguros');
      await _tap(tester, 'Vida');
      await _tap(tester, 'Pedir ao escritório');
      await _tap(tester, 'Pedir', settle: false);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pump();
      await tester.binding.handlePopRoute();
      await tester.pump();
      expect(find.text(NewClientRequestCopy.asking), findsOneWidget);
      expect(find.byType(ClientNewRequestPage), findsOneWidget);
      repo.createGate!.complete();
      await tester.pumpAndSettle();
      // 1 tipo, 1 escritório: vai direto ao ecrã de resposta desse pedido.
      expect(find.byType(ClientRequestPage), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('repetição depois de a resposta se perder: replayed, um só '
        'envio no servidor e "Pedido feito"', (tester) async {
      final repo = _Fake()
        ..loseNextResponse = true
        ..batches['b1'] = [
          _row('b1-r1', 'Atlântico Mediação'),
          _row('b1-r2', 'Ribeira Seguros'),
        ];
      await _pump(tester, repo);
      await _tap(tester, 'Ribeira Seguros');
      await _tap(tester, 'Atlântico Mediação');
      await _tap(tester, 'Vida');
      await _tap(tester, 'Pedir a 2 escritórios');
      await _tap(tester, 'Pedir');
      expect(find.text(NewClientRequestCopy.tryAgain), findsOneWidget);
      expect(repo.sent, hasLength(1), reason: 'o servidor já tinha criado');
      await _tap(tester, NewClientRequestCopy.tryAgain);
      expect(repo.createCalls, hasLength(2));
      expect(
        repo.createCalls[1].idempotencyKey,
        repo.createCalls[0].idempotencyKey,
      );
      expect(repo.sent, hasLength(1));
      expect(find.byType(ClientRequestGroupPage), findsOneWidget);
    });
  });

  group('escritório que perde o acesso a meio da confirmação', () {
    testWidgets('a folha mostra a razão, só "Voltar ao pedido", e a escolha '
        'sem esse escritório', (tester) async {
      final repo = _Fake(
        offices: [
          _Fake.ribeira,
          _Fake.atlantico,
          _Fake.active('o-lima', 'Lima Seguros'),
        ],
      );
      await _pump(tester, repo);
      await _tap(tester, 'Ribeira Seguros');
      await _tap(tester, 'Atlântico Mediação');
      await _tap(tester, 'Vida');
      repo
        ..createFailure = const ClientRequestFailure(
          ClientRequestFailureKind.officeNotAvailable,
          detail: 'o-atlantico',
        )
        ..officeList = [
          _Fake.ribeira,
          _Fake.active('o-lima', 'Lima Seguros'),
          _Fake.withdrawn('o-atlantico', 'Atlântico Mediação'),
        ];
      await _tap(tester, 'Pedir a 2 escritórios');
      await _tap(tester, 'Pedir');
      expect(
        find.text(
          'O escritório Atlântico Mediação já não tem acesso aos seus dados.',
        ),
        findsOneWidget,
      );
      expect(find.text(NewClientRequestCopy.backToRequest), findsOneWidget);
      expect(find.text(NewClientRequestCopy.tryAgain), findsNothing);
      await _tap(tester, NewClientRequestCopy.backToRequest);
      expect(find.text('Pedir ao escritório'), findsOneWidget);
      expect(find.text(NewClientRequestCopy.grantAgain), findsWidgets);
      expect(repo.sent, isEmpty);
    });

    testWidgets(
      'BUG-1: o único escolhido perde o acesso e ficam 2: a folha diz '
      '"a 0 escritórios"',
      (tester) async {
        final repo = _Fake(
          offices: [
            _Fake.ribeira,
            _Fake.atlantico,
            _Fake.active('o-lima', 'Lima Seguros'),
          ],
        );
        await _pump(tester, repo);
        await _tap(tester, 'Atlântico Mediação');
        await _tap(tester, 'Vida');
        repo
          ..createFailure = const ClientRequestFailure(
            ClientRequestFailureKind.officeNotAvailable,
            detail: 'o-atlantico',
          )
          ..officeList = [
            _Fake.ribeira,
            _Fake.active('o-lima', 'Lima Seguros'),
            _Fake.withdrawn('o-atlantico', 'Atlântico Mediação'),
          ];
        await _tap(tester, 'Pedir ao escritório');
        await _tap(tester, 'Pedir');
        expect(find.textContaining('a 0 escritórios'), findsNothing);
        expect(find.textContaining('0 listas'), findsNothing);
        // O que foi pedido continua escrito na folha, com a razão.
        expect(find.textContaining('Atlântico Mediação'), findsWidgets);
      },
      skip: true, // BUG-1 (05-qa.md): a folha relê a escolha ao vivo.
    );

    testWidgets(
      'BUG-2: o escolhido perde o acesso e fica 1: não é escolhido outro '
      'escritório em silêncio',
      (tester) async {
        final repo = _Fake(offices: [_Fake.ribeira, _Fake.atlantico]);
        await _pump(tester, repo);
        await _tap(tester, 'Atlântico Mediação');
        await _tap(tester, 'Vida');
        repo
          ..createFailure = const ClientRequestFailure(
            ClientRequestFailureKind.officeNotAvailable,
            detail: 'o-atlantico',
          )
          ..officeList = [
            _Fake.ribeira,
            _Fake.withdrawn('o-atlantico', 'Atlântico Mediação'),
          ];
        await _tap(tester, 'Pedir ao escritório');
        await _tap(tester, 'Pedir');
        // A folha não pode passar a mostrar a Ribeira como destino.
        expect(
          find.textContaining('ao escritório Ribeira Seguros?'),
          findsNothing,
        );
      },
      skip: true, // BUG-2 (05-qa.md): _applyOffices escolhe o único que resta.
    );
  });

  group('nomes longos e texto a 1.3', () {
    for (final size in const [
      Size(320, 700),
      Size(390, 844),
      Size(768, 1024),
      Size(1280, 800),
    ]) {
      testWidgets('${size.width.toInt()}: Novo pedido e confirmação', (
        tester,
      ) async {
        tester.platformDispatcher.textScaleFactorTestValue = 1.3;
        addTearDown(tester.platformDispatcher.clearAllTestValues);
        final repo = _Fake(
          offices: [
            _Fake.ribeira,
            _Fake.active('o-vale', _long),
            _Fake.withdrawn('o-lima', 'Seguros Lima & Viana (exemplo)'),
            _Fake.pending('o-douro', 'Douro Atlântico Mediação (exemplo)'),
          ],
        );
        await _pump(tester, repo, size: size);
        await _tap(tester, 'Ribeira Seguros');
        await _tap(tester, _long);
        await _tap(tester, 'Vida');
        await _tap(tester, 'Automóvel');
        expect(tester.takeException(), isNull);
        await _tap(tester, 'Pedir a 2 escritórios');
        expect(find.textContaining('a 2 escritórios?'), findsOneWidget);
        // Na confirmação o nome inteiro, sem reticências.
        final name = tester.widget<Text>(find.text(_long).last);
        expect(name.overflow, isNot(TextOverflow.ellipsis));
        expect(name.maxLines, isNull);
        expectNoLayoutErrors(tester);
      });
    }

    for (final e in sizes.entries) {
      testWidgets('${e.key}: ecrã por pedido com retirada a meio (4.3)', (
        tester,
      ) async {
        tester.platformDispatcher.textScaleFactorTestValue = 1.3;
        addTearDown(tester.platformDispatcher.clearAllTestValues);
        final repo = _Fake()
          ..batches['b1'] = [
            _row('r1', 'Ribeira Seguros'),
            _row('r2', _long, withdrawn: true),
          ];
        await _pump(
          tester,
          repo,
          size: e.value,
          location: '/cliente/envios/b1/vida',
        );
        expect(find.text(_long), findsOneWidget);
        // Sem acesso: carimbo e explicação, sem estado nem progresso.
        expect(
          find.text(ClientRequestGroupCopy.withdrawnExplain),
          findsOneWidget,
        );
        expect(find.text('Por responder · 4 itens'), findsOneWidget);
        expect(find.byType(ItemProgress), findsOneWidget);
        expectNoLayoutErrors(tester);
      });
    }
  });

  testWidgets('ecrã por pedido: abrir a linha de um escritório leva ao ecrã '
      'de resposta desse pedido (5.2)', (tester) async {
    final repo = _Fake()
      ..batches['b1'] = [
        _row('r1', 'Ribeira Seguros'),
        _row('r2', 'Atlântico Mediação', stage: RequestStage.documentsSent),
      ];
    await _pump(tester, repo, location: '/cliente/envios/b1/vida');
    await _tap(tester, ClientRequestGroupCopy.respond);
    final page = tester.widget<ClientRequestPage>(
      find.byType(ClientRequestPage),
    );
    expect(page.requestId, 'r1');
  });

  testWidgets('Os meus pedidos a 1.3 em 320: linha agrupada com nome longo', (
    tester,
  ) async {
    tester.platformDispatcher.textScaleFactorTestValue = 1.3;
    addTearDown(tester.platformDispatcher.clearAllTestValues);
    final requests = FakeRequestsRepository();
    final repo = _Fake();
    final created = DateTime.utc(2026, 12, 3, 10, 14);
    requests.mine.addAll([
      for (final (id, office, name) in [
        ('r1', 'o-ribeira', 'Ribeira Seguros'),
        ('r2', 'o-vale', _long),
      ])
        MyRequest(
          id: id,
          typeCode: 'vida',
          typeName: 'Vida',
          officeId: office,
          officeName: name,
          origin: RequestOrigin.cliente,
          stage: RequestStage.created,
          allowPolicyConditions: false,
          createdAt: created,
          documentCount: 3,
          dataCount: 1,
          accessWithdrawn: false,
        ),
    ]);
    for (final id in ['r1', 'r2']) {
      repo.links[id] = MyRequestBatchLink(
        requestId: id,
        batchId: 'b1',
        batchCreatedAt: created,
        typeCode: 'vida',
        groupOfficeCount: 2,
        batchTypeCount: 1,
      );
    }
    await _pump(
      tester,
      repo,
      size: const Size(320, 700),
      location: '/cliente',
      requests: requests,
    );
    expect(find.byType(MyRequestsPage), findsOneWidget);
    expect(find.text(ClientRequestsCopy.viewRequest), findsOneWidget);
    expect(find.text(ClientRequestsCopy.byYou), findsWidgets);
    expectNoLayoutErrors(tester);
  });
}
