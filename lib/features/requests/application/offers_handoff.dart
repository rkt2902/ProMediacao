import 'package:flutter/foundation.dart';

import '../domain/offer_models.dart';
import '../domain/public_request_models.dart';

/// Passagem entre ecrãs da 006b, lida uma só vez (como o
/// `PublicRequestsHandoff` da 006a):
///
/// * "Oferta enviada" / alterada: ordem depois de "Enviar oferta" = resposta
///   do servidor -> [putOfferSent] (feito pelo `OfferFormController`) ->
///   `submit()` devolve o resultado -> a página volta ao resumo
///   (`AppRoutes.mediatorPublicRequest(id)`). O resumo, por baixo, ouve esta
///   passagem (é um [ChangeNotifier]) e chama [takeOfferSent]: mostra "A sua
///   oferta" com o realce que desvanece, sem ler o resumo outra vez.
/// * O resumo lido pelo mediador fica em [rememberSummary], para "Dar
///   oferta" mostrar a cabeça sem nova leitura (cada resumo conta para o
///   limite por hora).
/// * "Acesso dado a {escritório}. Pedido feito.": ordem depois de "Dar
///   acesso e escolher" = resposta do servidor -> [putChosen] (feito pelo
///   `ChooseOfferController`) -> `choose()` devolve a escolha -> a página
///   navega para `AppRoutes.clientRequest(choice.requestId)`; o ecrã de
///   resposta chama [takeChosenForRequest] ao arrancar e mostra o aviso.
class OffersHandoff extends ChangeNotifier {
  OfficeOffer? _sent;
  OfferChoice? _chosen;
  MediatorPublicRequest? _summary;

  void putOfferSent(OfficeOffer offer) {
    _sent = offer;
    notifyListeners();
  }

  /// A oferta acabada de enviar, se é deste pedido (e esquece-a).
  OfficeOffer? takeOfferSent(String publicRequestId) {
    final o = _sent;
    if (o == null || o.publicRequestId != publicRequestId) return null;
    _sent = null;
    return o;
  }

  void rememberSummary(MediatorPublicRequest request) => _summary = request;

  /// O último resumo lido, se é deste pedido (não o esquece).
  MediatorPublicRequest? summaryFor(String publicRequestId) =>
      _summary?.id == publicRequestId ? _summary : null;

  void putChosen(OfferChoice choice) => _chosen = choice;

  /// A escolha acabada de fazer, se o pedido feito é [requestId] (e
  /// esquece-a).
  OfferChoice? takeChosenForRequest(String requestId) {
    final c = _chosen;
    if (c == null || c.requestId != requestId) return null;
    _chosen = null;
    return c;
  }

  void clear() {
    _sent = null;
    _chosen = null;
    _summary = null;
  }
}
