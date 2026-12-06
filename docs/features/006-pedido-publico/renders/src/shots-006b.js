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
