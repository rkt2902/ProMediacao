import 'package:material_ui/material_ui.dart';

import '../features/account/presentation/deletion_cancel_link_page.dart';
import '../features/account/presentation/delete_account_page.dart';
import '../features/account/presentation/grace_page.dart';
import '../features/admin/presentation/admin_home_page.dart';
import '../features/notifications/presentation/admin_notifications_page.dart';
import '../features/admin/presentation/admin_public_page.dart';
import '../features/auth/presentation/public_registration_page.dart';
import '../features/client_requests/presentation/client_new_request_page.dart';
import '../features/client_requests/presentation/client_request_group_page.dart';
import '../features/client_requests/presentation/client_request_page.dart';
import '../features/client_requests/presentation/my_requests_page.dart';
import '../features/consent/presentation/client_home_page.dart';
import '../features/consent/presentation/consent_page.dart';
import '../features/insurances/presentation/insurance_detail_page.dart';
import '../features/insurances/presentation/insurance_form_page.dart';
import '../features/insurances/presentation/insurances_page.dart';
import '../features/mediator/presentation/client_file_page.dart';
import '../features/mediator/presentation/final_review_page.dart';
import '../features/mediator/presentation/form_document_page.dart';
import '../features/mediator/presentation/form_page.dart';
import '../features/mediator/presentation/reading_rules_page.dart';
import '../features/mediator/presentation/mediator_home_page.dart';
import '../features/mediator/presentation/mediator_request_page.dart';
import '../features/mediator/presentation/offer_form_page.dart';
import '../features/mediator/presentation/public_blocks_view.dart';
import '../features/mediator/presentation/new_request_page.dart';
import '../features/mediator/presentation/public_request_summary_page.dart';
import '../features/mediator/presentation/public_requests_adhesion_sheet.dart';
import '../features/mediator/presentation/public_requests_list_page.dart';
import '../features/notifications/presentation/mediator_notifications_page.dart';
import '../features/notifications/presentation/notifications_page.dart';
import '../features/public_requests/presentation/choose_offer_page.dart';
import '../features/public_requests/presentation/new_request_choice_page.dart';
import '../features/public_requests/presentation/public_request_form_page.dart';
import '../features/public_requests/presentation/public_request_page.dart';
import '../features/public_requests/presentation/public_request_preview_page.dart';
import '../features/requests/domain/offer_models.dart';

/// Como se chegou ao Novo pedido.
class NewRequestArgs {
  const NewRequestArgs({this.clientId, this.fromClientFile = false});

  /// Cliente já escolhido (da ficha ou da linha de Clientes); nulo = começa
  /// pela escolha.
  final String? clientId;

  /// Veio da ficha: o regresso é o nome do cliente e volta à ficha; senão é
  /// "Clientes".
  final bool fromClientFile;
}

/// Como se chegou ao Novo pedido do cliente (005a).
class ClientNewRequestArgs {
  const ClientNewRequestArgs({
    this.officeId,
    this.fromChoice = false,
    this.typeCode,
    this.insuranceId,
  });

  /// 008: tipo já escolhido (`?tipo=`, 5.1); só pré-escolhe.
  final String? typeCode;

  /// 008: o seguro de onde se partiu (`?seguro=`), para o regresso.
  final String? insuranceId;

  /// Escritório já escolhido (`?escritorio=`); nulo = escolha livre.
  final String? officeId;

  /// 006a: chegou pela escolha do caminho (`?via=escolha`): o regresso é
  /// `AppRoutes.clientNewRequestBack(fromChoice: true)`. A página guarda o
  /// valor da primeira construção (o regresso de "Dar acesso de novo" volta
  /// sem `via`, com o mesmo estado).
  final bool fromChoice;
}

/// Como se chegou ao formulário do pedido público (006a).
class PublicRequestFormArgs {
  const PublicRequestFormArgs({
    this.typeCode,
    this.fromChoice = false,
    this.insuranceId,
  });

