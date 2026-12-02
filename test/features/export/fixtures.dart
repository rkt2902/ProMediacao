// Ficha sintética (F1: Automóvel) para os testes da exportação. Sem dados
// reais: o cliente é fictício.
import 'package:promediacao/features/mediator/application/form_controller.dart';
import 'package:promediacao/features/mediator/domain/form_models.dart';
import 'package:promediacao/features/requests/domain/request_models.dart';
import 'package:promediacao/features/requests/domain/response_models.dart';

final DateTime exportedAt = DateTime(2026, 11, 30, 15, 42);
final DateTime received = DateTime(2026, 11, 29, 11, 5);

FormFieldRow _f(
  String key,
  FormBlock block,
  String label,
  int pos, {
  bool required = false,
  String? validator,
  String? value,
  FieldOrigin? origin,
  bool confirmed = true,
  String? docType,
  String? fileId,
  int? page,
  bool chosen = false,
  bool conflict = false,
  List<FormCandidate> candidates = const [],
  bool? valid,
}) => FormFieldRow(
  fieldKey: key,
  block: block,
  label: label,
  required: required,
  validator: validator,
  maxLen: 500,
  position: pos,
  value: value,
  valueValid: valid,
  origin: origin,
  status: confirmed ? FieldStatus.confirmado : FieldStatus.aConfirmar,
  sourceDocType: docType,
  sourceFileId: fileId,
  sourcePage: page,
  chosen: chosen,
  inConflict: conflict,
  candidates: candidates,
);

ResponseFile _file(String id, String name) => ResponseFile(
  linkId: 'l-$id',
  fileId: id,
  name: name,
  addedAt: received,
  fromArchive: false,
  storagePath: 'x/$id',
  sent: true,
  mimeType: 'image/jpeg',
);

const longName =
    'carta_conducao_maria_do_carmo_figueiredo_2019_digitalizada.pdf';

RequestDetail detail({
  String typeCode = 'automovel',
  String typeName = 'Automóvel',
}) => RequestDetail(
  id: 'r1',
  clientId: 'c1',
  clientName: 'Maria do Carmo Figueiredo',
  officeId: 'o1',
  officeName: 'Ribeira Seguros',
  typeCode: typeCode,
  typeName: typeName,
  origin: RequestOrigin.mediador,
  stage: RequestStage.inReview,
  allowPolicyConditions: false,
  createdAt: received,
  accessWithdrawn: false,
  items: const [],
  authorName: 'Ana Martins',
);

