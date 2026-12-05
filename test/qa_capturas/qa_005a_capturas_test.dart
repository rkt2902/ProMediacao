// Capturas do QA da 005a (tarefa 5) para comparar com os renders do gate 2.
// NÃO são regressão: tag design-review e só correm com --update-goldens.
//   flutter test --update-goldens --tags design-review test/qa_capturas/qa_005a_capturas_test.dart
// Os PNG vão para docs/features/005-pedidos-cliente/qa-capturas/.
@Tags(['design-review'])
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:promediacao/app/routes.dart';
import 'package:promediacao/features/client_requests/presentation/client_request_page.dart';
import 'package:promediacao/features/consent/presentation/client_home_page.dart';
import 'package:promediacao/features/mediator/presentation/mediator_request_page.dart';
import 'package:promediacao/features/requests/application/client_request_result.dart';
import 'package:promediacao/features/requests/domain/client_request_models.dart';
import 'package:promediacao/features/requests/domain/request_models.dart';

import '../design_review/001_fundacao/review_helpers.dart';
import '../features/client_requests/client_requests_test_helpers.dart';
import '../features/mediator/request_test_helpers.dart';
import '../features/requests/fake_client_requests_repository.dart';
import '../features/requests/fake_requests_repository.dart';
import '../features/requests/fake_responses_repository.dart';

typedef _Fake = FakeClientRequestsRepository;

const _dir = '../../docs/features/005-pedidos-cliente/qa-capturas';
const _long = 'Gabinete de Mediação de Seguros Vale do Sousa & Filhos, Lda.';
const _note =
    'Comprei uma bicicleta elétrica para ir para o trabalho e adotei um cão. '
    'Gostava de propostas para os dois seguros.';
const _sizes = <String, Size>{
  'telemovel': Size(390, 844),
  'tablet': Size(768, 1024),
  'desktop': Size(1280, 800),
};

InsuranceType _type(String code, String name, int sort, List<String> docs) =>
    InsuranceType(
      code: code,
      name: name,
      sortOrder: sort,
      items: [
        for (final (i, d) in docs.indexed)
          CatalogItem(
            id: 'i-$code-$i',
            position: i + 1,
            kind: i == docs.length - 1 ? ItemKind.data : ItemKind.document,
            label: d,
          ),
      ],
    );

FakeRequestsRepository _requests() => FakeRequestsRepository(
  catalog: [
    _type('vida', 'Vida', 1, ['Cartão de Cidadão', 'Profissão']),
    _type('saude', 'Saúde', 2, ['Cartão de Cidadão', 'Agregado familiar']),
    _type('acidentes_pessoais', 'Acidentes Pessoais', 3, [
      'Cartão de Cidadão',
      'Comprovativo de IBAN',
      'Profissão',
      'Atividades de risco',
    ]),
    _type('automovel', 'Automóvel', 4, [
      'Cartão de Cidadão',
      'Documento Único Automóvel',
      'Data da carta de condução',
    ]),
    _type('pets', 'Pets', 5, [
      'Boletim sanitário',
      'Fotografia do animal',
      'Raça e idade',
    ]),
  ],
);

_Fake _offices() => _Fake(
  offices: [
    _Fake.active('o-ribeira', 'Ribeira Seguros', openTypes: ['vida']),
    _Fake.active('o-vale', _long, openTypes: ['saude']),
    _Fake.withdrawn('o-lima', 'Seguros Lima & Viana (exemplo)'),
    _Fake.pending('o-douro', 'Douro Atlântico Mediação (exemplo)'),
  ],
);

Future<void> _tap(WidgetTester tester, String text) async {
  final f = find.text(text).last;
  await tester.ensureVisible(f);
  await tester.pumpAndSettle();
  await tester.tap(f, warnIfMissed: false);
  await tester.pumpAndSettle();
}

Future<void> _shoot(WidgetTester tester, String name) async {
  await tester.pumpAndSettle();
  await expectLater(
    find.byType(MaterialApp).first,
    matchesGoldenFile('$_dir/$name.png'),
  );
}

ClientRequestBatchRow _row(
  String id,
  String office, {
  RequestStage stage = RequestStage.created,
  int answered = 0,
}) => ClientRequestBatchRow(
  batchId: 'b1',
  batchCreatedAt: DateTime.utc(2026, 12, 3, 10, 14),
  note: _note,
  requestId: id,
  officeId: 'o-$id',
  officeName: office,
  typeCode: 'acidentes_pessoais',
  typeName: 'Acidentes Pessoais',
  typeSort: 3,
  stage: stage,
  status: ClientRequestStatus.fromStage(stage),
  accessWithdrawn: false,
  itemCount: 4,
  requiredCount: 4,
  answeredCount: answered,
);

