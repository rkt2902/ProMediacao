import '../features/requests/application/client_request_result.dart';
import '../features/requests/domain/offer_models.dart';

/// Caminhos da app. Em web são URLs limpos (sem `#`): os links mágicos e de
/// recuperação abrem no navegador.
abstract final class AppRoutes {
  static const gate = '/a-validar';
  static const entry = '/entrar';
  static const recover = '/recuperar';
  static const setPassword = '/definir-palavra-passe';
  static const expiredLink = '/link-invalido';

  static const admin = '/admin';

  /// 006c: "Pedidos públicos" do admin (a partir da Plataforma).
  /// `?secao=limites` abre a página em "Limites e tarefa agendada" (os
  /// avisos do fusível e do limite de consultas levam aqui).
  /// Notificações do admin em ecrã inteiro (compacto; o sino abre-a).
  static const adminNotifications = '/admin/notificacoes';
  static const adminPublicRequests = '/admin/pedidos-publicos';
  static const adminLimitsSection = 'limites';
  static const adminPublicLimits =
      '$adminPublicRequests?$sectionParam=$adminLimitsSection';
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

  ///
  /// 006a: com `?via=escolha` chegou pela página de escolha
  /// ([clientRequestChoice]) e o regresso passa a ser essa página
  /// ([clientNewRequestBack]).
  ///
  /// 008: `?tipo={código}` só pré-escolhe o tipo (5.1, 5.3) e
  /// `?seguro={id}` guarda o seguro de onde se partiu (o regresso pela
  /// escolha volta à escolha com o mesmo tipo e seguro).
  static String clientNewRequestFor({
    String? officeId,
    bool fromChoice = false,
    String? typeCode,
    String? insuranceId,
  }) => _withQuery(clientNewRequest, {
    'escritorio': officeId,
    typeParam: typeCode,
    insuranceParam: insuranceId,
    if (fromChoice) viaParam: viaChoice,
  });

  /// Regresso do Novo pedido da 005a: a escolha do caminho quando se chegou
  /// por ela (008: com o tipo e o seguro de onde se partiu); senão o seguro
  /// (008) ou "Os meus pedidos".
  static String clientNewRequestBack({
    required bool fromChoice,
    String? typeCode,
    String? insuranceId,
  }) => fromChoice
      ? clientRequestChoiceFor(typeCode: typeCode, insuranceId: insuranceId)
      : insuranceId != null
      ? clientInsurance(insuranceId)
      : client;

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

  // ---- 006a Pedido público ---------------------------------------------------

  /// Parâmetro de origem: `?via=escolha` = chegou pela página de escolha do
  /// caminho (o regresso volta lá). As páginas guardam-no ao arrancar: o
  /// regresso de "Dar acesso de novo" (005a) volta sem ele.
  static const viaParam = 'via';
  static const viaChoice = 'escolha';

  /// "Criar conta de cliente" (registo aberto, sem sessão). Com sessão leva
  /// ao ecrã inicial do papel.
  static const register = '/criar-conta';

  /// "Novo pedido": escolher o caminho (ecrã 2). Sem nenhum escritório (nem
  /// retirado nem pendente) a página vai logo para o formulário do pedido
  /// público. Regresso: "Os meus pedidos".
  static const clientRequestChoice = '/cliente/pedir';

  /// 008 "Novo pedido" a partir de um seguro (5.1): `?tipo={código}`
  /// pré-escolhe o tipo (não salta passos nem limites, 5.3) e
  /// `?seguro={id}` faz o regresso voltar ao seguro (rótulo = tipo). Sem
  /// [typeCode] é a escolha da 006a.
  static String clientRequestChoiceFor({
    String? typeCode,
    String? insuranceId,
  }) => typeCode == null || typeCode.isEmpty
      ? clientRequestChoice
      : _withQuery(clientRequestChoice, {
          typeParam: typeCode,
          insuranceParam: insuranceId,
        });

  /// Formulário do pedido público (ecrã 3). `?tipo={código}` escolhe já o
  /// tipo (p.ex. "Fazer novo pedido público"); `?via=escolha` como em
  /// [clientNewRequestFor]. Regresso: [clientPublicRequestFormBack].
  static const clientPublicRequestForm = '/cliente/pedido-publico';

  static String clientPublicRequestFormFor({
    String? typeCode,
    bool fromChoice = false,
    String? insuranceId,
  }) => _withQuery(clientPublicRequestForm, {
    typeParam: typeCode,
    insuranceParam: insuranceId,
    if (fromChoice) viaParam: viaChoice,
  });

