// Fixtures e ajudantes dos goldens de revisão de design da 006a (tarefa 6).
// Não são regressão: os renders mudam entre Linux e Windows. Só correm com
// `--update-goldens`:
//   flutter test --tags design-review test/design_review/006a --update-goldens
//
// As fixtures seguem as do `03-design.md` da 006a: Joana Rebelo Antunes
// (conta nova, sem escritórios), Maria do Carmo Figueiredo (com Ribeira
// Seguros e o Gabinete Vale do Sousa), Ana Martins (Ribeira Seguros, Porto,
// 2 tipos e 3 distritos). O catálogo é o da migração 006a (listas fechadas
// A1-A11 e M1-M11), com os rótulos reais.
import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:promediacao/app/app.dart';
import 'package:promediacao/app/app_scope.dart';
import 'package:promediacao/app/connectivity.dart';
import 'package:promediacao/app/route_builders.dart';
import 'package:promediacao/features/auth/data/password_prompt_store.dart';
import 'package:promediacao/features/auth/domain/auth_models.dart';
import 'package:promediacao/features/client_requests/presentation/client_request_page.dart';
import 'package:promediacao/features/client_requests/presentation/my_requests_page.dart';
import 'package:promediacao/features/consent/application/consent_scope.dart';
import 'package:promediacao/features/consent/presentation/client_home_page.dart';
import 'package:promediacao/features/consent/presentation/consent_page.dart';
import 'package:promediacao/features/notifications/presentation/notifications_page.dart';
import 'package:promediacao/features/requests/application/public_request_drafts.dart';
import 'package:promediacao/features/requests/data/public_request_draft_store.dart';
import 'package:promediacao/features/requests/domain/public_request_models.dart';

import '../../features/auth/auth_test_helpers.dart';
import '../../features/consent/consent_test_helpers.dart';
import '../../features/notifications/fake_notifications_repository.dart';
import '../../features/requests/fake_client_requests_repository.dart';
import '../../features/requests/fake_public_requests_repository.dart';
import '../../features/requests/fake_requests_repository.dart';
import '../../features/requests/fake_responses_repository.dart';
import '../005_pedidos_cliente/review_fixtures.dart' as f005;
import '../005_pedidos_cliente/review_fixtures.dart' show prepare;

export '../005_pedidos_cliente/review_fixtures.dart'
    show prepare, shoot, growToFullPage, scrollToTop, skipReview;

/// Os três tamanhos a 1.0.
const sizes3 = <String, (Size, double)>{
  'telemovel': (Size(390, 844), 1.0),
  'tablet': (Size(768, 1024), 1.0),
  'desktop': (Size(1280, 800), 1.0),
};

/// Os três tamanhos e o telemóvel a 1.3 (ecrãs principais do cliente).
const sizes3plus = <String, (Size, double)>{
  ...sizes3,
  'telemovel-1.3': (Size(390, 844), 1.3),
};

/// Só telemóvel e desktop (estados secundários).
const sizes2 = <String, (Size, double)>{
  'telemovel': (Size(390, 844), 1.0),
  'desktop': (Size(1280, 800), 1.0),
};

// --- Catálogo real (migração 006a) -----------------------------------------

PublicRequestOption _o(String v, String l, {String? g}) =>
    PublicRequestOption(value: v, label: l, group: g);

final districtOptions = [
  _o('aveiro', 'Aveiro'),
  _o('beja', 'Beja'),
  _o('braga', 'Braga'),
  _o('braganca', 'Bragança'),
  _o('castelo_branco', 'Castelo Branco'),
  _o('coimbra', 'Coimbra'),
  _o('evora', 'Évora'),
  _o('faro', 'Faro'),
  _o('guarda', 'Guarda'),
  _o('leiria', 'Leiria'),
  _o('lisboa', 'Lisboa'),
  _o('portalegre', 'Portalegre'),
  _o('porto', 'Porto'),
  _o('santarem', 'Santarém'),
  _o('setubal', 'Setúbal'),
  _o('viana_do_castelo', 'Viana do Castelo'),
  _o('vila_real', 'Vila Real'),
  _o('viseu', 'Viseu'),
  _o('acores', 'Região Autónoma dos Açores'),
  _o('madeira', 'Região Autónoma da Madeira'),
];

