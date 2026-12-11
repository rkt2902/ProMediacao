# 03 Design: 006c2 Pedido público, números, suspensão, Bloquear pela ficha e avisos

> **Gate 2 da 006c2, 1.ª volta (10/12/2026).** Âmbito: stories 3, 4 e 6.1 de `02-spec-006c.md`, os avisos no sino das stories 1 e 2, e D1 B, D2 B e D5 A do gate 1 (`docs/decisions.md`, 10/12). Renders em `renders/006c/` (tabela do gate e índice em `renders/README.md`, secção "Gate 2 da 006c").
> **Classificação: extensão com a mesma identidade.** Continua a 006a/006b ("o mesmo papel dos dois lados", regras "Hierarquia e separação", "Feedback e estados" e "Dados que saem do cliente"). **Nenhum token novo, nenhuma cor nova, nenhuma fonte nova, nenhum ícone novo** (só do subconjunto já usado: `block`, `warning_amber`, `check_circle_outline`, `info_outline`, `schedule`, `refresh`, `cloud_off`, `arrow_forward`, `chevron_right`, `notifications_none`). Duas extensões de uso, descritas em "Tokens".
> **Depende do contrato 006c1** (`04-plan-006c.md`, "Contrato 006c1", ainda a ser escrito): cada ponto que precisa de um dado do servidor está marcado **[contrato]** e listado em "O que depende do contrato".
> **Aprovado no gate 2 (10/12), todas as decisões em A. Alinhado no polimento (10/12, `polimento-006c.md`)** com o que o servidor faz e o lead decidiu:
> - "Reativar" devolve as ofertas por escolher;
> - o "Bloquear" pela ficha só vale para os pedidos públicos publicados a partir de agora;
> - a marca na copy é ProDossier;
> - o fusível pára quando a última hora chega ao limite, por isso a contagem nunca passa dele;
> - o sino tem as frases e os corpos que o servidor grava.
>
> As frases que mudaram estão marcadas **(polimento)**.

## Diagnóstico

- **Tarefa principal:**
  - **Mediador (números):** perceber num relance quantas ofertas o escritório deu, quantas foram escolhidas e confirmadas, e se está a confirmar acima do que ofereceu.
  - **Admin:** ver se o mercado está a funcionar e travar um escritório que abusa, sem nunca ver uma pessoa.
  - **Mediador (ficha):** bloquear um cliente concreto sabendo o que muda e o que não muda.
  - **Todos (sino):** saber que um prazo está a chegar ou que algo mudou, sem o aviso dizer mais do que deve.
- **O que falharia com o default:**
  - uma grelha de 5 cartões de KPI com ícones em círculos, setas verdes/vermelhas e um gráfico de linhas com 3 pontos (sugere tendências que os números não têm);
  - no admin, um "dashboard" com gráficos de barras por distrito e uma `DataTable` com um `Switch` "Ativo" por linha (suspender um escritório com um toque, sem dizer o que acontece aos clientes);
  - "Bloquear" num menu "⋮" com um `AlertDialog` "Tem a certeza?";
  - lembretes com contagem decrescente ("faltam 2 dias!") a vermelho.
- **O que tem de ficar evidente:**
  1. Os números do escritório leem-se **em funil**: dadas, escolhidas, confirmadas, acima do máximo, e cada um diz "de quantos" (sem percentagens que com 3 ofertas não querem dizer nada).
  2. O admin vê **contagens e escritórios, nunca pessoas**, e a única ação forte (suspender) diz antes o que acontece às ofertas dos clientes.
  3. O fusível é **raro e nota-se**: em normal é uma linha no fim da página; disparado, é o primeiro aviso.
  4. Bloquear pela ficha diz o que **se mantém** (pedidos em curso, acesso) com o mesmo peso do que pára.
  5. Os avisos do sino são frases fixas "{evento}: {tipo}", com data por extenso e sem nomes de clientes.

## Direção

- **Escolhida: "O livro de registo".** Os números são uma **faixa** (a das contagens do admin da 001: números em Source Serif `numero` 56, colunas iguais separadas por réguas verticais, réguas em cima e em baixo, sem cartões), lida da esquerda para a direita como um funil. Por baixo de cada número, o rótulo (`rotulo` `tintaMedia`) e, em `registo`, o "de quantos" ("de 12 dadas", "de 3 escolhidas"). O que não é contagem (tempo mediano, limites, estado da tarefa) fica em listas de definição com réguas. O admin é a mesma linguagem: faixa para o mercado, tabela com réguas para os escritórios, lista de definição para os limites.
- **Porquê:** é a forma que a app já usa para contagens (admin da 001), e o "de quantos" escrito faz a leitura que um gráfico faria, sem inventar tendência. Um mediador com 12 ofertas num mês não precisa de um gráfico; precisa de ver que 1 das 2 confirmadas ficou acima do máximo.
- **Descartadas:**
  1. **Grelha de cartões KPI com gráfico de linhas por semana** (a mais previsível). Teste de cara de IA: cartões iguais, ícones decorativos, gráfico sem dados suficientes.
  2. **Os números escritos numa frase** ("Nos últimos 30 dias, o escritório deu 12 ofertas; 3 foram escolhidas…"). Franca, mas não se compara de relance nem entre períodos, e a 1.3 fica um parágrafo de 5 linhas.

## Fixtures (renders e goldens)

