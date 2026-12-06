import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/app_scope.dart';
import '../../../app/routes.dart';
import '../../../core/design/motion.dart';
import '../../../core/design/tokens.dart';
import '../../../core/design/typography.dart';
import '../../../core/format/dates.dart';
import '../../../core/widgets/widgets.dart';
import '../../auth/presentation/session_colophon.dart';
import '../../requests/domain/client_request_models.dart';
import '../application/consent_scope.dart';
import '../domain/consent_models.dart';
import 'consent_copy.dart';
import 'consent_widgets.dart';

enum _Answer { accept, decline }

/// Ecrã 3 (03-design.md): o cliente aceita ou recusa o pedido [grantId].
///
/// Quem pede, resumo em 3 linhas, texto completo da versão corrente e barra
/// fixa com "Recusar" e "Aceitar" com o mesmo peso. O resultado só aparece
/// depois de o servidor confirmar a mudança de estado; se a resposta falhar
/// ou o pedido já tiver mudado, volta a ler o estado real.
class ConsentPage extends StatefulWidget {
  const ConsentPage({super.key, required this.grantId})
    : reacceptOfficeId = null;

  /// Variante "voltar a dar acesso" (005a): aberta a partir do Novo pedido
  /// do cliente, para o escritório [officeId] a quem retirou o acesso. No
  /// fim regista (`reaccept_grant`), avisa o Novo pedido e volta a ele.
  const ConsentPage.reaccept({super.key, required String officeId})
    : grantId = '',
      reacceptOfficeId = officeId;

  final String grantId;
  final String? reacceptOfficeId;

  @override
  State<ConsentPage> createState() => _ConsentPageState();
}

class _ConsentPageState extends State<ConsentPage> {
  bool _loading = true;
  bool _loadFailed = false;
  ConsentGrant? _grant;
  ConsentText? _text;

  /// Variante "voltar a dar acesso": o escritório, como o servidor o diz.
  RequestableOffice? _office;

  bool get _reaccept => widget.reacceptOfficeId != null;

