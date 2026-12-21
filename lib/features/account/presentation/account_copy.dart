/// Texto do apagamento da conta (007a), igual ao `03-design.md` e aos
/// renders. As frases marcadas [parecer] mudam com o parecer jurídico (a
/// versão do texto sobe e fica registada com o pedido).
abstract final class AccountCopy {
  // ---- Entrada em "A sua conta" ----------------------------------------------
  static const entryLabel = 'Apagamento';
  static const entryBody =
      'Pode apagar a conta e os seus dados quando quiser. Tem 7 dias para '
      'desistir.';
  static const deleteAccount = 'Apagar a conta';

  // ---- Página "Apagar a conta" -----------------------------------------------
  static const backToSharing = 'Com quem partilho';
  static const title = 'Apagar a conta';
  static const intro =
      'Leia o que acontece antes de confirmar. Durante 7 dias pode desistir.';
  static const offlineBar =
      'Pode ler esta página; apagar a conta fica disponível quando a ligação '
      'voltar.';
  static const offlineReason = 'Precisa de ligação para apagar a conta.';
  static const loadError =
      'Não foi possível contar os seus dados. Nada mudou na sua conta. Tente '
      'de novo.';
  static const tryAgain = 'Tentar de novo';

  static const whenTitle = 'Quando';
  static const whenOnRequest = 'Ao pedir';
  static const whenOnRequestText =
      'Os escritórios deixam de ver os seus dados. A conta fica parada: só vê '
      'a data do apagamento e pode desistir.';
  static const whenOnRequestInsurances =
      ' Os avisos de renovação dos seus seguros param.';
  static const whenDuring = 'Durante 7 dias';
  static const whenDuringText =
      'Pode desistir aqui ou no link que lhe enviamos por email.';
  static const whenEnd = 'Ao fim';
  static const whenEndBefore = 'A ';
  static const whenEndAfter =
      ', os seus dados e documentos são apagados. Recebe um último email.';
  static const whenEndNoDate =
      'Os seus dados e documentos são apagados. Recebe um último email.';

  static const whoTitle = 'Quem deixa de ver';
  static const whoRegister = 'logo ao pedir';
  static String whoOffices(int n) => n == 1
      ? 'O escritório com acesso aos seus dados e documentos.'
      : 'Os $n escritórios com acesso aos seus dados e documentos.';
  static const whoOfficesDetail =
      'Veem só que o acesso foi retirado, como quando o retira. Não lhes '
      'dizemos porquê.';
  static const whoNoOffices = 'Nenhum escritório tem acesso aos seus dados.';
  static const whoPublic = 'Os escritórios que veem o seu pedido público.';
  static const whoPublicDetail =
      'O pedido é cancelado e as ofertas que recebeu são apagadas.';
  static const whoDevices = 'Outros aparelhos onde tenha entrado na conta.';
  static const whoDevicesDetail =
      'A sessão termina neles. Neste continua, para poder desistir.';

  /// [parecer]
  static const whoDownloaded =
      'O que um escritório já descarregou ou exportou fica com ele. Pode '
      'pedir-lhe diretamente que o apague.';

  static const erasedTitle = 'O que é apagado';
  static const erasedFiles = 'Documentos e ficheiros';
  static String erasedFilesValue(int n) =>
      n == 1 ? '1 ficheiro' : '$n ficheiros';
  static const erasedRequests = 'Pedidos a escritórios';
  static String erasedRequestsValue(int n) =>
      '${n == 1 ? '1 pedido' : '$n pedidos'}, com respostas, '
      'mensagens e notificações';
  static const erasedPublic = 'Pedido público';
  static String erasedPublicValue(int n) =>
      '${n == 1 ? '1 pedido' : '$n pedidos'}, com o resumo e as '
      'ofertas';
  static const erasedInsurances = 'Seguros registados';
  static String erasedInsurancesValue(int n) =>
      '${n == 1 ? '1 seguro' : '$n seguros'}, com as datas de renovação, '
      'os prémios e as notas';
  static const erasedAccount = 'Conta';
  static const erasedAccountPassword =
      'Nome, email e palavra-passe. O email fica livre para criar uma conta '
      'nova.';
  static const erasedAccountNoPassword = 'Nome, email e o registo de entrada.';
  static const erasedNothing = 'Não há nada guardado além da conta.';

