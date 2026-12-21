import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../features/account/application/account_deletion_handoff.dart';
import '../features/account/data/supabase_account_deletion_repository.dart';
import '../features/account/domain/account_deletion_repository.dart';
import '../features/auth/application/client_link_controller.dart';
import '../features/auth/data/account_deletion_http_client.dart';
import '../features/auth/data/deletion_marker_store.dart';
import '../features/auth/application/session_controller.dart';
import '../features/auth/data/password_prompt_store.dart';
import '../features/auth/data/supabase_registration_repository.dart';
import '../features/auth/domain/auth_repository.dart';
import '../features/auth/domain/registration_models.dart';
import '../features/auth/domain/registration_repository.dart';
import '../features/insurances/application/insurances_controller.dart';
import '../features/insurances/data/supabase_insurances_repository.dart';
import '../features/insurances/domain/insurances_repository.dart';
import '../features/notifications/application/notifications_controller.dart';
import '../features/notifications/data/supabase_notifications_repository.dart';
import '../features/extraction/extraction.dart';
import '../features/mediator/application/reading_session.dart';
import '../features/mediator/data/db_gateway.dart';
import '../features/mediator/data/supabase_review_repositories.dart';
import '../features/mediator/domain/review_repository.dart';
import '../features/notifications/domain/notifications_repository.dart';
import '../features/requests/application/client_request_result.dart';
import '../features/requests/application/created_batch.dart';
import '../features/requests/application/file_preparation.dart';
import '../features/requests/application/offers_handoff.dart';
import '../features/requests/application/public_request_drafts.dart';
import '../features/requests/application/public_requests_handoff.dart';
import '../features/requests/application/upload_verification.dart';
import '../features/requests/data/file_bytes_loader.dart';
import '../features/requests/data/document_picker.dart';
import '../features/requests/data/public_request_draft_store.dart';
import '../features/requests/data/supabase_client_requests_repository.dart';
import '../features/requests/data/supabase_file_storage.dart';
import '../features/requests/data/supabase_offers_repository.dart';
import '../features/requests/data/supabase_public_requests_repository.dart';
import '../features/requests/data/supabase_request_email_sender.dart';
import '../features/requests/data/supabase_signed_file_urls.dart';
import '../features/requests/data/supabase_requests_repository.dart';
import '../features/requests/data/supabase_responses_repository.dart';
import '../features/requests/domain/client_requests_repository.dart';
import '../features/requests/domain/file_storage.dart';
import '../features/requests/domain/offers_repository.dart';
import '../features/requests/domain/public_requests_repository.dart';
import '../features/requests/domain/request_email_sender.dart';
import '../features/requests/domain/requests_repository.dart';
import '../features/requests/domain/responses_repository.dart';
import 'connectivity.dart';

/// Serviços partilhados da app, acessíveis por `AppScope.of(context)`.
class AppServices {
  AppServices({
    required this.auth,
    PasswordPromptStore? prompts,
    SessionController? session,
    AppConnectivity? connectivity,
    ClientLinkController? clientLink,
    ClientLinkController? passwordReset,
    this._requests,
    this._requestEmail,
    NotificationsRepository? notifications,
    this._responses,
    this._fileStorage,
    this._ownFileUrls,
    this._mediatorFileUrls,
    this._filePreparer,
    this._documentPicker,
    this._review,
    this._form,
    this._insurerRules,
    this._mediatorProfile,
    this._uploadVerifier,
    this._readingHub,
    this._clientRequests,
    this._publicRequests,
    this._officePublicRequests,
    this._clientOffers,
    this._officeOffers,
    PublicRequestDraftStore? publicRequestDraftStore,
    this._registration,
    this.turnstile = TurnstileConfig.environment,
    ExtractionEngine Function()? engineFactory,
    this._accountDeletion,
    this._insurancesRepo,
    DeletionMarkerStore? deletionMarker,
    AccountDeletionSignal? deletionSignal,
  }) : _engineFactory = engineFactory ?? ExtractionEngine.new,
       connectivity = connectivity ?? AppConnectivity(probe: auth.isReachable),
       session =
           session ??
           SessionController(
             auth,
             prompts: prompts,
             deletionMarker: deletionMarker,
           ),
       _notificationsRepo = notifications {
    // 007a: um 403 `account_deletion_pending`, `session_not_found` ou
    // `account_deleted` em qualquer pedido muda a sessão (o cliente HTTP do
    // Supabase avisa o sinal).
    _deletionSub = (deletionSignal ?? AccountDeletionSignal.shared).events
        .listen(this.session.onAccountGuard);
    this.clientLink =
        clientLink ?? ClientLinkController(auth, this.connectivity);
    this.passwordReset =
        passwordReset ??
        ClientLinkController.passwordReset(auth, this.connectivity);
    publicRequestDrafts = PublicRequestDrafts(
      publicRequestDraftStore ?? SharedPrefsPublicRequestDraftStore(),
      () => this.session.status == SessionStatus.signedIn
          ? this.session.session?.userId
          : null,
    );
    _userId = this.session.session?.userId;
    this.session.addListener(_onSession);
  }

