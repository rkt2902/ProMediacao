import 'package:material_ui/material_ui.dart';

import '../../../core/design/motion.dart';
import '../../../core/design/tokens.dart';
import '../../../core/design/typography.dart';
import '../../../core/widgets/widgets.dart';
import '../../extraction/extraction.dart';
import '../application/form_controller.dart';
import '../domain/form_models.dart';
import 'field_row.dart' show DocTarget, ViewDocument;
import 'form_parts.dart' show inlineActionSpan;
import 'sheet_copy.dart';

/// "185000,00" -> "185 000,00 €". Devolve o texto tal como veio se não for
/// um valor em euros.
String formatEuro(String? canonical) {
  if (canonical == null || canonical.trim().isEmpty) return '—';
  final t = canonical.trim();
  final m = RegExp(r'^(\d+)(?:[.,](\d{1,2}))?$').firstMatch(t);
  if (m == null) return t;
  final whole = m.group(1)!;
  final cents = (m.group(2) ?? '').padRight(2, '0');
  final buf = StringBuffer();
  for (var i = 0; i < whole.length; i++) {
    if (i > 0 && (whole.length - i) % 3 == 0) buf.write(' ');
    buf.write(whole[i]);
  }
  return '$buf,${cents.isEmpty ? '00' : cents} €';
}

/// Nome da seguradora a partir da chave.
String insurerName(String? key) {
  for (final i in knownInsurers) {
    if (i.key == key) return i.name;
  }
  return key ?? '';
}

/// Nome canónico de uma cobertura (lista provisória do tipo).
String coverageLabel(String typeCode, String? key) {
  if (key == null) return SheetCopy.notRecognized;
  for (final c in canonicalCoverages[typeCode] ?? const <CanonicalCoverage>[]) {
    if (c.key == key) return c.label;
  }
  for (final list in canonicalCoverages.values) {
    for (final c in list) {
      if (c.key == key) return c.label;
    }
  }
  return key;
}

/// Caixa de ensinar (4.15): "Encontrado nas condições particulares como
/// «Prémio Total» (p. 1)" + "Guardar para esta seguradora"; guardada:
/// "Regra guardada: …" + "Apagar regra".
class TeachRule extends StatelessWidget {
  const TeachRule({
    super.key,
    required this.foundLabel,
    this.hadRead,
    this.page,
    this.saved,
    this.canSave = true,
    this.busy = false,
    this.errorText,
    this.onSave,
    this.onDelete,
    this.savedText,
  });

  final String foundLabel;
  final String? hadRead;
  final int? page;

  /// Já existe a regra: mostra "Regra guardada".
  final bool? saved;
  final bool canSave;
  final bool busy;
  final String? errorText;
  final VoidCallback? onSave;
  final VoidCallback? onDelete;
  final String? savedText;

