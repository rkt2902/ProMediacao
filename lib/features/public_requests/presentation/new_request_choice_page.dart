import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/app_scope.dart';
import '../../../app/routes.dart';
import '../../../core/design/tokens.dart';
import '../../../core/design/typography.dart';
import '../../../core/widgets/widgets.dart';
import '../../client_requests/presentation/client_requests_copy.dart';
import '../../insurances/presentation/insurances_copy.dart';
import '../../notifications/presentation/client_frame.dart';
import '../../requests/application/new_request_choice_controller.dart';
import 'definition_row.dart';
import 'public_requests_copy.dart';

/// "Novo pedido": escolher o caminho (006a, ecrã 2). Dois caminhos com o
/// mesmo peso (nenhum é principal): pedir a escritórios com acesso (005a) ou
/// um pedido público. Sem nenhum escritório (nem retirado nem pendente) esta
/// página não existe: vai logo para o formulário do pedido público.
///
/// 008 (ecrã 6, 5.1 e 5.2): com [typeCode] (a partir de um seguro) o tipo
/// vem já escolhido, a frase neutra fica antes dos caminhos e o regresso é o
/// seguro ([insuranceId], rótulo = tipo). Tipo sem pedido público: só o
/// caminho dos escritórios; sem nenhum escritório, o estado "Para {tipo},
/// precisa de dar acesso a um escritório primeiro."
class NewRequestChoicePage extends StatefulWidget {
  const NewRequestChoicePage({super.key, this.typeCode, this.insuranceId});

  /// 008: `?tipo=` (só pré-escolhe).
  final String? typeCode;

  /// 008: `?seguro=` (o regresso).
  final String? insuranceId;

  @override
  State<NewRequestChoicePage> createState() => _NewRequestChoicePageState();
}

class _NewRequestChoicePageState extends State<NewRequestChoicePage> {
  NewRequestChoiceController? _c;
  bool _redirected = false;

  NewRequestChoiceController get c => _c!;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_c != null) return;
    final s = AppScope.of(context);
    final controller = NewRequestChoiceController(
      s.clientRequests,
      s.connectivity,
      typeCode: widget.typeCode,
      insurances: widget.typeCode == null ? null : s.insurancesRepository,
    );
    _c = controller;
    controller
      ..addListener(_maybeRedirect)
      ..start();
  }

  void _maybeRedirect() {
    if (_redirected || !mounted || c.state != NewRequestChoice.publicOnly) {
      return;
    }
    _redirected = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        context.go(
          AppRoutes.clientPublicRequestFormFor(
            typeCode: c.type?.code,
            insuranceId: c.type == null ? null : widget.insuranceId,
          ),
        );
      }
    });
  }

  /// 008: regresso ao seguro de onde se partiu (rótulo = tipo).
  String get _backLabel {
    final id = widget.insuranceId;
    if (widget.typeCode == null || id == null) {
      return PublicRequestsCopy.backToMyRequests;
    }
    return c.type?.label ??
        AppScope.of(context).insurances.byId(id)?.typeName ??
        InsurancesCopy.backToInsurances;
  }

  String get _backTo {
    final id = widget.insuranceId;
    return widget.typeCode != null && id != null
        ? AppRoutes.clientInsurance(id)
        : AppRoutes.client;
  }

  @override
  void dispose() {
    _c?.removeListener(_maybeRedirect);
    _c?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final bp = AppBreakpoints.fromContext(context);
    return ListenableBuilder(
      listenable: c,
      builder: (context, _) {
        final wide = bp == Breakpoint.largo;
        final type = c.type;
        return ClientFrame(
          backLabel: _backLabel,
          backTo: _backTo,
          maxWidth: wide ? AppSize.larguraLista : AppSize.larguraLeitura,
          child: Padding(
            padding: const EdgeInsets.only(top: PageFrame.contentTop),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                Focus(
                  autofocus: bp != Breakpoint.compacto,
                  child: Semantics(
                    header: true,
                    child: Text(
                      PublicRequestsCopy.choiceTitle,
                      style: AppType.tituloPara(bp),
                    ),
                  ),
                ),
                const SizedBox(height: AppSpace.s8),
                if (type == null)
                  Text(
                    PublicRequestsCopy.choiceIntro,
                    style: AppType.corpo.copyWith(color: AppColors.tintaMedia),
                  )
                else
                  _TypeIntro(
                    typeName: type.label,
                    neutral: switch (c.state) {
                      NewRequestChoice.choose => InsurancesCopy.neutralBoth,
                      NewRequestChoice.accessOnly =>
                        InsurancesCopy.neutralAccess,
                      _ => null,
                    },
                  ),
                const SizedBox(height: AppSpace.s48),
                _body(wide),
                const SizedBox(height: AppSpace.s48),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _body(bool wide) {
    switch (c.state) {
      case NewRequestChoice.error:
        return InlineNotice(
          kind: NoticeKind.erro,
          message: NewClientRequestCopy.officesError,
          actionLabel: PublicRequestsCopy.retry,
          onAction: c.load,
        );
      case NewRequestChoice.loading || NewRequestChoice.publicOnly:
        return wide
            ? const Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: SkeletonRows(count: 3)),
                  SizedBox(width: AppSpace.s48),
                  Expanded(child: SkeletonRows(count: 3)),
                ],
              )
            : const Column(
                children: [
                  SkeletonRows(count: 3),
                  SizedBox(height: AppSpace.s48),
                  SkeletonRows(count: 3),
                ],
              );
      case NewRequestChoice.noOffice:
        return _NoOffice(
          typeName: c.type?.label ?? '',
          publicTypes: c.publicTypeNames,
          onBack: () => context.go(_backTo),
        );
      case NewRequestChoice.choose || NewRequestChoice.accessOnly:
        break;
    }
    final type = c.type;
    final insuranceId = type == null ? null : widget.insuranceId;
    final names = c.activeOfficeNames;
    final access = _Path(
      title: PublicRequestsCopy.pathAccessTitle,
      who: names.isEmpty
          ? PublicRequestsCopy.noActiveOffice
          : ClientRequestsCopy.joinNames(names),
      what: PublicRequestsCopy.accessWhat,
      after: PublicRequestsCopy.accessAfter,
      button: names.isEmpty
          ? PublicRequestsCopy.accessButtonNone
          : PublicRequestsCopy.accessButton,
      onPressed: () => context.go(
        AppRoutes.clientNewRequestFor(
          fromChoice: true,
          typeCode: type?.code,
          insuranceId: insuranceId,
        ),
      ),
    );
    if (c.state == NewRequestChoice.accessOnly) {
      // 008: tipo sem pedido público (`pedir-so-escritorio-*`).
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: ConstrainedBox(
              constraints: const BoxConstraints(
                maxWidth: AppSize.larguraLeitura,
              ),
              child: access,
            ),
          ),
          const SizedBox(height: AppSpace.s32),
          Text(
            InsurancesCopy.publicOnlyFor(c.publicTypeNames),
            style: AppType.corpoPequeno.copyWith(color: AppColors.tintaMedia),
          ),
        ],
      );
    }
    final public = _Path(
      title: PublicRequestsCopy.pathPublicTitle,
      who: PublicRequestsCopy.publicWho,
      what: PublicRequestsCopy.publicWhat,
      after: PublicRequestsCopy.publicAfter,
      button: PublicRequestsCopy.publicButton,
      onPressed: () => context.go(
        AppRoutes.clientPublicRequestFormFor(
          fromChoice: true,
          typeCode: type?.code,
          insuranceId: insuranceId,
        ),
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (wide)
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: access),
              const SizedBox(width: AppSpace.s48),
              Expanded(child: public),
            ],
          )
        else ...[
          access,
          const SizedBox(height: AppSpace.s48),
          public,
        ],
        // 008: a escolha a partir de um seguro não repete a nota (a frase
        // neutra já está por cima).
        if (type == null) ...[
          const SizedBox(height: AppSpace.s32),
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: ConstrainedBox(
              constraints: const BoxConstraints(
                maxWidth: AppSize.larguraLeitura,
              ),
              child: Text(
                PublicRequestsCopy.choiceNote,
                style: AppType.corpoPequeno.copyWith(
                  color: AppColors.tintaMedia,
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }
}

/// 008: "Automóvel  tipo do seu seguro, já escolhido" e a frase neutra (5.2),
/// que só diz os caminhos que existem para o tipo.
class _TypeIntro extends StatelessWidget {
  const _TypeIntro({required this.typeName, this.neutral});

  final String typeName;

  /// Nula quando não há escolha a fazer (sem escritório).
  final String? neutral;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Wrap(
          spacing: AppSpace.s16,
          crossAxisAlignment: WrapCrossAlignment.end,
          children: [
            Text(typeName, style: AppType.corpoForte),
            Text(
              InsurancesCopy.typeChosen,
              style: AppType.corpoPequeno.copyWith(color: AppColors.tintaMedia),
            ),
          ],
        ),
        if (neutral != null) ...[
          const SizedBox(height: AppSpace.s16),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: AppSize.larguraLeitura),
            child: Text(
              neutral!,
              style: AppType.corpo.copyWith(color: AppColors.tintaMedia),
            ),
          ),
        ],
      ],
    );
  }
}

