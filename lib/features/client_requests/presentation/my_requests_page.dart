import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/app_scope.dart';
import '../../../app/routes.dart';
import '../../../core/design/tokens.dart';
import '../../../core/design/typography.dart';
import '../../../core/format/dates.dart';
import '../../../core/widgets/widgets.dart';
import '../../consent/application/consent_scope.dart';
import '../../consent/domain/consent_models.dart';
import '../../consent/presentation/client_home_page.dart';
import '../../consent/presentation/consent_copy.dart';
import '../../insurances/application/insurances_controller.dart';
import '../../insurances/presentation/insurances_copy.dart';
import '../../notifications/presentation/client_frame.dart';
import '../../public_requests/presentation/my_public_requests_section.dart';
import '../../requests/application/my_public_requests_controller.dart';
import '../../requests/application/my_requests_controller.dart';
import '../../requests/application/client_request_result.dart';
import '../../requests/domain/client_request_models.dart';
import '../../requests/domain/request_models.dart';
import '../../requests/domain/response_models.dart';
import 'client_requests_copy.dart';
import 'request_row_layout.dart';
import 'respond_copy.dart';

/// Ecrã 4 (03-design.md): "Os meus pedidos", o ecrã inicial do cliente.
///
/// De cima para baixo: o bloco "Pedido de acesso aos seus dados" da 001 (se houver
/// pedidos de acesso por responder), o título e o resumo, o aviso interino,
/// os pedidos "Em curso" (4 etapas) e "Com o acesso retirado", e a passagem
/// para "Com quem partilho". Só leitura.
class MyRequestsPage extends StatefulWidget {
  const MyRequestsPage({super.key});

  @override
  State<MyRequestsPage> createState() => _MyRequestsPageState();
}

class _MyRequestsPageState extends State<MyRequestsPage> {
  MyRequestsController? _controller;
  MyPublicRequestsController? _publicController;
  List<ConsentGrant>? _grants;
  String? _notice;
  ClientRequestResult? _made;
  int _noticeKey = 0;
  bool _current = false;

