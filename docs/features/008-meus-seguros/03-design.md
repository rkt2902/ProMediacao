# 03 Design: 008 Os meus seguros

Fonte: `02-spec.md` (gate 1: D1 B, D2 A, D3 A; lead: D4 A, D5 A, D6 A). Renders em `renders/` (índice em `renders/README.md`). Dados fictícios: hoje é 16 dez 2026; cliente Maria do Carmo Figueiredo com 5 seguros (Automóvel/Fidelidade a 9 jan 2027, Multirriscos Habitação/Ageas a 3 fev 2027, Saúde/Médis a 1 abr 2027, Acidentes de Trabalho (prémio variável)/"Outra" a 30 jun 2027, Pets/Allianz a 4 dez 2026, já passada).

## Classificação e diagnóstico

- **Classificação:** preservação com um ecrã novo. É a identidade que já existe (papel e tinta, separador, réguas, colofão), aplicada a um objeto novo. Não há redesenho de nada da 005a/006/007a; só três pontos de ligação nesses ecrãs.
- **Tarefa principal:** "saber o que renova primeiro e decidir com tempo", e, antes disso, "registar um seguro em menos de um minuto".
- **O que falharia com o default:** cartões por seguro com contagem decrescente colorida (urgência permanente, contra "calma"), um calendário a dominar o formulário (difícil para clientes mais velhos) e um "Pedir propostas" cheio a tinta, que empurra a mudar de seguro (contra a regra ASF de neutralidade).

## Direção

- **Escolhida: "livro de renovações".** Uma lista com réguas, ordenada pela data, agrupada pela janela em que os avisos chegam: "Renovam nos próximos 60 dias", "Renovam mais tarde", "Data a atualizar". A urgência diz-se pela posição e pelo grupo, não pela cor: dentro dos 60 dias a frase "Renova em 24 dias" vai a 600 com `schedule`; a data passada leva `warning_amber` a `estadoPendente` e a palavra. Nada no ecrã é cheio a tinta além de "Adicionar seguro": "Novo pedido" é sempre contorno (neutralidade).
- **Porquê:** os grupos repetem a regra do servidor (avisos a 60 e 30 dias), por isso a cliente percebe porque é que um seguro está "em cima" sem ler uma explicação; e as réguas são a forma de lista da app (regra 5 da assinatura).
- **Descartadas:**
  1. *Cartões por seguro* com ícone do tipo e contagem grande colorida por urgência: é a resposta previsível, põe tudo em cartões e usa cor como sinal.
  2. *Linha do tempo de 12 meses* com marcas por seguro e a lista por baixo: é um gráfico (a app não faz gráficos), não lê a 320 nem com 30 seguros, e a leitura de ecrã teria de repetir a lista.

## Navegação: onde entra "Os meus seguros"

Confirmado em `lib/`: o início do cliente é "Os meus pedidos" (`/cliente`, `my_requests_page.dart`), sem barra de navegação; "Com quem partilho" é uma secção no fim com `SecondaryButton` para `/cliente/partilhas`, e "A sua conta" vive no fim dessa página.

- **Entrada:** secção nova **"Os meus seguros"** em "Os meus pedidos", logo **antes** de "Com quem partilho", com o mesmo desenho dessa secção (frase + `SecondaryButton`). Não é um separador nem uma barra: a regra "sem barra de navegação enquanto cada perfil tiver poucos ecrãs" mantém-se, e repete-se o padrão que o Henrique já aprovou para "Com quem partilho".
- **Regresso:** "Os meus seguros" volta a "Os meus pedidos"; o detalhe (telemóvel) e o formulário voltam a "Os meus seguros"; a escolha do caminho aberta de um seguro volta ao seguro (rótulo = tipo).
- **Sino:** os avisos abrem o seguro (folha lateral sobre a lista em médio e largo, página no telemóvel).
- O separador continua "Os meus dados" em todos os ecrãs.

## Ecrãs

### 1. "Os meus pedidos": secção "Os meus seguros" (`inicio-*`)

