import 'public_request_models.dart';

/// Catálogo do pedido público, comum ao cliente e ao mediador. Sem dados
/// pessoais.
abstract interface class PublicRequestCatalogRepository {
  /// Tipos com pedido público e os seus campos
  /// (`get_public_request_catalog`), pela ordem do catálogo.
  Future<List<PublicRequestType>> catalog();

  /// 18 distritos + 2 R.A. (`public_request_districts`).
  Future<List<PublicDistrict>> districts();

  /// A versão em vigor de cada texto (`get_public_request_texts`).
  Future<List<PublicRequestText>> texts();
}

/// Contrato de dados da 006a do lado do cliente. Todas as falhas chegam como
/// [PublicRequestFailure]. Identidade sempre da sessão no servidor: nenhum
/// método recebe o cliente.
abstract interface class PublicRequestsRepository
    implements PublicRequestCatalogRepository {
  /// "Ver como os escritórios o veem": o resumo gerado no servidor, sem
  /// gravar (`preview_public_request`), pela ordem do resumo.
  Future<List<PublicSummaryLine>> preview({
    required String typeCode,
    required Map<String, String> answers,
  });

  /// Publica (`publish_public_request`), idempotente: [idempotencyKey] nasce
  /// uma vez para estas respostas e repete-se igual em "Tentar de novo" e no
  /// duplo toque. [consentVersion] = a versão de `publicacao` que o cliente
  /// viu. Recusa por limite chega como [PublicRequestLimited].
  Future<PublishPublicRequestOutcome> publish({
    required String idempotencyKey,
    required String typeCode,
    required Map<String, String> answers,
    required String consentVersion,
  });

  /// "Cancelar o pedido" (`cancel_public_request`), idempotente.
  Future<CancelledPublicRequest> cancel(String publicRequestId);

  /// Secção "Pedidos públicos" de "Os meus pedidos"
  /// (`list_my_public_requests`), mais recentes primeiro.
  Future<MyPublicRequestsPage> mine({int limit = 25, int offset = 0});

  /// Ecrã "Pedido público" (`get_my_public_request`). Nulo = "Pedido não
  /// encontrado".
  Future<MyPublicRequestDetail?> mineById(String publicRequestId);

  /// Limites por tipo público (`public_request_quota`).
  Future<List<PublicRequestQuota>> quota();
}

/// Contrato de dados da 006a do lado do mediador. As leituras de resumos
/// contam para o limite por hora do escritório (chamadas por POST).
abstract interface class OfficePublicRequestsRepository
    implements PublicRequestCatalogRepository {
  /// A adesão do escritório (`get_office_public_settings`). Nulo para quem
  /// não é mediador com escritório.
  Future<OfficePublicSettings?> settings();

  /// Liga ou altera (`save_office_public_settings`). [termsVersion] =
  /// a versão em vigor dos termos, obrigatória ao ligar e quando os termos
  /// mudaram; nula ao alterar com os termos em dia.
  Future<OfficePublicSettings> saveSettings({
    required String officeDistrict,
    required String asfNumber,
    required List<String> typeCodes,
    required List<String> districts,
    String? termsVersion,
  });

  /// "Deixar de receber" (`disable_office_public_requests`).
  Future<OfficePublicSettings> disable();

  /// "Pedidos públicos · {n} abertos nos seus tipos e distritos"
  /// (`office_public_request_count`; não conta para o limite).
  Future<int> openCount();

  /// Lista (`list_public_requests`), filtros nulos = todos.
  Future<MediatorPublicRequestsOutcome> list({
    String? typeCode,
    String? district,
    int limit = 25,
    int offset = 0,
  });

  /// Resumo (`get_public_request_summary`).
  Future<MediatorPublicSummaryOutcome> summary(String publicRequestId);
}