/// 008 (`pedir-sem-escritorio-*`): tipo sem pedido público e nenhum
/// escritório. Estado vazio no papel, sem a frase neutra.
class _NoOffice extends StatelessWidget {
  const _NoOffice({
    required this.typeName,
    required this.publicTypes,
    required this.onBack,
  });

  final String typeName;
  final List<String> publicTypes;
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    final compact = AppBreakpoints.fromContext(context) == Breakpoint.compacto;
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: AppSize.larguraLeitura),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          const AppRule(),
          const SizedBox(height: AppSpace.s32),
          Text(
            InsurancesCopy.noOfficeTitle(typeName),
            style: AppType.corpoForte,
          ),
          const SizedBox(height: AppSpace.s8),
          Text(
            InsurancesCopy.noOfficeBody(publicTypes),
            style: AppType.corpo.copyWith(color: AppColors.tintaMedia),
          ),
          const SizedBox(height: AppSpace.s32),
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: SecondaryButton(
              label: InsurancesCopy.backToInsurance,
              expand: compact,
              onPressed: onBack,
            ),
          ),
        ],
      ),
    );
  }
}

/// Um caminho: título com régua de secção, "Quem vê / O que vê / Depois" e
/// um botão de contorno com seta (os dois iguais).
class _Path extends StatelessWidget {
  const _Path({
    required this.title,
    required this.who,
    required this.what,
    required this.after,
    required this.button,
    required this.onPressed,
  });

  final String title;
  final String who;
  final String what;
  final String after;
  final String button;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        SectionHeader(title: title),
        const SizedBox(height: AppSpace.s16),
        RuledList(
          children: [
            DefinitionRow(label: PublicRequestsCopy.whoSees, text: who),
            DefinitionRow(label: PublicRequestsCopy.whatSees, text: what),
            DefinitionRow(label: PublicRequestsCopy.afterwards, text: after),
          ],
        ),
        const SizedBox(height: AppSpace.s24),
        SecondaryButton(
          label: button,
          icon: Icons.arrow_forward,
          principal: true,
          expand: true,
          onPressed: onPressed,
        ),
      ],
    );
  }
}
