# 03 Design: 006a Pedido público (registo aberto, publicar, adesão e leitura do resumo)

> **Gate 2, 1.ª volta da 006a.** Âmbito: stories 1, 2, 3.1 a 3.3, 4.1 a 4.3, 5.1 a 5.5 e 7.1 de `02-spec.md`, com as decisões do gate 1 (última linha de `docs/decisions.md`, que prevalece sobre as "Decisões em aberto" da spec). A 006b (ofertas, escolha, prémio firme, Recusar, Bloquear) e a 006c (contadores, suspensão, limite de leitura, lembretes, retenção, admin) têm design próprio; o que já fica preparado está em "Notas para a 006b/006c". Renders em `renders/` (índice, tabela do gate e comando em `renders/README.md`).
> Classificação: **refinamento com extensão**. A identidade da 001 à 005a (papel e tinta, separador de pasta, réguas em vez de cartões, carimbos, colofão, regras "Hierarquia e separação" e "Feedback e estados") mantém-se. A 006a junta 6 ecrãs ao cliente (criar conta, escolher o caminho, formulário, pré-visualização, ecrã do pedido público, e a secção nova em Os meus pedidos), uma folha e 2 ecrãs ao mediador, e muda a página Entrar da 001. **Nenhum token novo, nenhuma cor nova, nenhuma fonte nova, nenhum ícone novo** (os ícones usados já existem em `lib/` ou no subconjunto da 005a). Exceção declarada: o widget do Cloudflare Turnstile é externo (300 × 65, aspeto dele).

## Diagnóstico

- **Tarefa principal:**
  - **Cliente:** descrever um seguro sem se identificar, ver exatamente o que vai ser publicado e publicar sem ajuda.
  - **Mediador:** escolher de onde recebe e ler resumos sem ter nada que identifique o cliente.
- **O tema que manda em tudo é a confiança.**
  - O cliente tem de ver de relance o que é público e anónimo e o que só se partilha depois, e só com o escritório que escolher.
  - O mediador tem de perceber que vê só um resumo e que os dados chegam apenas se for escolhido.
- **O que falharia com o default:**
  - um `Stepper` de 3 ou 4 passos com `DropdownButton`s;
  - uma pré-visualização num `AlertDialog` com "Confirmar";
  - um `Checkbox` "Li e aceito" pequeno ao lado de "Publicar";
  - um `SnackBar` "Publicado!";
  - do lado do mediador, `Card`s com sombra e um chip "Novo" colorido.

  Nada disso diz quem vê o quê, e a pré-visualização num diálogo parece um passo para despachar.
- **O que tem de ficar evidente:**
  1. Em cada ecrã do cliente: quem vê, o que vê, e o que fica com ele até escolher.
  2. O resumo é **o mesmo objeto** na pré-visualização, no pedido do cliente e no ecrã do mediador. O cliente vê o que o escritório vê, letra a letra.
  3. Publicar é uma autorização registada, não um botão qualquer.
  4. Do lado do mediador, a ausência do cliente é dita, não só sentida ("O que o escritório não vê").

## Direção

- **Escolhida: "O mesmo papel dos dois lados".**
  - O resumo público é uma **folha** (`folha` sobre `papel`, a mesma superfície da folha de pedido da 002/003): tipo, "Pedido público em {distrito}", referência, lista de definição rótulo | valor, e um pé em `registo`.
  - A folha é idêntica na pré-visualização, no ecrã do pedido do cliente e no resumo do mediador. Só muda o que está à volta dela.
  - À volta, o cliente tem sempre o par **"Quem vê" / "Fica consigo até escolher"** (ícones `visibility` / `visibility_off`, rótulos com régua). O mediador tem "O que o escritório não vê".
  - A escolha do caminho no Novo pedido usa o mesmo vocabulário em linhas paralelas: **Quem vê / O que vê / Depois**.
- **Porquê:**
  - A confiança não vem de um texto tranquilizador; vem de o cliente reconhecer a mesma folha quando a vê do lado de lá.
  - Mostrar ao lado o que **não** vai, em vez de esconder, responde à pergunta antes de ela ser feita.
  - Os campos simplificados pelo servidor (P2) levam a marca `visibility_off` + "Simplificámos isto para não ser reconhecido. Escolheu {valor}." só do lado do cliente.
- **Descartadas:**
  1. **Wizard com `Stepper` e listas pendentes, e pré-visualização num diálogo modal.** É o caminho mais previsível. O resumo aparece como um passo a despachar, e o "quem vê" cabe mal num diálogo.
  2. **Uma pergunta por página, com o resumo a crescer ao lado em tempo real.** Mostraria valores antes de o servidor os generalizar, por isso o cliente veria uma coisa e o escritório outra (contra 2.4). Além disso, são 11 páginas para 11 escolhas.
- **Vocabulário:**
  - **"Oferta"** (nunca "proposta" nem "orçamento", spec 3.4; "proposta de seguro" é outro documento).
  - **"Pedido público"** (etiqueta e título).
  - **"Publicar"** (criar), **"Cancelar o pedido"** (fechar), **"Escritórios aderentes"** (quem recebe).
  - **"Receber pedidos públicos"** (adesão; "Ligado" e "Desligado" como estado).

## Fixtures (renders e goldens)

- **Cliente novo:** Joana Rebelo Antunes, joana.antunes@exemplo.pt, conta aberta a 3 dez 2026, sem escritórios com acesso.
  - Pedido de Automóvel em Braga, publicado a 3 dez 2026, 10:40, aberto até 8 dez 2026, referência `7KQ-4M2`.
  - Respostas: 30 a 39 anos, carta há 10 ou mais anos, Mitsubishi Eclipse Cross (simplificado para **SUV**), 2019 a 2020, híbrido, particular, garagem sim, sinistros: nenhum, com danos próprios (com franquia), renovação em março.
- **Multirriscos:** Bragança, rural, moradia isolada (simplificada para **Moradia**), 150 a 175 m², 1990 a 1999, proprietária, 175.000 a 200.000 € (edifício), 25.000 a 30.000 € (recheio), obras há mais de 30 anos, sem alarme, 50 a 59 anos.
- **Cliente com escritórios:** Maria do Carmo Figueiredo (da 005a), com acesso dado a Ribeira Seguros e ao Gabinete de Mediação de Seguros Vale do Sousa & Filhos, Lda.
  - 3 pedidos públicos no Porto: à espera, sem ofertas e cancelado.
  - Um Automóvel que terminou sem ofertas a 8 dez 2026.
- **Mediadora:** Ana Martins (Ribeira Seguros, Porto, n.º ASF de exemplo `407 285 113`), com 2 tipos e 3 distritos (Braga, Porto, Viana do Castelo).
  - 23 pedidos abertos, 6 por página.
  - Referências aleatórias (`7KQ-4M2`, `R3P-9XA`, `M8T-2HC`, `B6W-7LD`, `Z4N-8QE`, `H2V-5JR`).

## Estrutura comum

- **Cliente:**
  - `FolderTabs` "Os meus dados"; sem sessão, "Acesso" (como na 001).
  - `PageFrame` com coluna de leitura 640 (`larguraLeitura`).
  - Formulário e pré-visualização com barra fixa (`PageFrame.bottom`).
  - Voltar com `TextAction` e seta, como na 003/005a.
- **Mediador:**
  - `FolderTabs` do escritório.
  - A entrada vive em Clientes (grupo "A sua conta e o escritório", regra de polimento da 004a), mais uma linha por baixo da cabeça quando a adesão está ligada.
  - Lista em tabela `larguraLista` (1040); o resumo em coluna 640.
- **Regra de fundo:**
  - Nenhum ecrã do mediador mostra nome, email, telefone, morada, data exata ("Publicado hoje", "há 1 dia"), outros pedidos do cliente nem as ofertas de outros escritórios.
  - A folha do mediador não permite selecionar texto (spec 5.3: sem copiar tudo); a do cliente sim.

## Ecrãs

### 1. Criar conta de cliente [sem sessão; novo] e Entrar [001; muda]

- **Hierarquia:**
  1. Título "Criar conta de cliente".
  2. O que é a plataforma (1 frase).
  3. "Como funciona um pedido público" (3 passos numerados).
  4. O formulário (Nome, Email, Verificação).
  5. Privacidade e "Continuar com o email".
  6. "Já tem conta?"
- **Composição:**
  - Largo: grelha 400 + 400 com `s72` entre colunas (`larguraFormulario`). Formulário à esquerda; os passos à direita, alinhados com o primeiro campo.
  - Compacto e médio: os passos vêm antes do formulário, porque o cliente tem de saber ao que vai antes de dar o email.
  - Os passos são uma lista com números Source Serif em `tintaTenue` e régua fina entre eles. Por baixo: "Também pode pedir a um escritório que já conhece, se lhe der acesso aos seus dados."
  - Nome tem ajuda "Como quer ser tratado pelos escritórios a quem der acesso."
  - Verificação: o widget Turnstile no tamanho dele, com ajuda "Protege a plataforma contra contas criadas por programas."
  - "Ao continuar, aceita o aviso de privacidade." + `TextAction` "Ler o aviso de privacidade" + "Versão 2026-12-03 · rascunho" em `registo`.
  - `PrimaryButton` a toda a largura da coluna (56).
  - "Já tem conta?" + `SecondaryButton` "Entrar".
- **Enviado (resposta neutra, 1.2 e 1.3):**
  - É igual para conta nova, conta existente, email de mediador ou admin, e registo ou link acima do limite.
  - `InlineNotice` com o ícone de email: "Se este email puder ser usado, o link chega a **{email}** dentro de alguns minutos. Abra-o neste dispositivo: se já tiver conta, entra nela. Veja também a pasta de spam."
  - Ações: "Enviar outra vez" desativado com a razão "Pode enviar outra vez daqui a 1 minuto.", e "Usar outro email".
  - Por baixo, em `corpoPequeno` `tintaMedia`: "O link confirma o seu email. Sem ele, não é possível publicar pedidos."
- **Entrar (001):**
  - Ganha no fim um terceiro bloco igual ao do link mágico: "Ainda não tem conta?" / "Pode pedir um seguro sem se identificar e só partilhar os seus dados com o escritório que escolher." + `SecondaryButton` "Criar conta de cliente" à largura da coluna.
  - Nada mais muda.
- **Email do link:** assunto "O seu link de acesso", "Abra este link para confirmar o seu email e entrar no ProDossier. Se não pediu este link, ignore este email." + "Confirmar e entrar".
- **Depois do link:** Os meus pedidos vazio (ecrã 6).
- **Componentes:** `PageFrame` sem sessão, `FolderTab`, `LabeledField`, `TextBox`, `PrimaryButton`, `SecondaryButton`, `TextAction`, `InlineNotice`, `ReasonNote`, `OfflineBar`, `Colophon` sem sessão. O Turnstile entra num contentor de 65 de altura e não se estiliza.

### 2. Novo pedido: escolher o caminho [cliente com escritórios com acesso; novo, antes do Novo pedido da 005a]

- **Hierarquia:**
  1. "Novo pedido" + "Escolha a quem pede. Pode usar os dois caminhos para o mesmo seguro."
  2. Os dois caminhos, com o mesmo peso.
  3. A nota dos tipos.
- **Composição:**
  - Largo: duas colunas iguais com `s48` entre elas. Compacto e médio: um caminho por baixo do outro.
  - Cada caminho tem:
    - título `subtitulo` com régua de secção;
    - 3 linhas rótulo | texto (`colunaNatureza` + resto; em compacto o rótulo fica por cima);
    - `SecondaryButton` com seta, de 56.
  - **Nenhum dos dois é principal:** é uma decisão do cliente sobre os seus dados, por isso os dois botões são iguais.
  - "A escritórios com acesso aos seus dados":
    - Quem vê: {nomes}
    - O que vê: "Os seus dados e documentos, como já hoje."
    - Depois: "Responde à lista do que cada escritório precisa."
    - Botão: "Pedir a estes escritórios"
  - "Pedido público, sem se identificar":
    - Quem vê: "Escritórios aderentes do distrito que indicar, que ainda não têm acesso aos seus dados."
    - O que vê: "Um resumo do que precisa, sem nome, contactos nem documentos."
    - Depois: "Recebe até 3 ofertas e só partilha os seus dados com o escritório que escolher."
    - Botão: "Fazer pedido público"
  - Nota: "Pedido público só para Automóvel e Multirriscos Habitação. Os outros seguros pede-os a um escritório com acesso."
- **Sem escritórios com acesso** (spec 2.1): esta página não existe; "Novo pedido" abre logo o formulário (ecrã 3, variante).
- **Desvio:** com acesso retirado ou pendente e nenhum ativo, recomendo mostrar também esta página. O caminho A leva ao estado "sem escritórios" da 005a ("Dar acesso de novo"). A frase "Ainda não partilha dados com nenhum escritório" só é verdade quando nunca partilhou. O flutter-dev decide pela lista de concessões; se for difícil, fica à letra da spec.
- **Componentes:** `PageFrame`, `SectionHeader`, `RuledList` de definição, `SecondaryButton`, `SkeletonRows`.

### 3. Formulário do pedido público [cliente; novo]

- **Hierarquia:**
  1. "Pedido público" + o que fazer.
  2. O que os escritórios veem e o que nunca veem.
  3. As secções numeradas.
  4. A barra fixa com o progresso e "Ver como os escritórios o veem".
