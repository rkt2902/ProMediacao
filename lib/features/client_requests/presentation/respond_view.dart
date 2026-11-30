import 'dart:async';

import 'package:flutter/semantics.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/app_scope.dart';
import '../../../app/routes.dart';
import '../../../core/design/motion.dart';
import '../../../core/design/tokens.dart';
import '../../../core/design/typography.dart';
import '../../../core/format/dates.dart';
import '../../../core/format/sizes.dart';
import '../../../core/widgets/widgets.dart';
import '../../requests/application/file_upload.dart';
import '../../requests/application/respond_controller.dart';
import '../../requests/data/document_picker.dart';
import '../../requests/application/file_preparation.dart';
import '../../requests/domain/request_models.dart';
import '../../requests/domain/response_models.dart';
import 'archive_suggestion.dart';
import 'data_answer_field.dart';
import 'file_row.dart';
import 'respond_bar.dart';
import 'respond_copy.dart';
import 'respond_dialogs.dart';
import 'response_item.dart';
import 'upload_controls.dart';

enum _Mode { respond, sent, withdrawn }

/// Corpo do ecrã "Responder ao pedido" (03-design.md, ecrã 2): cabeça,
/// avisos, mensagem, secção "O que lhe pedem" com a folha de trabalho (itens
/// agrupados), etapas, e a barra fixa / margem lateral com "Enviar ao
/// escritório". Depois de enviado, com o acesso retirado ou com o pedido
/// fechado entretanto, o mesmo ecrã passa a leitura.
class RespondView extends StatefulWidget {
  const RespondView({super.key, required this.controller});

  final RespondController controller;

  /// Barra fixa do compacto e do médio, para a moldura (nulo = sem barra).
  static Widget? bottomBar(BuildContext context, RespondController c) {
    if (!c.canEdit || c.progress == null) return null;
    if (AppBreakpoints.fromContext(context) == Breakpoint.largo) return null;
    return RespondSummaryBar(
      done: c.progress!.answeredCount,
      total: c.progress!.requiredCount,
      onSend: c.canSubmit ? () => showSendSheet(context, c) : null,
      reason: sendReason(c),
    );
  }

  /// A razão do botão desativado (design: "Faltam n itens.", sem ligação,
  /// "Espere que os ficheiros acabem de carregar.").
  static String? sendReason(RespondController c) {
    if (c.canSubmit) return null;
    if (!c.online) return RespondCopy.reasonOffline;
    final uploadingItems = {
      for (final r in c.rows)
        if (c.tasksFor(r.requestItemId).any((t) => t.active)) r.requestItemId,
    };
    final missing = c.missingCount;
    if (c.hasActiveUploads && missing <= uploadingItems.length) {
      return RespondCopy.reasonUploading;
    }
    if (missing > 0) return RespondCopy.reasonMissing(missing);
    return c.hasActiveUploads
        ? RespondCopy.reasonUploading
        : RespondCopy.reasonSaving;
  }

  @override
  State<RespondView> createState() => _RespondViewState();
}

class _RespondViewState extends State<RespondView> {
  final Map<String, GlobalKey> _keys = {};
  final Map<String, FocusNode> _focus = {};
  final Map<String?, String> _itemErrors = {};
  final Set<String?> _cameraDenied = {};
  final GlobalKey _columnKey = GlobalKey();
  final GlobalKey _noticeKey = GlobalKey();

  /// Itens cuja caixa de ficheiros já esteve desenhada, e os que a mantêm
  /// enquanto a última linha recolhe (a caixa só sai depois dela).
  final Set<String?> _boxShown = {};
  final Set<String?> _boxHeld = {};
  final Map<String?, Timer> _boxTimers = {};
  final Map<String?, int> _lastSlots = {};

  /// Linhas de ficheiro que já existiam ao abrir não animam a entrada; as
  /// novas entram `lento` / `entrar`.
  final Map<Object, bool> _entering = {};
  bool _hydrated = false;