  @override
  Widget build(BuildContext context) {
    final dur = AppMotion.resolve(context, AppMotion.base);
    final isSaved = saved == true;
    final Widget content = isSaved
        ? Column(
            key: const ValueKey('saved'),
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _line(
                Icons.rule,
                Text.rich(
                  TextSpan(
                    style: AppType.corpo,
                    children: [
                      const TextSpan(
                        text: 'Regra guardada:',
                        style: TextStyle(fontWeight: FontWeight.w700),
                      ),
                      TextSpan(text: ' ${savedText ?? ''}'),
                    ],
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsetsDirectional.only(
                  start: AppSize.iconePequeno + AppSpace.s8,
                ),
                child: TextAction(
                  label: SheetCopy.deleteRule,
                  icon: Icons.delete_outline,
                  loading: busy,
                  loadingLabel: SheetCopy.deleteRule,
                  onPressed: onDelete,
                ),
              ),
            ],
          )
        : Column(
            key: const ValueKey('found'),
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _line(
                Icons.document_scanner_outlined,
                Text(
                  [
                    SheetCopy.foundAs(foundLabel, page),
                    if (hadRead != null) SheetCopy.hadRead(hadRead!),
                  ].join(' '),
                  style: AppType.corpoPequeno,
                ),
              ),
              Padding(
                padding: const EdgeInsetsDirectional.only(
                  start: AppSize.iconePequeno + AppSpace.s8,
                ),
                child: TextAction(
                  label: SheetCopy.saveForInsurer,
                  icon: Icons.save_outlined,
                  loading: busy,
                  loadingLabel: SheetCopy.saving,
                  disabledReason: canSave
                      ? null
                      : SheetCopy.insurerUnknownBody.trim(),
                  onPressed: canSave ? onSave : null,
                ),
              ),
            ],
          );
    return Semantics(
      container: true,
      liveRegion: true,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(AppSpace.s12),
        decoration: BoxDecoration(
          color: AppColors.folha,
          borderRadius: AppRadius.controloBorda,
          border: Border.all(color: AppColors.regua, width: AppStroke.fino),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            AnimatedSwitcher(
              duration: dur,
              switchInCurve: AppMotion.mudar,
              child: content,
            ),
            if (errorText != null)
              Padding(
                padding: const EdgeInsets.only(top: AppSpace.s8),
                child: Text(
                  errorText!,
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
  }

  Widget _line(IconData icon, Widget text) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Padding(
        padding: const EdgeInsets.only(top: AppSpace.s4 / 2),
        child: Icon(
          icon,
          size: AppSize.iconePequeno,
          color: AppColors.tintaMedia,
        ),
      ),
      const SizedBox(width: AppSpace.s8),
      Expanded(child: text),
    ],
  );
}

/// Coberturas lidas (4.14): linhas com réguas, Cobertura | Capital |
/// Franquia. "Não reconhecida" com "Associar" (lista canónica do tipo) e
/// "Ignorar".
class CoverageTable extends StatelessWidget {
  const CoverageTable({
    super.key,
    required this.form,
    required this.typeCode,
    required this.ruleBuilder,
    this.onView,
    this.focusNode,
  });

  /// Marcador da tabela: `focusFirstUnconfirmedCoverage` usa-o para dar foco
  /// ao primeiro controlo da primeira cobertura por confirmar.
  final FocusNode? focusNode;

  final FormController form;
  final String typeCode;

  /// "Ver" na linha de origem: abre a CP na página e caixa da cobertura.
  final ViewDocument? onView;

  /// "Guardar para esta seguradora" por cobertura associada (ou nulo).
  final Widget? Function(FormCoverage coverage) ruleBuilder;

  @override
  Widget build(BuildContext context) {
    final rows = [
      for (final c in form.coverages)
        if (c.status != CoverageStatus.ignorada) c,
    ];
    final stacked =
        AppBreakpoints.fromContext(context) == Breakpoint.compacto ||
        MediaQuery.textScalerOf(context).scale(10) > 11.5;
    final muted = AppType.rotulo.copyWith(color: AppColors.tintaMedia);
    final table = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (rows.isEmpty)
          Padding(
            padding: const EdgeInsets.only(top: AppSpace.s8),
            child: Text(
              SheetCopy.noCoverages,
              style: AppType.corpoPequeno.copyWith(color: AppColors.tintaMedia),
            ),
          )
        else ...[
          if (!stacked)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: AppSpace.s12),
              child: Row(
                children: [
                  const SizedBox(width: AppSize.icone + AppSpace.s12),
                  Expanded(child: Text(SheetCopy.colCoverage, style: muted)),
                  SizedBox(
                    width: AppSize.colunaEstado,
                    child: Padding(
                      padding: const EdgeInsetsDirectional.only(
                        end: AppSpace.s8,
                      ),
                      child: Text(
                        SheetCopy.colCapital,
                        style: muted,
                        textAlign: TextAlign.end,
                      ),
                    ),
                  ),
                  SizedBox(
                    width: AppSize.colunaNatureza,
                    child: Padding(
                      padding: const EdgeInsetsDirectional.only(
                        end: AppSpace.s8,
                      ),
                      child: Text(
                        SheetCopy.colFranchise,
                        style: muted,
                        textAlign: TextAlign.end,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          const AppRule(),
          for (final c in rows) ...[
            _CoverageRow(
              key: ValueKey('cov-${c.id}'),
              coverage: c,
              form: form,
              typeCode: typeCode,
              stacked: stacked,
              onView: onView,
              rule: ruleBuilder(c),
            ),
            const AppRule(),
          ],
        ],
        _AddCoverage(form: form, typeCode: typeCode),
      ],
    );
    final node = focusNode;
    if (node == null) return table;
    return Focus(
      focusNode: node,
      canRequestFocus: false,
      skipTraversal: true,
      child: table,
    );
  }
}

/// Dá foco ao primeiro controlo da primeira cobertura por confirmar da
/// tabela marcada por `table`. Falso se não houver nenhuma.
bool focusFirstUnconfirmedCoverage(FocusNode table) {
  for (final n in table.traversalDescendants) {
    if (!n.canRequestFocus) continue;
    final row = n.context?.findAncestorStateOfType<_CoverageRowState>();
    if (row != null && row.cov.readUnconfirmed) {
      n.requestFocus();
      return true;
    }
  }
  return false;
}

class _CoverageRow extends StatefulWidget {
  const _CoverageRow({
    super.key,
    required this.coverage,
    required this.form,
    required this.typeCode,
    required this.stacked,
    this.onView,
    this.rule,
  });

  final ViewDocument? onView;

  final FormCoverage coverage;
  final FormController form;
  final String typeCode;
  final bool stacked;
  final Widget? rule;

  @override
  State<_CoverageRow> createState() => _CoverageRowState();
}

class _CoverageRowState extends State<_CoverageRow> {
  bool _open = false;

  FormCoverage get cov => widget.coverage;
  FormController get form => widget.form;

  @override
  Widget build(BuildContext context) {
    final unassociated = cov.unassociated;
    final muted = AppType.corpoPequeno.copyWith(color: AppColors.tintaMedia);
    final strong = AppType.corpoPequeno.copyWith(
      fontWeight: FontWeight.w600,
      color: AppColors.tinta,
    );
    final confirmed = cov.status == CoverageStatus.confirmado;
    final IconData icon = unassociated
        ? Icons.help_outline
        : (confirmed ? Icons.check_circle : Icons.pending_outlined);
    final Color iconColor = unassociated
        ? AppColors.estadoPendente
        : (confirmed ? AppColors.tinta : AppColors.tintaMedia);
    final name = coverageLabel(widget.typeCode, cov.canonicalKey);
    final read = cov.readLabel;
    final busy = form.isBusy('cov:${cov.id}');
    final wasAssociated =
        confirmed &&
        read != null &&
        cov.canonicalKey != null &&
        canonicalCoverageKey(read, widget.typeCode) != cov.canonicalKey;

    final String statusPrefix;
    final String statusRest;
    if (unassociated) {
      statusPrefix = '';
      statusRest = SheetCopy.coverageRead(read ?? '', cov.page);
    } else if (confirmed) {
      statusPrefix = SheetCopy.confirmed;
      statusRest = cov.origin == FieldOrigin.mediador && read == null
          ? ' · ${SheetCopy.coverageAdded}'
          : wasAssociated
          ? ' · ${SheetCopy.associatedTo(read, cov.page)}'
          : ' · ${SheetCopy.coverageRead(read ?? name, cov.page)}';
    } else {
      statusPrefix = SheetCopy.toConfirm;
      statusRest = ' · ${SheetCopy.coverageRead(read ?? name, cov.page)}';
    }

    final nameText = Text(
      name,
      style: unassociated
          ? AppType.corpoForte.copyWith(color: AppColors.tintaMedia)
          : AppType.corpoForte,
    );
    final canView = widget.onView != null && cov.sourceFileId != null;
    final status = Text.rich(
      TextSpan(
        style: muted,
        children: [
          if (statusPrefix.isNotEmpty)
            TextSpan(text: statusPrefix, style: strong),
          TextSpan(text: statusRest),
          if (canView)
            inlineActionSpan(
              TextAction(
                label: SheetCopy.view,
                inline: true,
                semanticsLabel:
                    '${SheetCopy.view} ${SheetCopy.docTypeName('condicoes_particulares')} para $name',
                onPressed: () => widget.onView!(
                  DocTarget(
                    fileId: cov.sourceFileId!,
                    fieldKey: 'cov:${cov.id}',
                    page: cov.page,
                    box: cov.box,
                    docType: 'condicoes_particulares',
                    valueText: read ?? name,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
    // Valor lido por confirmar: `realce`, como qualquer valor lido; desvanece
    // ao confirmar.
    final highlighted = cov.readUnconfirmed;
    Widget value(String text, {required bool end, bool mark = true}) => Align(
      alignment: end
          ? AlignmentDirectional.centerEnd
          : AlignmentDirectional.centerStart,
      child: AnimatedContainer(
        duration: AppMotion.resolve(context, AppMotion.realce),
        curve: AppMotion.mudar,
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpace.s8,
          vertical: AppSpace.s4,
        ),
        decoration: BoxDecoration(
          color: highlighted && mark ? AppColors.realce : AppColors.nenhuma,
          borderRadius: AppRadius.carimboBorda,
        ),
        child: Text(
          text,
          style: AppType.corpo.copyWith(
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
          textAlign: end ? TextAlign.end : TextAlign.start,
        ),
      ),
    );
    final capital = value(formatEuro(cov.capital), end: true);
    final franchise = value(
      cov.franchise == null ? '—' : _franchise(cov.franchise!),
      end: true,
      mark: cov.franchise != null,
    );

    final actions = <Widget>[];
    if (unassociated) {
      actions.add(
        Wrap(
          spacing: AppSpace.s12,
          runSpacing: AppSpace.s8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            SecondaryButton(
              label: SheetCopy.associate,
              icon: Icons.expand_more,
              onPressed: form.canConfirm && !busy
                  ? () => setState(() => _open = !_open)
                  : null,
            ),
            TextAction(
              label: SheetCopy.ignore,
              icon: Icons.close,
              onPressed: form.canConfirm && !busy
                  ? () => form.ignoreCoverage(cov.id)
                  : null,
            ),
          ],
        ),
      );
      if (_open) actions.add(_picker(context));
    } else if (!confirmed) {
      actions.add(
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: TextAction(
            inline: true,
            label: SheetCopy.confirm,
            icon: Icons.check,
            semanticsLabel: '${SheetCopy.confirm} $name',
            loading: busy,
            loadingLabel: SheetCopy.confirm,
            onPressed: form.canConfirm
                ? () => form.confirmCoverage(
                    cov.id,
                    canonicalKey: cov.canonicalKey,
                    capital: cov.capital,
                    franchise: cov.franchise,
                  )
                : null,
          ),
        ),
      );
    }
    if (widget.rule != null) {
      actions.add(
        Padding(
          padding: const EdgeInsets.only(top: AppSpace.s8),
          child: widget.rule,
        ),
      );
    }
    final failure = form.failureOf('cov:${cov.id}');
    if (failure != null) {
      actions.add(
        Padding(
          padding: const EdgeInsets.only(top: AppSpace.s8),
          child: Text(
            SheetCopy.coverageFailed,
            style: AppType.corpoPequeno.copyWith(
              color: AppColors.erro,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      );
    }

    final lead = Icon(icon, size: AppSize.icone, color: iconColor);
    final Widget row;
    if (widget.stacked) {
      row = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              lead,
              const SizedBox(width: AppSpace.s12),
              Expanded(child: nameText),
            ],
          ),
          Padding(
            padding: const EdgeInsetsDirectional.only(
              start: AppSize.icone + AppSpace.s12,
              top: AppSpace.s4,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                status,
                const SizedBox(height: AppSpace.s8),
                value(
                  SheetCopy.capitalLine(formatEuro(cov.capital)),
                  end: false,
                ),
                if (cov.franchise != null)
                  value(
                    SheetCopy.franchiseLine(_franchise(cov.franchise!)),
                    end: false,
                  ),
                if (actions.isNotEmpty) ...[
                  const SizedBox(height: AppSpace.s8),
                  ...actions,
                ],
              ],
            ),
          ),
        ],
      );
    } else {
      row = Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          lead,
          const SizedBox(width: AppSpace.s12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                nameText,
                const SizedBox(height: AppSpace.s4),
                status,
                if (actions.isNotEmpty) ...[
                  SizedBox(height: unassociated ? AppSpace.s12 : AppSpace.s4),
                  ...actions,
                ],
              ],
            ),
          ),
          SizedBox(width: AppSize.colunaEstado, child: capital),
          SizedBox(width: AppSize.colunaNatureza, child: franchise),
        ],
      );
    }
    return Semantics(
      container: true,
      label:
          '$name, ${statusPrefix.isEmpty ? '' : '${statusPrefix.toLowerCase()}, '}'
          'capital ${formatEuro(cov.capital)}',
      explicitChildNodes: true,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: AppSpace.s16),
        child: row,
      ),
    );
  }

  static String _franchise(String v) {
    final t = v.trim();
    return t.endsWith('%') ? t : formatEuro(t);
  }

  /// Lista canónica do tipo + "Ignorar esta linha".
  Widget _picker(BuildContext context) {
    final options = canonicalCoverages[widget.typeCode] ?? const [];
    return Padding(
      padding: const EdgeInsets.only(top: AppSpace.s8),
      child: Container(
        decoration: BoxDecoration(
          color: AppColors.folha,
          borderRadius: AppRadius.controloBorda,
          border: Border.all(color: AppColors.regua, width: AppStroke.fino),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final o in options) ...[
              _PickRow(
                label: o.label,
                onTap: () {
                  setState(() => _open = false);
                  form.confirmCoverage(
                    cov.id,
                    canonicalKey: o.key,
                    capital: cov.capital,
                    franchise: cov.franchise,
                  );
                },
              ),
              const AppRule(),
            ],
            _PickRow(
              label: SheetCopy.ignoreLine,
              onTap: () {
                setState(() => _open = false);
                form.ignoreCoverage(cov.id);
              },
            ),
          ],
        ),
      ),
    );
  }
}

