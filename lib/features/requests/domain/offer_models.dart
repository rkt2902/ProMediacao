// Modelos da 006b (ofertas, escolha, prémio firme, Recusar e Bloquear).
// Contrato no cabeçalho de
// `supabase/migrations/20261206120000_006b_offers.sql`.
//
// Dinheiro: numeric com 2 casas no servidor; aqui sempre em cêntimos
// ([EuroAmount]) para as contas (teto de 1,35x, percentagem acima do máximo)
// serem exatas como no servidor.

import 'public_request_models.dart';

// ---------------------------------------------------------------------------
// Dinheiro
// ---------------------------------------------------------------------------

/// Um valor em euros, guardado em cêntimos (sem erros de vírgula
/// flutuante).
class EuroAmount implements Comparable<EuroAmount> {
  const EuroAmount(this.cents);

  factory EuroAmount.euros(int euros) => EuroAmount(euros * 100);

  final int cents;

  /// Para enviar ao servidor (`numeric`): 410.5, 553.35.
  num get apiValue => cents % 100 == 0 ? cents ~/ 100 : cents / 100;

  bool get hasCents => cents % 100 != 0;

  /// "410", "553,50", "1 234,56" (espaço sem quebra nos milhares).
  String format() {
    final euros = cents ~/ 100;
    final rest = cents % 100;
    final digits = '$euros';
    final grouped = StringBuffer();
    for (var i = 0; i < digits.length; i++) {
      if (i > 0 && (digits.length - i) % 3 == 0 && digits.length > 4) {
        grouped.write(' ');
      }
      grouped.write(digits[i]);
    }
    return rest == 0
        ? grouped.toString()
        : '$grouped,${rest.toString().padLeft(2, '0')}';
  }

  /// Valor que chega do servidor (`numeric` como número ou texto). Nulo se
  /// não é um valor.
  static EuroAmount? fromJson(Object? v) {
    if (v is int) return EuroAmount(v * 100);
    if (v is num) return EuroAmount((v * 100).round());
    if (v is String) return _parseDecimal(v.trim(), '.');
    return null;
  }

  /// O que a pessoa escreve no campo ("410", "410,5", "1.234,56", "1 234",
  /// "410.50", "520 €"). Nulo se não se percebe ou tem mais de 2 casas.
  static EuroAmount? parse(String input) {
    var s = input.replaceAll('€', '').replaceAll(RegExp(r'[\s  ]'), '').trim();
    if (s.isEmpty) return null;
    if (s.contains(',')) {
      // Português: pontos são milhares e a vírgula as casas decimais.
      if (s.indexOf(',') != s.lastIndexOf(',')) return null;
      final whole = s.substring(0, s.indexOf(','));
      if (s.substring(s.indexOf(',')).contains('.')) return null;
      if (whole.contains('.') && !_groupedThousands(whole, '.')) return null;
      s = s.replaceAll('.', '');
      return _parseDecimal(s, ',');
    }
    if (s.contains('.')) {
      final parts = s.split('.');
      // "1.234" ou "1.234.567": milhares; "410.5" ou "410.50": casas.
      if (parts.length > 2 || parts.last.length == 3) {
        if (!_groupedThousands(s, '.')) return null;
        return _parseDecimal(s.replaceAll('.', ''), '.');
      }
    }
    return _parseDecimal(s, '.');
  }

  static bool _groupedThousands(String s, String sep) =>
      RegExp('^\\d{1,3}(\\$sep\\d{3})+\$').hasMatch(s);

  static EuroAmount? _parseDecimal(String s, String sep) {
    final m = RegExp('^(\\d+)(?:\\$sep(\\d{1,2}))?\$').firstMatch(s);
    if (m == null) return null;
    final euros = int.tryParse(m.group(1)!);
    if (euros == null || m.group(1)!.length > 12) return null;
    final decimals = (m.group(2) ?? '').padRight(2, '0');
    return EuroAmount(euros * 100 + int.parse(decimals));
  }

  @override
  int compareTo(EuroAmount other) => cents.compareTo(other.cents);

  bool operator <(EuroAmount o) => cents < o.cents;
  bool operator >(EuroAmount o) => cents > o.cents;
  bool operator <=(EuroAmount o) => cents <= o.cents;
  bool operator >=(EuroAmount o) => cents >= o.cents;

  @override
  bool operator ==(Object other) => other is EuroAmount && other.cents == cents;

  @override
  int get hashCode => cents.hashCode;

  @override
  String toString() => '${format()} €';
}

// ---------------------------------------------------------------------------
// Catálogo das ofertas (`get_offer_catalog`)
// ---------------------------------------------------------------------------