final _ages = [
  _o('18_24', '18 a 24 anos'),
  _o('25_29', '25 a 29 anos'),
  _o('30_39', '30 a 39 anos'),
  _o('40_49', '40 a 49 anos'),
  _o('50_59', '50 a 59 anos'),
  _o('60_69', '60 a 69 anos'),
  _o('70_mais', '70 ou mais anos'),
];

final _vehicles = [
  _o('citadino', 'Citadino'),
  _o('familiar', 'Familiar'),
  _o('suv', 'SUV'),
  _o('comercial_ligeiro', 'Comercial ligeiro'),
  _o('dacia_duster', 'Dacia Duster', g: 'Dacia'),
  _o('mitsubishi_eclipse_cross', 'Mitsubishi Eclipse Cross', g: 'Mitsubishi'),
  _o('nissan_qashqai', 'Nissan Qashqai', g: 'Nissan'),
  _o('peugeot_2008', 'Peugeot 2008', g: 'Peugeot'),
  _o('renault_clio', 'Renault Clio', g: 'Renault'),
  _o('toyota_yaris', 'Toyota Yaris', g: 'Toyota'),
  _o('vw_golf', 'Volkswagen Golf', g: 'Volkswagen'),
];

final _plateYears = [
  _o('antes_2005', 'Antes de 2005'),
  for (var y = 2005; y <= 2025; y += 2) _o('${y}_${y + 1}', '$y a ${y + 1}'),
];

final _months = [
  for (final (v, l) in [
    ('jan', 'Janeiro'),
    ('fev', 'Fevereiro'),
    ('mar', 'Março'),
    ('abr', 'Abril'),
    ('mai', 'Maio'),
    ('jun', 'Junho'),
    ('jul', 'Julho'),
    ('ago', 'Agosto'),
    ('set', 'Setembro'),
    ('out', 'Outubro'),
    ('nov', 'Novembro'),
    ('dez', 'Dezembro'),
    ('nao_indicado', 'Não indicado'),
  ])
    _o(v, l),
];

final _yesNo = [_o('sim', 'Sim'), _o('nao', 'Não')];

PublicRequestField _f(
  String key,
  String ref,
  int p,
  String label,
  List<PublicRequestOption> options, {
  bool required = true,
  String? defaultValue,
  PublicRequestCondition? onlyIf,
}) => PublicRequestField(
  key: key,
  ref: ref,
  position: p,
  label: label,
  required: required,
  options: options,
  defaultValue: defaultValue,
  onlyIf: onlyIf,
);

final autoType = PublicRequestType(
  code: 'automovel',
  name: 'Automóvel',
  sortOrder: 1,
  fields: [
    _f('district', 'A1', 1, 'Distrito', districtOptions),
    _f('age', 'A2', 2, 'Idade do tomador', _ages),
    _f('licence_years', 'A3', 3, 'Anos de carta', [
      _o('menos_2', 'Menos de 2 anos'),
      _o('2_4', '2 a 4 anos'),
      _o('5_9', '5 a 9 anos'),
      _o('10_mais', '10 ou mais anos'),
    ]),
    _f('vehicle', 'A4', 4, 'Veículo', _vehicles),
    _f('plate_year', 'A5', 5, 'Ano da matrícula', _plateYears),
    _f('fuel', 'A6', 6, 'Combustível', [
      _o('gasolina', 'Gasolina'),
      _o('gasoleo', 'Gasóleo'),
      _o('hibrido', 'Híbrido'),
      _o('eletrico', 'Elétrico'),
    ]),
    _f('use', 'A7', 7, 'Uso', [
      _o('particular', 'Particular'),
      _o('profissional', 'Profissional'),
    ]),
    _f('garage', 'A8', 8, 'Garagem', _yesNo),
    _f('claims', 'A9', 9, 'Sinistros nos últimos 3 anos', [
      _o('nenhum', 'Nenhum'),
      _o('um', '1'),
      _o('dois_mais', '2 ou mais'),
    ]),
    _f('cover', 'A10', 10, 'Cobertura pretendida', [
      _o('rc', 'Responsabilidade civil'),
      _o('danos_proprios', 'Com danos próprios (com franquia)'),
      _o('todos_riscos', 'Todos os riscos'),
    ]),
    _f(
      'renewal_month',
      'A11',
      11,
      'Mês de renovação',
      _months,
      required: false,
      defaultValue: 'nao_indicado',
    ),
  ],
);

