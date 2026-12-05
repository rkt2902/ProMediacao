# Polimento visual da 005a (tarefa 6, designer)

> 04/12/2026. Classificação: **refinamento** (paridade com os renders aprovados no gate 2 da 005a, com a secção "Propostas" já fora por decisão do gate 2 da 006a). Nada de token, cor, fonte, ícone ou dependência nova. No `DESIGN.md` entram as regras da D4 (etiquetas de origem e vocabulário "Pedir"/"Pedido feito" contra "Enviar ao escritório") e duas regras pequenas que saem desta revisão (rótulo de botão que cabe a 320 e a 1.3, número e palavra não separáveis).
>
> Lidos: 66 goldens novos (`test/design_review/005_pedidos_cliente/goldens/`) contra os renders (`renders/`), as 18 capturas do QA (`qa-capturas/`) e o `05-qa.md` (reteste de 04/12). Dono de todas as correções: **flutter-dev**, em `lib/features/client_requests/**` e `lib/core/widgets/**` (nenhuma em `consent` nem em `mediator`). Máximo 2 ciclos; no fim de cada um o designer regenera só os goldens afetados.

## Diagnóstico

A implementação está muito perto dos renders: estrutura, grelha 400 + resto em largo, barra fixa, separador, carimbos, trilho, réguas, "Pedido por si" e "Pedido pelo cliente", cabeça "De {cliente}" com a nota antes do trabalho, aviso "Pedido feito" (um só, por baixo do título: BUG-3 e BUG-4 corrigidos) e o ecrã por pedido sem "Propostas", com a frase passada para o apoio de "Escritórios". Contraste só com pares aprovados. O teste de cara de IA passa: nenhum sinal.

O que falha é pouco e quase tudo tem a ver com o espaço disponível. Um rótulo de botão fica cortado a 1.3 e o texto de introdução ocupa os 1040 em largo. Há duas mensagens que se contradizem quando a rede falha dentro da confirmação, e há quebras de linha que separam um número da sua palavra ou fazem desaparecer o segundo escritório.

## Lista priorizada

P1 = defeito visível ou armadilha de uso (ciclo 1). P2 = paridade com os renders ou com as regras do `DESIGN.md` (ciclo 1). P3 = acabamento (ciclo 1 se couber, senão fica como ressalva).

### P1

| # | Ecrã (golden) | O que está | O que devia estar | Ficheiro e correção | Dono |
| --- | --- | --- | --- | --- | --- |
| P1.1 | Novo pedido, grupo "Sem acesso", escritório pendente (`novo-pedido-completo-telemovel-1.3`, `novo-pedido-completo-desktop-1.3`) | O botão "Responder ao pedido de acesso" fica **cortado** ("Responder ao pedido de aces"), a 1.3 no telemóvel e na coluna de 400 em largo. Pelas medidas a 1.0, a 320 também corta (cerca de 322 de largura para uma coluna de 288). A regra "Texto de botão nunca quebra" evita a quebra mas não evita o corte | O rótulo inteiro numa linha em todos os tamanhos e a 1.3 | `lib/features/client_requests/presentation/client_requests_copy.dart`, `answerAccess`: `'Responder ao pedido'` (a frase por cima já diz "pediu acesso aos seus dados"). Regra nova no `DESIGN.md`: "O rótulo de um botão cabe a 320 e a 1.3" | flutter-dev |

### P2

