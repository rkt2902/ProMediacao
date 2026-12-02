import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../design/motion.dart';
import '../design/tokens.dart';
import '../design/typography.dart';
import 'app_pressable.dart';

/// Conteúdo de um toast (regra "Feedback e estados", degrau 5).
class StatusToastMessage {
  const StatusToastMessage({
    required this.message,
    this.icon = Icons.check_circle_outline,
    this.actionLabel,
    this.onAction,
  });

  /// Frase curta ("Documentos verificados.").
  final String message;

  /// `check_circle_outline` (feito) ou `warning_amber` (precisa de atenção).
  final IconData icon;

  /// Uma só ação, "Ver": leva ao elemento e dá-lhe foco.
  final String? actionLabel;
  final VoidCallback? onAction;
}

/// Um toast de cada vez: mostrar outro substitui o anterior (nunca
/// empilhados). O estado equivalente vive sempre no elemento; o toast só
/// aponta (só para o que acabou fora da janela visível, ou numa folha que
/// fechou).
class StatusToastController extends ChangeNotifier {
  StatusToastMessage? _current;
  int _serial = 0;

  StatusToastMessage? get current => _current;

  /// Muda a cada toast novo (para o cross-fade e para reiniciar o tempo).
  int get serial => _serial;

  void show(StatusToastMessage message) {
    _current = message;
    _serial++;
    notifyListeners();
  }

  void dismiss() {
    if (_current == null) return;
    _current = null;
    notifyListeners();
  }
}

/// Coloca o toast por cima de [child]: em compacto e médio à largura da
/// coluna, a `s16` acima de [bottomInset] (a barra fixa); em largo, à
/// esquerda da moldura, a `s24` do fundo, até `dialogo` 480.
class StatusToastHost extends StatefulWidget {
  const StatusToastHost({
    super.key,
    required this.controller,
    required this.child,
    this.bottomInset = 0,
  });

  final StatusToastController controller;
  final Widget child;

  /// Altura da barra fixa por baixo (o toast fica `s16` acima dela).
  final double bottomInset;

  @override
  State<StatusToastHost> createState() => _StatusToastHostState();
}

class _StatusToastHostState extends State<StatusToastHost> {
  Timer? _timer;
  bool _paused = false;
  bool _handler = false;
  int _timerSerial = -1;

  StatusToastController get c => widget.controller;

  @override
  void initState() {
    super.initState();
    c.addListener(_onChange);
    _onChange();
  }

  @override
  void didUpdateWidget(StatusToastHost old) {
    super.didUpdateWidget(old);
    if (old.controller != c) {
      old.controller.removeListener(_onChange);
      c.addListener(_onChange);
    }
  }

  @override
  void dispose() {
    c.removeListener(_onChange);
    _timer?.cancel();
    _removeHandler();
    super.dispose();
  }

  bool _onKey(KeyEvent e) {
    if (e is KeyDownEvent && e.logicalKey == LogicalKeyboardKey.escape) {
      c.dismiss();
      return true;
    }
    return false;
  }

  void _removeHandler() {
    if (!_handler) return;
    HardwareKeyboard.instance.removeHandler(_onKey);
    _handler = false;
  }

  void _onChange() {
    if (c.current == null) {
      _timer?.cancel();
      _timerSerial = -1;
      _removeHandler();
    } else {
      if (!_handler) {
        HardwareKeyboard.instance.addHandler(_onKey);
        _handler = true;
      }
      if (_timerSerial != c.serial) {
        _timerSerial = c.serial;
        _paused = false;
        _arm();
      }
    }
    if (mounted) setState(() {});
  }

  void _arm() {
    _timer?.cancel();
    _timer = Timer(AppMotion.toast, () {
      if (_paused) return;
      c.dismiss();
    });
  }

  void _pause(bool paused) {
    _paused = paused;
    if (paused) {
      _timer?.cancel();
    } else if (c.current != null) {
      _arm();
    }
  }

