import 'dart:async';

import 'package:promediacao/features/requests/domain/offer_models.dart';
import 'package:promediacao/features/requests/domain/office_stats_models.dart';
import 'package:promediacao/features/requests/domain/offer_rules.dart';
import 'package:promediacao/features/requests/domain/offers_repository.dart';
import 'package:promediacao/features/requests/domain/public_request_models.dart';

import 'fake_public_requests_repository.dart' show autoAnswers, summaryFor;

// ---------------------------------------------------------------------------
// Fixtures do 03-design.md ("Fixtures (006b)")
// ---------------------------------------------------------------------------

PublicRequestOption _o(String value, String label) =>
    PublicRequestOption(value: value, label: label);

/// Catálogo de Automóvel (listas de exemplo, como nos renders).
final autoOfferCatalog = OfferCatalogType(
  typeCode: 'automovel',
  typeName: 'Automóvel',
  insurers: [
    _o('fidelidade', 'Fidelidade'),
    _o('ageas', 'Ageas'),
    _o('tranquilidade', 'Tranquilidade'),
    _o(OfferCatalogType.otherInsurer, 'Outra'),
  ],
  coverages: [
    _o('rc', 'Responsabilidade civil'),
    _o('danos_proprios', 'Danos próprios'),
    _o('quebra_vidros', 'Quebra de vidros'),
    _o('assistencia_viagem', 'Assistência em viagem'),
    _o('veiculo_substituicao', 'Veículo de substituição'),
  ],
  deductibles: [
    _o('pct_2', '2% do valor do veículo'),
    _o('pct_4', '4% do valor do veículo'),
    _o('fixa_300', 'Fixa de 300 €'),
  ],
  confirmReasons: [
    _o('dados_diferem', 'Os dados completos diferem do resumo'),
    _o('sinistros', 'Histórico de sinistros'),
    _o('agravamento', 'Agravamento da seguradora'),
    _o('outro', 'Outro'),
  ],
);

final multiOfferCatalog = OfferCatalogType(
  typeCode: 'multirriscos_habitacao',
  typeName: 'Multirriscos Habitação',
  insurers: autoOfferCatalog.insurers,
  coverages: [
    _o('incendio', 'Incêndio'),
    _o('danos_agua', 'Danos por água'),
    _o('sismos', 'Fenómenos sísmicos'),
    _o('roubo', 'Roubo'),
    _o('rc_familiar', 'Responsabilidade civil familiar'),
  ],
  deductibles: [_o('fixa_150', 'Fixa de 150 €')],
  confirmReasons: autoOfferCatalog.confirmReasons,
);

List<OfferCoverage> coveragesOf(
  Iterable<String> included, {
  OfferCatalogType? catalog,
}) => [
  for (final c in (catalog ?? autoOfferCatalog).coverages)
    OfferCoverage(
      value: c.value,
      label: c.label,
      included: included.contains(c.value),
    ),
];

/// Oferta 1 (Ribeira Seguros, Fidelidade, 410 a 520 €).
OfferContent ribeiraContent({
  DateTime? editedAt,
  EuroAmount min = const EuroAmount(41000),
  EuroAmount max = const EuroAmount(52000),
}) => OfferContent(
  officeName: 'Ribeira Seguros',
  officeDistrictLabel: 'Porto',
  asfNumber: '407285113',
  insurer: 'fidelidade',
  insurerLabel: 'Fidelidade',
  premiumMin: min,
  premiumMax: max,
  monthlyMin: offerMonthly(min),
  monthlyMax: offerMonthly(max),
  coverages: coveragesOf([
    'rc',
    'danos_proprios',
    'quebra_vidros',
    'assistencia_viagem',
  ]),
  deductible: 'pct_2',
  deductibleLabel: '2% do valor do veículo',
  validUntil: DateTime(2026, 12, 18),
  note:
      'Com garagem e sem sinistros, o valor final deve ficar perto do mínimo.',
  createdAt: DateTime.utc(2026, 12, 4, 11, 2),
  editedAt: editedAt,
);

