import '../../../core/format/dates.dart';
import '../application/insurance_form_controller.dart';
import '../domain/insurance_models.dart';

/// Textos de "Os meus seguros" (008, `03-design.md`, "Copy final"). A F2
/// completa-os com os ecrãs finais.
abstract final class InsurancesCopy {
  static const title = 'Os meus seguros';
  static const intro =
      'Os seguros que já tem, para ser avisado antes de cada renovação. Só '
      'você vê esta lista.';
  static const backToRequests = 'Os meus pedidos';
  static const backToInsurances = 'Os meus seguros';

  static const emptyTitle = 'Ainda não registou nenhum seguro.';
  static const emptyBody =
      'Registe os que já tem para ser avisado antes da renovação. Basta o '
      'tipo, a seguradora e a data.';
  static const add = 'Adicionar seguro';
  static const edit = 'Editar seguro';
  static const editAction = 'Editar';
  static const deleteAction = 'Apagar';
  static const save = 'Guardar';
  static const saving = 'A guardar…';
  static const retry = 'Tentar de novo';

  static const groupSoon = 'Renovam nos próximos 60 dias';
  static const groupLater = 'Renovam mais tarde';
  static const groupToUpdate = 'Data a atualizar';

  static const readError =
      'Não foi possível abrir os seus seguros. Tente de novo.';
  static const gone = 'Este seguro já não existe.';
  static const limit =
      'Chegou ao limite de 30 seguros. Apague um para adicionar outro.';
  static const saveFailed =
      'Não foi possível guardar. O que escreveu continua aqui. Tente de novo.';
  static const offlineAdd =
      'Sem ligação. Pode adicionar seguros quando a ligação voltar.';
  static const offlineChange =
      'Sem ligação. Pode editar ou apagar quando a ligação voltar.';
  static const offlineSave =
      'Sem ligação. Pode guardar quando a ligação voltar.';
  static const datePassed =
      'Esta data já passou. Pode guardar: o seguro fica em «Data a '
      'atualizar», sem avisos, até indicar a data nova.';
  static const dateNote =
      'Data indicada por si. A app não a confirma com a seguradora.';

  // ---- Lista e detalhe (F2) ----------------------------------------------------

  static const cancel = 'Cancelar';
  static const close = 'Fechar';
  static const toUpdateHelp =
      'A data de renovação já passou. Abra o seguro e indique a data nova '
      'para voltar a receber avisos.';
  static const listNote =
      'Avisamos no sino 60 e 30 dias antes de cada renovação. As datas são '
      'indicadas por si; a app não as confirma com a seguradora.';

  /// Faixa sem ligação da lista (último estado lido).
  static String offlineBar(DateTime? syncedAt) =>
      'Sem ligação à internet. Está a ver os seus seguros '
      '${syncedAt == null ? 'como estavam' : 'como estavam às ${AppDates.time(syncedAt)}'}. '
      'Adicionar, editar e apagar ficam disponíveis quando a ligação voltar.';

  /// "Automóvel, Fidelidade. Renova em 24 dias, 9 jan 2027." (leitura de
  /// ecrã da linha).
  static String rowSpoken(ClientInsurance i) =>
      '${i.typeName}, ${i.insurerLabel}. ${renewal(i.daysLeft)}, '
      '${AppDates.date(i.renewalDate)}.';

  static const dataRenewal = 'Renovação';
  static const dataPremium = 'Prémio anual';
  static const dataNote = 'Nota';
  static const notIndicated = 'Não indicado';
  static const noNote = 'Sem nota';

  static String premium(int cents) {
    final euros = cents ~/ 100;
    final rest = (cents % 100).toString().padLeft(2, '0');
    final digits = euros.toString();
    final buf = StringBuffer();
    for (var i = 0; i < digits.length; i++) {
      if (i > 0 && (digits.length - i) % 3 == 0) buf.write('\u00A0');
      buf.write(digits[i]);
    }
    return '$buf,$rest\u00A0€';
  }

