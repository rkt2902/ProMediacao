// Tipos públicos do motor de leitura na plataforma (tarefa 2b). Só valores e
// códigos: nenhum texto bruto do OCR sai daqui, nenhum texto de interface.

import 'dart:typed_data';

import '../rules/rules.dart';
import 'file_kind.dart';

/// Um ficheiro a verificar ou a ler. `key` identifica o ficheiro na sessão
/// (id do ficheiro no Storage, ou um id local antes do upload): com o tamanho,
/// é a chave da cache do resultado.
class ExtractionInput {
  const ExtractionInput({
    required this.key,
    required this.bytes,
    required this.mimeType,
    this.fileName,
  });

  final String key;
  final Uint8List bytes;
  final String mimeType;
  final String? fileName;

  FileKind get kind =>
      detectFileKind(bytes, mimeType: mimeType, fileName: fileName);

  String get cacheKey => '$key#${bytes.length}';
}

/// Resultado de uma verificação do cliente. Os códigos são os do servidor
/// (`record_upload_check` e `set_file_check`, migração 004a), exceto os
/// marcados como só locais.
enum CheckIssue {
  // Bloqueios (defeito certo): o ficheiro é retirado (2.11).
  corrompido('corrompido', blocks: true),
  protegido('protegido', blocks: true),
  emBranco('em_branco', blocks: true),
  resolucao('resolucao', blocks: true),
  ccForaValidade('cc_fora_validade', blocks: true),
  outroDocumento('outro_documento', blocks: true),
  docAntigo('doc_antigo', blocks: true),
  docxSemImagens('docx_sem_imagens', blocks: true),

  // Avisos (dúvida): "Carregar outra" / "Manter este".
  desfocada('desfocada'),
  escura('escura'),
  tipoIncerto('tipo_incerto'),

  /// Só local: o servidor não tem este código (2.8, "PDF digitalizado:
  /// confirme que se lê bem"). Não é marca "Enviado com aviso".
  pdfDigitalizado('pdf_digitalizado', serverCode: false);

  const CheckIssue(this.code, {this.blocks = false, this.serverCode = true});

  final String code;
  final bool blocks;
  final bool serverCode;
}

/// Verificação pesada que falta depois da rápida, para a fila (2.18): da
/// mais demorada para a menos demorada.
enum HeavyKind {
  ocrPhoto(4),
  scannedPdf(3),
  word(2),
  textPdf(1);

  const HeavyKind(this.rank);
  final int rank;
}

/// Custo estimado para ordenar a fila (maior primeiro): tipo e tamanho.
int estimateCost(HeavyKind kind, int sizeBytes) =>
    kind.rank * 1000000 + (sizeBytes ~/ 1024).clamp(0, 999999);

/// Resultado de `quickCheck` ou `deepCheck` (2.6 a 2.14).
class FileCheck {
  const FileCheck({
    this.issues = const [],
    this.completed = true,
    this.heavy,
    this.recognized,
    this.reading,
    this.sidesReliable = false,
    this.elapsed = Duration.zero,
  });

  /// Não correu, falhou ou expirou: o ficheiro segue sem aviso nem bloqueio
  /// (2.14). Para a confirmação antes de enviar conta como
  /// `verificacao_nao_correu` (2.20).
  const FileCheck.notRun({this.elapsed = Duration.zero})
    : issues = const [],
      completed = false,
      heavy = null,
      recognized = null,
      reading = null,
      sidesReliable = false;

  final List<CheckIssue> issues;
  final bool completed;

  /// Só no `quickCheck`: falta a verificação pesada deste tipo (`deepCheck`).
  final HeavyKind? heavy;

  /// Tipo reconhecido pelo texto quando bloqueia por `outroDocumento`
  /// ("Isto parece ser ..." com o nome do outro documento).
  final DocFamily? recognized;

  /// Leitura em memória, só com valores (CC: `ccEvidence` para
  /// `checkCcSides`). Nunca texto bruto.
  final ReadingResult? reading;

  /// O ficheiro foi lido o suficiente para decidir frente e verso (passagem
  /// de texto e MRZ). Se for false, `checkCcSides` não deve concluir que
  /// falta a frente a partir deste ficheiro.
  final bool sidesReliable;

  final Duration elapsed;

  CheckIssue? get block {
    for (final i in issues) {
      if (i.blocks) return i;
    }
    return null;
  }

  List<CheckIssue> get warnings => [
    for (final i in issues)
      if (!i.blocks) i,
  ];