- **Hoje:** 10 dez 2026, 15:04 (mediador e admin); 18 dez 2026 no sino do cliente.
- **Ribeira Seguros** (Ana Martins), últimos 30 dias (11 nov a 10 dez 2026): 12 ofertas dadas, 3 escolhidas, 2 confirmadas, 1 acima do máximo, tempo mediano 18 min. Últimos 7 dias (4 a 10 dez): 3, 1, 0, 0, 22 min (o caso "poucos dados"). As 5 ofertas da lista são as da 006b.
- **Mercado** (30 dias, todos os tipos e distritos): 38 publicações, 61 ofertas, 14 escolhas, 11 confirmações (7 dentro, 4 acima), 52 registos, 5 sem ofertas, 6 cancelados. Por distrito: Porto 14/25/6, Braga 9/15/3, Lisboa 8/12/3, Viana do Castelo 3/5/1, Bragança 2/2/0, Coimbra 2/2/1 (somam o total).
- **Escritórios aderentes** (as contagens somam o mercado):
  - Ribeira Seguros (Porto, ASF 407 285 113): 12 · 3 · 1 de 2 · 18 min · Ligado.
  - Gabinete de Mediação de Seguros Vale do Sousa & Filhos, Lda. (Porto, 512 004 871): 21 · 5 · 2 de 4 · 34 min · Ligado · **assinalado** (4 de 11 confirmações acima do máximo desde o início, 36%). É o escritório que o admin suspende.
  - Minho Seguros Mediação (Braga, 389 115 240): 16 · 4 · 0 de 3 · 41 min · Ligado.
  - Lisboa Riscos & Proteção, Mediação de Seguros (exemplo) (Lisboa, 600 123 457): 12 · 2 · 1 de 2 · 2 h 05 min · **Suspenso** a 2 dez 2026, 11:30.
  - Mediação Norte Exemplo (Viana do Castelo, 455 870 019): 0 · 0 · 0 de 0 · — · Desligado pelo escritório a 28 nov 2026.
- **Fusível disparado:** 20 publicações na última hora (o limite; a 21.ª é recusada), parado desde as 14:20, 6 recusadas. **(polimento)** Era "23": a contagem conta as publicações aceites, por isso nunca passa do limite (QA, R5).
- **Ficha:** Maria do Carmo Figueiredo (da 005a), Ativo desde 12 nov 2026, 3 pedidos em curso; bloqueada a 10 dez 2026, 15:20.

## Ecrãs

### 19. Os números do escritório [mediador; grupo novo em "As minhas ofertas", na página Pedidos públicos]

- **Onde:** na secção "As minhas ofertas" (006b), que passa a ter dois grupos (nível 4): **"Números do escritório"** e **"Ofertas"** (a tabela da 006b). Os números contam essas ofertas; ficam onde o mediador já as vê. O atalho da cabeça passa a "As minhas ofertas e os números · 5" (decisão 1).
- **Hierarquia:** 1.º os quatro números do funil; 2.º o tempo mediano; 3.º o período; 4.º as notas de apoio; 5.º a lista de ofertas.
- **Composição:**
  - Grupo "Números do escritório" (`rotulo` `tintaMedia`, régua `fino`).
  - A `s16`: `ChoiceField` "Período" (`colunaData` 248) com "Últimos 7 dias" / "Últimos 30 dias" (por omissão) / "Desde o início"; à direita, alinhado pelo fundo do campo, o intervalo em `registo` ("11 nov a 10 dez 2026"). Em compacto o intervalo desce para baixo do campo.
  - A `s16`: a **faixa** de 5 células (componente novo `StatCountStrip`, ver "Componentes"):
    | Número | Rótulo | Apoio (`registo`) |
    | --- | --- | --- |
    | 12 | Ofertas dadas | (nenhum) |
    | 3 | Escolhidas | de 12 dadas |
    | 2 | Confirmadas | de 3 escolhidas |
    | 1 | Acima do máximo | de 2 confirmadas |
    | 18 min | Tempo mediano | do resumo aberto à oferta enviada |
    O número em `numero` (56, tabular); a unidade ("min", "h") em `corpo` `tintaMedia` alinhada pela base. Duração: "18 min", "2 h 05 min", "3 dias" (acima de 48 h). Nunca percentagens nesta faixa.
  - A `s12`, apoio (`corpoPequeno` `tintaMedia`, `larguraLeitura`, `s8` entre notas):
    - "Contam todas as ofertas do período, também as de pedidos que já foram apagados. A lista por baixo mostra só as que ainda existem." (a retenção apaga as ofertas, os contadores ficam; sem esta frase, 12 contra 5 linhas parece um erro).
    - "Confirmar acima do máximo em mais de 30% das vezes, depois de 10 confirmações, fica assinalado à administração da plataforma." (decisão 4).
  - A `s32`, grupo "Ofertas · 5": "Das mais recentes. Não mostram quem foi escolhido nem porquê." e a tabela da 006b, sem mudanças.
- **Estados:**
  - **Normal** (30 dias): como acima.
  - **Poucos dados** (menos de 5 ofertas no período): a faixa igual e a 1.ª nota passa a ser "São só 3 ofertas: cada oferta muda muito estes números." (decisão 3).
  - **Período sem ofertas, com histórico:** a faixa com 0 e "—" no tempo mediano ("sem ofertas no período"), como a spec pede (números a 0, nunca linhas de pessoas).
  - **Nunca deu ofertas** (sem dados): a secção inteira é um estado vazio em `papel`, sem faixa de cinco zeros nem dois vazios seguidos: "Ainda não deu ofertas." (`corpoForte`) / "Abra um pedido público e carregue em «Dar oferta». As ofertas que der ficam aqui, com os números do escritório: escolhidas, confirmadas e o tempo até à oferta." (`corpo` `tintaMedia`) + a nota dos 30%. Desvio à spec ("números a 0") explicado na decisão 2.
  - **A carregar:** blocos `esqueleto` de 56 no lugar dos números, com os rótulos já escritos (como o admin da 001; nunca "0" provisório); `SkeletonRows` na lista.
  - **Erro:** no lugar da faixa, `InlineNotice` de erro "Não foi possível carregar os números. Tente de novo." + "Tentar de novo" (`refresh`). A lista carrega à parte e não é afetada.
  - **Offline:** `OfflineBar` "Sem ligação à internet. Está a ver os números e as ofertas carregados às 09:12; podem não estar atualizados."; na linha do grupo, `cloud_off` + "Números de 10 dez 2026, 09:12" em `registo`; "Alterar" do período desativado, com a razão "Sem ligação. Pode mudar o período quando a ligação voltar."
  - **Escolher o período:** lista de rádios ancorada ao campo (médio e largo) ou folha inferior "Período" (compacto), como o `ChoiceField` da 006a.
  - **Escritório suspenso** (D2 B, visto pelo mediador): a lista e os filtros dão lugar a um `InlineNotice` (`block`): **"A receção de pedidos públicos está suspensa."** / "Desde 10 dez 2026, 15:02. O escritório não vê pedidos novos nem pode dar ofertas, e não pode voltar a ligar. As ofertas que ainda não tinham sido escolhidas deixaram de estar disponíveis; se a receção for reativada, voltam nos pedidos que ainda aceitam escolhas. As escolhidas seguem: pode confirmar o prémio. Fale com a equipa do ProDossier." **(polimento:** a oração "se a receção for reativada…" é nova e segue a decisão de 10/12; era "Fale com a ProMediacao."; a marca na app é ProDossier, e "a equipa do" evita pôr um artigo feminino à frente do nome da app, que no resto da copy é "o ProDossier".**)** Sai "Alterar tipos e distritos". "As minhas ofertas" e os números continuam; as ofertas por escolher passam ao carimbo inativo `block` **"Já não disponível"** + "Desde a suspensão, a 10 dez 2026" **[contrato]**; a Escolhida mantém "Abrir o pedido". Na linha da conta (Clientes, 006a) o valor passa a carimbo inativo "Suspenso" sem "Alterar" (o "Suspensa" das notas da 006a passa a "Suspenso", para concordar com "Ligado"/"Desligado").

