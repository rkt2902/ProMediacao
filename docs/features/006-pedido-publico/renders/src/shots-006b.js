// Lista dos PNG da 006b (renders/006b/): [nome do ficheiro, página, tamanhos, página inteira?]
const ALL = ['telemovel', 'tablet', 'desktop'];
const TD = ['telemovel', 'desktop'];
const TEL = ['telemovel'];

module.exports = [
  // 9. Pedido público com ofertas (cliente)
  ['ofertas-uma', 'ofertas.html?estado=uma', ALL],
  ['ofertas', 'ofertas.html', ALL],
  ['ofertas-completo', 'ofertas.html', TD, true],
  ['ofertas-indisponivel', 'ofertas.html?estado=indisponivel', ALL],
  ['ofertas-escolhida', 'ofertas.html?estado=escolhida', ALL],
  ['ofertas-prazo', 'ofertas.html?estado=prazo', ALL],
  ['ofertas-trocar', 'ofertas.html?estado=trocar', ALL],
  ['ofertas-recusado', 'ofertas.html?estado=recusado', ALL],
  ['ofertas-confirmado', 'ofertas.html?estado=confirmado', ALL],
  ['ofertas-acima', 'ofertas.html?estado=acima', ALL],
  ['ofertas-acima-completo', 'ofertas.html?estado=acima', TEL, true],
  ['ofertas-retirar', 'ofertas.html?estado=retirar', ALL],
  ['ofertas-terminou', 'ofertas.html?estado=terminou', ALL],
  ['ofertas-a-carregar', 'ofertas.html?estado=a-carregar', ALL],
  ['ofertas-offline', 'ofertas.html?estado=offline', ALL],
];
module.exports.push(
  // 10. Escolher a oferta (consentimento com o nome do escritório)
  ['escolher', 'escolher.html', ALL],
  ['escolher-completo', 'escolher.html', TD, true],
  ['escolher-outra', 'escolher.html?estado=outra', ALL],
  ['escolher-a-partilhar', 'escolher.html?estado=a-partilhar', ALL],
  ['escolher-erro', 'escolher.html?estado=erro', ALL],
  ['escolher-indisponivel', 'escolher.html?estado=indisponivel', ALL],
  ['escolher-offline', 'escolher.html?estado=offline', ALL],
  ['escolher-a-carregar', 'escolher.html?estado=a-carregar', ALL],
);
module.exports.push(
  // 11. Pedido feito ao escritório escolhido; 12. Os meus pedidos
  ['pedido-feito', 'pedido-feito.html', ALL],
  ['pedido-feito-completo', 'pedido-feito.html', TEL, true],
  ['meus-pedidos-ofertas', 'meus-pedidos-ofertas.html', ALL],
);
const M = 'mediador-ofertas.html?ecra=';
module.exports.push(
  // 13. Resumo com "Dar oferta" e "Bloquear este cliente"
  ['mediador-resumo', `${M}resumo`, ALL],
  ['mediador-resumo-completo', `${M}resumo`, TD, true],
  ['mediador-resumo-enviada', `${M}resumo&estado=enviada`, ALL],
  ['mediador-resumo-enviada-completo', `${M}resumo&estado=enviada`, TEL, true],
  ['mediador-resumo-alterada', `${M}resumo&estado=alterada`, ALL],
  ['mediador-resumo-offline', `${M}resumo&estado=offline`, ALL],
  ['mediador-resumo-a-carregar', `${M}resumo&estado=a-carregar`, ALL],
  ['mediador-resumo-bloquear', `${M}resumo&estado=bloquear`, ALL],
  ['mediador-resumo-bloqueado', `${M}resumo&estado=bloqueado`, ALL],
  // 14. Dar oferta
  ['mediador-oferta', `${M}oferta`, ALL],
  ['mediador-oferta-completo', `${M}oferta`, TD, true],
  ['mediador-oferta-inicio', `${M}oferta&estado=inicio`, ALL],
  ['mediador-oferta-erro', `${M}oferta&estado=erro#premio`, ALL],
  ['mediador-oferta-nota', `${M}oferta&estado=nota#nota`, ALL],
  ['mediador-oferta-a-enviar', `${M}oferta&estado=a-enviar`, ALL],
  ['mediador-oferta-erro-rede', `${M}oferta&estado=erro-rede`, ALL],
  ['mediador-oferta-fechado', `${M}oferta&estado=fechado`, ALL],
  ['mediador-oferta-offline', `${M}oferta&estado=offline`, ALL],
  ['mediador-oferta-alterar', `${M}oferta&estado=alterar`, ALL],
  // 15. As minhas ofertas
  ['mediador-ofertas', `${M}ofertas#minhas`, ALL],
  ['mediador-ofertas-completo', `${M}ofertas`, TD, true],
  ['mediador-ofertas-vazio', `${M}ofertas&estado=vazio#minhas`, ALL],
  // 16. Pedido nascido da escolha: confirmar o prémio, recusar
  ['mediador-pedido', `${M}pedido`, ALL],
  ['mediador-pedido-completo', `${M}pedido`, TD, true],
  ['mediador-pedido-acima', `${M}pedido&estado=acima`, ALL],
  ['mediador-pedido-confirmar', `${M}pedido&estado=confirmar`, ALL],
  ['mediador-pedido-confirmado', `${M}pedido&estado=confirmado`, ALL],
  ['mediador-pedido-prazo', `${M}pedido&estado=prazo`, ALL],
  ['mediador-pedido-recusar', `${M}pedido&estado=recusar`, ALL],
  // 17 e 18. Bloqueados por pedido público; sino
  ['mediador-bloqueados', `${M}bloqueados&folha=bloqueados`, ALL],
  ['mediador-notificacoes', `${M}notificacoes&folha=notificacoes`, ALL],
);
module.exports.push(
  // Storyboard (usa os PNG: gera-se no fim)
  ['fluxo-006b', 'fluxos-006b.html', ['fluxo'], true],
);
