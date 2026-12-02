import 'package:material_ui/material_ui.dart';

import '../../../app/app_scope.dart';
import '../../../app/routes.dart';
import '../../../core/design/tokens.dart';
import '../../../core/design/typography.dart';
import '../../../core/widgets/widgets.dart';
import '../../auth/presentation/session_colophon.dart';
import '../application/insurer_rules_controller.dart';
import '../domain/form_models.dart';
import 'coverage_table.dart';
import 'request_parts.dart';
import 'sheet_copy.dart';
import 'sheet_frame.dart';

/// "Regras de leitura" do escritório (D9): o que o escritório ensinou à app
/// sobre as condições particulares de cada seguradora, por seguradora e tipo,
/// com "Apagar". Só rótulos; nunca valores nem dados de clientes.
class ReadingRulesPage extends StatefulWidget {
  const ReadingRulesPage({super.key});

  @override
  State<ReadingRulesPage> createState() => _ReadingRulesPageState();
}

class _ReadingRulesPageState extends State<ReadingRulesPage> {
  InsurerRulesController? _rules;

  InsurerRulesController get c => _rules!;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_rules != null) return;
    final s = AppScope.of(context);
    _rules = InsurerRulesController(s.insurerRules, s.connectivity)..start();
  }

  @override
  void dispose() {
    _rules?.dispose();
    super.dispose();
  }

  void _back() => goTo(context, AppRoutes.mediator);

  static String _typeName(String code) => switch (code) {
    'automovel' => 'Automóvel',
    'multirriscos_habitacao' => 'Multirriscos Habitação',
    'vida' => 'Vida',
    'acidentes_pessoais' => 'Acidentes Pessoais',
    'saude' => 'Saúde',
    _ => code,
  };

  static const Map<String, String> _fieldNames = {
    'apolice.seguradora': 'Seguradora',
    'apolice.numero': 'N.º da apólice',
    'apolice.data_inicio': 'Início',
    'apolice.data_fim': 'Fim',
    'apolice.premio': 'Prémio',
  };

  static String _target(OfficeRule r) {
    if (!r.isField) return coverageLabel(r.insuranceTypeCode, r.targetKey);
    return _fieldNames[r.targetKey] ??
        r.targetKey.split('.').last.replaceAll('_', ' ');
  }

  Future<void> _delete(OfficeRule r) async {
    await showActionSheet(
      context,
      title: SheetCopy.deleteRuleTitle(),
      message: SheetCopy.deleteRuleBody(r.sourceLabel, _target(r)),
      confirmLabel: SheetCopy.deleteConfirm,
      loadingLabel: 'A apagar…',
      destructive: true,
      action: () async {
        final f = await c.delete(r.ruleId);
        return f == null
            ? null
            : SheetCopy.failure(f, fallback: SheetCopy.deleteFailed);
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final services = AppScope.of(context);
    return ListenableBuilder(
      listenable: Listenable.merge([
        c,
        services.connectivity,
        services.session,
      ]),
      builder: (context, _) {
        final online = services.connectivity.online;
        final session = services.session;
        return SheetFrame(
          accountName: accountNameFor(session.session),
          onSignOut: session.signOut,
          backLabel: SheetCopy.backToClientsLabel,
          onBack: _back,
          banner: OfflineBar(visible: !online),
          content: _content(context, online),
        );
      },
    );
  }

  Widget _content(BuildContext context, bool online) {
    final bp = AppBreakpoints.fromContext(context);
    final muted = AppType.corpoPequeno.copyWith(color: AppColors.tintaMedia);
    Widget note(IconData icon, String text) => Padding(
      padding: const EdgeInsets.only(top: AppSpace.s8),
      child: Row(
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
          Expanded(child: Text(text, style: muted)),
        ],
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Focus(
          autofocus: bp != Breakpoint.compacto,
          child: Semantics(
            header: true,
            child: Text(SheetCopy.rulesTitle, style: AppType.tituloPara(bp)),
          ),
        ),
        const SizedBox(height: AppSpace.s8),
        Text(
          SheetCopy.rulesIntro,
          style: AppType.corpo.copyWith(color: AppColors.tintaMedia),
        ),
        const SizedBox(height: AppSpace.s24),
        note(Icons.info_outline, SheetCopy.rulesNote1),
        note(
          Icons.rule,
          SheetCopy.rulesNote2(
            AppScope.of(context).session.session?.officeName,
          ),
        ),
        const SizedBox(height: AppSpace.s48),
        switch (c.load) {
          RulesLoad.loading => const SkeletonRows(count: 3),
          RulesLoad.error => InlineNotice(
            kind: NoticeKind.erro,
            message: SheetCopy.rulesError,
            actionLabel: SheetCopy.retry,
            onAction: online ? c.start : null,
          ),
          RulesLoad.ready =>
            c.isEmpty
                ? Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        SheetCopy.rulesEmptyTitle,
                        style: AppType.corpoForte,
                      ),
                      const SizedBox(height: AppSpace.s8),
                      Text(
                        SheetCopy.rulesEmptyBody,
                        style: AppType.corpo.copyWith(
                          color: AppColors.tintaMedia,
                        ),
                      ),
                    ],
                  )
                : _list(context, online),
        },
        const SizedBox(height: AppSpace.s48),
      ],
    );
  }

  Widget _list(BuildContext context, bool online) {
    final grouped = c.grouped;
    final sections = <Widget>[];
    for (final insurer in grouped.entries) {
      final total = insurer.value.values.fold<int>(0, (a, l) => a + l.length);
      sections
        ..add(const SizedBox(height: AppSpace.s48))
        ..add(
          SectionHeader(
            title: insurerName(insurer.key),
            count: SheetCopy.rulesCount(total),
          ),
        )
        ..add(const SizedBox(height: AppSpace.s24));
      for (final type in insurer.value.entries) {
        sections
          ..add(
            Padding(
              padding: const EdgeInsets.only(bottom: AppSpace.s8),
              child: Text(
                _typeName(type.key),
                style: AppType.rotulo.copyWith(color: AppColors.tintaMedia),
              ),
            ),
          )
          ..add(
            RuledList(
              children: [for (final r in type.value) _ruleRow(r, online)],
            ),
          )
          ..add(const SizedBox(height: AppSpace.s24));
      }
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [if (sections.isNotEmpty) ...sections.skip(1)],
    );
  }

  Widget _ruleRow(OfficeRule r, bool online) {
    final compact = AppBreakpoints.fromContext(context) == Breakpoint.compacto;
    final failure = c.failureOf(r.ruleId);
    final text = Text.rich(
      TextSpan(
        children: [
          TextSpan(text: '«${r.sourceLabel}» → ', style: AppType.corpo),
          TextSpan(text: _target(r), style: AppType.corpoForte),
        ],
      ),
    );
    final who = Text(
      SheetCopy.createdBy(r.createdByName, r.createdAt),
      style: AppType.registo,
    );
    final delete = TextAction(
      label: 'Apagar',
      icon: Icons.delete_outline,
      semanticsLabel: 'Apagar a regra «${r.sourceLabel}»',
      loading: c.isDeleting(r.ruleId),
      loadingLabel: 'A apagar…',
      disabledReason: null,
      onPressed: online ? () => _delete(r) : null,
    );
    return Padding(
      key: ValueKey(r.ruleId),
      padding: const EdgeInsets.symmetric(vertical: AppSpace.s12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          compact
              ? Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    text,
                    const SizedBox(height: AppSpace.s4),
                    who,
                    delete,
                  ],
                )
              : Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Expanded(child: text),
                    const SizedBox(width: AppSpace.s16),
                    who,
                    const SizedBox(width: AppSpace.s8),
                    delete,
                  ],
                ),
          if (failure != null)
            Text(
              SheetCopy.deleteFailed,
              style: AppType.corpoPequeno.copyWith(
                color: AppColors.erro,
                fontWeight: FontWeight.w600,
              ),
            ),
        ],
      ),
    );
  }
}