| # | Ecrã (golden) | O que está | O que devia estar | Ficheiro e correção | Dono |
| --- | --- | --- | --- | --- | --- |
| P2.1 | Novo pedido em largo, também o vazio "sem escritórios" (`novo-pedido-completo-desktop`, `novo-pedido-um-escritorio-desktop`, `novo-pedido-sem-escritorios-desktop`) | A introdução ("Diga que seguro quer…") corre os 1040 da moldura, numa linha de ~150 caracteres | Coluna de leitura de 640, como no render `novo-pedido-desktop` (2 linhas) | `client_new_request_page.dart`, `_content` (introdução) e o bloco do vazio (`noOfficeBody`): o `ConstrainedBox(maxWidth: larguraLeitura)` está dentro de uma `Column` com `crossAxisAlignment.stretch`, que lhe impõe a largura toda e anula o máximo. Envolver cada um em `Align(alignment: AlignmentDirectional.centerStart, child: …)` | flutter-dev |
| P2.2 | Confirmação com erro de rede (`novo-pedido-erro-envio-telemovel`, `-desktop`) | A falha de rede liga a `OfflineBar`, que diz "pedir fica disponível quando a ligação voltar", enquanto a folha diz "Pode tentar de novo" e mostra "Tentar de novo" ativo. São duas mensagens sobre a mesma coisa (teste 4 de "Feedback e estados") e dizem coisas opostas. A faixa também fica por cima do véu, sem escurecer (pixel `tinta` puro) | Uma só mensagem e coerente. A faixa fica (é o estado da ligação), e o erro dentro da folha diz o que fazer **sem** ligação. "Tentar de novo" continua ativo, porque é a forma de a cliente experimentar quando a ligação voltar e a chave é a mesma | `client_requests_copy.dart`, `NewClientRequestCopy.sendError` para `network` com `!connectivity.online`: `'Sem ligação. Não foi possível confirmar o pedido; quando a ligação voltar, carregue em «Tentar de novo»: não fica repetido.'`. Com ligação, fica o texto do R2. Ler `online` em `_ConfirmBody` (já recebe o controlador; a `AppConnectivity` está nos `services`) | flutter-dev |
| P2.3 | Todas as folhas de confirmação em compacto: Pedir (005a), Enviar ao escritório (003), Retirar acesso (001). Pedido do lead, vindo do reteste do QA | Em compacto a ação vem por cima e "Cancelar"/"Rever antes" por baixo, por isso o primeiro Tab depois do título cai na ação, e um Enter confirma (ou retira o acesso). Em médio e largo a ordem é a inversa: "Cancelar" à esquerda, ação à direita, e o primeiro Tab cai em "Cancelar". A mesma folha tem duas ordens de teclado diferentes conforme a largura, e o zoom de 200% num PC dá compacto, por isso é teclado a sério | A mesma ordem em todos os tamanhos: primeiro a opção que não faz nada ("Cancelar", "Rever antes", "Voltar ao pedido"), depois a ação. Em compacto empilhadas, a opção segura em cima e a ação **por baixo**, que fica mais perto do polegar numa folha inferior. Ordem de Tab igual à ordem de leitura (regra do `DESIGN.md`), sem `FocusTraversalOrder` a contrariar o que se vê | `lib/core/widgets/confirm_sheet.dart`, ramo `compact`: `Column(children: [cancelButton, s12, ?confirmButton])`. Os testes de foco do BUG-6 ficam como estão (o foco inicial continua no título). Muda os renders aprovados das três folhas em compacto, por isso **é preciso o OK do lead/Henrique antes** (ver "Decisão em aberto") | flutter-dev |

### P3