final homeType = PublicRequestType(
  code: 'multirriscos_habitacao',
  name: 'Multirriscos Habitação',
  sortOrder: 2,
  fields: [
    _f('district', 'M1', 1, 'Distrito', districtOptions),
    _f('zone', 'M2', 2, 'Zona', [_o('urbana', 'Urbana'), _o('rural', 'Rural')]),
    _f('property_type', 'M3', 3, 'Tipo de imóvel', [
      _o('apartamento', 'Apartamento'),
      _o('moradia_isolada', 'Moradia isolada'),
      _o('moradia_geminada', 'Moradia geminada ou em banda'),
    ]),
    _f('area', 'M4', 4, 'Área', [
      _o('ate_25', 'Até 25 m²'),
      for (var a = 25; a <= 275; a += 25)
        _o('${a}_${a + 25}', '$a a ${a + 25} m²'),
      _o('mais_300', 'Mais de 300 m²'),
    ]),
    _f('build_year', 'M5', 5, 'Ano de construção', [
      _o('antes_1950', 'Antes de 1950'),
      for (var d = 1950; d <= 2020; d += 10)
        _o('${d}_${d + 9}', '$d a ${d + 9}'),
    ]),
    _f('tenure', 'M6', 6, 'Regime', [
      _o('proprietario', 'Proprietário'),
      _o('arrendatario', 'Arrendatário'),
    ]),
    _f(
      'building_capital',
      'M7',
      7,
      'Capital do edifício',
      [
        for (var c = 150; c <= 225; c += 25)
          _o('${c}000_${c + 25}000', '$c.000 a ${c + 25}.000 €'),
      ],
      onlyIf: const PublicRequestCondition(
        field: 'tenure',
        value: 'proprietario',
      ),
    ),
    _f('contents_capital', 'M8', 8, 'Capital do recheio', [
      for (var c = 15; c <= 40; c += 5)
        _o('${c}000_${c + 5}000', '$c.000 a ${c + 5}.000 €'),
    ]),
    _f('works', 'M9', 9, 'Obras de canalização ou eletricidade', [
      _o('ultimos_30', 'Nos últimos 30 anos'),
      _o('mais_30', 'Há mais de 30 anos'),
      _o('nao_sabe', 'Não sabe'),
    ]),
    _f('alarm', 'M10', 10, 'Alarme ou segurança', _yesNo),
    _f('age', 'M11', 11, 'Idade do tomador', _ages),
  ],
);

/// Joana: Automóvel em Braga (Mitsubishi Eclipse Cross, simplificado a SUV).
const joanaAuto = {
  'district': 'braga',
  'age': '30_39',
  'licence_years': '10_mais',
  'vehicle': 'mitsubishi_eclipse_cross',
  'plate_year': '2019_2020',
  'fuel': 'hibrido',
  'use': 'particular',
  'garage': 'sim',
  'claims': 'nenhum',
  'cover': 'danos_proprios',
  'renewal_month': 'mar',
};

/// Multirriscos em Bragança (moradia isolada, simplificada a Moradia).
const homeAnswers = {
  'district': 'braganca',
  'zone': 'rural',
  'property_type': 'moradia_isolada',
  'area': '150_175',
  'build_year': '1990_1999',
  'tenure': 'proprietario',
  'building_capital': '175000_200000',
  'contents_capital': '25000_30000',
  'works': 'mais_30',
  'alarm': 'nao',
  'age': '50_59',
};

