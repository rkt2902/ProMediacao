// Modelos da 006a (pedido público). Contrato no cabeçalho de
// `supabase/migrations/20261204120000_006a_public_requests.sql`.
//
// Respostas (`answers`) = {field_key: código de uma opção do campo}. Nunca há
// texto livre: só códigos das listas fechadas do catálogo.
//
// 006b: o pedido do cliente ganha o estado inteiro ([MyPublicRequest.phase])
// e a escolha ([MyPublicRequest.choice]); ver `offer_models.dart`.

import 'offer_models.dart';

// ---------------------------------------------------------------------------
// Catálogo (`get_public_request_catalog`, `public_request_districts`,
// `get_public_request_texts`)
// ---------------------------------------------------------------------------

/// Uma opção de uma lista fechada.
class PublicRequestOption {
  const PublicRequestOption({
    required this.value,
    required this.label,
    this.group,
  });

  /// Código enviado nas respostas.
  final String value;
  final String label;

  /// Marca (lista de veículos), para procurar e agrupar; nula nas outras.
  final String? group;

  factory PublicRequestOption.fromJson(Map<String, dynamic> m) {
    final value = m['value'];
    if (value is! String || value.isEmpty) {
      throw const FormatException('Opção inválida');
    }
    return PublicRequestOption(
      value: value,
      label: _text(m['label']) ?? value,
      group: _text(m['group']),
    );
  }
}

/// O campo só existe quando [field] tem o valor [value] (M7 só com
/// "proprietario").
class PublicRequestCondition {
  const PublicRequestCondition({required this.field, required this.value});

  final String field;
  final String value;

  bool holds(Map<String, String> answers) => answers[field] == value;
}

/// Um campo do formulário e do resumo (A1-A11, M1-M11).
class PublicRequestField {
  const PublicRequestField({
    required this.key,
    required this.ref,
    required this.position,
    required this.label,
    required this.required,
    required this.options,
    this.defaultValue,
    this.onlyIf,
  });

  final String key;

  /// "A1", "M7"...
  final String ref;

  /// Ordem do resumo (a ordem do formulário é da app).
  final int position;
  final String label;
  final bool required;

  /// Só as escolhíveis, por ordem.
  final List<PublicRequestOption> options;

  /// Valor que o servidor usa quando um campo opcional falta (A11: "Não
  /// indicado").
  final String? defaultValue;
  final PublicRequestCondition? onlyIf;

  /// O campo existe com estas respostas (sem condição, ou condição
  /// verdadeira). Um campo que não existe não pode ir nas respostas.
  bool appliesTo(Map<String, String> answers) =>
      onlyIf == null || onlyIf!.holds(answers);

  bool allows(String? value) =>
      value != null && options.any((o) => o.value == value);

  PublicRequestOption? optionFor(String? value) {
    for (final o in options) {
      if (o.value == value) return o;
    }
    return null;
  }

  factory PublicRequestField.fromJson(Map<String, dynamic> m) {
    final key = m['key'];
    if (key is! String || key.isEmpty) {
      throw const FormatException('Campo inválido');
    }
    final cond = m['only_if'];
    return PublicRequestField(
      key: key,
      ref: _text(m['ref']) ?? '',
      position: _int(m['position']) ?? 0,
      label: _text(m['label']) ?? key,
      required: m['required'] == true,
      defaultValue: _text(m['default_value']),
      onlyIf: cond is Map && cond['field'] is String && cond['value'] is String
          ? PublicRequestCondition(
              field: cond['field'] as String,
              value: cond['value'] as String,
            )
          : null,
      options: [
        for (final o in _maps(m['options'])) PublicRequestOption.fromJson(o),
      ],
    );
  }
}

/// Um tipo com pedido público (v1: `automovel`, `multirriscos_habitacao`).
class PublicRequestType {
  const PublicRequestType({
    required this.code,
    required this.name,
    required this.sortOrder,
    required this.fields,
  });

  final String code;
  final String name;
  final int sortOrder;

