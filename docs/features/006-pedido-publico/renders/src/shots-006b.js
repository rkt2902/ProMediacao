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
