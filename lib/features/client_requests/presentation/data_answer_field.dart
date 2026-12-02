import 'package:material_ui/material_ui.dart';

import '../../../core/design/motion.dart';
import '../../../core/design/tokens.dart';
import '../../../core/design/typography.dart';
import '../../../core/widgets/widgets.dart';
import '../../requests/application/answer_draft.dart';
import 'file_row.dart' show startAlignedSwitcher;
import 'respond_copy.dart';

/// Campo de um item Dado (03-design.md, "Dado"): `folha` com contorno
/// `reguaForte` 1.5, altura mínima `campo`, cresce até 6 linhas; o texto do
/// item é o rótulo (ligado por `Semantics`, sem placeholder). Por baixo, o
/// estado da gravação ("A guardar…" → "✓ Guardado às 10:42") e o contador a
/// partir de 900. Escrever continua mesmo sem ligação (o [AnswerDraft] grava
/// quando ela voltar).
class DataAnswerField extends StatefulWidget {
  const DataAnswerField({
    super.key,
    required this.label,
    required this.draft,
    this.focusNode,
  });

  final String label;
  final AnswerDraft draft;
  final FocusNode? focusNode;

  @override
  State<DataAnswerField> createState() => _DataAnswerFieldState();
}

class _DataAnswerFieldState extends State<DataAnswerField> {
  late final TextEditingController _controller = TextEditingController(
    text: widget.draft.text,
  );

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.draft,
      builder: (context, _) {
        final d = widget.draft;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            AnswerTextBox(
              label: widget.label,
              controller: _controller,
              focusNode: widget.focusNode,
              onChanged: d.edit,
              tooLong: d.isTooLong,
            ),
            const SizedBox(height: AppSpace.s8),
            AnswerStatusLine(draft: d),
          ],
        );
      },
    );
  }
}

/// Linha de estado da gravação (e contador). [failedText] e [onRetry] trocam
/// o erro genérico pelo "Não guardado: …" com "Tentar de novo" (D11).
class AnswerStatusLine extends StatelessWidget {
  const AnswerStatusLine({
    super.key,
    required this.draft,
    this.failedText,
    this.onRetry,
    this.waitingText,
  });

  final AnswerDraft draft;
  final String? failedText;
  final VoidCallback? onRetry;

  /// "Por guardar: …" com `cloud_off` (coberturas); sem ele, a frase da 003.
  final String? waitingText;

