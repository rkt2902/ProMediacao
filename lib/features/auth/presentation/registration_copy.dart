/// Textos de "Criar conta de cliente" (006a, 03-design.md ecrã 1).
abstract final class RegistrationCopy {
  static const title = 'Criar conta de cliente';
  static const intro =
      'O ProDossier guarda os documentos dos seus seguros e partilha-os só '
      'com os escritórios que autorizar.';

  static const howTitle = 'Como funciona um pedido público';
  static const steps = [
    'Descreve o seguro que quer, sem nome nem contactos.',
    'Escritórios de mediação da sua zona veem esse resumo e dão-lhe uma '
        'oferta.',
    'Só partilha os seus dados com o escritório que escolher.',
  ];
  static const howNote =
      'Também pode pedir a um escritório que já conhece, se lhe der acesso '
      'aos seus dados.';

  static const name = 'Nome';
  static const nameHelp =
      'Como quer ser tratado pelos escritórios a quem der acesso.';
  static const email = 'Email';
  static const verification = 'Verificação';
  static const verificationHelp =
      'Protege a plataforma contra contas criadas por programas.';

  static const nameEmpty = 'Escreva o seu nome.';
  static const nameInvalid =
      'O nome não pode ter mais de 200 caracteres nem os símbolos < e >.';
  static const verificationMissing = 'Complete a verificação.';

  static const acceptNotice = 'Ao continuar, aceita o aviso de privacidade.';
  static const readNotice = 'Ler o aviso de privacidade';
  static const closeNotice = 'Fechar';
  static const noticeLoading = 'A carregar o aviso de privacidade…';
  static const noticeError =
      'Não foi possível carregar o aviso de privacidade. Tente de novo.';
  static String noticeVersion(String version, {required bool draft}) =>
      'Versão $version${draft ? ' · rascunho' : ''}';

  static const submit = 'Continuar com o email';
  static const sending = 'A enviar…';
  static const tryAgain = 'Tentar de novo';
  static const offlineBar =
      'Sem ligação à internet. Precisa de ligação para criar conta.';
  static const offlineReason = 'Sem ligação. Tente quando voltar a ligação.';
  static const noticeNotReady = 'Pode continuar quando o aviso carregar.';

  static const verifyFailed = 'Não foi possível verificar. Tente de novo.';
  static const network =
      'Não foi possível ligar. Verifique a ligação e tente de novo.';
  static const noticeOutdated =
      'O aviso de privacidade mudou. Leia a versão nova e continue.';
  static const invalidInput = 'Confirme o nome e o email e tente de novo.';
  static const unknown = 'Não foi possível concluir. Tente de novo.';

  static const haveAccount = 'Já tem conta?';
  static const signIn = 'Entrar';

  // Resposta neutra
  static const sentBefore = 'Se este email puder ser usado, o link chega a ';
  static const sentAfter =
      ' dentro de alguns minutos. Abra-o neste dispositivo: se já tiver '
      'conta, entra nela. Veja também a pasta de spam.';
  static const sentNote =
      'O link confirma o seu email. Sem ele, não é possível publicar pedidos.';
  static const resendVerify = 'Complete a verificação para enviar outra vez.';
}
