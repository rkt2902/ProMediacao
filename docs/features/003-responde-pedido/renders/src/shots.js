// Lista dos PNG da 003: [nome do ficheiro, página, tamanhos, página inteira?]
const ALL = ['telemovel', 'tablet', 'desktop'];
const TEL = ['telemovel'];
const DESK = ['desktop'];
const MED = ['telemovel', 'desktop'];

module.exports = [
  // 1. Os meus pedidos (cliente), evolução da 002
  ['meus-pedidos', 'meus-pedidos.html', ALL],
  ['meus-pedidos-completo', 'meus-pedidos.html', TEL, true],
  // 2. Responder ao pedido (cliente)
  ['responder-inicio', 'responder.html?estado=inicio', ALL],
  ['responder-inicio-completo', 'responder.html?estado=inicio', TEL, true],
  ['responder', 'responder.html?estado=normal#lista', ALL],
  ['responder-completo', 'responder.html?estado=normal', ['telemovel', 'desktop'], true],
  ['responder-erros', 'responder.html?estado=erros#documentos', ALL],
  ['responder-erros-completo', 'responder.html?estado=erros', TEL, true],
  ['responder-offline', 'responder.html?estado=offline', ALL],
  ['responder-offline-completo', 'responder.html?estado=offline', TEL, true],
  ['responder-camara-negada', 'responder.html?estado=camara#dua', TEL],
  ['responder-arrastar', 'responder.html?estado=arrastar#dua', DESK],
  ['responder-condicoes', 'responder.html?estado=condicoes#lista', ALL],
  ['responder-tudo-respondido', 'responder.html?estado=completo#dua', ALL],
  ['responder-confirmar', 'responder.html?estado=confirmar#dua', ALL],
  ['responder-a-enviar', 'responder.html?estado=a-enviar#dua', MED],
  ['responder-enviado', 'responder.html?estado=enviado', ALL],
  ['responder-enviado-completo', 'responder.html?estado=enviado', TEL, true],
  ['responder-apagar', 'responder.html?estado=apagar#lista', ALL],
  ['responder-acesso-retirado', 'responder.html?estado=retirado', ALL],
  ['responder-retirado-ao-enviar', 'responder.html?estado=retirado-a-meio', ALL],
  ['responder-a-carregar', 'responder.html?estado=a-carregar', ALL],
  ['responder-erro', 'responder.html?estado=erro', ALL],
  // 3. Pedido do lado do mediador (desktop e telemóvel)
  ['mediador-pedido-enviado', 'pedido-mediador.html', MED],
  ['mediador-pedido-enviado-completo', 'pedido-mediador.html', MED, true],
  ['mediador-ligacoes', 'pedido-mediador.html?estado=ligacoes#documentos', MED],
  ['mediador-removido', 'pedido-mediador.html?estado=removido#documentos', MED],
  ['mediador-pedido-por-enviar', 'pedido-mediador.html?estado=etapa1', MED],
  ['mediador-sem-respostas', 'pedido-mediador.html?estado=vazio', MED],
  ['mediador-a-carregar', 'pedido-mediador.html?estado=a-carregar', MED],
  ['mediador-erro', 'pedido-mediador.html?estado=erro', MED],
  ['mediador-sem-acesso', 'pedido-mediador.html?estado=sem-acesso', MED],
  ['mediador-notificacoes', 'pedido-mediador.html?folha=notificacoes', MED],
  // Antes e depois da regra de hierarquia em ecrãs da 002 (só renders; o código não muda na 003)
  ['antes-depois/depois-002-pedido-cliente-completo', 'depois-002-pedido.html?perfil=cliente', TEL, true],
  ['antes-depois/depois-002-ficha', 'depois-002-ficha.html', DESK],
  ['antes-depois/comparar-003-responder', 'comparar.html?par=003', ['comparar'], true],
  ['antes-depois/comparar-002-pedido-cliente', 'comparar.html?par=002p', ['comparar'], true],
  ['antes-depois/comparar-002-ficha', 'comparar.html?par=002f', ['comparar'], true],
  // Storyboard
  ['fluxo-1-responder', 'fluxos.html', ['fluxo'], true],
];
