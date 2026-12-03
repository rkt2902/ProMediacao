// Lista dos PNG da 006a: [nome do ficheiro, página, tamanhos, página inteira?]
const ALL = ['telemovel', 'tablet', 'desktop'];
const TD = ['telemovel', 'desktop'];
const TEL = ['telemovel'];

module.exports = [
  // 1. Registo aberto (sem sessão) e a entrada nova em Entrar
  ['registo', 'registo.html', ALL],
  ['registo-completo', 'registo.html', TEL, true],
  ['registo-inicio', 'registo.html?estado=inicio', ALL],
  ['registo-verificacao-erro', 'registo.html?estado=verificacao-erro', ALL],
  ['registo-enviado', 'registo.html?estado=enviado', ALL],
  ['registo-rede', 'registo.html?estado=rede', ALL],
  ['registo-offline', 'registo.html?estado=offline', ALL],
  ['entrar', 'registo.html?ecra=entrar', ALL],
  // 2. Novo pedido: escolher o caminho (cliente com escritórios com acesso)
  ['novo-pedido', 'novo-pedido.html', ALL],
  ['novo-pedido-a-carregar', 'novo-pedido.html?estado=a-carregar', ALL],
  // 3. Formulário do pedido público
  ['formulario', 'formulario.html', ALL],
  ['formulario-completo', 'formulario.html', TD, true],
  ['formulario-casa', 'formulario.html?estado=casa', ALL],
  ['formulario-casa-completo', 'formulario.html?estado=casa', TD, true],
  ['formulario-inicio', 'formulario.html?estado=inicio', ALL],
  ['formulario-sem-escritorios', 'formulario.html?estado=sem-escritorios', ALL],
  ['formulario-incompleto', 'formulario.html?estado=incompleto#carro', ALL],
  ['formulario-escolher-distrito', 'formulario.html?estado=escolher-distrito#onde', ALL],
  ['formulario-limite', 'formulario.html?estado=limite', ALL],
  ['formulario-offline', 'formulario.html?estado=offline', ALL],
  ['formulario-a-carregar', 'formulario.html?estado=a-carregar', ALL],
  ['formulario-erro', 'formulario.html?estado=erro', ALL],
  // 4. Pré-visualização e publicar
  ['previa', 'previa.html', ALL],
  ['previa-completo', 'previa.html', TD, true],
  ['previa-casa', 'previa.html?estado=casa', ALL],
  ['previa-a-gerar', 'previa.html?estado=a-gerar', ALL],
  ['previa-erro-gerar', 'previa.html?estado=erro-gerar', ALL],
  ['previa-a-publicar', 'previa.html?estado=a-publicar', ALL],
  ['previa-erro-publicar', 'previa.html?estado=erro-publicar', ALL],
  ['previa-limite-publicar', 'previa.html?estado=limite-publicar', ALL],
  ['previa-offline', 'previa.html?estado=offline', ALL],
  // 5. Ecrã do pedido público (cliente)
  ['pedido-publicado', 'pedido.html?estado=publicado', ALL],
  ['pedido-publicado-completo', 'pedido.html?estado=publicado', TD, true],
  ['pedido', 'pedido.html', ALL],
  ['pedido-sem-ofertas', 'pedido.html?estado=sem-ofertas', ALL],
  ['pedido-cancelado', 'pedido.html?estado=cancelado', ALL],
  ['pedido-cancelar', 'pedido.html?estado=cancelar', ALL],
  ['pedido-a-cancelar', 'pedido.html?estado=a-cancelar', ALL],
  ['pedido-erro-cancelar', 'pedido.html?estado=erro-cancelar', ALL],
  ['pedido-a-carregar', 'pedido.html?estado=a-carregar', ALL],
  ['pedido-erro', 'pedido.html?estado=erro', ALL],
  ['pedido-offline', 'pedido.html?estado=offline', ALL],
  ['pedido-nao-encontrado', 'pedido.html?estado=nao-encontrado', ALL],
];