- **Hierarquia:** nível 3 (secção): régua `seccao`, `subtitulo` "Os meus seguros" + contagem em `registo`; frase em `corpo`; apoio em `corpoPequeno` `tintaMedia`; `SecondaryButton`.
- **Copy:** "O próximo a renovar é Automóvel, a 9 jan 2027." / "1 seguro tem a data de renovação a atualizar." (só se houver) / "Ver os meus seguros". Sem seguros: "Registe os seguros que já tem para ser avisado antes de cada renovação." + "Adicionar seguro" (contorno: a ação principal do ecrã continua "Novo pedido").
- **Estados:** a carregar = a frase em `SkeletonRows` de 1 linha (sem contagem); erro a ler os seguros = a secção mostra "Não foi possível ver os seus seguros." com `TextAction` "Tentar de novo" (o resto da página não é afetado); offline = último estado lido.
- **Três tamanhos:** igual às outras secções (coluna `larguraLeitura`); botão à largura própria (não estica) em todos os tamanhos.

### 2. Lista "Os meus seguros" (`/cliente/seguros`, `lista-*`)

- **Hierarquia:** 1.º título "Os meus seguros" (`titulo`) e "Adicionar seguro" (única ação cheia); 2.º os grupos e, em cada linha, o tipo (`corpoForte`) e "Renova em N dias"; 3.º seguradora (`corpo` `tintaMedia`), data (`registo` `tintaTenue`) e a nota de apoio no fim.
- **Cabeça:** apoio em `corpo` `tintaMedia`: "Os seguros que já tem, para ser avisado antes de cada renovação. Só você vê esta lista." ("Só você vê" é a promessa de D2, dita onde importa.)
- **Grupos (nível 4):** `rotulo` `tintaMedia` + contagem em `registo`, régua `fino`, `s32` entre grupos, o primeiro a `s48` da cabeça. Grupo vazio não aparece (nunca "0"). "Data a atualizar" tem apoio de uma frase por baixo do cabeçalho: "A data de renovação já passou. Abra o seguro e indique a data nova para voltar a receber avisos." Ordem dentro de cada grupo: a data mais próxima primeiro; em "Data a atualizar", a mais recente primeiro.
- **Linha (`InsuranceRow`, novo, na feature):** toda a linha é o alvo (≥ `linhaTabela` 72), réguas `fino`, sem raio, padding `s16`.
  - Médio e largo: grelha `1fr | colunaData 248 | iconePequeno 18` com `s16` entre colunas. Esquerda: tipo (`corpoForte`, até 2 linhas, reticências só depois da 2.ª; **(polimento P5)**: o tipo mais longo do catálogo, "Acidentes de Trabalho (prémio variável)", cortava-se a 1.3 e a 320) e seguradora (`corpo` `tintaMedia`, 1 linha, reticências; texto completo no tooltip e na leitura de ecrã). Centro: `RenewalLine` (ícone + frase em `corpoPequeno`, data em `registo` `tintaTenue` por baixo, sem quebra). Direita: `chevron_right` `tintaMedia`.
  - Compacto, ou zona de texto abaixo de `textoMinimo` (escala 1.3): tipo (até 2 linhas), seguradora (1 linha) e, por baixo, a frase e a data na mesma linha (sobe para duas se não couber; a data nunca se parte: espaços não separáveis).
  - `RenewalLine`: > 60 dias: só a frase, 400, `tinta`, sem ícone. ≤ 60 dias (inclui "Renova amanhã"/"Renova hoje"): `schedule` `iconePequeno` + frase a 600. Passada: `warning_amber` a `estadoPendente` + "Data passada há 12 dias" a 600. A cor nunca é o único sinal (o grupo e a palavra dizem o mesmo).
- **Nota no fim:** informação de apoio, não aviso: `info` + `corpoPequeno` `tintaMedia`, sem caixa: "Avisamos no sino 60 e 30 dias antes de cada renovação. As datas são indicadas por si; a app não as confirma com a seguradora."
- **Três tamanhos:** compacto: margens 16, botão a toda a largura (`alvoPrincipal`) por baixo do apoio, também no vazio; médio: coluna `larguraLeitura` 640 com o botão à direita da cabeça e, se estiver desativado, a razão numa linha própria por baixo da cabeça, a toda a coluna (**polimento P1**: dentro da linha esmagava o título); largo: moldura 1040, coluna 640 encostada à esquerda, resto `papel`. Teclado: Tab percorre as linhas por ordem; Enter abre; foco com anel `foco` à volta da linha (raio `controlo`).

### 3. Detalhe do seguro (`/cliente/seguros/:id`, `detalhe-*`)

