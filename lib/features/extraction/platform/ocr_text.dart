// Adaptação da saída do OCR e do pdf.js aos tipos de entrada do motor de
// regras (`DocText`, `PageText`, `TextLine`, `TextItem`), e da saída do motor
// de volta às coordenadas do ficheiro. Tudo em memória.

import '../rules/rules.dart';
import 'geometry.dart';

/// Uma palavra do OCR com a caixa em px da vista.
class OcrWord {
  const OcrWord(this.text, this.x0, this.y0, this.x1, this.y1);

  final String text;
  final double x0;
  final double y0;
  final double x1;
  final double y1;
}

/// Uma linha do OCR (a segmentação do Tesseract), palavras da esquerda para
/// a direita.
class OcrLine {
  const OcrLine(this.words);

  final List<OcrWord> words;
}

/// Linhas do OCR com as caixas em fração da vista direita completa (o
/// referencial em que o motor de regras compara colunas e linhas).
List<TextLine> ocrToTextLines(List<OcrLine> lines, ViewGeometry g) => [
  for (final l in lines)
    if (l.words.isNotEmpty)
      TextLine([
        for (final w in l.words)
          TextItem(w.text, g.toUpright(w.x0, w.y0, w.x1, w.y1)),
      ]),
];

/// Itens de texto do pdf.js (caixas já em fração da página) para uma página.
PageText pdfItemsToPage(int number, List<String> strings, List<double> boxes) {
  final items = <TextItem>[];
  for (var i = 0; i < strings.length; i++) {
    final o = i * 4;
    if (o + 3 >= boxes.length) break;
    items.add(
      TextItem(
        strings[i],
        BoxRect(boxes[o], boxes[o + 1], boxes[o + 2], boxes[o + 3]),
      ),
    );
  }
  return PageText.fromItems(number, items);
}

/// Há uma MRZ à vista nas linhas da passagem de texto (para decidir correr
/// a passagem da MRZ quando o tipo ainda não foi reconhecido).
bool hasMrzHint(Iterable<String> lines) {
  for (final l in lines) {
    if (looksLikeMrzLine(l)) return true;
    if ('<'.allMatches(l).length >= 5) return true;
  }
  return false;
}

/// Reescreve as caixas de uma leitura (campos e coberturas), por página.
ReadingResult mapResultBoxes(
  ReadingResult r,
  BoxRect? Function(int page, BoxRect box) map,
) {
  BoxRect? m(int page, BoxRect? b) => b == null ? null : map(page, b);
  return ReadingResult(
    docType: r.docType,
    status: r.status,
    method: r.method,
    fields: [
      for (final f in r.fields)
        ExtractedField(
          key: f.key,
          value: f.value,
          method: f.method,
          page: f.page,
          box: m(f.page, f.box),
          label: f.label,
          valid: f.valid,
          validator: f.validator,
        ),
    ],
    coverages: [
      for (final c in r.coverages)
        ExtractedCoverage(
          readLabel: c.readLabel,
          canonicalKey: c.canonicalKey,
          capital: c.capital,
          franchise: c.franchise,
          page: c.page,
          box: m(c.page, c.box),
        ),
    ],
    insurerKey: r.insurerKey,
    insurerName: r.insurerName,
    ccEvidence: r.ccEvidence,
    warnings: r.warnings,
  );
}

/// Campos-chave por tipo: a carta e o DUA em foto repetem o OCR com outra
/// segmentação até os terem todos (spike, secção 5).
const Map<String, List<String>> keyFieldsByDocType = {
  'dua': [
    'veiculo.matricula',
    'veiculo.marca_modelo',
    'veiculo.data_matricula',
  ],
  'carta_frente': [
    'tomador.nome_completo',
    'tomador.data_nascimento',
    'carta.validade',
    'carta.numero',
  ],
  'carta_verso': ['carta.data_categoria_b'],
  'carta': [
    'tomador.nome_completo',
    'tomador.data_nascimento',
    'carta.validade',
    'carta.numero',
    'carta.data_categoria_b',
  ],
};

int keyFieldsFound(ReadingResult r) {
  final keys = keyFieldsByDocType[r.docType];
  if (keys == null) return r.fields.length;
  return keys.where((k) => r.field(k) != null).length;
}

bool hasAllKeyFields(ReadingResult r) {
  final keys = keyFieldsByDocType[r.docType];
  if (keys == null) return false;
  return keys.every((k) => r.field(k) != null);
}

/// Junta as leituras de várias passagens do OCR do mesmo ficheiro (carta e
/// DUA em foto): campo igual em todas fica; leituras válidas diferentes da
/// mesma chave ficam vazias (errado é pior do que vazio) com o aviso
/// `leitura_incerta:<chave>`. O motor nunca escolhe entre valores válidos.
ReadingResult mergeOcrPasses(List<ReadingResult> passes) {
  final read = passes.where((p) => p.fields.isNotEmpty).toList();
  if (read.isEmpty) {
    return passes.isEmpty ? ReadingResult.empty('desconhecido') : passes.first;
  }
  // Por chave: valores válidos e inválidos (falharam o formato ou o
  // checksum), pela ordem em que apareceram.
  final valid = <String, Map<String, ExtractedField>>{};
  final invalid = <String, Map<String, ExtractedField>>{};
  final order = <String>[];
  for (final p in read) {
    for (final f in p.fields) {
      if (!valid.containsKey(f.key)) {
        order.add(f.key);
        valid[f.key] = {};
        invalid[f.key] = {};
      }
      (f.valid ? valid : invalid)[f.key]!.putIfAbsent(f.value, () => f);
    }
  }
  final fields = <ExtractedField>[];
  final warnings = <String>{for (final p in read) ...p.warnings};
  for (final k in order) {
    final v = valid[k]!;
    final x = invalid[k]!;
    if (v.length == 1) {
      // Um só valor válido: uma leitura inválida noutra passagem não o anula.
      fields.add(v.values.first);
    } else if (v.isEmpty && x.length == 1) {
      fields.add(x.values.first);
    } else {
      warnings.add('leitura_incerta:$k');
    }
  }
  // Tipo: o da passagem que leu mais campos-chave ('carta' junta os dois lados).
  var best = read.first;
  for (final p in read) {
    if (p.docType == 'carta' && best.docType != 'carta') {
      best = p;
    } else if (keyFieldsFound(p) > keyFieldsFound(best) &&
        best.docType != 'carta') {
      best = p;
    }
  }
  return ReadingResult(
    docType: best.docType,
    status: fields.isEmpty ? ReadingStatus.semLeitura : ReadingStatus.lido,
    method: fields.isEmpty ? null : ReadMethod.ocrPhoto,
    fields: fields,
    coverages: best.coverages,
    insurerKey: best.insurerKey,
    insurerName: best.insurerName,
    ccEvidence: best.ccEvidence,
    warnings: warnings.toList(),
  );
}