### 20. Ficha do cliente: "Bloquear cliente" [mediador; evolução da ficha da 002]

- **Onde:** um bloco no fim da ficha, depois de "Pedidos deste escritório", com o mesmo desenho dos blocos "Bloquear este cliente" (resumo, 006b) e "Recusar o pedido": régua `fino`, `s48` antes, frase em `corpo` `tintaMedia` (`larguraLeitura`), `SecondaryButton` perigo. Nunca na cabeça, ao lado de "Novo pedido" (a ação principal).
- **Copy do bloco:** "Se este cliente usar os pedidos de forma abusiva, pode bloqueá-lo. Os pedidos em curso e o acesso aos dados mantêm-se." + **"Bloquear cliente"**.
- **Confirmação** (`ConfirmSheet`: folha inferior em compacto, diálogo de 480 em médio e largo; segura primeiro):
  - Título: **"Bloquear Maria do Carmo Figueiredo?"** (o nome quebra; o mediador já sabe quem é, ao contrário do resumo).
  - "Deixa de lhe poder fazer pedidos a este escritório. Se tentar, vê «Este escritório não está a aceitar novos pedidos seus neste momento.»"
  - "Os pedidos públicos que publicar a partir de agora deixam de lhe aparecer. Os que já lhe aparecem, e as ofertas já dadas, continuam como estão." **(polimento:** é a frase que a app já usa. A do gate dizia "Se lhe deu ofertas em pedidos públicos, deixam de poder ser escolhidas", o que deixou de ser verdade com a decisão do lead de 10/12: o bloqueio só vale para os pedidos publicados depois. Comparar a lista antes e depois ligaria a pessoa ao resumo, e isso é a fuga 6.2. A frase nova diz o que acontece sem prometer nada sobre as ofertas já dadas: continuam como estão, e isso é verdade mesmo que outro bloqueio, feito pelo resumo, as tenha tornado indisponíveis. Não diz quais são: 6.2.**)**
  - "Os pedidos em curso e o acesso aos dados mantêm-se. Não fica escrito o motivo, e o cliente não sabe que foi bloqueado. Só vale para este escritório."
  - "Cancelar" | "Bloquear" (destrutivo).
- **Estados:** "A bloquear…" (spinner no botão, "Cancelar" desativado); erro dentro do diálogo "Não foi possível bloquear. Nada foi alterado. Tente de novo." e o botão passa a "Tentar de novo"; offline: o botão desativado com "Sem ligação. Pode bloquear quando a ligação voltar." (e "Novo pedido" também desativado).
- **Bloqueado:**
  - No sítio onde se carregou (o diálogo fecha lá em baixo): o bloco passa a `block` + **"Bloqueou este cliente a 10 dez 2026, 15:20."** (`corpoForte`) / "Ao desbloquear, volta a poder fazer-lhe pedidos, e os pedidos públicos que publicar voltam a aparecer-lhe." (vale para os que publicar depois de desbloquear; os publicados durante o bloqueio continuam escondidos, e um bloqueio escondido feito pelo resumo continua: QA R3, aceite, porque revelá-lo seria a fuga 6.2) + `SecondaryButton` **"Desbloquear"** (contorno normal: desfazer não é perigoso). Fundo `realce` que desvanece. Sem toast.
  - Na cabeça, por baixo do carimbo "Ativo" (a concessão não muda, por isso não há segundo carimbo): linha de estado `block` `tintaTenue` + "Bloqueado por este escritório a 10 dez 2026, 15:20" / "Não lhe pode fazer novos pedidos. Os pedidos em curso e o acesso aos dados continuam." É o que um colega vê ao abrir a ficha depois.
  - "Desbloquear": sem confirmação (como na 006b: não tem consequências para ninguém; fica auditado); "A desbloquear…" no botão; depois o bloco volta ao normal.
- **Bloqueado antes pelo resumo (6.2):** a ficha **não** mostra o bloqueio (não pode revelar quem publicou). Se o mediador carregar "Bloquear cliente", o servidor junta os dois num só e a ficha passa a "Bloqueado" **[contrato]**. Ver o risco 1 e a decisão 5.

### 21. Admin: "Pedidos públicos" [admin; página nova a partir da Plataforma]

