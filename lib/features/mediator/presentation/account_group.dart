import 'package:material_ui/material_ui.dart';

import '../../../app/app_scope.dart';
import '../../../app/routes.dart';
import '../../../core/design/tokens.dart';
import '../../../core/design/typography.dart';
import '../../../core/format/phone.dart';
import '../../../core/widgets/widgets.dart';
import '../application/insurer_rules_controller.dart';
import '../domain/review_failure.dart';
import 'request_parts.dart';
import 'sheet_copy.dart';

/// "A sua conta e o escritório" (polimento da 004a, P1.6): o que se configura
/// uma vez vive no fim de Clientes, não como ligação solta antes do colofão.
/// O telefone do mediador (D6) e as regras de leitura do escritório (D9).
class AccountOfficeGroup extends StatefulWidget {
  const AccountOfficeGroup({super.key, this.online = true});

  final bool online;

  @override
  State<AccountOfficeGroup> createState() => _AccountOfficeGroupState();
}

class _AccountOfficeGroupState extends State<AccountOfficeGroup> {
  MediatorPhoneController? _phone;
  InsurerRulesController? _rules;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_phone != null) return;
    final s = AppScope.of(context);
    _phone = MediatorPhoneController(s.mediatorProfile, s.connectivity)
      ..start();
    _rules = InsurerRulesController(s.insurerRules, s.connectivity)..start();
  }

  @override
  void dispose() {
    _phone?.dispose();
    _rules?.dispose();
    super.dispose();
  }

  /// "O meu telefone" (D6): opcional. O erro fica dentro da folha; o sucesso
  /// fecha-a e o valor muda na linha (sem toast).
  Future<void> _editPhone() async {
    final phone = _phone!;
    var text = phone.phone ?? '';
    await showActionSheet(
      context,
      title: SheetCopy.phoneTitle,
      message: SheetCopy.phoneBody,
      confirmLabel: SheetCopy.phoneSave,
      loadingLabel: SheetCopy.saving,
      body: _PhoneField(initial: text, onChanged: (t) => text = t),
      action: () async {
        if (!SheetCopy.phoneIsValid(text)) return SheetCopy.phoneInvalid;
        final f = await phone.save(text);
        if (f == null) return null;
        return f.kind == ReviewFailureKind.invalidPhone
            ? SheetCopy.phoneInvalid
            : SheetCopy.failure(f, fallback: SheetCopy.phoneFailed);
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([_phone!, _rules!]),
      builder: (context, _) {
        final phone = _phone!.phone;
        final hasPhone = phone != null && phone.trim().isNotEmpty;
        final rules = _rules!;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Semantics(
              header: true,
              child: Text(
                SheetCopy.accountGroup,
                style: AppType.rotulo.copyWith(color: AppColors.tintaMedia),
              ),
            ),
            const SizedBox(height: AppSpace.s8),
            RuledList(
              children: [
                _AccountRow(
                  title: SheetCopy.phoneAction,
                  support: SheetCopy.phoneSupport,
                  value: hasPhone ? formatPhone(phone) : SheetCopy.phoneUnset,
                  actionLabel: hasPhone
                      ? SheetCopy.phoneChange
                      : SheetCopy.phoneAdd,
                  actionIcon: null,
                  semanticsLabel: SheetCopy.phoneAction,
                  onPressed: _phone!.loaded && widget.online
                      ? _editPhone
                      : null,
                ),
                _AccountRow(
                  title: SheetCopy.rulesTitle,
                  support: SheetCopy.rulesSupport,
                  value: rules.load == RulesLoad.ready
                      ? (rules.rules.isEmpty
                            ? SheetCopy.rulesNone
                            : SheetCopy.rulesCount(rules.rules.length))
                      : null,
                  actionLabel: SheetCopy.rulesView,
                  actionIcon: Icons.arrow_forward,
                  semanticsLabel: SheetCopy.rulesTitle,
                  onPressed: () =>
                      goTo(context, AppRoutes.mediatorReadingRules),
                ),
              ],
            ),
          ],
        );
      },
    );
  }
}

class _AccountRow extends StatelessWidget {
  const _AccountRow({
    required this.title,
    required this.support,
    required this.value,
    required this.actionLabel,
    required this.actionIcon,
    required this.semanticsLabel,
    required this.onPressed,
  });

  final String title;
  final String support;
  final String? value;
  final String actionLabel;
  final IconData? actionIcon;
  final String semanticsLabel;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final compact = AppBreakpoints.fromContext(context) == Breakpoint.compacto;
    final text = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(title, style: AppType.corpoForte),
        const SizedBox(height: AppSpace.s4),
        Text(
          support,
          style: AppType.corpoPequeno.copyWith(color: AppColors.tintaMedia),
        ),
      ],
    );
    final action = TextAction(
      label: actionLabel,
      icon: actionIcon,
      semanticsLabel: '$actionLabel: $semanticsLabel',
      onPressed: onPressed,
    );
    return RuledRow(
      padding: const EdgeInsets.symmetric(vertical: AppSpace.s12),
      child: compact
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                text,
                Row(
                  children: [
                    if (value != null)
                      Expanded(child: Text(value!, style: AppType.registo))
                    else
                      const Spacer(),
                    action,
                  ],
                ),
              ],
            )
          : Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Expanded(child: text),
                const SizedBox(width: AppSpace.s16),
                if (value != null) Text(value!, style: AppType.registo),
                const SizedBox(width: AppSpace.s8),
                action,
              ],
            ),
    );
  }
}

/// Campo do telefone: o controlador vive no estado do campo, que sai com a
/// folha (nunca antes da animação de saída).
class _PhoneField extends StatefulWidget {
  const _PhoneField({required this.initial, required this.onChanged});

  final String initial;
  final ValueChanged<String> onChanged;

  @override
  State<_PhoneField> createState() => _PhoneFieldState();
}

class _PhoneFieldState extends State<_PhoneField> {
  late final TextEditingController _c = TextEditingController(
    text: widget.initial,
  );

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        FieldLabel(SheetCopy.phoneLabel),
        const SizedBox(height: AppSpace.s8),
        AppTextBox(
          controller: _c,
          semanticsLabel: SheetCopy.phoneLabel,
          autofocus: true,
          onChanged: widget.onChanged,
        ),
      ],
    );
  }
}
