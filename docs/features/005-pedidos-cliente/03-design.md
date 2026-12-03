# 03 Design: 005a O cliente faz pedidos a escritórios com acesso (ecrã por pedido e lado do mediador)

> **Gate 2, 1.ª volta da 005a.** Âmbito: stories 1 e 5 de `02-spec.md` (gate 1, 03/12), mais o que o mediador vê de um pedido feito pelo cliente. A 005b (ligação, registo, recusa e bloqueio) e a 005c (cola de uma 2.ª ligação) têm design próprio; o que já fica preparado está em "Notas para a 005b/005c". Renders em `renders/` (índice, tabela do gate e comando em `renders/README.md`).
> Classificação: **refinamento com extensão**. A identidade da 001 à 004 (papel e tinta, separador de pasta, réguas em vez de cartões, carimbos, trilho de etapas, colofão, regras "Hierarquia e separação" e "Feedback e estados") mantém-se. A 005a junta 3 ecrãs ao cliente (Novo pedido, ecrã por pedido, dar acesso de novo), muda a cabeça do ecrã de resposta da 003 e acrescenta a etiqueta de origem do lado do mediador. **Nenhum token novo, nenhuma cor nova, nenhuma fonte nova, nenhum ícone novo** (todos os ícones já existem em `lib/`).

## Diagnóstico

- **Tarefa principal:** a cliente pede um ou mais seguros a um ou mais escritórios que já têm acesso aos seus dados, sem ajuda, e sabe logo a seguir o que tem de fazer (responder à lista de cada escritório). Depois vê, por pedido, em que ponto está cada escritório.
- **O que falharia com o default:** um wizard de 3 passos com `Stepper` (esconde o resumo e o que lhe vão pedir), `FilterChip`s coloridos para os tipos, uma `DropdownButton` de escritórios, um `SnackBar` "Pedido enviado!" a desaparecer, e o verbo "Enviar" para duas coisas diferentes (criar o pedido e enviar as respostas), o que leva a cliente a achar que já acabou quando ainda falta responder.
- **O que tem de ficar evidente:** (1) a quem vai e o quê, antes de pedir; (2) que cada escritório recebe o seu pedido e **não sabe dos outros** (D4); (3) que pedir não é o fim: há uma lista por seguro e escritório para responder.

## Direção

- **Escolhida: "A folha que vai para a pasta", a mesma do Novo pedido da 002, do lado da cliente.** Secções numeradas com régua de secção (1 Escritórios, 2 Tipos de seguro, 3 Nota), à direita (largo) ou por baixo (compacto, médio) "O que lhe vão pedir" com uma folha só de leitura por tipo, e barra fixa com o resumo e uma ação principal. Confirmação em `ConfirmSheet` com a lista de destinos.
- **Porquê:** a cliente já conhece este desenho pelo lado de quem responde (a folha da 003), e o mediador pelo lado de quem pede (002): o mesmo objeto, a pedido de quem tem o seguro. Mostrar já o que lhe vão pedir responde à pergunta "e depois?" antes de pedir, e a barra fixa mantém o resumo sempre à vista.
- **Descartadas:** 1) wizard de 3 passos com `Stepper` (o caminho mais previsível; esconde o resumo e obriga a voltar atrás para corrigir); 2) frase a preencher ("Quero um seguro de [tipo] a [escritório]") com chips no texto (bonita no Dribbble, fraca para pessoas mais velhas e para leitores de ecrã, e não escala para 5 tipos e 3 escritórios).
- **Ordem das secções: Escritórios primeiro.** Espelha o Novo pedido da 002 (Cliente primeiro) e faz aparecer "Sem acesso" e "Dar acesso de novo" antes de a cliente gastar tempo a escolher tipos.
- **Vocabulário:** **"Pedir"** para a cliente criar o pedido (botão, confirmação, "A pedir…", "Pedido feito"); **"Enviar ao escritório"** fica só para o envio das respostas (003). Desvio à spec ("Enviar pedido", "A enviar…", "Pedido enviado"): decisão 2.

## Fixtures (renders e goldens)

