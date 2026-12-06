import 'package:material_ui/material_ui.dart';

import '../../../core/design/motion.dart';
import '../../../core/design/tokens.dart';
import '../../../core/design/typography.dart';
import '../../../core/widgets/widgets.dart';
import '../../requests/application/public_request_form_controller.dart';
import '../../requests/domain/public_request_models.dart';
import 'public_requests_copy.dart';

/// Listas com mais opções do que isto abrem num campo de escolha; até isto,
/// rádios em linhas (2 ou 3 curtas: na mesma linha).
const int _maxRadioOptions = 6;
const int _maxInlineOptions = 3;

/// Uma pergunta do formulário do pedido público: rádios na mesma linha (2 ou
/// 3 opções curtas), rádios em linhas com régua (4 a 6, ou com explicação)
/// ou o campo de escolha (listas longas: distrito, idade, ano, área,
/// capitais, modelo). Nunca texto livre. O erro "Escolha …" fica no sítio e
/// é lido com o grupo.
class PublicFieldView extends StatelessWidget {
  const PublicFieldView({
    super.key,
    required this.controller,
    required this.typeCode,
    required this.field,
  });

  final PublicRequestFormController controller;
  final String typeCode;
  final PublicRequestField field;

  @override
  Widget build(BuildContext context) {
    final c = controller;
    final f = field;
    final label = PublicRequestsCopy.formLabel(typeCode, f);
    final help = PublicRequestsCopy.formHelp(typeCode, f);
    final value = c.answerFor(f.key);
    final error = c.hasError(f.key)
        ? PublicRequestsCopy.formError(typeCode, f)
        : null;
    final hasHelps = f.options.any(
      (o) => PublicRequestsCopy.optionHelps.containsKey(
        '$typeCode.${f.key}.${o.value}',
      ),
    );
    final long =
        f.options.length > _maxRadioOptions || f.key == 'vehicle' && !hasHelps;

    if (long) {
      return ChoiceField(
        label: label,
        helperText: help,
        errorText: error,
        optional: !f.required,
        searchable: f.key == 'vehicle',
        value: value,
        options: [
          for (final o in f.options)
            ChoiceOption(value: o.value, label: o.label, group: o.group),
        ],
        onChanged: (v) => c.setAnswer(f.key, v),
        onClear: f.required ? null : () => c.clearAnswer(f.key),
      );
    }

    final inline = f.options.length <= _maxInlineOptions && !hasHelps;
    final group = Semantics(
      container: true,
      label: '$label${f.required ? ', obrigatória' : ', opcional'}',
      child: inline
          ? Wrap(
              spacing: AppSpace.s24,
              children: [
                for (final o in f.options)
                  IntrinsicWidth(
                    child: CheckRow(
                      radio: true,
                      label: o.label,
                      checked: o.value == value,
                      onChanged: (_) => c.setAnswer(f.key, o.value),
                    ),
                  ),
              ],
            )
          : RuledList(
              children: [
                for (final o in f.options)
                  CheckRow(
                    radio: true,
                    label: o.label,
                    description: PublicRequestsCopy
                        .optionHelps['$typeCode.${f.key}.${o.value}'],
                    checked: o.value == value,
                    onChanged: (_) => c.setAnswer(f.key, o.value),
                  ),
              ],
            ),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        FieldLabel(label, optional: !f.required),
        if (help != null) ...[
          const SizedBox(height: AppSpace.s4),
          Text(
            help,
            style: AppType.corpoPequeno.copyWith(color: AppColors.tintaMedia),
          ),
        ],
        const SizedBox(height: AppSpace.s8),
        group,
        AnimatedSize(
          duration: AppMotion.resolve(context, AppMotion.base),
          curve: AppMotion.entrar,
          alignment: Alignment.topLeft,
          child: error == null
              ? const SizedBox(width: double.infinity)
              : Padding(
                  padding: const EdgeInsets.only(top: AppSpace.s8),
                  child: Semantics(
                    liveRegion: true,
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Icon(
                          Icons.error_outline,
                          size: AppSize.iconePequeno,
                          color: AppColors.erro,
                        ),
                        const SizedBox(width: AppSpace.s8),
                        Expanded(
                          child: Text(
                            error,
                            style: AppType.corpoPequeno.copyWith(
                              color: AppColors.erro,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
        ),
      ],
    );
  }
}
