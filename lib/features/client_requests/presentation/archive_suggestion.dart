import 'package:material_ui/material_ui.dart';

import '../../../core/design/tokens.dart';
import '../../../core/design/typography.dart';
import '../../../core/widgets/widgets.dart';
import '../../requests/domain/response_models.dart';
import 'respond_copy.dart';

/// Sugestão do arquivo (4.1), no item e no lugar dos controlos: aviso
/// informativo com dois botões iguais dentro da caixa (a decisão é do
/// cliente sobre os seus dados). "Carregar outro" troca o aviso pelos
/// controlos normais; "Usar" põe o ficheiro na caixa.
class ArchiveSuggestionNotice extends StatelessWidget {
  const ArchiveSuggestionNotice({
    super.key,
    required this.suggestion,
    required this.onUse,
    required this.onDismiss,
    this.enabled = true,
    this.busy = false,
    this.disabledReason,
  });

  final ArchiveSuggestion suggestion;
  final VoidCallback onUse;
  final VoidCallback onDismiss;
  final bool enabled;

  /// A ligar ("Usar este documento" com indicador).
  final bool busy;
  final String? disabledReason;

  @override
  Widget build(BuildContext context) {
    final compact = AppBreakpoints.fromContext(context) == Breakpoint.compacto;
    final use = SecondaryButton(
      label: RespondCopy.useSuggestion,
      expand: true,
      loading: busy,
      loadingLabel: RespondCopy.useSuggestion,
      onPressed: enabled ? onUse : null,
    );
    final other = SecondaryButton(
      label: RespondCopy.uploadAnother,
      expand: true,
      onPressed: enabled && !busy ? onDismiss : null,
    );
    return InlineNotice(
      icon: Icons.history,
      message: RespondCopy.suggestionTitle,
      detail: RespondCopy.suggestionDetail(suggestion),
      actions: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (compact) ...[
            use,
            const SizedBox(height: AppSpace.s12),
            other,
          ] else
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(child: use),
                const SizedBox(width: AppSpace.s12),
                Expanded(child: other),
              ],
            ),
          if (!enabled && disabledReason != null) ...[
            const SizedBox(height: AppSpace.s8),
            Text(
              disabledReason!,
              style: AppType.corpoPequeno.copyWith(color: AppColors.tintaMedia),
            ),
          ],
        ],
      ),
    );
  }
}