  /// As rotas filhas (pedido de acesso) deixam este ecrã por baixo: cada vez
  /// que volta a ser o visível, lê tudo de novo.
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final current = ModalRoute.of(context)?.isCurrent ?? true;
    if (current && !_current) {
      _current = true;
      _activate();
    } else if (!current) {
      _current = false;
    }
  }

  void _activate() {
    final services = AppScope.of(context);
    final notice = services.session.takeNotice();
    if (notice != null) {
      _notice = notice;
      _made = null;
      _noticeKey++;
    }
    // "Pedido feito" (vários seguros): lido uma só vez, só com a resposta do
    // servidor já no handoff.
    final made = services.clientRequestsHandoff.takeForMyRequests();
    if (made != null) {
      _made = made;
      _notice = null;
      _noticeKey++;
    }
    _controller ??= MyRequestsController(
      services.requests,
      services.connectivity,
      responses: services.responses,
      clientRequests: services.clientRequests,
    );
    final controller = _controller!;
    final publicController = _publicController ??= MyPublicRequestsController(
      services.publicRequests,
      services.connectivity,
    );
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      controller.start();
      publicController.start();
      _loadGrants();
      services.insurances.ensureLoaded();
    });
  }

  /// Pedidos de acesso pendentes e nº de escritórios com acesso. Se falhar,
  /// o ecrã passa sem o bloco e sem a frase (nunca inventa).
  Future<void> _loadGrants() async {
    final repo = ConsentScope.of(context);
    final connectivity = AppScope.of(context).connectivity;
    try {
      final grants = await repo.myConsents();
      connectivity.reportReachable();
      if (mounted) setState(() => _grants = grants);
    } on ConsentFailure catch (f) {
      if (f.kind == ConsentFailureKind.network) {
        connectivity.reportNetworkFailure();
      }
    }
  }

  @override
  void dispose() {
    _controller?.dispose();
    _publicController?.dispose();
    super.dispose();
  }

  void _retry() {
    _controller?.start();
    _publicController?.start();
    _loadGrants();
  }

  @override
  Widget build(BuildContext context) {
    final controller = _controller;
    final connectivity = AppScope.of(context).connectivity;
    final grants = _grants;
    final pending = [
      for (final g in grants ?? const <ConsentGrant>[])
        if (g.status == GrantStatus.pendente) g,
    ];
    final activeGrants = grants?.where((g) => g.status == GrantStatus.ativa);

    return ClientFrame(
      child: Padding(
        padding: const EdgeInsets.only(top: AppSpace.s32),
        child: ListenableBuilder(
          listenable: Listenable.merge([
            ?controller,
            ?_publicController,
            connectivity,
            AppScope.of(context).insurances,
          ]),
          builder: (context, _) {
            final online = connectivity.online;
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                if (_made == null && _notice != null) ...[
                  InlineNotice(
                    key: ValueKey(_noticeKey),
                    message: _notice!,
                    icon: Icons.check_circle_outline,
                  ),
                  const SizedBox(height: AppSpace.s24),
                ],
                if (pending.isNotEmpty) ...[
                  PendingConsentBlock(
                    grants: pending,
                    online: online,
                    onRespond: (g) => context.go(AppRoutes.consentFor(g.id)),
                  ),
                  const SizedBox(height: AppSpace.s48),
                ],
                _Head(
                  controller: controller,
                  hasPublic: _hasPublic || _publicLoading,
                  onNewRequest: () => context.go(AppRoutes.clientRequestChoice),
                ),
                // Um só aviso, depois do título e de "Novo pedido": "Pedido
                // feito" substitui o "à espera da sua resposta".
                if (_made != null) ...[
                  const SizedBox(height: AppSpace.s32),
                  InlineNotice(
                    key: ValueKey(_noticeKey),
                    message: ClientRequestsCopy.madeTitle(
                      _made!.typeNames,
                      _made!.officeNames,
                    ),
                    detail: ClientRequestsCopy.madeDetail(_made!.officeCount),
                    icon: Icons.check_circle_outline,
                  ),
                ],
                if (controller != null)
                  _body(context, controller, showWaiting: _made == null),
                const SizedBox(height: AppSpace.s48),
                _InsurancesSection(controller: AppScope.of(context).insurances),
                const SizedBox(height: AppSpace.s48),
                _SharingSection(
                  activeCount: activeGrants?.length,
                  neverShared: grants != null && grants.isEmpty,
                ),
                const SizedBox(height: AppSpace.s48),
              ],
            );
          },
        ),
      ),
    );
  }

  /// Há pedidos públicos (a secção própria existe).
  bool get _hasPublic {
    final p = _publicController;
    return p != null && p.load == RequestsLoad.ready && p.items.isNotEmpty;
  }

  /// Os pedidos públicos ainda não chegaram (o vazio espera por eles).
  bool get _publicLoading => _publicController?.load == RequestsLoad.loading;

  Widget _body(
    BuildContext context,
    MyRequestsController c, {
    bool showWaiting = true,
  }) {
    switch (c.load) {
      case RequestsLoad.loading:
        return const Padding(
          padding: EdgeInsets.only(top: AppSpace.s24),
          child: SkeletonRows(count: 3),
        );
      case RequestsLoad.error:
        return Padding(
          padding: const EdgeInsets.only(top: AppSpace.s24),
          child: InlineNotice(
            kind: NoticeKind.erro,
            message: ClientRequestsCopy.loadFailed,
            actionLabel: ClientRequestsCopy.retry,
            onAction: _retry,
          ),
        );
      case RequestsLoad.ready:
        break;
    }
    final publicSection = MyPublicRequestsSection(
      controller: _publicController!,
    );
    if (c.isEmpty && _publicLoading) {
      return const Padding(
        padding: EdgeInsets.only(top: AppSpace.s24),
        child: SkeletonRows(count: 2),
      );
    }
    if (c.isEmpty && _hasPublic) {
      // Só pedidos públicos: a secção própria, sem o vazio.
      return publicSection;
    }
    if (c.isEmpty) {
      return Padding(
        padding: const EdgeInsets.only(top: AppSpace.s32),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            const AppRule(),
            const SizedBox(height: AppSpace.s32),
            Text(ClientRequestsCopy.emptyTitle, style: AppType.corpoForte),
            const SizedBox(height: AppSpace.s8),
            Text(
              ClientRequestsCopy.emptyHelp,
              style: AppType.corpo.copyWith(color: AppColors.tintaMedia),
            ),
            const SizedBox(height: AppSpace.s24),
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: PrimaryButton(
                label: ClientRequestsCopy.newRequest,
                principal: true,
                expand:
                    AppBreakpoints.fromContext(context) == Breakpoint.compacto,
                onPressed: () => context.go(AppRoutes.clientRequestChoice),
              ),
            ),
          ],
        ),
      );
    }

    final active = c.activeEntries;
    final toAnswer = [
      for (final e in active)
        if (_awaiting(e)) e,
    ];
    final sent = [
      for (final e in active)
        if (!_awaiting(e)) e,
    ];
    final withdrawn = c.withdrawnEntries;
    // Contam pedidos (um por escritório e tipo), não linhas agrupadas.
    final toAnswerCount = toAnswer.fold<int>(0, (n, e) => n + _awaitingIn(e));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (toAnswer.isNotEmpty) ...[
          const SizedBox(height: AppSpace.s32),
          if (showWaiting) ...[
            InlineNotice(
              message: RespondCopy.waitingTitle(toAnswerCount),
              detail: RespondCopy.waitingDetail,
            ),
            const SizedBox(height: AppSpace.s48),
          ] else
            const SizedBox(height: AppSpace.s16),
          SectionHeader(
            title: RespondCopy.groupToAnswer,
            count: '$toAnswerCount',
          ),
          const SizedBox(height: AppSpace.s24),
          WorkSheet(
            vertical: AppSpace.s8,
            child: RuledList(
              topRule: false,
              bottomRule: false,
              children: [for (final e in toAnswer) _entryRow(c, e)],
            ),
          ),
        ],
        publicSection,
        if (sent.isNotEmpty) ...[
          const SizedBox(height: AppSpace.s48),
          _Group(
            title: RespondCopy.groupSent,
            count: sent.fold<int>(0, (n, e) => n + _requestsIn(e)),
            rows: [for (final e in sent) _entryRow(c, e)],
          ),
        ],
        if (withdrawn.isNotEmpty) ...[
          const SizedBox(height: AppSpace.s48),
          _Group(
            title: RespondCopy.groupWithdrawn,
            count: withdrawn.fold<int>(0, (n, e) => n + _requestsIn(e)),
            help: ClientRequestsCopy.withdrawnHelp,
            rows: [for (final e in withdrawn) _entryRow(c, e)],
          ),
        ],
        if (c.loadMoreFailed) ...[
          const SizedBox(height: AppSpace.s16),
          InlineNotice(
            kind: NoticeKind.erro,
            message: ClientRequestsCopy.moreFailed,
            actionLabel: ClientRequestsCopy.retry,
            onAction: c.loadMore,
          ),
        ] else if (c.hasMore) ...[
          const SizedBox(height: AppSpace.s16),
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: SecondaryButton(
              label: ClientRequestsCopy.showMore,
              loading: c.loadingMore,
              loadingLabel: ClientRequestsCopy.loadingMore,
              onPressed: c.loadMore,
            ),
          ),
        ],
      ],
    );
  }

  /// "Por responder": pedido solto na etapa 1, ou grupo com algum escritório
  /// por responder.
  static bool _awaiting(MyRequestEntry e) => e.isGroup
      ? e.group!.awaitingCount > 0
      : e.request!.stage == RequestStage.created;

  /// Pedidos por responder numa linha: um por escritório num grupo.
  static int _awaitingIn(MyRequestEntry e) =>
      e.isGroup ? e.group!.awaitingCount : 1;

  /// Pedidos numa linha: um por escritório num grupo.
  static int _requestsIn(MyRequestEntry e) =>
      e.isGroup ? e.group!.officeCount : 1;

  Widget _entryRow(MyRequestsController c, MyRequestEntry e) => e.isGroup
      ? _GroupRow(key: ValueKey(e.key), group: e.group!)
      : _RequestRow(
          key: ValueKey(e.key),
          request: e.request!,
          progress: c.progressFor(e.request!.id),
        );
}