/// F1 como no render, com um campo em falta e um texto que parece fórmula.
FormSnapshot sampleSnapshot({
  bool withCoverages = false,
  String observations = '=HYPERLINK("http://x")',
}) {
  const t = FormBlock.tomador;
  const s = FormBlock.seguro;
  const e = FormBlock.especificos;
  final fields = [
    _f(
      'tomador.nome_completo',
      t,
      'Nome completo',
      101,
      required: true,
      value: 'Maria do Carmo Figueiredo',
      origin: FieldOrigin.documento,
      docType: 'cc',
      fileId: 'f-cc-v',
    ),
    _f(
      'tomador.nif',
      t,
      'NIF',
      104,
      required: true,
      validator: 'nif',
      value: '013456789',
      origin: FieldOrigin.mediador,
    ),
    _f(
      'tomador.data_nascimento',
      t,
      'Data de nascimento',
      105,
      required: true,
      validator: 'date',
      value: '14/03/1958',
      origin: FieldOrigin.mediador,
      chosen: true,
    ),
    _f(
      'tomador.morada',
      t,
      'Morada',
      106,
      required: true,
      value: 'Rua de Santa Catarina, 312, 3.º Esq.\n4000-447 Porto',
      origin: FieldOrigin.cliente,
    ),
    _f('tomador.telefone', t, 'Telefone', 112, validator: 'phone'),
    _f(
      'seguro.data_inicio_pretendida',
      s,
      'Data de início pretendida',
      201,
      required: true,
      validator: 'date',
    ),
    _f('apolice.seguradora', s, 'Seguradora atual', 211),
    _f('apolice.premio', s, 'Prémio da apólice atual', 215, validator: 'euro'),
    _f(
      'seguro.observacoes',
      s,
      'Observações',
      299,
      value: observations,
      origin: FieldOrigin.mediador,
    ),
    _f(
      'veiculo.matricula',
      e,
      'Matrícula',
      301,
      required: true,
      validator: 'matricula',
      value: 'AA-12-BC',
      origin: FieldOrigin.documento,
      docType: 'dua',
      fileId: 'f-dua',
      page: 1,
    ),
    _f(
      'veiculo.data_matricula',
      e,
      'Data da matrícula',
      304,
      required: true,
      validator: 'date',
      value: '15/05/2019',
      origin: FieldOrigin.documento,
      docType: 'dua',
      fileId: 'f-dua',
      page: 1,
    ),
    _f(
      'automovel.coberturas_pretendidas',
      e,
      'Coberturas pretendidas',
      331,
      required: true,
      value:
          'Danos próprios com franquia de 2%, quebra de vidros e '
          'assistência em viagem. Condutor habitual: eu. Preço máximo: 450 €.',
      origin: FieldOrigin.cliente,
    ),
    _f(
      'condutor.diferente_tomador',
      e,
      'Condutor diferente do tomador',
      341,
      validator: 'sim_nao',
      value: 'nao',
      origin: FieldOrigin.mediador,
    ),
    _f(
      'veiculo.vin',
      e,
      'VIN',
      302,
      validator: 'vin',
      origin: FieldOrigin.documento,
      confirmed: false,
    ),
  ];
  final coverages = withCoverages
      ? [
          const FormCoverage(
            id: 'c1',
            canonicalKey: 'danos_proprios',
            readLabel: 'Choque, Colisão e Capotamento',
            capital: '185000,00',
            franchise: '150,00',
            origin: FieldOrigin.documento,
            status: CoverageStatus.confirmado,
            page: 2,
          ),
          const FormCoverage(
            id: 'c2',
            canonicalKey: 'vidros',
            capital: '50000',
            franchise: '5%',
            origin: FieldOrigin.documento,
            status: CoverageStatus.confirmado,
            page: 2,
          ),
          const FormCoverage(
            id: 'c3',
            readLabel: 'Fenómenos Sísmicos Plus',
            capital: '185000,00',
            origin: FieldOrigin.documento,
            status: CoverageStatus.aConfirmar,
            page: 2,
          ),
        ]
      : <FormCoverage>[];
  final docs = [
    ResponseRow(
      kind: ResponseRowKind.item,
      requestItemId: 'i1',
      position: 1,
      itemKind: ItemKind.document,
      label: 'Dados do tomador (Cartão de Cidadão)',
      state: ItemResponseState.answered,
      files: [
        _file('f-cc-f', 'CC frente.jpg'),
        _file('f-cc-v', 'CC verso.jpg'),
      ],
    ),
    ResponseRow(
      kind: ResponseRowKind.item,
      requestItemId: 'i2',
      position: 2,
      itemKind: ItemKind.document,
      label: 'Carta de condução',
      state: ItemResponseState.answered,
      files: [_file('f-carta', longName)],
    ),
    ResponseRow(
      kind: ResponseRowKind.item,
      requestItemId: 'i3',
      position: 3,
      itemKind: ItemKind.document,
      label: 'Documento Único Automóvel (DUA / livrete)',
      state: ItemResponseState.answered,
      files: [_file('f-dua', 'Certificado de matrícula AA-12-BC.pdf')],
    ),
    ResponseRow(
      kind: ResponseRowKind.item,
      requestItemId: 'i4',
      position: 4,
      itemKind: ItemKind.data,
      label: 'Coberturas pretendidas',
      state: ItemResponseState.answered,
      textValue: 'Danos próprios',
      textUpdatedAt: received,
      files: const [],
    ),
  ];
  return FormSnapshot(
    detail: detail(),
    fields: fields,
    coverages: coverages,
    documents: docs,
    status: null,
  );
}
