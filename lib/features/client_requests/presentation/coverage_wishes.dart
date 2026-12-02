/// Coberturas pretendidas com ajuda (03-design.md, secção 9, tarefa 9b; D15 e
/// D16 de 01/12). A resposta continua a ser um texto: a primeira linha
/// `Escolhas da lista: A; B; C.` (nomes pela ordem da lista) e, a seguir, o
/// texto livre. Os ids são estáveis na app; passam a chave canónica de
/// `extraction/rules/coverages.dart` quando a lista canónica crescer (D16).
library;

/// Uma opção da lista. [name] é o que fica guardado: sem `;` e sem ponto
/// final.
class CoverageWish {
  const CoverageWish(this.id, this.name, {this.description, this.canonicalKey});

  final String id;
  final String name;
  final String? description;

  /// Chave de `coverages.dart`, quando existe.
  final String? canonicalKey;
}

/// Lista, ideias e apoio do texto livre de um tipo de seguro.
class CoverageWishSet {
  const CoverageWishSet({
    required this.options,
    required this.ideas,
    required this.freeTextHint,
  });

  final List<CoverageWish> options;
  final List<String> ideas;
  final String freeTextHint;
}

abstract final class CoverageWishes {
  static const prefix = 'Escolhas da lista: ';

  /// Opção exclusiva (D15: sem género).
  static const notSure = CoverageWish(
    'nao_sei',
    'Não sei, quero que me aconselhem',
    description:
        'O escritório propõe as coberturas e explica-lhe as diferenças antes '
        'de avançar.',
  );

  static const title = 'Ideias para decidir';
  static const chooseMany = 'Escolha uma ou várias';
  static const or = 'ou';
  static const freeLabel = 'Quer acrescentar alguma coisa?';
  static const optional = 'opcional';

  static String cleared(int n) => 'Desmarcadas $n opções.';
  static String clearedNotSure() => 'Desmarcado «${notSure.name}».';

  static const _automovel = CoverageWishSet(
    options: [
      CoverageWish(
        'responsabilidade_civil',
        'Danos a outros (obrigatório)',
        description:
            'Os danos que causar a outras pessoas e carros. Vem sempre '
            'incluído.',
        canonicalKey: 'responsabilidade_civil',
      ),
      CoverageWish(
        'danos_proprios',
        'Danos no seu carro (danos próprios)',
        description:
            'O arranjo do seu carro depois de um acidente, mesmo que a '
            'culpa seja sua.',
        canonicalKey: 'danos_proprios',
      ),
      CoverageWish(
        'vidros',
        'Vidros partidos',
        description: 'Para-brisas e os outros vidros do carro.',
        canonicalKey: 'vidros',
      ),
      CoverageWish(
        'assistencia_viagem',
        'Assistência em viagem',
        description:
            'Reboque e ajuda na estrada, em caso de avaria ou acidente.',
        canonicalKey: 'assistencia_viagem',
      ),
      CoverageWish(
        'veiculo_substituicao',
        'Carro de substituição',
        description: 'Um carro para usar enquanto o seu está na oficina.',
        canonicalKey: 'veiculo_substituicao',
      ),
      CoverageWish(
        'furto_roubo',
        'Furto ou roubo',
        canonicalKey: 'furto_roubo',
      ),
      CoverageWish(
        'incendio',
        'Incêndio',
        description: 'Se o carro arder, também por raio ou explosão.',
        canonicalKey: 'incendio',
      ),
      CoverageWish(
        'fenomenos_naturais',
        'Tempestades e inundações',
        description: 'Árvores que caem, granizo, cheias.',
        canonicalKey: 'fenomenos_naturais',
      ),
      CoverageWish(
        'ocupantes',
        'Ferimentos de quem vai no carro',
        description: 'Inclui o condutor.',
        canonicalKey: 'ocupantes',
      ),
      CoverageWish(
        'protecao_juridica',
        'Apoio jurídico',
        description: 'Advogado e custos de tribunal depois de um acidente.',
        canonicalKey: 'protecao_juridica',
      ),
    ],
    ideas: [
      'Se só quer o obrigatório, escolha «Danos a outros» e mais nada.',
      'Carro recente ou ainda a pagar? Pense em «Danos no seu carro». Num '
          'carro antigo, pode não compensar.',
      'Usa o carro todos os dias? «Assistência em viagem» e «Carro de '
          'substituição» evitam ficar sem transporte.',
    ],
    freeTextHint:
        'Por exemplo: quem conduz o carro, ou se prefere pagar menos por mês '
        'e mais se tiver um acidente.',
  );

