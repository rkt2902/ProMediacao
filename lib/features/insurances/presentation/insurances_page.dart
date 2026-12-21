import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/app_scope.dart';
import '../../../app/routes.dart';
import '../../../core/design/motion.dart';
import '../../../core/design/tokens.dart';
import '../../../core/design/typography.dart';
import '../../../core/widgets/widgets.dart';
import '../../notifications/presentation/client_frame.dart';
import '../application/insurances_controller.dart';
import '../domain/insurance_models.dart';
import 'insurance_row.dart';
import 'insurances_copy.dart';

/// "Os meus seguros" (`/cliente/seguros`, 03-design ecrã 2): "livro de
/// renovações", uma lista com réguas agrupada pela janela em que chegam os
/// avisos (60 dias, mais tarde, data a atualizar).
///
/// [overlay] é a folha lateral do detalhe ou do formulário em médio e largo
/// (as rotas `/cliente/seguros/:id` e `/novo` desenham a lista por baixo, com
/// o véu, e a folha por cima). Com folha aberta esta página não lê os avisos
/// da lista (são para quem fica à vista depois).
class InsurancesPage extends StatefulWidget {
  const InsurancesPage({super.key, this.overlay});

  final Widget? overlay;

  @override
  State<InsurancesPage> createState() => _InsurancesPageState();
}

class _InsurancesPageState extends State<InsurancesPage> {
  InsurancesController? _list;
  InsurancesNotice? _notice;
  final _toast = StatusToastController();
  final _savedKey = GlobalKey();
  String? _savedId;
  bool _scrolled = false;