  /// 008: com [insuranceId] (veio de um seguro) volta à escolha com o tipo e
  /// o seguro, ou ao seguro se não passou pela escolha.
  static String clientPublicRequestFormBack({
    required bool fromChoice,
    String? typeCode,
    String? insuranceId,
  }) => insuranceId == null
      ? (fromChoice ? clientRequestChoice : client)
      : fromChoice
      ? clientRequestChoiceFor(typeCode: typeCode, insuranceId: insuranceId)
      : clientInsurance(insuranceId);

  /// Pré-visualização "Assim o veem os escritórios" (ecrã 4). Rota filha do
  /// formulário: o formulário fica por baixo com as respostas; "Alterar
  /// respostas" volta a [clientPublicRequestFormFor] (mesmo `via`). As
  /// respostas vêm do rascunho (`PublicRequestDrafts`): aberta sem respostas
  /// submetidas, volta ao formulário.
  static const clientPublicRequestPreview = '/cliente/pedido-publico/resumo';

  static String clientPublicRequestPreviewFor({bool fromChoice = false}) =>
      _withQuery(clientPublicRequestPreview, {
        if (fromChoice) viaParam: viaChoice,
      });

  /// Pedido público do cliente (ecrã 5). Regresso: "Os meus pedidos".
  /// Depois de "Pedido publicado", o ecrã lê o aviso de
  /// `services.publicRequestsHandoff.takePublished(id)`.
  static const clientPublicRequestPattern =
      '/cliente/pedidos-publicos/:publicRequestId';

  static String clientPublicRequest(String publicRequestId) =>
      '$client/pedidos-publicos/${Uri.encodeComponent(publicRequestId)}';

  /// Lista "Pedidos públicos" do mediador (ecrã 8). Regresso: "Clientes".
  static const mediatorPublicRequests = '/mediador/pedidos-publicos';

  /// Resumo de um pedido público (mediador); também a notificação
  /// `pedido_publico` (object_type `public_request`). Regresso: a lista.
  static const mediatorPublicRequestPattern =
      '/mediador/pedidos-publicos/:publicRequestId';

  static String mediatorPublicRequest(String publicRequestId) =>
      '$mediatorPublicRequests/${Uri.encodeComponent(publicRequestId)}';

  /// "Receber pedidos públicos" em página inteira (compacto). Em médio e
  /// largo é a folha lateral sobre Clientes, sem rota. Rota filha de
  /// [mediator]: Clientes fica por baixo.
  static const mediatorPublicAdhesion = '/mediador/receber-pedidos-publicos';

  // ---- 006b Ofertas, escolha, prémio firme, Recusar e Bloquear -------------

  /// Parâmetro da decisão 3 na escolha: `?anterior=retirar|manter` (a
  /// resposta a "E o acesso de {escritório}?").
  static const previousAccessParam = 'anterior';

  /// "Escolher a oferta de {escritório}" (ecrã 10). Rota filha do pedido
  /// público ([clientPublicRequestPattern]): as ofertas ficam por baixo e
  /// "Ofertas" (voltar) regressa a elas. Com a resposta do servidor, a
  /// página navega para [clientRequest] (`choice.requestId`), que lê o aviso
  /// "Acesso dado a {escritório}. Pedido feito." de
  /// `services.offersHandoff.takeChosenForRequest(id)`.
  static const clientChooseOfferPattern =
      '/cliente/pedidos-publicos/:publicRequestId/escolher/:offerId';

  static String clientChooseOffer(
    String publicRequestId,
    String offerId, {
    PreviousAccessDecision? previousAccess,
  }) => _withQuery(
    '${clientPublicRequest(publicRequestId)}/escolher/'
    '${Uri.encodeComponent(offerId)}',
    {previousAccessParam: previousAccess?.code},
  );

  /// "Dar oferta" / "Alterar a oferta" (ecrã 14; o modo vem de
  /// `get_my_office_offer`). Rota filha do resumo
  /// ([mediatorPublicRequestPattern]): o resumo fica por baixo sem ser lido
  /// outra vez (conta para o limite por hora). Depois de "Oferta enviada", a
  /// página volta ao resumo ([mediatorPublicRequest]), que lê a oferta de
  /// `services.offersHandoff.takeOfferSent(id)`.
  static const mediatorOfferFormPattern =
      '/mediador/pedidos-publicos/:publicRequestId/dar-oferta';

  static String mediatorOfferForm(String publicRequestId) =>
      '${mediatorPublicRequest(publicRequestId)}/dar-oferta';

