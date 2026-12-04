import 'package:material_ui/material_ui.dart';

/// Lugar provisório dos ecrãs da 006a ainda por fazer (tarefa 3: cliente e
/// registo; tarefa 4: mediador). As rotas já existem e levam aqui; cada
/// tarefa troca o seu construtor em `RouteBuilders` pelo ecrã real.
class PendingPage extends StatelessWidget {
  const PendingPage(this.title, {super.key, this.detail});

  final String title;

  /// O parâmetro da rota (para os testes das rotas).
  final String? detail;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(child: Text(detail == null ? title : '$title: $detail')),
    );
  }
}
