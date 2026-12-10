import '../../../core/format/dates.dart';
import '../../requests/application/file_preparation.dart';
import '../../requests/domain/request_models.dart';
import '../../requests/domain/response_models.dart';

const _nb = '\u00A0';

/// Copy do cliente na 003 (03-design.md): Os meus pedidos com progresso e
/// Responder ao pedido. PT-PT formal e neutro.
abstract final class RespondCopy {
  // ---- Os meus pedidos ------------------------------------------------------
  static const myRequestsIntro =
      'Os pedidos dos escritórios com quem partilha os seus dados, e os que '
      'lhes fez.';
  static String waitingTitle(int n) => n == 1
      ? 'Tem 1 pedido à espera da sua resposta.'
      : 'Tem $n pedidos à espera da sua resposta.';
  static const waitingDetail =
      'As respostas guardam-se sozinhas; só seguem para o escritório quando '
      'carregar em «Enviar ao escritório».';
  static const groupToAnswer = 'Por responder';
  static const groupSent = 'Enviados ao escritório';
  static const groupWithdrawn = 'Com o acesso retirado';
  static const sharingDossier = 'Os documentos que enviar ficam no seu dossiê.';
  static const respond = 'Responder';
  static const keepGoing = 'Continuar';
  static const viewRequest = 'Ver o pedido';
  static String answeredOf(int done, int total) =>
      '$done de $total itens respondidos';
  static String notAnswered(int total) =>
      'Ainda não respondeu · $total ${total == 1 ? 'item' : 'itens'}';
  static String requestedOn(DateTime d) => 'Pedido a ${AppDates.date(d)}';
  static String sentOn(DateTime d) => 'Enviado a ${AppDates.dateTime(d)}';

  // ---- Cabeça ---------------------------------------------------------------
  static String fromOffice(String office) => 'Pedido do escritório $office';

  /// Pedido feito pela cliente (005a): a cabeça diz a quem foi.
  static String toOffice(String office) => 'Pedido ao escritório $office';
  static const byYou = 'Pedido por si';
  static String madeTitle(String office) =>
      'Pedido feito ao escritório $office.';
  static const madeDetail =
      'O escritório foi avisado. Agora responda à lista abaixo e envie-a '
      'quando estiver completa.';
  static const yourNote = 'A sua nota';
  static String mediatorLine(String? author) => author ?? 'Escritório';
  static String messageFrom(String? author) =>
      author == null ? 'Mensagem do escritório' : 'Mensagem de $author';
  static const backToRequests = 'Os meus pedidos';

  // ---- Secção "O que lhe pedem" ----------------------------------------------
  static const asked = 'O que lhe pedem';
  static const stages = 'Etapas';
  static String missing(int missing, int total) {
    if (missing <= 0) {
      return 'Tem tudo respondido. Reveja e envie ao escritório.';
    }
    if (missing == total) {
      return total == 1 ? 'Falta o único item.' : 'Faltam os $total itens.';
    }
    if (missing == 1) return 'Falta 1 de $total itens.';
    return 'Faltam $missing de $total itens.';
  }

  static const autosave =
      'As respostas guardam-se sozinhas: pode sair e continuar mais tarde.';
  static String whoSees(String office) =>
      'Só o escritório $office vê o que enviar, e só depois de carregar em '
      '«Enviar ao escritório». Os ficheiros ficam no seu dossiê e pode '
      'apagá-los quando quiser.';
  static const sharingLink = 'Com quem partilho';
  static const limits =
      'PDF, JPG, PNG ou HEIC, até 5 ficheiros por item. As fotos são '
      'reduzidas antes de sair do aparelho; um PDF pode ter até 10 MB.';
  static const documents = 'Documentos';
  static const dataGroup = 'Dados a preencher';

  // ---- Itens ----------------------------------------------------------------
  static const natureDocument = 'Documento';
  static const natureData = 'Dado';
  static const toAnswer = 'Por responder';
  static const answered = 'Respondido';
  static const covered = 'Coberto pelas condições particulares';
  static const removedByClient = 'Removido pelo cliente';
  static const sent = 'Enviado';
  static String files(int n) => n == 1 ? '1 ficheiro' : '$n ficheiros';
  static String loadingFiles(int n) =>
      n == 1 ? 'A enviar 1 ficheiro' : 'A enviar $n ficheiros';