- **Entrada:** na Plataforma (001), por baixo da faixa de contagens e da nota de privacidade, uma linha `entrada-pp` (a mesma da entrada do mediador em Clientes): **"Pedidos públicos"** + "4 escritórios aderentes · 38 publicações nos últimos 30 dias" + `TextAction` "Ver pedidos públicos" com seta. Com o fusível disparado, o apoio passa a `warning_amber` "Publicações paradas pelo limite global" **[contrato]**.
- **Sino no admin:** o separador "Administração" ganha o `NotificationBell` à esquerda de "Sair" (hoje o admin só tem "Sair"). É a única forma de o aviso do fusível (4.4) chegar sem o admin abrir a página.
- **Hierarquia:** 1.º os avisos (fusível disparado, escritório assinalado); 2.º o mercado em números; 3.º os escritórios aderentes, com a ação Suspender; 4.º os limites e a tarefa agendada.
- **Composição (largo, moldura 1040; telemóvel empilha, não esconde):**
  - Voltar "Plataforma". Título **"Pedidos públicos"**; identificação: "Números do mercado e escritórios aderentes. Só contagens: nunca resumos, ofertas, pedidos, nomes de pessoas nem emails."
  - **Avisos** (`InlineNotice`, `larguraLeitura`, a `s32`, `s16` entre eles; ficam até deixarem de ser verdade):
    - Fusível disparado (`warning_amber`): **"As publicações estão paradas pelo limite global."** / "Desde as 14:20: 20 publicações na última hora, com o limite em 20. As seguintes são recusadas com «De momento não é possível publicar. Tente mais tarde.» e nada é criado. Volta sozinho quando a última hora baixar das 20." / "Recusadas desde as 14:20: 6." + `TextAction` "Ver limites" (âncora). O mesmo para registos ("Os registos estão parados…", limite 60).
    - Escritório assinalado (`warning_amber`): **"1 escritório assinalado: confirmações acima do máximo."** / "Mais de 30% das confirmações acima do máximo da oferta, depois de pelo menos 10. Não tem efeito automático: decide se suspende." + "Ver o escritório" (âncora para a linha). Desaparece quando o escritório está suspenso.
  - **Período** (`ChoiceField`, `colunaData`) + intervalo em `registo`. Vale para toda a página (mercado e escritórios); os limites são sempre "na última hora".
  - **Secção "Mercado":** filtros Tipo e Distrito (`ChoiceField`, "Todos"); faixa de 4: **Publicações 38 · Ofertas 61 · Escolhas 14 · Confirmações 11** ("4 acima do máximo" em `registo`); lista de definição (`larguraLeitura`): "Registos de clientes 52" (com "Não se dividem por tipo nem por distrito."), "Confirmadas dentro do intervalo 7", "Confirmadas acima do máximo 4", "Terminaram sem ofertas 5", "Cancelados pelo cliente 6"; grupo **"Por distrito"** ("6 de 20 com publicações"): tabela Distrito | Publicações | Ofertas | Escolhas (`colunaNatureza` 120 cada, números alinhados à direita), só os distritos com publicações, do maior para o menor. Em compacto, cada distrito numa linha com "14 publicações · 25 ofertas · 6 escolhas".
  - **Secção "Escritórios aderentes · 5":** apoio "Contagens do período escolhido. A marca «Assinalado» conta desde o início: mais de 30% das confirmações acima do máximo, depois de pelo menos 10." / "Suspender pára a receção de imediato e fica registado quem e quando, sem motivo escrito."
    - Tabela (largo): **Escritório** (nome `corpoForte`, quebra e nunca corta; distrito e n.º ASF em `registo`; tipos e n.º de distritos em `corpoPequeno` `tintaMedia`) | **Ofertas** | **Escolhidas** | **Acima do máx.** ("1 de 2") | **Mediana** ("18 min") (`colunaNatureza`, à direita) | **Pedidos públicos** (`colunaAcao`: "Ligado" + "Desde 3 dez 2026" + `TextAction` "Suspender"; "Desligado" + "Desde 28 nov 2026" + "Suspender"; carimbo inativo `block` **"Suspenso"** + "A 2 dez 2026, 11:30" + "Reativar").
    - **Assinalado:** por baixo do nome, `warning_amber` em `estadoPendente` + "**Assinalado.** Acima do máximo em 4 de 11 confirmações (36%), desde o início." (`corpoPequeno`, texto a `tinta`; a cor só no ícone).
    - Médio e compacto: Escritório | Pedidos públicos; as 4 contagens descem para uma lista de definição 2 × 2 dentro da linha (rótulo por cima).
    - Inclui os escritórios desligados por eles próprios: suspender também impede que voltem a ligar (4.2).
  - **Suspender** (`ConfirmSheet`):
    - Título: **"Suspender o escritório Gabinete de Mediação de Seguros Vale do Sousa & Filhos, Lda.?"** (regra dos nomes: "o escritório {nome}").
    - "Os mediadores deixam de ver pedidos públicos e de dar ofertas, de imediato, e não podem voltar a ligar."
    - "As 3 ofertas do escritório que ainda não foram escolhidas passam a «Já não disponível» para os clientes. As escolhas em curso seguem: o escritório ainda pode confirmar o prémio." (o número é **[contrato]**; sem ele, "As ofertas do escritório que ainda não foram escolhidas…")
    - "Fica registado quem suspendeu e quando. Pode reativar a qualquer momento."
    - "Cancelar" | "Suspender" (destrutivo). "A suspender…"; erro dentro do diálogo "Não foi possível suspender. Nada foi alterado. Tente de novo."
    - Depois: na linha, o carimbo "Suspenso" + "A 10 dez 2026, 15:02" + "Reativar", com `realce` que desvanece. O aviso "assinalado" sai. Sem toast.
  - **Reativar** (`ConfirmSheet`), com três parágrafos, como "Suspender":
    - **"Reativar o escritório {nome}?"**
    - "Os mediadores voltam a ver os pedidos públicos dos tipos e distritos que tinham escolhido e a poder dar ofertas."
    - "As ofertas que ainda não tinham sido escolhidas voltam a estar disponíveis nos pedidos que ainda aceitam escolhas."
    - "Fica registado quem reativou e quando."
    - "Cancelar" | "Reativar" (cheio: desfazer não é destrutivo).
    - **(polimento:** o gate dizia "As ofertas que passaram a «Já não disponível» não voltam". O Henrique decidiu a 10/12 que voltam, mantendo a regra da 006b. A app já diz "As ofertas que ainda não tinham sido escolhidas, e cujo pedido ainda recebe escolhas, voltam a estar disponíveis. Fica registado quem reativou e quando." A frase de cima diz o mesmo sem a oração intercalada, e o registo passa a parágrafo próprio, como no "Suspender". Ver o achado P12.**)**
  - **Secção "Limites e tarefa agendada"** (lista de definição): apoio "Os limites mudam na configuração da plataforma, sem ecrã nesta fase."
    - Publicações: `check_circle_outline` "A funcionar" / "3 na última hora · limite 20". Disparado: `warning_amber` ocre "**Paradas desde as 14:20**" / "20 na última hora · limite 20 · 6 recusadas".
    - Registos de clientes: o mesmo com limite 60.
    - Consultas de resumos: `info_outline` "1 escritório limitado no período: Ribeira Seguros, 1 vez" / "a 10 dez 2026, 11:47 · limite 300 por hora, por escritório" (4.4 e 5.2). Nenhum: "Nenhum escritório limitado no período".
    - Tarefa agendada: "Sem falhas nas últimas 24 h" / "Última corrida a 10 dez 2026, 15:00 · de 15 em 15 min". Com falhas: `warning_amber` "2 falhas nas últimas 24 h" / "Repete na corrida seguinte; nada fica a meio." (a falha só chega ao admin como contador, spec "Estados a cobrir") **[contrato]**.
