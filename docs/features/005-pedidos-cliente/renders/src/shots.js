// Lista dos PNG da 005a: [nome do ficheiro, página, tamanhos, página inteira?]
const ALL = ['telemovel', 'tablet', 'desktop'];
const TEL = ['telemovel'];
const TD = ['telemovel', 'desktop'];

module.exports = [
  // 1. Os meus pedidos (cliente)
  ['meus-pedidos', 'meus-pedidos.html', ALL],
  ['meus-pedidos-completo', 'meus-pedidos.html', TD, true],
  ['meus-pedidos-pedido-feito', 'meus-pedidos.html?estado=feito', ALL],
  ['meus-pedidos-vazio', 'meus-pedidos.html?estado=vazio', ALL],
  // 2. Novo pedido (cliente)
  ['novo-pedido', 'novo-pedido.html', ALL],
  ['novo-pedido-completo', 'novo-pedido.html', TD, true],
  ['novo-pedido-inicio', 'novo-pedido.html?estado=inicio', ALL],
  ['novo-pedido-um-escritorio', 'novo-pedido.html?estado=um#escritorios', ALL],
  ['novo-pedido-acesso-dado', 'novo-pedido.html?estado=acesso-dado#escritorios', ALL],
  ['novo-pedido-sem-escritorios', 'novo-pedido.html?estado=sem-escritorios', ALL],
  ['novo-pedido-limite', 'novo-pedido.html?estado=limite', ALL],
  ['novo-pedido-a-carregar', 'novo-pedido.html?estado=a-carregar', ALL],
  ['novo-pedido-erro', 'novo-pedido.html?estado=erro#tipos', ALL],
  ['novo-pedido-offline', 'novo-pedido.html?estado=offline', ALL],
  ['novo-pedido-confirmar', 'novo-pedido.html?estado=confirmar', ALL],
  ['novo-pedido-a-pedir', 'novo-pedido.html?estado=a-pedir', ALL],
  ['novo-pedido-erro-envio', 'novo-pedido.html?estado=erro-envio', ALL],
  ['novo-pedido-limite-envio', 'novo-pedido.html?estado=limite-envio', ALL],
  // 3. Dar acesso de novo (consentimento iniciado pelo cliente)
  ['dar-acesso', 'dar-acesso.html', ALL],
  ['dar-acesso-completo', 'dar-acesso.html', TEL, true],
  ['dar-acesso-erro', 'dar-acesso.html?estado=erro', ALL],
  // 4. Ecrã por pedido (cliente)
  ['pedido', 'pedido.html', ALL],
  ['pedido-completo', 'pedido.html', TD, true],
  ['pedido-um-escritorio', 'pedido.html?estado=um', ALL],
  ['pedido-acesso-retirado', 'pedido.html?estado=retirado', ALL],
  ['pedido-a-carregar', 'pedido.html?estado=a-carregar', ALL],
  ['pedido-erro', 'pedido.html?estado=erro', ALL],
  ['pedido-offline', 'pedido.html?estado=offline', ALL],
  ['pedido-nao-encontrado', 'pedido.html?estado=nao-encontrado', ALL],
  // 5. Responder a um pedido feito pelo cliente (ecrã da 003, cabeça nova)
  ['responder-pedido-feito', 'responder.html', ALL],
  ['responder-pedido-feito-completo', 'responder.html', TEL, true],
  // 6. Mediador: o pedido pelo cliente na ficha, no pedido aberto e nas notificações
  ['mediador-ficha', 'mediador.html?ecra=ficha', ALL],
  ['mediador-pedido', 'mediador.html?ecra=pedido', ALL],
  ['mediador-pedido-completo', 'mediador.html?ecra=pedido', TD, true],
  ['mediador-notificacoes', 'mediador.html?ecra=ficha&folha=notificacoes', ALL],
  // Storyboard
  ['fluxo-005a', 'fluxos.html', ['fluxo'], true],
];
