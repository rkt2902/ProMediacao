import 'package:material_ui/material_ui.dart';

import '../../../core/design/motion.dart';
import '../../../core/design/tokens.dart';
import '../../../core/design/typography.dart';
import '../../../core/widgets/widgets.dart';
import '../../extraction/extraction.dart' show knownInsurers;
import '../application/form_controller.dart';
import '../application/reading_payload.dart' show insurerKeyFor;
import '../domain/form_models.dart';
import 'coverage_table.dart' show PickList;
import 'sheet_copy.dart';

/// De onde veio um valor: o ficheiro, a página e a caixa (para "Ver").
class DocTarget {
  const DocTarget({
    required this.fileId,
    required this.fieldKey,
    this.page,
    this.box,
    this.docType,
    this.valueText,
  });

  final String fileId;
  final String fieldKey;
  final int? page;
  final FieldBox? box;
  final String? docType;

  /// Valor lido (para "NIF · valor lido 213 456 780").
  final String? valueText;
}

typedef ViewDocument = void Function(DocTarget target);

/// Ícone e cor do estado de um campo (24).
(IconData, Color) fieldStateIcon(FieldState s) => switch (s) {
  FieldState.readToConfirm ||
  FieldState.clientToConfirm => (Icons.pending_outlined, AppColors.tintaMedia),
  FieldState.confirmed => (Icons.check_circle, AppColors.tinta),
  FieldState.conflict => (Icons.call_split, AppColors.estadoPendente),
  FieldState.missing ||
  FieldState.invalidCandidate => (Icons.circle_outlined, AppColors.tintaMedia),
  FieldState.empty => (Icons.circle_outlined, AppColors.tintaTenue),
};

/// Linha de campo da ficha (03-design, ecrã 2): estado (ícone + palavra),
/// rótulo, valor num campo editável no sítio e, por baixo, de onde veio.
/// Os campos lidos não têm "Confirmar" aqui: confirmam-se na revisão final.
class FieldRow extends StatefulWidget {
  const FieldRow({
    super.key,
    required this.field,
    required this.form,
    required this.onView,
    this.focusNode,
    this.teach,
    this.associatedLabel,
    this.labelOverride,
  });

  final FormFieldRow field;
  final FormController form;
  final ViewDocument onView;
  final FocusNode? focusNode;

  /// Caixa "Encontrado nas condições particulares como…".
  final Widget? teach;

  /// Valor associado a partir de "Lido sem campo".
  final String? associatedLabel;

  /// Troca o rótulo (ex.: "Seguradora" em vez de "Seguradora atual").
  final String? labelOverride;

  @override
  State<FieldRow> createState() => _FieldRowState();
}

class _FieldRowState extends State<FieldRow> {
  late final TextEditingController _text = TextEditingController(
    text: widget.form.textOf(widget.field.fieldKey),
  );
  bool _pickerOpen = false;
  bool _otherInsurer = false;
  FocusNode? _ownFocus;
  FocusNode get _focus => widget.focusNode ?? (_ownFocus ??= FocusNode());

  @override
  void initState() {
    super.initState();
    _focus.addListener(_onFocus);
  }

  @override
  void didUpdateWidget(FieldRow old) {
    super.didUpdateWidget(old);
    if (old.focusNode != widget.focusNode) {
      (old.focusNode ?? _ownFocus)?.removeListener(_onFocus);
      _focus.addListener(_onFocus);
    }
    final t = widget.form.textOf(widget.field.fieldKey);
    if (!_focus.hasFocus && _text.text != t) _text.text = t;
  }

  @override
  void dispose() {
    _focus.removeListener(_onFocus);
    _ownFocus?.dispose();
    _text.dispose();
    super.dispose();
  }

  void _onFocus() {
    if (!_focus.hasFocus) widget.form.blur(widget.field.fieldKey);
  }

  FormFieldRow get f => widget.field;
  FormController get c => widget.form;

  bool get _multiline =>
      f.maxLen > 500 || _text.text.length > 40 || _text.text.contains('\n');