- **Composição:**
  - **Cabeça:** "Pedido público" + "Escolha as respostas que descrevem o seguro que quer. Depois vê o resumo, antes de publicar."
    - Sem escritórios: "Ainda não partilha dados com nenhum escritório. Pode receber ofertas sem se identificar."
  - Compacto e médio: uma linha com `visibility_off`: "Os escritórios veem só estas respostas. Nunca veem o seu nome, contactos, morada, matrícula nem documentos."
  - Largo: grelha `larguraFormulario` 400 + resto (como o Novo pedido da 005a). À direita, uma coluna fixa ao scroll: "O que os escritórios veem", com "Veem" (as respostas, o distrito, "há n dias") e "Nunca veem" (nome, email e telefone; morada, matrícula e NIF; documentos e outros pedidos).
  - **1 Tipo de seguro:** "Um seguro por pedido." + rádios em linhas com régua (Automóvel, Multirriscos Habitação).
    - Com escritórios: "Os outros seguros ainda não estão disponíveis em pedido público. Pode pedi-los a um escritório com acesso aos seus dados." + `TextAction` "Pedir a um escritório com acesso".
    - Sem escritórios: "Por agora, o pedido público é só para estes dois seguros."
    - Desvio à 2.2: uma linha em vez de 9 tipos desativados.
  - **Automóvel:**
    - **2 Onde e quem:** Distrito onde o carro fica; A sua idade ("O seguro fica em seu nome."); Há quantos anos tem carta.
    - **3 O carro:** Marca e modelo ("Escreva para procurar. Se não o encontrar, escolha o tipo de carro."); Ano da matrícula; Combustível; Uso; Dorme numa garagem?
    - **4 O seguro:** Sinistros nos últimos 3 anos ("Acidentes ou danos que participou ao seguro."); Cobertura que quer, com uma linha de explicação em cada opção; Mês de renovação (opcional) ("Quando acaba o seguro que tem agora.").
  - **Multirriscos:**
    - **2 A casa:** distrito, zona, tipo de imóvel, área ("A área útil, aproximada."), ano de construção, últimas obras de canalização ou eletricidade, alarme.
    - **3 Quem faz o seguro:** proprietário ou arrendatário; idade.
    - **4 Capitais:** "Escolha o valor mais próximo. O escritório confirma-o depois, com os dados completos."
      - Capital do edifício: "O custo de reconstruir a casa, não o preço de venda. Só para proprietários." Desaparece com "Arrendatário".
      - Capital do recheio: "O valor do que tem em casa: móveis, eletrodomésticos, roupa."
    - A ordem do formulário agrupa por assunto; a folha do resumo segue a ordem da spec (M1 a M11).
  - **Tipos de controlo:**
    - 2 ou 3 opções curtas: rádios na mesma linha.
    - 4 ou mais, ou com explicação: rádios em linhas com régua.
    - Listas longas (distrito, idade, ano, área, capitais, modelo): campo de escolha de 52 com "Escolher" ou "Alterar". Abre uma lista com rádios: em compacto numa folha inferior, em médio e largo ancorada ao campo.
    - **Nenhuma caixa de texto livre.** O modelo procura-se, mas só se escolhe da lista.
  - **Barra fixa:**
    - "{Tipo} · {n} de 11 respostas" + (médio e largo) "Os escritórios veem só estas respostas, sem o seu nome."
    - `PrimaryButton` "Ver como os escritórios o veem", com seta.
    - Antes do tipo: "Nenhum seguro escolhido" e o botão desativado com "Escolha o tipo de seguro."
  - **Incompleto:** o botão não fica desativado por faltarem respostas. Ao carregar, as perguntas em falta mostram o erro no sítio ("Escolha o ano da matrícula.", "Escolha o combustível.") e o ecrã desce até à primeira.
    - Na barra: "Faltam 2 respostas: Ano da matrícula e Combustível."
    - Assim o cliente nunca fica sem saber porque não avança.
- **Componentes:**
  - `PageFrame` com `bottom`, `SectionHeader` numerado, `LabeledField`.
  - Rádio de linha: a `CheckRow` da 002 com a variante rádio.
  - Campo de escolha: o campo de 52 com `TextAction` à direita; lista em `ActionSheet` (compacto) ou ancorada (médio e largo).
  - `StickyPanelLayout` (coluna da direita), `InlineNotice`, `OfflineBar`, `ReasonNote`, `SkeletonRows`.

### 4. Pré-visualização: "Assim o veem os escritórios" [cliente; novo]

- **Hierarquia:**
  1. Título + "Confira antes de publicar. Depois de publicado, este resumo não muda."
  2. A folha pública.
  3. "Quem vê este resumo" e "Fica consigo até escolher".
  4. Autorização.
  5. Barra: a frase da autorização + Publicar e Alterar respostas.
- **Composição:**
  - Largo: grelha 640 (a folha) + resto com `s48`. À direita, os dois grupos de ícone + rótulo com régua; cada linha é uma frase.
  - Compacto e médio: a linha `visibility_off` por baixo da cabeça ("Os escritórios veem só este resumo. Nunca veem o seu nome, contactos, morada, matrícula nem documentos."; em Multirriscos sem "matrícula"), a folha, e depois os dois grupos.
  - **Folha:** tipo em `subtitulo`, "Pedido público em {distrito}", "Ref. atribuída ao publicar" em `registo`.
    - Linhas rótulo (`corpoPequeno` `tintaMedia`, coluna `colunaData` 248) | valor (`corpo`). Em compacto, o rótulo fica por cima do valor.
    - Campo simplificado: por baixo do valor, `visibility_off` + "Simplificámos isto para não ser reconhecido. Escolheu {valor original}." em `corpoPequeno` `tintaMedia`.
  - **Quem vê este resumo:**
    - "Escritórios aderentes que recebem pedidos de {tipo} em {distrito}."
    - "Não o veem os escritórios que já têm acesso aos seus dados."
    - "Cada escritório pode dar uma oferta; no máximo 3."
  - **Fica consigo até escolher:**
    - "O seu nome, email e telefone."
    - "A morada, a matrícula e os documentos."
    - "Só os partilha se escolher uma oferta, e só com esse escritório."
  - **Autorização** (secção com régua):
    - "Ao publicar, autoriza que este resumo seja mostrado aos escritórios aderentes que recebem pedidos de {tipo} em {distrito}, até o pedido fechar. Pode cancelar quando quiser: os escritórios deixam de o ver."
    - `TextAction` "Ler o texto completo" + "Versão do texto: 2026-12-03 · rascunho".
  - **Barra fixa:**
    - Texto: "Ao publicar, autoriza que os escritórios aderentes vejam este resumo." (`corpoForte`) / "Fica registado com data e hora." Em compacto, numa só linha `corpoPequeno`.
    - `ButtonPair` de botões iguais (56): **Publicar** (cheio) | **Alterar respostas** (contorno). Em largo e médio, Publicar à direita; em compacto, empilhados, com Publicar em cima.
    - Não há caixa "Li e aceito": o botão é a aceitação, e a frase está colada a ele (consentimento registado com versão, como na 001).
- **Desvio à 2.4:** "Visível para…" e "Não é visto por…" passam a linhas do grupo "Quem vê este resumo", com o mesmo conteúdo.
- **Componentes:** `PageFrame` com `bottom`, folha pública (**componente novo**, `PublicSummarySheet`), grupo de linhas com ícone (composição de `SectionHeader` pequeno + `RuledList`), `ButtonPair`, `InlineNotice`, `SkeletonRows`, `ReasonNote`.

### 5. Pedido público [cliente; novo]

- **Hierarquia:**
  1. Tipo (título).
  2. "Pedido público em {distrito}, sem o seu nome" + "Publicado a {data, hora}".
  3. Estado: ícone + frase.
  4. Ofertas.
  5. O que os escritórios veem (a folha).
  6. Cancelar.
- **Composição** (coluna 640 nos três tamanhos):
  - **Linha de estado:**
    - "À espera de ofertas, até 8 dez 2026" (`corpoForte`, ícone `schedule`) + "Fecha mais cedo se chegarem 3 ofertas."
    - "Terminou sem ofertas a {data}" (ícone `schedule`, em `tintaMedia`).
    - "Cancelado por si a {data, hora}" (ícone `block`).
  - **Logo depois de publicar:** `InlineNotice` de sucesso "Pedido publicado." / "Os escritórios aderentes da zona foram avisados. Quando chegar uma oferta, avisamos por email e aqui." Tem o passo seguinte, regra 2 de "Feedback e estados".
  - **Ofertas** (vazio, não é aviso):
    - "Ainda sem ofertas." / "Os escritórios aderentes da zona foram avisados. Pode receber até 3, até {data}. Quando escolher uma, decide se dá acesso aos seus dados a esse escritório, e só a esse."
    - Logo depois de publicar, sem a 1.ª frase, que já está no aviso.
  - **Sem ofertas (3.3):**
    - "Nenhum escritório deu uma oferta." / "Acontece quando há poucos escritórios aderentes na zona. Pode publicar um novo pedido público ou pedir a um escritório que já tem acesso aos seus dados."
    - Dois `SecondaryButton` iguais: "Fazer novo pedido público" e "Pedir a um escritório com acesso" (o 2.º só com escritórios).
    - Por baixo: "Um pedido novo conta para o limite de 5 publicações em 30 dias."
    - Desvio à tabela de estados ("Nenhum escritório respondeu"): "responder" já é o verbo da 003.
  - **O que os escritórios veem:**
    - "Veem-no os escritórios aderentes que recebem pedidos de {tipo} em {distrito}. Não o veem os escritórios que já têm acesso aos seus dados."
    - A folha, igual à do mediador e com a referência, mais as marcas de simplificação (só do cliente).
    - Pé da folha: "Publicado hoje · Ofertas: 0 de 3 · Aceita ofertas até {data}". Fechado: "Ofertas: 0 de 3 · Cancelado a / Fechado a {data}".
  - **Cancelar:**
    - Bloco no fim com régua: "Se já não precisar deste pedido, pode cancelá-lo. Os escritórios deixam de o ver." + `SecondaryButton` de contorno `erro` "Cancelar o pedido".
    - Confirmação `ConfirmSheet`: "Cancelar o pedido público de Automóvel?" / "Os escritórios deixam de o ver de imediato e deixa de poder receber ou escolher ofertas deste pedido." / "Não se desfaz. Para pedir de novo, publica um pedido novo."
    - Botões: destrutivo "Cancelar o pedido" | contorno "Manter o pedido", iguais.
- **Componentes:** `PageFrame`, `SectionHeader`, linha de estado (composição ícone `iconePequeno` + texto, como a `StageTrack` sem trilho), `PublicSummarySheet`, `InlineNotice`, `ConfirmSheet`, `SecondaryButton` (variante perigo, já usada em "Retirar acesso" da 001), `SkeletonRows`.

### 6. Os meus pedidos [cliente; evolução da 005a]

- **Com pedidos públicos:**
  - Secção nova **"Pedidos públicos"** (+ contagem) depois de "Por responder" e antes de "Com quem partilho".
  - Apoio: "Veem-nos só os escritórios aderentes da zona, sem o seu nome. Não os veem os escritórios que já têm acesso aos seus dados."
  - Cada linha:
    - tipo + `TagLabel` "Pedido público";
    - "Em {distrito}, sem o seu nome";
    - ícone + estado ("À espera de ofertas, até {data}", "Terminou sem ofertas a {data}", "Cancelado a {data}");
    - "Publicado a {data}" em `registo`;
    - `SecondaryButton` "Ver o pedido".
  - Uma secção própria, e não misturada em "Por responder": o pedido público não tem lista para o cliente responder.
- **Vazio** (cliente acabado de registar; muda a cópia da 005a):
  - Apoio da cabeça: "Os seguros que pedir e os pedidos dos escritórios com quem partilhar os seus dados."
  - Corpo: "Ainda não tem pedidos." / "Pode pedir um seguro sem se identificar: descreve o que precisa e os escritórios da sua zona dão-lhe uma oferta. Só partilha os seus dados com o escritório que escolher." + `PrimaryButton` "Novo pedido".
  - "Com quem partilho": "Ainda não partilha os seus dados com nenhum escritório."

### 7. Adesão do escritório [mediador; Clientes + folha lateral]

- **Entrada:**
  - Linha "Pedidos públicos" no grupo "A sua conta e o escritório" (fim de Clientes).
  - Desligado: "Ainda não recebe pedidos públicos: resumos de clientes sem acesso, sem nome nem contactos." + "Desligado" em `registo` + `TextAction` "Receber pedidos públicos".
  - Ligado: "Resumos de clientes sem acesso, nos tipos e distritos que escolheu." + "Ligado · 2 tipos · 3 distritos" + "Alterar".
  - Ligado, também por baixo da cabeça de Clientes: uma linha "Pedidos públicos · 6 abertos nos seus tipos e distritos" + `TextAction` "Ver pedidos públicos" com seta.
