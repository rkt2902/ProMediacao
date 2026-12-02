// MRZ TD1 (3 linhas de 30 caracteres, Cartão de Cidadão): dígitos de
// controlo 7-3-1, correções de confusões do OCR por posição, campos.
// Portado do spike (spike/004_extraction/web/cc.js).

import 'validators.dart';

/// Resultado da leitura de uma MRZ TD1.
class MrzResult {
  const MrzResult({
    required this.line1,
    required this.line2,
    required this.line3,
    required this.docOk,
    required this.dobOk,
    required this.expiryOk,
    required this.compositeOk,
    this.docNumber,
    this.birthDate,
    this.expiryDate,
    this.sex,
    this.nationality,
    this.surname,
    this.givenNames,
  });

  final String line1;
  final String line2;
  final String line3;
  final bool docOk;
  final bool dobOk;
  final bool expiryOk;
  final bool compositeOk;

  /// Número do documento (linha 1, posições 5 a 13, sem `<`).
  final String? docNumber;

  /// dd/mm/aaaa
  final String? birthDate;

  /// dd/mm/aaaa
  final String? expiryDate;
  final String? sex;
  final String? nationality;
  final String? surname;
  final String? givenNames;

  /// Validada: os dígitos de controlo do n.º do documento, da data de
  /// nascimento e da validade batem (são os que protegem os campos lidos).
  bool get valid => docOk && dobOk && expiryOk;

  /// Também o dígito composto bate.
  bool get strict => valid && compositeOk;

  /// Nome na ordem "nomes apelidos".
  String? get fullName {
    final g = givenNames?.trim() ?? '';
    final s = surname?.trim() ?? '';
    final r = [g, s].where((e) => e.isNotEmpty).join(' ');
    return r.isEmpty ? null : r;
  }

  /// Fora de validade em `now` (só faz sentido com `valid`).
  bool isExpired(DateTime now) {
    final d = expiryDate == null ? null : parseCanonicalDate(expiryDate!);
    if (d == null) return false;
    final today = DateTime.utc(now.year, now.month, now.day);
    return d.isBefore(today);
  }
}

const _w731 = [7, 3, 1];

/// Dígito de controlo ICAO 9303 (pesos 7-3-1).
String checkDigit(String s) {
  var t = 0;
  for (var i = 0; i < s.length; i++) {
    final c = s.codeUnitAt(i);
    int v;
    if (c >= 48 && c <= 57) {
      v = c - 48;
    } else if (c >= 65 && c <= 90) {
      v = c - 55;
    } else {
      v = 0;
    }
    t += v * _w731[i % 3];
  }
  return (t % 10).toString();
}

const _toDigitMap = {
  'O': '0',
  'Q': '0',
  'D': '0',
  'I': '1',
  'L': '1',
  'Z': '2',
  'S': '5',
  'B': '8',
  'G': '6',
  'T': '7',
  'A': '4',
  'E': '3',
  'H': '4',
  'U': '0',
  'C': '0',
};
const _toAlphaMap = {
  '0': 'O',
  '1': 'I',
  '2': 'Z',
  '5': 'S',
  '8': 'B',
  '6': 'G',
};

String _toDigit(String c) => _toDigitMap[c] ?? c;
String _toAlpha(String c) => _toAlphaMap[c] ?? c;

String _clean(String s) => s
    .toUpperCase()
    .replaceAll('«', '<')
    .replaceAll('‹', '<')
    .replaceAll(RegExp(r'[^A-Z0-9<]'), '');

String _fit(String l, [int n = 30]) =>
    l.length == n ? l : (l.length > n ? l.substring(0, n) : l.padRight(n, '<'));

/// Linhas que parecem MRZ (para o aviso "MRZ ilegível": viu-se mas não validou).
bool looksLikeMrzLine(String raw) {
  final c = _clean(raw);
  return c.length >= 26 && c.length <= 34 && '<'.allMatches(c).length >= 3;
}