  /// Pela ordem do resumo.
  final List<PublicRequestField> fields;

  PublicRequestField? field(String key) {
    for (final f in fields) {
      if (f.key == key) return f;
    }
    return null;
  }

  /// Campos que existem com estas respostas (M7 sai com "Arrendatário").
  List<PublicRequestField> activeFields(Map<String, String> answers) => [
    for (final f in fields)
      if (f.appliesTo(answers)) f,
  ];

  /// Respostas válidas para enviar: só campos que existem e valores da
  /// lista. Tira os campos condicionais cuja condição é falsa (o servidor
  /// recusa-os) e valores que já não estão no catálogo.
  Map<String, String> cleanAnswers(Map<String, String> answers) {
    final valid = <String, String>{
      for (final f in fields)
        if (f.allows(answers[f.key])) f.key: answers[f.key]!,
    };
    // A condição avalia-se sobre as respostas válidas (uma condição sobre um
    // valor inválido é falsa).
    return {
      for (final f in fields)
        if (valid.containsKey(f.key) && f.appliesTo(valid))
          f.key: valid[f.key]!,
    };
  }

  /// Obrigatórios em falta, pela ordem do resumo.
  List<PublicRequestField> missing(Map<String, String> answers) {
    final clean = cleanAnswers(answers);
    return [
      for (final f in activeFields(clean))
        if (f.required && !clean.containsKey(f.key)) f,
    ];
  }

  factory PublicRequestType.fromRow(Map<String, dynamic> row) {
    final code = row['type_code'];
    if (code is! String || code.isEmpty) {
      throw const FormatException('Tipo inválido');
    }
    final fields = [
      for (final f in _maps(row['fields'])) PublicRequestField.fromJson(f),
    ]..sort((a, b) => a.position.compareTo(b.position));
    return PublicRequestType(
      code: code,
      name: _text(row['type_name']) ?? code,
      sortOrder: _int(row['sort_order']) ?? 0,
      fields: List.unmodifiable(fields),
    );
  }
}

/// Distrito ou região autónoma (`public_request_districts`).
class PublicDistrict {
  const PublicDistrict({
    required this.code,
    required this.name,
    required this.sortOrder,
  });

  final String code;
  final String name;
  final int sortOrder;

  factory PublicDistrict.fromRow(Map<String, dynamic> row) {
    final code = row['code'];
    if (code is! String || code.isEmpty) {
      throw const FormatException('Distrito inválido');
    }
    return PublicDistrict(
      code: code,
      name: _text(row['name']) ?? code,
      sortOrder: _int(row['sort_order']) ?? 0,
    );
  }
}

/// Que texto versionado (`get_public_request_texts().kind`).
enum PublicRequestTextKind {
  /// `publicacao`: autorização da publicação (cliente).
  publication,

  /// `termos_escritorio`: termos dos escritórios (adesão).
  officeTerms,

  /// `aviso_privacidade`: aviso de privacidade do registo aberto (1b).
  privacyNotice;

  static PublicRequestTextKind? parse(Object? v) => switch (v) {
    'publicacao' => publication,
    'termos_escritorio' => officeTerms,
    'aviso_privacidade' => privacyNotice,
    _ => null,
  };
}

/// Versão em vigor de um texto. Mostrar "Versão do texto: {version}" (+
/// " · rascunho" se [isDraft]).
class PublicRequestText {
  const PublicRequestText({
    required this.kind,
    required this.version,
    required this.content,
    this.isDraft = false,
    this.needsLegalReview = false,
  });

  final PublicRequestTextKind kind;
  final String version;
  final String content;
  final bool isDraft;
  final bool needsLegalReview;

  /// Nulo se o `kind` é desconhecido (ignorado).
  static PublicRequestText? fromRow(Map<String, dynamic> row) {
    final kind = PublicRequestTextKind.parse(row['kind']);
    final version = _text(row['version']);
    if (kind == null || version == null) return null;
    return PublicRequestText(
      kind: kind,
      version: version,
      content: row['content'] is String ? row['content'] as String : '',
      isDraft: row['is_draft'] == true,
      needsLegalReview: row['needs_legal_review'] == true,
    );
  }
}

