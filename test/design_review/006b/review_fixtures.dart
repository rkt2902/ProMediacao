// Fixtures e ajudantes dos goldens de revisão de design da 006b (tarefa 6).
// Não são regressão: os renders mudam entre Linux e Windows. Só correm com
// `--update-goldens`:
//   flutter test --tags design-review test/design_review/006b --update-goldens
//
// As fixtures seguem "Fixtures (006b)" do `03-design.md`: o Automóvel da
// Joana em Braga (7KQ-4M2); 3 ofertas por ordem de chegada (Ribeira Seguros
// 410 a 520 €, Gabinete … Vale do Sousa & Filhos, Lda. 465 a 590 € com a nota
// longa, Minho Seguros Mediação 380 a 495 € sem nota); escolha a 5 dez 2026,
// 18:20, prazo a 10 dez; prémio firme 498 € ou 590 € (14% acima).
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:promediacao/app/app.dart';
import 'package:promediacao/app/app_scope.dart';
import 'package:promediacao/app/connectivity.dart';
import 'package:promediacao/app/route_builders.dart';
import 'package:promediacao/features/auth/data/password_prompt_store.dart';
import 'package:promediacao/features/client_requests/presentation/client_request_page.dart';
import 'package:promediacao/features/client_requests/presentation/my_requests_page.dart';
import 'package:promediacao/features/consent/application/consent_scope.dart';
import 'package:promediacao/features/consent/presentation/client_home_page.dart';
import 'package:promediacao/features/consent/presentation/consent_page.dart';
import 'package:promediacao/features/notifications/presentation/notifications_page.dart';
import 'package:promediacao/features/public_requests/presentation/choose_offer_page.dart';
import 'package:promediacao/features/public_requests/presentation/public_request_page.dart';
import 'package:promediacao/features/requests/application/file_preparation.dart';
import 'package:promediacao/features/requests/application/upload_verification.dart';
import 'package:promediacao/features/requests/data/public_request_draft_store.dart';
import 'package:promediacao/features/requests/domain/offer_models.dart';
import 'package:promediacao/features/requests/domain/offer_rules.dart';
import 'package:promediacao/features/requests/domain/public_request_models.dart';

import '../../features/auth/auth_test_helpers.dart';
import '../../features/client_requests/fake_document_picker.dart';
import '../../features/consent/consent_test_helpers.dart';
import '../../features/notifications/fake_notifications_repository.dart';
import '../../features/requests/fake_client_requests_repository.dart';
import '../../features/requests/fake_extraction_engine.dart';
import '../../features/requests/fake_offers_repository.dart';
import '../../features/requests/fake_public_requests_repository.dart';
import '../../features/requests/fake_requests_repository.dart';
import '../../features/requests/fake_responses_repository.dart';
import '../006a/review_fixtures.dart' show joana, prepare;

export '../006a/review_fixtures.dart'
    show
        prepare,
        shoot,
        growToFullPage,
        scrollToTop,
        skipReview,
        sizes3,
        sizes3plus,
        sizes2,
        tapText,
        pumpFrames,
        releaseAtEnd;

/// Os três tamanhos, o telemóvel a 1.3 e o desktop a 1.3 (as folhas lado a
/// lado são o caso mais apertado da 006b).
const sizes5 = <String, (Size, double)>{
  'telemovel': (Size(390, 844), 1.0),
  'tablet': (Size(768, 1024), 1.0),
  'desktop': (Size(1280, 800), 1.0),
  'telemovel-1.3': (Size(390, 844), 1.3),
  'desktop-1.3': (Size(1280, 800), 1.3),
};

// --- Ofertas (por ordem de chegada) -----------------------------------------

const longNote =
    'Valor para condutor único com mais de 10 anos de carta. Inclui proteção '
    'de bónus; a franquia pode baixar para 2% com um pequeno acréscimo no '
    'prémio, se preferir. Confirmo depois de ver os dados.';

const valeOffice =
    'Gabinete de Mediação de Seguros Vale do Sousa & Filhos, Lda.';

OfferContent ribeira({DateTime? editedAt}) =>
    ribeiraContent(editedAt: editedAt);

OfferContent vale() {
  const min = EuroAmount(46500);
  const max = EuroAmount(59000);
  return OfferContent(
    officeName: valeOffice,
    officeDistrictLabel: 'Porto',
    asfNumber: '512004871',
    insurer: 'ageas',
    insurerLabel: 'Ageas',
    premiumMin: min,
    premiumMax: max,
    monthlyMin: offerMonthly(min),
    monthlyMax: offerMonthly(max),
    coverages: coveragesOf([
      'rc',
      'danos_proprios',
      'quebra_vidros',
      'assistencia_viagem',
      'veiculo_substituicao',
    ]),
    deductible: 'pct_4',
    deductibleLabel: '4% do valor do veículo',
    validUntil: DateTime(2026, 12, 12),
    note: longNote,
    createdAt: DateTime.utc(2026, 12, 4, 18, 35),
  );
}

