import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/app_scope.dart';
import '../../../app/routes.dart';
import '../../../core/design/tokens.dart';
import '../../../core/design/typography.dart';
import '../../../core/format/dates.dart';
import '../../../core/widgets/widgets.dart';
import '../../notifications/presentation/client_frame.dart';
import '../application/insurance_detail_controller.dart';
import 'insurances_copy.dart';

/// Detalhe de um seguro (`/cliente/seguros/:id`; também o sino, 4.5).
/// PÁGINA MÍNIMA da F1: mostra o estado do [InsuranceDetailController] e
/// leva à lista quando o seguro não existe (3.4, 4.5). A F2 desenha-a pelos
/// renders `detalhe-*` (folha lateral em médio e largo, "Apagar" com a
/// folha de confirmação, "Pedidos do mesmo tipo", "Novo pedido").
class InsuranceDetailPage extends StatefulWidget {
  const InsuranceDetailPage({super.key, required this.insuranceId});

  final String insuranceId;

  @override
  State<InsuranceDetailPage> createState() => _InsuranceDetailPageState();
}

class _InsuranceDetailPageState extends State<InsuranceDetailPage> {
  InsuranceDetailController? _c;
  bool _leaving = false;

  InsuranceDetailController get c => _c!;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_c != null) return;
    final s = AppScope.of(context);
    _c = InsuranceDetailController(
      widget.insuranceId,
      s.insurances,
      s.connectivity,
      requests: s.requests,
      publicRequests: s.publicRequests,
    )..addListener(_maybeLeave);
    c.start();
  }

  /// Não existe: a lista com "Este seguro já não existe." (o aviso já está
  /// no controlador da lista).
  void _maybeLeave() {
    if (_leaving || c.state != InsuranceDetailState.gone) return;
    _leaving = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) context.go(AppRoutes.clientInsurances);
    });
  }

  @override
  void dispose() {
    _c?.removeListener(_maybeLeave);
    _c?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final services = AppScope.of(context);
    final bp = AppBreakpoints.fromContext(context);
    return ListenableBuilder(
      listenable: Listenable.merge([c, services.connectivity]),
      builder: (context, _) => ClientFrame(
        backLabel: InsurancesCopy.backToInsurances,
        backTo: AppRoutes.clientInsurances,
        child: Padding(
          padding: const EdgeInsets.only(top: PageFrame.contentTop),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [..._body(context, bp)],
          ),
        ),
      ),
    );
  }

  Iterable<Widget> _body(BuildContext context, Breakpoint bp) sync* {
    final ins = c.insurance;
    switch (c.state) {
      case InsuranceDetailState.loading || InsuranceDetailState.gone:
        yield const SkeletonRows(count: 4);
        return;
      case InsuranceDetailState.error:
        yield InlineNotice(
          kind: NoticeKind.erro,
          message: InsurancesCopy.readError,
          actionLabel: InsurancesCopy.retry,
          onAction: c.load,
        );
        return;
      case InsuranceDetailState.ready:
        break;
    }
    if (ins == null) return;
    yield Semantics(
      header: true,
      child: Text(ins.typeName, style: AppType.tituloPara(bp)),
    );
    yield const SizedBox(height: AppSpace.s8);
    yield Text(
      ins.insurerLabel,
      style: AppType.corpo.copyWith(color: AppColors.tintaMedia),
    );
    yield const SizedBox(height: AppSpace.s8);
    yield Text(InsurancesCopy.renewal(ins.daysLeft), style: AppType.corpo);
    yield const SizedBox(height: AppSpace.s24);
    yield RuledList(
      children: [
        RuledRow(child: Text(AppDates.date(ins.renewalDate))),
        RuledRow(child: Text(InsurancesCopy.dateNote)),
      ],
    );
    yield const SizedBox(height: AppSpace.s24);
    yield Align(
      alignment: AlignmentDirectional.centerStart,
      child: SecondaryButton(
        label: InsurancesCopy.editAction,
        disabledReason: c.canChange ? null : InsurancesCopy.offlineChange,
        onPressed: c.canChange
            ? () => context.go(AppRoutes.clientEditInsurance(ins.id))
            : null,
      ),
    );
    yield const SizedBox(height: AppSpace.s24);
    yield Align(
      alignment: AlignmentDirectional.centerStart,
      child: SecondaryButton(
        label: InsurancesCopy.newRequest,
        icon: Icons.arrow_forward,
        onPressed: () => context.go(
          AppRoutes.clientRequestChoiceFor(
            typeCode: ins.typeCode,
            insuranceId: ins.id,
          ),
        ),
      ),
    );
    yield const SizedBox(height: AppSpace.s48);
  }
}
