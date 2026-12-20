import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/app_scope.dart';
import '../../../app/routes.dart';
import '../../../core/design/motion.dart';
import '../../../core/design/tokens.dart';
import '../../../core/design/typography.dart';
import '../../../core/widgets/widgets.dart';
import '../../notifications/presentation/client_frame.dart';
import '../application/insurance_form_controller.dart';
import '../domain/insurance_models.dart';
import 'insurance_nav_memory.dart';
import 'insurance_sheet.dart';
import 'insurances_copy.dart';
import 'insurances_page.dart';

/// "Adicionar seguro" (`/cliente/seguros/novo`, com `?tipo=` e
/// `?seguradora=` do atalho 6.1) e "Editar seguro"
/// (`/cliente/seguros/:id/editar`); 03-design, ecrã 4. Compacto: ecrã
/// inteiro sem colofão, "Guardar" no fluxo. Médio e largo: folha lateral
/// sobre a lista, com barra "Cancelar | Guardar".
class InsuranceFormPage extends StatefulWidget {
  const InsuranceFormPage({
    super.key,
    this.insuranceId,
    this.typeCode,
    this.insurer,
    this.insurerOther,
  });

  /// Edição; nulo = novo.
  final String? insuranceId;
  final String? typeCode;
  final String? insurer;

  /// O nome de "Outra" vindo do atalho 6.1 (só com [insurer] "Outra").
  final String? insurerOther;

  @override
  State<InsuranceFormPage> createState() => _InsuranceFormPageState();
}

class _InsuranceFormPageState extends State<InsuranceFormPage> {
  InsuranceFormController? _c;
  bool _missing = false;
  bool _focusDate = false;