  static const keptTitle = 'O que fica conservado e porquê';

  /// [parecer]
  static const keptRegister = 'durante 5 anos';
  static const keptIntro =
      'Sem o seu nome, email nem documentos: só identificadores, datas e '
      'versões de textos.';
  static const keptConsent = 'Registo das autorizações';
  static const keptConsentValue =
      'Quando deu, recusou ou retirou acesso a cada escritório, e a versão do '
      'texto que aceitou.';
  static const keptConsentWhy =
      'Porquê: para provar que cada partilha foi autorizada por si.';
  static const keptActions = 'Registo das ações nos pedidos';
  static const keptActionsValue =
      'Que ação foi feita e quando (criado, enviado, cancelado), sem o '
      'conteúdo.';
  static const keptActionsWhy =
      'Porquê: para a segurança da plataforma e para responder a uma '
      'reclamação.';
  static const keptBackups = 'Cópias de segurança';

  /// [parecer] prazo a confirmar (decisão 6 do gate 2).
  static const keptBackupsValue =
      'Os seus dados saem das cópias quando estas são substituídas, até '
      '7 dias depois do apagamento.';
  static const keptBackupsWhy =
      'Porquê: as cópias protegem contra falhas e não se alteram uma a uma.';
  static String version(String v) =>
      'Texto das consequências $v (rascunho até ao parecer)';

  // ---- Folha de confirmação --------------------------------------------------
  static const identifyTitle = 'Confirmar que é você';
  static String identifyBody(String email) =>
      'Por segurança, antes de apagar confirmamos que é você. Enviamos um '
      'link para $email; abra-o neste aparelho e volta a esta página para '
      'confirmar.';
  static const keepAccount = 'Manter a conta';
  static const confirmByEmail = 'Confirmar por email';
  static const sendingLink = 'A enviar…';
  static String linkSent(String email) => 'Enviámos um link para $email.';
  static const linkSentDetail =
      'Abra-o neste aparelho na próxima hora. O link traz de volta a esta '
      'página, para escrever APAGAR.';
  static const linkNotArrived = 'Não chegou? Veja no spam ou peça outro.';
  static const sendAgain = 'Enviar outra vez';
  static String resendIn(int s) => 'Pode pedir outro daqui a $s s';
  static const linkNetworkError =
      'Não foi possível enviar o link. Verifique a ligação e tente de novo.';
  static const linkFailed =
      'Não foi possível enviar o link. Nada mudou na sua conta. Tente de '
      'novo.';
  static const expired = 'Passaram mais de 10 minutos desde que confirmou.';
  static const expiredDetail =
      'Por segurança, confirme outra vez por email. Nada foi apagado.';

  static const confirmTitle = 'Confirmar o apagamento';
  static const confirmedAtBefore = 'Confirmou que é você às ';
  static const confirmedAtMiddle = '. Pode apagar até às ';
  static const fieldLabel = 'Para confirmar, escreva APAGAR';
  static const fieldError = 'Escreva APAGAR para confirmar.';
  static const requesting = 'A pedir…';
  static const requestError =
      'Não foi possível pedir o apagamento. Nada mudou. Pode tentar de novo: '
      'o pedido não fica repetido.';
  static const footBefore =
      'Ao confirmar, os escritórios deixam de ver os seus dados de imediato. '
      'A conta é apagada a ';
  static String buttonHint(String date) =>
      'Apaga a conta a $date. Os escritórios deixam de ver os seus dados de '
      'imediato.';