- Cliente: Maria do Carmo Figueiredo. Acesso ativo: **Ribeira Seguros** (desde 12 nov 2026) e **Gabinete de Mediação de Seguros Vale do Sousa & Filhos, Lda.** (nome longo, desde 18 nov 2026). Acesso retirado: **Seguros Lima & Viana (exemplo)** (26 nov 2026, 15:02; tinha um pedido de Multirriscos Habitação). Pedido de acesso pendente: **Douro Atlântico Mediação (exemplo)**.
- Envio: Acidentes Pessoais e Pets, aos 2 escritórios com acesso, a 3 dez 2026, 10:14. Nota (114 caracteres): "Comprei uma bicicleta elétrica para ir para o trabalho e adotei um cão. Gostava de propostas para os dois seguros."
- Pedidos já em curso (para a pista "Em curso com"): Vida, Doenças Graves e Automóvel com Ribeira Seguros; Saúde com o Gabinete Vale do Sousa.
- Mediadora: Ana Martins (Ribeira Seguros).

## Estrutura comum

- Cliente: `FolderTabs` "Os meus dados" (como na 003), `PageFrame` com coluna de leitura 640; no Novo pedido, grelha 400 + resto em largo (`AppSize.larguraFormulario`). Barra fixa (`PageFrame.bottom`) onde há uma ação que depende do que está escolhido.
- Mediador: tudo o que já existe (002/003); a 005a só muda texto e uma etiqueta.
- D4 em todos os ecrãs do mediador: **nada** indica que o pedido foi feito a outros escritórios, nem o número.

## Ecrãs

### 1. Os meus pedidos [cliente; evolução do ecrã 1 da 003]

- **Hierarquia:** 1.º título "Os meus pedidos" e a ação "Novo pedido"; 2.º o aviso do que espera resposta (ou do pedido feito); 3.º "Por responder"; 4.º "Enviados ao escritório", "Com o acesso retirado", "Com quem partilho".
- **Composição:** cabeça com o `PrimaryButton` "Novo pedido" à direita (médio, largo); em compacto o botão desce para baixo do texto de apoio, a toda a largura, 56 de altura. É a única ação principal do ecrã.
  - Pedido feito pela cliente a vários escritórios: **uma linha por envio e tipo** (spec 5.4), com `TagLabel` "Pedido por si" ao lado do nome do tipo, "A 2 escritórios: {nomes}" (2 linhas no máximo, reticências), "Por responder em 2 escritórios" ou "Por responder em 1 de 2 escritórios", "Pedido a {data}" em registo e o `SecondaryButton` "Ver o pedido" (abre o ecrã por pedido).
  - Pedido feito pela cliente a 1 escritório: linha igual à da 003 (progresso de itens, "Responder"/"Continuar"), com "Ao escritório {nome}" em vez de "Do escritório {nome}" e a etiqueta "Pedido por si". Abre o ecrã de resposta (decisão 1, B).
  - Pedidos dos escritórios: sem alteração.
- **Vazio (muda):** a ação desce da cabeça para o corpo, para não haver duas: "Ainda não tem pedidos." / "Pode pedir um seguro a um escritório com quem partilha os seus dados. Quando um escritório lhe pedir documentos, esse pedido também aparece aqui." + `PrimaryButton` "Novo pedido". Desvio à spec ("Ainda não pediu nenhum seguro"): a lista também tem os pedidos dos escritórios.
- **Depois de pedir vários tipos:** fica aqui, com `InlineNotice` de sucesso (sem realce, regra 3 de "Feedback e estados"): "Pedido feito: Acidentes Pessoais e Pets, a 2 escritórios." / "Os escritórios foram avisados. Agora responda à lista de cada um, em «Ver o pedido»; as respostas só seguem quando carregar em «Enviar ao escritório»."
- **Componentes:** `PageFrame`, `SectionHeader`, `RuledList`, `TagLabel`, `ItemProgress`, `StageTrack`, `StampWithDate`, `InlineNotice`, `PrimaryButton`, `SecondaryButton`.

### 2. Novo pedido [cliente; novo]

