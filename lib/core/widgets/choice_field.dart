import 'package:material_ui/material_ui.dart';

import '../design/motion.dart';
import '../design/tokens.dart';
import '../design/typography.dart';
import 'app_buttons.dart';
import 'app_pressable.dart';
import 'check_row.dart';
import 'folder_tab.dart';
import 'labeled_field.dart';
import 'text_box.dart';

/// Uma opção de um [ChoiceField].
class ChoiceOption {
  const ChoiceOption({
    required this.value,
    required this.label,
    this.group,
    this.listLabel,
  });

  final String value;
  final String label;

  /// Texto da opção na lista, quando difere do que fica no campo (008:
  /// "Outra (escrever o nome)" na lista, "Outra" no campo).
  final String? listLabel;

  /// Marca ou grupo: também se procura por ele.
  final String? group;
}

/// Campo de escolha (006a): rótulo por cima, caixa de `campo` 52 com o valor
/// escolhido e "Escolher" / "Alterar" à direita. Abre uma lista de rádios
/// (nada de texto livre): em compacto numa folha inferior (entra `lento`,
/// sai `base`), em médio e largo ancorada ao campo (opacidade `base`).
///
/// - [searchable]: caixa "Procurar" no topo da lista (só filtra; escolhe-se
///   sempre da lista).
/// - [onClear]: com resposta, a lista tem "{clearLabel}" no topo (campos
///   opcionais).
/// - [errorText] e [helperText] como em [LabeledField].
/// - Semântica: botão "{rótulo}, {valor}" (ou "sem resposta"); o erro é lido
///   com o campo.
class ChoiceField extends StatefulWidget {
  const ChoiceField({
    super.key,
    required this.label,
    required this.options,
    required this.value,
    required this.onChanged,
    this.helperText,
    this.errorText,
    this.optional = false,
    this.hideLabel = false,
    this.helperBelow = false,
    this.searchable = false,
    this.searchLabel = 'Procurar',
    this.onClear,
    this.clearLabel = 'Sem indicar',
    this.enabled = true,
    this.chooseLabel = 'Escolher',
    this.changeLabel = 'Alterar',
    this.cancelLabel = 'Cancelar',
    this.pinnedLast,
    this.highlighted = false,
  });

  final String label;
  final List<ChoiceOption> options;
  final String? value;
  final ValueChanged<String> onChanged;
  final String? helperText;
  final String? errorText;
  final bool optional;

  /// Sem rótulo visível (o título da secção já o diz). Continua na leitura de
  /// ecrã e na folha de escolha.
  final bool hideLabel;

  /// A ajuda vem por baixo do campo e não por cima.
  final bool helperBelow;
  final bool searchable;
  final String searchLabel;
  final VoidCallback? onClear;
  final String clearLabel;
  final bool enabled;
  final String chooseLabel;
  final String changeLabel;
  final String cancelLabel;

  /// Valor da opção que fica fixa no fim da lista, separada por uma régua
  /// `reguaForte` e sempre visível, mesmo com a lista a rolar ou filtrada
  /// (008: "Outra (escrever o nome)").
  final String? pinnedLast;

  /// Valor posto pela app e ainda não conferido: fundo `realce` (004a, 6.1).
  final bool highlighted;

  @override
  State<ChoiceField> createState() => _ChoiceFieldState();
}

class _ChoiceFieldState extends State<ChoiceField> {
  final _boxKey = GlobalKey();
  bool _open = false;

  String? get _valueLabel {
    for (final o in widget.options) {
      if (o.value == widget.value) return o.label;
    }
    return null;
  }

