import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/app_scope.dart';
import '../../../app/routes.dart';
import '../../../core/design/motion.dart';
import '../../../core/design/tokens.dart';
import '../../../core/design/typography.dart';
import '../../../core/widgets/widgets.dart';
import '../../client_requests/presentation/client_new_request_sections.dart';
import '../../insurances/presentation/insurances_copy.dart';
import '../../notifications/presentation/client_frame.dart';
import '../../requests/application/public_request_form_controller.dart';
import 'public_request_fields.dart';
import 'public_requests_copy.dart';
import 'see_group.dart';

/// Formulário do pedido público (006a, ecrã 3): o tipo de seguro e 11
/// perguntas de escolha, sem texto livre. As respostas ficam no rascunho a
/// cada escolha. A barra fixa mostra o progresso e "Ver o resumo"; com
/// respostas em falta o botão não fica desativado: mostra os erros no sítio
/// e desce até à primeira.
class PublicRequestFormPage extends StatefulWidget {
  const PublicRequestFormPage({
    super.key,
    this.typeCode,
    this.fromChoice = false,
    this.insuranceId,
  });

  /// 008: o seguro de onde se partiu (`?seguro=`): o regresso volta à
  /// escolha com o tipo e o seguro (ou ao seguro). Fixa-se no primeiro
  /// build.
  final String? insuranceId;

  /// `?tipo=`: tipo já escolhido ("Fazer novo pedido público").
  final String? typeCode;

  /// `?via=escolha`: o regresso é a escolha do caminho. Fixa-se no primeiro
  /// build.
  final bool fromChoice;

  @override
  State<PublicRequestFormPage> createState() => _PublicRequestFormPageState();
}

class _PublicRequestFormPageState extends State<PublicRequestFormPage> {
  PublicRequestFormController? _c;
  late bool _fromChoice = widget.fromChoice;
  late final String? _typeCode = widget.typeCode;
  late final String? _insuranceId = widget.insuranceId;
  final _fieldKeys = <String, GlobalKey>{};

