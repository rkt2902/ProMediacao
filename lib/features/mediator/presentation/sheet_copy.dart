import '../../../core/format/dates.dart';
import '../application/form_controller.dart';
import '../domain/form_models.dart';
import '../domain/review_failure.dart';

/// Textos da revisão, da ficha, das condições particulares, da revisão final,
/// das regras e da exportação (004a, 03-design.md). Tratamento formal,
/// português de Portugal; vocabulário de "Feedback e estados".
abstract final class SheetCopy {
  static String plural(int n, String one, String many) =>
      n == 1 ? '$n $one' : '$n $many';

  static const String retry = 'Tentar de novo';
  static const String close = 'Fechar';
  static const String cancel = 'Cancelar';
  static const String noConnection = 'Sem ligação.';

  // ---- Pedido: revisão (ecrã 1) ---------------------------------------------

  static const String reviewTitle = 'Revisão dos documentos';
  static String toReviewSentence(int n, int total) => n == 0
      ? 'Todos os itens estão revistos.'
      : 'Faltam $n de $total ${total == 1 ? 'item' : 'itens'} por rever.';
  static String acceptPending(int n) => 'Aceitar os $n por rever';
  static const String readingNote =
      'A app lê no seu navegador o Cartão de Cidadão, o certificado de '
      'matrícula em PDF, a caderneta predial e as condições particulares. '
      'Nada é enviado a outros serviços. Os outros documentos leem-se à mão.';
  static const String acceptNote =
      'Aceitar um documento não confirma os campos lidos dele: esses '
      'confirmam-se na ficha, na revisão final. «Abrir» e «Descarregar» '
      'preparam uma ligação que vale 60 segundos.';
  static const String accept = 'Aceitar';
  static const String askAgain = 'Pedir de novo';
  static const String undo = 'Voltar a rever';
  static const String edit = 'Editar';
  static const String dontAsk = 'Não pedir';
  static const String reasonLabel = 'Motivo para o cliente';
  static const String reasonHelp =
      'O cliente vê este texto no pedido. Não escreva dados de saúde.';
  static const String reasonSuggested =
      'Motivo sugerido pela app a partir da leitura; pode alterá-lo.';
  static const String reasonIllegible =
      'Não conseguimos ler a foto do verso do Cartão de Cidadão. Pode tirar '
      'outra, de frente para o cartão, com boa luz e sem reflexos?';
  static const String saveReason = 'Guardar motivo';
  static const String noReason = 'Escreva o motivo para o cliente.';
  static String reasonTooLong(int max) => 'Encurte para $max caracteres.';
  static const String reasonOwn = 'O seu motivo';
  static const String natureDocument = 'Documento';
  static const String natureData = 'Dado';
  static const String stateToReview = 'Por rever';
  static const String stateAccepted = 'Aceite';
  static const String stateAskAgainPending =
      'Pedir de novo · por enviar ao cliente';
  static const String stateAskedAgain = 'Pedido de novo · à espera do cliente';
  static const String stateNoAnswer = 'Sem resposta';
  static const String stateCovered = 'Coberto pelas condições particulares';
  static String goesToForm(String label) => 'Vai para a ficha: $label';
  static String sentWithWarning(String warning) =>
      'Enviado com aviso: $warning';
  static String sentWithWarningAt(DateTime d) =>
      'Foi enviada com «Enviar assim» a ${AppDates.dateTime(d)}.';
  static const String warnBlurry = 'a foto pode estar desfocada';
  static const String warnDark = 'a foto pode estar escura';
  static const String warnCropped = 'o documento pode estar cortado';
  static const String warnMissingBack =
      'não encontrámos o verso do Cartão de Cidadão';
  static const String warnMissingFront =
      'não encontrámos a frente do Cartão de Cidadão';
  static const String warnBright = 'a foto pode estar demasiado clara';
  static const String warnUncertainType =
      'o ficheiro pode não ser o documento pedido';
  static const String warnUncertainSide =
      'não foi possível saber que lado do Cartão de Cidadão é';
  static const String warnMrzUnreadable =
      'não se leu a faixa de letras e números do verso';
  static const String warnMissingFields =
      'faltam dados que o documento deveria ter';
  static const String warnUnknown = 'o ficheiro pode ter problemas';
  static const String warnNotVerified = 'não foi possível verificar o ficheiro';