/// Listas e limites das ofertas de um tipo público.
class OfferCatalogType {
  const OfferCatalogType({
    required this.typeCode,
    required this.typeName,
    required this.insurers,
    required this.coverages,
    required this.deductibles,
    required this.confirmReasons,
    this.ratioMaxHundredths = 135,
    this.validDaysMin = 7,
    this.validDaysMax = 30,
    this.noteMax = 200,
    this.insurerOtherMax = 60,
    this.premiumCap = const EuroAmount(100000000),
  });

  /// Código da seguradora "Outra" (abre "Nome da seguradora").
  static const otherInsurer = 'outra';

  final String typeCode;
  final String typeName;

  /// Pela ordem do servidor; "Outra" no fim.
  final List<PublicRequestOption> insurers;

  /// As 5 do tipo, pela ordem da folha.
  final List<PublicRequestOption> coverages;
  final List<PublicRequestOption> deductibles;

  /// Motivos do prémio acima do máximo (6.1).
  final List<PublicRequestOption> confirmReasons;

  /// 1,35 = 135 (o máximo pode ir até 1,35 vezes o mínimo).
  final int ratioMaxHundredths;
  final int validDaysMin;
  final int validDaysMax;
  final int noteMax;

  /// Comprimento do "Nome da seguradora" (o servidor recusa acima).
  final int insurerOtherMax;

  /// Teto de sanidade de cada prémio.
  final EuroAmount premiumCap;

  factory OfferCatalogType.fromRow(Map<String, dynamic> row) {
    final code = _text(row['type_code']);
    if (code == null) throw const FormatException('Catálogo inválido');
    final ratio = row['ratio_max'];
    final ratioNum = ratio is num ? ratio : num.tryParse('${ratio ?? ''}');
    return OfferCatalogType(
      typeCode: code,
      typeName: _text(row['type_name']) ?? code,
      insurers: _options(row['insurers']),
      coverages: _options(row['coverages']),
      deductibles: _options(row['deductibles']),
      confirmReasons: _options(row['confirm_reasons']),
      ratioMaxHundredths: ratioNum == null ? 135 : (ratioNum * 100).round(),
      validDaysMin: _int(row['valid_days_min']) ?? 7,
      validDaysMax: _int(row['valid_days_max']) ?? 30,
      noteMax: _int(row['note_max']) ?? 200,
      premiumCap:
          EuroAmount.fromJson(row['premium_cap']) ??
          const EuroAmount(100000000),
    );
  }

  String? insurerLabel(String? code) => _label(insurers, code);
  String? deductibleLabel(String? code) => _label(deductibles, code);
  String? reasonLabel(String? code) => _label(confirmReasons, code);

  static String? _label(List<PublicRequestOption> list, String? code) {
    for (final o in list) {
      if (o.value == code) return o.label;
    }
    return null;
  }
}

// ---------------------------------------------------------------------------
// A oferta como a folha a mostra (`OfferSheet`)
// ---------------------------------------------------------------------------

/// Uma cobertura do tipo, incluída ou não ("Sem {cobertura}").
class OfferCoverage {
  const OfferCoverage({
    required this.value,
    required this.label,
    required this.included,
  });

  final String value;
  final String label;
  final bool included;

  static List<OfferCoverage> listFromJson(Object? v) => [
    for (final m in _maps(v))
      if (_text(m['value']) case final value?)
        OfferCoverage(
          value: value,
          label: _text(m['label']) ?? value,
          included: m['included'] == true,
        ),
  ];
}

/// O que a folha da oferta mostra, igual para o cliente, para o escritório e
/// para a pré-visualização ao vivo de "Dar oferta". Os valores são nulos
/// quando a oferta está "Já não disponível" (o servidor não os manda) ou,
/// na pré-visualização, quando o campo ainda está vazio ("—").
class OfferContent {
  const OfferContent({
    required this.officeName,
    this.officeDistrictLabel,
    this.asfNumber,
    this.insurer,
    this.insurerLabel,
    this.premiumMin,
    this.premiumMax,
    this.monthlyMin,
    this.monthlyMax,
    this.coverages = const [],
    this.deductible,
    this.deductibleLabel,
    this.validUntil,
    this.note,
    this.createdAt,
    this.editedAt,
  });

  final String officeName;
  final String? officeDistrictLabel;

  /// 9 dígitos, sem espaços ("N.º ASF 407 285 113" é da apresentação).
  final String? asfNumber;
  final String? insurer;

  /// O rótulo da lista, ou o nome escrito com "Outra".
  final String? insurerLabel;
  final EuroAmount? premiumMin;
  final EuroAmount? premiumMax;

  /// "cerca de {monthlyMin} a {monthlyMax} € por mês" (arredondado à
  /// unidade, como no servidor).
  final int? monthlyMin;
  final int? monthlyMax;

  /// As 5 do tipo, pela ordem da folha.
  final List<OfferCoverage> coverages;
  final String? deductible;
  final String? deductibleLabel;

  /// "Válida até {data}" (dia, sem hora).
  final DateTime? validUntil;
  final String? note;

