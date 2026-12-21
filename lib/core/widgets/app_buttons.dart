import 'package:flutter/rendering.dart';
import 'package:material_ui/material_ui.dart';

import '../design/motion.dart';
import '../design/tokens.dart';
import '../design/typography.dart';
import 'app_pressable.dart';

enum _ButtonKind { primary, secondary, destructive }

/// Corpo comum dos botões cheios/contornados: altura mínima por alvo,
/// spinner só aqui dentro (cross-fade, a largura não muda) e razão do
/// estado desativado escrita por baixo.
class _AppButton extends StatelessWidget {
  const _AppButton({
    required this.kind,
    required this.label,
    required this.onPressed,
    required this.loading,
    required this.loadingLabel,
    required this.principal,
    required this.expand,
    required this.disabledReason,
    this.labelColor,
    this.autofocus = false,
    this.icon,
    this.tight = false,
    this.reasonAlignEnd = false,
    this.showReason = true,
  });

  /// Desenha a razão por baixo. Com `false`, a razão só entra na etiqueta
  /// falada (quem a escreve noutro sítio exclui essa linha da semântica).
  final bool showReason;

  /// A razão do estado desativado alinha ao fim (barras em médio).
  final bool reasonAlignEnd;

  /// Padding horizontal `s12` (dois secundários na mesma linha em compacto).
  final bool tight;

  /// Ícone antes da palavra (`iconePequeno`).
  final IconData? icon;
  final _ButtonKind kind;
  final String label;
  final VoidCallback? onPressed;
  final bool loading;
  final String? loadingLabel;
  final bool principal;
  final bool expand;
  final String? disabledReason;

  /// Só o botão secundário "Retirar acesso" usa `erro` no texto.
  final Color? labelColor;
  final bool autofocus;

  @override
  Widget build(BuildContext context) {
    final active = onPressed != null && !loading;
    final height = principal ? AppSize.alvoPrincipal : AppSize.alvoMinimo;
    final dur = AppMotion.resolve(context, AppMotion.rapido);

    final button = AppPressable(
      onPressed: active ? onPressed : null,
      autofocus: autofocus,
      semanticsLabel: loading
          ? (loadingLabel ?? label)
          : (!active && disabledReason != null && !showReason
                ? '$label. $disabledReason'
                : null),
      builder: (context, s) {
        final filled = kind != _ButtonKind.secondary;
        final base = kind == _ButtonKind.destructive
            ? AppColors.erro
            : AppColors.tinta;
        // Desativado/a carregar: o botão mantém o aspeto "cheio" mas mais
        // claro; o texto continua legível (contraste >= 3 no contorno).
        final Color bg;
        final Color fg;
        final Color border;
        if (filled) {
          // Hover e pressão escurecem para `tintaMedia`; o destrutivo
          // mantém sempre o vermelho-lacre.
          bg = !s.enabled && !loading
              ? AppColors.regua
              : (s.pressed || s.hovered) && kind == _ButtonKind.primary
              ? AppColors.tintaMedia
              : base;
          fg = !s.enabled && !loading
              ? AppColors.tintaMedia
              : AppColors.sobreTinta;
          border = bg;
        } else {
          bg = s.pressed || s.hovered ? AppColors.realce : AppColors.nenhuma;
          fg = !s.enabled && !loading
              ? AppColors.tintaTenue
              : (labelColor ?? AppColors.tinta);
          border = !s.enabled && !loading
              ? AppColors.regua
              : AppColors.reguaForte;
        }
        final style =
            (kind == _ButtonKind.secondary
                    ? AppType.rotulo.copyWith(
                        fontSize: AppType.botao.fontSize,
                        height: AppType.botao.height,
                      )
                    : AppType.botao)
                .copyWith(color: fg);

        return AnimatedContainer(
          duration: dur,
          curve: AppMotion.mudar,
          constraints: BoxConstraints(minHeight: height),
          padding: EdgeInsets.symmetric(
            horizontal: tight ? AppSpace.s12 : AppSpace.s24,
          ),
          decoration: BoxDecoration(
            color: bg,
            borderRadius: AppRadius.controloBorda,
            border: Border.all(color: border, width: AppStroke.controlo),
          ),
          alignment: Alignment.center,
          child: Stack(
            alignment: Alignment.center,
            children: [
              AnimatedOpacity(
                duration: dur,
                curve: AppMotion.mudar,
                opacity: loading ? 0 : 1,
                child: icon == null
                    ? Text(
                        label,
                        style: style,
                        textAlign: TextAlign.center,
                        maxLines: 1,
                        softWrap: false,
                      )
                    : Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(icon, size: AppSize.iconePequeno, color: fg),
                          const SizedBox(width: AppSpace.s8),
                          Flexible(
                            child: Text(
                              label,
                              style: style,
                              textAlign: TextAlign.center,
                              maxLines: 1,
                              softWrap: false,
                            ),
                          ),
                        ],
                      ),
              ),
              // A camada de carregamento só existe a carregar (assim o
              // texto não aparece duplicado na árvore nem o spinner gira
              // sem ser preciso).
              if (loading)
                TweenAnimationBuilder<double>(
                  tween: Tween(begin: 0, end: 1),
                  duration: dur,
                  curve: AppMotion.mudar,
                  builder: (context, t, child) =>
                      Opacity(opacity: t, child: child),
                  child: ExcludeSemantics(
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        SizedBox(
                          width: AppSize.iconePequeno,
                          height: AppSize.iconePequeno,
                          child: CircularProgressIndicator(
                            strokeWidth: AppStroke.controlo,
                            color: fg,
                          ),
                        ),
                        const SizedBox(width: AppSpace.s8),
                        Text(
                          loadingLabel ?? label,
                          style: style,
                          maxLines: 1,
                          softWrap: false,
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        );
      },
    );

    final drawReason =
        showReason && onPressed == null && !loading && disabledReason != null;
    final reason = drawReason
        ? Padding(
            padding: const EdgeInsets.only(top: AppSpace.s8),
            child: ConstrainedBox(
              constraints: const BoxConstraints(
                maxWidth: AppSize.larguraFormulario,
              ),
              child: Text(
                disabledReason!,
                textAlign: reasonAlignEnd ? TextAlign.end : TextAlign.start,
                style: AppType.corpoPequeno.copyWith(
                  color: AppColors.tintaMedia,
                ),
              ),
            ),
          )
        : null;
    if (expand) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [button, ?reason],
      );
    }
    // A razão nunca alarga o botão: fica por baixo, à largura do texto.
    return Column(
      crossAxisAlignment: reasonAlignEnd
          ? CrossAxisAlignment.end
          : CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        IntrinsicWidth(child: button),
        ?reason,
      ],
    );
  }
}

