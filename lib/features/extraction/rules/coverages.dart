// Lista canónica provisória de coberturas por tipo (4.14), por sinónimos.
// Provisória até haver condições particulares reais (decisão 13 da spec).
// As chaves são `a-z0-9_` (aceites pelo servidor). O que não se reconhece fica
// com chave nula ("Não reconhecida, associar").

import 'validators.dart';

class CanonicalCoverage {
  const CanonicalCoverage(this.key, this.label, this.synonyms);
  final String key;
  final String label;
  final List<String> synonyms;
}

const Map<String, List<CanonicalCoverage>> canonicalCoverages = {
  'automovel': [
    CanonicalCoverage('responsabilidade_civil', 'Responsabilidade civil', [
      'responsabilidade civil obrigatoria',
      'responsabilidade civil',
      'seguro obrigatorio',
      'danos a terceiros',
    ]),
    CanonicalCoverage('danos_proprios', 'Danos próprios', [
      'danos proprios',
      'choque, colisao e capotamento',
      'choque colisao e capotamento',
      'colisao',
      'capotamento',
    ]),
    CanonicalCoverage('furto_roubo', 'Furto ou roubo', [
      'furto ou roubo',
      'furto e roubo',
      'roubo',
      'furto',
    ]),
    CanonicalCoverage('incendio', 'Incêndio, raio e explosão', [
      'incendio, raio e explosao',
      'incendio raio e explosao',
      'incendio',
    ]),
    CanonicalCoverage('fenomenos_naturais', 'Fenómenos da natureza', [
      'fenomenos da natureza',
      'fenomenos naturais',
      'riscos da natureza',
      'intemperies',
    ]),
    CanonicalCoverage('vidros', 'Vidros', [
      'quebra isolada de vidros',
      'quebra de vidros',
      'vidros',
      'para-brisas',
    ]),
    CanonicalCoverage('assistencia_viagem', 'Assistência em viagem', [
      'assistencia em viagem',
      'assistencia a viagem',
      'assistencia ao veiculo',
      'assistencia em viagem e reboque',
    ]),
    CanonicalCoverage('ocupantes', 'Acidentes pessoais dos ocupantes', [
      'acidentes pessoais de ocupantes',
      'acidentes pessoais ocupantes',
      'acidentes pessoais',
      'ocupantes',
    ]),
    CanonicalCoverage('protecao_juridica', 'Proteção jurídica', [
      'protecao juridica',
      'defesa juridica',
    ]),
    CanonicalCoverage('veiculo_substituicao', 'Veículo de substituição', [
      'veiculo de substituicao',
      'carro de substituicao',
    ]),
    CanonicalCoverage('atos_vandalismo', 'Atos de vandalismo', [
      'atos de vandalismo',
      'vandalismo',
    ]),
    CanonicalCoverage('greve_tumultos', 'Greves e tumultos', [
      'greves, tumultos',
      'greves tumultos',
      'greves e tumultos',
      'greve',
      'tumultos',
    ]),
  ],
  'multirriscos_habitacao': [
    CanonicalCoverage('incendio', 'Incêndio, raio e explosão', [
      'incendio, raio e explosao',
      'incendio, raio, explosao',
      'incendio raio e explosao',
      'incendio',
      'explosao',
    ]),
    CanonicalCoverage('fenomenos_naturais', 'Fenómenos da natureza', [
      'tempestades e inundacoes',
      'fenomenos da natureza',
      'fenomenos naturais',
      'tempestades',
      'inundacoes',
    ]),
    CanonicalCoverage('sismos', 'Sismos', [
      'fenomenos sismicos',
      'risco sismico',
      'sismos',
      'terramoto',
    ]),
    CanonicalCoverage('danos_agua', 'Danos por água', [
      'danos por agua',
      'dano por agua',
      'ruptura de canalizacoes',
      'rotura de canalizacoes',
      'roturas de canalizacoes',
    ]),
    CanonicalCoverage('furto_roubo', 'Furto ou roubo', [
      'furto ou roubo',
      'furto e roubo',
      'roubo',
      'furto',
      'assalto',
    ]),
    CanonicalCoverage('vidros', 'Vidros', [
      'quebra de vidros',
      'vidros, espelhos',
      'vidros',
    ]),
    CanonicalCoverage('responsabilidade_civil', 'Responsabilidade civil', [
      'responsabilidade civil familiar',
      'responsabilidade civil',
      'rc familiar',
    ]),
    CanonicalCoverage('danos_eletricos', 'Danos elétricos', [
      'danos eletricos',
      'riscos eletricos',
      'danos de natureza eletrica',
    ]),
    CanonicalCoverage('greve_tumultos', 'Greves e tumultos', [
      'greves, tumultos',
      'greves tumultos',
      'greves e tumultos',
      'greve',
      'tumultos',
    ]),
    CanonicalCoverage('atos_vandalismo', 'Atos de vandalismo', [
      'atos de vandalismo',
      'vandalismo',
    ]),
    CanonicalCoverage('assistencia_lar', 'Assistência ao lar', [
      'assistencia ao lar',
      'assistencia lar',
      'assistencia domiciliaria',
    ]),
    CanonicalCoverage('protecao_juridica', 'Proteção jurídica', [
      'protecao juridica',
      'defesa juridica',
    ]),
  ],
  'vida': [
    CanonicalCoverage('morte', 'Morte', [
      'cobertura de morte',
      'falecimento',
      'morte',
    ]),
    CanonicalCoverage('morte_acidente', 'Morte por acidente', [
      'morte por acidente',
      'morte acidental',
    ]),
    CanonicalCoverage(
      'invalidez_total_permanente',
      'Invalidez total e permanente',
      ['invalidez total e permanente', 'invalidez total permanente', 'itp'],
    ),
    CanonicalCoverage(
      'invalidez_absoluta_definitiva',
      'Invalidez absoluta e definitiva',
      ['invalidez absoluta e definitiva', 'iad'],
    ),
    CanonicalCoverage('doencas_graves', 'Doenças graves', ['doencas graves']),
    CanonicalCoverage('incapacidade_temporaria', 'Incapacidade temporária', [
      'incapacidade temporaria absoluta',
      'incapacidade temporaria',
    ]),
  ],
};

const _allTypes = ['automovel', 'multirriscos_habitacao', 'vida'];

bool _wordAt(String s, int i, int len) {
  bool w(String c) => RegExp(r'[a-z0-9]').hasMatch(c);
  if (i > 0 && w(s[i - 1])) return false;
  if (i + len < s.length && w(s[i + len])) return false;
  return true;
}

/// Chave canónica de um texto (rótulo de linha da tabela de coberturas), ou
/// null. `extra` = sinónimos das regras do escritório (rótulo dobrado -> chave).
/// O sinónimo mais longo ganha.
String? canonicalCoverageKey(
  String label,
  String? insuranceTypeCode, {
  Map<String, String> extra = const {},
}) {
  final f = fold(label).replaceAll(RegExp(r'\s+'), ' ').trim();
  if (f.isEmpty) return null;
  final fe = extra[f];
  if (fe != null) return fe;
  final types =
      insuranceTypeCode != null &&
          canonicalCoverages.containsKey(insuranceTypeCode)
      ? [insuranceTypeCode]
      : _allTypes;
  String? best;
  var bestLen = 0;
  for (final t in types) {
    for (final c in canonicalCoverages[t]!) {
      for (final s in c.synonyms) {
        if (s.length <= bestLen) continue;
        final i = f.indexOf(s);
        if (i >= 0 && _wordAt(f, i, s.length)) {
          best = c.key;
          bestLen = s.length;
        }
      }
    }
  }
  return best;
}