- **Onde:** compacto = página (com colofão); médio e largo = `showSideSheet` (`folhaLateral` 440) sobre a lista, com o endereço próprio; "voltar" do navegador e Esc fecham a folha e devolvem o foco à linha.
- **Hierarquia:** 1.º tipo (`subtitulo` na folha, `titulo` na página) e a `RenewalLine` em `corpo` (só a frase: a data vem logo a seguir, na lista de definição, para não aparecer duas vezes); 2.º o aviso "Data a atualizar" quando existe; 3.º os dados; 4.º secção "Pedidos do mesmo tipo".
- **Cabeça:** seguradora em `corpo` `tintaMedia` por baixo do tipo ("Outra" mostra o nome escrito, a quebrar em várias linhas).
- **Linha de estado na cabeça:** ao contrário da linha da lista, leva sempre ícone (`schedule`; `warning_amber` a `estadoPendente` se a data passou), porque é o estado da página (nível 1 da hierarquia). O peso 600 continua só para ≤ 60 dias e data passada.
- **Data passada (D5 A):** `InlineNotice` `realce`, `warning_amber`: "A data de renovação já passou." / "Se o seguro renovou, indique a data nova para voltar a receber avisos." + `SecondaryButton` "Atualizar a data" dentro da caixa (abre o formulário de edição com o foco em "Dia"). A app não calcula a data seguinte.
- **Dados:** lista de definição com rótulo de **categoria curta** (`rotulo` `tintaMedia`, coluna `colunaNatureza` 120; em compacto, rótulo por cima): "Renovação" (data em `corpo` + "Data indicada por si. A app não a confirma com a seguradora." em `corpoPequeno` `tintaMedia`), "Prémio anual" ("412,30 €" ou "Não indicado" a `tintaMedia`), "Nota" (texto completo, quebra em várias linhas, ou "Sem nota"). Pé em `registo`: "Registado a 12 nov 2026 · Alterado a 2 dez 2026" (cada metade sem quebra).
- **Ações:** "Editar" (`SecondaryButton`) e "Apagar" (contorno com texto a `erro`, o mesmo desenho de "Apagar a conta" da 007a), par igual. Médio e largo: na barra da folha (`folha` + régua). Compacto: no fluxo, por baixo dos dados. Desativados (offline): a razão aparece uma só vez, por baixo do par, a toda a largura (**polimento P3**).
- **Secção "Pedidos do mesmo tipo"** (nível 3, contagem em `registo`): uma linha por pedido do cliente desse tipo (pedido a escritório e pedido público), cada uma a abrir o ecrã que já existe. Linha: destino em `corpoForte` ("Pedido do escritório Ribeira Seguros", "Pedido público em Braga"), estado em `corpoPequeno` `tintaMedia` com a frase que esse ecrã já usa (no pedido a escritório, o nome da etapa: o `MyRequest` não traz a contagem de respondidos, polimento P9), data em `registo` ("Pedido a 27 nov 2026"; no público, "Publicado a 3 dez 2026", polimento P8), `chevron_right`. Sem ofertas repetidas, sem etiqueta "Pedido público" (o nome já o diz). Vazio: "Ainda não fez pedidos de Pets pela app." (sem contagem, sem régua fina).
- **"Novo pedido" (5.1, 5.2):** no fim da secção, frase neutra em `corpoPequeno` `tintaMedia` + `SecondaryButton` "Novo pedido" com `arrow_forward` (leva a outra página), a toda a largura em compacto e à largura própria na folha (**polimento P13**). Nunca cheio, nunca no topo, igual com 200 dias ou 2 dias para a renovação. A frase só diz os caminhos que existem para o tipo:
  - Automóvel e Multirriscos Habitação: "Pode fazer um pedido a um escritório à sua escolha ou publicar um pedido público. A decisão é sua. Não é aconselhamento."
  - Outros tipos: "Pode fazer um pedido a um escritório à sua escolha. A decisão é sua. Não é aconselhamento."
- **Não existe / de outro cliente (3.4, 4.5):** a rota leva à lista com `InlineNotice` `info`, uma frase em `corpo`: "Este seguro já não existe." (`lista-nao-existe-*`). Nunca "sem permissão".

### 4. Formulário (`/cliente/seguros/novo`, edição; `form-*`)

