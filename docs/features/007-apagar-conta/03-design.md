# 03 Design: 007a Apagar a conta (cliente)

> **Gate 2 da 007a.** Âmbito: stories 1 a 5 de `02-spec.md` do lado do cliente (a story 6 é só servidor), com as decisões do gate 1 de 06/12 (`docs/decisions.md`): D1 B (carência de 7 dias com cancelamento), D5 A ("APAGAR" + sessão recente de 10 min + email com cancelamento), D6 A (aviso neutro aos escritórios), D8 B (ofertas apagadas com o pedido), D2 A e D3 A (conservação mínima, 5 anos provisórios). Renders em `renders/` (índice, tabela do gate e comando em `renders/README.md`).
> Classificação: **extensão com preservação**. A identidade da 001 à 006 mantém-se (papel e tinta, separador de pasta, réguas em vez de cartões, colofão, "Hierarquia e separação", "Feedback e estados", "Dados que saem do cliente"). A 007a junta uma linha à secção "A sua conta" da 001, dois ecrãs com sessão (Apagar a conta; a carência), três páginas sem sessão e três emails. **Nenhum token novo, nenhuma cor nova, nenhuma fonte nova, nenhum ícone novo.**

## Diagnóstico

- **Tarefa principal da cliente:** perceber o que acontece aos seus dados, a quem e quando, e confirmar de propósito; ou, durante os 7 dias, desfazer o que pediu sem ajuda.
- **O tema que manda em tudo é a franqueza sem medo.** Apagar não pode estar escondido (é um direito, art. 17.º) nem pode parecer um alarme (a maioria só vai ler e voltar atrás). O "não" (Manter a conta) tem o mesmo peso que o "sim".
- **O que falharia com o default:**
  - uma "zona de perigo" com fundo vermelho no fim da conta;
  - um `AlertDialog` "Tem a certeza?" com o texto das consequências espremido e um `TextField` lá dentro;
  - um botão vermelho pequeno ao lado de um "Cancelar" ainda mais pequeno;
  - um `SnackBar` "Conta eliminada" e a app a fechar.

  Nada disso diz quem deixa de ver, o que fica conservado nem quando, e um diálogo transforma a decisão num passo a despachar.
- **O que tem de ficar evidente:**
  1. Há dois momentos: **logo ao pedir** (os escritórios deixam de ver) e **ao fim de 7 dias** (os dados são apagados). Tudo o resto lê-se a partir daí.
  2. O que fica conservado diz-se, com o porquê e o prazo, em vez de se esconder em letra miúda.
  3. Durante a carência, a única coisa que a conta faz é mostrar a data e deixar desistir.

## Direção

- **Escolhida: "O fecho do dossiê", uma página de leitura que acaba numa folha de trabalho.**
  - Apagar a conta é uma **página própria** (não um diálogo), em coluna de leitura 640: quatro secções com a régua de secção, por ordem de tempo e de consequência ("Quando", "Quem deixa de ver", "O que é apagado", "O que fica conservado e porquê"), e no fim a **folha** (`WorkSheet`) onde se decide: primeiro confirmar que é a própria (link por email), depois escrever APAGAR. "Manter a conta" e "Apagar a conta" são do mesmo tamanho.
  - A carência é **um único ecrã**, com a data no título e "Cancelar o apagamento" como ação principal (cheia a tinta: é a ação que protege).
- **Porquê:**
  - A página é a confirmação: as consequências estão à vista e por cima da decisão, por isso não há diálogo (regra "Feedback e estados", degrau 4: diálogo só para consequências que o utilizador não vê).
  - "Quando" vem primeiro (em vez da ordem "Quem deixa de ver / O que fica / Quando") porque dá a chave de leitura das outras três: o que é imediato e o que é ao fim.
  - A folha separa o que se lê do que se faz (regra "Folha só quando a página mistura leitura e trabalho") e dá à palavra APAGAR um sítio próprio, longe do texto.
  - O lacre (`erro`) só aparece em dois pontos: o texto do botão de entrada e o botão final. O resto da página é papel e tinta, como qualquer outra.
- **Descartadas:**
  1. **"Zona de perigo" + diálogo com o campo APAGAR** (a mais previsível): as consequências não cabem num diálogo e o vermelho em bloco transforma um direito num alarme.
  2. **"Carta de encerramento"** (a página como uma carta datada que a cliente "assina" com APAGAR): teatral, puxa para a decoração e põe a marca no centro de um momento que é dela.
