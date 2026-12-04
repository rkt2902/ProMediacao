import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:promediacao/app/connectivity.dart';
import 'package:promediacao/features/client_requests/presentation/client_new_request_page.dart';
import 'package:promediacao/features/client_requests/presentation/client_request_group_page.dart';
import 'package:promediacao/features/client_requests/presentation/client_requests_copy.dart';
import 'package:promediacao/features/client_requests/presentation/my_requests_page.dart';
import 'package:promediacao/features/consent/presentation/consent_page.dart';
import 'package:promediacao/features/requests/domain/client_request_models.dart';

import '../consent/consent_test_helpers.dart';
import '../requests/fake_client_requests_repository.dart';
import '../requests/fake_requests_repository.dart';
import 'client_requests_test_helpers.dart';

const _route = '/cliente/novo-pedido';

Future<void> _tap(WidgetTester tester, String text) async {
  final f = find.text(text).first;
  await tester.ensureVisible(f);
  await tester.pumpAndSettle();
  await tester.tap(f, warnIfMissed: false);
  await tester.pumpAndSettle();
}

Future<void> _pump(
  WidgetTester tester, {
  FakeClientRequestsRepository? repo,
  Size size = const Size(390, 844),
  String location = _route,
  AppConnectivity? connectivity,
}) => pumpClient(
  tester,
  requests: FakeRequestsRepository(),
  clientRequests: repo ?? FakeClientRequestsRepository(),
  size: size,
  location: location,
  connectivity: connectivity,
);

