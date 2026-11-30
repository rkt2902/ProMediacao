import 'package:material_ui/material_ui.dart';

import '../../../core/design/tokens.dart';
import '../../../core/design/typography.dart';
import '../../../core/widgets/widgets.dart';
import '../../requests/application/respond_controller.dart';
import '../../requests/domain/request_models.dart';
import '../../requests/domain/response_models.dart';
import 'respond_copy.dart';

/// "Enviar ao escritório" (5.3): folha inferior em compacto, diálogo de 480
/// em médio e largo, com dois botões do mesmo tamanho. A folha só fecha
/// quando o servidor responde (duplo toque não envia duas vezes).
Future<void> showSendSheet(BuildContext context, RespondController c) {
  return showConfirmSheet<void>(
    context,
    builder: (_) => _SendSheet(controller: c),
  );
}

class _SendSheet extends StatelessWidget {
  const _SendSheet({required this.controller});

  final RespondController controller;

  @override
  Widget build(BuildContext context) {
    final c = controller;
    return ListenableBuilder(
      listenable: c,
      builder: (context, _) {
        final d = c.detail!;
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
        final sending = c.submitPhase == SubmitPhase.submitting;
        return PopScope(
          canPop: !sending,
          child: ConfirmSheet(
            title: RespondCopy.confirmTitle(d.officeName),
            message: RespondCopy.confirmSummary(d.typeName, docs, files, data),
            body: Text(RespondCopy.confirmBody, style: AppType.corpo),
            confirmLabel: RespondCopy.confirmSend,
            loadingLabel: RespondCopy.confirmSending,
            cancelLabel: RespondCopy.review,
            destructive: false,
            loading: sending,
            onConfirm: () async {
              await c.submit();
              if (context.mounted) Navigator.of(context).pop();
            },
          ),
        );
      },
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
