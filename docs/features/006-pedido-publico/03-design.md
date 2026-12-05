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