- **Hierarquia:** 1.º título "Novo pedido"; 2.º as três secções numeradas, na ordem em que se decide; 3.º "O que lhe vão pedir" (consequência, só leitura); 4.º o resumo e "Pedir" na barra fixa.
- **Composição:**
  - Cabeça: "Novo pedido" + "Diga que seguro quer e a que escritório o pede. Depois de pedir, responde à lista do que o escritório precisa, como nos outros pedidos." Voltar: "Os meus pedidos".
  - **1 Escritórios** (com 1 só escritório: **1 Escritório**, caixa fixa sem caixa de verificação, porque não há escolha). Apoio: "Só aparecem os escritórios com acesso aos seus dados, até 3. Cada um recebe o seu pedido e não sabe dos outros." `CheckRow` por escritório: nome em corpo (quebra em qualquer ponto, nunca corta), "Com acesso desde {data}" em registo.
    - Grupo "Sem acesso" (rótulo + contagem), sem caixa de verificação: retirado = carimbo "Retirado" + data + "Retirou o acesso a este escritório. Para lhe pedir um seguro, tem de lhe dar acesso de novo." + `SecondaryButton` "Dar acesso de novo" (ecrã 3); pendente = carimbo "Pendente" + "Este escritório pediu acesso aos seus dados e ainda não respondeu." + "Responder ao pedido de acesso" (consentimento da 001). Recusado (nunca deu acesso): não aparece.
    - Ao 3.º escritório escolhido, os outros ficam desativados com a razão escrita por baixo da lista: "Pode pedir a até 3 escritórios de cada vez." (sem render: as fixtures têm 3 escritórios no máximo).
  - **2 Tipos de seguro**: apoio "Escolha um ou mais, até 5. Cada escritório recebe um pedido por seguro." Os 13 tipos do catálogo em `CheckRow`. Se já há um pedido em curso desse tipo, por baixo em registo: "Em curso com {escritório}". É só informação: não bloqueia nem avisa. Ao 5.º tipo, os outros desativam com "Já escolheu 5 seguros. Para pedir mais, faça outro pedido." (sem render).
  - **3 Nota**: rótulo "Para os escritórios (opcional)" ("Para o escritório (opcional)" com 1), área de texto, apoio "Vai com o pedido, para cada escritório escolhido. Não escreva aqui dados de saúde: se forem precisos, a lista pede-os." e contador "n / 500" em registo.
  - **O que lhe vão pedir** (largo: coluna da direita; compacto, médio: depois da secção 3): apoio "A lista habitual de cada seguro. Depois de pedir, responde a cada escritório em separado; o que já tem no seu dossiê é sugerido." Uma `RequestSheet` em leitura por tipo escolhido, com "Para N escritórios" na cabeça; o documento que já está no arquivo leva "Já tem no seu dossiê" em registo. Sem tipos: caixa tracejada "Escolha pelo menos um seguro para ver aqui o que lhe vão pedir."
  - **Barra fixa:** resumo "{tipos}, a N escritórios" (uma linha, reticências) + "Responde depois a 4 listas: uma por seguro e escritório." (com 1: "Responde depois a 1 lista."). Botão: "Pedir a N escritórios", "Pedir ao escritório" (1), "Pedir" (nenhum escolhido). Desativado, a razão fica escrita por baixo: "Escolha pelo menos um seguro." / "Escolha o escritório e pelo menos um seguro." / "Sem ligação. Pode pedir quando a ligação voltar." / "Atingiu o limite de pedidos por hoje."
- **Confirmação** (`ConfirmSheet`: folha inferior em compacto, diálogo de 480 em médio e largo; justifica-se porque o pedido avisa pessoas e não se desfaz):
  - "Pedir Acidentes Pessoais e Pets a 2 escritórios?" / "Cada escritório recebe um pedido por seguro, com a sua nota:" / lista com réguas, um escritório por linha e os tipos por baixo / "Os escritórios são avisados e nenhum sabe dos outros. Depois, responde aqui à lista de cada um: 4 listas."
  - `ButtonPair`: "Pedir" (cheio) e "Rever antes" (contorno).
  - A pedir: "A pedir…" com spinner no botão, "Rever antes" desativado, a escolha por baixo fica inerte; duplo toque não duplica (o botão fica ocupado até à resposta).
  - Erro de rede, **dentro da folha**: "Não foi possível fazer o pedido. Nada foi enviado e a sua escolha mantém-se. Tente de novo." + "Tentar de novo" / "Rever antes".
  - Limite recusado pelo servidor, dentro da folha: "Atingiu o limite de pedidos por hoje." / "Nada foi enviado. Amanhã volta a poder pedir." + só "Voltar ao pedido".