  final _typeKey = GlobalKey();
  final _insurerKey = GlobalKey();
  final _day = FocusNode();
  final _otherFocus = FocusNode();
  final _premiumFocus = FocusNode();
  final _noteFocus = FocusNode();
  TextEditingController? _other;
  TextEditingController? _premium;
  TextEditingController? _note;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_c != null || _missing) return;
    final s = AppScope.of(context);
    final id = widget.insuranceId;
    _focusDate = InsuranceNavMemory.takeDateFocus(id);
    if (id == null) {
      _attach(
        InsuranceFormController.create(
          s.insurances,
          s.connectivity,
          typeCode: widget.typeCode,
          insurer: widget.insurer,
          insurerOther: widget.insurer == otherInsurerCode
              ? widget.insurerOther
              : null,
        ),
      );
      return;
    }
    final cached = s.insurances.byId(id);
    if (cached != null) {
      _attach(
        InsuranceFormController.edit(s.insurances, s.connectivity, cached),
      );
      return;
    }
    _missing = true;
    _loadForEdit(id);
  }

  /// Edição aberta por URL sem a lista lida: lê o seguro primeiro.
  Future<void> _loadForEdit(String id) async {
    final s = AppScope.of(context);
    try {
      final ins = await s.insurancesRepository.get(id);
      if (!mounted) return;
      setState(() {
        _missing = false;
        _attach(
          InsuranceFormController.edit(s.insurances, s.connectivity, ins),
        );
      });
    } on InsuranceFailure catch (f) {
      if (!mounted) return;
      if (f.kind == InsuranceFailureKind.notFound) {
        s.insurances.applyGone(id);
        context.go(AppRoutes.clientInsurances);
      } else {
        context.go(AppRoutes.clientInsurance(id));
      }
    }
  }

  void _attach(InsuranceFormController c) {
    _c = c..addListener(_onChange);
    _other = TextEditingController(text: c.insurerOther);
    _premium = TextEditingController(text: c.premium);
    _note = TextEditingController(text: c.note);
  }

  void _onChange() {
    final c = _c;
    if (c == null || !mounted) return;
    switch (c.phase) {
      case InsuranceFormPhase.saved:
        final id = c.saved!.id;
        final before = c.editing;
        if (before != null) InsuranceNavMemory.rememberBefore(before);
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) return;
          context.go(
            c.isEdit
                ? AppRoutes.clientInsurance(id)
                : AppRoutes.clientInsurances,
          );
        });
      case InsuranceFormPhase.gone:
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) context.go(AppRoutes.clientInsurances);
        });
      case InsuranceFormPhase.editing || InsuranceFormPhase.saving:
        break;
    }
  }

  @override
  void dispose() {
    _c?.removeListener(_onChange);
    _c?.dispose();
    _other?.dispose();
    _premium?.dispose();
    _note?.dispose();
    _day.dispose();
    _otherFocus.dispose();
    _premiumFocus.dispose();
    _noteFocus.dispose();
    super.dispose();
  }

  String get _backTo => widget.insuranceId == null
      ? AppRoutes.clientInsurances
      : AppRoutes.clientInsurance(widget.insuranceId!);

  void _cancel() => context.go(_backTo);

  Future<void> _save() async {
    final c = _c!;
    final saved = await c.save();
    if (saved != null || !mounted) return;
    final first = c.firstError;
    if (first == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      switch (first) {
        case InsuranceFormField.date:
          _day.requestFocus();
        case InsuranceFormField.insurerOther:
          _otherFocus.requestFocus();
        case InsuranceFormField.premium:
          _premiumFocus.requestFocus();
        case InsuranceFormField.note:
          _noteFocus.requestFocus();
        case InsuranceFormField.type || InsuranceFormField.insurer:
          final ctx =
              (first == InsuranceFormField.type ? _typeKey : _insurerKey)
                  .currentContext;
          if (ctx != null) {
            Scrollable.ensureVisible(
              ctx,
              alignment: 0.1,
              duration: AppMotion.resolve(context, AppMotion.lento),
              curve: AppMotion.mudar,
            );
          }
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final services = AppScope.of(context);
    final bp = AppBreakpoints.fromContext(context);
    final compact = bp == Breakpoint.compacto;
    final c = _c;
    final editId = widget.insuranceId;
    final title = editId == null
        ? InsurancesCopy.addTitle
        : InsurancesCopy.edit;

    if (!compact) {
      return InsurancesPage(
        overlay: c == null
            ? InsuranceSheet(
                title: title,
                onClose: _cancel,
                body: const SkeletonRows(count: 3),
              )
            : ListenableBuilder(
                listenable: Listenable.merge([c, services.connectivity]),
                builder: (context, _) => InsuranceSheet(
                  title: title,
                  onClose: c.isSaving ? () {} : _cancel,
                  body: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: _fields(context, c),
                  ),
                  bar: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      ..._notices(c),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: SecondaryButton(
                              label: InsurancesCopy.cancel,
                              expand: true,
                              onPressed: c.isSaving ? null : _cancel,
                            ),
                          ),
                          const SizedBox(width: AppSpace.s12),
                          Expanded(child: _saveButton(c, services, false)),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
      );
    }

    return ClientFrame(
      backLabel: editId == null
          ? InsurancesCopy.backToInsurances
          : (c?.editing?.typeName ?? InsurancesCopy.backToInsurances),
      backTo: _backTo,
      colophon: false,
      child: Padding(
        padding: const EdgeInsets.only(top: PageFrame.contentTop),
        child: c == null
            ? const SkeletonRows(count: 3)
            : ListenableBuilder(
                listenable: Listenable.merge([c, services.connectivity]),
                builder: (context, _) => Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Semantics(
                      header: true,
                      child: Text(title, style: AppType.tituloPara(bp)),
                    ),
                    const SizedBox(height: AppSpace.s32),
                    ..._fields(context, c),
                    const SizedBox(height: AppSpace.s24),
                    ..._notices(c),
                    _saveButton(c, services, true),
                    const SizedBox(height: AppSpace.s48),
                  ],
                ),
              ),
      ),
    );
  }

  Widget _saveButton(
    InsuranceFormController c,
    dynamic services,
    bool principal,
  ) {
    final online = AppScope.of(context).connectivity.online;
    return PrimaryButton(
      label: c.retrying ? InsurancesCopy.retry : InsurancesCopy.save,
      loading: c.isSaving,
      loadingLabel: InsurancesCopy.saving,
      expand: true,
      principal: principal,
      disabledReason: online ? null : InsurancesCopy.offlineSave,
      onPressed: c.canSave ? _save : null,
    );
  }

  /// "Corrija os 3 campos assinalados." e a falha a gravar, por cima do
  /// botão.
  List<Widget> _notices(InsuranceFormController c) => [
    if (c.errorCount > 0)
      Padding(
        padding: const EdgeInsets.only(bottom: AppSpace.s12),
        child: Semantics(
          liveRegion: true,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const ExcludeSemantics(
                child: Icon(
                  Icons.error_outline,
                  size: AppSize.iconePequeno,
                  color: AppColors.erro,
                ),
              ),
              const SizedBox(width: AppSpace.s8),
              Expanded(
                child: Text(
                  InsurancesCopy.fixErrors(c.errorCount),
                  style: AppType.corpoPequeno.copyWith(
                    fontWeight: FontWeight.w600,
                    color: AppColors.erro,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    if (c.saveError != null)
      Padding(
        padding: const EdgeInsets.only(bottom: AppSpace.s16),
        child: InlineNotice(
          kind: NoticeKind.erro,
          message: c.saveError == InsuranceSaveError.limit
              ? InsurancesCopy.limit
              : InsurancesCopy.saveFailed,
        ),
      ),
  ];

  List<Widget> _fields(BuildContext context, InsuranceFormController c) {
    final o = c.options;
    final inert = c.isSaving;
    String? err(InsuranceFormField f) {
      final e = c.errorOf(f);
      return e == null ? null : InsurancesCopy.fieldError(e, o);
    }

    String? shortcutText() {
      if (!c.fromShortcut) return null;
      final type = o?.type(c.typeCode)?.label ?? '';
      return c.prefilled.contains(InsuranceFormField.insurer)
          ? InsurancesCopy.shortcutFromPublic(type)
          : InsurancesCopy.shortcutFromOffice(type);
    }

    final shortcut = shortcutText();
    final ed = c.editing;
    return [
      if (shortcut != null) ...[
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const ExcludeSemantics(
              child: Icon(
                Icons.info_outline,
                size: AppSize.iconePequeno,
                color: AppColors.tintaMedia,
              ),
            ),
            const SizedBox(width: AppSpace.s8),
            Expanded(
              child: Text(
                shortcut,
                style: AppType.corpo.copyWith(color: AppColors.tintaMedia),
              ),
            ),
          ],
        ),
        const SizedBox(height: AppSpace.s24),
      ],
      KeyedSubtree(
        key: _typeKey,
        child: ChoiceField(
          label: InsurancesCopy.labelType,
          enabled: !inert,
          options: [
            for (final t in o?.types ?? const <InsuranceTypeOption>[])
              ChoiceOption(value: t.code, label: t.label),
            // Tipo desativado depois de registado: continua a ser o valor
            // deste seguro (o servidor mantém-no ao editar), sem entrar na
            // lista para novos.
            if (ed != null &&
                o != null &&
                !o.types.any((t) => t.code == ed.typeCode))
              ChoiceOption(value: ed.typeCode, label: ed.typeName),
          ],
          value: c.typeCode,
          highlighted: c.prefilled.contains(InsuranceFormField.type),
          errorText: err(InsuranceFormField.type),
          onChanged: c.setType,
        ),
      ),
      const SizedBox(height: AppSpace.s32),
      KeyedSubtree(
        key: _insurerKey,
        child: ChoiceField(
          label: InsurancesCopy.labelInsurer,
          enabled: !inert,
          searchable: true,
          searchLabel: InsurancesCopy.searchInsurer,
          pinnedLast: otherInsurerCode,
          options: [
            for (final i in o?.insurers ?? const <InsurerOption>[])
              ChoiceOption(
                value: i.code,
                label: i.label,
                listLabel: i.isOther
                    ? InsurancesCopy.insurerOtherListLabel
                    : null,
              ),
            if (ed != null &&
                o != null &&
                !o.insurers.any((i) => i.code == ed.insurer))
              ChoiceOption(value: ed.insurer, label: ed.insurerLabel),
          ],
          value: c.insurer,
          highlighted: c.prefilled.contains(InsuranceFormField.insurer),
          errorText: err(InsuranceFormField.insurer),
          onChanged: c.setInsurer,
        ),
      ),
      if (c.isOtherInsurer) ...[
        const SizedBox(height: AppSpace.s32),
        _BoxField(
          label: InsurancesCopy.labelInsurerOther,
          controller: _other!,
          focusNode: _otherFocus,
          enabled: !inert,
          error: err(InsuranceFormField.insurerOther),
          count: InsurancesCopy.count(
            collapseSpaces(c.insurerOther).runes.length,
            o?.insurerOtherMax ?? InsuranceOptions.defaultInsurerOtherMax,
          ),
          onChanged: c.setInsurerOther,
        ),
      ],
      const SizedBox(height: AppSpace.s32),
      DateTriple(
        label: InsurancesCopy.labelDate,
        helperText: InsurancesCopy.helperDate,
        note: InsurancesCopy.dateNote,
        day: c.day,
        month: c.month,
        year: c.year,
        enabled: !inert,
        dayFocusNode: _day,
        autofocusDay: _focusDate,
        errorText: err(InsuranceFormField.date),
        onDay: c.setDay,
        onMonth: c.setMonth,
        onYear: c.setYear,
      ),
      if (c.datePassed && c.errorOf(InsuranceFormField.date) == null) ...[
        const SizedBox(height: AppSpace.s12),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const ExcludeSemantics(
              child: Icon(
                Icons.warning_amber,
                size: AppSize.iconePequeno,
                color: AppColors.estadoPendente,
              ),
            ),
            const SizedBox(width: AppSpace.s8),
            Expanded(
              child: Semantics(
                liveRegion: true,
                child: Text(
                  InsurancesCopy.datePassed,
                  style: AppType.corpoPequeno.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
          ],
        ),
      ],
      const SizedBox(height: AppSpace.s32),
      _BoxField(
        label: InsurancesCopy.labelPremium,
        helper: InsurancesCopy.helperPremium,
        controller: _premium!,
        focusNode: _premiumFocus,
        enabled: !inert,
        error: err(InsuranceFormField.premium),
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        formatters: [FilteringTextInputFormatter.allow(RegExp('[0-9.,€ ]'))],
        suffix: '€',
        boxWidth: AppSize.colunaData,
        onChanged: c.setPremium,
      ),
      const SizedBox(height: AppSpace.s32),
      _BoxField(
        label: InsurancesCopy.labelNote,
        controller: _note!,
        focusNode: _noteFocus,
        enabled: !inert,
        error: err(InsuranceFormField.note),
        count: InsurancesCopy.count(
          c.note.trim().runes.length,
          o?.noteMax ?? InsuranceOptions.defaultNoteMax,
        ),
        minLines: 4,
        maxLines: 8,
        minHeight: AppSize.campoMensagem,
        onChanged: c.setNote,
      ),
    ];
  }
}

/// Caixa de texto com rótulo por cima (com "(opcional)" quando o rótulo o
/// traz), contagem "55 de 60" à direita do rótulo em `registo`, ajuda por
/// baixo do rótulo, sufixo ("€") e o erro por baixo com ícone.
class _BoxField extends StatelessWidget {
  const _BoxField({
    required this.label,
    required this.controller,
    required this.focusNode,
    required this.enabled,
    required this.onChanged,
    this.helper,
    this.error,
    this.count,
    this.suffix,
    this.keyboardType,
    this.formatters,
    this.minLines = 1,
    this.maxLines = 1,
    this.minHeight = AppSize.campo,
    this.boxWidth,
  });

  /// Largura só da caixa (rótulo, ajuda e erro ocupam a coluna).
  final double? boxWidth;
  final String label;
  final TextEditingController controller;
  final FocusNode focusNode;
  final bool enabled;
  final ValueChanged<String> onChanged;
  final String? helper;
  final String? error;
  final String? count;
  final String? suffix;
  final TextInputType? keyboardType;
  final List<TextInputFormatter>? formatters;
  final int minLines;
  final int maxLines;
  final double minHeight;

  @override
  Widget build(BuildContext context) {
    final hasError = error != null;
    const optional = ' (opcional)';
    final isOptional = label.endsWith(optional);
    final plain = isOptional
        ? label.substring(0, label.length - optional.length)
        : label;
    final multi = maxLines != 1;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Expanded(child: FieldLabel(plain, optional: isOptional)),
            if (count != null)
              Text(
                count!,
                style: AppType.registo.copyWith(color: AppColors.tintaTenue),
              ),
          ],
        ),
        if (helper != null) ...[
          const SizedBox(height: AppSpace.s4),
          Text(
            helper!,
            style: AppType.corpoPequeno.copyWith(color: AppColors.tintaMedia),
          ),
        ],
        const SizedBox(height: AppSpace.s8),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: ConstrainedBox(
            constraints: BoxConstraints(
              minHeight: minHeight,
              maxWidth: boxWidth ?? double.infinity,
            ),
            child: Semantics(
              label: plain,
              textField: true,
              child: TextField(
                controller: controller,
                focusNode: focusNode,
                enabled: enabled,
                minLines: minLines,
                maxLines: maxLines,
                keyboardType:
                    keyboardType ??
                    (multi ? TextInputType.multiline : TextInputType.text),
                textInputAction: multi
                    ? TextInputAction.newline
                    : TextInputAction.next,
                inputFormatters: formatters,
                onChanged: onChanged,
                style: AppType.corpo,
                cursorColor: AppColors.tinta,
                decoration: InputDecoration(
                  error: hasError ? const SizedBox.shrink() : null,
                  suffixIcon: suffix == null
                      ? null
                      : Padding(
                          padding: const EdgeInsetsDirectional.only(
                            end: AppSpace.s16,
                          ),
                          child: Center(
                            widthFactor: 1,
                            child: Text(
                              suffix!,
                              style: AppType.corpo.copyWith(
                                color: AppColors.tintaMedia,
                              ),
                            ),
                          ),
                        ),
                ),
              ),
            ),
          ),
        ),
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
                            error!,
                            style: AppType.corpoPequeno.copyWith(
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
