// Lista dos PNG da 008: [nome do ficheiro, página, tamanhos, página inteira?, injeção (função de inject.js)?]
// "@" = página de outra feature, aberta tal como está (docs/features/...), com a parte nova da 008 injetada.
const ALL = ['telemovel', 'tablet', 'desktop'];
const TD = ['telemovel', 'desktop'];
const L = 'seguros.html?ecra=lista&estado=';
const D = 'seguros.html?ecra=detalhe&id=';
const FM = 'seguros.html?ecra=form&modo=';

module.exports = [
  // 1. Entrada: secção "Os meus seguros" em Os meus pedidos
  ['inicio', '@006-pedido-publico/renders/src/meus-pedidos.html#seguros', ALL, false, 'inicio'],
  ['inicio-completo', '@006-pedido-publico/renders/src/meus-pedidos.html', TD, true, 'inicio'],
  ['inicio-vazio', '@006-pedido-publico/renders/src/meus-pedidos.html?estado=vazio#seguros', ALL, false, 'inicioVazio'],
  // 2. Lista
  ['lista', `${L}normal`, ALL],
  ['lista-completo', `${L}normal`, TD, true],
  ['lista-vazio', `${L}vazio`, ALL],
  ['lista-a-carregar', `${L}a-carregar`, ALL],
  ['lista-erro', `${L}erro`, ALL],
  ['lista-offline', `${L}offline`, ALL],
  ['lista-guardado', `${L}guardado#novo`, ALL],
  ['lista-apagado', `${L}apagado`, ALL],
  ['lista-nao-existe', `${L}nao-existe`, ALL],
  ['lista-limite', `${L}limite`, ALL],
  // 3. Detalhe (folha lateral em médio e largo; página no telemóvel)
  ['detalhe', `${D}saude`, ALL],
  ['detalhe-renovacao', `${D}auto`, ALL],
  ['detalhe-renovacao-completo', `${D}auto`, ['telemovel'], true],
  ['detalhe-data-a-atualizar', `${D}pets`, ALL],
  ['detalhe-longo', `${D}at`, ALL],
  ['detalhe-longo-completo', `${D}at`, ['telemovel'], true],
  ['detalhe-offline', `${D}auto&estado=offline`, ALL],
  ['detalhe-a-carregar', `${D}auto&estado=a-carregar`, ALL],
  ['detalhe-apagar', `${D}pets&estado=apagar`, ALL],
  ['detalhe-a-apagar', `${D}pets&estado=a-apagar`, ALL],
  ['detalhe-erro-apagar', `${D}pets&estado=erro-apagar`, ALL],
  // 4. Formulário (folha lateral em médio e largo; ecrã inteiro no telemóvel)
  ['form-novo', `${FM}novo`, ALL],
  ['form-novo-completo', `${FM}novo`, ['telemovel'], true],
  ['form-preenchido', `${FM}novo&estado=preenchido`, ALL],
  ['form-preenchido-completo', `${FM}novo&estado=preenchido`, ['telemovel'], true],
  ['form-escolher-seguradora', `${FM}novo&estado=escolher`, ALL],
  ['form-erros', `${FM}novo&estado=erros#data`, ALL],
  ['form-data-passada', `${FM}novo&estado=data-passada#data`, ALL],
  ['form-a-guardar', `${FM}novo&estado=a-guardar#data`, ALL],
  ['form-erro-guardar', `${FM}novo&estado=erro-guardar#data`, ALL],
  ['form-editar', `${FM}editar`, ALL],
  // 5. Atalho "Já tenho este seguro" (6.1 e 6.2)
  ['atalho-publico', '@006-pedido-publico/renders/src/ofertas.html?estado=confirmado#atalho', ALL, false, 'atalhoPublico'],
  ['atalho-pedido', '@005-pedidos-cliente/renders/src/responder.html', ALL, false, 'atalhoPedido'],
  ['atalho-form', `${FM}atalho`, ALL],
  ['atalho-duplicado', '@006-pedido-publico/renders/src/ofertas.html?estado=confirmado#atalho', ALL, false, 'atalhoDuplicado'],
  // 6. Novo pedido com o tipo do seguro (5.1, 5.2)
  ['pedir', 'pedir.html?tipo=auto', ALL],
  ['pedir-completo', 'pedir.html?tipo=auto', TD, true],
  ['pedir-so-escritorio', 'pedir.html?tipo=saude', ALL],
  ['pedir-sem-escritorio', 'pedir.html?tipo=saude&estado=sem-escritorio', ALL],
  // 7. Sino (4.1 a 4.5)
  ['sino', 'sino.html', ALL],
  // 8. Apagar a conta (007a): a contagem de seguros
  ['apagar-conta', '@007-apagar-conta/renders/src/apagar.html#apagado', ALL, false, 'apagarConta'],
  ['apagar-conta-completo', '@007-apagar-conta/renders/src/apagar.html', TD, true, 'apagarConta'],
  // Storyboard (usa os PNG: gera-se no fim)
  ['fluxo-008', 'fluxo.html', ['fluxo'], true],
];