  /// Concessão já respondida, tal como o servidor a devolveu.
  ConsentGrant? _result;
  _Answer? _sending;
  String? _error;
  final _resultFocus = FocusNode(debugLabel: 'resultado');
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    _load();
  }

  @override
  void dispose() {
    _resultFocus.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    if (_reaccept) return _loadReaccept();
    final repo = ConsentScope.of(context);
    final connectivity = AppScope.of(context).connectivity;
    setState(() {
      _loading = true;
      _loadFailed = false;
    });
    try {
      final grants = await repo.myConsents();
      final grant = _find(grants);
      if (!mounted) return;
      if (grant == null) {
        _leave(ConsentCopy.requestUnavailable);
        return;
      }
      if (grant.status != GrantStatus.pendente) {
        _leave(ConsentCopy.alreadyAnswered(_answeredAt(grant)));
        return;
      }
      // O cliente responde ao texto da versão corrente; é essa versão que
      // fica registada ao aceitar.
      final version = await repo.currentVersion();
      final text = await repo.text(version);
      connectivity.reportReachable();
      if (!mounted) return;
      setState(() {
        _grant = grant;
        _text = text;
        _loading = false;
      });
    } on ConsentFailure catch (f) {
      if (f.kind == ConsentFailureKind.network) {
        connectivity.reportNetworkFailure();
      }
      if (mounted) {
        setState(() {
          _loading = false;
          _loadFailed = true;
        });
      }
    }
  }

  Future<void> _loadReaccept() async {
    final repo = ConsentScope.of(context);
    final services = AppScope.of(context);
    final connectivity = services.connectivity;
    final officeId = widget.reacceptOfficeId!;
    setState(() {
      _loading = true;
      _loadFailed = false;
    });
    try {
      final offices = await services.clientRequests.offices();
      final office = offices.where((o) => o.officeId == officeId).firstOrNull;
      if (!mounted) return;
      if (office == null || office.access != OfficeAccess.withdrawn) {
        // Já não há nada a dar de novo (outro aparelho, acesso já dado).
        context.go(AppRoutes.clientNewRequest);
        return;
      }
      final version = await repo.currentVersion();
      final text = await repo.text(version);
      connectivity.reportReachable();
      if (!mounted) return;
      setState(() {
        _office = office;
        _text = text;
        _loading = false;
      });
    } on Object catch (f) {
      if ((f is ConsentFailure && f.kind == ConsentFailureKind.network) ||
          (f is ClientRequestFailure &&
              f.kind == ClientRequestFailureKind.network)) {
        connectivity.reportNetworkFailure();
      } else if (f is! ConsentFailure && f is! ClientRequestFailure) {
        rethrow;
      }
      if (mounted) {
        setState(() {
          _loading = false;
          _loadFailed = true;
        });
      }
    }
  }

  void _backToNewRequest() => context.go(AppRoutes.clientNewRequest);

  /// "Dar acesso": só depois da resposta do servidor avisa o Novo pedido e
  /// volta a ele.
  Future<void> _reacceptNow() async {
    final office = _office;
    final text = _text;
    if (_sending != null || office == null || text == null) return;
    final services = AppScope.of(context);
    final repo = ConsentScope.of(context);
    setState(() {
      _sending = _Answer.accept;
      _error = null;
    });
    try {
      await repo.reaccept(officeId: office.officeId, version: text.version);
      services.connectivity.reportReachable();
      if (!mounted) return;
      services.clientRequestsHandoff.putReaccepted(office.officeId);
      context.go(AppRoutes.clientNewRequest);
    } on ConsentFailure catch (f) {
      if (f.kind == ConsentFailureKind.network) {
        services.connectivity.reportNetworkFailure();
      }
      if (!mounted) return;
      if (f.kind == ConsentFailureKind.stateChanged) {
        // O estado mudou: lê o que o servidor diz agora.
        setState(() => _sending = null);
        await _loadReaccept();
      } else {
        _fail(ConsentCopy.respondFailed);
      }
    }
  }

  ConsentGrant? _find(List<ConsentGrant> grants) {
    for (final g in grants) {
      if (g.id == widget.grantId) return g;
    }
    return null;
  }

  static DateTime _answeredAt(ConsentGrant g) =>
      g.acceptedAt ?? g.declinedAt ?? g.statusAt;

  /// Volta a "Com quem partilho" com um aviso (pedido inexistente ou já
  /// respondido). Não regista nada.
  void _leave(String notice) {
    AppScope.of(context).session.setNotice(notice);
    context.go(AppRoutes.clientSharing);
  }

  void _goHome() {
    final result = _result;
    if (result != null) {
      ConsentHandoff.answered(result.id);
      AppScope.of(context).session.setNotice(
        result.status == GrantStatus.ativa
            ? ConsentCopy.acceptedResult(result.officeName)
            : ConsentCopy.declinedResult(result.officeName),
      );
    }
    context.go(AppRoutes.clientSharing);
  }

  Future<void> _respond(_Answer answer) async {
    final grant = _grant;
    final text = _text;
    if (_sending != null || grant == null || text == null) return;
    final repo = ConsentScope.of(context);
    final connectivity = AppScope.of(context).connectivity;
    setState(() {
      _sending = answer;
      _error = null;
    });
    try {
      final updated = answer == _Answer.accept
          ? await repo.accept(grant, version: text.version)
          : await repo.decline(grant);
      connectivity.reportReachable();
      if (mounted) _confirmed(updated);
    } on ConsentFailure catch (f) {
      switch (f.kind) {
        case ConsentFailureKind.network:
          connectivity.reportNetworkFailure();
          _fail(ConsentCopy.respondUnconfirmed);
        case ConsentFailureKind.stateChanged || ConsentFailureKind.notFound:
          await _resync();
        case ConsentFailureKind.unknown:
          _fail(ConsentCopy.respondFailed);
      }
    }
  }

  void _fail(String message) {
    if (!mounted) return;
    setState(() {
      _sending = null;
      _error = message;
    });
  }

  /// O servidor recusou ou o pedido já mudou: mostra só o que o servidor
  /// diz agora (nunca o que se pediu).
  Future<void> _resync() async {
    final repo = ConsentScope.of(context);
    try {
      final current = _find(await repo.myConsents());
      if (!mounted) return;
      if (current == null) {
        _leave(ConsentCopy.requestUnavailable);
      } else if (current.status == GrantStatus.pendente) {
        _fail(ConsentCopy.respondFailed);
      } else if (current.status == GrantStatus.retirada) {
        _leave(ConsentCopy.alreadyAnswered(_answeredAt(current)));
      } else {
        _confirmed(current);
      }
    } on ConsentFailure catch (f) {
      _fail(
        f.kind == ConsentFailureKind.network
            ? ConsentCopy.respondUnconfirmed
            : ConsentCopy.respondFailed,
      );
    }
  }

  void _confirmed(ConsentGrant updated) {
    setState(() {
      _result = updated;
      _sending = null;
      _error = null;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _resultFocus.requestFocus();
    });
  }

  @override
  Widget build(BuildContext context) {
    final services = AppScope.of(context);
    final connectivity = services.connectivity;
    return ListenableBuilder(
      listenable: connectivity,
      builder: (context, _) {
        final online = connectivity.online;
        final showBar = _result == null && !_loadFailed;
        return PageFrame(
          tabLabel: _reaccept
              ? ConsentCopy.tabReaccept
              : ConsentCopy.tabRequest,
          maxWidth: AppSize.larguraLeitura,
          onSignOut: services.session.signOut,
          topAction: TextAction(
            label: _reaccept
                ? ConsentCopy.backToNewRequest
                : ConsentCopy.backToHome,
            icon: Icons.arrow_back,
            onPressed: _reaccept ? _backToNewRequest : _goHome,
          ),
          banner: OfflineBar(visible: !online),
          colophon: const SessionColophon(),
          bottom: showBar ? _actionBar(context, online) : null,
          child: Padding(
            padding: const EdgeInsets.only(top: PageFrame.contentTop),
            child: AnimatedSwitcher(
              duration: AppMotion.resolve(context, AppMotion.base),
              switchInCurve: AppMotion.entrar,
              layoutBuilder: (current, previous) => Stack(
                alignment: AlignmentDirectional.topStart,
                children: [...previous, ?current],
              ),
              child: _loading
                  ? const _ConsentSkeleton(key: ValueKey('skeleton'))
                  : (_loadFailed
                        ? KeyedSubtree(
                            key: const ValueKey('error'),
                            child: InlineNotice(
                              kind: NoticeKind.erro,
                              message: ConsentCopy.textFailed,
                              actionLabel: ConsentCopy.retry,
                              onAction: _load,
                            ),
                          )
                        : KeyedSubtree(
                            key: const ValueKey('content'),
                            child: _content(context),
                          )),
            ),
          ),
        );
      },
    );
  }

  Widget _reacceptContent(BuildContext context) {
    final bp = AppBreakpoints.fromContext(context);
    final office = _office!;
    final text = _text!;
    final lowHeight = AppBreakpoints.lowHeight(context);
    final mutedSmall = AppType.corpoPequeno.copyWith(
      color: AppColors.tintaMedia,
    );
    final withdrawnAt = office.withdrawnAt;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Focus(
          autofocus: bp != Breakpoint.compacto,
          child: Semantics(
            header: true,
            label: '${office.officeName} ${ConsentCopy.reacceptsAccess}',
            excludeSemantics: true,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(office.officeName, style: AppType.tituloPara(bp)),
                const SizedBox(height: AppSpace.s8),
                Text(
                  ConsentCopy.reacceptsAccess,
                  style: AppType.corpo.copyWith(color: AppColors.tintaMedia),
                ),
              ],
            ),
          ),
        ),
        if (withdrawnAt != null) ...[
          const SizedBox(height: AppSpace.s4),
          Text(ConsentCopy.withdrewOn(withdrawnAt), style: AppType.registo),
        ],
        const SizedBox(height: AppSpace.s32),
        RuledList(
          children: [
            const _SummaryRow(
              icon: Icons.visibility,
              text: ConsentCopy.summarySees,
            ),
            if (office.previousTypeNames.isNotEmpty)
              _SummaryRow(
                icon: Icons.history,
                text: ConsentCopy.summaryPrevious(office.previousTypeNames),
              ),
            const _SummaryRow(
              icon: Icons.visibility_off,
              text: ConsentCopy.summaryOthers,
            ),
            const _SummaryRow(
              icon: Icons.undo,
              text: ConsentCopy.summaryWithdraw,
            ),
          ],
        ),
        const SizedBox(height: AppSpace.s48),
        const SectionHeader(title: ConsentCopy.fullText),
        const SizedBox(height: AppSpace.s24),
        ConsentTextView(
          text: text,
          officeName: office.officeName,
          beforeVersion: lowHeight
              ? Text(ConsentCopy.recorded, style: mutedSmall)
              : null,
        ),
      ],
    );
  }

  Widget _content(BuildContext context) {
    if (_reaccept) return _reacceptContent(context);
    final bp = AppBreakpoints.fromContext(context);
    final grant = _grant!;
    final text = _text!;
    final result = _result;
    final lowHeight = AppBreakpoints.lowHeight(context);
    final mutedSmall = AppType.corpoPequeno.copyWith(
      color: AppColors.tintaMedia,
    );

    final title = Semantics(
      header: true,
      label: '${grant.officeName} ${ConsentCopy.requestsAccess}',
      excludeSemantics: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(grant.officeName, style: AppType.tituloPara(bp)),
          const SizedBox(height: AppSpace.s8),
          Text(
            ConsentCopy.requestsAccess,
            style: AppType.corpo.copyWith(color: AppColors.tintaMedia),
          ),
        ],
      ),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        // Foco inicial no título em médio/largo (anuncia quem pede).
        Focus(autofocus: bp != Breakpoint.compacto, child: title),
        const SizedBox(height: AppSpace.s4),
        Wrap(
          spacing: AppSpace.s12,
          runSpacing: AppSpace.s4,
          crossAxisAlignment: WrapCrossAlignment.end,
          children: [
            if (grant.mediatorName != null)
              Text(ConsentCopy.sentBy(grant.mediatorName!), style: mutedSmall),
            Text(
              ConsentCopy.requestedOn(grant.createdAt),
              style: AppType.registo,
            ),
          ],
        ),
        const SizedBox(height: AppSpace.s32),
        const RuledList(
          children: [
            _SummaryRow(icon: Icons.visibility, text: ConsentCopy.summarySees),
            _SummaryRow(
              icon: Icons.visibility_off,
              text: ConsentCopy.summaryOthers,
            ),
            _SummaryRow(icon: Icons.undo, text: ConsentCopy.summaryWithdraw),
          ],
        ),
        if (result != null) ...[
          const SizedBox(height: AppSpace.s32),
          Focus(
            focusNode: _resultFocus,
            child: _ResultBlock(grant: result, onSeeHome: _goHome),
          ),
        ],
        const SizedBox(height: AppSpace.s48),
        const SectionHeader(title: ConsentCopy.fullText),
        const SizedBox(height: AppSpace.s24),
        ConsentTextView(
          text: text,
          officeName: grant.officeName,
          // Altura baixa: a linha de apoio sai da barra e vem para aqui.
          beforeVersion: lowHeight && result == null
              ? Text(ConsentCopy.recorded, style: mutedSmall)
              : null,
        ),
      ],
    );
  }

  Widget _actionBar(BuildContext context, bool online) {
    final ready =
        !_loading && (_reaccept ? _office != null : _grant != null) && online;
    final lowHeight = AppBreakpoints.lowHeight(context);
    final helper = online ? ConsentCopy.recorded : ConsentCopy.offlineRespond;
    final helperStyle = AppType.corpoPequeno.copyWith(
      color: AppColors.tintaMedia,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (_error != null) ...[
          InlineNotice(kind: NoticeKind.erro, message: _error!),
          const SizedBox(height: AppSpace.s16),
        ],
        // Em altura baixa a linha de apoio passa para o fim do texto; a
        // razão de estar desativado continua sempre escrita.
        if (!lowHeight || !online) ...[
          Text(helper, style: helperStyle),
          const SizedBox(height: AppSpace.s12),
        ],
        // Lado a lado, mesma largura, nunca empilhados; nenhum é o "por
        // defeito" (Enter só ativa o botão com foco).
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: SecondaryButton(
                label: _reaccept ? ConsentCopy.cancel : ConsentCopy.decline,
                loadingLabel: ConsentCopy.registering,
                loading: !_reaccept && _sending == _Answer.decline,
                principal: true,
                expand: true,
                onPressed: _reaccept
                    ? (_sending == null ? _backToNewRequest : null)
                    : (ready && _sending == null
                          ? () => _respond(_Answer.decline)
                          : null),
              ),
            ),
            const SizedBox(width: AppSpace.s12),
            Expanded(
              child: PrimaryButton(
                label: _reaccept
                    ? (_error != null
                          ? ConsentCopy.retry
                          : ConsentCopy.giveAccess)
                    : ConsentCopy.accept,
                loadingLabel: ConsentCopy.registering,
                loading: _sending == _Answer.accept,
                principal: true,
                expand: true,
                onPressed: ready && _sending == null
                    ? (_reaccept
                          ? _reacceptNow
                          : () => _respond(_Answer.accept))
                    : null,
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _SummaryRow extends StatelessWidget {
  const _SummaryRow({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    return RuledRow(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ExcludeSemantics(
            child: Icon(icon, size: AppSize.icone, color: AppColors.tinta),
          ),
          const SizedBox(width: AppSpace.s12),
          Expanded(child: Text(text, style: AppType.corpo)),
        ],
      ),
    );
  }
}

/// Bloco de resultado, só com dados confirmados pelo servidor.
class _ResultBlock extends StatelessWidget {
  const _ResultBlock({required this.grant, required this.onSeeHome});

  final ConsentGrant grant;
  final VoidCallback onSeeHome;

  @override
  Widget build(BuildContext context) {
    final compact = AppBreakpoints.fromContext(context) == Breakpoint.compacto;
    final accepted = grant.status == GrantStatus.ativa;
    final at = grant.statusAt;
    return Semantics(
      container: true,
      liveRegion: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: StatusStamp(
              status: accepted ? StampStatus.ativo : StampStatus.recusado,
              semanticsDetail: accepted
                  ? 'desde ${AppDates.dateTime(at)}'
                  : 'a ${AppDates.dateTime(at)}',
            ),
          ),
          const SizedBox(height: AppSpace.s8),
          Text(
            accepted ? ConsentCopy.activeSince(at) : ConsentCopy.declinedOn(at),
            style: AppType.registo.copyWith(color: AppColors.tintaTenue),
          ),
          const SizedBox(height: AppSpace.s16),
          Text(
            accepted
                ? ConsentCopy.acceptedResult(grant.officeName)
                : ConsentCopy.declinedResult(grant.officeName),
            style: AppType.corpo,
          ),
          const SizedBox(height: AppSpace.s24),
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: PrimaryButton(
              label: ConsentCopy.seeHome,
              principal: true,
              expand: compact,
              onPressed: onSeeHome,
            ),
          ),
        ],
      ),
    );
  }
}

