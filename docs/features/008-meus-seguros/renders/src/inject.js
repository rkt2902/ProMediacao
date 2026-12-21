// Partes novas da 008 em ecrãs que já existem (005a, 006a, 006b, 007a). O shoot.js abre a página da outra feature
// tal como está e chama uma destas funções: o HTML dessas features não é copiado nem alterado.
(function () {
  const seccaoPor = (titulo) => [...document.querySelectorAll('section.seccao')].find((s) => s.querySelector('.seccao-cab h2')?.textContent.trim() === titulo);
  const atalho = () => `<div class="atalho mt24" id="atalho"><p class="corpoPequeno media">Se fizer este seguro, registe-o em Os meus seguros para ser avisado antes da renovação.</p>${ta(IC.acrescentar, 'Já tenho este seguro')}</div>`;

  window.INJ = {
    // Os meus pedidos: secção "Os meus seguros" antes de "Com quem partilho" (cliente com 5 seguros)
    inicio: () => {
      const s = seccaoPor('Com quem partilho');
      s.insertAdjacentHTML('beforebegin', C.seccao('Os meus seguros', '5', `<div class="seccao-corpo resumo-s" style="margin-top:var(--s16)">
        <p class="corpo proximo">O próximo a renovar é Automóvel, a <span class="nw">9 jan 2027</span>.</p>
        <p class="corpoPequeno media mt8">1&nbsp;seguro tem a data de renovação a atualizar.</p>
        <div class="btn contorno mt16">Ver os meus seguros</div></div>`, 'seguros'));
    },
    // Os meus pedidos vazio (Joana, acabada de registar)
    inicioVazio: () => {
      const s = seccaoPor('Com quem partilho');
      s.insertAdjacentHTML('beforebegin', C.seccao('Os meus seguros', '', `<div class="seccao-corpo" style="margin-top:var(--s16)">
        <p class="corpo">Registe os seguros que já tem para ser avisado antes de cada renovação.</p>
        <div class="btn contorno mt16">Adicionar seguro</div></div>`, 'seguros'));
    },
    // 006b, prémio confirmado: "Já tenho este seguro" por baixo da comparação dos dois valores
    atalhoPublico: () => {
      const p = [...document.querySelectorAll('p')].find((x) => x.textContent.trim() === 'Dentro do intervalo da oferta.');
      p.closest('.estado-pp > div').insertAdjacentHTML('beforeend', atalho());
    },
    // 6.2: o mesmo tipo e seguradora já está registado
    atalhoDuplicado: () => {
      INJ.atalhoPublico();
      document.body.insertAdjacentHTML('beforeend', C.dlg(`<h2 class="subtitulo">Já tem este seguro registado. Quer abri-lo?</h2>
        <div class="id-seg mt16"><p class="corpoForte">Automóvel</p><p class="corpoPequeno media">Fidelidade · renovação a 9 jan 2027</p></div>
        <p class="corpoPequeno media mt12">Se for outro seguro do mesmo tipo (outro carro, por exemplo), pode registá-lo à parte.</p>
        <div class="par-dlg mt24">${btn('Registar outro', 'contorno principal')}${btn('Abrir o seguro', 'cheio principal')}</div>`));
    },
    // 005a, pedido na etapa 4 (Enviado às seguradoras): atalho logo a seguir à cabeça. A lista de itens e a barra
    // do ecrã de resposta (003) saem do render: na etapa 4 já não há nada a responder e não são o assunto.
    atalhoPedido: () => {
      document.querySelector('.cabeca-pag .trilho').outerHTML = F.trilho(4, 'Etapa 4 de 4: Enviado às seguradoras');
      const av = [...document.querySelectorAll('.aviso')].find((a) => a.textContent.includes('Pedido feito'));
      if (av) av.remove();
      document.querySelector('#lista')?.remove();
      document.querySelector('#barra')?.remove();
      document.querySelector('aside.lateral')?.remove();
      seccaoPor('Etapas')?.remove();
      const resp = document.querySelector('.resp');
      if (resp) resp.style.display = 'block';
      document.querySelector('.resp > article')?.classList.add('col-leitura');
      document.querySelector('.cabeca-pag').insertAdjacentHTML('afterend', atalho().replace('mt24', 'mt32'));
    },
    // 007a: "O que é apagado" passa a contar os seguros; "Ao pedir" diz que os avisos param
    apagarConta: () => {
      const s = seccaoPor('O que é apagado');
      s.id = 'apagado';
      const linhas = s.querySelectorAll('dl.def > div');
      linhas[linhas.length - 1].insertAdjacentHTML('beforebegin', `<div><dt class="corpoPequeno">Seguros registados</dt><dd><p class="corpo">5&nbsp;seguros, com as datas de renovação, os prémios e as notas</p></dd></div>`);
      const ao = [...document.querySelectorAll('dl.tempo > div')].find((d) => d.querySelector('dt').textContent.trim() === 'Ao pedir');
      ao.querySelector('dd').insertAdjacentHTML('beforeend', ' Os avisos de renovação dos seus seguros param.');
    },
  };
})();