  static String warningFor(String? kind, {String? fileName}) {
    final base = switch (kind) {
      'desfocada' => warnBlurry,
      'escura' => warnDark,
      'cortada' => warnCropped,
      'cc_falta_verso' => warnMissingBack,
      'cc_falta_frente' => warnMissingFront,
      'clara' => warnBright,
      'tipo_incerto' => warnUncertainType,
      'lado_incerto' => warnUncertainSide,
      'mrz_ilegivel' => warnMrzUnreadable,
      'campos_em_falta' => warnMissingFields,
      'verificacao_nao_correu' => warnNotVerified,
      _ => warnUnknown,
    };
    final withName = fileName == null ? base : '$base ($fileName)';
    return withName;
  }

  // ---- Leitura por ficheiro -------------------------------------------------

  static const String reading = 'A ler…';
  static const String waitingToRead = 'À espera de ser lido';
  static String readFields(int n) =>
      n == 1 ? 'Lido · 1 campo' : 'Lido · $n campos';
  static const String readFailed =
      'Não foi possível ler este documento. Preencha a ficha à mão.';
  static const String readIllegibleMrz =
      'Foto ilegível: não se leu a faixa de letras e números do verso.';
  static const String readIllegible =
      'Documento ilegível: não foi possível lê-lo. Preencha a ficha à mão.';
  static const String readHealth = 'Documento de saúde: não é lido pela app.';
  static const String readAgain = 'Ler de novo';
  static const String readPendingSave =
      'Lido · por guardar: guarda-se quando a ligação voltar.';

  // ---- Margem do pedido e barra ---------------------------------------------

  static const String marginReview = 'Revisão';
  static const String itemsAccepted = 'itens aceites';
  static String ofTotal(int n, int total) => '$n de $total';
  static const String toReviewHeader = 'Por rever';
  static String andMore(int n) => 'e mais $n';
  static const String marginForm = 'Ficha';
  static String requiredConfirmed(int n, int total) =>
      '$n de $total campos obrigatórios confirmados';
  static String readingDocs(int docs, int points) =>
      'A ler ${plural(docs, 'documento', 'documentos')}… · '
      '${plural(points, 'ponto', 'pontos')} por resolver';
  static String pointsToResolve(int points) =>
      '${plural(points, 'ponto', 'pontos')} por resolver';
  static const String openForm = 'Abrir a ficha';
  static const String openFormReadOnly = 'Abrir a ficha (só leitura)';
  static const String marginStage = 'Etapa';
  static const String stageSection = 'Etapas';
  static const String sectionFormTitle = 'Ficha';
  static const String startReview = 'Passar a em análise';
  static String startReviewReason(int n) =>
      'Faltam $n ${n == 1 ? 'item' : 'itens'} por rever.';
  static String startReviewNote(String type) =>
      'O cliente recebe uma notificação: «O seu pedido de $type está em '
      'análise».';
  static String sendReopen(int n) => 'Pedir de novo ao cliente ($n)';
  static String sendReopenTitle(int n, String client) =>
      'Pedir de novo ${plural(n, 'item', 'itens')} a $client?';
  static const String sendReopenBody =
      'O cliente recebe uma notificação só (sem o motivo) e vê o motivo de '
      'cada item no pedido.';
  static const String sendReopenConfirm = 'Pedir de novo';
  static String acceptAllTitle(int n) => 'Aceitar $n itens?';
  static const String acceptAllBody =
      'Aceitar um documento não confirma os campos lidos dele.';
  static const String acceptAllConfirm = 'Aceitar';
  static const String markSent = 'Marcar como enviado às seguradoras';
  static const String markSentReason = 'Exporte a ficha primeiro.';
  static const String markSentTitle = 'Marcar como enviado às seguradoras?';
  static const String markSentBody =
      'A etapa não volta atrás. O cliente é avisado de que o pedido foi '
      'enviado.';
  static const String markSentConfirm = 'Marcar como enviado';
  static String summaryBar(int accepted, int total) =>
      '$accepted de $total aceites';
  static String exportedIn(DateTime d) =>
      'Exportado em ${AppDates.dateTime(d)} · PDF e Excel';