- **Depois de pedir** (regra de destino): 1 tipo e 1 escritório: ecrã de resposta desse pedido (ecrã 5) com aviso "Pedido feito"; 1 tipo e vários escritórios: ecrã por pedido (ecrã 4); vários tipos: Os meus pedidos com o aviso de sucesso (há vários ecrãs por pedido, um por tipo). Desvio à spec 1.6 no 1.º e 3.º casos: decisão 1.
- **Componentes e tokens:** `PageFrame` (+ `bottom`), `SectionHeader` com número (o mesmo da 002 depois do polimento: régua `AppStroke.seccao`, número em `tintaTenue`), `CheckRow`, `StatusStamp`/`StampWithDate`, `SecondaryButton`, `LabeledField` + `AppTextBox`, `RequestSheet` (leitura) sobre `WorkSheet`, `ConfirmSheet`, `ButtonPair`, `InlineNotice`, `OfflineBar`, `SkeletonRows`. Espaços: `AppSpace.s48` entre secções, `s16` entre apoio e lista, `s32` antes do grupo "Sem acesso".

### 3. Dar acesso de novo [cliente; variante do consentimento da 001]

- **Hierarquia:** 1.º nome do escritório; 2.º "volta a ter acesso aos seus dados"; 3.º o que isso significa, em 4 linhas; 4.º texto completo; 5.º a decisão.
- **Composição:** a `ConsentPage` da 001, aberta a partir do Novo pedido (voltar: "Novo pedido"; separador "Dar acesso"). Cabeça: nome do escritório, "volta a ter acesso aos seus dados", "Retirou o acesso a {data}". Resumo:
  - "Vê os dados e documentos que guardar aqui, incluindo dados de saúde, se os enviar."
  - "Volta a ver o pedido que já tinha com este escritório: Multirriscos Habitação." (só quando há pedidos antigos; é a consequência menos óbvia, por isso fica escrita)
  - "Não sabe com que outros escritórios partilha, e eles não sabem deste."
  - "Pode retirar o acesso quando quiser, em Com quem partilho."
  - "Texto completo" (versão em vigor) e "Versão do texto: …". Barra: "A sua resposta fica registada com data e hora." + `ButtonPair` de igual tamanho "Cancelar" / "Dar acesso" (decisão da cliente: dois botões iguais, regra do DESIGN.md).
- **Erro:** na barra, por cima dos botões: "Não foi possível registar a sua resposta. Nada foi alterado. Tente de novo." e o botão passa a "Tentar de novo".
- **Ao voltar:** o Novo pedido mostra o escritório na lista, **já escolhido**, com "Com acesso desde {agora}" e fundo `realce` durante `AppMotion.realce`; desaparece do grupo "Sem acesso".
- Usa `reaccept_grant`, que já existe no repositório; não há UI nova de dados.

### 4. Ecrã por pedido [cliente; novo]

- **Hierarquia:** 1.º tipo de seguro; 2.º a quem foi pedido; 3.º uma linha por escritório com o estado e a ação; 4.º a nota da cliente; 5.º "Propostas".
- **Composição** (coluna de leitura 640 nos três tamanhos):
  - Cabeça: "Acidentes Pessoais" / "Pedido por si a 2 escritórios" / data do envio em registo. Voltar: "Os meus pedidos".
  - Secção "Escritórios" (+ contagem): apoio "Cada escritório recebeu o seu pedido e não sabe dos outros. Responda à lista de cada um, em separado: as respostas só seguem quando carregar em «Enviar ao escritório»." e nota com ícone de histórico: "O que enviar a um escritório fica no seu dossiê e é sugerido na lista do outro."
  - Linha por escritório (`RuledRow`): nome (quebra, nunca corta) e:
    - por responder: "Por responder · 4 itens" + `ItemProgress` curto + "Responder";
    - a meio: "2 de 4 itens respondidos" + `ItemProgress` + "Continuar";
    - enviado: `StageTrack` "Etapa 2 de 4: Documentos enviados" + "Enviado a {data}" + "Ver";
    - acesso retirado: carimbo "Acesso retirado" + "Retirado a {data}" + "Este escritório já não vê o pedido nem os seus dados. Se lhe voltar a dar acesso, o pedido continua onde estava." + "Ver" (spec 4.3: deixa de mostrar o estado).
  - Em compacto a ação desce para baixo do texto, a toda a largura.
  - "A sua nota" (`MessageNote` com a data) **depois** dos escritórios: é apoio, não mensagem a quem lê (desvio consciente à ordem cabeça, mensagem, secção).
  - Secção "Propostas": "Ainda sem propostas." / "Depois de analisar o pedido, cada escritório contacta-o com as propostas." (não promete o que a 006 ainda não definiu).