  /// "recebida a" (cliente) / "Enviada a" (escritório).
  final DateTime? createdAt;

  /// "Alterada a {data}" (decisão 6).
  final DateTime? editedAt;

  bool get hasValues => premiumMin != null && premiumMax != null;

  factory OfferContent.fromJson(Map<String, dynamic> m) => OfferContent(
    officeName: _text(m['office_name']) ?? '',
    officeDistrictLabel: _text(m['office_district_label']),
    asfNumber: _text(m['asf_number']),
    insurer: _text(m['insurer']),
    insurerLabel: _text(m['insurer_label']),
    premiumMin: EuroAmount.fromJson(m['premium_min']),
    premiumMax: EuroAmount.fromJson(m['premium_max']),
    monthlyMin: _int(m['monthly_min']),
    monthlyMax: _int(m['monthly_max']),
    coverages: OfferCoverage.listFromJson(m['coverages']),
    deductible: _text(m['deductible']),
    deductibleLabel: _text(m['deductible_label']),
    validUntil: _day(m['valid_until']),
    note: _text(m['note']),
    createdAt: _date(m['created_at'] ?? m['received_at']),
    editedAt: _date(m['edited_at']),
  );
}

// ---------------------------------------------------------------------------
// Mediador: a sua oferta (OFFICE_OFFER_ROW)
// ---------------------------------------------------------------------------

/// Estado da oferta para o escritório ("As minhas ofertas"). Nunca diz quem
/// foi escolhido.
enum OfficeOfferStatus {
  /// `enviada`: carimbo pendente "Enviada".
  sent,

  /// `escolhida`: carimbo ativo "Escolhida" (decisão 4) + "Abrir o pedido".
  chosen,

  /// `nao_escolhida` (também um valor desconhecido): "Não escolhida".
  notChosen,

  /// `expirada`.
  expired,

  /// `cancelado`: "Cancelado" + "Pelo cliente, a {data}".
  cancelled;

  static OfficeOfferStatus parse(Object? v) => switch (v) {
    'enviada' => sent,
    'escolhida' => chosen,
    'expirada' => expired,
    'cancelado' => cancelled,
    _ => notChosen,
  };
}

/// A oferta do escritório (`get_my_office_offer`, `list_my_office_offers` e
/// as escritas).
class OfficeOffer {
  const OfficeOffer({
    required this.offerId,
    required this.publicRequestId,
    required this.ref,
    required this.typeCode,
    required this.typeName,
    required this.district,
    required this.districtLabel,
    required this.content,
    required this.validDays,
    required this.canEdit,
    required this.status,
    this.insurerOther,
    this.officeDistrict,
    this.statusAt,
    this.requestId,
  });

  final String offerId;
  final String publicRequestId;

  /// "Ref. 7KQ-4M2".
  final String ref;
  final String typeCode;
  final String typeName;
  final String district;
  final String districtLabel;
  final OfferContent content;

  /// O nome escrito com "Outra" (para reabrir "Alterar a oferta").
  final String? insurerOther;
  final String? officeDistrict;
  final int validDays;

  /// Ainda não foi alterada e o pedido continua aberto a este escritório.
  final bool canEdit;
  final OfficeOfferStatus status;

  /// Data do carimbo.
  final DateTime? statusAt;

  /// Só "Escolhida" com acesso ativo: "Abrir o pedido" (o pedido normal).
  final String? requestId;

  /// "Alterada a {data} · já não pode alterar".
  bool get edited => content.editedAt != null;

  factory OfficeOffer.fromRow(Map<String, dynamic> row) {
    final id = row['offer_id'];
    final pr = row['public_request_id'];
    final type = _text(row['type_code']);
    if (id is! String || pr is! String || type == null) {
      throw const FormatException('Oferta inválida');
    }
    final district = _text(row['district']) ?? '';
    return OfficeOffer(
      offerId: id,
      publicRequestId: pr,
      ref: _text(row['ref']) ?? '',
      typeCode: type,
      typeName: _text(row['type_name']) ?? type,
      district: district,
      districtLabel: _text(row['district_label']) ?? district,
      content: OfferContent.fromJson(row),
      insurerOther: _text(row['insurer_other']),
      officeDistrict: _text(row['office_district']),
      validDays: _int(row['valid_days']) ?? 0,
      canEdit: row['can_edit'] == true,
      status: OfficeOfferStatus.parse(row['status']),
      statusAt: _date(row['status_at']),
      requestId: _text(row['request_id']),
    );
  }
}

/// Resposta de "Enviar oferta" / "Guardar alterações".
class OfficeOfferSaved {
  const OfficeOfferSaved(this.offer, {this.replayed = false});

  final OfficeOffer offer;

  /// Repetição com a mesma chave e o mesmo conteúdo (nada novo).
  final bool replayed;
}

