// Lista dos PNG da 007a: [nome do ficheiro, página, tamanhos, página inteira?]
const ALL = ['telemovel', 'tablet', 'desktop'];
const TD = ['telemovel', 'desktop'];

module.exports = [
  // 1. A entrada: "A sua conta", no fim de Com quem partilho
  ['conta', 'conta.html#conta', ALL],
  // 2. Apagar a conta: consequências e confirmação
  ['apagar', 'apagar.html', ALL],
  ['apagar-completo', 'apagar.html', TD, true],
  ['apagar-vazio-completo', 'apagar.html?estado=vazio', TD, true],
  ['apagar-a-carregar', 'apagar.html?estado=a-carregar#quem', ALL],
  ['apagar-erro-abrir', 'apagar.html?estado=erro-abrir', ALL],
  ['apagar-confirmar-email', 'apagar.html#confirmar', ALL],
  ['apagar-link-enviado', 'apagar.html?estado=link-enviado#confirmar', ALL],
  ['apagar-confirmado', 'apagar.html?estado=confirmado#confirmar', ALL],
  ['apagar-pronto', 'apagar.html?estado=pronto#confirmar', ALL],
  ['apagar-sem-palavra', 'apagar.html?estado=sem-palavra#confirmar', ALL],
  ['apagar-a-pedir', 'apagar.html?estado=a-pedir#confirmar', ALL],
  ['apagar-erro', 'apagar.html?estado=erro#confirmar', ALL],
  ['apagar-expirou', 'apagar.html?estado=expirou#confirmar', ALL],
  ['apagar-offline', 'apagar.html?estado=offline', ALL],
  ['apagar-offline-confirmar', 'apagar.html?estado=offline#confirmar', ALL],
  // 3. Carência: a conta vai ser apagada
  ['carencia-pedido', 'carencia.html?estado=pedido', ALL],
  ['carencia-pedido-completo', 'carencia.html?estado=pedido', TD, true],
  ['carencia', 'carencia.html', ALL],
  ['carencia-ja-pedido', 'carencia.html?estado=ja-pedido', ALL],
  ['carencia-a-cancelar', 'carencia.html?estado=a-cancelar', ALL],
  ['carencia-erro', 'carencia.html?estado=erro', ALL],
  ['carencia-offline', 'carencia.html?estado=offline', ALL],
  ['carencia-sem-email', 'carencia.html?estado=sem-email', ALL],
  // 4. Depois de cancelar, e sem sessão
  ['cancelado', 'conta.html?estado=cancelado', ALL],
  ['cancelado-link', 'acesso.html?estado=cancelado-link', ALL],
  ['link-invalido', 'acesso.html?estado=link-invalido', ALL],
  ['apagada', 'acesso.html?estado=apagada', ALL],
  // 5. Emails
  ['email-pedido', 'email.html?estado=pedido', TD, true],
  ['email-concluido', 'email.html?estado=concluido', TD, true],
  ['email-cancelado', 'email.html?estado=cancelado', TD, true],
  // Storyboard (usa os PNG: gera-se no fim)
  ['fluxo-007', 'fluxo.html', ['fluxo'], true],
];
