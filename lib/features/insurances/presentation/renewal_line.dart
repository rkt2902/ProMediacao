import 'package:material_ui/material_ui.dart';

import '../../../core/design/tokens.dart';
import '../../../core/design/typography.dart';
import '../domain/insurance_models.dart';
import 'insurances_copy.dart';

/// "Renova em 24 dias" (03-design, ecrã 2). A urgência diz-se pelo peso e
/// pelo ícone, nunca só pela cor: mais de 60 dias, só a frase a 400; até 60
/// dias (inclui "amanhã" e "hoje"), `schedule` e a frase a 600; data passada,
/// `warning_amber` a `estadoPendente` e "Data passada há N dias" a 600.
/// [alwaysIcon] (cabeça do detalhe) leva sempre ícone, com o peso de sempre.
class RenewalLine extends StatelessWidget {
  const RenewalLine({
    super.key,
    required this.insurance,
    this.style,
    this.alwaysIcon = false,
  });

  final ClientInsurance insurance;
  final TextStyle? style;
  final bool alwaysIcon;

  @override
  Widget build(BuildContext context) {
    final i = insurance;
    final base = style ?? AppType.corpoPequeno;
    final passed = i.needsUpdate;
    final soon = i.renewsSoon;
    final showIcon = alwaysIcon || passed || soon;
    final text = Text(
      InsurancesCopy.renewal(i.daysLeft),
      style: (passed || soon)
          ? base.copyWith(fontWeight: FontWeight.w600)
          : base,
    );
    if (!showIcon) return text;
    return Row(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ExcludeSemantics(
          child: Padding(
            padding: const EdgeInsets.only(top: AppSpace.s4),
            child: Icon(
              passed ? Icons.warning_amber : Icons.schedule,
              size: AppSize.iconePequeno,
              color: passed ? AppColors.estadoPendente : AppColors.tinta,
            ),
          ),
        ),
        const SizedBox(width: AppSpace.s8),
        Flexible(child: text),
      ],
    );
  }
}