- **Estados:**
  - **Vazio:** faixa e lista a 0, sem "Por distrito"; "Ainda sem escritórios aderentes." / "Os escritórios ligam-se em Clientes, «Receber pedidos públicos». Aparecem aqui a partir daí, com as suas contagens."
  - **A carregar:** blocos de 56 na faixa com os rótulos; `SkeletonRows` na tabela e na lista dos limites.
  - **Erro:** por secção, no sítio ("Não foi possível carregar os números do mercado. Tente de novo." / "…os escritórios…") com "Tentar de novo".
  - **Offline:** faixa "Sem ligação à internet. Está a ver os números carregados às 15:04; podem não estar atualizados. Suspender e reativar ficam disponíveis quando a ligação voltar."; "números de 10 dez 2026, 15:04" junto ao intervalo; "Suspender"/"Reativar" e os filtros desativados, com a razão por baixo da tabela.
  - **Sem permissão** (mediador ou cliente no endereço do admin): página com o separador do próprio perfil, **"Esta página não está disponível"** / "Pode ter seguido uma ligação antiga ou que não é para a sua conta." + `SecondaryButton` "Ver os seus clientes" ("Ver os seus pedidos" no cliente). Não diz que é do admin.
  - **Conteúdo longo:** nomes de escritório quebram em 2 a 3 linhas (nunca reticências: o admin tem de saber quem suspende); lista de escritórios paginada a 25 com "Mostrar mais"; "Por distrito" mostra só os distritos com publicações.

### 22. Sino: avisos novos [mediador, cliente, admin]

O `NotificationBell` e a folha da 002 sem mudanças:
- linha com marca por ler;
- frase em `corpoForte` (depois de lida, a 400 `tintaMedia`);
- corpo, quando existe, em `corpoPequeno` `tintaMedia` por baixo;
- "Por ler · {data, hora}" em `registo`;
- `chevron_right`.

Frases fixas, padrão **"{evento}: {tipo}"**, datas por extenso. Nunca levam nomes de clientes, valores, o distrito do cliente (no lado do cliente) nem contagens decrescentes.

**(polimento)** As frases e os corpos são os que o servidor grava (`04-plan-006c.md`, "6. Sino") e a app mostra. Os corpos não estavam no gate e ficam, porque dizem o passo seguinte sem repetir o título. A única frase que muda é a do fusível (ver a nota por baixo da tabela).

| Para | Quando | Frase | Corpo | Abre |
| --- | --- | --- | --- | --- |
| Mediador (cada um do escritório) | Lote horário (D1 B, 1.6), à hora certa, só se houve pedidos novos elegíveis | "3 novos pedidos públicos nos seus tipos e distritos" / "1 novo pedido público nos seus tipos e distritos" | (nenhum) | Pedidos públicos (lista) |
| Mediador | 24 h úteis antes do fim dos 3 dias úteis (1.3), 1 vez | "Pedido por confirmar até 10 dez 2026: Automóvel, Braga" | (nenhum) | O pedido nascido da escolha |
| Mediador | Escritório suspenso | "A receção de pedidos públicos foi suspensa pela administração" (decisão 6) | "O escritório não vê pedidos novos nem pode dar ofertas. As escolhas em curso seguem: pode confirmar o prémio." | Pedidos públicos |
| Mediador | Escritório reativado | "A receção de pedidos públicos foi reativada pela administração" | "O escritório volta a ver os pedidos públicos dos tipos e distritos escolhidos e a poder dar ofertas." | Pedidos públicos |
| Cliente | Fecho com ofertas (1.1), 1 vez | "Pedido público fechado, com 3 ofertas: Automóvel" ("com 1 oferta" no singular) | "Escolha uma oferta até 19 dez 2026." | O pedido público |
| Cliente | Fecho sem ofertas (1.1), 1 vez | "O seu pedido público terminou sem ofertas: Automóvel" | "Pode fazer um novo pedido público." | O pedido público |
| Cliente | 7 dias antes do fim da escolha (1.2) | "Escolha uma oferta até 19 dez 2026: Automóvel" | (nenhum) | O pedido público |
| Cliente | 24 h antes do fim da escolha (1.2) | "Último dia para escolher uma oferta: Automóvel" | "O prazo termina a 19 dez 2026, às 09:20." | O pedido público |
| Cliente | 14 dias sem escolha (1.4) | "O seu pedido público terminou sem escolha: Automóvel" | "Pode fazer um novo pedido público." | O pedido público |
| Cliente | Uma oferta passa a "Já não disponível" (suspensão D2 B ou bloqueio pelo resumo) | "Uma oferta deixou de estar disponível: Automóvel" (sem escritório nem motivo; decisão 7) | "Abra o pedido para ver as ofertas que pode escolher." | O pedido público (a folha com o carimbo da 006b) |
| Admin | Fusível disparado (5.1), no máximo 1 por hora | "Publicações paradas pelo limite global: 20 na última hora" · "Registos parados pelo limite global: 60 na última hora" **(polimento)** | "As publicações novas são recusadas até a contagem da última hora baixar." / "Os registos novos são recusados até a contagem da última hora baixar." | Pedidos públicos (admin), em Limites |
| Admin | Um escritório limitado nas consultas (4.4, 5.2) | "Ribeira Seguros atingiu o limite de consultas (300 por hora)" | "Não tem efeito nos outros escritórios. Volta sozinho quando a última hora baixar." | Pedidos públicos (admin), em Limites |