OfficeOffer officeOffer({
  String offerId = 'of1',
  String publicRequestId = 'pr1',
  OfferContent? content,
  bool canEdit = true,
  OfficeOfferStatus status = OfficeOfferStatus.sent,
  String? requestId,
  int validDays = 14,
  String? insurerOther,
}) => OfficeOffer(
  offerId: offerId,
  publicRequestId: publicRequestId,
  ref: '7KQ-4M2',
  typeCode: 'automovel',
  typeName: 'Automóvel',
  district: 'braga',
  districtLabel: 'Braga',
  content: content ?? ribeiraContent(),
  canEdit: canEdit,
  status: status,
  statusAt: DateTime.utc(2026, 12, 4, 11, 2),
  requestId: requestId,
  validDays: validDays,
  insurerOther: insurerOther,
);

ClientOffer clientOffer(
  String offerId, {
  int position = 1,
  String officeId = 'o-ribeira',
  String officeName = 'Ribeira Seguros',
  ClientOfferStatus status = ClientOfferStatus.available,
  bool canChoose = true,
  OfferAccess? access,
  DateTime? accessWithdrawnAt,
  DateTime? chosenAt,
}) {
  final c = ribeiraContent();
  return ClientOffer(
    offerId: offerId,
    position: position,
    officeId: officeId,
    content: status == ClientOfferStatus.unavailable
        ? OfferContent(officeName: officeName)
        : OfferContent(
            officeName: officeName,
            officeDistrictLabel: c.officeDistrictLabel,
            asfNumber: c.asfNumber,
            insurer: c.insurer,
            insurerLabel: c.insurerLabel,
            premiumMin: c.premiumMin,
            premiumMax: c.premiumMax,
            monthlyMin: c.monthlyMin,
            monthlyMax: c.monthlyMax,
            coverages: c.coverages,
            deductible: c.deductible,
            deductibleLabel: c.deductibleLabel,
            validUntil: c.validUntil,
            note: c.note,
            createdAt: c.createdAt,
          ),
    status: status,
    canChoose: canChoose,
    access: access,
    accessWithdrawnAt: accessWithdrawnAt,
    chosenAt: chosenAt,
  );
}

/// Pedido público do cliente com o estado da 006b.
MyPublicRequest myRequestWith(
  String id, {
  PublicRequestPhase phase = PublicRequestPhase.withOffers,
  bool canChoose = true,
  ChooseBlock? chooseBlock,
  PublicRequestChoice? choice,
  int offersCount = 1,
}) => MyPublicRequest(
  id: id,
  ref: '7KQ-4M2',
  typeCode: 'automovel',
  typeName: 'Automóvel',
  district: 'braga',
  districtLabel: 'Braga',
  status: PublicRequestStatus.parse(switch (phase) {
    PublicRequestPhase.waiting => 'a_espera',
    PublicRequestPhase.cancelled => 'cancelado',
    PublicRequestPhase.noOffers => 'sem_ofertas',
    _ => 'outro',
  }),
  publishedAt: DateTime.utc(2026, 12, 3, 10, 40),
  openUntil: DateTime.utc(2026, 12, 8, 10, 40),
  offersCount: offersCount,
  phase: phase,
  offersUntil: DateTime.utc(2026, 12, 8, 10, 40),
  chooseUntil: DateTime.utc(2026, 12, 19, 9, 20),
  canChoose: canChoose,
  chooseBlock: chooseBlock,
  choice: choice,
  confirmUntilIfChosenNow: DateTime(2026, 12, 10),
);

PublicRequestChoice choiceOf(
  String offerId, {
  ChoiceState state = ChoiceState.awaitingConfirmation,
  String officeId = 'o-ribeira',
  String officeName = 'Ribeira Seguros',
  EuroAmount? confirmedPremium,
  int? aboveMaxPct,
  bool overThreshold = false,
}) => PublicRequestChoice(
  offerId: offerId,
  officeId: officeId,
  officeName: officeName,
  state: state,
  chosenAt: DateTime.utc(2026, 12, 5, 18, 20),
  confirmUntil: DateTime(2026, 12, 10),
  requestId: 'q-$offerId',
  batchId: 'b-$offerId',
  premiumMin: const EuroAmount(41000),
  premiumMax: const EuroAmount(52000),
  confirmedPremium: confirmedPremium,
  aboveMaxPct: aboveMaxPct,
  overThreshold: overThreshold,
);