  static String registered(DateTime d) =>
      'Registado\u00A0a\u00A0${AppDates.date(d)}';
  static String changed(DateTime d) =>
      'Alterado\u00A0a\u00A0${AppDates.date(d)}';

  static const dateUpdateTitle = 'A data de renovação já passou.';
  static const dateUpdateBody =
      'Se o seguro renovou, indique a data nova para voltar a receber avisos.';
  static const updateDate = 'Atualizar a data';

  static const sameTypeTitle = 'Pedidos do mesmo tipo';
  static String sameTypeEmpty(String type) =>
      'Ainda não fez pedidos de $type pela app.';
  static const sameTypeError = 'Não foi possível ver os seus pedidos.';
  static String requestToOffice(String office) =>
      'Pedido do escritório $office';
  static String requestPublicIn(String district) =>
      'Pedido público em $district';
  static String requestedOn(DateTime d) => 'Pedido a ${AppDates.date(d)}';

  static const deleteTitle = 'Apagar este seguro?';
  static const deleteBody =
      'Deixa de receber avisos dele. Os seus pedidos não são afetados.';
  static const deleting = 'A apagar…';
  static const deleteFailed =
      'Não foi possível apagar. O seguro continua guardado. Tente de novo.';

  // ---- Formulário (F2) ---------------------------------------------------------

  static const searchInsurer = 'Procurar seguradora';
  static const insurerOtherListLabel = 'Outra (escrever o nome)';
  static const labelDate = 'Data de renovação';
  static const helperDate =
      'Está nas condições particulares ou no aviso de pagamento.';
  static const helperPremium = 'Só para si. Não aparece nos avisos.';
  static const addTitle = 'Adicionar seguro';

  static String count(int n, int max) => '$n de $max';

  static String fixErrors(int n) => n == 1
      ? 'Corrija o campo assinalado.'
      : 'Corrija os $n campos assinalados.';

  static String shortcutFromPublic(String type) =>
      'Preenchido a partir do seu pedido público de $type. Confirme a '
      'seguradora e indique a data de renovação.';
  static String shortcutFromOffice(String type) =>
      'Preenchido a partir do seu pedido de $type. Indique a seguradora e a '
      'data de renovação.';

  // ---- "Os meus seguros" em "Os meus pedidos" (DD5) -----------------------------

  static String homeNext(String type, DateTime d) =>
      'O próximo a renovar é $type, a ${AppDates.date(d)}.';
  static String homeToUpdate(int n) => n == 1
      ? '1 seguro tem a data de renovação a atualizar.'
      : '$n seguros têm a data de renovação a atualizar.';
  static const homeView = 'Ver os meus seguros';
  static const homeEmpty =
      'Registe os seguros que já tem para ser avisado antes de cada '
      'renovação.';
  static const homeError = 'Não foi possível ver os seus seguros.';

  // ---- Atalho "Já tenho este seguro" (6.1, 6.2) ---------------------------------

  static const shortcutText =
      'Se fizer este seguro, registe-o em Os meus seguros para ser avisado '
      'antes da renovação.';
  static const shortcutAction = 'Já tenho este seguro';
  static const shortcutOffline = 'Sem ligação.';
  static const existsTitle = 'Já tem este seguro registado. Quer abri-lo?';
  static const existsHint =
      'Se for outro seguro do mesmo tipo (outro carro, por exemplo), pode '
      'registá-lo à parte.';
  static const existsRegisterOther = 'Registar outro';
  static const existsOpen = 'Abrir o seguro';
  static String existsIdentity(ClientInsurance i) =>
      '${i.insurerLabel} · renovação a ${AppDates.date(i.renewalDate)}';

  // ---- Formulário ------------------------------------------------------------

  static const labelType = 'Tipo de seguro';
  static const labelInsurer = 'Seguradora';
  static const labelInsurerOther = 'Nome da seguradora';
  static const labelDay = 'Dia';
  static const labelMonth = 'Mês';
  static const labelYear = 'Ano';
  static const labelPremium = 'Prémio anual (opcional)';
  static const labelNote = 'Nota (opcional)';

