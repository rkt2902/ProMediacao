import 'package:material_ui/material_ui.dart';

import '../../../core/design/motion.dart';
import '../../../core/design/tokens.dart';
import '../../../core/design/typography.dart';
import '../../../core/widgets/widgets.dart';
import '../../client_requests/presentation/file_row.dart';
import '../../requests/domain/request_models.dart';
import '../../requests/domain/response_models.dart';
import '../application/reading_session.dart';
import '../application/review_controller.dart';
import '../domain/review_failure.dart';
import '../domain/review_models.dart';
import '../../../core/format/dates.dart';
import 'sheet_copy.dart';

/// "Enviado com aviso: a foto pode estar desfocada (Traseira.jpg)." + o
/// registo de quando foi enviada com «Enviar assim» (2.12). Só existe para
/// avisos de dúvida.
class SendWarningMark extends StatelessWidget {
  const SendWarningMark({super.key, required this.warning, this.at});

  /// "a foto pode estar desfocada (Traseira.jpg)".
  final String warning;
  final DateTime? at;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      container: true,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Padding(
            padding: EdgeInsets.only(top: AppSpace.s4 / 2),
            child: Icon(
              Icons.warning_amber,
              size: AppSize.iconePequeno,
              color: AppColors.estadoPendente,
            ),
          ),
          const SizedBox(width: AppSpace.s8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text.rich(
                  TextSpan(
                    style: AppType.corpoPequeno,
                    children: [
                      const TextSpan(
                        text: 'Enviado com aviso:',
                        style: TextStyle(fontWeight: FontWeight.w700),
                      ),
                      TextSpan(text: ' $warning.'),
                    ],
                  ),
                ),
                if (at != null)
                  Text(
                    SheetCopy.sentWithWarningAt(at!),
                    style: AppType.registo,
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Linha de leitura de um ficheiro (`FileRow`, 1): "A ler…", "Lido · 9
/// campos", falhas e "Ler de novo". Documentos sem leitura automática não
/// têm linha.
class FileReadingLine extends StatelessWidget {
  const FileReadingLine({
    super.key,
    required this.state,
    required this.canReadAgain,
    required this.onReadAgain,
    this.fileName = '',
  });

  final FileReadState? state;
  final bool canReadAgain;
  final VoidCallback onReadAgain;
  final String fileName;

  @override
  Widget build(BuildContext context) {
    final s = state;
    if (s == null || s.phase == FileReadPhase.noReading) {
      return const SizedBox.shrink();
    }
    final muted = AppType.corpoPequeno.copyWith(color: AppColors.tintaMedia);
    final (
      IconData icon,
      String text,
      TextStyle style,
      bool again,
    ) = switch (s.phase) {
      FileReadPhase.waiting => (
        Icons.schedule,
        SheetCopy.waitingToRead,
        muted,
        false,
      ),
      FileReadPhase.reading => (
        Icons.document_scanner_outlined,
        SheetCopy.reading,
        muted,
        false,
      ),
      FileReadPhase.read => (
        Icons.document_scanner_outlined,
        SheetCopy.readFields(s.fieldCount),
        AppType.corpoPequeno,
        true,
      ),
      FileReadPhase.failed => (
        Icons.image_not_supported_outlined,
        SheetCopy.readFailed,
        muted,
        true,
      ),
      FileReadPhase.illegible => (
        Icons.broken_image_outlined,
        s.mrzUnreadable ? SheetCopy.readIllegibleMrz : SheetCopy.readIllegible,
        AppType.corpoPequeno.copyWith(
          color: AppColors.erro,
          fontWeight: FontWeight.w600,
        ),
        true,
      ),
      FileReadPhase.health => (
        Icons.health_and_safety_outlined,
        SheetCopy.readHealth,
        muted,
        false,
      ),
      FileReadPhase.pendingSave => (
        Icons.cloud_off,
        SheetCopy.readPendingSave,
        muted,
        false,
      ),
      FileReadPhase.noReading => (Icons.circle, '', muted, false),
    };
    final iconColor = s.phase == FileReadPhase.illegible
        ? AppColors.erro
        : AppColors.tintaMedia;
    final dur = AppMotion.resolve(context, AppMotion.rapido);
    return Padding(
      padding: const EdgeInsets.only(top: AppSpace.s4),
      child: Wrap(
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: AppSpace.s12,
        children: [
          Semantics(
            liveRegion: true,
            child: AnimatedSwitcher(
              duration: dur,
              switchInCurve: AppMotion.mudar,
              layoutBuilder: startAlignedSwitcher,
              child: Row(
                key: ValueKey('${s.phase}-${s.fieldCount}-${s.mrzUnreadable}'),
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.only(top: AppSpace.s4 / 2),
                    child: Icon(
                      icon,
                      size: AppSize.iconePequeno,
                      color: iconColor,
                    ),
                  ),
                  const SizedBox(width: AppSpace.s8),
                  Flexible(child: Text(text, style: style)),
                ],
              ),
            ),
          ),
          if (again)
            TextAction(
              label: SheetCopy.readAgain,
              icon: Icons.refresh,
              semanticsLabel: '${SheetCopy.readAgain} $fileName',
              onPressed: canReadAgain ? onReadAgain : null,
            ),
        ],
      ),
    );
  }
}

/// Um ficheiro na revisão: ícone, nome, "Abrir" / "Descarregar", metadado e
/// a linha de leitura. Layout como o `FileRow` (por baixo em compacto e com
/// texto grande).
class ReviewFileRow extends StatelessWidget {
  const ReviewFileRow({
    super.key,
    required this.name,
    required this.isPdf,
    required this.phase,
    this.statusText,
    this.meta,
    this.actions = const [],
    this.reading,
    this.showTopRule = false,
  });