  static const conditionsTitle = 'Condições particulares da apólice atual';
  static String conditionsNature(int documents) =>
      'Documento · Opcional · em vez d${documents == 1 ? 'o' : 'os'} '
      '$documents ${documents == 1 ? 'documento' : 'documentos'}';
  static String conditionsHelp(int documents) =>
      'Se tiver as condições particulares da apólice atual, pode enviá-las em '
      'vez ${documents == 1 ? 'do documento' : 'dos $documents documentos'} '
      'abaixo. Os dados continuam a ser pedidos.';
  static String conditionsCovering(int documents) =>
      '${documents == 1 ? 'O documento abaixo fica coberto' : 'Os $documents documentos abaixo ficam cobertos'} '
      'pelas condições particulares. Se remover este ficheiro, '
      '${documents == 1 ? 'volta' : 'voltam'} a ser '
      '${documents == 1 ? 'pedido' : 'pedidos'}.';

  // ---- Ficheiros ------------------------------------------------------------
  static const takePhoto = 'Tirar foto';
  static const chooseFile = 'Escolher ficheiro';
  static const dropHere = 'Arraste o ficheiro para aqui, ou';
  static const dropRelease = 'Largue o ficheiro para o carregar';
  static const alsoDrag = 'também pode arrastar para aqui';
  static String slots(int n, int max) => '$n de $max';
  static String maxReached(int max) =>
      'Máximo de $max ficheiros por item. Para acrescentar outro, remova um.';
  static const replace = 'Substituir';
  static const remove = 'Remover';
  static const cancel = 'Cancelar';
  static const retry = 'Tentar de novo';
  static const delete = 'Apagar';
  static const preparing = 'A preparar…';
  static String uploading(int percent) => 'A enviar · $percent%';
  static const loaded = 'Carregado';
  static const fromDossier = 'do seu dossiê';
  static const failedNetwork = 'Não foi carregado: a ligação falhou.';
  static const failedOffline = 'Não foi carregado: sem ligação.';
  static const failedServer = 'Não foi carregado. Tente de novo.';
  static const storageRejected =
      'Não foi possível guardar o ficheiro agora. Tente mais tarde; as '
      'outras respostas estão guardadas.';
  static String removedAnnounce(String name) => '$name removido';
  static String itemsCount(int n) => n == 1 ? '1 item' : '$n itens';
  static const keepFailed =
      'Não foi possível guardar a sua escolha. Tente de novo.';
  static const removeFailed = 'Não foi possível remover. Tente de novo.';
  static const addFailed =
      'Não foi possível usar este documento. Tente de novo.';
  static String semanticsUploading(String name, int percent) =>
      'A enviar $name, $percent%';

  static String fileType(String? mime, String? name) {
    if (mime == FileMime.pdf) return 'PDF';
    if (mime == FileMime.png) return 'PNG';
    if (mime == FileMime.jpeg) return 'JPG';
    final dot = (name ?? '').lastIndexOf('.');
    return dot < 0 ? 'Ficheiro' : name!.substring(dot + 1).toUpperCase();
  }

  /// Erro antes do envio (2.1, 2.2, 2.6, 2.7, 2.8) com o nome do ficheiro.
  static String rejection(FileRejection r, String name, int maxFiles) =>
      switch (r) {
        FileRejection.unsupportedFormat =>
          '$name: formato não suportado. Use PDF, JPG, PNG ou HEIC.',
        FileRejection.tooManyFiles =>
          '$name: máximo de $maxFiles ficheiros por item.',
        FileRejection.inputTooLarge =>
          '$name: ficheiro demasiado grande (máximo 25 MB). Tire a foto de '
              'novo com menos resolução.',
        FileRejection.pdfTooLarge =>
          '$name: o PDF tem mais de 10 MB. Digitalize em menor qualidade ou '
              'envie fotos das páginas.',
        FileRejection.unreadableImage =>
          '$name: não foi possível ler esta foto. Tire-a de novo ou guarde-a '
              'como JPG.',
        FileRejection.offline =>
          '$name: sem ligação. Tente de novo quando a ligação voltar.',
        // 004a (2.16); a tarefa 6 dá-lhes o desenho "Não carregado".
        FileRejection.legacyWord =>
          '$name: os ficheiros .doc antigos não se abrem aqui. Guarde como '
              'PDF ou .docx e volte a carregar.',
        FileRejection.wordWithoutImages =>
          '$name: este documento Word não tem imagens. Guarde como PDF e '
              'carregue de novo.',
      };

