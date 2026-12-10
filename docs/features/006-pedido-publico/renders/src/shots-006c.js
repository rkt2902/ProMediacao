// Lista dos PNG da 006c (renders/006c/): [nome do ficheiro, página, tamanhos, página inteira?]
// Admin: só desktop e telemóvel (regra do CLAUDE.md).
const ALL = ['telemovel', 'tablet', 'desktop'];
const TD = ['telemovel', 'desktop'];
const ADM = ['telemovel', 'desktop'];
const M = 'mediador-numeros.html?ecra=';
const A = 'admin-pp.html?ecra=';
const S = 'sino-006c.html?perfil=';

module.exports = [
  // 19. Os números do escritório (grupo de "As minhas ofertas", em Pedidos públicos)
  ['numeros', `${M}numeros#minhas`, ALL],
  ['numeros-completo', `${M}numeros`, TD, true],
  ['numeros-poucos', `${M}numeros&estado=poucos#minhas`, ALL],
  ['numeros-sem-dados', `${M}numeros&estado=sem-dados#minhas`, ALL],
  ['numeros-a-carregar', `${M}numeros&estado=a-carregar#minhas`, ALL],
  ['numeros-erro', `${M}numeros&estado=erro#minhas`, ALL],
  ['numeros-offline', `${M}numeros&estado=offline#minhas`, ALL],
  ['numeros-periodo', `${M}numeros&estado=periodo#minhas`, ALL],
  ['numeros-suspenso', `${M}numeros&estado=suspenso`, ALL],
  ['numeros-suspenso-completo', `${M}numeros&estado=suspenso`, TD, true],
  // 20. Ficha do cliente com "Bloquear cliente"
  ['ficha', `${M}ficha`, ALL],
  ['ficha-completo', `${M}ficha`, TD, true],
  ['ficha-bloquear', `${M}ficha&estado=bloquear`, ALL],
  ['ficha-a-bloquear', `${M}ficha&estado=a-bloquear`, ALL],
  ['ficha-erro-bloquear', `${M}ficha&estado=erro-bloquear`, ALL],
  ['ficha-bloqueado', `${M}ficha&estado=bloqueado#bloquear`, ALL],
  ['ficha-bloqueado-depois', `${M}ficha&estado=bloqueado-depois`, ALL],
  ['ficha-bloqueado-completo', `${M}ficha&estado=bloqueado-depois`, TD, true],
  ['ficha-offline', `${M}ficha&estado=offline#bloquear`, ALL],
  // 21. Admin: Plataforma com a entrada e o painel Pedidos públicos
  ['admin-plataforma', `${A}plataforma`, ADM],
  ['admin-pp', `${A}pp`, ADM],
  ['admin-pp-completo', `${A}pp`, ADM, true],
  ['admin-pp-fusivel', `${A}pp&estado=fusivel`, ADM],
  ['admin-pp-fusivel-completo', `${A}pp&estado=fusivel`, ADM, true],
  ['admin-pp-suspender', `${A}pp&estado=suspender#aderentes`, ADM],
  ['admin-pp-a-suspender', `${A}pp&estado=a-suspender#aderentes`, ADM],
  ['admin-pp-erro-suspender', `${A}pp&estado=erro-suspender#aderentes`, ADM],
  ['admin-pp-suspenso', `${A}pp&estado=suspenso#aderentes`, ADM],
  ['admin-pp-reativar', `${A}pp&estado=reativar#aderentes`, ADM],
  ['admin-pp-vazio', `${A}pp&estado=vazio`, ADM],
  ['admin-pp-a-carregar', `${A}pp&estado=a-carregar`, ADM],
  ['admin-pp-erro', `${A}pp&estado=erro`, ADM],
  ['admin-pp-offline', `${A}pp&estado=offline#aderentes`, ADM],
  ['admin-sem-permissao', `${A}sem-permissao`, ADM],
  // 22. Sino
  ['sino-mediador', `${S}mediador&folha=notificacoes`, ALL],
  ['sino-cliente', `${S}cliente&folha=notificacoes`, ALL],
  ['sino-admin', `${S}admin&folha=notificacoes`, ADM],
  // Storyboard (usa os PNG: gera-se no fim)
  ['fluxo-006c', 'fluxos-006c.html', ['fluxo'], true],
];
