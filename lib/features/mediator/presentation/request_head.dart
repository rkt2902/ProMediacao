import 'package:material_ui/material_ui.dart';

import '../../../core/design/tokens.dart';
import '../../../core/design/typography.dart';
import '../../../core/format/dates.dart';
import '../../../core/widgets/widgets.dart';
import '../../requests/domain/request_models.dart';
import 'request_copy.dart';

/// Cabeça do pedido do mediador (003, "Hierarquia e separação", nível 1):
/// título, "Para {cliente}" ("De {cliente}" se foi o cliente a pedir), quem e quando, etiquetas e o trilho da etapa.
/// Na etapa 3 e 4 acrescenta "Exportado em … · PDF e Excel".
class RequestHead extends StatelessWidget {
  const RequestHead({super.key, required this.detail, this.exportedLine});

  final RequestDetail detail;

  /// "Exportado em 30 nov 2026, 15:42 · PDF e Excel".
  final String? exportedLine;

  @override
  Widget build(BuildContext context) {
    final bp = AppBreakpoints.fromContext(context);
    final muted = AppType.corpoPequeno.copyWith(color: AppColors.tintaMedia);
    final d = detail;
    final fromClient = d.origin == RequestOrigin.cliente;
    final sent = d.stage.number >= RequestStage.documentsSent.number;
    final stageLabel =
        'Etapa ${d.stage.number} de 4: ${RequestCopy.stageLong(d.stage)}';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Focus(
          autofocus: bp != Breakpoint.compacto,
          child: Semantics(
            header: true,
            child: Text(d.typeName, style: AppType.tituloPara(bp)),
          ),
        ),
        const SizedBox(height: AppSpace.s8),
        Text(
          fromClient
              ? RequestCopy.fromClient(d.clientName)
              : RequestCopy.forClient(d.clientName),
          style: AppType.corpo.copyWith(color: AppColors.tintaMedia),
        ),
        if (d.clientEmail != null) ...[
          const SizedBox(height: AppSpace.s4),
          Text(d.clientEmail!, style: muted),
        ],
        const SizedBox(height: AppSpace.s8),
        Wrap(
          spacing: AppSpace.s12,
          runSpacing: AppSpace.s8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            // Pedido do cliente: a etiqueta já diz quem criou.
            if (!fromClient)
              Text(RequestCopy.createdBy(d.authorName), style: muted),
            if (fromClient) const TagLabel(RequestCopy.originClient),
            Text(AppDates.dateTime(d.createdAt), style: AppType.registo),
            if (!fromClient) const TagLabel(RequestCopy.originMediator),
            if (d.allowPolicyConditions)
              const TagLabel(RequestCopy.policyConditions),
          ],
        ),
        const SizedBox(height: AppSpace.s16),
        Wrap(
          spacing: AppSpace.s12,
          runSpacing: AppSpace.s8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            StageTrack(
              stage: d.stage.number,
              label: stageLabel,
              semanticsLabel: stageLabel,
            ),
            if (sent && d.documentsSentAt != null)
              Text(
                RequestCopy.sentOn(d.documentsSentAt!),
                style: AppType.registo.copyWith(color: AppColors.tintaMedia),
              ),
          ],
        ),
        if (exportedLine != null) ...[
          const SizedBox(height: AppSpace.s8),
          Text(
            exportedLine!,
            style: AppType.registo.copyWith(color: AppColors.tintaMedia),
          ),
        ],
      ],
    );
  }
}
