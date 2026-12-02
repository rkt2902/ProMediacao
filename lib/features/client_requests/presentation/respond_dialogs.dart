import 'package:material_ui/material_ui.dart';

import '../../../core/design/tokens.dart';
import '../../../core/design/typography.dart';
import '../../../core/widgets/widgets.dart';
import '../../requests/application/respond_controller.dart';
import '../../requests/application/upload_verification.dart';
import '../../requests/domain/request_models.dart';
import '../../requests/domain/response_models.dart';
import 'respond_copy.dart';
import 'verification_copy.dart';

/// Ponte entre a página (que tem a barra fixa) e o corpo do ecrã (que tem os
/// itens e os seus `GlobalKey`): "Rever" e "Ver" levam ao item.
class RespondActions {
  /// Faz scroll até ao item e dá-lhe foco ('condicoes' = as condições).
  void Function(String itemId)? goTo;
}

/// "Enviar ao escritório" (5.3): folha inferior em compacto, diálogo de 480
/// em médio e largo, com dois botões do mesmo tamanho. A folha só fecha
/// quando o servidor responde (duplo toque não envia duas vezes). Com
/// documentos com aviso (2.20), a folha é a "Tem a certeza de que enviou
/// todos os documentos?" e **substitui** a da 003 (nunca duas seguidas).
Future<void> showSendSheet(
  BuildContext context,
  RespondController c, [
  RespondActions? actions,
]) async {
  if (c.sendFlags.isEmpty) {
    await showConfirmSheet<void>(
      context,
      builder: (_) => _SendSheet(controller: c),
    );
    // Falta um item: a página leva-o à vista e dá-lhe foco.
    final missing = c.missingItemIds;
    if (c.submitPhase == SubmitPhase.failed && missing.isNotEmpty) {
      actions?.goTo?.call(missing.first);
    }
    return;
  }
  final target = await showConfirmSheet<String>(
    context,
    builder: (_) => _FlaggedSendSheet(controller: c),
  );
  if (target != null) actions?.goTo?.call(target);
}

/// A falha que a página explica melhor do que a folha (falta um item, o
/// pedido já foi enviado ou o acesso foi retirado): a folha fecha.
bool _pageExplains(ResponseFailure? f) =>
    f != null &&
    (f.kind == ResponseFailureKind.incomplete ||
        f.kind == ResponseFailureKind.fileMissing ||
        f.kind == ResponseFailureKind.nothingToResubmit ||
        f.kind == ResponseFailureKind.requestLocked ||
        f.kind == ResponseFailureKind.accessWithdrawn);

({int docs, int files, int data}) _counts(RespondController c) {
  var docs = 0;
  var files = 0;
  var data = 0;
  for (final r in c.rows) {
    if (r.state == ItemResponseState.covered) continue;
    final n = r.visibleFiles.length;
    if (r.isConditions || r.itemKind == ItemKind.document) {
      if (n > 0) {
        docs++;
        files += n;
      }
    } else if (r.state == ItemResponseState.answered) {
      data++;
    }
  }
  return (docs: docs, files: files, data: data);
}

class _SendSheet extends StatefulWidget {
  const _SendSheet({required this.controller});

  final RespondController controller;

  @override
  State<_SendSheet> createState() => _SendSheetState();
}

class _SendSheetState extends State<_SendSheet> {
  bool _failed = false;

