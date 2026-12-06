import 'package:flutter/rendering.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/app_scope.dart';
import '../../../app/routes.dart';
import '../../../core/design/tokens.dart';
import '../../../core/design/typography.dart';
import '../../../core/widgets/widgets.dart';
import '../../notifications/presentation/client_frame.dart';
import '../../requests/application/client_request_result.dart';
import '../../requests/application/request_public_context_controller.dart';
import '../../requests/application/respond_controller.dart';
import 'client_requests_copy.dart';
import 'respond_copy.dart';
import 'respond_dialogs.dart';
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

  /// 006b: o pedido nasceu de uma escolha? ("Pedido público" e o aviso).
  RequestPublicContextController? _publicContext;

  /// "Pedido feito" (005a), lido uma só vez ao chegar logo depois de pedir.
  ClientRequestResult? _made;
  final ScrollController _scroll = ScrollController();
  final StatusToastController _toast = StatusToastController();
  final RespondActions _actions = RespondActions();
  final ValueNotifier<double> _barHeight = ValueNotifier(0);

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
      verifier: s.uploadVerifier,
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
    _made = AppScope.of(
      context,
    ).clientRequestsHandoff.takeForRequest(widget.requestId);
    final controller = _controller = _create();
    final s = AppScope.of(context);
    final context0 = _publicContext = _createContext(s);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      controller.start();
      context0.start();
    });
  }

  RequestPublicContextController _createContext(AppServices s) =>
      RequestPublicContextController(
        s.clientOffers.requestContext,
        s.connectivity,
        requestId: widget.requestId,
        handoff: s.offersHandoff,
      );

  @override
  void didUpdateWidget(ClientRequestPage old) {
    super.didUpdateWidget(old);
    if (old.requestId != widget.requestId) {
      _controller?.dispose();
      _publicContext?.dispose();
      _made = null;
      _controller = _create()..start();
      _publicContext = _createContext(AppScope.of(context))..start();
    }
  }

  @override
  void dispose() {
    _controller?.dispose();
    _publicContext?.dispose();
    _scroll.dispose();
    _toast.dispose();
    _barHeight.dispose();
    super.dispose();
  }

  /// Mede a barra fixa para o toast ficar `s16` acima dela.
  Widget? _measured(Widget? bar) {
    if (bar == null) {
      if (_barHeight.value != 0) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _barHeight.value = 0;
        });
      }
      return null;
    }
    return _MeasureSize(
      onChange: (h) {
        if (mounted && (h - _barHeight.value).abs() > 0.5) {
          _barHeight.value = h;
        }
      },
      child: bar,
    );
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
            child: ValueListenableBuilder<double>(
              valueListenable: _barHeight,
              builder: (context, barHeight, frame) => StatusToastHost(
                controller: _toast,
                bottomInset: barHeight,
                child: frame!,
              ),
              child: ClientFrame(
                canLeave: _confirmLeave,
                backLabel: RespondCopy.backToRequests,
                backTo: AppRoutes.client,
                offlineMessage: RespondCopy.offlineBar,
                maxWidth: wide ? AppSize.larguraLista : AppSize.larguraLeitura,
                bottom: controller.load == RespondLoad.ready
                    ? _measured(
                        RespondView.bottomBar(context, controller, _actions),
                      )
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
                    RespondLoad.notFound => const RequestNotFound(),
                    RespondLoad.ready => RespondView(
                      controller: controller,
                      toast: _toast,
                      actions: _actions,
                      made: _made,
                      publicContext: _publicContext,
                    ),
                  },
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

class RequestNotFound extends StatelessWidget {
  const RequestNotFound({super.key});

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

/// Avisa a altura do filho depois de cada layout.
class _MeasureSize extends SingleChildRenderObjectWidget {
  const _MeasureSize({required this.onChange, required super.child});

  final ValueChanged<double> onChange;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderMeasure(onChange);

  @override
  void updateRenderObject(BuildContext context, _RenderMeasure renderObject) =>
      renderObject.onChange = onChange;
}

class _RenderMeasure extends RenderProxyBox {
  _RenderMeasure(this.onChange);

  ValueChanged<double> onChange;
  double _last = -1;

  @override
  void performLayout() {
    super.performLayout();
    final h = size.height;
    if (h == _last) return;
    _last = h;
    WidgetsBinding.instance.addPostFrameCallback((_) => onChange(h));
  }
}
