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
import '../../insurances/presentation/insurance_shortcut.dart';
import '../../requests/application/answer_draft.dart';
import '../../requests/application/client_request_result.dart';
import '../../requests/application/file_upload.dart';
import '../../requests/application/request_public_context_controller.dart';
import '../../requests/application/respond_controller.dart';
import '../../requests/data/document_picker.dart';
import '../../requests/application/file_preparation.dart';
import '../../requests/domain/request_models.dart';
import '../../requests/domain/response_models.dart';
import 'archive_suggestion.dart';
import 'coverage_wish_field.dart';
import 'coverage_wishes.dart';
import 'data_answer_field.dart';
import 'file_row.dart';
import 'respond_bar.dart';
import 'respond_copy.dart';
import 'request_public_section.dart';
import 'respond_dialogs.dart';
import 'response_item.dart';
import 'upload_controls.dart';
import 'verification_copy.dart';
import 'verification_widgets.dart';
import '../../requests/application/upload_verification.dart';
import '../../requests/domain/reopen_models.dart';

enum _Mode { respond, sent, withdrawn }

/// Corpo do ecrã "Responder ao pedido" (03-design.md, ecrã 2): cabeça,
/// avisos, mensagem, secção "O que lhe pedem" com a folha de trabalho (itens
/// agrupados), etapas, e a barra fixa / margem lateral com "Enviar ao
/// escritório". Depois de enviado, com o acesso retirado ou com o pedido
/// fechado entretanto, o mesmo ecrã passa a leitura.
class RespondView extends StatefulWidget {
  const RespondView({
    super.key,
    required this.controller,
    this.toast,
    this.actions,
    this.made,
    this.publicContext,
  });

  /// 006b: a secção "Pedido público" e o aviso "Acesso dado a… Pedido feito."
  /// (nulo = pedido que não nasceu de uma escolha).
  final RequestPublicContextController? publicContext;

  final RespondController controller;

  /// "Pedido feito" (005a): o resultado do servidor, só quando se chegou
  /// aqui logo depois de pedir (1 tipo e 1 escritório); mostra o aviso uma
  /// só vez.
  final ClientRequestResult? made;

  /// Toast do fim das verificações (2.18); nulo = sem toast.
  final StatusToastController? toast;

  /// Liga a barra fixa ("Rever" na confirmação) aos itens.
  final RespondActions? actions;

  /// Barra fixa do compacto e do médio, para a moldura (nulo = sem barra).
  static Widget? bottomBar(
    BuildContext context,
    RespondController c, [
    RespondActions? actions,
  ]) {
    if (!c.canEdit || c.progress == null) return null;
    if (AppBreakpoints.fromContext(context) == Breakpoint.largo) return null;
    final (done, total) = progressOf(c);
    return RespondSummaryBar(
      done: done,
      total: total,
      summaryText: c.reopenMode ? VerifyCopy.resentSummary(done, total) : null,
      onSend: c.canSubmit ? () => showSendSheet(context, c, actions) : null,
      reason: sendReason(c),
    );
  }

  /// "3 de 6 respondidos"; nos itens pedidos de novo, "0 de 2 enviados de
  /// novo".
  static (int, int) progressOf(RespondController c) => c.reopenMode
      ? (c.reopenedItems.where((r) => r.ready).length, c.reopenedItems.length)
      : (c.progress!.answeredCount, c.progress!.requiredCount);