void main() {
  group('Novo pedido: tamanhos e texto a 1.3', () {
    for (final e in sizes.entries) {
      testWidgets('populado em ${e.key}', (tester) async {
        tester.platformDispatcher.textScaleFactorTestValue = 1.3;
        addTearDown(tester.platformDispatcher.clearAllTestValues);
        await _pump(tester, size: e.value);
        expect(find.byType(ClientNewRequestPage), findsOneWidget);
        expect(find.text('Novo pedido'), findsOneWidget);
        expect(find.text('Ribeira Seguros'), findsWidgets);
        expect(find.text(NewClientRequestCopy.noAccess), findsOneWidget);
        expect(find.text(NewClientRequestCopy.grantAgain), findsOneWidget);
        expect(find.text('Pedir'), findsOneWidget);
        expect(
          find.text('Escolha o escritório e pelo menos um seguro.'),
          findsOneWidget,
        );
        expectNoLayoutErrors(tester);
      });
    }
  });

  testWidgets(
    'pedir a 2 escritórios: confirma, pede e abre o ecrã por pedido',
    (tester) async {
      final repo = FakeClientRequestsRepository();
      await _pump(tester, repo: repo);
      await _tap(tester, 'Ribeira Seguros');
      await _tap(tester, 'Atlântico Mediação');
      await _tap(tester, 'Vida');
      expect(find.text('Pedir a 2 escritórios'), findsOneWidget);
      await _tap(tester, 'Pedir a 2 escritórios');
      expect(
        find.textContaining('Pedir Vida a 2 escritórios?'),
        findsOneWidget,
      );
      expect(repo.createCalls, isEmpty, reason: 'só confirma depois');
      await _tap(tester, 'Pedir');
      expect(repo.createCalls.single.officeIds, hasLength(2));
      expect(find.byType(ClientRequestGroupPage), findsOneWidget);
    },
  );

  testWidgets('vários tipos a 1 escritório: Os meus pedidos com o aviso', (
    tester,
  ) async {
    final repo = FakeClientRequestsRepository(
      offices: [FakeClientRequestsRepository.ribeira],
    );
    await _pump(tester, repo: repo);
    await _tap(tester, 'Vida');
    await _tap(tester, 'Automóvel');
    await _tap(tester, 'Pedir ao escritório');
    await _tap(tester, 'Pedir');
    expect(find.byType(MyRequestsPage), findsOneWidget);
    expect(find.textContaining('Pedido feito:'), findsOneWidget);
  });

  testWidgets('erro de rede: escolha mantida e a repetição usa a mesma chave', (
    tester,
  ) async {
    final repo =
        FakeClientRequestsRepository(
            offices: [
              FakeClientRequestsRepository.ribeira,
              FakeClientRequestsRepository.atlantico,
            ],
          )
          ..createFailure = const ClientRequestFailure(
            ClientRequestFailureKind.network,
          );
    await _pump(tester, repo: repo);
    await _tap(tester, 'Ribeira Seguros');
    await _tap(tester, 'Vida');
    await _tap(tester, 'Pedir ao escritório');
    await _tap(tester, 'Pedir');
    expect(
      find.textContaining('carregue em «Tentar de novo»: não fica repetido'),
      findsOneWidget,
    );
    expect(find.byType(ClientRequestGroupPage), findsNothing);
    await _tap(tester, 'Tentar de novo');
    expect(repo.createCalls, hasLength(2));
    expect(
      repo.createCalls[0].idempotencyKey,
      repo.createCalls[1].idempotencyKey,
    );
    expect(repo.sent, hasLength(1), reason: 'um só pedido no servidor');
  });

  testWidgets('limite recusado pelo servidor: só "Voltar ao pedido"', (
    tester,
  ) async {
    final repo = FakeClientRequestsRepository(
      offices: [FakeClientRequestsRepository.ribeira],
    )..limitNext = const ClientRequestsLimited(ClientRequestLimit.daily);
    await _pump(tester, repo: repo);
    await _tap(tester, 'Vida');
    await _tap(tester, 'Pedir ao escritório');
    await _tap(tester, 'Pedir');
    expect(
      find.textContaining('Atingiu o limite de pedidos por hoje.'),
      findsWidgets,
    );
    expect(find.text('Voltar ao pedido'), findsOneWidget);
    expect(find.text('Tentar de novo'), findsNothing);
    await _tap(tester, 'Voltar ao pedido');
    expect(find.text('Vida'), findsWidgets);
    expect(find.byType(ClientNewRequestPage), findsOneWidget);
  });

  testWidgets('limite diário já atingido: aviso e botão desativado', (
    tester,
  ) async {
    final repo = FakeClientRequestsRepository(
      quotaValue: const ClientRequestQuota(sends24h: 5),
    );
    await _pump(tester, repo: repo);
    expect(find.text(NewClientRequestCopy.dailyLimit), findsWidgets);
    await _tap(tester, 'Ribeira Seguros');
    await _tap(tester, 'Vida');
    await _tap(tester, 'Pedir ao escritório');
    expect(repo.createCalls, isEmpty);
  });

  testWidgets('sem escritórios com acesso: só o que falta, sem barra', (
    tester,
  ) async {
    final repo = FakeClientRequestsRepository(
      offices: [
        FakeClientRequestsRepository.sintra,
        FakeClientRequestsRepository.porto,
      ],
    );
    await _pump(tester, repo: repo);
    expect(find.text(NewClientRequestCopy.noOfficeTitle), findsOneWidget);
    expect(find.text(NewClientRequestCopy.grantAgain), findsOneWidget);
    expect(find.text(NewClientRequestCopy.answerAccess), findsOneWidget);
    expect(find.text('Pedir'), findsNothing);
  });

  testWidgets('um só escritório: caixa fixa e "Pedir ao escritório"', (
    tester,
  ) async {
    final repo = FakeClientRequestsRepository(
      offices: [FakeClientRequestsRepository.ribeira],
    );
    await _pump(tester, repo: repo);
    expect(find.text('Escritório'), findsOneWidget);
    await _tap(tester, 'Vida');
    expect(find.text('Pedir ao escritório'), findsOneWidget);
    expect(find.text('Responde depois a 1 lista.'), findsOneWidget);
  });

  testWidgets('sem ligação: pode escolher mas não pedir', (tester) async {
    final conn = AppConnectivity();
    await _pump(tester, connectivity: conn);
    conn.reportNetworkFailure();
    await tester.pumpAndSettle();
    expect(find.text(NewClientRequestCopy.offlineBar), findsOneWidget);
    await _tap(tester, 'Ribeira Seguros');
    await _tap(tester, 'Vida');
    expect(
      find.text('Sem ligação. Pode pedir quando a ligação voltar.'),
      findsOneWidget,
    );
  });

  testWidgets('"Dar acesso de novo": regista e volta com o escritório '
      'escolhido', (tester) async {
    final consent = FakeConsentRepository(grants: [activeGrant()]);
    final repo = FakeClientRequestsRepository();
    await pumpClient(
      tester,
      requests: FakeRequestsRepository(),
      clientRequests: repo,
      consent: consent,
      location: _route,
    );
    await _tap(tester, NewClientRequestCopy.grantAgain);
    expect(find.byType(ConsentPage), findsOneWidget);
    expect(find.text('Sintra Seguros'), findsOneWidget);
    expect(
      find.text(
        'Volta a ver o pedido que já tinha com este escritório: '
        'Multirriscos Habitação.',
      ),
      findsOneWidget,
    );
    repo.officeList = [
      FakeClientRequestsRepository.ribeira,
      FakeClientRequestsRepository.atlantico,
      FakeClientRequestsRepository.active('o-sintra', 'Sintra Seguros'),
    ];
    // O separador também diz "Dar acesso": o botão é o último.
    await tester.tap(find.text('Dar acesso').last);
    await tester.pumpAndSettle();
    expect(consent.calls, contains('reaccept:o-sintra'));
    expect(find.byType(ClientNewRequestPage), findsOneWidget);
    expect(
      find.text(NewClientRequestCopy.since(DateTime.utc(2026, 11, 12))),
      findsWidgets,
    );
  });
}
