import '../../../core/widgets/widgets.dart';
import '../../requests/domain/offer_models.dart';
import 'public_requests_copy.dart';

/// "407285113" -> "407 285 113".
String formatAsf(String asf) {
  final digits = asf.replaceAll(RegExp(r'\s'), '');
  if (digits.length != 9) return asf;
  // Espaços que não quebram: o número nunca se parte (polimento da 006b).
  return '${digits.substring(0, 3)}\u00a0${digits.substring(3, 6)}\u00a0'
      '${digits.substring(6)}';
}

/// "410 a 520 €" (sem "de": o rótulo "Prémio anual" já está na linha).
String? offerPremiumText(OfferContent c) {
  final min = c.premiumMin;
  final max = c.premiumMax;
  if (min == null || max == null) return null;
  return '${min.format()} a ${max.format()} €';
}

/// O que a [OfferSheet] mostra para uma oferta do servidor (cliente,
/// escritório ou pré-visualização). [position] e [total] dão "Oferta 1 de
/// 3"; [receivedLabel] é "Recebida a" (cliente) ou "Enviada a" (escritório).
OfferSheetData offerSheetDataFor(
  OfferContent c, {
  int? position,
  int? total,
  String receivedLabel = 'Recebida a',
}) {
  final created = c.createdAt;
  final edited = c.editedAt;
  final place = [
    ?c.officeDistrictLabel,
    if (c.asfNumber != null) 'N.º\u00a0ASF\u00a0${formatAsf(c.asfNumber!)}',
  ].join(' · ');
  final monthly = c.monthlyMin != null && c.monthlyMax != null
      ? ' · cerca de ${c.monthlyMin} a ${c.monthlyMax} € por mês'
      : '';
  return OfferSheetData(
    name: c.officeName,
    kicker: [
      if (position != null)
        'Oferta $position${total == null ? '' : ' de $total'}',
      if (created != null) '$receivedLabel ${pubDateTime(created)}',
    ],
    place: place.isEmpty ? null : place,
    edited: edited == null ? null : 'Alterada a ${pubDate(edited)}',
    premium: offerPremiumText(c),
    premiumSub: c.hasValues ? 'por ano$monthly' : null,
    insurer: c.insurerLabel ?? c.insurer,
    coverages: [
      for (final k in c.coverages)
        OfferSheetCoverage(label: k.label, included: k.included),
    ],
    deductible: c.deductibleLabel ?? c.deductible,
    validUntil: c.validUntil == null ? null : pubDate(c.validUntil!),
    note: c.note,
  );
}
