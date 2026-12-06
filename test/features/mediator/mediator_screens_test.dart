import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';
import 'package:promediacao/app/app.dart';
import 'package:promediacao/app/app_scope.dart';
import 'package:promediacao/app/route_builders.dart';
import 'package:promediacao/app/routes.dart';
import 'package:promediacao/app/connectivity.dart';
import 'package:promediacao/core/design/app_theme.dart';
import 'package:promediacao/core/design/tokens.dart';
import 'package:promediacao/core/widgets/widgets.dart';
import 'package:promediacao/features/auth/data/password_prompt_store.dart';
import 'package:promediacao/features/auth/domain/auth_models.dart';
import 'package:promediacao/features/mediator/domain/mediator_models.dart';
import 'package:promediacao/features/mediator/domain/mediator_repository.dart';
import 'package:promediacao/features/mediator/presentation/clients_list.dart';
import 'package:promediacao/features/mediator/presentation/mediator_home_page.dart';

import '../auth/auth_test_helpers.dart';
import '../notifications/fake_notifications_repository.dart';
import '../requests/fake_public_requests_repository.dart';
import 'application/fake_review_repositories.dart';
import '../requests/fake_requests_repository.dart';
import 'package:promediacao/features/requests/domain/request_models.dart';
import 'package:promediacao/features/mediator/presentation/request_parts.dart';
import '../requests/fake_offers_repository.dart';

/// Repositório de teste: tudo controlável, sem rede.
class FakeMediatorRepository implements MediatorRepository {
  FakeMediatorRepository(this.clock, [List<OfficeClient>? items])
    : items = items ?? [];

  final DateTime Function() clock;
  final List<OfficeClient> items;
  Completer<void>? gate;
  MediatorFailure? listFailure;
  MediatorFailure? createFailure;
  MediatorFailure? resendFailure;
  ResendDelivery resendDelivery = ResendDelivery.sent;

  /// `null` simula a RPC em falta (fallback sem total).
  bool countWorks = false;

  @override
  Future<int?> countClients() async => countWorks ? items.length : null;
  final List<({String name, String email})> created = [];
  final List<String> resent = [];
  final List<({int limit, int offset})> listCalls = [];

  @override
  Future<List<OfficeClient>> listClients({
    required int limit,
    required int offset,
  }) async {
    listCalls.add((limit: limit, offset: offset));
    if (gate != null) await gate!.future;
    if (listFailure != null) throw listFailure!;
    final sorted = [...items]
      ..sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
    return sorted.skip(offset).take(limit).toList();
  }

  @override
  Future<void> createClient({
    required String fullName,
    required String email,
  }) async {
    if (createFailure != null) throw createFailure!;
    created.add((name: fullName, email: email));
    items.add(
      OfficeClient(
        grantId: 'g-new-${created.length}',
        clientId: 'c-new-${created.length}',
        fullName: fullName,
        email: email,
        status: ClientStatus.pendente,
        updatedAt: clock(),
      ),
    );
  }

  @override
  Future<ResendDelivery> resendRequest(String grantId) async {
    if (resendFailure != null) throw resendFailure!;
    resent.add(grantId);
    final i = items.indexWhere((c) => c.grantId == grantId);
    final c = items[i];
    items[i] = OfficeClient(
      grantId: c.grantId,
      clientId: c.clientId,
      fullName: c.fullName,
      email: c.email,
      status: c.status,
      updatedAt: clock(),
    );
    return resendDelivery;
  }
}

OfficeClient client(
  String id,
  String name,
  String email,
  ClientStatus status,
  DateTime at, {
  String? clientId,
}) => OfficeClient(
  grantId: id,
  clientId: clientId ?? 'c-$id',
  fullName: name,
  email: email,
  status: status,
  updatedAt: at,
);

