import 'package:material_ui/material_ui.dart';

import '../../extraction/extraction.dart';
import '../../requests/application/file_preparation.dart';
import '../../requests/application/upload_verification.dart';
import '../../requests/domain/reopen_models.dart';

/// Copy da verificação no envio do cliente (03-design.md, secção 7) e do
/// novo envio. PT-PT, formal e neutro; o género dos botões segue o ficheiro.
abstract final class VerifyCopy {
  // ---- Passos ---------------------------------------------------------------
  static const queued = 'Na fila para verificar';
  static const verifying = 'A verificar…';
  static const verified = 'Verificado';
  static const doubtWaiting = 'Carregado · à espera da sua escolha';
  static const withWarning = 'Com aviso';
  static const withdrawn = 'Retirado';
  static const notLoaded = 'Não carregado';
  static String wordConverted(int n) =>
      'Convertido de Word: ${n == 1 ? '1 imagem' : '$n imagens'}';
  static String wordImage(int index, String? size, {CcSide? side}) =>
      'Imagem ${index + 1}${side == null ? '' : ' · ${ccSide(side)}'}'
      '${size == null ? '' : ' · $size'}';
  static String ccSide(CcSide s) => switch (s) {
    CcSide.front => 'frente',
    CcSide.back => 'verso',
    CcSide.both => 'frente e verso',
  };
  static const scannedPdf = 'PDF digitalizado: confirme que se lê bem.';

  // ---- Resumo do item -------------------------------------------------------
  static String sending(int n) =>
      n == 1 ? 'A enviar 1 ficheiro' : 'A enviar $n ficheiros';
  static String verifyingOf(int done, int total) =>
      'A verificar · $done de $total verificados';
  static const answeredWithWarning = 'com aviso';

  // ---- Dúvida ---------------------------------------------------------------
  static (IconData, String) doubtTitle(String? kind, {required bool photo}) =>
      switch (kind) {
        'escura' => (
          Icons.brightness_low,
          photo ? 'A foto parece escura.' : 'O ficheiro parece escuro.',
        ),
        'tipo_incerto' => (
          Icons.help_outline,
          'Não temos a certeza de que seja o documento pedido.',
        ),
        _ => (
          Icons.blur_on,
          photo ? 'A foto parece desfocada.' : 'O ficheiro parece desfocado.',
        ),
      };

  static String doubtBody(String? kind, {required bool photo}) {
    final other = photo ? 'outra foto' : 'outro ficheiro';
    final keep = photo ? 'esta' : 'este';
    return switch (kind) {
      'tipo_incerto' =>
        'Quer carregar $other? Se for o documento certo, pode manter $keep.',
      'escura' =>
        'Quer carregar $other com mais luz? Se se lê bem, pode manter $keep.',
      _ =>
        'Quer carregar ${photo ? 'uma foto melhor' : 'um ficheiro melhor'}? '
            'Se se lê bem, pode manter $keep.',
    };
  }

  static String loadOther({required bool photo}) =>
      photo ? 'Carregar outra' : 'Carregar outro';
  static String keepThis({required bool photo}) =>
      photo ? 'Manter esta' : 'Manter este';
  static String keptLine(String? kind, {required bool photo}) =>
      '${doubtTitle(kind, photo: photo).$2} '
      'Manteve ${photo ? 'esta foto' : 'este ficheiro'}.';

  // ---- Bloqueio -------------------------------------------------------------
  static const withdrawnLead =
      'Retirámos este ficheiro: não segue para o escritório.';

