import 'offer_models.dart';
import 'office_stats_models.dart';

/// Contrato de dados da 006b do lado do cliente. Todas as falhas chegam como
/// [OfferFailure]. Identidade sempre da sessão no servidor: nenhum método
/// recebe o cliente.
///
/// O estado da escolha no pedido público vem nas colunas novas de
/// `get_my_public_request` / `list_my_public_requests`
/// (`MyPublicRequest.phase` e `MyPublicRequest.choice`, pelo
/// `PublicRequestsRepository` da 006a).
abstract interface class ClientOffersRepository {
  /// Secção Ofertas (`list_my_public_request_offers`), por ordem de chegada.
  /// Vazia: sem ofertas ou pedido que não é seu.
  Future<List<ClientOffer>> offers(String publicRequestId);

  /// "Dar acesso e escolher" (`choose_public_request_offer`), atómica e
  /// idempotente: [idempotencyKey] nasce uma vez ao abrir a página e
  /// repete-se igual em "Tentar de novo" e no duplo toque.
  /// [consentVersion] = a versão em vigor do texto da 001 que a cliente viu.
  /// [previousAccess] = a decisão 3 (obrigatória só quando há uma escolha
  /// anterior com o acesso ainda ativo; senão o servidor ignora).
  Future<OfferChoice> choose({
    required String idempotencyKey,
    required String offerId,
    required String consentVersion,
    PreviousAccessDecision? previousAccess,
  });

  /// Secção "Pedido público" no ecrã de resposta
  /// (`get_request_public_context`). Nulo: o pedido não nasceu de uma
  /// escolha.
  Future<RequestPublicContext?> requestContext(String requestId);

  /// Pedidos recusados entre [requestIds] (`get_request_refusals`, máx.
  /// 200): id -> recusado a.
  Future<Map<String, DateTime?>> refusals(List<String> requestIds);
}

/// Contrato de dados da 006b do lado do mediador (escritório da sessão).
abstract interface class OfficeOffersRepository {
  /// Listas e limites das ofertas (`get_offer_catalog`), 1 por tipo.
  Future<List<OfferCatalogType>> offerCatalog();

  /// "Enviar oferta" (`create_public_request_offer`), idempotente pela
  /// [idempotencyKey] (gerada uma vez ao abrir a página).
  Future<OfficeOfferSaved> createOffer({
    required String idempotencyKey,
    required String publicRequestId,
    required OfferInput input,
  });

  /// "Guardar alterações" (`update_public_request_offer`, 1 só vez).
  Future<OfficeOfferSaved> updateOffer({
    required String idempotencyKey,
    required String offerId,
    required OfferInput input,
  });

  /// "A sua oferta" no resumo (`get_my_office_offer`). Nula: ainda não deu.
  Future<OfficeOffer?> myOffer(String publicRequestId);

  /// "As minhas ofertas" (`list_my_office_offers`), das mais recentes.
  Future<MyOfficeOffersPage> myOffers({int limit = 25, int offset = 0});

  /// "inclui a sua" na lista (`my_office_offer_ids`, máx. 200 ids):
  /// pedido público -> oferta, só onde o escritório deu oferta.
  Future<Map<String, String>> myOfferIds(List<String> publicRequestIds);

  /// Secções "Confirmar o prémio" e "Pedido público"
  /// (`get_request_public_context`). Nulo: não nasceu de uma escolha.
  Future<RequestPublicContext?> requestContext(String requestId);

  /// "Confirmar prémio" (`confirm_public_request_premium`). [reason] só
  /// acima do máximo (senão o servidor ignora).
  Future<PremiumConfirmation> confirmPremium({
    required String requestId,
    required EuroAmount premium,
    String? reason,
  });

  /// "Recusar o pedido" (`refuse_client_request`), final e idempotente.
  Future<RequestRefusal> refuse(String requestId);

  /// Pedidos recusados entre [requestIds] (`get_request_refusals`).
  Future<Map<String, DateTime?>> refusals(List<String> requestIds);

  /// "Bloquear este cliente" no resumo (`block_public_request_client`).
  /// Nunca devolve quem é.
  Future<PublicRequestBlock> block(String publicRequestId);

  /// "Bloqueados por pedido público" (`list_public_request_blocks`).
  Future<List<PublicRequestBlock>> blocks();

  /// "Desbloquear" (`unblock_public_request_client`), idempotente.
  Future<PublicRequestUnblock> unblock(String blockId);

  // ---- 006c ---------------------------------------------------------------

  /// "Números do escritório" (`get_office_public_stats`). Nulo: sem linha
  /// (mediador sem escritório ou outro papel).
  Future<OfficeStats?> officeStats(StatsPeriod period);

  /// Estado de suspensão do escritório (`get_office_public_suspension`).
  /// Sem adesão: não suspenso.
  Future<OfficeSuspension> officeSuspension();

  /// Estado do "Bloquear cliente" pela ficha (`get_client_block`). Nulo: sem
  /// concessão. Nunca mostra o bloqueio feito pelo resumo.
  Future<ClientBlock?> clientBlock(String clientId);

  /// "Bloquear cliente" (`block_client`), idempotente.
  Future<ClientBlock> blockClient(String clientId);

  /// "Desbloquear" (`unblock_client`), idempotente.
  Future<ClientBlock> unblockClient(String clientId);
}
