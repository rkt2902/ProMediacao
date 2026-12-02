import 'package:material_ui/material_ui.dart';

import '../../../core/widgets/widgets.dart';

/// Confirmação antes de uma ação com consequências (regra "Feedback e
/// estados", degrau 4): folha em compacto, diálogo em médio e largo. O botão
/// mostra "A …" enquanto [action] corre; se falhar, o erro aparece **dentro**
/// da folha, que fica aberta com "Tentar de novo". [action] devolve a
/// mensagem de erro, ou `null` quando correu bem (a folha fecha).
///
/// Devolve `true` se a ação correu bem.
Future<bool> showActionSheet(
  BuildContext context, {
  required String title,
  required String confirmLabel,
  required Future<String?> Function() action,
  String? message,
  Widget? body,
  String? loadingLabel,
  String cancelLabel = 'Cancelar',
  bool destructive = false,
  bool readOnly = false,
}) async {
  final done = await showConfirmSheet<bool>(
    context,
    readOnly: readOnly,
    builder: (_) => _ActionSheetBody(
      title: title,
      message: message,
      body: body,
      confirmLabel: confirmLabel,
      loadingLabel: loadingLabel,
      cancelLabel: cancelLabel,
      destructive: destructive,
      action: action,
    ),
  );
  return done ?? false;
}

class _ActionSheetBody extends StatefulWidget {
  const _ActionSheetBody({
    required this.title,
    required this.confirmLabel,
    required this.action,
    required this.cancelLabel,
    required this.destructive,
    this.message,
    this.body,
    this.loadingLabel,
  });

  final String title;
  final String? message;
  final Widget? body;
  final String confirmLabel;
  final String? loadingLabel;
  final String cancelLabel;
  final bool destructive;
  final Future<String?> Function() action;

  @override
  State<_ActionSheetBody> createState() => _ActionSheetBodyState();
}

class _ActionSheetBodyState extends State<_ActionSheetBody> {
  bool _loading = false;
  String? _error;
  bool _failedOnce = false;

  Future<void> _run() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    final error = await widget.action();
    if (!mounted) return;
    if (error == null) {
      Navigator.of(context).pop(true);
      return;
    }
    setState(() {
      _loading = false;
      _error = error;
      _failedOnce = true;
    });
  }

  @override
  Widget build(BuildContext context) {
    return ConfirmSheet(
      title: widget.title,
      message: widget.message,
      body: widget.body,
      confirmLabel: _failedOnce ? 'Tentar de novo' : widget.confirmLabel,
      loadingLabel: widget.loadingLabel,
      cancelLabel: widget.cancelLabel,
      destructive: widget.destructive,
      loading: _loading,
      errorMessage: _error,
      onConfirm: _run,
      onCancel: () => Navigator.of(context).pop(false),
    );
  }
}