/// Uma página de "As minhas ofertas".
class MyOfficeOffersPage {
  const MyOfficeOffersPage({this.items = const [], this.totalCount = 0});

  final List<OfficeOffer> items;

  /// "As minhas ofertas · 5".
  final int totalCount;
}

/// O que se envia em "Enviar oferta" e "Guardar alterações" (já validado
/// na app; o servidor revalida).
class OfferInput {
  const OfferInput({
    required this.insurer,
    required this.premiumMin,
    required this.premiumMax,
    required this.coverages,
    required this.deductible,
    required this.validDays,
    this.insurerOther,
    this.note,
  });

  final String insurer;

  /// Só com [OfferCatalogType.otherInsurer].
  final String? insurerOther;
  final EuroAmount premiumMin;
  final EuroAmount premiumMax;

  /// Códigos pela ordem do catálogo.
  final List<String> coverages;
  final String deductible;
  final int validDays;

  /// Aparada; nula se vazia.
  final String? note;

  /// Igual ao que o servidor compara na mesma chave.
  String get fingerprint => [
    insurer,
    insurerOther ?? '',
    premiumMin.cents,
    premiumMax.cents,
    coverages.join(','),
    deductible,
    validDays,
    note ?? '',
  ].join('|');
}

// ---------------------------------------------------------------------------
// Cliente: as ofertas do seu pedido (`list_my_public_request_offers`)
// ---------------------------------------------------------------------------

/// Estado de uma oferta para a cliente.
enum ClientOfferStatus {
  /// `disponivel`.
  available,

  /// `escolhida`: a escolha em vigor ("Escolheu esta oferta a {data}").
  chosen,

  /// `substituida`: escolhida antes, trocada depois.
  superseded,

  /// `expirada`: "Expirada" e "Válida até {data}. Já não pode ser
  /// escolhida."
  expired,

  /// `indisponivel` (também um valor desconhecido): "Já não disponível",
  /// sem valores nem motivo.
  unavailable;

  static ClientOfferStatus parse(Object? v) => switch (v) {
    'disponivel' => available,
    'escolhida' => chosen,
    'substituida' => superseded,
    'expirada' => expired,
    _ => unavailable,
  };
}

/// Concessão da cliente com o escritório da oferta, agora.
enum OfferAccess {
  active,
  pending,

  /// "Retirou o acesso a este escritório a {data}": variante "voltar a dar
  /// acesso" na escolha.
  withdrawn,
  declined;

  static OfferAccess? parse(Object? v) => switch (v) {
    'ativa' => active,
    'pendente' => pending,
    'retirada' => withdrawn,
    'recusada' => declined,
    _ => null,
  };
}

/// Uma oferta do pedido da cliente, por ordem de chegada.
class ClientOffer {
  const ClientOffer({
    required this.offerId,
    required this.position,
    required this.officeId,
    required this.content,
    required this.status,
    required this.canChoose,
    this.chosenAt,
    this.access,
    this.accessWithdrawnAt,
  });

  final String offerId;

  /// "Oferta {position}" (1..3).
  final int position;
  final String officeId;
  final OfferContent content;
  final ClientOfferStatus status;

  /// O servidor deixa escolher esta oferta agora.
  final bool canChoose;
  final DateTime? chosenAt;
  final OfferAccess? access;
  final DateTime? accessWithdrawnAt;

  String get officeName => content.officeName;

  factory ClientOffer.fromRow(Map<String, dynamic> row) {
    final id = row['offer_id'];
    final office = row['office_id'];
    if (id is! String || office is! String) {
      throw const FormatException('Oferta inválida');
    }
    final status = ClientOfferStatus.parse(row['status']);
    final unavailable = status == ClientOfferStatus.unavailable;
    final content = OfferContent.fromJson(row);
    return ClientOffer(
      offerId: id,
      position: _int(row['position']) ?? 0,
      officeId: office,
      // Já não disponível: só a cabeça, mesmo que viessem valores.
      content: unavailable
          ? OfferContent(
              officeName: content.officeName,
              officeDistrictLabel: content.officeDistrictLabel,
              asfNumber: content.asfNumber,
              createdAt: content.createdAt,
              editedAt: content.editedAt,
            )
          : content,
      status: status,
      canChoose: !unavailable && row['can_choose'] == true,
      chosenAt: _date(row['chosen_at']),
      access: OfferAccess.parse(row['access']),
      accessWithdrawnAt: _date(row['access_withdrawn_at']),
    );
  }
}

// ---------------------------------------------------------------------------
// Cliente: estado da escolha no pedido público (CLIENT_STATE_COLS)
// ---------------------------------------------------------------------------

/// Estado do pedido público com a 006b (o `status` do servidor inteiro).
/// O [PublicRequestStatus] da 006a continua igual para os ecrãs da 006a.
enum PublicRequestPhase {
  /// `a_espera`: publicado, sem ofertas.
  waiting,