- **Fusível: "20 na última hora", e não "mais de 20"** **(polimento, QA R5)**. O fusível aceita a 20.ª publicação e recusa a 21.ª, por isso a contagem da última hora nunca passa de 20 e "mais de 20" é falso. O servidor ainda grava "mais de": achado P13, dono supabase-dev.
- **Reativar não avisa o cliente.** Quando o escritório é reativado, a oferta volta a aparecer na folha da 006b sem notificação. Está em DECISÕES EM ABERTO do handoff do polimento.

- **Porque "Escolha uma oferta até 19 dez 2026" e não "Faltam 7 dias":** a notificação pode ser lida dias depois; uma data não fica errada.
- **Hora do lote:** a hora da notificação é a hora certa do lote (15:00), nunca a de um pedido. O lote não diz tipos nem distritos: o mediador vê-os na lista.
- O lembrete ao escritório leva o prazo na frase (sem valores nem nome), porque é a única coisa que o mediador precisa de saber antes de abrir.

## Componentes (para o flutter-dev)

- **Novo: `StatCountStrip`** (`lib/core/widgets/`): a faixa de contagens da 001 generalizada (hoje está desenhada dentro do ecrã do admin). Recebe células `{valor, unidade?, rotulo, apoio?}` ou `loading`. Largo: colunas iguais com réguas verticais; médio, com 5 células: 4 em colunas e a 5.ª numa linha por baixo; compacto (ou quando uma coluna fica abaixo de 128 por escala de texto): empilhadas, número numa caixa mínima de `s72` + `s32` e rótulo/apoio ao lado, alinhados pela base. A carregar: bloco `esqueleto` de 56 por número, rótulos visíveis. A leitura de ecrã lê cada célula como uma frase ("3 escolhidas, de 12 dadas"). O admin da 001 passa a usar o mesmo widget.
- **Novas peças de ecrã:** `OfficeStatsGroup` (grupo "Números do escritório" em `MyOffersSection`), `AdminPublicRequestsPage` (secções Mercado, Escritórios aderentes, Limites), `SuspendOfficeSheet` / `ReactivateOfficeSheet` (`ConfirmSheet`), `ClientBlockBlock` na ficha (bloco + `ConfirmSheet`), linha de estado de bloqueio na cabeça da ficha, a entrada "Pedidos públicos" na Plataforma, e `NotificationBell` no separador do admin.
- **Reutilizar sem mexer:** `ChoiceField`, `InlineNotice`, `ConfirmSheet`, `StatusStamp` (inativo, `block`), `RuledList`/tabela com réguas, `SkeletonRows`, `OfflineBar`, `SecondaryButton` (perigo e normal), `TextAction`, `NotificationBell`, a linha `entrada-pp` da 006a, as listas de definição da 006a.

## Tokens

- **Nenhum token novo.** Usados: `AppType.numero` (56), `rotulo`, `registo`, `corpoPequeno`, `subtitulo`; `AppSize.colunaData` (período, filtros, rótulos das listas de definição), `colunaNatureza` (colunas numéricas), `colunaAcao` (estado do escritório), `larguraLeitura`, `larguraLista`, `alvoMinimo`, `alvoPrincipal`, `iconePequeno`; `AppStroke.fino` e `seccao`; `AppSpace` s4 a s72; cores `tinta`, `tintaMedia`, `tintaTenue`, `regua`, `realce`, `esqueleto`, `estadoPendente`, `estadoInativo`, `erro`.
- **Extensões de uso (D9 aprovada; acrescentadas ao `DESIGN.md` no polimento de 10/12):**
  1. `StatusStamp` inativo com `block` para **"Suspenso"** (escritório, admin e linha da conta) e **"Já não disponível"** (oferta, do lado do mediador). O carimbo continua a ser só para estados.
  2. **Números alinhados à direita** em colunas só numéricas (admin: Por distrito, Escritórios aderentes), com cabeçalho também à direita. Primeira tabela numérica da app; as outras continuam alinhadas à esquerda.

## Responsividade

| Ecrã | Compacto (< 640) | Médio (640 a 1100) | Largo (> 1100) |
| --- | --- | --- | --- |
| Números do escritório | faixa empilhada (5 linhas); período a toda a largura, intervalo por baixo | 4 colunas + tempo mediano numa linha; período e intervalo lado a lado | 5 colunas em 1040 |
| Ficha: Bloquear | bloco no fim, botão a toda a largura; `ConfirmSheet` em folha inferior, botões empilhados ("Cancelar" em cima) | bloco no fim; diálogo de 480, botões lado a lado | igual ao médio |
| Admin (desktop e um tamanho pequeno) | tudo empilhado: faixa em linhas, filtros lado a lado, distritos e escritórios em linhas com a lista 2 × 2 | (não desenhado: o admin é desktop e pequeno; segue o compacto na tabela de escritórios e o largo no resto) | moldura 1040; tabela de 6 colunas |
| Sino | página inteira | folha lateral 440 | folha lateral 440 |

Teclado: a ordem de Tab segue a leitura (período → números (só leitura, sem foco) → lista); em Escritórios aderentes, cada linha tem um só alvo ("Suspender"/"Reativar"); Esc fecha os diálogos e devolve o foco ao botão de origem; o foco inicial do diálogo fica no título.

## Matriz de estados

| Ecrã | Populado | Vazio | A carregar | Erro | Offline | Desativado / limites |
| --- | --- | --- | --- | --- | --- | --- |
| Números do escritório | 30 dias; poucos dados (7 dias) | nunca deu ofertas: frase; período sem ofertas: zeros e "—" | blocos 56 + rótulos; skeleton na lista | no lugar da faixa, "Tentar de novo" | faixa + "Números de {data}" + período desativado com a razão | escritório suspenso: aviso no lugar da lista; ofertas "Já não disponível" |
| Ficha: Bloquear | bloco no fim | n/a | (ficha da 002) | no diálogo, "Tentar de novo" | botão desativado com a razão | bloqueado: linha na cabeça + "Desbloquear" |
| Admin | mercado, distritos, 5 escritórios, limites | "Ainda sem escritórios aderentes." + zeros | blocos 56; skeleton nas tabelas | por secção, "Tentar de novo" | faixa; Suspender/Reativar e filtros desativados com a razão | fusível disparado; assinalado; "A suspender…"; erro no diálogo; sem permissão |
| Sino | as frases da tabela | (002) | (002) | (002) | (002) | n/a |

