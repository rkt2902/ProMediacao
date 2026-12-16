/// "Os meus seguros" (008). Modelos das linhas das RPCs de
/// `docs/features/008-meus-seguros/04-contract.md`. A app nunca calcula
/// "hoje" nem os dias: usa [ClientInsurance.daysLeft] e
/// [ClientInsurance.needsUpdate], que vêm do servidor (dias de Lisboa).
library;

/// Código da seguradora "Outra" (o nome vai em `insurer_other`).
const otherInsurerCode = 'outra';

/// Um seguro declarado pelo cliente (CLIENT_INSURANCE_ROW).
class ClientInsurance {
  const ClientInsurance({
    required this.id,
    required this.typeCode,
    required this.typeName,
    required this.insurer,
    required this.insurerLabel,
    required this.renewalDate,
    required this.daysLeft,
    required this.needsUpdate,
    this.insurerOther,
    this.annualPremiumCents,
    this.note,
    this.createdAt,
    this.updatedAt,
  });

  final String id;
  final String typeCode;

  /// "Automóvel", "Saúde", …
  final String typeName;

  /// Código da lista, ou [otherInsurerCode].
  final String insurer;

  /// O que se mostra sempre: o rótulo da lista ou o nome escrito com "Outra".
  final String insurerLabel;

  /// O nome escrito com "Outra"; nulo nas outras.
  final String? insurerOther;

  /// Dia indicado pelo cliente (data local, sem hora).
  final DateTime renewalDate;

  /// `renewal_date` − hoje (Lisboa). Negativo: a data já passou.
  final int daysLeft;

  /// A data já passou: grupo "Data a atualizar" (2.2).
  final bool needsUpdate;

  /// Prémio anual em cêntimos de euro; nulo = não indicado.
  final int? annualPremiumCents;

  /// Nota (já aparada pelo servidor); nula = sem nota.
  final String? note;

  final DateTime? createdAt;
  final DateTime? updatedAt;

  /// Renova nos próximos 60 dias (grupo "Renovam nos próximos 60 dias").
  bool get renewsSoon => !needsUpdate && daysLeft <= soonDays;

  static const soonDays = 60;

  /// O formulário com os dados deste seguro (edição).
  InsuranceInput toInput() => InsuranceInput(
    typeCode: typeCode,
    insurer: insurer,
    insurerOther: insurerOther,
    renewalDate: renewalDate,
    annualPremiumCents: annualPremiumCents,
    note: note,
  );

  /// Linha de `list_my_client_insurances` e afins. Lança [FormatException]
  /// se faltar algo essencial.
  factory ClientInsurance.fromRow(Map<String, dynamic> row) {
    final id = row['insurance_id'];
    final type = row['type_code'];
    final insurer = row['insurer'];
    final renewal = parseDay(row['renewal_date']);
    final days = row['days_left'];
    if (id is! String ||
        type is! String ||
        insurer is! String ||
        renewal == null ||
        days is! num) {
      throw const FormatException('Seguro inválido');
    }
    final other = _text(row['insurer_other']);
    return ClientInsurance(
      id: id,
      typeCode: type,
      typeName: _text(row['type_name']) ?? type,
      insurer: insurer,
      insurerLabel: _text(row['insurer_label']) ?? other ?? insurer,
      insurerOther: other,
      renewalDate: renewal,
      daysLeft: days.toInt(),
      needsUpdate: row['needs_update'] == true || days < 0,
      annualPremiumCents: parseCents(row['annual_premium']),
      note: _text(row['note']),
      createdAt: _instant(row['created_at']),
      updatedAt: _instant(row['updated_at']),
    );
  }

  /// Ordem da lista (2.2), a mesma do servidor: primeiro as datas de hoje em
  /// diante (a mais próxima primeiro), depois as passadas (a que passou há
  /// menos tempo primeiro).
  static int compare(ClientInsurance a, ClientInsurance b) {
    if (a.needsUpdate != b.needsUpdate) return a.needsUpdate ? 1 : -1;
    final byDays = a.needsUpdate
        ? b.daysLeft.compareTo(a.daysLeft)
        : a.daysLeft.compareTo(b.daysLeft);
    return byDays != 0 ? byDays : a.id.compareTo(b.id);
  }
}

/// O que o formulário envia (criar e editar substituem todos os campos).
class InsuranceInput {
  const InsuranceInput({
    required this.typeCode,
    required this.insurer,
    required this.renewalDate,
    this.insurerOther,
    this.annualPremiumCents,
    this.note,
  });

