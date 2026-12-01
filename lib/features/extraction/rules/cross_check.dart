// Cruzamento entre documentos e conflitos (3.8, 4.18, 4.25).
// Compara os valores válidos de cada chave entre todos os ficheiros lidos
// (e o texto do cliente): carta <-> CC (nome, data de nascimento), DUA <->
// condições particulares/texto do cliente (matrícula, VIN, marca/modelo), CC
// frente <-> MRZ. DUA <-> carta não se cruza (não partilham chaves). Nunca se
// escolhe um valor sozinho.
//
// Valores iguais mas escritos de forma diferente (acentos, maiúsculas,
// ordem dos nomes) NÃO são conflito; `harmonized` reescreve-os para o mesmo
// texto, porque o servidor só compara por minúsculas e espaços.

import 'reading_result.dart';
import 'validators.dart';

class ConflictValue {
  const ConflictValue(this.value, this.docType, this.method, this.resultIndex);
  final String value;
  final String docType;
  final ReadMethod method;
  final int resultIndex;
}

class CrossConflict {
  const CrossConflict(this.key, this.values);
  final String key;
  final List<ConflictValue> values;
}

class CrossCheckOutcome {
  const CrossCheckOutcome(this.conflicts, this.harmonized);
  final List<CrossConflict> conflicts;
  final List<ReadingResult> harmonized;
  bool get hasConflicts => conflicts.isNotEmpty;
}

/// Resultado "documento" para o texto escrito pelo cliente (itens Dado), para
/// entrar no cruzamento. `values` = chave da ficha -> texto.
ReadingResult clientFieldsResult(Map<String, String> values) => ReadingResult(
  docType: 'cliente',
  status: ReadingStatus.lido,
  fields: [
    for (final e in values.entries)
      if (e.value.trim().isNotEmpty)
        ExtractedField(
          key: e.key,
          value: e.value.trim(),
          method: ReadMethod.pdfText,
        ),
  ],
);

bool _same(String key, String a, String b) {
  switch (key) {
    case 'tomador.nome_completo':
    case 'condutor.nome':
      return sameName(a, b);
    case 'veiculo.marca_modelo':
      return sameName(a, b);
    case 'veiculo.matricula':
    case 'veiculo.vin':
      return _alnum(a) == _alnum(b);
    case 'tomador.doc_numero':
      final x = _alnum(a), y = _alnum(b);
      return x.startsWith(y) || y.startsWith(x);
    default:
      return fold(normCompare(a)) == fold(normCompare(b));
  }
}

String _alnum(String s) => s.toUpperCase().replaceAll(RegExp(r'[^A-Z0-9]'), '');

bool _accented(String s) => s.runes.any((r) => r > 127);

CrossCheckOutcome crossCheck(List<ReadingResult> results) {
  // chave -> (índice do resultado, campo)
  final byKey = <String, List<(int, ExtractedField)>>{};
  for (var i = 0; i < results.length; i++) {
    for (final f in results[i].fields) {
      if (!f.valid || !f.serverAccepts) continue;
      byKey.putIfAbsent(f.key, () => []).add((i, f));
    }
  }
  final conflicts = <CrossConflict>[];
  final rewrite =
      <(int, String), String>{}; // (resultado, chave+valor) -> texto
  for (final e in byKey.entries) {
    final key = e.key;
    final items = e.value;
    if (items.length < 2) continue;
    // Classes de equivalência.
    final groups = <List<(int, ExtractedField)>>[];
    for (final it in items) {
      List<(int, ExtractedField)>? g;
      for (final cand in groups) {
        if (_same(key, cand.first.$2.value, it.$2.value)) {
          g = cand;
          break;
        }
      }
      if (g == null) {
        groups.add([it]);
      } else {
        g.add(it);
      }
    }
    if (groups.length > 1) {
      conflicts.add(
        CrossConflict(key, [
          for (final it in items)
            ConflictValue(
              it.$2.value,
              results[it.$1].docType,
              it.$2.method,
              it.$1,
            ),
        ]),
      );
      continue;
    }
    // Um só grupo: se os textos diferem, uniformiza (prefere o acentuado).
    final texts = items.map((i) => i.$2.value).toSet();
    if (texts.length > 1) {
      final pick = texts.firstWhere(
        _accented,
        orElse: () => items.first.$2.value,
      );
      for (final it in items) {
        if (it.$2.value != pick) {
          rewrite[(it.$1, '$key\u0000${it.$2.value}')] = pick;
        }
      }
    }
  }
  final harmonized = <ReadingResult>[];
  for (var i = 0; i < results.length; i++) {
    final r = results[i];
    final fields = [
      for (final f in r.fields)
        rewrite.containsKey((i, '${f.key}\u0000${f.value}'))
            ? f.copyWith(value: rewrite[(i, '${f.key}\u0000${f.value}')])
            : f,
    ];
    harmonized.add(r.copyWith(fields: fields));
  }
  return CrossCheckOutcome(conflicts, harmonized);
}
