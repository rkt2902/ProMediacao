import '../domain/insurance_models.dart';

/// Passagem de contexto entre os ecrãs de "Os meus seguros" que o endereço
/// não leva (as rotas são da F1): o seguro como estava antes de editar (para
/// o detalhe pôr `realce` nas linhas que mudaram) e o pedido de foco em "Dia"
/// ("Atualizar a data"). Cada valor lê-se uma só vez.
abstract final class InsuranceNavMemory {
  static ClientInsurance? _before;
  static String? _focusDateFor;

  static void rememberBefore(ClientInsurance before) => _before = before;

  static ClientInsurance? takeBefore(String id) {
    final b = _before;
    _before = null;
    return b != null && b.id == id ? b : null;
  }

  static void requestDateFocus(String id) => _focusDateFor = id;

  static bool takeDateFocus(String? id) {
    final hit = id != null && _focusDateFor == id;
    _focusDateFor = null;
    return hit;
  }
}