  final String name;
  final bool isPdf;
  final FileRowPhase phase;
  final String? statusText;
  final String? meta;
  final List<Widget> actions;
  final Widget? reading;
  final bool showTopRule;

  @override
  Widget build(BuildContext context) {
    final bp = AppBreakpoints.fromContext(context);
    final large = MediaQuery.textScalerOf(context).scale(10) > 11.5;
    final below = bp == Breakpoint.compacto || large;
    final removed = phase == FileRowPhase.removed;
    final failed = phase == FileRowPhase.failed;
    final icon = Icon(
      failed
          ? Icons.error_outline
          : removed
          ? Icons.delete_outline
          : (isPdf ? Icons.picture_as_pdf_outlined : Icons.image_outlined),
      size: AppSize.iconePequeno,
      color: failed ? AppColors.erro : AppColors.tintaMedia,
    );
    final Widget status = switch (phase) {
      FileRowPhase.failed => Text(
        statusText ?? '',
        style: AppType.corpoPequeno.copyWith(
          color: AppColors.erro,
          fontWeight: FontWeight.w600,
        ),
      ),
      FileRowPhase.expired => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(
            Icons.schedule,
            size: AppSize.iconePequeno,
            color: AppColors.tintaMedia,
          ),
          const SizedBox(width: AppSpace.s4),
          Flexible(
            child: Text(
              statusText ?? '',
              style: AppType.corpoPequeno.copyWith(color: AppColors.tintaMedia),
            ),
          ),
        ],
      ),
      FileRowPhase.removed => Text(statusText ?? '', style: AppType.registo),
      _ => Text(meta ?? '', style: AppType.registo),
    };
    final info = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Tooltip(
          message: name,
          excludeFromSemantics: true,
          child: Text(
            name,
            style: removed
                ? AppType.corpo.copyWith(color: AppColors.tintaMedia)
                : AppType.corpo,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            semanticsLabel: name,
          ),
        ),
        const SizedBox(height: AppSpace.s4),
        status,
        ?reading,
      ],
    );
    final actionWrap = Wrap(
      spacing: AppSpace.s8,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: actions,
    );
    final lead = Padding(
      padding: const EdgeInsets.only(top: AppSpace.s4),
      child: icon,
    );
    final body = below
        ? Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  lead,
                  const SizedBox(width: AppSpace.s8),
                  Expanded(child: info),
                ],
              ),
              if (actions.isNotEmpty)
                Padding(
                  padding: const EdgeInsetsDirectional.only(
                    start: AppSize.iconePequeno + AppSpace.s8,
                  ),
                  child: Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: actionWrap,
                  ),
                ),
            ],
          )
        : Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              lead,
              const SizedBox(width: AppSpace.s8),
              Expanded(child: info),
              if (actions.isNotEmpty) ...[
                const SizedBox(width: AppSpace.s12),
                actionWrap,
              ],
            ],
          );
    return Container(
      decoration: BoxDecoration(
        border: showTopRule
            ? const Border(
                top: BorderSide(color: AppColors.regua, width: AppStroke.fino),
              )
            : null,
      ),
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpace.s12,
        vertical: AppSpace.s8,
      ),
      child: body,
    );
  }
}