  /// 008: o seguro de onde se partiu (`?seguro=`), para o regresso.
  final String? insuranceId;

  /// Tipo já escolhido (`?tipo=`); nulo = o do rascunho.
  final String? typeCode;

  /// Chegou pela escolha do caminho (`?via=escolha`): o regresso é
  /// `AppRoutes.clientPublicRequestFormBack(fromChoice: true)`. Guardar o
  /// valor da primeira construção, como em [ClientNewRequestArgs].
  final bool fromChoice;
}

/// Como se chegou a "Escolher a oferta de {escritório}" (006b).
class ChooseOfferArgs {
  const ChooseOfferArgs({
    required this.publicRequestId,
    required this.offerId,
    this.previousAccess,
  });

  final String publicRequestId;
  final String offerId;

  /// A resposta a "E o acesso de {escritório}?" (`?anterior=`), quando a
  /// cliente troca de oferta (decisão 3); nula nas outras escolhas.
  final PreviousAccessDecision? previousAccess;
}

/// 008: a escolha do caminho aberta a partir de um seguro (`/cliente/pedir`
/// com `?tipo=`).
class RequestChoiceArgs {
  const RequestChoiceArgs({required this.typeCode, this.insuranceId});

  /// Tipo do seguro, já escolhido (só pré-escolhe, 5.1 e 5.3).
  final String typeCode;

  /// O seguro de onde se partiu (`?seguro=`): o regresso volta lá.
  final String? insuranceId;
}

/// 008: como se chegou a "Adicionar seguro" (`?tipo=` e `?seguradora=` do
/// atalho "Já tenho este seguro", 6.1).
class NewInsuranceArgs {
  const NewInsuranceArgs({this.typeCode, this.insurer, this.insurerOther});

  final String? typeCode;
  final String? insurer;

  /// O nome de "Outra" (`?nome=`, 6.1).
  final String? insurerOther;
}

/// Ecrãs por papel (podem ser trocados nos testes).
class RouteBuilders {
  const RouteBuilders({
    this.adminHome = _admin,
    this.adminPublicRequests = _adminPublic,
    this.adminPublicLimits = _adminPublicLimits,
    this.adminNotifications = _adminNotifications,
    this.mediatorHome = _mediator,
    this.clientHome = _client,
    this.consent = _consent,
    this.clientSharing = _sharing,
    this.newRequest = _newRequest,
    this.clientFile = _clientFile,
    this.mediatorRequest = _mediatorRequest,
    this.clientRequest = _clientRequest,
    this.notifications = _notifications,
    this.mediatorNotifications = _mediatorNotifications,
    this.mediatorForm = _mediatorForm,
    this.mediatorFinalReview = _mediatorFinalReview,
    this.mediatorFormDocument = _mediatorFormDocument,
    this.readingRules = _readingRules,
    this.clientNewRequest = _clientNewRequest,
    this.clientReaccept = _clientReaccept,
    this.clientRequestGroup = _clientRequestGroup,
    this.register = _register,
    this.clientRequestChoice = _clientRequestChoice,
    this.clientPublicRequestForm = _clientPublicRequestForm,
    this.clientPublicRequestPreview = _clientPublicRequestPreview,
    this.clientPublicRequest = _clientPublicRequest,
    this.mediatorPublicRequests = _mediatorPublicRequests,
    this.mediatorPublicRequest = _mediatorPublicRequest,
    this.mediatorPublicAdhesion = _mediatorPublicAdhesion,
    this.clientChooseOffer = _clientChooseOffer,
    this.mediatorOfferForm = _mediatorOfferForm,
    this.mediatorMyOffers = _mediatorMyOffers,
    this.mediatorPublicBlocks = _mediatorPublicBlocks,
    this.clientDeleteAccount = _clientDeleteAccount,
    this.clientDeletionGrace = _clientDeletionGrace,
    this.deletionCancelLink = _deletionCancelLink,
    this.clientRequestChoiceForType = _clientRequestChoiceForType,
    this.clientInsurances = _clientInsurances,
    this.clientNewInsurance = _clientNewInsurance,
    this.clientInsurance = _clientInsurance,
    this.clientEditInsurance = _clientEditInsurance,
  });

