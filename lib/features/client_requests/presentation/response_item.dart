import 'package:material_ui/material_ui.dart';

import '../../../core/design/motion.dart';
import '../../../core/design/tokens.dart';
import '../../../core/design/typography.dart';
import '../../requests/domain/request_models.dart';
import '../../requests/domain/response_models.dart';
import 'respond_copy.dart';

/// Em que modo se mostra o item: a responder (etapa 1), em leitura (cliente,
/// depois de enviar) ou do mediador (tarefa 4).
enum ResponseItemMode { respond, read, mediator }

/// Item de um pedido (03-design.md, "Item"): ícone de estado (24) + texto do
/// item em `corpoForte` + linha "{natureza} · {estado}" e, por baixo,
/// a resposta no próprio sítio ([child]). Nunca só ícone: o estado está
/// sempre escrito. A leitura de ecrã é uma frase ("Carta de condução,
/// documento, respondido, 1 ficheiro"); os controlos de [child] são nós à
/// parte.
class ResponseItem extends StatelessWidget {
  const ResponseItem({
    super.key,
    required this.label,
    required this.state,
    this.itemKind = ItemKind.document,
    this.fileCount = 0,
    this.mode = ResponseItemMode.respond,
    this.loadingFiles = 0,
    this.hasError = false,
    this.notSaved = false,
    this.natureLabel,
    this.statusText,
    this.child,
    this.padding = const EdgeInsets.symmetric(vertical: AppSpace.s24),
    this.focusNode,
  });

  final String label;
  final ItemResponseState state;
  final ItemKind itemKind;

  /// Ficheiros ligados (para "Respondido · 2 ficheiros").
  final int fileCount;
  final ResponseItemMode mode;

  /// Ficheiros a carregar agora ("A carregar 2 ficheiros").
  final int loadingFiles;

  /// O servidor deu o item em falta ao enviar (5.2): linha de estado a `erro`.
  final bool hasError;

  /// A gravação do Dado falhou (004a, 9b): "· Não guardado" a `erro`; sai
  /// quando a gravação resulta.
  final bool notSaved;

  /// Troca "Documento" (ex.: "Documento · Opcional").
  final String? natureLabel;

  /// Troca o estado escrito (ex.: "Respondido · 1 ficheiro" nas condições).
  final String? statusText;
  final Widget? child;
  final EdgeInsetsGeometry padding;
  final FocusNode? focusNode;

  String get _nature =>
      natureLabel ??
      (itemKind == ItemKind.document
          ? RespondCopy.natureDocument
          : RespondCopy.natureData);

  /// Palavra do estado (a que fica a 600 `tinta` quando respondido).
  String get _state {
    if (statusText != null) return statusText!;
    final sent = mode != ResponseItemMode.respond;
    switch (state) {
      case ItemResponseState.toAnswer:
        return loadingFiles > 0
            ? RespondCopy.loadingFiles(loadingFiles)
            : RespondCopy.toAnswer;
      case ItemResponseState.answered:
        final base = sent ? RespondCopy.sent : RespondCopy.answered;
        return itemKind == ItemKind.document && fileCount > 0
            ? '$base · ${RespondCopy.files(fileCount)}'
            : base;
      case ItemResponseState.covered:
        return RespondCopy.covered;
      case ItemResponseState.removedByClient:
        return RespondCopy.removedByClient;
    }
  }

  (IconData, Color) get _icon => switch (state) {
    ItemResponseState.toAnswer => (Icons.circle_outlined, AppColors.tintaMedia),
    ItemResponseState.answered => (Icons.check_circle, AppColors.tinta),
    ItemResponseState.covered => (
      Icons.remove_circle_outline,
      AppColors.tintaMedia,
    ),
    ItemResponseState.removedByClient => (
      Icons.delete_outline,
      AppColors.tintaMedia,
    ),
  };

  @override
  Widget build(BuildContext context) {
    final (icon, iconColor) = _icon;
    final dur = AppMotion.resolve(context, AppMotion.base);
    final answered = state == ItemResponseState.answered;
    final covered = state == ItemResponseState.covered;
    final stateColor = hasError
        ? AppColors.erro
        : (answered ? AppColors.tinta : AppColors.tintaMedia);
    final stateStyle = AppType.corpoPequeno.copyWith(
      color: stateColor,
      fontWeight: answered || hasError ? FontWeight.w600 : FontWeight.w400,
    );
    final mutedStyle = AppType.corpoPequeno.copyWith(
      color: AppColors.tintaMedia,
    );

    final header = Semantics(
      container: true,
      label: RespondCopy.itemSemantics(
        label,
        _nature,
        notSaved ? '$_state, ${RespondCopy.notSaved}' : _state,
      ),
      excludeSemantics: true,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // O ícone alinha pela 1.ª linha do texto (26 de altura).
          SizedBox(
            height: AppType.corpoForte.height! * AppType.corpoForte.fontSize!,
            child: Center(
              child: AnimatedSwitcher(
                duration: dur,
                switchInCurve: AppMotion.mudar,
                child: Icon(
                  icon,
                  key: ValueKey(state),
                  size: AppSize.icone,
                  color: iconColor,
                ),
              ),
            ),
          ),
          const SizedBox(width: AppSpace.s12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: covered
                      ? AppType.corpo.copyWith(color: AppColors.tintaMedia)
                      : AppType.corpoForte,
                ),
                const SizedBox(height: AppSpace.s4),
                AnimatedSwitcher(
                  duration: dur,
                  switchInCurve: AppMotion.mudar,
                  child: Text.rich(
                    key: ValueKey(_state),
                    TextSpan(
                      style: mutedStyle,
                      children: [
                        TextSpan(
                          text: _state.isEmpty ? _nature : '$_nature · ',
                        ),
                        if (_state.isNotEmpty)
                          TextSpan(text: _state, style: stateStyle),
                        if (notSaved) ...[
                          const TextSpan(text: ' · '),
                          const WidgetSpan(
                            alignment: PlaceholderAlignment.middle,
                            child: Icon(
                              Icons.error_outline,
                              size: AppSize.iconePequeno,
                              color: AppColors.erro,
                            ),
                          ),
                          TextSpan(
                            text: ' ${RespondCopy.notSaved}',
                            style: AppType.corpoPequeno.copyWith(
                              color: AppColors.erro,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );

    Widget content = Padding(
      padding: padding,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          header,
          // Os controlos recolhem (`base`) quando o item fica coberto.
          AnimatedSize(
            duration: dur,
            curve: AppMotion.entrar,
            alignment: Alignment.topCenter,
            child: child == null
                ? const SizedBox(width: double.infinity)
                : Padding(
                    padding: const EdgeInsetsDirectional.only(
                      start: AppSize.icone + AppSpace.s12,
                      top: AppSpace.s12,
                    ),
                    child: child,
                  ),
          ),
        ],
      ),
    );
    if (focusNode != null) {
      content = Focus(
        focusNode: focusNode,
        skipTraversal: true,
        child: content,
      );
    }
    return content;
  }
}