// ---------------------------------------------------------------------------
// Resumo (a folha pública)
// ---------------------------------------------------------------------------

/// Uma linha da folha pública: rótulo | valor publicado.
///
/// As marcas de simplificação ([simplified], [originalLabel]) só existem do
/// lado do cliente (pré-visualização e o seu pedido); nas leituras do
/// mediador são sempre falsas/nulas.
class PublicSummaryLine {
  const PublicSummaryLine({
    required this.key,
    required this.ref,
    required this.label,
    required this.value,
    required this.valueLabel,
    this.simplified = false,
    this.originalValue,
    this.originalLabel,
  });

  final String key;
  final String ref;
  final String label;

  /// Código publicado.
  final String value;

  /// O que se mostra.
  final String valueLabel;

  /// Generalizado no servidor: "Simplificámos isto para não ser
  /// reconhecido. Escolheu {originalLabel}."
  final bool simplified;
  final String? originalValue;
  final String? originalLabel;

  /// Linha de `preview_public_request`.
  factory PublicSummaryLine.fromPreviewRow(Map<String, dynamic> row) {
    final key = row['field_key'];
    if (key is! String || key.isEmpty) {
      throw const FormatException('Linha do resumo inválida');
    }
    final simplified = row['simplified'] == true;
    return PublicSummaryLine(
      key: key,
      ref: _text(row['ref']) ?? '',
      label: _text(row['label']) ?? key,
      value: _text(row['value']) ?? '',
      valueLabel: _text(row['value_label']) ?? _text(row['value']) ?? '',
      simplified: simplified,
      originalValue: simplified ? _text(row['original_value']) : null,
      originalLabel: simplified ? _text(row['original_label']) : null,
    );
  }

  /// Elemento do `summary` jsonb. [withMarks] = falso no mediador: as marcas
  /// são ignoradas mesmo que venham.
  factory PublicSummaryLine.fromJson(
    Map<String, dynamic> m, {
    required bool withMarks,
  }) {
    final key = m['key'];
    if (key is! String || key.isEmpty) {
      throw const FormatException('Linha do resumo inválida');
    }
    final simplified = withMarks && m['simplified'] == true;
    return PublicSummaryLine(
      key: key,
      ref: _text(m['ref']) ?? '',
      label: _text(m['label']) ?? key,
      value: _text(m['value']) ?? '',
      valueLabel: _text(m['value_label']) ?? _text(m['value']) ?? '',
      simplified: simplified,
      originalLabel: simplified ? _text(m['original_label']) : null,
    );
  }

  static List<PublicSummaryLine> listFromJson(
    Object? v, {
    required bool withMarks,
  }) => [
    for (final m in _maps(v))
      PublicSummaryLine.fromJson(m, withMarks: withMarks),
  ];
}

// ---------------------------------------------------------------------------
// Pedido público do cliente
// ---------------------------------------------------------------------------

/// Estado calculado no servidor a cada leitura.
enum PublicRequestStatus {
  /// `a_espera`: "À espera de ofertas, até {openUntil}".
  waiting,

  /// `sem_ofertas`: "Terminou sem ofertas a {closedAt}".
  noOffers,

  /// `cancelado`: "Cancelado por si a {cancelledAt}".
  cancelled,

  /// Qualquer outro (os reservados da 006b ou desconhecidos): fechado, sem
  /// ações.
  closed;

  static PublicRequestStatus parse(Object? v) => switch (v) {
    'a_espera' => waiting,
    'sem_ofertas' => noOffers,
    'cancelado' => cancelled,
    _ => closed,
  };

  /// "Cancelar o pedido" existe (o servidor revalida).
  bool get canCancel => this == waiting;

  /// Conta como "em curso" (limite por tipo).
  bool get isOngoing => this == waiting;
}