class _PickRow extends StatelessWidget {
  const _PickRow({required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return AppPressable(
      onPressed: onTap,
      borderRadius: BorderRadius.zero,
      semanticsLabel: label,
      builder: (context, s) => ColoredBox(
        color: s.hovered || s.focused ? AppColors.realce : AppColors.nenhuma,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: AppSize.alvoMinimo),
          child: Align(
            alignment: AlignmentDirectional.centerStart,
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpace.s12,
                vertical: AppSpace.s8,
              ),
              child: Text(label, style: AppType.corpo),
            ),
          ),
        ),
      ),
    );
  }
}

/// Selector inline de uma lista de opções (cobertura canónica ou campo).
class PickList extends StatelessWidget {
  const PickList({super.key, required this.options, required this.onPick});

  final List<(String id, String label)> options;
  final ValueChanged<String> onPick;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: AppColors.folha,
        borderRadius: AppRadius.controloBorda,
        border: Border.all(color: AppColors.regua, width: AppStroke.fino),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var i = 0; i < options.length; i++) ...[
            _PickRow(label: options[i].$2, onTap: () => onPick(options[i].$1)),
            if (i < options.length - 1) const AppRule(),
          ],
        ],
      ),
    );
  }
}

class _AddCoverage extends StatefulWidget {
  const _AddCoverage({required this.form, required this.typeCode});

  final FormController form;
  final String typeCode;

  @override
  State<_AddCoverage> createState() => _AddCoverageState();
}

class _AddCoverageState extends State<_AddCoverage> {
  bool _open = false;

  @override
  Widget build(BuildContext context) {
    final options = canonicalCoverages[widget.typeCode] ?? const [];
    if (!widget.form.editable) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: TextAction(
            label: SheetCopy.addCoverage,
            icon: Icons.add,
            onPressed: widget.form.canConfirm && options.isNotEmpty
                ? () => setState(() => _open = !_open)
                : null,
          ),
        ),
        if (_open)
          PickList(
            options: [for (final o in options) (o.key, o.label)],
            onPick: (key) {
              setState(() => _open = false);
              widget.form.addCoverage(canonicalKey: key);
            },
          ),
      ],
    );
  }
}
