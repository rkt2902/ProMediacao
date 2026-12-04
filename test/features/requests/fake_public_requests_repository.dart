import 'dart:async';

import 'package:promediacao/features/requests/domain/public_request_models.dart';
import 'package:promediacao/features/requests/domain/public_requests_repository.dart';

/// Opções de teste.
PublicRequestOption opt(String value, String label, {String? group}) =>
    PublicRequestOption(value: value, label: label, group: group);

PublicRequestField field(
  String key,
  String ref,
  int position,
  String label,
  List<PublicRequestOption> options, {
  bool required = true,
  String? defaultValue,
  PublicRequestCondition? onlyIf,
}) => PublicRequestField(
  key: key,
  ref: ref,
  position: position,
  label: label,
  required: required,
  defaultValue: defaultValue,
  onlyIf: onlyIf,
  options: options,
);

final _districts = [
  opt('braga', 'Braga'),
  opt('porto', 'Porto'),
  opt('lisboa', 'Lisboa'),
];
final _ages = [opt('30_39', '30-39'), opt('40_49', '40-49')];

/// Automóvel com os 11 campos (opções reduzidas).
final automovel = PublicRequestType(
  code: 'automovel',
  name: 'Automóvel',
  sortOrder: 1,
  fields: [
    field('district', 'A1', 1, 'Distrito', _districts),
    field('age', 'A2', 2, 'Idade do tomador', _ages),
    field('licence_years', 'A3', 3, 'Anos de carta', [
      opt('10_mais', '10 ou mais'),
    ]),
    field('vehicle', 'A4', 4, 'Veículo', [
      opt('suv', 'SUV'),
      opt('renault_clio', 'Renault Clio', group: 'Renault'),
    ]),
    field('plate_year', 'A5', 5, 'Ano da matrícula', [
      opt('2019_2020', '2019-2020'),
    ]),
    field('fuel', 'A6', 6, 'Combustível', [
      opt('gasolina', 'gasolina'),
      opt('hibrido', 'híbrido'),
    ]),
    field('use', 'A7', 7, 'Uso', [opt('particular', 'particular')]),
    field('garage', 'A8', 8, 'Garagem', [opt('sim', 'sim'), opt('nao', 'não')]),
    field('claims', 'A9', 9, 'Sinistros nos últimos 3 anos', [opt('0', '0')]),
    field('cover', 'A10', 10, 'Cobertura pretendida', [
      opt('danos_proprios', 'com danos próprios'),
    ]),
    field(
      'renewal_month',
      'A11',
      11,
      'Mês de renovação',
      [opt('nao_indicado', 'não indicado'), opt('mar', 'março')],
      required: false,
      defaultValue: 'nao_indicado',
    ),
  ],
);

/// Multirriscos com o capital do edifício só para proprietários.
final multirriscos = PublicRequestType(
  code: 'multirriscos_habitacao',
  name: 'Multirriscos Habitação',
  sortOrder: 2,
  fields: [
    field('district', 'M1', 1, 'Distrito', _districts),
    field('zone', 'M2', 2, 'Zona', [opt('urbana', 'urbana')]),
    field('property_type', 'M3', 3, 'Tipo de imóvel', [
      opt('apartamento', 'apartamento'),
    ]),
    field('area', 'M4', 4, 'Área', [opt('75_100', '75 a 100 m²')]),
    field('build_year', 'M5', 5, 'Ano de construção', [
      opt('1990', 'anos 1990'),
    ]),
    field('tenure', 'M6', 6, 'Regime', [
      opt('proprietario', 'proprietário'),
      opt('arrendatario', 'arrendatário'),
    ]),
    field(
      'building_capital',
      'M7',
      7,
      'Capital do edifício',
      [opt('150000', '150.000 €')],
      onlyIf: const PublicRequestCondition(
        field: 'tenure',
        value: 'proprietario',
      ),
    ),
    field('contents_capital', 'M8', 8, 'Capital do recheio', [
      opt('20000', '20.000 €'),
    ]),
    field('works', 'M9', 9, 'Obras', [opt('nao_sabe', 'não sabe')]),
    field('alarm', 'M10', 10, 'Alarme ou segurança', [
      opt('sim', 'sim'),
      opt('nao', 'não'),
    ]),
    field('age', 'M11', 11, 'Idade do tomador', _ages),
  ],
);

/// Respostas completas de Automóvel (sem A11).
const autoAnswers = {
  'district': 'braga',
  'age': '30_39',
  'licence_years': '10_mais',
  'vehicle': 'renault_clio',
  'plate_year': '2019_2020',
  'fuel': 'hibrido',
  'use': 'particular',
  'garage': 'sim',
  'claims': '0',
  'cover': 'danos_proprios',
};

