import 'package:material_ui/material_ui.dart';

import '../../../core/design/tokens.dart';
import '../../../core/design/typography.dart';
import '../../../core/format/dates.dart';
import '../../../core/format/sizes.dart';
import '../../../core/widgets/widgets.dart';
import '../../client_requests/presentation/file_row.dart';
import '../../client_requests/presentation/respond_copy.dart';
import '../../client_requests/presentation/response_item.dart';
import '../../requests/application/file_open_controller.dart';
import '../../requests/application/requests_load.dart';
import '../../requests/application/responses_view_controller.dart';
import '../../requests/domain/request_models.dart';
import '../../requests/domain/response_models.dart';
import 'request_copy.dart';

/// Etapa 1 no pedido do mediador (6.5): "Ainda não enviado" + n de N, sem
/// ficheiros nem texto (o rascunho não se mostra). Nada respondido: "Ainda sem
/// respostas".
class RequestNotSent extends StatelessWidget {
  const RequestNotSent({super.key, required this.responses});

  final ResponsesViewController responses;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: responses,
      builder: (context, _) {
        switch (responses.load) {
          case RequestsLoad.loading:
            return const SkeletonRows(count: 2);
          case RequestsLoad.error:
            return InlineNotice(
              kind: NoticeKind.erro,
              message: RequestCopy.responsesError,
              actionLabel: RequestCopy.retry,
              onAction: responses.start,
            );
          case RequestsLoad.ready:
            break;
        }
        final p = responses.progress;
        final done = p?.answeredCount ?? 0;
        final total = p?.requiredCount ?? 0;
        if (done == 0 || total == 0) {
          return const InlineNotice(
            message: RequestCopy.noResponses,
            detail: RequestCopy.noResponsesDetail,
            icon: Icons.schedule,
          );
        }
        return InlineNotice(
          message: RequestCopy.notSent,
          detail: RequestCopy.notSentDetail(done, total),
          icon: Icons.schedule,
          actions: Padding(
            padding: const EdgeInsets.only(top: AppSpace.s12),
            child: ItemProgress(
              total: total,
              done: done,
              width: AppSize.larguraFormulario,
            ),
          ),
        );
      },
    );
  }
}

/// Etapa 2+ (6.3): secção "Respostas" com cada item e o que o cliente
/// enviou. Ficheiros com "Abrir" e "Descarregar" por URL de 60 s; só
/// leitura.
class RequestResponses extends StatelessWidget {
  const RequestResponses({
    super.key,
    required this.detail,
    required this.responses,
    required this.files,
    required this.online,
    required this.onFile,
    required this.isDownloading,
  });

  final RequestDetail detail;
  final ResponsesViewController responses;
  final FileOpenController files;
  final bool online;

  /// Pede a URL e abre-a (a página trata do separador e da URL).
  final void Function(ResponseFile file, {required bool download}) onFile;

