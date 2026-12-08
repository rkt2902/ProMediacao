import 'package:material_ui/material_ui.dart';

import '../../../core/design/motion.dart';
import '../../../core/design/tokens.dart';
import '../../../core/design/typography.dart';
import '../../../core/widgets/widgets.dart';
import '../../public_requests/presentation/offer_sheet_data.dart';
import '../../public_requests/presentation/public_requests_copy.dart';
import '../../public_requests/presentation/public_summary_rows.dart';
import '../../requests/application/premium_confirm_controller.dart';
import '../../requests/application/refuse_request_controller.dart';
import 'offers_copy.dart';

/// "Confirmar o prémio" (006b, ecrã 16): a primeira secção do pedido
/// nascido da escolha. O valor firme com o desvio ao vivo, o motivo
/// obrigatório acima do máximo e a confirmação antes de enviar (uma só
/// vez). Só existe se o pedido nasceu de uma escolha.
class PremiumConfirmSection extends StatefulWidget {
  const PremiumConfirmSection({super.key, required this.controller});

  final PremiumConfirmController controller;

  @override
  State<PremiumConfirmSection> createState() => _PremiumConfirmSectionState();
}

class _PremiumConfirmSectionState extends State<PremiumConfirmSection> {
  final _text = TextEditingController();

