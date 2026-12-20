import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../design/motion.dart';
import '../design/tokens.dart';
import '../design/typography.dart';
import 'labeled_field.dart';

/// Data escrita em três campos Dia / Mês / Ano (008, DD3; padrão GOV.UK):
/// datas de apólice copiam-se de papel e um calendário obriga a muitos
/// toques. Legenda `rotulo`, [helperText] por baixo dela, rótulo de cada
/// campo em `corpoPequeno` `tintaMedia`, Dia e Mês com `campoCurto` 72, Ano
/// com `colunaNatureza` 120, teclado numérico, sem saltar sozinho de campo.
/// [note] vai por baixo dos campos (sempre); o erro, se houver, por baixo
/// dela, com ícone, como em [LabeledField].
///
/// Os valores iniciais são lidos uma vez; quem usa guarda o que escrevem os
/// `onChanged`. Semântica: grupo "[label]"; cada campo com o seu rótulo.
class DateTriple extends StatefulWidget {
  const DateTriple({
    super.key,
    required this.label,
    required this.day,
    required this.month,
    required this.year,
    required this.onDay,
    required this.onMonth,
    required this.onYear,
    this.helperText,
    this.note,
    this.errorText,
    this.enabled = true,
    this.dayFocusNode,
    this.autofocusDay = false,
    this.dayLabel = 'Dia',
    this.monthLabel = 'Mês',
    this.yearLabel = 'Ano',
  });

  final String label;
  final String day;
  final String month;
  final String year;
  final ValueChanged<String> onDay;
  final ValueChanged<String> onMonth;
  final ValueChanged<String> onYear;
  final String? helperText;
  final String? note;
  final String? errorText;
  final bool enabled;

  /// Foco do primeiro campo (foco no primeiro erro).
  final FocusNode? dayFocusNode;
  final bool autofocusDay;
  final String dayLabel;
  final String monthLabel;
  final String yearLabel;

  @override
  State<DateTriple> createState() => _DateTripleState();
}

class _DateTripleState extends State<DateTriple> {
  late final _day = TextEditingController(text: widget.day);
  late final _month = TextEditingController(text: widget.month);
  late final _year = TextEditingController(text: widget.year);

  @override
  void dispose() {
    _day.dispose();
    _month.dispose();
    _year.dispose();
    super.dispose();
  }

  Widget _part({
    required String label,
    required double width,
    required TextEditingController controller,
    required int maxLength,
    required ValueChanged<String> onChanged,
    FocusNode? focusNode,
    bool autofocus = false,
  }) {
    return SizedBox(
      width: width,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            label,
            style: AppType.corpoPequeno.copyWith(color: AppColors.tintaMedia),
          ),
          const SizedBox(height: AppSpace.s4),
          ConstrainedBox(
            constraints: const BoxConstraints(minHeight: AppSize.campo),
            child: Semantics(
              label: label,
              textField: true,
              child: TextField(
                controller: controller,
                focusNode: focusNode,
                autofocus:
                    autofocus &&
                    AppBreakpoints.fromContext(context) != Breakpoint.compacto,
                enabled: widget.enabled,
                keyboardType: TextInputType.number,
                textInputAction: TextInputAction.next,
                inputFormatters: [
                  FilteringTextInputFormatter.digitsOnly,
                  LengthLimitingTextInputFormatter(maxLength),
                ],
                onChanged: onChanged,
                style: AppType.corpo,
                cursorColor: AppColors.tinta,
                decoration: InputDecoration(
                  error: widget.errorText != null
                      ? const SizedBox.shrink()
                      : null,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final hasError = widget.errorText != null;
    return Semantics(
      container: true,
      label: widget.label,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          FieldLabel(widget.label),
          if (widget.helperText != null) ...[
            const SizedBox(height: AppSpace.s4),
            Text(
              widget.helperText!,
              style: AppType.corpoPequeno.copyWith(color: AppColors.tintaMedia),
            ),
          ],
          const SizedBox(height: AppSpace.s12),
          Wrap(
            spacing: AppSpace.s12,
            runSpacing: AppSpace.s12,
            children: [
              _part(
                label: widget.dayLabel,
                width: AppSize.campoCurto,
                controller: _day,
                maxLength: 2,
                onChanged: widget.onDay,
                focusNode: widget.dayFocusNode,
                autofocus: widget.autofocusDay,
              ),
              _part(
                label: widget.monthLabel,
                width: AppSize.campoCurto,
                controller: _month,
                maxLength: 2,
                onChanged: widget.onMonth,
              ),
              _part(
                label: widget.yearLabel,
                width: AppSize.colunaNatureza,
                controller: _year,
                maxLength: 4,
                onChanged: widget.onYear,
              ),
            ],
          ),
          AnimatedSize(
            duration: AppMotion.resolve(context, AppMotion.base),
            curve: AppMotion.entrar,
            alignment: Alignment.topLeft,
            child: hasError
                ? Padding(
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
                              widget.errorText!,
                              style: AppType.corpoPequeno.copyWith(
                                fontWeight: FontWeight.w600,
                                color: AppColors.erro,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  )
                : const SizedBox(width: double.infinity),
          ),
          if (widget.note != null) ...[
            const SizedBox(height: AppSpace.s8),
            Text(
              widget.note!,
              style: AppType.corpoPequeno.copyWith(color: AppColors.tintaMedia),
            ),
          ],
        ],
      ),
    );
  }
}