/// Uma linha de "Pedidos públicos" em "Os meus pedidos"
/// (`list_my_public_requests`), e a cabeça do pedido.
class MyPublicRequest {
  const MyPublicRequest({
    required this.id,
    required this.ref,
    required this.typeCode,
    required this.typeName,
    required this.district,
    required this.districtLabel,
    required this.status,
    required this.publishedAt,
    required this.openUntil,
    this.cancelledAt,
    this.closedAt,
    this.offersCount = 0,
    this.offersMax = defaultOffersMax,
    this._phase,
    this.offersUntil,
    this.chooseUntil,
    this.canChoose = false,
    this.chooseBlock,
    this.choice,
    this.confirmUntilIfChosenNow,
  });

  /// Sem o estado inteiro (construído à mão), o da 006a.
  static PublicRequestPhase _phaseOf(PublicRequestStatus s) => switch (s) {
    PublicRequestStatus.waiting => PublicRequestPhase.waiting,
    PublicRequestStatus.noOffers => PublicRequestPhase.noOffers,
    PublicRequestStatus.cancelled => PublicRequestPhase.cancelled,
    PublicRequestStatus.closed => PublicRequestPhase.unknown,
  };

  static const defaultOffersMax = 3;

  final String id;

  /// "Ref. 7KQ-4M2".
  final String ref;
  final String typeCode;
  final String typeName;
  final String district;
  final String districtLabel;
  final PublicRequestStatus status;
  final DateTime publishedAt;
  final DateTime openUntil;
  final DateTime? cancelledAt;

  /// `sem_ofertas`: open_until; `cancelado`: cancelled_at; 006b:
  /// `expirado`: choose_until; `confirmado`: confirmed_at.
  final DateTime? closedAt;
  final int offersCount;
  final int offersMax;

  // ---- 006b (CLIENT_STATE_COLS) --------------------------------------------

  final PublicRequestPhase? _phase;

  /// O estado inteiro do servidor (a 006a só distingue 4 em [status]).
  PublicRequestPhase get phase => _phase ?? _phaseOf(status);

  /// "Aceita ofertas até {offersUntil}" (o mais cedo entre os 5 dias, a 3.ª
  /// oferta e a 1.ª escolha).
  final DateTime? offersUntil;

  /// "Escolha até {chooseUntil}" (offersUntil + 14 dias).
  final DateTime? chooseUntil;

  /// A cliente pode escolher (outra) oferta agora.
  final bool canChoose;

  /// Porque não pode escolher (nulo quando pode).
  final ChooseBlock? chooseBlock;

  /// A escolha em vigor (ou a última); nula sem escolha.
  final PublicRequestChoice? choice;

  /// Passo 3 de "O que acontece a seguir" na página de escolha ("O
  /// escritório confirma o prémio até {data} (3 dias úteis)").
  final DateTime? confirmUntilIfChosenNow;

  /// Conta como "em curso" (limite de 2 por tipo): à espera, com ofertas,
  /// para escolher, e escolhido antes de [chooseUntil].
  bool isOngoingAt(DateTime now) => switch (phase) {
    PublicRequestPhase.waiting ||
    PublicRequestPhase.withOffers ||
    PublicRequestPhase.toChoose => true,
    PublicRequestPhase.chosen =>
      chooseUntil == null || now.isBefore(chooseUntil!),
    _ => false,
  };