const publicationText = PublicRequestText(
  kind: PublicRequestTextKind.publication,
  version: '2026-12-03',
  content: 'Autorização',
  isDraft: true,
);

const termsText = PublicRequestText(
  kind: PublicRequestTextKind.officeTerms,
  version: '2026-12-03',
  content: 'Termos',
  isDraft: true,
);

const districtList = [
  PublicDistrict(code: 'braga', name: 'Braga', sortOrder: 3),
  PublicDistrict(code: 'porto', name: 'Porto', sortOrder: 13),
  PublicDistrict(code: 'lisboa', name: 'Lisboa', sortOrder: 11),
];

List<PublicSummaryLine> summaryFor(
  Map<String, String> answers, {
  bool withMarks = true,
}) => [
  for (final f in automovel.fields)
    if (answers[f.key] case final v?)
      f.key == 'vehicle' && v != 'suv'
          ? PublicSummaryLine(
              key: f.key,
              ref: f.ref,
              label: f.label,
              value: 'suv',
              valueLabel: 'SUV',
              simplified: withMarks,
              originalValue: withMarks ? v : null,
              originalLabel: withMarks ? f.optionFor(v)?.label : null,
            )
          : PublicSummaryLine(
              key: f.key,
              ref: f.ref,
              label: f.label,
              value: v,
              valueLabel: f.optionFor(v)?.label ?? v,
            ),
];

MyPublicRequest myRequest(
  String id, {
  PublicRequestStatus status = PublicRequestStatus.waiting,
  String typeCode = 'automovel',
}) => MyPublicRequest(
  id: id,
  ref: 'R-$id',
  typeCode: typeCode,
  typeName: typeCode == 'automovel' ? 'Automóvel' : 'Multirriscos Habitação',
  district: 'braga',
  districtLabel: 'Braga',
  status: status,
  publishedAt: DateTime.utc(2026, 12, 3, 10, 40),
  openUntil: DateTime.utc(2026, 12, 8, 10, 40),
  cancelledAt: status == PublicRequestStatus.cancelled
      ? DateTime.utc(2026, 12, 4)
      : null,
);

MediatorPublicRequest mediatorRequest(String id, {String type = 'automovel'}) =>
    MediatorPublicRequest(
      id: id,
      ref: 'R-$id',
      typeCode: type,
      typeName: 'Automóvel',
      district: 'braga',
      districtLabel: 'Braga',
      summary: summaryFor(autoAnswers, withMarks: false),
      publishedDaysAgo: 1,
      offersCount: 0,
      offersMax: 3,
      offersUntil: DateTime(2026, 12, 8),
    );

