import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/app_scope.dart';
import '../../../app/routes.dart';
import '../../../core/design/tokens.dart';
import '../../../core/design/typography.dart';
import '../../../core/format/dates.dart';
import '../../../core/widgets/widgets.dart';
import '../../consent/presentation/consent_widgets.dart';
import '../../notifications/presentation/client_frame.dart';
import '../../requests/application/client_request_group_controller.dart';
import '../../requests/application/client_request_result.dart';
import '../../requests/domain/client_request_models.dart';
import 'client_request_page.dart' show RequestNotFound;
import 'client_requests_copy.dart';
import 'request_row_layout.dart';
import 'respond_copy.dart';

/// Ecrã por pedido (005a, 03-design.md ecrã 4): um envio e um tipo a 2 ou
/// mais escritórios, com uma linha por escritório (estado e ação), a nota da
/// cliente (as propostas saíram: a frase vive no apoio de "Escritórios").
class ClientRequestGroupPage extends StatefulWidget {
  const ClientRequestGroupPage({
    super.key,
    required this.batchId,
    required this.typeCode,
  });

  final String batchId;
  final String typeCode;

  @override
  State<ClientRequestGroupPage> createState() => _ClientRequestGroupPageState();
}

class _ClientRequestGroupPageState extends State<ClientRequestGroupPage> {
  ClientRequestGroupController? _controller;

  /// "Pedido feito", lido uma só vez ao chegar (se o destino era este).
  ClientRequestResult? _made;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_controller != null) return;
    final s = AppScope.of(context);
    _made = s.clientRequestsHandoff.takeForGroup(
      widget.batchId,
      widget.typeCode,
    );
    _controller = ClientRequestGroupController(
      s.clientRequests,
      s.connectivity,
      batchId: widget.batchId,
      typeCode: widget.typeCode,
    )..start();
  }

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = _controller!;
    final connectivity = AppScope.of(context).connectivity;
    return ListenableBuilder(
      listenable: Listenable.merge([c, connectivity]),
      builder: (context, _) => ClientFrame(
        backLabel: ClientRequestGroupCopy.back,
        backTo: AppRoutes.client,
        offlineMessage: ClientRequestGroupCopy.offline(c.loadedAt),
        child: Padding(
          padding: const EdgeInsets.only(top: AppSpace.s32),
          child: switch (c.load) {
            RequestsLoad.loading => const _GroupSkeleton(),
            RequestsLoad.error => InlineNotice(
              kind: NoticeKind.erro,
              message: ClientRequestGroupCopy.loadFailed,
              actionLabel: ClientRequestsCopy.retry,
              onAction: c.retry,
            ),
            RequestsLoad.ready =>
              c.notFound
                  ? const RequestNotFound()
                  : _Body(controller: c, made: _made),
          },
        ),
      ),
    );
  }
}

class _GroupSkeleton extends StatelessWidget {
  const _GroupSkeleton();

  @override
  Widget build(BuildContext context) {
    return const Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        SkeletonRows(count: 1),
        SizedBox(height: AppSpace.s48),
        SkeletonRows(count: 2),
      ],
    );
  }
}

class _Body extends StatelessWidget {
  const _Body({required this.controller, required this.made});

  final ClientRequestGroupController controller;
  final ClientRequestResult? made;

  @override
  Widget build(BuildContext context) {
    final c = controller;
    final bp = AppBreakpoints.fromContext(context);
    final muted = AppType.corpoPequeno.copyWith(color: AppColors.tintaMedia);
    final n = c.officeCount;
    final first = c.rows.first.officeName;
    final created = c.createdAt;
    final note = c.note;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Semantics(
          header: true,
          child: Text(c.typeName ?? '', style: AppType.tituloPara(bp)),
        ),
        const SizedBox(height: AppSpace.s8),
        Text(
          ClientRequestGroupCopy.head(n, first),
          style: AppType.corpo.copyWith(color: AppColors.tintaMedia),
        ),
        if (created != null) ...[
          const SizedBox(height: AppSpace.s4),
          Text(
            AppDates.dateTime(created),
            style: AppType.registo.copyWith(color: AppColors.tintaMedia),
          ),
        ],
        if (made != null) ...[
          const SizedBox(height: AppSpace.s32),
          InlineNotice(
            icon: Icons.check_circle_outline,
            message: ClientRequestGroupCopy.madeTitle(
              c.typeName ?? '',
              made!.officeCount,
            ),
            detail: ClientRequestGroupCopy.madeDetail,
          ),
        ],
        const SizedBox(height: AppSpace.s48),
        SectionHeader(
          title: ClientRequestGroupCopy.sectionOffices(n),
          count: n > 1 ? '$n' : null,
        ),
        const SizedBox(height: AppSpace.s16),
        Text(
          n == 1
              ? ClientRequestGroupCopy.officeNotified
              : ClientRequestGroupCopy.officesHint,
          style: muted,
        ),
        if (n > 1) ...[
          const SizedBox(height: AppSpace.s12),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Padding(
                padding: EdgeInsets.only(top: AppSpace.s4 / 2),
                child: ExcludeSemantics(
                  child: Icon(
                    Icons.history,
                    size: AppSize.iconePequeno,
                    color: AppColors.tintaMedia,
                  ),
                ),
              ),
              const SizedBox(width: AppSpace.s8),
              Expanded(
                child: Text(ClientRequestGroupCopy.dossierNote, style: muted),
              ),
            ],
          ),
        ],
        const SizedBox(height: AppSpace.s16),
        RuledList(
          children: [
            for (final r in c.rows)
              _OfficeRow(key: ValueKey(r.requestId), row: r),
          ],
        ),
        if (note != null && created != null) ...[
          const SizedBox(height: AppSpace.s32),
          MessageNote(
            label: ClientRequestGroupCopy.yourNote,
            dateLabel: AppDates.dateTime(created),
            text: note,
          ),
        ],
        const SizedBox(height: AppSpace.s48),
      ],
    );
  }
}

