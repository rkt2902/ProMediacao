import 'dart:ui' show PathMetric;

import 'package:desktop_drop/desktop_drop.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/design/motion.dart';
import '../../../core/design/tokens.dart';
import '../../../core/design/typography.dart';
import '../../../core/widgets/widgets.dart';
import '../../requests/application/file_preparation.dart';
import '../../requests/data/document_picker.dart';
import 'respond_copy.dart';

/// Onde se usam os controlos: no lugar de um item sem ficheiros, ou por
/// baixo da caixa para acrescentar outro.
enum UploadControlsStyle { empty, add }

/// "Tirar foto" e "Escolher ficheiro" (03-design.md, `UploadControls`).
///
/// - Aparelho com câmara: dois `SecondaryButton` iguais (lado a lado em
///   médio, empilhados a toda a largura em compacto). "Tirar foto" decide-se
///   pela câmara do aparelho, não pela largura (na web, só abaixo de largo).
/// - Sem câmara (desktop): zona de largar com contorno tracejado `reguaForte`
///   (exceção da DESIGN.md: marca um lugar vazio onde algo vai aparecer) e
///   "Escolher ficheiro". A arrastar por cima: contorno `tinta` sólido e fundo
///   `realce`.
/// - Desativado (offline, a guardar): botões inativos e a razão escrita por
///   baixo.
class UploadControls extends StatefulWidget {
  const UploadControls({
    super.key,
    required this.onPick,
    required this.onDrop,
    this.onPhoto,
    this.enabled = true,
    this.disabledReason,
    this.style = UploadControlsStyle.empty,
    this.count = 0,
    this.max = 5,
    this.hasCamera,
  });

  /// "Escolher ficheiro".
  final VoidCallback onPick;

  /// Ficheiros largados na zona (só sem câmara).
  final void Function(List<PickedDocument> files) onDrop;

  /// "Tirar foto"; nulo = sem câmara por escolha de quem constrói.
  final VoidCallback? onPhoto;
  final bool enabled;
  final String? disabledReason;
  final UploadControlsStyle style;

  /// Ficheiros já no item (para "1 de 5").
  final int count;
  final int max;

  /// Força o resultado (testes); nulo = [cameraAvailable].
  final bool? hasCamera;

  /// A câmara do aparelho: telemóvel e tablet; na web, só abaixo de largo.
  static bool cameraAvailable(BuildContext context) =>
      platformMayHaveCamera &&
      !(kIsWeb && AppBreakpoints.fromContext(context) == Breakpoint.largo);

  @override
  State<UploadControls> createState() => _UploadControlsState();
}

class _UploadControlsState extends State<UploadControls> {
  bool _dragging = false;