  // ---- Carência --------------------------------------------------------------
  static const graceTab = 'Os meus dados';
  static String graceTitle(String date) =>
      'A sua conta vai ser apagada a $date';
  static String graceRecord(String requested, String scheduled) =>
      'Pedido a $requested · apagamento a $scheduled';
  static const arrivedRequested = 'Apagamento pedido.';
  static const arrivedRequestedDetail =
      'Os escritórios já não veem os seus dados. Vai receber um email com um '
      'link para cancelar.';
  static const arrivedAlready = 'O apagamento já tinha sido pedido.';
  static const emailFailed =
      'Não conseguimos enviar o email com o link para cancelar.';
  static String emailFailedDetail(String date) =>
      'O apagamento continua marcado para $date. Pode cancelar aqui até lá.';
  static const cancelDeletion = 'Cancelar o apagamento';
  static const cancelling = 'A cancelar…';
  static const cancelHint =
      'A conta volta ao normal. Os escritórios não voltam a ter acesso: se '
      'quiser partilhar de novo, aceite o próximo pedido de cada um.';
  static const cancelError =
      'Não foi possível cancelar. A conta continua marcada para apagar. Tente '
      'de novo.';
  static const cancelOffline = 'Precisa de ligação para cancelar o apagamento.';
  static const graceOfflineBar =
      'Sem ligação à internet. Pode ler esta página; cancelar o apagamento '
      'fica disponível quando a ligação voltar.';
  static const graceLoadError =
      'Não foi possível ler o estado do apagamento. Tente de novo.';
  static const doneTitle = 'O que já aconteceu';
  static String doneOffices(int n) => n == 1
      ? 'O escritório com acesso deixou de ver os seus dados.'
      : 'Os $n escritórios com acesso deixaram de ver os seus dados.';

  /// Só o que já aconteceu (BUG-4 da QA): as ofertas saem no fim, em
  /// [nextOffers].
  static const donePublic = 'O seu pedido público foi cancelado.';
  static const doneSessions = 'As sessões noutros aparelhos terminaram.';
  static const nextTitle = 'O que acontece a seguir';
  static String nextErased(int files, int requests) {
    final parts = <String>[
      if (files > 0) files == 1 ? 'O seu ficheiro' : 'Os seus $files ficheiros',
      if (requests > 0) requests == 1 ? 'o pedido' : 'os $requests pedidos',
    ];
    if (parts.isEmpty) return 'A conta é apagada.';
    var lead = parts.join(', ');
    lead = lead[0].toUpperCase() + lead.substring(1);
    return '$lead e a conta são apagados.';
  }

  static const nextOffers =
      'As ofertas que recebeu no pedido público são apagadas com a conta.';
  static const nextEmail =
      'Recebe um último email a confirmar. Depois, o seu email não fica '
      'guardado.';
  static const nextKept =
      'Fica conservado, sem o seu nome, o registo das autorizações e das '
      'ações, durante 5 anos.';
  static const graceNote =
      'Enquanto espera, a conta está parada: os pedidos e os documentos já '
      'não abrem.';

  // ---- Depois de cancelar (na app) -------------------------------------------
  static const cancelledNotice = 'Apagamento cancelado. A sua conta continua.';
  static const cancelledDetail =
      'Os escritórios não voltaram a ter acesso. Se quiser partilhar de novo, '
      'aceite o próximo pedido de cada um.';

  // ---- Sem sessão ------------------------------------------------------------
  static const linkCancelledTitle = 'Apagamento cancelado';
  static const linkCancelledBody = 'A sua conta continua. Nada foi apagado.';
  static const linkCancelledDetail =
      'Os escritórios não voltaram a ter acesso aos seus dados. Se quiser '
      'partilhar de novo, aceite o próximo pedido de cada um.';
  static const linkInvalidTitle = 'Este link já não é válido';

  /// Serve aos dois casos sem dizer qual (link usado ou caducado, e conta
  /// já apagada).
  static const linkInvalidBody =
      'Se a conta ainda existir, entre para ver o estado do apagamento. '
      'Enquanto estiver marcado, pode cancelá-lo lá.';
  static const cancelLinkNetworkError =
      'Não foi possível ligar. Verifique a ligação e tente de novo.';
  static const linkOfflineBar =
      'Sem ligação à internet. Este link precisa de ligação para cancelar o '
      'apagamento.';
  static const signIn = 'Entrar';
  static const deletedTitle = 'Conta apagada';
  static const deletedBefore = 'Os seus dados e documentos foram apagados a ';
  static const deletedAfter = ', como pediu. Esta sessão terminou.';
  static const deletedComeBack =
      'Se quiser voltar, pode criar uma conta nova com o mesmo email. Começa '
      'vazia.';
  static const createAccount = 'Criar conta';
}