  @override
  Widget build(BuildContext context) {
    final d = draft;
    final dur = AppMotion.resolve(context, AppMotion.rapido);
    Widget saved() => Row(
      key: const ValueKey('saved'),
      mainAxisSize: MainAxisSize.min,
      children: [
        const Icon(
          Icons.check_circle,
          size: AppSize.iconePequeno,
          color: AppColors.tintaTenue,
        ),
        const SizedBox(width: AppSpace.s4),
        Flexible(
          child: Text(
            RespondCopy.savedAt(d.savedAt ?? DateTime.now()),
            style: AppType.registo,
          ),
        ),
      ],
    );
    final Widget line;
    switch (d.status) {
      case AnswerSaveStatus.editing:
      case AnswerSaveStatus.saving:
        line = Text(
          RespondCopy.saving,
          key: const ValueKey('saving'),
          style: AppType.registo,
        );
      case AnswerSaveStatus.saved:
        line = saved();
      case AnswerSaveStatus.waitingConnection:
        final muted = AppType.corpoPequeno.copyWith(
          color: AppColors.tintaMedia,
        );
        line = waitingText == null
            ? Text(
                RespondCopy.waitingConnection,
                key: const ValueKey('waiting'),
                style: muted,
              )
            : Row(
                key: const ValueKey('waiting'),
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(
                    Icons.cloud_off,
                    size: AppSize.iconePequeno,
                    color: AppColors.tintaMedia,
                  ),
                  const SizedBox(width: AppSpace.s8),
                  Expanded(child: Text(waitingText!, style: muted)),
                ],
              );
      case AnswerSaveStatus.tooLong:
        line = Row(
          key: const ValueKey('too-long'),
          children: [
            const Icon(
              Icons.error_outline,
              size: AppSize.iconePequeno,
              color: AppColors.erro,
            ),
            const SizedBox(width: AppSpace.s8),
            Expanded(
              child: Text(
                RespondCopy.tooLong,
                style: AppType.corpoPequeno.copyWith(
                  color: AppColors.erro,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        );
      case AnswerSaveStatus.failed:
        final style = AppType.corpoPequeno.copyWith(
          color: AppColors.erro,
          fontWeight: FontWeight.w600,
        );
        line = failedText == null
            ? Text(
                RespondCopy.saveFailed,
                key: const ValueKey('failed'),
                style: style,
              )
            : Column(
                key: const ValueKey('failed'),
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Icon(
                        Icons.error_outline,
                        size: AppSize.iconePequeno,
                        color: AppColors.erro,
                      ),
                      const SizedBox(width: AppSpace.s8),
                      Expanded(child: Text(failedText!, style: style)),
                    ],
                  ),
                  if (onRetry != null)
                    TextAction(
                      label: RespondCopy.retry,
                      icon: Icons.refresh,
                      onPressed: onRetry,
                    ),
                ],
              );
      case AnswerSaveStatus.idle:
        // Resposta que já vinha do servidor: "✓ Guardado às {hora}".
        line = d.savedAt != null && d.text.isNotEmpty
            ? saved()
            : const SizedBox.shrink(key: ValueKey('idle'));
    }
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Semantics(
            liveRegion: true,
            child: AnimatedSwitcher(
              duration: dur,
              switchInCurve: AppMotion.mudar,
              layoutBuilder: startAlignedSwitcher,
              child: line,
            ),
          ),
        ),
        if (d.showCounter) ...[
          const SizedBox(width: AppSpace.s12),
          Text(
            RespondCopy.counter(d.length),
            style: AppType.registo.copyWith(
              color: d.isTooLong ? AppColors.erro : AppColors.tintaTenue,
            ),
          ),
        ],
      ],
    );
  }
}

/// O campo de texto do Dado: `folha`, contorno `reguaForte` 1.5 (`erro` se
/// for demasiado longo), altura mínima `campo`, até 6 linhas, sem
/// placeholder; o rótulo liga-se por `Semantics`.
class AnswerTextBox extends StatelessWidget {
  const AnswerTextBox({
    super.key,
    required this.label,
    required this.controller,
    required this.onChanged,
    this.focusNode,
    this.tooLong = false,
  });

  final String label;
  final TextEditingController controller;
  final ValueChanged<String> onChanged;
  final FocusNode? focusNode;
  final bool tooLong;

  @override
  Widget build(BuildContext context) {
    final border = OutlineInputBorder(
      borderRadius: AppRadius.controloBorda,
      borderSide: BorderSide(
        color: tooLong ? AppColors.erro : AppColors.reguaForte,
        width: AppStroke.controlo,
      ),
    );
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: AppSize.campo),
      child: Semantics(
        label: label,
        textField: true,
        child: TextField(
          controller: controller,
          focusNode: focusNode,
          onChanged: onChanged,
          minLines: 1,
          maxLines: 6,
          keyboardType: TextInputType.multiline,
          // Enter escreve uma linha nova; não envia nada.
          textInputAction: TextInputAction.newline,
          style: AppType.corpo,
          cursorColor: AppColors.tinta,
          decoration: InputDecoration(
            filled: true,
            fillColor: AppColors.folha,
            border: border,
            enabledBorder: border,
            focusedBorder: border.copyWith(
              borderSide: BorderSide(
                color: tooLong ? AppColors.erro : AppColors.tinta,
                width: AppStroke.foco,
              ),
            ),
            contentPadding: const EdgeInsets.symmetric(
              horizontal: AppSpace.s12,
              vertical: AppSpace.s12,
            ),
          ),
        ),
      ),
    );
  }
}
