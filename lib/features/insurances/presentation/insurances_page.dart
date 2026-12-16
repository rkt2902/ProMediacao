import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/app_scope.dart';
import '../../../app/routes.dart';
import '../../../core/design/tokens.dart';
import '../../../core/design/typography.dart';
import '../../../core/format/dates.dart';
import '../../../core/widgets/widgets.dart';
import '../../notifications/presentation/client_frame.dart';
import '../application/insurances_controller.dart';
import '../domain/insurance_models.dart';
import 'insurances_copy.dart';

/// "Os meus seguros" (`/cliente/seguros`). PÁGINA MÍNIMA da F1: mostra o
/// estado do [InsurancesController] (a carregar, erro, vazio, grupos,
/// offline, limite, "Este seguro já não existe.") sem o desenho final. A
/// F2 desenha-a pelos renders `lista-*` (tablet e desktop com o detalhe e o
/// formulário em folha lateral, `realce` da linha guardada, toast de
/// apagado).
class InsurancesPage extends StatefulWidget {
  const InsurancesPage({super.key});

  @override
  State<InsurancesPage> createState() => _InsurancesPageState();
}

class _InsurancesPageState extends State<InsurancesPage> {
  InsurancesNotice? _notice;
  InsurancesController? _list;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_list != null) return;
    final list = AppScope.of(context).insurances;
    _list = list;
    _notice = list.takeNotice();
    // A lista fica por baixo do detalhe e do formulário (rotas filhas): os
    // avisos que eles deixam ("já não existe", guardado, apagado) chegam por
    // aqui.
    list.addListener(_takeNotice);
    list.ensureLoaded();
  }

  void _takeNotice() {
    final n = _list?.takeNotice();
    if (n != null && mounted) setState(() => _notice = n);
  }

  @override
  void dispose() {
    _list?.removeListener(_takeNotice);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final services = AppScope.of(context);
    final c = services.insurances;
    final bp = AppBreakpoints.fromContext(context);
    return ListenableBuilder(
      listenable: Listenable.merge([c, services.connectivity]),
      builder: (context, _) => ClientFrame(
        backLabel: InsurancesCopy.backToRequests,
        backTo: AppRoutes.client,
        child: Padding(
          padding: const EdgeInsets.only(top: PageFrame.contentTop),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              Semantics(
                header: true,
                child: Text(
                  InsurancesCopy.title,
                  style: AppType.tituloPara(bp),
                ),
              ),
              const SizedBox(height: AppSpace.s8),
              Text(
                InsurancesCopy.intro,
                style: AppType.corpo.copyWith(color: AppColors.tintaMedia),
              ),
              if (_notice?.kind == InsurancesNoticeKind.gone) ...[
                const SizedBox(height: AppSpace.s24),
                const InlineNotice(message: InsurancesCopy.gone),
              ],
              if (_notice?.kind == InsurancesNoticeKind.deleted) ...[
                const SizedBox(height: AppSpace.s24),
                InlineNotice(
                  message: InsurancesCopy.deleted(_notice!.typeName ?? ''),
                ),
              ],
              const SizedBox(height: AppSpace.s32),
              ..._body(context, c),
              const SizedBox(height: AppSpace.s48),
            ],
          ),
        ),
      ),
    );
  }

  List<Widget> _body(BuildContext context, InsurancesController c) {
    if (c.isLoading) return const [SkeletonRows(count: 3)];
    if (c.isError) {
      return [
        InlineNotice(
          kind: NoticeKind.erro,
          message: InsurancesCopy.readError,
          actionLabel: InsurancesCopy.retry,
          onAction: c.refresh,
        ),
      ];
    }
    final add = Align(
      alignment: AlignmentDirectional.centerStart,
      child: PrimaryButton(
        label: InsurancesCopy.add,
        disabledReason: !c.canChange
            ? InsurancesCopy.offlineAdd
            : c.limitReached
            ? InsurancesCopy.limit
            : null,
        onPressed: !c.canChange || c.limitReached
            ? null
            : () => context.go(AppRoutes.clientNewInsurance),
      ),
    );
    if (c.isEmpty) {
      return [
        Text(InsurancesCopy.emptyTitle, style: AppType.corpoForte),
        const SizedBox(height: AppSpace.s8),
        Text(
          InsurancesCopy.emptyBody,
          style: AppType.corpo.copyWith(color: AppColors.tintaMedia),
        ),
        const SizedBox(height: AppSpace.s24),
        add,
      ];
    }
    final savedId = _notice?.kind == InsurancesNoticeKind.saved
        ? _notice!.id
        : null;
    return [
      add,
      for (final (title, items) in [
        (InsurancesCopy.groupSoon, c.soon),
        (InsurancesCopy.groupLater, c.later),
        (InsurancesCopy.groupToUpdate, c.toUpdate),
      ])
        if (items.isNotEmpty) ...[
          const SizedBox(height: AppSpace.s32),
          SectionHeader(title: title),
          RuledList(
            children: [
              for (final i in items)
                _Row(insurance: i, highlight: i.id == savedId),
            ],
          ),
        ],
    ];
  }
}

class _Row extends StatelessWidget {
  const _Row({required this.insurance, required this.highlight});

  final ClientInsurance insurance;
  final bool highlight;

  @override
  Widget build(BuildContext context) {
    final i = insurance;
    return RuledRow(
      key: ValueKey('seguro-${i.id}'),
      highlight: highlight,
      onTap: () => context.go(AppRoutes.clientInsurance(i.id)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(i.typeName, style: AppType.corpoForte),
          Text(
            i.insurerLabel,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppType.corpoPequeno.copyWith(color: AppColors.tintaMedia),
          ),
          Text(
            '${InsurancesCopy.renewal(i.daysLeft)} · '
            '${AppDates.date(i.renewalDate)}',
            style: AppType.corpoPequeno,
          ),
        ],
      ),
    );
  }
}
