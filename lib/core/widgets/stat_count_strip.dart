import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../design/motion.dart';
import '../design/tokens.dart';
import '../design/typography.dart';
import 'folder_tab.dart' show AppRule;

/// Uma célula da faixa de contagens: o número em `numero` (56, tabular), a
/// unidade ("min", "h") em `corpo` `tintaMedia`, o rótulo e o "de quantos".
class StatCell {
  const StatCell({
    required this.label,
    this.value,
    this.unit,
    this.support,
    this.semanticsLabel,
  });

  /// Nulo: "—" (sem valor), ou o `esqueleto` se a faixa estiver a carregar.
  final String? value;
  final String? unit;
  final String label;

  /// "de 12 dadas" (`registo`).
  final String? support;

  /// Frase lida pelo leitor de ecrã; sem ela, "{valor} {unidade} {rótulo},
  /// {apoio}".
  final String? semanticsLabel;

  String get spoken {
    if (semanticsLabel != null) return semanticsLabel!;
    final v = value == null
        ? 'sem valor'
        : '$value${unit == null ? '' : ' $unit'}';
    return '$label: $v${support == null ? '' : ', $support'}';
  }
}

/// Faixa de contagens (001, generalizada na 006c): colunas iguais separadas
/// por réguas verticais, réguas em cima e em baixo, sem cartões; lida da
/// esquerda para a direita. Nunca animada a contar: os valores trocam em
/// fade.
///
/// Largo: todas as células numa linha. Médio com 5 células: 4 em colunas e a
/// 5.ª numa linha por baixo. Compacto (ou coluna abaixo de 128 por escala de
/// texto): empilhadas, número numa caixa mínima de `s72` + `s32` com o
/// rótulo e o apoio ao lado. A carregar ([loading]): `esqueleto` de 56 no
/// lugar dos números, com os rótulos visíveis (nunca "0" provisório).
class StatCountStrip extends StatelessWidget {
  const StatCountStrip({super.key, required this.cells, this.loading = false});

  final List<StatCell> cells;
  final bool loading;

  /// Largura mínima de uma coluna (por escala de texto).
  static const double minColumn = 128;

  static const _rule = BorderSide(
    color: AppColors.regua,
    width: AppStroke.fino,
  );

  @override
  Widget build(BuildContext context) {
    final scale = math.max(1.0, MediaQuery.textScalerOf(context).scale(1));
    return DecoratedBox(
      decoration: const BoxDecoration(
        border: Border(top: _rule, bottom: _rule),
      ),
      child: LayoutBuilder(
        builder: (context, box) {
          final n = cells.length;
          final min = minColumn * scale;
          final bp = AppBreakpoints.of(MediaQuery.sizeOf(context).width);
          var perRow = 1;
          if (bp == Breakpoint.compacto || n == 0) {
            perRow = 1;
          } else if (bp == Breakpoint.medio && n == 5) {
            perRow = box.maxWidth / 4 >= min ? 4 : 1;
          } else if (box.maxWidth / n >= min) {
            perRow = n;
          }
          if (perRow == 1) return _stacked(context);
          return _columns(context, perRow);
        },
      ),
    );
  }

