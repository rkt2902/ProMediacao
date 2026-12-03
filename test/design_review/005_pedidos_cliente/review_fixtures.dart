// Fixtures e ajudantes dos goldens de revisão de design da 005a (tarefa 6).
// Não são regressão: os renders mudam entre Linux e Windows. Só correm com
// `--update-goldens`:
//   flutter test --update-goldens --tags design-review test/design_review/005_pedidos_cliente
//
// As fixtures seguem as do `03-design.md` da 005a (Maria do Carmo
// Figueiredo; Ribeira Seguros e o Gabinete Vale do Sousa com acesso; Lima &
// Viana retirado; Douro Atlântico pendente).
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:promediacao/features/requests/domain/client_request_models.dart';
import 'package:promediacao/features/requests/domain/request_models.dart';

import '../../features/requests/fake_client_requests_repository.dart';
import '../../features/requests/fake_requests_repository.dart';
import '../002_novo_pedido/review_helpers.dart';

export '../002_novo_pedido/review_helpers.dart';

typedef FakeOffices = FakeClientRequestsRepository;

/// Três tamanhos a 1.0 e os extremos a 1.3.
const variants = <String, (Size, double)>{
  'telemovel': (Size(390, 844), 1.0),
  'tablet': (Size(768, 1024), 1.0),
  'desktop': (Size(1280, 800), 1.0),
  'telemovel-1.3': (Size(390, 844), 1.3),
  'desktop-1.3': (Size(1280, 800), 1.3),
};

/// Só telemóvel e desktop (estados secundários).
const twoVariants = <String, (Size, double)>{
  'telemovel': (Size(390, 844), 1.0),
  'desktop': (Size(1280, 800), 1.0),
};

const longOffice =
    'Gabinete de Mediação de Seguros Vale do Sousa & Filhos, Lda.';
const note =
    'Comprei uma bicicleta elétrica para ir para o trabalho e adotei um cão. '
    'Gostava de propostas para os dois seguros.';
final sentAt = DateTime.utc(2026, 12, 3, 10, 14);

/// Fontes reais, escala e (em largo) plataforma de desktop.
Future<void> prepare(WidgetTester tester, Size size, double scale) async {
  await loadReviewFonts();
  if (scale != 1.0) setTextScale(tester, scale);
  if (size.width > 1100) {
    debugDefaultTargetPlatformOverride = TargetPlatform.macOS;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
  }
}

InsuranceType _type(
  String code,
  String name,
  int sort,
  List<(ItemKind, String)> items, {
  String? note,
}) => InsuranceType(
  code: code,
  name: name,
  sortOrder: sort,
  note: note,
  items: [
    for (final (i, (kind, label)) in items.indexed)
      CatalogItem(id: 'i-$code-$i', position: i + 1, kind: kind, label: label),
  ],
);

const _doc = ItemKind.document;
const _data = ItemKind.data;

/// Catálogo com os tipos das fixtures (os outros só ocupam linhas).
FakeRequestsRepository catalogRepo() => FakeRequestsRepository(
  catalog: [
    _type('vida', 'Vida', 1, [
      (_doc, 'Cartão de Cidadão'),
      (_data, 'Profissão'),
    ]),
    _type('doencas_graves', 'Doenças Graves', 2, [(_doc, 'Cartão de Cidadão')]),
    _type('saude', 'Saúde', 3, [
      (_doc, 'Dados do tomador (Cartão de Cidadão)'),
      (_data, 'Agregado familiar'),
    ]),
    _type('acidentes_pessoais', 'Acidentes Pessoais', 4, [
      (_doc, 'Dados do tomador (Cartão de Cidadão)'),
      (_data, 'Morada'),
      (_data, 'Coberturas pretendidas'),
      (_data, 'Profissão'),
    ], note: 'Individual ou de grupo.'),
    _type('automovel', 'Automóvel', 5, [
      (_doc, 'Cartão de Cidadão'),
      (_doc, 'Documento Único Automóvel'),
      (_data, 'Data da carta de condução'),
    ]),
    _type('multirriscos_habitacao', 'Multirriscos Habitação', 6, [
      (_doc, 'Cartão de Cidadão'),
      (_data, 'Morada do risco'),
    ]),
    _type('pets', 'Pets', 7, [
      (_doc, 'Boletim sanitário'),
      (_doc, 'Fotografia do animal'),
      (_data, 'Raça e idade'),
    ]),
  ],
);

RequestableOffice _active(String id, String name, DateTime since,
    {List<String> open = const []}) =>
    RequestableOffice(
      officeId: id,
      officeName: name,
      access: OfficeAccess.active,
      selectable: true,
      grantId: 'g-$id',
      accessSince: since,
      openTypeCodes: open,
    );

final _lima = RequestableOffice(
  officeId: 'o-lima',
  officeName: 'Seguros Lima & Viana (exemplo)',
  access: OfficeAccess.withdrawn,
  selectable: false,
  unavailableReason: OfficeUnavailableReason.withdrawn,
  grantId: 'g-o-lima',
  withdrawnAt: DateTime.utc(2026, 11, 26, 15, 2),
  previousTypeNames: const ['Multirriscos Habitação'],
);

final _douro = FakeOffices.pending(
  'o-douro',
  'Douro Atlântico Mediação (exemplo)',
);

/// Os 4 escritórios das fixtures (2 com acesso, 1 retirado, 1 pendente).
FakeOffices offices({bool single = false, bool none = false}) => FakeOffices(
  offices: [
    if (!none)
      _active(
        'o-ribeira',
        'Ribeira Seguros',
        DateTime.utc(2026, 11, 12),
        open: const ['vida', 'doencas_graves', 'automovel'],
      ),
    if (!none && !single)
      _active(
        'o-vale',
        longOffice,
        DateTime.utc(2026, 11, 18),
        open: const ['saude'],
      ),
    _lima,
    _douro,
  ],
);

ClientRequestBatchRow batchRow(
  String id,
  String officeId,
  String office, {
  RequestStage stage = RequestStage.created,
  int answered = 0,
  bool withdrawn = false,
}) => ClientRequestBatchRow(
  batchId: 'b1',
  batchCreatedAt: sentAt,
  note: note,
  requestId: id,
  officeId: officeId,
  officeName: office,
  typeCode: 'acidentes_pessoais',
  typeName: 'Acidentes Pessoais',
  typeSort: 4,
  stage: stage,
  status: ClientRequestStatus.fromStage(stage),
  accessWithdrawn: withdrawn,
  accessWithdrawnAt: withdrawn ? DateTime.utc(2026, 12, 4, 9, 20) : null,
  documentsSentAt: stage.number >= 2 ? DateTime.utc(2026, 12, 3, 18, 40) : null,
  itemCount: 4,
  requiredCount: 4,
  answeredCount: answered,
);