/// O resumo que o servidor gera (generaliza o modelo fora da lista e a
/// moradia isolada em distrito de baixa densidade).
List<PublicSummaryLine> summaryOf(
  PublicRequestType type,
  Map<String, String> answers, {
  bool withMarks = true,
}) {
  const generalized = {
    'mitsubishi_eclipse_cross': ('suv', 'SUV'),
    'moradia_isolada': ('moradia', 'Moradia'),
  };
  return [
    for (final f in type.activeFields(answers))
      if (answers[f.key] ?? f.defaultValue case final v?)
        if (generalized[v] case (final gv, final gl))
          PublicSummaryLine(
            key: f.key,
            ref: f.ref,
            label: f.label,
            value: gv,
            valueLabel: gl,
            simplified: withMarks,
            originalValue: withMarks ? v : null,
            originalLabel: withMarks ? f.optionFor(v)?.label : null,
          )
        else
          PublicSummaryLine(
            key: f.key,
            ref: f.ref,
            label: f.label,
            value: v,
            valueLabel: f.optionFor(v)?.label ?? v,
          ),
  ];
}

final publishedAt = DateTime.utc(2026, 12, 3, 10, 40);
final openUntil = DateTime.utc(2026, 12, 8, 10, 40);

MyPublicRequest mine(
  String id,
  String ref, {
  String type = 'automovel',
  String district = 'braga',
  String districtLabel = 'Braga',
  PublicRequestStatus status = PublicRequestStatus.waiting,
  DateTime? at,
  DateTime? until,
  DateTime? closedAt,
}) => MyPublicRequest(
  id: id,
  ref: ref,
  typeCode: type,
  typeName: type == 'automovel' ? 'Automóvel' : 'Multirriscos Habitação',
  district: district,
  districtLabel: districtLabel,
  status: status,
  publishedAt: at ?? publishedAt,
  openUntil: until ?? openUntil,
  cancelledAt: status == PublicRequestStatus.cancelled ? closedAt : null,
  closedAt: closedAt,
);

final _districtsList = [
  for (final (i, (c, n)) in [
    ('aveiro', 'Aveiro'),
    ('beja', 'Beja'),
    ('braga', 'Braga'),
    ('braganca', 'Bragança'),
    ('castelo_branco', 'Castelo Branco'),
    ('coimbra', 'Coimbra'),
    ('evora', 'Évora'),
    ('faro', 'Faro'),
    ('guarda', 'Guarda'),
    ('leiria', 'Leiria'),
    ('lisboa', 'Lisboa'),
    ('portalegre', 'Portalegre'),
    ('porto', 'Porto'),
    ('santarem', 'Santarém'),
    ('setubal', 'Setúbal'),
    ('viana_do_castelo', 'Viana do Castelo'),
    ('vila_real', 'Vila Real'),
    ('viseu', 'Viseu'),
    ('acores', 'Região Autónoma dos Açores'),
    ('madeira', 'Região Autónoma da Madeira'),
  ].indexed)
    PublicDistrict(code: c, name: n, sortOrder: i + 1),
];

/// O repositório da 006a com o catálogo real, o resumo generalizado e a
/// publicação com a referência das fixtures (`7KQ-4M2`).
class ReviewPublicRepo extends FakePublicRequestsRepository {
  ReviewPublicRepo() : super(types: [autoType, homeType]);

  @override
  Future<List<PublicDistrict>> districts() async {
    calls.add('districts');
    await Future<void>.delayed(Duration.zero);
    return _districtsList;
  }

  @override
  Future<List<PublicSummaryLine>> preview({
    required String typeCode,
    required Map<String, String> answers,
  }) async {
    calls.add('preview');
    await Future<void>.delayed(Duration.zero);
    final f = failNext.remove('preview');
    if (f != null) throw f;
    if (gate != null) await gate!.future;
    return summaryOf(typeCode == 'automovel' ? autoType : homeType, answers);
  }

  @override
  Future<PublishPublicRequestOutcome> publish({
    required String idempotencyKey,
    required String typeCode,
    required Map<String, String> answers,
    required String consentVersion,
  }) async {
    calls.add('publish');
    await Future<void>.delayed(Duration.zero);
    final f = failNext.remove('publish');
    if (f != null) throw f;
    if (gate != null) await gate!.future;
    final type = typeCode == 'automovel' ? autoType : homeType;
    stored['pr-7'] = MyPublicRequestDetail(
      request: mine('pr-7', '7KQ-4M2', type: typeCode),
      consentVersion: consentVersion,
      summary: summaryOf(type, answers),
    );
    return PublicRequestPublished(
      publicRequestId: 'pr-7',
      ref: '7KQ-4M2',
      status: PublicRequestStatus.waiting,
      publishedAt: publishedAt,
      openUntil: openUntil,
    );
  }
}