  /// Valor de `?secao=` para abrir a lista de Pedidos públicos em "As
  /// minhas ofertas" (decisão 7: 2.ª secção da mesma página, com o atalho
  /// "As minhas ofertas · {n}" na cabeça).
  static const sectionParam = 'secao';
  static const myOffersSection = 'as-minhas-ofertas';

  /// "As minhas ofertas" (ecrã 15): a página Pedidos públicos aberta na 2.ª
  /// secção.
  static const mediatorMyOffers =
      '$mediatorPublicRequests?$sectionParam=$myOffersSection';

  /// "Bloqueados por pedido público" em página inteira (compacto; ecrã 17).
  /// Em médio e largo é a folha lateral sobre Clientes, sem rota. Rota filha
  /// de [mediator]: Clientes fica por baixo.
  static const mediatorPublicBlocks = '/mediador/bloqueados-por-pedido-publico';

  // ---- 007a Apagar a conta ---------------------------------------------------

  /// "Apagar a conta" (a partir da linha "Apagamento" em "A sua conta").
  /// Também o regresso do link de confirmação por email (reautenticação).
  /// Regresso: "Com quem partilho".
  static const clientDeleteAccount = '/cliente/conta/apagar';

  /// A carência: uma conta em apagamento só vê este ecrã (o router leva
  /// aqui qualquer endereço). Sem apagamento pendente leva a "Com quem
  /// partilho".
  static const clientDeletionGrace = '/cliente/conta/apagamento';

  /// Página aberta pelo link do email "Cancelar o apagamento"
  /// (`/cancelar-apagamento#t=<token>`), com ou sem sessão.
  static const deletionCancelLink = '/cancelar-apagamento';

  /// "Conta apagada": só quando a sessão que estava em carência caiu depois
  /// da data prevista guardada neste navegador.
  static const accountDeleted = '/conta-apagada';

  // ---- 008 Os meus seguros ---------------------------------------------------

  /// `?tipo={código}`: tipo de seguro (escolha, Novo pedido, pedido público,
  /// novo seguro).
  static const typeParam = 'tipo';

  /// `?seguradora={código}`: seguradora já escolhida no novo seguro (6.1).
  static const insurerParam = 'seguradora';

  /// `?nome={texto}`: o nome da seguradora quando é "Outra" (6.1).
  static const insurerOtherParam = 'nome';

  /// `?seguro={id}`: o seguro de onde se partiu para "Novo pedido" (5.1).
  static const insuranceParam = 'seguro';

  /// "Os meus seguros" (lista). Regresso: "Os meus pedidos". Sem sessão:
  /// Entrar e volta aqui; mediador e admin: a rota não existe (o seu
  /// início); conta em carência: só a carência (007a).
  static const clientInsurances = '/cliente/seguros';

  /// "Adicionar seguro". `?tipo=` e `?seguradora=` (atalho "Já tenho este
  /// seguro", 6.1) só preenchem; a data e o prémio ficam por preencher.
  /// Rota filha da lista (a lista fica por baixo; em médio e largo é a folha
  /// lateral sobre ela).
  static const clientNewInsurance = '/cliente/seguros/novo';

  static String clientNewInsuranceFor({
    String? typeCode,
    String? insurer,
    String? insurerOther,
  }) => _withQuery(clientNewInsurance, {
    typeParam: typeCode,
    insurerParam: insurer,
    insurerOtherParam: insurerOther,
  });

  /// Detalhe de um seguro (3.1); também a notificação `renovacao_60` /
  /// `renovacao_30` (`object_type = 'client_insurance'`, 4.5). Inexistente
  /// ou de outro cliente: a lista com "Este seguro já não existe." (3.4).
  /// Rota filha da lista.
  static const clientInsurancePattern = '/cliente/seguros/:insuranceId';

  static String clientInsurance(String insuranceId) =>
      '$clientInsurances/${Uri.encodeComponent(insuranceId)}';

  /// "Editar seguro". Rota filha do detalhe (o detalhe fica por baixo e é o
  /// regresso).
  static const clientEditInsurancePattern =
      '/cliente/seguros/:insuranceId/editar';

  static String clientEditInsurance(String insuranceId) =>
      '${clientInsurance(insuranceId)}/editar';

  static String _withQuery(String path, Map<String, String?> query) {
    final parts = [
      for (final MapEntry(:key, :value) in query.entries)
        if (value != null && value.isNotEmpty)
          '$key=${Uri.encodeQueryComponent(value)}',
    ];
    return parts.isEmpty ? path : '$path?${parts.join('&')}';
  }
}