  /// `com_ofertas`: "{n} ofertas. Pode escolher já."
  withOffers,

  /// `para_escolher`: "Escolha até {chooseUntil}".
  toChoose,

  /// `escolhido`: escolha em vigor sem prémio confirmado.
  chosen,

  /// `confirmado`: "Prémio confirmado por {escritório} a {data}".
  confirmed,

  /// `sem_ofertas`.
  noOffers,

  /// `expirado`: "Terminou sem escolha a {chooseUntil}".
  expired,

  /// `cancelado`.
  cancelled,

  /// Desconhecido: fechado, sem ações.
  unknown;

  static PublicRequestPhase parse(Object? v) => switch (v) {
    'a_espera' => waiting,
    'com_ofertas' => withOffers,
    'para_escolher' => toChoose,
    'escolhido' => chosen,
    'confirmado' => confirmed,
    'sem_ofertas' => noOffers,
    'expirado' => expired,
    'cancelado' => cancelled,
    _ => unknown,
  };

  /// "Cancelar o pedido" existe (só até à escolha; o servidor revalida).
  bool get canCancel =>
      this == waiting || this == withOffers || this == toChoose;

  /// Há ofertas para mostrar (a secção Ofertas existe).
  bool get hasOffersSection =>
      this == withOffers ||
      this == toChoose ||
      this == chosen ||
      this == confirmed ||
      this == expired;

  /// Fechado para sempre (sem escolha possível).
  bool get isClosed =>
      this == noOffers ||
      this == expired ||
      this == cancelled ||
      this == unknown;
}

/// Estado da escolha em vigor.
enum ChoiceState {
  /// `a_confirmar`: "À espera da confirmação de {escritório}, até {data}".
  awaitingConfirmation,

  /// `prazo_passado`: "{escritório} não confirmou até {data}".
  deadlinePassed,

  /// `recusado`: "{escritório} não pode aceitar este pedido".
  refused,

  /// `acesso_retirado`: a cliente retirou o acesso pela 001.
  accessWithdrawn,

  /// `confirmado`.
  confirmed;

  static ChoiceState? parse(Object? v) => switch (v) {
    'a_confirmar' => awaitingConfirmation,
    'prazo_passado' => deadlinePassed,
    'recusado' => refused,
    'acesso_retirado' => accessWithdrawn,
    'confirmado' => confirmed,
    _ => null,
  };

  /// Pode escolher outra oferta (3.7).
  bool get allowsAnother =>
      this == deadlinePassed || this == refused || this == accessWithdrawn;
}

/// Porque é que a cliente não pode escolher agora.
enum ChooseBlock {
  /// `no_offers`.
  noOffers,

  /// `choice_pending`: "Já escolheu uma oferta. Pode escolher outra se
  /// {escritório} não confirmar até {data}."
  choicePending,

  /// `choice_confirmed`: "Para escolher outra, retire primeiro o acesso a
  /// {escritório}."
  choiceConfirmed,

  /// `closed` (e desconhecido): cancelado, sem ofertas, expirado.
  closed;

  static ChooseBlock? parse(Object? v) => switch (v) {
    null => null,
    'no_offers' => noOffers,
    'choice_pending' => choicePending,
    'choice_confirmed' => choiceConfirmed,
    _ => closed,
  };
}

/// A escolha em vigor (ou a última) de um pedido público.
class PublicRequestChoice {
  const PublicRequestChoice({
    required this.offerId,
    required this.officeId,
    required this.officeName,
    required this.state,
    this.chosenAt,
    this.confirmUntil,
    this.requestId,
    this.batchId,
    this.premiumMin,
    this.premiumMax,
    this.confirmedPremium,
    this.confirmedAt,
    this.aboveMaxPct,
    this.overThreshold = false,
    this.confirmReason,
    this.confirmReasonLabel,
    this.refusedAt,
  });

  final String offerId;
  final String officeId;
  final String officeName;
  final ChoiceState state;
  final DateTime? chosenAt;

  /// Prazo de 3 dias úteis (dia, sem hora).
  final DateTime? confirmUntil;

  /// O pedido normal nascido da escolha ("Responder ao pedido").
  final String? requestId;
  final String? batchId;

  /// "Indicativo: {mín} a {máx} €."
  final EuroAmount? premiumMin;
  final EuroAmount? premiumMax;

  /// "Confirmado: {firme} €."
  final EuroAmount? confirmedPremium;
  final DateTime? confirmedAt;

  /// "{n}% acima do máximo" (arredondado para cima, do servidor).
  final int? aboveMaxPct;

  /// Mais de 10% acima: aviso e "Retirar acesso e voltar às ofertas".
  final bool overThreshold;
  final String? confirmReason;
  final String? confirmReasonLabel;
  final DateTime? refusedAt;

  bool get confirmed => confirmedPremium != null;