  static const _acidentesPessoais = CoverageWishSet(
    options: [
      CoverageWish(
        'morte_acidente',
        'Morte por acidente',
        description: 'Um valor para a sua família.',
        canonicalKey: 'morte_acidente',
      ),
      CoverageWish(
        'invalidez_permanente',
        'Invalidez permanente',
        description:
            'Um valor se o acidente lhe deixar uma limitação para a vida.',
      ),
      CoverageWish(
        'despesas_tratamento',
        'Despesas de tratamento',
        description: 'Hospital, médico e medicamentos depois de um acidente.',
      ),
      CoverageWish(
        'incapacidade_temporaria',
        'Dias sem poder trabalhar',
        description: 'Um valor por cada dia de baixa por acidente.',
        canonicalKey: 'incapacidade_temporaria',
      ),
      CoverageWish(
        'subsidio_internamento',
        'Dias no hospital',
        description: 'Um valor por cada dia internado por acidente.',
      ),
      CoverageWish('despesas_funeral', 'Despesas de funeral'),
      CoverageWish(
        'transporte_repatriamento',
        'Transporte e regresso a casa',
        description: 'Ambulância e regresso a casa, também do estrangeiro.',
      ),
      CoverageWish(
        'desporto',
        'Acidentes no desporto',
        description:
            'Para quem pratica desporto como amador. Diga qual no texto.',
      ),
    ],
    ideas: [
      'Este seguro paga quando tem um acidente. Não cobre doenças.',
      'Se alguém depende do que ganha, pense em «Morte por acidente» e '
          '«Invalidez permanente».',
      'Trabalha por conta própria? «Dias sem poder trabalhar» compensa o que '
          'deixa de ganhar.',
    ],
    freeTextHint:
        'Por exemplo: o desporto que pratica, ou o valor que gostaria de '
        'receber.',
  );

  static const _saude = CoverageWishSet(
    options: [
      CoverageWish(
        'internamento',
        'Internamento e cirurgia',
        description: 'Ficar no hospital, incluindo operações.',
      ),
      CoverageWish(
        'consultas',
        'Consultas',
        description: 'Médico de família e especialidades.',
      ),
      CoverageWish(
        'exames',
        'Exames e análises',
        description: 'Análises, radiografias, ecografias.',
      ),
      CoverageWish(
        'urgencias',
        'Urgências',
        description: 'Atendimento urgente num hospital ou clínica privada.',
      ),
      CoverageWish(
        'dentista',
        'Dentista',
        description: 'Consultas e tratamentos dentários.',
      ),
      CoverageWish('oculos', 'Óculos e lentes de contacto'),
      CoverageWish(
        'medicamentos',
        'Medicamentos',
        description: 'Com receita médica.',
      ),
      CoverageWish(
        'medico_casa',
        'Médico em casa ou à distância',
        description: 'Consulta em casa, por telefone ou por vídeo.',
      ),
    ],
    ideas: [
      'O capital é o máximo que o seguro paga por ano em cada cobertura. Se '
          'não sabe que valor pedir, o escritório propõe.',
      'As despesas maiores costumam ser as de internamento e cirurgia.',
      'Já tem seguro de saúde há mais de 2 anos? Diga no texto: pode não ter '
          'de esperar de novo para usar algumas coberturas.',
      'Não precisa de dizer que doenças tem nem que tratamentos faz.',
    ],
    freeTextHint:
        'Por exemplo: o valor que gostaria para internamento, ou se já tem '
        'seguro de saúde. Não escreva nada sobre a sua saúde.',
  );

  /// Conjunto do item, ou nulo quando o item não é de coberturas pretendidas.
  /// Identifica-se pelo tipo do pedido e pelo texto do item.
  static CoverageWishSet? forItem({
    required String typeCode,
    required String label,
  }) {
    final l = label.trim();
    switch (typeCode) {
      case 'automovel' when l == 'Coberturas pretendidas':
        return _automovel;
      case 'acidentes_pessoais' when l == 'Coberturas pretendidas':
        return _acidentesPessoais;
      case 'saude' when l == 'Coberturas e capitais pretendidos':
        return _saude;
    }
    return null;
  }

  /// Texto guardado: linha das escolhas (pela ordem da lista) + `\n` + texto
  /// livre. Sem escolhas, só o texto livre (igual à 003).
  static String compose(
    CoverageWishSet set,
    Set<String> chosenIds,
    String freeText,
  ) {
    final names = <String>[];
    if (chosenIds.contains(notSure.id)) {
      names.add(notSure.name);
    } else {
      for (final o in set.options) {
        if (chosenIds.contains(o.id)) names.add(o.name);
      }
    }
    if (names.isEmpty) return freeText;
    final line = '$prefix${names.join('; ')}.';
    return freeText.isEmpty ? line : '$line\n$freeText';
  }

  /// Reconstrói escolhas e texto livre de um texto guardado. Se alguma parte
  /// não existir na lista (ou não houver prefixo), nada é marcado e o texto
  /// inteiro vai para o campo.
  static ({Set<String> ids, String free}) parse(
    CoverageWishSet set,
    String text,
  ) {
    const none = <String>{};
    final nl = text.indexOf('\n');
    final first = nl < 0 ? text : text.substring(0, nl);
    final rest = nl < 0 ? '' : text.substring(nl + 1);
    if (!first.startsWith(prefix) || !first.endsWith('.')) {
      return (ids: none, free: text);
    }
    final body = first.substring(prefix.length, first.length - 1);
    final byName = {
      for (final o in set.options) _norm(o.name): o.id,
      _norm(notSure.name): notSure.id,
    };
    final ids = <String>{};
    for (final part in body.split('; ')) {
      final id = byName[_norm(part)];
      if (id == null) return (ids: none, free: text);
      ids.add(id);
    }
    if (ids.isEmpty || (ids.contains(notSure.id) && ids.length > 1)) {
      return (ids: none, free: text);
    }
    return (ids: ids, free: rest);
  }

  static String _norm(String s) => s.trim().replaceAll(RegExp(r'\s+'), ' ');
}
