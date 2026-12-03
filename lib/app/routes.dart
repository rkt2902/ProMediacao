import '../features/requests/application/client_request_result.dart';

/// Caminhos da app. Em web são URLs limpos (sem `#`): os links mágicos e de
/// recuperação abrem no navegador.
abstract final class AppRoutes {
  static const gate = '/a-validar';
  static const entry = '/entrar';
  static const recover = '/recuperar';
  static const setPassword = '/definir-palavra-passe';
  static const expiredLink = '/link-invalido';

  static const admin = '/admin';
  static const mediator = '/mediador';
  static const client = '/cliente';

  /// Convite "Criar palavra-passe" depois de entrar por link (cliente).
  static const clientCreatePassword = '/cliente/criar-palavra-passe';

  /// Criar ou alterar a palavra-passe a partir de "A sua conta" (cliente).
  static const clientPassword = '/cliente/palavra-passe';

  /// Pedido de consentimento (tarefa 5).
  static const consentPattern = '/cliente/pedido/:grantId';

  static String consentFor(String grantId) =>
      '$client/pedido/${Uri.encodeComponent(grantId)}';

  /// "Criar cliente" em ecrã inteiro (mediador, telemóvel): rota própria para
  /// o "voltar" do navegador o fechar.
  static const mediatorNewClient = '/mediador/novo-cliente';

  // ---- 002 Novo pedido ------------------------------------------------------

  /// Link do email do pedido (`{APP_URL}/pedidos`). Sem sessão passa por
  /// Entrar e volta aqui; com sessão leva ao ecrã inicial do papel (o do
  /// cliente é "Os meus pedidos").
  static const emailRequests = '/pedidos';

  /// "Com quem partilho" (deixa de ser o ecrã inicial do cliente na 002; o
  /// inicial, [client], passa a ser "Os meus pedidos").
  static const clientSharing = '/cliente/partilhas';

  /// Pedido do cliente, só leitura (ecrã 5). Não confundir com
  /// [consentPattern] (`/cliente/pedido/...`, pedido de acesso).
  static const clientRequestPattern = '/cliente/pedidos/:requestId';

  static String clientRequest(String requestId) =>
      '$client/pedidos/${Uri.encodeComponent(requestId)}';

  /// Notificações em ecrã inteiro (compacto; em médio/largo abre a folha
  /// lateral sobre o ecrã atual).
  static const clientNotifications = '/cliente/notificacoes';

  /// Novo pedido a partir de Clientes. Com `?cliente={id}` (linha de um
  /// cliente) o cliente já vem escolhido e o regresso é "Clientes".
  static const mediatorNewRequest = '/mediador/novo-pedido';

  static String mediatorNewRequestFor(String? clientId) => clientId == null
      ? mediatorNewRequest
      : '$mediatorNewRequest?cliente=${Uri.encodeQueryComponent(clientId)}';

  /// Ficha do cliente (mediador).
  static const mediatorClientPattern = '/mediador/clientes/:clientId';

  static String mediatorClient(String clientId) =>
      '$mediator/clientes/${Uri.encodeComponent(clientId)}';

  /// Novo pedido a partir da ficha: cliente escolhido e regresso à ficha.
  static const mediatorClientNewRequestPattern =
      '/mediador/clientes/:clientId/novo-pedido';

  static String mediatorClientNewRequest(String clientId) =>
      '${mediatorClient(clientId)}/novo-pedido';

  /// Pedido aberto do mediador, só leitura (ecrã 3b); regresso à ficha.
  static const mediatorRequestPattern =
      '/mediador/clientes/:clientId/pedidos/:requestId';

  static String mediatorRequest(String clientId, String requestId) =>
      '${mediatorClient(clientId)}/pedidos/${Uri.encodeComponent(requestId)}';

  // ---- 003 Responder ao pedido ---------------------------------------------
  // "Responder ao pedido" usa a rota do pedido do cliente
  // ([clientRequestPattern]): o mesmo ecrã passa a responder na etapa 1.

  /// Notificações do mediador em ecrã inteiro (compacto; em médio/largo o
  /// sino abre a folha lateral sobre o ecrã atual). Abrir uma notificação
  /// `pedido_enviado` leva a [mediatorRequest] (o cliente vem de
  /// `get_request`).
  static const mediatorNotifications = '/mediador/notificacoes';