- **Com 1 escritório** (só se a decisão 1 for A): "Pedido por si ao escritório Ribeira Seguros", secção "Escritório" sem contagem nem a nota do dossiê, "O escritório foi avisado." no apoio.
- **Componentes:** `PageFrame`, `SectionHeader`, `RuledList`/`RuledRow`, `ItemProgress`, `StageTrack`, `StampWithDate`, `MessageNote`, `InfoLine`, `SecondaryButton`, `SkeletonRows`, `InlineNotice`, `OfflineBar`.

### 5. Responder a um pedido feito pela cliente [cliente; cabeça nova no ecrã da 003]

- Só muda a cabeça e o que vem logo a seguir; o resto é o ecrã de resposta da 003 tal como está (lista, sugestão do dossiê, margem lateral em largo, barra fixa nos outros).
- Cabeça: tipo / "Pedido ao escritório {nome}" (em vez de "Do escritório") / `TagLabel` "Pedido por si" + data / `StageTrack` etapa 1.
- Logo depois de pedir (1 tipo, 1 escritório): `InlineNotice` de sucesso "Pedido feito ao escritório Ribeira Seguros." / "O escritório foi avisado. Agora responda à lista abaixo e envie-a quando estiver completa."
- "A sua nota" passa para depois da lista "O que lhe pedem" (no pedido do escritório, a mensagem do mediador continua antes da lista: é dirigida a quem lê).
- A nota de privacidade da 003 diz o escritório deste pedido: "Só o escritório Ribeira Seguros vê o que enviar, e só depois de carregar em «Enviar ao escritório». Os ficheiros ficam no seu dossiê."

### 6. Lado do mediador [mediador; texto e etiqueta nos ecrãs da 002/003]

- **Ficha do cliente, tabela "Pedidos deste escritório":** os pedidos de origem cliente levam o `TagLabel` **"Pedido pelo cliente"** ao lado do tipo (substitui "Origem: cliente"); a coluna Criado fica só com a data (quem criou já está na etiqueta); os criados pelo escritório mantêm "Mediador · {nome}". Na coluna Etapa (200), a palavra fica por baixo dos segmentos (polimento N3 da 002).
- **Pedido aberto:** cabeça "De {cliente}" (em vez de "Para {cliente}") + `TagLabel` "Pedido pelo cliente" + data; a nota da cliente como `MessageNote` "Nota de {cliente}", antes do trabalho (aqui é mensagem a quem lê); "Ainda não enviado" como na 003; secção "Lista pedida" com o apoio "A lista habitual de Acidentes Pessoais: num pedido feito pelo cliente, a lista é a do tipo de seguro." Sem "Editar lista" nem ações de recusa (005b).
- **Notificações:** "{cliente} iniciou um pedido de {tipo}", uma por pedido (spec 1.5), sem dados de saúde nem a nota.
- **Lista de Clientes:** sem alteração (deliberado: o pedido aparece na ficha e no sino; um contador por origem na lista seria ruído).

## Componentes novos e alterados (para o flutter-dev)

- **Novos:** `ClientNewRequestPage` (ecrã 2), `ClientRequestGroupPage` (ecrã 4, só com 2+ escritórios se a decisão 1 for B), linha de escritório do ecrã 4 (composição de `RuledRow` + `ItemProgress`/`StageTrack`/`StampWithDate`, sem widget de base novo).
- **Alterados:** `ConsentPage` com a variante "voltar a dar acesso" (cabeça, linha de pedidos antigos, voltar para o Novo pedido); `MyRequestsPage` (ação na cabeça, linha agrupada, "Ao escritório", vazio); cabeça do `RespondView` (origem cliente: "Pedido ao escritório", etiqueta, aviso de sucesso, nota depois da lista); cabeça do pedido do mediador ("De {cliente}", etiqueta, nota da cliente); linha da tabela da ficha (etiqueta, Criado só com data); copy da notificação.
- **Copy:** constantes novas em `client_requests_copy.dart` e `respond_copy.dart`; `RequestCopy.originClient` passa a "Pedido pelo cliente" e ganha o par "Pedido por si" (lado do cliente).
- **Reutilizar sem mexer:** `CheckRow`, `RequestSheet` (leitura), `WorkSheet`, `ConfirmSheet`, `ButtonPair`, `InlineNotice`, `OfflineBar`, `MessageNote`, `TagLabel`, `ItemProgress`, `StageTrack`, `StatusStamp`, `SkeletonRows`, `ArchiveSuggestionNotice`.