- **Onde:** compacto = ecrã inteiro (voltar "Os meus seguros", separador, `titulo`, campos, "Guardar" no fluxo a toda a largura, sem colofão); médio e largo = folha lateral com cabeça "Adicionar seguro"/"Editar seguro" + "Fechar" e barra com par igual "Cancelar" | "Guardar" (a segura primeiro). O formulário abre logo (sem skeleton); sem foco automático em compacto.
- **Campos, por esta ordem** (espaço `s32` entre campos, `LabeledField` com rótulo por cima):
  1. **Tipo de seguro**: `ChoiceField` com os 13 tipos ativos (folha inferior em compacto, lista ancorada em médio e largo).
  2. **Seguradora**: `ChoiceField` com procura ("Procurar seguradora") e a lista de referência; **"Outra (escrever o nome)" fica fixa no fim**, separada por uma régua `controlo` `reguaForte`, sempre visível sem rolar. Com "Outra" aparece por baixo "Nome da seguradora" (`AppTextBox`, contagem "55 de 60" em `registo` `tintaTenue` à direita do rótulo).
  3. **Data de renovação**: grupo de três campos **Dia | Mês | Ano** (`DateTriple`, novo em `lib/core/widgets/`, ver "Decisões"): legenda `rotulo`; ajuda "Está nas condições particulares ou no aviso de pagamento."; rótulos de cada campo em `corpoPequeno` `tintaMedia`; Dia e Mês com `campoCurto` 72 (token proposto), Ano com `colunaNatureza` 120; teclado numérico; sem saltar sozinho de campo. Por baixo, sempre: "Data indicada por si. A app não a confirma com a seguradora." (1.3).
  4. **Prémio anual (opcional)**: campo de `colunaData` 248 com sufixo "€" (regra do sufixo); ajuda "Só para si. Não aparece nos avisos."
  5. **Nota (opcional)**: `AppTextBox` de várias linhas, `campoMensagem` 128 de altura mínima, contagem "0 de 200".
- **Validação:** ao carregar em "Guardar" (nunca botão desativado por campos), erro por baixo de cada campo com `error_outline` e frase a 600 `erro` (**polimento DP1 B**: os widgets partilhados `LabeledField`, `ChoiceField` e `DateTriple` passaram de 400 para 600, como diz o `DESIGN.md`), foco no primeiro erro, e por cima do botão `error_outline` + "Corrija os 3 campos assinalados." a 600 `erro` Frases:
  - Tipo: "Escolha o tipo de seguro." Seguradora: "Escolha a seguradora. Se não estiver na lista, escolha «Outra»." Nome da seguradora vazio: "Escreva o nome da seguradora."
  - Data incompleta: "Indique o dia, o mês e o ano." Data impossível (31/2): "Esta data não existe. Confira o dia e o mês." Fora do intervalo (1.2): "Confirme a data de renovação. Tem de estar entre 16 dez 2025 e 16 dez 2028." (os limites são hoje − 1 ano e hoje + 2 anos, escritos por extenso).
  - Prémio: "Indique o prémio em euros, por exemplo 412,30." / "O prémio tem de ser até 99 999,99 €." Nota com `<` ou `>`: "A nota não pode ter os sinais < e >."
- **Data já passada (até 1 ano):** não é erro: `warning_amber` a `estadoPendente` + frase a 600 `tinta`: "Esta data já passou. Pode guardar: o seguro fica em «Data a atualizar», sem avisos, até indicar a data nova." (`form-data-passada-*`).
- **Guardar (1.4):** "A guardar…" com spinner no botão; campos e "Cancelar" inertes. Falha: `InlineNotice` de erro por cima do botão, "Não foi possível guardar. O que escreveu continua aqui. Tente de novo.", e o botão passa a "Tentar de novo". Limite recusado pelo servidor (corrida): o mesmo sítio, "Chegou ao limite de 30 seguros. Apague um para adicionar outro."
- **Depois de guardar:** novo → a folha fecha (ou a página volta à lista) e a linha entra no seu grupo com `realce`, trazida à vista. Edição → volta ao detalhe com `realce` nas linhas de dados que mudaram; se a data mudou de grupo, a linha muda de grupo na lista. Sem toast (o resultado está à vista).
- **Atalho (6.1):** o formulário abre com tipo e seguradora já preenchidos, em `realce` (valor que a app pôs e a cliente ainda não conferiu, como na 004a), e uma linha `info` no topo, sem caixa (`info_outline` `tintaMedia` + `corpo` `tintaMedia`; **polimento P4**: em caixa `realce` competia com os campos a conferir): "Preenchido a partir do seu pedido público de Automóvel. Confirme a seguradora e indique a data de renovação." Do pedido a escritório (005a), só o tipo vem preenchido.