  // ---- Avisos do pedido -----------------------------------------------------

  static String movedToReview(DateTime at) =>
      'O pedido passou a «Em análise» a ${AppDates.dateTime(at)}.';
  static const String movedToReviewDetail =
      'O cliente foi avisado. A ficha e a revisão final estão abertas.';
  static String sentToInsurers(DateTime at) =>
      'Enviado às seguradoras a ${AppDates.dateTime(at)}.';
  static const String sentToInsurersDetail =
      'O pedido está só em leitura; pode exportar a ficha de novo.';
  static String reopenSent(int n) =>
      'Pedido de novo ao cliente: ${plural(n, 'item', 'itens')}.';
  static const String reopenSentDetail =
      'O cliente recebeu uma notificação e vê o motivo de cada item.';
  static const String stageChanged = 'O pedido já mudou de estado.';
  static const String stageChangedDetail =
      'Outro mediador do escritório mudou a etapa. A vista foi atualizada e '
      'nada do que fez se perdeu.';
  static const String openError =
      'Não foi possível abrir este pedido. Tente de novo.';
  static const String decideFailed =
      'Não foi possível guardar a decisão. Nada mudou. Tente de novo.';
  static const String reopenFailed =
      'Não foi possível pedir de novo. Nada mudou. Tente de novo.';
  static const String acceptFailed =
      'Não foi possível aceitar. Nada mudou. Tente de novo.';
  static const String stageFailed =
      'Não foi possível mudar a etapa. Nada mudou. Tente de novo.';
  static const String offlineReview =
      'Sem ligação à internet. Pode ver o pedido e abrir os ficheiros já '
      'lidos; aceitar, pedir de novo e mudar de etapa ficam disponíveis '
      'quando a ligação voltar.';
  static const String offlineForm =
      'Sem ligação à internet. Pode continuar a escrever: guarda-se quando a '
      'ligação voltar. Confirmar, exportar e mudar de etapa ficam '
      'disponíveis quando a ligação voltar.';

  // ---- Ficha (ecrã 2) -------------------------------------------------------

  static String formTitle(String type) => 'Ficha de $type';
  static String backToRequest(String type, String client) => '$type · $client';
  static String docsRead(int n) =>
      plural(n, 'documento lido', 'documentos lidos');
  static String readAt(DateTime d) => 'Lidos a ${AppDates.dateTime(d)}';
  static String readingDocsNotice(int n) =>
      'A ler ${plural(n, 'documento', 'documentos')} no seu navegador.';
  static const String readingDocsNoticeDetail =
      'Pode ir preenchendo: o que escrever não é substituído. Os valores '
      'lidos entram «A confirmar».';
  static String readingFile(String name) => 'A ler $name…';
  static String blockRequired(int c, int t) => '$c de $t obrigatórios';
  static String confirmAll(int n) => 'Confirmar todos ($n)';
  static String confirmBlockTitle(int n, String block) =>
      'Confirmar ${plural(n, 'campo', 'campos')} do bloco $block?';
  static const String confirmBlockBody =
      'Só os campos escritos pelo cliente. Os lidos de documentos confirmam-se '
      'na revisão final.';
  static const String confirmBlockConfirm = 'Confirmar';
  static const String blockTomador = 'Tomador';
  static const String blockSeguro = 'Seguro';
  static const String required = 'obrigatório';
  static const String missing = 'Em falta';
  static const String toConfirm = 'A confirmar';
  static const String confirmed = 'Confirmado';
  static const String confirm = 'Confirmar';
  static const String view = 'Ver';
  static const String correct = 'Corrigir';
  static const String noValidation = 'sem validação automática';
  static const String conflictTitle = 'Em conflito:';
  static const String conflictBody =
      ' os documentos não dizem o mesmo. Escolha o valor certo.';
  static const String writeOther = 'Escrever outro valor';
  static const String fromClient = 'Escrito pelo cliente';
  static const String editedByMediator = 'Editado pelo mediador';
  static const String chosenByMediator = 'Escolhido pelo mediador';
  static const String fromRequest = 'Do pedido';
  static String readFrom(String doc) => 'Lido de $doc';
  static String readFromPage(String doc, int? page) =>
      page == null || page <= 1 ? 'Lido de $doc' : 'Lido de $doc, p. $page';
  static String readAs(String label) => 'Lido como «$label»';
  static String invalidRead(String value, String error) =>
      'Valor lido: $value (inválido). $error';
  static const String invalidReadHelp =
      'O campo fica vazio até escrever o valor certo.';
  static const String saving = 'A guardar…';
  static String savedAt(DateTime d) => 'Guardado às ${AppDates.time(d)}';
  static const String pendingSave = 'Por guardar';
  static const String saveFailed =
      'Não guardado: a ligação falhou. O que escreveu continua no campo.';
  static const String saveRejected =
      'Não guardado: o servidor recusou o valor. O que escreveu continua no '
      'campo.';
  static String tooLong(int max) => 'Encurte para $max caracteres.';
  static const String confirmFailed =
      'Não foi possível confirmar. Nada mudou. Tente de novo.';
  static const String fieldChangedMsg =
      'O valor mudou entretanto. Veja-o de novo antes de confirmar.';