  factory MyPublicRequest.fromRow(Map<String, dynamic> row) {
    final id = row['public_request_id'];
    final published = _date(row['published_at']);
    final until = _date(row['open_until']);
    final type = _text(row['type_code']);
    if (id is! String || published == null || until == null || type == null) {
      throw const FormatException('Pedido público inválido');
    }
    final district = _text(row['district']) ?? '';
    return MyPublicRequest(
      id: id,
      ref: _text(row['ref']) ?? '',
      typeCode: type,
      typeName: _text(row['type_name']) ?? type,
      district: district,
      districtLabel: _text(row['district_label']) ?? district,
      status: PublicRequestStatus.parse(row['status']),
      publishedAt: published,
      openUntil: until,
      cancelledAt: _date(row['cancelled_at']),
      closedAt: _date(row['closed_at']),
      offersCount: _int(row['offers_count']) ?? 0,
      offersMax: _int(row['offers_max']) ?? defaultOffersMax,
      phase: PublicRequestPhase.parse(row['status']),
      offersUntil: _date(row['offers_until']),
      chooseUntil: _date(row['choose_until']),
      canChoose: row['can_choose'] == true,
      chooseBlock: ChooseBlock.parse(row['choose_block']),
      choice: PublicRequestChoice.fromRow(row),
      confirmUntilIfChosenNow: _day(row['confirm_until_if_chosen_now']),
    );
  }
}

/// Uma página de `list_my_public_requests`.
class MyPublicRequestsPage {
  const MyPublicRequestsPage({
    this.items = const [],
    this.totalCount = 0,
    this.ongoingCount = 0,
  });

  final List<MyPublicRequest> items;

  /// Todos os pedidos públicos do cliente (para a contagem da secção).
  final int totalCount;

  /// Em curso (todas as páginas).
  final int ongoingCount;
}

/// Ecrã "Pedido público" do cliente (`get_my_public_request`).
class MyPublicRequestDetail {
  const MyPublicRequestDetail({
    required this.request,
    required this.consentVersion,
    required this.summary,
  });

  final MyPublicRequest request;

  /// A versão da autorização aceite na publicação.
  final String consentVersion;

  /// A folha publicada, com as marcas só do cliente.
  final List<PublicSummaryLine> summary;

  factory MyPublicRequestDetail.fromRow(Map<String, dynamic> row) =>
      MyPublicRequestDetail(
        request: MyPublicRequest.fromRow(row),
        consentVersion: _text(row['consent_version']) ?? '',
        summary: PublicSummaryLine.listFromJson(
          row['summary'],
          withMarks: true,
        ),
      );
}

/// Limites e uso de um tipo (`public_request_quota`). Servem para avisar
/// antes; o servidor revalida sempre.
class PublicRequestQuota {
  const PublicRequestQuota({
    required this.typeCode,
    required this.typeName,
    this.maxOpenPerType = 2,
    this.openCount = 0,
    this.maxPer30d = 5,
    this.count30d = 0,
    this.retryAt,
    this.canPublish = true,
    this.emailConfirmed = true,
    this.refused = false,
  });

  final String typeCode;
  final String typeName;
  final int maxOpenPerType;
  final int openCount;
  final int maxPer30d;
  final int count30d;

  /// Quando volta a poder publicar (só com um limite atingido).
  final DateTime? retryAt;
  final bool canPublish;
  final bool emailConfirmed;

  /// O servidor acabou de recusar por limite (ver [limited]).
  final bool refused;

  /// Algum limite atingido (o email por confirmar não é limite).
  bool get limitReached =>
      refused || openCount >= maxOpenPerType || count30d >= maxPer30d;

  factory PublicRequestQuota.fromRow(Map<String, dynamic> row) {
    final code = _text(row['type_code']);
    if (code == null) throw const FormatException('Limite inválido');
    return PublicRequestQuota(
      typeCode: code,
      typeName: _text(row['type_name']) ?? code,
      maxOpenPerType: _int(row['max_open_per_type']) ?? 2,
      openCount: _int(row['open_count']) ?? 0,
      maxPer30d: _int(row['max_per_30d']) ?? 5,
      count30d: _int(row['count_30d']) ?? 0,
      retryAt: _date(row['retry_at']),
      canPublish: row['can_publish'] != false,
      emailConfirmed: row['email_confirmed'] != false,
    );
  }