### 5. Atalho "Já tenho este seguro" (6.1, 6.2; `atalho-*`)

- **Onde:** na 006b, por baixo da comparação "Indicativo / Confirmado" do prémio confirmado; na 005a, por baixo da cabeça de um pedido na etapa 4 ("Enviado às seguradoras"). Fora disso não aparece.
- **Desenho:** discreto e não bloqueia: régua `fino` por cima, frase em `corpoPequeno` `tintaMedia` "Se fizer este seguro, registe-o em Os meus seguros para ser avisado antes da renovação." e `TextAction` com `add` "Já tenho este seguro" (alvo 48, linha própria, nunca inline).
- **Já registado (6.2):** antes de abrir o formulário, `ConfirmSheet`: "Já tem este seguro registado. Quer abri-lo?", a identificação (tipo em `corpoForte`, "Fidelidade · renovação a 9 jan 2027"), apoio "Se for outro seguro do mesmo tipo (outro carro, por exemplo), pode registá-lo à parte." e par igual "Registar outro" | "Abrir o seguro" (o caminho recomendado, abrir o que já existe, é o da direita/de baixo e o único cheio; nenhum dos dois é destrutivo).
- O atalho continua visível mesmo quando o seguro já está registado: é a folha 6.2 que evita o duplicado.

### 6. Novo pedido com o tipo do seguro (`/cliente/pedir?tipo=`, `pedir-*`)

- É a página da 006a, com três diferenças: o regresso é o seguro (rótulo = tipo); por baixo do título, "Automóvel" em `corpoForte` + "tipo do seu seguro, já escolhido" em `corpoPequeno` `tintaMedia` (sem seguradora, para não sugerir mudar dela); e a frase neutra (5.2) em `corpo` `tintaMedia` antes dos caminhos.
- Os dois caminhos ficam iguais (contorno, mesma largura), como na 006a. Os escritórios em "Quem vê" vão por ordem alfabética, sem destaque.
- **Tipo sem pedido público** (`pedir-so-escritorio-*`): só o caminho "A escritórios com acesso…" em `larguraLeitura`, e por baixo "O pedido público ainda só existe para Automóvel e Multirriscos Habitação."
- **Sem tipo público e sem escritórios** (`pedir-sem-escritorio-*`): sem a frase neutra (não há escolha a fazer); estado vazio no papel: "Para Saúde, precisa de dar acesso a um escritório primeiro." (`corpoForte`) / "O pedido público ainda só existe para Automóvel e Multirriscos Habitação. Para os outros seguros, peça ao escritório com quem fala que lhe envie um pedido de acesso pela app." + `SecondaryButton` "Voltar ao seguro".
- Os limites da 006c (5.3) aparecem nos sítios onde já aparecem (formulário do pedido público, Novo pedido da 005a); nada novo aqui.

### 7. Sino (`sino-*`)

- Molde da 006c ("Frases do sino"). Título fixo **"Renovação a {data}: {tipo}"** ("Renovação a 9 jan 2027: Automóvel"); corpo "Data indicada por si. Abra o seguro para ver ou atualizar os dados." Igual para `renovacao_60` e `renovacao_30` (a data por extenso não fica errada se for lida dias depois; a contagem ficava). Sem seguradora, prémio nem "pedir propostas" na notificação. Hora do lote (08:00). Destino: o seguro; apagado → lista com "Este seguro já não existe."

### 8. Apagar a conta (007a): contagem de seguros (`apagar-conta-*`)

- "O que é apagado" ganha a linha **"Seguros registados" | "5 seguros, com as datas de renovação, os prémios e as notas"**, antes de "Conta". Sem seguros, a linha não aparece (a regra "Não há nada guardado além da conta." mantém-se).
- "Quando > Ao pedir" acrescenta: "Os avisos de renovação dos seus seguros param."
- O skeleton das contagens passa de 4 para 5 linhas. A carência (007a) não muda de desenho: "Cancelar o apagamento" devolve os seguros sem nada a dizer de novo.

## Matriz de estados