/// Item da revisão (03-design, ecrã 1): ícone de revisão (24), nome,
/// "natureza · estado · ficheiros" e, por baixo, a marca de aviso, os
/// ficheiros e as decisões. Nunca só ícone: o estado está sempre escrito.
class ReviewItem extends StatefulWidget {
  const ReviewItem({
    super.key,
    required this.review,
    required this.canDecide,
    required this.canRequestAgain,
    required this.busy,
    required this.onAccept,
    required this.onUndo,
    required this.onSaveReason,
    required this.onDontAsk,
    this.response,
    this.fileRows = const [],
    this.failure,
    this.suggestedReason,
    this.focusNode,
    this.currentUserName,
    this.warning,
    this.readOnly = false,
  });

  final ReviewItemRow review;
  final ResponseRow? response;
  final bool canDecide;
  final bool canRequestAgain;
  final bool busy;
  final ReviewFailure? failure;

  /// Motivo sugerido a partir da leitura (foto do verso ilegível, 4.20).
  final String? suggestedReason;
  final List<Widget> fileRows;
  final FocusNode? focusNode;
  final String? currentUserName;

  /// Marca "Enviado com aviso" (já com o texto).
  final Widget? warning;

  /// Etapa 4: sem decisões.
  final bool readOnly;

  final Future<ReviewFailure?> Function() onAccept;
  final Future<ReviewFailure?> Function() onUndo;
  final Future<ReviewFailure?> Function(String note) onSaveReason;
  final Future<ReviewFailure?> Function() onDontAsk;

  @override
  State<ReviewItem> createState() => _ReviewItemState();
}

class _ReviewItemState extends State<ReviewItem> {
  bool _editing = false;
  late final TextEditingController _note = TextEditingController();
  String? _noteError;
  bool _suggested = false;

  ReviewItemRow get r => widget.review;

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  void _openEditor() {
    final suggestion = widget.suggestedReason;
    if (r.note != null && r.note!.isNotEmpty) {
      _note.text = r.note!;
      _suggested = false;
    } else if (suggestion != null) {
      _note.text = suggestion;
      _suggested = true;
    } else {
      _note.clear();
      _suggested = false;
    }
    setState(() {
      _editing = true;
      _noteError = null;
    });
  }

  Future<void> _save() async {
    final invalid = ReviewController.validateNote(_note.text);
    if (invalid != null) {
      setState(
        () => _noteError = SheetCopy.failure(
          ReviewFailure(invalid, limit: ReviewController.noteMax),
          fallback: SheetCopy.decideFailed,
        ),
      );
      return;
    }
    final f = await widget.onSaveReason(_note.text.trim());
    if (!mounted) return;
    setState(() {
      if (f == null) {
        _editing = false;
        _noteError = null;
      } else {
        _noteError = SheetCopy.failure(f, fallback: SheetCopy.decideFailed);
      }
    });
  }

  String get _nature =>
      r.kind == ItemKind.data ? SheetCopy.natureData : SheetCopy.natureDocument;

  String get _state {
    if (r.covered) return SheetCopy.stateCovered;
    return switch (r.status) {
      ReviewStatus.porRever =>
        r.answered ? SheetCopy.stateToReview : SheetCopy.stateNoAnswer,
      ReviewStatus.aceite => SheetCopy.stateAccepted,
      ReviewStatus.pedidoDeNovo =>
        r.reopenPending
            ? SheetCopy.stateAskAgainPending
            : SheetCopy.stateAskedAgain,
    };
  }

  int get _files => (widget.response?.visibleFiles ?? const <ResponseFile>[])
      .where((f) => !f.removed)
      .length;

  (IconData, Color) get _icon {
    if (r.covered) return (Icons.remove_circle_outline, AppColors.tintaMedia);
    return switch (r.status) {
      ReviewStatus.porRever => (Icons.circle_outlined, AppColors.tintaMedia),
      ReviewStatus.aceite => (Icons.check_circle, AppColors.tinta),
      ReviewStatus.pedidoDeNovo => (Icons.replay, AppColors.tinta),
    };
  }