| # | Ecrã (golden) | O que está | O que devia estar | Ficheiro e correção | Dono |
| --- | --- | --- | --- | --- | --- |
| P3.1 | Novo pedido, escritório pendente (todos) | "Este escritório pediu acesso aos seus dados e ainda não respondeu." Lê-se como se fosse o escritório que não respondeu (observação do QA) | Fica claro que é a cliente quem tem de responder | `client_requests_copy.dart` (linha 164): `'Este escritório pediu acesso aos seus dados e está à espera da sua resposta.'` | flutter-dev |
| P3.2 | Novo pedido, barra fixa sem nada escolhido (`novo-pedido-inicio-*`) | "Ainda nada escolhido" | "Nada escolhido", como no render `novo-pedido-inicio-*` (o "Ainda" não acrescenta nada e torna a linha mais comprida no telemóvel) | `client_requests_copy.dart`, `summaryEmpty = 'Nada escolhido'` | flutter-dev |
| P3.3 | Confirmação a 1.3 (`novo-pedido-confirmar-telemovel-1.3`) e outras contagens | "…à lista de cada um: 4 / listas.": a quebra deixa o "4" sozinho no fim da linha | Número e palavra sempre na mesma linha (regra nova no `DESIGN.md`) | `client_requests_copy.dart`: espaço U+00A0 entre o número e a palavra em `confirmOutro`, no resumo da barra ("a {n} escritórios", "{n} listas"), em `confirmTitle`, `groupOffices` e `groupAwaiting` ("A {n} escritórios", "em {n} escritórios") e nas contagens de itens ("Por responder · {n} itens", linha ~339). Uma constante `const nbsp = ' '` em `client_requests_copy.dart` | flutter-dev |
| P3.4 | Os meus pedidos, linha agrupada a 1.3 em compacto (`meus-pedidos-pedido-feito-telemovel-1.3`) | "A 2 escritórios: Gabinete de Mediação de Seguros Vale do Sousa & Filhos, Lda. e …": com o nome longo à frente, o segundo escritório (Ribeira Seguros) desaparece todo nas reticências | O máximo de 2 linhas do `03-design.md` foi pensado a 1.0; a 1.3 a mesma frase precisa de 3. Os nomes têm de se ler sempre, só o excesso de um nome muito comprido leva reticências | `my_requests_page.dart`, linha ~520 (`groupOffices` da linha agrupada, `maxLines: 2`): `maxLines: textScale > 1.0 ? 3 : 2` (ler `MediaQuery.textScalerOf(context).scale(1) > 1`). A 1.0 fica igual ao render | flutter-dev |
| P3.5 | Ecrã por pedido → Responder/Continuar (observação do QA, sem golden) | "Responder" usa `context.go`, por isso "voltar" no ecrã de resposta leva a Os meus pedidos e salta o ecrã por pedido de onde a cliente veio | "Voltar" devolve ao ecrã por pedido (origem e destino, como pede a regra de navegação "voltar fecha primeiro…") | `client_request_group_page.dart` (linha ~308): `context.push(AppRoutes.clientRequest(id))`. A etiqueta de voltar do ecrã de resposta continua "Os meus pedidos" quando se chega pelo aviso ou pela lista | flutter-dev |
| P3.6 | Novo pedido, caixa tracejada de "O que lhe vão pedir" (arrumação, sem efeito visual) | `DashedBox` é importado de `mediator/presentation/request_parts.dart` (registado pela tarefa 3 e pelo QA) | Um widget partilhado em `lib/core/widgets/`, como o `DESIGN.md` já diz do tracejado ("só marca um lugar vazio onde algo vai aparecer") | Mover `DashedBox` para `lib/core/widgets/dashed_box.dart` e importar daí em `client_new_request_sections.dart`, `mediator/presentation/new_request_sections.dart` e `request_parts.dart`. Sem mudança de aspeto | flutter-dev |

## Sem correção (verificado e certo)

- **Paridade:** Novo pedido (2 escritórios, 1 escritório com caixa fixa, sem escritórios, limite diário, offline, a pedir, erro), confirmação, ecrã por pedido (por responder, a meio, enviado com trilho, acesso retirado com carimbo e sem estado), Os meus pedidos com "Pedido feito" (título, "Novo pedido", um só aviso, contagens em pedidos), cabeça de Responder ("Pedido ao escritório…", "Pedido por si", aviso, nota depois da lista), lado do mediador (etiqueta na ficha, Criado só com data, "De {cliente}", "Nota de {cliente}" antes da lista, apoio da "Lista pedida").
- **Diferenças aceites:**
  - Sem "Já tem no seu dossiê" na prévia: decisão A do lead na tarefa 2.
  - Copy do erro de rede: R2 = B.
  - Erro de rede **por baixo** da lista de destinos, junto dos botões (no render estava no topo da folha): fica onde o olho está depois de carregar, e é lido como região viva.
  - "s32" antes de "Sem acesso" (o render tinha ~48): segue o texto do `03-design.md` e o ritmo "s32 entre grupos".
  - Ordem dos escritórios: vem dos dados.
  - Contagem em "O que lhe pedem" só depois de enviar, e a nota de privacidade com `info_outline`: são da 003 e não mudam na 005a.
- **Artefactos dos goldens, não da app:**
  - Sombra do diálogo com contorno duro: o `flutter_test` desliga o desfoque das sombras.
  - "Pedido a 1 dez 2026, 00:00" no pendente: a fixture não tem hora.
  - "Partilha os seus dados com 1 escritório": o repositório de consentimentos falso só tem uma concessão.
  - "Ainda sem respostas" no mediador: não há respostas na fixture.
  - Sino sem contador: não há notificações na fixture.