  /// A folha só fecha com sucesso; com falha fica aberta, com o erro dentro
  /// e "Tentar de novo" no botão de confirmar.
  Future<void> _send() async {
    final c = widget.controller;
    setState(() => _failed = false);
    final ok = await c.submit();
    if (!mounted) return;
    if (ok || _pageExplains(c.submitFailure)) {
      Navigator.of(context).pop();
    } else {
      setState(() => _failed = true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.controller;
    return ListenableBuilder(
      listenable: c,
      builder: (context, _) {
        final d = c.detail!;
        final n = _counts(c);
        final sending = c.submitPhase == SubmitPhase.submitting;
        return PopScope(
          canPop: !sending,
          child: ConfirmSheet(
            title: RespondCopy.confirmTitle(d.officeName),
            message: RespondCopy.confirmSummary(
              d.typeName,
              n.docs,
              n.files,
              n.data,
            ),
            body: Text(RespondCopy.confirmBody, style: AppType.corpo),
            confirmLabel: _failed ? RespondCopy.retry : RespondCopy.confirmSend,
            loadingLabel: RespondCopy.confirmSending,
            cancelLabel: RespondCopy.review,
            destructive: false,
            loading: sending,
            errorMessage: _failed && !sending ? RespondCopy.submitFailed : null,
            onConfirm: _send,
          ),
        );
      },
    );
  }
}

/// Confirmação antes de enviar com avisos (2.20, D14): lista nominal com o
/// motivo e "Rever"; "Rever documentos" (principal) leva ao primeiro e
/// "Enviar assim" envia com `sendAnyway`. Falhar o envio: o erro fica dentro
/// da folha, aberta, com "Tentar de novo".
class _FlaggedSendSheet extends StatefulWidget {
  const _FlaggedSendSheet({required this.controller});

  final RespondController controller;

  @override
  State<_FlaggedSendSheet> createState() => _FlaggedSendSheetState();
}

class _FlaggedSendSheetState extends State<_FlaggedSendSheet> {
  bool _failed = false;

  String _idOf(SendFlag f) => f.requestItemId ?? 'condicoes';

  Future<void> _send() async {
    final c = widget.controller;
    setState(() => _failed = false);
    final ok = await c.submit(sendAnyway: true);
    if (!mounted) return;
    if (ok || _pageExplains(c.submitFailure)) {
      Navigator.of(context).pop();
    } else {
      setState(() => _failed = true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.controller;
    final compact = AppBreakpoints.fromContext(context) == Breakpoint.compacto;
    return ListenableBuilder(
      listenable: c,
      builder: (context, _) {
        final flags = c.sendFlags;
        final n = _counts(c);
        final sending = c.submitPhase == SubmitPhase.submitting;
        // Um aviso por documento (nome do item), pela ordem do pedido.
        final byItem = <String, List<SendFlag>>{};
        for (final f in flags) {
          byItem.putIfAbsent(_idOf(f), () => []).add(f);
        }
        final first = byItem.isEmpty ? null : byItem.keys.first;
        final review = PrimaryButton(
          label: VerifyCopy.reviewDocuments,
          expand: compact,
          principal: compact,
          onPressed: sending || first == null
              ? null
              : () => Navigator.of(context).pop(first),
        );
        final anyway = SecondaryButton(
          label: _failed ? RespondCopy.retry : VerifyCopy.sendAnyway,
          loadingLabel: VerifyCopy.sendingNow,
          loading: sending,
          expand: compact,
          principal: compact,
          onPressed: _send,
        );
        return PopScope(
          canPop: !sending,
          child: Semantics(
            scopesRoute: true,
            explicitChildNodes: true,
            namesRoute: true,
            label: VerifyCopy.flaggedTitle,
            child: Padding(
              padding: compact
                  ? const EdgeInsets.fromLTRB(
                      AppSpace.s16,
                      AppSpace.s24,
                      AppSpace.s16,
                      AppSpace.s24,
                    )
                  : const EdgeInsets.all(AppSpace.s24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Flexible(
                    child: SingleChildScrollView(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(
                            VerifyCopy.flaggedTitle,
                            style: AppType.subtitulo,
                          ),
                          const SizedBox(height: AppSpace.s12),
                          Text(
                            VerifyCopy.flaggedBody(byItem.length),
                            style: AppType.corpo,
                          ),
                          const SizedBox(height: AppSpace.s12),
                          RuledList(
                            children: [
                              for (final e in byItem.entries)
                                _FlagLine(
                                  label: _labelOf(c, e.key),
                                  reasons: [
                                    for (final f in e.value)
                                      VerifyCopy.sendReason(f),
                                  ],
                                  onReview: sending
                                      ? null
                                      : () => Navigator.of(context).pop(e.key),
                                ),
                            ],
                          ),
                          const SizedBox(height: AppSpace.s12),
                          Text(
                            '${RespondCopy.confirmSummaryShort(n.docs, n.files, n.data)} '
                            '${RespondCopy.confirmFinal}',
                            style: AppType.corpoPequeno.copyWith(
                              color: AppColors.tintaMedia,
                            ),
                          ),
                          if (_failed && !sending) ...[
                            const SizedBox(height: AppSpace.s16),
                            const InlineNotice(
                              kind: NoticeKind.erro,
                              message: RespondCopy.submitFailed,
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: AppSpace.s24),
                  if (compact)
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        review,
                        const SizedBox(height: AppSpace.s12),
                        anyway,
                      ],
                    )
                  else
                    Wrap(
                      alignment: WrapAlignment.end,
                      spacing: AppSpace.s12,
                      runSpacing: AppSpace.s12,
                      children: [anyway, review],
                    ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  static String _labelOf(RespondController c, String id) => id == 'condicoes'
      ? RespondCopy.conditionsTitle
      : (c.rowFor(id)?.label ?? '');
}

class _FlagLine extends StatelessWidget {
  const _FlagLine({
    required this.label,
    required this.reasons,
    required this.onReview,
  });

  final String label;
  final List<String> reasons;
  final VoidCallback? onReview;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpace.s12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Padding(
            padding: EdgeInsets.only(top: AppSpace.s4 / 2),
            child: ExcludeSemantics(
              child: Icon(
                Icons.warning_amber,
                size: AppSize.icone,
                color: AppColors.estadoPendente,
              ),
            ),
          ),
          const SizedBox(width: AppSpace.s12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label, style: AppType.corpoForte),
                for (final r in reasons)
                  Text(
                    r,
                    style: AppType.corpoPequeno.copyWith(
                      color: AppColors.tintaMedia,
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(width: AppSpace.s8),
          TextAction(
            label: VerifyCopy.reviewOne,
            icon: Icons.arrow_forward,
            semanticsLabel: '${VerifyCopy.reviewOne} $label',
            onPressed: onReview,
          ),
        ],
      ),
    );
  }
}

/// "Apagar este documento do seu dossiê?" (4.3) com "Está usado em".
Future<void> showDeleteSheet(
  BuildContext context,
  RespondController c,
  ResponseFile file,
) {
  return showConfirmSheet<void>(
    context,
    builder: (_) => _DeleteSheet(controller: c, file: file),
  );
}

class _DeleteSheet extends StatefulWidget {
  const _DeleteSheet({required this.controller, required this.file});

  final RespondController controller;
  final ResponseFile file;

  @override
  State<_DeleteSheet> createState() => _DeleteSheetState();
}

class _DeleteSheetState extends State<_DeleteSheet> {
  late final Future<List<FileUsage>> _usage = widget.controller.fileUsage(
    widget.file.fileId,
  );
  bool _deleting = false;
  String? _error;

  Future<void> _delete() async {
    setState(() {
      _deleting = true;
      _error = null;
    });
    final failure = await widget.controller.deleteFromDossier(
      widget.file.fileId,
    );
    if (!mounted) return;
    if (failure == null) {
      Navigator.of(context).pop();
      return;
    }
    setState(() {
      _deleting = false;
      _error = RespondCopy.deleteFailed;
    });
  }

  @override
  Widget build(BuildContext context) {
    final f = widget.file;
    return PopScope(
      canPop: !_deleting,
      child: ConfirmSheet(
        title: RespondCopy.deleteTitle,
        message: RespondCopy.deleteWhat(f.name ?? '', f.addedAt),
        body: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              RespondCopy.usedIn,
              style: AppType.rotulo.copyWith(color: AppColors.tintaMedia),
            ),
            const SizedBox(height: AppSpace.s8),
            FutureBuilder<List<FileUsage>>(
              future: _usage,
              builder: (context, snap) {
                if (snap.connectionState != ConnectionState.done) {
                  return const SkeletonRows(count: 1);
                }
                if (snap.hasError) {
                  return Text(
                    RespondCopy.usageFailed,
                    style: AppType.corpoPequeno.copyWith(
                      color: AppColors.tintaMedia,
                    ),
                  );
                }
                return RuledList(
                  children: [
                    for (final u in snap.data ?? const <FileUsage>[])
                      Padding(
                        padding: const EdgeInsets.symmetric(
                          vertical: AppSpace.s12,
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              RespondCopy.usageLine(u),
                              style: AppType.corpoForte,
                            ),
                            Text(
                              RespondCopy.usageWhen(u),
                              style: AppType.registo,
                            ),
                          ],
                        ),
                      ),
                  ],
                );
              },
            ),
            const SizedBox(height: AppSpace.s12),
            Text(RespondCopy.deleteWarning, style: AppType.corpo),
          ],
        ),
        confirmLabel: RespondCopy.deleteConfirm,
        cancelLabel: RespondCopy.cancel,
        loading: _deleting,
        errorMessage: _error,
        onConfirm: _delete,
      ),
    );
  }
}
