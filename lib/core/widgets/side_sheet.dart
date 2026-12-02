import 'package:material_ui/material_ui.dart';

import '../design/motion.dart';
import '../design/tokens.dart';

/// Folha lateral de `folhaLateral` 440 à direita, com véu, Esc para fechar e
/// o foco devolvido a quem a abriu (como o painel de notificações). Para o
/// "documento ao lado" no médio (004a, 3.4).
Future<T?> showSideSheet<T>(
  BuildContext context, {
  required WidgetBuilder builder,
}) async {
  final origin = FocusManager.instance.primaryFocus;
  final result = await showGeneralDialog<T>(
    context: context,
    barrierDismissible: true,
    barrierLabel: MaterialLocalizations.of(context).modalBarrierDismissLabel,
    barrierColor: AppColors.veu,
    transitionDuration: AppMotion.resolve(context, AppMotion.lento),
    pageBuilder: (context, _, _) => Align(
      alignment: AlignmentDirectional.centerEnd,
      child: SizedBox(
        width: AppSize.folhaLateral,
        height: double.infinity,
        child: DecoratedBox(
          decoration: const BoxDecoration(
            color: AppColors.folha,
            boxShadow: AppShadow.superficie,
          ),
          child: Material(
            color: AppColors.folha,
            child: SafeArea(child: Builder(builder: builder)),
          ),
        ),
      ),
    ),
    transitionBuilder: (context, animation, _, child) {
      final curved = CurvedAnimation(
        parent: animation,
        curve: AppMotion.entrar,
        reverseCurve: AppMotion.sair,
      );
      return SlideTransition(
        position: Tween<Offset>(
          begin: const Offset(1, 0),
          end: Offset.zero,
        ).animate(curved),
        child: child,
      );
    },
  );
  if (origin != null && origin.context != null && origin.canRequestFocus) {
    origin.requestFocus();
  }
  return result;
}
