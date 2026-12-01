// Validadores e normalizadores no formato canónico que o servidor valida
// (ver o cabeçalho da migração 20261201120000_004a_review_sheet.sql).
// Dart puro.

/// Validadores (devolvem true se o valor é aceite).
class Validators {
  const Validators._();

  /// NIF: 9 dígitos com dígito de controlo (mod 11), como no servidor.
  static bool nif(String v) {
    if (!RegExp(r'^[0-9]{9}$').hasMatch(v)) return false;
    var sum = 0;
    for (var i = 0; i < 8; i++) {
      sum += int.parse(v[i]) * (9 - i);
    }
    var c = 11 - (sum % 11);
    if (c >= 10) c = 0;
    return c == int.parse(v[8]);
  }

  /// IBAN: comprimento por país (PT = 25), mod 97 = 1.
  static bool iban(String raw) {
    final v = raw.replaceAll(RegExp(r'\s'), '').toUpperCase();
    if (!RegExp(r'^[A-Z]{2}[0-9]{2}[A-Z0-9]{11,30}$').hasMatch(v)) return false;
    if (v.startsWith('PT') && v.length != 25) return false;
    final r = v.substring(4) + v.substring(0, 4);
    var rem = 0;
    for (final ch in r.codeUnits) {
      final s = ch >= 65 ? (ch - 55).toString() : String.fromCharCode(ch);
      for (final d in s.codeUnits) {
        rem = (rem * 10 + (d - 48)) % 97;
      }
    }
    return rem == 1;
  }

  /// Matrícula portuguesa com hífenes e maiúsculas (4 formatos).
  static bool matricula(String v) => RegExp(
    r'^([A-Z]{2}-[0-9]{2}-[0-9]{2}|[0-9]{2}-[0-9]{2}-[A-Z]{2}|'
    r'[0-9]{2}-[A-Z]{2}-[0-9]{2}|[A-Z]{2}-[0-9]{2}-[A-Z]{2})$',
  ).hasMatch(v);

  /// VIN: 17 caracteres sem I, O, Q.
  static bool vin(String v) => RegExp(r'^[A-HJ-NPR-Z0-9]{17}$').hasMatch(v);

  /// Data canónica dd/mm/aaaa, existente, ano 1900..2100.
  static bool date(String v) => parseCanonicalDate(v) != null;

  static bool euro(String v) =>
      RegExp(r'^[0-9]{1,12}(,[0-9]{2})?$').hasMatch(v);
  static bool decimal(String v) =>
      RegExp(r'^[0-9]{1,9}(,[0-9]{1,2})?$').hasMatch(v);
  static bool integer(String v) => RegExp(r'^[0-9]{1,6}$').hasMatch(v);

  /// Ano 1800..ano seguinte.
  static bool year(String v, {DateTime? now}) {
    if (!RegExp(r'^[0-9]{4}$').hasMatch(v)) return false;
    final y = int.parse(v);
    return y >= 1800 && y <= (now ?? DateTime.now()).year + 1;
  }

  static bool simNao(String v) => v == 'sim' || v == 'nao';
  static bool email(String v) =>
      RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(v) && v.length <= 320;
  static bool phone(String v) => RegExp(r'^\+?[0-9]{9,15}$').hasMatch(v);

  /// Espelho do `private.value_is_valid` do servidor: o que o servidor aceita
  /// para o `validator` do campo. Sem validador = true.
  static bool serverAccepts(String? validator, String value, {DateTime? now}) {
    switch (validator) {
      case null:
        return true;
      case 'nif':
        return nif(value);
      case 'date':
        return date(value);
      case 'euro':
        return euro(value);
      case 'decimal':
        return decimal(value);
      case 'int':
        return integer(value);
      case 'year':
        return year(value, now: now);
      case 'matricula':
        return matricula(value);
      case 'vin':
        return vin(value);
      case 'sim_nao':
        return simNao(value);
      case 'email':
        return email(value);
      case 'phone':
        return phone(value);
    }
    return false;
  }
}

