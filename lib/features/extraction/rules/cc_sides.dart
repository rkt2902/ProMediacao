// Lado do CC em falta, pelos campos esperados (2.10), não pelo aspeto.
// Depois de ler TODOS os ficheiros do item:
//   verso presente  = MRZ validada ou NIF lido do verso;
//   frente presente = campos da frente (nome, data de nascimento, n.º do
//                     documento) lidos do texto, ou palavras típicas da frente.
// Só avisa, nunca bloqueia. Medido nos testes: 0 falsos positivos nos bons.

import 'reading_result.dart';

enum CcSideIssue {
  none,
  missingVerso,
  missingFront,
  mrzUnreadable,
  sideUncertain,
}

class CcSideVerdict {
  const CcSideVerdict(
    this.issue, {
    this.versoPresent = false,
    this.frontPresent = false,
  });

  final CcSideIssue issue;
  final bool versoPresent;
  final bool frontPresent;

  /// `check_kind` do servidor (marca "Enviado com aviso"), ou null.
  String? get checkKind {
    switch (issue) {
      case CcSideIssue.none:
        return null;
      case CcSideIssue.missingVerso:
        return 'cc_falta_verso';
      case CcSideIssue.missingFront:
        return 'cc_falta_frente';
      case CcSideIssue.mrzUnreadable:
        return 'mrz_ilegivel';
      case CcSideIssue.sideUncertain:
        return 'lado_incerto';
    }
  }

  /// Flag importante (entra na confirmação antes de enviar, 2.20).
  bool get isImportantFlag =>
      issue == CcSideIssue.missingVerso || issue == CcSideIssue.missingFront;
}

CcSideVerdict checkCcSides(List<ReadingResult> itemFiles) {
  var mrzSeen = false, mrzValid = false, nif = false;
  var name = false, birth = false, doc = false;
  var words = 0;
  var any = false;
  for (final r in itemFiles) {
    final e = r.ccEvidence;
    if (e == null) continue;
    any = true;
    mrzSeen |= e.mrzSeen;
    mrzValid |= e.mrzValid;
    nif |= e.nif;
    name |= e.frontName;
    birth |= e.frontBirth;
    doc |= e.frontDocNumber;
    if (e.frontWords > words) words = e.frontWords;
  }
  if (!any) return const CcSideVerdict(CcSideIssue.none);
  final fields = (name ? 1 : 0) + (birth ? 1 : 0) + (doc ? 1 : 0);
  final verso = mrzValid || nif;
  final front = fields >= 1 || words >= 3;
  final frontAbsent = fields == 0 && words <= 1;

  CcSideVerdict v(CcSideIssue i) =>
      CcSideVerdict(i, versoPresent: verso, frontPresent: front);

  // Nada que pareça CC: não se conclui nada (o tipo trata-se à parte).
  if (!verso && !mrzSeen && !front && words == 0) return v(CcSideIssue.none);

  if (mrzSeen && !verso) return v(CcSideIssue.mrzUnreadable);
  if (!verso && front) return v(CcSideIssue.missingVerso);
  if (verso && frontAbsent) return v(CcSideIssue.missingFront);
  if (verso && !front) return v(CcSideIssue.sideUncertain);
  return v(CcSideIssue.none);
}