- **Folha "Receber pedidos públicos"** (folha lateral 440 em médio e largo, página inteira em compacto):
  - **Apoio:** "Clientes sem relação com o escritório descrevem o que precisam num resumo, sem nome, contactos nem documentos. O escritório vê os resumos dos tipos e distritos que escolher."
  - **Nota:** "Os dados de um cliente só chegam ao escritório se ele o escolher. Vale para todo o escritório: todos os mediadores veem os pedidos e qualquer um pode alterar isto."
  - **O escritório:** Distrito do escritório (campo de escolha); N.º de registo na ASF, com ajuda "Os clientes veem-no ao lado do nome do escritório."
  - **Tipos de seguro** (contagem): `CheckRow` Automóvel e Multirriscos Habitação + "Por agora, só estes dois tipos têm pedido público."
  - **Distritos** (contagem "3 escolhidos"): "Por omissão, o distrito do escritório. Os pedidos mostram o distrito do risco." + 20 `CheckRow` em 2 colunas.
  - **Termos dos escritórios:**
    - "Não pôr contactos nas ofertas nem pedir contactos ao cliente antes de ele escolher."
    - "Não tentar identificar o cliente a partir do resumo."
    - "Não copiar nem recolher resumos de forma automática."
    - "Dar ofertas honestas, que o escritório possa confirmar com os dados completos."
    - `TextAction` "Ler os termos completos" + versão.
  - **Botões empilhados** a toda a largura (na folha de 440 o par não cabe sem quebrar): "Ligar e aceitar os termos" (cheio) e "Cancelar" (contorno).
- **Depois de ligar:** a folha fecha. A linha da conta passa a "Ligado" com fundo `realce` que se desvanece, e aparece a entrada por baixo da cabeça. Sem toast: o resultado está à vista (regra 3).
- **Alterar:**
  - A mesma folha, com "Guardar alterações".
  - No fim, `TextAction` perigo "Deixar de receber pedidos públicos".
  - Abre `ConfirmSheet` "Deixar de receber pedidos públicos?" / "Os mediadores do escritório deixam de ver os pedidos públicos de imediato. Pode voltar a ligar quando quiser." / "Deixar de receber" | "Manter ligado".
- **Notificação no sino:** "Novo pedido público: {tipo}, {distrito}" (5.4; sem mais nada) + "Por ler · {data, hora}".

### 8. Pedidos públicos (lista) e resumo [mediador; novos]

- **Lista:**
  - **Cabeça:** "Pedidos públicos" + "Resumos publicados por clientes sem acesso ao escritório. Não mostram nome, contactos nem documentos." + linha `registo` "{tipos} · {distritos}" + `TextAction` "Alterar tipos e distritos".
  - **Filtros:** Tipo e Distrito, como campos de escolha ("Todos").
  - **Tabela (largo):** Pedido (tipo como ligação + "Ref. {ref}" em `registo` + linha de resumo "SUV · 2019 a 2020 · híbrido · danos próprios · 30 a 39 anos") | Distrito (`colunaAcao`) | Ofertas ("0 de 3" + barra de 3 segmentos, `colunaEstado`) | Publicado ("Hoje", "Há 1 dia" + "Ofertas até {data}", `colunaEtapa`).
  - **Médio:** Pedido | Ofertas; o distrito e "publicado há n dias" descem para a linha do pedido.
  - **Compacto:** linhas empilhadas, com "Ofertas: n de 3".
  - **Paginação:** "A mostrar 6 de 23" + "Mostrar mais".
  - **Ordem:** do mais recente.
  - Nada destaca pedidos "novos" com cor; o sino é o aviso.
- **Resumo:**
  - "Pedido público" + "Um resumo publicado por um cliente. Não mostra nome, contactos nem documentos."
  - A folha (sem as marcas de simplificação: o mediador não sabe o que foi simplificado).
  - Grupo `visibility_off` "O que o escritório não vê": "Quem é o cliente. Os dados dele só chegam ao escritório se ele escolher o escritório; a partir daí, é um pedido normal." / "Os outros pedidos deste cliente, e o que os outros escritórios fizerem com este."
  - Só leitura na 006a (5.5): sem "Dar oferta".
- **Indisponível** (fechado, cancelado, fora da adesão, ou o cliente deu acesso entretanto; sem distinguir): "Este pedido já não está disponível" / "Veja os pedidos públicos abertos nos seus tipos e distritos." + "Ver pedidos públicos".

## Alterações à 005a (em implementação)

- **Decisão sobre "Propostas" (recomendação A, ver Decisões):**
  - A secção "Propostas" do ecrã por pedido da 005a **sai**. As constantes `proposals`, `noProposals` e `noProposalsHelp` de `client_requests_copy.dart` deixam de ser usadas.
  - A frase passa para o fim do apoio da secção "Escritórios": "Depois de analisar o pedido, cada escritório contacta-o diretamente."
  - **"Ofertas" existe só no pedido público.** Nos pedidos a escritórios com acesso não há ofertas na app, e uma secção sempre vazia promete o que não vem. "Propostas" também não pode ficar: a spec proíbe a palavra (3.4) e o mesmo cliente veria "Propostas" num ecrã e "Ofertas" no outro.
  - Na 006b, o pedido nascido de uma escolha ganha o bloco "Pedido público" (resumo e oferta escolhida) no sítio onde estava "Propostas".
- **Novo pedido da 005a:**
  - O voltar passa a "Novo pedido" (a página de escolha), quando se chega por ela.
  - O estado "sem escritórios" só aparece pelo caminho do ecrã 2 (ver desvio).
- **Os meus pedidos:** a secção "Pedidos públicos" (ecrã 6) e a cópia do vazio.
- **Entrar (001):** o bloco "Ainda não tem conta?".
- **Clientes (004a):** a linha "Pedidos públicos" no grupo da conta e a entrada por baixo da cabeça.

## Componentes novos e alterados (para o flutter-dev)

- **Novos:**
  - `PublicSummarySheet`: a folha, com parâmetros `showSimplifications` (cliente) e `selectable` (falso no mediador).
  - `PublicRegistrationPage`, `NewRequestChoicePage`, `PublicRequestFormPage`, `PublicRequestPreviewPage`, `PublicRequestPage`, `PublicRequestsListPage`, `PublicRequestSummaryPage`.
  - Folha `PublicRequestsAdhesionSheet`.
  - Campo de escolha (`ChoiceField`: valor + "Escolher"/"Alterar", abre a lista). É o único widget de base novo.
- **Variantes:**
  - `CheckRow` em modo rádio (mesmo desenho, ícone `radio_button_checked`/`unchecked`).
  - Linha de definição rótulo | valor (já existe na folha de pedido da 003; extrair se o flutter-dev achar).
- **Reutilizar sem mexer:** `PageFrame`, `FolderTab`, `SectionHeader`, `RuledList`, `CheckRow`, `ButtonPair`, `ConfirmSheet`, `SideSheet`, `ActionSheet`, `InlineNotice`, `OfflineBar`, `ReasonNote`, `TagLabel`, `ItemProgress` (os 3 segmentos de "n de 3"), `SkeletonRows`, `StickyPanelLayout`, `Colophon`, `NotificationBell`.

## Tokens

- **Nenhum token novo.**
- **Cores:** `papel`, `folha`, `tinta`, `tintaMedia`, `tintaTenue`, `regua`, `reguaForte`, `realce`, `erro`, `cartolina`.
- **Traços e raios:** `AppStroke.fino`, `controlo` e `seccao`; `AppRadius` de controlo e superfície.
- **Espaço:** `AppSpace` s4 a s72.
- **Tamanhos:** `AppSize.larguraFormulario`, `larguraLeitura`, `larguraLista`, `campo`, `alvoMinimo`, `alvoPrincipal`, `icone`, `colunaData` (rótulo das linhas da folha), `colunaNatureza` (rótulo Quem vê / O que vê / Depois), `colunaAcao`, `colunaEstado`, `colunaEtapa` (colunas da lista), `folhaLateral`, `dialogo`.
- Reutilizar `colunaData` (248) e `colunaNatureza` para rótulos de listas de definição é uma extensão de uso, proposta em Decisões (4).
- **Exceção:** o Turnstile (300 × 65, cores e texto do Cloudflare).

## Responsividade por ecrã

| Ecrã | Compacto (< 640) | Médio (640 a 1100) | Largo (> 1100) |
| --- | --- | --- | --- |
| Criar conta | passos, depois formulário; botões a toda a largura | igual, coluna 400 | 400 + 400: formulário e passos lado a lado |
| Escolher o caminho | caminhos empilhados; rótulos por cima | empilhados; rótulo à esquerda | 2 colunas iguais |
| Formulário | linha "Nunca veem"; lista de distritos em folha inferior; barra com 1 linha + botão a toda a largura | linha "Nunca veem"; lista ancorada; barra em 2 linhas + botão | 400 + coluna fixa "O que os escritórios veem"; barra igual ao médio |
| Pré-visualização | linha "Nunca veem", folha, grupos; barra com frase curta e botões empilhados | igual, botões lado a lado | folha 640 + grupos à direita |
| Pedido público | coluna; botões de sem ofertas empilhados | coluna 640 | coluna 640 |
| Adesão | página inteira, botões no fim | folha lateral 440 | folha lateral 440 |
| Lista | linhas empilhadas; filtros lado a lado | Pedido + Ofertas | 4 colunas |
| Resumo (mediador) | coluna; rótulo por cima do valor | coluna 640 | coluna 640 |

## Matriz de estados

| Ecrã | Populado | Vazio | A carregar | Erro | Offline | Desativado / limites |
| --- | --- | --- | --- | --- | --- | --- |
| Criar conta | preenchido, verificação feita | início: Turnstile "A verificar…" | botão "A enviar…" (spinner; não renderizado, igual a "A publicar…") | verificação recusada: `InlineNotice` "Não foi possível verificar. Tente de novo." e o widget volta à caixa; rede: "Não foi possível ligar. Verifique a ligação e tente de novo." + "Tentar de novo" no botão; link expirado: ecrã da 001 | `OfflineBar` "Sem ligação à internet. Precisa de ligação para criar conta." + botão desativado "Sem ligação. Tente quando voltar a ligação." | limites de registo e emails de mediador/admin: a mesma resposta neutra (enviado) |
| Entrar | 001 + bloco novo | n/a | 001 | 001 | 001 | 001 |
| Escolher o caminho | 2 caminhos | n/a (sem escritórios, não existe) | skeleton por caminho | erro dos escritórios: o da 005a | `OfflineBar` da 005a; os dois caminhos abrem | n/a |
| Formulário | 11 de 11 | sem tipo: caixa tracejada "Escolha o tipo de seguro para ver as perguntas: são 11, todas de escolha, sem nada para escrever." + botão desativado "Escolha o tipo de seguro." | skeleton nas perguntas | perguntas não carregaram: "Não foi possível carregar as perguntas. As respostas que já deu estão guardadas. Tente de novo." + "Tentar de novo"; incompleto: erros no sítio + "Faltam n respostas: …" | `OfflineBar` "Sem ligação à internet. Pode continuar a responder: as respostas ficam guardadas neste dispositivo. Ver o resumo precisa de ligação." + botão desativado "Sem ligação. Pode ver o resumo quando a ligação voltar." | limite já atingido: `InlineNotice` "Atingiu o limite de pedidos públicos. Pode voltar a publicar a {data}." / "Pode ter até 2 pedidos públicos em curso por seguro e publicar até 5 em 30 dias. Os que já fez estão em «Os meus pedidos»." + botão desativado "Atingiu o limite de pedidos públicos." |
| Pré-visualização | folha + grupos + autorização | n/a | "A gerar o resumo…" + skeleton da folha; Publicar desativado "Pode publicar quando o resumo estiver pronto."; a publicar: "A publicar…" e Alterar respostas desativado | erro ao gerar: "Não foi possível gerar o resumo. As suas respostas estão guardadas. Tente de novo." + Publicar desativado "Sem resumo, não é possível publicar."; erro ao publicar (na barra): "Não foi possível publicar. Nada foi publicado e as suas respostas mantêm-se. Tente de novo." + "Tentar de novo" | `OfflineBar` "Sem ligação à internet. As suas respostas estão guardadas; publicar fica disponível quando a ligação voltar." + Publicar desativado "Sem ligação. Pode publicar quando a ligação voltar." | limite no servidor (na barra): "Atingiu o limite de pedidos públicos. Pode voltar a publicar a 18 dez 2026." / "Nada foi publicado. As suas respostas ficam guardadas neste dispositivo." + só "Ver os meus pedidos" |
| Pedido público | à espera; publicado (aviso) | Ofertas: "Ainda sem ofertas."; sem ofertas aos 5 dias (dois caminhos) | skeleton (cabeça, secção, folha) | "Não foi possível abrir este pedido. Tente de novo." + "Tentar de novo"; não encontrado: "Pedido não encontrado" / "Este pedido não existe ou não é seu. Veja os seus pedidos na página inicial." + "Ver os meus pedidos"; erro ao cancelar (no diálogo): "Não foi possível cancelar. O pedido continua publicado. Tente de novo." | `OfflineBar` "Sem ligação à internet. Está a ver o pedido carregado às {hora}; pode não estar atualizado. Cancelar fica disponível quando a ligação voltar." + "Cancelar o pedido" desativado "Sem ligação. Pode cancelar quando a ligação voltar." | cancelado: sem bloco de cancelar; "A cancelar…" com "Manter o pedido" desativado |
| Os meus pedidos | secção "Pedidos públicos" | vazio novo (Joana) | 005a | 005a | 005a | n/a |
| Adesão | ligado (realce), alterar | desligado (linha da conta) | "A ligar…" + Cancelar desativado | validação: "Escreva o n.º de registo como aparece no registo da ASF." e "Escolha pelo menos um tipo de seguro." no campo; servidor: "Não foi possível ligar. Nada foi alterado. Tente de novo." + "Tentar de novo" | `OfflineBar` + "Ligar e aceitar os termos" desativado "Sem ligação. Pode ligar quando a ligação voltar." (como a 004a; não renderizado) | deixar de receber: `ConfirmSheet` |
| Lista | 6 de 23 | "Sem pedidos públicos nos seus tipos e distritos." / "Os pedidos novos aparecem aqui e no sino. Pode receber de mais distritos." + "Alterar tipos e distritos"; sem adesão: "Ainda não recebe pedidos públicos." + `PrimaryButton` "Receber pedidos públicos" | skeleton na tabela (filtros visíveis) | "Não foi possível carregar os pedidos públicos. Tente de novo." + "Tentar de novo" | `OfflineBar` "Sem ligação à internet. Está a ver a lista carregada às {hora}; pode não estar atualizada." + "Mostrar mais" desativado "Sem ligação. Pode mostrar mais quando a ligação voltar." | n/a (suspenso e limite de leitura: 006c) |
| Resumo (mediador) | folha + "O que o escritório não vê" | n/a | skeleton da folha | "Este pedido já não está disponível" (todos os casos sem permissão) | `OfflineBar` igual à da lista | n/a |