  static (IconData, String, String) block(WithdrawnFile w) {
    switch (w.issue) {
      case CheckIssue.corrompido:
        return (
          Icons.broken_image_outlined,
          'Este ficheiro está danificado.',
          '$withdrawnLead Carregue-o de novo ou escolha outro.',
        );
      case CheckIssue.protegido:
        return (
          Icons.lock_outline,
          'Este PDF está protegido com palavra-passe.',
          '$withdrawnLead Retire a proteção e carregue-o de novo.',
        );
      case CheckIssue.emBranco:
        return (
          Icons.insert_drive_file_outlined,
          'Este ficheiro está em branco.',
          '$withdrawnLead Carregue o documento certo.',
        );
      case CheckIssue.resolucao:
        return (
          Icons.image_not_supported_outlined,
          'A foto tem pouca resolução para se ler.',
          '$withdrawnLead Tire-a de novo, mais perto e com boa luz.',
        );
      case CheckIssue.ccForaValidade:
        return (
          Icons.event_busy,
          'O Cartão de Cidadão está fora da validade.',
          '$withdrawnLead Carregue um cartão válido, frente e verso.',
        );
      case CheckIssue.outroDocumento:
        final seen = _family(w.recognized, definite: false);
        final asked = _family(w.expected, definite: true);
        return (
          Icons.find_in_page_outlined,
          seen != null && asked != null
              ? 'Isto é $seen, não $asked.'
              : 'Este ficheiro não parece ser o documento pedido.',
          asked != null
              ? '$withdrawnLead Carregue $asked.'
              : '$withdrawnLead Carregue o documento pedido.',
        );
      case CheckIssue.docAntigo:
        return (
          Icons.insert_drive_file_outlined,
          'Os ficheiros .doc antigos não se abrem aqui.',
          'Guarde como PDF ou .docx e volte a carregar.',
        );
      case CheckIssue.docxSemImagens:
        return (
          Icons.image_not_supported_outlined,
          'Este documento Word não tem imagens.',
          'Tire uma foto do documento, ou carregue a digitalização.',
        );
      default:
        return (
          Icons.block,
          'Não foi possível usar este ficheiro.',
          '$withdrawnLead Carregue outro.',
        );
    }
  }

  static String? _family(DocFamily? f, {required bool definite}) {
    final (a, d) = switch (f) {
      DocFamily.cc => ('um Cartão de Cidadão', 'o Cartão de Cidadão'),
      DocFamily.cadernetaPredial => (
        'uma caderneta predial',
        'a caderneta predial',
      ),
      DocFamily.dua => (
        'um Documento Único Automóvel',
        'o Documento Único Automóvel',
      ),
      DocFamily.cartaConducao => (
        'uma carta de condução',
        'a carta de condução',
      ),
      DocFamily.condicoesParticulares => (
        'umas condições particulares',
        'as condições particulares',
      ),
      DocFamily.sinistralidade => (
        'uma declaração de sinistralidade',
        'a declaração de sinistralidade',
      ),
      DocFamily.domicilioFiscal => (
        'uma certidão de domicílio fiscal',
        'a certidão de domicílio fiscal',
      ),
      _ => (null, null),
    };
    return definite ? d : a;
  }

  /// Mensagem do bloqueio de um `.doc` ou `.docx` sem imagens, antes de o
  /// ficheiro subir (`FileRejection`): o mesmo desenho do bloqueio.
  static (IconData, String, String)? rejectionBlock(FileRejection r) =>
      switch (r) {
        FileRejection.legacyWord => (
          Icons.insert_drive_file_outlined,
          'Os ficheiros .doc antigos não se abrem aqui.',
          'Guarde como PDF ou .docx e volte a carregar.',
        ),
        FileRejection.wordWithoutImages => (
          Icons.image_not_supported_outlined,
          'Este documento Word não tem imagens.',
          'Tire uma foto do documento, ou carregue a digitalização.',
        ),
        _ => null,
      };

  /// Sem género e com o escritório: "Fale com Ana Martins, do escritório X."
  static String mediatorExit(String? name, String? office) {
    final who = name == null
        ? (office == null ? 'o escritório' : 'o escritório $office')
        : (office == null ? name : '$name, do escritório $office');
    return 'Acha que está correto? Fale com $who.';
  }

  // ---- Aviso do item (lado do CC) -------------------------------------------
  static (IconData, String, String, String?) itemFlag(ItemFlag f) {
    if (f.missingVerso) {
      return (
        Icons.flip,
        'Não encontrámos o verso do Cartão de Cidadão.',
        'Falta o lado com o NIF e as linhas de letras e números em baixo. '
            'Se a foto já tem os dois lados, pode manter assim.',
        'Carregar o verso',
      );
    }
    if (f.missingFront) {
      return (
        Icons.flip,
        'Não encontrámos a frente do Cartão de Cidadão.',
        'Falta o lado com a fotografia, o nome e a data de nascimento. Se a '
            'foto já tem os dois lados, pode manter assim.',
        'Carregar a frente',
      );
    }
    return (
      Icons.flip,
      'Não conseguimos confirmar os dois lados do Cartão de Cidadão.',
      'Se a foto já tem os dois lados e se lê bem, pode manter assim.',
      null,
    );
  }

