import 'client_request_models.dart';

/// Contrato de dados da 005a (o cliente pede um seguro). A UI e os
/// controladores só falam com esta interface (os testes usam um fake).
/// Todas as falhas chegam como [ClientRequestFailure]. Identidade sempre da
/// sessão no servidor: nenhum método recebe o cliente.
///
/// O catálogo vem de `RequestsRepository.catalog()` (002); "Dar acesso de
/// novo" usa `ConsentRepository.reaccept` (001).
abstract interface class ClientRequestsRepository {
  /// Escritórios do cliente com o estado da concessão
  /// (`client_request_offices()`): ativas primeiro, depois por nome.
  Future<List<RequestableOffice>> offices();

  /// Limites e uso atual (`client_request_quota()`).
  Future<ClientRequestQuota> quota();

  /// Pede 1 seguro por tipo e escritório, atómico e idempotente
  /// (`create_client_requests`). [idempotencyKey] é gerada na app uma vez
  /// por intenção de pedir e repetida igual em "Tentar de novo". A nota é
  /// aparada; vazia vai como nula.
  ///
  /// Recusa por limite chega como [ClientRequestsLimited] (não é erro).
  Future<CreateClientRequestsOutcome> create({
    required String idempotencyKey,
    required List<String> officeIds,
    required List<String> typeCodes,
    String? note,
  });

  /// Linhas do próprio envio (`get_client_request_batch`), filtradas pelo
  /// tipo quando dado. Vazio = "Pedido não encontrado".
  Future<List<ClientRequestBatchRow>> batch(String batchId, {String? typeCode});

  /// Ligação dos pedidos de "Os meus pedidos" ao envio
  /// (`get_my_request_batches`), por `requestId`. Pedidos que não são de um
  /// envio do cliente não têm entrada.
  Future<Map<String, MyRequestBatchLink>> myRequestBatches(
    List<String> requestIds,
  );
}