## Motion

| Elemento | Gatilho | Duração / curva (token) |
| --- | --- | --- |
| Mudança de ecrã (registo → enviado, formulário → pré-visualização → pedido, lista → resumo) | navegar | cross-fade `AppMotion.base`, entra `entrar`, sai `sair`; nada desliza |
| Rádio e `CheckRow` (tipo, opções, tipos e distritos da adesão) | escolher | `rapido`, `mudar` |
| Perguntas do tipo escolhido | escolher o tipo | entram em opacidade `base`, `entrar` (sem deslizar); trocar de tipo: as antigas saem em `rapido`, `sair` |
| Pergunta condicional (Capital do edifício com "Arrendatário") | mudar o regime | opacidade + altura `base`, `mudar` |
| Lista de escolha | "Escolher" / "Alterar" | compacto: folha inferior `lento`, `entrar` (sai `base`, `sair`); médio e largo: lista ancorada em opacidade `base`, `entrar` |
| Contador "n de 11 respostas" e texto da barra | resposta muda | troca de texto em fade `base`, `mudar` |
| Erro de uma pergunta (incompleto) | carregar no botão | mensagem entra `base`, `entrar`; scroll até à 1.ª pergunta em falta em `lento`, `mudar` (com "reduzir movimento", salto direto) |
| Folha pública na pré-visualização | resumo gerado | o skeleton (`pulsar`, `pulsarMinimo`) dá lugar à folha num cross-fade `base`, `entrar` |
| Botões "Publicar", "Continuar com o email", "Ligar e aceitar os termos" | toque | rótulo para "A publicar…" / "A enviar…" / "A ligar…" em fade `rapido`; spinner sem animação extra |
| Erro na barra fixa ou no diálogo | resposta do servidor | `InlineNotice` entra `base`, `entrar` |
| Aviso "Pedido publicado." | chega ao ecrã do pedido | `base`, `entrar`; sem realce (regra 3) |
| `ConfirmSheet` (cancelar, deixar de receber) | toque | folha inferior `lento`, `entrar` (sai `base`, `sair`); diálogo `base`, `entrar`, escala de `AppMotion.escalaDialogo` a 1 |
| Folha lateral da adesão | "Receber pedidos públicos" / "Alterar" | `lento`, `entrar` a partir da direita; sai `base`, `sair` |
| Linha "Pedidos públicos" da conta | depois de ligar ou guardar | fundo `realce` que se desvanece em `AppMotion.realce`, `sair`; uma vez |
| Entrada "Pedidos públicos" por baixo da cabeça de Clientes | depois de ligar | opacidade + altura `base`, `entrar` |
| Contador do sino | notificação nova | troca de número `base`, `mudar` (como na 003) |
| Skeletons | a carregar | `AppMotion.pulsar`, mínimo `pulsarMinimo`; nunca shimmer |

Com "reduzir movimento": tudo passa a corte direto; o realce fica estático e sai sem transição.

## Copy final (resumo; o texto exato está acima e nos renders)

- **Cliente, as frases de confiança (fixas, repetidas de propósito):**
  - "sem o seu nome"
  - "Nunca veem o seu nome, contactos, morada, matrícula nem documentos."
  - "Só os partilha se escolher uma oferta, e só com esse escritório."
  - "Não o veem os escritórios que já têm acesso aos seus dados."
- **Mediador:**
  - "Não mostram nome, contactos nem documentos."
  - "Os dados de um cliente só chegam ao escritório se ele o escolher."
- **Datas:**
  - Do lado do cliente: "3 dez 2026, 10:40" em `registo`.
  - Do lado do mediador: só "Hoje", "Há n dias" e o prazo "Ofertas até {data}", que é uma data do pedido e não da pessoa.
- **Rascunhos:** os textos legais levam "rascunho" na versão até ao parecer: aviso de privacidade, autorização da publicação e termos dos escritórios.
- **Desvios à spec:**
  - "Nenhum escritório deu uma oferta" (em vez de "respondeu").
  - "Cancelar o pedido" (com artigo, como "Cancelar o pedido" da 005a).
  - A linha única dos outros tipos (2.2).
  - "Quem vê este resumo" agrupa as duas frases de 2.4.

## Acessibilidade (verificar na implementação)

- **Folha pública:** lista de definição semântica (rótulo + valor lidos juntos). A marca de simplificação faz parte do valor: "SUV. Simplificámos isto para não ser reconhecido. Escolheu Mitsubishi Eclipse Cross."
- **Grupos de rádios:** com nome ("Combustível, obrigatória"); o erro é lido com o grupo.
- **Formulário incompleto:** o foco vai para a 1.ª pergunta em falta, e a frase da barra é região viva.
- **Turnstile:** fica com o rótulo "Verificação" e a ajuda associada. O erro do servidor é anunciado.
- **Pré-visualização:** a frase da autorização está ligada a "Publicar" (descrição do botão), para quem só ouve o botão saber o que autoriza.
- **Razões de botões desativados:** lidas com o botão.
- **Alvos:** 48 (56 nas ações principais em compacto). Os 20 distritos em 2 colunas mantêm alvos de 48.
- **Lista do mediador:** o "0 de 3" tem texto, não só a barra.

## Teste de cara de IA (renders)

- **Sem:** gradientes, cartões com sombra, chips coloridos, ilustrações de "anónimo" (máscaras, cadeados), escudos nem selos de "seguro".
- **Superfície:** a única superfície elevada é a folha pública, e é o objeto do ecrã: o papel que o escritório recebe.
- **Ícones:** o anonimato é dito com 2 ícones de sistema (`visibility`, `visibility_off`) e frases curtas; os números das secções em `tintaTenue` e as réguas dão a estrutura.
- **Sucesso:** texto no sítio ("Pedido publicado.", "Ligado · 2 tipos · 3 distritos").

## Decisões em aberto (gate 2)

1. **Onde se escolhe o caminho.**
   - **A) página própria antes dos formulários** (`novo-pedido-*`), com os dois caminhos lado a lado e "Quem vê / O que vê / Depois". Recomendado: a escolha é sobre dados, merece o ecrã inteiro, e a 005a fica sem mudanças.
   - B) secção 0 dentro do Novo pedido da 005a, que muda de forma conforme a escolha. Contra: mistura dois formulários e mexe num ecrã em implementação.
2. **"Propostas" no ecrã por pedido da 005a.**
   - **A) tirar a secção e pôr "Depois de analisar o pedido, cada escritório contacta-o diretamente." no apoio dos Escritórios** (recomendado).
   - B) renomear para "Ofertas". Contra: promete ofertas que nunca chegam nesse caminho.
   - C) manter "Propostas". Contra: palavra proibida pela spec e incoerente com a 006.
3. **Entrada do mediador.**
   - **A) linha na conta (adesão) + entrada por baixo da cabeça de Clientes quando ligado + sino** (recomendado: está onde o mediador já trabalha e não ocupa espaço a quem não aderiu).
   - B) só a linha da conta e o sino.
   - C) separador próprio "Pedidos públicos" no topo. Contra: muda o separador de pasta de todos os escritórios por uma função opcional.
4. **Regras novas no DESIGN.md (propostas, não aplicadas):**
   - "Quem vê / Fica consigo": padrão fixo ao lado de qualquer dado que sai do cliente.
   - Vocabulário "Oferta" (nunca "proposta" nem "orçamento").
   - Exceção do Turnstile.
   - `colunaData` e `colunaNatureza` também para rótulos de listas de definição.

   **A) acrescentar depois do gate** (recomendado); B) deixar só neste ficheiro.

## Notas para a 006b/006c

> A 006b está desenhada em "Gate 2 da 006b", no fim deste ficheiro; onde as duas diferem, vale essa secção (dar a oferta numa página própria em vez de folha lateral; selo "Indicativo" como `TagLabel`).

- **Ofertas (006b):**
  - Ocupam a secção "Ofertas" do ecrã 5, por ordem de chegada.
  - Com 2 ou 3 ofertas em largo, a página passa de 640 para `larguraLista` e as ofertas ficam lado a lado em colunas iguais. Em médio e compacto, em lista com régua.
  - Cada oferta mostra:
    - nome do escritório (quebra, nunca corta);
    - distrito e n.º ASF em `registo`;
    - seguradora;
    - "de {mín} a {máx} € por ano" em `subtitulo` e "cerca de … por mês" em `corpoPequeno`;
    - coberturas em linhas, franquia, "Válida até {data}" e a nota (`MessageNote`);
    - o carimbo fixo "Indicativo, sujeito a confirmação com os dados completos" (`StatusStamp` neutro).
  - Sem ordenar por preço e sem destaque. "Expirada" com carimbo inativo.
- **Escolher (006b):**
  - "Escolher esta oferta" (`SecondaryButton` igual em todas) abre o consentimento da 001 com o nome do escritório. É a página de consentimento, não um diálogo, com "Cancelar" e "Dar acesso e escolher" iguais.
  - Depois: ecrã de resposta da 005a (1 escritório).
  - Estados novos na linha de estado: "Escolha até {data}", "À espera da confirmação de {escritório}", "Indicativo: … Confirmado: …".
- **Mediador (006b):**
  - "Dar oferta" no resumo: em largo, coluna à direita da folha; em compacto, barra fixa. Formulário em folha lateral.
  - "As minhas ofertas" como 2.ª secção da lista, com carimbos Enviada, Escolhida, Não escolhida, Expirada e Cancelado pelo cliente.
  - "Bloquear cliente" no fim do resumo, como o bloco de cancelar (contorno perigo + `ConfirmSheet`), sem revelar identidade.
  - A coluna Ofertas da lista já existe.
- **006c:**
  - Suspensão: a linha da conta mostra o carimbo inativo "Suspensa" + "A receção de pedidos públicos está suspensa. Fale com a ProMediacao.", sem "Alterar".
  - Limite de leitura: `InlineNotice` no resumo "Atingiu o limite de consultas. Tente daqui a pouco." (sem "Tentar de novo" imediato).
  - Fusível: erro na barra da pré-visualização "De momento não é possível publicar. Tente mais tarde."
  - Contadores do escritório: no grupo da conta.
  - Admin: desktop e pequeno, só números.
  - Lembretes: sino e email com o mesmo texto curto.

## Renders

Índice completo, tabela do gate e comando em `renders/README.md`. 194 PNG: 3 tamanhos por estado, mais as páginas inteiras e o storyboard.

| Ecrã | PNG |
| --- | --- |
| Storyboard | `renders/fluxo-006a.png` |
| Criar conta / Entrar | `renders/registo-*` (normal, completo, inicio, verificacao-erro, enviado, rede, offline), `renders/entrar-*` |
| Escolher o caminho | `renders/novo-pedido-*` (normal, a-carregar) |
| Formulário | `renders/formulario-*` (normal, completo, casa, casa-completo, inicio, sem-escritorios, incompleto, escolher-distrito, limite, offline, a-carregar, erro) |
| Pré-visualização | `renders/previa-*` (normal, completo, casa, a-gerar, erro-gerar, a-publicar, erro-publicar, limite-publicar, offline) |
| Pedido público | `renders/pedido-*` (publicado, publicado-completo, normal, sem-ofertas, cancelado, cancelar, a-cancelar, erro-cancelar, a-carregar, erro, offline, nao-encontrado) |
| Os meus pedidos | `renders/meus-pedidos-*` (normal, completo, vazio) |
| Adesão | `renders/mediador-clientes-*` (desligado, ligado, completos), `renders/mediador-adesao-*` (normal, completo, fim, erro, a-ligar, erro-ligar, alterar, desligar), `renders/mediador-notificacoes-*` |
| Lista e resumo | `renders/mediador-lista-*` (normal, completo, vazio, a-carregar, erro, offline, sem-adesao), `renders/mediador-resumo-*` (normal, completo, a-carregar, indisponivel) |

Goldens de `test/design_review/` só no modo 2 (polimento), depois da implementação.

---

# Gate 2 da 006b: ofertas, escolha, prémio firme, Recusar e Bloquear