  @override
  Widget build(BuildContext context) {
    final dur = AppMotion.resolve(context, AppMotion.base);
    final (icon, iconColor) = _icon;
    final strongState = !r.covered && r.status != ReviewStatus.porRever;
    final stateText = _state;
    final fileSuffix = r.kind == ItemKind.document && _files > 0 && !r.covered
        ? ' · ${SheetCopy.plural(_files, 'ficheiro', 'ficheiros')}'
        : '';
    final header = Semantics(
      container: true,
      label:
          '${r.label}, ${_nature.toLowerCase()}, '
          '${stateText.toLowerCase()}'
          '${fileSuffix.replaceFirst(' ·', ',')}',
      excludeSemantics: true,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            height: AppType.corpoForte.height! * AppType.corpoForte.fontSize!,
            child: Center(
              child: AnimatedSwitcher(
                duration: dur,
                switchInCurve: AppMotion.mudar,
                child: Icon(
                  icon,
                  key: ValueKey('${r.status}-${r.covered}'),
                  size: AppSize.icone,
                  color: iconColor,
                ),
              ),
            ),
          ),
          const SizedBox(width: AppSpace.s12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  r.label,
                  style: r.covered
                      ? AppType.corpo.copyWith(color: AppColors.tintaMedia)
                      : AppType.corpoForte,
                ),
                const SizedBox(height: AppSpace.s4),
                AnimatedSwitcher(
                  duration: dur,
                  switchInCurve: AppMotion.mudar,
                  child: Text.rich(
                    key: ValueKey(stateText),
                    TextSpan(
                      style: AppType.corpoPequeno.copyWith(
                        color: AppColors.tintaMedia,
                      ),
                      children: [
                        TextSpan(text: '$_nature · '),
                        TextSpan(
                          text: stateText,
                          style: strongState
                              ? const TextStyle(
                                  fontWeight: FontWeight.w600,
                                  color: AppColors.tinta,
                                )
                              : null,
                        ),
                        TextSpan(text: fileSuffix),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );

    final body = <Widget>[];
    void gap([double h = AppSpace.s12]) => body.add(SizedBox(height: h));
    if (!r.covered) {
      if (widget.warning != null) {
        body.add(widget.warning!);
        gap();
      }
      final resp = widget.response;
      if (r.kind == ItemKind.data) {
        final text = resp?.textValue;
        if (text != null && text.trim().isNotEmpty) {
          body.add(SelectableText(text, style: AppType.corpo));
          body.add(
            Padding(
              padding: const EdgeInsets.only(top: AppSpace.s8),
              child: Text(
                SheetCopy.goesToForm(r.label),
                style: AppType.registo,
              ),
            ),
          );
          gap();
        }
      } else if (widget.fileRows.isNotEmpty) {
        body.add(FileBox(children: widget.fileRows));
        gap();
      }
      if (r.status == ReviewStatus.pedidoDeNovo && !_editing) {
        body.add(
          ReasonNote(
            label: widget.currentUserName == null
                ? SheetCopy.reasonOwn
                : 'Motivo de ${widget.currentUserName}',
            text: r.note ?? '',
            dateLabel: r.reopenedAt == null
                ? null
                : AppDates.dateTime(r.reopenedAt!),
          ),
        );
        gap();
      }
      if (!widget.readOnly) body.add(_decisions(context));
    }

    Widget content = Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpace.s24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          header,
          AnimatedSize(
            duration: dur,
            curve: AppMotion.entrar,
            alignment: Alignment.topCenter,
            child: body.isEmpty
                ? const SizedBox(width: double.infinity)
                : Padding(
                    padding: const EdgeInsetsDirectional.only(
                      start: AppSize.icone + AppSpace.s12,
                      top: AppSpace.s12,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      mainAxisSize: MainAxisSize.min,
                      children: body,
                    ),
                  ),
          ),
        ],
      ),
    );
    if (widget.focusNode != null) {
      content = Focus(
        focusNode: widget.focusNode,
        skipTraversal: true,
        child: content,
      );
    }
    return content;
  }