  static String formatError(String? validator, String label) {
    return switch (validator) {
      'nif' => 'O NIF não é válido.',
      'iban' => 'O IBAN não é válido.',
      'date' => 'A data não é válida. Escreva-a como dd/mm/aaaa.',
      'euro' => 'O valor não é válido. Escreva-o como 185 000,00 €.',
      'matricula' => 'A matrícula não é válida.',
      'vin' => 'O número de quadro não é válido.',
      'email' => 'O email não é válido.',
      'phone' => 'O telefone não é válido.',
      'year' => 'O ano não é válido.',
      'int' || 'decimal' => 'O número não é válido.',
      'sim_nao' => 'Escreva «Sim» ou «Não».',
      _ => 'O valor não é válido.',
    };
  }

  static String docTypeName(String? t) => switch (t) {
    'cc_verso' => 'Cartão de Cidadão (verso)',
    'cc_frente' => 'Cartão de Cidadão (frente)',
    'cc' => 'Cartão de Cidadão',
    'caderneta_predial' => 'Caderneta predial',
    'dua' => 'Documento Único Automóvel',
    'carta_frente' || 'carta_verso' => 'Carta de condução',
    'condicoes_particulares' => 'Condições particulares',
    'sinistralidade' => 'Certificado de sinistralidade',
    'domicilio_fiscal' => 'Domicílio fiscal',
    _ => 'Documento',
  };

  // ---- Margem da ficha ------------------------------------------------------

  static const String formStatus = 'Estado da ficha';
  static const String requiredConfirmedLabel =
      'campos obrigatórios confirmados';
  static const String whatsMissing = 'O que falta';
  static String whatsMissingCount(int n) => 'O que falta: $n';
  static String whatsMissingAction(int n) => 'O que falta ($n)';
  static const String show = 'Mostrar';
  static const String docsReadHeader = 'Documentos lidos';
  static const String formComplete = 'Ficha completa';
  static String missingReadToConfirm(int n) =>
      '${plural(n, 'campo lido', 'campos lidos')} por confirmar';
  static const String missingReadSuffix = ' · revisão final';
  static String missingCoverageRead(int n) =>
      '${plural(n, 'cobertura lida', 'coberturas lidas')} por confirmar';
  static const String missingCoverageReadSuffix = ' · coberturas';
  static String missingConflict(String label) => '$label · em conflito';
  static String missingInvalidCandidate(String label) =>
      '$label · valor lido inválido';
  static String missingInvalid(String label) => '$label · valor inválido';
  static String missingEmpty(String label) => '$label · em falta';
  static String missingClient(String label) => '$label · a confirmar';
  static String missingCoverages(int n) =>
      '${plural(n, 'cobertura', 'coberturas')} por associar';
  static String missingItems(int n) =>
      '${plural(n, 'item', 'itens')} por aceitar no pedido';
  static String reviewReadFields(int n) =>
      n == 1 ? 'Rever o campo lido' : 'Rever os $n campos lidos';
  static String reviewCoverages(int n) =>
      n == 1 ? 'Rever a cobertura lida' : 'Rever as $n coberturas lidas';