- **Vocabulário:** "Apagar a conta" (nunca "eliminar", "remover", "encerrar"); "Apagamento" (o processo); "Cancelar o apagamento" (desistir); "Manter a conta" (a opção segura na decisão); "Confirmar que é você" / "Confirmar por email" (reautenticação); "A pedir…" / "A cancelar…" (no botão). "Retirado" continua a ser a palavra dos escritórios que perderam o acesso.

## Fixtures (renders e goldens)

- **Maria do Carmo Figueiredo**, maria.figueiredo@exemplo.pt, conta aberta a 12 nov 2026, sem palavra-passe.
  - 2 escritórios com acesso: Ribeira Seguros (desde 14 nov 2026, 16:40) e Gabinete de Mediação de Seguros Vale do Sousa & Filhos, Lda. (desde 20 nov 2026, 09:05).
  - 17 ficheiros, 3 pedidos a escritórios, 1 pedido público aberto.
  - Confirmou por email às 10:12 (sessão recente até às 10:22); pediu o apagamento a 6 dez 2026, 10:14; data prevista **13 dez 2026, 10:14** (devolvida pelo servidor).
- **Joana Rebelo Antunes**, joana.antunes@exemplo.pt, conta aberta a 3 dez 2026, sem escritórios, pedidos nem ficheiros.
- Caso longo para os goldens: o nome do Gabinete (52 caracteres) e um email de 40+ caracteres (quebra em qualquer caractere).

## Estrutura comum

- Cliente com sessão: `PageFrame`, separador "Os meus dados", coluna `larguraLeitura` 640, voltar com `TextAction` e seta.
- Na carência, o separador fica "Os meus dados" com só "Sair" à direita (sem sino: não há notificações nem outras páginas).
- Sem sessão: separador "Acesso", coluna `larguraFormulario` 400 (como Entrar e Link expirado da 001).
- Mediadores e admin **não veem** a linha nem o endereço (007a); o endereço devolve "Página não encontrada".

## Ecrãs

### 1. A sua conta: a entrada [cliente; secção da 001, muda]

- **Onde:** secção "A sua conta" no fim de "Com quem partilho" (a mesma que tem Email e Palavra-passe). É uma 3.ª linha, igual às outras; não é um bloco à parte nem uma ligação pequena.
- **Hierarquia:** 1.º o rótulo "Apagamento", 2.º a frase, 3.º o botão.
- **Composição:** linha de `RuledList` como a da palavra-passe: `rotulo` `tintaMedia` "Apagamento"; `corpo` "Pode apagar a conta e os seus dados quando quiser. Tem 7 dias para desistir."; `SecondaryButton(danger: true)` "Apagar a conta" à direita em médio/largo e a toda a largura por baixo em compacto (mesma regra de passagem, `textoMinimo` 240).
- **Ação:** abre a página Apagar a conta (`/cliente/conta/apagar`, cross-fade).
- A secção ganha a régua de secção (`AppStroke.seccao`), como pede "Hierarquia e separação" para todos os títulos de secção.

### 2. Apagar a conta [cliente; novo]

- **Hierarquia:** 1.º o título "Apagar a conta"; 2.º as quatro secções, "Quando" primeiro; 3.º a folha de confirmação.
- **Cabeça:** `titulo` "Apagar a conta"; identificação em `corpo` `tintaMedia`: o email da conta; a `s24`, em `corpo`: "Leia o que acontece antes de confirmar. Durante 7 dias pode desistir."
- **Secção "Quando"** (sem registo ao lado): lista de definição com rótulo de categoria curta (`rotulo` `tintaMedia`, `colunaNatureza` 120; em compacto o rótulo vai por cima, a `s4`):
  - "Ao pedir" | "Os escritórios deixam de ver os seus dados. A conta fica parada: só vê a data do apagamento e pode desistir."
  - "Durante 7 dias" | "Pode desistir aqui ou no link que lhe enviamos por email."
  - "Ao fim" | "A {data} (`registo`), os seus dados e documentos são apagados. Recebe um último email."