/// Botão cheio a `tinta`: a ação principal do ecrã. O spinner só existe aqui.
class PrimaryButton extends StatelessWidget {
  const PrimaryButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.loading = false,
    this.loadingLabel,
    this.principal = false,
    this.expand = false,
    this.disabledReason,
    this.showReason = true,
    this.icon,
    this.reasonAlignEnd = false,
  });

  /// Razão por baixo alinhada ao fim (barras em médio).
  final bool reasonAlignEnd;

  final String label;
  final VoidCallback? onPressed;
  final bool loading;
  final String? loadingLabel;

  /// Ícone antes da palavra: só quando diz algo que a palavra não diz
  /// (`arrow_forward`, `done_all`, formato do ficheiro).
  final IconData? icon;

  /// Ação principal do cliente: `alvoPrincipal` (56) em vez de 48.
  final bool principal;
  final bool expand;

  /// Razão escrita por baixo quando `onPressed` é nulo.
  final String? disabledReason;

  /// `false`: a razão só se lê (etiqueta falada), não se desenha.
  final bool showReason;

  @override
  Widget build(BuildContext context) => _AppButton(
    kind: _ButtonKind.primary,
    label: label,
    onPressed: onPressed,
    loading: loading,
    loadingLabel: loadingLabel,
    principal: principal,
    expand: expand,
    disabledReason: disabledReason,
    showReason: showReason,
    icon: icon,
    reasonAlignEnd: reasonAlignEnd,
  );
}

/// Botão com contorno `reguaForte` de 1.5.
class SecondaryButton extends StatelessWidget {
  const SecondaryButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.loading = false,
    this.loadingLabel,
    this.principal = false,
    this.expand = false,
    this.disabledReason,
    this.showReason = true,
    this.danger = false,
    this.autofocus = false,
    this.icon,
    this.tight = false,
  });

  /// `s12` de padding horizontal (dois secundários na mesma linha).
  final bool tight;

  final String label;
  final VoidCallback? onPressed;
  final bool loading;
  final String? loadingLabel;
  final bool principal;
  final bool expand;
  final String? disabledReason;

  /// `false`: a razão só se lê (etiqueta falada), não se desenha.
  final bool showReason;

  /// Ícone antes da palavra (ex.: "Tirar foto").
  final IconData? icon;

  /// Foco inicial (ex.: "Cancelar" numa confirmação). Só para botões dentro
  /// de folhas e diálogos; nunca abre teclado.
  final bool autofocus;

  /// Texto em `erro` (ex.: "Retirar acesso" na linha da lista).
  final bool danger;

  @override
  Widget build(BuildContext context) => _AppButton(
    kind: _ButtonKind.secondary,
    label: label,
    onPressed: onPressed,
    loading: loading,
    loadingLabel: loadingLabel,
    principal: principal,
    expand: expand,
    disabledReason: disabledReason,
    showReason: showReason,
    labelColor: danger ? AppColors.erro : null,
    autofocus: autofocus,
    icon: icon,
    tight: tight,
  );
}