  /// Razão do pé: campos lidos e coberturas lidas por confirmar (a parte a 0
  /// fica de fora).
  static String confirmToExport(int fields, [int coverages = 0]) {
    final parts = <String>[
      if (fields > 0) fields == 1 ? 'o campo lido' : 'os $fields campos lidos',
      if (coverages > 0)
        coverages == 1 ? 'a cobertura lida' : 'as $coverages coberturas lidas',
    ];
    return 'Confirme ${parts.join(' e ')} para poder exportar.';
  }

  static const String exportAfter = 'Exportar fica disponível depois.';
  static const String exportPdf = 'Exportar PDF';
  static const String exportXlsx = 'Exportar Excel';
  static const String generatingPdf = 'A gerar PDF…';
  static const String generatingXlsx = 'A gerar Excel…';
  static String exportUnresolvedTitle(int n) =>
      'A ficha tem ${plural(n, 'ponto', 'pontos')} por resolver. Exportar '
      'mesmo assim?';
  static const String exportUnresolvedBody =
      'No PDF e no Excel, estes campos saem marcados «Em falta» ou «Em '
      'conflito».';
  static const String exportAnyway = 'Exportar mesmo assim';
  static const String resolveFirst = 'Resolver primeiro';
  static String exportedAt(DateTime d) =>
      'Exportado a ${AppDates.dateTime(d)}.';
  static String exportedFile(String name) =>
      '$name foi descarregado. No pedido, já pode marcar como enviado às '
      'seguradoras.';
  static const String backToRequestAction = 'Voltar ao pedido';
  static const String exportFailed =
      'Não foi possível gerar o ficheiro. Nada foi descarregado nem '
      'registado. Tente de novo.';
  static const String exportRejected =
      'A ficha mudou entretanto. Reveja os campos lidos e exporte de novo.';
  static const String exportOffline =
      'Sem ligação: exportar fica disponível quando a ligação voltar.';
  static const String documentWhole = 'Documento inteiro';
  static String pageOf(int page, int total) => 'Página $page de $total';
  static const String openFile = 'Abrir o ficheiro';
  static String valueRead(String label, String value) =>
      '$label · valor lido $value';
  static const String documentUnavailable =
      'Não foi possível mostrar o documento aqui. Abra o ficheiro para o ver.';
  static const String documentLoading = 'A preparar o documento…';
  static const String photoKind = 'foto';
  static const String pdfKind = 'PDF';

  // ---- Estados da ficha -----------------------------------------------------

  static const String formOpenError =
      'Não foi possível abrir a ficha. Tente de novo.';
  static const String noAccessTitle = 'Sem acesso';
  static const String noAccessBody =
      'Esta ficha não existe ou o cliente não partilha dados com este '
      'escritório. O que não estava guardado não fica.';
  static const String backToClients = 'Voltar a Clientes';
  static const String formReadOnlyNote =
      'Pedido enviado às seguradoras: a ficha está só em leitura. Pode '
      'exportar de novo.';

  // ---- Condições particulares (ecrã 3) --------------------------------------