// --- Sessões -----------------------------------------------------------------

AppSession joana() => AppSession(
  userId: 'u-joana',
  role: AppRole.cliente,
  email: 'joana.antunes@exemplo.pt',
  fullName: 'Joana Rebelo Antunes',
  createdAt: DateTime.utc(2026, 12, 3, 10, 2),
  method: SignInMethod.link,
  signedInAt: DateTime.utc(2026, 12, 3, 10, 4),
  passwordSetAt: DateTime.utc(2026, 12, 3, 10, 10),
);

AppSession maria() => linkClient(passwordSetAt: DateTime.utc(2026, 11, 20, 9));

/// Os 4 escritórios da 005a (2 com acesso, 1 retirado, 1 pendente).
FakeClientRequestsRepository mariaOffices() => f005.offices();

/// App completa (router real) com um cliente em [location].
Future<AppServices> pumpClient006(
  WidgetTester tester, {
  required AppSession session,
  required (Size, double) variant,
  required ReviewPublicRepo publicRequests,
  FakeClientRequestsRepository? clientRequests,
  FakeConsentRepository? consent,
  AppConnectivity? connectivity,
  FakeRequestsRepository? requests,
  String location = '/cliente',
}) async {
  await prepare(tester, variant.$1, variant.$2);
  final consentRepo = consent ?? FakeConsentRepository(grants: [activeGrant()]);
  ConsentHandoff.take();
  tester.view.physicalSize = variant.$1;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final services = AppServices(
    auth: FakeAuthRepository(session: session),
    prompts: MemoryPasswordPromptStore(),
    connectivity: connectivity ?? AppConnectivity(),
    requests: requests ?? f005.catalogRepo(),
    clientRequests: clientRequests ?? FakeClientRequestsRepository(),
    publicRequests: publicRequests,
    publicRequestDraftStore: MemoryPublicRequestDraftStore(),
    notifications: FakeNotificationsRepository(),
    responses: FakeResponsesRepository(),
    fileStorage: FakeFileStorage(),
  );
  Widget scoped(Widget w) => ConsentScope(repository: consentRepo, child: w);
  await tester.pumpWidget(
    ProMediacaoApp(
      services: services,
      initialLocation: location,
      builders: RouteBuilders(
        clientHome: (c) => scoped(const MyRequestsPage()),
        clientSharing: (c) => scoped(const ClientHomePage()),
        consent: (c, id) => scoped(ConsentPage(grantId: id)),
        clientReaccept: (c, id) => scoped(ConsentPage.reaccept(officeId: id)),
        clientRequest: (c, id) => ClientRequestPage(requestId: id),
        notifications: (c) => const NotificationsPage(),
      ),
    ),
  );
  await tester.pumpAndSettle();
  addTearDown(() async {
    await tester.pumpWidget(const SizedBox.shrink());
  });
  return services;
}

/// Guarda as respostas no rascunho (como se a cliente as tivesse dado).
Future<void> putDraft(
  AppServices s,
  PublicRequestType type,
  Map<String, String> answers, {
  bool submitted = false,
}) async {
  await s.publicRequestDrafts.load();
  final d = s.publicRequestDrafts.current
      .withAnswers(type.code, answers)
      .copyWith(typeCode: type.code, typeName: type.name);
  s.publicRequestDrafts.save(
    submitted
        ? d.copyWith(
            submission: PublicRequestSubmission(
              typeCode: type.code,
              typeName: type.name,
              answers: answers,
            ),
          )
        : d,
  );
}

Future<void> tapText(WidgetTester tester, String text) async {
  final f = find.text(text).last;
  await tester.ensureVisible(f);
  await tester.pumpAndSettle();
  await tester.tap(f, warnIfMissed: false);
  await tester.pumpAndSettle();
}

/// Dá tempo a um `Completer` pendente sem `pumpAndSettle` (spinners).
Future<void> pumpFrames(WidgetTester tester) async {
  for (var i = 0; i < 4; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

/// Liberta um `Completer` pendente no fim do teste.
void releaseAtEnd(Completer<void> gate) => addTearDown(() {
  if (!gate.isCompleted) gate.complete();
});