/// Botão cheio a `erro`: só para ações destrutivas ("Retirar acesso").
class DestructiveButton extends StatelessWidget {
  const DestructiveButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.loading = false,
    this.loadingLabel,
    this.principal = false,
    this.expand = false,
    this.disabledReason,
    this.showReason = true,
  });

  final String label;
  final VoidCallback? onPressed;
  final bool loading;
  final String? loadingLabel;
  final bool principal;
  final bool expand;
  final String? disabledReason;

  /// `false`: a razão só se lê (etiqueta falada), não se desenha.
  final bool showReason;

  @override
  Widget build(BuildContext context) => _AppButton(
    kind: _ButtonKind.destructive,
    label: label,
    onPressed: onPressed,
    loading: loading,
    loadingLabel: loadingLabel,
    principal: principal,
    expand: expand,
    disabledReason: disabledReason,
    showReason: showReason,
  );
}

/// Ação de linha sublinhada. Alvo mínimo de 48 x 48 em todos os tamanhos
/// (nunca encolhe em desktop). Se estiver desativada, `disabledReason`
/// aparece escrita por baixo e na leitura de ecrã.
class TextAction extends StatelessWidget {
  const TextAction({
    super.key,
    required this.label,
    required this.onPressed,
    this.loading = false,
    this.loadingLabel,
    this.disabledReason,
    this.danger = false,
    this.icon,
    this.autofocus = false,
    this.semanticsLabel,
    this.inline = false,
  });

  /// Continua uma frase de texto (`WidgetSpan`): altura de layout da linha
  /// (`corpoPequeno`) e alvo de 48 dado pela área de toque alargada.
  final bool inline;

  final String label;
  final VoidCallback? onPressed;
  final bool loading;
  final String? loadingLabel;
  final String? disabledReason;
  final bool danger;

  /// Ícone antes da palavra (ex.: `logout`, `arrow_back`).
  final IconData? icon;

  /// Ignorado em compacto (abriria o teclado/saltaria o contexto).
  final bool autofocus;

  /// Substitui a etiqueta falada (ex.: "Sair da conta de Ana Martins").
  final String? semanticsLabel;

  @override
  Widget build(BuildContext context) {
    final active = onPressed != null && !loading;
    final dur = AppMotion.resolve(context, AppMotion.rapido);

    Widget action = AppPressable(
      onPressed: active ? onPressed : null,
      autofocus:
          autofocus &&
          AppBreakpoints.fromContext(context) != Breakpoint.compacto,
      semanticsLabel: loading
          ? (loadingLabel ?? label)
          : (!active && disabledReason != null
                ? '${semanticsLabel ?? label}. $disabledReason'
                : semanticsLabel),
      builder: (context, s) {
        final color = !s.enabled && !loading
            ? AppColors.tintaTenue
            : (danger ? AppColors.erro : AppColors.tinta);
        final style = AppType.corpoPequeno.copyWith(
          fontWeight: FontWeight.w600,
          color: color,
          decoration: TextDecoration.underline,
          decorationColor: color,
          decorationThickness: s.hovered || s.pressed
              ? AppStroke.foco
              : AppStroke.fino,
        );
        final body = Center(
          widthFactor: 1,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpace.s4),
            child: AnimatedSwitcher(
              duration: dur,
              switchInCurve: AppMotion.mudar,
              child: loading
                  ? Row(
                      key: const ValueKey('loading'),
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        SizedBox(
                          width: AppSize.iconePequeno,
                          height: AppSize.iconePequeno,
                          child: CircularProgressIndicator(
                            strokeWidth: AppStroke.controlo,
                            color: color,
                          ),
                        ),
                        const SizedBox(width: AppSpace.s8),
                        Text(
                          loadingLabel ?? label,
                          style: style.copyWith(
                            decoration: TextDecoration.none,
                          ),
                        ),
                      ],
                    )
                  : Row(
                      key: const ValueKey('label'),
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (icon != null) ...[
                          Icon(icon, size: AppSize.iconePequeno, color: color),
                          const SizedBox(width: AppSpace.s8),
                        ],
                        Flexible(child: Text(label, style: style)),
                      ],
                    ),
            ),
          ),
        );
        if (inline) {
          // Dentro de um `WidgetSpan` o parágrafo já escala o filho: sem
          // escala aqui, para não escalar duas vezes (1,3 x 1,3).
          return MediaQuery.withNoTextScaling(
            child: SizedBox(
              height:
                  AppType.corpoPequeno.height! * AppType.corpoPequeno.fontSize!,
              child: body,
            ),
          );
        }
        return ConstrainedBox(
          constraints: const BoxConstraints(
            minHeight: AppSize.alvoMinimo,
            minWidth: AppSize.alvoMinimo,
          ),
          child: body,
        );
      },
    );
    if (inline) action = _WideHit(child: action);

    if (!active && !loading && disabledReason != null) {
      // A razão está sempre escrita (não só em tooltip).
      action = Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          action,
          Text(
            disabledReason!,
            style: AppType.corpoPequeno.copyWith(color: AppColors.tintaMedia),
          ),
        ],
      );
    }
    return action;
  }
}