  Future<void> _openList() async {
    if (_open || !widget.enabled) return;
    final origin = FocusManager.instance.primaryFocus;
    setState(() => _open = true);
    void pick(NavigatorState nav, String? v) {
      nav.pop();
      if (v == null) {
        widget.onClear?.call();
      } else {
        widget.onChanged(v);
      }
    }

    final compact = AppBreakpoints.fromContext(context) == Breakpoint.compacto;
    if (compact) {
      final height = MediaQuery.sizeOf(context).height;
      await showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        useSafeArea: true,
        enableDrag: false,
        constraints: BoxConstraints(maxHeight: height * 0.85),
        backgroundColor: AppColors.folha,
        barrierColor: AppColors.veu,
        elevation: 0,
        shape: const RoundedRectangleBorder(
          borderRadius: AppRadius.folhaInferiorBorda,
        ),
        sheetAnimationStyle: AnimationStyle(
          duration: AppMotion.resolve(context, AppMotion.lento),
          curve: AppMotion.entrar,
          reverseDuration: AppMotion.resolve(context, AppMotion.base),
          reverseCurve: AppMotion.sair,
        ),
        builder: (sheet) => Padding(
          padding: EdgeInsets.only(
            bottom: MediaQuery.viewInsetsOf(sheet).bottom,
          ),
          child: _ChoiceList(
            title: widget.label,
            options: widget.options,
            value: widget.value,
            searchable: widget.searchable,
            searchLabel: widget.searchLabel,
            clearLabel: widget.onClear != null && widget.value != null
                ? widget.clearLabel
                : null,
            cancelLabel: widget.cancelLabel,
            pinnedLast: widget.pinnedLast,
            onPick: (v) => pick(Navigator.of(sheet), v),
            onCancel: () => Navigator.of(sheet).pop(),
          ),
        ),
      );
    } else {
      final box = _boxKey.currentContext?.findRenderObject() as RenderBox?;
      if (box == null) {
        setState(() => _open = false);
        return;
      }
      final topLeft = box.localToGlobal(Offset.zero);
      final rect = topLeft & box.size;
      final screen = MediaQuery.sizeOf(context);
      final below = screen.height - rect.bottom - AppSpace.s16;
      final above = rect.top - AppSpace.s16;
      final placeBelow = below >= 240 || below >= above;
      final room = (placeBelow ? below : above) - AppSpace.s4;
      final maxHeight = room.clamp(160.0, 360.0);
      await showGeneralDialog<void>(
        context: context,
        barrierDismissible: true,
        barrierLabel: MaterialLocalizations.of(
          context,
        ).modalBarrierDismissLabel,
        barrierColor: AppColors.nenhuma,
        transitionDuration: AppMotion.resolve(context, AppMotion.base),
        pageBuilder: (dialog, _, _) => Stack(
          children: [
            Positioned(
              left: rect.left,
              width: rect.width,
              top: placeBelow ? rect.bottom + AppSpace.s4 : null,
              bottom: placeBelow
                  ? null
                  : screen.height - rect.top + AppSpace.s4,
              child: ConstrainedBox(
                constraints: BoxConstraints(maxHeight: maxHeight),
                child: DecoratedBox(
                  decoration: const BoxDecoration(
                    borderRadius: AppRadius.controloBorda,
                    boxShadow: AppShadow.superficie,
                  ),
                  child: Material(
                    color: AppColors.folha,
                    shape: const RoundedRectangleBorder(
                      borderRadius: AppRadius.controloBorda,
                      side: BorderSide(
                        color: AppColors.reguaForte,
                        width: AppStroke.controlo,
                      ),
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: _ChoiceList(
                      title: null,
                      options: widget.options,
                      value: widget.value,
                      searchable: widget.searchable,
                      searchLabel: widget.searchLabel,
                      clearLabel: widget.onClear != null && widget.value != null
                          ? widget.clearLabel
                          : null,
                      cancelLabel: widget.cancelLabel,
                      pinnedLast: widget.pinnedLast,
                      onPick: (v) => pick(Navigator.of(dialog), v),
                      onCancel: null,
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
        transitionBuilder: (context, animation, _, child) => FadeTransition(
          opacity: CurvedAnimation(
            parent: animation,
            curve: AppMotion.entrar,
            reverseCurve: AppMotion.sair,
          ),
          child: child,
        ),
      );
    }
    if (mounted) setState(() => _open = false);
    if (origin != null && origin.context != null && origin.canRequestFocus) {
      origin.requestFocus();
    }
  }

  @override
  Widget build(BuildContext context) {
    final hasError = widget.errorText != null;
    final value = _valueLabel;
    final enabled = widget.enabled;
    final action = value == null ? widget.chooseLabel : widget.changeLabel;
    final spoken = [
      widget.label,
      value ?? 'sem resposta',
      if (hasError) widget.errorText!,
    ].join(', ');

    final box = AppPressable(
      onPressed: enabled ? _openList : null,
      semanticsLabel: spoken,
      builder: (context, s) => ConstrainedBox(
        key: _boxKey,
        constraints: const BoxConstraints(minHeight: AppSize.campo),
        child: AnimatedContainer(
          duration: AppMotion.resolve(context, AppMotion.rapido),
          curve: AppMotion.mudar,
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpace.s16,
            vertical: AppSpace.s12,
          ),
          decoration: BoxDecoration(
            color: widget.highlighted || (enabled && s.hovered)
                ? AppColors.realce
                : AppColors.folha,
            borderRadius: AppRadius.controloBorda,
            border: Border.all(
              color: hasError
                  ? AppColors.erro
                  : (enabled ? AppColors.reguaForte : AppColors.regua),
              width: AppStroke.controlo,
            ),
          ),
          child: Row(
            children: [
              Expanded(
                child: ExcludeSemantics(
                  child: Text(
                    value ?? '',
                    style: AppType.corpo.copyWith(
                      color: enabled ? AppColors.tinta : AppColors.tintaTenue,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: AppSpace.s12),
              ExcludeSemantics(
                child: Text(
                  action,
                  style: AppType.corpoPequeno.copyWith(
                    fontWeight: FontWeight.w600,
                    color: enabled ? AppColors.tinta : AppColors.tintaTenue,
                    decoration: TextDecoration.underline,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );

    final helper = Text(
      widget.helperText ?? '',
      style: AppType.corpoPequeno.copyWith(color: AppColors.tintaMedia),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (!widget.hideLabel) ...[
          FieldLabel(widget.label, optional: widget.optional),
          if (widget.helperText != null &&
              !hasError &&
              !widget.helperBelow) ...[
            const SizedBox(height: AppSpace.s4),
            helper,
          ],
          const SizedBox(height: AppSpace.s8),
        ],
        box,
        if (widget.helperText != null &&
            !hasError &&
            (widget.helperBelow || widget.hideLabel)) ...[
          const SizedBox(height: AppSpace.s8),
          helper,
        ],
        AnimatedSize(
          duration: AppMotion.resolve(context, AppMotion.base),
          curve: AppMotion.entrar,
          alignment: Alignment.topLeft,
          child: hasError
              ? Padding(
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
                            widget.errorText!,
                            style: AppType.corpoPequeno.copyWith(
                              fontWeight: FontWeight.w600,
                              color: AppColors.erro,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                )
              : const SizedBox(width: double.infinity),
        ),
      ],
    );
  }
}

/// A lista de rádios (folha inferior ou ancorada). [onPick] recebe o código
/// escolhido, ou `null` para "sem indicar".
class _ChoiceList extends StatefulWidget {
  const _ChoiceList({
    required this.title,
    required this.options,
    required this.value,
    required this.searchable,
    required this.searchLabel,
    required this.clearLabel,
    required this.cancelLabel,
    required this.onPick,
    required this.onCancel,
    this.pinnedLast,
  });

  final String? pinnedLast;

  final String? title;
  final List<ChoiceOption> options;
  final String? value;
  final bool searchable;
  final String searchLabel;
  final String? clearLabel;
  final String cancelLabel;
  final ValueChanged<String?> onPick;
  final VoidCallback? onCancel;

  @override
  State<_ChoiceList> createState() => _ChoiceListState();
}

class _ChoiceListState extends State<_ChoiceList> {
  final _search = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  ChoiceOption? get _pinned {
    final v = widget.pinnedLast;
    if (v == null) return null;
    for (final o in widget.options) {
      if (o.value == v) return o;
    }
    return null;
  }

  List<ChoiceOption> get _shown {
    final q = _query.trim().toLowerCase();
    final pinned = _pinned;
    final all = [
      for (final o in widget.options)
        if (o != pinned) o,
    ];
    if (q.isEmpty) return all;
    return [
      for (final o in all)
        if (o.label.toLowerCase().contains(q) ||
            (o.group?.toLowerCase().contains(q) ?? false))
          o,
    ];
  }

  @override
  Widget build(BuildContext context) {
    final shown = _shown;
    final pinned = _pinned;
    final rows = <Widget>[
      if (widget.clearLabel != null)
        CheckRow(
          radio: true,
          label: widget.clearLabel!,
          checked: false,
          onChanged: (_) => widget.onPick(null),
        ),
      for (final o in shown)
        CheckRow(
          radio: true,
          label: o.listLabel ?? o.label,
          checked: o.value == widget.value,
          onChanged: (_) => widget.onPick(o.value),
        ),
    ];
    final anchored = widget.title == null;
    return Semantics(
      scopesRoute: true,
      explicitChildNodes: true,
      namesRoute: true,
      label: widget.title ?? 'Lista de escolha',
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (!anchored)
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpace.s16,
                AppSpace.s24,
                AppSpace.s16,
                AppSpace.s12,
              ),
              child: Focus(
                autofocus: true,
                child: Semantics(
                  header: true,
                  child: Text(widget.title!, style: AppType.subtitulo),
                ),
              ),
            ),
          if (widget.searchable)
            Padding(
              padding: EdgeInsets.fromLTRB(
                AppSpace.s16,
                anchored ? AppSpace.s12 : 0,
                AppSpace.s16,
                AppSpace.s8,
              ),
              child: AppTextBox(
                controller: _search,
                semanticsLabel: widget.searchLabel,
                hint: widget.searchLabel,
                leadingIcon: Icons.search,
                onChanged: (v) => setState(() => _query = v),
              ),
            ),
          Flexible(
            child: shown.isEmpty && widget.clearLabel == null && pinned == null
                ? Padding(
                    padding: const EdgeInsets.all(AppSpace.s16),
                    child: Text(
                      'Nada encontrado.',
                      style: AppType.corpo.copyWith(
                        color: AppColors.tintaMedia,
                      ),
                    ),
                  )
                : ListView.separated(
                    shrinkWrap: true,
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpace.s16,
                    ),
                    itemCount: rows.length,
                    separatorBuilder: (_, _) => const AppRule(),
                    itemBuilder: (_, i) => rows[i],
                  ),
          ),
          if (pinned != null) ...[
            Container(height: AppStroke.controlo, color: AppColors.reguaForte),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: AppSpace.s16),
              child: CheckRow(
                radio: true,
                label: pinned.listLabel ?? pinned.label,
                checked: pinned.value == widget.value,
                onChanged: (_) => widget.onPick(pinned.value),
              ),
            ),
          ],
          if (!anchored)
            Padding(
              padding: const EdgeInsets.all(AppSpace.s16),
              child: SecondaryButton(
                label: widget.cancelLabel,
                expand: true,
                principal: true,
                onPressed: widget.onCancel,
              ),
            ),
        ],
      ),
    );
  }
}