/// Cabeça: título, apoio e "Novo pedido" (à direita em médio e largo; por
/// baixo do apoio, a toda a largura, em compacto). Sem pedidos, a ação passa
/// para o corpo (uma só ação principal).
class _Head extends StatelessWidget {
  const _Head({
    required this.controller,
    required this.onNewRequest,
    required this.hasPublic,
  });

  final MyRequestsController? controller;

  /// Há pedidos públicos: o ecrã não está vazio.
  final bool hasPublic;
  final VoidCallback onNewRequest;

  @override
  Widget build(BuildContext context) {
    final c = controller;
    final bp = AppBreakpoints.fromContext(context);
    final compact = bp == Breakpoint.compacto;
    final ready = c != null && c.load == RequestsLoad.ready;
    final empty = ready && c.isEmpty && !hasPublic;
    final showIntro = ready;
    final title = Semantics(
      header: true,
      child: Text(ClientRequestsCopy.title, style: AppType.tituloPara(bp)),
    );
    final intro = Text(
      empty ? ClientRequestsCopy.emptyIntro : RespondCopy.myRequestsIntro,
      style: AppType.corpo.copyWith(color: AppColors.tintaMedia),
    );
    final text = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        title,
        if (showIntro) ...[const SizedBox(height: AppSpace.s8), intro],
      ],
    );
    if (empty) return text;
    final button = PrimaryButton(
      label: ClientRequestsCopy.newRequest,
      principal: compact,
      expand: compact,
      onPressed: onNewRequest,
    );
    if (compact) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          text,
          const SizedBox(height: AppSpace.s24),
          button,
        ],
      );
    }
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(child: text),
        const SizedBox(width: AppSpace.s24),
        button,
      ],
    );
  }
}