  PremiumConfirmController get c => widget.controller;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Future<void> _confirm() async {
    if (!c.openConfirm()) return;
    final premium = c.premium!;
    final offer = c.context!.offer;
    final reasonLabel = c.reasonRequired
        ? c.reasons.where((r) => r.value == c.reason).firstOrNull?.label
        : null;
    await showConfirmSheet<void>(
      context,
      builder: (sheet) => ListenableBuilder(
        listenable: c,
        builder: (context, _) {
          final busy = c.phase == PremiumPhase.sending;
          return PopScope(
            canPop: !busy,
            child: ConfirmSheet(
              title: MediatorOffersCopy.confirmTitle(premium.format()),
              message: MediatorOffersCopy.confirmMessage(
                indicative: offerPremiumText(offer) ?? '—',
                premium: premium.format(),
                pct: c.reasonRequired ? c.aboveMaxPct : null,
                reason: reasonLabel,
              ),
              errorMessage: c.error == PremiumError.failed
                  ? MediatorOffersCopy.confirmFailed
                  : null,
              confirmLabel: MediatorOffersCopy.confirmAction,
              loadingLabel: MediatorOffersCopy.confirming,
              loading: busy,
              cancelLabel: MediatorOffersCopy.review,
              destructive: false,
              onCancel: () => Navigator.of(sheet).pop(),
              onConfirm: () async {
                final ok = await c.confirm();
                // Recusado pelo servidor: a folha fecha e o motivo fica na
                // secção (já relida).
                if ((ok || c.phase != PremiumPhase.confirming) &&
                    sheet.mounted) {
                  Navigator.of(sheet).pop();
                }
              },
            ),
          );
        },
      ),
    );
    c.dismissConfirm();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: c,
      builder: (context, _) {
        switch (c.load) {
          case PremiumLoad.none:
            return const SizedBox.shrink();
          case PremiumLoad.loading:
            if (c.context == null) {
              return const Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisSize: MainAxisSize.min,
                children: [
                  SectionHeader(title: MediatorOffersCopy.premiumTitle),
                  SizedBox(height: AppSpace.s16),
                  SkeletonRows(count: 3),
                  SizedBox(height: AppSpace.s48),
                ],
              );
            }
          case PremiumLoad.error:
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                const SectionHeader(title: MediatorOffersCopy.premiumTitle),
                const SizedBox(height: AppSpace.s16),
                InlineNotice(
                  kind: NoticeKind.erro,
                  message: MediatorOffersCopy.contextError,
                  actionLabel: MediatorOffersCopy.retry,
                  onAction: c.retry,
                ),
                const SizedBox(height: AppSpace.s48),
              ],
            );
          case PremiumLoad.ready:
            break;
        }
        final ctx = c.context!;
        // Recusado: nada a confirmar (a secção "Recusar" diz o estado).
        if (ctx.refused) return const SizedBox.shrink();
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            const SectionHeader(title: MediatorOffersCopy.premiumTitle),
            const SizedBox(height: AppSpace.s16),
            if (ctx.confirmed)
              _confirmed()
            else if (!ctx.isCurrent)
              InlineNotice(
                kind: NoticeKind.aviso,
                message: MediatorOffersCopy.superseded,
              )
            else
              _form(),
            const SizedBox(height: AppSpace.s48),
          ],
        );
      },
    );
  }

  Widget _confirmed() {
    final ctx = c.context!;
    final muted = AppType.corpoPequeno.copyWith(color: AppColors.tintaMedia);
    final pct = ctx.aboveMaxPct;
    final indicative = offerPremiumText(ctx.offer) ?? '—';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Padding(
              padding: EdgeInsets.only(top: AppSpace.s4 / 2),
              child: ExcludeSemantics(
                child: Icon(Icons.check_circle_outline, size: AppSize.icone),
              ),
            ),
            const SizedBox(width: AppSpace.s8),
            Expanded(
              child: Semantics(
                liveRegion: c.justConfirmed,
                child: Text(
                  MediatorOffersCopy.confirmedLine(
                    ctx.confirmedPremium!.format(),
                    ctx.confirmedAt,
                  ),
                  style: AppType.corpoForte,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: AppSpace.s8),
        Text(
          pct == null || pct <= 0
              ? MediatorOffersCopy.confirmedWithin(indicative)
              : MediatorOffersCopy.confirmedAbove(pct, ctx.confirmReasonLabel),
          style: muted,
        ),
      ],
    );
  }

  Widget _form() {
    final ctx = c.context!;
    final muted = AppType.corpoPequeno.copyWith(color: AppColors.tintaMedia);
    final offer = ctx.offer;
    final error = c.fieldError;
    final premiumError =
        error == PremiumFieldError.premiumMissing ||
            error == PremiumFieldError.premiumInvalid
        ? MediatorOffersCopy.premiumFieldError(error!)
        : null;
    final reasonError =
        error == PremiumFieldError.reasonMissing ||
            error == PremiumFieldError.reasonInvalid
        ? MediatorOffersCopy.premiumFieldError(error!)
        : null;
    final deviation = c.deviation;
    final String? deviationText = switch (deviation) {
      PremiumDeviation.within => MediatorOffersCopy.within,
      PremiumDeviation.belowMin => MediatorOffersCopy.belowMin,
      PremiumDeviation.aboveMax => MediatorOffersCopy.above(
        c.aboveMaxPct ?? 0,
        offer.premiumMax?.format() ?? '',
      ),
      null => null,
    };
    final offline = !c.online;
    final disabledReason = offline ? MediatorOffersCopy.confirmOffline : null;
    final busy = c.phase != PremiumPhase.idle;
    final superseded = c.error == PremiumError.superseded;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          MediatorOffersCopy.chosenIntro(ctx.chosenAt),
          style: AppType.corpo.copyWith(color: AppColors.tintaMedia),
        ),
        if (ctx.confirmUntil != null) ...[
          const SizedBox(height: AppSpace.s8),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (ctx.confirmDeadlinePassed) ...[
                const Padding(
                  padding: EdgeInsets.only(top: AppSpace.s4 / 2),
                  child: ExcludeSemantics(
                    child: Icon(
                      Icons.schedule,
                      size: AppSize.iconePequeno,
                      color: AppColors.estadoPendente,
                    ),
                  ),
                ),
                const SizedBox(width: AppSpace.s8),
              ],
              Expanded(
                child: Text(
                  ctx.confirmDeadlinePassed
                      ? '${MediatorOffersCopy.deadlinePassed(ctx.confirmUntil!)} '
                            '${MediatorOffersCopy.deadlinePassedNote}'
                      : MediatorOffersCopy.deadlineLine(ctx.confirmUntil!),
                  style: muted,
                ),
              ),
            ],
          ),
        ],
        const SizedBox(height: AppSpace.s24),
        // A área de trabalho vive numa folha (polimento da 006b, regra
        // "Hierarquia e separação"): a página mistura leitura e trabalho.
        WorkSheet(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                MediatorOffersCopy.yourOffer(
                  offerPremiumText(offer) ?? '—',
                  offer.insurerLabel,
                ),
                style: AppType.corpoForte,
              ),
              const SizedBox(height: AppSpace.s16),
              // Align: numa coluna `stretch` a largura apertada anulava os 400.
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(
                    maxWidth: AppSize.larguraFormulario,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      LabeledField(
                        label: MediatorOffersCopy.premiumLabel,
                        controller: _text,
                        enabled: !busy,
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        errorText: premiumError,
                        // Centrado na altura do campo (o sufixo tem 48 de altura mínima).
                        trailing: const Center(
                          widthFactor: 1,
                          child: Text(MediatorOffersCopy.euro),
                        ),
                        onChanged: c.setPremium,
                      ),
                      if (deviationText != null) ...[
                        const SizedBox(height: AppSpace.s8),
                        Semantics(
                          liveRegion: true,
                          child: deviation == PremiumDeviation.aboveMax
                              ? Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    const Padding(
                                      padding: EdgeInsets.only(
                                        top: AppSpace.s4 / 2,
                                      ),
                                      child: Icon(
                                        Icons.warning_amber,
                                        size: AppSize.iconePequeno,
                                        color: AppColors.estadoPendente,
                                      ),
                                    ),
                                    const SizedBox(width: AppSpace.s8),
                                    Expanded(
                                      child: Text(
                                        deviationText,
                                        style: AppType.corpoForte,
                                      ),
                                    ),
                                  ],
                                )
                              : Text(deviationText, style: muted),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
              AnimatedSize(
                duration: AppMotion.resolve(context, AppMotion.base),
                curve: AppMotion.mudar,
                alignment: Alignment.topCenter,
                child: c.reasonRequired
                    ? Padding(
                        padding: const EdgeInsets.only(top: AppSpace.s24),
                        child: _reasons(reasonError),
                      )
                    : const SizedBox(width: double.infinity),
              ),
              const SizedBox(height: AppSpace.s24),
              Text(MediatorOffersCopy.premiumSupport, style: muted),
              if (superseded || c.error == PremiumError.notFound) ...[
                const SizedBox(height: AppSpace.s16),
                InlineNotice(
                  kind: NoticeKind.aviso,
                  message: superseded
                      ? MediatorOffersCopy.superseded
                      : MediatorOffersCopy.requestGone,
                ),
              ] else if (c.error == PremiumError.refused) ...[
                const SizedBox(height: AppSpace.s16),
                InlineNotice(
                  kind: NoticeKind.aviso,
                  message: MediatorOffersCopy.refusedMeanwhile,
                ),
              ],
              const SizedBox(height: AppSpace.s24),
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: PrimaryButton(
                  label: MediatorOffersCopy.confirmAction,
                  loading: c.phase == PremiumPhase.sending,
                  loadingLabel: MediatorOffersCopy.confirming,
                  onPressed: c.canConfirm ? _confirm : null,
                  disabledReason: disabledReason,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _reasons(String? error) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        FieldLabel(MediatorOffersCopy.reasonLabel),
        const SizedBox(height: AppSpace.s8),
        Semantics(
          container: true,
          label: '${MediatorOffersCopy.reasonLabel}, obrigatório',
          child: RuledList(
            children: [
              for (final r in c.reasons)
                CheckRow(
                  radio: true,
                  label: r.label,
                  checked: c.reason == r.value,
                  onChanged: (_) => c.setReason(r.value),
                ),
            ],
          ),
        ),
        if (error != null) ...[
          const SizedBox(height: AppSpace.s8),
          Semantics(
            liveRegion: true,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(
                  Icons.error_outline,
                  size: AppSize.iconePequeno,
                  color: AppColors.erro,
                ),
                const SizedBox(width: AppSpace.s8),
                Expanded(
                  child: Text(
                    error,
                    style: AppType.corpoPequeno.copyWith(color: AppColors.erro),
                  ),
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}

/// "Pedido público" (só leitura): o resumo que o cliente publicou e a oferta
/// que escolheu, a folha da oferta em modo compacto (a coluna é 640 em todos
/// os tamanhos: lado a lado, a lista do resumo não cabe).
class PublicOriginSection extends StatelessWidget {
  const PublicOriginSection({super.key, required this.controller});

  final PremiumConfirmController controller;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final ctx = controller.context;
        if (controller.load != PremiumLoad.ready || ctx == null) {
          return const SizedBox.shrink();
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            const SectionHeader(title: MediatorOffersCopy.publicTitle),
            const SizedBox(height: AppSpace.s12),
            Text(
              MediatorOffersCopy.publicSupport,
              style: AppType.corpo.copyWith(color: AppColors.tintaMedia),
            ),
            const SizedBox(height: AppSpace.s24),
            PublicSummarySheet(
              title: ctx.typeName,
              subtitle: PublicRequestsCopy.publicIn(
                summaryDistrict(ctx.summary) ?? ctx.districtLabel,
              ),
              reference: ctx.ref.isEmpty ? null : ctx.ref,
              rows: summaryRows(ctx.summary),
              showSimplifications: false,
              selectable: false,
            ),
            const SizedBox(height: AppSpace.s16),
            OfferSheet(
              data: offerSheetDataFor(
                ctx.offer,
                receivedLabel: MediatorOffersCopy.sentSheetKicker,
              ),
              compact: true,
              semanticsLabel: 'A sua oferta, ${ctx.offer.officeName}',
            ),
            const SizedBox(height: AppSpace.s48),
          ],
        );
      },
    );
  }
}