/// Skeleton com a forma do consentimento: título em 2 linhas, remetente, 3
/// linhas de resumo e 6 de texto. A barra de ações já está no sítio,
/// desativada.
class _ConsentSkeleton extends StatelessWidget {
  const _ConsentSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    const gap = SizedBox(height: AppSpace.s12);
    return SkeletonPulse(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          const SkeletonBlock(widthFactor: 0.6, height: AppSpace.s32),
          gap,
          const SkeletonBlock(widthFactor: 0.5, height: AppSpace.s24),
          const SizedBox(height: AppSpace.s16),
          const SkeletonBlock(widthFactor: 0.4, height: AppSpace.s16),
          const SizedBox(height: AppSpace.s32),
          RuledList(
            children: [
              for (final f in const [0.9, 0.8, 0.7])
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: AppSpace.s16),
                  child: SkeletonBlock(widthFactor: f, height: AppSpace.s24),
                ),
            ],
          ),
          const SizedBox(height: AppSpace.s48),
          const SkeletonBlock(widthFactor: 0.3, height: AppSpace.s16),
          const SizedBox(height: AppSpace.s24),
          for (final f in const [1.0, 0.9, 1.0, 0.8, 1.0, 0.6]) ...[
            SkeletonBlock(widthFactor: f, height: AppSpace.s24),
            gap,
          ],
        ],
      ),
    );
  }
}