/// Secção de pedidos: régua de secção, título com a contagem e linhas com
/// régua (no papel).
class _Group extends StatelessWidget {
  const _Group({
    required this.title,
    required this.rows,
    required this.count,
    this.help,
  });

  final String title;
  final String? help;
  final int count;
  final List<Widget> rows;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        SectionHeader(title: title, count: '$count'),
        if (help != null) ...[
          const SizedBox(height: AppSpace.s12),
          Text(
            help!,
            style: AppType.corpoPequeno.copyWith(color: AppColors.tintaMedia),
          ),
        ],
        const SizedBox(height: AppSpace.s16),
        RuledList(children: rows),
      ],
    );
  }
}

/// Nome do tipo com a etiqueta "Pedido por si" ao lado (pedidos da cliente).
class _TypeTitle extends StatelessWidget {
  const _TypeTitle({required this.name, required this.byYou});

  final String name;
  final bool byYou;

  @override
  Widget build(BuildContext context) {
    final title = Semantics(
      header: true,
      child: Text(name, style: AppType.corpoForte),
    );
    if (!byYou) return title;
    return Wrap(
      spacing: AppSpace.s12,
      runSpacing: AppSpace.s4,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [title, const TagLabel(ClientRequestsCopy.byYou)],
    );
  }
}

/// Linha agrupada (spec 5.4): um envio e um tipo a 2 ou mais escritórios.
class _GroupRow extends StatelessWidget {
  const _GroupRow({super.key, required this.group});

  final MyRequestGroup group;

