import 'package:material_ui/material_ui.dart';

import '../../../core/design/tokens.dart';
import '../../../core/design/typography.dart';
import '../../../core/widgets/widgets.dart';
import '../../requests/application/public_request_offers_controller.dart';
import '../../requests/domain/offer_models.dart';
import 'offers_copy.dart';

/// Decisão 3 (3.7): "E o acesso de {escritório}?" com dois botões iguais,
/// ambos contorno (a decisão é sobre os dados da cliente: nenhum é o
/// principal). Devolve para onde ir (a página de escolha com a resposta), ou
/// nulo se a pergunta foi fechada sem resposta.
Future<ChooseNavigation?> showPreviousAccessSheet(
  BuildContext context,
  PublicRequestOffersController c,
) async {
  final choice = c.choice;
  final office = choice?.officeName ?? '';
  final result = await showConfirmSheet<ChooseNavigation>(
    context,
    builder: (sheet) {
      final compact = AppBreakpoints.fromContext(sheet) == Breakpoint.compacto;
      final keep = SecondaryButton(
        label: OffersCopy.keepAccess,
        principal: compact,
        expand: compact,
        onPressed: () => Navigator.of(
          sheet,
        ).pop(c.answerPreviousAccess(PreviousAccessDecision.keep)),
      );
      final withdraw = SecondaryButton(
        label: OffersCopy.withdrawAccess,
        principal: compact,
        expand: compact,
        onPressed: () => Navigator.of(
          sheet,
        ).pop(c.answerPreviousAccess(PreviousAccessDecision.withdraw)),
      );
      return Semantics(
        scopesRoute: true,
        explicitChildNodes: true,
        namesRoute: true,
        label: OffersCopy.previousAccessTitle(office),
        child: Padding(
          padding: EdgeInsets.fromLTRB(
            compact ? AppSpace.s16 : AppSpace.s24,
            AppSpace.s24,
            compact ? AppSpace.s16 : AppSpace.s24,
            AppSpace.s24,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Focus(
                autofocus: true,
                child: Text(
                  OffersCopy.previousAccessTitle(office),
                  style: AppType.subtitulo,
                ),
              ),
              const SizedBox(height: AppSpace.s12),
              Text(
                OffersCopy.previousAccessMessage(office, choice?.chosenAt),
                style: AppType.corpo,
              ),
              const SizedBox(height: AppSpace.s24),
              ButtonPair(fill: true, first: keep, second: withdraw),
            ],
          ),
        ),
      );
    },
  );
  if (result == null) c.dismissPreviousAccess();
  return result;
}

/// 3.9: "Retirar o acesso a {escritório}?" (destrutivo), com "A retirar…" e o
/// erro dentro da folha.
Future<void> showWithdrawAccessSheet(
  BuildContext context,
  PublicRequestOffersController c,
) async {
  if (!c.openWithdraw()) return;
  final office = c.choice?.officeName ?? '';
  final typeName = c.request?.typeName ?? '';
  await showConfirmSheet<void>(
    context,
    builder: (sheet) => ListenableBuilder(
      listenable: c,
      builder: (context, _) {
        final busy = c.withdrawPhase == WithdrawPhase.withdrawing;
        return PopScope(
          canPop: !busy,
          child: ConfirmSheet(
            title: OffersCopy.withdrawTitle(office),
            message: OffersCopy.withdrawMessage(typeName),
            errorMessage: c.withdrawFailed ? OffersCopy.withdrawFailed : null,
            confirmLabel: OffersCopy.withdrawAccess,
            loadingLabel: OffersCopy.withdrawing,
            loading: busy,
            cancelLabel: OffersCopy.keepAccess,
            onCancel: () => Navigator.of(sheet).pop(),
            onConfirm: () async {
              final ok = await c.confirmWithdraw();
              if (ok && sheet.mounted) Navigator.of(sheet).pop();
            },
          ),
        );
      },
    ),
  );
  c.dismissWithdraw();
}