  final AuthRepository auth;
  final SessionController session;
  final AppConnectivity connectivity;
  late final ClientLinkController clientLink;

  /// "Recuperar palavra-passe": vive fora do ecrã para o bloqueio de 60 s
  /// sobreviver a "Voltar a entrar" e a voltar a abrir o ecrã.
  late final ClientLinkController passwordReset;

  // ---- 002: pedidos e notificações ----------------------------------------
  // Sem fake, usam o Supabase já inicializado em `main.dart` (criados só
  // quando um ecrã os pede; os testes passam fakes).

  RequestsRepository? _requests;
  RequestEmailSender? _requestEmail;
  final NotificationsRepository? _notificationsRepo;
  NotificationsController? _notifications;
  String? _userId;

  /// Pedidos, catálogo e leituras do mediador e do cliente.
  RequestsRepository get requests =>
      _requests ??= SupabaseRequestsRepository(Supabase.instance.client);

  /// Envio e reenvio do email do pedido (`send-request-email`).
  RequestEmailSender get requestEmail =>
      _requestEmail ??= SupabaseRequestEmailSender(Supabase.instance.client);

  /// Passagem do Novo pedido para a ficha do cliente.
  final CreatedRequestsHandoff requestsHandoff = CreatedRequestsHandoff();

  /// Sino e lista de notificações: um só por sessão, partilhado por todos os
  /// ecrãs do cliente. Esquecido quando a sessão acaba ou muda de pessoa.
  NotificationsController get notifications =>
      _notifications ??= NotificationsController(
        _notificationsRepo ??
            SupabaseNotificationsRepository(Supabase.instance.client),
        connectivity,
      );

  // ---- 003: respostas e ficheiros ------------------------------------------

  ResponsesRepository? _responses;
  RequestFileStorage? _fileStorage;
  SignedFileUrls? _ownFileUrls;
  SignedFileUrls? _mediatorFileUrls;
  FilePreparer? _filePreparer;
  DocumentPicker? _documentPicker;

  /// Respostas, progresso, envio e arquivo (RPC da 003).
  ResponsesRepository get responses =>
      _responses ??= SupabaseResponsesRepository(Supabase.instance.client);

  /// Objetos do bucket `request-files` (carregar e apagar).
  RequestFileStorage get fileStorage =>
      _fileStorage ??= SupabaseRequestFileStorage(Supabase.instance.client);

  /// URL de 60 s dos ficheiros do próprio cliente (função `sign-file-url`).
  SignedFileUrls get ownFileUrls =>
      _ownFileUrls ??= SupabaseSignedFileUrls(Supabase.instance.client);

  /// URL de 60 s para o mediador: só pela função `sign-file-url` (o
  /// mediador não lê objetos do Storage diretamente).
  SignedFileUrls get mediatorFileUrls =>
      _mediatorFileUrls ??= SupabaseSignedFileUrls(Supabase.instance.client);

  /// Validação e compressão das imagens no aparelho.
  FilePreparer get filePreparer => _filePreparer ??= FilePreparer();

  /// "Escolher ficheiro" e "Tirar foto".
  DocumentPicker get documentPicker =>
      _documentPicker ??= PlatformDocumentPicker();

  // ---- 004a: revisão, ficha, leitura e verificação no envio ----------------

