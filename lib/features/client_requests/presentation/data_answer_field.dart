import 'package:material_ui/material_ui.dart';

import '../../../core/design/motion.dart';
import '../../../core/design/tokens.dart';
import '../../../core/design/typography.dart';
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
        final tooLong = d.isTooLong;
        final border = OutlineInputBorder(
          borderRadius: AppRadius.controloBorda,
          borderSide: BorderSide(
            color: tooLong ? AppColors.erro : AppColors.reguaForte,
            width: AppStroke.controlo,
          ),
        );
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            ConstrainedBox(
              constraints: const BoxConstraints(minHeight: AppSize.campo),
              child: Semantics(
                label: widget.label,
                textField: true,
                child: TextField(
                  controller: _controller,
                  focusNode: widget.focusNode,
                  onChanged: d.edit,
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
            ),
            const SizedBox(height: AppSpace.s8),
            _Status(draft: d),
          ],
        );
      },
    );
  }
}

class _Status extends StatelessWidget {
  const _Status({required this.draft});

  final AnswerDraft draft;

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
        line = Text(
          RespondCopy.waitingConnection,
          key: const ValueKey('waiting'),
          style: AppType.corpoPequeno.copyWith(color: AppColors.tintaMedia),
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
        line = Text(
          RespondCopy.saveFailed,
          key: const ValueKey('failed'),
          style: AppType.corpoPequeno.copyWith(
            color: AppColors.erro,
            fontWeight: FontWeight.w600,
          ),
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
