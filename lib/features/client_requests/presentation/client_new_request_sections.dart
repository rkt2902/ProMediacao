import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/routes.dart';
import '../../../core/design/motion.dart';
import '../../../core/design/tokens.dart';
import '../../../core/design/typography.dart';
import '../../../core/widgets/widgets.dart';
import '../../consent/presentation/consent_copy.dart';
import '../../consent/presentation/consent_widgets.dart';
import '../../mediator/presentation/request_parts.dart' show DashedBox;
import '../../requests/application/new_client_request_controller.dart';
import '../../requests/domain/client_request_models.dart';
import '../../requests/domain/request_models.dart';
import 'client_requests_copy.dart';

// Secções do Novo pedido do cliente (005a, 03-design.md ecrã 2): 1
// Escritórios, 2 Tipos de seguro, 3 Nota e "O que lhe vão pedir".

/// Secção numerada: o corpo alinha pelo texto do título em médio/largo e
/// encosta à margem em compacto.
class NewRequestSection extends StatelessWidget {
  const NewRequestSection({
    super.key,
    required this.number,
    required this.title,
    required this.child,
    this.hint,
  });

  final int number;
  final String title;
  final String? hint;
  final Widget child;

  static const double _indent = AppSpace.s16 + AppSpace.s12;

  @override
  Widget build(BuildContext context) {
    final compact = AppBreakpoints.fromContext(context) == Breakpoint.compacto;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        SectionHeader(number: number, title: title),
        Padding(
          padding: EdgeInsetsDirectional.only(start: compact ? 0 : _indent),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              if (hint != null) ...[
                const SizedBox(height: AppSpace.s12),
                Text(
                  hint!,
                  style: AppType.corpoPequeno.copyWith(
                    color: AppColors.tintaMedia,
                  ),
                ),
              ],
              const SizedBox(height: AppSpace.s16),
              child,
            ],
          ),
        ),
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// 1. Escritórios
// ---------------------------------------------------------------------------

/// Escritórios com acesso (escolha, ou caixa fixa se só há um) e o grupo
/// "Sem acesso".
class OfficesChoice extends StatelessWidget {
  const OfficesChoice({super.key, required this.controller});

  final NewClientRequestController controller;

  NewClientRequestController get c => controller;

  @override
  Widget build(BuildContext context) {
    if (c.officesLoad == RequestsLoad.loading) {
      return const SkeletonRows(count: 2);
    }
    final single = c.singleOffice;
    final active = c.activeOffices;
    final Widget list = single
        ? _FixedOffice(office: active.first)
        : RuledList(
            children: [
              for (final o in active)
                _Highlighted(
                  key: ValueKey('escritorio-${o.officeId}'),
                  active: c.highlightedOfficeId == o.officeId,
                  onDone: c.clearHighlight,
                  child: CheckRow(
                    label: o.officeName,
                    meta: o.accessSince == null
                        ? null
                        : NewClientRequestCopy.since(o.accessSince!),
                    checked: c.isOfficeSelected(o.officeId),
                    onChanged: c.officeDisabled(o.officeId)
                        ? null
                        : (_) => c.toggleOffice(o.officeId),
                  ),
                ),
            ],
          );
    final unavailable = c.unavailableOffices;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        list,
        if (!single && c.officeLimitReached && active.length > c.maxOffices)
          Padding(
            padding: const EdgeInsets.only(top: AppSpace.s12),
            child: Semantics(
              liveRegion: true,
              child: Text(
                NewClientRequestCopy.officeLimit(c.maxOffices),
                style: AppType.corpoPequeno.copyWith(
                  color: AppColors.tintaMedia,
                ),
              ),
            ),
          ),
        if (c.reacceptedNotChosen case final r?)
          Padding(
            padding: const EdgeInsets.only(top: AppSpace.s12),
            child: Text(
              NewClientRequestCopy.accessAgainNotChosen(
                r.officeName,
                c.maxOffices,
              ),
              style: AppType.corpoPequeno.copyWith(color: AppColors.tintaMedia),
            ),
          ),
        if (unavailable.isNotEmpty) ...[
          const SizedBox(height: AppSpace.s32),
          UnavailableOffices(controller: c),
        ],
      ],
    );
  }
}