  final WidgetBuilder adminHome;

  /// 006c: "Pedidos públicos" do admin, e a mesma página em "Limites".
  final WidgetBuilder adminPublicRequests;
  final WidgetBuilder adminPublicLimits;

  /// Notificações do admin em ecrã inteiro (compacto).
  final WidgetBuilder adminNotifications;
  final WidgetBuilder mediatorHome;

  /// Ecrã inicial do cliente (`/cliente`): "Os meus pedidos" desde a 002.
  final WidgetBuilder clientHome;
  final Widget Function(BuildContext context, String grantId) consent;

  /// "Com quem partilho" (`/cliente/partilhas`).
  final WidgetBuilder clientSharing;

  final Widget Function(BuildContext context, NewRequestArgs args) newRequest;
  final Widget Function(BuildContext context, String clientId) clientFile;
  final Widget Function(BuildContext context, String clientId, String requestId)
  mediatorRequest;
  final Widget Function(BuildContext context, String requestId) clientRequest;
  final WidgetBuilder notifications;

  /// Notificações do mediador (`/mediador/notificacoes`, 003).
  final WidgetBuilder mediatorNotifications;

  // 004a: ecrãs de `lib/features/mediator/presentation`.

  /// Ficha do pedido (`…/pedidos/:requestId/ficha`).
  final Widget Function(BuildContext context, String clientId, String requestId)
  mediatorForm;

  /// Revisão final (`…/ficha/revisao-final`).
  final Widget Function(BuildContext context, String clientId, String requestId)
  mediatorFinalReview;

  /// Documento ao lado em ecrã seguinte (`…/ficha/documento/:fileId`).
  final Widget Function(BuildContext context, FormDocumentArgs args)
  mediatorFormDocument;

  /// Regras de leitura do escritório (`/mediador/regras-de-leitura`).
  final WidgetBuilder readingRules;

  // 005a: ecrãs do cliente.

  /// Novo pedido (`/cliente/novo-pedido`).
  final Widget Function(BuildContext context, ClientNewRequestArgs args)
  clientNewRequest;

  /// "Dar acesso de novo" a partir do Novo pedido
  /// (`/cliente/novo-pedido/dar-acesso/:officeId`).
  final Widget Function(BuildContext context, String officeId) clientReaccept;

  /// Ecrã por pedido (`/cliente/envios/:batchId/:typeCode`).
  final Widget Function(BuildContext context, String batchId, String typeCode)
  clientRequestGroup;

  // 006a: pedido público (cliente, registo e mediador).

  /// "Criar conta de cliente" (`/criar-conta`, sem sessão).
  final WidgetBuilder register;

  /// "Novo pedido": escolher o caminho (`/cliente/pedir`).
  final WidgetBuilder clientRequestChoice;

  /// Formulário do pedido público (`/cliente/pedido-publico`).
  final Widget Function(BuildContext context, PublicRequestFormArgs args)
  clientPublicRequestForm;

  /// Pré-visualização (`/cliente/pedido-publico/resumo`); [fromChoice] para
  /// "Alterar respostas" voltar com o mesmo `via`.
  final Widget Function(BuildContext context, bool fromChoice)
  clientPublicRequestPreview;

  /// Pedido público do cliente (`/cliente/pedidos-publicos/:id`).
  final Widget Function(BuildContext context, String publicRequestId)
  clientPublicRequest;

  /// Lista do mediador (`/mediador/pedidos-publicos`).
  final WidgetBuilder mediatorPublicRequests;

  /// Resumo do mediador (`/mediador/pedidos-publicos/:id`).
  final Widget Function(BuildContext context, String publicRequestId)
  mediatorPublicRequest;

  /// "Receber pedidos públicos" em página inteira
  /// (`/mediador/receber-pedidos-publicos`).
  final WidgetBuilder mediatorPublicAdhesion;