  @override
  Widget build(BuildContext context) {
    final g = group;
    final dateStyle = AppType.registo.copyWith(color: AppColors.tintaMedia);
    final muted = AppType.corpoPequeno.copyWith(color: AppColors.tintaMedia);
    final offices = ClientRequestsCopy.groupOffices(
      g.officeCount,
      g.officeNames,
    );
    final awaiting = g.awaitingCount;
    final Widget status;
    if (g.allWithdrawn) {
      status = Wrap(
        spacing: AppSpace.s12,
        runSpacing: AppSpace.s4,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          const StatusStamp(status: StampStatus.acessoRetirado),
          Text(RespondCopy.requestedOn(g.createdAt), style: dateStyle),
        ],
      );
    } else {
      status = Wrap(
        spacing: AppSpace.s12,
        runSpacing: AppSpace.s4,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Text(
            awaiting > 0
                ? ClientRequestsCopy.groupAwaiting(awaiting, g.officeCount)
                : ClientRequestsCopy.groupAllSent,
            style: AppType.corpoPequeno,
          ),
          Text(RespondCopy.requestedOn(g.createdAt), style: dateStyle),
        ],
      );
    }
    return RequestActionRow(
      text: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          _TypeTitle(name: g.typeName, byYou: true),
          const SizedBox(height: AppSpace.s4),
          Tooltip(
            message: g.officeNames.join(', '),
            excludeFromSemantics: true,
            child: Text(
              offices,
              style: muted,
              maxLines: MediaQuery.textScalerOf(context).scale(1) > 1 ? 3 : 2,
              overflow: TextOverflow.ellipsis,
              semanticsLabel: offices,
            ),
          ),
          const SizedBox(height: AppSpace.s8),
          status,
        ],
      ),
      button: (expand) => SecondaryButton(
        label: RespondCopy.viewRequest,
        expand: expand,
        onPressed: () =>
            context.go(AppRoutes.clientRequestGroup(g.batchId, g.typeCode)),
      ),
    );
  }
}

class _RequestRow extends StatelessWidget {
  const _RequestRow({super.key, required this.request, this.progress});

  final MyRequest request;
  final RequestProgress? progress;

  @override
  Widget build(BuildContext context) {
    final r = request;
    final p = progress;
    final toAnswer = r.stage == RequestStage.created && !r.accessWithdrawn;
    final muted = AppType.corpoPequeno.copyWith(color: AppColors.tintaMedia);
    final dateStyle = AppType.registo.copyWith(color: AppColors.tintaMedia);
    final answered = p?.answeredCount ?? 0;
    final byYou = r.origin == RequestOrigin.cliente;
    final officeLine = byYou
        ? ClientRequestsCopy.toOffice(r.officeName)
        : ClientRequestsCopy.fromOffice(r.officeName);

    final Widget status;
    if (r.accessWithdrawn) {
      status = Wrap(
        spacing: AppSpace.s12,
        runSpacing: AppSpace.s4,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          StatusStamp(
            status: StampStatus.acessoRetirado,
            semanticsDetail: r.accessWithdrawnAt == null
                ? null
                : 'a ${AppDates.dateTime(r.accessWithdrawnAt!)}',
          ),
          Text(RespondCopy.requestedOn(r.createdAt), style: dateStyle),
        ],
      );
    } else if (toAnswer) {
      status = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Wrap(
            spacing: AppSpace.s8,
            runSpacing: AppSpace.s4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              if (p != null)
                Text(
                  answered == 0
                      ? RespondCopy.notAnswered(p.requiredCount)
                      : RespondCopy.answeredOf(answered, p.requiredCount),
                  style: AppType.corpoPequeno,
                ),
              Text(RespondCopy.requestedOn(r.createdAt), style: dateStyle),
            ],
          ),
          if (p != null) ...[
            const SizedBox(height: AppSpace.s8),
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: ItemProgress(
                total: p.requiredCount,
                done: answered,
                width: AppSize.colunaEtapa,
              ),
            ),
          ],
        ],
      );
    } else {
      final sentAt = p?.documentsSentAt;
      status = Wrap(
        spacing: AppSpace.s12,
        runSpacing: AppSpace.s4,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          StageTrack(
            stage: r.stage.number,
            label: ClientRequestsCopy.stageLine(r.stage),
            semanticsLabel: ClientRequestsCopy.stageLine(r.stage),
          ),
          Text(
            sentAt == null
                ? RespondCopy.requestedOn(r.createdAt)
                : RespondCopy.sentOn(sentAt),
            style: dateStyle,
          ),
        ],
      );
    }

    final text = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        _TypeTitle(name: r.typeName, byYou: byYou),
        const SizedBox(height: AppSpace.s4),
        Tooltip(
          message: r.officeName,
          excludeFromSemantics: true,
          child: Text(
            officeLine,
            style: muted,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            semanticsLabel: officeLine,
          ),
        ),
        const SizedBox(height: AppSpace.s8),
        status,
        if (!toAnswer && p == null) ...[
          const SizedBox(height: AppSpace.s8),
          Text(
            ClientRequestsCopy.requested(r.documentCount, r.dataCount),
            style: AppType.corpoPequeno,
          ),
        ],
      ],
    );

    final label = !toAnswer
        ? RespondCopy.viewRequest
        : (answered == 0 ? RespondCopy.respond : RespondCopy.keepGoing);
    return RequestActionRow(
      text: text,
      button: (expand) => SecondaryButton(
        label: label,
        expand: expand,
        onPressed: () => context.go(AppRoutes.clientRequest(r.id)),
      ),
    );
  }
}