  // ---- 004a Revisão, ficha e exportação -------------------------------------

  /// Ficha do pedido (mediador). Regresso: "{tipo} · {cliente}" (o pedido).
  static const mediatorFormPattern =
      '/mediador/clientes/:clientId/pedidos/:requestId/ficha';

  static String mediatorForm(String clientId, String requestId) =>
      '${mediatorRequest(clientId, requestId)}/ficha';

  /// Revisão final obrigatória (4.19). Regresso: "Ficha de {tipo}".
  static const mediatorFinalReviewPattern =
      '/mediador/clientes/:clientId/pedidos/:requestId/ficha/revisao-final';

  static String mediatorFinalReview(String clientId, String requestId) =>
      '${mediatorForm(clientId, requestId)}/revisao-final';

  /// Documento ao lado da ficha em ecrã seguinte (telemóvel, 3.4), com
  /// `?campo={chave}` (o campo de onde se veio). No tablet e no desktop é a
  /// folha lateral / a margem, sem rota.
  static const mediatorFormDocumentPattern =
      '/mediador/clientes/:clientId/pedidos/:requestId/ficha/documento/:fileId';

  static String mediatorFormDocument(
    String clientId,
    String requestId,
    String fileId, {
    String? fieldKey,
  }) {
    final base =
        '${mediatorForm(clientId, requestId)}/documento/'
        '${Uri.encodeComponent(fileId)}';
    return fieldKey == null
        ? base
        : '$base?campo=${Uri.encodeQueryComponent(fieldKey)}';
  }

  /// "Regras de leitura" do escritório (D9), a partir de "Ver regras" na
  /// ficha e do fim de Clientes. Fica debaixo de /mediador (só o mediador
  /// a abre).
  static const mediatorReadingRules = '/mediador/regras-de-leitura';

  // ---- 005a O cliente pede um seguro ---------------------------------------

  /// Novo pedido do cliente (a partir de "Os meus pedidos"). Com
  /// `?escritorio={id}` o escritório já vem escolhido (se tiver acesso).
  /// Regresso: "Os meus pedidos" ([client]).
  static const clientNewRequest = '/cliente/novo-pedido';

  static String clientNewRequestFor({String? officeId}) => officeId == null
      ? clientNewRequest
      : '$clientNewRequest?escritorio=${Uri.encodeQueryComponent(officeId)}';

  /// "Dar acesso de novo" (consentimento da 001, variante "voltar a dar
  /// acesso") aberto a partir do Novo pedido. Rota filha do Novo pedido: o
  /// Novo pedido fica por baixo com a escolha intacta; com a resposta do
  /// servidor, o consentimento chama
  /// `services.clientRequestsHandoff.putReaccepted(officeId)` e faz
  /// `context.go(AppRoutes.clientNewRequest)`.
  static const clientReacceptPattern =
      '/cliente/novo-pedido/dar-acesso/:officeId';

  static String clientReaccept(String officeId) =>
      '$clientNewRequest/dar-acesso/${Uri.encodeComponent(officeId)}';

  /// Ecrã por pedido (um envio e um tipo, só com 2+ escritórios). Abrir uma
  /// linha leva a [clientRequest]. Regresso: "Os meus pedidos".
  static const clientRequestGroupPattern = '/cliente/envios/:batchId/:typeCode';

  static String clientRequestGroup(String batchId, String typeCode) =>
      '$client/envios/${Uri.encodeComponent(batchId)}/'
      '${Uri.encodeComponent(typeCode)}';

  /// Destino depois de "Pedido feito" (o resultado já está no
  /// `ClientRequestsHandoff`): 1 tipo e 1 escritório -> ecrã de resposta
  /// desse pedido; 1 tipo e vários escritórios -> ecrã por pedido; vários
  /// tipos -> "Os meus pedidos".
  static String afterClientRequest(ClientRequestResult result) =>
      switch (result.destination) {
        ClientRequestDestinationKind.respond => clientRequest(
          result.requests.first.requestId,
        ),
        ClientRequestDestinationKind.group => clientRequestGroup(
          result.batchId,
          result.requests.first.typeCode,
        ),
        ClientRequestDestinationKind.myRequests => client,
      };
}