/// "Recusar o pedido" (bloco no fim; final: o cliente pode escolher outra
/// oferta e o acesso aos dados dele mantém-se até ele o retirar).
class RefuseBlock extends StatelessWidget {
  const RefuseBlock({super.key, required this.controller});

  final RefuseRequestController controller;

  Future<void> _open(BuildContext context) async {
    final c = controller;
    if (!c.openRefuse()) return;
    await showConfirmSheet<void>(
      context,
      builder: (sheet) => ListenableBuilder(
        listenable: c,
        builder: (context, _) {
          final busy = c.phase == RefusePhase.refusing;
          return PopScope(
            canPop: !busy,
            child: ConfirmSheet(
              title: MediatorOffersCopy.refuseTitle,
              message: MediatorOffersCopy.refuseMessage,
              body: Text(
                MediatorOffersCopy.refuseDetail,
                style: AppType.corpoPequeno.copyWith(
                  color: AppColors.tintaMedia,
                ),
              ),
              errorMessage: c.error == RefuseError.failed
                  ? MediatorOffersCopy.refuseFailed
                  : null,
              confirmLabel: MediatorOffersCopy.refuseAction,
              loadingLabel: MediatorOffersCopy.refusing,
              loading: busy,
              cancelLabel: MediatorOffersCopy.cancel,
              onCancel: () => Navigator.of(sheet).pop(),
              onConfirm: () async {
                final ok = await c.confirmRefuse();
                if ((ok || c.error == RefuseError.notAllowed) &&
                    sheet.mounted) {
                  Navigator.of(sheet).pop();
                }
              },
            ),
          );
        },
      ),
    );
    c.dismissRefuse();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final c = controller;
        final muted = AppType.corpo.copyWith(color: AppColors.tintaMedia);
        if (c.refused) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              const AppRule(),
              const SizedBox(height: AppSpace.s24),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const ExcludeSemantics(
                    child: Icon(Icons.block, size: AppSize.icone),
                  ),
                  const SizedBox(width: AppSpace.s8),
                  Expanded(
                    child: Semantics(
                      liveRegion: true,
                      child: Text(
                        MediatorOffersCopy.refusedLine(c.refusedAt),
                        style: AppType.corpoForte,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AppSpace.s8),
              Text(MediatorOffersCopy.refusedNote, style: muted),
            ],
          );
        }
        if (!c.showRefuse) {
          return c.error == RefuseError.notAllowed
              ? InlineNotice(
                  kind: NoticeKind.aviso,
                  message: MediatorOffersCopy.refuseNotAllowed,
                )
              : const SizedBox.shrink();
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            const AppRule(),
            const SizedBox(height: AppSpace.s24),
            Text(MediatorOffersCopy.refuseSupport, style: muted),
            const SizedBox(height: AppSpace.s16),
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: SecondaryButton(
                label: MediatorOffersCopy.refuseAction,
                danger: true,
                onPressed: c.canRefuse ? () => _open(context) : null,
                disabledReason: c.online
                    ? null
                    : MediatorOffersCopy.refuseOffline,
              ),
            ),
          ],
        );
      },
    );
  }
}