  final String typeCode;
  final String insurer;

  /// Só conta com [insurer] == [otherInsurerCode].
  final String? insurerOther;
  final DateTime renewalDate;
  final int? annualPremiumCents;
  final String? note;

  /// Parâmetros comuns de `create_client_insurance` e
  /// `update_client_insurance`.
  Map<String, dynamic> toParams() => {
    'p_type_code': typeCode,
    'p_insurer': insurer,
    'p_insurer_other': insurer == otherInsurerCode ? insurerOther : null,
    'p_renewal_date': formatDay(renewalDate),
    'p_annual_premium': annualPremiumCents == null
        ? null
        : annualPremiumCents! / 100,
    'p_note': note,
  };

  /// Igualdade de conteúdo (a mesma chave de criação só com o mesmo
  /// conteúdo).
  String get fingerprint => [
    typeCode,
    insurer,
    insurer == otherInsurerCode ? (insurerOther ?? '').trim() : '',
    formatDay(renewalDate),
    annualPremiumCents ?? '',
    (note ?? '').trim(),
  ].join('|');
}

/// Um tipo de seguro ativo (`get_client_insurance_options().types`).
class InsuranceTypeOption {
  const InsuranceTypeOption({
    required this.code,
    required this.label,
    this.publicRequest = false,
  });

  final String code;
  final String label;

  /// Tem pedido público (hoje só Automóvel e Multirriscos Habitação, 5.1).
  final bool publicRequest;
}

/// Uma seguradora de referência, ou "Outra" (sempre a última).
class InsurerOption {
  const InsurerOption({required this.code, required this.label});

  final String code;
  final String label;

  bool get isOther => code == otherInsurerCode;
}

/// Listas e limites do formulário (`get_client_insurance_options`).
class InsuranceOptions {
  const InsuranceOptions({
    required this.types,
    required this.insurers,
    required this.today,
    required this.renewalMin,
    required this.renewalMax,
    this.maxInsurances = defaultMaxInsurances,
    this.insurancesCount = 0,
    this.insurerOtherMax = defaultInsurerOtherMax,
    this.noteMax = defaultNoteMax,
    this.premiumMaxCents = defaultPremiumMaxCents,
  });

  static const defaultMaxInsurances = 30;
  static const defaultInsurerOtherMax = 60;
  static const defaultNoteMax = 200;
  static const defaultPremiumMaxCents = 9999999;

  final List<InsuranceTypeOption> types;
  final List<InsurerOption> insurers;
  final int maxInsurances;
  final int insurancesCount;
  final int insurerOtherMax;
  final int noteMax;
  final int premiumMaxCents;

  /// Hoje em Lisboa e os limites do campo da data (hoje − 1 ano, hoje + 2
  /// anos, inclusive).
  final DateTime today;
  final DateTime renewalMin;
  final DateTime renewalMax;

  InsuranceTypeOption? type(String? code) {
    for (final t in types) {
      if (t.code == code) return t;
    }
    return null;
  }

  InsurerOption? insurer(String? code) {
    for (final i in insurers) {
      if (i.code == code) return i;
    }
    return null;
  }

  /// Tipos com pedido público, pela ordem do catálogo ("Automóvel e
  /// Multirriscos Habitação").
  List<InsuranceTypeOption> get publicTypes => [
    for (final t in types)
      if (t.publicRequest) t,
  ];

  factory InsuranceOptions.fromRow(Map<String, dynamic> row) {
    final today = parseDay(row['today']);
    final min = parseDay(row['renewal_min']);
    final max = parseDay(row['renewal_max']);
    if (today == null || min == null || max == null) {
      throw const FormatException('Opções inválidas');
    }
    return InsuranceOptions(
      types: [
        for (final t in _list(row['types']))
          if (t['value'] is String)
            InsuranceTypeOption(
              code: t['value'] as String,
              label: _text(t['label']) ?? t['value'] as String,
              publicRequest: t['public_request'] == true,
            ),
      ],
      insurers: [
        for (final i in _list(row['insurers']))
          if (i['value'] is String)
            InsurerOption(
              code: i['value'] as String,
              label: _text(i['label']) ?? i['value'] as String,
            ),
      ],
      today: today,
      renewalMin: min,
      renewalMax: max,
      maxInsurances: _int(row['max_insurances']) ?? defaultMaxInsurances,
      insurancesCount: _int(row['insurances_count']) ?? 0,
      insurerOtherMax: _int(row['insurer_other_max']) ?? defaultInsurerOtherMax,
      noteMax: _int(row['note_max']) ?? defaultNoteMax,
      premiumMaxCents: parseCents(row['premium_max']) ?? defaultPremiumMaxCents,
    );
  }
}