  @override
  Widget build(BuildContext context) {
    final camera = widget.hasCamera ?? UploadControls.cameraAvailable(context);
    final reached = widget.count >= widget.max;
    if (widget.style == UploadControlsStyle.add && reached) {
      return Text(
        RespondCopy.maxReached(widget.max),
        style: AppType.corpoPequeno.copyWith(color: AppColors.tintaMedia),
      );
    }
    final enabled = widget.enabled;
    final Widget content;
    if (camera && widget.onPhoto != null) {
      content = widget.style == UploadControlsStyle.empty
          ? _buttons(context, enabled)
          : _addLinks(enabled, camera: true);
    } else if (_dragging && enabled) {
      content = _zone(context, enabled, dragging: true);
    } else if (widget.style == UploadControlsStyle.empty) {
      content = _zone(context, enabled, dragging: false);
    } else {
      content = _addLinks(enabled, camera: false);
    }

    final withReason = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        content,
        if (!enabled && widget.disabledReason != null) ...[
          const SizedBox(height: AppSpace.s8),
          Text(
            widget.disabledReason!,
            style: AppType.corpoPequeno.copyWith(color: AppColors.tintaMedia),
          ),
        ],
      ],
    );
    if (camera && widget.onPhoto != null) return withReason;
    return DropTarget(
      enable: enabled,
      onDragEntered: (_) => setState(() => _dragging = true),
      onDragExited: (_) => setState(() => _dragging = false),
      onDragDone: (d) {
        setState(() => _dragging = false);
        final files = [
          for (final x in d.files)
            PickedDocument(
              name: x.name,
              mimeType: x.mimeType,
              length: x.length,
              read: x.readAsBytes,
            ),
        ];
        if (files.isNotEmpty) widget.onDrop(files);
      },
      child: withReason,
    );
  }

  Widget _buttons(BuildContext context, bool enabled) {
    final compact = AppBreakpoints.fromContext(context) == Breakpoint.compacto;
    final photo = SecondaryButton(
      label: RespondCopy.takePhoto,
      icon: Icons.photo_camera_outlined,
      expand: true,
      onPressed: enabled ? widget.onPhoto : null,
    );
    final pick = SecondaryButton(
      label: RespondCopy.chooseFile,
      icon: Icons.upload_file_outlined,
      expand: true,
      onPressed: enabled ? widget.onPick : null,
    );
    if (compact) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          photo,
          const SizedBox(height: AppSpace.s12),
          pick,
        ],
      );
    }
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(child: photo),
        const SizedBox(width: AppSpace.s12),
        Expanded(child: pick),
      ],
    );
  }

  Widget _addLinks(bool enabled, {required bool camera}) {
    final slots = Text(
      camera
          ? RespondCopy.slots(widget.count, widget.max)
          : '${RespondCopy.slots(widget.count, widget.max)} · '
                '${RespondCopy.alsoDrag}',
      style: AppType.registo,
    );
    return Wrap(
      spacing: AppSpace.s16,
      runSpacing: AppSpace.s4,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        if (camera)
          TextAction(
            label: RespondCopy.takePhoto,
            icon: Icons.photo_camera_outlined,
            onPressed: enabled ? widget.onPhoto : null,
          ),
        TextAction(
          label: RespondCopy.chooseFile,
          icon: Icons.upload_file_outlined,
          onPressed: enabled ? widget.onPick : null,
        ),
        slots,
      ],
    );
  }

  Widget _zone(BuildContext context, bool enabled, {required bool dragging}) {
    final dur = AppMotion.resolve(context, AppMotion.rapido);
    final compact = AppBreakpoints.fromContext(context) == Breakpoint.compacto;
    final inner = Wrap(
      spacing: AppSpace.s16,
      runSpacing: AppSpace.s8,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.cloud_upload_outlined,
              size: AppSize.icone,
              color: AppColors.tintaMedia,
            ),
            const SizedBox(width: AppSpace.s12),
            Flexible(
              child: Text(
                dragging ? RespondCopy.dropRelease : RespondCopy.dropHere,
                style: AppType.corpo,
              ),
            ),
          ],
        ),
        if (!dragging)
          SecondaryButton(
            label: RespondCopy.chooseFile,
            icon: Icons.upload_file_outlined,
            expand: compact,
            onPressed: enabled ? widget.onPick : null,
          ),
      ],
    );
    return AnimatedContainer(
      duration: dur,
      curve: AppMotion.mudar,
      width: double.infinity,
      padding: const EdgeInsets.all(AppSpace.s12),
      decoration: BoxDecoration(
        color: dragging ? AppColors.realce : AppColors.nenhuma,
        borderRadius: AppRadius.controloBorda,
        border: dragging
            ? Border.all(color: AppColors.tinta, width: AppStroke.controlo)
            : null,
      ),
      foregroundDecoration: dragging
          ? null
          : const _DashedBorder(
              color: AppColors.reguaForte,
              width: AppStroke.fino,
              radius: AppRadius.controlo,
              dash: AppSpace.s8,
              gap: AppSpace.s4,
            ),
      child: inner,
    );
  }
}

/// Contorno tracejado (a exceção da DESIGN.md para lugares vazios).
class _DashedBorder extends Decoration {
  const _DashedBorder({
    required this.color,
    required this.width,
    required this.radius,
    required this.dash,
    required this.gap,
  });

  final Color color;
  final double width;
  final double radius;
  final double dash;
  final double gap;

  @override
  BoxPainter createBoxPainter([VoidCallback? onChanged]) =>
      _DashedPainter(this);
}

class _DashedPainter extends BoxPainter {
  _DashedPainter(this.d);

  final _DashedBorder d;

  @override
  void paint(Canvas canvas, Offset offset, ImageConfiguration cfg) {
    final size = cfg.size;
    if (size == null) return;
    final rect = (offset & size).deflate(d.width / 2);
    final path = Path()
      ..addRRect(RRect.fromRectAndRadius(rect, Radius.circular(d.radius)));
    final paint = Paint()
      ..color = d.color
      ..style = PaintingStyle.stroke
      ..strokeWidth = d.width;
    for (final PathMetric m in path.computeMetrics()) {
      var at = 0.0;
      while (at < m.length) {
        canvas.drawPath(m.extractPath(at, at + d.dash), paint);
        at += d.dash + d.gap;
      }
    }
  }
}