## Tokens

Nenhum token novo. Usados: cores `papel`, `folha`, `tinta`, `tintaMedia`, `tintaTenue`, `regua`, `reguaForte`, `realce`, `cartolina` (sino aberto); `AppStroke.fino` e `seccao`; `AppRadius` de controlo e superfície; `AppSpace` s4 a s48; `AppSize.larguraLeitura`, `larguraFormulario`, `alvoPrincipal`, `colunaEtapa`, `colunaData`; `AppMotion` abaixo.

## Responsividade por ecrã

| Ecrã | Compacto (< 640) | Médio (640 a 1100) | Largo (> 1100) |
| --- | --- | --- | --- |
| Os meus pedidos | "Novo pedido" a toda a largura por baixo do apoio; ações das linhas por baixo | botão na cabeça à direita; coluna 640 | igual ao médio |
| Novo pedido | secções em coluna; "O que lhe vão pedir" depois da Nota; barra fixa com resumo em 2 linhas e botão a toda a largura | coluna 640; prévia depois da Nota; barra fixa | grelha 400 + resto: secções à esquerda, prévia à direita; barra fixa |
| Confirmação | folha inferior (até 90% da altura, com scroll) | diálogo de 480 | diálogo de 480 |
| Dar acesso de novo | coluna; botões iguais na barra | coluna 640 | coluna 640 |
| Ecrã por pedido | ação por baixo de cada escritório, a toda a largura | ação à direita da linha | igual ao médio |
| Responder (cabeça nova) | como na 003 | como na 003 | como na 003 (margem lateral) |
| Mediador | tabela em linhas empilhadas; notificações em ecrã inteiro | etapa por baixo do tipo; folha lateral | 3 colunas; folha lateral de 440 |

## Matriz de estados

| Ecrã | Populado | Vazio | A carregar | Erro | Offline | Desativado / limite |
| --- | --- | --- | --- | --- | --- | --- |
| Os meus pedidos | linhas agrupadas + "Pedido por si"; aviso "Pedido feito" depois de pedir | "Ainda não tem pedidos." + "Novo pedido" no corpo | como na 003 | como na 003 | como na 003 ("Novo pedido" continua a abrir: escolher funciona sem rede) | n/a |
| Novo pedido | 2 escritórios, 2 tipos, nota, prévia | nada escolhido: caixa tracejada; sem escritórios com acesso: "Ainda não pode pedir: nenhum escritório tem acesso aos seus dados." + "Só pode pedir um seguro a um escritório com acesso. Pode dar acesso de novo a um escritório a quem o retirou, ou responder a um pedido de acesso." e o grupo "Sem acesso", sem formulário nem barra | skeleton nos escritórios, nos tipos e na prévia; "Pedir" desativado | tipos não carregaram: "Não foi possível carregar os tipos de seguro. Tente de novo." + "Tentar de novo" no sítio; envio: dentro da folha | `OfflineBar` "Sem ligação à internet. Pode continuar a escolher; pedir fica disponível quando a ligação voltar."; "Dar acesso de novo" desativado | razões escritas por baixo do botão; limite diário: aviso na cabeça "Atingiu o limite de pedidos por hoje." / "Pode fazer até 5 pedidos por dia. Amanhã volta a poder pedir; os pedidos que já fez estão em «Os meus pedidos»." + botão desativado |
| Confirmação | lista de destinos | n/a | "A pedir…" com spinner | rede: "Tentar de novo"; limite: só "Voltar ao pedido" | não abre (botão desativado) | "Rever antes" desativado enquanto pede |
| Dar acesso de novo | resumo e texto | n/a | o da 001 | na barra, "Tentar de novo" | o da 001 | n/a |
| Ecrã por pedido | uma linha por escritório | n/a ("Propostas": "Ainda sem propostas.") | skeleton por linha de escritório | "Não foi possível abrir este pedido. Tente de novo." + "Tentar de novo"; não encontrado: "Pedido não encontrado" / "Este pedido não existe ou não é seu. Veja os seus pedidos na página inicial." + "Ver os meus pedidos" | `OfflineBar` "Sem ligação à internet. Está a ver o estado de cada escritório carregado às 10:32; pode não estar atualizado." | escritório com acesso retirado: carimbo, sem estado |
| Responder (cabeça) | aviso "Pedido feito" só na chegada | como na 003 | como na 003 | como na 003 | como na 003 | como na 003 |
| Mediador | etiqueta, "De", nota da cliente, notificação | como na 002/003 | idem | idem | idem | n/a |