RequestPublicContext requestContext({
  String requestId = 'q1',
  bool isCurrent = true,
  bool canConfirm = true,
  EuroAmount? confirmedPremium,
  DateTime? refusedAt,
  bool deadlinePassed = false,
}) => RequestPublicContext(
  requestId: requestId,
  publicRequestId: 'pr1',
  ref: '7KQ-4M2',
  typeCode: 'automovel',
  typeName: 'Automóvel',
  district: 'braga',
  districtLabel: 'Braga',
  summary: summaryFor(autoAnswers, withMarks: false),
  offer: ribeiraContent(),
  offerId: 'of1',
  chosenAt: DateTime.utc(2026, 12, 5, 18, 20),
  confirmUntil: DateTime(2026, 12, 10),
  confirmDeadlinePassed: deadlinePassed,
  isCurrent: isCurrent,
  canConfirm: canConfirm,
  confirmedPremium: confirmedPremium,
  refusedAt: refusedAt,
);

// ---------------------------------------------------------------------------
// Repositório
// ---------------------------------------------------------------------------

/// Repositório da 006b em memória (cliente e mediador), para os testes e
/// para os ecrãs das tarefas 3 e 4. Imita o servidor nas regras que a app
/// vê: idempotência (a mesma chave com o mesmo conteúdo = `replayed`; com
/// outro = `idempotency_key_reused`), 1 oferta por escritório, 1 edição,
/// teto de 1,35x e nota sem contactos, decisão 3, confirmar uma vez, recusar
/// e bloquear idempotentes.
class FakeOffersRepository
    implements ClientOffersRepository, OfficeOffersRepository {
  FakeOffersRepository({List<OfferCatalogType>? catalogs})
    : catalogs = catalogs ?? [autoOfferCatalog, multiOfferCatalog];

  List<OfferCatalogType> catalogs;

  /// Falha na próxima chamada de cada método (só uma vez).
  final Map<String, OfferFailure> failNext = {};

  /// O servidor faz, mas a resposta perde-se (rede), uma vez por método.
  final Set<String> loseNextResponse = {};

  /// Se não nulo, as escritas esperam por ele ("A enviar…").
  Completer<void>? gate;

  final calls = <String>[];

  Future<void> _call(String name, {bool write = false}) async {
    calls.add(name);
    await Future<void>.delayed(Duration.zero);
    final f = failNext.remove(name);
    if (f != null) throw f;
    if (write && gate != null) await gate!.future;
  }

  void _maybeLose(String name) {
    if (loseNextResponse.remove(name)) {
      throw const OfferFailure(OfferFailureKind.network);
    }
  }

  // ---- Mediador: ofertas ----------------------------------------------------

  /// A oferta do escritório por pedido público.
  final Map<String, OfficeOffer> officeOffers = {};

  /// Pedidos que já não aceitam ofertas deste escritório.
  final Set<String> closedRequests = {};
  final Map<String, ({String fingerprint, OfficeOffer offer})> _offerKeys = {};
  final offerCalls =
      <({String fn, String key, String target, OfferInput input})>[];
  int _nextOffer = 0;

  @override
  Future<List<OfferCatalogType>> offerCatalog() async {
    await _call('offerCatalog');
    return catalogs;
  }

  void _validate(OfferInput i, OfferCatalogType c) {
    if (i.insurer == OfferCatalogType.otherInsurer &&
        offerTextHasContact(i.insurerOther)) {
      throw const OfferFailure(
        OfferFailureKind.noteHasContact,
        detail: 'insurer_other',
      );
    }
    if (i.premiumMax < i.premiumMin) {
      throw const OfferFailure(
        OfferFailureKind.invalidPremium,
        detail: 'order',
      );
    }
    if (i.premiumMax >
        offerMaxAllowed(i.premiumMin, ratioHundredths: c.ratioMaxHundredths)) {
      throw const OfferFailure(
        OfferFailureKind.invalidPremium,
        detail: 'ratio',
      );
    }
    if ((i.note?.length ?? 0) > c.noteMax) {
      throw OfferFailure(OfferFailureKind.noteTooLong, detail: '${c.noteMax}');
    }
    if (offerTextHasContact(i.note)) {
      throw const OfferFailure(OfferFailureKind.noteHasContact, detail: 'note');
    }
  }

  OfficeOffer _offerFrom(
    String offerId,
    String publicRequestId,
    OfferInput i, {
    DateTime? editedAt,
    DateTime? createdAt,
  }) {
    final c = catalogs.first;
    return officeOffer(
      offerId: offerId,
      publicRequestId: publicRequestId,
      validDays: i.validDays,
      insurerOther: i.insurerOther,
      canEdit: editedAt == null,
      content: OfferContent(
        officeName: 'Ribeira Seguros',
        officeDistrictLabel: 'Porto',
        asfNumber: '407285113',
        insurer: i.insurer,
        insurerLabel: i.insurerOther ?? c.insurerLabel(i.insurer),
        premiumMin: i.premiumMin,
        premiumMax: i.premiumMax,
        monthlyMin: offerMonthly(i.premiumMin),
        monthlyMax: offerMonthly(i.premiumMax),
        coverages: coveragesOf(i.coverages, catalog: c),
        deductible: i.deductible,
        deductibleLabel: c.deductibleLabel(i.deductible),
        validUntil: DateTime(2026, 12, 4 + i.validDays),
        note: i.note,
        createdAt: createdAt ?? DateTime.utc(2026, 12, 4, 11, 2),
        editedAt: editedAt,
      ),
    );
  }

  @override
  Future<OfficeOfferSaved> createOffer({
    required String idempotencyKey,
    required String publicRequestId,
    required OfferInput input,
  }) async {
    offerCalls.add((
      fn: 'create',
      key: idempotencyKey,
      target: publicRequestId,
      input: input,
    ));
    await _call('createOffer', write: true);
    final known = _offerKeys[idempotencyKey];
    if (known != null) {
      if (known.fingerprint != input.fingerprint) {
        throw const OfferFailure(OfferFailureKind.idempotencyKeyReused);
      }
      return OfficeOfferSaved(known.offer, replayed: true);
    }
    if (closedRequests.contains(publicRequestId) ||
        officeOffers.containsKey(publicRequestId)) {
      throw const OfferFailure(OfferFailureKind.offersClosed);
    }
    _validate(input, catalogs.first);
    final offer = _offerFrom('of${++_nextOffer}', publicRequestId, input);
    officeOffers[publicRequestId] = offer;
    _offerKeys[idempotencyKey] = (fingerprint: input.fingerprint, offer: offer);
    _maybeLose('createOffer');
    return OfficeOfferSaved(offer);
  }

  @override
  Future<OfficeOfferSaved> updateOffer({
    required String idempotencyKey,
    required String offerId,
    required OfferInput input,
  }) async {
    offerCalls.add((
      fn: 'update',
      key: idempotencyKey,
      target: offerId,
      input: input,
    ));
    await _call('updateOffer', write: true);
    final current = officeOffers.values
        .where((o) => o.offerId == offerId)
        .firstOrNull;
    if (current == null) {
      throw const OfferFailure(OfferFailureKind.offerNotFound);
    }
    final known = _offerKeys[idempotencyKey];
    if (known != null) {
      if (known.fingerprint != input.fingerprint) {
        throw const OfferFailure(OfferFailureKind.idempotencyKeyReused);
      }
      return OfficeOfferSaved(known.offer, replayed: true);
    }
    if (current.edited) {
      throw const OfferFailure(OfferFailureKind.offerAlreadyEdited);
    }
    if (closedRequests.contains(current.publicRequestId)) {
      throw const OfferFailure(OfferFailureKind.offersClosed);
    }
    _validate(input, catalogs.first);
    final offer = _offerFrom(
      offerId,
      current.publicRequestId,
      input,
      createdAt: current.content.createdAt,
      editedAt: DateTime.utc(2026, 12, 5, 9),
    );
    officeOffers[current.publicRequestId] = offer;
    _offerKeys[idempotencyKey] = (fingerprint: input.fingerprint, offer: offer);
    _maybeLose('updateOffer');
    return OfficeOfferSaved(offer);
  }

  @override
  Future<OfficeOffer?> myOffer(String publicRequestId) async {
    await _call('myOffer');
    return officeOffers[publicRequestId];
  }

  @override
  Future<MyOfficeOffersPage> myOffers({int limit = 25, int offset = 0}) async {
    await _call('myOffers');
    final all = officeOffers.values.toList().reversed.toList();
    final page = all.skip(offset).take(limit).toList();
    return MyOfficeOffersPage(
      items: page,
      totalCount: page.isEmpty ? 0 : all.length,
    );
  }

  final myOfferIdsCalls = <List<String>>[];

  @override
  Future<Map<String, String>> myOfferIds(List<String> publicRequestIds) async {
    myOfferIdsCalls.add(publicRequestIds);
    await _call('myOfferIds');
    return {
      for (final id in publicRequestIds)
        if (officeOffers[id] case final o?) id: o.offerId,
    };
  }

  // ---- Pedido nascido da escolha -------------------------------------------

  final Map<String, RequestPublicContext> contexts = {};

  @override
  Future<RequestPublicContext?> requestContext(String requestId) async {
    await _call('requestContext');
    return contexts[requestId];
  }

  final confirmCalls =
      <({String requestId, EuroAmount premium, String? reason})>[];

  @override
  Future<PremiumConfirmation> confirmPremium({
    required String requestId,
    required EuroAmount premium,
    String? reason,
  }) async {
    confirmCalls.add((requestId: requestId, premium: premium, reason: reason));
    await _call('confirmPremium', write: true);
    final c = contexts[requestId];
    if (c == null) throw const OfferFailure(OfferFailureKind.requestNotFound);
    if (!c.isCurrent) {
      throw const OfferFailure(OfferFailureKind.choiceSuperseded);
    }
    if (c.refused) throw const OfferFailure(OfferFailureKind.requestRefused);
    if (c.confirmed) {
      if (c.confirmedPremium == premium) {
        return PremiumConfirmation(c, replayed: true);
      }
      throw const OfferFailure(OfferFailureKind.alreadyConfirmed);
    }
    final max = c.offer.premiumMax!;
    final above = premium > max;
    if (above && reason == null) {
      throw const OfferFailure(OfferFailureKind.reasonRequired);
    }
    final next = RequestPublicContext(
      requestId: c.requestId,
      publicRequestId: c.publicRequestId,
      ref: c.ref,
      typeCode: c.typeCode,
      typeName: c.typeName,
      district: c.district,
      districtLabel: c.districtLabel,
      summary: c.summary,
      offer: c.offer,
      offerId: c.offerId,
      chosenAt: c.chosenAt,
      confirmUntil: c.confirmUntil,
      confirmDeadlinePassed: c.confirmDeadlinePassed,
      isCurrent: true,
      confirmedPremium: premium,
      confirmedAt: DateTime.utc(2026, 12, 7, 16, 5),
      confirmReason: above ? reason : null,
      confirmReasonLabel: above ? catalogs.first.reasonLabel(reason) : null,
      aboveMaxPct: premiumAboveMaxPct(premium, max),
      overThreshold: premiumOverThreshold(premium, max),
    );
    contexts[requestId] = next;
    _maybeLose('confirmPremium');
    return PremiumConfirmation(next);
  }

  // ---- Recusar -------------------------------------------------------------

  final Map<String, DateTime> refused = {};

  /// Pedidos que não se podem recusar (etapa 4, prémio confirmado...).
  final Map<String, OfferFailureKind> refuseNotAllowed = {};

  @override
  Future<RequestRefusal> refuse(String requestId) async {
    await _call('refuse', write: true);
    final no = refuseNotAllowed[requestId];
    if (no != null) throw OfferFailure(no);
    final at = refused[requestId];
    if (at != null) {
      return RequestRefusal(
        requestId: requestId,
        refusedAt: at,
        replayed: true,
      );
    }
    final now = DateTime.utc(2026, 12, 6, 10);
    refused[requestId] = now;
    _maybeLose('refuse');
    return RequestRefusal(requestId: requestId, refusedAt: now);
  }

  @override
  Future<Map<String, DateTime?>> refusals(List<String> requestIds) async {
    await _call('refusals');
    return {
      for (final id in requestIds)
        if (refused.containsKey(id)) id: refused[id],
    };
  }

  // ---- Bloquear ------------------------------------------------------------

  final List<PublicRequestBlock> activeBlocks = [];
  final Map<String, String> _blockByRequest = {};

  /// Pedidos que o escritório já não vê (`request_not_found`).
  final Set<String> notVisible = {};
  int _nextBlock = 0;

  @override
  Future<PublicRequestBlock> block(String publicRequestId) async {
    await _call('block', write: true);
    if (notVisible.contains(publicRequestId)) {
      throw const OfferFailure(OfferFailureKind.requestNotFound);
    }
    final existing = _blockByRequest[publicRequestId];
    if (existing != null) {
      final b = activeBlocks.firstWhere((x) => x.blockId == existing);
      return PublicRequestBlock(
        blockId: b.blockId,
        ref: b.ref,
        typeCode: b.typeCode,
        typeName: b.typeName,
        blockedAt: b.blockedAt,
        replayed: true,
      );
    }
    final b = PublicRequestBlock(
      blockId: 'bl${++_nextBlock}',
      ref: '7KQ-4M2',
      typeCode: 'automovel',
      typeName: 'Automóvel',
      blockedAt: DateTime.utc(2026, 12, 4, 12),
    );
    activeBlocks.insert(0, b);
    _blockByRequest[publicRequestId] = b.blockId;
    _maybeLose('block');
    return b;
  }

  @override
  Future<List<PublicRequestBlock>> blocks() async {
    await _call('blocks');
    return List.of(activeBlocks);
  }

  @override
  Future<PublicRequestUnblock> unblock(String blockId) async {
    await _call('unblock', write: true);
    final i = activeBlocks.indexWhere((b) => b.blockId == blockId);
    if (i < 0) {
      if (_blockByRequest.containsValue(blockId)) {
        return PublicRequestUnblock(blockId: blockId, replayed: true);
      }
      throw const OfferFailure(OfferFailureKind.blockNotFound);
    }
    activeBlocks.removeAt(i);
    return PublicRequestUnblock(
      blockId: blockId,
      unblockedAt: DateTime.utc(2026, 12, 6, 11),
    );
  }

  // ---- 006c: números, suspensão e bloqueio pela ficha ----------------------

  /// Números por período; sem entrada = zeros com `offersAll = 0`.
  final Map<StatsPeriod, OfficeStats> stats = {};

  /// `get_office_public_stats` sem linha (outro papel).
  bool statsNoRow = false;
  OfficeSuspension suspension = const OfficeSuspension();

  /// Bloqueios pela ficha (cliente -> data); `noGrant` = sem concessão.
  final Map<String, DateTime> clientBlocks = {};
  final Set<String> noGrant = {};
  DateTime blockClientAt = DateTime.utc(2026, 12, 10, 15, 20);

  @override
  Future<OfficeStats?> officeStats(StatsPeriod period) async {
    await _call('officeStats');
    if (statsNoRow) return null;
    return stats[period] ??
        OfficeStats(
          period: period,
          offers: 0,
          chosen: 0,
          confirmed: 0,
          confirmedAbove: 0,
          offersAll: 0,
        );
  }

  @override
  Future<OfficeSuspension> officeSuspension() async {
    await _call('officeSuspension');
    return suspension;
  }

  @override
  Future<ClientBlock?> clientBlock(String clientId) async {
    await _call('clientBlock');
    if (noGrant.contains(clientId)) return null;
    final at = clientBlocks[clientId];
    return ClientBlock(clientId: clientId, blocked: at != null, at: at);
  }

  @override
  Future<ClientBlock> blockClient(String clientId) async {
    await _call('blockClient', write: true);
    if (noGrant.contains(clientId)) {
      throw const OfferFailure(OfferFailureKind.clientNotFound);
    }
    final existing = clientBlocks[clientId];
    clientBlocks[clientId] ??= blockClientAt;
    _maybeLose('blockClient');
    return ClientBlock(
      clientId: clientId,
      blocked: true,
      at: clientBlocks[clientId],
      replayed: existing != null,
    );
  }

  @override
  Future<ClientBlock> unblockClient(String clientId) async {
    await _call('unblockClient', write: true);
    if (noGrant.contains(clientId)) {
      throw const OfferFailure(OfferFailureKind.clientNotFound);
    }
    final existed = clientBlocks.remove(clientId) != null;
    _maybeLose('unblockClient');
    return ClientBlock(clientId: clientId, blocked: false, replayed: !existed);
  }

  // ---- Cliente --------------------------------------------------------------

  /// As ofertas de cada pedido público do cliente.
  final Map<String, List<ClientOffer>> clientOffers = {};

  /// A versão em vigor do texto da 001 (`consent_outdated` se diferente).
  String consentVersion = 'v0';

  /// Pedidos onde a escolha precisa da decisão 3.
  final Set<String> needsPreviousAccess = {};
  final Map<String, ({String fingerprint, OfferChoice choice})> _chooseKeys =
      {};
  final chooseCalls =
      <
        ({
          String key,
          String offerId,
          String consentVersion,
          PreviousAccessDecision? previousAccess,
        })
      >[];

  /// Chamado depois de cada escolha nova (p.ex. para pôr a escolha no
  /// `FakePublicRequestsRepository`).
  void Function(OfferChoice choice)? onChosen;

  @override
  Future<List<ClientOffer>> offers(String publicRequestId) async {
    await _call('offers');
    return List.of(clientOffers[publicRequestId] ?? const []);
  }

  @override
  Future<OfferChoice> choose({
    required String idempotencyKey,
    required String offerId,
    required String consentVersion,
    PreviousAccessDecision? previousAccess,
  }) async {
    chooseCalls.add((
      key: idempotencyKey,
      offerId: offerId,
      consentVersion: consentVersion,
      previousAccess: previousAccess,
    ));
    await _call('choose', write: true);
    final fp = '$offerId|$consentVersion|${previousAccess?.code}';
    final known = _chooseKeys[idempotencyKey];
    if (known != null) {
      if (known.fingerprint != fp) {
        throw const OfferFailure(OfferFailureKind.idempotencyKeyReused);
      }
      final c = known.choice;
      return OfferChoice(
        publicRequestId: c.publicRequestId,
        offerId: c.offerId,
        officeId: c.officeId,
        officeName: c.officeName,
        requestId: c.requestId,
        batchId: c.batchId,
        chosenAt: c.chosenAt,
        confirmUntil: c.confirmUntil,
        previousAccess: c.previousAccess,
        replayed: true,
      );
    }
    if (consentVersion != this.consentVersion) {
      throw const OfferFailure(OfferFailureKind.consentOutdated);
    }
    String? prId;
    ClientOffer? offer;
    for (final MapEntry(:key, :value) in clientOffers.entries) {
      for (final o in value) {
        if (o.offerId == offerId) {
          prId = key;
          offer = o;
        }
      }
    }
    if (offer == null || prId == null || !offer.canChoose) {
      throw const OfferFailure(OfferFailureKind.offerNotAvailable);
    }
    if (needsPreviousAccess.contains(prId) && previousAccess == null) {
      throw const OfferFailure(OfferFailureKind.previousAccessRequired);
    }
    final choice = OfferChoice(
      publicRequestId: prId,
      offerId: offerId,
      officeId: offer.officeId,
      officeName: offer.officeName,
      requestId: 'q-$offerId',
      batchId: 'b-$offerId',
      chosenAt: DateTime.utc(2026, 12, 5, 18, 20),
      confirmUntil: DateTime(2026, 12, 10),
      reaccess: offer.access == OfferAccess.withdrawn,
      previousAccess: needsPreviousAccess.contains(prId)
          ? previousAccess
          : null,
    );
    clientOffers[prId] = [
      for (final o in clientOffers[prId]!)
        ClientOffer(
          offerId: o.offerId,
          position: o.position,
          officeId: o.officeId,
          content: o.content,
          status: o.offerId == offerId
              ? ClientOfferStatus.chosen
              : o.status == ClientOfferStatus.chosen
              ? ClientOfferStatus.superseded
              : o.status,
          canChoose: false,
          chosenAt: o.offerId == offerId ? choice.chosenAt : o.chosenAt,
          access: o.offerId == offerId ? OfferAccess.active : o.access,
        ),
    ];
    needsPreviousAccess.remove(prId);
    _chooseKeys[idempotencyKey] = (fingerprint: fp, choice: choice);
    onChosen?.call(choice);
    _maybeLose('choose');
    return choice;
  }
}