  /// Depois de uma recusa por limite no servidor: fica no limite até à
  /// próxima leitura.
  PublicRequestQuota limited(DateTime? at) => PublicRequestQuota(
    typeCode: typeCode,
    typeName: typeName,
    maxOpenPerType: maxOpenPerType,
    openCount: openCount,
    maxPer30d: maxPer30d,
    count30d: count30d,
    retryAt: at ?? retryAt,
    canPublish: false,
    emailConfirmed: emailConfirmed,
    refused: true,
  );
}

/// Que limite recusou a publicação (`outcome`).
enum PublicRequestLimit {
  /// `type_limit`: 2 pedidos em curso deste tipo.
  type,

  /// `monthly_limit`: 5 publicações em 30 dias.
  monthly,

  /// Reservado (006c) `global_limit`: "De momento não é possível publicar.
  /// Tente mais tarde."
  global,
}

/// Resultado de `publish_public_request`. Só [PublicRequestPublished] é
/// "Pedido publicado".
sealed class PublishPublicRequestOutcome {
  const PublishPublicRequestOutcome();
}

/// `outcome = 'created'`.
class PublicRequestPublished extends PublishPublicRequestOutcome {
  const PublicRequestPublished({
    required this.publicRequestId,
    required this.ref,
    required this.status,
    required this.publishedAt,
    required this.openUntil,
    this.replayed = false,
  });

  final String publicRequestId;
  final String ref;
  final PublicRequestStatus status;
  final DateTime publishedAt;
  final DateTime openUntil;

  /// Repetição com a mesma chave (nada novo foi criado nem notificado).
  final bool replayed;
}

/// Recusa por limite (não é erro; nada criado). Copy: "Atingiu o limite de
/// pedidos públicos. Pode voltar a publicar a {retryAt}."
class PublicRequestLimited extends PublishPublicRequestOutcome {
  const PublicRequestLimited(this.limit, {this.retryAt});

  final PublicRequestLimit limit;
  final DateTime? retryAt;
}

/// Resultado de `cancel_public_request`.
class CancelledPublicRequest {
  const CancelledPublicRequest({
    required this.publicRequestId,
    required this.status,
    required this.cancelledAt,
    this.replayed = false,
  });

  final String publicRequestId;
  final PublicRequestStatus status;
  final DateTime? cancelledAt;

  /// Já estava cancelado.
  final bool replayed;

  factory CancelledPublicRequest.fromRow(Map<String, dynamic> row) {
    final id = row['public_request_id'];
    if (id is! String) throw const FormatException('Cancelamento inválido');
    return CancelledPublicRequest(
      publicRequestId: id,
      status: PublicRequestStatus.parse(row['status']),
      cancelledAt: _date(row['cancelled_at']),
      replayed: row['replayed'] == true,
    );
  }
}

// ---------------------------------------------------------------------------
// Mediador: adesão do escritório
// ---------------------------------------------------------------------------

/// Adesão do escritório (`get_office_public_settings` e as escritas).
class OfficePublicSettings {
  const OfficePublicSettings({
    required this.officeId,
    this.enabled = false,
    this.suspended = false,
    this.officeDistrict,
    this.officeDistrictLabel,
    this.asfNumber,
    this.typeCodes = const [],
    this.districts = const [],
    this.termsVersion,
    this.termsCurrentVersion,
    this.termsOutdated = true,
    this.enabledAt,
    this.updatedAt,
  });

  final String officeId;
  final bool enabled;

  /// "A receção de pedidos públicos está suspensa. Fale com a equipa do ProDossier."
  final bool suspended;
  final String? officeDistrict;
  final String? officeDistrictLabel;

  /// 9 dígitos, sem espaços.
  final String? asfNumber;
  final List<String> typeCodes;
  final List<String> districts;

  /// A versão aceite.
  final String? termsVersion;

  /// A versão em vigor.
  final String? termsCurrentVersion;

  /// Tem de aceitar de novo (também sem adesão).
  final bool termsOutdated;
  final DateTime? enabledAt;
  final DateTime? updatedAt;

