// Verificações de qualidade da imagem (2.7), a partir das métricas medidas no
// worker de imagem (web/extraction/imaging.js). Limiares do spike (secção 3.2):
// 0 falsos avisos em 66 imagens legíveis. "Muito clara" não se avisa (um scan
// de página branca tem média 210 a 240 e uma foto sobre-exposta ainda leu a
// MRZ); "cortada" não é detetável sem custo.

/// Métricas sobre a imagem reduzida a 800 px.
class QualityMetrics {
  const QualityMetrics({
    required this.srcWidth,
    required this.srcHeight,
    required this.mean,
    required this.std,
    required this.lapP90,
    this.pDark = 0,
    this.pBright = 0,
  });

  /// Tamanho original (orientação EXIF aplicada).
  final int srcWidth;
  final int srcHeight;

  /// Luminância média e desvio padrão (0..255).
  final double mean;
  final double std;

  /// Percentil 90 da variância do Laplaciano por blocos de 32x32.
  final double lapP90;
  final double pDark;
  final double pBright;

  int get longSide => srcWidth > srcHeight ? srcWidth : srcHeight;
  int get shortSide => srcWidth > srcHeight ? srcHeight : srcWidth;
}

/// Limiares (spike 3.2). Têm de ser recalibrados com fotos reais antes de
/// endurecer.
class QualityThresholds {
  const QualityThresholds({
    this.blankStd = 12,
    this.darkMean = 35,
    this.blurLapP90 = 150,
    this.minLongSide = 700,
    this.minShortSide = 480,
  });

  /// Bloqueio: em branco / sem conteúdo (0/66 falsos, mínimo legível 25).
  final double blankStd;

  /// Aviso e pré-filtro do OCR: muito escura (mínimo legível 94,5).
  final double darkMean;

  /// Aviso: desfoque forte (mínimo legível 269).
  final double blurLapP90;

  /// Bloqueio: resolução mínima absoluta (mínimo legível 800x600).
  final int minLongSide;
  final int minShortSide;
}

class QualityVerdict {
  const QualityVerdict({
    this.blank = false,
    this.lowResolution = false,
    this.blurry = false,
    this.dark = false,
  });

  final bool blank;
  final bool lowResolution;
  final bool blurry;
  final bool dark;

  /// O OCR não vale a pena (e pode demorar dezenas de segundos numa imagem
  /// de ruído): em branco, muito escura ou abaixo da resolução mínima.
  bool get skipOcr => blank || dark || lowResolution;
}

/// `checkResolution` é false nas páginas de PDF renderizadas (a resolução é
/// a do render, não a do documento).
QualityVerdict judgeQuality(
  QualityMetrics m, {
  QualityThresholds t = const QualityThresholds(),
  bool checkResolution = true,
}) {
  // Uma imagem muito escura tem pouco contraste: é "escura" (só avisa), não
  // "em branco" (bloqueia). Em branco = uniforme e não escura.
  final dark = m.mean < t.darkMean;
  final blank = m.std < t.blankStd && !dark;
  return QualityVerdict(
    blank: blank,
    lowResolution:
        checkResolution &&
        (m.longSide < t.minLongSide || m.shortSide < t.minShortSide),
    // Uma imagem em branco também tem Laplaciano baixo: só um aviso de cada.
    blurry: !blank && m.lapP90 < t.blurLapP90,
    dark: dark,
  );
}