  // 006b: ofertas.

  /// "Escolher a oferta de {escritório}"
  /// (`/cliente/pedidos-publicos/:id/escolher/:offerId`). Tarefa 3.
  final Widget Function(BuildContext context, ChooseOfferArgs args)
  clientChooseOffer;

  /// "Dar oferta" / "Alterar a oferta"
  /// (`/mediador/pedidos-publicos/:id/dar-oferta`). Tarefa 4.
  final Widget Function(BuildContext context, String publicRequestId)
  mediatorOfferForm;

  /// Pedidos públicos aberta em "As minhas ofertas"
  /// (`/mediador/pedidos-publicos?secao=as-minhas-ofertas`). Tarefa 4.
  final WidgetBuilder mediatorMyOffers;

  /// "Bloqueados por pedido público" em página inteira
  /// (`/mediador/bloqueados-por-pedido-publico`). Tarefa 4.
  final WidgetBuilder mediatorPublicBlocks;

  // 007a: apagar a conta.

  /// "Apagar a conta" (consequências e folha de confirmação).
  final WidgetBuilder clientDeleteAccount;

  /// A carência ("A sua conta vai ser apagada a {data}").
  final WidgetBuilder clientDeletionGrace;

  /// Página do link do email, com o token (nulo = link inválido).
  final Widget Function(BuildContext context, String? token) deletionCancelLink;

  // 008: os meus seguros.

  /// "Novo pedido" a partir de um seguro (`/cliente/pedir?tipo=&seguro=`).
  final Widget Function(BuildContext context, RequestChoiceArgs args)
  clientRequestChoiceForType;

  /// "Os meus seguros" (`/cliente/seguros`).
  final WidgetBuilder clientInsurances;

  /// "Adicionar seguro" (`/cliente/seguros/novo`).
  final Widget Function(BuildContext context, NewInsuranceArgs args)
  clientNewInsurance;

  /// Detalhe (`/cliente/seguros/:id`).
  final Widget Function(BuildContext context, String insuranceId)
  clientInsurance;

  /// "Editar seguro" (`/cliente/seguros/:id/editar`).
  final Widget Function(BuildContext context, String insuranceId)
  clientEditInsurance;

  static Widget _admin(BuildContext c) => const AdminHomePage();
  static Widget _adminPublic(BuildContext c) => const AdminPublicPage();
  static Widget _adminPublicLimits(BuildContext c) =>
      const AdminPublicPage(scrollToLimits: true);
  static Widget _adminNotifications(BuildContext c) =>
      const AdminNotificationsPage();
  static Widget _mediator(BuildContext c) => const MediatorHomePage();
  static Widget _consent(BuildContext c, String id) => ConsentPage(grantId: id);
  static Widget _sharing(BuildContext c) => const ClientHomePage();

  static Widget _client(BuildContext c) => const MyRequestsPage();
  static Widget _newRequest(BuildContext c, NewRequestArgs a) =>
      NewRequestPage(clientId: a.clientId, fromClientFile: a.fromClientFile);
  static Widget _clientFile(BuildContext c, String clientId) =>
      ClientFilePage(clientId: clientId);
  static Widget _mediatorRequest(BuildContext c, String cid, String rid) =>
      MediatorRequestPage(clientId: cid, requestId: rid);
  static Widget _clientRequest(BuildContext c, String id) =>
      ClientRequestPage(requestId: id);
  static Widget _notifications(BuildContext c) => const NotificationsPage();
  static Widget _mediatorNotifications(BuildContext c) =>
      const MediatorNotificationsPage();

  static Widget _mediatorForm(BuildContext c, String cid, String rid) =>
      FormPage(clientId: cid, requestId: rid);
  static Widget _mediatorFinalReview(BuildContext c, String cid, String rid) =>
      FinalReviewPage(clientId: cid, requestId: rid);
  static Widget _mediatorFormDocument(BuildContext c, FormDocumentArgs a) =>
      FormDocumentPage(
        clientId: a.clientId,
        requestId: a.requestId,
        fileId: a.fileId,
        fieldKey: a.fieldKey,
      );
  static Widget _readingRules(BuildContext c) => const ReadingRulesPage();