  static const String policyGroup = 'Apólice atual';
  static const String noPolicy =
      'Sem condições particulares neste pedido. Preencha à mão, se houver '
      'apólice atual.';
  static String insurerRecognized(String name) =>
      'Seguradora reconhecida: $name';
  static String insurerRecognizedTail(String insurer, int rules, String type) =>
      ', no documento.${rules == 0 ? '' : ' Foram usadas ${plural(rules, 'regra', 'regras')} deste escritório para a $insurer em $type.'}';
  static const String insurerUnknown = 'Seguradora não reconhecida.';
  static const String insurerUnknownBody =
      ' A app leu só com o dicionário comum de rótulos. Para guardar regras, '
      'escolha a seguradora no campo «Seguradora».';
  static const String seeRules = 'Ver regras';
  static String foundAs(String label, int? page) =>
      'Encontrado nas condições particulares como «$label»'
      '${page == null ? '' : ' (p. $page)'}.';
  static String hadRead(String label) => 'A app tinha lido «$label».';
  static const String saveForInsurer = 'Guardar para esta seguradora';
  static String ruleSavedBody(
    String insurer,
    String type,
    String label,
    String target,
  ) => 'na $insurer, em $type, «$label» é $target.';
  static const String deleteRule = 'Apagar regra';
  static const String ruleSaveFailed =
      'Não foi possível guardar a regra. A ficha não mudou. Tente de novo.';
  static const String ruleLooksLikeValue =
      'Este texto parece um valor, não um rótulo. A regra só guarda rótulos.';
  static const String coveragesGroup = 'Coberturas';
  static String coveragesCount(
    int read,
    int unassociated, [
    int toConfirm = 0,
  ]) => [
    '$read lidas',
    if (toConfirm > 0) '$toConfirm por confirmar',
    if (unassociated > 0) '$unassociated por associar',
  ].join(' · ');
  static const String noCoverages = 'Nenhuma cobertura lida.';
  static const String addCoverage = 'Acrescentar cobertura';
  static const String colCoverage = 'Cobertura';
  static const String colCapital = 'Capital';
  static const String colFranchise = 'Franquia';
  static const String notRecognized = 'Não reconhecida';
  static const String associate = 'Associar';
  static const String ignore = 'Ignorar';
  static const String ignoreLine = 'Ignorar esta linha';
  static String associatedTo(String label, int? page) =>
      'Associado pelo mediador a «$label»'
      '${page == null ? '' : ' · p. $page'}';
  static String coverageRead(String label, int? page) =>
      'Lido como «$label»${page == null ? '' : ' · p. $page'}';
  static const String coverageAdded = 'Acrescentada pelo mediador';
  static const String coverageIgnored = 'Ignorada';
  static const String coverageFailed =
      'Não foi possível guardar a cobertura. Nada mudou. Tente de novo.';
  static String capitalLine(String v) => 'Capital $v';
  static String franchiseLine(String v) => 'Franquia $v';
  static const String unassignedGroup = 'Lido sem campo';
  static const String unassignedHelp =
      'Valores das condições particulares com um rótulo que a app não '
      'conhece. Só existem enquanto a ficha está aberta.';
  static const String associateToField = 'Associar a um campo';
  static String associatedField(String label) =>
      'Associado pelo mediador a «$label»';
  static String pageShort(int p) => 'p. $p';
  static const String chooseField = 'Escolha o campo';
  static const String chooseCoverage = 'Escolha a cobertura';

  // ---- Revisão final (ecrã 4) -----------------------------------------------

  static const String finalTitle = 'Revisão final';
  static String backToForm(String type) => 'Ficha de $type';
  static String finalSubtitle(String type, String client) =>
      'Ficha de $type · $client';
  static String finalDocs(int n) =>
      plural(n, 'documento com campos lidos', 'documentos com campos lidos');
  static const String finalSection = 'Campos lidos dos documentos';
  static String finalProgress(int c, int t) => '$c de $t confirmados';
  static String finalSentence(int toConfirm, int conflicts) {
    final parts = <String>[];
    if (toConfirm > 0) {
      parts.add(plural(toConfirm, 'campo lido', 'campos lidos'));
    }
    if (conflicts > 0) {
      parts.add(plural(conflicts, 'em conflito', 'em conflito'));
    }
    if (parts.isEmpty) return 'Todos os campos lidos estão confirmados.';
    return 'Faltam ${parts.join(' e ')}.';
  }

