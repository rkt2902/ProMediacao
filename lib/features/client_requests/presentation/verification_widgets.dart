import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/design/motion.dart';
import '../../../core/design/tokens.dart';
import '../../../core/design/typography.dart';
import '../../../core/format/phone.dart';
import '../../../core/widgets/widgets.dart';
import '../../requests/application/upload_verification.dart';
import '../../requests/domain/reopen_models.dart';
import 'verification_copy.dart';

TextStyle _muted() =>
    AppType.corpoPequeno.copyWith(color: AppColors.tintaMedia);

/// Frase com ícone 18 (o motivo): 600, na cor do estado.
class _Lead extends StatelessWidget {
  const _Lead({required this.icon, required this.text, required this.color});

  final IconData icon;
  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: AppSpace.s4),
          child: ExcludeSemantics(
            child: Icon(icon, size: AppSize.iconePequeno, color: color),
          ),
        ),
        const SizedBox(width: AppSpace.s8),
        Expanded(
          child: Text(
            text,
            style: AppType.corpo.copyWith(
              color: color == AppColors.erro ? color : AppColors.tinta,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ],
    );
  }
}

/// Dúvida (2.11): o ficheiro fica carregado; por baixo, o motivo, a
/// explicação, "Carregar outra" e "Manter esta". Sem contorno.
class DoubtBox extends StatelessWidget {
  const DoubtBox({
    super.key,
    required this.kind,
    required this.photo,
    required this.onReplace,
    required this.onKeep,
    this.keeping = false,
    this.enabled = true,
  });

  final String? kind;
  final bool photo;
  final VoidCallback? onReplace;
  final VoidCallback? onKeep;
  final bool keeping;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final compact = AppBreakpoints.fromContext(context) == Breakpoint.compacto;
    final (icon, title) = VerifyCopy.doubtTitle(kind, photo: photo);
    return Semantics(
      container: true,
      liveRegion: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          _Lead(icon: icon, text: title, color: AppColors.estadoPendente),
          const SizedBox(height: AppSpace.s4),
          Text(VerifyCopy.doubtBody(kind, photo: photo), style: _muted()),
          const SizedBox(height: AppSpace.s12),
          Wrap(
            spacing: AppSpace.s12,
            runSpacing: AppSpace.s4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              SizedBox(
                width: compact ? double.infinity : null,
                child: SecondaryButton(
                  label: VerifyCopy.loadOther(photo: photo),
                  icon: Icons.upload_file_outlined,
                  expand: compact,
                  onPressed: enabled ? onReplace : null,
                ),
              ),
              TextAction(
                label: VerifyCopy.keepThis(photo: photo),
                icon: Icons.check,
                loading: keeping,
                onPressed: enabled ? onKeep : null,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Linha "Manteve esta foto." depois de "Manter esta".
class KeptLine extends StatelessWidget {
  const KeptLine({super.key, required this.text});

  final String text;

  @override
  Widget build(BuildContext context) => Text(text, style: _muted());
}

/// Bloqueio (2.11) e "Não carregado" (2.16): frase a 600 `erro`, explicação,
/// "Carregar outro" e, nos motivos que dependem do documento, a saída para o
/// mediador com telefone e email.
class BlockBox extends StatefulWidget {
  const BlockBox({
    super.key,
    required this.icon,
    required this.title,
    required this.body,
    required this.onLoadOther,
    this.offersMediator = false,
    this.loadContacts,
    this.contacts,
    this.enabled = true,
    this.loadOtherLabel = 'Carregar outro',
  });

  final IconData icon;
  final String title;
  final String body;
  final VoidCallback? onLoadOther;
  final bool offersMediator;

  /// Pede os contactos ao abrir (uma vez).
  final Future<void> Function()? loadContacts;
  final RequestContacts? contacts;
  final bool enabled;
  final String loadOtherLabel;

  @override
  State<BlockBox> createState() => _BlockBoxState();
}

class _BlockBoxState extends State<BlockBox> {
  @override
  void initState() {
    super.initState();
    if (widget.offersMediator) widget.loadContacts?.call();
  }

  @override
  Widget build(BuildContext context) {
    final compact = AppBreakpoints.fromContext(context) == Breakpoint.compacto;
    final c = widget.contacts;
    return Semantics(
      container: true,
      liveRegion: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          _Lead(icon: widget.icon, text: widget.title, color: AppColors.erro),
          const SizedBox(height: AppSpace.s4),
          Text(
            widget.body,
            style: AppType.corpo.copyWith(color: AppColors.tintaMedia),
          ),
          const SizedBox(height: AppSpace.s12),
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: SecondaryButton(
              label: widget.loadOtherLabel,
              icon: Icons.upload_file_outlined,
              expand: compact,
              onPressed: widget.enabled ? widget.onLoadOther : null,
            ),
          ),
          if (widget.offersMediator) ...[
            const SizedBox(height: AppSpace.s12),
            const AppRule(),
            const SizedBox(height: AppSpace.s12),
            Text(
              VerifyCopy.mediatorExit(c?.mediatorName, c?.officeName),
              style: _muted(),
            ),
            if (c?.mediatorPhone != null)
              _Contact(
                icon: Icons.phone_outlined,
                value: formatPhone(c!.mediatorPhone!),
                uri: Uri(
                  scheme: 'tel',
                  path: c.mediatorPhone!.replaceAll(RegExp(r'\s'), ''),
                ),
              ),
            if (c?.mediatorEmail != null)
              _Contact(
                icon: Icons.mail_outline,
                value: c!.mediatorEmail!,
                uri: Uri(scheme: 'mailto', path: c.mediatorEmail!),
              ),
          ],
        ],
      ),
    );
  }
}

/// Telefone ou email do mediador: ligação `tel:` / `mailto:` (semântica de
/// ligação), com o texto selecionável.
class _Contact extends StatelessWidget {
  const _Contact({required this.icon, required this.value, required this.uri});