  Widget _stacked(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var i = 0; i < cells.length; i++) ...[
          if (i > 0) const AppRule(),
          Padding(
            padding: const EdgeInsets.symmetric(vertical: AppSpace.s12),
            child: _cell(context, cells[i], row: true),
          ),
        ],
      ],
    );
  }

  Widget _columns(BuildContext context, int perRow) {
    final rows = <List<StatCell>>[
      for (var i = 0; i < cells.length; i += perRow)
        cells.sublist(i, math.min(i + perRow, cells.length)),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var r = 0; r < rows.length; r++) ...[
          if (r > 0) const AppRule(),
          // Uma célula sozinha na linha (a 5.ª no médio): desenho de linha,
          // como na faixa empilhada.
          if (rows[r].length == 1 && perRow > 1)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: AppSpace.s24),
              child: _cell(context, rows[r][0], row: true),
            )
          else
            IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (var i = 0; i < perRow; i++)
                    Expanded(
                      child: i >= rows[r].length
                          ? const SizedBox.shrink()
                          : DecoratedBox(
                              decoration: BoxDecoration(
                                border: i == 0
                                    ? null
                                    : const Border(left: _rule),
                              ),
                              child: Padding(
                                padding: EdgeInsetsDirectional.only(
                                  start: i == 0 ? 0 : AppSpace.s24,
                                  end: AppSpace.s12,
                                  top: AppSpace.s24,
                                  bottom: AppSpace.s24,
                                ),
                                child: _cell(context, rows[r][i]),
                              ),
                            ),
                    ),
                ],
              ),
            ),
        ],
      ],
    );
  }

  Widget _cell(BuildContext context, StatCell c, {bool row = false}) {
    final number = AnimatedSwitcher(
      duration: AppMotion.resolve(context, AppMotion.base),
      switchInCurve: AppMotion.entrar,
      switchOutCurve: AppMotion.sair,
      // Alinhado ao início: o número nunca fica a meio da caixa.
      layoutBuilder: (current, previous) => Stack(
        alignment: AlignmentDirectional.centerStart,
        children: [...previous, ?current],
      ),
      child: loading
          ? const NumberSkeleton(key: ValueKey('skeleton'))
          : Row(
              key: ValueKey('${c.value}|${c.unit}'),
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.baseline,
              textBaseline: TextBaseline.alphabetic,
              children: [
                Text(c.value ?? '—', style: AppType.numero),
                if (c.value != null && c.unit != null) ...[
                  const SizedBox(width: AppSpace.s8),
                  Flexible(
                    child: Text(
                      c.unit!,
                      style: AppType.corpo.copyWith(
                        color: AppColors.tintaMedia,
                      ),
                    ),
                  ),
                ],
              ],
            ),
    );
    final label = Text(
      c.label,
      style: AppType.rotulo.copyWith(color: AppColors.tintaMedia),
    );
    final support = c.support == null
        ? null
        : Text(
            c.support!,
            style: AppType.registo.copyWith(color: AppColors.tintaMedia),
          );
    return Semantics(
      container: true,
      label: loading ? '${c.label}: a carregar' : c.spoken,
      excludeSemantics: true,
      child: row
          ? Row(
              // Rótulo e apoio alinhados pela base do número.
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                ConstrainedBox(
                  constraints: BoxConstraints(
                    minWidth:
                        (AppSpace.s72 + AppSpace.s32) *
                        math.max(
                          1.0,
                          MediaQuery.textScalerOf(context).scale(1),
                        ),
                  ),
                  child: number,
                ),
                const SizedBox(width: AppSpace.s16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [label, ?support],
                  ),
                ),
              ],
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [number, label, ?support],
            ),
    );
  }
}

/// Bloco `esqueleto` de 56 de altura no lugar do número, a pulsar.
class NumberSkeleton extends StatefulWidget {
  const NumberSkeleton({super.key});

  @override
  State<NumberSkeleton> createState() => _NumberSkeletonState();
}

class _NumberSkeletonState extends State<NumberSkeleton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: AppMotion.pulsar ~/ 2,
  );
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final reduced = AppMotion.reduced(context);
    if (reduced && _started) {
      _c.stop();
      _c.value = 0;
      _started = false;
    } else if (!reduced && !_started) {
      _c.repeat(reverse: true);
      _started = true;
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final opacity = Tween<double>(
      begin: 1,
      end: AppMotion.pulsarMinimo,
    ).chain(CurveTween(curve: AppMotion.mudar)).animate(_c);
    return SizedBox(
      height: AppSize.alvoPrincipal + AppSpace.s4,
      child: Align(
        alignment: Alignment.centerLeft,
        child: ExcludeSemantics(
          child: FadeTransition(
            opacity: opacity,
            child: Container(
              width: AppSpace.s72 + AppSpace.s24,
              height: AppSize.alvoPrincipal,
              decoration: const BoxDecoration(
                color: AppColors.esqueleto,
                borderRadius: AppRadius.carimboBorda,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
