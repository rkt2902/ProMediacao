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
