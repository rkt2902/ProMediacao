// QA 008 (Q1): estados da spec que os testes da F1/F2 não cobrem: offline,
// 30 seguros, conteúdo longo, folha lateral em tablet/desktop, toque duplo
// em "Guardar" no ecrã, e o atalho "Já tenho este seguro" nos ecrãs da 005a
// (etapa 4) e da 006b (escolha confirmada).
import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:promediacao/app/app.dart';
import 'package:promediacao/app/app_scope.dart';
import 'package:promediacao/app/connectivity.dart';
import 'package:promediacao/app/routes.dart';
import 'package:promediacao/core/widgets/widgets.dart';
import 'package:promediacao/features/auth/data/password_prompt_store.dart';
import 'package:promediacao/features/auth/domain/auth_models.dart';
import 'package:promediacao/features/insurances/domain/insurance_models.dart';
import 'package:promediacao/features/insurances/presentation/insurance_row.dart';
import 'package:promediacao/features/insurances/presentation/insurance_sheet.dart';
import 'package:promediacao/features/insurances/presentation/insurance_shortcut.dart';
import 'package:promediacao/features/insurances/presentation/insurances_copy.dart';
import 'package:promediacao/features/requests/domain/offer_models.dart';
import 'package:promediacao/features/requests/domain/public_request_models.dart';
import 'package:promediacao/features/requests/domain/request_models.dart';

import '../../auth/auth_test_helpers.dart';
import '../../client_requests/client_requests_test_helpers.dart';
import '../../notifications/fake_notifications_repository.dart';
import '../../requests/fake_client_requests_repository.dart';
import '../../requests/fake_offers_repository.dart';
import '../../requests/fake_public_requests_repository.dart';
import '../../requests/fake_requests_repository.dart' hide myRequest;
import '../application/fake_insurances_repository.dart';

const _phone = Size(390, 844);
const _small = Size(320, 640);
const _tablet = Size(768, 1024);
const _desktop = Size(1280, 800);