void main() {
  setUpAll(loadReviewFonts);

  for (final e in _sizes.entries) {
    testWidgets('novo-pedido-${e.key}', skip: skipReview, (tester) async {
      await pumpClient(
        tester,
        requests: _requests(),
        clientRequests: _offices(),
        size: e.value,
        location: AppRoutes.clientNewRequest,
      );
      await _tap(tester, 'Ribeira Seguros');
      await _tap(tester, _long);
      await _tap(tester, 'Acidentes Pessoais');
      await _tap(tester, 'Pets');
      await tester.enterText(find.byType(EditableText), _note);
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.text('Novo pedido').first,
        -2000,
        scrollable: find.byType(Scrollable).first,
      );
      await _shoot(tester, 'novo-pedido-${e.key}');
    });

    testWidgets('novo-pedido-confirmar-${e.key}', skip: skipReview, (
      tester,
    ) async {
      await pumpClient(
        tester,
        requests: _requests(),
        clientRequests: _offices(),
        size: e.value,
        location: AppRoutes.clientNewRequest,
      );
      await _tap(tester, 'Ribeira Seguros');
      await _tap(tester, _long);
      await _tap(tester, 'Acidentes Pessoais');
      await _tap(tester, 'Pets');
      await tester.enterText(find.byType(EditableText), _note);
      await _tap(tester, 'Pedir a 2\u{00A0}escritórios');
      await _shoot(tester, 'novo-pedido-confirmar-${e.key}');
    });

    testWidgets('pedido-${e.key}', skip: skipReview, (tester) async {
      final repo = _offices()
        ..batches['b1'] = [
          _row('r2', _long),
          _row('r1', 'Ribeira Seguros', answered: 2),
        ];
      await pumpClient(
        tester,
        requests: _requests(),
        clientRequests: repo,
        size: e.value,
        location: AppRoutes.clientRequestGroup('b1', 'acidentes_pessoais'),
      );
      await _shoot(tester, 'pedido-${e.key}');
    });

    testWidgets('meus-pedidos-pedido-feito-${e.key}', skip: skipReview, (
      tester,
    ) async {
      final requests = _requests();
      final repo = _offices();
      final created = DateTime.utc(2026, 12, 3, 10, 14);
      var n = 0;
      final rows = <ClientCreatedRequest>[];
      for (final (office, name) in [
        ('o-ribeira', 'Ribeira Seguros'),
        ('o-vale', _long),
      ]) {
        for (final (code, type) in [
          ('acidentes_pessoais', 'Acidentes Pessoais'),
          ('pets', 'Pets'),
        ]) {
          final id = 'r${++n}';
          rows.add(
            ClientCreatedRequest(
              batchId: 'b1',
              requestId: id,
              officeId: office,
              officeName: name,
              typeCode: code,
              typeName: type,
              createdAt: created,
            ),
          );
          requests.mine.add(
            MyRequest(
              id: id,
              typeCode: code,
              typeName: type,
              officeId: office,
              officeName: name,
              stage: RequestStage.created,
              origin: RequestOrigin.cliente,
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
            typeCode: code,
            groupOfficeCount: 2,
            batchTypeCount: 2,
          );
        }
      }
      final services = await pumpClient(
        tester,
        requests: requests,
        clientRequests: repo,
        size: e.value,
        location: AppRoutes.clientSharing,
      );
      services.clientRequestsHandoff.put(ClientRequestResult(rows));
      GoRouter.of(
        tester.element(find.byType(ClientHomePage)),
      ).go(AppRoutes.client);
      await _shoot(tester, 'meus-pedidos-pedido-feito-${e.key}');
    });

    testWidgets('responder-pedido-feito-${e.key}', skip: skipReview, (
      tester,
    ) async {
      const id = FakeResponsesRepository.requestId;
      final d = detail(id: id, message: _note, policy: false);
      final requests = _requests()
        ..details[id] = RequestDetail(
          id: id,
          clientId: d.clientId,
          clientName: d.clientName,
          officeId: d.officeId,
          officeName: d.officeName,
          typeCode: d.typeCode,
          typeName: d.typeName,
          typeNote: d.typeNote,
          origin: RequestOrigin.cliente,
          stage: RequestStage.created,
          allowPolicyConditions: false,
          message: _note,
          authorName: d.clientName,
          createdAt: DateTime.utc(2026, 12, 3, 10, 14),
          accessWithdrawn: false,
          items: d.items,
        );
      final services = await pumpClient(
        tester,
        requests: requests,
        size: e.value,
        location: AppRoutes.clientSharing,
      );
      services.clientRequestsHandoff.put(
        ClientRequestResult([
          ClientCreatedRequest(
            batchId: 'b1',
            requestId: id,
            officeId: d.officeId,
            officeName: d.officeName,
            typeCode: d.typeCode,
            typeName: d.typeName,
            createdAt: DateTime.utc(2026, 12, 3, 10, 14),
          ),
        ]),
      );
      GoRouter.of(
        tester.element(find.byType(ClientHomePage)),
      ).go(AppRoutes.clientRequest(id));
      await tester.pumpAndSettle();
      expect(find.byType(ClientRequestPage), findsOneWidget);
      await _shoot(tester, 'responder-pedido-feito-${e.key}');
    });

    testWidgets('mediador-pedido-${e.key}', skip: skipReview, (tester) async {
      final repo = FakeRequestsRepository();
      repo.details['r1'] = sampleDetail(
        origin: RequestOrigin.cliente,
        policy: false,
        message: _note,
      );
      await pumpPage(
        tester,
        const MediatorRequestPage(clientId: 'c-maria', requestId: 'r1'),
        repo: repo,
        size: e.value,
      );
      await _shoot(tester, 'mediador-pedido-${e.key}');
    });
  }
}