/// Fixtures do 03-design.md.
List<OfficeClient> fixtures() => [
  client(
    'g1',
    'João Pedro Albuquerque de Vasconcelos Sampaio',
    'joao.pedro.albuquerque.vasconcelos@correio-exemplo.pt',
    ClientStatus.pendente,
    DateTime(2026, 11, 26, 15, 4),
  ),
  client(
    'g2',
    'Construções Teixeira & Irmão, Unipessoal Lda.',
    'geral@construcoes-teixeira-exemplo.pt',
    ClientStatus.pendente,
    DateTime(2026, 11, 25, 15, 4),
  ),
  client(
    'g3',
    'Rita Fonseca (exemplo)',
    'rita.fonseca@exemplo.pt',
    ClientStatus.recusado,
    DateTime(2026, 11, 20, 9, 12),
  ),
  client(
    'g4',
    'Maria do Carmo Figueiredo',
    'maria.figueiredo@exemplo.pt',
    ClientStatus.ativo,
    DateTime(2026, 11, 12, 10, 4),
    clientId: 'c-maria',
  ),
];

final _mediator = AppSession(
  userId: 'u-med',
  role: AppRole.mediador,
  email: 'ana@ribeira.pt',
  fullName: 'Ana Martins',
  createdAt: DateTime.utc(2026, 11, 3),
  method: SignInMethod.password,
  officeName: 'Ribeira Seguros',
  officeJoinedAt: DateTime.utc(2026, 11, 3),
);

class Harness {
  Harness(this.repo, this.connectivity, this.clock);
  final FakeMediatorRepository repo;
  final AppConnectivity connectivity;
  DateTime Function() clock;
}

Future<Harness> pumpMediator(
  WidgetTester tester,
  FakeMediatorRepository repo, {
  Size size = const Size(1280, 800),
  double textScale = 1.0,
  DateTime Function()? clock,
  bool settle = true,
  FakeRequestsRepository? requests,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final auth = FakeAuthRepository(session: _mediator);
  final connectivity = AppConnectivity(probe: auth.isReachable);
  final services = AppServices(
    auth: auth,
    prompts: MemoryPasswordPromptStore(),
    connectivity: connectivity,
    requests: requests ?? FakeRequestsRepository(),
    notifications: FakeNotificationsRepository(),
    mediatorProfile: FakeMediatorProfileRepository(),
    insurerRules: FakeInsurerRulesRepository(),
    officePublicRequests: FakePublicRequestsRepository(),
    officeOffers: FakeOffersRepository(),
  );
  await services.session.start();
  await tester.pumpWidget(
    AppScope(
      services: services,
      child: MaterialApp(
        theme: AppTheme.light(),
        debugShowCheckedModeBanner: false,
        builder: (context, c) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.linear(textScale)),
          child: c!,
        ),
        home: MediatorHomePage(repository: repo, now: clock),
      ),
    ),
  );
  if (settle) await tester.pumpAndSettle();
  addTearDown(() async {
    await tester.pumpWidget(const SizedBox.shrink());
    services.dispose();
  });
  return Harness(repo, connectivity, clock ?? DateTime.now);
}