Sem permissão: um escritório nunca vê os outros destinatários (nem o número); um pedido de outro cliente dá "Pedido não encontrado" (não diz que existe).

## Motion

| Elemento | Gatilho | Duração / curva (token) |
| --- | --- | --- |
| Mudança de ecrã | navegar | como na 002/003 (`AppMotion.base`, `entrar`) |
| `CheckRow` (escritório, tipo) | escolher / tirar | como na 002 (`rapido`, `mudar`) |
| Folha de um tipo em "O que lhe vão pedir" | escolher / tirar o tipo | entrar: opacidade + altura, `base`, `entrar`; sair: `rapido`, `sair` |
| Resumo da barra fixa e contador da nota | escolha muda | troca de texto em fade, `base`, `mudar` |
| `ConfirmSheet` | "Pedir…" | folha inferior: `lento`, `entrar` (sair `base`, `sair`); diálogo: `base`, `entrar`, escala de `AppMotion.escalaDialogo` a 1 |
| Botão "Pedir" para "A pedir…" | toque | rótulo em fade, `rapido`; spinner sem animação extra |
| Erro dentro da folha | resposta do servidor | `InlineNotice` entra com `base`, `entrar` |
| Escritório a quem voltou a dar acesso | volta ao Novo pedido | fundo `realce` que se desvanece em `AppMotion.realce`, `sair`; uma vez |
| Aviso "Pedido feito" | chega ao ecrã de destino | `base`, `entrar`; sem realce (regra 3) |
| Skeletons | a carregar | `AppMotion.pulsar`, opacidade mínima `pulsarMinimo` |

Com "reduzir movimento": tudo passa a corte direto; o realce fica estático e sai sem transição.

## Copy final (resumo; o texto exato está acima e nos renders)

- Verbos: "Novo pedido", "Pedir", "Pedir a N escritórios", "Pedir ao escritório", "A pedir…", "Pedido feito", "Rever antes", "Dar acesso de novo", "Dar acesso", "Ver o pedido", "Responder", "Continuar", "Ver". "Enviar ao escritório" fica só para as respostas.
- Etiquetas: "Pedido por si" (cliente), "Pedido pelo cliente" (mediador).
- Notificação ao mediador: "{cliente} iniciou um pedido de {tipo}".
- Tudo em português de Portugal, tratamento formal ("Escolha", "Diga"), sem termos técnicos ("concessão" e "grant" nunca aparecem: "acesso aos seus dados").

## Acessibilidade (verificar na implementação)

- `CheckRow` com rótulo semântico completo ("Ribeira Seguros, com acesso desde 12 nov 2026, escolhido"); a pista "Em curso com" faz parte do rótulo do tipo.
- Os grupos "Escritórios" e "Tipos de seguro" anunciam o máximo ("até 3", "até 5") e, quando atingido, a razão escrita.
- A razão de um botão desativado é lida com o botão (não só visual).
- Confirmação: foco no título ao abrir; "Rever antes" devolve o foco a "Pedir"; o erro dentro da folha é anunciado (região viva).
- Nomes de escritório longos quebram linha; nunca são cortados nos sítios onde identificam o destino (lista, confirmação, ecrã por pedido); só a linha de resumo de Os meus pedidos e a barra fixa usam reticências.
- Alvos de 48 (56 para as ações principais em compacto).

## Teste de cara de IA (renders)

Sem gradientes, sem cartões com sombra, sem chips coloridos, sem ícones decorativos nem ilustrações de sucesso. O sucesso é texto no sítio onde a cliente vai trabalhar a seguir. A única cor de estado é a dos carimbos já existentes. Os números das secções em `tintaTenue` e a régua de secção dão a estrutura sem caixas.

## Decisões em aberto (gate 2)