/// Repositório da 006a em memória (cliente e mediador), para os testes e
/// para os ecrãs das tarefas 3 e 4. Imita o servidor em `publish`: a mesma
/// chave com o mesmo conteúdo devolve o mesmo pedido com `replayed`; com
/// outro conteúdo falha `idempotency_key_reused`.
class FakePublicRequestsRepository
    implements PublicRequestsRepository, OfficePublicRequestsRepository {
  FakePublicRequestsRepository({
    List<PublicRequestType>? types,
    List<PublicRequestText>? textList,
  }) : types = types ?? [automovel, multirriscos],
       textList = textList ?? [publicationText, termsText];

  List<PublicRequestType> types;
  List<PublicRequestText> textList;
  List<PublicRequestQuota> quotas = [
    const PublicRequestQuota(typeCode: 'automovel', typeName: 'Automóvel'),
    const PublicRequestQuota(
      typeCode: 'multirriscos_habitacao',
      typeName: 'Multirriscos Habitação',
    ),
  ];

  /// Falha na próxima chamada de cada método (só uma vez).
  final Map<String, PublicRequestFailure> failNext = {};

  /// Recusa por limite na próxima publicação (só uma vez).
  PublicRequestLimited? limitNext;

  /// O servidor publica, mas a resposta perde-se (rede), uma vez.
  bool loseNextResponse = false;

  /// Se não nulo, `publish`/`cancel`/`saveSettings` esperam por ele.
  Completer<void>? gate;

  final calls = <String>[];
  final publishCalls =
      <
        ({
          String key,
          String typeCode,
          Map<String, String> answers,
          String consentVersion,
        })
      >[];

  // Cliente
  final Map<String, PublicRequestPublished> _byKey = {};
  final Map<String, String> _fingerprints = {};
  final Map<String, MyPublicRequestDetail> stored = {};
  int _next = 0;

  // Mediador
  OfficePublicSettings? settingsValue = const OfficePublicSettings(
    officeId: 'office-1',
  );
  int openCountValue = 0;
  List<MediatorPublicRequest> mediatorItems = [];
  MediatorPublicReadLimited? readLimitNext;
  final Set<String> unavailable = {};
  final listCalls = <({String? type, String? district, int offset})>[];
  final saveCalls =
      <
        ({
          String officeDistrict,
          String asf,
          List<String> types,
          List<String> districts,
          String? terms,
        })
      >[];

  Future<void> _call(String name) async {
    calls.add(name);
    await Future<void>.delayed(Duration.zero);
    final f = failNext.remove(name);
    if (f != null) throw f;
  }

  @override
  Future<List<PublicRequestType>> catalog() async {
    await _call('catalog');
    return types;
  }

  @override
  Future<List<PublicDistrict>> districts() async {
    await _call('districts');
    return districtList;
  }

  @override
  Future<List<PublicRequestText>> texts() async {
    await _call('texts');
    return textList;
  }

  @override
  Future<List<PublicSummaryLine>> preview({
    required String typeCode,
    required Map<String, String> answers,
  }) async {
    await _call('preview');
    return summaryFor(answers);
  }

  @override
  Future<PublishPublicRequestOutcome> publish({
    required String idempotencyKey,
    required String typeCode,
    required Map<String, String> answers,
    required String consentVersion,
  }) async {
    publishCalls.add((
      key: idempotencyKey,
      typeCode: typeCode,
      answers: answers,
      consentVersion: consentVersion,
    ));
    await _call('publish');
    if (gate != null) await gate!.future;
    final current = textList
        .where((t) => t.kind == PublicRequestTextKind.publication)
        .first;
    if (consentVersion != current.version) {
      throw const PublicRequestFailure(
        PublicRequestFailureKind.consentOutdated,
      );
    }
    final fp =
        '$typeCode|${(answers.entries.toList()..sort((a, b) => a.key.compareTo(b.key))).join()}';
    final existing = _byKey[idempotencyKey];
    if (existing != null) {
      if (_fingerprints[idempotencyKey] != fp) {
        throw const PublicRequestFailure(
          PublicRequestFailureKind.idempotencyKeyReused,
        );
      }
      return PublicRequestPublished(
        publicRequestId: existing.publicRequestId,
        ref: existing.ref,
        status: existing.status,
        publishedAt: existing.publishedAt,
        openUntil: existing.openUntil,
        replayed: true,
      );
    }
    final limit = limitNext;
    if (limit != null) {
      limitNext = null;
      return limit;
    }
    final id = 'pr${++_next}';
    final created = PublicRequestPublished(
      publicRequestId: id,
      ref: 'REF-$_next',
      status: PublicRequestStatus.waiting,
      publishedAt: DateTime.utc(2026, 12, 4, 10),
      openUntil: DateTime.utc(2026, 12, 9, 10),
    );
    _byKey[idempotencyKey] = created;
    _fingerprints[idempotencyKey] = fp;
    stored[id] = MyPublicRequestDetail(
      request: myRequest(id, typeCode: typeCode),
      consentVersion: consentVersion,
      summary: summaryFor(answers),
    );
    if (loseNextResponse) {
      loseNextResponse = false;
      throw const PublicRequestFailure(PublicRequestFailureKind.network);
    }
    return created;
  }

  /// Pedidos públicos criados (um por chave).
  int get createdCount => _byKey.length;

  @override
  Future<CancelledPublicRequest> cancel(String publicRequestId) async {
    await _call('cancel');
    if (gate != null) await gate!.future;
    final d = stored[publicRequestId];
    if (d == null) {
      throw const PublicRequestFailure(PublicRequestFailureKind.notFound);
    }
    final r = d.request;
    if (r.status == PublicRequestStatus.cancelled) {
      return CancelledPublicRequest(
        publicRequestId: r.id,
        status: r.status,
        cancelledAt: r.cancelledAt,
        replayed: true,
      );
    }
    if (r.status != PublicRequestStatus.waiting) {
      throw const PublicRequestFailure(PublicRequestFailureKind.requestClosed);
    }
    final at = DateTime.utc(2026, 12, 5, 9);
    stored[r.id] = MyPublicRequestDetail(
      request: MyPublicRequest(
        id: r.id,
        ref: r.ref,
        typeCode: r.typeCode,
        typeName: r.typeName,
        district: r.district,
        districtLabel: r.districtLabel,
        status: PublicRequestStatus.cancelled,
        publishedAt: r.publishedAt,
        openUntil: r.openUntil,
        cancelledAt: at,
        closedAt: at,
      ),
      consentVersion: d.consentVersion,
      summary: d.summary,
    );
    return CancelledPublicRequest(
      publicRequestId: r.id,
      status: PublicRequestStatus.cancelled,
      cancelledAt: at,
    );
  }

  /// Muda o estado de um pedido (p.ex. o prazo passou).
  void setStatus(String id, PublicRequestStatus status) {
    final d = stored[id]!;
    stored[id] = MyPublicRequestDetail(
      request: myRequest(id, status: status, typeCode: d.request.typeCode),
      consentVersion: d.consentVersion,
      summary: d.summary,
    );
  }

  @override
  Future<MyPublicRequestsPage> mine({int limit = 25, int offset = 0}) async {
    await _call('mine');
    final all = [for (final d in stored.values) d.request].reversed.toList();
    return MyPublicRequestsPage(
      items: all.skip(offset).take(limit).toList(),
      totalCount: all.length,
      ongoingCount: all.where((r) => r.status.isOngoing).length,
    );
  }

  @override
  Future<MyPublicRequestDetail?> mineById(String publicRequestId) async {
    await _call('mineById');
    return stored[publicRequestId];
  }

  @override
  Future<List<PublicRequestQuota>> quota() async {
    await _call('quota');
    return quotas;
  }

  // ---- Mediador -------------------------------------------------------------

  @override
  Future<OfficePublicSettings?> settings() async {
    await _call('settings');
    return settingsValue;
  }

  @override
  Future<OfficePublicSettings> saveSettings({
    required String officeDistrict,
    required String asfNumber,
    required List<String> typeCodes,
    required List<String> districts,
    String? termsVersion,
  }) async {
    saveCalls.add((
      officeDistrict: officeDistrict,
      asf: asfNumber,
      types: typeCodes,
      districts: districts,
      terms: termsVersion,
    ));
    await _call('saveSettings');
    if (gate != null) await gate!.future;
    final old = settingsValue!;
    if (old.suspended) {
      throw const PublicRequestFailure(
        PublicRequestFailureKind.officeSuspended,
      );
    }
    final current = textList
        .where((t) => t.kind == PublicRequestTextKind.officeTerms)
        .first
        .version;
    if ((termsVersion != null && termsVersion != current) ||
        ((!old.enabled || old.termsOutdated) && termsVersion == null)) {
      throw const PublicRequestFailure(PublicRequestFailureKind.termsOutdated);
    }
    return settingsValue = OfficePublicSettings(
      officeId: old.officeId,
      enabled: true,
      officeDistrict: officeDistrict,
      asfNumber: asfNumber,
      typeCodes: typeCodes,
      districts: districts,
      termsVersion: termsVersion ?? old.termsVersion,
      termsCurrentVersion: current,
      termsOutdated: false,
    );
  }

  @override
  Future<OfficePublicSettings> disable() async {
    await _call('disable');
    final old = settingsValue!;
    return settingsValue = OfficePublicSettings(
      officeId: old.officeId,
      officeDistrict: old.officeDistrict,
      asfNumber: old.asfNumber,
      typeCodes: old.typeCodes,
      districts: old.districts,
      termsVersion: old.termsVersion,
      termsCurrentVersion: old.termsCurrentVersion,
      termsOutdated: old.termsOutdated,
    );
  }

  @override
  Future<int> openCount() async {
    await _call('openCount');
    return openCountValue;
  }

  @override
  Future<MediatorPublicRequestsOutcome> list({
    String? typeCode,
    String? district,
    int limit = 25,
    int offset = 0,
  }) async {
    listCalls.add((type: typeCode, district: district, offset: offset));
    await _call('list');
    final limited = readLimitNext;
    if (limited != null) {
      readLimitNext = null;
      return limited;
    }
    final all = [
      for (final r in mediatorItems)
        if ((typeCode == null || r.typeCode == typeCode) &&
            (district == null || r.district == district))
          r,
    ];
    final page = all.skip(offset).take(limit).toList();
    return MediatorPublicRequestsPage(
      items: page,
      totalCount: page.isEmpty ? 0 : all.length,
    );
  }

  @override
  Future<MediatorPublicSummaryOutcome> summary(String publicRequestId) async {
    await _call('summary');
    final limited = readLimitNext;
    if (limited != null) {
      readLimitNext = null;
      return MediatorPublicSummaryReadLimited(retryAt: limited.retryAt);
    }
    if (unavailable.contains(publicRequestId)) {
      return const MediatorPublicSummaryUnavailable();
    }
    for (final r in mediatorItems) {
      if (r.id == publicRequestId) return MediatorPublicSummaryFound(r);
    }
    return const MediatorPublicSummaryUnavailable();
  }
}