  static Widget _clientNewRequest(BuildContext c, ClientNewRequestArgs a) =>
      ClientNewRequestPage(
        officeId: a.officeId,
        fromChoice: a.fromChoice,
        typeCode: a.typeCode,
        insuranceId: a.insuranceId,
      );
  static Widget _clientReaccept(BuildContext c, String officeId) =>
      ConsentPage.reaccept(officeId: officeId);
  static Widget _clientRequestGroup(BuildContext c, String bid, String code) =>
      ClientRequestGroupPage(batchId: bid, typeCode: code);

  static Widget _register(BuildContext c) => const PublicRegistrationPage();
  static Widget _clientRequestChoice(BuildContext c) =>
      const NewRequestChoicePage();
  static Widget _clientPublicRequestForm(
    BuildContext c,
    PublicRequestFormArgs a,
  ) => PublicRequestFormPage(
    typeCode: a.typeCode,
    fromChoice: a.fromChoice,
    insuranceId: a.insuranceId,
  );
  static Widget _clientPublicRequestPreview(BuildContext c, bool fromChoice) =>
      PublicRequestPreviewPage(fromChoice: fromChoice);
  static Widget _clientPublicRequest(BuildContext c, String id) =>
      PublicRequestPage(publicRequestId: id);
  static Widget _mediatorPublicRequests(BuildContext c) =>
      const PublicRequestsListPage();
  static Widget _mediatorPublicRequest(BuildContext c, String id) =>
      PublicRequestSummaryPage(publicRequestId: id);
  static Widget _mediatorPublicAdhesion(BuildContext c) =>
      const PublicRequestsAdhesionSheet(asPage: true);

  static Widget _clientChooseOffer(BuildContext c, ChooseOfferArgs a) =>
      ChooseOfferPage(
        publicRequestId: a.publicRequestId,
        offerId: a.offerId,
        previousAccess: a.previousAccess,
      );
  static Widget _mediatorOfferForm(BuildContext c, String id) =>
      OfferFormPage(publicRequestId: id);
  static Widget _mediatorMyOffers(BuildContext c) =>
      const PublicRequestsListPage(scrollToMyOffers: true);
  static Widget _mediatorPublicBlocks(BuildContext c) =>
      const PublicBlocksView(asPage: true);

  static Widget _clientDeleteAccount(BuildContext c) =>
      const DeleteAccountPage();
  static Widget _clientDeletionGrace(BuildContext c) => const GracePage();
  static Widget _deletionCancelLink(BuildContext c, String? token) =>
      DeletionCancelLinkPage(token: token);

  static Widget _clientRequestChoiceForType(
    BuildContext c,
    RequestChoiceArgs a,
  ) => NewRequestChoicePage(typeCode: a.typeCode, insuranceId: a.insuranceId);
  static Widget _clientInsurances(BuildContext c) => const InsurancesPage();
  static Widget _clientNewInsurance(BuildContext c, NewInsuranceArgs a) =>
      InsuranceFormPage(
        typeCode: a.typeCode,
        insurer: a.insurer,
        insurerOther: a.insurerOther,
      );
  static Widget _clientInsurance(BuildContext c, String id) =>
      InsuranceDetailPage(insuranceId: id);
  static Widget _clientEditInsurance(BuildContext c, String id) =>
      InsuranceFormPage(insuranceId: id);
}

/// Documento ao lado da ficha (telemóvel): pedido, ficheiro e o campo de
/// onde se veio (`?campo=`).
class FormDocumentArgs {
  const FormDocumentArgs({
    required this.clientId,
    required this.requestId,
    required this.fileId,
    this.fieldKey,
  });

  final String clientId;
  final String requestId;
  final String fileId;
  final String? fieldKey;
}