  factory OfficePublicSettings.fromRow(Map<String, dynamic> row) {
    final id = row['office_id'];
    if (id is! String) throw const FormatException('Adesão inválida');
    return OfficePublicSettings(
      officeId: id,
      enabled: row['enabled'] == true,
      suspended: row['suspended'] == true,
      officeDistrict: _text(row['office_district']),
      officeDistrictLabel: _text(row['office_district_label']),
      asfNumber: _text(row['asf_number']),
      typeCodes: _strings(row['type_codes']),
      districts: _strings(row['districts']),
      termsVersion: _text(row['terms_version']),
      termsCurrentVersion: _text(row['terms_current_version']),
      termsOutdated: row['terms_outdated'] != false,
      enabledAt: _date(row['enabled_at']),
      updatedAt: _date(row['updated_at']),
    );
  }
}

// ---------------------------------------------------------------------------
// Mediador: lista e resumo
// ---------------------------------------------------------------------------

/// Um pedido público visto pelo mediador (lista e resumo). Nunca tem o
/// cliente, datas exatas nem as marcas de simplificação.
class MediatorPublicRequest {
  const MediatorPublicRequest({
    required this.id,
    required this.ref,
    required this.typeCode,
    required this.typeName,
    required this.district,
    required this.districtLabel,
    required this.summary,
    required this.publishedDaysAgo,
    required this.offersCount,
    required this.offersMax,
    required this.offersUntil,
  });

  final String id;

  /// "Ref. 7KQ-4M2" (aleatória).
  final String ref;
  final String typeCode;
  final String typeName;
  final String district;
  final String districtLabel;
  final List<PublicSummaryLine> summary;

  /// Dias de calendário (Lisboa): 0 = "Hoje", n = "Há n dias".
  final int publishedDaysAgo;

  /// "Ofertas: n de 3".
  final int offersCount;
  final int offersMax;

  /// "Ofertas até {data}": só a data (sem hora).
  final DateTime? offersUntil;

  factory MediatorPublicRequest.fromRow(Map<String, dynamic> row) {
    final id = row['public_request_id'];
    final type = _text(row['type_code']);
    if (id is! String || type == null) {
      throw const FormatException('Pedido público inválido');
    }
    final district = _text(row['district']) ?? '';
    return MediatorPublicRequest(
      id: id,
      ref: _text(row['ref']) ?? '',
      typeCode: type,
      typeName: _text(row['type_name']) ?? type,
      district: district,
      districtLabel: _text(row['district_label']) ?? district,
      summary: PublicSummaryLine.listFromJson(row['summary'], withMarks: false),
      publishedDaysAgo: _int(row['published_days_ago']) ?? 0,
      offersCount: _int(row['offers_count']) ?? 0,
      offersMax: _int(row['offers_max']) ?? MyPublicRequest.defaultOffersMax,
      offersUntil: _day(row['offers_until']),
    );
  }
}

/// Resultado de `list_public_requests`.
sealed class MediatorPublicRequestsOutcome {
  const MediatorPublicRequestsOutcome();
}

/// `outcome = 'ok'` (ou sem linhas: lista vazia).
class MediatorPublicRequestsPage extends MediatorPublicRequestsOutcome {
  const MediatorPublicRequestsPage({
    this.items = const [],
    this.totalCount = 0,
  });

  final List<MediatorPublicRequest> items;

  /// "A mostrar 6 de 23". 0 sem linhas (inclui uma página para lá do fim).
  final int totalCount;
}

/// `outcome = 'read_limit'`: "Atingiu o limite de consultas. Tente daqui a
/// pouco."
class MediatorPublicReadLimited extends MediatorPublicRequestsOutcome {
  const MediatorPublicReadLimited({this.retryAt});

  final DateTime? retryAt;
}

/// Resultado de `get_public_request_summary`.
sealed class MediatorPublicSummaryOutcome {
  const MediatorPublicSummaryOutcome();
}

class MediatorPublicSummaryFound extends MediatorPublicSummaryOutcome {
  const MediatorPublicSummaryFound(this.request);

  final MediatorPublicRequest request;
}