## Decisão em aberto

**P2.3, ordem dos botões nas folhas de confirmação em compacto** (muda renders aprovados da 001, 003 e 005a):

- **A) (recomendado)** A mesma ordem em todos os tamanhos: a opção segura primeiro (em cima em compacto), a ação por baixo. A ordem de Tab passa a ser igual em todos os tamanhos, cumpre "ordem de Tab = ordem de leitura" e põe a ação perto do polegar.
- B) Só nas folhas destrutivas (`destructive: true`, por exemplo "Retirar acesso"). Corrige o caso mais grave, mas deixa "Pedir" e "Enviar ao escritório" com o primeiro Tab na ação, e em compacto as folhas ficam com duas ordens diferentes.
- C) Manter. O foco inicial no título (BUG-6) já obriga a dois toques de teclado, mas a ordem continua a mudar com a largura.

Se for A ou B, acrescento a regra ao `DESIGN.md` ("Componentes partilhados", `ConfirmSheet`) e regenero `novo-pedido-confirmar-telemovel*`, `novo-pedido-erro-envio-telemovel` e `novo-pedido-a-pedir-telemovel`.

**Decidido: A** (Henrique, 04/12/2026). A regra já está no `DESIGN.md` (`ConfirmSheet`, "Ordem dos botões").

## Goldens

- `test/design_review/005_pedidos_cliente/` (tag `design-review`, fora da regressão; os PNG mudam entre Linux e Windows):
  - `client_review_test.dart` (56 casos):
    - `novo-pedido-{inicio,completo,confirmar}`, `pedido`, `meus-pedidos-pedido-feito` e `responder-pedido-feito`: telemóvel, tablet e desktop a 1.0, mais telemóvel e desktop a 1.3;
    - `novo-pedido`, `-um-escritorio`, `-sem-escritorios`, `-limite`, `-offline`, `-a-pedir`, `-erro-envio` e `pedido-estados` (enviado + acesso retirado): telemóvel e desktop.
  - `mediator_review_test.dart` (10 casos): `mediador-pedido` e `mediador-ficha` nas mesmas 5 variantes.
  - Fixtures em `review_fixtures.dart`, iguais às do `03-design.md`.
- Desktop com plataforma de desktop. Páginas inteiras com `growToFullPage` quando o conteúdo passa a dobra.
- Regenerar só os afetados: `flutter test --update-goldens --tags design-review test/design_review/005_pedidos_cliente/<ficheiro>_test.dart`.
- Depois do ciclo 1: P1.1 e P2.1 → `novo-pedido-completo-*`, `novo-pedido-um-escritorio-desktop`, `novo-pedido-sem-escritorios-*`; P2.2 → `novo-pedido-erro-envio-*`; P3.3 e P3.4 → `novo-pedido-confirmar-telemovel-1.3`, `meus-pedidos-pedido-feito-telemovel-1.3`.

## Ciclo 2 (04/12)

Correções do flutter-dev no commit `e1742ab`. Regenerados só os goldens afetados (`--update-goldens --tags design-review`, filtrados por nome):

- 005a, `client_review_test.dart`: 27 PNG mudaram (`novo-pedido-inicio-*`, `-completo-*`, `-confirmar-*`, `-a-pedir-*`, `-erro-envio-*`, `novo-pedido-desktop`, `-um-escritorio-*`, `-sem-escritorios-desktop`, `-limite-desktop`, `-offline-desktop` e `meus-pedidos-pedido-feito-telemovel-1.3`). Os `pedido-*` e `pedido-estados-*` correram e ficaram iguais, como devia (nenhum ponto lhes toca).
- 001: `retirar-acesso-telemovel`. 003: `responder-confirmar-telemovel`. O `mediador-por-enviar-telemovel` correu e ficou igual: o golden mostra o aviso "Ainda não enviado" e não abre nenhuma folha.
- 004a: nenhum golden abre uma `ConfirmSheet` (as três folhas da 004a, em `form_page`, `export_flow` e `showActionSheet`, não têm golden), por isso não há nada a regenerar.
- No teste mudou uma linha: o toque em "Pedir a 2 escritórios" usa agora o espaço que não quebra entre o número e a palavra (`'Pedir a 2\u{00A0}escritórios'`). Sem isso, os 9 casos que abrem a confirmação não encontravam o botão.

