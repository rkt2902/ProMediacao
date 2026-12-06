// Regras das ofertas iguais às do servidor (migração 006b, `offer_check`,
// `offer_text_has_contact` e o contexto do prémio). Servem para avisar ao
// vivo; o servidor revalida sempre.

import 'offer_models.dart';

/// O máximo permitido para [min]: `round(mín. x 1,35, 2)` ("O máximo não
/// pode passar de {valor} €").
EuroAmount offerMaxAllowed(EuroAmount min, {int ratioHundredths = 135}) =>
    EuroAmount((min.cents * ratioHundredths + 50) ~/ 100);

/// "cerca de {n} € por mês": `round(anual / 12)` à unidade, como o servidor
/// (metade arredonda para cima).
int offerMonthly(EuroAmount annual) => (annual.cents + 600) ~/ 1200;

/// Percentagem acima do máximo da oferta, arredondada para cima (decisão do
/// lead, igual ao servidor: `ceil((firme - máx) / máx x 100)`). Nula quando
/// o firme não passa do máximo.
int? premiumAboveMaxPct(EuroAmount firm, EuroAmount max) {
  if (firm <= max || max.cents <= 0) return null;
  final diff = firm.cents - max.cents;
  return (diff * 100 + max.cents - 1) ~/ max.cents;
}

/// Mais de 10% acima do máximo (3.9): `firme > 1,10 x máximo`.
bool premiumOverThreshold(EuroAmount firm, EuroAmount max) =>
    firm.cents * 100 > max.cents * 110;

const _accentsFrom = 'ÁÀÂÃÄÉÈÊËÍÌÎÏÓÒÔÕÖÚÙÛÜÇáàâãäéèêëíìîïóòôõöúùûüç';
const _accentsTo = 'AAAAAEEEEIIIIOOOOOUUUUCaaaaaeeeeiiiiooooouuuuc';

String _fold(String s) {
  final b = StringBuffer();
  for (final ch in s.split('')) {
    final i = _accentsFrom.indexOf(ch);
    b.write(i < 0 ? ch : _accentsTo[i]);
  }
  return b.toString().toLowerCase();
}

final _contactPatterns = [
  RegExp('@'),
  RegExp(r'\((at|arroba)\)|\[(at|arroba)\]|\barroba\b'),
  RegExp(r'https?:|www\.'),
  RegExp(
    r'\b[a-z0-9-]+\.(pt|com|net|org|eu|io|info|biz|me|app|site|online|co|ly)\b',
  ),
  RegExp(r'\+?[0-9]([\s.()/-]*[0-9]){8,}'),
  RegExp(
    r'\b(ligue|liguem|telefone|telefonem|telefonar|telemovel|telemoveis|telm|'
    r'tlm|whatsapp|sms|telegram|messenger|instagram|facebook|email|mail|'
    r'contacte|contactem|contactar|visite|site)\b',
  ),
  RegExp(r'\be-mail\b'),
  RegExp(r'\blig(a|ar|ue|uem)\s*-\s*(me|nos)\b'),
  RegExp(r'whats\s*app'),
  RegExp(r'\bfale\s+(comigo|connosco|conosco)\b'),
];

/// A nota (ou o nome de "Outra" seguradora) tem contactos: email, URL,
/// telefone (9+ algarismos com separadores) ou pedido de contacto ("ligue-me"
/// e variantes). Igual ao filtro do servidor.
bool offerTextHasContact(String? text) {
  if (text == null || text.trim().isEmpty) return false;
  final s = _fold(text);
  return _contactPatterns.any((p) => p.hasMatch(s));
}

/// O servidor recusa `<` e `>` na nota e no nome da seguradora.
bool offerTextHasMarkup(String? text) =>
    text != null && (text.contains('<') || text.contains('>'));

/// Decisão 3 (3.7): ao escolher [offerId] há que perguntar primeiro "E o
/// acesso de {escritório}?" — há uma escolha anterior que o escritório não
/// confirmou no prazo ou recusou, e o acesso a esse escritório continua
/// ativo (sem a linha dessa oferta, pergunta-se na mesma: o servidor ignora
/// a resposta quando não é precisa).
bool previousAccessDecisionNeeded(
  PublicRequestChoice? choice,
  List<ClientOffer> offers,
  String offerId,
) {
  if (choice == null || choice.offerId == offerId) return false;
  if (choice.state != ChoiceState.deadlinePassed &&
      choice.state != ChoiceState.refused) {
    return false;
  }
  for (final o in offers) {
    if (o.offerId == choice.offerId) return o.access == OfferAccess.active;
  }
  return true;
}