/// Valida e devolve a data de um texto dd/mm/aaaa (1900..2100), ou null.
DateTime? parseCanonicalDate(String v) {
  final m = RegExp(r'^([0-9]{2})/([0-9]{2})/([0-9]{4})$').firstMatch(v);
  if (m == null) return null;
  final d = int.parse(m[1]!);
  final mo = int.parse(m[2]!);
  final y = int.parse(m[3]!);
  if (y < 1900 || y > 2100 || mo < 1 || mo > 12 || d < 1) return null;
  final dt = DateTime.utc(y, mo, d);
  if (dt.month != mo || dt.day != d) return null;
  return dt;
}

String two(int n) => n.toString().padLeft(2, '0');

String formatDate(DateTime d) => '${two(d.day)}/${two(d.month)}/${d.year}';

/// Procura a primeira data num texto (dd/mm/aaaa, dd-mm-aaaa, dd.mm.aaaa,
/// dd mm aaaa ou aaaa-mm-dd) e devolve-a no formato canónico dd/mm/aaaa.
/// Se o padrão existe mas a data é impossível, devolve-a formatada na mesma
/// (para o servidor a recusar e ficar candidato inválido): `valid` = false.
({String value, bool valid, int start, int end})? findDate(String text) {
  final iso = RegExp(
    r'(?<![0-9])((?:19|20)[0-9]{2})-([0-9]{2})-([0-9]{2})(?![0-9])',
  ).firstMatch(text);
  final dmy = RegExp(
    r'(?<![0-9])([0-9]{1,2})\s?[/.\- ]\s?([0-9]{1,2})\s?[/.\- ]\s?((?:19|20)[0-9]{2})(?![0-9])',
  ).firstMatch(text);
  RegExpMatch? m;
  var isIso = false;
  if (iso != null && (dmy == null || iso.start <= dmy.start)) {
    m = iso;
    isIso = true;
  } else {
    m = dmy;
  }
  if (m == null) return null;
  final d = int.parse(isIso ? m[3]! : m[1]!);
  final mo = int.parse(m[2]!);
  final y = int.parse(isIso ? m[1]! : m[3]!);
  final s = '${two(d)}/${two(mo)}/${y.toString().padLeft(4, '0')}';
  return (value: s, valid: Validators.date(s), start: m.start, end: m.end);
}

/// Normaliza um montante ("185.000,00 €", "412,37 €", "185 000 €") para o
/// formato canónico do servidor ("185000,00", "412,37", "185000"). Devolve
/// null se não houver número. Não corrige decimais fora de 0 ou 2 casas
/// (o servidor recusa e fica candidato inválido).
({String value, int start, int end})? findEuro(String text) {
  final m = RegExp(
    r'(?<![0-9A-Za-z])([0-9]{1,3}(?:[. ][0-9]{3})+|[0-9]+)(?:,([0-9]+)|\.([0-9]{1,2})(?![0-9]))?(?![0-9])',
  ).firstMatch(text);
  if (m == null) return null;
  final whole = m[1]!.replaceAll(RegExp(r'[. ]'), '');
  final dec = m[2] ?? m[3];
  final v = dec == null ? whole : '$whole,$dec';
  return (value: v, start: m.start, end: m.end);
}

/// "85,50 m2" -> "85,5"; "85" -> "85"; "85.5" -> "85,5". Sem número: null.
String? normalizeDecimal(String text) {
  final m = RegExp(r'([0-9]+)(?:[,.]([0-9]+))?').firstMatch(text);
  if (m == null) return null;
  var dec = m[2];
  if (dec != null) {
    if (dec.length <= 2) {
      dec = dec.replaceFirst(RegExp(r'0+$'), '');
    }
  }
  return dec == null || dec.isEmpty ? m[1] : '${m[1]},$dec';
}

/// Normaliza uma matrícula lida ("45xy12", "45 XY 12") para "45-XY-12" se
/// tiver 6 caracteres alfanuméricos num dos 4 formatos; senão null.
String? normalizeMatricula(String raw) {
  final c = raw.toUpperCase().replaceAll(RegExp(r'[^A-Z0-9]'), '');
  if (c.length != 6) return null;
  final t = '${c.substring(0, 2)}-${c.substring(2, 4)}-${c.substring(4)}';
  return Validators.matricula(t) ? t : null;
}