  /// Frase de cada erro de campo (03-design, ecrã 4, "Validação").
  static String fieldError(
    InsuranceFieldError e,
    InsuranceOptions? o,
  ) => switch (e) {
    InsuranceFieldError.typeMissing => 'Escolha o tipo de seguro.',
    InsuranceFieldError.insurerMissing =>
      'Escolha a seguradora. Se não estiver na lista, escolha «Outra».',
    InsuranceFieldError.insurerOtherMissing => 'Escreva o nome da seguradora.',
    InsuranceFieldError.insurerOtherTooLong =>
      'O nome pode ter até '
          '${o?.insurerOtherMax ?? InsuranceOptions.defaultInsurerOtherMax}'
          ' caracteres.',
    InsuranceFieldError.insurerOtherInvalid =>
      'O nome não pode ter os sinais < e >.',
    InsuranceFieldError.dateIncomplete => 'Indique o dia, o mês e o ano.',
    InsuranceFieldError.dateImpossible =>
      'Esta data não existe. Confira o dia e o mês.',
    InsuranceFieldError.dateOutOfRange =>
      o == null
          ? 'Confirme a data de renovação.'
          : 'Confirme a data de renovação. Tem de estar entre '
                '${AppDates.date(o.renewalMin)} e '
                '${AppDates.date(o.renewalMax)}.',
    InsuranceFieldError.premiumInvalid =>
      'Indique o prémio em euros, por exemplo 412,30.',
    InsuranceFieldError.premiumTooHigh =>
      'O prémio tem de ser até 99\u00A0999,99\u00A0€.',
    InsuranceFieldError.noteTooLong =>
      'A nota pode ter até '
          '${o?.noteMax ?? InsuranceOptions.defaultNoteMax} caracteres.',
    InsuranceFieldError.noteInvalid => 'A nota não pode ter os sinais < e >.',
    InsuranceFieldError.serverRejected => 'Confirme este campo.',
  };

  static String deleted(String type) => 'Seguro apagado: $type.';

  /// "Renova em {N} dias" · "Renova amanhã" · "Renova hoje" · "Data passada
  /// há {N} dias" (número e palavra sem quebra).
  static String renewal(int daysLeft) => switch (daysLeft) {
    0 => 'Renova hoje',
    1 => 'Renova amanhã',
    > 1 => 'Renova em $daysLeft\u00A0dias',
    -1 => 'Data passada há 1\u00A0dia',
    _ => 'Data passada há ${-daysLeft}\u00A0dias',
  };

  // ---- "Novo pedido" a partir de um seguro (5.1, 5.2; ecrã 6) --------------

  /// DD2 A: o botão no seguro diz "Novo pedido" (não "Pedir propostas").
  static const newRequest = 'Novo pedido';
  static const typeChosen = 'tipo do seu seguro, já escolhido';
  static const neutralBoth =
      'Pode fazer um pedido a um escritório à sua escolha ou publicar um '
      'pedido público. A decisão é sua. Não é aconselhamento.';
  static const neutralAccess =
      'Pode fazer um pedido a um escritório à sua escolha. A decisão é sua. '
      'Não é aconselhamento.';
  static const backToInsurance = 'Voltar ao seguro';

  static String publicOnlyFor(List<String> types) =>
      'O pedido público ainda só existe para ${_join(types)}.';

  static String noOfficeTitle(String type) =>
      'Para $type, precisa de dar acesso a um escritório primeiro.';

  static String noOfficeBody(List<String> types) =>
      '${publicOnlyFor(types)} Para os outros seguros, peça ao escritório com '
      'quem fala que lhe envie um pedido de acesso pela app.';

  static String _join(List<String> v) => switch (v.length) {
    0 => '',
    1 => v.first,
    _ => '${v.sublist(0, v.length - 1).join(', ')} e ${v.last}',
  };
}
