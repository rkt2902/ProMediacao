import 'package:material_ui/material_ui.dart';

import '../design/tokens.dart';
import '../design/typography.dart';

/// Campo de texto sem rótulo próprio (o rótulo e o estado vivem à volta):
/// altura mínima `campo`, contorno `reguaForte` 1.5 (do tema), uma linha ou
/// várias. [fill] troca o fundo (`realce` para um valor lido por confirmar);
/// [error] pinta o contorno de `erro`.
class AppTextBox extends StatelessWidget {
  const AppTextBox({
    super.key,
    required this.controller,
    required this.semanticsLabel,
    this.focusNode,
    this.onChanged,
    this.onSubmitted,
    this.fill,
    this.error = false,
    this.readOnly = false,
    this.enabled = true,
    this.minLines = 1,
    this.maxLines = 1,
    this.minHeight = AppSize.campo,
    this.autofocus = false,
    this.hint,
    this.leadingIcon,
  });

  final TextEditingController controller;

  /// Nome falado do campo (o rótulo visível está noutro sítio).
  final String semanticsLabel;
  final FocusNode? focusNode;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;
  final Color? fill;
  final bool error;
  final bool readOnly;
  final bool enabled;
  final int minLines;
  final int maxLines;
  final double minHeight;
  final bool autofocus;

  /// Texto de apoio visível enquanto o campo está vazio (ex.: "Procurar
  /// seguradora"), em `tintaMedia`.
  final String? hint;

  /// Ícone antes do texto (`iconePequeno`, `tintaMedia`).
  final IconData? leadingIcon;

  @override
  Widget build(BuildContext context) {
    final multi = maxLines != 1;
    return ConstrainedBox(
      constraints: BoxConstraints(minHeight: minHeight),
      child: Semantics(
        label: semanticsLabel,
        textField: true,
        child: TextField(
          controller: controller,
          focusNode: focusNode,
          autofocus:
              autofocus &&
              AppBreakpoints.fromContext(context) != Breakpoint.compacto,
          onChanged: onChanged,
          onSubmitted: onSubmitted,
          readOnly: readOnly,
          enabled: enabled,
          minLines: minLines,
          maxLines: maxLines,
          keyboardType: multi ? TextInputType.multiline : TextInputType.text,
          // Enter nunca sai do campo (3.2): numa linha só fica onde está.
          textInputAction: multi
              ? TextInputAction.newline
              : TextInputAction.none,
          style: AppType.corpo,
          cursorColor: AppColors.tinta,
          decoration: InputDecoration(
            fillColor: fill,
            hintText: hint,
            hintStyle: AppType.corpo.copyWith(color: AppColors.tintaMedia),
            prefixIcon: leadingIcon == null
                ? null
                : ExcludeSemantics(
                    child: Padding(
                      padding: const EdgeInsetsDirectional.only(
                        start: AppSpace.s12,
                        end: AppSpace.s12,
                      ),
                      child: Icon(
                        leadingIcon,
                        size: AppSize.iconePequeno,
                        color: AppColors.tintaMedia,
                      ),
                    ),
                  ),
            prefixIconConstraints: const BoxConstraints(),
            error: error ? const SizedBox.shrink() : null,
          ),
        ),
      ),
    );
  }
}