| Ecrã | Populado | Vazio | A carregar | Erro | Offline | Desativado |
| --- | --- | --- | --- | --- | --- | --- |
| Secção em Os meus pedidos | `inicio-*` | `inicio-vazio-*` | 1 linha de skeleton (sem render: padrão da 005a) | Frase + "Tentar de novo" na secção | Último estado lido (faixa da página) | n/a |
| Lista | `lista-*`, `lista-completo-*` (caso longo: "Outra" com reticências) | `lista-vazio-*` | `lista-a-carregar-*` (3 linhas, nunca spinner) | `lista-erro-*` (aviso de erro + "Tentar de novo", o separador e o voltar ficam) | `lista-offline-*` (último estado, "Adicionar seguro" desativado com a razão) | `lista-limite-*` (30 seguros: botão desativado com a razão) |
| Detalhe | `detalhe-*`, `detalhe-renovacao-*`, `detalhe-longo-*` | "Pedidos do mesmo tipo" vazio em `detalhe-data-a-atualizar-*` | `detalhe-a-carregar-*` | não abre: lista com "Este seguro já não existe." (`lista-nao-existe-*`) ou erro de rede = o padrão da lista | `detalhe-offline-*` (Editar e Apagar desativados com a razão; "Novo pedido" segue) | Apagar: `detalhe-apagar-*`, `-a-apagar-*`, `-erro-apagar-*` (erro dentro do diálogo) |
| Formulário | `form-preenchido-*`, `form-editar-*`, `atalho-form-*` | `form-novo-*` | não tem (abre logo) | `form-erros-*`, `form-erro-guardar-*`; aviso não bloqueante `form-data-passada-*` | Faixa; "Guardar" desativado com "Sem ligação. Pode guardar quando a ligação voltar." (o mesmo desenho da lista; sem render próprio) | `form-a-guardar-*` |
| Escolha com tipo | `pedir-*`, `pedir-so-escritorio-*` | `pedir-sem-escritorio-*` | o skeleton da 006a (`006-pedido-publico/renders/novo-pedido-a-carregar-*`) | o da 006a | o da 006a | n/a |
| Atalho | `atalho-publico-*`, `atalho-pedido-*` | n/a | n/a | n/a | o `TextAction` desativado com "Sem ligação." ao lado | `atalho-duplicado-*` (6.2) |
| Sino | `sino-*` | o vazio do sino da 002 | o da 002 | o da 002 | o da 002 | n/a |

Já desenhados noutras features e iguais aqui (não repetidos): `OfflineBar` (001), sem sessão → Entrar e volta (001), conta em carência → só o ecrã da carência (007a, `carencia-*`), perfis mediador/admin → o seu início (rota inexistente, sem ecrã).

## Motion

| Elemento | Gatilho | Duração / curva (token) |
| --- | --- | --- |
| Mudança de ecrã (lista, página de detalhe e formulário no telemóvel, escolha do caminho) | navegação | cross-fade `base` (`entrar` / `sair`) |
| Folha lateral do detalhe e do formulário | abrir / fechar | desliza da direita, `lento` / `entrar`; sai `lento` / `sair`; véu em `base` |
| Detalhe → Editar dentro da mesma folha | "Editar" | o conteúdo troca em cross-fade `base` / `mudar`; a folha não se move |
| Lista da seguradora (`ChoiceField`) | abrir | ancorada: opacidade `base` / `entrar`; folha inferior (compacto): `lento` / `entrar` |
| `ConfirmSheet` (apagar, 6.2) | abrir | diálogo `base` com `escalaDialogo` 0.98 → 1; folha inferior `lento` / `entrar` |
| Linha nova na lista | servidor confirmou | `Entering` `lento` / `entrar`, levada à vista com `ensureVisible` `lento` / `mudar`, `realce` desvanece em `AppMotion.realce` 1600 ms |
| Linha que muda de grupo depois de editar a data | servidor confirmou | `lento` / `mudar` (posição), depois `realce` 1600 ms |
| Linhas de dados alteradas no detalhe | servidor confirmou | `realce` 1600 ms |
| Linha apagada | servidor confirmou | `ExitingList` `base` / `sair`; `StatusToast` "Seguro apagado: Pets." (opacidade `base`, visível `AppMotion.toast` 6000 ms) |
| Erros de campo, aviso "Esta data já passou", "Nome da seguradora" ao escolher "Outra" | validação / escolha | aparecem em `base` / `entrar` (o campo novo com `Entering`) |
| Texto do botão ("A guardar…", "A apagar…") | toque | `rapido` |
| Skeleton | a carregar | `pulsar` 1200 ms até `pulsarMinimo` 0.55, nunca shimmer |