  final IconData icon;
  final String value;
  final Uri uri;

  Future<void> _open() async {
    try {
      await launchUrl(uri);
    } on Object {
      // Sem aplicação para abrir: o texto continua selecionável.
    }
  }

  @override
  Widget build(BuildContext context) {
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: AppSize.alvoMinimo),
      child: Row(
        children: [
          ExcludeSemantics(
            child: Icon(
              icon,
              size: AppSize.iconePequeno,
              color: AppColors.tinta,
            ),
          ),
          const SizedBox(width: AppSpace.s8),
          Flexible(
            child: Semantics(
              link: true,
              label: value,
              onTap: _open,
              excludeSemantics: true,
              child: SelectableText(
                value,
                onTap: _open,
                style: AppType.corpo.copyWith(
                  fontWeight: FontWeight.w600,
                  decoration: TextDecoration.underline,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Aviso destacado do item (lado do CC em falta, 2.10): não bloqueia.
/// `folha` com contorno `estadoPendente` 1.5 e raio `controlo`.
class ItemFlagBox extends StatelessWidget {
  const ItemFlagBox({
    super.key,
    required this.flag,
    required this.onLoadSide,
    required this.onKeep,
    this.enabled = true,
  });

  final ItemFlag flag;
  final VoidCallback? onLoadSide;
  final VoidCallback? onKeep;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final compact = AppBreakpoints.fromContext(context) == Breakpoint.compacto;
    final (icon, title, body, loadLabel) = VerifyCopy.itemFlag(flag);
    final dur = AppMotion.resolve(context, AppMotion.base);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(AppSpace.s16),
      decoration: BoxDecoration(
        color: AppColors.folha,
        borderRadius: AppRadius.controloBorda,
        border: Border.all(
          color: AppColors.estadoPendente,
          width: AppStroke.controlo,
        ),
      ),
      child: Semantics(
        container: true,
        liveRegion: true,
        child: AnimatedSize(
          duration: dur,
          curve: AppMotion.mudar,
          alignment: Alignment.topCenter,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              _Lead(icon: icon, text: title, color: AppColors.estadoPendente),
              const SizedBox(height: AppSpace.s4),
              Padding(
                padding: const EdgeInsetsDirectional.only(
                  start: AppSize.iconePequeno + AppSpace.s8,
                ),
                child: Text(
                  flag.kept ? VerifyCopy.itemFlagKept : body,
                  style: _muted(),
                ),
              ),
              if (!flag.kept) ...[
                const SizedBox(height: AppSpace.s12),
                Wrap(
                  spacing: AppSpace.s12,
                  runSpacing: AppSpace.s4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    if (loadLabel != null)
                      SizedBox(
                        width: compact ? double.infinity : null,
                        child: SecondaryButton(
                          label: loadLabel,
                          icon: Icons.upload_file_outlined,
                          expand: compact,
                          onPressed: enabled ? onLoadSide : null,
                        ),
                      ),
                    TextAction(
                      label: VerifyCopy.keepAsIs,
                      icon: Icons.check,
                      onPressed: enabled ? onKeep : null,
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// "PDF digitalizado: confirme que se lê bem." (`info_outline`, só texto).
class InfoLine extends StatelessWidget {
  const InfoLine({super.key, required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Padding(
          padding: EdgeInsets.only(top: AppSpace.s4 / 2),
          child: ExcludeSemantics(
            child: Icon(
              Icons.info_outline,
              size: AppSize.iconePequeno,
              color: AppColors.tintaMedia,
            ),
          ),
        ),
        const SizedBox(width: AppSpace.s8),
        Expanded(child: Text(text, style: _muted())),
      ],
    );
  }
}
