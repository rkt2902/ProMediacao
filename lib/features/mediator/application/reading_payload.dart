// Regras puras da leitura do mediador (004a): ordem dos valores repetidos no
// `p_reading`, itens Dado → campos da ficha (3.5) e o que se lê.

import '../../extraction/extraction.dart';
import '../../requests/domain/document_hints.dart';
import '../../requests/domain/request_models.dart';
import '../../requests/domain/response_models.dart';
import '../domain/form_models.dart';

bool _accented(String s) => s.runes.any((r) => r > 127);

/// `p_reading` pronto a gravar (`save_document_reading`, 004a2):
/// - sem `lido`, sem campos nem coberturas (o servidor recusa-os);
/// - a mesma chave repetida (frente do CC e MRZ): o valor preferido vai
///   primeiro, porque o servidor guarda a primeira ocorrência quando os
///   valores são iguais sem acentos (o da frente, com acentos, ganha).
Map<String, Object?> readingPayload(ReadingResult result) {
  final p = result.toPayload();
  if (result.status != ReadingStatus.lido) {
    return {
      'status': p['status'],
      if (p['doc_type'] != null) 'doc_type': p['doc_type'],
      if (p['method'] != null) 'method': p['method'],
      'fields': const <Object>[],
      'coverages': const <Object>[],
    };
  }
  final fields = [
    for (final f in (p['fields'] as List? ?? const []))
      if (f is Map<String, Object?>) f,
  ];
  return {...p, 'fields': preferredFieldOrder(fields)};
}

/// Agrupa pela primeira aparição de cada chave e, dentro da chave, põe
/// primeiro os valores com acentos (ordem estável no resto).
List<Map<String, Object?>> preferredFieldOrder(
  List<Map<String, Object?>> fields,
) {
  final order = <String>[];
  final byKey = <String, List<Map<String, Object?>>>{};
  for (final f in fields) {
    final k = '${f['key']}';
    if (!byKey.containsKey(k)) order.add(k);
    (byKey[k] ??= []).add(f);
  }
  return [
    for (final k in order) ...[
      for (final f in byKey[k]!)
        if (_accented('${f['value']}')) f,
      for (final f in byKey[k]!)
        if (!_accented('${f['value']}')) f,
    ],
  ];
}

/// Tira do `p_reading` a chave (ou o índice) recusada em `invalid_field`.
/// Null se não houver o que tirar.
Map<String, Object?>? withoutInvalidField(
  Map<String, Object?> payload,
  String? keyOrIndex,
) {
  if (keyOrIndex == null) return null;
  final fields = [
    for (final f in (payload['fields'] as List? ?? const []))
      if (f is Map<String, Object?>) f,
  ];
  final index = int.tryParse(keyOrIndex);
  final kept = <Map<String, Object?>>[
    for (var i = 0; i < fields.length; i++)
      if (index != null ? i != index : fields[i]['key'] != keyOrIndex)
        fields[i],
  ];
  if (kept.length == fields.length) return null;
  return {...payload, 'fields': kept};
}

/// O ficheiro tem leitura automática (PDF ou imagem que o bucket aceita).
bool isReadableFile(ResponseFile f) =>
    !f.removed &&
    (f.mimeType == FileMime.pdf ||
        f.mimeType == FileMime.jpeg ||
        f.mimeType == FileMime.png);

String _withoutParens(String s) =>
    s.replaceAll(RegExp(r'\([^)]*\)'), ' ').replaceAll(RegExp(r'\s+'), ' ');

/// 3.5: cada item Dado com resposta que corresponde a um campo da ficha.
/// Nos outros 10 tipos, `pedido.item_<N>` pela posição; nos 3 tipos com
/// campos, o rótulo do campo mais comprido com que o rótulo do item começa
/// ("Morada do risco, se diferente…" → Morada do risco). Sem campo: fica em
/// "Observações do cliente" (não se copia).
List<ClientAnswerMapping> clientAnswerMappings(
  List<ResponseRow> rows,
  List<FormFieldRow> fields,
) {
  final keys = {for (final f in fields) f.fieldKey};
  final labels = [
    for (final f in fields)
      if (!f.fieldKey.startsWith('pedido.'))
        (key: f.fieldKey, label: foldLabel(_withoutParens(f.label))),
  ]..sort((a, b) => b.label.length.compareTo(a.label.length));
  final out = <ClientAnswerMapping>[];
  final used = <String>{};
  for (final r in rows) {
    final id = r.requestItemId;
    if (id == null || r.itemKind != ItemKind.data) continue;
    if ((r.textValue ?? '').trim().isEmpty) continue;
    final byPosition = 'pedido.item_${r.position}';
    String? key;
    if (keys.contains(byPosition)) {
      key = byPosition;
    } else {
      final item = foldLabel(r.label ?? '');
      for (final l in labels) {
        if (l.label.isEmpty) continue;
        if (item == l.label ||
            item.startsWith('${l.label} ') ||
            item.startsWith('${l.label},')) {
          key = l.key;
          break;
        }
      }
    }
    if (key == null || !used.add(key)) continue;
    out.add(ClientAnswerMapping(id, key));
  }
  return out;
}

/// Texto do cliente por chave (para o cruzamento, `clientFieldsResult`).
Map<String, String> clientValues(
  List<ResponseRow> rows,
  List<ClientAnswerMapping> map,
) => {
  for (final m in map)
    for (final r in rows)
      if (r.requestItemId == m.itemId && r.textValue != null)
        m.fieldKey: r.textValue!.trim(),
};

/// Chave da seguradora (`knownInsurers`) pelo nome escrito ou escolhido no
/// campo "Seguradora" (D5). Null = não reconhecida.
String? insurerKeyFor(String? name) {
  if (name == null || name.trim().isEmpty) return null;
  final n = foldLabel(name);
  for (final i in knownInsurers) {
    if (foldLabel(i.name) == n || i.key == n) return i.key;
    for (final a in i.aliases) {
      if (foldLabel(a) == n) return i.key;
    }
  }
  return null;
}