/// Procura a melhor MRZ TD1 nas linhas dadas. Devolve null se não houver
/// três linhas candidatas; devolve sempre o melhor candidato (verificar
/// `valid`).
MrzResult? parseTd1(List<String> rawLines, {DateTime? now}) {
  final cands = rawLines
      .map(_clean)
      .where((l) => l.length >= 26 && l.length <= 34)
      .toList();
  if (cands.length < 3) return null;

  int? bestScore;
  List<String>? best;
  late bool bDoc, bDob, bExp, bAll;

  for (final r1 in cands) {
    if (!RegExp(r'^[I1L][A-Z<]').hasMatch(r1)) continue;
    for (final r2 in cands) {
      if (r2 == r1) continue;
      for (final r3 in cands) {
        if (r3 == r1 || r3 == r2) continue;
        if (!r3.contains('<')) continue;
        var l1 = _fit(r1);
        var l2 = _fit(r2);
        var l3 = _fit(r3);
        // linha 1: posições 14.. (dígito de controlo e opcionais) — nada
        // a corrigir aqui; o n.º do documento fica como está (alfanumérico).
        final a2 = l2.split('');
        for (final i in [0, 1, 2, 3, 4, 5, 6, 8, 9, 10, 11, 12, 13, 14, 29]) {
          a2[i] = _toDigit(a2[i]);
        }
        for (final i in [15, 16, 17]) {
          a2[i] = _toAlpha(a2[i]);
        }
        l2 = a2.join();
        l3 = l3
            .split('')
            .map((c) => RegExp(r'[0-9]').hasMatch(c) ? _toAlpha(c) : c)
            .join();
        final okDoc = checkDigit(l1.substring(5, 14)) == l1[14];
        final okDob = checkDigit(l2.substring(0, 6)) == l2[6];
        final okExp = checkDigit(l2.substring(8, 14)) == l2[14];
        final okAll =
            checkDigit(
              l1.substring(5, 30) +
                  l2.substring(0, 7) +
                  l2.substring(8, 15) +
                  l2.substring(18, 29),
            ) ==
            l2[29];
        final score =
            2 * ((okDoc ? 1 : 0) + (okDob ? 1 : 0) + (okExp ? 1 : 0)) +
            (okAll ? 1 : 0);
        if (bestScore == null || score > bestScore) {
          bestScore = score;
          best = [l1, l2, l3];
          bDoc = okDoc;
          bDob = okDob;
          bExp = okExp;
          bAll = okAll;
        }
      }
    }
  }
  if (best == null) return null;
  final l1 = best[0];
  final l2 = best[1];
  final l3 = best[2];
  final valid = bDoc && bDob && bExp;
  if (!valid) {
    return MrzResult(
      line1: l1,
      line2: l2,
      line3: l3,
      docOk: bDoc,
      dobOk: bDob,
      expiryOk: bExp,
      compositeOk: bAll,
    );
  }
  final today = now ?? DateTime.now();
  final curYY = today.year % 100;
  final yy = int.parse(l2.substring(0, 2));
  final ey = int.parse(l2.substring(8, 10));
  final by = yy > curYY ? 1900 + yy : 2000 + yy;
  final birth = '${l2.substring(4, 6)}/${l2.substring(2, 4)}/$by';
  final expiry = '${l2.substring(12, 14)}/${l2.substring(10, 12)}/${2000 + ey}';
  final nameParts = l3.split(RegExp(r'<<+'));
  String sp(String s) =>
      s.replaceAll('<', ' ').trim().replaceAll(RegExp(r'\s+'), ' ');
  final surname = nameParts.isNotEmpty ? sp(nameParts[0]) : '';
  final given = nameParts.length > 1 ? sp(nameParts.sublist(1).join(' ')) : '';
  final sexChar = l2[7];
  return MrzResult(
    line1: l1,
    line2: l2,
    line3: l3,
    docOk: bDoc,
    dobOk: bDob,
    expiryOk: bExp,
    compositeOk: bAll,
    docNumber: l1.substring(5, 14).replaceAll('<', ''),
    birthDate: Validators.date(birth) ? birth : null,
    expiryDate: Validators.date(expiry) ? expiry : null,
    sex: (sexChar == 'M' || sexChar == 'F') ? sexChar : null,
    nationality: l2.substring(15, 18).replaceAll('<', ''),
    surname: surname,
    givenNames: given,
  );
}