- **Secção "Quem deixa de ver"**, registo "logo ao pedir": linhas de uma frase com régua, ícone `visibility_off` (`iconePequeno`, `tintaMedia`), frase em `corpo` e apoio em `corpoPequeno` `tintaMedia`:
  - "Os {n} escritórios com acesso aos seus dados e documentos." / "Veem só que o acesso foi retirado, como quando o retira. Não lhes dizemos porquê." (D6 A). Sem escritórios: "Nenhum escritório tem acesso aos seus dados."
  - Só com pedido público aberto: "Os escritórios que veem o seu pedido público." / "O pedido é cancelado e as ofertas que recebeu são apagadas." (D8 B)
  - "Outros aparelhos onde tenha entrado na conta." / "A sessão termina neles. Neste continua, para poder desistir."
  - Nota por baixo (`info_outline`, `corpoPequeno` `tintaMedia`), só com escritórios: "O que um escritório já descarregou ou exportou fica com ele. Pode pedir-lhe diretamente que o apague." **[parecer]**
- **Secção "O que é apagado"**, registo "a {data}": lista de definição com nome de campo (`corpoPequeno` `tintaMedia`, `colunaData` 248; 200 em médio; por cima em compacto). Só contagens, nunca nomes de documentos:
  - "Documentos e ficheiros" | "{n} ficheiros"
  - "Pedidos a escritórios" | "{n} pedidos, com respostas, mensagens e notificações"
  - "Pedido público" | "{n} pedido, com o resumo e as ofertas" (só se houver)
  - "Conta" | "Nome, email e palavra-passe. O email fica livre para criar uma conta nova." (sem palavra-passe: "Nome, email e o registo de entrada.")
  - Linhas a 0 não aparecem. Tudo a 0: "Não há nada guardado além da conta." (`corpoForte`, estado vazio, sem caixa) e só a linha "Conta".
- **Secção "O que fica conservado e porquê"**, registo "durante 5 anos" (D2 A, provisório): apoio a `s12` "Sem o seu nome, email nem documentos: só identificadores, datas e versões de textos."; lista de definição com o porquê por baixo do valor (`corpoPequeno` `tintaMedia`):
  - "Registo das autorizações" | "Quando deu, recusou ou retirou acesso a cada escritório, e a versão do texto que aceitou." / "Porquê: para provar que cada partilha foi autorizada por si."
  - "Registo das ações nos pedidos" | "Que ação foi feita e quando (criado, enviado, cancelado), sem o conteúdo." / "Porquê: para a segurança da plataforma e para responder a uma reclamação."
  - "Cópias de segurança" | "Os seus dados saem das cópias quando estas são substituídas, até 7 dias depois do apagamento." / "Porquê: as cópias protegem contra falhas e não se alteram uma a uma." (prazo a confirmar, decisão 6)
  - Por baixo, em `registo` `tintaTenue`: "Texto das consequências v0.1 (rascunho até ao parecer)". O texto é versionado como o consentimento; a versão fica no registo do pedido.
- **Folha de confirmação** (`WorkSheet`, `s48` depois da última secção, padding `s24`; em compacto sangra até às bordas). Tem dois passos, e o servidor decide qual mostra (idade da sessão, `auth_time`/`last_sign_in_at`, nunca o relógio do aparelho):
  - **Passo 1, sessão com mais de 10 min (o caso comum):** `subtitulo` "Confirmar que é você"; `corpo` "Por segurança, antes de apagar confirmamos que é você. Enviamos um link para {email}; abra-o neste aparelho e volta a esta página para confirmar."; par de botões `ButtonPair(fill)` em `larguraFormulario`: `SecondaryButton` "Manter a conta" e `PrimaryButton` "Confirmar por email" (em compacto empilhados, "Manter a conta" em cima).
    - Enviado: `mail_outline` + `corpoForte` "Enviámos um link para {email}." e `corpoPequeno` "Abra-o neste aparelho na próxima hora. O link traz de volta a esta página, para escrever APAGAR."; "Não chegou? Veja no spam ou peça outro." e `TextAction` "Enviar outra vez" desativado com "Pode pedir outro daqui a {s} s" (mesmo limite de 60 s do link de entrada); fica só "Manter a conta".
  - **Passo 2, sessão recente:** `subtitulo` "Confirmar o apagamento"; linha `check_circle_outline` + `corpoPequeno` "Confirmou que é você às {hora}. Pode apagar até às {hora + 10 min}." (horas em `registo`; diz o limite em vez de surpreender com ele); `LabeledField` "Para confirmar, escreva APAGAR" (`larguraFormulario`); par "Manter a conta" + `DestructiveButton` "Apagar a conta", do mesmo tamanho, a segura primeiro; por baixo, `corpoPequeno` `tintaMedia` "Ao confirmar, os escritórios deixam de ver os seus dados de imediato. A conta é apagada a {data}." (é também a descrição do botão para a leitura de ecrã).
  - **O campo:** aceita maiúsculas e minúsculas e ignora espaços nas pontas; sem autocorreção nem sugestões; teclado em maiúsculas no telemóvel. **Enter não submete** (decisão do cliente sobre os seus dados: sem botão por defeito).
  - **O botão "Apagar a conta" fica sempre ativo** (decisão 1): sem a palavra, ao carregar, erro no campo "Escreva APAGAR para confirmar." e o foco vai para o campo. É a regra da palavra-passe da 001 (nunca desativado por regras; o erro diz o que falta).
