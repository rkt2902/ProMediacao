import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../features/account/presentation/account_deleted_page.dart';
import '../features/auth/application/session_controller.dart';
import '../features/auth/domain/auth_models.dart';
import '../features/auth/presentation/create_password_page.dart';
import '../features/auth/presentation/entry_page.dart';
import '../features/auth/presentation/expired_link_page.dart';
import '../features/auth/presentation/forgot_password_page.dart';
import '../features/auth/presentation/session_gate_page.dart';
import '../features/auth/presentation/set_password_page.dart';
import '../features/mediator/presentation/create_client_form.dart';
import '../features/requests/domain/offer_models.dart';
import 'page_transition.dart';
import 'route_builders.dart';
import 'routes.dart';

String homeFor(AppRole role) => switch (role) {
  AppRole.admin => AppRoutes.admin,
  AppRole.mediador => AppRoutes.mediator,
  AppRole.cliente => AppRoutes.client,
};

/// Rota que cada papel pode abrir (prefixo).
AppRole? _ownerOf(String path) {
  bool under(String base) => path == base || path.startsWith('$base/');
  if (under(AppRoutes.admin)) return AppRole.admin;
  if (under(AppRoutes.mediator)) return AppRole.mediador;
  if (under(AppRoutes.client)) return AppRole.cliente;
  return null;
}

/// Link do email do pedido: `/pedidos` e `/pedidos/{id}`.
bool _isEmailLink(String path) =>
    path == AppRoutes.emailRequests ||
    path.startsWith('${AppRoutes.emailRequests}/');

/// 008: sem sessão, "Os meus seguros" (e o seguro aberto pelo sino) passa
/// por Entrar e volta aqui (spec, "Sem permissão").
bool _returnsAfterEntry(String path) =>
    _isEmailLink(path) ||
    path == AppRoutes.clientInsurances ||
    path.startsWith('${AppRoutes.clientInsurances}/');

/// Para onde vai o link do email com sessão: o cliente vai aos seus pedidos
/// (ou ao pedido indicado); os outros papéis ao seu ecrã inicial.
String _emailLinkTarget(AppRole role, String path) {
  if (role != AppRole.cliente) return homeFor(role);
  final rest = path.substring(AppRoutes.emailRequests.length);
  final id = rest.startsWith('/') ? Uri.decodeComponent(rest.substring(1)) : '';
  return id.isEmpty ? AppRoutes.client : AppRoutes.clientRequest(id);
}