  /// A razão do botão desativado (design: "Faltam n itens.", sem ligação,
  /// ficheiros a enviar e a verificar, bloqueio com o item que precisa de
  /// outro ficheiro, D13).
  static String? sendReason(RespondController c) {
    if (c.canSubmit) return null;
    if (!c.online) return RespondCopy.reasonOffline;
    if (c.verifies && (c.hasActiveUploads || c.hasPendingVerifications)) {
      return VerifyCopy.reasonBusy(c.uploadingFileCount, c.verifyingFileCount);
    }
    final blocked = c.blockedItemIds;
    if (blocked.isNotEmpty) {
      return VerifyCopy.reasonBlocked(c.rowFor(blocked.first)?.label ?? '');
    }
    final uploadingItems = {
      for (final r in c.rows)
        if (c.tasksFor(r.requestItemId).any((t) => t.active)) r.requestItemId,
    };
    final missing = c.missingCount;
    if (c.hasActiveUploads && missing <= uploadingItems.length) {
      return RespondCopy.reasonUploading(c.uploadingFileCount);
    }
    if (missing > 0) return RespondCopy.reasonMissing(missing);
    return c.hasActiveUploads
        ? RespondCopy.reasonUploading(c.uploadingFileCount)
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
  final FocusNode _noticeFocus = FocusNode(
    debugLabel: 'aviso',
    skipTraversal: true,
  );
  _Mode? _lastMode;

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
  StreamSubscription<VerificationBatchDone>? _batchSub;

  RespondController get c => widget.controller;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _hydrated = true);
    widget.actions?.goTo = _goTo;
    _batchSub = c.verificationsDone.listen(_onBatchDone);
    _lastMode = _mode;
    c.addListener(_onControllerChange);
    widget.publicContext?.addListener(_onPublicContext);
  }

  void _onPublicContext() {
    if (mounted) setState(() {});
  }

  /// F3: depois de "Enviar", a página muda para "Enviado" com o aviso na
  /// cabeça; o scroll fica onde estava (no fim), por isso leva-se o aviso à
  /// vista e dá-se-lhe foco.
  void _onControllerChange() {
    final mode = _mode;
    final was = _lastMode;
    _lastMode = mode;
    if (was == _Mode.respond &&
        mode == _Mode.sent &&
        c.submitPhase == SubmitPhase.submitted) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _showNotice());
    }
  }

  void _showNotice() {
    if (!mounted) return;
    final ctx = _noticeKey.currentContext;
    if (ctx == null) return;
    Scrollable.ensureVisible(
      ctx,
      duration: scrollDuration(context),
      curve: Curves.easeInOutCubic,
      alignment: 0.1,
    ).then((_) {
      if (mounted) _noticeFocus.requestFocus();
    });
  }

  @override
  void dispose() {
    _batchSub?.cancel();
    c.removeListener(_onControllerChange);
    widget.publicContext?.removeListener(_onPublicContext);
    _noticeFocus.dispose();
    if (widget.actions?.goTo == _goTo) widget.actions?.goTo = null;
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

  /// O escritório recusou o pedido (6.3): só leitura, nada para responder.
  /// Vem do `get_request` e, nos pedidos nascidos de uma escolha, também do
  /// contexto público.
  bool get _refused =>
      c.refused || widget.publicContext?.context?.refusedAt != null;

  _Mode get _mode => (c.accessWithdrawn || _refused)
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

  /// O item está (em parte) dentro da janela visível.
  bool _visible(String? itemId) {
    final box = _keys[itemId ?? 'condicoes']?.currentContext
        ?.findRenderObject();
    if (box is! RenderBox || !box.attached || !box.hasSize) return false;
    final top = box.localToGlobal(Offset.zero).dy;
    return top + box.size.height > 0 && top < MediaQuery.sizeOf(context).height;
  }

  /// Fim de um conjunto de verificações (2.18): um só toast, só se demorou
  /// mais de 5 s e algum ficheiro acabou fora da janela visível.
  void _onBatchDone(VerificationBatchDone b) {
    final toast = widget.toast;
    if (toast == null || !mounted || !b.wasLong) return;
    var offscreen = false;
    for (final link in b.linkIds) {
      String? itemId;
      for (final r in c.rows) {
        if (r.files.any((f) => f.linkId == link)) itemId = r.requestItemId;
      }
      if (!_visible(itemId)) offscreen = true;
    }
    if (!offscreen) return;
    final attention = b.attentionItemIds.toSet().toList();
    if (attention.isEmpty) {
      toast.show(const StatusToastMessage(message: VerifyCopy.toastDone));
    } else {
      final first = attention.first;
      toast.show(
        StatusToastMessage(
          message: VerifyCopy.toastAttention(attention.length),
          icon: Icons.warning_amber,
          actionLabel: VerifyCopy.toastSee,
          onAction: () => _goTo(first ?? 'condicoes'),
        ),
      );
    }
  }

  Future<void> _keep(ResponseFile f) async {
    final failure = await c.keepFile(f.linkId);
    if (!mounted || failure == null) return;
    final row = c.rows.where((r) => r.files.any((x) => x.linkId == f.linkId));
    final itemId = row.isEmpty ? null : row.first.requestItemId;
    setState(() => _itemErrors[itemId] = RespondCopy.keepFailed);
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
    final byClient = d.origin == RequestOrigin.cliente;

    final column = Column(
      key: _columnKey,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        _head(d, bp, mode),
        ..._notices(d, mode),
        // 008: "Já tenho este seguro" (6.1), só no pedido concluído (etapa 4).
        if (_stage == RequestStage.sentToInsurers &&
            mode != _Mode.withdrawn) ...[
          const SizedBox(height: AppSpace.s32),
          InsuranceShortcut(typeCode: d.typeCode),
        ],
        // Pedido do escritório: a mensagem é para quem lê e vem antes da
        // lista; pedido da cliente: a sua nota é apoio e vem depois dela.
        if (d.message != null && !byClient) ...[
          const SizedBox(height: AppSpace.s32),
          MessageNote(
            label: RespondCopy.messageFrom(d.authorName),
            dateLabel: AppDates.dateTime(d.createdAt),
            text: d.message!,
          ),
        ],
        const SizedBox(height: AppSpace.s48),
        ..._asked(d, bp, mode),
        if (d.message != null && byClient) ...[
          const SizedBox(height: AppSpace.s32),
          MessageNote(
            label: RespondCopy.yourNote,
            dateLabel: AppDates.dateTime(d.createdAt),
            text: d.message!,
          ),
        ],
        const SizedBox(height: AppSpace.s48),
        const SectionHeader(title: RespondCopy.stages),
        const SizedBox(height: AppSpace.s24),
        _stages(d),
        const SizedBox(height: AppSpace.s48),
        if (widget.publicContext != null)
          RequestPublicSection(controller: widget.publicContext!),
      ],
    );

    if (!(wide && mode == _Mode.respond && c.progress != null)) return column;
    final (done, total) = RespondView.progressOf(c);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(width: AppSize.larguraLeitura, child: column),
        const SizedBox(width: AppSpace.s48),
        Expanded(
          child: StickyAside(
            boundsKey: _columnKey,
            child: RespondSideMargin(
              done: done,
              total: total,
              unit: c.reopenMode ? VerifyCopy.resentUnit : null,
              note: _marginNote(),
              missing: _missingItems(),
              onGoTo: _goTo,
              onSend: c.canSubmit
                  ? () => showSendSheet(context, c, widget.actions)
                  : null,
              reason: RespondView.sendReason(c),
            ),
          ),
        ),
      ],
    );
  }

  /// Pedido nascido de uma escolha: a nota da margem diz até quando o
  /// escritório confirma o prémio.
  String? _marginNote() {
    final p = widget.publicContext?.context;
    if (p == null || p.confirmed || p.refused || p.confirmUntil == null) {
      return null;
    }
    return RespondCopy.confirmAfterData(p.confirmUntil!);
  }

  /// Pela ordem da página: Documentos e depois Dados.
  List<MissingItem> _missingItems() {
    if (c.reopenMode) {
      return [
        for (final r in c.reopenedItems)
          if (!r.ready) MissingItem(r.requestItemId, r.label),
      ];
    }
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
          d.origin == RequestOrigin.cliente
              ? RespondCopy.toOffice(d.officeName)
              : RespondCopy.fromOffice(d.officeName),
          style: AppType.corpo.copyWith(color: AppColors.tintaMedia),
        ),
        const SizedBox(height: AppSpace.s4),
        Wrap(
          spacing: AppSpace.s12,
          runSpacing: AppSpace.s4,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            if (d.origin == RequestOrigin.cliente)
              const TagLabel(RespondCopy.byYou)
            else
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
                    // Recusado: o estado vive só no aviso, logo a seguir
                    // (polimento da 006b: a frase aparecia duas vezes).
                    if (!_refused || c.accessWithdrawn)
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
    final madePublic = widget.publicContext == null
        ? null
        : RequestPublicSection.madeNotice(widget.publicContext!);
    if (madePublic != null) notices.add(madePublic);
    if (widget.made != null && d.origin == RequestOrigin.cliente) {
      notices.add(
        InlineNotice(
          icon: Icons.check_circle_outline,
          message: RespondCopy.madeTitle(d.officeName),
          detail: RespondCopy.madeDetail,
        ),
      );
    }
    if (mode == _Mode.respond && c.reopenMode) {
      final n = c.reopenedItems.length;
      notices.add(
        InlineNotice(
          icon: Icons.replay,
          message: VerifyCopy.reopenedTitle(d.officeName, n),
          detail: VerifyCopy.reopenedDetailFor(n),
        ),
      );
    }
    final failure = c.submitFailure;
    final failed = c.submitPhase == SubmitPhase.failed && failure != null;

    if (mode == _Mode.withdrawn && _refused && !c.accessWithdrawn) {
      notices.add(
        InlineNotice(
          key: _noticeKey,
          icon: Icons.block,
          message: RespondCopy.refusedTitle,
          detail: RespondCopy.refusedDetail,
        ),
      );
    } else if (mode == _Mode.withdrawn) {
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
          Focus(
            focusNode: _noticeFocus,
            child: InlineNotice(
              key: _noticeKey,
              icon: Icons.check_circle_outline,
              message: at == null
                  ? 'Enviado ao escritório ${d.officeName}.'
                  : RespondCopy.sentTitle(d.officeName, at),
              detail: RespondCopy.sentDetail,
            ),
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
      }
      // Outras falhas: o erro vive dentro da folha de confirmação, aberta,
      // com "Tentar de novo" (nunca também na cabeça da página).
    }
    return [
      for (final n in notices) ...[const SizedBox(height: AppSpace.s32), n],
    ];
  }

  /// Secção "O que lhe pedem" / "O que enviou" com a folha de trabalho.
  List<Widget> _asked(RequestDetail d, Breakpoint bp, _Mode mode) {
    if (mode == _Mode.respond && c.reopenMode) return _askedReopened(d);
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

  /// Etapa 2 com itens pedidos de novo: "Pedido de novo" (folha de trabalho)
  /// e "Já enviado" (só leitura, no papel).
  List<Widget> _askedReopened(RequestDetail d) {
    final muted = AppType.corpoPequeno.copyWith(color: AppColors.tintaMedia);
    final reopened = c.reopenedItems;
    final ids = {for (final r in reopened) r.requestItemId};
    final done = [
      for (final r in c.rows)
        if (!r.isConditions && !ids.contains(r.requestItemId)) r,
    ];
    final at = d.documentsSentAt;
    Widget ruled(List<Widget> items) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var i = 0; i < items.length; i++) ...[
          if (i > 0) const AppRule(),
          items[i],
        ],
      ],
    );
    return [
      SectionHeader(title: VerifyCopy.reopenedSection),
      const SizedBox(height: AppSpace.s12),
      Semantics(
        liveRegion: true,
        child: Text(
          VerifyCopy.reopenedMissing(c.missingCount, reopened.length),
          style: AppType.corpoForte,
        ),
      ),
      const SizedBox(height: AppSpace.s16),
      Text(VerifyCopy.reopenedHelp, style: muted),
      const SizedBox(height: AppSpace.s24),
      WorkSheet(
        child: ruled([
          for (final r in reopened)
            if (c.rowFor(r.requestItemId) != null)
              _reopenedItem(c.rowFor(r.requestItemId)!, r),
        ]),
      ),
      const SizedBox(height: AppSpace.s48),
      SectionHeader(
        title: VerifyCopy.alreadySentSection,
        count:
            '${RespondCopy.itemsCount(done.length)}'
            '${at == null ? '' : ' · ${AppDates.dateTime(at)}'}',
      ),
      const SizedBox(height: AppSpace.s24),
      const AppRule(),
      ruled([for (final r in done) _item(r, _Mode.sent, collapsed: true)]),
    ];
  }

  /// Item pedido de novo: o motivo do mediador, o que foi enviado antes e os
  /// controlos de resposta.
  Widget _reopenedItem(ResponseRow r, ReopenedItem re) {
    final id = r.requestItemId!;
    final before = [
      for (final f in r.files)
        if (f.sent && f.name != null) f,
    ];
    final answer = r.itemKind == ItemKind.data
        ? _dataField(r, id)
        : _docAnswer(r);
    final muted = AppType.registo.copyWith(color: AppColors.tintaMedia);
    return KeyedSubtree(
      key: ValueKey('item-$id'),
      child: Container(
        key: _keyOf(id),
        child: ResponseItem(
          label: r.label ?? '',
          itemKind: r.itemKind ?? ItemKind.document,
          state: re.ready
              ? ItemResponseState.answered
              : ItemResponseState.toAnswer,
          fileCount: re.newFileCount,
          statusText: re.ready ? null : VerifyCopy.toSendAgain,
          focusNode: _focusOf(id),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              ReasonNote(
                label: VerifyCopy.reasonFrom(re.requestedByName),
                dateLabel: AppDates.dateTime(re.reopenedAt),
                text: re.note,
              ),
              if (before.isNotEmpty) ...[
                const SizedBox(height: AppSpace.s12),
                Text(
                  VerifyCopy.sentBefore([
                    for (final f in before) f.name!,
                  ], AppDates.date(before.last.addedAt)),
                  style: muted,
                ),
              ],
              const SizedBox(height: AppSpace.s12),
              answer,
            ],
          ),
        ),
      ),
    );
  }

  /// Dado: o campo de texto da 003 ou, nas coberturas pretendidas (9b), a
  /// lista com ideias e o texto livre.
  Widget _dataField(ResponseRow r, String id) {
    final wishes = CoverageWishes.forItem(
      typeCode: c.detail!.typeCode,
      label: r.label ?? '',
    );
    final draft = c.draftFor(id);
    return wishes == null
        ? DataAnswerField(label: r.label ?? '', draft: draft)
        : CoverageWishField(label: r.label ?? '', wishes: wishes, draft: draft);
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

  Widget _item(ResponseRow r, _Mode mode, {bool collapsed = false}) {
    final id = r.requestItemId!;
    final isDoc = r.itemKind == ItemKind.document;
    final tasks = c.tasksFor(id);
    final loading = tasks.where((t) => t.active).length;
    final Widget? child = switch (mode) {
      _Mode.withdrawn => null,
      _Mode.sent => collapsed ? null : _readAnswer(r),
      _Mode.respond =>
        r.state == ItemResponseState.covered
            ? null
            : (isDoc ? _docAnswer(r) : _dataField(r, id)),
    };
    final draft = !isDoc && mode == _Mode.respond ? c.draftFor(id) : null;
    Widget item(bool notSaved) => ResponseItem(
      label: r.label ?? '',
      itemKind: r.itemKind ?? ItemKind.document,
      state: r.state,
      fileCount: r.visibleFiles.length,
      loadingFiles: loading,
      hasError: c.missingItemIds.contains(id),
      notSaved: notSaved,
      statusText: mode == _Mode.respond && isDoc ? _statusText(r) : null,
      mode: mode == _Mode.respond
          ? ResponseItemMode.respond
          : ResponseItemMode.read,
      focusNode: _focusOf(id),
      child: child,
    );
    return KeyedSubtree(
      key: ValueKey('item-$id'),
      child: Container(
        key: _keyOf(id),
        child: draft == null
            ? item(false)
            : ListenableBuilder(
                listenable: draft,
                builder: (context, _) =>
                    item(draft.status == AnswerSaveStatus.failed),
              ),
      ),
    );
  }

  /// Linha de estado do item com a verificação (2.18): "A verificar · 1 de 2
  /// verificados", "Na fila para verificar", "Respondido · 1 ficheiro · com
  /// aviso". Nulo = a palavra de sempre.
  String? _statusText(ResponseRow r) {
    if (!c.verifies) return null;
    final s = c.summaryFor(r.requestItemId);
    if (s.uploading > 0) return null;
    if (s.verifying > 0) return VerifyCopy.verifyingOf(s.verified, s.total);
    if (s.queued > 0) {
      return s.verified == 0
          ? VerifyCopy.queued
          : VerifyCopy.verifyingOf(s.verified, s.total);
    }
    // "com aviso" só depois de "Manter esta" (a dúvida por decidir ainda
    // não é aviso).
    final kept = r.visibleFiles.any(
      (f) => c.verificationOf(f.linkId)?.phase == VerificationPhase.kept,
    );
    if (s.withWarning && kept && r.state == ItemResponseState.answered) {
      return '${RespondCopy.answered} · ${RespondCopy.files(r.visibleFiles.length)}'
          ' · ${VerifyCopy.answeredWithWarning}';
    }
    return null;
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
    // `.doc` antigo e Word sem imagens: "Não carregado", como um bloqueio.
    final notLoaded = [
      for (final t in tasks)
        if (t.phase == UploadPhase.rejected &&
            VerifyCopy.rejectionBlock(t.rejection!) != null)
          t,
    ];
    final rejected = [
      for (final t in tasks)
        if (t.phase == UploadPhase.rejected && !notLoaded.contains(t)) t,
    ];
    final shown = [
      for (final t in tasks)
        if (t.phase != UploadPhase.rejected &&
            t.phase != UploadPhase.cancelled &&
            t.phase != UploadPhase.done)
          t,
    ];
    // Nos itens pedidos de novo, o que foi enviado antes não se mostra aqui.
    final files = [
      for (final f in r.visibleFiles)
        if (!(c.reopenMode && f.sent)) f,
    ];
    final withdrawn = c.withdrawnFor(itemId);
    final flag = c.itemFlagOf(itemId);
    final suggestion = itemId == null ? null : c.suggestionFor(itemId);
    final canChange = c.canChangeFiles;
    final offlineReason = c.online ? null : RespondCopy.offlineReason;
    var slots = files.length + tasks.where((t) => t.holdsSlot).length;
    final hasBox = _keepBox(
      itemId,
      files.isNotEmpty ||
          shown.isNotEmpty ||
          withdrawn.isNotEmpty ||
          notLoaded.isNotEmpty,
    );
    // Enquanto a última linha recolhe, o contador mantém o valor anterior e
    // só muda quando a linha sai.
    if (_boxHeld.contains(itemId)) {
      slots = _lastSlots[itemId] ?? slots;
    } else {
      _lastSlots[itemId] = slots;
    }
    final empty =
        files.isEmpty &&
        shown.isEmpty &&
        withdrawn.isEmpty &&
        notLoaded.isEmpty;

    // Linhas: retirados primeiro, depois ficheiros e envios em curso.
    final rows = <Widget>[];
    void add(Object key, Widget Function(bool rule) build) {
      rows.add(_enter(key, build(rows.isNotEmpty)));
    }

    for (final w in withdrawn) {
      add(
        'wd-${w.name}-${w.at.microsecondsSinceEpoch}',
        (rule) => _withdrawnRow(w, itemId, rule),
      );
    }
    for (final t in notLoaded) {
      add(t.localId, (rule) => _notLoadedRow(t, itemId, rule));
    }
    final seenWord = <String>{};
    for (final f in files) {
      final origin = c.wordOriginOf(f.linkId);
      if (origin == null) {
        add(
          f.linkId,
          (rule) => _loadedRow(f, showRule: rule, enabled: canChange),
        );
      } else if (seenWord.add(origin.wordName)) {
        final group = [
          for (final g in files)
            if (c.wordOriginOf(g.linkId)?.wordName == origin.wordName) g,
        ];
        add(
          'word-${origin.wordName}-${group.first.linkId}',
          (rule) => _wordRow(
            origin.wordName,
            group,
            showRule: rule,
            enabled: canChange,
          ),
        );
      }
    }
    for (final t in shown) {
      add(t.localId, (rule) => _taskRow(t, showRule: rule));
    }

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
      if (hasBox) FileBox(key: ValueKey('box-$itemId'), children: rows),
      if (flag != null && itemId != null)
        ItemFlagBox(
          key: ValueKey('flag-$itemId'),
          flag: flag,
          enabled: canChange,
          onLoadSide: () => _pick(itemId),
          onKeep: () => c.keepItemFlag(itemId),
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

  String _meta(ResponseFile f) => [
    RespondCopy.fileType(f.mimeType, f.name),
    if (f.sizeBytes != null) AppSizes.bytes(f.sizeBytes!),
    if (c.verificationOf(f.linkId)?.ccSide case final side?)
      VerifyCopy.ccSide(side),
    if (f.fromArchive) RespondCopy.fromDossier,
  ].join(' · ');

  /// Passo da verificação de um ficheiro: palavra, ícone, cor e peso.
  ({String label, IconData icon, Color color, bool bold}) _step(
    VerificationPhase phase,
  ) => switch (phase) {
    VerificationPhase.queued => (
      label: VerifyCopy.queued,
      icon: Icons.schedule,
      color: AppColors.tintaTenue,
      bold: false,
    ),
    VerificationPhase.verifying || VerificationPhase.withdrawing => (
      label: VerifyCopy.verifying,
      icon: Icons.document_scanner_outlined,
      color: AppColors.tintaTenue,
      bold: false,
    ),
    VerificationPhase.verified => (
      label: VerifyCopy.verified,
      icon: Icons.check_circle,
      color: AppColors.tinta,
      bold: false,
    ),
    VerificationPhase.doubt => (
      label: VerifyCopy.doubtWaiting,
      icon: Icons.check_circle_outline,
      color: AppColors.tintaTenue,
      bold: false,
    ),
    VerificationPhase.kept => (
      label: VerifyCopy.withWarning,
      icon: Icons.warning_amber,
      color: AppColors.estadoPendente,
      bold: true,
    ),
    VerificationPhase.notRun => (
      label: RespondCopy.loaded,
      icon: Icons.check_circle_outline,
      color: AppColors.tintaTenue,
      bold: false,
    ),
  };

  Widget _loadedRow(
    ResponseFile f, {
    required bool showRule,
    required bool enabled,
  }) {
    final name = f.name ?? '';
    final busy = c.isBusy(f.linkId);
    final v = c.verificationOf(f.linkId);
    final step = v == null ? null : _step(v.phase);
    final phase = v?.phase;
    final settled =
        phase == null ||
        phase == VerificationPhase.verified ||
        phase == VerificationPhase.notRun ||
        phase == VerificationPhase.kept;
    Widget? below;
    if (phase == VerificationPhase.doubt) {
      below = DoubtBox(
        kind: v!.doubtKind,
        photo: v.isPhoto,
        enabled: enabled && !busy,
        keeping: v.marking,
        onReplace: () => _replace(f),
        onKeep: () => _keep(f),
      );
    } else if (phase == VerificationPhase.kept) {
      below = KeptLine(
        text: VerifyCopy.keptLine(
          v!.markedKind ?? v.doubtKind,
          photo: v.isPhoto,
        ),
      );
    } else if (v != null && v.scannedPdf && settled) {
      below = const InfoLine(text: VerifyCopy.scannedPdf);
    }
    final pending =
        phase == VerificationPhase.queued ||
        phase == VerificationPhase.verifying ||
        phase == VerificationPhase.withdrawing;
    return FileRow(
      key: ValueKey(f.linkId),
      name: name,
      isPdf: f.isPdf,
      phase: FileRowPhase.loaded,
      showTopRule: showRule,
      loadedLabel: step?.label ?? RespondCopy.loaded,
      loadedIcon: step?.icon ?? Icons.check_circle,
      loadedColor: step?.color ?? AppColors.tintaTenue,
      loadedBold: step?.bold ?? false,
      meta: _meta(f),
      extra: below,
      actions:
          phase == VerificationPhase.doubt ||
              phase == VerificationPhase.withdrawing
          ? const []
          : [
              if (!pending)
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

  /// Word (.docx) convertido no aparelho (2.16): uma linha com as imagens
  /// por baixo; o estado é o do conjunto.
  Widget _wordRow(
    String wordName,
    List<ResponseFile> group, {
    required bool showRule,
    required bool enabled,
  }) {
    final vs = [
      for (final g in group)
        if (c.verificationOf(g.linkId) != null) c.verificationOf(g.linkId)!,
    ];
    VerificationPhase? phase;
    FileVerification? doubt;
    if (vs.any(
      (v) =>
          v.phase == VerificationPhase.verifying ||
          v.phase == VerificationPhase.withdrawing,
    )) {
      phase = VerificationPhase.verifying;
    } else if (vs.any((v) => v.phase == VerificationPhase.queued)) {
      phase = VerificationPhase.queued;
    } else if (vs.any((v) => v.phase == VerificationPhase.doubt)) {
      phase = VerificationPhase.doubt;
      doubt = vs.firstWhere((v) => v.phase == VerificationPhase.doubt);
    } else if (vs.any((v) => v.phase == VerificationPhase.kept)) {
      phase = VerificationPhase.kept;
    } else if (vs.isNotEmpty &&
        vs.every((v) => v.phase == VerificationPhase.verified)) {
      phase = VerificationPhase.verified;
    } else if (vs.isNotEmpty) {
      phase = VerificationPhase.notRun;
    }
    final step = phase == null ? null : _step(phase);
    final busy = group.any((g) => c.isBusy(g.linkId));
    final sub = AppType.corpoPequeno.copyWith(color: AppColors.tintaMedia);
    final doubtFile = doubt == null
        ? null
        : group.firstWhere((g) => g.linkId == doubt!.linkId);
    return FileRow(
      key: ValueKey('word-$wordName-${group.first.linkId}'),
      name: wordName,
      isPdf: false,
      leadingIcon: Icons.description_outlined,
      phase: FileRowPhase.loaded,
      showTopRule: showRule,
      loadedLabel: step?.label ?? RespondCopy.loaded,
      loadedIcon: step?.icon ?? Icons.check_circle,
      loadedColor: step?.color ?? AppColors.tintaTenue,
      loadedBold: step?.bold ?? false,
      meta: 'DOCX · ${VerifyCopy.wordConverted(group.length)}',
      extra: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var i = 0; i < group.length; i++)
            Padding(
              padding: const EdgeInsets.only(bottom: AppSpace.s4),
              child: Row(
                children: [
                  const ExcludeSemantics(
                    child: Icon(
                      Icons.image_outlined,
                      size: AppSize.iconePequeno,
                      color: AppColors.tintaMedia,
                    ),
                  ),
                  const SizedBox(width: AppSpace.s8),
                  Flexible(
                    child: Text(
                      VerifyCopy.wordImage(
                        c.wordOriginOf(group[i].linkId)?.index ?? i,
                        group[i].sizeBytes == null
                            ? null
                            : AppSizes.bytes(group[i].sizeBytes!),
                        side: c.verificationOf(group[i].linkId)?.ccSide,
                      ),
                      style: sub,
                    ),
                  ),
                ],
              ),
            ),
          if (doubt != null && doubtFile != null) ...[
            const SizedBox(height: AppSpace.s8),
            DoubtBox(
              kind: doubt.doubtKind,
              photo: true,
              enabled: enabled && !busy,
              keeping: doubt.marking,
              onReplace: () => _replace(doubtFile),
              onKeep: () => _keep(doubtFile),
            ),
          ],
        ],
      ),
      actions: [
        TextAction(
          label: RespondCopy.remove,
          icon: Icons.delete_outline,
          semanticsLabel: '${RespondCopy.remove} $wordName',
          loading: busy,
          onPressed: enabled
              ? () async {
                  for (final g in group) {
                    await _remove(g);
                  }
                }
              : null,
        ),
      ],
    );
  }

  /// Ficheiro retirado por bloqueio (2.11): nome riscado, "Retirado" e, por
  /// baixo, o motivo, "Carregar outro" e a saída para o mediador.
  Widget _withdrawnRow(WithdrawnFile w, String? itemId, bool showRule) {
    final (icon, title, body) = VerifyCopy.block(w);
    return FileRow(
      key: ValueKey('wd-${w.name}-${w.at.microsecondsSinceEpoch}'),
      name: w.name,
      isPdf: w.name.toLowerCase().endsWith('.pdf'),
      struck: true,
      phase: FileRowPhase.loaded,
      showTopRule: showRule,
      meta: [
        RespondCopy.fileType(null, w.name),
        if (w.sizeBytes != null) AppSizes.bytes(w.sizeBytes!),
      ].join(' · '),
      loadedLabel: VerifyCopy.withdrawn,
      loadedIcon: Icons.block,
      loadedColor: AppColors.erro,
      loadedBold: true,
      extra: BlockBox(
        icon: icon,
        title: title,
        body: body,
        offersMediator: w.offersMediator,
        loadContacts: c.loadContacts,
        contacts: c.contacts,
        enabled: c.canChangeFiles,
        onLoadOther: () => _pick(itemId),
      ),
    );
  }

  /// `.doc` antigo e `.docx` sem imagens (2.16): nunca chegaram a subir.
  Widget _notLoadedRow(UploadTask t, String? itemId, bool showRule) {
    final (icon, title, body) = VerifyCopy.rejectionBlock(t.rejection!)!;
    return FileRow(
      key: ValueKey(t.localId),
      name: t.name,
      isPdf: false,
      leadingIcon: Icons.description_outlined,
      struck: true,
      phase: FileRowPhase.loaded,
      showTopRule: showRule,
      meta: [
        RespondCopy.fileType(null, t.name),
        if (t.originalSize != null) AppSizes.bytes(t.originalSize!),
      ].join(' · '),
      loadedLabel: VerifyCopy.notLoaded,
      loadedIcon: Icons.block,
      loadedColor: AppColors.erro,
      loadedBold: true,
      extra: BlockBox(
        icon: icon,
        title: title,
        body: body,
        enabled: c.canChangeFiles,
        onLoadOther: () => _pick(itemId),
      ),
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
          statusText: RespondCopy.preparing,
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