> **1.ª volta, 06/12/2026.** Âmbito: stories 3.4 a 3.9, 5.6 a 5.10, 6 e 7.3 de `02-spec.md` e as linhas da matriz da story 9 que tocam em ofertas, escolha e bloqueio, com as decisões do gate 1, os riscos R1 a R5 de 05/12 e o P2.1 do polimento da 006a (`docs/decisions.md`). Renders em `renders/006b/` (tabela do gate e índice em `renders/README.md`).
> Classificação: **extensão com a mesma identidade.** Continua a direção "o mesmo papel dos dois lados" e a regra "Dados que saem do cliente" do `DESIGN.md`. **Nenhum token novo, nenhuma cor nova, nenhuma fonte nova, nenhum ícone novo** (só os do subconjunto da 005a: `check`, `check_circle_outline`, `remove_circle_outline`, `schedule`, `block`, `undo`, `visibility`, `visibility_off`, `warning_amber`, `error_outline`, `arrow_forward`). Uma extensão de uso proposta: o carimbo "Escolhida" em `estadoAtivo` (decisão 4).

## Diagnóstico (006b)

- **Tarefa principal:**
  - **Cliente:** comparar até 3 ofertas sem ser empurrado para nenhuma, e decidir a quem dá os seus dados sabendo exatamente o que passa a ver quem.
  - **Mediador:** dar uma oferta honesta em poucos minutos a partir do resumo e, se for escolhido, confirmar o prémio com os dados completos.
- **O que falharia com o default:**
  - uma grelha de 3 `Card`s iguais com o preço gigante, um chip "Mais barata" e um botão cheio "Escolher" em cada um (é um comparador de preços, que a spec proíbe: sem ordenar, sem "melhor", sem destaque);
  - "Escolher" a abrir um `AlertDialog` "Tem a certeza?" (a partilha dos dados passaria por um clique de confirmação);
  - o formulário da oferta num diálogo, sem o mediador ver o que o cliente vai ver;
  - o prémio confirmado num `SnackBar`, sem a comparação com o indicativo.
- **O que tem de ficar evidente:**
  1. As ofertas comparam-se **linha a linha**: o preço, a seguradora, as coberturas e a franquia de cada uma estão à mesma altura, por ordem de chegada, sem nenhuma em destaque.
  2. Cada oferta diz que é **indicativa**, sempre, no mesmo sítio.
  3. Escolher **é** dar acesso: o passo diz quem passa a ver e o que fica consigo, com o nome do escritório, e só o servidor faz a partilha.
  4. Depois de escolher, o cliente vê o **indicativo e o firme lado a lado**, com a diferença em percentagem e o motivo.
  5. Do lado do mediador, a oferta é **o mesmo objeto** que o cliente vê ("Assim o cliente vê a sua oferta"), e nada lhe diz o que os outros escritórios ofereceram.

## Direção (006b)

- **Escolhida: "Mapa comparativo".** Cada oferta é uma **folha de oferta** (`OfferSheet`, componente novo: `folha`, régua `fino`, raio `superficie`, sem sombra, como a `PublicSummarySheet`) com as linhas sempre na mesma ordem: prémio, seguradora, coberturas, franquia, validade, nota.
  - Em largo, com 2 ou 3 ofertas, as folhas ficam lado a lado em colunas iguais e **as linhas alinham entre folhas** (a linha "Coberturas" tem a altura da mais alta). Lê-se como o mapa comparativo que um mediador faz em papel, mas sem coluna "recomendada".
  - Em médio e compacto, as folhas ficam umas por baixo das outras, com as mesmas linhas pela mesma ordem.
  - A folha do mediador ("Assim o cliente vê a sua oferta") e a do cliente são o mesmo componente, com o mesmo texto.
- **Porquê:** a comparação honesta vem do alinhamento, não da cor. Com as linhas à mesma altura, a diferença de franquia ou de coberturas vê-se sem nenhuma marca a apontá-la, e nenhuma oferta precisa de ser "a primeira" a não ser por ter chegado primeiro.
- **Descartadas:**
  1. **Grelha de 3 cartões com preço grande e botão cheio.** A mais previsível; é a cara de um comparador de preços, põe o preço acima de tudo e convida a ordenar.
  2. **Uma oferta de cada vez, com "seguinte" e um resumo final só com os preços.** Esconde a comparação das coberturas e da franquia, e o resumo de preços seria o comparador por outra porta.

## Fixtures (006b)

- **Pedido:** o Automóvel da Joana Rebelo Antunes em Braga (ref. `7KQ-4M2`, publicado a 3 dez 2026, 10:40). Hoje, nos renders do cliente, é 5 dez 2026 (sábado).
- **Ofertas, por ordem de chegada:**
  1. **Ribeira Seguros** (Porto, ASF 407 285 113), recebida a 4 dez 2026, 11:02. Fidelidade. De 410 a 520 € por ano (cerca de 34 a 43 € por mês). RC, danos próprios, quebra de vidros, assistência em viagem; sem veículo de substituição. Franquia: 2% do valor do veículo. Válida até 18 dez 2026. Nota: "Com garagem e sem sinistros, o valor final deve ficar perto do mínimo."
  2. **Gabinete de Mediação de Seguros Vale do Sousa & Filhos, Lda.** (Porto, ASF 512 004 871), recebida a 4 dez 2026, 18:35. Ageas. De 465 a 590 € (cerca de 39 a 49 € por mês). As 5 coberturas. Franquia: 4% do valor do veículo. Válida até 12 dez 2026. Nota de 190 caracteres (o caso longo).
  3. **Minho Seguros Mediação** (Braga, ASF 389 115 240), recebida a 5 dez 2026, 09:20. Tranquilidade. De 380 a 495 € (cerca de 32 a 41 € por mês). RC, danos próprios, assistência em viagem. Franquia: fixa de 300 €. Válida até 13 dez 2026. Sem nota.
- Com a 3.ª oferta (5 dez, 09:20) o pedido passa a **"Escolha até 19 dez 2026"** (14 dias).
- **Escolha:** Ribeira Seguros, a 5 dez 2026, 18:20. Prazo de confirmação: **10 dez 2026** (3 dias úteis: 7, 9 e 10; o dia 8 é feriado).
- **Prémio firme:** 498 € (dentro do intervalo); variante 590 € (14% acima do máximo, motivo "Os dados completos diferem do resumo").
- **Mediadora:** Ana Martins (Ribeira Seguros), como na 006a. Listas de seguradoras (004a) e de franquias são de exemplo até o conteúdo estar feito (risco já registado na spec).

## Fluxos

### Cliente

1. **Chega uma oferta.** Sino "Nova oferta no seu pedido público: Automóvel" e email "Tem uma oferta nova no seu pedido público" (sem valores nem nome do escritório, spec "Notificações"). Abre o pedido público: a linha de estado passa a "1 oferta. Pode escolher já." e a secção Ofertas mostra a folha.
2. **Compara.** Com 2 ou 3, em largo, as folhas ficam lado a lado e a página alarga de 640 para `larguraLista` só na secção Ofertas (a cabeça, "O que os escritórios veem" e Cancelar mantêm 640).
3. **Escolhe.** "Escolher esta oferta" abre a página **"Escolher a oferta de {escritório}"** (consentimento da 001 com o nome do escritório). "Dar acesso e escolher" → "A partilhar…" → o servidor cria a concessão e o pedido → ecrã de resposta da 005a com o aviso "Acesso dado a {escritório}. Pedido feito."
4. **Espera a confirmação.** O pedido público mostra "À espera da confirmação de {escritório}, até {data}" e "Responder ao pedido". As outras ofertas continuam visíveis, com "Escolher esta oferta" desativado e a razão.
5. **Prémio confirmado.** Sino "Prémio confirmado: Automóvel, {escritório}". O pedido público mostra "Indicativo | Confirmado" lado a lado. Acima do máximo: a percentagem e o motivo. Mais de 10% acima: aviso e "Retirar o acesso".
6. **Ramos:** o escritório não confirma no prazo (pode escolher outra); o escritório recusa (pode escolher outra); uma oferta expira ("Expirada") ou o escritório bloqueia o cliente ("Já não disponível", sem dizer porquê); 14 dias sem escolha ("Terminou sem escolha"); escolher outra depois de uma recusa ou do prazo (pergunta primeiro se retira o acesso ao primeiro).

### Mediador

1. **Dar oferta.** No resumo (006a), "Dar oferta" (em largo, numa coluna à direita da folha; em médio e compacto, na barra fixa) abre a página **"Dar oferta"**: o formulário e, ao lado (largo) ou por baixo, "Assim o cliente vê a sua oferta", que muda à medida que se preenche. "Enviar oferta" → "A enviar a oferta…" → de volta ao resumo, com o bloco "A sua oferta" e "Oferta enviada a {data, hora}" no sítio (realce que desvanece; sem toast).
2. **Alterar uma vez.** "Alterar a oferta" abre a mesma página com "Só pode alterar esta oferta uma vez." e "Guardar alterações". Depois: "Alterada a {data} · já não pode alterar".
3. **As minhas ofertas.** 2.ª secção da página Pedidos públicos (atalho na cabeça), com carimbos Enviada, Escolhida, Não escolhida, Expirada, Cancelado pelo cliente.
4. **Escolhida.** Sino "A sua oferta foi escolhida: Automóvel, Braga". O pedido normal aparece em Clientes com "Pedido pelo cliente" e, no ecrã do pedido, a secção **"Confirmar o prémio"** e a secção "Pedido público" (resumo e a sua oferta).
5. **Confirmar o prémio.** Valor firme; acima do máximo, motivo obrigatório; confirmação antes ("Confirmar o prémio de 590 €?"). Depois: "Prémio confirmado: 590 € a 7 dez 2026, 16:05" no sítio.
6. **Recusar** (no pedido, `ConfirmSheet`, final, sem motivo) e **Bloquear este cliente** (no resumo, sem revelar quem é; desbloquear em "Bloqueados por pedido público", no grupo da conta).

## O que cada um vê, passo a passo

| Passo | Cliente | Escritório da oferta | Outros escritórios |
| --- | --- | --- | --- |
| Oferta enviada | Sino e email "tem uma oferta nova"; a folha da oferta; "Ofertas: 1 de 3" no pé do resumo | "A sua oferta" no resumo, "Oferta enviada a {data, hora}"; "Enviada" em As minhas ofertas; na lista, "1 de 3 · inclui a sua" | Só "Ofertas: 1 de 3", nunca de quem nem quanto |
| 3.ª oferta ou 5 dias | "Escolha até 19 dez 2026" | Deixa de ver o pedido na lista; a oferta fica "Enviada" | Igual |
| Escolha | "À espera da confirmação de Ribeira Seguros, até 10 dez 2026"; ecrã de resposta; outras ofertas sem "Escolher" | Sino "A sua oferta foi escolhida: Automóvel, Braga"; pedido normal com o nome e o email do cliente (regras da 001), "Confirmar o prémio", "Escolhida" | Nada muda ("Enviada") |
| Prémio confirmado | "Indicativo: 410 a 520 €. Confirmado: 498 €."; acima do máximo, "{n}% acima do máximo" e o motivo; acima de 10%, o aviso | "Prémio confirmado: 498 € a 7 dez 2026" | "Não escolhida", sem motivo nem quem foi escolhido |
| Prazo de confirmação passado | "Ribeira Seguros não confirmou até 10 dez 2026"; as outras ofertas válidas voltam a ser escolhíveis | "Prazo de confirmação passado a 10 dez 2026"; ainda pode confirmar | Nada |
| Recusa | "Ribeira Seguros não pode aceitar este pedido"; pode escolher outra; o escritório mantém o acesso até o cliente o retirar (005 2.5) | "Recusado" no pedido | Nada |
| Bloqueio pelo resumo | A oferta desse escritório passa a "Já não disponível" (sem motivo); pedir-lhe pela 005a dá "Este escritório não está a aceitar novos pedidos seus neste momento" | Deixa de ver os pedidos públicos do cliente; a linha em "Bloqueados por pedido público" (referência e tipo) | Nada |
| Oferta expirada | "Expirada" e sem "Escolher" | "Expirada" | Nada |
| Cancelado / 14 dias sem escolha | "Cancelado por si" / "Terminou sem escolha a 19 dez 2026" | "Cancelado pelo cliente" / "Não escolhida" | Igual |

## Ecrãs do cliente

### 9. Pedido público com ofertas [cliente; evolução do ecrã 5]

- **Hierarquia:** 1.º título e linha de estado; 2.º as ofertas; 3.º o que os escritórios veem (a folha do resumo); 4.º cancelar (só sem escolha).
- **Linha de estado** (ícone `iconePequeno` + `corpoForte` + apoio `corpoPequeno` `tintaMedia`):
  - Com ofertas: "1 oferta. Pode escolher já." / "Aceita ofertas até 8 dez 2026; fecha mais cedo se chegar a 3." (`schedule`)
  - Para escolher: "Escolha até 19 dez 2026" / "Já não recebe ofertas. Se não escolher até lá, o pedido termina sem escolha." (`schedule`)
  - Escolhido: "À espera da confirmação de Ribeira Seguros, até 10 dez 2026" / "O escritório confirma o prémio depois de ver os seus dados. Responda ao pedido para ele poder confirmar." + `PrimaryButton` "Responder ao pedido" com seta (a única ação principal do ecrã neste estado).
  - Prazo passado: "Ribeira Seguros não confirmou até 10 dez 2026" / "Pode continuar à espera ou escolher outra oferta até 19 dez 2026." (`schedule`, `tintaMedia`)
  - Recusado: "Ribeira Seguros não pode aceitar este pedido" / "Pode escolher outra oferta até 19 dez 2026. Ribeira Seguros continua com acesso aos seus dados até o retirar." (`block`)
  - Confirmado: "Prémio confirmado por Ribeira Seguros a 7 dez 2026" (`check_circle_outline`).
  - Terminou sem escolha: "Terminou sem escolha a 19 dez 2026" (`schedule`, `tintaMedia`).
