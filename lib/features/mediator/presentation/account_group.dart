import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../../app/app_scope.dart';
import '../../../app/routes.dart';
import '../../../core/design/motion.dart';
import '../../../core/design/tokens.dart';
import '../../../core/design/typography.dart';
import '../../../core/format/phone.dart';
import '../../../core/widgets/widgets.dart';
import '../../requests/application/public_request_blocks_controller.dart';
import '../../requests/application/public_requests_entry_controller.dart';
import '../application/insurer_rules_controller.dart';
import '../domain/review_failure.dart';
import 'offers_copy.dart';
import 'public_blocks_view.dart';
import 'public_requests_adhesion_sheet.dart';
import 'public_requests_copy.dart';
import 'request_parts.dart';
import 'sheet_copy.dart';

/// "A sua conta e o escritório" (polimento da 004a, P1.6): o que se configura
/// uma vez vive no fim de Clientes, não como ligação solta antes do colofão.
/// O telefone do mediador (D6) e as regras de leitura do escritório (D9).
class AccountOfficeGroup extends StatefulWidget {
  const AccountOfficeGroup({super.key, this.online = true, this.publicEntry});

  final bool online;

  /// 006a: a linha "Pedidos públicos" (sem ele, a linha não aparece).
  final PublicRequestsEntryController? publicEntry;

  @override
  State<AccountOfficeGroup> createState() => _AccountOfficeGroupState();
}

class _AccountOfficeGroupState extends State<AccountOfficeGroup> {
  MediatorPhoneController? _phone;
  InsurerRulesController? _rules;
  PublicRequestBlocksController? _blocks;
  Timer? _highlightTimer;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_phone != null) return;
    final s = AppScope.of(context);
    _phone = MediatorPhoneController(s.mediatorProfile, s.connectivity)
      ..start();
    _rules = InsurerRulesController(s.insurerRules, s.connectivity)..start();
    // 006b: a linha "Bloqueados por pedido público" só existe com bloqueios.
    if (widget.publicEntry != null) {
      _blocks = PublicRequestBlocksController(s.officeOffers, s.connectivity)
        ..start();
    }
  }

  Future<void> _openBlocks() async {
    await openPublicBlocks(context);
    if (mounted) await _blocks?.reload();
  }

  @override
  void dispose() {
    _highlightTimer?.cancel();
    _phone?.dispose();
    _rules?.dispose();
    _blocks?.dispose();
    super.dispose();
  }

  /// Abre a adesão; se o servidor alterou algo, Clientes volta a ler a linha.
  Future<void> _openAdhesion() async {
    final entry = widget.publicEntry!;
    final saved = await openPublicRequestsAdhesion(context);
    if (saved) await entry.refresh();
  }

  /// O realce da linha dura uma vez (`AppMotion.realce`) e é limpo no fim.
  void _scheduleHighlightClear(PublicRequestsEntryController entry) {
    if (_highlightTimer != null) return;
    _highlightTimer = Timer(AppMotion.realce, () {
      _highlightTimer = null;
      entry.clearHighlight();
    });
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
      listenable: Listenable.merge([
        _phone!,
        _rules!,
        ?_blocks,
        if (widget.publicEntry != null) widget.publicEntry!,
      ]),
      builder: (context, _) {
        final phone = _phone!.phone;
        final hasPhone = phone != null && phone.trim().isNotEmpty;
        final rules = _rules!;
        final entry = widget.publicEntry;
        final showPublic = entry != null && entry.settings != null;
        if (showPublic && entry.highlight) _scheduleHighlightClear(entry);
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
                if (showPublic)
                  _AccountRow(
                    title: MediatorPublicCopy.accountTitle,
                    support: entry.enabled
                        ? MediatorPublicCopy.accountOnSupport
                        : MediatorPublicCopy.accountOffSupport,
                    value: entry.enabled
                        ? MediatorPublicCopy.accountOn(
                            entry.typeCount,
                            entry.districtCount,
                          )
                        : MediatorPublicCopy.accountOff,
                    suspended: entry.suspended,
                    actionLabel: entry.suspended
                        ? null
                        : (entry.enabled
                              ? MediatorPublicCopy.accountChange
                              : MediatorPublicCopy.accountReceive),
                    actionIcon: null,
                    semanticsLabel: MediatorPublicCopy.accountTitle,
                    highlight: entry.highlight,
                    onPressed: _openAdhesion,
                  ),
                if (showPublic && (_blocks?.activeCount ?? 0) > 0)
                  _AccountRow(
                    title: MediatorOffersCopy.blockedTitle,
                    support: MediatorOffersCopy.blockedRowSupport,
                    value: '${_blocks!.activeCount}',
                    actionLabel: MediatorOffersCopy.blockedView,
                    actionIcon: null,
                    semanticsLabel: MediatorOffersCopy.blockedTitle,
                    onPressed: _openBlocks,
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
    this.highlight = false,
    this.suspended = false,
  });

  /// 006c: o valor é o carimbo "Suspenso" e não há ação.
  final bool suspended;

  /// Fundo `realce` que se desvanece (uma vez), depois de ligar ou guardar.
  final bool highlight;

  final String title;
  final String support;
  final String? value;
  final String? actionLabel;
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
    final label = actionLabel;
    final action = label == null
        ? null
        : TextAction(
            label: label,
            icon: actionIcon,
            semanticsLabel: '$label: $semanticsLabel',
            onPressed: onPressed,
          );
    final valueWidget = suspended
        ? const StatusStamp(status: StampStatus.suspenso)
        : (value == null ? null : Text(value!, style: AppType.registo));
    return RuledRow(
      highlight: highlight,
      padding: const EdgeInsets.symmetric(vertical: AppSpace.s12),
      child: compact
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                text,
                if (valueWidget != null)
                  Padding(
                    padding: const EdgeInsets.only(top: AppSpace.s4),
                    child: valueWidget,
                  ),
                if (action != null)
                  Align(alignment: Alignment.centerLeft, child: action),
              ],
            )
          : Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Expanded(child: text),
                const SizedBox(width: AppSpace.s16),
                ?valueWidget,
                if (action != null) ...[
                  const SizedBox(width: AppSpace.s8),
                  action,
                ],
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