  static const String finalHelp1 =
      'Compare cada valor com o recorte do documento. Pode confirmar um a um '
      'ou todos de uma vez; o campo em conflito escolhe-se à parte.';
  static const String finalHelp2 =
      'A exportação em PDF e Excel só fica disponível com todos os campos '
      'lidos confirmados.';
  static const String forHand = 'Para completar à mão';
  static const String forHandSub = 'valor lido inválido';
  static String confirmedAt(DateTime d) => 'Confirmado às ${AppDates.time(d)}';
  static const String noValidationLong =
      'Sem validação automática: confira dígito a dígito.';
  static const String conflictFinal =
      'Em conflito: os documentos não dizem o mesmo. Escolha o valor certo '
      'que vê no documento.';
  static const String notInConfirmAll = 'Não entra em «Confirmar todos».';
  static const String notInConfirmAllOcr =
      'Lido por OCR numa foto: confirme um a um.';
  static const String writeNif =
      'Escreva o valor que vê no recorte. Não impede a exportação; sai «Em '
      'falta».';
  static String confirmAllRead(int n) => 'Confirmar todos os lidos ($n)';
  static String leftOut(int conflicts, int ocr) {
    final parts = <String>[];
    if (conflicts > 0) {
      parts.add(plural(conflicts, 'campo em conflito', 'campos em conflito'));
    }
    if (ocr > 0) {
      parts.add(plural(ocr, 'campo lido por OCR', 'campos lidos por OCR'));
    }
    final one = conflicts + ocr == 1;
    return '${one ? 'Fica' : 'Ficam'} de fora ${parts.join(' e ')}.';
  }

  static String confirmAllTitle(int n) =>
      'Confirmar ${plural(n, 'campo lido', 'campos lidos')}?';
  static const String confirmAllBody =
      'Confirma que comparou cada valor com o documento. Pode corrigir '
      'depois na ficha.';
  static String finalDone(int n) => n == 1
      ? 'O campo lido está confirmado.'
      : 'Os $n campos lidos estão confirmados.';
  static String bulkChanged(int n) =>
      '${plural(n, 'campo mudou', 'campos mudaram')} entretanto e '
      '${n == 1 ? 'ficou' : 'ficaram'} por confirmar. Veja-${n == 1 ? 'o' : 'os'} de novo.';
  static const String finalError =
      'Não foi possível abrir a revisão final. Tente de novo.';
  static const String bulkFailed =
      'Não foi possível confirmar. Nada mudou. Tente de novo.';
  static const String noReadFields =
      'Ainda não há campos lidos de documentos para rever.';
  static const String saveCorrection = 'Guardar';
  static const String cancelCorrection = 'Cancelar';
  static const String noCrop = 'Sem recorte para este valor.';
  static const String viewDocument = 'Ver o documento';
  static String cropCaption(String doc, int? page) =>
      page == null || page <= 1 ? doc : '$doc · página $page';

  // ---- Regras de leitura (ecrã 3, D9) ---------------------------------------

  static const String rulesTitle = 'Regras de leitura';
  static const String rulesIntro =
      'O que o escritório ensinou à app sobre as condições particulares de '
      'cada seguradora.';
  static const String rulesNote1 =
      'Cada regra diz que rótulo do documento corresponde a que campo ou '
      'cobertura da ficha, numa seguradora e num tipo de seguro. Não guarda '
      'valores nem dados de clientes.';
  static String rulesNote2(String? office) =>
      'Só os mediadores do escritório${office == null ? '' : ' $office'} veem '
      'e usam estas regras. '
      'Apagar uma regra não muda as fichas já preenchidas.';
  static const String rulesNone = 'Nenhuma';
  static String rulesCount(int n) => plural(n, 'regra', 'regras');
  static const String rulesEmptyTitle = 'Ainda não há regras';
  static const String rulesEmptyBody =
      'Quando corrigir um valor ou associar uma cobertura lida das condições '
      'particulares de uma seguradora conhecida, pode carregar em «Guardar '
      'para esta seguradora». A regra aparece aqui.';
  static const String rulesError =
      'Não foi possível abrir as regras. Tente de novo.';
  static String deleteRuleTitle() => 'Apagar esta regra?';
  static String deleteRuleBody(String label, String target) =>
      'A app deixa de ler «$label» como $target nas próximas fichas. As '
      'fichas já preenchidas não mudam.';
  static const String deleteConfirm = 'Apagar';
  static const String deleteFailed =
      'Não foi possível apagar a regra. Nada mudou. Tente de novo.';
  static String createdBy(String? name, DateTime? at) =>
      [?name, if (at != null) AppDates.date(at)].join(' · ');
  static const String backToClientsLabel = 'Clientes';

  // ---- Falhas ---------------------------------------------------------------