- **Secção Ofertas** (régua de secção; contagem "3 de 3" em `registo`):
  - Apoio (`corpoPequeno` `tintaMedia`, até 640): "Por ordem de chegada. São indicativas: o escritório que escolher confirma o prémio depois de ver os seus dados." + "Os escritórios não veem as ofertas uns dos outros."
  - Em largo com 2 ou 3: as folhas em colunas iguais (`s24` entre elas) em `larguraLista`. Com 1, a folha tem 640.
- **Folha da oferta (`OfferSheet`):**
  - Cabeça: "Oferta 1 · recebida a 4 dez 2026, 11:02" em `registo`; nome do escritório em `subtitulo` (quebra, nunca corta); "Porto · N.º ASF 407 285 113" em `registo`.
  - Prémio: "410 a 520 €" em `subtitulo` (serifa, números tabulares) + "por ano · cerca de 34 a 43 € por mês" em `corpoPequeno` `tintaMedia`.
  - `TagLabel` "Indicativo" + "Sujeito a confirmação com os dados completos." em `corpoPequeno` `tintaMedia`. Sempre, em todas as folhas, no mesmo sítio.
  - Lista de definição com rótulo por cima (as colunas são estreitas): Seguradora; Coberturas (as 5 do tipo, sempre pela mesma ordem: incluídas com `check` em `tinta`, as outras com `remove_circle_outline` e "Sem {cobertura}" em `tintaMedia`, para a ausência se ler e se alinhar); Franquia; Válida até {data}; Nota do escritório (barra `cartolina` de 4 à esquerda, sobre `papel`, como a `MessageNote` dentro de uma folha).
  - Pé: `SecondaryButton` "Escolher esta oferta" (56, à largura da folha), igual em todas. Nenhum botão cheio na secção: nenhuma oferta é a principal.
  - Alterada pelo escritório: "Alterada a 4 dez 2026" no `registo` da cabeça (decisão 6).
  - **Expirada:** carimbo inativo "Expirada" (`schedule`) na cabeça; os valores ficam em `tintaMedia`; sem botão, com "Válida até 12 dez 2026. Já não pode ser escolhida."
  - **Já não disponível** (bloqueio, ou escritório que deixou de poder receber): carimbo inativo "Já não disponível" (`block`), só a cabeça e "Esta oferta já não pode ser escolhida." Sem valores, sem motivo.
  - **Escolhida:** na cabeça, `check_circle_outline` + "Escolheu esta oferta a 5 dez 2026, 18:20" em `corpoForte`. As outras perdem o botão ativo: `SecondaryButton` desativado com a razão "Já escolheu uma oferta. Pode escolher outra se Ribeira Seguros não confirmar até 10 dez 2026."
  - **Confirmada:** a comparação fica na cabeça, logo por baixo da linha de estado (e não dentro da folha, que em largo fica abaixo da dobra): duas colunas "Indicativo" | "Confirmado" em `larguraFormulario` (rótulo `rotulo` `tintaMedia`, valor em `subtitulo`): "410 a 520 €" | "498 €" + "Dentro do intervalo da oferta." Acima do máximo: "590 €" + "14% acima do máximo" (`corpoForte`) + "Motivo do escritório: Os dados completos diferem do resumo." Nunca a cor `erro` no número: o aviso é que diz. A folha escolhida mantém só "Escolheu esta oferta a {data}".
  - **Confirmada, sem escolher outra:** as outras folhas ficam sem botão, e o apoio da secção ganha "As outras ofertas ficam aqui até ao fim da validade. Para escolher outra, retire primeiro o acesso a Ribeira Seguros."
  - **Terminou sem escolha:** em vez do apoio, "O pedido terminou sem escolha." / "As ofertas já não podem ser escolhidas e nenhum escritório recebeu os seus dados. Pode publicar um pedido novo." + `SecondaryButton` "Fazer novo pedido público"; as folhas ficam em modo compacto, sem botão.
- **Acima de 10% (3.9):** `InlineNotice` de aviso (`warning_amber`), a seguir à linha de estado: "O prémio confirmado está 14% acima do máximo da oferta." / "Pode continuar com Ribeira Seguros ou retirar-lhe o acesso e voltar às outras ofertas válidas. As outras ofertas continuam aqui até ao fim da validade." + `SecondaryButton` perigo "Retirar o acesso" (o rótulo longo não cabia; regra "Ação e confirmação podem ter o mesmo verbo", polimento da 006b) → `ConfirmSheet` "Retirar o acesso a Ribeira Seguros?" / "O escritório deixa de ver os seus dados e o pedido de Automóvel que lhe fez. Volta às ofertas que ainda são válidas." / "Manter o acesso" | "Retirar o acesso" (destrutivo).
- **Escolher outra (3.7)**, depois do prazo ou da recusa: "Escolher esta oferta" abre primeiro um `ConfirmSheet` "E o acesso de Ribeira Seguros?" / "Ribeira Seguros tem acesso aos seus dados desde 5 dez 2026. Ao escolher outra oferta, pode retirar-lhe o acesso ou mantê-lo." / dois botões iguais "Manter o acesso" | "Retirar o acesso", ambos contorno (decisão do cliente sobre dados: nenhum é o principal). A resposta segue para a página de escolha (linha "Retira o acesso a Ribeira Seguros ao mesmo tempo." no grupo "Quem passa a ver") e é feita na mesma operação do servidor (decisão 3).
- **O que os escritórios veem:** a folha da 006a com o pé "Ofertas: 3 de 3 · Já não aceita ofertas". Com escolha: "Já não é visto pelos escritórios aderentes: escolheu uma oferta." (regra "têm de ser verdade no estado atual").
- **Cancelar:** só até à escolha (spec 2.6); depois o bloco desaparece. A confirmação passa a dizer "…e as ofertas que recebeu deixam de poder ser escolhidas."

### 10. Escolher a oferta de {escritório} [cliente; novo, página de consentimento]

- **Hierarquia:** 1.º título com o nome do escritório e a frase "dá acesso… e só a este"; 2.º a oferta (folha compacta, para lembrar o que escolheu); 3.º quem passa a ver e o que fica consigo; 4.º o que acontece a seguir; 5.º o texto completo; 6.º a barra com a frase e os dois botões.
- **Composição** (coluna 640 nos três tamanhos; separador "Dar acesso", como o "Dar acesso de novo" da 005a):
  - Voltar "Ofertas".
  - Título `titulo`: "Escolher a oferta de Ribeira Seguros" (nome com quebra). Por baixo, `corpo` `tintaMedia`: "Ao escolher, dá acesso aos seus dados a este escritório, e só a este."
  - Folha da oferta em modo compacto (cabeça, prémio, "Indicativo", seguradora; sem botão).
  - Dois grupos de ícone (regra "Dados que saem do cliente", aqui com o verbo no futuro):
    - **"Quem passa a ver"** (`visibility`): "Ribeira Seguros: o seu nome, email e telefone." / "Os dados e documentos que guardar aqui, e os que o escritório lhe pedir. Podem incluir dados de saúde." / "Todas as pessoas que trabalham neste escritório e usam o ProDossier."
    - **"Fica consigo"** (`visibility_off`): "Os outros escritórios que lhe deram oferta não sabem que escolheu, nem quem." / "A administração da plataforma não vê os seus dados." / "Pode retirar o acesso quando quiser, em Com quem partilho."
  - **O que acontece a seguir** (secção, 3 linhas numeradas com números Source Serif em `tintaTenue`, como os passos do registo):
    1. "Ribeira Seguros recebe um pedido de Automóvel com o seu resumo e esta oferta."
    2. "Responde à lista do que o escritório precisa, como num pedido normal."
    3. "O escritório confirma o prémio até 10 dez 2026 (3 dias úteis). Se não confirmar, pode escolher outra oferta."
  - **Texto completo:** o consentimento da 001 com o nome do escritório, "Versão do texto: v0-rascunho".
  - **Barra fixa** (`folha` + régua): "Ao escolher, Ribeira Seguros passa a ver os seus dados." (`corpoForte`, médio e largo) / "A sua resposta fica registada com data e hora." + `ButtonPair` iguais "Cancelar" | "Dar acesso e escolher" (cheio). Compacto: empilhados, "Cancelar" em cima. Médio e largo: lado a lado, `larguraFormulario`.
- **Variante "voltar a dar acesso"** (concessão retirada antes, spec 3.6): por baixo do título, "Retirou o acesso a este escritório a 26 nov 2026. Ao escolher, volta a ter acesso." e o texto completo na variante da 001.
- **Variante "escolher outra"** com "Retirar o acesso": no grupo "Quem passa a ver" entra a 1.ª linha "Ribeira Seguros deixa de ver os seus dados ao mesmo tempo." (com `undo`).
- **Estados:**
  - A partilhar: "A partilhar…" com spinner no botão; "Cancelar" desativado.
  - Erro de rede (na barra, por cima dos botões): "Não foi possível escolher esta oferta. Nada foi partilhado. Tente de novo." + o botão passa a "Tentar de novo" (a mesma chave: não fica repetido).
  - Oferta já não disponível ou fora do prazo (o servidor recusa): `InlineNotice` de erro na barra "Esta oferta já não pode ser escolhida." / "Nada foi partilhado. Pode ter expirado ou deixado de estar disponível." + só "Voltar às ofertas".
  - Offline: `OfflineBar` "Sem ligação à internet. Escolher fica disponível quando a ligação voltar." + "Dar acesso e escolher" desativado "Sem ligação. Pode escolher quando a ligação voltar." Sem aviso de erro (lição do P1.2 da 006a).
  - A carregar: skeleton da folha e dos grupos; o botão desativado "Pode escolher quando a oferta estiver carregada."
- **Sucesso:** a página do pedido normal (ecrã 11), com o aviso. Nada aparece como feito antes do servidor.

### 11. Pedido feito ao escritório escolhido [cliente; ecrã de resposta da 005a]

- O ecrã de resposta da 005a com 1 escritório, sem mudanças de estrutura:
  - cabeça "Automóvel" + "Pedido ao escritório Ribeira Seguros" + `TagLabel` "Pedido por si" + data;
  - aviso de sucesso (`check_circle_outline`): **"Acesso dado a Ribeira Seguros. Pedido feito."** / "Responda à lista do que o escritório precisa. Depois de ver os seus dados, confirma o prémio até 10 dez 2026.";
  - "O que lhe pedem" (003);
  - no sítio onde estava "Propostas" (decisão 2 da 006a): secção **"Pedido público"** com "A oferta que escolheu" (folha compacta) e `TextAction` "Ver o pedido público".
- Com o prémio confirmado, a secção "Pedido público" mostra também "Indicativo | Confirmado".

### 12. Os meus pedidos [cliente; evolução]

- Na secção "Pedidos públicos", a linha de estado de cada pedido segue a linha de estado do ecrã 9 ("2 ofertas. Pode escolher já.", "Escolha até 19 dez 2026", "À espera da confirmação de Ribeira Seguros, até 10 dez 2026", "Prémio confirmado por Ribeira Seguros").
- O pedido nascido da escolha aparece em "Por responder" como qualquer pedido feito pela cliente, com "Pedido por si" e "Pedido ao escritório Ribeira Seguros".
- Ação da linha: "Ver as ofertas" com ofertas por escolher; "Ver o pedido" nos outros estados.

## Ecrãs do mediador

### 13. Resumo com "Dar oferta" [mediador; evolução do ecrã 8]

- **Largo:** a folha (640) à esquerda e, a `s48`, uma coluna fixa ao scroll (`StickyPanelLayout`) com o grupo **"A sua oferta"**:
  - antes de dar: "Ofertas: 1 de 3" + `ItemProgress` de 3 + "Aceita ofertas até 8 dez 2026" (`registo`); apoio "Cada escritório dá uma oferta e pode alterá-la uma vez. O escritório não vê as ofertas dos outros."; `PrimaryButton` "Dar oferta" com seta (leva a outra página);
  - depois de dar: `check_circle_outline` "Oferta enviada a 4 dez 2026, 11:02" + "Pode alterá-la uma vez enquanto o pedido estiver aberto." + `TextAction` "Alterar a oferta", **por cima** da folha da oferta (o resultado fica à vista sem scroll). Na folha do mediador, a cabeça diz "Enviada a {data, hora}" em vez de "Oferta n de 3": a ordem de chegada é do cliente. Ao chegar do envio, a folha entra com fundo `realce` que desvanece (`AppMotion.realce`): o resultado está no sítio, sem toast.
