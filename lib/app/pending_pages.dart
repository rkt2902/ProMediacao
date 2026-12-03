import 'package:material_ui/material_ui.dart';

/// Ecrã provisório de uma rota cujo ecrã ainda não existe (005a: Novo
/// pedido, "Dar acesso de novo" e ecrã por pedido são da tarefa 3). Só para
/// a rota funcionar e ser testada; sai quando o ecrã final entrar.
class PendingPage extends StatelessWidget {
  const PendingPage({super.key, required this.label, this.detail});

  final String label;
  final String? detail;

  @override
  Widget build(BuildContext context) => Scaffold(
    body: SafeArea(
      child: Center(child: Text(detail == null ? label : '$label: $detail')),
    ),
  );
}