  PublicRequestFormController get c => _c!;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_c != null) return;
    final s = AppScope.of(context);
    _c = PublicRequestFormController(
      s.publicRequests,
      s.clientRequests,
      s.publicRequestDrafts,
      s.connectivity,
      initialTypeCode: widget.typeCode,
    )..start();
  }

  @override
  void didUpdateWidget(PublicRequestFormPage old) {
    super.didUpdateWidget(old);
    if (widget.fromChoice) _fromChoice = true;
  }

  @override
  void dispose() {
    _c?.dispose();
    super.dispose();
  }

  GlobalKey _keyFor(String typeCode, String field) =>
      _fieldKeys.putIfAbsent('$typeCode.$field', GlobalKey.new);

  void _view() {
    if (c.submit()) {
      final preview = AppRoutes.clientPublicRequestPreviewFor(
        fromChoice: _fromChoice,
      );
      final id = _insuranceId;
      // 008: leva `?seguro=` à pré-visualização (regresso ao seguro).
      context.go(
        id == null
            ? preview
            : '$preview${preview.contains('?') ? '&' : '?'}'
                  '${AppRoutes.insuranceParam}=${Uri.encodeQueryComponent(id)}',
      );
      return;
    }
    final first = c.firstMissing;
    final code = c.typeCode;
    if (first == null || code == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final ctx = _fieldKeys['$code.${first.key}']?.currentContext;
      if (ctx == null || !ctx.mounted) return;
      Scrollable.ensureVisible(
        ctx,
        alignment: 0.1,
        duration: AppMotion.resolve(context, AppMotion.lento),
        curve: AppMotion.mudar,
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final services = AppScope.of(context);
    final bp = AppBreakpoints.fromContext(context);
    return ListenableBuilder(
      listenable: Listenable.merge([c, services.connectivity]),
      builder: (context, _) => ClientFrame(
        backLabel: _fromChoice
            ? PublicRequestsCopy.backToChoice
            : _insuranceId != null
            // 008: veio de um seguro sem passar pela escolha (sem
            // escritórios): o regresso é o seguro, com o tipo por rótulo.
            ? (services.insurances.byId(_insuranceId)?.typeName ??
                  InsurancesCopy.backToInsurances)
            : PublicRequestsCopy.backToMyRequests,
        backTo: AppRoutes.clientPublicRequestFormBack(
          fromChoice: _fromChoice,
          typeCode: _typeCode,
          insuranceId: _insuranceId,
        ),
        offlineMessage: PublicRequestsCopy.offlineFormBar,
        maxWidth: bp == Breakpoint.largo
            ? AppSize.larguraLista
            : AppSize.larguraLeitura,
        bottom: _bar(context),
        child: Padding(
          padding: const EdgeInsets.only(top: PageFrame.contentTop),
          child: _content(context, bp),
        ),
      ),
    );
  }

  Widget _content(BuildContext context, Breakpoint bp) {
    final wide = bp == Breakpoint.largo;
    final head = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Focus(
          autofocus: bp != Breakpoint.compacto,
          child: Semantics(
            header: true,
            child: Text(
              PublicRequestsCopy.formTitle,
              style: AppType.tituloPara(bp),
            ),
          ),
        ),
        const SizedBox(height: AppSpace.s8),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: AppSize.larguraLeitura),
            child: Text(
              c.hasOffices == false
                  ? PublicRequestsCopy.formIntroNoOffices
                  : PublicRequestsCopy.formIntro,
              style: AppType.corpo.copyWith(color: AppColors.tintaMedia),
            ),
          ),
        ),
        if (!wide) ...[
          const SizedBox(height: AppSpace.s16),
          NeverSeeLine(text: PublicRequestsCopy.formNeverLine(c.typeCode)),
        ],
        if (c.limitReached) ...[
          const SizedBox(height: AppSpace.s24),
          InlineNotice(
            kind: NoticeKind.aviso,
            message: PublicRequestsCopy.limitTitle(c.retryAt),
            detail: PublicRequestsCopy.limitDetail,
          ),
        ],
      ],
    );

    final form = _form(context);
    final Widget body = wide
        ? Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(width: AppSize.larguraFormulario, child: form),
              const SizedBox(width: AppSpace.s48),
              const Expanded(child: _SidePanel()),
            ],
          )
        : form;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        head,
        const SizedBox(height: AppSpace.s48),
        body,
        const SizedBox(height: AppSpace.s48),
      ],
    );
  }

  Widget _form(BuildContext context) {
    final Widget typeBody;
    switch (c.catalogLoad) {
      case RequestsLoad.loading:
        typeBody = const SkeletonRows(count: 2);
      case RequestsLoad.error:
        typeBody = InlineNotice(
          kind: NoticeKind.erro,
          message: PublicRequestsCopy.loadError,
          actionLabel: PublicRequestsCopy.retry,
          onAction: c.retry,
        );
      case RequestsLoad.ready:
        typeBody = _typeChoice();
    }
    final type = c.type;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        NewRequestSection(
          number: 1,
          title: PublicRequestsCopy.sectionType,
          hint: PublicRequestsCopy.typeHint,
          child: typeBody,
        ),
        if (c.catalogLoad == RequestsLoad.ready)
          AnimatedSwitcher(
            duration: AppMotion.resolve(context, AppMotion.base),
            switchInCurve: AppMotion.entrar,
            switchOutCurve: AppMotion.sair,
            layoutBuilder: (current, previous) => Stack(
              alignment: Alignment.topCenter,
              children: [
                for (final p in previous)
                  Positioned(top: 0, left: 0, right: 0, child: p),
                ?current,
              ],
            ),
            child: KeyedSubtree(
              key: ValueKey(type?.code ?? 'sem-tipo'),
              child: type == null
                  ? Padding(
                      padding: const EdgeInsets.only(top: AppSpace.s48),
                      child: DashedBox(
                        child: Text(
                          PublicRequestsCopy.noTypeBox,
                          style: AppType.corpo.copyWith(
                            color: AppColors.tintaMedia,
                          ),
                        ),
                      ),
                    )
                  : _sections(type.code),
            ),
          ),
      ],
    );
  }

  Widget _typeChoice() {
    final selected = c.typeCode;
    final withOffices = c.hasOffices;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Semantics(
          container: true,
          label: '${PublicRequestsCopy.sectionType}, obrigatória',
          child: RuledList(
            children: [
              for (final t in c.types)
                CheckRow(
                  radio: true,
                  label: t.name,
                  checked: t.code == selected,
                  onChanged: (_) => c.chooseType(t.code),
                ),
            ],
          ),
        ),
        const SizedBox(height: AppSpace.s16),
        if (withOffices == true) ...[
          Text(
            PublicRequestsCopy.otherTypesWithOffices,
            style: AppType.corpoPequeno.copyWith(color: AppColors.tintaMedia),
          ),
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: TextAction(
              label: PublicRequestsCopy.askOffice,
              icon: Icons.arrow_forward,
              onPressed: () => context.go(
                AppRoutes.clientNewRequestFor(fromChoice: _fromChoice),
              ),
            ),
          ),
        ] else if (withOffices == false)
          Text(
            PublicRequestsCopy.otherTypesNoOffices,
            style: AppType.corpoPequeno.copyWith(color: AppColors.tintaMedia),
          ),
      ],
    );
  }

  Widget _sections(String typeCode) {
    final sections = c.sections;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var i = 0; i < sections.length; i++) ...[
          const SizedBox(height: AppSpace.s48),
          NewRequestSection(
            number: i + 2,
            title: PublicRequestsCopy.sectionTitle(sections[i].section),
            hint: sections[i].section == PublicFormSection.capitals
                ? PublicRequestsCopy.capitalsHint
                : null,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                for (var j = 0; j < sections[i].fields.length; j++) ...[
                  if (j > 0) const SizedBox(height: AppSpace.s24),
                  KeyedSubtree(
                    key: _keyFor(typeCode, sections[i].fields[j].key),
                    child: AnimatedSize(
                      duration: AppMotion.resolve(context, AppMotion.base),
                      curve: AppMotion.mudar,
                      alignment: Alignment.topCenter,
                      child: PublicFieldView(
                        controller: c,
                        typeCode: typeCode,
                        field: sections[i].fields[j],
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ],
    );
  }

  // ---- Barra fixa -----------------------------------------------------------

  Widget _bar(BuildContext context) {
    final compact = AppBreakpoints.fromContext(context) == Breakpoint.compacto;
    final type = c.type;
    final title = type == null
        ? PublicRequestsCopy.barNoType
        : PublicRequestsCopy.barSummary(
            type.name,
            c.answeredCount,
            c.questionCount,
          );
    final missing = c.showErrors ? c.missing : const [];
    final String? second = missing.isNotEmpty
        ? PublicRequestsCopy.barMissing([
            for (final f in missing)
              PublicRequestsCopy.formLabel(type!.code, f).replaceAll('?', ''),
          ])
        : (type == null ? null : PublicRequestsCopy.barPrivacy);
    final reason = switch (c.block) {
      PublicFormBlock.noType => PublicRequestsCopy.blockNoType,
      PublicFormBlock.offline => PublicRequestsCopy.blockOffline,
      PublicFormBlock.limit => PublicRequestsCopy.blockLimit,
      _ => null,
    };

    final summary = Semantics(
      container: true,
      child: AnimatedSwitcher(
        duration: AppMotion.resolve(context, AppMotion.base),
        switchInCurve: AppMotion.mudar,
        switchOutCurve: AppMotion.mudar,
        layoutBuilder: (current, previous) => Stack(
          alignment: AlignmentDirectional.centerStart,
          children: [...previous, ?current],
        ),
        child: Semantics(
          key: ValueKey('$title|$second'),
          liveRegion: true,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(title, style: AppType.corpoForte),
              if (second != null)
                Text(
                  second,
                  style: AppType.corpoPequeno.copyWith(
                    color: missing.isNotEmpty
                        ? AppColors.erro
                        : AppColors.tintaMedia,
                  ),
                ),
            ],
          ),
        ),
      ),
    );

    final button = PrimaryButton(
      label: PublicRequestsCopy.viewSummary,
      icon: Icons.arrow_forward,
      principal: compact,
      expand: compact,
      reasonAlignEnd: !compact,
      disabledReason: reason,
      onPressed: c.block == null ? _view : null,
    );
    if (compact) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          summary,
          const SizedBox(height: AppSpace.s12),
          button,
        ],
      );
    }
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(child: summary),
        const SizedBox(width: AppSpace.s24),
        button,
      ],
    );
  }
}

/// Coluna da direita (largo): "O que os escritórios veem" com "Veem" e
/// "Nunca veem".
class _SidePanel extends StatelessWidget {
  const _SidePanel();

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        const SectionHeader(title: PublicRequestsCopy.sideTitle),
        const SizedBox(height: AppSpace.s24),
        const SeeGroup(
          icon: Icons.visibility,
          title: PublicRequestsCopy.sideSees,
          lines: PublicRequestsCopy.sideSeesLines,
        ),
        const SizedBox(height: AppSpace.s32),
        const SeeGroup(
          icon: Icons.visibility_off,
          title: PublicRequestsCopy.sideNever,
          lines: PublicRequestsCopy.sideNeverLines,
        ),
      ],
    );
  }
}