  RespondController get c => widget.controller;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _hydrated = true);
  }

  @override
  void dispose() {
    for (final t in _boxTimers.values) {
      t.cancel();
    }
    for (final f in _focus.values) {
      f.dispose();
    }
    super.dispose();
  }

  /// Mantém a caixa do item desenhada durante a saída da última linha.
  bool _keepBox(String? itemId, bool hasContent) {
    if (hasContent) {
      _boxShown.add(itemId);
      _boxHeld.remove(itemId);
      _boxTimers.remove(itemId)?.cancel();
      return true;
    }
    if (!_boxShown.contains(itemId)) return false;
    if (AppMotion.reduced(context)) {
      _boxShown.remove(itemId);
      return false;
    }
    if (_boxHeld.add(itemId)) {
      _boxTimers[itemId] = Timer(
        AppMotion.base + const Duration(milliseconds: 20),
        () {
          _boxTimers.remove(itemId);
          if (!mounted || !_boxHeld.remove(itemId)) return;
          setState(() => _boxShown.remove(itemId));
        },
      );
    }
    return true;
  }

  Widget _enter(Object key, Widget row) {
    final animate = _entering.putIfAbsent(key, () => _hydrated);
    return Entering(key: ValueKey(key), enabled: animate, child: row);
  }

  GlobalKey _keyOf(String id) => _keys.putIfAbsent(id, GlobalKey.new);
  FocusNode _focusOf(String id) =>
      _focus.putIfAbsent(id, () => FocusNode(debugLabel: 'item $id'));

  _Mode get _mode => c.accessWithdrawn
      ? _Mode.withdrawn
      : (c.locked ? _Mode.sent : _Mode.respond);

  // ---- Ações ----------------------------------------------------------------

  void _goTo(String itemId) {
    final ctx = _keys[itemId]?.currentContext;
    if (ctx == null) return;
    Scrollable.ensureVisible(
      ctx,
      duration: scrollDuration(context),
      curve: Curves.easeInOutCubic,
      alignment: 0.1,
    ).then((_) => _focus[itemId]?.requestFocus());
  }

  Future<void> _pick(String? itemId, {ResponseFile? replacing}) async {
    final picker = AppScope.of(context).documentPicker;
    try {
      final files = await picker.pickFiles();
      if (!mounted || files.isEmpty) return;
      _add(itemId, replacing == null ? files : [files.first], replacing);
    } on Object {
      if (!mounted) return;
      setState(() => _itemErrors[itemId] = RespondCopy.failedServer);
    }
  }

  Future<void> _photo(String? itemId) async {
    final picker = AppScope.of(context).documentPicker;
    try {
      final photo = await picker.takePhoto();
      if (!mounted || photo == null) return;
      _add(itemId, [photo], null);
    } on CameraDeniedException {
      if (mounted) setState(() => _cameraDenied.add(itemId));
    } on Object {
      if (mounted) {
        setState(() => _itemErrors[itemId] = RespondCopy.failedServer);
      }
    }
  }

  void _add(String? itemId, List<PickedDocument> files, ResponseFile? old) {
    // A mensagem de erro sai quando se carrega outro ficheiro no item.
    for (final t in c.tasksFor(itemId)) {
      if (t.phase == UploadPhase.rejected) c.dismiss(t);
    }
    setState(() {
      _itemErrors.remove(itemId);
      _cameraDenied.remove(itemId);
    });
    if (old != null) {
      c.replaceFile(old, files.first);
    } else {
      c.addFiles(itemId, files);
    }
  }

  Future<void> _remove(ResponseFile f) async {
    final row = c.rows.where((r) => r.files.any((x) => x.linkId == f.linkId));
    final itemId = row.isEmpty ? null : row.first.requestItemId;
    final failure = await c.removeFile(f);
    if (!mounted) return;
    if (failure != null) {
      setState(() => _itemErrors[itemId] = RespondCopy.removeFailed);
      return;
    }
    setState(() => _itemErrors.remove(itemId));
    SemanticsService.sendAnnouncement(
      View.of(context),
      RespondCopy.removedAnnounce(f.name ?? ''),
      Directionality.of(context),
    );
  }

  Future<void> _useSuggestion(String itemId) async {
    final failure = await c.useSuggestion(itemId);
    if (!mounted || failure == null) return;
    setState(() => _itemErrors[itemId] = RespondCopy.addFailed);
  }

  // ---- Construção -----------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final d = c.detail!;
    final bp = AppBreakpoints.fromContext(context);
    final wide = bp == Breakpoint.largo;
    final mode = _mode;

    final column = Column(
      key: _columnKey,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        _head(d, bp, mode),
        ..._notices(d, mode),
        if (d.message != null) ...[
          const SizedBox(height: AppSpace.s32),
          MessageNote(
            label: RespondCopy.messageFrom(d.authorName),
            dateLabel: AppDates.dateTime(d.createdAt),
            text: d.message!,
          ),
        ],
        const SizedBox(height: AppSpace.s48),
        ..._asked(d, bp, mode),
        const SizedBox(height: AppSpace.s48),
        const SectionHeader(title: RespondCopy.stages),
        const SizedBox(height: AppSpace.s24),
        _stages(d),
        const SizedBox(height: AppSpace.s48),
      ],
    );

    if (!(wide && mode == _Mode.respond && c.progress != null)) return column;
    final p = c.progress!;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(width: AppSize.larguraLeitura, child: column),
        const SizedBox(width: AppSpace.s48),
        Expanded(
          child: StickyAside(
            boundsKey: _columnKey,
            child: RespondSideMargin(
              done: p.answeredCount,
              total: p.requiredCount,
              missing: _missingItems(),
              onGoTo: _goTo,
              onSend: c.canSubmit ? () => showSendSheet(context, c) : null,
              reason: RespondView.sendReason(c),
            ),
          ),
        ),
      ],
    );
  }

  /// Pela ordem da página: Documentos e depois Dados.
  List<MissingItem> _missingItems() {
    List<MissingItem> of(ItemKind kind) => [
      for (final r in c.rows)
        if (!r.isConditions &&
            r.itemKind == kind &&
            r.state == ItemResponseState.toAnswer &&
            r.requestItemId != null)
          MissingItem(r.requestItemId!, r.label ?? ''),
    ];
    return [...of(ItemKind.document), ...of(ItemKind.data)];
  }

  RequestStage get _stage {
    final s = c.progress?.stage ?? c.detail!.stage;
    return c.locked && s == RequestStage.created
        ? RequestStage.documentsSent
        : s;
  }

  Widget _head(RequestDetail d, Breakpoint bp, _Mode mode) {
    final muted = AppType.corpoPequeno.copyWith(color: AppColors.tintaMedia);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Semantics(
          header: true,
          child: Text(d.typeName, style: AppType.tituloPara(bp)),
        ),
        const SizedBox(height: AppSpace.s8),
        Text(
          RespondCopy.fromOffice(d.officeName),
          style: AppType.corpo.copyWith(color: AppColors.tintaMedia),
        ),
        const SizedBox(height: AppSpace.s4),
        Wrap(
          spacing: AppSpace.s12,
          runSpacing: AppSpace.s4,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(RespondCopy.mediatorLine(d.authorName), style: muted),
            Text(
              AppDates.dateTime(d.createdAt),
              style: AppType.registo.copyWith(color: AppColors.tintaMedia),
            ),
          ],
        ),
        const SizedBox(height: AppSpace.s16),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: mode == _Mode.withdrawn
              ? Wrap(
                  spacing: AppSpace.s12,
                  runSpacing: AppSpace.s4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    const StatusStamp(status: StampStatus.acessoRetirado),
                    if (d.accessWithdrawnAt != null)
                      Text(
                        RespondCopy.withdrawnOn(d.accessWithdrawnAt!),
                        style: AppType.registo.copyWith(
                          color: AppColors.tintaMedia,
                        ),
                      ),
                  ],
                )
              : StageTrack(
                  stage: _stage.number,
                  label: RespondCopy.stageLine(_stage),
                  semanticsLabel: RespondCopy.stageLine(_stage),
                ),
        ),
      ],
    );
  }

  /// Avisos logo a seguir à cabeça: enviado, acesso retirado, falha.
  List<Widget> _notices(RequestDetail d, _Mode mode) {
    final notices = <Widget>[];
    final failure = c.submitFailure;
    final failed = c.submitPhase == SubmitPhase.failed && failure != null;

    if (mode == _Mode.withdrawn) {
      final notSent =
          failure?.kind == ResponseFailureKind.accessWithdrawn && failed;
      notices.add(
        InlineNotice(
          key: _noticeKey,
          kind: notSent ? NoticeKind.erro : NoticeKind.info,
          icon: notSent ? null : Icons.undo,
          message: notSent
              ? RespondCopy.notSentTitle(d.officeName)
              : RespondCopy.withdrawnTitle(d.officeName),
          detail: notSent
              ? RespondCopy.notSentDetail
              : RespondCopy.withdrawnDetail,
          actions: SecondaryButton(
            label: RespondCopy.seeSharing,
            onPressed: () => context.go(AppRoutes.clientSharing),
          ),
        ),
      );
    } else if (mode == _Mode.sent) {
      if (c.interruption == RespondInterruption.alreadySent) {
        notices.add(
          InlineNotice(
            key: _noticeKey,
            message: RespondCopy.alreadySent(c.sentElsewhereAt),
            icon: Icons.check_circle_outline,
          ),
        );
      } else {
        final at =
            c.submitResult?.documentsSentAt ??
            c.progress?.documentsSentAt ??
            d.documentsSentAt;
        notices.add(
          InlineNotice(
            key: _noticeKey,
            icon: Icons.check_circle_outline,
            message: at == null
                ? 'Enviado ao escritório ${d.officeName}.'
                : RespondCopy.sentTitle(d.officeName, at),
            detail: RespondCopy.sentDetail,
          ),
        );
      }
    } else if (failed) {
      final item = failure.itemIds.isEmpty ? null : failure.itemIds.first;
      final isMissing =
          failure.kind == ResponseFailureKind.incomplete ||
          failure.kind == ResponseFailureKind.fileMissing;
      if (isMissing && item != null) {
        final label = item == 'condicoes'
            ? RespondCopy.conditionsLower
            : (c.rowFor(item)?.label ?? '');
        notices.add(
          InlineNotice(
            key: _noticeKey,
            kind: NoticeKind.erro,
            message: RespondCopy.submitMissing(label),
            actions: item == 'condicoes'
                ? null
                : TextAction(
                    label: RespondCopy.goToItem,
                    onPressed: () => _goTo(item),
                  ),
          ),
        );
      } else {
        notices.add(
          InlineNotice(
            key: _noticeKey,
            kind: NoticeKind.erro,
            message: RespondCopy.submitFailed,
            actionLabel: RespondCopy.submitRetry,
            onAction: c.canSubmit ? () => showSendSheet(context, c) : null,
          ),
        );
      }
    }
    return [
      for (final n in notices) ...[const SizedBox(height: AppSpace.s32), n],
    ];
  }

  /// Secção "O que lhe pedem" / "O que enviou" com a folha de trabalho.
  List<Widget> _asked(RequestDetail d, Breakpoint bp, _Mode mode) {
    final items = [
      for (final r in c.rows)
        if (!r.isConditions) r,
    ];
    final docs = [
      for (final r in items)
        if (r.itemKind == ItemKind.document) r,
    ];
    final data = [
      for (final r in items)
        if (r.itemKind == ItemKind.data) r,
    ];
    final cond = c.conditionsRow;
    final respond = mode == _Mode.respond;
    final p = c.progress;

    final sheetBody = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        _group(RespondCopy.documents, '${docs.length}', [
          if (cond != null && d.allowPolicyConditions)
            _conditionsBox(cond, docs.length, mode),
          for (final r in docs) _item(r, mode),
        ], boxFirst: cond != null && d.allowPolicyConditions),
        if (data.isNotEmpty) ...[
          const SizedBox(height: AppSpace.s32),
          _group(RespondCopy.dataGroup, '${data.length}', [
            for (final r in data) _item(r, mode),
          ]),
        ],
      ],
    );

    // Só o que se preenche vive na folha de trabalho; a leitura vai no papel.
    final sheet = respond ? WorkSheet(child: sheetBody) : sheetBody;

    final String title;
    String? count;
    switch (mode) {
      case _Mode.respond:
        title = RespondCopy.asked;
      case _Mode.sent:
        title = RespondCopy.whatYouSent;
        count = RespondCopy.counts(d.documentCount, d.dataCount);
      case _Mode.withdrawn:
        title = RespondCopy.asked;
        count = RespondCopy.counts(d.documentCount, d.dataCount);
    }

    final notes = <(IconData, String)>[
      if (respond && d.typeNote != null) (Icons.info_outline, d.typeNote!),
    ];

    return [
      SectionHeader(title: title, count: count),
      if (respond && p != null) ...[
        const SizedBox(height: AppSpace.s12),
        Semantics(
          liveRegion: true,
          child: Text(
            RespondCopy.missing(p.missingCount, p.requiredCount),
            style: AppType.corpoForte,
          ),
        ),
      ],
      if (respond) ...[
        const SizedBox(height: AppSpace.s16),
        _support(d, notes),
      ],
      const SizedBox(height: AppSpace.s24),
      sheet,
    ];
  }

  Widget _support(RequestDetail d, List<(IconData, String)> notes) {
    final muted = AppType.corpoPequeno.copyWith(color: AppColors.tintaMedia);
    Widget note(
      IconData icon,
      String text, {
      Widget? trailing,
      double top = AppSpace.s8,
    }) => Padding(
      padding: EdgeInsets.only(top: top),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: AppSpace.s4 / 2),
            child: ExcludeSemantics(
              child: Icon(
                icon,
                size: AppSize.iconePequeno,
                color: AppColors.tintaMedia,
              ),
            ),
          ),
          const SizedBox(width: AppSpace.s8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(text, style: muted),
                ?trailing,
              ],
            ),
          ),
        ],
      ),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(RespondCopy.autosave, style: muted),
        for (final n in notes) note(n.$1, n.$2),
        note(
          Icons.info_outline,
          RespondCopy.whoSees(d.officeName),
          // Alinhado com o texto (sem o recuo próprio da ação); o alvo de 48
          // dá o ar, por isso a nota seguinte não soma padding.
          trailing: Align(
            alignment: AlignmentDirectional.centerStart,
            child: Transform.translate(
              offset: const Offset(-AppSpace.s4, 0),
              child: TextAction(
                label: RespondCopy.sharingLink,
                onPressed: () => context.go(AppRoutes.clientSharing),
              ),
            ),
          ),
        ),
        note(Icons.upload_file_outlined, RespondCopy.limits, top: 0),
      ],
    );
  }

  /// Grupo: `rotulo` `tintaMedia` + contagem, régua `fino`, itens com réguas
  /// entre eles (o último não leva).
  Widget _group(
    String title,
    String count,
    List<Widget> items, {
    bool boxFirst = false,
  }) {
    final children = <Widget>[];
    for (var i = 0; i < items.length; i++) {
      children.add(items[i]);
      // A caixa das condições não leva régua por baixo: tem o seu contorno.
      if (i < items.length - 1 && !(boxFirst && i == 0)) {
        children.add(const AppRule());
      }
    }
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
        ...children,
      ],
    );
  }

  // ---- Itens ----------------------------------------------------------------

  Widget _item(ResponseRow r, _Mode mode) {
    final id = r.requestItemId!;
    final isDoc = r.itemKind == ItemKind.document;
    final tasks = c.tasksFor(id);
    final loading = tasks.where((t) => t.active).length;
    final Widget? child = switch (mode) {
      _Mode.withdrawn => null,
      _Mode.sent => _readAnswer(r),
      _Mode.respond =>
        r.state == ItemResponseState.covered
            ? null
            : (isDoc
                  ? _docAnswer(r)
                  : DataAnswerField(
                      label: r.label ?? '',
                      draft: c.draftFor(id),
                    )),
    };
    return KeyedSubtree(
      key: ValueKey('item-$id'),
      child: Container(
        key: _keyOf(id),
        child: ResponseItem(
          label: r.label ?? '',
          itemKind: r.itemKind ?? ItemKind.document,
          state: r.state,
          fileCount: r.visibleFiles.length,
          loadingFiles: loading,
          hasError: c.missingItemIds.contains(id),
          mode: mode == _Mode.respond
              ? ResponseItemMode.respond
              : ResponseItemMode.read,
          focusNode: _focusOf(id),
          child: child,
        ),
      ),
    );
  }

  /// Item em leitura (enviado): ficheiros com "Apagar" ou o texto do Dado.
  Widget? _readAnswer(ResponseRow r) {
    if (r.state == ItemResponseState.removedByClient ||
        r.state == ItemResponseState.covered) {
      return null;
    }
    if (r.itemKind == ItemKind.data) {
      final text = r.textValue;
      return text == null ? null : SelectableText(text, style: AppType.corpo);
    }
    final files = [
      for (final f in r.visibleFiles)
        if (!f.removed) f,
    ];
    if (files.isEmpty) return null;
    return FileBox(
      reading: true,
      children: [
        for (var i = 0; i < files.length; i++)
          FileRow(
            key: ValueKey(files[i].linkId),
            name: files[i].name ?? '',
            isPdf: files[i].isPdf,
            phase: FileRowPhase.loaded,
            showTopRule: i > 0,
            meta:
                '${RespondCopy.fileType(files[i].mimeType, files[i].name)}'
                '${files[i].sizeBytes == null ? '' : ' · ${AppSizes.bytes(files[i].sizeBytes!)}'}'
                ' · ${AppDates.dateTimeUnbroken(files[i].addedAt)}',
            actions: [_deleteAction(files[i])],
          ),
      ],
    );
  }

  Widget _deleteAction(ResponseFile f) => TextAction(
    label: RespondCopy.delete,
    icon: Icons.delete_outline,
    semanticsLabel: '${RespondCopy.delete} ${f.name ?? ''}',
    onPressed: c.online && !c.isBusy(f.fileId)
        ? () => showDeleteSheet(context, c, f)
        : null,
  );

  /// Resposta de um Documento (ou das condições, com [ResponseRow.isConditions]):
  /// mensagens, caixa de ficheiros, sugestão ou controlos.
  Widget _docAnswer(ResponseRow r) {
    final itemId = r.requestItemId;
    final tasks = c.tasksFor(itemId);
    final rejected = [
      for (final t in tasks)
        if (t.phase == UploadPhase.rejected) t,
    ];
    final shown = [
      for (final t in tasks)
        if (t.phase != UploadPhase.rejected &&
            t.phase != UploadPhase.cancelled &&
            t.phase != UploadPhase.done)
          t,
    ];
    final files = r.visibleFiles;
    final suggestion = itemId == null ? null : c.suggestionFor(itemId);
    final canChange = c.canChangeFiles;
    final offlineReason = c.online ? null : RespondCopy.offlineReason;
    var slots = files.length + tasks.where((t) => t.holdsSlot).length;
    final hasBox = _keepBox(itemId, files.isNotEmpty || shown.isNotEmpty);
    // Enquanto a última linha recolhe, o contador mantém o valor anterior e
    // só muda quando a linha sai.
    if (_boxHeld.contains(itemId)) {
      slots = _lastSlots[itemId] ?? slots;
    } else {
      _lastSlots[itemId] = slots;
    }
    final empty = files.isEmpty && shown.isEmpty;

    final children = <Widget>[
      for (final t in rejected)
        _FieldMessage(
          RespondCopy.rejection(t.rejection!, t.name, c.filesPerItem),
        ),
      if (_itemErrors[itemId] != null) _FieldMessage(_itemErrors[itemId]!),
      if (_cameraDenied.contains(itemId))
        const InlineNotice(
          icon: Icons.no_photography_outlined,
          message: RespondCopy.cameraDenied,
          detail: RespondCopy.cameraDeniedDetail,
        ),
      if (hasBox)
        FileBox(
          key: ValueKey('box-$itemId'),
          children: [
            for (var i = 0; i < files.length; i++)
              _enter(
                files[i].linkId,
                _loadedRow(files[i], showRule: i > 0, enabled: canChange),
              ),
            for (var i = 0; i < shown.length; i++)
              _enter(
                shown[i].localId,
                _taskRow(shown[i], showRule: files.isNotEmpty || i > 0),
              ),
          ],
        ),
      if (!hasBox && suggestion != null)
        ArchiveSuggestionNotice(
          suggestion: suggestion,
          busy: c.isBusy(itemId!),
          enabled: canChange,
          disabledReason: offlineReason,
          onUse: () => _useSuggestion(itemId),
          onDismiss: () => c.dismissSuggestion(itemId),
        )
      else
        UploadControls(
          style: empty && !hasBox
              ? UploadControlsStyle.empty
              : UploadControlsStyle.add,
          count: slots,
          max: c.filesPerItem,
          enabled: canChange,
          disabledReason: offlineReason,
          onPick: () => _pick(itemId),
          onPhoto: () => _photo(itemId),
          onDrop: (f) => _add(itemId, f, null),
        ),
    ];
    return AnimatedSize(
      duration: AppMotion.resolve(context, AppMotion.base),
      curve: AppMotion.mudar,
      alignment: Alignment.topCenter,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var i = 0; i < children.length; i++) ...[
            if (i > 0) const SizedBox(height: AppSpace.s12),
            children[i],
          ],
        ],
      ),
    );
  }

  Widget _loadedRow(
    ResponseFile f, {
    required bool showRule,
    required bool enabled,
  }) {
    final name = f.name ?? '';
    final busy = c.isBusy(f.linkId);
    return FileRow(
      key: ValueKey(f.linkId),
      name: name,
      isPdf: f.isPdf,
      phase: FileRowPhase.loaded,
      showTopRule: showRule,
      loadedLabel: RespondCopy.loaded,
      meta: [
        RespondCopy.fileType(f.mimeType, f.name),
        if (f.sizeBytes != null) AppSizes.bytes(f.sizeBytes!),
        if (f.fromArchive) RespondCopy.fromDossier,
      ].join(' · '),
      actions: [
        TextAction(
          label: RespondCopy.replace,
          icon: Icons.swap_horiz,
          semanticsLabel: '${RespondCopy.replace} $name',
          onPressed: enabled && !busy ? () => _replace(f) : null,
        ),
        TextAction(
          label: RespondCopy.remove,
          icon: Icons.delete_outline,
          semanticsLabel: '${RespondCopy.remove} $name',
          loading: busy,
          onPressed: enabled ? () => _remove(f) : null,
        ),
      ],
    );
  }

  void _replace(ResponseFile f) {
    final row = c.rows.where((r) => r.files.any((x) => x.linkId == f.linkId));
    if (row.isEmpty) return;
    _pick(row.first.requestItemId, replacing: f);
  }

  Widget _taskRow(UploadTask t, {required bool showRule}) {
    final isPdf = t.name.toLowerCase().endsWith('.pdf');
    final key = ValueKey(t.localId);
    switch (t.phase) {
      case UploadPhase.failed:
        return FileRow(
          key: key,
          name: t.name,
          isPdf: isPdf,
          phase: FileRowPhase.failed,
          showTopRule: showRule,
          statusText: RespondCopy.failure(t.failure, online: c.online),
          actions: [
            if (t.canRetry)
              TextAction(
                label: RespondCopy.retry,
                icon: Icons.refresh,
                semanticsLabel: '${RespondCopy.retry} ${t.name}',
                onPressed: () => c.retry(t),
              ),
            TextAction(
              label: RespondCopy.remove,
              icon: Icons.delete_outline,
              semanticsLabel: '${RespondCopy.remove} ${t.name}',
              onPressed: () => c.dismiss(t),
            ),
          ],
        );
      case UploadPhase.preparing:
        return FileRow(
          key: key,
          name: t.name,
          isPdf: isPdf,
          phase: FileRowPhase.reducing,
          showTopRule: showRule,
          statusText: RespondCopy.reducing(t.originalSize),
          actions: [_cancelAction(t)],
        );
      default:
        final percent = (t.progress * 100).round();
        return FileRow(
          key: key,
          name: t.name,
          isPdf: isPdf,
          phase: FileRowPhase.uploading,
          showTopRule: showRule,
          progress: t.progress,
          statusText: RespondCopy.uploading(percent),
          actions: [_cancelAction(t)],
        );
    }
  }

  Widget _cancelAction(UploadTask t) => TextAction(
    label: RespondCopy.cancel,
    icon: Icons.close,
    semanticsLabel: '${RespondCopy.cancel} ${t.name}',
    onPressed: () => c.cancel(t),
  );

  /// Caixa das condições particulares (4.2): `papel` com régua, raio
  /// `controlo`, a primeira linha dos Documentos.
  Widget _conditionsBox(ResponseRow cond, int documents, _Mode mode) {
    final muted = AppType.corpoPequeno.copyWith(color: AppColors.tintaMedia);
    final answered = cond.state == ItemResponseState.answered;
    final loading = c.tasksFor(null).where((t) => t.active).length;
    Widget? child;
    if (mode == _Mode.respond) {
      child = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            answered
                ? RespondCopy.conditionsCovering(documents)
                : RespondCopy.conditionsHelp(documents),
            style: muted,
          ),
          const SizedBox(height: AppSpace.s12),
          _docAnswer(cond),
        ],
      );
    } else if (mode == _Mode.sent) {
      child = _readAnswer(cond);
    }
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpace.s16),
      child: Container(
        key: _keyOf('condicoes'),
        padding: const EdgeInsets.all(AppSpace.s16),
        decoration: BoxDecoration(
          color: mode == _Mode.respond ? AppColors.papel : AppColors.folha,
          borderRadius: AppRadius.controloBorda,
          border: Border.all(color: AppColors.regua, width: AppStroke.fino),
        ),
        child: ResponseItem(
          label: RespondCopy.conditionsTitle,
          state: cond.state,
          fileCount: cond.visibleFiles.length,
          natureLabel: RespondCopy.conditionsNature(documents),
          // Por responder: só "Documento · Opcional · em vez dos 4 documentos".
          statusText: answered || loading > 0 ? null : '',
          mode: mode == _Mode.respond
              ? ResponseItemMode.respond
              : ResponseItemMode.read,
          loadingFiles: loading,
          padding: EdgeInsets.zero,
          child: child,
        ),
      ),
    );
  }

  Widget _stages(RequestDetail d) {
    final dates = d.stageDates;
    return StageStrip(
      current: _stage.number,
      steps: [
        for (var i = 0; i < kStageCount; i++)
          StageStripStep(
            name: RespondCopy.stageName(RequestStage.values[i]),
            date: dates[i] == null ? null : AppDates.date(dates[i]!),
          ),
      ],
    );
  }
}

/// Erro de campo (2.1, 2.6 a 2.8): `error_outline` + `corpoPequeno` 600 `erro`.
class _FieldMessage extends StatelessWidget {
  const _FieldMessage(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      liveRegion: true,
      container: true,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(
            Icons.error_outline,
            size: AppSize.iconePequeno,
            color: AppColors.erro,
          ),
          const SizedBox(width: AppSpace.s8),
          Expanded(
            child: Text(
              text,
              style: AppType.corpoPequeno.copyWith(
                color: AppColors.erro,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