/// Procura uma matrícula portuguesa num texto.
String? findMatricula(String text) {
  final up = foldUpper(text);
  for (final m in RegExp(
    r'(?<![A-Z0-9])([A-Z0-9]{2})[- ]?([A-Z0-9]{2})[- ]?([A-Z0-9]{2})(?![A-Z0-9])',
  ).allMatches(up)) {
    final t = '${m[1]}-${m[2]}-${m[3]}';
    if (Validators.matricula(t)) return t;
  }
  return null;
}

/// VIN: maiúsculas, sem espaços. Só devolve se tiver 17 caracteres e
/// cumprir o formato (sem corrigir O/I, que não são válidos num VIN).
String? normalizeVinCandidate(String raw) {
  final c = raw.toUpperCase().replaceAll(RegExp(r'[^A-Z0-9]'), '');
  return c.isEmpty ? null : c;
}

const _fold = {
  'á': 'a',
  'à': 'a',
  'â': 'a',
  'ã': 'a',
  'ä': 'a',
  'å': 'a',
  'ª': 'a',
  'é': 'e',
  'è': 'e',
  'ê': 'e',
  'ë': 'e',
  'í': 'i',
  'ì': 'i',
  'î': 'i',
  'ï': 'i',
  'ó': 'o',
  'ò': 'o',
  'ô': 'o',
  'õ': 'o',
  'ö': 'o',
  'º': 'o',
  '°': 'o',
  'ú': 'u',
  'ù': 'u',
  'û': 'u',
  'ü': 'u',
  'ç': 'c',
  'ñ': 'n',
  'Á': 'a',
  'À': 'a',
  'Â': 'a',
  'Ã': 'a',
  'Ä': 'a',
  'É': 'e',
  'È': 'e',
  'Ê': 'e',
  'Ë': 'e',
  'Í': 'i',
  'Ì': 'i',
  'Î': 'i',
  'Ï': 'i',
  'Ó': 'o',
  'Ò': 'o',
  'Ô': 'o',
  'Õ': 'o',
  'Ö': 'o',
  'Ú': 'u',
  'Ù': 'u',
  'Û': 'u',
  'Ü': 'u',
  'Ç': 'c',
  'Ñ': 'n',
  ' ': ' ',
  '’': "'",
  '–': '-',
  '—': '-',
  '«': '<',
  '‹': '<',
};

/// Minúsculas sem acentos, mantendo o comprimento (índices alinhados com o
/// texto original). `º` e `ª` dão `o` e `a`.
String fold(String s) {
  final b = StringBuffer();
  for (final r in s.runes) {
    final ch = String.fromCharCode(r);
    b.write(_fold[ch] ?? ch.toLowerCase());
  }
  final out = b.toString();
  return out.length == s.length ? out : s.toLowerCase();
}

String foldUpper(String s) => fold(s).toUpperCase();

/// Para comparar nomes: dobra, tira pontuação e devolve os tokens (sem
/// partículas de, da, do, dos, das, e).
List<String> nameTokens(String s) {
  final t = fold(s)
      .replaceAll(RegExp(r"[^a-z0-9 ]"), ' ')
      .split(RegExp(r'\s+'))
      .where(
        (e) =>
            e.isNotEmpty && !{'de', 'da', 'do', 'dos', 'das', 'e'}.contains(e),
      )
      .toList();
  t.sort();
  return t;
}

/// Os dois nomes têm os mesmos tokens (ordem e acentos ignorados).
bool sameName(String a, String b) {
  final x = nameTokens(a);
  final y = nameTokens(b);
  if (x.isEmpty || y.isEmpty || x.length != y.length) return false;
  for (var i = 0; i < x.length; i++) {
    if (x[i] != y[i]) return false;
  }
  return true;
}

/// Compara valores de texto livre como o servidor (minúsculas, espaços).
String normCompare(String v) =>
    v.trim().toLowerCase().replaceAll(RegExp(r'\s+'), ' ');