  static const keepAsIs = 'Manter assim';
  static const itemFlagKept = 'Manteve assim.';

  /// Motivo curto na confirmação antes de enviar.
  static String sendReason(SendFlag f) {
    switch (f.reason) {
      case SendFlagReason.itemFlag:
        return switch (f.checkKind) {
          CheckKind.ccFaltaVerso => 'Não encontrámos o verso.',
          CheckKind.ccFaltaFrente => 'Não encontrámos a frente.',
          _ => 'Não conseguimos confirmar os dois lados.',
        };
      case SendFlagReason.notRun:
        return 'Não foi possível verificar este ficheiro.';
      case SendFlagReason.doubt:
      case SendFlagReason.kept:
        final what = switch (f.checkKind) {
          'escura' => 'a foto parece escura',
          'tipo_incerto' => 'pode não ser o documento pedido',
          _ => 'a foto parece desfocada',
        };
        final name = f.fileName;
        return name == null ? '${_cap(what)}.' : '$name: $what.';
    }
  }

  static String _cap(String s) =>
      s.isEmpty ? s : s[0].toUpperCase() + s.substring(1);

  // ---- Confirmação antes de enviar -------------------------------------------
  static const flaggedTitle =
      'Tem a certeza de que enviou todos os documentos?';
  static String flaggedBody(int n) =>
      'Há ${n == 1 ? '1 documento que pode ter problemas' : '$n documentos que podem ter problemas'}. '
      'Se enviar assim, o escritório vê estes avisos e pode pedir-lhe de novo.';
  static const reviewDocuments = 'Rever documentos';
  static const sendAnyway = 'Enviar assim';
  static const reviewOne = 'Rever';
  static const sendingNow = 'A enviar…';

  // ---- Toast ----------------------------------------------------------------
  static const toastDone = 'Documentos verificados.';
  static String toastAttention(int n) => n == 1
      ? '1 documento precisa da sua atenção.'
      : '$n documentos precisam da sua atenção.';
  static const toastSee = 'Ver';

  // ---- Razão do botão -------------------------------------------------------
  static String reasonBusy(int sending, int verifying) {
    String f(int n) => n == 1 ? '1 ficheiro' : '$n ficheiros';
    if (sending > 0 && verifying > 0) {
      return 'A enviar ${f(sending)} · a verificar ${f(verifying)}…';
    }
    if (sending > 0) return 'A enviar ${f(sending)}…';
    return 'A verificar ${f(verifying)}…';
  }

  static String reasonBlocked(String itemLabel) =>
      'O item «$itemLabel» precisa de outro ficheiro.';

  // ---- Itens pedidos de novo ------------------------------------------------
  static String reopenedTitle(String office, int n) =>
      'O escritório $office pediu de novo ${n == 1 ? '1 item' : '$n itens'}.';
  static String reopenedDetailFor(int n) =>
      'Os outros itens já foram enviados e ficam como estão. Quando tiver '
      '${n == 1 ? 'o novo' : 'os novos'}, carregue em «Enviar ao escritório».';
  static const reopenedSection = 'Pedido de novo';
  static String reopenedMissing(int missing, int total) {
    if (missing <= 0) {
      return 'Tem tudo pronto. Envie ao escritório.';
    }
    if (missing == total) {
      return total == 1 ? 'Falta o único item.' : 'Faltam os $total itens.';
    }
    return missing == 1
        ? 'Falta 1 de $total itens.'
        : 'Faltam $missing de $total itens.';
  }

  static const alreadySentSection = 'Já enviado';
  static const toSendAgain = 'Por enviar de novo';
  static String reasonFrom(String? name) =>
      name == null ? 'Motivo do escritório' : 'Motivo de $name';
  static const reopenedHelp =
      'Cada item diz porque foi pedido de novo. As respostas guardam-se '
      'sozinhas.';
  static String sentBefore(List<String> names, String date) =>
      'Enviado antes: ${names.join(', ')}, $date · é substituído quando '
      'enviar o novo.';
  static String resentSummary(int done, int total) =>
      '$done de $total enviados de novo';
  static const resentUnit = 'itens enviados de novo';
}