  @override
  Widget build(BuildContext context) {
    final state = f.state;
    final (icon, iconColor) = fieldStateIcon(state);
    final dur = AppMotion.resolve(context, AppMotion.base);
    final label = widget.labelOverride ?? f.label;
    final bp = AppBreakpoints.fromContext(context);
    final large = MediaQuery.textScalerOf(context).scale(10) > 11.5;
    final stacked = bp == Breakpoint.compacto || large;

    final labelBlock = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          label,
          style: AppType.rotulo.copyWith(color: AppColors.tintaMedia),
        ),
        if (f.required) Text(SheetCopy.required, style: AppType.registo),
      ],
    );

    final value = _value(context, state);
    final iconWidget = SizedBox(
      height: AppSize.campo,
      child: Center(
        child: AnimatedSwitcher(
          duration: dur,
          switchInCurve: AppMotion.mudar,
          child: Icon(
            icon,
            key: ValueKey(state),
            size: AppSize.icone,
            color: iconColor,
          ),
        ),
      ),
    );

    final Widget row = stacked
        ? Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  SizedBox(
                    height: AppType.rotulo.height! * AppType.rotulo.fontSize!,
                    child: Center(
                      child: Icon(icon, size: AppSize.icone, color: iconColor),
                    ),
                  ),
                ],
              ),
              const SizedBox(width: AppSpace.s12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Wrap(
                      spacing: AppSpace.s8,
                      crossAxisAlignment: WrapCrossAlignment.end,
                      children: [
                        Text(
                          label,
                          style: AppType.rotulo.copyWith(
                            color: AppColors.tintaMedia,
                          ),
                        ),
                        if (f.required)
                          Text(SheetCopy.required, style: AppType.registo),
                      ],
                    ),
                    const SizedBox(height: AppSpace.s8),
                    value,
                  ],
                ),
              ),
            ],
          )
        : Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              iconWidget,
              const SizedBox(width: AppSpace.s12),
              SizedBox(
                width: AppSize.colunaEstado,
                child: Padding(
                  padding: const EdgeInsets.only(top: AppSpace.s12),
                  child: labelBlock,
                ),
              ),
              const SizedBox(width: AppSpace.s12),
              Expanded(child: value),
            ],
          );

    return Semantics(
      container: true,
      label: _spoken(state, label),
      explicitChildNodes: true,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: AppSpace.s16),
        child: row,
      ),
    );
  }

  String _spoken(FieldState state, String label) {
    final parts = [
      label,
      if (f.required) SheetCopy.required,
      switch (state) {
        FieldState.missing => 'em falta',
        FieldState.readToConfirm || FieldState.clientToConfirm => 'a confirmar',
        FieldState.confirmed => 'confirmado',
        FieldState.conflict => 'em conflito',
        FieldState.invalidCandidate => 'valor lido inválido',
        FieldState.empty => '',
      },
    ];
    return parts.where((p) => p.isNotEmpty).join(', ');
  }

  Widget _value(BuildContext context, FieldState state) {
    final readOnly = !c.editable;
    final muted = AppType.corpoPequeno.copyWith(color: AppColors.tintaMedia);
    final children = <Widget>[];
    final key = f.fieldKey;

    if (state == FieldState.conflict) {
      children.add(ConflictChooser(field: f, form: c, onView: widget.onView));
    } else if (readOnly) {
      children.add(
        Padding(
          padding: const EdgeInsets.only(top: AppSpace.s12),
          child: SelectableText(
            f.hasValue ? f.value! : '—',
            style: AppType.corpo,
          ),
        ),
      );
    } else {
      final save = c.saveStateOf(key);
      final formErr = c.formatError(key);
      final textBox = AppTextBox(
        controller: _text,
        focusNode: _focus,
        semanticsLabel: widget.labelOverride ?? f.label,
        fill: state == FieldState.readToConfirm ? AppColors.realce : null,
        error:
            formErr ||
            save.phase == FieldSavePhase.failed ||
            (f.hasValue && f.valueValid == false),
        minLines: 1,
        maxLines: _multiline ? 6 : 1,
        onChanged: (t) => c.edit(key, t),
      );
      children.add(
        key == 'apolice.seguradora'
            ? _insurerChoice(context, state, textBox)
            : textBox,
      );
    }

    // Erros por baixo do campo.
    final errors = <String>[];
    if (state == FieldState.invalidCandidate) {
      final bad = f.invalidCandidates.first;
      errors.add(
        SheetCopy.invalidRead(
          bad.value,
          SheetCopy.formatError(f.validator, f.label),
        ),
      );
    } else if (!readOnly && state != FieldState.conflict) {
      if (c.formatError(key) || (f.hasValue && f.valueValid == false)) {
        errors.add(SheetCopy.formatError(f.validator, f.label));
      }
    }
    for (final e in errors) {
      children.add(_errorLine(e));
    }

    // Origem e estado.
    final origin = _originLine(context, state, muted);
    if (origin != null) children.add(origin);

    // Gravação.
    if (!readOnly && state != FieldState.conflict) {
      final save = _saveLine(context);
      if (save != null) children.add(save);
    }
    final fail = c.failureOf(key);
    if (fail != null) {
      children.add(
        _errorLine(SheetCopy.failure(fail, fallback: SheetCopy.confirmFailed)),
      );
    }
    if (widget.associatedLabel != null) {
      children.add(
        Padding(
          padding: const EdgeInsets.only(top: AppSpace.s4),
          child: Text(
            SheetCopy.associatedField(widget.associatedLabel!),
            style: muted,
          ),
        ),
      );
    }
    if (widget.teach != null) {
      children.add(
        Padding(
          padding: const EdgeInsets.only(top: AppSpace.s12),
          child: widget.teach,
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: children,
    );
  }

  /// D5: a seguradora escolhe-se de uma lista (`knownInsurers` + "Outra");
  /// escolhida, "Guardar para esta seguradora" passa a existir. "Outra" (ou um
  /// nome que a lista não conhece) volta a ser texto livre.
  Widget _insurerChoice(
    BuildContext context,
    FieldState state,
    Widget textBox,
  ) {
    final current = c.textOf(f.fieldKey);
    final free =
        _otherInsurer ||
        (current.trim().isNotEmpty && insurerKeyFor(current) == null);
    if (free) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          textBox,
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: TextAction(
              label: SheetCopy.insurerBackToList,
              icon: Icons.expand_more,
              onPressed: () => setState(() {
                _otherInsurer = false;
                _pickerOpen = true;
              }),
            ),
          ),
        ],
      );
    }
    final label = widget.labelOverride ?? f.label;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        AppPressable(
          onPressed: () => setState(() => _pickerOpen = !_pickerOpen),
          semanticsLabel:
              '$label, ${current.isEmpty ? SheetCopy.insurerChoose : current}',
          builder: (context, s) => Container(
            constraints: const BoxConstraints(minHeight: AppSize.campo),
            padding: const EdgeInsets.symmetric(horizontal: AppSpace.s16),
            decoration: BoxDecoration(
              color: state == FieldState.readToConfirm
                  ? AppColors.realce
                  : AppColors.folha,
              borderRadius: AppRadius.controloBorda,
              border: Border.all(
                color: AppColors.reguaForte,
                width: AppStroke.controlo,
              ),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    current.isEmpty ? SheetCopy.insurerChoose : current,
                    style: AppType.corpo.copyWith(
                      color: current.isEmpty
                          ? AppColors.tintaMedia
                          : AppColors.tinta,
                    ),
                  ),
                ),
                Icon(
                  _pickerOpen ? Icons.expand_less : Icons.expand_more,
                  size: AppSize.icone,
                ),
              ],
            ),
          ),
        ),
        if (_pickerOpen)
          Padding(
            padding: const EdgeInsets.only(top: AppSpace.s8),
            child: PickList(
              options: [
                for (final i in knownInsurers) (i.key, i.name),
                ('outra', SheetCopy.insurerOther),
              ],
              onPick: (key) {
                if (key == 'outra') {
                  setState(() {
                    _pickerOpen = false;
                    _otherInsurer = true;
                  });
                  _text.clear();
                  c.edit(f.fieldKey, '');
                  return;
                }
                final name = knownInsurers.firstWhere((i) => i.key == key).name;
                setState(() => _pickerOpen = false);
                _text.text = name;
                c.edit(f.fieldKey, name);
                c.flush(f.fieldKey);
              },
            ),
          ),
      ],
    );
  }

  Widget _errorLine(String text) => Padding(
    padding: const EdgeInsets.only(top: AppSpace.s8),
    child: Semantics(
      liveRegion: true,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Padding(
            padding: EdgeInsets.only(top: AppSpace.s4 / 2),
            child: Icon(
              Icons.error_outline,
              size: AppSize.iconePequeno,
              color: AppColors.erro,
            ),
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
    ),
  );

  DocTarget? _target() {
    if (f.sourceFileId != null) {
      return DocTarget(
        fileId: f.sourceFileId!,
        fieldKey: f.fieldKey,
        page: f.sourcePage,
        box: f.box,
        docType: f.sourceDocType,
        valueText: f.value,
      );
    }
    for (final cand in f.candidates) {
      if (cand.sourceFileId != null && cand.origin == FieldOrigin.documento) {
        return DocTarget(
          fileId: cand.sourceFileId!,
          fieldKey: f.fieldKey,
          page: cand.page,
          box: cand.box,
          docType: cand.sourceDocType,
          valueText: cand.value,
        );
      }
    }
    return null;
  }

  Widget _viewAction() {
    final t = _target();
    if (t == null) return const SizedBox.shrink();
    return TextAction(
      label: SheetCopy.view,
      icon: Icons.visibility_outlined,
      semanticsLabel:
          '${SheetCopy.view} ${SheetCopy.docTypeName(t.docType)} para ${f.label}',
      onPressed: () => widget.onView(t),
    );
  }

  Widget? _originLine(BuildContext context, FieldState state, TextStyle muted) {
    final strong = AppType.corpoPequeno.copyWith(
      fontWeight: FontWeight.w600,
      color: AppColors.tinta,
    );
    final doc = SheetCopy.docTypeName(f.sourceDocType);
    switch (state) {
      case FieldState.empty:
      case FieldState.conflict:
        return null;
      case FieldState.missing:
        return Padding(
          padding: const EdgeInsets.only(top: AppSpace.s8),
          child: Text(SheetCopy.missing, style: strong),
        );
      case FieldState.invalidCandidate:
        final bad = f.invalidCandidates.first;
        return Padding(
          padding: const EdgeInsets.only(top: AppSpace.s4),
          child: Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: AppSpace.s8,
            children: [
              Text(
                '${SheetCopy.readFromPage(SheetCopy.docTypeName(bad.sourceDocType), bad.page)}. '
                '${SheetCopy.invalidReadHelp}',
                style: muted,
              ),
              _viewAction(),
            ],
          ),
        );
      case FieldState.readToConfirm:
        final src = SheetCopy.readFromPage(doc, f.sourcePage);
        final extra = f.withoutValidation ? ' · ${SheetCopy.noValidation}' : '';
        return Padding(
          padding: const EdgeInsets.only(top: AppSpace.s8),
          child: Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: AppSpace.s8,
            children: [
              Text.rich(
                TextSpan(
                  style: muted,
                  children: [
                    TextSpan(text: SheetCopy.toConfirm, style: strong),
                    TextSpan(text: ' · $src$extra'),
                  ],
                ),
              ),
              _viewAction(),
            ],
          ),
        );
      case FieldState.clientToConfirm:
        return Padding(
          padding: const EdgeInsets.only(top: AppSpace.s8),
          child: Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: AppSpace.s8,
            children: [
              Text.rich(
                TextSpan(
                  style: muted,
                  children: [
                    TextSpan(text: SheetCopy.toConfirm, style: strong),
                    const TextSpan(text: ' · ${SheetCopy.fromClient}'),
                  ],
                ),
              ),
              TextAction(
                label: SheetCopy.confirm,
                icon: Icons.check,
                semanticsLabel: '${SheetCopy.confirm} ${f.label}',
                loading: c.isBusy(f.fieldKey),
                loadingLabel: SheetCopy.confirm,
                onPressed: c.canConfirm ? () => c.confirm(f.fieldKey) : null,
              ),
            ],
          ),
        );
      case FieldState.confirmed:
        final origin = f.chosen
            ? SheetCopy.chosenByMediator
            : f.origin == FieldOrigin.documento
            ? SheetCopy.readFromPage(doc, f.sourcePage)
            : SheetCopy.originLine(f, (_) => '');
        return Padding(
          padding: const EdgeInsets.only(top: AppSpace.s8),
          child: Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: AppSpace.s8,
            children: [
              Text('${SheetCopy.confirmed} · $origin', style: muted),
              if (f.origin == FieldOrigin.documento) _viewAction(),
            ],
          ),
        );
    }
  }

  Widget? _saveLine(BuildContext context) {
    final s = c.saveStateOf(f.fieldKey);
    final dur = AppMotion.resolve(context, AppMotion.rapido);
    final Widget? line = switch (s.phase) {
      FieldSavePhase.idle => null,
      FieldSavePhase.editing || FieldSavePhase.saving => Text(
        SheetCopy.saving,
        key: const ValueKey('saving'),
        style: AppType.registo,
      ),
      FieldSavePhase.saved => Row(
        key: const ValueKey('saved'),
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(
            Icons.check_circle,
            size: AppSize.iconePequeno,
            color: AppColors.tintaTenue,
          ),
          const SizedBox(width: AppSpace.s4),
          Flexible(
            child: Text(
              SheetCopy.savedAt(s.savedAt ?? DateTime.now()),
              style: AppType.registo,
            ),
          ),
        ],
      ),
      FieldSavePhase.pending => Row(
        key: const ValueKey('pending'),
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(
            Icons.cloud_off,
            size: AppSize.iconePequeno,
            color: AppColors.tintaMedia,
          ),
          const SizedBox(width: AppSpace.s4),
          Text(
            SheetCopy.pendingSave,
            style: AppType.corpoPequeno.copyWith(color: AppColors.tintaMedia),
          ),
        ],
      ),
      FieldSavePhase.failed => Wrap(
        key: const ValueKey('failed'),
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: AppSpace.s8,
        children: [
          Text(
            s.failure?.limit != null
                ? SheetCopy.tooLong(s.failure!.limit!)
                : SheetCopy.saveFailed,
            style: AppType.corpoPequeno.copyWith(
              color: AppColors.erro,
              fontWeight: FontWeight.w600,
            ),
          ),
          if (s.failure?.limit == null)
            TextAction(
              label: SheetCopy.retry,
              icon: Icons.refresh,
              onPressed: c.online ? () => c.flush(f.fieldKey) : null,
            ),
        ],
      ),
    };
    if (line == null) return null;
    return Padding(
      padding: const EdgeInsets.only(top: AppSpace.s4),
      child: Semantics(
        liveRegion: true,
        child: AnimatedSwitcher(
          duration: dur,
          switchInCurve: AppMotion.mudar,
          child: line,
        ),
      ),
    );
  }
}