/// Destino de `?de=` depois de entrar: só caminhos desta app (nunca outro
/// site), e nunca Entrar ou o arranque.
String? safeReturnPath(String? value) {
  if (value == null || !value.startsWith('/') || value.startsWith('//')) {
    return null;
  }
  if (value.contains(r'\')) return null;
  final u = Uri.tryParse(value);
  if (u == null || u.hasScheme || u.hasAuthority) return null;
  if (u.path == '/' || u.path == AppRoutes.entry || u.path == AppRoutes.gate) {
    return null;
  }
  return value;
}

const _publicPaths = {
  AppRoutes.entry,
  AppRoutes.recover,
  AppRoutes.expiredLink,
  AppRoutes.register,
};

/// `true` se o URL de retorno do Supabase traz um erro de link (expirado,
/// já usado ou inválido). Em web o erro vem no fragmento (`#error=...`, fluxo
/// implícito) ou na query (`?error=...`). `main.dart` lê-o em `Uri.base`
/// antes de `Supabase.initialize`, que limpa o fragmento.
bool hasLinkError(Uri uri) {
  final fragment = uri.fragment.contains('=')
      ? Uri.splitQueryString(uri.fragment.replaceFirst(RegExp(r'^[^?]*\?'), ''))
      : const <String, String>{};
  return uri.queryParameters.containsKey('error_code') ||
      uri.queryParameters.containsKey('error') ||
      fragment.containsKey('error_code') ||
      fragment.containsKey('error');
}

/// Token do link "Cancelar o apagamento" (`#t=<token>`, ou `?t=` se o
/// fragmento se perder). Nulo se não houver.
String? deletionCancelToken(Uri uri) {
  String? read(String raw) {
    if (!raw.contains('=')) return null;
    try {
      final v = Uri.splitQueryString(raw)['t']?.trim();
      return v == null || v.isEmpty ? null : v;
    } on FormatException {
      return null;
    }
  }

  return read(uri.fragment) ?? read(uri.query);
}

/// Lógica de redirecionamento (pura, testável).
String? redirectFor(SessionController session, Uri uri) {
  final path = uri.path;

  // 007a: o link do email cancela com ou sem sessão (a página usa só o
  // token) e nunca passa pelo arranque, para o token não se perder.
  if (path == AppRoutes.deletionCancelLink) return null;

  if (hasLinkError(uri) && path != AppRoutes.expiredLink) {
    return session.status == SessionStatus.signedIn
        ? homeFor(session.role!)
        : AppRoutes.expiredLink;
  }

  switch (session.status) {
    case SessionStatus.restoring:
    case SessionStatus.failed:
      if (path == AppRoutes.gate) return null;
      final back = Uri.encodeComponent(uri.toString());
      return '${AppRoutes.gate}?de=$back';

    case SessionStatus.signedOut:
      // 007a: a sessão em carência caiu depois da data prevista: "Conta
      // apagada" em vez de Entrar (as páginas sem sessão continuam).
      final deletedOn = session.accountDeletedOn;
      if (path == AppRoutes.accountDeleted) {
        return deletedOn == null ? AppRoutes.entry : null;
      }
      if (deletedOn != null && !_publicPaths.contains(path)) {
        return AppRoutes.accountDeleted;
      }
      // O erro do link já foi lido (e limpo do URL) antes de o router
      // arrancar: mostra a explicação e o pedido de link novo.
      if (session.linkFailed && path != AppRoutes.expiredLink) {
        return AppRoutes.expiredLink;
      }
      if (path == AppRoutes.gate) {
        final back = uri.queryParameters['de'];
        return back != null && back != '/' ? back : AppRoutes.entry;
      }
      if (path == AppRoutes.setPassword) {
        return '${AppRoutes.expiredLink}?tipo=palavra-passe';
      }
      if (_publicPaths.contains(path)) return null;
      // O link do email (e "Os meus seguros", 008) passa por Entrar e volta
      // ao destino depois.
      if (_returnsAfterEntry(path)) {
        final back = Uri(
          path: path,
          query: uri.hasQuery ? uri.query : null,
        ).toString();
        return '${AppRoutes.entry}?de=${Uri.encodeComponent(back)}';
      }
      return AppRoutes.entry;

    case SessionStatus.signedIn:
      final role = session.role!;
      final home = homeFor(role);
      // 007a: uma conta em apagamento só vê a carência (qualquer endereço,
      // também o regresso de um link mágico).
      if (session.deletionPending) {
        return path == AppRoutes.clientDeletionGrace
            ? null
            : AppRoutes.clientDeletionGrace;
      }
      if (path == AppRoutes.clientDeletionGrace) {
        return AppRoutes.clientSharing;
      }
      if (path == AppRoutes.gate) {
        final back = uri.queryParameters['de'];
        return back != null && back != '/' ? back : home;
      }
      if (session.recovering || session.needsPasswordSetup) {
        return path == AppRoutes.setPassword ? null : AppRoutes.setPassword;
      }
      if (path == AppRoutes.setPassword) return null;
      if (path == AppRoutes.entry) {
        final back = safeReturnPath(uri.queryParameters['de']);
        if (back != null) return back;
      }
      if (_isEmailLink(path)) return _emailLinkTarget(role, path);
      final owner = _ownerOf(path);
      if (owner == null) return home; // entrada, "/" e rotas desconhecidas
      if (owner != role) return home; // rota de outro perfil: não existe
      if (role == AppRole.cliente) {
        // Entrada por link com um pedido pendente: a primeira paragem é o
        // pedido (03-design, ecrã 1c e fluxo 1). Uma só vez por entrada; ao
        // voltar ao ecrã inicial ("Os meus pedidos" desde a 002) aparece o
        // convite.
        final pending = session.pendingRequestId;
        if (path == AppRoutes.client && pending != null) {
          session.consumePendingRequest();
          return AppRoutes.consentFor(pending);
        }
        // O convite para criar palavra-passe vem antes do ecrã inicial,
        // nunca antes nem durante o consentimento (o pedido tem rota própria
        // e não passa por aqui).
        if (path == AppRoutes.client && session.offerPassword) {
          return AppRoutes.clientCreatePassword;
        }
        if (path == AppRoutes.clientCreatePassword && !session.offerPassword) {
          return AppRoutes.client;
        }
      }
      return null;
  }
}

GoRouter buildRouter(
  SessionController session, {
  RouteBuilders builders = const RouteBuilders(),
  String? initialLocation,
}) {
  return GoRouter(
    initialLocation: initialLocation,
    refreshListenable: session,
    redirect: (context, state) => redirectFor(session, state.uri),
    routes: [
      GoRoute(
        path: '/',
        redirect: (context, state) => null,
        pageBuilder: (c, s) => fadePage(c, s, const SessionGatePage()),
      ),
      GoRoute(
        path: AppRoutes.gate,
        pageBuilder: (c, s) => fadePage(c, s, const SessionGatePage()),
      ),
      GoRoute(
        path: AppRoutes.entry,
        pageBuilder: (c, s) => fadePage(c, s, const EntryPage()),
      ),
      GoRoute(
        path: AppRoutes.recover,
        pageBuilder: (c, s) => fadePage(c, s, const ForgotPasswordPage()),
      ),
      GoRoute(
        path: AppRoutes.setPassword,
        pageBuilder: (c, s) => fadePage(c, s, const SetPasswordPage()),
      ),
      GoRoute(
        path: AppRoutes.expiredLink,
        pageBuilder: (c, s) => fadePage(
          c,
          s,
          ExpiredLinkPage(
            forPassword: s.uri.queryParameters['tipo'] == 'palavra-passe',
          ),
        ),
      ),
      // Link do email do pedido: o redirect leva sempre a outro sítio.
      GoRoute(
        path: AppRoutes.emailRequests,
        pageBuilder: (c, s) => fadePage(c, s, const SessionGatePage()),
        routes: [
          GoRoute(
            path: ':requestId',
            pageBuilder: (c, s) => fadePage(c, s, const SessionGatePage()),
          ),
        ],
      ),
      // 002: rotas de topo (não filhas de /mediador nem de /cliente), antes
      // das iniciais. Cada `go` constrói o ecrã de novo: a ficha que se abre
      // depois de criar não fica com o estado de antes por baixo.
      GoRoute(
        path: AppRoutes.mediatorNewRequest,
        pageBuilder: (c, s) => fadePage(
          c,
          s,
          Builder(
            builder: (c) => builders.newRequest(
              c,
              NewRequestArgs(
                clientId: _param(s.uri.queryParameters['cliente']),
              ),
            ),
          ),
        ),
      ),
      GoRoute(
        path: AppRoutes.mediatorClientNewRequestPattern,
        pageBuilder: (c, s) => fadePage(
          c,
          s,
          Builder(
            builder: (c) => builders.newRequest(
              c,
              NewRequestArgs(
                clientId: s.pathParameters['clientId'],
                fromClientFile: true,
              ),
            ),
          ),
        ),
      ),
      // 004a: ficha, revisão final e documento ao lado (antes do pedido).
      GoRoute(
        path: AppRoutes.mediatorFinalReviewPattern,
        pageBuilder: (c, s) => fadePage(
          c,
          s,
          Builder(
            builder: (c) => builders.mediatorFinalReview(
              c,
              s.pathParameters['clientId'] ?? '',
              s.pathParameters['requestId'] ?? '',
            ),
          ),
        ),
      ),
      GoRoute(
        path: AppRoutes.mediatorFormDocumentPattern,
        pageBuilder: (c, s) => fadePage(
          c,
          s,
          Builder(
            builder: (c) => builders.mediatorFormDocument(
              c,
              FormDocumentArgs(
                clientId: s.pathParameters['clientId'] ?? '',
                requestId: s.pathParameters['requestId'] ?? '',
                fileId: s.pathParameters['fileId'] ?? '',
                fieldKey: _param(s.uri.queryParameters['campo']),
              ),
            ),
          ),
        ),
      ),
      GoRoute(
        path: AppRoutes.mediatorFormPattern,
        pageBuilder: (c, s) => fadePage(
          c,
          s,
          Builder(
            builder: (c) => builders.mediatorForm(
              c,
              s.pathParameters['clientId'] ?? '',
              s.pathParameters['requestId'] ?? '',
            ),
          ),
        ),
      ),
      GoRoute(
        path: AppRoutes.mediatorReadingRules,
        pageBuilder: (c, s) =>
            fadePage(c, s, Builder(builder: builders.readingRules)),
      ),
      GoRoute(
        path: AppRoutes.mediatorRequestPattern,
        pageBuilder: (c, s) => fadePage(
          c,
          s,
          Builder(
            builder: (c) => builders.mediatorRequest(
              c,
              s.pathParameters['clientId'] ?? '',
              s.pathParameters['requestId'] ?? '',
            ),
          ),
        ),
      ),
      GoRoute(
        path: AppRoutes.mediatorClientPattern,
        pageBuilder: (c, s) => fadePage(
          c,
          s,
          Builder(
            builder: (c) =>
                builders.clientFile(c, s.pathParameters['clientId'] ?? ''),
          ),
        ),
      ),
      // 005a: Novo pedido do cliente, com "Dar acesso de novo" como rota
      // filha (o Novo pedido fica por baixo, com a escolha intacta), e o ecrã
      // por pedido.
      GoRoute(
        path: AppRoutes.clientNewRequest,
        pageBuilder: (c, s) => fadePage(
          c,
          s,
          Builder(
            builder: (c) => builders.clientNewRequest(
              c,
              ClientNewRequestArgs(
                officeId: _param(s.uri.queryParameters['escritorio']),
                fromChoice: _fromChoice(s),
                typeCode: _param(s.uri.queryParameters[AppRoutes.typeParam]),
                insuranceId: _param(
                  s.uri.queryParameters[AppRoutes.insuranceParam],
                ),
              ),
            ),
          ),
        ),
        routes: [
          GoRoute(
            path: 'dar-acesso/:officeId',
            pageBuilder: (c, s) => fadePage(
              c,
              s,
              Builder(
                builder: (c) => builders.clientReaccept(
                  c,
                  s.pathParameters['officeId'] ?? '',
                ),
              ),
            ),
          ),
        ],
      ),
      // 006a: escolha do caminho, formulário do pedido público com a
      // pré-visualização como rota filha (o formulário fica por baixo com as
      // respostas), e o pedido público do cliente.
      // 008: `?tipo=` (e `?seguro=`) abre a escolha a partir de um seguro.
      GoRoute(
        path: AppRoutes.clientRequestChoice,
        pageBuilder: (c, s) {
          final type = _param(s.uri.queryParameters[AppRoutes.typeParam]);
          return fadePage(
            c,
            s,
            Builder(
              builder: type == null
                  ? builders.clientRequestChoice
                  : (c) => builders.clientRequestChoiceForType(
                      c,
                      RequestChoiceArgs(
                        typeCode: type,
                        insuranceId: _param(
                          s.uri.queryParameters[AppRoutes.insuranceParam],
                        ),
                      ),
                    ),
            ),
          );
        },
      ),
      GoRoute(
        path: AppRoutes.clientPublicRequestForm,
        pageBuilder: (c, s) => fadePage(
          c,
          s,
          Builder(
            builder: (c) => builders.clientPublicRequestForm(
              c,
              PublicRequestFormArgs(
                typeCode: _param(s.uri.queryParameters[AppRoutes.typeParam]),
                fromChoice: _fromChoice(s),
                insuranceId: _param(
                  s.uri.queryParameters[AppRoutes.insuranceParam],
                ),
              ),
            ),
          ),
        ),
        routes: [
          GoRoute(
            path: 'resumo',
            pageBuilder: (c, s) => fadePage(
              c,
              s,
              Builder(
                builder: (c) =>
                    builders.clientPublicRequestPreview(c, _fromChoice(s)),
              ),
            ),
          ),
        ],
      ),
      GoRoute(
        path: AppRoutes.clientPublicRequestPattern,
        pageBuilder: (c, s) => fadePage(
          c,
          s,
          Builder(
            builder: (c) => builders.clientPublicRequest(
              c,
              s.pathParameters['publicRequestId'] ?? '',
            ),
          ),
        ),
        routes: [
          // 006b: a escolha por cima das ofertas (voltar "Ofertas").
          GoRoute(
            path: 'escolher/:offerId',
            pageBuilder: (c, s) => fadePage(
              c,
              s,
              Builder(
                builder: (c) => builders.clientChooseOffer(
                  c,
                  ChooseOfferArgs(
                    publicRequestId: s.pathParameters['publicRequestId'] ?? '',
                    offerId: s.pathParameters['offerId'] ?? '',
                    previousAccess: PreviousAccessDecision.parse(
                      s.uri.queryParameters[AppRoutes.previousAccessParam],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
      // 006a: lista e resumo do mediador, rotas de topo separadas (abrir o
      // resumo, p.ex. pelo sino, não lê a lista por baixo: cada resumo lido
      // conta para o limite por hora).
      // 006b: `?secao=as-minhas-ofertas` abre a mesma página em "As minhas
      // ofertas" (decisão 7).
      GoRoute(
        path: AppRoutes.mediatorPublicRequests,
        pageBuilder: (c, s) => fadePage(
          c,
          s,
          Builder(
            builder:
                s.uri.queryParameters[AppRoutes.sectionParam] ==
                    AppRoutes.myOffersSection
                ? builders.mediatorMyOffers
                : builders.mediatorPublicRequests,
          ),
        ),
      ),
      GoRoute(
        path: AppRoutes.mediatorPublicRequestPattern,
        pageBuilder: (c, s) => fadePage(
          c,
          s,
          Builder(
            builder: (c) => builders.mediatorPublicRequest(
              c,
              s.pathParameters['publicRequestId'] ?? '',
            ),
          ),
        ),
        routes: [
          // 006b: "Dar oferta" por cima do resumo, que não é lido outra vez.
          GoRoute(
            path: 'dar-oferta',
            pageBuilder: (c, s) => fadePage(
              c,
              s,
              Builder(
                builder: (c) => builders.mediatorOfferForm(
                  c,
                  s.pathParameters['publicRequestId'] ?? '',
                ),
              ),
            ),
          ),
        ],
      ),
      GoRoute(
        path: AppRoutes.register,
        pageBuilder: (c, s) =>
            fadePage(c, s, Builder(builder: builders.register)),
      ),
      GoRoute(
        path: AppRoutes.clientRequestGroupPattern,
        pageBuilder: (c, s) => fadePage(
          c,
          s,
          Builder(
            builder: (c) => builders.clientRequestGroup(
              c,
              s.pathParameters['batchId'] ?? '',
              s.pathParameters['typeCode'] ?? '',
            ),
          ),
        ),
      ),
      // 008: "Os meus seguros", com "Adicionar seguro" e o detalhe como rotas
      // filhas (a lista fica por baixo: em médio e largo são folhas laterais
      // sobre ela, com endereço próprio) e "Editar" filha do detalhe.
      GoRoute(
        path: AppRoutes.clientInsurances,
        pageBuilder: (c, s) =>
            fadePage(c, s, Builder(builder: builders.clientInsurances)),
        routes: [
          GoRoute(
            path: 'novo',
            pageBuilder: (c, s) => fadePage(
              c,
              s,
              Builder(
                builder: (c) => builders.clientNewInsurance(
                  c,
                  NewInsuranceArgs(
                    typeCode: _param(
                      s.uri.queryParameters[AppRoutes.typeParam],
                    ),
                    insurer: _param(
                      s.uri.queryParameters[AppRoutes.insurerParam],
                    ),
                    insurerOther: _param(
                      s.uri.queryParameters[AppRoutes.insurerOtherParam],
                    ),
                  ),
                ),
              ),
            ),
          ),
          GoRoute(
            path: ':insuranceId',
            pageBuilder: (c, s) => fadePage(
              c,
              s,
              Builder(
                builder: (c) => builders.clientInsurance(
                  c,
                  s.pathParameters['insuranceId'] ?? '',
                ),
              ),
            ),
            routes: [
              GoRoute(
                path: 'editar',
                pageBuilder: (c, s) => fadePage(
                  c,
                  s,
                  Builder(
                    builder: (c) => builders.clientEditInsurance(
                      c,
                      s.pathParameters['insuranceId'] ?? '',
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
      // 007a: apagar a conta, a carência e as páginas sem sessão.
      GoRoute(
        path: AppRoutes.clientDeleteAccount,
        pageBuilder: (c, s) =>
            fadePage(c, s, Builder(builder: builders.clientDeleteAccount)),
      ),
      GoRoute(
        path: AppRoutes.clientDeletionGrace,
        pageBuilder: (c, s) =>
            fadePage(c, s, Builder(builder: builders.clientDeletionGrace)),
      ),
      GoRoute(
        path: AppRoutes.deletionCancelLink,
        pageBuilder: (c, s) => fadePage(
          c,
          s,
          Builder(
            builder: (c) => builders.deletionCancelLink(
              c,
              deletionCancelToken(s.uri) ?? _browserDeletionToken(),
            ),
          ),
        ),
      ),
      GoRoute(
        path: AppRoutes.accountDeleted,
        pageBuilder: (c, s) => fadePage(c, s, const AccountDeletedPage()),
      ),
      GoRoute(
        path: AppRoutes.clientSharing,
        pageBuilder: (c, s) =>
            fadePage(c, s, Builder(builder: builders.clientSharing)),
      ),
      GoRoute(
        path: AppRoutes.clientRequestPattern,
        pageBuilder: (c, s) => fadePage(
          c,
          s,
          Builder(
            builder: (c) =>
                builders.clientRequest(c, s.pathParameters['requestId'] ?? ''),
          ),
        ),
      ),
      GoRoute(
        path: AppRoutes.clientNotifications,
        pageBuilder: (c, s) =>
            fadePage(c, s, Builder(builder: builders.notifications)),
      ),
      GoRoute(
        path: AppRoutes.mediatorNotifications,
        pageBuilder: (c, s) =>
            fadePage(c, s, Builder(builder: builders.mediatorNotifications)),
      ),
      GoRoute(
        path: AppRoutes.admin,
        pageBuilder: (c, s) =>
            fadePage(c, s, Builder(builder: builders.adminHome)),
        routes: [
          GoRoute(
            path: 'notificacoes',
            pageBuilder: (c, s) =>
                fadePage(c, s, Builder(builder: builders.adminNotifications)),
          ),
          // 006c: "Pedidos públicos" (admin). `?secao=limites` abre-a em
          // "Limites e tarefa agendada" (avisos do sino).
          GoRoute(
            path: 'pedidos-publicos',
            pageBuilder: (c, s) => fadePage(
              c,
              s,
              Builder(
                builder:
                    s.uri.queryParameters[AppRoutes.sectionParam] ==
                        AppRoutes.adminLimitsSection
                    ? builders.adminPublicLimits
                    : builders.adminPublicRequests,
              ),
            ),
          ),
        ],
      ),
      GoRoute(
        path: AppRoutes.mediator,
        pageBuilder: (c, s) =>
            fadePage(c, s, Builder(builder: builders.mediatorHome)),
        routes: [
          // "Criar cliente" em ecrã inteiro (telemóvel). Só abre a partir de
          // Clientes (precisa do estado da lista em `extra`).
          GoRoute(
            path: 'novo-cliente',
            redirect: (c, s) =>
                s.extra is CreateClientArgs ? null : AppRoutes.mediator,
            pageBuilder: (c, s) =>
                fadePage(c, s, (s.extra! as CreateClientArgs).page()),
          ),
          // 006a: "Receber pedidos públicos" em página inteira (compacto),
          // com Clientes por baixo.
          GoRoute(
            path: 'receber-pedidos-publicos',
            pageBuilder: (c, s) => fadePage(
              c,
              s,
              Builder(builder: builders.mediatorPublicAdhesion),
            ),
          ),
          // 006b: "Bloqueados por pedido público" em página inteira
          // (compacto), com Clientes por baixo.
          GoRoute(
            path: 'bloqueados-por-pedido-publico',
            pageBuilder: (c, s) =>
                fadePage(c, s, Builder(builder: builders.mediatorPublicBlocks)),
          ),
        ],
      ),
      // Rotas de topo (não filhas de /cliente): sem o ecrã inicial por baixo,
      // que ficaria com o estado antigo ao voltar.
      GoRoute(
        path: AppRoutes.clientCreatePassword,
        pageBuilder: (c, s) => fadePage(
          c,
          s,
          const CreatePasswordPage(mode: CreatePasswordMode.prompt),
        ),
      ),
      GoRoute(
        path: AppRoutes.clientPassword,
        pageBuilder: (c, s) => fadePage(
          c,
          s,
          const CreatePasswordPage(mode: CreatePasswordMode.account),
        ),
      ),
      GoRoute(
        path: AppRoutes.client,
        pageBuilder: (c, s) =>
            fadePage(c, s, Builder(builder: builders.clientHome)),
        routes: [
          GoRoute(
            path: 'pedido/:grantId',
            pageBuilder: (c, s) => fadePage(
              c,
              s,
              Builder(
                builder: (c) =>
                    builders.consent(c, s.pathParameters['grantId'] ?? ''),
              ),
            ),
          ),
        ],
      ),
    ],
  );
}

/// Em web o fragmento pode não chegar ao router: lê-o do endereço do
/// navegador.
String? _browserDeletionToken() {
  if (!kIsWeb) return null;
  final base = Uri.base;
  return base.path == AppRoutes.deletionCancelLink
      ? deletionCancelToken(base)
      : null;
}

String? _param(String? v) => v == null || v.trim().isEmpty ? null : v;

bool _fromChoice(GoRouterState s) =>
    s.uri.queryParameters[AppRoutes.viaParam] == AppRoutes.viaChoice;