  FileCheck merge(FileCheck later) => FileCheck(
    issues: [
      ...issues,
      for (final i in later.issues)
        if (!issues.contains(i)) i,
    ],
    completed: completed && later.completed,
    heavy: null,
    recognized: later.recognized ?? recognized,
    reading: later.reading ?? reading,
    sidesReliable: later.sidesReliable,
    elapsed: elapsed + later.elapsed,
  );
}

/// Opções da leitura do mediador.
class ReadOptions {
  const ReadOptions({
    this.hint,
    this.insuranceTypeCode,
    this.rules = const [],
    this.birthDate,
    this.healthItem = false,
    this.refresh = false,
  });

  /// Tipo pelo item, só usado se o texto não chega (4.24).
  final DocFamily? hint;
  final String? insuranceTypeCode;
  final List<InsurerRule> rules;

  /// dd/mm/aaaa, ajuda a validar a carta.
  final String? birthDate;

  /// Itens de saúde nunca são lidos (4.23).
  final bool healthItem;

  /// "Ler de novo": ignora a cache.
  final bool refresh;

  String get fingerprint => [
    hint?.name ?? '-',
    insuranceTypeCode ?? '-',
    birthDate ?? '-',
    for (final r in rules)
      '${r.insurerKey}|${r.insuranceTypeCode}|${r.sourceLabel}|'
          '${r.targetKind}|${r.targetKey}',
  ].join('\u0001');
}

/// Leitura de um documento para a ficha (4.1 a 4.25). Caixas em fração da
/// página do ficheiro tal como está guardado (orientação EXIF aplicada).
class DocumentReading {
  const DocumentReading({
    required this.result,
    required this.kind,
    this.pages = 1,
    this.uprightAngles = const {},
    this.elapsed = Duration.zero,
    this.fromCache = false,
  });

  final ReadingResult result;
  final FileKind kind;
  final int pages;

  /// Por página: graus a rodar o original para ficar direito (4.20), quando a
  /// leitura foi por OCR.
  final Map<int, double> uprightAngles;
  final Duration elapsed;
  final bool fromCache;

  DocumentReading cached() => DocumentReading(
    result: result,
    kind: kind,
    pages: pages,
    uprightAngles: uprightAngles,
    elapsed: elapsed,
    fromCache: true,
  );
}

/// Imagem extraída de um Word, já em JPEG (2.16).
class ConvertedImage {
  const ConvertedImage({required this.name, required this.jpeg});

  /// Nome dentro do .docx (`word/media/image1.png`).
  final String name;
  final Uint8List jpeg;
}

/// Resultado da conversão de um Word (2.16).
class WordConversion {
  const WordConversion({
    this.images = const [],
    this.block,
    this.skipped = 0,
    this.completed = true,
  });

  final List<ConvertedImage> images;

  /// `docAntigo` (.doc) ou `docxSemImagens` (sem imagens, ilegível ou
  /// protegido).
  final CheckIssue? block;

  /// Imagens em formatos que não se convertem (EMF, WMF, TIFF...).
  final int skipped;
  final bool completed;
}

/// Página de PDF renderizada para o documento ao lado da ficha.
class RenderedPage {
  const RenderedPage({
    required this.jpeg,
    required this.width,
    required this.height,
    required this.pages,
  });

  final Uint8List jpeg;
  final int width;
  final int height;
  final int pages;
}

/// Limites de tempo e de trabalho (spike, secção 6).
class ExtractionLimits {
  const ExtractionLimits({
    this.clientCheck = const Duration(seconds: 15),
    this.clientTextPassMin = const Duration(seconds: 5),
    this.mediatorRead = const Duration(seconds: 20),
    this.clientScannedPages = 2,
    this.mediatorScannedPages = 6,
    this.maxTextPages = 12,
  });

  /// Verificação pesada no cliente (2.6, 2.14), tempo de trabalho próprio.
  final Duration clientCheck;

  /// No cliente, a passagem de texto (frente do CC) só corre se ainda
  /// restar pelo menos isto.
  final Duration clientTextPassMin;

  /// Leitura de um documento no mediador (4.21: < 20 s por imagem).
  final Duration mediatorRead;
  final int clientScannedPages;
  final int mediatorScannedPages;

  /// Páginas de um PDF com texto passadas às regras. As regras (tarefa 2a)
  /// correm na thread da interface: 96 páginas levaram 640 ms e 20 páginas
  /// 100 a 140 ms (medido na 2b). As condições particulares vêm nas
  /// primeiras páginas; as que ficam de fora dão o aviso `paginas_nao_lidas`.
  final int maxTextPages;
}