/// Fundo `realce` que se desvanece uma vez (`AppMotion.realce`) no escritório
/// a quem a cliente voltou a dar acesso.
class _Highlighted extends StatelessWidget {
  const _Highlighted({
    super.key,
    required this.active,
    required this.onDone,
    required this.child,
  });

  final bool active;
  final VoidCallback onDone;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (!active) return child;
    return RuledRowFlash(onDone: onDone, child: child);
  }
}

/// Realce de uma linha (usa o mesmo desvanecer de `RuledRow`).
class RuledRowFlash extends StatelessWidget {
  const RuledRowFlash({super.key, required this.child, this.onDone});

  final Widget child;
  final VoidCallback? onDone;

  @override
  Widget build(BuildContext context) {
    final reduced = AppMotion.reduced(context);
    return TweenAnimationBuilder<Color?>(
      tween: ColorTween(begin: AppColors.realce, end: AppColors.nenhuma),
      duration: AppMotion.resolve(context, AppMotion.realce),
      curve: AppMotion.mudar,
      onEnd: onDone,
      builder: (context, color, child) => ColoredBox(
        color: reduced ? AppColors.realce : (color ?? AppColors.nenhuma),
        child: child,
      ),
      child: child,
    );
  }
}

/// Um só escritório com acesso: caixa fixa, sem caixa de verificação.
class _FixedOffice extends StatelessWidget {
  const _FixedOffice({required this.office});

  final RequestableOffice office;

  @override
  Widget build(BuildContext context) {
    final since = office.accessSince;
    return Semantics(
      container: true,
      label: NewClientRequestCopy.officeSemantics(
        office.officeName,
        since,
        true,
      ),
      excludeSemantics: true,
      child: Container(
        padding: const EdgeInsets.all(AppSpace.s16),
        decoration: BoxDecoration(
          color: AppColors.folha,
          borderRadius: AppRadius.superficieBorda,
          border: Border.all(color: AppColors.regua, width: AppStroke.fino),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(office.officeName, style: AppType.corpoForte),
            if (since != null)
              Text(
                NewClientRequestCopy.since(since),
                style: AppType.registo.copyWith(color: AppColors.tintaTenue),
              ),
          ],
        ),
      ),
    );
  }
}

/// Grupo "Sem acesso": retirado ("Dar acesso de novo") e pendente
/// ("Responder ao pedido de acesso"), sem caixa de verificação.
class UnavailableOffices extends StatelessWidget {
  const UnavailableOffices({super.key, required this.controller});

  final NewClientRequestController controller;

  @override
  Widget build(BuildContext context) {
    final rows = controller.unavailableOffices;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Semantics(
          header: true,
          child: Wrap(
            spacing: AppSpace.s12,
            crossAxisAlignment: WrapCrossAlignment.end,
            children: [
              Text(
                NewClientRequestCopy.noAccess,
                style: AppType.rotulo.copyWith(color: AppColors.tintaMedia),
              ),
              Text(
                '${rows.length}',
                style: AppType.registo.copyWith(color: AppColors.tintaMedia),
              ),
            ],
          ),
        ),
        const SizedBox(height: AppSpace.s8),
        RuledList(
          children: [
            for (final o in rows)
              _UnavailableRow(
                key: ValueKey('sem-acesso-${o.officeId}'),
                office: o,
                canGrant: controller.canGrantAccess,
              ),
          ],
        ),
      ],
    );
  }
}

class _UnavailableRow extends StatelessWidget {
  const _UnavailableRow({
    super.key,
    required this.office,
    required this.canGrant,
  });

  final RequestableOffice office;
  final bool canGrant;

