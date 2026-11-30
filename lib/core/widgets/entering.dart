import 'package:material_ui/material_ui.dart';

import '../design/motion.dart';

/// Entra com opacidade e altura (`lento` / `entrar`) ao ser criado.
class Entering extends StatelessWidget {
  const Entering({super.key, required this.child, this.enabled = true});

  final bool enabled;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (!enabled) return child;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: AppMotion.resolve(context, AppMotion.lento),
      curve: AppMotion.entrar,
      builder: (context, t, child) => Opacity(
        opacity: t,
        child: ClipRect(
          child: Align(
            alignment: Alignment.topCenter,
            heightFactor: t,
            child: child,
          ),
        ),
      ),
      child: child,
    );
  }
}
