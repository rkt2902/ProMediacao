import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/app_scope.dart';
import '../../../app/routes.dart';
import '../../../core/design/tokens.dart';
import '../../../core/design/typography.dart';
import '../../../core/widgets/widgets.dart';
import '../../notifications/presentation/client_frame.dart';
import '../../requests/application/respond_controller.dart';
import 'client_requests_copy.dart';
import 'respond_copy.dart';
import 'respond_skeleton.dart';
import 'respond_view.dart';

/// Ecrã 2 (03-design.md): "Responder ao pedido". Na etapa 1 o cliente
/// responde item a item (ficheiros e texto), vê o progresso e envia ao
/// escritório; depois de enviado, com o acesso retirado ou com o pedido
/// fechado noutro aparelho, o mesmo ecrã passa a leitura (substitui o pedido
/// só de leitura da 002).
class ClientRequestPage extends StatefulWidget {
  const ClientRequestPage({super.key, required this.requestId});

  final String requestId;

  @override
  State<ClientRequestPage> createState() => _ClientRequestPageState();
}

class _ClientRequestPageState extends State<ClientRequestPage> {
  RespondController? _controller;
  final ScrollController _scroll = ScrollController();

  RespondController _create() {
    final s = AppScope.of(context);
    return RespondController(
      requests: s.requests,
      responses: s.responses,
      storage: s.fileStorage,
      preparer: s.filePreparer,
      connectivity: s.connectivity,
      userId: s.session.session?.userId ?? '',
      requestId: widget.requestId,
    );
  }

  /// Uploads em curso: sair cancela-os, por isso pergunta (bug 2 do QA).
  Future<bool> _confirmLeave() async {
    final c = _controller;
    if (c == null || !c.hasActiveUploads) return true;
    final leave = await showConfirmSheet<bool>(
      context,
      builder: (ctx) => ConfirmSheet(
        title: RespondCopy.leaveTitle,
        body: Text(RespondCopy.leaveBody, style: AppType.corpo),
        confirmLabel: RespondCopy.leaveConfirm,
        cancelLabel: RespondCopy.leaveStay,
        onConfirm: () => Navigator.of(ctx).pop(true),
        onCancel: () => Navigator.of(ctx).pop(false),
      ),
    );
    return leave ?? false;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_controller != null) return;
    final controller = _controller = _create();
    WidgetsBinding.instance.addPostFrameCallback((_) => controller.start());
  }

  @override
  void didUpdateWidget(ClientRequestPage old) {
    super.didUpdateWidget(old);
    if (old.requestId != widget.requestId) {
      _controller?.dispose();
      _controller = _create()..start();
    }
  }

  @override
  void dispose() {
    _controller?.dispose();
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final controller = _controller!;
    final connectivity = AppScope.of(context).connectivity;
    // A margem lateral do largo fixa-se com este controlador de scroll.
    return PrimaryScrollController(
      controller: _scroll,
      automaticallyInheritForPlatforms: TargetPlatform.values.toSet(),
      child: ListenableBuilder(
        listenable: Listenable.merge([controller, connectivity]),
        builder: (context, _) {
          final wide =
              AppBreakpoints.fromContext(context) == Breakpoint.largo &&
              controller.load == RespondLoad.ready &&
              controller.canEdit;
          return PopScope(
            canPop: !controller.hasActiveUploads,
            onPopInvokedWithResult: (didPop, _) async {
              if (didPop) return;
              if (await _confirmLeave() && context.mounted) {
                context.go(AppRoutes.client);
              }
            },
            child: ClientFrame(
              canLeave: _confirmLeave,
              backLabel: RespondCopy.backToRequests,
              backTo: AppRoutes.client,
              offlineMessage: RespondCopy.offlineBar,
              maxWidth: wide ? AppSize.larguraLista : AppSize.larguraLeitura,
              bottom: controller.load == RespondLoad.ready
                  ? RespondView.bottomBar(context, controller)
                  : null,
              child: Padding(
                padding: const EdgeInsets.only(top: AppSpace.s32),
                child: switch (controller.load) {
                  RespondLoad.loading => const RespondSkeleton(),
                  RespondLoad.error => InlineNotice(
                    kind: NoticeKind.erro,
                    message: RespondCopy.loadFailed,
                    actionLabel: RespondCopy.loadRetry,
                    onAction: controller.start,
                  ),
                  RespondLoad.notFound => const _NotFound(),
                  RespondLoad.ready => RespondView(controller: controller),
                },
              ),
            ),
          );
        },
      ),
    );
  }
}

class _NotFound extends StatelessWidget {
  const _NotFound();

  @override
  Widget build(BuildContext context) {
    final bp = AppBreakpoints.fromContext(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Semantics(
          header: true,
          child: Text(
            ClientRequestsCopy.notFoundTitle,
            style: AppType.tituloPara(bp),
          ),
        ),
        const SizedBox(height: AppSpace.s8),
        Text(ClientRequestsCopy.notFoundHelp, style: AppType.corpo),
        const SizedBox(height: AppSpace.s24),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: SecondaryButton(
            label: ClientRequestsCopy.seeMyRequests,
            principal: true,
            onPressed: () => context.go(AppRoutes.client),
          ),
        ),
        const SizedBox(height: AppSpace.s48),
      ],
    );
  }
}