  @override
  Widget build(BuildContext context) {
    final compact = AppBreakpoints.fromContext(context) == Breakpoint.compacto;
    final reason = office.unavailableReason;
    final muted = AppType.corpoPequeno.copyWith(color: AppColors.tintaMedia);

    Widget? stamp;
    String explain;
    String? action;
    VoidCallback? onAction;
    switch (reason) {
      case OfficeUnavailableReason.notAccepting:
        explain = NewClientRequestCopy.notAcceptingExplain;
      case OfficeUnavailableReason.pending:
        stamp = StampWithDate(
          stamp: const StatusStamp(status: StampStatus.pendente),
          date: office.requestedAt == null
              ? ''
              : NewClientRequestCopy.requestedOn(office.requestedAt!),
        );
        explain = NewClientRequestCopy.pendingExplain;
        action = NewClientRequestCopy.answerAccess;
        onAction = () => context.go(AppRoutes.consentFor(office.grantId));
      case OfficeUnavailableReason.withdrawn || null:
        stamp = StampWithDate(
          stamp: const StatusStamp(status: StampStatus.retirado),
          date: office.withdrawnAt == null
              ? ''
              : NewClientRequestCopy.withdrawnOn(office.withdrawnAt!),
        );
        explain = NewClientRequestCopy.withdrawnExplain;
        action = NewClientRequestCopy.grantAgain;
        onAction = () => context.go(AppRoutes.clientReaccept(office.officeId));
    }

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpace.s16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            office.officeName,
            style: AppType.corpo.copyWith(color: AppColors.tintaMedia),
          ),
          if (stamp != null) ...[
            const SizedBox(height: AppSpace.s8),
            Align(alignment: AlignmentDirectional.centerStart, child: stamp),
          ],
          const SizedBox(height: AppSpace.s8),
          Text(explain, style: muted),
          if (action != null) ...[
            const SizedBox(height: AppSpace.s12),
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: SecondaryButton(
                label: action,
                expand: compact,
                principal: compact,
                disabledReason: canGrant ? null : ConsentCopy.offlineShort,
                onPressed: canGrant ? onAction : null,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// 2. Tipos de seguro
// ---------------------------------------------------------------------------

/// Lista de verificação dos tipos, pela ordem do catálogo. Em médio, duas
/// colunas lidas de cima para baixo.
class TypesChoice extends StatelessWidget {
  const TypesChoice({super.key, required this.controller});

  final NewClientRequestController controller;

  NewClientRequestController get c => controller;

  Widget _row(InsuranceType t) {
    final open = c.openWith(t.code);
    return CheckRow(
      key: ValueKey('tipo-${t.code}'),
      label: t.name,
      meta: open.isEmpty ? null : NewClientRequestCopy.openWith(open),
      checked: c.isTypeSelected(t.code),
      onChanged: c.typeDisabled(t.code) ? null : (_) => c.toggleType(t.code),
    );
  }

  @override
  Widget build(BuildContext context) {
    final types = c.catalog;
    final medium = AppBreakpoints.fromContext(context) == Breakpoint.medio;
    final Widget list;
    if (!medium || types.length < 2) {
      list = RuledList(children: [for (final t in types) _row(t)]);
    } else {
      final half = (types.length + 1) ~/ 2;
      list = Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: RuledList(
              children: [for (final t in types.take(half)) _row(t)],
            ),
          ),
          const SizedBox(width: AppSpace.s24),
          Expanded(
            child: RuledList(
              children: [for (final t in types.skip(half)) _row(t)],
            ),
          ),
        ],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        list,
        if (c.typeLimitReached)
          Padding(
            padding: const EdgeInsets.only(top: AppSpace.s12),
            child: Semantics(
              liveRegion: true,
              child: Text(
                NewClientRequestCopy.typeLimit(c.maxTypes),
                style: AppType.corpoPequeno.copyWith(
                  color: AppColors.tintaMedia,
                ),
              ),
            ),
          ),
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// 3. Nota
// ---------------------------------------------------------------------------

class NoteField extends StatefulWidget {
  const NoteField({super.key, required this.controller});

  final NewClientRequestController controller;

  @override
  State<NoteField> createState() => _NoteFieldState();
}

class _NoteFieldState extends State<NoteField> {
  late final TextEditingController _text = TextEditingController(
    text: widget.controller.note,
  );

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.controller;
    final tooLong = c.noteTooLong;
    final single = c.singleOffice || c.selectedOffices.length == 1;
    final help = AppType.corpoPequeno.copyWith(color: AppColors.tintaMedia);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        FieldLabel(NewClientRequestCopy.noteLabel(single), optional: true),
        const SizedBox(height: AppSpace.s8),
        AppTextBox(
          controller: _text,
          semanticsLabel: NewClientRequestCopy.noteSemantics,
          enabled: c.isEditing,
          minLines: 4,
          maxLines: 8,
          minHeight: AppSize.campoMensagem,
          error: tooLong,
          onChanged: c.setNote,
        ),
        const SizedBox(height: AppSpace.s8),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Text(NewClientRequestCopy.noteHelp(single), style: help),
            ),
            const SizedBox(width: AppSpace.s12),
            Semantics(
              liveRegion: tooLong,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (tooLong) ...[
                    const Icon(
                      Icons.error_outline,
                      size: AppSize.iconePequeno,
                      color: AppColors.erro,
                    ),
                    const SizedBox(width: AppSpace.s4),
                  ],
                  Text(
                    NewClientRequestCopy.counter(c.noteLength, c.noteMax),
                    style: AppType.registo.copyWith(
                      color: tooLong ? AppColors.erro : AppColors.tintaTenue,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// O que lhe vão pedir
// ---------------------------------------------------------------------------

/// Uma folha só de leitura por tipo escolhido, com "Para N escritórios" na
/// cabeça. Nesta fase não diz o que já está no dossiê (decisão do lead).
class AskedPreview extends StatelessWidget {
  const AskedPreview({super.key, required this.controller});

  final NewClientRequestController controller;

  NewClientRequestController get c => controller;

  @override
  Widget build(BuildContext context) {
    final selected = c.selectedTypes;
    final offices = c.selectedOffices.length;
    final Widget body;
    if (c.catalogLoad == RequestsLoad.loading) {
      body = const SkeletonRows(count: 2);
    } else if (c.catalogLoad == RequestsLoad.error) {
      body = const SizedBox.shrink();
    } else if (selected.isEmpty) {
      body = DashedBox(
        child: Text(
          NewClientRequestCopy.emptyPreview,
          style: AppType.corpo.copyWith(color: AppColors.tintaMedia),
        ),
      );
    } else {
      body = ExitingList(
        gap: AppSpace.s24,
        children: [
          for (final t in selected)
            Entering(
              key: ValueKey('folha-${t.code}'),
              child: _sheet(t, offices),
            ),
        ],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        const SectionHeader(title: NewClientRequestCopy.willAsk),
        const SizedBox(height: AppSpace.s12),
        Text(
          NewClientRequestCopy.willAskHint,
          style: AppType.corpoPequeno.copyWith(color: AppColors.tintaMedia),
        ),
        const SizedBox(height: AppSpace.s16),
        body,
      ],
    );
  }

  Widget _sheet(InsuranceType t, int offices) => RequestSheet(
    editable: true,
    title: t.name,
    indexLabel: offices == 0 ? null : NewClientRequestCopy.forOffices(offices),
    notes: [?t.note],
    items: [
      for (final i in t.items)
        RequestItemRow(
          key: ValueKey('${t.code}/${i.id}'),
          kind: i.kind == ItemKind.document
              ? RequestItemKind.documento
              : RequestItemKind.dado,
          text: i.label,
          contextLabel: 'do pedido de ${t.name}',
        ),
    ],
    belowItems: const SizedBox.shrink(),
  );
}