  static PublicRequestChoice? fromRow(Map<String, dynamic> row) {
    final offer = row['chosen_offer_id'];
    final office = row['chosen_office_id'];
    final state = ChoiceState.parse(row['choice_state']);
    if (offer is! String || office is! String || state == null) return null;
    return PublicRequestChoice(
      offerId: offer,
      officeId: office,
      officeName: _text(row['chosen_office_name']) ?? '',
      state: state,
      chosenAt: _date(row['chosen_at']),
      confirmUntil: _day(row['confirm_until']),
      requestId: _text(row['chosen_request_id']),
      batchId: _text(row['chosen_batch_id']),
      premiumMin: EuroAmount.fromJson(row['chosen_premium_min']),
      premiumMax: EuroAmount.fromJson(row['chosen_premium_max']),
      confirmedPremium: EuroAmount.fromJson(row['confirmed_premium']),
      confirmedAt: _date(row['confirmed_at']),
      aboveMaxPct: _int(row['above_max_pct']),
      overThreshold: row['over_threshold'] == true,
      confirmReason: _text(row['confirm_reason']),
      confirmReasonLabel: _text(row['confirm_reason_label']),
      refusedAt: _date(row['refused_at']),
    );
  }
}

// ---------------------------------------------------------------------------
// Cliente: escolher (`choose_public_request_offer`)
// ---------------------------------------------------------------------------

/// Decisão 3: ao escolher outra oferta, o que acontece ao acesso do
/// escritório escolhido antes.
enum PreviousAccessDecision {
  /// `retirar`: retira a concessão na mesma operação.
  withdraw,

  /// `manter`.
  keep;

  /// O valor do parâmetro (`p_previous_access`) e da rota (`?anterior=`).
  String get code => switch (this) {
    withdraw => 'retirar',
    keep => 'manter',
  };

  static PreviousAccessDecision? parse(Object? v) => switch (v) {
    'retirar' || 'retirado' => withdraw,
    'manter' || 'mantido' => keep,
    _ => null,
  };
}

/// "Acesso dado a {escritório}. Pedido feito.", confirmado pelo servidor.
class OfferChoice {
  const OfferChoice({
    required this.publicRequestId,
    required this.offerId,
    required this.officeId,
    required this.officeName,
    required this.requestId,
    required this.batchId,
    this.grantId,
    this.chosenAt,
    this.confirmUntil,
    this.reaccess = false,
    this.previousOfficeId,
    this.previousAccess,
    this.replayed = false,
  });

  final String publicRequestId;
  final String offerId;
  final String officeId;
  final String officeName;

  /// O pedido normal criado (ecrã de resposta da 005a).
  final String requestId;
  final String batchId;
  final String? grantId;
  final DateTime? chosenAt;

  /// "confirma o prémio até {data}".
  final DateTime? confirmUntil;

  /// Havia acesso retirado antes (voltou a dar acesso).
  final bool reaccess;
  final String? previousOfficeId;
  final PreviousAccessDecision? previousAccess;

  /// Repetição com a mesma chave (nada novo).
  final bool replayed;

  factory OfferChoice.fromRow(Map<String, dynamic> row) {
    final pr = row['public_request_id'];
    final offer = row['offer_id'];
    final office = row['office_id'];
    final request = row['request_id'];
    final batch = row['batch_id'];
    if (pr is! String ||
        offer is! String ||
        office is! String ||
        request is! String ||
        batch is! String) {
      throw const FormatException('Escolha inválida');
    }
    return OfferChoice(
      publicRequestId: pr,
      offerId: offer,
      officeId: office,
      officeName: _text(row['office_name']) ?? '',
      requestId: request,
      batchId: batch,
      grantId: _text(row['grant_id']),
      chosenAt: _date(row['chosen_at']),
      confirmUntil: _day(row['confirm_until']),
      reaccess: row['reaccess'] == true,
      previousOfficeId: _text(row['previous_office_id']),
      previousAccess: PreviousAccessDecision.parse(row['previous_access']),
      replayed: row['replayed'] == true,
    );
  }
}

// ---------------------------------------------------------------------------
// Pedido nascido da escolha (REQUEST_CONTEXT_ROW)
// ---------------------------------------------------------------------------

/// Secções "Confirmar o prémio" e "Pedido público" (mediador) e "Pedido
/// público" no ecrã de resposta da cliente.
class RequestPublicContext {
  const RequestPublicContext({
    required this.requestId,
    required this.publicRequestId,
    required this.ref,
    required this.typeCode,
    required this.typeName,
    required this.district,
    required this.districtLabel,
    required this.summary,
    required this.offer,
    this.offerId,
    this.chosenAt,
    this.confirmUntil,
    this.confirmDeadlinePassed = false,
    this.isCurrent = true,
    this.canConfirm = false,
    this.confirmedPremium,
    this.confirmedAt,
    this.confirmReason,
    this.confirmReasonLabel,
    this.aboveMaxPct,
    this.overThreshold = false,
    this.refusedAt,
  });