OfferContent minho() {
  const min = EuroAmount(38000);
  const max = EuroAmount(49500);
  return OfferContent(
    officeName: 'Minho Seguros Mediação',
    officeDistrictLabel: 'Braga',
    asfNumber: '389115240',
    insurer: 'tranquilidade',
    insurerLabel: 'Tranquilidade',
    premiumMin: min,
    premiumMax: max,
    monthlyMin: offerMonthly(min),
    monthlyMax: offerMonthly(max),
    coverages: coveragesOf(['rc', 'danos_proprios', 'assistencia_viagem']),
    deductible: 'fixa_300',
    deductibleLabel: 'Fixa de 300 €',
    validUntil: DateTime(2026, 12, 13),
    createdAt: DateTime.utc(2026, 12, 5, 9, 20),
  );
}

ClientOffer offer(
  int n, {
  ClientOfferStatus status = ClientOfferStatus.available,
  bool? canChoose,
  OfferAccess? access,
  DateTime? chosenAt,
}) {
  final (id, office, content) = switch (n) {
    1 => ('of1', 'o-ribeira', ribeira()),
    2 => ('of2', 'o-vale', vale()),
    _ => ('of3', 'o-minho', minho()),
  };
  return ClientOffer(
    offerId: id,
    position: n,
    officeId: office,
    content: status == ClientOfferStatus.unavailable
        ? OfferContent(officeName: content.officeName)
        : content,
    status: status,
    canChoose: canChoose ?? status == ClientOfferStatus.available,
    access: access,
    chosenAt: chosenAt,
  );
}

final chosenAt = DateTime.utc(2026, 12, 5, 18, 20);

/// As 3 ofertas, com a 1.ª escolhida quando [chosen].
List<ClientOffer> three({
  bool chosen = false,
  bool othersChoosable = false,
  ClientOfferStatus s1 = ClientOfferStatus.available,
  ClientOfferStatus s2 = ClientOfferStatus.available,
}) => [
  chosen
      ? offer(
          1,
          status: ClientOfferStatus.chosen,
          chosenAt: chosenAt,
          access: OfferAccess.active,
          canChoose: false,
        )
      : offer(1, status: s1),
  offer(2, status: s2, canChoose: chosen ? othersChoosable : null),
  offer(3, canChoose: chosen ? othersChoosable : null),
];

PublicRequestChoice choice({
  ChoiceState state = ChoiceState.awaitingConfirmation,
  EuroAmount? confirmed,
  int? pct,
  bool over = false,
  String? reason,
}) => PublicRequestChoice(
  offerId: 'of1',
  officeId: 'o-ribeira',
  officeName: 'Ribeira Seguros',
  state: state,
  chosenAt: chosenAt,
  confirmUntil: DateTime(2026, 12, 10),
  requestId: 'q-of1',
  batchId: 'b-of1',
  premiumMin: const EuroAmount(41000),
  premiumMax: const EuroAmount(52000),
  confirmedPremium: confirmed,
  confirmedAt: confirmed == null ? null : DateTime.utc(2026, 12, 7, 16, 5),
  aboveMaxPct: pct,
  overThreshold: over,
  confirmReasonLabel: reason,
);

/// O repositório do pedido público com o resumo da Joana.
FakePublicRequestsRepository publicRepo(MyPublicRequest r) =>
    FakePublicRequestsRepository()
      ..stored[r.id] = MyPublicRequestDetail(
        request: r,
        consentVersion: 'v0-rascunho',
        summary: summaryFor(autoAnswers),
      );

/// App completa (router real) com a Joana em [location].
Future<AppServices> pumpClient006b(
  WidgetTester tester, {
  required (Size, double) variant,
  FakePublicRequestsRepository? publicRequests,
  FakeOffersRepository? offers,
  FakeRequestsRepository? requests,
  FakeClientRequestsRepository? clientRequests,
  AppConnectivity? connectivity,
  String location = '/cliente',
}) async {
  await prepare(tester, variant.$1, variant.$2);
  final consentRepo = FakeConsentRepository(grants: [activeGrant()]);
  ConsentHandoff.take();
  tester.view.physicalSize = variant.$1;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final services = AppServices(
    auth: FakeAuthRepository(session: joana()),
    prompts: MemoryPasswordPromptStore(),
    connectivity: connectivity ?? AppConnectivity(),
    requests: requests ?? FakeRequestsRepository(),
    clientRequests: clientRequests ?? FakeClientRequestsRepository(),
    publicRequests: publicRequests ?? FakePublicRequestsRepository(),
    clientOffers: offers ?? FakeOffersRepository(),
    publicRequestDraftStore: MemoryPublicRequestDraftStore(),
    notifications: FakeNotificationsRepository(),
    responses: FakeResponsesRepository(),
    fileStorage: FakeFileStorage(),
    filePreparer: FilePreparer(codec: FakeImageCodec()),
    documentPicker: FakeDocumentPicker(),
    uploadVerifier: ClientUploadVerifier(engine: FakeExtractionEngine()),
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
        clientPublicRequest: (c, id) =>
            scoped(PublicRequestPage(publicRequestId: id)),
        clientChooseOffer: (c, a) => scoped(
          ChooseOfferPage(
            publicRequestId: a.publicRequestId,
            offerId: a.offerId,
            previousAccess: a.previousAccess,
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  addTearDown(() async {
    await tester.pumpWidget(const SizedBox.shrink());
  });
  return services;
}
