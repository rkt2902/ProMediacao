import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/app_scope.dart';
import '../../../app/routes.dart';
import '../../../core/design/tokens.dart';
import '../../../core/design/typography.dart';
import '../../../core/widgets/widgets.dart';
import '../../client_requests/presentation/client_requests_copy.dart';
import '../../notifications/presentation/client_frame.dart';
import '../../requests/application/new_request_choice_controller.dart';
import 'definition_row.dart';
import 'public_requests_copy.dart';

/// "Novo pedido": escolher o caminho (006a, ecrã 2). Dois caminhos com o
/// mesmo peso (nenhum é principal): pedir a escritórios com acesso (005a) ou
/// um pedido público. Sem nenhum escritório (nem retirado nem pendente) esta
/// página não existe: vai logo para o formulário do pedido público.
class NewRequestChoicePage extends StatefulWidget {
  const NewRequestChoicePage({super.key});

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
      if (mounted) context.go(AppRoutes.clientPublicRequestFormFor());
    });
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
        return ClientFrame(
          backLabel: PublicRequestsCopy.backToMyRequests,
          backTo: AppRoutes.client,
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
                Text(
                  PublicRequestsCopy.choiceIntro,
                  style: AppType.corpo.copyWith(color: AppColors.tintaMedia),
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
      case NewRequestChoice.choose:
        break;
    }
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
      onPressed: () =>
          context.go(AppRoutes.clientNewRequestFor(fromChoice: true)),
    );
    final public = _Path(
      title: PublicRequestsCopy.pathPublicTitle,
      who: PublicRequestsCopy.publicWho,
      what: PublicRequestsCopy.publicWhat,
      after: PublicRequestsCopy.publicAfter,
      button: PublicRequestsCopy.publicButton,
      onPressed: () =>
          context.go(AppRoutes.clientPublicRequestFormFor(fromChoice: true)),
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
        const SizedBox(height: AppSpace.s32),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: AppSize.larguraLeitura),
            child: Text(
              PublicRequestsCopy.choiceNote,
              style: AppType.corpoPequeno.copyWith(color: AppColors.tintaMedia),
            ),
          ),
        ),
      ],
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