## Motion

| Elemento | Gatilho | Duração / curva (token) |
| --- | --- | --- |
| Números ao mudar de período | escolher outro período | os valores trocam em fade `base`, `mudar`; nada conta nem sobe (regra da 001: sem contagem animada) |
| Números a chegar | dados chegam | blocos de skeleton (`pulsar`) dão lugar ao número em opacidade `base`, `entrar` |
| `ConfirmSheet` (bloquear, suspender, reativar) | toque | diálogo `base`, `entrar`, escala `escalaDialogo` 0.98 → 1; folha inferior `lento`, `entrar` |
| "Bloquear" / "Suspender" | toque | rótulo para "A bloquear…" / "A suspender…" em fade `rapido` |
| Bloco bloqueado / linha suspensa | servidor confirma | carimbo e texto trocam em fade `base`, `mudar`; fundo `realce` que desvanece em `AppMotion.realce` (1600), `sair`; uma vez |
| Linha de estado na cabeça da ficha | servidor confirma | opacidade + altura `base`, `entrar` |
| Aviso do fusível (com a página aberta) | o servidor avisa | `base`, `entrar`; não desliza nem pisca |

Com "reduzir movimento", corte seco; o realce fica estático e sai sem transição. Nenhuma informação existe só em movimento.

## Copy final

- **Fixas:** "Números do escritório"; "Ofertas dadas" / "Escolhidas" / "Confirmadas" / "Acima do máximo" / "Tempo mediano"; "de {n} dadas", "de {n} escolhidas", "de {n} confirmadas" (número e palavra com espaço que não quebra); "do resumo aberto à oferta enviada"; "Últimos 7 dias" / "Últimos 30 dias" / "Desde o início".
- **Vocabulário:** "Suspender" / "A suspender…" / "Suspenso"; "Reativar" / "A reativar…"; "Bloquear cliente" / "A bloquear…" / "Bloqueou este cliente a {data}" / "Desbloquear"; "Assinalado"; "Já não disponível"; "limite global"; "Tentar de novo".
- **Proibido:** "KPI", "desempenho", "taxa de conversão", "ranking", "melhor escritório", percentagens na faixa do mediador, cor nos números, "Tem a certeza?".
- **Desvios à spec (para o gate):**
  - Estados "Vazio": quando o escritório nunca deu uma oferta, uma frase em vez de cinco zeros (decisão 2). Com histórico, zeros.
  - 4.4 da spec geral: "Fale com a ProMediacao." passa a "Fale com a equipa do ProDossier." **(polimento: a marca na app é ProDossier; achado P11)**.
  - A notificação de suspensão ao mediador (decisão 6) e a de oferta "Já não disponível" ao cliente (decisão 7) não estão escritas na spec.

## Acessibilidade

- Cada célula da faixa é um só nó de leitura ("12 ofertas dadas"; "1 acima do máximo, de 2 confirmadas"; "Tempo mediano 18 minutos, do resumo aberto à oferta enviada"); o "—" lê-se "sem valor".
- A tabela do admin tem cabeçalhos de coluna reais; "1 de 2" lê-se "1 de 2 confirmações".
- "Assinalado" lê-se como texto antes da frase, nunca só pelo ícone ocre.
- Os botões desativados ("Bloquear cliente", "Suspender", "Alterar" do período) têm a razão como descrição.
- Contraste: `registo` `tintaTenue` 5.2 sobre `papel`; `estadoPendente` só no ícone; texto do aviso a `tinta` sobre `realce` (13.5).

## Teste de cara de IA

- Sem cartões, sem gráficos, sem ícones em círculos, sem setas de tendência, sem cores nos números: a faixa é a da 001, com réguas.
- O admin não tem `DataTable` com `Switch`: suspender é uma ação de texto que abre uma confirmação com as consequências.
- Uma ação principal por ecrã: no mediador e no admin não há botão cheio novo (Suspender e Bloquear são confirmações de ações de linha); na ficha mantém-se "Novo pedido".

## O que depende do contrato 006c1

Os nomes das funções ficam por preencher até o `04-plan-006c.md` ("Contrato 006c1") estar escrito. O desenho precisa de:

1. **Números do escritório** por período (7 dias, 30 dias, tudo): ofertas dadas, escolhidas, confirmadas, confirmadas acima do máximo, tempo mediano (minutos), e o intervalo de datas do período. Só do escritório de quem pede.
2. **Mercado** por período, tipo e distrito: publicações, ofertas, escolhas, confirmações dentro e acima, registos (sem tipo nem distrito), sem ofertas, cancelados; e por distrito (publicações, ofertas, escolhas).
3. **Escritórios aderentes** (incluindo desligados e suspensos): nome, distrito, n.º ASF, tipos, n.º de distritos, estado (ligado/desligado/suspenso) e desde quando, as 4 contagens do período, e a marca "assinalado" (contagem e total desde o início).
4. **Suspender / reativar**: o número de ofertas por escolher que passam a "Já não disponível" (para a frase do diálogo; opcional), a data de suspensão devolvida, e o que acontece a essas ofertas ao reativar. **Resolvido:** voltam a estar disponíveis nos pedidos que ainda aceitam escolhas (decisão do Henrique de 10/12, regra da 006b); a frase do diálogo foi acertada no polimento.
5. **Fusível e limites**: publicações e registos na última hora, limites em vigor, desde quando está parado, recusas desde então; escritórios limitados nas consultas no período (nome, vezes, última).
6. **Tarefa agendada**: última corrida e falhas nas últimas 24 h.
7. **Bloqueio pela ficha**: bloquear, desbloquear e o estado (com data) no carregar da ficha, sem revelar um bloqueio feito pelo resumo (6.2).
8. **Estado da oferta do lado do mediador**: um estado "já não disponível" (por suspensão) em "As minhas ofertas", distinto de "Enviada".
9. **Notificações**: tipos novos (lote horário com a contagem; lembrete ao escritório com o prazo; fecho, lembretes e fim ao cliente; oferta indisponível ao cliente; fusível e limite de consultas ao admin; suspensão/reativação ao mediador, se a decisão 6 for A) e a ligação de cada uma ao ecrã de destino.