- **Médio e compacto:** barra fixa com "Ofertas: 1 de 3 · até 8 dez 2026" + "Dar oferta"; depois de dar, a barra sai e a secção "A sua oferta" fica entre a folha e "O que o escritório não vê".
- **Bloquear este cliente** (fim do resumo, como o bloco de cancelar do cliente): "Se este pedido lhe parecer falso ou abusivo, pode bloquear quem o publicou. Não fica a saber quem é." + `SecondaryButton` perigo "Bloquear este cliente".
  - `ConfirmSheet`: "Bloquear quem publicou este pedido?" / "Deixa de ver os pedidos públicos desta pessoa, os de agora e os futuros, e ela deixa de lhe poder fazer pedidos. Se lhe deu uma oferta, deixa de poder ser escolhida." / "Não fica a saber quem é, e a pessoa não sabe que foi bloqueada. Pode desbloquear em Clientes, «Bloqueados por pedido público»." / "Cancelar" | "Bloquear" (destrutivo).
  - Depois: o ecrã passa ao "Este pedido já não está disponível" da 006a, com o apoio "Bloqueou quem publicou este pedido. Pode desbloquear em Clientes." e "Ver pedidos públicos".
- **Na lista** (ecrã 8), a coluna Ofertas ganha "inclui a sua" em `registo` quando o escritório já deu oferta.

### 14. Dar oferta [mediador; novo]

- **Hierarquia:** 1.º "Dar oferta" e o pedido a que responde; 2.º o formulário; 3.º "Assim o cliente vê a sua oferta"; 4.º a barra com "Enviar oferta".
- **Composição:**
  - Cabeça: "Dar oferta" (`titulo`) + "Automóvel em Braga · Ref. 7KQ-4M2" (`corpo` `tintaMedia`) + a linha do resumo da lista ("SUV · 2019 a 2020 · híbrido · danos próprios · 30 a 39 anos") + `TextAction` "Ver o resumo" (abre o resumo num diálogo só de leitura de 640 / folha alta em compacto).
  - Largo: grelha `larguraFormulario` 400 + coluna fixa ao scroll, a `s48`, com **"Assim o cliente vê a sua oferta"**: a folha da oferta à largura de uma coluna da comparação (400), atualizada a cada campo, e por baixo "O cliente vê as ofertas por ordem de chegada, sem nenhuma em destaque. O escritório nunca vê as outras."
  - Médio e compacto: o formulário e, no fim, a mesma folha com o mesmo título.
  - Secções numeradas (como o formulário do pedido público):
    1. **Seguradora:** campo de escolha sem rótulo repetido (o título da secção já o diz; o rótulo fica para a leitura de ecrã), ajuda "A lista das seguradoras, ou «Outra»."; "Outra" abre um campo de texto "Nome da seguradora".
    2. **Prémio anual:** "Mínimo" e "Máximo", lado a lado (em compacto também, cada um com metade), sufixo "€". Ajuda: "O máximo pode ir até 1,35 vezes o mínimo." Por baixo, ao vivo, em `corpoPequeno` `tintaMedia`: "O cliente vê: 410 a 520 € por ano, cerca de 34 a 43 € por mês."
    3. **Coberturas:** `CheckRow` das 5 do tipo (Automóvel: Responsabilidade civil; Danos próprios; Quebra de vidros; Assistência em viagem; Veículo de substituição. Multirriscos: Incêndio; Danos por água; Fenómenos sísmicos; Roubo; Responsabilidade civil familiar), contagem "4 de 5".
    4. **Franquia e validade:** Franquia (campo de escolha da lista do tipo); Validade (campo de escolha "15 dias · até 20 dez 2026", de 7 a 30 dias).
    5. **Nota (opcional):** caixa de 4 linhas (`campoMensagem`) com contador "68 de 200" e a ajuda fixa "Sem contactos: o cliente vê os contactos do escritório depois de escolher a sua oferta."
  - **Barra fixa (médio e largo):** "O cliente vê a oferta com o nome do escritório e o n.º ASF." / "Pode alterá-la uma vez enquanto o pedido estiver aberto." + `ButtonPair` iguais "Cancelar" | "Enviar oferta" (cheio). **Compacto:** é um formulário de ecrã inteiro, por isso o mesmo bloco vai no fluxo, no fim, depois de "Assim o cliente vê a sua oferta" (regra "Teclado virtual" do `DESIGN.md`; uma barra fixa com a frase e dois botões de 56 ocupava metade do ecrã).
- **Alterar (edição única):** a mesma página com o título "Alterar a oferta", `InlineNotice` "Só pode alterar esta oferta uma vez." / "Depois de guardar, fica como está até ao fim da validade. O cliente vê «Alterada a {data}»." e "Guardar alterações".
- **Estados:**
  - Vazio (início): campos vazios, a folha da direita com "—" nos valores e "Preencha o formulário para ver a oferta como o cliente a vê." O botão não fica desativado por faltar algo (como o formulário da 006a): ao carregar, os erros aparecem no sítio e a página desce até ao primeiro.
  - Validação: "Escreva o prémio mínimo."; "O máximo não pode passar de 553,50 €." (1,35 × mínimo, calculado); "O máximo tem de ser maior do que o mínimo."; "Escolha pelo menos uma cobertura."; "Escolha a franquia."
  - Nota com contactos (servidor, no campo): "A nota não pode ter contactos. O cliente vê os seus contactos depois de escolher a sua oferta." O texto fica na caixa.
  - A enviar: "A enviar a oferta…" com spinner; "Cancelar" desativado.
  - Erro de rede (na barra): "Não foi possível enviar a oferta. Pode tentar de novo: não fica repetida." + "Tentar de novo".
  - Recusada pelo servidor (fechado, 3 ofertas, já deu, deixou de ser elegível; sem distinguir): `InlineNotice` de erro na barra "Este pedido já não aceita ofertas." / "Pode ter chegado a 3 ofertas ou fechado entretanto. Nada foi enviado." + só "Ver pedidos públicos".
  - Já alterou uma vez (servidor): "Esta oferta já foi alterada. Nada foi alterado." + "Voltar ao pedido".
  - Offline: `OfflineBar` "Sem ligação à internet. Pode continuar a preencher; enviar fica disponível quando a ligação voltar." + "Enviar oferta" desativado "Sem ligação. Pode enviar quando a ligação voltar."
  - A carregar (listas da seguradora e franquias): skeleton nos campos de escolha; o resto preenchível.

### 15. As minhas ofertas [mediador; 2.ª secção de Pedidos públicos]

- Na cabeça de Pedidos públicos, `TextAction` "As minhas ofertas · 5" (âncora para a secção).
- Secção "As minhas ofertas" (contagem). Apoio: "As ofertas do escritório, das mais recentes. Não mostram quem foi escolhido nem porquê."
- Tabela (largo): Pedido (tipo + "Ref. 7KQ-4M2" + distrito) | Oferta (`colunaEtapa`: "410 a 520 €" + seguradora) | Estado (`colunaData`: carimbo, a data em `registo` e, na Escolhida, `TextAction` "Abrir o pedido").
- Carimbos: **Enviada** (pendente, `schedule`), **Escolhida** (ativo, `check`; decisão 4), **Não escolhida** (inativo, `remove_circle_outline`), **Expirada** (inativo, `schedule`), **Cancelado** (inativo, `block`) com "Pelo cliente, a 6 dez 2026" (o carimbo inteiro "Cancelado pelo cliente" não cabe em nenhuma coluna). Por baixo do carimbo, a data em `registo`. A Escolhida tem `TextAction` "Abrir o pedido" (o pedido normal).
- Médio: Pedido | Estado; compacto: linhas empilhadas.
- Vazio: "Ainda não deu ofertas." / "Abra um pedido público e carregue em «Dar oferta». As ofertas que der ficam aqui." Mostrar mais como na lista.

### 16. Pedido nascido da escolha: confirmar o prémio [mediador; ecrã do pedido da 002/003]

- Cabeça da 005a do lado do mediador: "Automóvel" + `TagLabel` "Pedido pelo cliente" + "De Joana Rebelo Antunes" + email + trilho "Etapa 1 de 4".
- **Secção "Confirmar o prémio"** (primeira secção; área de trabalho `folha`):
  - Apoio: "O cliente escolheu a sua oferta a 5 dez 2026, 18:20. Confirme o prémio depois de ver os dados completos." + "Tem até 10 dez 2026 (3 dias úteis). Depois disso, o cliente pode escolher outra oferta."
  - Linha "A sua oferta: 410 a 520 € por ano · Fidelidade".
  - Campo "Prémio anual confirmado" (€), com o resultado ao vivo por baixo: "Dentro do intervalo da oferta." ou "14% acima do máximo da oferta (520 €). Indique o motivo." (`corpoForte`).
  - Acima do máximo: grupo de rádios **Motivo** (obrigatório): "Os dados completos diferem do resumo"; "Histórico de sinistros"; "Agravamento da seguradora"; "Outro".
  - Apoio fixo: "O cliente vê o valor ao lado da oferta. Acima do máximo, vê a percentagem e o motivo. Mais de 10% acima, pode retirar o acesso e voltar às outras ofertas."
  - `PrimaryButton` "Confirmar prémio" → `ConfirmSheet` "Confirmar o prémio de 590 €?" / "O cliente vê: indicativo 410 a 520 €, confirmado 590 €, 14% acima do máximo, com o motivo «Os dados completos diferem do resumo». Só pode confirmar uma vez." / "Rever" | "Confirmar prémio".
  - Confirmado: no sítio, `check_circle_outline` "Prémio confirmado: 498 € a 7 dez 2026, 16:05" + "Dentro do intervalo da oferta (410 a 520 €)."
  - Prazo passado: linha `schedule` "Prazo de confirmação passado a 10 dez 2026." + "Ainda pode confirmar enquanto o cliente não escolher outra oferta." O formulário continua ativo.
  - Estados: "A confirmar…"; erro no diálogo "Não foi possível confirmar o prémio. Nada foi alterado. Tente de novo."; o cliente escolheu outra entretanto: "O cliente escolheu outra oferta. Este prémio já não pode ser confirmado." (sem dizer qual); offline: botão desativado com a razão.
- **Secção "Pedido público"** (só leitura): "O resumo que o cliente publicou e a oferta que escolheu." + a folha do resumo e, por baixo, a folha da sua oferta em modo compacto (a coluna é 640 em todos os tamanhos: lado a lado, a lista de definição do resumo não cabe).
- **Secções da 003** (o que pediu ao cliente, ficheiros, etapas) sem mudanças.
- **Recusar o pedido** (bloco no fim): "Se o escritório não puder aceitar este pedido, recuse-o. O cliente pode escolher outra oferta." + `SecondaryButton` perigo "Recusar o pedido" → `ConfirmSheet` "Recusar este pedido?" / "O cliente vê «Este escritório não pode aceitar este pedido» e pode escolher outra oferta. Não se desfaz." / "O acesso aos dados do cliente mantém-se até ele o retirar." / "Cancelar" | "Recusar o pedido" (destrutivo).

### 17. Bloqueados por pedido público [mediador; Clientes, grupo da conta]

- Linha nova no grupo "A sua conta e o escritório": "Bloqueados por pedido público" / "Pessoas que bloqueou a partir de um resumo, sem saber quem são." + "1" em `registo` + `TextAction` "Ver". Só aparece com pelo menos 1.
- Folha lateral (página em compacto): uma linha por bloqueio, "Automóvel · Ref. 7KQ-4M2" + "Bloqueado a 4 dez 2026" + `TextAction` "Desbloquear" (sem confirmação: não tem consequências para ninguém; fica auditado). Desbloqueado: a linha fica com "Desbloqueado" no sítio até fechar a folha.

### 18. Sino [mediador e cliente]

- Mediador: "A sua oferta foi escolhida: Automóvel, Braga" (5.10, sem mais nada) + "Por ler · {data, hora}". Os escritórios não escolhidos não recebem notificação: veem "Não escolhida" em As minhas ofertas quando o pedido fecha.
- Cliente: "Nova oferta no seu pedido público: Automóvel"; "Prémio confirmado: Automóvel, Ribeira Seguros"; "Ribeira Seguros não pode aceitar o seu pedido de Automóvel". Email só para a oferta nova ("Tem uma oferta nova no seu pedido público"), sem valores nem nome do escritório.

## Componentes (006b)

- **Novo:** `OfferSheet` (folha da oferta), com `compact` (consentimento e pedido normal: sem coberturas nem nota), `status` (normal, escolhida, expirada, indisponível, confirmada) e `action` (o botão do pé). Para alinhar as linhas em largo, a secção Ofertas mede cada linha (prémio, seguradora, coberturas, franquia, validade, nota) com a altura da maior das folhas: em Flutter, uma `Row` de `IntrinsicHeight` por linha dentro de cada coluna, ou um `Table` com uma célula `folha` por coluna; o flutter-dev escolhe, o critério é o alinhamento nos goldens.
- **Novas páginas:** `ChooseOfferPage`, `OfferFormPage`, `MyOffersSection`, `BlockedByPublicRequestSheet`; a secção "Confirmar o prémio" no ecrã do pedido do mediador.
- **Reutilizar sem mexer:** `PublicSummarySheet`, `StatusStamp`, `TagLabel`, `ItemProgress`, `CheckRow` (e em rádio), `ChoiceField`, `LabeledField`, `AppTextBox`, `ButtonPair`, `ConfirmSheet`, `SideSheet`, `InlineNotice`, `OfflineBar`, `ReasonNote`, `StickyPanelLayout`, `SkeletonRows`, `MessageNote` (em `papel` dentro da folha).