1. **Com 1 escritório, para onde vai a cliente (e o que abre a linha)?** A) há sempre ecrã por pedido, mesmo com 1 escritório (`pedido-um-escritorio-*`; spec 1.6 à letra); **B) com 1 escritório vai direto ao ecrã de resposta (`responder-pedido-feito-*`), e o ecrã por pedido só existe com 2 ou mais** (recomendado: menos um ecrã e um toque, e o ecrã por pedido com 1 linha só repete a cabeça). Em ambos, vários tipos levam a Os meus pedidos com o aviso.
2. **Verbo de criar o pedido.** **A) "Pedir" / "A pedir…" / "Pedido feito"** (recomendado: "Enviar" fica só para as respostas, e a cliente não confunde pedir com acabar); B) "Enviar pedido" / "A enviar…" / "Pedido enviado", como na spec.
3. **Vários escritórios já na 005a?** **A) sim, entre os que já têm acesso (até 3)**: é o que a spec 1.1, a fase 005a ("escritório(s)") e a matriz (C2 a A e B) pedem, e a 005c só junta a cola de uma 2.ª ligação (recomendado); B) só 1 escritório na 005a e a escolha múltipla na 005c, como sugere a linha da 005c ("vários escritórios no mesmo envio").
4. **Regra nova no DESIGN.md (proposta, não aplicada):** "Origem de um pedido: etiqueta `TagLabel` 'Pedido por si' (cliente) / 'Pedido pelo cliente' (mediador); 'Pedir' é criar, 'Enviar ao escritório' é enviar respostas." A) acrescentar ao vocabulário fixo depois do gate (recomendado); B) deixar só neste ficheiro.

## Notas para a 005b/005c

- **Escritório novo por ligação (005b/c):** entra na secção 1 com "Adicionar escritório" (ação de texto por baixo da lista) que abre a cola do código; o consentimento de um escritório novo é a variante do ecrã 3 com "passa a ter acesso aos seus dados" e sem a linha de pedidos antigos; ao voltar, a mesma entrada com `realce` e já escolhido. O vazio "sem escritórios" passa a ter "Adicionar escritório" como ação principal (spec: "Use a ligação que o seu mediador lhe enviou").
- **Recusado (005b):** no ecrã por pedido, a linha do escritório leva o carimbo inativo "Recusado" + "Este escritório não pode aceitar este pedido." e nenhuma ação; em Os meus pedidos, a contagem do grupo deixa de contar esse escritório.
- **Bloqueado (005b):** no Novo pedido, o escritório fica na lista de escritórios (não vai para "Sem acesso", porque o acesso mantém-se) com a caixa desativada e "Este escritório não está a aceitar novos pedidos seus neste momento." por baixo (sem carimbo, sem a palavra bloqueado). O mesmo texto como erro dentro da confirmação se acontecer entre escolher e pedir.
- **Limites por escritório (005b):** "O escritório não está a aceitar novos pedidos neste momento." dentro da confirmação, com só "Voltar ao pedido".
- **Mediador (005b):** "Recusar" no pedido de origem cliente como ação destrutiva com `ConfirmSheet`; "Bloquear cliente" na ficha, etiqueta "Bloqueado" só ao mediador.
- **3 escritórios:** o ecrã por pedido e a confirmação já aguentam 3 linhas; a linha de Os meus pedidos passa a "A 3 escritórios: {nomes}" com reticências à 2.ª linha.
- **006:** a secção "Propostas" do ecrã 4 é o sítio das propostas; o texto vazio não as promete com datas.

## Renders

Índice completo, tabela do gate e comando em `renders/README.md`. 98 PNG (3 tamanhos cada, mais as páginas inteiras e o storyboard).

| Ecrã | PNG |
| --- | --- |
| Storyboard | `renders/fluxo-005a.png` |
| Os meus pedidos | `renders/meus-pedidos-*`, `meus-pedidos-completo-*`, `meus-pedidos-pedido-feito-*`, `meus-pedidos-vazio-*` |
| Novo pedido | `renders/novo-pedido-*` (normal, completo, inicio, um-escritorio, acesso-dado, sem-escritorios, limite, a-carregar, erro, offline, confirmar, a-pedir, erro-envio, limite-envio) |
| Dar acesso de novo | `renders/dar-acesso-*`, `dar-acesso-completo-telemovel`, `dar-acesso-erro-*` |
| Ecrã por pedido | `renders/pedido-*` (normal, completo, um-escritorio, acesso-retirado, a-carregar, erro, offline, nao-encontrado) |
| Responder (cabeça nova) | `renders/responder-pedido-feito-*`, `responder-pedido-feito-completo-telemovel` |
| Mediador | `renders/mediador-ficha-*`, `mediador-pedido-*`, `mediador-pedido-completo-*`, `mediador-notificacoes-*` |

Goldens de `test/design_review/` só no modo 2 (polimento), depois da implementação.