  final String requestId;
  final String publicRequestId;
  final String ref;
  final String typeCode;
  final String typeName;
  final String district;
  final String districtLabel;

  /// O resumo publicado (sem marcas de simplificação).
  final List<PublicSummaryLine> summary;

  /// A oferta escolhida.
  final OfferContent offer;
  final String? offerId;
  final DateTime? chosenAt;

  /// "Tem até {data} (3 dias úteis)".
  final DateTime? confirmUntil;

  /// "Prazo de confirmação passado a {confirmUntil}"; ainda pode confirmar.
  final bool confirmDeadlinePassed;

  /// Falso: "O cliente escolheu outra oferta. Este prémio já não pode ser
  /// confirmado."
  final bool isCurrent;
  final bool canConfirm;
  final EuroAmount? confirmedPremium;
  final DateTime? confirmedAt;
  final String? confirmReason;
  final String? confirmReasonLabel;
  final int? aboveMaxPct;
  final bool overThreshold;

  /// O escritório recusou ("Recusado").
  final DateTime? refusedAt;

  bool get confirmed => confirmedPremium != null;
  bool get refused => refusedAt != null;

  factory RequestPublicContext.fromRow(Map<String, dynamic> row) {
    final id = row['request_id'];
    final pr = row['public_request_id'];
    final type = _text(row['type_code']);
    final offer = row['offer'];
    if (id is! String || pr is! String || type == null || offer is! Map) {
      throw const FormatException('Contexto inválido');
    }
    final offerMap = Map<String, dynamic>.from(offer);
    final district = _text(row['district']) ?? '';
    return RequestPublicContext(
      requestId: id,
      publicRequestId: pr,
      ref: _text(row['ref']) ?? '',
      typeCode: type,
      typeName: _text(row['type_name']) ?? type,
      district: district,
      districtLabel: _text(row['district_label']) ?? district,
      summary: PublicSummaryLine.listFromJson(row['summary'], withMarks: false),
      offer: OfferContent.fromJson(offerMap),
      offerId: _text(offerMap['offer_id']),
      chosenAt: _date(row['chosen_at']),
      confirmUntil: _day(row['confirm_until']),
      confirmDeadlinePassed: row['confirm_deadline_passed'] == true,
      isCurrent: row['is_current'] != false,
      canConfirm: row['can_confirm'] == true,
      confirmedPremium: EuroAmount.fromJson(row['confirmed_premium']),
      confirmedAt: _date(row['confirmed_at']),
      confirmReason: _text(row['confirm_reason']),
      confirmReasonLabel: _text(row['confirm_reason_label']),
      aboveMaxPct: _int(row['above_max_pct']),
      overThreshold: row['over_threshold'] == true,
      refusedAt: _date(row['refused_at']),
    );
  }
}

/// Resposta de "Confirmar prémio".
class PremiumConfirmation {
  const PremiumConfirmation(this.context, {this.replayed = false});

  final RequestPublicContext context;
  final bool replayed;
}

/// Resposta de "Recusar o pedido".
class RequestRefusal {
  const RequestRefusal({
    required this.requestId,
    required this.refusedAt,
    this.replayed = false,
  });

  final String requestId;
  final DateTime? refusedAt;
  final bool replayed;

  factory RequestRefusal.fromRow(Map<String, dynamic> row) {
    final id = row['request_id'];
    if (id is! String) throw const FormatException('Recusa inválida');
    return RequestRefusal(
      requestId: id,
      refusedAt: _date(row['refused_at']),
      replayed: row['replayed'] == true,
    );
  }
}

// ---------------------------------------------------------------------------
// Mediador: bloquear pelo resumo
// ---------------------------------------------------------------------------

/// Um bloqueio feito pelo resumo ("Automóvel · Ref. 7KQ-4M2" + "Bloqueado a
/// {data}"). Nunca diz quem é.
class PublicRequestBlock {
  const PublicRequestBlock({
    required this.blockId,
    required this.ref,
    required this.typeCode,
    required this.typeName,
    this.blockedAt,
    this.replayed = false,
  });

  final String blockId;
  final String ref;
  final String typeCode;
  final String typeName;
  final DateTime? blockedAt;

  /// Já estava bloqueado.
  final bool replayed;

  factory PublicRequestBlock.fromRow(Map<String, dynamic> row) {
    final id = row['block_id'];
    final type = _text(row['type_code']);
    if (id is! String || type == null) {
      throw const FormatException('Bloqueio inválido');
    }
    return PublicRequestBlock(
      blockId: id,
      ref: _text(row['ref']) ?? '',
      typeCode: type,
      typeName: _text(row['type_name']) ?? type,
      blockedAt: _date(row['blocked_at']),
      replayed: row['replayed'] == true,
    );
  }
}

