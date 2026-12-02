// Chaves da ficha usadas pelo motor, validadores do servidor por chave, e
// normalização do valor lido por tipo.

import 'validators.dart';

/// Validador do servidor (`form_field_defs.validator`) das chaves que o motor
/// preenche. Chaves ausentes = sem validador.
const Map<String, String> fieldValidator = {
  'tomador.nif': 'nif',
  'tomador.data_nascimento': 'date',
  'tomador.doc_validade': 'date',
  'apolice.data_inicio': 'date',
  'apolice.data_fim': 'date',
  'apolice.premio': 'euro',
  'veiculo.matricula': 'matricula',
  'veiculo.vin': 'vin',
  'veiculo.data_matricula': 'date',
  'carta.data_emissao': 'date',
  'carta.validade': 'date',
  'carta.data_categoria_b': 'date',
  'sinistralidade.anos_sem_sinistros': 'int',
  'sinistralidade.sinistros_culpa': 'int',
  'sinistralidade.data_emissao': 'date',
  'imovel.area_m2': 'decimal',
  'imovel.ano_construcao': 'year',
  'imovel.capital_edificio': 'euro',
  'imovel.capital_recheio': 'euro',
  'vida.capital': 'euro',
  'vida.prazo_anos': 'int',
};

enum ValueKind {
  text,
  date,
  euro,
  decimal,
  integer,
  year,
  nif,
  matricula,
  vin,
  digits,
  area,
  years,
  address,
}

class ParsedValue {
  const ParsedValue(this.value, this.valid);
  final String value;
  final bool valid;
}

String _tidy(String s) => s
    .replaceAll(RegExp(r'\s+'), ' ')
    .replaceAll(RegExp(r'^[\s:;,\-–—_.]+|[\s:;,\-–—_]+$'), '')
    .trim();

/// Lê o valor de um texto conforme o tipo. Null = nada que se pareça com o tipo.
ParsedValue? parseValue(ValueKind kind, String raw, {DateTime? now}) {
  final t = raw.trim();
  if (t.isEmpty) return null;
  switch (kind) {
    case ValueKind.text:
      final v = _tidy(t);
      return v.isEmpty ? null : ParsedValue(v, true);
    case ValueKind.date:
      final d = findDate(t);
      return d == null ? null : ParsedValue(d.value, d.valid);
    case ValueKind.euro:
      final e = findEuro(t);
      if (e == null) return null;
      return ParsedValue(e.value, Validators.euro(e.value));
    case ValueKind.decimal:
      final d = normalizeDecimal(t);
      return d == null ? null : ParsedValue(d, Validators.decimal(d));
    case ValueKind.area:
      final d = normalizeDecimal(t);
      if (d == null) return null;
      final n = double.tryParse(d.replaceAll(',', '.')) ?? 0;
      return ParsedValue(d, Validators.decimal(d) && n >= 5 && n <= 100000);
    case ValueKind.address:
      final a = _tidy(t);
      return (a.length >= 6 && RegExp(r'[0-9]').hasMatch(a))
          ? ParsedValue(a, true)
          : null;
    case ValueKind.integer:
      if (RegExp(r'^(nenhum|nenhuma|zero)\b').hasMatch(fold(t))) {
        return const ParsedValue('0', true);
      }
      final m = RegExp(r'(?<![0-9])([0-9]+)(?![0-9])').firstMatch(t);
      return m == null ? null : ParsedValue(m[1]!, Validators.integer(m[1]!));
    case ValueKind.years:
      // "20 anos" -> 20; "240 meses" -> 20 se for múltiplo de 12.
      final m = RegExp(
        r'([0-9]+)\s*(anos?|meses|mes)?',
        caseSensitive: false,
      ).firstMatch(t);
      if (m == null) return null;
      var n = int.parse(m[1]!);
      final unit = (m[2] ?? '').toLowerCase();
      if (unit.startsWith('mes')) {
        if (n % 12 != 0) return ParsedValue(m[1]!, false);
        n ~/= 12;
      }
      final v = n.toString();
      return ParsedValue(v, Validators.integer(v) && n >= 1 && n <= 100);
    case ValueKind.year:
      final m = RegExp(r'(?<![0-9])([12][0-9]{3})(?![0-9])').firstMatch(t);
      if (m == null) return null;
      return ParsedValue(m[1]!, Validators.year(m[1]!, now: now));
    case ValueKind.nif:
      final digits = t.replaceAll(RegExp(r'[\s.]'), '');
      final m = RegExp(r'(?<![0-9])([0-9]{9})(?![0-9])').firstMatch(digits);
      if (m == null) return null;
      return ParsedValue(m[1]!, Validators.nif(m[1]!));
    case ValueKind.matricula:
      final p = findMatricula(t);
      if (p != null) return ParsedValue(p, true);
      final c = t.toUpperCase().replaceAll(RegExp(r'[^A-Z0-9-]'), '');
      return c.length >= 5 && c.length <= 10 ? ParsedValue(c, false) : null;
    case ValueKind.vin:
      final c = normalizeVinCandidate(t);
      return c == null ? null : ParsedValue(c, Validators.vin(c));
    case ValueKind.digits:
      final c = t.replaceAll(RegExp(r'[\s.\-]'), '');
      return RegExp(r'^[0-9]{8,12}$').hasMatch(c) ? ParsedValue(c, true) : null;
  }
}