  /// Falha de um ficheiro já a caminho do servidor.
  static String failure(ResponseFailureKind? k, {required bool online}) =>
      switch (k) {
        ResponseFailureKind.network => online ? failedNetwork : failedOffline,
        ResponseFailureKind.invalidFileType =>
          'Não foi carregado: formato não suportado. Use PDF, JPG, PNG ou '
              'HEIC.',
        ResponseFailureKind.fileTooLarge =>
          'Não foi carregado: o ficheiro tem mais de 10 MB.',
        ResponseFailureKind.tooManyFiles =>
          'Não foi carregado: máximo de 5 ficheiros por item.',
        ResponseFailureKind.requestQuotaExceeded ||
        ResponseFailureKind.clientQuotaExceeded ||
        ResponseFailureKind.storageRejected => storageRejected,
        ResponseFailureKind.policyConditionsNotAllowed =>
          'Não foi carregado: este pedido não aceita condições particulares.',
        _ => failedServer,
      };

  static const cameraDenied = 'O navegador não deixou usar a câmara.';
  static const cameraDeniedDetail =
      'Pode escolher fotos já tiradas em «Escolher ficheiro», ou permitir a '
      'câmara nas definições do navegador e tentar de novo.';

  // ---- Sugestão do arquivo --------------------------------------------------
  static const suggestionTitle = 'Já tem este documento no seu dossiê.';
  static String suggestionDetail(ArchiveSuggestion s) {
    final when = s.sourceSentAt != null
        ? 'enviado a ${AppDates.date(s.sourceSentAt!)}'
              '${s.sourceTypeName == null ? '' : ' no pedido de ${s.sourceTypeName}'}'
        : 'carregado a ${AppDates.date(s.uploadedAt)}';
    return '${s.originalName}, $when. Confirme que continua válido antes de o '
        'usar.';
  }

  static const useSuggestion = 'Usar este documento';
  static const uploadAnother = 'Carregar outro';

  // ---- Dado -----------------------------------------------------------------
  static const saving = 'A guardar…';
  static String savedAt(DateTime d) => 'Guardado às ${AppDates.time(d)}';
  static const waitingConnection =
      'Por guardar: guarda-se quando a ligação voltar.';
  static const dataNotSaved =
      'Não guardado: a ligação falhou. O que escreveu continua no campo.';
  static const notSaved = 'Não guardado';
  static const wishesNotSaved =
      'Não guardado: a ligação falhou. As suas escolhas e o texto continuam '
      'aqui.';
  static const wishesWaiting =
      'Por guardar: guarda-se quando a ligação voltar.';
  static String reasonNotSaved(String item) =>
      'Não guardado: $item. Tente de novo no item.';
  static const tooLong = 'Encurte para 1000 caracteres.';
  static String counter(int n) => '$n / 1000';

  // ---- Progresso e envio ----------------------------------------------------
  static const send = 'Enviar ao escritório';
  static String answeredSummary(int done, int total) =>
      '$done de $total respondidos';
  static const yourProgress = 'O seu progresso';
  static const itemsAnswered = 'itens respondidos';
  static const missingHeader = 'Falta responder';
  static String andMore(int n) => 'e mais$_nb$n';
  static const beforeSending =
      'Antes de enviar, confirma numa janela o que vai seguir. Depois de '
      'enviar, já não pode alterar as respostas.';
  static String confirmAfterData(DateTime until) =>
      'O escritório confirma o prémio depois de ver os seus dados, até '
      '${AppDates.date(until)}.';
  static String reasonMissing(int n) =>
      n == 1 ? 'Falta 1${_nb}item.' : 'Faltam $n${_nb}itens.';
  static const reasonOffline =
      'Sem ligação. Pode enviar quando a ligação voltar.';
  static const offlineReason =
      'Sem ligação. Pode carregar ficheiros quando a ligação voltar.';
  static String reasonUploading(int n) => 'A enviar ${files(n)}…';
  static const reasonSaving = 'Espere que as respostas acabem de guardar.';

  static String confirmTitle(String office) => 'Enviar ao escritório $office?';
  static String confirmSummary(String type, int docs, int files, int data) =>
      'Vai enviar o pedido de $type: '
      '${docs == 1 ? '1${_nb}documento' : '$docs${_nb}documentos'} '
      '(${files == 1 ? '1${_nb}ficheiro' : '$files${_nb}ficheiros'}) e '
      '${data == 1 ? '1${_nb}dado' : '$data${_nb}dados'}.';
  static String confirmSummaryShort(int docs, int files, int data) =>
      'Vai enviar ${docs == 1 ? '1${_nb}documento' : '$docs${_nb}documentos'} '
      '(${files == 1 ? '1${_nb}ficheiro' : '$files${_nb}ficheiros'}) e '
      '${data == 1 ? '1${_nb}dado' : '$data${_nb}dados'}.';
  static const confirmFinal =
      'Depois de enviar, já não pode alterar as respostas.';
  static const confirmBody =
      'Depois de enviar, o escritório é avisado e passa a ver o que enviou. Já '
      'não pode alterar as respostas.';
  static const confirmSend = 'Enviar';
  static const confirmSending = 'A enviar…';
  static const review = 'Rever antes';