/// 0 linhas: "Este pedido já não está disponível" (todos os casos, sem
/// distinguir).
class MediatorPublicSummaryUnavailable extends MediatorPublicSummaryOutcome {
  const MediatorPublicSummaryUnavailable();
}

class MediatorPublicSummaryReadLimited extends MediatorPublicSummaryOutcome {
  const MediatorPublicSummaryReadLimited({this.retryAt});

  final DateTime? retryAt;
}

// ---------------------------------------------------------------------------
// Falhas
// ---------------------------------------------------------------------------

enum PublicRequestFailureKind {
  network,

  /// `not_authorized`: papel errado (ou mediador sem escritório).
  notAuthorized,

  /// `invalid_type`: tipo inexistente, inativo ou não público
  /// ([PublicRequestFailure.detail] = type_code).
  invalidType,

  /// `missing_answers`: [PublicRequestFailure.fieldKeys] = em falta.
  missingAnswers,

  /// `invalid_answer`: [PublicRequestFailure.detail] = field_key ou
  /// `answers`.
  invalidAnswer,

  /// `email_not_confirmed`.
  emailNotConfirmed,

  /// `invalid_input`: detail = `idempotency_key`, `office_district`,
  /// `types` ou `districts`.
  invalidInput,

  /// `consent_outdated`: a versão da autorização mudou (ler os textos de
  /// novo e mostrar o novo).
  consentOutdated,

  /// `idempotency_key_reused`: a mesma chave com outro conteúdo.
  idempotencyKeyReused,

  /// `not_found`: o pedido não existe ou não é seu (sem distinguir).
  notFound,

  /// `request_closed`: já não está à espera (p.ex. o prazo passou).
  requestClosed,

  /// `office_suspended`: "A receção de pedidos públicos está suspensa. Fale
  /// com a ProMediacao."
  officeSuspended,

  /// `invalid_asf_number`: o n.º ASF não tem 9 dígitos.
  invalidAsfNumber,

  /// `terms_outdated`: os termos dos escritórios mudaram (aceitar de novo).
  termsOutdated,

  /// Qualquer outra. Nunca mostrar texto técnico.
  unknown,
}

/// Falha já classificada (nunca a `message` do servidor).
class PublicRequestFailure implements Exception {
  const PublicRequestFailure(this.kind, {this.detail});

  final PublicRequestFailureKind kind;

  /// `details` do servidor (contexto, nunca para mostrar tal como vem).
  final String? detail;

  /// `missing_answers`: as chaves em falta, por ordem.
  List<String> get fieldKeys => kind == PublicRequestFailureKind.missingAnswers
      ? [
          for (final k in (detail ?? '').split(','))
            if (k.trim().isNotEmpty) k.trim(),
        ]
      : const [];

  /// As respostas já não servem (catálogo mudou ou valor recusado): voltar
  /// ao formulário.
  bool get answersRejected =>
      kind == PublicRequestFailureKind.missingAnswers ||
      kind == PublicRequestFailureKind.invalidAnswer ||
      kind == PublicRequestFailureKind.invalidType;

  @override
  String toString() => 'PublicRequestFailure($kind, $detail)';
}

// ---------------------------------------------------------------------------

DateTime? _date(Object? v) => v == null ? null : DateTime.tryParse('$v');

/// Data sem hora (`date` do Postgres, "2026-12-08").
DateTime? _day(Object? v) {
  final d = _date(v);
  return d == null ? null : DateTime(d.year, d.month, d.day);
}

int? _int(Object? v) => v is num ? v.toInt() : int.tryParse('${v ?? ''}');

String? _text(Object? v) => v is String && v.trim().isNotEmpty ? v : null;

List<String> _strings(Object? v) => [
  if (v is List)
    for (final e in v)
      if (e is String && e.isNotEmpty) e,
];

List<Map<String, dynamic>> _maps(Object? v) => [
  if (v is List)
    for (final e in v)
      if (e is Map) Map<String, dynamic>.from(e),
];
