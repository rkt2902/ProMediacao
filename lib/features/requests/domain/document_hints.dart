/// Pistas sobre o documento a partir do rótulo do item (004a). O tipo real
/// reconhece-se pelo texto do ficheiro (4.24); isto só diz o que o item pede
/// (verificação do cliente, 2.9 e 2.10) e serve de `hint` à leitura do
/// mediador quando o texto não chega.
library;

import '../../extraction/extraction.dart';

String _fold(String s) {
  const from = 'áàâãäéèêëíìîïóòôõöúùûüçÁÀÂÃÄÉÈÊËÍÌÎÏÓÒÔÕÖÚÙÛÜÇ';
  const to = 'aaaaaeeeeiiiiooooouuuucAAAAAEEEEIIIIOOOOOUUUUC';
  final b = StringBuffer();
  for (final r in s.runes) {
    final ch = String.fromCharCode(r);
    final i = from.indexOf(ch);
    b.write(i < 0 ? ch : to[i]);
  }
  return b.toString().toLowerCase().replaceAll(RegExp(r'\s+'), ' ').trim();
}

/// Texto sem acentos, minúsculas e espaços simples (para comparar rótulos).
String foldLabel(String s) => _fold(s);

/// Documento que o item pede, pelo rótulo do catálogo ou do mediador.
/// `isConditions` = linha das condições particulares. Null = sem tipo
/// reconhecível (a verificação não diz "não parece").
DocFamily? docFamilyForItem(String? label, {bool isConditions = false}) {
  if (isConditions) return DocFamily.condicoesParticulares;
  if (label == null) return null;
  final l = _fold(label);
  if (l.contains('cartao de cidadao') || RegExp(r'\bcc\b').hasMatch(l)) {
    return DocFamily.cc;
  }
  if (l.contains('carta de conducao')) return DocFamily.cartaConducao;
  if (l.contains('documento unico') ||
      RegExp(r'\bdua\b').hasMatch(l) ||
      l.contains('livrete') ||
      l.contains('certificado de matricula')) {
    return DocFamily.dua;
  }
  if (l.contains('caderneta predial')) return DocFamily.cadernetaPredial;
  if (l.contains('condicoes particulares')) {
    return DocFamily.condicoesParticulares;
  }
  if (l.contains('sinistralidade') || l.contains('tempo de seguro')) {
    return DocFamily.sinistralidade;
  }
  if (l.contains('domicilio fiscal')) return DocFamily.domicilioFiscal;
  return null;
}

final _health = RegExp(
  r'(exame|relat[óo]rio[s]? m[ée]dico|question[áa]rio cl[íi]nico|sa[úu]de|patologia)',
  caseSensitive: false,
);

/// Item de saúde: nunca é lido (4.23). Espelha a regra do servidor em
/// `save_document_reading` (`health_document`).
bool isHealthItem(String? label) => label != null && _health.hasMatch(label);
