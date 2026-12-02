// Leitura de campos por dicionário de rótulos (genérica, table-driven).

import 'field_values.dart';
import 'label_engine.dart';
import 'reading_result.dart';
import 'text_model.dart';

class FieldSpec {
  const FieldSpec(this.key, this.kind, this.labels, {this.multiLine = false});

  final String key;
  final ValueKind kind;
  final List<String> labels;
  final bool multiLine;
}

/// Tipo de valor por omissão de uma chave da ficha (para regras do escritório).
ValueKind kindForKey(String key) {
  switch (key) {
    case 'imovel.morada_risco':
    case 'tomador.morada':
      return ValueKind.address;
    case 'imovel.area_m2':
      return ValueKind.area;
    case 'vida.prazo_anos':
      return ValueKind.years;
    case 'tomador.nif':
      return ValueKind.nif;
  }
  switch (fieldValidator[key]) {
    case 'date':
      return ValueKind.date;
    case 'euro':
      return ValueKind.euro;
    case 'decimal':
      return ValueKind.decimal;
    case 'int':
      return ValueKind.integer;
    case 'year':
      return ValueKind.year;
    case 'matricula':
      return ValueKind.matricula;
    case 'vin':
      return ValueKind.vin;
  }
  return ValueKind.text;
}

class FieldReader {
  FieldReader(this.specs, {List<LabelEntry> stopLabels = const []})
    : _extra = stopLabels;

  final List<FieldSpec> specs;
  final List<LabelEntry> _extra;

  /// Lê todos os campos. `extraSpecs` acrescenta rótulos (regras do escritório).
  List<ExtractedField> read(
    DocText doc,
    ReadMethod method, {
    List<FieldSpec> extraSpecs = const [],
    DateTime? now,
  }) {
    final all = [...specs, ...extraSpecs];
    final byKey = <String, FieldSpec>{};
    final entries = <LabelEntry>[..._extra];
    for (final s in all) {
      byKey.putIfAbsent(s.key, () => s);
      for (final l in s.labels) {
        entries.add(LabelEntry(l, s.key));
      }
    }
    final engine = LabelEngine(
      entries,
      multiLineKeys: {
        for (final s in all)
          if (s.multiLine) s.key,
      },
    );
    final hits = engine.scan(doc);
    final out = <ExtractedField>[];
    final done = <String>{};
    final invalid = <String, ExtractedField>{};
    for (final h in hits) {
      final spec = byKey[h.key];
      if (spec == null || done.contains(spec.key)) continue;
      final pv = parseValue(spec.kind, h.value, now: now);
      if (pv == null) continue;
      final f = ExtractedField(
        key: spec.key,
        value: pv.value,
        method: method,
        page: h.page,
        box: h.valueBox,
        label: h.label,
        valid: pv.valid,
        validator: fieldValidator[spec.key],
      );
      if (pv.valid) {
        out.add(f);
        done.add(spec.key);
        invalid.remove(spec.key);
      } else {
        invalid.putIfAbsent(spec.key, () => f);
      }
    }
    out.addAll(invalid.values);
    return out;
  }
}