/// "Confirmar o prémio" e "Pedido público" de um pedido nascido de uma
/// escolha, para qualquer etapa (a 006b confirma o prémio com os dados
/// completos, depois de o cliente responder). Partilhado pelas duas vistas
/// do pedido do mediador.
class ChosenTopSections extends StatelessWidget {
  const ChosenTopSections({
    super.key,
    required this.premium,
    required this.refuse,
  });

  final PremiumConfirmController premium;
  final RefuseRequestController? refuse;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        // Recusado (agora ou antes): já não há prémio a confirmar.
        ListenableBuilder(
          listenable: refuse ?? premium,
          builder: (context, _) => refuse?.refused == true
              ? const SizedBox.shrink()
              : PremiumConfirmSection(controller: premium),
        ),
        PublicOriginSection(controller: premium),
      ],
    );
  }
}

/// "Recusar" no fim do pedido (etapas 1 a 3), só quando o contexto da
/// escolha já foi lido.
class ChosenRefuseSection extends StatelessWidget {
  const ChosenRefuseSection({
    super.key,
    required this.premium,
    required this.refuse,
  });

  final PremiumConfirmController premium;
  final RefuseRequestController refuse;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: premium,
      builder: (context, _) => premium.load == PremiumLoad.ready
          ? Padding(
              padding: const EdgeInsets.only(top: AppSpace.s48),
              child: RefuseBlock(controller: refuse),
            )
          : const SizedBox.shrink(),
    );
  }
}