  @override
  Widget build(BuildContext context) {
    final bp = AppBreakpoints.fromContext(context);
    final margin = AppBreakpoints.margin(bp);
    final current = c.current;
    final dur = AppMotion.resolve(context, AppMotion.base);
    final maxWidth = switch (bp) {
      Breakpoint.compacto => double.infinity,
      Breakpoint.medio => AppSize.larguraLeitura,
      Breakpoint.largo => AppSize.dialogo,
    };
    final bottom =
        widget.bottomInset +
        (bp == Breakpoint.largo ? AppSpace.s24 : AppSpace.s16);
    return Stack(
      children: [
        widget.child,
        Positioned.fill(
          child: IgnorePointer(
            ignoring: current == null,
            child: Padding(
              padding: EdgeInsets.fromLTRB(margin, 0, margin, bottom),
              child: Align(
                alignment: Alignment.bottomCenter,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(
                    maxWidth: AppSize.larguraLista,
                  ),
                  child: Align(
                    alignment: AlignmentDirectional.bottomStart,
                    child: ConstrainedBox(
                      constraints: BoxConstraints(maxWidth: maxWidth),
                      child: AnimatedSwitcher(
                        duration: dur,
                        switchInCurve: AppMotion.entrar,
                        switchOutCurve: AppMotion.sair,
                        transitionBuilder: (child, a) =>
                            FadeTransition(opacity: a, child: child),
                        child: current == null
                            ? const SizedBox.shrink(key: ValueKey('none'))
                            : MouseRegion(
                                key: ValueKey('toast-${c.serial}'),
                                onEnter: (_) => _pause(true),
                                onExit: (_) => _pause(false),
                                child: Focus(
                                  skipTraversal: true,
                                  canRequestFocus: false,
                                  onFocusChange: _pause,
                                  child: StatusToast(
                                    message: current,
                                    onClose: c.dismiss,
                                  ),
                                ),
                              ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// O toast: fundo `tinta`, texto `sobreTinta`, ícone, uma ação sublinhada.
/// Região viva educada.
class StatusToast extends StatelessWidget {
  const StatusToast({super.key, required this.message, this.onClose});

  final StatusToastMessage message;

  /// Chamado depois da ação (o toast fecha-se).
  final VoidCallback? onClose;

  @override
  Widget build(BuildContext context) {
    final style = AppType.corpo.copyWith(color: AppColors.sobreTinta);
    return Semantics(
      container: true,
      liveRegion: true,
      child: Container(
        constraints: const BoxConstraints(minHeight: AppSize.alvoMinimo),
        padding: const EdgeInsets.fromLTRB(
          AppSpace.s16,
          AppSpace.s4,
          AppSpace.s8,
          AppSpace.s4,
        ),
        decoration: const BoxDecoration(
          color: AppColors.tinta,
          borderRadius: AppRadius.controloBorda,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            ExcludeSemantics(
              child: Icon(
                message.icon,
                size: AppSize.iconePequeno,
                color: AppColors.sobreTinta,
              ),
            ),
            const SizedBox(width: AppSpace.s12),
            Flexible(child: Text(message.message, style: style)),
            if (message.actionLabel != null) ...[
              const SizedBox(width: AppSpace.s12),
              AppPressable(
                onPressed: () {
                  message.onAction?.call();
                  onClose?.call();
                },
                builder: (context, s) => ConstrainedBox(
                  constraints: const BoxConstraints(
                    minHeight: AppSize.alvoMinimo,
                    minWidth: AppSize.alvoMinimo,
                  ),
                  child: Center(
                    widthFactor: 1,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppSpace.s8,
                      ),
                      child: Text(
                        message.actionLabel!,
                        style: AppType.corpoPequeno.copyWith(
                          fontWeight: FontWeight.w600,
                          color: AppColors.sobreTinta,
                          decoration: TextDecoration.underline,
                          decorationColor: AppColors.sobreTinta,
                          decorationThickness: s.hovered || s.pressed
                              ? AppStroke.foco
                              : AppStroke.fino,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
