import 'package:material_ui/material_ui.dart';

import '../design/tokens.dart';

/// Duas colunas do desktop (pedido do Henrique no gate 2 da 004a): a da
/// esquerda faz scroll; o painel da direita fica fixo à vista e, se for mais
/// alto do que a janela, tem scroll interno próprio (ver [PanelScroll]).
/// Precisa de altura limitada: usar com `PageFrame(scrollable: false)`.
///
/// O [panel] recebe a altura toda disponível (o painel nunca sai da janela).
class StickyPanelLayout extends StatelessWidget {
  const StickyPanelLayout({
    super.key,
    required this.left,
    required this.panel,
    required this.panelWidth,
    this.leftWidth,
    this.gap = AppSpace.s48,
    this.leftController,
    this.panelTop = AppSpace.s24,
  });

  /// Conteúdo da coluna da esquerda (faz scroll).
  final Widget left;
  final Widget panel;
  final double panelWidth;

  /// Largura da esquerda; nulo = o que sobra.
  final double? leftWidth;
  final double gap;
  final ScrollController? leftController;

  /// Espaço entre o topo da área de conteúdo e o painel.
  final double panelTop;

  @override
  Widget build(BuildContext context) {
    final scroll = SingleChildScrollView(
      controller: leftController,
      child: left,
    );
    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (leftWidth == null)
          Expanded(child: scroll)
        else
          SizedBox(width: leftWidth, child: scroll),
        SizedBox(width: gap),
        SizedBox(
          width: panelWidth,
          child: Padding(
            padding: EdgeInsets.only(top: panelTop, bottom: AppSpace.s24),
            child: Align(alignment: Alignment.topCenter, child: panel),
          ),
        ),
      ],
    );
  }
}

/// Corpo com scroll interno e um pé sempre visível (a exportação nunca sai
/// da janela).
class PanelScroll extends StatelessWidget {
  const PanelScroll({
    super.key,
    required this.body,
    this.footer,
    this.controller,
  });

  final Widget body;
  final Widget? footer;
  final ScrollController? controller;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Flexible(
          child: SingleChildScrollView(controller: controller, child: body),
        ),
        ?footer,
      ],
    );
  }
}
