import 'package:material_ui/material_ui.dart';

import '../../../core/design/motion.dart';
import '../../../core/design/tokens.dart';
import '../../../core/design/typography.dart';
import '../../../core/widgets/widgets.dart';
import 'respond_copy.dart';

enum FileRowPhase {
  /// "A reduzir o tamanho (5,1 MB)…" (barra vazia).
  reducing,

  /// "A enviar · 45%" (barra de bytes).
  uploading,

  /// Carregado (ou, em leitura, enviado): "JPG · 690 KB · ✓ Carregado".
  loaded,

  /// "Não foi carregado: a ligação falhou." + Tentar novamente / Remover.
  failed,

  /// Vista do mediador: "A ligação expirou." (ícone `schedule`) + "Abrir de
  /// novo".
  expired,

  /// Vista do mediador: ficheiro apagado pelo cliente. `name` é o texto
  /// ("Ficheiro apagado pelo cliente"), `statusText` o `registo` por baixo;
  /// sem ações.
  removed,
}

/// Layout do `AnimatedSwitcher` encostado ao início (o texto novo não passa
/// pelo meio quando as larguras diferem).
Widget startAlignedSwitcher(Widget? current, List<Widget> previous) => Stack(
  alignment: AlignmentDirectional.centerStart,
  children: [...previous, ?current],
);

/// Caixa dos ficheiros de um item: `papel` com régua `fino` e raio `controlo`
/// (nunca folha sobre folha). Em [reading] (lista só de leitura, que vive no
/// `papel` e não numa folha de trabalho) a caixa é `folha`. As linhas saem com
/// [ExitingList]; cada filho leva `Key`.
class FileBox extends StatelessWidget {
  const FileBox({super.key, required this.children, this.reading = false});

  final List<Widget> children;
  final bool reading;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: reading ? AppColors.folha : AppColors.papel,
        borderRadius: AppRadius.controloBorda,
        border: Border.all(color: AppColors.regua, width: AppStroke.fino),
      ),
      child: ClipRRect(
        borderRadius: AppRadius.controloBorda,
        child: ExitingList(children: children),
      ),
    );
  }
}

/// Um ficheiro de um item (03-design.md, "Ficheiros"): ícone 18 (imagem ou
/// PDF), nome numa linha com reticências (completo no tooltip e na leitura
/// de ecrã), por baixo o estado em `registo` e, à direita (ou por baixo em
/// compacto e com texto grande), as ações como `TextAction`. Sem spinners: a
/// única barra contínua da app mede bytes. "Carregado" só chega com a
/// confirmação do servidor (quem constrói a linha só usa [FileRowPhase.loaded]
/// com ligações já registadas).
class FileRow extends StatelessWidget {
  const FileRow({
    super.key,
    required this.name,
    required this.isPdf,
    required this.phase,
    this.statusText,
    this.meta,
    this.loadedLabel,
    this.progress = 0,
    this.actions = const [],
    this.showTopRule = false,
    this.loadedIcon = Icons.check_circle,
    this.loadedColor = AppColors.tintaTenue,
    this.loadedBold = false,
    this.struck = false,
    this.extra,
    this.leadingIcon,
  });

  final String name;
  final bool isPdf;
  final FileRowPhase phase;

  /// Texto de a reduzir / a enviar / falhou.
  final String? statusText;

  /// "JPG · 690 KB · do seu dossiê" (carregado).
  final String? meta;

  /// "Carregado" (só na etapa 1); em leitura fica nulo.
  final String? loadedLabel;

  /// 0..1 (barra de bytes).
  final double progress;

  /// `TextAction`s (com o nome do ficheiro na leitura de ecrã).
  final List<Widget> actions;

  /// Régua entre linhas da mesma caixa.
  final bool showTopRule;

  /// 004a: ícone, cor e peso da palavra do passo ("Verificado", "Retirado").
  final IconData loadedIcon;
  final Color loadedColor;
  final bool loadedBold;

  /// Nome riscado (ficheiro retirado ou não carregado).
  final bool struck;

  /// 004a: conteúdo por baixo do estado (dúvida, bloqueio, imagens do Word).
  final Widget? extra;

  /// Ícone do ficheiro (por omissão imagem ou PDF).
  final IconData? leadingIcon;

