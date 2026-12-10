import 'dart:math' as math;

import 'package:flutter/rendering.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/design/motion.dart';
import '../../../core/design/tokens.dart';
import '../../../core/design/typography.dart';
import '../../../core/widgets/widgets.dart';
import 'respond_copy.dart';

/// Barra fixa do compacto e do médio (03-design.md, "Progresso e Enviar"):
/// "3 de 6 respondidos" + `ItemProgress` e "Enviar ao escritório" com a
/// razão escrita quando está desativado. Vai em `PageFrame.bottom` (fundo
/// `folha` e régua em cima, desenhados pela moldura).
class RespondSummaryBar extends StatelessWidget {
  const RespondSummaryBar({
    super.key,
    required this.done,
    required this.total,
    required this.onSend,
    this.reason,
    this.summaryText,
  });

  final int done;
  final int total;

  /// Troca "3 de 6 respondidos" (ex.: "0 de 2 enviados de novo").
  final String? summaryText;

  /// Nulo = desativado (com [reason]).
  final VoidCallback? onSend;
  final String? reason;

  @override
  Widget build(BuildContext context) {
    final compact = AppBreakpoints.fromContext(context) == Breakpoint.compacto;
    final large = MediaQuery.textScalerOf(context).scale(10) > 11.5;
    final summary = Semantics(
      liveRegion: true,
      child: Text(
        summaryText ?? RespondCopy.answeredSummary(done, total),
        style: AppType.corpoForte,
      ),
    );
    final button = PrimaryButton(
      label: RespondCopy.send,
      principal: true,
      expand: compact,
      onPressed: onSend,
      disabledReason: reason,
    );

    // Médio: a razão vai por baixo, alinhada à direita, fora do botão.
    final mediumButton = PrimaryButton(
      label: RespondCopy.send,
      principal: true,
      onPressed: onSend,
    );

    if (compact) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          // Com texto grande a linha quebra e o progresso passa para baixo.
          if (large) ...[
            summary,
            const SizedBox(height: AppSpace.s8),
            ItemProgress(total: total, done: done),
          ] else
            Row(
              children: [
                Flexible(child: summary),
                const SizedBox(width: AppSpace.s12),
                Expanded(
                  child: ItemProgress(total: total, done: done),
                ),
              ],
            ),
          const SizedBox(height: AppSpace.s12),
          button,
        ],
      );
    }
    // Médio: resumo + progresso à esquerda; botão e razão à direita, a razão
    // alinhada à direita por baixo do botão.
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              summary,
              const SizedBox(height: AppSpace.s8),
              ItemProgress(
                total: total,
                done: done,
                width: AppSize.colunaEtapa,
              ),
            ],
          ),
        ),
        const SizedBox(width: AppSpace.s24),
        ConstrainedBox(
          constraints: const BoxConstraints(
            maxWidth: AppSize.larguraFormulario,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            mainAxisSize: MainAxisSize.min,
            children: [
              mediumButton,
              if (onSend == null && reason != null) ...[
                const SizedBox(height: AppSpace.s8),
                Text(
                  reason!,
                  textAlign: TextAlign.end,
                  style: AppType.corpoPequeno.copyWith(
                    color: AppColors.tintaMedia,
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

/// Um item em falta na margem ("Falta responder").
class MissingItem {
  const MissingItem(this.id, this.label);

  final String id;
  final String label;
}

/// Margem lateral do largo: o resto da moldura à direita da coluna, com
/// régua `regua` à esquerda. Progresso, o que falta (no máximo 3, cada um
/// leva ao item) e "Enviar ao escritório".
class RespondSideMargin extends StatelessWidget {
  const RespondSideMargin({
    super.key,
    required this.done,
    required this.total,
    required this.missing,
    required this.onGoTo,
    required this.onSend,
    this.reason,
    this.unit,
    this.note,
  });

  static const maxListed = 3;

  /// Troca "itens respondidos" (itens pedidos de novo: "itens enviados de
  /// novo").
  final String? unit;

  /// Troca a nota por baixo do botão (pedido nascido de uma escolha).
  final String? note;

  final int done;
  final int total;
  final List<MissingItem> missing;
  final ValueChanged<String> onGoTo;
  final VoidCallback? onSend;
  final String? reason;

  @override
  Widget build(BuildContext context) {
    final listed = missing.take(maxListed).toList();
    final more = missing.length - listed.length;
    return Container(
      padding: const EdgeInsetsDirectional.only(start: AppSpace.s24),
      decoration: const BoxDecoration(
        border: BorderDirectional(
          start: BorderSide(color: AppColors.regua, width: AppStroke.fino),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Semantics(
            header: true,
            child: Text(
              RespondCopy.yourProgress,
              style: AppType.rotulo.copyWith(color: AppColors.tintaMedia),
            ),
          ),
          const SizedBox(height: AppSpace.s8),
          Semantics(
            liveRegion: true,
            child: Text(
              '$done de $total',
              style: AppType.titulo.copyWith(
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ),
          Text(
            unit ?? RespondCopy.itemsAnswered,
            style: AppType.corpo.copyWith(color: AppColors.tintaMedia),
          ),
          const SizedBox(height: AppSpace.s12),
          ItemProgress(total: total, done: done),
          if (listed.isNotEmpty) ...[
            const SizedBox(height: AppSpace.s24),
            Text(
              RespondCopy.missingHeader,
              style: AppType.rotulo.copyWith(color: AppColors.tintaMedia),
            ),
            for (final m in listed)
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: TextAction(
                  label: m.label,
                  icon: Icons.chevron_right,
                  onPressed: () => onGoTo(m.id),
                ),
              ),
            if (more > 0)
              Padding(
                padding: const EdgeInsets.only(top: AppSpace.s4),
                child: Text(
                  RespondCopy.andMore(more),
                  style: AppType.corpoPequeno.copyWith(
                    color: AppColors.tintaMedia,
                  ),
                ),
              ),
          ],
          const SizedBox(height: AppSpace.s24),
          PrimaryButton(
            label: RespondCopy.send,
            principal: true,
            expand: true,
            onPressed: onSend,
            disabledReason: reason,
          ),
          const SizedBox(height: AppSpace.s12),
          Text(
            note ?? RespondCopy.beforeSending,
            style: AppType.corpoPequeno.copyWith(color: AppColors.tintaMedia),
          ),
        ],
      ),
    );
  }
}

/// Fixa [child] a [top] do topo da janela ao fazer scroll, sem sair da
/// coluna ao lado ([boundsKey]). Ouve a posição do scroll vertical que contém
/// a margem (`Scrollable`), nunca o `PrimaryScrollController`, que o Flutter
/// não liga aos scrolls num navegador de PC.
class StickyAside extends StatefulWidget {
  const StickyAside({
    super.key,
    required this.child,
    required this.boundsKey,
    this.top = AppSpace.s24,
  });

  final Widget child;

  /// A coluna ao lado: o limite de baixo.
  final GlobalKey boundsKey;
  final double top;

  @override
  State<StickyAside> createState() => _StickyAsideState();
}

class _StickyAsideState extends State<StickyAside> {
  ScrollPosition? _scroll;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _scroll = Scrollable.maybeOf(context, axis: Axis.vertical)?.position;
  }

  double _offset(BuildContext context) {
    final scroll = _scroll;
    final box = context.findRenderObject();
    final bounds = widget.boundsKey.currentContext?.findRenderObject();
    if (scroll == null ||
        !scroll.hasPixels ||
        box is! RenderBox ||
        !box.attached ||
        !box.hasSize) {
      return 0;
    }
    final viewport = RenderAbstractViewport.maybeOf(box);
    if (viewport == null) return 0;
    final reveal = viewport.getOffsetToReveal(box, 0).offset;
    var dy = math.max(0.0, scroll.pixels - reveal + widget.top);
    if (bounds is RenderBox && bounds.hasSize) {
      dy = math.min(dy, math.max(0.0, bounds.size.height - box.size.height));
    }
    return dy;
  }

  @override
  Widget build(BuildContext context) {
    final scroll = _scroll;
    return AnimatedBuilder(
      animation: scroll ?? const AlwaysStoppedAnimation<double>(0),
      builder: (context, child) => Transform.translate(
        offset: Offset(0, _offset(context)),
        child: child,
      ),
      child: widget.child,
    );
  }
}

/// Duração do scroll até um item (corte seco com "reduzir movimento").
Duration scrollDuration(BuildContext context) =>
    AppMotion.resolve(context, AppMotion.lento);
