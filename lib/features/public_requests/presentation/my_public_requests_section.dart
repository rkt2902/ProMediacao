import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/routes.dart';
import '../../../core/design/tokens.dart';
import '../../../core/design/typography.dart';
import '../../../core/widgets/widgets.dart';
import '../../client_requests/presentation/request_row_layout.dart';
import '../../requests/application/my_public_requests_controller.dart';
import '../../requests/domain/offer_models.dart';
import '../../requests/domain/public_request_models.dart';
import 'offers_copy.dart';
import 'public_requests_copy.dart';

/// Secção "Pedidos públicos" de "Os meus pedidos" (006a, ecrã 6): depois de
/// "Por responder" e antes de "Com quem partilho". Sem pedidos públicos (ou
/// enquanto carrega ou se falhou) não desenha nada: o resto do ecrã não
/// depende dela.
class MyPublicRequestsSection extends StatelessWidget {
  const MyPublicRequestsSection({super.key, required this.controller});

  final MyPublicRequestsController controller;

  @override
  Widget build(BuildContext context) {
    final c = controller;
    if (c.load != RequestsLoad.ready || c.items.isEmpty) {
      return const SizedBox.shrink();
    }
    return Padding(
      padding: const EdgeInsets.only(top: AppSpace.s48),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          SectionHeader(
            title: PublicRequestsCopy.sectionTitle6,
            count: '${c.totalCount}',
          ),
          const SizedBox(height: AppSpace.s12),
          Text(
            PublicRequestsCopy.sectionHelp,
            style: AppType.corpoPequeno.copyWith(color: AppColors.tintaMedia),
          ),
          const SizedBox(height: AppSpace.s16),
          RuledList(
            children: [
              for (final r in c.items) _Row(key: ValueKey(r.id), request: r),
            ],
          ),
          if (c.moreFailed) ...[
            const SizedBox(height: AppSpace.s16),
            InlineNotice(
              kind: NoticeKind.erro,
              message: PublicRequestsCopy.moreFailed,
              actionLabel: PublicRequestsCopy.retry,
              onAction: c.loadMore,
            ),
          ] else if (c.hasMore) ...[
            const SizedBox(height: AppSpace.s16),
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: SecondaryButton(
                label: PublicRequestsCopy.showMore,
                loading: c.loadingMore,
                loadingLabel: PublicRequestsCopy.loadingMore,
                onPressed: c.canLoadMore ? c.loadMore : null,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _Row extends StatelessWidget {
  const _Row({super.key, required this.request});

  final MyPublicRequest request;

  @override
  Widget build(BuildContext context) {
    final r = request;
    final icon = switch (r.phase) {
      PublicRequestPhase.cancelled => Icons.block,
      PublicRequestPhase.confirmed => Icons.check_circle_outline,
      PublicRequestPhase.chosen when r.choice?.state == ChoiceState.refused =>
        Icons.block,
      _ => Icons.schedule,
    };
    final toChoose =
        r.phase == PublicRequestPhase.withOffers ||
        r.phase == PublicRequestPhase.toChoose;
    return RequestActionRow(
      text: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Wrap(
            spacing: AppSpace.s12,
            runSpacing: AppSpace.s4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Semantics(
                header: true,
                child: Text(r.typeName, style: AppType.corpoForte),
              ),
              const TagLabel(PublicRequestsCopy.tag),
            ],
          ),
          const SizedBox(height: AppSpace.s4),
          Text(
            PublicRequestsCopy.inDistrict(r.districtLabel),
            style: AppType.corpoPequeno.copyWith(color: AppColors.tintaMedia),
          ),
          const SizedBox(height: AppSpace.s8),
          Wrap(
            spacing: AppSpace.s12,
            runSpacing: AppSpace.s4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  ExcludeSemantics(
                    child: Icon(
                      icon,
                      size: AppSize.iconePequeno,
                      color: AppColors.tinta,
                    ),
                  ),
                  const SizedBox(width: AppSpace.s8),
                  Flexible(
                    child: Text(
                      OffersCopy.statusLine(r),
                      style: AppType.corpoPequeno,
                    ),
                  ),
                ],
              ),
              Text(
                PublicRequestsCopy.publishedOn(r.publishedAt),
                style: AppType.registo.copyWith(color: AppColors.tintaMedia),
              ),
            ],
          ),
        ],
      ),
      button: (expand) => SecondaryButton(
        label: toChoose
            ? OffersCopy.viewOffers
            : PublicRequestsCopy.viewRequest,
        expand: expand,
        onPressed: () => context.go(AppRoutes.clientPublicRequest(r.id)),
      ),
    );
  }
}