  bool get _hasOverlay => widget.overlay != null;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_list != null) return;
    final list = AppScope.of(context).insurances;
    _list = list;
    if (!_hasOverlay) _take(list.takeNotice(), initial: true);
    // A lista fica por baixo do detalhe e do formulário (rotas filhas): os
    // avisos que eles deixam ("já não existe", guardado, apagado) chegam por
    // aqui.
    list.addListener(_onList);
    list.ensureLoaded();
  }

  void _onList() {
    if (_hasOverlay || !mounted) return;
    _take(_list?.takeNotice());
  }

  void _take(InsurancesNotice? n, {bool initial = false}) {
    if (n == null) return;
    void apply() {
      _notice = n;
      if (n.kind == InsurancesNoticeKind.saved) {
        _savedId = n.id;
        _scrolled = false;
      }
      if (n.kind == InsurancesNoticeKind.deleted) {
        _toast.show(
          StatusToastMessage(message: InsurancesCopy.deleted(n.typeName ?? '')),
        );
      }
    }

    if (initial) {
      apply();
    } else {
      setState(apply);
    }
  }

  @override
  void dispose() {
    _list?.removeListener(_onList);
    _toast.dispose();
    super.dispose();
  }

  /// No telemóvel o formulário é uma rota por cima desta: o aviso "guardado"
  /// chega com a lista ainda fora de vista (por desenhar). Só se leva a linha
  /// à vista com esta rota à frente e a linha já desenhada; senão tenta-se
  /// no build seguinte (`ModalRoute.of` reconstrói quando a rota volta à
  /// frente).
  void _bringSavedIntoView() {
    if (_scrolled || _savedId == null) return;
    if (!(ModalRoute.of(context)?.isCurrent ?? true)) return;
    _scrolled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final ctx = _savedKey.currentContext;
      final box = ctx?.findRenderObject();
      if (ctx == null || box is! RenderBox || !box.hasSize) {
        // Ainda por desenhar (p. ex. a lista a entrar): tenta no próximo
        // build, se a lista ainda tiver a linha.
        _scrolled = false;
        return;
      }
      Scrollable.ensureVisible(
        ctx,
        alignment: 0.3,
        duration: AppMotion.resolve(context, AppMotion.lento),
        curve: AppMotion.mudar,
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final services = AppScope.of(context);
    final c = services.insurances;
    final bp = AppBreakpoints.fromContext(context);
    final page = ListenableBuilder(
      listenable: Listenable.merge([c, services.connectivity]),
      builder: (context, _) {
        final online = services.connectivity.online;
        return ClientFrame(
          backLabel: InsurancesCopy.backToRequests,
          backTo: AppRoutes.client,
          // Lista já lida e sem ligação (ou releitura falhada): "como
          // estavam às 10:32".
          offlineMessage: (c.stale || !online) && c.syncedAt != null
              ? InsurancesCopy.offlineBar(c.syncedAt)
              : null,
          child: Padding(
            padding: const EdgeInsets.only(top: PageFrame.contentTop),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                _head(context, c, bp),
                if (_notice?.kind == InsurancesNoticeKind.gone) ...[
                  const SizedBox(height: AppSpace.s24),
                  const InlineNotice(message: InsurancesCopy.gone),
                ],
                const SizedBox(height: AppSpace.s48),
                ..._body(context, c, online, bp == Breakpoint.compacto),
                const SizedBox(height: AppSpace.s48),
              ],
            ),
          ),
        );
      },
    );
    return Stack(
      children: [
        Positioned.fill(
          child: ExcludeFocus(
            excluding: _hasOverlay,
            child: StatusToastHost(controller: _toast, child: page),
          ),
        ),
        ?widget.overlay,
      ],
    );
  }

  Widget _head(BuildContext context, InsurancesController c, Breakpoint bp) {
    final compact = bp == Breakpoint.compacto;
    final showAdd = !c.isError && !c.isEmpty && !c.isLoading;
    final reason = !c.canChange
        ? InsurancesCopy.offlineAdd
        : c.limitReached
        ? InsurancesCopy.limit
        : null;
    final add = PrimaryButton(
      label: InsurancesCopy.add,
      expand: compact,
      principal: compact,
      // Fora do compacto a razão vai numa linha própria por baixo da cabeça
      // (o botão fica à largura própria e não esmaga o título).
      disabledReason: reason,
      showReason: compact,
      onPressed: reason != null
          ? null
          : () => context.go(AppRoutes.clientNewInsurance),
    );
    final texts = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Semantics(
          header: true,
          child: Text(InsurancesCopy.title, style: AppType.tituloPara(bp)),
        ),
        const SizedBox(height: AppSpace.s8),
        Text(
          InsurancesCopy.intro,
          style: AppType.corpo.copyWith(color: AppColors.tintaMedia),
        ),
      ],
    );
    if (!showAdd) return texts;
    if (compact) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          texts,
          const SizedBox(height: AppSpace.s24),
          add,
        ],
      );
    }
    final row = Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Expanded(child: texts),
        const SizedBox(width: AppSpace.s24),
        add,
      ],
    );
    if (reason == null) return row;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        row,
        const SizedBox(height: AppSpace.s12),
        ExcludeSemantics(
          child: Text(
            reason,
            style: AppType.corpoPequeno.copyWith(color: AppColors.tintaMedia),
          ),
        ),
      ],
    );
  }

  List<Widget> _body(
    BuildContext context,
    InsurancesController c,
    bool online,
    bool compact,
  ) {
    if (c.isLoading) return const [SkeletonRows(count: 3)];
    if (c.isError) {
      return [
        InlineNotice(
          kind: NoticeKind.erro,
          message: InsurancesCopy.readError,
          actionLabel: InsurancesCopy.retry,
          onAction: c.refresh,
        ),
      ];
    }
    if (c.isEmpty) {
      final reason = c.canChange ? null : InsurancesCopy.offlineAdd;
      return [
        Text(InsurancesCopy.emptyTitle, style: AppType.corpoForte),
        const SizedBox(height: AppSpace.s8),
        Text(
          InsurancesCopy.emptyBody,
          style: AppType.corpo.copyWith(color: AppColors.tintaMedia),
        ),
        const SizedBox(height: AppSpace.s24),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: PrimaryButton(
            label: InsurancesCopy.add,
            expand: compact,
            principal: compact,
            disabledReason: reason,
            onPressed: reason != null
                ? null
                : () => context.go(AppRoutes.clientNewInsurance),
          ),
        ),
      ];
    }
    _bringSavedIntoView();
    final groups = [
      (InsurancesCopy.groupSoon, c.soon, false),
      (InsurancesCopy.groupLater, c.later, false),
      (InsurancesCopy.groupToUpdate, c.toUpdate, true),
    ];
    final shown = [
      for (final g in groups)
        if (g.$2.isNotEmpty) g,
    ];
    return [
      for (var n = 0; n < shown.length; n++) ...[
        if (n > 0) const SizedBox(height: AppSpace.s32),
        _group(context, shown[n].$1, shown[n].$2, shown[n].$3),
      ],
      const SizedBox(height: AppSpace.s32),
      Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const ExcludeSemantics(
            child: Icon(
              Icons.info_outline,
              size: AppSize.iconePequeno,
              color: AppColors.tintaMedia,
            ),
          ),
          const SizedBox(width: AppSpace.s8),
          Expanded(
            child: Text(
              InsurancesCopy.listNote,
              style: AppType.corpoPequeno.copyWith(color: AppColors.tintaMedia),
            ),
          ),
        ],
      ),
    ];
  }

  Widget _group(
    BuildContext context,
    String title,
    List<ClientInsurance> items,
    bool help,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: AppSpace.s12),
          child: Wrap(
            spacing: AppSpace.s12,
            crossAxisAlignment: WrapCrossAlignment.end,
            children: [
              Semantics(
                header: true,
                child: Text(
                  title,
                  style: AppType.rotulo.copyWith(color: AppColors.tintaMedia),
                ),
              ),
              Text(
                '${items.length}',
                style: AppType.registo.copyWith(color: AppColors.tintaMedia),
              ),
            ],
          ),
        ),
        const AppRule(),
        if (help)
          Padding(
            padding: const EdgeInsets.only(top: AppSpace.s12),
            child: Text(
              InsurancesCopy.toUpdateHelp,
              style: AppType.corpoPequeno.copyWith(color: AppColors.tintaMedia),
            ),
          ),
        RuledList(
          topRule: false,
          children: [
            for (final i in items)
              KeyedSubtree(
                key: i.id == _savedId ? _savedKey : ValueKey('seguro-${i.id}'),
                child: InsuranceRow(
                  insurance: i,
                  highlight: i.id == _savedId,
                  onTap: () => context.go(AppRoutes.clientInsurance(i.id)),
                ),
              ),
          ],
        ),
      ],
    );
  }
}