  @override
  Widget build(BuildContext context) {
    final bp = AppBreakpoints.fromContext(context);
    final large = MediaQuery.textScalerOf(context).scale(10) > 11.5;
    final below = bp == Breakpoint.compacto || large;
    final dur = AppMotion.resolve(context, AppMotion.rapido);
    final failed = phase == FileRowPhase.failed;
    final transferring =
        phase == FileRowPhase.reducing || phase == FileRowPhase.uploading;
    final percent = (progress.clamp(0, 1) * 100).round();
    // A leitura de ecrã muda de 25 em 25%, não a cada byte.
    final spoken = switch (phase) {
      FileRowPhase.uploading => RespondCopy.semanticsUploading(
        name,
        percent ~/ 25 * 25,
      ),
      _ => null,
    };

    final removed = phase == FileRowPhase.removed;
    final icon = Icon(
      failed
          ? Icons.error_outline
          : removed
          ? Icons.delete_outline
          : (leadingIcon ??
                (isPdf ? Icons.picture_as_pdf_outlined : Icons.image_outlined)),
      size: AppSize.iconePequeno,
      color: failed ? AppColors.erro : AppColors.tintaMedia,
    );

    final Widget status = switch (phase) {
      FileRowPhase.failed => Text(
        statusText ?? '',
        key: const ValueKey('failed'),
        style: AppType.corpoPequeno.copyWith(
          color: AppColors.erro,
          fontWeight: FontWeight.w600,
        ),
      ),
      // Uma frase só: "PDF · 410 KB · ⊘ Retirado"; o passo segue o resto do
      // metadado e quebra como texto (nunca numa linha própria sem motivo).
      FileRowPhase.loaded => Text.rich(
        key: const ValueKey('loaded'),
        TextSpan(
          style: AppType.registo,
          children: [
            if (meta != null) TextSpan(text: meta),
            if (meta != null && loadedLabel != null)
              const TextSpan(text: ' · '),
            if (loadedLabel != null) ...[
              WidgetSpan(
                alignment: PlaceholderAlignment.middle,
                child: Padding(
                  padding: const EdgeInsetsDirectional.only(end: AppSpace.s4),
                  child: Icon(
                    loadedIcon,
                    size: AppSize.iconePequeno,
                    color: loadedColor,
                  ),
                ),
              ),
              TextSpan(
                text: loadedLabel,
                style: AppType.registo.copyWith(
                  color: loadedBold ? loadedColor : null,
                  fontWeight: loadedBold ? FontWeight.w600 : null,
                ),
              ),
            ],
          ],
        ),
      ),
      FileRowPhase.expired => Row(
        key: const ValueKey('expired'),
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(
            Icons.schedule,
            size: AppSize.iconePequeno,
            color: AppColors.tintaMedia,
          ),
          const SizedBox(width: AppSpace.s4),
          Flexible(
            child: Text(
              statusText ?? '',
              style: AppType.corpoPequeno.copyWith(color: AppColors.tintaMedia),
            ),
          ),
        ],
      ),
      _ => Text(statusText ?? '', key: ValueKey(phase), style: AppType.registo),
    };

    final info = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Tooltip(
          message: name,
          excludeFromSemantics: true,
          child: Text(
            name,
            style: removed || struck
                ? AppType.corpo.copyWith(
                    color: AppColors.tintaMedia,
                    decoration: struck ? TextDecoration.lineThrough : null,
                  )
                : AppType.corpo,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            semanticsLabel: name,
          ),
        ),
        const SizedBox(height: AppSpace.s4),
        Semantics(
          liveRegion: failed || spoken != null,
          label: spoken,
          child: AnimatedSwitcher(
            duration: dur,
            switchInCurve: AppMotion.mudar,
            layoutBuilder: startAlignedSwitcher,
            child: status,
          ),
        ),
        if (transferring) ...[
          const SizedBox(height: AppSpace.s8),
          _BytesBar(progress: phase == FileRowPhase.reducing ? 0 : progress),
        ],
      ],
    );
    // Por baixo do estado, à largura da linha (não só do texto).
    final belowBox = extra == null
        ? null
        : Padding(
            padding: const EdgeInsets.only(top: AppSpace.s8),
            child: extra,
          );

    final actionWrap = Wrap(
      spacing: AppSpace.s8,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: actions,
    );

    final body = below
        ? Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.only(top: AppSpace.s4),
                    child: icon,
                  ),
                  const SizedBox(width: AppSpace.s8),
                  Expanded(child: info),
                ],
              ),
              if (actions.isNotEmpty)
                Padding(
                  padding: const EdgeInsetsDirectional.only(
                    start: AppSize.iconePequeno + AppSpace.s8,
                  ),
                  child: Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: actionWrap,
                  ),
                ),
            ],
          )
        : Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.only(top: AppSpace.s4),
                child: icon,
              ),
              const SizedBox(width: AppSpace.s8),
              Expanded(child: info),
              if (actions.isNotEmpty) ...[
                const SizedBox(width: AppSpace.s12),
                // Centradas na 1.ª linha (nome + estado), não no alvo de 48.
                actionWrap,
              ],
            ],
          );

    return Container(
      decoration: BoxDecoration(
        border: showTopRule
            ? const Border(
                top: BorderSide(color: AppColors.regua, width: AppStroke.fino),
              )
            : null,
      ),
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpace.s12,
        vertical: AppSpace.s8,
      ),
      child: belowBox == null
          ? body
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [body, belowBox],
            ),
    );
  }
}

/// Barra de bytes: `AppStroke.etapa` a `tinta` sobre `regua`. Segue os bytes
/// sem curva (não é decoração).
class _BytesBar extends StatelessWidget {
  const _BytesBar({required this.progress});

  final double progress;

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: LayoutBuilder(
        builder: (context, c) => Stack(
          children: [
            Container(height: AppStroke.etapa, color: AppColors.regua),
            Container(
              key: const ValueKey('bytes-bar'),
              height: AppStroke.etapa,
              width: c.maxWidth * progress.clamp(0, 1),
              color: AppColors.tinta,
            ),
          ],
        ),
      ),
    );
  }
}