- **"Manter a conta"** volta a Com quem partilho, sem aviso (nada mudou).
- **Depois de pedir:** "A pedir…" no botão (spinner), campo e "Manter a conta" bloqueados; o servidor confirma e a app muda para o ecrã da carência com o aviso "Apagamento pedido." Nunca otimista.

### 3. A sua conta vai ser apagada (carência) [cliente; novo]

- **Quando aparece:** sempre que a conta está "em apagamento". Qualquer endereço da app leva aqui, também um link mágico novo. Nada mais é acessível.
- **Hierarquia:** 1.º o título com a data; 2.º "Cancelar o apagamento"; 3.º o que já aconteceu e o que falta.
- **Cabeça:** `titulo` "A sua conta vai ser apagada a {data}"; identificação `corpo` `tintaMedia`: email; `registo`: "Pedido a {data, hora} · apagamento a {data, hora}". A data é fixa: **sem contagem decrescente** (nada a mexer, nada de "faltam 3 dias").
- **Aviso (só à chegada, `InlineNotice` a `s32`):** `check_circle_outline`, "Apagamento pedido." / "Os escritórios já não veem os seus dados. Vai receber um email com um link para cancelar." Sai na próxima ação do utilizador, nunca por tempo.
- **Ação (a `s32`):** `PrimaryButton` "Cancelar o apagamento" (56, `larguraFormulario`; a toda a largura em compacto). Colada por baixo, `corpoPequeno` `tintaMedia`: "A conta volta ao normal. Os escritórios não voltam a ter acesso: se quiser partilhar de novo, aceite o próximo pedido de cada um." Não há diálogo de confirmação: cancelar não apaga nada e a consequência está escrita ao lado do botão.
- **Secção "O que já aconteceu"**, registo com a data e hora do pedido: linhas com `check_circle` a `tinta`: "Os {n} escritórios com acesso deixaram de ver os seus dados.", "O seu pedido público foi cancelado." (se houve), "As sessões noutros aparelhos terminaram."
- **Secção "O que acontece a seguir"**, registo "a {data}": linhas com `schedule`: "Os seus {n} ficheiros, os {n} pedidos e a conta são apagados.", "As ofertas que recebeu no pedido público são apagadas com a conta." (se houve; polimento 08/12, BUG-4), "Recebe um último email a confirmar. Depois, o seu email não fica guardado.", "Fica conservado, sem o seu nome, o registo das autorizações e das ações, durante 5 anos."
- **Nota final** (`corpoPequeno` `tintaMedia`): "Enquanto espera, a conta está parada: os pedidos e os documentos já não abrem."
- **"Sair"** termina a sessão neste aparelho (Entrar normal). Voltar a entrar leva de novo aqui.

### 4. Depois de cancelar [cliente]

- **Na app:** a carência dá lugar a **Com quem partilho** (decisão 2), com `InlineNotice` na cabeça: "Apagamento cancelado. A sua conta continua." / "Os escritórios não voltaram a ter acesso. Se quiser partilhar de novo, aceite o próximo pedido de cada um." Os escritórios aparecem em "Sem acesso" com o carimbo Retirado e a data do pedido, por isso o aviso explica o que se vê logo por baixo.
- **Pelo link do email** (sem sessão, separador "Acesso", coluna 400): `titulo` "Apagamento cancelado"; email em `corpo` `tintaMedia`; `check_circle_outline` + `corpoForte` "A sua conta continua. Nada foi apagado."; `corpo` com a mesma frase dos escritórios; `PrimaryButton` "Entrar" à largura da coluna. O link é de uso único e não abre sessão.
- **Link inválido** (caducado, usado ou de outra conta): `titulo` "Este link já não é válido"; `corpo` "Se a conta ainda existir, entre para ver o estado do apagamento. Enquanto estiver marcado, pode cancelá-lo lá." (polimento 08/12); "Entrar". Nunca diz porquê.