void main() {
  late DateTime now;
  DateTime clock() => now;

  setUp(() => now = DateTime(2026, 11, 26, 15, 4, 10));

  FakeMediatorRepository repoWith([List<OfficeClient>? items]) =>
      FakeMediatorRepository(clock, items ?? fixtures());

  group('lista nos três tamanhos', () {
    for (final e in {
      ...testSizes,
      'telemóvel estreito': const Size(320, 640),
    }.entries) {
      testWidgets('populado, sem overflow, ${e.key}', (tester) async {
        await pumpMediator(tester, repoWith(), size: e.value, clock: clock);
        expect(tester.takeException(), isNull);
        expect(find.text('Clientes'), findsOneWidget);
        expect(
          find.text('4 clientes · 2 pendentes · 1 recusado'),
          findsOneWidget,
        );
        expect(find.text('Maria do Carmo Figueiredo'), findsOneWidget);
        expect(find.text('ATIVO'), findsOneWidget);
        expect(find.text('PENDENTE'), findsNWidgets(2));
        expect(find.text('RECUSADO'), findsOneWidget);
        // Só os pendentes têm "Reenviar pedido".
        expect(find.text('Reenviar pedido'), findsNWidgets(2));
        expect(find.text('Desde 12 nov 2026'), findsOneWidget);
        expect(find.text('Enviado a 26 nov 2026, 15:04'), findsOneWidget);
        expect(find.text('Recusado a 20 nov 2026, 09:12'), findsOneWidget);
        // Colofão do mediador (no fim do scroll).
        await tester.drag(
          find.byType(CustomScrollView).first,
          const Offset(0, -3000),
        );
        await tester.pumpAndSettle();
        expect(
          find.textContaining(
            'Ana Martins, Ribeira Seguros',
            findRichText: true,
          ),
          findsOneWidget,
        );
        // Sem scroll horizontal.
        expect(tester.getSize(find.byType(PageFrame)).width, e.value.width);
      });
    }

    testWidgets('desktop: tabela de 4 colunas com cabeçalhos', (tester) async {
      await pumpMediator(tester, repoWith(), clock: clock);
      for (final h in ['Cliente', 'Estado', 'Pedidos']) {
        expect(find.text(h), findsOneWidget);
      }
      // "Novo pedido" (principal) na linha do título, à direita, com "Criar
      // cliente" (secundário) à esquerda dele.
      final title = tester.getTopLeft(find.text('Clientes')).dy;
      final button = tester.getRect(
        find.widgetWithText(PrimaryButton, 'Novo pedido'),
      );
      final secondary = tester.getRect(
        find.widgetWithText(SecondaryButton, 'Criar cliente'),
      );
      expect(secondary.right, lessThan(button.left));
      expect(button.top - title, lessThan(60));
      expect(button.height, AppSize.alvoMinimo);
    });

    testWidgets('tablet: 3 colunas (Estado e data juntos, sem coluna Data)', (
      tester,
    ) async {
      await pumpMediator(
        tester,
        repoWith(),
        size: const Size(768, 1024),
        clock: clock,
      );
      expect(find.text('Estado e pedidos'), findsOneWidget);
      expect(find.text('Data'), findsNothing);
      final stamp = tester.getRect(find.text('ATIVO'));
      final date = tester.getRect(find.text('Desde 12 nov 2026'));
      expect(date.top, greaterThan(stamp.bottom - 1));
    });

    testWidgets(
      'telemóvel: empilhado, sem cabeçalhos, botão a toda a largura',
      (tester) async {
        await pumpMediator(
          tester,
          repoWith(),
          size: const Size(390, 844),
          clock: clock,
        );
        expect(find.text('Cliente'), findsNothing);
        expect(find.text('Estado'), findsNothing);
        final button = tester.getRect(
          find.widgetWithText(PrimaryButton, 'Novo pedido'),
        );
        expect(button.height, AppSize.alvoPrincipal);
        expect(button.width, 390 - 2 * AppSpace.s16);
        final secondary = tester.getRect(
          find.widgetWithText(SecondaryButton, 'Criar cliente'),
        );
        expect(secondary.top, greaterThan(button.bottom));
        expect(secondary.width, 390 - 2 * AppSpace.s16);
      },
    );

    test('regra dos 240: desce um nível quando a coluna Cliente é curta', () {
      ClientsLayout l(double w, Breakpoint b, [double s = 1]) =>
          chooseClientsLayout(width: w, breakpoint: b, textScale: s);
      expect(l(1040, Breakpoint.largo), ClientsLayout.table4);
      expect(l(1040, Breakpoint.largo, 1.3), ClientsLayout.table3);
      expect(l(880, Breakpoint.largo), ClientsLayout.table3);
      expect(l(900, Breakpoint.largo, 1.3), ClientsLayout.table3);
      expect(l(704, Breakpoint.medio), ClientsLayout.table3);
      expect(l(576, Breakpoint.medio), ClientsLayout.stacked);
      expect(l(704, Breakpoint.medio, 1.3), ClientsLayout.stacked);
      expect(l(358, Breakpoint.compacto), ClientsLayout.stacked);
    });

    testWidgets('escala de texto 1.3 no tablet não parte o layout', (
      tester,
    ) async {
      await pumpMediator(
        tester,
        repoWith(),
        size: const Size(768, 1024),
        textScale: 1.3,
        clock: clock,
      );
      expect(tester.takeException(), isNull);
      expect(find.text('Reenviar pedido'), findsNWidgets(2));
    });
  });

  group('estados', () {
    testWidgets('vazio: só o botão do estado vazio', (tester) async {
      await pumpMediator(tester, repoWith([]), clock: clock);
      expect(find.text('Ainda não tem clientes'), findsOneWidget);
      expect(find.textContaining('Ribeira Seguros.'), findsOneWidget);
      expect(
        find.widgetWithText(PrimaryButton, 'Criar cliente'),
        findsOneWidget,
      );
    });

    testWidgets('a carregar: skeleton com título e botão visíveis', (
      tester,
    ) async {
      final repo = repoWith()..gate = Completer<void>();
      await pumpMediator(tester, repo, clock: clock, settle: false);
      await tester.pump(const Duration(milliseconds: 50));
      expect(find.byType(SkeletonRows), findsOneWidget);
      expect(find.text('Clientes'), findsOneWidget);
      expect(find.text('Criar cliente'), findsOneWidget);
      repo.gate!.complete();
      await tester.pumpAndSettle();
      expect(find.byType(SkeletonRows), findsNothing);
      expect(find.text('Maria do Carmo Figueiredo'), findsOneWidget);
    });

    testWidgets('erro: mensagem sem texto técnico e Tentar de novo', (
      tester,
    ) async {
      final repo = repoWith()
        ..listFailure = const MediatorFailure(MediatorFailureKind.unknown);
      await pumpMediator(tester, repo, clock: clock);
      expect(
        find.text('Não foi possível carregar os clientes. Tente de novo.'),
        findsOneWidget,
      );
      repo.listFailure = null;
      await tester.tap(find.text('Tentar de novo'));
      await tester.pumpAndSettle();
      expect(find.text('Maria do Carmo Figueiredo'), findsOneWidget);
    });

    testWidgets('offline: faixa e ações bloqueadas com a razão escrita', (
      tester,
    ) async {
      final h = await pumpMediator(tester, repoWith(), clock: clock);
      h.connectivity.reportNetworkFailure();
      await tester.pumpAndSettle();
      expect(find.textContaining('Sem ligação à internet'), findsOneWidget);
      expect(
        find.text('Precisa de ligação.'),
        findsNWidgets(4),
      ); // novo pedido + criar cliente + 2 reenvios
      expect(find.text('Precisa de ligação para criar.'), findsOneWidget);
      await tester.tap(find.text('Criar cliente'), warnIfMissed: false);
      await tester.pumpAndSettle();
      expect(find.text('Nome completo'), findsNothing);
    });

    testWidgets('paginação: 25 por página e "Mostrar mais 25"', (tester) async {
      final many = [
        for (var i = 0; i < 30; i++)
          client(
            'x$i',
            'Cliente $i',
            'c$i@exemplo.pt',
            ClientStatus.ativo,
            DateTime(2026, 10, 1).add(Duration(hours: i)),
          ),
      ];
      final repo = repoWith(many);
      await pumpMediator(
        tester,
        repo,
        size: const Size(1280, 4000),
        clock: clock,
      );
      expect(find.text('Mostrar mais 25'), findsOneWidget);
      expect(find.textContaining('Cliente '), findsNWidgets(25));
      await tester.tap(find.text('Mostrar mais 25'));
      await tester.pumpAndSettle();
      expect(find.text('Mostrar mais 25'), findsNothing);
      expect(repo.listCalls.last.offset, 25);
    });
  });

  group('total de clientes (office_client_count)', () {
    List<OfficeClient> many() => [
      for (var i = 0; i < 30; i++)
        client(
          'x$i',
          'Cliente $i',
          'c$i@exemplo.pt',
          ClientStatus.ativo,
          DateTime(2026, 10, 1).add(Duration(hours: i)),
        ),
    ];

    testWidgets('com a RPC: mostra o total do escritório', (tester) async {
      final repo = repoWith(many())..countWorks = true;
      await pumpMediator(tester, repo, clock: clock);
      expect(find.text('30 clientes · a mostrar 25'), findsOneWidget);
      expect(find.textContaining('A mostrar 25'), findsNothing);
    });

    testWidgets('sem a RPC: fallback silencioso, sem erro', (tester) async {
      final repo = repoWith(many());
      await pumpMediator(tester, repo, clock: clock);
      expect(find.text('A mostrar 25 clientes'), findsOneWidget);
      expect(find.textContaining('Não foi possível'), findsNothing);
    });
  });

  group('coluna Pedidos e Novo pedido (002)', () {
    FakeRequestsRepository requestsRepo() {
      final r = FakeRequestsRepository()
        ..openRequestCount = 6
        ..summary = {
          'c-maria': ClientRequestsSummary(
            clientId: 'c-maria',
            openCount: 3,
            totalCount: 3,
            maxOpenStage: RequestStage.created,
          ),
        };
      return r;
    }

    List<OfficeClient> withPaulo() => [
      ...fixtures(),
      client(
        'g5',
        'Paulo Santos (exemplo)',
        'paulo.santos@exemplo.pt',
        ClientStatus.ativo,
        DateTime(2026, 11, 10, 9, 0),
      ),
    ];

    for (final e in testSizes.entries) {
      testWidgets('estado dos pedidos, ${e.key}', (tester) async {
        await pumpMediator(
          tester,
          repoWith(withPaulo()),
          size: e.value,
          clock: clock,
          requests: requestsRepo(),
        );
        expect(tester.takeException(), isNull);
        expect(
          find.text(
            '5 clientes · 2 pendentes · 1 recusado · 6 pedidos em curso',
          ),
          findsOneWidget,
        );
        expect(
          find.textContaining('em curso', findRichText: true),
          findsWidgets,
        );
        expect(find.text('Criado'), findsOneWidget);
        expect(find.byType(StageTrack), findsOneWidget);
        expect(find.text('Sem pedidos'), findsOneWidget);
        // "Novo pedido": cabeçalho (principal) + uma ação por cliente ativo.
        expect(find.text('Novo pedido'), findsNWidgets(3));
        expect(find.text('Criar cliente'), findsOneWidget);
      });
    }

    testWidgets('nomes ativos são ligação; pendentes e recusados não', (
      tester,
    ) async {
      await pumpMediator(
        tester,
        repoWith(withPaulo()),
        clock: clock,
        requests: requestsRepo(),
      );
      expect(find.byType(NameLink), findsNWidgets(2));
    });

    testWidgets('sem resumo (falha): não diz "Sem pedidos"', (tester) async {
      final r = requestsRepo()
        ..failNext = const RequestFailure(RequestFailureKind.unknown);
      await pumpMediator(
        tester,
        repoWith(withPaulo()),
        clock: clock,
        requests: r,
      );
      expect(find.text('Sem pedidos'), findsNothing);
      expect(find.text('Maria do Carmo Figueiredo'), findsOneWidget);
    });

    testWidgets('a lista inteira continua sem clientes: só "Criar cliente"', (
      tester,
    ) async {
      await pumpMediator(tester, repoWith([]), clock: clock);
      expect(find.text('Novo pedido'), findsNothing);
      expect(find.text('Criar cliente'), findsOneWidget);
    });
  });

  group('reenviar pedido (bloqueio de 60 s)', () {
    for (final e in testSizes.entries) {
      testWidgets('bloqueia 60 s com a razão escrita, ${e.key}', (
        tester,
      ) async {
        final repo = repoWith();
        await pumpMediator(tester, repo, size: e.value, clock: clock);
        // O pedido g2 (25 nov) pode ser reenviado.
        await tester.ensureVisible(find.text('Reenviar pedido').last);
        await tester.pumpAndSettle();
        await tester.tap(find.text('Reenviar pedido').last);
        await tester.pumpAndSettle();
        expect(repo.resent, ['g2']);
        // O resultado vive na própria linha (não num aviso da página).
        expect(find.text('Pedido reenviado às 15:04'), findsOneWidget);
        expect(find.byType(InlineNotice), findsNothing);
        // 15:04:10 + 60 s = 15:05:10, mostra o minuto seguinte.
        expect(find.text('Pode reenviar às 15:06'), findsOneWidget);
        expect(find.text('Reenviar pedido'), findsNWidgets(2));
        expect(tester.takeException(), isNull);

        // O outro continua ativo; este está desativado.
        repo.resent.clear();
        await tester.tap(
          find.text('Pode reenviar às 15:06'),
          warnIfMissed: false,
        );
        await tester.pumpAndSettle();
        expect(repo.resent, isEmpty);

        // Passados 61 s volta a estar ativo.
        now = now.add(const Duration(seconds: 61));
        await tester.pump(const Duration(seconds: 61));
        await tester.pumpAndSettle();
        expect(find.textContaining('Pode reenviar às'), findsNothing);
        await tester.ensureVisible(find.text('Reenviar pedido').first);
        await tester.pumpAndSettle();
        await tester.tap(find.text('Reenviar pedido').first);
        await tester.pumpAndSettle();
        expect(repo.resent, hasLength(1));
      });
    }

    testWidgets('too_soon do servidor mostra o bloqueio sem erro', (
      tester,
    ) async {
      final repo = repoWith()
        ..resendFailure = const MediatorFailure(
          MediatorFailureKind.tooSoon,
          retryAfterSeconds: 30,
        );
      await pumpMediator(tester, repo, clock: clock);
      await tester.tap(find.text('Reenviar pedido').last);
      await tester.pumpAndSettle();
      expect(find.text('Pode reenviar às 15:05'), findsNWidgets(2));
      expect(find.textContaining('Não foi possível'), findsNothing);
    });

    testWidgets('pedido enviado há menos de 60 s já nasce bloqueado', (
      tester,
    ) async {
      final repo = repoWith([
        client(
          'g9',
          'Luís Almeida',
          'luis@exemplo.pt',
          ClientStatus.pendente,
          DateTime(2026, 11, 26, 15, 4, 0),
        ),
      ]);
      await pumpMediator(tester, repo, clock: clock);
      expect(find.text('Pode reenviar às 15:05'), findsOneWidget);
    });

    testWidgets('QA bug 5: nada enviado (delivered none) diz que o pedido está '
        'na app do cliente e bloqueia 60 s', (tester) async {
      final repo = repoWith()..resendDelivery = ResendDelivery.none;
      await pumpMediator(tester, repo, clock: clock);
      await tester.tap(find.text('Reenviar pedido').last);
      await tester.pumpAndSettle();
      expect(repo.resent, ['g2']);
      expect(find.textContaining('Pedido reenviado'), findsNothing);
      expect(find.text('Está à espera na app do cliente'), findsOneWidget);
      expect(find.text('Pode reenviar às 15:06'), findsOneWidget);
    });

    test('QA bug 5: só delivered "none" conta como nada enviado', () {
      expect(
        ResendDelivery.fromResponse({'ok': true, 'delivered': 'none'}),
        ResendDelivery.none,
      );
      expect(
        ResendDelivery.fromResponse({'ok': true, 'delivered': 'link'}),
        ResendDelivery.sent,
      );
      expect(ResendDelivery.fromResponse({'ok': true}), ResendDelivery.sent);
      expect(ResendDelivery.fromResponse(null), ResendDelivery.sent);
    });

    testWidgets('falha de envio mostra erro sem texto técnico', (tester) async {
      final repo = repoWith()
        ..resendFailure = const MediatorFailure(MediatorFailureKind.sendFailed);
      await pumpMediator(tester, repo, clock: clock);
      await tester.tap(find.text('Reenviar pedido').last);
      await tester.pumpAndSettle();
      // Erro na linha, com ícone e "Tentar de novo"; sem aviso no topo.
      expect(
        find.text(
          'Não reenviado: o email não seguiu. Tente de novo daqui a pouco.',
        ),
        findsOneWidget,
      );
      expect(find.byIcon(Icons.error_outline), findsOneWidget);
      expect(find.text('Tentar de novo'), findsOneWidget);
      expect(find.byType(InlineNotice), findsNothing);

      // "Tentar de novo" repete o reenvio e limpa o erro.
      repo.resendFailure = null;
      await tester.ensureVisible(find.text('Tentar de novo'));
      await tester.tap(find.text('Tentar de novo'));
      await tester.pumpAndSettle();
      expect(find.text('Tentar de novo'), findsNothing);
      expect(find.text('Pedido reenviado às 15:04'), findsOneWidget);
    });

    testWidgets('erro de rede: na linha, com Tentar de novo', (tester) async {
      final repo = repoWith()
        ..resendFailure = const MediatorFailure(MediatorFailureKind.network);
      await pumpMediator(tester, repo, clock: clock);
      await tester.tap(find.text('Reenviar pedido').last);
      await tester.pumpAndSettle();
      expect(
        find.text('Não reenviado: a ligação falhou. Tente de novo.'),
        findsOneWidget,
      );
      expect(find.text('Tentar de novo'), findsOneWidget);
    });
  });

  group('criar cliente', () {
    testWidgets('desktop: folha lateral de 440, valida, envia e fecha', (
      tester,
    ) async {
      final repo = repoWith();
      await pumpMediator(tester, repo, clock: clock);
      await tester.tap(find.text('Criar cliente'));
      await tester.pumpAndSettle();
      expect(find.text('Nome completo'), findsOneWidget);
      final sheet = tester.getRect(
        find
            .ancestor(
              of: find.text('Nome completo'),
              matching: find.byType(DecoratedBox),
            )
            .first,
      );
      expect(sheet.width, lessThanOrEqualTo(AppSize.folhaLateral));
      expect(tester.getTopRight(find.byType(PageFrame)).dx, 1280);

      await tester.tap(find.text('Criar e enviar pedido'));
      await tester.pumpAndSettle();
      expect(find.text('Escreva o nome do cliente.'), findsOneWidget);

      await tester.enterText(find.byType(EditableText).first, '  Maria Teste ');
      await tester.enterText(find.byType(EditableText).last, 'sem-arroba');
      await tester.tap(find.text('Criar e enviar pedido'));
      await tester.pumpAndSettle();
      expect(
        find.text('Escreva um email completo, por exemplo nome@exemplo.pt.'),
        findsOneWidget,
      );
      expect(repo.created, isEmpty);

      await tester.enterText(
        find.byType(EditableText).last,
        'maria.teste@exemplo.pt',
      );
      await tester.testTextInput.receiveAction(
        TextInputAction.done,
      ); // Enter submete
      await tester.pumpAndSettle();
      expect(repo.created.single, (
        name: 'Maria Teste',
        email: 'maria.teste@exemplo.pt',
      ));
      expect(find.text('Nome completo'), findsNothing);
      expect(
        find.text(
          'Pedido enviado a maria.teste@exemplo.pt. O acesso fica pendente até o cliente aceitar.',
        ),
        findsOneWidget,
      );
      expect(find.text('Maria Teste'), findsOneWidget);
    });

    testWidgets('Esc fecha a folha sem criar nada', (tester) async {
      final repo = repoWith();
      await pumpMediator(tester, repo, clock: clock);
      await tester.tap(find.text('Criar cliente'));
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(find.text('Nome completo'), findsNothing);
      expect(repo.created, isEmpty);
    });

    testWidgets('tablet: folha lateral também', (tester) async {
      await pumpMediator(
        tester,
        repoWith(),
        size: const Size(768, 1024),
        clock: clock,
      );
      await tester.tap(find.text('Criar cliente'));
      await tester.pumpAndSettle();
      expect(find.text('Criar e enviar pedido'), findsOneWidget);
      expect(
        find.text('Clientes'),
        findsOneWidget,
      ); // a lista fica por trás do véu
    });

    testWidgets('telemóvel: ecrã inteiro com botões no fluxo e "voltar"', (
      tester,
    ) async {
      final repo = repoWith();
      await pumpMediator(
        tester,
        repo,
        size: const Size(390, 844),
        clock: clock,
      );
      await tester.tap(find.text('Criar cliente'));
      await tester.pumpAndSettle();
      expect(find.text('Nome completo'), findsOneWidget);
      expect(find.text('Cancelar'), findsOneWidget);
      // Sem colofão no ecrã inteiro.
      expect(find.byType(Colophon), findsNothing);
      final submit = tester.getRect(
        find.widgetWithText(PrimaryButton, 'Criar e enviar pedido'),
      );
      expect(submit.width, 390 - 2 * AppSpace.s16);
      expect(submit.height, AppSize.alvoPrincipal);
      await tester.tap(find.text('Cancelar'));
      await tester.pumpAndSettle();
      expect(find.text('Nome completo'), findsNothing);
      expect(find.text('Clientes'), findsOneWidget);
    });

    testWidgets('QA bug 11: telemóvel abre "Criar cliente" numa rota do '
        'GoRouter e o "voltar" fecha-o', (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final repo = repoWith();
      final services = AppServices(
        auth: FakeAuthRepository(session: _mediator),
        prompts: MemoryPasswordPromptStore(),
        requests: FakeRequestsRepository(),
        notifications: FakeNotificationsRepository(),
        mediatorProfile: FakeMediatorProfileRepository(),
        insurerRules: FakeInsurerRulesRepository(),
        officePublicRequests: FakePublicRequestsRepository(),
        officeOffers: FakeOffersRepository(),
      );
      await tester.pumpWidget(
        ProMediacaoApp(
          services: services,
          initialLocation: AppRoutes.mediator,
          builders: RouteBuilders(
            mediatorHome: (c) => MediatorHomePage(repository: repo, now: clock),
          ),
        ),
      );
      await tester.pumpAndSettle();
      addTearDown(() => tester.pumpWidget(const SizedBox.shrink()));
      GoRouter router() =>
          GoRouter.of(tester.element(find.byType(Navigator).first));
      // Com `push`, o URL mostrado fica o de Clientes; a entrada nova no
      // histórico é a última correspondência do router.
      String location() =>
          router().routerDelegate.currentConfiguration.last.matchedLocation;

      await tester.tap(find.text('Criar cliente'));
      await tester.pumpAndSettle();
      expect(find.text('Nome completo'), findsOneWidget);
      // Entrada própria no histórico do router: o "voltar" do navegador
      // volta a Clientes em vez de sair do ecrã.
      expect(location(), AppRoutes.mediatorNewClient);

      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('Nome completo'), findsNothing);
      expect(location(), AppRoutes.mediator);
      expect(find.text('Clientes'), findsOneWidget);

      // Aberta diretamente (sem a lista por trás), volta a Clientes.
      router().go(AppRoutes.mediatorNewClient);
      await tester.pumpAndSettle();
      expect(location(), AppRoutes.mediator);
      expect(find.text('Nome completo'), findsNothing);
    });

    testWidgets('email que já é cliente: erro no campo, sem texto técnico', (
      tester,
    ) async {
      final repo = repoWith()
        ..createFailure = const MediatorFailure(
          MediatorFailureKind.alreadyClient,
        );
      await pumpMediator(tester, repo, clock: clock);
      await tester.tap(find.text('Criar cliente'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(EditableText).first, 'Maria');
      await tester.enterText(
        find.byType(EditableText).last,
        'maria@exemplo.pt',
      );
      await tester.tap(find.text('Criar e enviar pedido'));
      await tester.pumpAndSettle();
      expect(
        find.text('Este email já é cliente deste escritório.'),
        findsOneWidget,
      );
      expect(
        find.text('Nome completo'),
        findsOneWidget,
      ); // a folha continua aberta
    });

    testWidgets('pedido criado mas email não seguiu: aviso e a linha existe', (
      tester,
    ) async {
      final repo = repoWith()..createFailure = null;
      await pumpMediator(tester, repo, clock: clock);
      // Simula send_failed depois de criar: o fake cria e lança.
      final failing = _CreateThenSendFail(repo);
      await tester.pumpWidget(const SizedBox.shrink());
      await pumpMediator(tester, failing, clock: clock);
      await tester.tap(find.text('Criar cliente'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(EditableText).first, 'Rui Novo');
      await tester.enterText(find.byType(EditableText).last, 'rui@exemplo.pt');
      await tester.tap(find.text('Criar e enviar pedido'));
      await tester.pumpAndSettle();
      expect(
        find.text(
          'O cliente foi criado, mas o pedido não seguiu. Tente Reenviar pedido daqui a pouco.',
        ),
        findsOneWidget,
      );
      expect(find.text('Rui Novo'), findsOneWidget);
    });

    testWidgets('sem ligação a meio: erro de ligação e texto preservado', (
      tester,
    ) async {
      final repo = repoWith()
        ..createFailure = const MediatorFailure(MediatorFailureKind.network);
      await pumpMediator(tester, repo, clock: clock);
      await tester.tap(find.text('Criar cliente'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(EditableText).first, 'Maria');
      await tester.enterText(
        find.byType(EditableText).last,
        'maria@exemplo.pt',
      );
      await tester.tap(find.text('Criar e enviar pedido'));
      await tester.pumpAndSettle();
      expect(
        find.text(
          'Não foi possível ligar. Verifique a ligação e tente de novo.',
        ),
        findsOneWidget,
      );
      expect(find.text('Maria'), findsOneWidget);
    });
  });
}

class _CreateThenSendFail extends FakeMediatorRepository {
  _CreateThenSendFail(FakeMediatorRepository base)
    : super(base.clock, [...base.items]);

  @override
  Future<void> createClient({
    required String fullName,
    required String email,
  }) async {
    await super.createClient(fullName: fullName, email: email);
    throw const MediatorFailure(MediatorFailureKind.sendFailed);
  }
}
