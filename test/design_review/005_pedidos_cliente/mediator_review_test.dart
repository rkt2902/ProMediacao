@Tags(['design-review'])
library;

// Goldens de revisão de design da 005a (tarefa 6, designer): lado do
// mediador de um pedido feito pela cliente (etiqueta "Pedido pelo cliente" na
// ficha, cabeça "De {cliente}" com a nota no pedido aberto). Fora da
// regressão:
//   flutter test --update-goldens --tags design-review test/design_review/005_pedidos_cliente

import 'package:flutter_test/flutter_test.dart';
import 'package:promediacao/features/mediator/presentation/client_file_page.dart';
import 'package:promediacao/features/mediator/presentation/mediator_request_page.dart';
import 'package:promediacao/features/requests/domain/request_models.dart';

import '../../features/mediator/request_test_helpers.dart';
import '../../features/requests/fake_requests_repository.dart';
import 'review_fixtures.dart';

RequestItem _item(String id, int p, ItemKind kind, String label) => RequestItem(
  id: id,
  position: p,
  kind: kind,
  label: label,
  source: ItemSource.catalog,
);

RequestDetail _clientDetail() => RequestDetail(
  id: 'r-ap',
  clientId: 'c-maria',
  clientName: 'Maria do Carmo Figueiredo',
  officeId: 'o-ribeira',
  officeName: 'Ribeira Seguros',
  typeCode: 'acidentes_pessoais',
  typeName: 'Acidentes Pessoais',
  typeNote: 'Individual ou de grupo.',
  origin: RequestOrigin.cliente,
  stage: RequestStage.created,
  allowPolicyConditions: false,
  message: note,
  authorName: 'Maria do Carmo Figueiredo',
  createdAt: sentAt,
  accessWithdrawn: false,
  items: [
    _item('a', 1, ItemKind.document, 'Dados do tomador (Cartão de Cidadão)'),
    _item('b', 2, ItemKind.data, 'Morada'),
    _item('c', 3, ItemKind.data, 'Coberturas pretendidas'),
    _item('d', 4, ItemKind.data, 'Profissão'),
  ],
);

OfficeRequest _row(
  String id,
  String code,
  String name,
  DateTime at, {
  RequestOrigin origin = RequestOrigin.mediador,
  RequestStage stage = RequestStage.created,
  int docs = 2,
  int data = 2,
}) => OfficeRequest(
  id: id,
  typeCode: code,
  typeName: name,
  stage: stage,
  origin: origin,
  allowPolicyConditions: false,
  createdAt: at,
  documentCount: docs,
  dataCount: data,
  authorName: origin == RequestOrigin.mediador ? 'Ana Martins' : null,
);

FakeRequestsRepository _fileRepo() => FakeRequestsRepository()
  ..officeRequests['c-maria'] = [
    _row(
      'r-ap',
      'acidentes_pessoais',
      'Acidentes Pessoais',
      sentAt,
      origin: RequestOrigin.cliente,
      docs: 1,
      data: 3,
    ),
    _row(
      'r-pets',
      'pets',
      'Pets',
      sentAt,
      origin: RequestOrigin.cliente,
      docs: 2,
      data: 1,
    ),
    _row(
      'r-auto',
      'automovel',
      'Automóvel',
      DateTime.utc(2026, 11, 27, 10, 14),
    ),
    _row(
      'r-mh',
      'multirriscos_habitacao',
      'Multirriscos Habitação',
      DateTime.utc(2026, 11, 20, 16, 40),
      stage: RequestStage.documentsSent,
    ),
  ];

void main() {
  for (final v in variants.entries) {
    testWidgets('mediador-pedido-${v.key}', (tester) async {
      await prepare(tester, v.value.$1, v.value.$2);
      final repo = FakeRequestsRepository()..details['r-ap'] = _clientDetail();
      await pumpPage(
        tester,
        const MediatorRequestPage(clientId: 'c-maria', requestId: 'r-ap'),
        repo: repo,
        size: v.value.$1,
        textScale: v.value.$2,
      );
      await growToFullPage(tester);
      await shoot(tester, 'mediador-pedido-${v.key}');
    }, skip: skipReview);

    testWidgets('mediador-ficha-${v.key}', (tester) async {
      await prepare(tester, v.value.$1, v.value.$2);
      await pumpPage(
        tester,
        const ClientFilePage(clientId: 'c-maria'),
        repo: _fileRepo(),
        size: v.value.$1,
        textScale: v.value.$2,
      );
      await shoot(tester, 'mediador-ficha-${v.key}');
    }, skip: skipReview);
  }
}