### 5. Conta apagada (o fim) [sem sessão; novo]

- Aparece **neste navegador** quando a sessão que estava em carência deixa de ser válida depois da data (a app guarda só a data prevista, sem dados pessoais). Noutro navegador, Entrar normal ("A sua sessão terminou" não se aplica: não há sessão).
- Separador "Acesso", coluna 400: `titulo` "Conta apagada"; `corpo` "Os seus dados e documentos foram apagados a {data} (`registo`), como pediu. Esta sessão terminou."; `corpo` `tintaMedia` "Se quiser voltar, pode criar uma conta nova com o mesmo email. Começa vazia."; `SecondaryButton` "Criar conta" à largura da coluna (não é cheio: não é o que se espera que a pessoa faça).
- Colofão sem sessão.

### 6. Emails [novos]

Estilo de `supabase/templates/` (DESIGN.md, "Fora da app"): papel, folha de 560 centrada, título em serifa 26, botão cheio a tinta, cabeçalhos de grupo `rotulo` `tintaMedia` com régua, colofão em texto com "Enviado para {email} a {data, hora}". HTML com tabelas e estilos inline, sem imagens, mais a versão `.txt` com a mesma copy.

1. **Pedido aceite**: assunto "A sua conta no ProDossier vai ser apagada a {data}"; pré-cabeçalho "Pode desistir até {data}."
   - Título "A sua conta vai ser apagada a {data}"; "Recebemos o seu pedido a {data, hora}. Até lá, pode desistir com este botão."
   - Botão "Cancelar o apagamento"; "O botão funciona uma vez, até {data, hora}. Se não abrir, copie este endereço:" + o endereço em mono.
   - "O que já aconteceu": os escritórios deixaram de ver; as sessões noutros aparelhos terminaram.
   - "A {data}": "Os seus dados e documentos são apagados. Recebe um último email." / "Fica conservado, sem o seu nome, o registo das autorizações e das ações, durante 5 anos."
   - Fecho: "Se não foi você a pedir, carregue em «Cancelar o apagamento» já: a conta volta ao normal e as outras sessões terminam." (decisão 5)
2. **Apagamento concluído**: assunto "A sua conta no ProDossier foi apagada"; sem botão (não há nada a fazer).
   - Título "A sua conta foi apagada"; "A {data, hora} apagámos os seus dados e documentos do ProDossier, como pediu a {data}."
   - "O que ficou": o registo das autorizações e das ações, sem nome nem email, durante 5 anos; "Os seus dados saem das cópias de segurança até {data + 7}."
   - "Este é o último email que recebe de nós. O seu endereço não fica guardado." / "Se quiser voltar, pode criar uma conta nova com este email. Começa vazia."
3. **Apagamento cancelado** (story 2 da spec; decisão 4): assunto "Apagamento da sua conta cancelado".
   - Título "Apagamento cancelado"; "A {data, hora} cancelou o apagamento da sua conta. Nada foi apagado."; a frase dos escritórios; "Se não foi você a cancelar, entre na conta e peça o apagamento outra vez."
- **Reautenticação:** o link de "Confirmar por email" é o link mágico da 001, com regresso à página Apagar a conta. Recomendo um ramo próprio no template (decisão 3).

## Componentes e tokens

- **Sem componentes partilhados novos.** Usados: `PageFrame`, `FolderTab`, `TextAction`, `SectionHeader` (régua `seccao` + `subtitulo` + registo), `RuledList`/`RuledRow`, `WorkSheet`, `LabeledField`, `ButtonPair(fill)` com `SecondaryButton`, `PrimaryButton` e `DestructiveButton`, `SecondaryButton(danger: true)`, `InlineNotice`, `OfflineBar`, `SkeletonRows`, `StatusStamp` (Retirado), `Colophon`.
- **Lista de definição** (rótulo | valor) com as duas larguras já previstas em DESIGN.md ("Listas de definição"): `colunaNatureza` 120 para "Quando", `colunaData` 248 para "O que é apagado" e "O que fica conservado". Pode viver num widget local da feature (`DefinitionRows`) ou reutilizar o da `PublicSummarySheet` se o flutter-dev o extrair.
- **Tokens:** só os existentes. Cores: `papel`, `folha`, `tinta`, `tintaMedia`, `tintaTenue`, `regua`, `reguaForte`, `realce` (avisos), `erro` (texto do botão de entrada, botão final, erros), `estadoInativo` (Retirado), `esqueleto`. Ícones: `visibility_off`, `info_outline`, `check_circle`, `check_circle_outline`, `schedule`, `mail_outline`, `error_outline`, `warning_amber`, `refresh`, `cloud_off`, `arrow_back`, `logout`.

