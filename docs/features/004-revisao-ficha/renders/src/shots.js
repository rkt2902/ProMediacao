// Lista dos PNG da 004a: [nome do ficheiro, página, tamanhos, página inteira?]
const ALL = ['telemovel', 'tablet', 'desktop'];
const TEL = ['telemovel'];
const DESK = ['desktop'];
module.exports = [
  ['pedido', 'pedido.html?estado=normal', ALL],
  ['pedido-completo', 'pedido.html?estado=normal', ['telemovel', 'desktop'], true],
];
module.exports.push(
  ['ficha', 'ficha.html?estado=normal', ALL],
  ['ficha-completo', 'ficha.html?estado=normal', ['telemovel', 'desktop'], true],
  ['ficha-documento', 'ficha.html?estado=documento#tomador', ALL],
);
module.exports.push(
  ['revisao-final', 'revisao-final.html?estado=normal', ALL],
  ['revisao-final-completo', 'revisao-final.html?estado=normal', ['telemovel', 'desktop'], true],
);
module.exports.push(
  ['cliente-reaberto', 'cliente.html?estado=reaberto', ALL],
  ['cliente-verificar-bloqueado-verso', 'cliente.html?estado=bloqueado-verso#documentos', ALL],
  ['cliente-verificar-duvida', 'cliente.html?estado=duvida#fotos', ALL],
);
