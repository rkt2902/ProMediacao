import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/design/motion.dart';
import '../../../core/design/tokens.dart';
import '../../../core/design/typography.dart';
import '../../../core/widgets/widgets.dart';
import 'insurances_copy.dart';

/// Folha lateral do detalhe e do formulário em médio e largo (03-design,
/// ecrãs 3 e 4): véu, painel de `folhaLateral` 440 a deslizar da direita
/// (`lento` / `entrar`; sai `lento` / `sair`), cabeça com o título e
/// "Fechar", corpo com scroll e barra fixa em baixo. Esc, véu e "Fechar"
/// chamam [onClose] (a navegação é de quem a usa) depois de a folha sair.
///
/// Vive por cima da lista, dentro da própria página da rota (o endereço
/// próprio é o do seguro): por isso não é um `showSideSheet`, que seria uma
/// rota à parte sem relação com o endereço.
class InsuranceSheet extends StatefulWidget {
  const InsuranceSheet({
    super.key,
    required this.title,
    required this.body,
    required this.onClose,
    this.bar,
  });

  final String title;
  final Widget body;

  /// Barra fixa em baixo (ações); nula = sem barra.
  final Widget? bar;
  final VoidCallback onClose;

  @override
  State<InsuranceSheet> createState() => _InsuranceSheetState();
}

class _InsuranceSheetState extends State<InsuranceSheet>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl = AnimationController(vsync: this);
  bool _closing = false;
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    _ctrl.duration = AppMotion.resolve(context, AppMotion.lento);
    _ctrl.reverseDuration = AppMotion.resolve(context, AppMotion.lento);
    _ctrl.forward();
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  Future<void> _close() async {
    if (_closing) return;
    _closing = true;
    await _ctrl.reverse();
    if (mounted) widget.onClose();
  }

  @override
  Widget build(BuildContext context) {
    final curved = CurvedAnimation(
      parent: _ctrl,
      curve: AppMotion.entrar,
      reverseCurve: AppMotion.sair,
    );
    return CallbackShortcuts(
      bindings: {const SingleActivator(LogicalKeyboardKey.escape): _close},
      child: Stack(
        children: [
          Positioned.fill(
            child: FadeTransition(
              opacity: CurvedAnimation(parent: _ctrl, curve: Curves.linear),
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: _close,
                child: const ColoredBox(color: AppColors.veu),
              ),
            ),
          ),
          Align(
            alignment: AlignmentDirectional.centerEnd,
            child: SlideTransition(
              position: Tween<Offset>(
                begin: const Offset(1, 0),
                end: Offset.zero,
              ).animate(curved),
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
                    child: SafeArea(
                      child: FocusScope(
                        autofocus: true,
                        child: Semantics(
                          scopesRoute: true,
                          namesRoute: true,
                          explicitChildNodes: true,
                          label: widget.title,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Padding(
                                padding: const EdgeInsets.fromLTRB(
                                  AppSpace.s24,
                                  AppSpace.s16,
                                  AppSpace.s24,
                                  AppSpace.s16,
                                ),
                                child: Row(
                                  children: [
                                    Expanded(
                                      child: Focus(
                                        autofocus: true,
                                        child: Semantics(
                                          header: true,
                                          child: Text(
                                            widget.title,
                                            style: AppType.subtitulo,
                                          ),
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: AppSpace.s12),
                                    TextAction(
                                      label: InsurancesCopy.close,
                                      icon: Icons.close,
                                      onPressed: _close,
                                    ),
                                  ],
                                ),
                              ),
                              const AppRule(),
                              Expanded(
                                child: SingleChildScrollView(
                                  padding: const EdgeInsets.fromLTRB(
                                    AppSpace.s24,
                                    AppSpace.s16,
                                    AppSpace.s24,
                                    AppSpace.s24,
                                  ),
                                  child: widget.body,
                                ),
                              ),
                              if (widget.bar != null) ...[
                                const AppRule(),
                                Padding(
                                  padding: const EdgeInsets.all(AppSpace.s24),
                                  child: widget.bar,
                                ),
                              ],
                            ],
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
      ),
    );
  }
}
