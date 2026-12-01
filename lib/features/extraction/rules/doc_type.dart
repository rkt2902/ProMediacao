// Reconhecimento do tipo de documento pelo texto do próprio ficheiro (4.24),
// não pelo item onde foi carregado.

import 'mrz.dart';
import 'text_model.dart';
import 'validators.dart';

enum DocFamily {
  cc,
  cadernetaPredial,
  dua,
  cartaConducao,
  condicoesParticulares,
  sinistralidade,
  domicilioFiscal,
  unknown,
}

enum Confidence { none, low, medium, high }

class DocTypeGuess {
  const DocTypeGuess(this.family, this.confidence, this.scores);
  final DocFamily family;
  final Confidence confidence;
  final Map<DocFamily, int> scores;

  /// Alta confiança em ser outro tipo que o esperado: bloqueia (2.9). Só
  /// com confiança alta; senão nunca se diz "não parece".
  bool contradicts(DocFamily expected) =>
      confidence == Confidence.high &&
      family != expected &&
      family != DocFamily.unknown;
}

int _has(String f, List<(String, int)> terms) {
  var s = 0;
  for (final t in terms) {
    if (f.contains(t.$1)) s += t.$2;
  }
  return s;
}

DocTypeGuess recognizeDocType(DocText doc, {DateTime? now}) {
  final raw = doc.fullText;
  final f = fold(raw);
  final lines = doc.allLines.map((l) => l.text).toList();
  final scores = <DocFamily, int>{};

  var cc = _has(f, const [
    ('cartao de cidadao', 3),
    ('nacionalidade', 1),
    ('apelido', 1),
    ('data de nascimento', 1),
    ('given name', 1),
    ('documento n', 1),
    ('seguranca social', 1),
    ('utente de saude', 2),
    ('republica portuguesa', 1),
  ]);
  if (lines.where(looksLikeMrzLine).length >= 2) cc += 4;
  final mrz = parseTd1(lines, now: now);
  if (mrz != null && mrz.valid) cc += 6;
  scores[DocFamily.cc] = cc;

  scores[DocFamily.cadernetaPredial] = _has(f, const [
    ('caderneta predial', 5),
    ('artigo matricial', 2),
    ('servico de financas', 1),
    ('matriz predial', 2),
    ('valor patrimonial tributario', 2),
    ('area bruta', 1),
  ]);

  var dua = _has(f, const [
    ('documento unico automovel', 5),
    ('certificado de matricula', 5),
    ('identificacao (vin)', 2),
    ('d.1) marca', 2),
    ('d.3) modelo', 2),
  ]);
  if (RegExp(r'\(a\)\s*matricula').hasMatch(f)) dua += 2;
  if (RegExp(r'data da (1|primeira)\S*\s*matricula').hasMatch(f)) dua += 1;
  scores[DocFamily.dua] = dua;

  var carta = _has(f, const [('carta de conducao', 5), ('driving licen', 3)]);
  var anchors = 0;
  for (final l in lines) {
    final t = l.trim();
    if (RegExp(r'^[123]\s?[.)]\s*\S').hasMatch(t)) anchors++;
    if (RegExp(r'\b4\s?[ab]\s?[.)]?\s*\d', caseSensitive: false).hasMatch(t)) {
      anchors++;
    }
  }
  if (anchors >= 3) carta += 3;
  if (RegExp(r'\b9\b\W+10\b\W+11\b\W+12\b').hasMatch(f)) carta += 3;
  if (lines.any((l) => RegExp(r'^[B8]\s?[|:.]?\s+\d').hasMatch(l.trim())) &&
      RegExp(r'\b(am|a1|b)\b').hasMatch(f)) {
    carta += 1;
  }
  scores[DocFamily.cartaConducao] = carta;

  scores[DocFamily.condicoesParticulares] = _has(f, const [
    ('condicoes particulares', 5),
    ('apolice', 1),
    ('tomador', 1),
    ('premio', 1),
    ('coberturas', 1),
    ('capital', 1),
    ('seguradora', 1),
  ]);

  scores[DocFamily.sinistralidade] = _has(f, const [
    ('declaracao de sinistralidade', 6),
    ('declaracao de tempo de seguro', 6),
    ('sinistralidade', 2),
    ('tempo de seguro', 2),
    ('anos sem sinistro', 2),
    ('sinistros', 1),
  ]);

  scores[DocFamily.domicilioFiscal] = _has(f, const [
    ('domicilio fiscal', 4),
    ('comprovativo de morada', 4),
    ('morada fiscal', 2),
    ('autoridade tributaria', 1),
    ('certidao', 1),
  ]);

  final sorted = scores.entries.toList()
    ..sort((a, b) => b.value.compareTo(a.value));
  final s1 = sorted.first.value;
  final s2 = sorted.length > 1 ? sorted[1].value : 0;
  Confidence c;
  if (s1 >= 6 && s1 >= s2 + 3) {
    c = Confidence.high;
  } else if (s1 >= 3 && s1 > s2) {
    c = Confidence.medium;
  } else if (s1 >= 2 && s1 > s2) {
    c = Confidence.low;
  } else {
    c = Confidence.none;
  }
  return DocTypeGuess(
    c == Confidence.none ? DocFamily.unknown : sorted.first.key,
    c,
    scores,
  );
}