/// Resposta de "Desbloquear".
class PublicRequestUnblock {
  const PublicRequestUnblock({
    required this.blockId,
    this.unblockedAt,
    this.replayed = false,
  });

  final String blockId;
  final DateTime? unblockedAt;
  final bool replayed;

  factory PublicRequestUnblock.fromRow(Map<String, dynamic> row) {
    final id = row['block_id'];
    if (id is! String) throw const FormatException('Desbloqueio inválido');
    return PublicRequestUnblock(
      blockId: id,
      unblockedAt: _date(row['unblocked_at']),
      replayed: row['replayed'] == true,
    );
  }
}

// ---------------------------------------------------------------------------
// Falhas
// ---------------------------------------------------------------------------

enum OfferFailureKind {
  network,

  /// `not_authorized`: papel errado (ou mediador sem escritório).
  notAuthorized,

  /// `email_not_confirmed` (escolher).
  emailNotConfirmed,

  /// `invalid_input`: [OfferFailure.detail] = o campo (`insurer`,
  /// `insurer_other`, `coverages`, `deductible`, `valid_days`, `note`,
  /// `idempotency_key`, `previous_access`, `reason`, `origin`, `ids`).
  invalidInput,

  /// `invalid_premium`: detail = `min` | `max` | `order` | `ratio` |
  /// `premium`.
  invalidPremium,

  /// `note_too_long`: detail = o máximo ("200").
  noteTooLong,

  /// `note_has_contact`: detail = `note` | `insurer_other`. "A nota não
  /// pode ter contactos. O cliente vê os seus contactos depois de escolher a
  /// sua oferta."
  noteHasContact,

  /// `offers_closed`: "Este pedido já não aceita ofertas." (todos os casos,
  /// sem distinguir).
  offersClosed,

  /// `idempotency_key_reused`: a mesma chave com outro conteúdo.
  idempotencyKeyReused,

  /// `offer_not_found`: a oferta não é do escritório.
  offerNotFound,

  /// `offer_already_edited`: "Esta oferta já foi alterada. Nada foi
  /// alterado."
  offerAlreadyEdited,

  /// `consent_outdated`: ler a versão em vigor de novo.
  consentOutdated,

  /// `offer_not_available`: "Esta oferta já não pode ser escolhida."
  offerNotAvailable,

  /// `choice_pending`: escolha em vigor dentro do prazo.
  choicePending,

  /// `choice_confirmed`: prémio confirmado e acesso ativo.
  choiceConfirmed,

  /// `previous_access_required`: falta a decisão 3.
  previousAccessRequired,

  /// `request_not_found`: o pedido não é do escritório, sem acesso, ou não
  /// nasceu de uma escolha (sem distinguir).
  requestNotFound,

  /// `reason_required`: acima do máximo sem motivo.
  reasonRequired,

  /// `choice_superseded`: "O cliente escolheu outra oferta. Este prémio já
  /// não pode ser confirmado."
  choiceSuperseded,

  /// `request_refused`: o escritório já recusou este pedido.
  requestRefused,

  /// `already_confirmed`: confirmado antes com outro valor.
  alreadyConfirmed,

  /// `request_closed`: etapa 4 (não se recusa).
  requestClosed,

  /// `premium_confirmed`: pedido de uma escolha já com prémio confirmado
  /// (não se recusa).
  premiumConfirmed,

  /// `client_not_found` (006c): sem concessão com este escritório.
  clientNotFound,

  /// `block_not_found`.
  blockNotFound,

  /// Qualquer outra. Nunca mostrar texto técnico.
  unknown,
}

/// Falha já classificada (nunca a `message` do servidor).
class OfferFailure implements Exception {
  const OfferFailure(this.kind, {this.detail});

  final OfferFailureKind kind;

  /// `details` do servidor (contexto, nunca para mostrar tal como vem).
  final String? detail;

  @override
  String toString() => 'OfferFailure($kind, $detail)';
}

// ---------------------------------------------------------------------------

DateTime? _date(Object? v) => v == null ? null : DateTime.tryParse('$v');

/// Data sem hora (`date` do Postgres, "2026-12-10").
DateTime? _day(Object? v) {
  final d = _date(v);
  return d == null ? null : DateTime(d.year, d.month, d.day);
}

int? _int(Object? v) => v is num ? v.toInt() : int.tryParse('${v ?? ''}');

String? _text(Object? v) => v is String && v.trim().isNotEmpty ? v : null;

List<Map<String, dynamic>> _maps(Object? v) => [
  if (v is List)
    for (final e in v)
      if (e is Map) Map<String, dynamic>.from(e),
];

List<PublicRequestOption> _options(Object? v) => [
  for (final m in _maps(v))
    if (_text(m['value']) != null) PublicRequestOption.fromJson(m),
];