## Responsividade por ecrã

| Ecrã | Compacto (< 640) | Médio (640 a 1100) | Largo (> 1100) |
| --- | --- | --- | --- |
| A sua conta | botão por baixo, à largura | botão à direita | botão à direita; coluna 640 |
| Apagar a conta | coluna inteira; rótulos das listas por cima do valor; folha sangra; botões empilhados (Manter em cima), 56 | coluna 640; rótulo de campo em 200; folha com raio; botões lado a lado em 400 | coluna 640 à esquerda da moldura, resto em papel; rótulo em 248 |
| Carência | botão à largura; título em 26 (2 linhas) | botão em 400 | botão em 400; título numa linha |
| Sem sessão | coluna inteira | coluna 400 | coluna 400 à esquerda |
| Emails | folha a toda a largura, padding 24 | folha de 560 centrada | idem |

Escala 1.3 e 320: "Apagar a conta", "Manter a conta", "Confirmar por email", "Cancelar o apagamento" e "Enviar outra vez" cabem numa linha a 320 × 1.0 e 390 × 1.3 (o mais comprido, "Cancelar o apagamento", mede cerca de 263 a 1.0). "Confirmar por email" substitui "Enviar link de confirmação", que não cabia a 320. Datas dentro de frases não se partem ("13 dez 2026" com espaços não separáveis) e número e palavra também não ("7 dias", "17 ficheiros").

## Matriz de estados

| Ecrã | Populado | Vazio | A carregar | Erro | Offline | Desativado / em curso |
| --- | --- | --- | --- | --- | --- | --- |
| A sua conta | linha "Apagamento" com "Apagar a conta" | n/a | a secção só aparece com a sessão lida (como na 001) | n/a | botão ativo: a página seguinte explica | n/a |
| Apagar a conta | quatro secções com contagens; folha no passo 1 ou 2 | Joana: "Não há nada guardado além da conta." | contagens em skeleton (Quem deixa de ver, O que é apagado) e skeleton na folha; as frases fixas aparecem já | contagens não chegaram: `InlineNotice` erro "Não foi possível contar os seus dados. Nada mudou na sua conta. Tente de novo." + Tentar de novo; servidor falhou ao pedir: aviso de erro dentro da folha, o botão passa a "Tentar de novo" ("Pode tentar de novo: o pedido não fica repetido."); palavra errada: erro no campo; sessão caducou entre carregar e pedir: a folha volta ao passo 1 com "Passaram mais de 10 minutos desde que confirmou." | faixa "Pode ler esta página; apagar a conta fica disponível quando a ligação voltar."; "Confirmar por email" e "Apagar a conta" desativados com "Precisa de ligação para apagar a conta."; nunca fica na fila local | "A pedir…" (campo e Manter bloqueados); "A enviar…" em Confirmar por email; Enviar outra vez com espera; pedido repetido: vai para a carência com "O apagamento já tinha sido pedido." |
| Carência | data, ação, o que aconteceu, o que falta | n/a | o ecrã só abre com o estado do servidor (o arranque da app mostra o papel vazio da 001) | erro no elemento: "Não foi possível cancelar. A conta continua marcada para apagar. Tente de novo."; email não saiu (3 tentativas): aviso `warning_amber` "Não conseguimos enviar o email com o link para cancelar." / "O apagamento continua marcado para {data}. Pode cancelar aqui até lá." | faixa; botão desativado com "Precisa de ligação para cancelar o apagamento." | "A cancelar…" |
| Sem sessão | cancelado pelo link | n/a | n/a | link inválido (sem porquê) | o link precisa de ligação (página do navegador) | n/a |

## Motion