  static String failure(ReviewFailure f, {required String fallback}) =>
      switch (f.kind) {
        ReviewFailureKind.network =>
          'Sem ligação. Nada mudou. Tente de novo quando a ligação voltar.',
        ReviewFailureKind.noteRequired => noReason,
        ReviewFailureKind.noteTooLong => reasonTooLong(f.limit ?? 500),
        ReviewFailureKind.valueTooLong => tooLong(f.limit ?? 500),
        ReviewFailureKind.fieldChanged => fieldChangedMsg,
        ReviewFailureKind.labelLooksLikeValue => ruleLooksLikeValue,
        ReviewFailureKind.formChanged ||
        ReviewFailureKind.unconfirmedReadFields => exportRejected,
        _ => fallback,
      };

  static String originLine(FormFieldRow f, String Function(String?) fileName) {
    switch (f.origin) {
      case FieldOrigin.documento:
        final doc = f.sourceFileId == null
            ? docTypeName(f.sourceDocType)
            : docTypeName(f.sourceDocType);
        return readFromPage(doc, f.sourcePage);
      case FieldOrigin.cliente:
        return fromClient;
      case FieldOrigin.mediador:
        return f.chosen ? chosenByMediator : editedByMediator;
      case FieldOrigin.ia:
      case null:
        return fromRequest;
    }
  }

  static String sourceMethodNote(FormFieldRow f) => switch (f.sourceMethod) {
    SourceMethod.ocrMrz => 'faixa de baixo do verso',
    SourceMethod.ocrPhoto => 'lido por OCR',
    _ => '',
  };

  static String stateLabelFor(FieldState s) => switch (s) {
    FieldState.missing => missing,
    FieldState.readToConfirm || FieldState.clientToConfirm => toConfirm,
    FieldState.confirmed => confirmed,
    _ => '',
  };

  static String missingText(MissingPoint p, String Function(String) label) =>
      switch (p.kind) {
        MissingKind.readToConfirm => missingReadToConfirm(p.count),
        MissingKind.coverageReadToConfirm => missingCoverageRead(p.count),
        MissingKind.conflict => missingConflict(label(p.fieldKey ?? '')),
        MissingKind.invalidCandidate => missingInvalidCandidate(
          label(p.fieldKey ?? ''),
        ),
        MissingKind.invalidValue => missingInvalid(label(p.fieldKey ?? '')),
        MissingKind.missing => missingEmpty(label(p.fieldKey ?? '')),
        MissingKind.clientToConfirm => missingClient(label(p.fieldKey ?? '')),
        MissingKind.coverageUnassociated => missingCoverages(p.count),
        MissingKind.itemNotAccepted => missingItems(p.count),
      };

  // ---- Telefone do mediador (D6) e seguradora (D5) ---------------------------

  static const String accountGroup = 'A sua conta e o escritório';
  static const String phoneSupport =
      'Mostrado ao cliente quando a app retira um ficheiro, para o caso de '
      'achar que está certo.';
  static const String phoneUnset = 'Por preencher';
  static const String phoneChange = 'Alterar';
  static const String phoneAdd = 'Acrescentar';
  static const String rulesSupport =
      'O que o escritório ensinou à app sobre as condições particulares.';
  static const String rulesView = 'Ver';
  static const String phoneAction = 'O meu telefone';
  static const String phoneTitle = 'O meu telefone';
  static const String phoneBody =
      'Os seus clientes veem este número quando precisarem de falar consigo '
      '(por exemplo, se um ficheiro for retirado). É opcional; vazio apaga-o.';
  static const String phoneLabel = 'Telefone (opcional)';
  static const String phoneInvalid =
      'O telefone não é válido. Escreva-o como 912345678 ou +351912345678.';
  static const String phoneSave = 'Guardar';
  static const String phoneSaved = 'Telefone guardado.';
  static const String phoneFailed =
      'Não foi possível guardar o telefone. Nada mudou. Tente de novo.';

  /// Formato canónico do contrato: '+351912345678' ou '912345678'.
  static bool phoneIsValid(String raw) {
    final t = raw.replaceAll(RegExp(r'\s'), '');
    return t.isEmpty || RegExp(r'^\+?[0-9]{9,15}$').hasMatch(t);
  }

  static const String insurerChoose = 'Escolher seguradora';
  static const String insurerOther = 'Outra';
  static const String insurerBackToList = 'Escolher da lista';
}