  final ExtractionEngine Function() _engineFactory;
  DbGateway? _db;
  ReviewRepository? _review;
  FormRepository? _form;
  InsurerRulesRepository? _insurerRules;
  MediatorProfileRepository? _mediatorProfile;
  ClientUploadVerifier? _uploadVerifier;
  ReadingHub? _readingHub;

  DbGateway get _gateway => _db ??= SupabaseDbGateway(Supabase.instance.client);

  /// Revisão por item, pedidos de novo e etapas (mediador).
  ReviewRepository get review => _review ??= SupabaseReviewRepository(_gateway);

  /// Ficha, leituras, coberturas, exportação e métricas (mediador).
  FormRepository get form => _form ??= SupabaseFormRepository(_gateway);

  /// Regras de leitura do escritório (mediador).
  InsurerRulesRepository get insurerRules =>
      _insurerRules ??= SupabaseInsurerRulesRepository(_gateway);

  /// Telefone do mediador (D6).
  MediatorProfileRepository get mediatorProfile =>
      _mediatorProfile ??= SupabaseMediatorProfileRepository(_gateway);

  /// Verificação no envio do cliente (motor no aparelho + fila de 2 + bytes
  /// dos ficheiros já carregados). Passa-se ao `RespondController`.
  ClientUploadVerifier get uploadVerifier =>
      _uploadVerifier ??= ClientUploadVerifier(
        engine: _engineFactory(),
        loader: SignedUrlBytesLoader(ownFileUrls),
      );

  /// Leitura no navegador do mediador: uma sessão por pedido aberto,
  /// partilhada pelo pedido, a ficha e a revisão final
  /// (`acquire` / `release`).
  ReadingHub get readingHub => _readingHub ??= ReadingHub(
    (requestId) => ReadingSession(
      requestId: requestId,
      requests: requests,
      responses: responses,
      form: form,
      rules: insurerRules,
      loader: SignedUrlBytesLoader(mediatorFileUrls),
      engine: _engineFactory(),
      connectivity: connectivity,
    ),
  );

  // ---- 005a: o cliente pede um seguro ---------------------------------------

  ClientRequestsRepository? _clientRequests;

  /// Escritórios escolhíveis, limites, pedir, ecrã por pedido e agrupamento
  /// de "Os meus pedidos" (RPC da 005a).
  ClientRequestsRepository get clientRequests => _clientRequests ??=
      SupabaseClientRequestsRepository(Supabase.instance.client);

  /// "Pedido feito" para o ecrã de destino e o regresso de "Dar acesso de
  /// novo" ao Novo pedido (lidos uma só vez).
  final ClientRequestsHandoff clientRequestsHandoff = ClientRequestsHandoff();

  // ---- 006a: registo aberto e pedido público --------------------------------

  RegistrationRepository? _registration;

  /// "Criar conta de cliente" (função `register-client`, sem sessão).
  RegistrationRepository get registration => _registration ??=
      SupabaseRegistrationRepository(Supabase.instance.client);

  /// Chave de site do Turnstile (`--dart-define=TURNSTILE_SITE_KEY`; por
  /// defeito a de teste). O widget da página usa `turnstile.siteKey`.
  final TurnstileConfig turnstile;

  PublicRequestsRepository? _publicRequests;
  OfficePublicRequestsRepository? _officePublicRequests;
  SupabasePublicRequestsRepository? _publicRequestsDb;

  SupabasePublicRequestsRepository get _publicDb => _publicRequestsDb ??=
      SupabasePublicRequestsRepository(Supabase.instance.client);

  /// Catálogo, pré-visualização, publicar, cancelar e os pedidos públicos
  /// do cliente (RPC da 006a).
  PublicRequestsRepository get publicRequests => _publicRequests ??= _publicDb;

  /// Adesão do escritório, lista e resumo do mediador (RPC da 006a).
  OfficePublicRequestsRepository get officePublicRequests =>
      _officePublicRequests ??= _publicDb;

  /// Rascunho do pedido público da pessoa com sessão (formulário e
  /// pré-visualização), guardado no dispositivo.
  late final PublicRequestDrafts publicRequestDrafts;

  /// "Pedido publicado" para o ecrã do pedido e "adesão guardada" para
  /// Clientes (lidos uma só vez).
  final PublicRequestsHandoff publicRequestsHandoff = PublicRequestsHandoff();