Future<({GoRouter router, AppConnectivity connectivity})> _pump(
  WidgetTester tester,
  String location,
  FakeInsurancesRepository repo, {
  Size size = _phone,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final connectivity = AppConnectivity();
  await tester.pumpWidget(
    ProMediacaoApp(
      services: AppServices(
        auth: FakeAuthRepository(
          session: const AppSession(
            userId: 'u-cliente',
            role: AppRole.cliente,
            email: 'cliente@exemplo.pt',
            method: SignInMethod.password,
          ),
        ),
        prompts: MemoryPasswordPromptStore(),
        connectivity: connectivity,
        notifications: FakeNotificationsRepository(),
        requests: FakeRequestsRepository(),
        publicRequests: FakePublicRequestsRepository(),
        clientRequests: FakeClientRequestsRepository(),
        insurancesRepo: repo,
      ),
      initialLocation: location,
    ),
  );
  await tester.pumpAndSettle();
  addTearDown(() => tester.pumpWidget(const SizedBox.shrink()));
  return (
    router: GoRouter.of(tester.element(find.byType(Navigator).first)),
    connectivity: connectivity,
  );
}

String _loc(GoRouter r) => r.routerDelegate.currentConfiguration.uri.toString();

PrimaryButton _button(WidgetTester t, String label) =>
    t.widget<PrimaryButton>(find.widgetWithText(PrimaryButton, label).first);

Finder _anyButton(String label) => find.byWidgetPredicate(
  (w) =>
      (w is PrimaryButton && w.label == label) ||
      (w is SecondaryButton && w.label == label),
);

/// O botão (primário ou secundário) com [label] está desativado.
bool _disabled(WidgetTester t, String label) {
  final w = t.widget(_anyButton(label).first);
  return switch (w) {
    PrimaryButton(:final onPressed) => onPressed == null,
    SecondaryButton(:final onPressed) => onPressed == null,
    _ => false,
  };
}

/// A lista falha [failures] vezes com [kind] (a falsa pára aí, para um
/// eventual ciclo de releituras não prender o teste).
class _FailingList extends FakeInsurancesRepository {
  _FailingList(this.kind, {required this.failures});

  final InsuranceFailureKind kind;
  final int failures;
  int listCalls = 0;

  @override
  Future<List<ClientInsurance>> list() async {
    listCalls++;
    if (listCalls <= failures) throw InsuranceFailure(kind);
    return super.list();
  }
}

void _seed(FakeInsurancesRepository repo, int n) {
  for (var k = 0; k < n; k++) {
    repo.sample(
      id: 's$k',
      typeCode: k.isEven ? 'automovel' : 'pets',
      renewal: repo.today.add(Duration(days: 5 + k * 7)),
    );
  }
}

void main() {
  group('Offline (spec, "Estados")', () {
    testWidgets('lista: mostra o último estado e "Adicionar seguro" fica '
        'desativado com "Sem ligação"', (tester) async {
      final repo = FakeInsurancesRepository();
      _seed(repo, 3);
      final app = await _pump(tester, AppRoutes.clientInsurances, repo);
      expect(find.byType(InsuranceRow), findsNWidgets(3));

      app.connectivity.reportNetworkFailure();
      await tester.pumpAndSettle();
      expect(find.byType(InsuranceRow), findsNWidgets(3));
      expect(_button(tester, InsurancesCopy.add).onPressed, isNull);
      expect(find.text(InsurancesCopy.offlineAdd), findsWidgets);
    });

    testWidgets('detalhe: "Editar" e "Apagar" desativados com "Sem ligação"', (
      tester,
    ) async {
      final repo = FakeInsurancesRepository();
      _seed(repo, 1);
      final app = await _pump(tester, AppRoutes.clientInsurance('s0'), repo);
      app.connectivity.reportNetworkFailure();
      await tester.pumpAndSettle();
      expect(_disabled(tester, InsurancesCopy.editAction), isTrue);
      expect(_disabled(tester, InsurancesCopy.deleteAction), isTrue);
      expect(find.text(InsurancesCopy.offlineChange), findsWidgets);
      expect(repo.calls, isNot(contains('delete')));
    });

    testWidgets('formulário: "Guardar" desativado com "Sem ligação" e nada é '
        'enviado (sem fila)', (tester) async {
      final repo = FakeInsurancesRepository();
      final app = await _pump(tester, AppRoutes.clientNewInsurance, repo);
      app.connectivity.reportNetworkFailure();
      await tester.pumpAndSettle();
      expect(_button(tester, InsurancesCopy.save).onPressed, isNull);
      expect(find.text(InsurancesCopy.offlineSave), findsWidgets);
      expect(repo.createKeys, isEmpty);
    });

    testWidgets('falha a ler sem nada lido: erro na página com "Tentar de '
        'novo", que volta a ler', (tester) async {
      final repo = _FailingList(InsuranceFailureKind.unknown, failures: 1);
      _seed(repo, 2);
      await _pump(tester, AppRoutes.clientInsurances, repo);
      expect(find.text(InsurancesCopy.readError), findsOneWidget);
      expect(find.byType(InsuranceRow), findsNothing);
      await tester.tap(find.text(InsurancesCopy.retry));
      await tester.pumpAndSettle();
      expect(find.byType(InsuranceRow), findsNWidgets(2));
    });

    // BUG-5 (05-qa.md): se só a lista falha por rede (tempo esgotado, ou
    // qualquer exceção que caia no "network" do mapError) e o sino responde,
    // o sino declara a rede de volta, a lista volta a ler, falha, declara sem
    // rede... sem fim. Medido: 300 leituras e 598 mudanças de ligação num só
    // frame (a falsa só pára às 300).
    testWidgets(
      'BUG-5: falha de rede só na lista não gera releituras sem fim',
      (tester) async {
        final repo = _FailingList(InsuranceFailureKind.network, failures: 300);
        await _pump(tester, AppRoutes.clientInsurances, repo);
        expect(repo.listCalls, lessThan(5));
      },
    );
  });

  group('30 seguros (1.4 e conteúdo longo)', () {
    for (final size in [_small, _phone, _desktop]) {
      testWidgets('${size.width.toInt()}: lista rolável até ao 30.º, '
          '"Adicionar seguro" desativado com a frase do limite', (
        tester,
      ) async {
        final repo = FakeInsurancesRepository();
        _seed(repo, 30);
        await _pump(tester, AppRoutes.clientInsurances, repo, size: size);
        expect(_button(tester, InsurancesCopy.add).onPressed, isNull);
        expect(find.text(InsurancesCopy.limit), findsWidgets);
        await tester.scrollUntilVisible(
          find.byKey(const ValueKey('seguro-s29')),
          300,
          scrollable: find.byType(Scrollable).first,
        );
        expect(find.byKey(const ValueKey('seguro-s29')), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('"Outra" com 60 caracteres e nota de 200: 1 linha com '
        'reticências no cartão, inteiros no detalhe', (tester) async {
      final repo = FakeInsurancesRepository();
      final name = 'Mútua de Seguros dos Pescadores e Armadores do Norte, CRL';
      final longName = (name + ' ' * 60).substring(0, 60);
      final note = 'Apólice n.º 123. ' * 12;
      repo.sample(
        id: 'longo',
        typeCode: 'vida',
        insurer: otherInsurerCode,
        insurerOther: longName.trim(),
        renewal: repo.today.add(const Duration(days: 40)),
        note: note.substring(0, 200).trim(),
      );
      final app = await _pump(
        tester,
        AppRoutes.clientInsurances,
        repo,
        size: _small,
      );
      final rowText = tester.widget<Text>(
        find.descendant(
          of: find.byType(InsuranceRow),
          matching: find.text(longName.trim()),
        ),
      );
      expect(rowText.maxLines, 1);
      expect(rowText.overflow, TextOverflow.ellipsis);
      expect(tester.takeException(), isNull);

      app.router.go(AppRoutes.clientInsurance('longo'));
      await tester.pumpAndSettle();
      final full = tester.widgetList<Text>(find.text(longName.trim()));
      expect(full.any((t) => t.maxLines == null), isTrue);
      expect(tester.takeException(), isNull);
    });
  });

  group('Tamanhos: folha lateral em tablet e desktop', () {
    for (final (size, sheet) in [
      (_phone, false),
      (_tablet, true),
      (_desktop, true),
    ]) {
      final w = size.width.toInt();
      testWidgets(
        '$w: detalhe ${sheet ? 'em folha sobre a lista' : 'em '
                  'ecrã inteiro'}',
        (tester) async {
          final repo = FakeInsurancesRepository();
          _seed(repo, 3);
          await _pump(
            tester,
            AppRoutes.clientInsurance('s1'),
            repo,
            size: size,
          );
          expect(
            find.byType(InsuranceSheet),
            sheet ? findsOneWidget : findsNothing,
          );
          // A lista fica por baixo só com a folha.
          expect(
            find.byType(InsuranceRow),
            sheet ? findsNWidgets(3) : findsNothing,
          );
          expect(find.text(InsurancesCopy.editAction), findsWidgets);
          expect(tester.takeException(), isNull);
        },
      );

      testWidgets(
        '$w: formulário novo ${sheet ? 'em folha' : 'em ecrã '
                  'inteiro'}',
        (tester) async {
          final repo = FakeInsurancesRepository();
          _seed(repo, 2);
          await _pump(tester, AppRoutes.clientNewInsurance, repo, size: size);
          expect(
            find.byType(InsuranceSheet),
            sheet ? findsOneWidget : findsNothing,
          );
          expect(find.text(InsurancesCopy.dateNote), findsWidgets); // 1.3
          expect(tester.takeException(), isNull);
        },
      );
    }

    testWidgets('desktop: fechar a folha volta à lista (/cliente/seguros)', (
      tester,
    ) async {
      final repo = FakeInsurancesRepository();
      _seed(repo, 2);
      final app = await _pump(
        tester,
        AppRoutes.clientInsurance('s0'),
        repo,
        size: _desktop,
      );
      await tester.tap(find.text(InsurancesCopy.close).first);
      await tester.pumpAndSettle();
      expect(_loc(app.router), AppRoutes.clientInsurances);
      expect(find.byType(InsuranceSheet), findsNothing);
    });
  });

  group('Guardar (1.4) no ecrã', () {
    testWidgets('toque duplo em "Guardar": "A guardar…" e um só pedido com '
        'uma só chave', (tester) async {
      final repo = FakeInsurancesRepository()..gate = Completer<void>();
      // Tipo e seguradora pré-preenchidos (atalho 6.1); só falta a data.
      await _pump(
        tester,
        AppRoutes.clientNewInsuranceFor(typeCode: 'pets', insurer: 'ageas'),
        repo,
      );
      final date = find.descendant(
        of: find.byType(DateTriple),
        matching: find.byType(TextField),
      );
      await tester.enterText(date.at(0), '3');
      await tester.enterText(date.at(1), '2');
      await tester.enterText(date.at(2), '2027');
      await tester.pumpAndSettle();
      final save = find.text(InsurancesCopy.save).last;
      await tester.ensureVisible(save);
      await tester.pumpAndSettle();
      await tester.tap(save);
      await tester.pump();
      expect(find.text(InsurancesCopy.saving), findsWidgets);
      await tester.tap(
        find.text(InsurancesCopy.saving).last,
        warnIfMissed: false,
      );
      await tester.pump();
      // Os dois toques deram um só pedido (a falsa regista a chave antes de
      // esperar pela resposta). A resposta fica por chegar de propósito: ao
      // voltar à lista dá-se o BUG-4 (teste próprio abaixo).
      expect(repo.createKeys, hasLength(1));
      expect(find.text(InsurancesCopy.saving), findsWidgets);
    });

    testWidgets(
      'BUG-4: guardar no telemóvel volta à lista sem exceção e com a linha '
      'em realce',
      (tester) async {
        final repo = FakeInsurancesRepository();
        _seed(repo, 12);
        final app = await _pump(
          tester,
          AppRoutes.clientNewInsuranceFor(typeCode: 'pets', insurer: 'ageas'),
          repo,
        );
        final date = find.descendant(
          of: find.byType(DateTriple),
          matching: find.byType(TextField),
        );
        await tester.enterText(date.at(0), '3');
        await tester.enterText(date.at(1), '2');
        await tester.enterText(date.at(2), '2028');
        await tester.pumpAndSettle();
        final save = find.text(InsurancesCopy.save).last;
        await tester.ensureVisible(save);
        await tester.pumpAndSettle();
        await tester.tap(save);
        await tester.pumpAndSettle();
        expect(_loc(app.router), AppRoutes.clientInsurances);
        expect(tester.takeException(), isNull);
      },
    );
  });

  group('Atalho "Já tenho este seguro" (6.1)', () {
    MyPublicRequest confirmed({ChoiceState state = ChoiceState.confirmed}) =>
        myRequestWith(
          'pr1',
          phase: PublicRequestPhase.confirmed,
          offersCount: 3,
          canChoose: false,
          chooseBlock: ChooseBlock.choiceConfirmed,
          choice: choiceOf(
            'of1',
            state: state,
            confirmedPremium: const EuroAmount(49800),
          ),
        );

    Future<AppServices> openPublic(
      WidgetTester tester,
      MyPublicRequest request, {
      ClientOffer? chosen,
    }) async {
      final repo = FakePublicRequestsRepository();
      repo.stored[request.id] = MyPublicRequestDetail(
        request: request,
        consentVersion: 'v0-rascunho',
        summary: summaryFor(autoAnswers),
      );
      final offers = FakeOffersRepository()
        ..clientOffers[request.id] = [
          chosen ?? clientOffer('of1', status: ClientOfferStatus.chosen),
          clientOffer('of2', position: 2, officeId: 'o-vale'),
        ];
      return pumpClient(
        tester,
        requests: FakeRequestsRepository(),
        publicRequests: repo,
        offers: offers,
        location: AppRoutes.clientPublicRequest(request.id),
        size: const Size(390, 6000),
      );
    }

    testWidgets('BUG-3 de ponta a ponta: a oferta "Outra" abre o formulário '
        'com "Outra" e o nome da oferta', (tester) async {
      final base = clientOffer('of1', status: ClientOfferStatus.chosen);
      final c = base.content;
      final other = ClientOffer(
        offerId: base.offerId,
        position: base.position,
        officeId: base.officeId,
        content: OfferContent(
          officeName: c.officeName,
          officeDistrictLabel: c.officeDistrictLabel,
          asfNumber: c.asfNumber,
          insurer: otherInsurerCode,
          insurerLabel: 'Seguros do Bairro',
          premiumMin: c.premiumMin,
          premiumMax: c.premiumMax,
          monthlyMin: c.monthlyMin,
          monthlyMax: c.monthlyMax,
          coverages: c.coverages,
          deductible: c.deductible,
          deductibleLabel: c.deductibleLabel,
          validUntil: c.validUntil,
          note: c.note,
          createdAt: c.createdAt,
        ),
        status: base.status,
        canChoose: base.canChoose,
        chosenAt: base.chosenAt,
      );
      await openPublic(tester, confirmed(), chosen: other);
      await tester.ensureVisible(find.text(InsurancesCopy.shortcutAction));
      await tester.tap(find.text(InsurancesCopy.shortcutAction));
      await tester.pumpAndSettle();
      final r = GoRouter.of(tester.element(find.byType(Navigator).first));
      expect(
        _loc(r),
        AppRoutes.clientNewInsuranceFor(
          typeCode: 'automovel',
          insurer: otherInsurerCode,
          insurerOther: 'Seguros do Bairro',
        ),
      );
      expect(_loc(r), contains('nome=Seguros+do+Bairro'));
      expect(
        find.widgetWithText(TextField, 'Seguros do Bairro'),
        findsOneWidget,
      );
    });

    testWidgets('006b, fase "confirmado": aparece e abre o formulário com o '
        'tipo e a seguradora da oferta escolhida', (tester) async {
      await openPublic(tester, confirmed());
      expect(find.byType(InsuranceShortcut), findsOneWidget);
      await tester.ensureVisible(find.text(InsurancesCopy.shortcutAction));
      await tester.tap(find.text(InsurancesCopy.shortcutAction));
      await tester.pumpAndSettle();
      final r = GoRouter.of(tester.element(find.byType(Navigator).first));
      expect(
        _loc(r),
        AppRoutes.clientNewInsuranceFor(
          typeCode: 'automovel',
          insurer: 'fidelidade',
        ),
      );
    });

    testWidgets('006b, escolha por confirmar ou com o acesso retirado: não '
        'aparece', (tester) async {
      await openPublic(
        tester,
        myRequestWith(
          'pr1',
          phase: PublicRequestPhase.chosen,
          offersCount: 3,
          canChoose: false,
          chooseBlock: ChooseBlock.choicePending,
          choice: choiceOf('of1'),
        ),
      );
      expect(find.byType(InsuranceShortcut), findsNothing);
      await tester.pumpWidget(const SizedBox.shrink());
      await openPublic(tester, confirmed(state: ChoiceState.accessWithdrawn));
      expect(find.byType(InsuranceShortcut), findsNothing);
    });

    for (final (stage, shown) in [
      (RequestStage.created, false),
      (RequestStage.documentsSent, false),
      (RequestStage.sentToInsurers, true),
    ]) {
      testWidgets(
        '005a, ${stage.name}: atalho ${shown ? 'aparece' : 'não '
                  'aparece'}',
        (tester) async {
          final requests = FakeRequestsRepository()
            ..details['r-1'] = detail(id: 'r-1', stage: stage);
          await pumpClient(
            tester,
            requests: requests,
            location: AppRoutes.clientRequest('r-1'),
            size: const Size(390, 6000),
          );
          expect(
            find.byType(InsuranceShortcut),
            shown ? findsOneWidget : findsNothing,
          );
        },
      );
    }

    testWidgets('005a, etapa 4 com o acesso retirado: não aparece', (
      tester,
    ) async {
      final requests = FakeRequestsRepository()
        ..details['r-1'] = detail(
          id: 'r-1',
          stage: RequestStage.sentToInsurers,
          withdrawn: true,
        );
      await pumpClient(
        tester,
        requests: requests,
        location: AppRoutes.clientRequest('r-1'),
        size: const Size(390, 6000),
      );
      expect(find.byType(InsuranceShortcut), findsNothing);
    });

    testWidgets('005a, etapa 4: abre o formulário só com o tipo', (
      tester,
    ) async {
      final requests = FakeRequestsRepository()
        ..details['r-1'] = detail(
          id: 'r-1',
          stage: RequestStage.sentToInsurers,
        );
      await pumpClient(
        tester,
        requests: requests,
        location: AppRoutes.clientRequest('r-1'),
        size: const Size(390, 6000),
      );
      await tester.ensureVisible(find.text(InsurancesCopy.shortcutAction));
      await tester.tap(find.text(InsurancesCopy.shortcutAction));
      await tester.pumpAndSettle();
      final r = GoRouter.of(tester.element(find.byType(Navigator).first));
      expect(_loc(r), AppRoutes.clientNewInsuranceFor(typeCode: 'automovel'));
    });
  });
}
