import 'package:flutter/semantics.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/design/tokens.dart';
import '../../../core/design/typography.dart';
import '../../../core/widgets/widgets.dart';
import '../../requests/application/answer_draft.dart';
import 'coverage_wishes.dart';
import 'data_answer_field.dart';
import 'respond_copy.dart';

/// Coberturas pretendidas com ajuda (03-design.md, secção 9): "Ideias para
/// decidir", lista de escolha múltipla com "Não sei…" exclusiva e o texto
/// livre. Escolhas e texto gravam juntos, como um só texto
/// (`Escolhas da lista: A; B; C.` + texto livre), pelo [AnswerDraft] da 003.
/// Ao reabrir, reconstrói as escolhas do texto guardado; se não bater certo
/// com a lista, o texto inteiro fica no campo.
class CoverageWishField extends StatefulWidget {
  const CoverageWishField({
    super.key,
    required this.label,
    required this.wishes,
    required this.draft,
    this.focusNode,
  });

  /// O texto do item ("Coberturas pretendidas"), nome falado do campo.
  final String label;
  final CoverageWishSet wishes;
  final AnswerDraft draft;
  final FocusNode? focusNode;

  @override
  State<CoverageWishField> createState() => _CoverageWishFieldState();
}

class _CoverageWishFieldState extends State<CoverageWishField> {
  late Set<String> _chosen;
  late final TextEditingController _free;

  @override
  void initState() {
    super.initState();
    final parsed = CoverageWishes.parse(widget.wishes, widget.draft.text);
    _chosen = parsed.ids;
    _free = TextEditingController(text: parsed.free);
  }

  @override
  void dispose() {
    _free.dispose();
    super.dispose();
  }

  void _push() => widget.draft.edit(
    CoverageWishes.compose(widget.wishes, _chosen, _free.text),
  );

  void _toggle(CoverageWish o, bool on) {
    final removed = <String>[];
    setState(() {
      if (!on) {
        _chosen = {..._chosen}..remove(o.id);
      } else if (o.id == CoverageWishes.notSure.id) {
        removed.addAll(_chosen);
        _chosen = {o.id};
      } else {
        if (_chosen.contains(CoverageWishes.notSure.id)) {
          removed.add(CoverageWishes.notSure.id);
        }
        _chosen = {..._chosen, o.id}..remove(CoverageWishes.notSure.id);
      }
    });
    if (removed.isNotEmpty) {
      SemanticsService.sendAnnouncement(
        View.of(context),
        removed.length == 1 && removed.first == CoverageWishes.notSure.id
            ? CoverageWishes.clearedNotSure()
            : CoverageWishes.cleared(removed.length),
        Directionality.of(context),
      );
    }
    _push();
  }

  @override
  Widget build(BuildContext context) {
    final muted = AppType.corpoPequeno.copyWith(color: AppColors.tintaMedia);
    final w = widget.wishes;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        _Ideas(ideas: w.ideas),
        const SizedBox(height: AppSpace.s24),
        Text(
          CoverageWishes.chooseMany,
          style: AppType.rotulo.copyWith(color: AppColors.tintaMedia),
        ),
        const SizedBox(height: AppSpace.s8),
        const AppRule(),
        for (final o in w.options) ...[
          CheckRow(
            key: ValueKey('wish-${o.id}'),
            label: o.name,
            description: o.description,
            checked: _chosen.contains(o.id),
            onChanged: (v) => _toggle(o, v),
          ),
          const AppRule(),
        ],
        const SizedBox(height: AppSpace.s12),
        Text(CoverageWishes.or, style: muted),
        CheckRow(
          key: ValueKey('wish-${CoverageWishes.notSure.id}'),
          label: CoverageWishes.notSure.name,
          description: CoverageWishes.notSure.description,
          checked: _chosen.contains(CoverageWishes.notSure.id),
          onChanged: (v) => _toggle(CoverageWishes.notSure, v),
        ),
        const AppRule(),
        const SizedBox(height: AppSpace.s24),
        Wrap(
          spacing: AppSpace.s8,
          crossAxisAlignment: WrapCrossAlignment.end,
          children: [
            Text(
              CoverageWishes.freeLabel,
              style: AppType.rotulo.copyWith(color: AppColors.tintaMedia),
            ),
            Text(
              CoverageWishes.optional,
              style: AppType.registo.copyWith(color: AppColors.tintaTenue),
            ),
          ],
        ),
        const SizedBox(height: AppSpace.s4),
        Text(w.freeTextHint, style: muted),
        const SizedBox(height: AppSpace.s8),
        ListenableBuilder(
          listenable: widget.draft,
          builder: (context, _) {
            final d = widget.draft;
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                AnswerTextBox(
                  label: CoverageWishes.freeLabel,
                  controller: _free,
                  focusNode: widget.focusNode,
                  onChanged: (_) => _push(),
                  tooLong: d.isTooLong,
                ),
                const SizedBox(height: AppSpace.s8),
                AnswerStatusLine(
                  draft: d,
                  failedText: RespondCopy.wishesNotSaved,
                  waitingText: RespondCopy.wishesWaiting,
                  onRetry: () => d.flush(),
                ),
              ],
            );
          },
        ),
      ],
    );
  }
}

/// Caixa "Ideias para decidir": `papel` com régua `fino` e raio `controlo`
/// (caixa interna da folha). Só texto: nunca links nem ações.
class _Ideas extends StatelessWidget {
  const _Ideas({required this.ideas});

  final List<String> ideas;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(
        AppSpace.s16,
        AppSpace.s12,
        AppSpace.s16,
        AppSpace.s16,
      ),
      decoration: BoxDecoration(
        color: AppColors.papel,
        borderRadius: AppRadius.controloBorda,
        border: Border.all(color: AppColors.regua, width: AppStroke.fino),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Semantics(
            header: true,
            child: Text(
              CoverageWishes.title,
              style: AppType.rotulo.copyWith(color: AppColors.tinta),
            ),
          ),
          for (final t in ideas) ...[
            const SizedBox(height: AppSpace.s8),
            Text(
              t,
              style: AppType.corpoPequeno.copyWith(color: AppColors.tintaMedia),
            ),
          ],
        ],
      ),
    );
  }
}