/// Resposta de criar (`replayed`: a mesma chave já tinha criado este seguro)
/// e de editar (`dateChanged`: os avisos recomeçam, 3.2).
class InsuranceSaveResult {
  const InsuranceSaveResult(
    this.insurance, {
    this.replayed = false,
    this.dateChanged = false,
  });

  final ClientInsurance insurance;
  final bool replayed;
  final bool dateChanged;
}

/// Resposta de apagar (`delete_client_insurance`).
class InsuranceDeleteResult {
  const InsuranceDeleteResult({
    required this.id,
    this.notificationsDeleted = 0,
  });

  final String id;
  final int notificationsDeleted;
}

// ---------------------------------------------------------------------------
// Falhas
// ---------------------------------------------------------------------------

enum InsuranceFailureKind {
  /// Sem ligação ou servidor inalcançável.
  network,

  /// Não existe, é nulo ou é de outro cliente (nunca se distingue, 3.4).
  notFound,

  /// Campo inválido ([InsuranceFailure.field]).
  invalidInput,

  /// 31.º seguro (`insurance_limit`, [InsuranceFailure.limit]).
  limit,

  /// A mesma chave de criação com outro conteúdo (erro de programação:
  /// gerar chave nova e voltar a guardar).
  keyReused,

  /// Conta em carência: o router leva ao ecrã da carência (007a).
  deletionPending,

  /// Sem sessão, não é cliente, conta apagada.
  notAuthorized,

  /// Qualquer outra falha. Nunca mostrar texto técnico.
  unknown,
}

/// Campo recusado pelo servidor (`details` de `invalid_input`).
enum InsuranceField {
  type('type'),
  insurer('insurer'),
  insurerOther('insurer_other'),
  renewalDate('renewal_date'),
  annualPremium('annual_premium'),
  note('note'),
  idempotencyKey('idempotency_key');

  const InsuranceField(this.code);

  final String code;

  static InsuranceField? parse(Object? v) {
    for (final f in values) {
      if (f.code == v) return f;
    }
    return null;
  }
}

class InsuranceFailure implements Exception {
  const InsuranceFailure(this.kind, {this.field, this.limit});

  final InsuranceFailureKind kind;
  final InsuranceField? field;

  /// O limite (30) em [InsuranceFailureKind.limit].
  final int? limit;

  @override
  String toString() =>
      'InsuranceFailure($kind${field == null ? '' : ', '
                '${field!.code}'})';
}

// ---------------------------------------------------------------------------
// Auxiliares de leitura
// ---------------------------------------------------------------------------

/// "2027-03-12" -> data local sem hora. Nulo se não for uma data.
DateTime? parseDay(Object? v) {
  if (v is! String) return null;
  final m = RegExp(r'^(\d{4})-(\d{2})-(\d{2})').firstMatch(v);
  if (m == null) return null;
  final d = DateTime(
    int.parse(m.group(1)!),
    int.parse(m.group(2)!),
    int.parse(m.group(3)!),
  );
  return d.month == int.parse(m.group(2)!) ? d : null;
}

/// Data local sem hora -> "2027-03-12".
String formatDay(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-'
    '${d.month.toString().padLeft(2, '0')}-'
    '${d.day.toString().padLeft(2, '0')}';

/// `numeric` em euros (número ou texto) -> cêntimos. Nulo se vazio.
int? parseCents(Object? v) {
  if (v is num) return (v * 100).round();
  if (v is String) {
    final n = num.tryParse(v.trim());
    return n == null ? null : (n * 100).round();
  }
  return null;
}

String? _text(Object? v) => v is String && v.trim().isNotEmpty ? v : null;

int? _int(Object? v) => v is num ? v.toInt() : int.tryParse('${v ?? ''}');

DateTime? _instant(Object? v) => v == null ? null : DateTime.tryParse('$v');

List<Map<String, dynamic>> _list(Object? v) => [
  if (v is List)
    for (final e in v)
      if (e is Map) Map<String, dynamic>.from(e),
];
