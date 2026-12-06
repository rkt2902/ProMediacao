import '../domain/public_request_models.dart';

/// Passagem entre ecrãs da 006a, lida uma só vez (como o
/// `ClientRequestsHandoff` da 005a):
///
/// * "Pedido publicado": ordem depois de "Publicar" = resposta do servidor
///   (`outcome = 'created'`) -> [putPublished] (feito pelo
///   `PublicRequestPreviewController`) -> o rascunho desse tipo é limpo ->
///   `publish()` devolve o resultado -> a página navega para
///   `AppRoutes.clientPublicRequest(id)`. O ecrã do pedido chama
///   [takePublished] ao arrancar e mostra o aviso "Pedido publicado."
/// * Adesão guardada: a folha (ou a página em compacto) chama
///   [putAdhesionSaved] com a resposta do servidor; Clientes chama
///   [takeAdhesionSaved] e realça a linha "Pedidos públicos" uma vez.
class PublicRequestsHandoff {
  PublicRequestPublished? _published;
  bool _adhesionSaved = false;

  void putPublished(PublicRequestPublished value) => _published = value;

  /// O resultado, se é deste pedido (e esquece-o).
  PublicRequestPublished? takePublished(String publicRequestId) {
    final p = _published;
    if (p == null || p.publicRequestId != publicRequestId) return null;
    _published = null;
    return p;
  }

  void putAdhesionSaved() => _adhesionSaved = true;

  bool takeAdhesionSaved() {
    final v = _adhesionSaved;
    _adhesionSaved = false;
    return v;
  }

  void clear() {
    _published = null;
    _adhesionSaved = false;
  }
}
