import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/app_scope.dart';
import '../../../app/routes.dart';
import '../../../core/design/tokens.dart';
import '../../../core/design/typography.dart';
import '../../../core/widgets/widgets.dart';
import '../../notifications/presentation/client_frame.dart';
import '../application/insurance_form_controller.dart';
import '../domain/insurance_models.dart';
import 'insurances_copy.dart';

/// "Adicionar seguro" (`/cliente/seguros/novo`, com `?tipo=` e
/// `?seguradora=` do atalho 6.1) e "Editar seguro"
/// (`/cliente/seguros/:id/editar`). PÁGINA MÍNIMA da F1: campos simples
/// ligados ao [InsuranceFormController] (gravar uma só vez, erros, limite,
/// offline). A F2 desenha-a pelos renders `form-*` (folha lateral em médio e
/// largo, `DateTriple`, "Outra" fixa no fim, frases de erro por campo).
class InsuranceFormPage extends StatefulWidget {
  const InsuranceFormPage({
    super.key,
    this.insuranceId,
    this.typeCode,
    this.insurer,
  });

  /// Edição; nulo = novo.
  final String? insuranceId;
  final String? typeCode;
  final String? insurer;

  @override
  State<InsuranceFormPage> createState() => _InsuranceFormPageState();
}

class _InsuranceFormPageState extends State<InsuranceFormPage> {
  InsuranceFormController? _c;
  bool _missing = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_c != null || _missing) return;
    final s = AppScope.of(context);
    final id = widget.insuranceId;
    if (id == null) {
      _attach(
        InsuranceFormController.create(
          s.insurances,
          s.connectivity,
          typeCode: widget.typeCode,
          insurer: widget.insurer,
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
  }

  void _onChange() {
    final c = _c;
    if (c == null || !mounted) return;
    switch (c.phase) {
      case InsuranceFormPhase.saved:
        final id = c.saved!.id;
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
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final bp = AppBreakpoints.fromContext(context);
    final c = _c;
    final editId = widget.insuranceId;
    return ClientFrame(
      backLabel: editId == null
          ? InsurancesCopy.backToInsurances
          : (c?.editing?.typeName ?? InsurancesCopy.backToInsurances),
      backTo: editId == null
          ? AppRoutes.clientInsurances
          : AppRoutes.clientInsurance(editId),
      colophon: false,
      child: Padding(
        padding: const EdgeInsets.only(top: PageFrame.contentTop),
        child: c == null
            ? const SkeletonRows(count: 3)
            : ListenableBuilder(
                listenable: c,
                builder: (context, _) => _form(context, c, bp),
              ),
      ),
    );
  }

  Widget _form(BuildContext context, InsuranceFormController c, Breakpoint bp) {
    final o = c.options;
    final inert = c.isSaving;
    String? err(InsuranceFormField f) {
      final e = c.errorOf(f);
      return e == null ? null : InsurancesCopy.fieldError(e, o);
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Semantics(
          header: true,
          child: Text(
            c.isEdit ? InsurancesCopy.edit : InsurancesCopy.add,
            style: AppType.tituloPara(bp),
          ),
        ),
        const SizedBox(height: AppSpace.s32),
        ChoiceField(
          label: InsurancesCopy.labelType,
          enabled: !inert,
          options: [
            for (final t in o?.types ?? const <InsuranceTypeOption>[])
              ChoiceOption(value: t.code, label: t.label),
          ],
          value: c.typeCode,
          errorText: err(InsuranceFormField.type),
          onChanged: c.setType,
        ),
        const SizedBox(height: AppSpace.s32),
        ChoiceField(
          label: InsurancesCopy.labelInsurer,
          enabled: !inert,
          searchable: true,
          options: [
            for (final i in o?.insurers ?? const <InsurerOption>[])
              ChoiceOption(value: i.code, label: i.label),
          ],
          value: c.insurer,
          errorText: err(InsuranceFormField.insurer),
          onChanged: c.setInsurer,
        ),
        if (c.isOtherInsurer) ...[
          const SizedBox(height: AppSpace.s32),
          _TextField(
            label: InsurancesCopy.labelInsurerOther,
            value: c.insurerOther,
            enabled: !inert,
            error: err(InsuranceFormField.insurerOther),
            onChanged: c.setInsurerOther,
          ),
        ],
        const SizedBox(height: AppSpace.s32),
        _TextField(
          label: InsurancesCopy.labelDay,
          value: c.day,
          enabled: !inert,
          onChanged: c.setDay,
        ),
        _TextField(
          label: InsurancesCopy.labelMonth,
          value: c.month,
          enabled: !inert,
          onChanged: c.setMonth,
        ),
        _TextField(
          label: InsurancesCopy.labelYear,
          value: c.year,
          enabled: !inert,
          error: err(InsuranceFormField.date),
          onChanged: c.setYear,
        ),
        Text(
          c.datePassed ? InsurancesCopy.datePassed : InsurancesCopy.dateNote,
          style: AppType.corpoPequeno.copyWith(color: AppColors.tintaMedia),
        ),
        const SizedBox(height: AppSpace.s32),
        _TextField(
          label: InsurancesCopy.labelPremium,
          value: c.premium,
          enabled: !inert,
          error: err(InsuranceFormField.premium),
          onChanged: c.setPremium,
        ),
        _TextField(
          label: InsurancesCopy.labelNote,
          value: c.note,
          enabled: !inert,
          error: err(InsuranceFormField.note),
          onChanged: c.setNote,
        ),
        if (c.saveError != null) ...[
          const SizedBox(height: AppSpace.s24),
          InlineNotice(
            kind: NoticeKind.erro,
            message: c.saveError == InsuranceSaveError.limit
                ? InsurancesCopy.limit
                : InsurancesCopy.saveFailed,
          ),
        ],
        const SizedBox(height: AppSpace.s24),
        PrimaryButton(
          label: c.retrying ? InsurancesCopy.retry : InsurancesCopy.save,
          loading: c.isSaving,
          loadingLabel: InsurancesCopy.saving,
          expand: true,
          disabledReason: AppScope.of(context).connectivity.online
              ? null
              : InsurancesCopy.offlineSave,
          onPressed: c.canSave ? c.save : null,
        ),
        const SizedBox(height: AppSpace.s48),
      ],
    );
  }
}

/// Campo de texto simples com o valor do controlador (página mínima).
class _TextField extends StatefulWidget {
  const _TextField({
    required this.label,
    required this.value,
    required this.enabled,
    required this.onChanged,
    this.error,
  });

  final String label;
  final String value;
  final bool enabled;
  final String? error;
  final ValueChanged<String> onChanged;

  @override
  State<_TextField> createState() => _TextFieldState();
}

class _TextFieldState extends State<_TextField> {
  late final _text = TextEditingController(text: widget.value);

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpace.s16),
      child: LabeledField(
        label: widget.label,
        controller: _text,
        enabled: widget.enabled,
        errorText: widget.error,
        onChanged: widget.onChanged,
      ),
    );
  }
}
