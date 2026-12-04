import 'package:material_ui/material_ui.dart';

import '../../../app/routes.dart';
import '../../../core/design/motion.dart';
import '../../../core/design/tokens.dart';
import '../../../core/design/typography.dart';
import '../../../core/widgets/widgets.dart';
import '../../requests/application/public_requests_entry_controller.dart';
import 'public_requests_copy.dart';
import 'request_parts.dart';

/// A entrada "Pedidos públicos" por baixo da cabeça de Clientes (006a,
/// ecrã 7), só depois de aderir: "{n} abertos nos seus tipos e distritos" e
/// "Ver pedidos públicos". Entra com opacidade e altura (`base`).
class PublicRequestsHeadEntry extends StatelessWidget {
  const PublicRequestsHeadEntry({super.key, required this.entry});

  final PublicRequestsEntryController entry;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: entry,
      builder: (context, _) {
        final show = entry.showListEntry;
        final dur = AppMotion.resolve(context, AppMotion.base);
        return AnimatedSize(
          duration: dur,
          curve: AppMotion.entrar,
          alignment: Alignment.topCenter,
          child: AnimatedOpacity(
            opacity: show ? 1 : 0,
            duration: dur,
            curve: AppMotion.entrar,
            child: show
                ? Padding(
                    padding: const EdgeInsets.only(top: AppSpace.s32),
                    child: _content(context),
                  )
                : const SizedBox(width: double.infinity),
          ),
        );
      },
    );
  }

  Widget _content(BuildContext context) {
    final compact = AppBreakpoints.fromContext(context) == Breakpoint.compacto;
    final text = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Semantics(
          header: true,
          child: Text(MediatorPublicCopy.entryTitle, style: AppType.corpoForte),
        ),
        const SizedBox(height: AppSpace.s4),
        Text(
          MediatorPublicCopy.entryOpen(entry.openCount),
          style: AppType.corpo.copyWith(color: AppColors.tintaMedia),
        ),
      ],
    );
    final action = TextAction(
      label: MediatorPublicCopy.entryView,
      icon: Icons.arrow_forward,
      onPressed: () => goTo(context, AppRoutes.mediatorPublicRequests),
    );
    return RuledList(
      children: [
        RuledRow(
          padding: const EdgeInsets.symmetric(vertical: AppSpace.s12),
          child: compact
              ? Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    text,
                    const SizedBox(height: AppSpace.s8),
                    action,
                  ],
                )
              : Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Expanded(child: text),
                    const SizedBox(width: AppSpace.s16),
                    action,
                  ],
                ),
        ),
      ],
    );
  }
}