/// Área de toque de 48 x 48 à volta de uma ação inline, sem somar à altura
/// de layout da linha de texto.
class _WideHit extends SingleChildRenderObjectWidget {
  const _WideHit({required super.child});

  @override
  RenderObject createRenderObject(BuildContext context) => _RenderWideHit();
}

class _RenderWideHit extends RenderProxyBox {
  @override
  bool hitTest(BoxHitTestResult result, {required Offset position}) {
    final dx = (AppSize.alvoMinimo - size.width).clamp(0.0, double.infinity);
    final dy = (AppSize.alvoMinimo - size.height).clamp(0.0, double.infinity);
    final hit = Rect.fromLTWH(0, 0, size.width, size.height).inflate(0);
    final wide = Rect.fromLTRB(
      hit.left - dx / 2,
      hit.top - dy / 2,
      hit.right + dx / 2,
      hit.bottom + dy / 2,
    );
    if (!wide.contains(position)) return false;
    final inside = Offset(
      position.dx.clamp(0.0, size.width - 0.01),
      position.dy.clamp(0.0, size.height - 0.01),
    );
    return super.hitTest(result, position: inside);
  }
}

/// Dois botões lado a lado se as larguras próprias couberem (`s12` entre
/// eles); senão um por baixo do outro, cada um à largura da coluna, com `s8`
/// (decisão por espaço, nunca por breakpoint). Os botões não levam `expand`.
class ButtonPair extends MultiChildRenderObjectWidget {
  ButtonPair({
    super.key,
    required Widget first,
    required Widget second,
    this.alignEnd = false,
    this.spread = false,
    this.fill = false,
  }) : super(children: [first, second]);

  /// Margem e barras: lado a lado com larguras iguais `(maxWidth - s12) / 2`
  /// quando cada um cabe na metade; senão como sem `fill`.
  final bool fill;

  /// Lado a lado alinhados ao fim (barras em médio).
  final bool alignEnd;

  /// Para um título e a sua ação: lado a lado com o segundo na borda direita;
  /// senão o segundo vai por baixo, alinhado ao fim e com a largura própria.
  final bool spread;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderButtonPair(alignEnd, spread, fill);

  @override
  void updateRenderObject(BuildContext context, RenderObject renderObject) =>
      (renderObject as _RenderButtonPair)
        ..alignEnd = alignEnd
        ..spread = spread
        ..fill = fill;
}

class _PairParentData extends ContainerBoxParentData<RenderBox> {}