| Elemento | Gatilho | Duração / curva (token) |
| --- | --- | --- |
| Página → página (Com quem partilho → Apagar a conta → carência → Com quem partilho) | navegar, servidor confirma | cross-fade `base`, entra `entrar`, sai `sair` |
| Folha: passo 1 → enviado → passo 2 → passo 1 (expirou) | servidor responde | só o conteúdo da folha: cross-fade `base` / `mudar` + altura `base` / `mudar` (`AnimatedSize`); a página não salta |
| Texto do botão ("A pedir…", "A cancelar…", "A enviar…") | carregar | `rapido` |
| Erro no campo, aviso de erro na folha, aviso "Apagamento pedido." / "cancelado" | servidor responde | `base` / `entrar`; o aviso da folha é trazido à vista (`ensureVisible`, `lento` / `mudar`) e recebe o foco |
| Skeleton das contagens | a carregar | `pulsar` 1200 ms, opacidade até `pulsarMinimo` |
| Contagem decrescente, linhas a riscar, confetti | — | **nenhum**: a data é fixa e nada se move durante a carência |

Com "reduzir movimento", tudo passa a corte seco. Nenhuma informação vive só no movimento.

## Copy final (resumo; o texto exato está acima e nos renders)

- **Entrada:** "Apagamento" · "Pode apagar a conta e os seus dados quando quiser. Tem 7 dias para desistir." · "Apagar a conta".
- **Página:** "Apagar a conta" · "Leia o que acontece antes de confirmar. Durante 7 dias pode desistir." · secções "Quando", "Quem deixa de ver" (logo ao pedir), "O que é apagado" (a {data}), "O que fica conservado e porquê" (durante 5 anos).
- **Folha:** "Confirmar que é você" · "Confirmar por email" · "Enviámos um link para {email}." · "Enviar outra vez" · "Confirmar o apagamento" · "Confirmou que é você às {hora}. Pode apagar até às {hora}." · "Para confirmar, escreva APAGAR" · "Escreva APAGAR para confirmar." · "Manter a conta" · "Apagar a conta" · "A pedir…" · "Não foi possível pedir o apagamento. Nada mudou. Pode tentar de novo: o pedido não fica repetido." · "Passaram mais de 10 minutos desde que confirmou." / "Por segurança, confirme outra vez por email. Nada foi apagado." · "Precisa de ligação para apagar a conta."
- **Carência:** "A sua conta vai ser apagada a {data}" · "Apagamento pedido." · "Cancelar o apagamento" · "A cancelar…" · "O que já aconteceu" · "O que acontece a seguir" · "Enquanto espera, a conta está parada: os pedidos e os documentos já não abrem." · "O apagamento já tinha sido pedido." · "Precisa de ligação para cancelar o apagamento."
- **Depois:** "Apagamento cancelado. A sua conta continua." · "Este link já não é válido" · "Conta apagada".
- **Rascunho:** "Texto das consequências v0.1 (rascunho até ao parecer)". As frases marcadas **[parecer]** (cópias descarregadas pelos escritórios, prazo de 5 anos, cópias de segurança) mudam com o parecer; a versão sobe e fica registada com o pedido.
- **Desvios à spec:** "A sua conta" (o nome real da secção da 001) em vez de "A minha conta"; "Precisa de ligação para apagar a conta." como na spec; botão sempre ativo em vez de "só ativa depois de escrever" (decisão 1).

## Acessibilidade (verificar na implementação)

- **Leitura:** títulos de secção como cabeçalhos; listas de definição lidas rótulo + valor ("Ao fim. A 13 de dezembro de 2026, os seus dados…"); a data em `registo` é lida por extenso.
- **Campo APAGAR:** rótulo ligado ao campo; o erro é lido com o campo e anunciado (região viva educada); depois de um erro o foco vai para o campo.
- **Botão final:** descrição "Apaga a conta a 13 dez 2026. Os escritórios deixam de ver os seus dados de imediato." A razão de desativado (offline) é lida com o botão.
- **Foco:** ao mudar de passo na folha, o foco vai para o título da folha; ao chegar à carência, para o título da página; com o aviso de erro na folha, para o aviso.
- **Sem botão por defeito:** Enter no campo não apaga; Tab segue a ordem de leitura ("Manter a conta" antes de "Apagar a conta").
- **Alvos:** 56 nas ações principais em todos os tamanhos (cliente), 48 nas outras; "Enviar outra vez" 48.
- **Contraste:** `erro` sobre `papel` 6.3 e sobre `folha` acima de 6.3; `sobreTinta` sobre `erro` acima de 4.5; `tintaTenue` nunca sobre `cartolina`.
- **Nunca só cor:** o lacre do botão de entrada tem sempre a palavra "Apagar"; os estados têm ícone + palavra.
- **Escala 1.3 e 320:** ver "Responsividade".

## Teste de cara de IA (renders)