  static const leaveTitle = 'Sair e cancelar o envio dos ficheiros?';
  static const leaveBody =
      'Ainda há ficheiros a carregar. Se sair agora, o envio é cancelado e '
      'tem de os escolher de novo.';
  static const leaveConfirm = 'Sair';
  static const leaveStay = 'Ficar';

  static const submitFailed =
      'Não foi possível enviar. Nada mudou e as respostas estão guardadas.';
  static String submitMissing(String item) => 'Falta responder a $item.';
  static const goToItem = 'Ir para o item';
  static const conditionsLower = 'as condições particulares';

  // ---- Enviado --------------------------------------------------------------
  static String sentTitle(String office, DateTime at) =>
      'Enviado ao escritório $office a ${AppDates.dateTime(at)}.';
  static const sentDetail =
      'O escritório foi avisado e já pode ver o que enviou. Não precisa de '
      'enviar nada por mensagem.';
  static String alreadySent(DateTime? at) => at == null
      ? 'Este pedido já foi enviado. Está a ver o que foi enviado.'
      : 'Este pedido já foi enviado a ${AppDates.dateTime(at)}. Está a ver o '
            'que foi enviado.';
  static const whatYouSent = 'O que enviou';
  static String counts(int docs, int data) =>
      '${docs == 1 ? '1 documento' : '$docs documentos'} · '
      '${data == 1 ? '1 dado' : '$data dados'}';

  // ---- Apagar do dossiê -----------------------------------------------------
  static const deleteTitle = 'Apagar este documento do seu dossiê?';
  static String deleteWhat(String name, DateTime at) =>
      '$name, carregado a ${AppDates.date(at)}.';
  static const usedIn = 'Está usado em';
  static String usageLine(FileUsage u) => '${u.typeName}, ${u.officeName}';
  static String usageWhen(FileUsage u) => u.documentsSentAt == null
      ? 'Por enviar'
      : 'Enviado a ${AppDates.date(u.documentsSentAt!)}';
  static const usageFailed = 'Não foi possível ver onde está usado.';
  static const deleteWarning =
      'O ficheiro é apagado de vez. Nos pedidos já enviados, o escritório '
      'passa a ver «Removido pelo cliente».';
  static const deleteConfirm = 'Apagar documento';
  static const deleteFailed =
      'Não foi possível apagar. O documento continua no seu dossiê. Tente de '
      'novo.';

  // ---- Acesso retirado ------------------------------------------------------
  static String withdrawnTitle(String office) =>
      'O escritório $office já não vê este pedido nem os seus dados.';
  static const withdrawnDetail =
      'As respostas ficam guardadas no seu dossiê. Se voltar a dar acesso, o '
      'pedido continua onde estava.';
  static String withdrawnOn(DateTime d) => 'Retirado a ${AppDates.dateTime(d)}';
  static String notSentTitle(String office) =>
      'O pedido não foi enviado: o escritório $office já não tem acesso aos '
      'seus dados.';
  static const notSentDetail =
      'As respostas ficam guardadas no seu dossiê. Se voltar a dar acesso ao '
      'escritório, pode enviar o pedido.';
  static const refusedTitle = 'Este escritório não pode aceitar este pedido';
  static const refusedDetail =
      'Não há nada para responder. O acesso aos seus dados mantém-se até o '
      'retirar, e pode escolher outra oferta ou pedir a outro escritório.';
  static const seeSharing = 'Ver com quem partilho';

  // ---- Estados --------------------------------------------------------------
  static const offlineBar =
      'Sem ligação à internet. Pode continuar a escrever; carregar ficheiros e '
      'enviar ficam disponíveis quando a ligação voltar.';
  static const loadFailed = 'Não foi possível abrir este pedido.';
  static const loadRetry = 'Tentar de novo';

  static String itemSemantics(String label, String nature, String state) =>
      '$label, ${nature.toLowerCase()}, ${state.toLowerCase()}';

  static String stageLine(RequestStage s) =>
      'Etapa ${s.number} de 4: ${stageName(s)}';
  static String stageName(RequestStage s) => switch (s) {
    RequestStage.created => 'Pedido criado',
    RequestStage.documentsSent => 'Documentos enviados',
    RequestStage.inReview => 'Em análise pelo mediador',
    RequestStage.sentToInsurers => 'Enviado às seguradoras',
  };
}