/// "Com quem partilho": passagem para o ecrã da 001, com a frase-resumo
/// (só quando o servidor já a deu).
class _SharingSection extends StatelessWidget {
  const _SharingSection({required this.activeCount, this.neverShared = false});

  final int? activeCount;

  /// Nunca partilhou com nenhum escritório (006a).
  final bool neverShared;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        const SectionHeader(title: ClientRequestsCopy.sharingTitle),
        const SizedBox(height: AppSpace.s16),
        if (activeCount != null) ...[
          Text(
            neverShared
                ? ClientRequestsCopy.neverSharedYet
                : ConsentCopy.summary(activeCount!),
            style: AppType.corpo,
          ),
          if (!neverShared) const SizedBox(height: AppSpace.s8),
        ],
        if (!neverShared) ...[
          Text(
            RespondCopy.sharingDossier,
            style: AppType.corpoPequeno.copyWith(color: AppColors.tintaMedia),
          ),
          const SizedBox(height: AppSpace.s16),
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: SecondaryButton(
              label: ClientRequestsCopy.viewSharing,
              onPressed: () => context.go(AppRoutes.clientSharing),
            ),
          ),
        ],
      ],
    );
  }
}

/// "Os meus seguros" (008, DD5): secção antes de "Com quem partilho", com o
/// mesmo desenho (frase + botão de contorno). A ação principal do ecrã
/// continua a ser "Novo pedido".
class _InsurancesSection extends StatelessWidget {
  const _InsurancesSection({required this.controller});

  final InsurancesController controller;

  @override
  Widget build(BuildContext context) {
    final c = controller;
    final Widget content;
    if (c.isLoading || c.load == InsurancesLoad.idle) {
      content = const SkeletonRows(count: 1);
    } else if (c.isError) {
      content = Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(InsurancesCopy.homeError, style: AppType.corpo),
          TextAction(label: InsurancesCopy.retry, onPressed: c.refresh),
        ],
      );
    } else if (c.isEmpty) {
      content = Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(InsurancesCopy.homeEmpty, style: AppType.corpo),
          const SizedBox(height: AppSpace.s16),
          SecondaryButton(
            label: InsurancesCopy.add,
            onPressed: () => context.go(AppRoutes.clientNewInsurance),
          ),
        ],
      );
    } else {
      final next = c.next;
      final toUpdate = c.toUpdate.length;
      content = Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (next != null)
            Text(
              InsurancesCopy.homeNext(next.typeName, next.renewalDate),
              style: AppType.corpo,
            ),
          if (toUpdate > 0) ...[
            if (next != null) const SizedBox(height: AppSpace.s8),
            Text(
              InsurancesCopy.homeToUpdate(toUpdate),
              style: next == null
                  ? AppType.corpo
                  : AppType.corpoPequeno.copyWith(color: AppColors.tintaMedia),
            ),
          ],
          const SizedBox(height: AppSpace.s16),
          SecondaryButton(
            label: InsurancesCopy.homeView,
            onPressed: () => context.go(AppRoutes.clientInsurances),
          ),
        ],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        SectionHeader(
          title: InsurancesCopy.title,
          count: c.isEmpty || c.items.isEmpty ? null : '${c.items.length}',
        ),
        const SizedBox(height: AppSpace.s16),
        content,
      ],
    );
  }
}
