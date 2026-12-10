import 'package:material_ui/material_ui.dart';

import '../../../core/design/tokens.dart';
import '../../../core/design/typography.dart';
import '../../../core/widgets/status_stamp.dart';
import '../../requests/domain/offer_models.dart';
import 'offers_copy.dart';

/// Carimbo de estado de uma oferta do escritório (decisão 4 do gate 2:
/// "Escolhida" a verde com `estadoAtivo`). Ícone + palavra, nunca só cor.
/// O `StatusStamp` partilhado só conhece os estados das partilhas, por isso
/// este tem os cinco das ofertas. Nunca diz quem foi escolhido nem porquê.
class OfferStamp extends StatelessWidget {
  const OfferStamp({super.key, required this.status, this.unavailable = false});

  final OfficeOfferStatus status;

  /// 006c: escritório suspenso e oferta ainda por escolher: "Já não
  /// disponível" (o servidor não muda o estado da linha).
  final bool unavailable;

  static (String, IconData, Color) _look(OfficeOfferStatus s) => switch (s) {
    OfficeOfferStatus.sent => (
      MediatorOffersCopy.stampSent,
      Icons.schedule,
      AppColors.estadoPendente,
    ),
    OfficeOfferStatus.chosen => (
      MediatorOffersCopy.stampChosen,
      Icons.check,
      AppColors.estadoAtivo,
    ),
    OfficeOfferStatus.notChosen => (
      MediatorOffersCopy.stampNotChosen,
      Icons.remove_circle_outline,
      AppColors.estadoInativo,
    ),
    OfficeOfferStatus.expired => (
      MediatorOffersCopy.stampExpired,
      Icons.schedule,
      AppColors.estadoInativo,
    ),
    OfficeOfferStatus.cancelled => (
      MediatorOffersCopy.stampCancelled,
      Icons.block,
      AppColors.estadoInativo,
    ),
  };

  @override
  Widget build(BuildContext context) {
    if (unavailable && status == OfficeOfferStatus.sent) {
      return const StatusStamp(status: StampStatus.indisponivel);
    }
    final (label, icon, color) = _look(status);
    return Semantics(
      container: true,
      label: 'Estado: ${label.toLowerCase()}',
      excludeSemantics: true,
      child: Container(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpace.s8,
          vertical: AppSpace.s4,
        ),
        decoration: BoxDecoration(
          color: AppColors.folha,
          borderRadius: AppRadius.carimboBorda,
          border: Border.all(color: color, width: AppStroke.controlo),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: AppSize.iconePequeno, color: color),
            const SizedBox(width: AppSpace.s4),
            Flexible(
              child: Text(
                label.toUpperCase(),
                style: AppType.carimbo.copyWith(color: color),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
