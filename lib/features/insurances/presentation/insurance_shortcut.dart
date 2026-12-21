import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/app_scope.dart';
import '../../../app/routes.dart';
import '../../../core/design/tokens.dart';
import '../../../core/design/typography.dart';
import '../../../core/widgets/widgets.dart';
import '../application/insurance_form_controller.dart';
import '../domain/insurance_models.dart';
import 'insurances_copy.dart';

/// Atalho "Já tenho este seguro" (6.1, 6.2; 03-design ecrã 5): régua `fino`,
/// frase neutra e `TextAction` com `add`. Só aparece no pedido concluído
/// (005a, etapa 4) e na escolha confirmada (006b). Se já existe um seguro do
/// mesmo tipo e seguradora, pergunta antes de abrir o formulário.
class InsuranceShortcut extends StatefulWidget {
  const InsuranceShortcut({
    super.key,
    required this.typeCode,
    this.insurer,
    this.insurerOther,
  });

  final String typeCode;

  /// Código da seguradora da oferta escolhida (006b); nulo no pedido a
  /// escritório (só o tipo vem preenchido).
  final String? insurer;

  /// O nome escrito na oferta quando [insurer] é "Outra" (`insurer_other`
  /// da oferta, contrato 6.1).
  final String? insurerOther;

  @override
  State<InsuranceShortcut> createState() => _InsuranceShortcutState();
}

class _InsuranceShortcutState extends State<InsuranceShortcut> {
  bool _busy = false;

  Future<void> _open() async {
    if (_busy) return;
    setState(() => _busy = true);
    final router = GoRouter.of(context);
    final scope = AppScope.of(context);
    final other = widget.insurer == otherInsurerCode
        ? collapseSpaces(widget.insurerOther ?? '')
        : '';
    // "Outra" sem nome: a procura encontraria qualquer "Outra" (de outra
    // seguradora), por isso não se pergunta (6.2 só com resposta certa).
    final unknownOther = widget.insurer == otherInsurerCode && other.isEmpty;
    final existing = unknownOther
        ? null
        : await scope.insurances.findExisting(
            typeCode: widget.typeCode,
            insurer: widget.insurer,
            insurerOther: other.isEmpty ? null : other,
          );
    if (!mounted) return;
    setState(() => _busy = false);
    final newPath = AppRoutes.clientNewInsuranceFor(
      typeCode: widget.typeCode,
      insurer: widget.insurer,
      insurerOther: other.isEmpty ? null : other,
    );
    if (existing == null) {
      router.go(newPath);
      return;
    }
    final open = await showConfirmSheet<bool>(
      context,
      builder: (sheet) => ConfirmSheet(
        title: InsurancesCopy.existsTitle,
        body: _ExistingBody(existing),
        destructive: false,
        confirmLabel: InsurancesCopy.existsOpen,
        cancelLabel: InsurancesCopy.existsRegisterOther,
        onConfirm: () => Navigator.of(sheet).pop(true),
        onCancel: () => Navigator.of(sheet).pop(false),
      ),
    );
    if (open == null) return;
    router.go(open ? AppRoutes.clientInsurance(existing.id) : newPath);
  }

  @override
  Widget build(BuildContext context) {
    final online = AppScope.of(context).connectivity.online;
    return ListenableBuilder(
      listenable: AppScope.of(context).connectivity,
      builder: (context, _) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          const AppRule(),
          const SizedBox(height: AppSpace.s16),
          Text(
            InsurancesCopy.shortcutText,
            style: AppType.corpoPequeno.copyWith(color: AppColors.tintaMedia),
          ),
          const SizedBox(height: AppSpace.s8),
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: Wrap(
              spacing: AppSpace.s12,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                TextAction(
                  label: InsurancesCopy.shortcutAction,
                  icon: Icons.add,
                  loading: _busy,
                  onPressed: AppScope.of(context).connectivity.online
                      ? _open
                      : null,
                ),
                if (!online)
                  Text(
                    InsurancesCopy.shortcutOffline,
                    style: AppType.corpoPequeno.copyWith(
                      color: AppColors.tintaMedia,
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ExistingBody extends StatelessWidget {
  const _ExistingBody(this.insurance);

  final ClientInsurance insurance;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        const AppRule(),
        const SizedBox(height: AppSpace.s16),
        Text(insurance.typeName, style: AppType.corpoForte),
        Text(
          InsurancesCopy.existsIdentity(insurance),
          style: AppType.corpo.copyWith(color: AppColors.tintaMedia),
        ),
        const SizedBox(height: AppSpace.s16),
        const AppRule(),
        const SizedBox(height: AppSpace.s16),
        Text(
          InsurancesCopy.existsHint,
          style: AppType.corpo.copyWith(color: AppColors.tintaMedia),
        ),
      ],
    );
  }
}