/// Um escritório: nome (quebra, nunca corta), estado e ação.
class _OfficeRow extends StatelessWidget {
  const _OfficeRow({super.key, required this.row});

  final ClientRequestBatchRow row;

  @override
  Widget build(BuildContext context) {
    final r = row;
    final dateStyle = AppType.registo.copyWith(color: AppColors.tintaMedia);
    final awaiting =
        r.showsStatus && r.status == ClientRequestStatus.awaitingAnswer;
    final total = r.requiredCount > 0 ? r.requiredCount : r.itemCount;

    final Widget status;
    final String action;
    if (r.status == ClientRequestStatus.declined && !r.accessWithdrawn) {
      action = ClientRequestGroupCopy.view;
      // Estado com ícone + palavra (polimento da 006b), como a linha
      // "não pode aceitar" do pedido público (`block`).
      status = Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Padding(
            padding: EdgeInsets.only(top: AppSpace.s4 / 2),
            child: ExcludeSemantics(
              child: Icon(
                Icons.block,
                size: AppSize.iconePequeno,
                color: AppColors.tintaMedia,
              ),
            ),
          ),
          const SizedBox(width: AppSpace.s8),
          Expanded(
            child: Text(
              ClientRequestGroupCopy.refused,
              style: AppType.corpoPequeno.copyWith(color: AppColors.tintaMedia),
            ),
          ),
        ],
      );
    } else if (!r.showsStatus) {
      action = ClientRequestGroupCopy.view;
      status = Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          StampWithDate(
            stamp: StatusStamp(
              status: StampStatus.acessoRetirado,
              semanticsDetail: r.accessWithdrawnAt == null
                  ? null
                  : 'a ${AppDates.dateTime(r.accessWithdrawnAt!)}',
            ),
            date: r.accessWithdrawnAt == null
                ? ''
                : ClientRequestsCopy.withdrawnOn(r.accessWithdrawnAt!),
          ),
          const SizedBox(height: AppSpace.s8),
          Text(
            ClientRequestGroupCopy.withdrawnExplain,
            style: AppType.corpoPequeno.copyWith(color: AppColors.tintaMedia),
          ),
        ],
      );
    } else if (awaiting) {
      final done = r.answeredCount;
      action = done == 0
          ? ClientRequestGroupCopy.respond
          : ClientRequestGroupCopy.keepGoing;
      status = Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            done == 0
                ? ClientRequestGroupCopy.toAnswer(total)
                : RespondCopy.answeredOf(done, total),
            style: AppType.corpoPequeno,
          ),
          const SizedBox(height: AppSpace.s8),
          ItemProgress(total: total, done: done, width: AppSize.colunaEtapa),
        ],
      );
    } else {
      action = ClientRequestGroupCopy.view;
      final sent = r.documentsSentAt;
      status = Wrap(
        spacing: AppSpace.s12,
        runSpacing: AppSpace.s4,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          StageTrack(
            stage: r.stage.number,
            label: ClientRequestsCopy.stageLine(r.stage),
            semanticsLabel: ClientRequestsCopy.stageLine(r.stage),
          ),
          if (sent != null) Text(RespondCopy.sentOn(sent), style: dateStyle),
        ],
      );
    }

    return RequestActionRow(
      text: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Semantics(
            header: true,
            child: Text(r.officeName, style: AppType.corpoForte),
          ),
          const SizedBox(height: AppSpace.s8),
          status,
        ],
      ),
      button: (expand) => SecondaryButton(
        label: action,
        expand: expand,
        onPressed: () => context.push(AppRoutes.clientRequest(r.requestId)),
      ),
    );
  }
}