  Widget _decisions(BuildContext context) {
    final compact = AppBreakpoints.fromContext(context) == Breakpoint.compacto;
    final busy = widget.busy;
    final children = <Widget>[];
    if (_editing) {
      children.add(_editor(context));
    } else {
      switch (r.status) {
        case ReviewStatus.porRever:
          if (!r.answered && r.kind == ItemKind.data) break;
          final accept = SecondaryButton(
            label: SheetCopy.accept,
            icon: Icons.check,
            expand: compact,
            loading: busy,
            onPressed: widget.canDecide && r.answered ? _accept : null,
          );
          final again = SecondaryButton(
            label: SheetCopy.askAgain,
            icon: Icons.replay,
            expand: compact,
            onPressed: widget.canRequestAgain && !busy ? _openEditor : null,
          );
          children.add(
            compact
                ? Row(
                    children: [
                      Expanded(child: accept),
                      const SizedBox(width: AppSpace.s12),
                      Expanded(child: again),
                    ],
                  )
                : Wrap(
                    spacing: AppSpace.s12,
                    runSpacing: AppSpace.s12,
                    children: [accept, again],
                  ),
          );
        case ReviewStatus.aceite:
          children.add(
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: TextAction(
                label: SheetCopy.undo,
                icon: Icons.undo,
                loading: busy,
                loadingLabel: SheetCopy.undo,
                onPressed: widget.canDecide ? _undo : null,
              ),
            ),
          );
        case ReviewStatus.pedidoDeNovo:
          if (r.reopenPending) {
            children.add(
              Wrap(
                spacing: AppSpace.s8,
                children: [
                  TextAction(
                    label: SheetCopy.edit,
                    icon: Icons.edit_outlined,
                    onPressed: widget.canRequestAgain && !busy
                        ? _openEditor
                        : null,
                  ),
                  TextAction(
                    label: SheetCopy.dontAsk,
                    loading: busy,
                    loadingLabel: SheetCopy.dontAsk,
                    onPressed: widget.canRequestAgain
                        ? () => widget.onDontAsk()
                        : null,
                  ),
                ],
              ),
            );
          }
      }
    }
    final f = widget.failure;
    if (f != null && !_editing) {
      children.add(
        Padding(
          padding: const EdgeInsets.only(top: AppSpace.s8),
          child: Semantics(
            liveRegion: true,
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
                    SheetCopy.failure(f, fallback: SheetCopy.decideFailed),
                    style: AppType.corpoPequeno.copyWith(
                      color: AppColors.erro,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }
    if (children.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: children,
    );
  }

  Future<void> _accept() async {
    await widget.onAccept();
  }

  Future<void> _undo() async {
    await widget.onUndo();
  }

  Widget _editor(BuildContext context) {
    final compact = AppBreakpoints.fromContext(context) == Breakpoint.compacto;
    final busy = widget.busy;
    final save = SecondaryButton(
      label: SheetCopy.saveReason,
      loading: busy,
      loadingLabel: SheetCopy.saving,
      expand: compact,
      onPressed: _save,
    );
    final cancel = TextAction(
      label: SheetCopy.cancel,
      onPressed: busy ? null : () => setState(() => _editing = false),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        FieldLabel(SheetCopy.reasonLabel),
        const SizedBox(height: AppSpace.s8),
        AppTextBox(
          controller: _note,
          semanticsLabel: SheetCopy.reasonLabel,
          minLines: 4,
          maxLines: 8,
          minHeight: AppSize.campoMensagem,
          error: _noteError != null,
          onChanged: (_) {
            if (_noteError != null) setState(() => _noteError = null);
          },
        ),
        const SizedBox(height: AppSpace.s8),
        if (_noteError != null)
          Semantics(
            liveRegion: true,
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
                    _noteError!,
                    style: AppType.corpoPequeno.copyWith(
                      color: AppColors.erro,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
          )
        else
          Text(
            _suggested ? SheetCopy.reasonSuggested : SheetCopy.reasonHelp,
            style: AppType.corpoPequeno.copyWith(color: AppColors.tintaMedia),
          ),
        const SizedBox(height: AppSpace.s12),
        compact
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [save, cancel],
              )
            : Wrap(
                spacing: AppSpace.s12,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [save, cancel],
              ),
      ],
    );
  }
}