class _RenderButtonPair extends RenderBox
    with
        ContainerRenderObjectMixin<RenderBox, _PairParentData>,
        RenderBoxContainerDefaultsMixin<RenderBox, _PairParentData> {
  _RenderButtonPair(this._alignEnd, this._spread, this._fill);

  bool _alignEnd;
  bool _spread;
  bool _fill;
  set fill(bool v) {
    if (v == _fill) return;
    _fill = v;
    markNeedsLayout();
  }

  /// Larguras iguais de `fill`, ou null se não se aplica.
  double? _halfFor(double maxWidth) {
    if (!_fill || _spread || !maxWidth.isFinite) return null;
    final half = (maxWidth - AppSpace.s12) / 2;
    final ok = _kids.every(
      (k) => k.getMaxIntrinsicWidth(double.infinity) <= half,
    );
    return ok ? half : null;
  }

  set spread(bool v) {
    if (v == _spread) return;
    _spread = v;
    markNeedsLayout();
  }

  set alignEnd(bool v) {
    if (v == _alignEnd) return;
    _alignEnd = v;
    markNeedsLayout();
  }

  @override
  void setupParentData(RenderBox child) {
    if (child.parentData is! _PairParentData) {
      child.parentData = _PairParentData();
    }
  }

  List<RenderBox> get _kids {
    final out = <RenderBox>[];
    var c = firstChild;
    while (c != null) {
      out.add(c);
      c = (c.parentData! as _PairParentData).nextSibling;
    }
    return out;
  }

  @override
  double computeMinIntrinsicWidth(double height) => _kids
      .map((k) => k.getMinIntrinsicWidth(height))
      .fold(0.0, (a, b) => a > b ? a : b);

  @override
  double computeMaxIntrinsicWidth(double height) =>
      _kids.fold(0.0, (a, k) => a + k.getMaxIntrinsicWidth(height)) +
      AppSpace.s12;

  @override
  double computeMinIntrinsicHeight(double width) =>
      getMaxIntrinsicHeight(width);

  @override
  double computeMaxIntrinsicHeight(double width) =>
      computeDryLayout(BoxConstraints(maxWidth: width)).height;

  bool _fits(double maxWidth) {
    final own = _kids.fold(
      0.0,
      (a, k) => a + k.getMaxIntrinsicWidth(double.infinity),
    );
    return own + AppSpace.s12 <= maxWidth;
  }

  @override
  Size computeDryLayout(BoxConstraints constraints) {
    final kids = _kids;
    final w = constraints.maxWidth;
    final half = _halfFor(w);
    if (half != null) {
      var h = 0.0;
      for (final k in kids) {
        final s = k.getDryLayout(BoxConstraints.tightFor(width: half));
        h = s.height > h ? s.height : h;
      }
      return constraints.constrain(Size(w, h));
    }
    if (_fits(w)) {
      var h = 0.0;
      var total = AppSpace.s12;
      for (final k in kids) {
        final cw = k.getMaxIntrinsicWidth(double.infinity);
        final s = k.getDryLayout(BoxConstraints.tightFor(width: cw));
        h = s.height > h ? s.height : h;
        total += cw;
      }
      return constraints.constrain(Size(_alignEnd || _spread ? w : total, h));
    }
    var h = AppSpace.s8;
    for (var i = 0; i < kids.length; i++) {
      final k = kids[i];
      final cw = _spread && i == 1
          ? k.getMaxIntrinsicWidth(double.infinity)
          : w;
      h += k.getDryLayout(BoxConstraints.tightFor(width: cw)).height;
    }
    return constraints.constrain(Size(w, h));
  }

  @override
  void performLayout() {
    final kids = _kids;
    final w = constraints.maxWidth;
    final half = _halfFor(w);
    if (_fits(w)) {
      final widths = [
        for (final k in kids) half ?? k.getMaxIntrinsicWidth(double.infinity),
      ];
      var h = 0.0;
      for (var i = 0; i < kids.length; i++) {
        kids[i].layout(
          BoxConstraints.tightFor(width: widths[i]),
          parentUsesSize: true,
        );
        h = kids[i].size.height > h ? kids[i].size.height : h;
      }
      final total = widths.fold(0.0, (a, b) => a + b) + AppSpace.s12;
      size = constraints.constrain(
        Size(_alignEnd || _spread || half != null ? w : total, h),
      );
      var x = _alignEnd ? size.width - total : 0.0;
      for (var i = 0; i < kids.length; i++) {
        final dx = _spread && i == 1 ? size.width - widths[i] : x;
        (kids[i].parentData! as _PairParentData).offset = Offset(dx, 0);
        x += widths[i] + AppSpace.s12;
      }
    } else {
      var y = 0.0;
      for (var i = 0; i < kids.length; i++) {
        final k = kids[i];
        final own = k.getMaxIntrinsicWidth(double.infinity);
        final cw = _spread && i == 1 ? own : w;
        k.layout(BoxConstraints.tightFor(width: cw), parentUsesSize: true);
        (k.parentData! as _PairParentData).offset = Offset(
          _spread && i == 1 ? w - cw : 0,
          y,
        );
        y += k.size.height + AppSpace.s8;
      }
      size = constraints.constrain(Size(w, y - AppSpace.s8));
    }
  }

  @override
  void paint(PaintingContext context, Offset offset) =>
      defaultPaint(context, offset);

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) =>
      defaultHitTestChildren(result, position: position);
}