## Renders

Em `renders/006c/`: 91 PNG + o storyboard `fluxo-006c.png` (mediador e sino nos três tamanhos; admin em desktop e telemóvel). HTML em `renders/src/` (`mediador-numeros.html`, `admin-pp.html`, `sino-006c.html`, `fluxos-006c.html`, `numeros.css`, `numeros.js`), lista em `src/shots-006c.js`. Gerar de novo: `node docs/features/006-pedido-publico/renders/src/shoot.js 006c [nomes]`.

**Regenerados no polimento (10/12)**, só os PNG que mudaram de copy:
- `numeros-suspenso*`: "Fale com a equipa do ProDossier." e a oração sobre a reativação;
- `ficha-bloquear*`, `ficha-a-bloquear*` e `ficha-erro-bloquear*`: a frase dos pedidos públicos, que agora só vale para os publicados a partir de agora;
- `admin-pp-reativar*`: as ofertas voltam, e o registo passa a parágrafo próprio;
- `admin-pp-fusivel*`: 20 em vez de 23;
- `sino-admin*`: "20 na última hora" e os corpos;
- `sino-cliente*`: os corpos e o colofão da Joana Rebelo Antunes, em vez da Maria do Carmo;
- `fluxo-006c`.

Fontes alteradas: `src/mediador-numeros.html`, `src/admin-pp.html` e `src/sino-006c.html`. O `colofao.js` partilhado da 002 ficou como estava: o sino da cliente chama `P6.colofaoJoana()`, como já fazem `escolher.html` e `formulario.html`.

**Não renderizado** (descrito acima ou igual a ecrãs aprovados): o período sem ofertas com histórico (zeros e "—"); "A desbloquear…"; a linha da conta "Suspenso" em Clientes (texto da 006a com o carimbo); o médio do admin; a carregar e erro do sino (002); a escala de texto 1.3 (fica para os goldens do polimento).

## Decisões do gate 2 da 006c2 (aprovadas a 10/12: todas A)

1. **Onde vivem os números do escritório.**
   - **A) grupo "Números do escritório" dentro de "As minhas ofertas", por cima da lista** (`numeros-desktop`). Recomendado: os números contam essas ofertas, e o mediador já lá vai.
   - B) secção própria "Os números do escritório" antes de "As minhas ofertas". Contra: a página fica com 3 secções e os números separados das ofertas que contam.
   - C) linha no grupo da conta, com página própria. Contra: mais uma página e mais um passo para uma coisa que se vê de relance.
2. **Escritório que nunca deu uma oferta.**
   - **A) uma frase ("Ainda não deu ofertas…") em vez da faixa** (`numeros-sem-dados`). Recomendado: cinco zeros de 56 ocupam um ecrã de telemóvel inteiro sem dizer nada. Os zeros ficam para um período sem ofertas, quando há histórico.
   - B) zeros sempre, como a spec escreve.
3. **Poucos dados.**
   - **A) a faixa igual, com a nota "São só {n} ofertas: cada oferta muda muito estes números." abaixo de 5 ofertas no período** (`numeros-poucos`). Recomendado: diz a verdade sem esconder nada.
   - B) esconder o tempo mediano abaixo de 3 ofertas. Contra: esconde um número que é do próprio escritório.
   - C) nada. Contra: "0 de 1 escolhida" lido como mau resultado.
4. **Dizer ao mediador a regra dos 30%.**
   - **A) sim, como nota fixa por baixo dos números.** Recomendado: franca e preventiva; o escritório sabe o que o admin vê antes de ser assinalado.
   - B) não; só o admin a conhece. Contra: a marca aparece ao admin sem o escritório saber que existe.
5. **Bloqueio pela ficha e pedidos públicos (ver risco 1).**
   - **A) o desenho como está (a confirmação não diz quais pedidos públicos nem quais ofertas; "As minhas ofertas" não muda de carimbo por causa de um bloqueio) e o lead decide com o pm/supabase-dev se o servidor aplica o bloqueio só aos pedidos publicados depois.** Recomendado.
   - B) mostrar ao mediador as ofertas que ficaram indisponíveis pelo bloqueio. Contra: liga a pessoa ao resumo (6.2).
6. **Avisar os mediadores quando o escritório é suspenso ou reativado.**
   - **A) sim, no sino** ("A receção de pedidos públicos foi suspensa pela administração"). Recomendado: senão descobrem ao abrir a página, e podem ter uma escolha por confirmar.
   - B) não; só o aviso na página.
7. **Avisar o cliente de uma oferta "Já não disponível".**
   - **A) sim, a mesma frase para suspensão e bloqueio, sem escritório nem motivo.** Recomendado: o cliente pode estar a decidir entre essas ofertas; a folha da 006b já mostra o carimbo com o nome, por isso a notificação não revela mais.
   - B) só por suspensão. Contra: dois casos iguais para o cliente tratados de forma diferente.
   - C) nunca; vê-se ao abrir. Contra: os lembretes já o trazem à app, mas pode escolher tarde.
8. **Admin: página própria ou secções na Plataforma.**
   - **A) página "Pedidos públicos" com a entrada na Plataforma** (`admin-plataforma-desktop`, `admin-pp-completo-desktop`). Recomendado: a Plataforma continua a ser contas (escritórios e mediadores); o mercado tem filtros próprios e 3 secções.
   - B) as 3 secções no fim da Plataforma. Contra: uma página de 4 secções com dois períodos diferentes.
9. **Regras para o `DESIGN.md` (no polimento, se aprovadas):** `StatCountStrip` como componente partilhado; carimbos "Suspenso" e "Já não disponível"; números à direita em colunas numéricas; padrão de frase do sino "{evento}: {tipo}" com datas e sem contagens decrescentes.
   - **A) acrescentar depois do gate** (recomendado); B) deixar só neste ficheiro.