  // ---- 006b: ofertas, escolha, prémio, Recusar e Bloquear -------------------

  ClientOffersRepository? _clientOffers;
  OfficeOffersRepository? _officeOffers;
  SupabaseOffersRepository? _offersDb;

  SupabaseOffersRepository get _offersSupabase =>
      _offersDb ??= SupabaseOffersRepository(Supabase.instance.client);

  /// Ofertas do pedido da cliente, escolher e o contexto do pedido nascido
  /// da escolha (RPC da 006b).
  ClientOffersRepository get clientOffers => _clientOffers ??= _offersSupabase;

  /// Dar e alterar oferta, as minhas ofertas, confirmar o prémio, recusar,
  /// bloquear e desbloquear (RPC da 006b).
  OfficeOffersRepository get officeOffers => _officeOffers ??= _offersSupabase;

  /// "Oferta enviada" para o resumo, o resumo lido para "Dar oferta", e
  /// "Acesso dado a {escritório}. Pedido feito." para o ecrã de resposta
  /// (lidos uma só vez).
  final OffersHandoff offersHandoff = OffersHandoff();

  // ---- 007a: apagar a conta -------------------------------------------------

  AccountDeletionRepository? _accountDeletion;
  StreamSubscription<void>? _deletionSub;

  /// Consequências, pedir, carência e cancelar (RPC da 007a) e a função
  /// `account-deletion` (link de confirmação e cancelar pelo link).
  AccountDeletionRepository get accountDeletion => _accountDeletion ??=
      SupabaseAccountDeletionRepository(Supabase.instance.client);

  /// "Apagamento pedido." para a carência e "Apagamento cancelado." para
  /// "Com quem partilho" (lidos uma só vez).
  final AccountDeletionHandoff accountDeletionHandoff =
      AccountDeletionHandoff();

  // ---- 008: os meus seguros ------------------------------------------------

  InsurancesRepository? _insurancesRepo;
  InsurancesController? _insurances;

  /// Seguros declarados, opções e "já tenho este seguro" (RPC da 008).
  InsurancesRepository get insurancesRepository => _insurancesRepo ??=
      SupabaseInsurancesRepository(Supabase.instance.client);

  /// "Os meus seguros": um só por sessão, partilhado pela lista, o detalhe,
  /// o formulário e a secção em "Os meus pedidos" (o último estado lido
  /// fica para o modo offline). Esquecido quando a sessão muda de pessoa.
  InsurancesController get insurances =>
      _insurances ??= InsurancesController(insurancesRepository, connectivity);

  void _onSession() {
    final id = session.status == SessionStatus.signedIn
        ? session.session?.userId
        : null;
    if (id == _userId) return;
    final previousId = _userId;
    _userId = id;
    // "Sair" explícito apaga o rascunho deste dispositivo; a sessão que
    // expira sozinha deixa-o ficar.
    if (id == null && previousId != null && !session.sessionEnded) {
      publicRequestDrafts.deleteStored(previousId);
    }
    _notifications?.reset();
    _insurances?.reset();
    requestsHandoff.clear();
    clientRequestsHandoff.clear();
    publicRequestsHandoff.clear();
    offersHandoff.clear();
    accountDeletionHandoff.clear();
    publicRequestDrafts.forget();
    // Outra pessoa: nada do que foi lido fica em memória (4.22).
    _readingHub?.dispose();
    _readingHub = null;
  }

  void dispose() {
    _deletionSub?.cancel();
    _readingHub?.dispose();
    session.removeListener(_onSession);
    _notifications?.dispose();
    _insurances?.dispose();
    clientRequestsHandoff.dispose();
    offersHandoff.dispose();
    clientLink.dispose();
    passwordReset.dispose();
    session.dispose();
    connectivity.dispose();
  }
}

class AppScope extends InheritedWidget {
  const AppScope({super.key, required this.services, required super.child});

  final AppServices services;

  static AppServices of(BuildContext context) {
    final scope = context.dependOnInheritedWidgetOfExactType<AppScope>();
    assert(scope != null, 'AppScope em falta');
    return scope!.services;
  }

  @override
  bool updateShouldNotify(AppScope old) => services != old.services;
}