Com "reduzir movimento", tudo a 0 e corte seco; nada se perde (o `realce` fica como estado até à próxima ação e o toast tem o estado equivalente na lista: a linha deixou de lá estar).

## Acessibilidade

- **Linha da lista:** um só nó, papel de ligação, lido como "Automóvel, Fidelidade. Renova em 24 dias, 9 jan 2027." (seguradora "Outra" lida inteira, mesmo cortada no ecrã). Cabeçalhos de grupo e títulos com `header: true`.
- **Data:** grupo com o nome "Data de renovação"; cada campo com o seu rótulo ("Dia", "Mês", "Ano"); o erro e "Data indicada por si…" ligados ao grupo (lidos ao entrar no primeiro campo). Sem salto automático entre campos (quem escreve devagar ou corrige não perde o sítio).
- **Erros:** foco no primeiro campo com erro ao carregar em "Guardar"; a frase "Corrija os 3 campos assinalados." anunciada com `liveRegion` educada.
- **Folhas:** foco preso na folha lateral e no diálogo, inicial no título; Esc fecha; o foco volta à linha ou ao botão de origem. O toast fecha com Esc e pausa com foco.
- **Cor:** ocre só em ícones com palavra; nenhum estado só por cor. Contrastes: todos os pares já verificados no `DESIGN.md` (`tinta` sobre `papel`/`folha`/`realce`, `tintaMedia`, `tintaTenue` em `registo`, `erro`).
- **Escala 1.3 e 320:** a linha da lista passa à forma empilhada quando a zona de texto fica abaixo de `textoMinimo`; os rótulos "Adicionar seguro", "Ver os meus seguros", "Já tenho este seguro", "Atualizar a data", "Registar outro", "Abrir o seguro", "Voltar ao seguro" e "Novo pedido" cabem a 320 e a 1.3 (o mais longo, "Ver os meus seguros", mede ~190 com padding). O par "Editar | Apagar" cabe em metade de 288.
- **Alvos:** linhas ≥ 72; botões 48 (56 nas ações principais do cliente em compacto: "Adicionar seguro", "Guardar"); `TextAction` "Já tenho este seguro" com alvo de 48.

## Componentes e tokens

| Onde | Widget (`lib/core/widgets/` salvo indicação) |
| --- | --- |
| Moldura, separador, sino, colofão | `ClientFrame` (`lib/features/notifications/presentation/client_frame.dart`, `maxWidth: larguraLeitura`) → `PageFrame`, `FolderTab`, `AccountActions`/`NotificationBell`, `Colophon` |
| Secção em Os meus pedidos | `SectionHeader` + `SecondaryButton` (como `_SharingSection`) |
| Grupos e linhas | `RuledList`/`RuledRow`; `InsuranceRow` e `RenewalLine` **novos na feature** (`lib/features/insurances/presentation/`) |
| Ações | `PrimaryButton`, `SecondaryButton` (com `icon` em "Novo pedido"), o contorno a lacre de "Apagar a conta" (`deletion_entry_row.dart`) para "Apagar", `DestructiveButton` no diálogo, `TextAction` no atalho, `ButtonPair` |
| Detalhe e formulário em médio/largo | `showSideSheet` |
| Dados do detalhe | `DefinitionRow` (`lib/features/public_requests/presentation/definition_row.dart`) com rótulo de categoria curta; se não servir sem alterações, o flutter-dev move-o para `lib/core/widgets/` (decisão do lead) |
| Campos | `LabeledField`, `ChoiceField` (com procura e opção fixa no fim: **extensão** pequena, `pinnedLast`), `AppTextBox`; **`DateTriple` novo** em `lib/core/widgets/` |
| Avisos e estados | `InlineNotice`, `OfflineBar`, `ConfirmSheet`, `StatusToast`, `SkeletonRows`, `ExitingList`, `Entering` |
| Sino | o painel e a página de notificações existentes (só kinds novos) |

**Tokens:** todos existentes, mais um proposto em `DESIGN.md`: **`AppSize.campoCurto` = 72** (largura dos campos Dia e Mês). `colunaNatureza` 120 serve o Ano; `colunaData` 248 o prémio; `campoMensagem` 128 a nota. Nenhuma cor, fonte ou ícone novo (`schedule`, `warning_amber`, `info_outline`, `add`, `arrow_forward`, `chevron_right`, `search`, `check_circle_outline` já estão no subconjunto).