| # | Estado | O que se vê agora |
| --- | --- | --- |
| P1.1 | Resolvido | "Responder ao pedido" cabe inteiro numa linha a 1.3, no telemóvel e na coluna de 400 (`novo-pedido-completo-telemovel-1.3`, `-desktop-1.3`). Tem cerca de 200 de largura, por isso cabe a 320 com folga. |
| P2.1 | Resolvido | A introdução passa a ter 640 em largo e quebra em 2 linhas ("…responde à lista do / que o escritório precisa…"), como no render. O vazio "sem escritórios" ficou com a mesma coluna. |
| P2.2 | Resolvido | Sem ligação, a folha diz "Sem ligação. Não foi possível confirmar o pedido; quando a ligação voltar, carregue em «Tentar de novo»: não fica repetido." Isto bate certo com a faixa ("pedir fica disponível quando a ligação voltar") e com a linha da barra ("Pode pedir quando a ligação voltar"). "Tentar de novo" continua ativo. |
| P2.3 | Resolvido | Em compacto, "Rever antes"/"Cancelar" (secundário, em cima) e por baixo "Pedir"/"Enviar"/"Retirar acesso" (cheio), com `s12` entre os dois, em `novo-pedido-confirmar-telemovel` e `-1.3`, `-a-pedir-telemovel`, `-erro-envio-telemovel`, `retirar-acesso-telemovel` e `responder-confirmar-telemovel`. A 1.3 nada fica cortado: os dois botões estão inteiros por cima da margem de baixo. Em largo a ordem continua "Rever antes" à esquerda e a ação à direita. A carregar, "Rever antes" fica desativado e o spinner fica dentro do botão de baixo. |
| P3.1 | Resolvido | "Este escritório pediu acesso aos seus dados e está à espera da sua resposta." |
| P3.2 | Resolvido | A barra diz "Nada escolhido". |
| P3.3 | Resolvido na 005a | Na confirmação a 1.3, "4 listas" fica junto ("…à lista de cada um: / 4 listas."), e o mesmo acontece com "2 escritórios" no título, no aviso "Pedido feito" e na barra. **Sobra fora da 005a:** na confirmação da 003, `RespondCopy.confirmSummary` deixa o "4" sozinho no fim da linha ("Automóvel: 4 / documentos (8 ficheiros)", em `responder-confirmar-telemovel`). |
| P3.4 | Resolvido | A 1.3, a linha agrupada mostra os dois nomes em 3 linhas ("…Vale do Sousa & Filhos, Lda. e / Ribeira Seguros"), sem reticências. |
| P3.5 | Sem golden | É navegação (`context.push`) e fica coberta pelo teste do flutter-dev em `client_request_group_page_test.dart`. Não foi vista em render. |
| P3.6 | Resolvido | Com a `DashedBox` em `lib/core/widgets/`, a caixa tracejada de `novo-pedido-inicio-desktop` ficou igual à de antes. |

**O que sobra (fora da 005a, não reabre o polimento):**

- **flutter-dev**, num ajuste pequeno da 003: pôr o espaço que não quebra (regra "Número e palavra não se separam" do `DESIGN.md`) nas contagens de `lib/features/client_requests/presentation/respond_copy.dart`: `confirmSummary` e `confirmSummaryShort` ("$docs documentos", "$files ficheiros", "$data dados"), `reasonMissing` ("Faltam $n itens") e `andMore`. Depois, regenerar `responder-confirmar-*` da 003.

**O polimento da 005a está fechado.** Os dois ciclos foram feitos e todos os pontos P1 a P3 estão resolvidos ou verificados.

## Para o Henrique ver

Nada mudou de fundo em relação ao que aprovou. A única escolha que era dele (P2.3, a ordem dos botões nas folhas em compacto) já está decidida (A) e aplicada nas folhas da 001, da 003 e da 005a. O resto é paridade com os renders e não precisa de gate.