/// Em conflito (3.8): caixa `folha` com contorno `estadoPendente` e uma opção
/// por valor, com a sua origem e "Ver", mais "Escrever outro valor". Escolher
/// confirma ("Escolhido pelo mediador").
class ConflictChooser extends StatefulWidget {
  const ConflictChooser({
    super.key,
    required this.field,
    required this.form,
    required this.onView,
    this.compactCrop = false,
  });

  final FormFieldRow field;
  final FormController form;
  final ViewDocument onView;
  final bool compactCrop;

  @override
  State<ConflictChooser> createState() => _ConflictChooserState();
}

class _ConflictChooserState extends State<ConflictChooser> {
  bool _other = false;
  final TextEditingController _text = TextEditingController();

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  String _origin(FormCandidate c) {
    if (c.origin == FieldOrigin.cliente) return SheetCopy.fromClient;
    final detail = c.label == null ? '' : ' · «${c.label}»';
    return '${SheetCopy.readFromPage(SheetCopy.docTypeName(c.sourceDocType), c.page)}$detail';
  }

  @override
  Widget build(BuildContext context) {
    final f = widget.field;
    final c = widget.form;
    final muted = AppType.corpoPequeno.copyWith(color: AppColors.tintaMedia);
    final options = f.conflictOptions;
    final busy = c.isBusy(f.fieldKey);
    final enabled = c.canConfirm && !busy;
    return Semantics(
      container: true,
      label:
          '${f.label}: ${SheetCopy.conflictTitle} '
          '${SheetCopy.conflictBody.trim()}',
      child: Container(
        decoration: BoxDecoration(
          color: AppColors.folha,
          borderRadius: AppRadius.controloBorda,
          border: Border.all(
            color: AppColors.estadoPendente,
            width: AppStroke.controlo,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.all(AppSpace.s12),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Padding(
                    padding: EdgeInsets.only(top: AppSpace.s4 / 2),
                    child: Icon(
                      Icons.call_split,
                      size: AppSize.iconePequeno,
                      color: AppColors.estadoPendente,
                    ),
                  ),
                  const SizedBox(width: AppSpace.s12),
                  Expanded(
                    child: Text.rich(
                      TextSpan(
                        style: AppType.corpo,
                        children: [
                          const TextSpan(
                            text: SheetCopy.conflictTitle,
                            style: TextStyle(fontWeight: FontWeight.w700),
                          ),
                          const TextSpan(text: SheetCopy.conflictBody),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
            for (final cand in options) ...[
              const AppRule(),
              _OptionRow(
                selected: false,
                enabled: enabled,
                onTap: () => c.choose(f.fieldKey, cand.id),
                semanticsLabel: '${cand.value}, ${_origin(cand)}',
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(cand.value, style: AppType.corpoForte),
                    Wrap(
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: AppSpace.s8,
                      children: [
                        Text(_origin(cand), style: muted),
                        if (cand.sourceFileId != null)
                          TextAction(
                            label: SheetCopy.view,
                            icon: Icons.visibility_outlined,
                            semanticsLabel:
                                '${SheetCopy.view} ${_origin(cand)}',
                            onPressed: () => widget.onView(
                              DocTarget(
                                fileId: cand.sourceFileId!,
                                fieldKey: f.fieldKey,
                                page: cand.page,
                                box: cand.box,
                                docType: cand.sourceDocType,
                                valueText: cand.value,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
            const AppRule(),
            _OptionRow(
              selected: _other,
              enabled: c.canConfirm,
              onTap: () => setState(() => _other = true),
              semanticsLabel: SheetCopy.writeOther,
              child: _other
                  ? Padding(
                      padding: const EdgeInsets.only(right: AppSpace.s12),
                      child: AppTextBox(
                        controller: _text,
                        semanticsLabel: SheetCopy.writeOther,
                        onChanged: (t) => c.edit(f.fieldKey, t),
                      ),
                    )
                  : Text(SheetCopy.writeOther, style: AppType.corpo),
            ),
          ],
        ),
      ),
    );
  }
}

class _OptionRow extends StatelessWidget {
  const _OptionRow({
    required this.selected,
    required this.enabled,
    required this.onTap,
    required this.child,
    required this.semanticsLabel,
  });

  final bool selected;
  final bool enabled;
  final VoidCallback onTap;
  final Widget child;
  final String semanticsLabel;

  @override
  Widget build(BuildContext context) {
    return AppPressable(
      onPressed: enabled ? onTap : null,
      borderRadius: BorderRadius.zero,
      semanticsLabel: semanticsLabel,
      selected: selected,
      builder: (context, s) => ConstrainedBox(
        constraints: const BoxConstraints(minHeight: AppSize.alvoMinimo),
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpace.s12,
            vertical: AppSpace.s8,
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.only(top: AppSpace.s4),
                child: Container(
                  width: AppSize.iconePequeno,
                  height: AppSize.iconePequeno,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: enabled ? AppColors.reguaForte : AppColors.regua,
                      width: AppStroke.controlo,
                    ),
                  ),
                  alignment: Alignment.center,
                  child: selected
                      ? Container(
                          width: AppSpace.s8,
                          height: AppSpace.s8,
                          decoration: const BoxDecoration(
                            color: AppColors.tinta,
                            shape: BoxShape.circle,
                          ),
                        )
                      : null,
                ),
              ),
              const SizedBox(width: AppSpace.s12),
              Expanded(child: child),
            ],
          ),
        ),
      ),
    );
  }
}