## Copy final (resumo; o resto está nas secções acima)

| Sítio | Texto |
| --- | --- |
| Título / apoio da lista | "Os meus seguros" / "Os seguros que já tem, para ser avisado antes de cada renovação. Só você vê esta lista." |
| Vazio | "Ainda não registou nenhum seguro." / "Registe os que já tem para ser avisado antes da renovação. Basta o tipo, a seguradora e a data." / "Adicionar seguro" |
| Grupos | "Renovam nos próximos 60 dias" · "Renovam mais tarde" · "Data a atualizar" |
| Renovação | "Renova em {N} dias" · "Renova amanhã" · "Renova hoje" · "Data passada há {N} dias" (número e palavra sem quebra) |
| Erro a ler | "Não foi possível abrir os seus seguros. Tente de novo." + "Tentar de novo" |
| Offline (faixa) | "Sem ligação à internet. Está a ver os seus seguros como estavam às 10:32. Adicionar, editar e apagar ficam disponíveis quando a ligação voltar." |
| Razões de desativado | "Sem ligação. Pode adicionar seguros quando a ligação voltar." · "Sem ligação. Pode editar ou apagar quando a ligação voltar." · "Chegou ao limite de 30 seguros. Apague um para adicionar outro." |
| Apagar | "Apagar este seguro?" / "Deixa de receber avisos dele. Os seus pedidos não são afetados." / "Cancelar" · "Apagar" / "A apagar…" / erro: "Não foi possível apagar. O seguro continua guardado. Tente de novo." / toast: "Seguro apagado: {tipo}." |
| Não existe | "Este seguro já não existe." |
| Sino | "Renovação a {data}: {tipo}" / "Data indicada por si. Abra o seguro para ver ou atualizar os dados." |

Os textos com peso regulatório (a frase neutra, "Não é aconselhamento.", o atalho) vão ao jurista com o resto da 008 (`research/08-juridico.md`), como as ofertas da 006.

## Decisões em aberto (designer)

| # | Decisão | A | B | C | Recomendação |
| --- | --- | --- | --- | --- | --- |
| DD1 | Título do aviso no sino (spec 4.1 diz "O seu seguro {tipo} renova em 60 dias") | "Renovação a 9 jan 2027: Automóvel" (regra "Frases do sino": data por extenso, padrão "{evento}: {tipo}") | O texto da spec, com contagem | "O seu seguro Automóvel renova a 9 jan 2027" | **A**: a regra do `DESIGN.md` proíbe contagem decrescente no sino porque a notificação pode ser lida dias depois. Os renders estão em A |
| DD2 | Rótulo do botão no seguro (spec e 01-business dizem "Pedir propostas") | "Novo pedido" (o verbo que a cliente já conhece; abre a mesma escolha) | "Pedir propostas" | "Pedir ofertas" | **A**: o vocabulário da app proíbe "proposta" ("proposta de seguro" é outro documento) e "ofertas" só é verdade no caminho público. Os renders estão em A |
| DD3 | Como se escreve a data de renovação | Três campos Dia / Mês / Ano (padrão GOV.UK, referência do `DESIGN.md`) | Seletor de calendário | Um campo "dd/mm/aaaa" | **A**: datas de apólice copiam-se de papel, e um calendário até 2028 obriga a muitos toques; o campo único falha com quem escreve "9-1-27". Precisa do token `campoCurto` e do widget `DateTriple` |
| DD4 | Formato da data (spec 2.1 dá "12 de março de 2027") | "12 mar 2027" (regra de datas do `DESIGN.md`) | "12 de março de 2027" | n/a | **A**, para ser igual ao resto da app |
| DD5 | Entrada de "Os meus seguros" | Secção em "Os meus pedidos", antes de "Com quem partilho" | Separadores "Os meus pedidos / Os meus seguros" no topo | Ligação na linha do separador, ao lado do sino | **A**: repete um padrão aprovado e não cria navegação; B reabre o `FolderTabs` abandonado a 26/11 e C compete com o sino. Reavaliar se o perfil do cliente ganhar mais ecrãs |

## Renders

Índice completo e instruções em `renders/README.md`. 124 PNG a 2× (telemóvel 390 × 844, tablet 768 × 1024, desktop 1280 × 800) e o storyboard `renders/fluxo-008.png`. Gerar de novo: `node docs/features/008-meus-seguros/renders/src/shoot.js`.
