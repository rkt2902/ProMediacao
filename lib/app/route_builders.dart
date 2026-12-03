import 'package:material_ui/material_ui.dart';

import '../features/admin/presentation/admin_home_page.dart';
import '../features/client_requests/presentation/client_request_page.dart';
import '../features/client_requests/presentation/my_requests_page.dart';
import '../features/consent/presentation/client_home_page.dart';
import '../features/consent/presentation/consent_page.dart';
import '../features/mediator/presentation/client_file_page.dart';
import '../features/mediator/presentation/final_review_page.dart';
import '../features/mediator/presentation/form_document_page.dart';
import '../features/mediator/presentation/form_page.dart';
import '../features/mediator/presentation/reading_rules_page.dart';
import '../features/mediator/presentation/mediator_home_page.dart';
import '../features/mediator/presentation/mediator_request_page.dart';
import '../features/mediator/presentation/new_request_page.dart';
import '../features/notifications/presentation/mediator_notifications_page.dart';
import '../features/notifications/presentation/notifications_page.dart';
import 'pending_pages.dart';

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
  const ClientNewRequestArgs({this.officeId});

  /// Escritório já escolhido (`?escritorio=`); nulo = escolha livre.
  final String? officeId;
}

/// Ecrãs por papel (podem ser trocados nos testes).
class RouteBuilders {
  const RouteBuilders({
    this.adminHome = _admin,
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
  });

  final WidgetBuilder adminHome;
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

  // 005a: ecrãs do cliente (tarefa 3, `lib/features/client_requests` e
  // `lib/features/consent/presentation`).

  /// Novo pedido (`/cliente/novo-pedido`).
  final Widget Function(BuildContext context, ClientNewRequestArgs args)
  clientNewRequest;

  /// "Dar acesso de novo" a partir do Novo pedido
  /// (`/cliente/novo-pedido/dar-acesso/:officeId`).
  final Widget Function(BuildContext context, String officeId) clientReaccept;

  /// Ecrã por pedido (`/cliente/envios/:batchId/:typeCode`).
  final Widget Function(BuildContext context, String batchId, String typeCode)
  clientRequestGroup;

  static Widget _admin(BuildContext c) => const AdminHomePage();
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

  // TAREFA 3: trocar estes três pelos ecrãs finais (`ClientNewRequestPage`,
  // `ConsentPage` na variante "voltar a dar acesso",
  // `ClientRequestGroupPage`) e apagar `pending_pages.dart`.
  static Widget _clientNewRequest(BuildContext c, ClientNewRequestArgs a) =>
      PendingPage(label: 'Novo pedido', detail: a.officeId);
  static Widget _clientReaccept(BuildContext c, String officeId) =>
      PendingPage(label: 'Dar acesso de novo', detail: officeId);
  static Widget _clientRequestGroup(BuildContext c, String bid, String code) =>
      PendingPage(label: 'Pedido', detail: '$bid $code');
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