## Tokens (006b)

- Nenhum token novo. `larguraLista` (secção Ofertas com 2 ou 3 em largo), `larguraLeitura`, `larguraFormulario` (formulário da oferta e cada coluna da pré-visualização), `campo`, `campoMensagem`, `colunaEstado`, `colunaData`, `alvoPrincipal`, `iconePequeno`, `AppStroke.etapa` (barra da nota), `AppSpace` s4 a s72.
- **Extensão de uso proposta (decisão 4):** `estadoAtivo` também no carimbo "Escolhida" do mediador.

## Responsividade (006b)

| Ecrã | Compacto (< 640) | Médio (640 a 1100) | Largo (> 1100) |
| --- | --- | --- | --- |
| Pedido com ofertas | folhas empilhadas, botão a toda a largura | folhas empilhadas, coluna 640 | 1 oferta: 640; 2 ou 3: colunas iguais em 1040, linhas alinhadas |
| Escolher a oferta | coluna; botões empilhados, "Cancelar" em cima | coluna 640; botões lado a lado | igual ao médio |
| Pedido feito | 005a | 005a | 005a, com a margem do progresso |
| Resumo com oferta | barra fixa "Dar oferta"; "A sua oferta" por baixo da folha | igual ao compacto | folha 640 + coluna fixa "A sua oferta" |
| Dar oferta | formulário, folha no fim e os botões no fluxo, empilhados | formulário, folha no fim; barra fixa, botões lado a lado | 400 + coluna fixa (400) com a folha; barra fixa |
| As minhas ofertas | linhas empilhadas | Pedido + Estado | 4 colunas |
| Confirmar o prémio | coluna; rádios em linhas | coluna 640 | coluna 640 |
| Bloqueados | página inteira | folha lateral 440 | folha lateral 440 |

## Matriz de estados (006b)

| Ecrã | Populado | Vazio | A carregar | Erro | Offline | Desativado / limites |
| --- | --- | --- | --- | --- | --- | --- |
| Pedido com ofertas | 1 oferta; 3 lado a lado; escolhida; confirmada; acima de 10% | "Ainda sem ofertas." (006a); terminou sem escolha | skeleton da cabeça e de 2 folhas | "Não foi possível abrir este pedido. Tente de novo." (006a) | `OfflineBar` "…Está a ver o pedido carregado às {hora}; pode não estar atualizado. Escolher e cancelar ficam disponíveis quando a ligação voltar." + "Escolher esta oferta" desativado "Sem ligação. Pode escolher quando a ligação voltar." | escolhida e dentro do prazo: as outras sem "Escolher", com a razão; expirada; já não disponível |
| Escolher a oferta | folha, grupos, passos, texto | n/a | skeleton da folha; botão desativado com a razão | rede: na barra, "Tentar de novo"; oferta já não disponível: só "Voltar às ofertas" | faixa + botão desativado, sem aviso de erro | "A partilhar…" com "Cancelar" desativado |
| Pedido feito | 005a + aviso + secção Pedido público | n/a | 005a | 005a | 005a | n/a |
| Resumo com oferta | antes de dar; depois de dar (realce); alterada | n/a | skeleton da folha e do grupo | "Este pedido já não está disponível" (006a), também depois de bloquear | faixa + "Dar oferta" desativado "Sem ligação. Pode dar a oferta quando a ligação voltar." | já alterou: sem "Alterar a oferta" ("Alterada a {data} · já não pode alterar") |
| Dar oferta | preenchido + folha ao vivo | início com a folha vazia | skeleton nos campos de escolha | validação no sítio; nota com contactos; rede na barra; já não aceita ofertas | faixa; pode preencher; enviar desativado | "A enviar a oferta…"; 1 edição |
| As minhas ofertas | 5 com os 5 carimbos | "Ainda não deu ofertas." | skeleton na tabela | "Não foi possível carregar as suas ofertas. Tente de novo." | faixa; "Mostrar mais" desativado | n/a |
| Confirmar o prémio | dentro; acima com motivo | n/a | skeleton da secção | campo; diálogo; o cliente escolheu outra | faixa + "Confirmar prémio" desativado "Sem ligação. Pode confirmar quando a ligação voltar." | prazo passado (ainda pode); confirmado (só leitura) |
| Bloqueados | 1 linha | a linha da conta não aparece | skeleton | "Não foi possível carregar. Tente de novo." | "Desbloquear" desativado com a razão | n/a |

## Motion (006b)

| Elemento | Gatilho | Duração / curva (token) |
| --- | --- | --- |
| Oferta nova no ecrã do cliente (com o ecrã aberto) | o servidor avisa | a folha entra em opacidade `base`, `entrar`; a contagem troca em fade `base`, `mudar`; sem realce nem deslizar (as outras não mudam de sítio: entra no fim) |
| Secção Ofertas de 640 para 1040 (2.ª oferta, largo) | chega a 2.ª | troca de layout em cross-fade `base`, `mudar` (não anima larguras) |
| Linha de estado | muda de estado | troca de texto e ícone em fade `base`, `mudar` |
| "Escolher esta oferta" → página de escolha | toque | mudança de ecrã: cross-fade `base` |
| "Dar acesso e escolher" | toque | rótulo para "A partilhar…" em fade `rapido`; spinner sem animação extra |
| Aviso "Acesso dado a… Pedido feito." | chega ao pedido | `base`, `entrar` |
| Folha da oferta ao vivo (Dar oferta) | campo muda | troca do valor em fade `rapido`, `mudar`; nada salta (a altura da linha anima `base`, `mudar`) |
| "Oferta enviada" | volta ao resumo | a folha da oferta com fundo `realce` que desvanece em `AppMotion.realce`, `sair`; uma vez |
| Comparação "Indicativo | Confirmado" | prémio confirmado | entra em opacidade + altura `base`, `entrar` |
| Motivo (acima do máximo) | o valor passa o máximo | opacidade + altura `base`, `mudar`; sai em `rapido`, `sair` |
| `ConfirmSheet` (trocar, retirar, bloquear, recusar, confirmar) | toque | como na 006a |
| Linha desbloqueada | "Desbloquear" | "Desbloqueado" troca em fade `base`, `mudar` |

Com "reduzir movimento", corte direto; o realce fica estático e sai sem transição.

## Copy final (006b)

- **Fixas, repetidas de propósito:** "Indicativo" + "Sujeito a confirmação com os dados completos."; "Por ordem de chegada."; "Os escritórios não veem as ofertas uns dos outros."; "Ao escolher, dá acesso aos seus dados a este escritório, e só a este."; "Os outros escritórios que lhe deram oferta não sabem que escolheu, nem quem."
- **Números:** "410 a 520 €" (sem "de", porque o rótulo "Prémio anual" já está na linha); "por ano · cerca de 34 a 43 € por mês" (o mês arredonda à unidade); percentagem inteira, arredondada para cima ("14% acima do máximo"), para nunca parecer menor do que é.
- **Proibido:** "proposta", "orçamento", "melhor", "mais barata", "recomendada", "promoção"; cor no preço.
- **Desvios à spec:**
  - 3.4: "de {mín} a {máx} € por ano" passa a "410 a 520 €" + "por ano · cerca de…" (o número em serifa fica sozinho na linha e alinha entre colunas).
  - 3.4: o selo fixo é a `TagLabel` "Indicativo" + a frase, não um carimbo: o carimbo é para estados, e uma frase de 45 caracteres em maiúsculas ocupava a largura de uma coluna.
  - 5.9: "Cancelado pelo cliente" mantém-se; "Não escolhida" também quando o pedido termina sem escolha.
  - 6.4: do lado do mediador, "Bloquear este cliente" no botão e "quem publicou este pedido" no diálogo, para não sugerir que o escritório sabe quem é.
  - 5.9: o carimbo diz "Cancelado" e a linha por baixo "Pelo cliente, a {data}".

## Acessibilidade (006b)

- Cada folha de oferta é uma região com nome ("Oferta 1 de 3, Ribeira Seguros"); a leitura de ecrã lê as linhas pela mesma ordem visual, e "Sem veículo de substituição" lê-se como texto, não só pelo ícone.
- Em largo, a ordem de Tab percorre uma folha inteira antes da seguinte (não linha a linha).
- O botão desativado "Escolher esta oferta" tem a razão como descrição.
- "Dar acesso e escolher" tem a frase da barra como descrição; o foco inicial da página fica no título.
- A folha ao vivo do mediador é região viva educada (lê só quando o prémio muda, não a cada tecla).
- "14% acima do máximo" nunca só pela cor: é texto em `corpoForte`.

## Teste de cara de IA (006b)

- Sem cartões com sombra, sem preço gigante colorido, sem "melhor oferta", sem estrelas nem avaliações, sem ícones de escudo. As ofertas são folhas `folha` sem sombra, com réguas, e só o alinhamento as compara.
- Uma ação principal por ecrã: no pedido com ofertas não há botão cheio (até à escolha, quando "Responder ao pedido" passa a principal); na escolha, "Dar acesso e escolher"; no mediador, "Dar oferta", "Enviar oferta", "Confirmar prémio".

## Decisões em aberto (gate 2 da 006b)

1. **Comparação em largo.**
   - **A) folhas lado a lado com as linhas alinhadas** (`ofertas-desktop`). Recomendado: cada oferta continua o mesmo objeto que o escritório vê, e o alinhamento faz a comparação sem marcar nenhuma.
   - B) uma tabela única com a coluna dos rótulos à esquerda e uma coluna por escritório. Mais compacta; contra: deixa de ser a folha que o mediador vê, e parece um comparador.
   - C) lista em todos os tamanhos. Contra: com 3 ofertas, compara-se de memória.
2. **Onde se dá a oferta.**
   - **A) página própria com a oferta ao vivo ao lado** ("Assim o cliente vê a sua oferta"). Recomendado: o mediador vê o que o cliente vai ver, como o cliente na pré-visualização; numa folha de 440 não cabem o formulário e a folha ao vivo.
   - B) folha lateral de 440 (o que as notas da 006a previam). Contra: tapa o resumo e não mostra a oferta como o cliente a vê.
   - C) dois passos, formulário e depois pré-visualização. Contra: mais um ecrã por oferta, num trabalho que se quer em 10 a 20 minutos.
3. **Escolher outra oferta e o acesso ao primeiro escritório (3.7).**
   - **A) a pergunta "E o acesso de Ribeira Seguros?" antes da página de escolha, e a retirada feita na mesma operação do servidor que a nova escolha.** Recomendado: o cliente decide uma vez e nada fica a meio. Pede ao supabase-dev um parâmetro na função da escolha (retirar a concessão anterior).
   - B) a pergunta abre a retirada da 001 à parte e só depois a escolha. Contra: dois passos com consentimentos diferentes; se a rede falhar entre eles, fica a meio.
4. **Carimbo "Escolhida" do lado do mediador.**
   - **A) `estadoAtivo` (verde) com `check`.** Recomendado: escolhida quer dizer concessão ativa, que já é verde na app. Regra a acrescentar ao `DESIGN.md` no polimento ("verde para Ativo e para Escolhida").
   - B) carimbo inativo com `check`, sem cor. Contra: confunde-se com "Não escolhida" de relance.
5. **"Recusar" e "Bloquear" do lado do cliente.** A spec só os dá ao escritório.
   - **A) o cliente não recusa nem bloqueia; não escolhe, ou cancela o pedido.** Recomendado: é o que a spec diz, e esconder uma oferta é uma forma de ordenar.
   - B) "Não me interessa" por oferta, que a esconde só para o cliente. Contra: mais um estado, e a oferta escondida continua a contar para as 3.
   - C) o cliente bloqueia um escritório. Contra: fora do âmbito (P5), e a 001 já tem "Retirar acesso".
6. **Oferta alterada pelo escritório.**
   - **A) o cliente vê "Alterada a {data}" na cabeça da oferta.** Recomendado: se já comparou, tem de saber que mudou.
   - B) sem marca. Contra: o preço muda sem o cliente saber.
7. **"As minhas ofertas".**
   - **A) 2.ª secção da página Pedidos públicos, com o atalho na cabeça.** Recomendado: uma só entrada para tudo o que é público, como as notas da 006a previam.
   - B) página própria a partir da entrada de Clientes. Contra: mais uma página e mais uma linha por baixo da cabeça.

## Renders (006b)

Em `renders/006b/` (comando, tabela do gate e índice em `renders/README.md`): 159 PNG (3 tamanhos por estado, páginas inteiras e o storyboard `renders/006b/fluxo-006b.png`). HTML em `renders/src/` (`ofertas.*`, `escolher.html`, `pedido-feito.html`, `meus-pedidos-ofertas.html`, `mediador-ofertas.html`, `fluxos-006b.html`), lista em `src/shots-006b.js`.

**Não renderizado** (descrito acima ou igual a ecrãs aprovados): a variante "voltar a dar acesso" da escolha (a Joana nunca deu acesso; é o texto da 001); as notificações do cliente (sino da 005a com as frases do ecrã 18); a carregar e erro de As minhas ofertas e de Bloqueados (iguais à lista da 006a); "A confirmar…" e o erro no diálogo de confirmar (iguais aos da 005a); o pedido feito com o prémio confirmado; a escala de texto 1.3 (fica para os goldens do polimento).
