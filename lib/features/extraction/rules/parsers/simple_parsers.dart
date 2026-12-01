// Caderneta predial, declaração de sinistralidade e certidão de domicílio
// fiscal: PDFs com texto lidos por dicionário de rótulos.

import '../field_reader.dart';
import '../field_values.dart';
import '../insurers.dart';
import '../label_engine.dart';
import '../reading_result.dart';
import '../text_model.dart';

ReadingResult _wrap(
  String docType,
  List<ExtractedField> out, {
  String? insurerKey,
  String? insurerName,
  List<String> warnings = const [],
}) {
  return ReadingResult(
    docType: docType,
    status: out.isEmpty ? ReadingStatus.semLeitura : ReadingStatus.lido,
    method: out.isEmpty ? null : ReadMethod.pdfText,
    fields: out,
    insurerKey: insurerKey,
    insurerName: insurerName,
    warnings: warnings,
  );
}

// ---- Caderneta predial (Multirriscos Habitação) ----

final _caderneta = FieldReader(
  const [
    FieldSpec('imovel.morada_risco', ValueKind.address, [
      'localização do prédio',
      'localização do imóvel',
      'morada do prédio',
      'morada do imóvel',
      'morada',
      'localização',
    ], multiLine: true),
    FieldSpec('cad.area.1', ValueKind.area, [
      'área bruta privativa',
      'área bruta de construção',
      'área de construção',
    ]),
    FieldSpec('cad.area.2', ValueKind.area, ['área bruta', 'área total']),
    FieldSpec('cad.area.3', ValueKind.area, ['área']),
    FieldSpec('imovel.ano_construcao', ValueKind.year, [
      'ano de construção',
      'ano da construção',
      'ano de conclusão',
      'ano de conclusão das obras',
    ]),
    FieldSpec('imovel.artigo_matricial', ValueKind.text, [
      'n.º do artigo matricial',
      'artigo matricial',
      'artigo n.º',
      'artigo',
    ]),
  ],
  stopLabels: [
    for (final l in [
      'área total do terreno',
      'área do terreno',
      'área de implantação',
      'área descoberta',
      'área bruta dependente',
      'área dependente',
      'área de terreno',
    ])
      LabelEntry(l, ''),
  ],
);

ReadingResult readCaderneta(DocText doc, {DateTime? now}) {
  final raw = _caderneta.read(doc, ReadMethod.pdfText, now: now);
  final out = <ExtractedField>[];
  ExtractedField? area;
  for (final k in ['cad.area.1', 'cad.area.2', 'cad.area.3']) {
    for (final f in raw) {
      if (f.key == k && (area == null || (!area.valid && f.valid))) area = f;
    }
    if (area != null && area.valid) break;
  }
  for (final f in raw) {
    if (f.key.startsWith('cad.')) continue;
    out.add(f);
  }
  if (area != null) {
    out.add(
      ExtractedField(
        key: 'imovel.area_m2',
        value: area.value,
        method: area.method,
        page: area.page,
        box: area.box,
        label: area.label,
        valid: area.valid,
        validator: 'decimal',
      ),
    );
  }
  return _wrap('caderneta_predial', out);
}

// ---- Declaração de sinistralidade (Automóvel) ----

final _sinistralidade = FieldReader(const [
  FieldSpec('sinistralidade.seguradora_anterior', ValueKind.text, [
    'seguradora anterior',
    'entidade seguradora',
    'companhia de seguros',
    'seguradora',
  ]),
  FieldSpec('sinistralidade.anos_sem_sinistros', ValueKind.integer, [
    'anos de seguro sem sinistros',
    'anos sem sinistros',
    'anos sem sinistro',
    'tempo sem sinistros',
  ]),
  FieldSpec('sinistralidade.sinistros_culpa', ValueKind.integer, [
    'n.º de sinistros com culpa',
    'número de sinistros com culpa',
    'sinistros com culpa',
    'sinistros com responsabilidade',
  ]),
  FieldSpec('sinistralidade.data_emissao', ValueKind.date, [
    'data de emissão',
    'emitido em',
    'data da declaração',
  ]),
]);

ReadingResult readSinistralidade(DocText doc, {DateTime? now}) {
  final out = _sinistralidade.read(doc, ReadMethod.pdfText, now: now).toList();
  final ins = detectInsurer(doc);
  if (!out.any((f) => f.key == 'sinistralidade.seguradora_anterior') &&
      ins != null) {
    out.insert(
      0,
      ExtractedField(
        key: 'sinistralidade.seguradora_anterior',
        value: ins.insurer.name,
        method: ReadMethod.pdfText,
        page: ins.page,
        box: ins.box,
        label: 'Seguradora',
      ),
    );
  }
  return _wrap(
    'sinistralidade',
    out,
    insurerKey: ins?.insurer.key,
    insurerName: ins?.insurer.name,
  );
}

// ---- Certidão de domicílio fiscal / comprovativo de morada (Finanças) ----

final _domicilio = FieldReader(
  const [
    FieldSpec('tomador.morada', ValueKind.address, [
      'morada fiscal',
      'domicílio fiscal',
      'morada',
    ], multiLine: true),
    FieldSpec('tomador.nif', ValueKind.nif, [
      'número de identificação fiscal',
      'n.º de identificação fiscal',
      'n.º de contribuinte',
      'número de contribuinte',
      'contribuinte',
      'nif',
    ]),
  ],
  stopLabels: [LabelEntry('nome', ''), LabelEntry('data de emissão', '')],
);

ReadingResult readDomicilio(DocText doc, {DateTime? now}) => _wrap(
  'domicilio_fiscal',
  _domicilio.read(doc, ReadMethod.pdfText, now: now),
);