  /// A última ação deste ficheiro foi "Descarregar".
  final bool Function(String linkId) isDownloading;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([responses, files]),
      builder: (context, _) {
        switch (responses.load) {
          case RequestsLoad.loading:
            return const SkeletonRows(count: 4);
          case RequestsLoad.error:
            return InlineNotice(
              kind: NoticeKind.erro,
              message: RequestCopy.responsesError,
              actionLabel: RequestCopy.retry,
              onAction: online ? responses.start : null,
            );
          case RequestsLoad.ready:
            break;
        }
        if (responses.rows.isEmpty) {
          return const InlineNotice(
            message: RequestCopy.noResponses,
            detail: RequestCopy.noResponsesDetail,
            icon: Icons.schedule,
          );
        }
        return _content(context);
      },
    );
  }

  Widget _content(BuildContext context) {
    final p = responses.progress;
    final rows = responses.rows;
    final docs = [
      for (final r in rows)
        if (r.isConditions || r.itemKind == ItemKind.document) r,
    ];
    final data = [
      for (final r in rows)
        if (!r.isConditions && r.itemKind == ItemKind.data) r,
    ];
    final covered = p?.covered ?? false;
    final policy = covered
        ? RequestCopy.policyUsed
        : (detail.allowPolicyConditions ? RequestCopy.policyNotUsed : null);
    final muted = AppType.corpoPequeno.copyWith(color: AppColors.tintaMedia);

    Widget note(InlineSpan text) => Padding(
      padding: const EdgeInsets.only(top: AppSpace.s8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: AppSpace.s4 / 2),
            child: ExcludeSemantics(
              child: Icon(
                Icons.info_outline,
                size: AppSize.iconePequeno,
                color: AppColors.tintaMedia,
              ),
            ),
          ),
          const SizedBox(width: AppSpace.s8),
          Expanded(child: Text.rich(text, style: muted)),
        ],
      ),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        SectionHeader(
          title: RequestCopy.responses,
          count: RequestCopy.responseCounts(
            detail.documentCount,
            detail.dataCount,
            files: p?.fileCount,
            bytes: p?.byteCount,
          ),
        ),
        note(
          TextSpan(
            children: [
              if (policy != null) TextSpan(text: '$policy '),
              const TextSpan(text: RequestCopy.linkNote),
            ],
          ),
        ),
        const SizedBox(height: AppSpace.s24),
        if (docs.isNotEmpty)
          _Group(
            title: RequestCopy.documentsGroup,
            count: '${docs.where((r) => !r.isConditions).length}',
            items: [for (final r in docs) _item(r)],
          ),
        if (docs.isNotEmpty && data.isNotEmpty)
          const SizedBox(height: AppSpace.s32),
        if (data.isNotEmpty)
          _Group(
            title: RequestCopy.dataGroup,
            count: '${data.length}',
            items: [for (final r in data) _item(r)],
          ),
      ],
    );
  }

  Widget _item(ResponseRow r) {
    final shown = r.visibleFiles;
    final live = shown.where((f) => !f.removed).length;
    final Widget? child = switch (r.itemKind) {
      ItemKind.data =>
        r.textValue == null || r.textValue!.trim().isEmpty
            ? null
            : SelectableText(r.textValue!, style: AppType.corpo),
      _ =>
        shown.isEmpty
            ? null
            : FileBox(
                children: [
                  for (var i = 0; i < shown.length; i++) _file(shown[i], i),
                ],
              ),
    };
    return ResponseItem(
      key: ValueKey(r.requestItemId ?? 'condicoes'),
      label: r.isConditions ? RequestCopy.conditionsTitle : (r.label ?? ''),
      itemKind: r.itemKind ?? ItemKind.document,
      state: r.state,
      fileCount: live,
      mode: ResponseItemMode.mediator,
      natureLabel: r.isConditions ? RequestCopy.conditionsNature : null,
      child: child,
    );
  }

  Widget _file(ResponseFile f, int index) {
    final key = ValueKey(f.linkId);
    if (f.removed) {
      return FileRow(
        key: key,
        name: RequestCopy.removedFile,
        isPdf: false,
        phase: FileRowPhase.removed,
        statusText: RequestCopy.removedAt(f.removedAt),
        showTopRule: index > 0,
      );
    }
    final name = f.name ?? '';
    final phase = files.phaseOf(f.linkId);
    final busy = phase == FileOpenPhase.preparing;
    final downloading = isDownloading(f.linkId);
    final can = online && !busy;
    final reason = online ? null : RequestCopy.noConnection;

    final open = TextAction(
      label: busy && !downloading
          ? RequestCopy.preparing
          : (phase == FileOpenPhase.expired
                ? RequestCopy.openAgain
                : RequestCopy.open),
      icon: busy && !downloading ? null : Icons.open_in_new,
      semanticsLabel: '${RequestCopy.open} $name',
      disabledReason: reason,
      onPressed: can ? () => onFile(f, download: false) : null,
    );
    final download = TextAction(
      label: busy && downloading ? RequestCopy.preparing : RequestCopy.download,
      icon: busy && downloading ? null : Icons.download_outlined,
      semanticsLabel: '${RequestCopy.download} $name',
      disabledReason: reason,
      onPressed: can ? () => onFile(f, download: true) : null,
    );

    final failure = files.failureOf(f.linkId);
    final (rowPhase, status) = switch (phase) {
      FileOpenPhase.expired => (FileRowPhase.expired, RequestCopy.linkExpired),
      FileOpenPhase.failed => (
        FileRowPhase.failed,
        failure == ResponseFailureKind.fileNotFound
            ? RequestCopy.fileUnavailable
            : RequestCopy.prepareFailed,
      ),
      _ => (FileRowPhase.loaded, null),
    };
    return FileRow(
      key: key,
      name: name,
      isPdf: f.isPdf,
      phase: rowPhase,
      statusText: status,
      showTopRule: index > 0,
      meta:
          '${RespondCopy.fileType(f.mimeType, f.name)}'
          '${f.sizeBytes == null ? '' : ' · ${AppSizes.bytes(f.sizeBytes!)}'}'
          ' · ${AppDates.dateTimeUnbroken(f.addedAt)}',
      actions: [open, download],
    );
  }
}

/// Grupo: `rotulo` `tintaMedia` + contagem, régua `fino`, itens com réguas
/// entre eles (o último não leva).
class _Group extends StatelessWidget {
  const _Group({required this.title, required this.count, required this.items});

  final String title;
  final String count;
  final List<Widget> items;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Wrap(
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
            Text(count, style: AppType.registo),
          ],
        ),
        const SizedBox(height: AppSpace.s8),
        const AppRule(),
        for (var i = 0; i < items.length; i++) ...[
          items[i],
          if (i < items.length - 1) const AppRule(),
        ],
      ],
    );
  }
}