- **Sem:** zona de perigo vermelha, ícones de caixote do lixo ou de aviso grandes, ilustrações, contagem decrescente, diálogos com texto espremido, cartões com sombra.
- **Superfície:** a única superfície elevada é a folha da decisão; as consequências ficam no papel com réguas.
- **Cor:** o lacre aparece em dois sítios (texto do botão de entrada e botão final) e nos erros. O resto é tinta.
- **Sucesso:** texto no sítio ("Apagamento pedido.", "Apagamento cancelado.", "Confirmou que é você às 10:12."), nunca um toast.

## Decisões em aberto (gate 2)

1. **O botão "Apagar a conta" antes de escrever a palavra.**
   - **A) sempre ativo; sem a palavra, erro no campo e foco nele** (recomendado: é a regra da palavra-passe da 001, e um botão desativado não diz porquê a quem usa leitor de ecrã).
   - B) desativado até escrever APAGAR, com a razão por baixo (como diz a spec). Contra: mais um texto a ler e o mesmo resultado.
2. **Onde se aterra depois de cancelar na app.**
   - **A) Com quem partilho, com o aviso** (recomendado: é de onde se partiu, e os escritórios "Retirado" que aparecem lá precisam da explicação).
   - B) Os meus pedidos (o ecrã inicial do cliente). Contra: o aviso fala de escritórios que não estão à vista.
3. **O email da reautenticação.**
   - **A) ramo próprio no template do link mágico** (`Data.purpose = 'apagar'`, como o ramo `office_name`): assunto "Confirme que é você para apagar a conta", botão "Confirmar e continuar", e "Se não pediu, ignore este email: sem o link, nada é apagado." (recomendado: quem recebe sabe para que é).
   - B) o link de entrada genérico, sem mudar o template. Contra: "O seu link de acesso" a meio de um apagamento confunde.
   - Em ambos, só com o Brevo configurado (pendente do Henrique); até lá a reautenticação não se testa de ponta a ponta.
4. **Email "Apagamento cancelado".**
   - **A) incluir** (recomendado: está na story 2 da spec e é a prova do cancelamento, sobretudo se não foi a própria a cancelar).
   - B) só os dois emails do pedido e da conclusão.
5. **Cancelar pelo link do email termina todas as sessões.**
   - **A) sim, incluindo a do aparelho que pediu** (recomendado: se quem pediu foi um intruso com a sessão, a sessão dele cai; a cliente volta a entrar com um link). O email do pedido já o diz.
   - B) só cancela. Contra: o intruso continua dentro e pode pedir outra vez. Toca no servidor: o supabase-dev confirma que é possível.
6. **Prazo das cópias de segurança no texto.**
   - **A) escrever o número que o plano do Supabase garantir** (renders com "até 7 dias", a confirmar pelo lead) (recomendado: franco e verificável).
   - B) frase sem número ("quando estas são substituídas"). Contra: o cliente não sabe quanto tempo.
7. **Regras novas no DESIGN.md (propostas, não aplicadas):** "Confirmação escrita" (página de consequências + folha; palavra em maiúsculas, botão sempre ativo, Enter não submete; reautenticação como 1.º passo da folha) e "Estado que bloqueia a conta" (um só ecrã, data fixa sem contagem, ação principal cheia a tinta). **A) acrescentar depois do gate** (recomendado); B) deixar só neste ficheiro.

## Notas para o plano (flutter-dev e supabase-dev)

- O servidor dá à página: as contagens (escritórios com acesso, ficheiros, pedidos, pedidos públicos abertos), se a sessão é recente e até quando, e a versão do texto das consequências. Dá à carência: data e hora do pedido e a data prevista (`scheduled_for`), e o estado do email (enviado, a tentar, falhou).
- A app nunca calcula a data do apagamento nem a idade da sessão.
- A tarefa agendada deve correr com uma frequência que cumpra a hora prometida (o texto diz "a 13 dez 2026" e o registo "10:14"); se correr uma vez por dia, a copy passa a "a partir de {data}".
- A página "Conta apagada" depende de a app guardar localmente só a data prevista; sem isso, a sessão caída leva ao Entrar normal.
- Goldens (para o polimento): `test/design_review/`, os ecrãs 1 a 5 nos três tamanhos e a 1.3, com as fixtures acima.

## Renders

`docs/features/007-apagar-conta/renders/` (88 PNG; índice e tabela do gate em `renders/README.md`; storyboard em `fluxo-007.png`).
