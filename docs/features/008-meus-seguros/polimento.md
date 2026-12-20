# Polimento visual da 008 (designer, modo 2)

> 20/12/2026. Classificação: **refinamento**, ou seja, paridade com os renders aprovados no gate 2 (DD1 a DD5 A). Não entra nenhum token, cor, fonte, ícone ou dependência nova.
>
> **Lido:**
> - os 15 goldens de `test/design_review/008_meus_seguros/goldens/` (F2);
> - 54 goldens a mais, gerados por um teste temporário no scratchpad (fora do repositório, não fica): lista completa nos três tamanhos, 320, 1.3 em telemóvel e desktop; vazio a 1.3; limite; offline; "já não existe"; detalhe com "Pedidos do mesmo tipo" preenchido, longo, data passada, offline e apagar, a 1.0 e 1.3; formulário novo, editar, atalho, erros, data passada, lista da seguradora aberta, a 1.0, 1.3 e 320; secção em "Os meus pedidos" (com e sem seguros, 1.3); atalho na 005a a 1.3; "Apagar a conta" a 1.0 e 1.3;
> - os renders de `renders/`, `03-design.md`, `05-qa.md` e `DESIGN.md`.
>
> App lida na árvore de trabalho entre `afa0296` e `cf369bb` (o flutter-dev está a corrigir o BUG-1 a BUG-5; nada do que está abaixo depende disso). Não mexi em `lib/` nem nos goldens do repositório: os achados vão para o dono do ficheiro. Os números de linha são da leitura; `insurances_page.dart` e `insurance_form_page.dart` estão a ser alterados pelo flutter-dev e podem ter mudado.

## Diagnóstico

A 008 está perto dos renders, e o essencial bate certo:

- O "livro de renovações" lê-se pela posição: grupos com `rotulo` + contagem em `registo`, réguas `fino`, a frase a 600 com `schedule` só até 60 dias, a data passada com `warning_amber` ocre e palavra. A grelha `1fr | 248 | 18` em médio e largo, a forma empilhada em compacto e a 1.3, a data em `registo` sem se partir.
- "Adicionar seguro" é a única ação cheia; "Novo pedido" é contorno com `arrow_forward` e a frase neutra por cima, igual com 24 ou 196 dias (5.2).
- Detalhe: página em compacto, folha de 440 em médio e largo, a linha de estado sempre com ícone, o aviso "Data a atualizar" com "Atualizar a data" dentro, a lista de definição, "Editar | Apagar" em par igual (a lacre só no texto).
- Formulário: Dia | Mês | Ano em 72 | 72 | 120, "Data indicada por si…" sempre por baixo, "Outra" fixa no fim da lista com régua, o prémio com sufixo "€", erros no sítio e a frase por cima de "Guardar".
- A secção em "Os meus pedidos" repete "Com quem partilho"; o atalho na 005a e "Seguros registados" em "Apagar a conta" estão como no render, também a 1.3.

**Teste de cara de IA:** 0 sinais. Sem `Card`, `AppBar`, FAB nem `ListTile` por defeito; a urgência não vive na cor; não há contagem decrescente colorida, gráficos nem ícones decorativos; uma ação cheia por ecrã.

**O que falha:**
- **Desativado em médio e largo:** a razão do botão desativado vai para dentro da linha da cabeça e esmaga o título ("Os meus / seguros"), nos estados limite e offline (P1). No detalhe offline a razão aparece duas vezes (P3).
- **Procura da seguradora sem rótulo nem ícone:** uma caixa vazia no topo da lista (P2).
- **Escala 1.3:** o tipo longo corta-se a meio ("Acidentes de Trabalho (prémi…"); "Prémio / anual" parte-se na coluna de 120; a ajuda do prémio parte-se em 248; os ícones de 18 ficam acima do centro da frase (P5, P10, P11, P15).
- **Detalhes de copy e ritmo:** a ajuda de "Data a atualizar" fica entre duas réguas, e o pé do detalhe parte "Alterado a / 2 dez 2026". No atalho, o aviso aparece em caixa `realce`, a cor que devia marcar só os campos por conferir. O pedido público diz "Pedido a" em vez de "Publicado a" (P4, P6, P7, P8).

## Para o dono do ficheiro (não corrigido aqui)

| # | Sev. | Ecrã (golden) | O que está | Correção proposta | Ficheiro | Dono |
| --- | --- | --- | --- | --- | --- | --- |
| P1 | Alta | Lista no limite de 30 e offline, médio e largo (`lista-limite-desktop`, `lista-offline-desktop`; o render é `lista-limite-desktop`) | O `PrimaryButton` desativado leva a razão por baixo, numa coluna até `larguraFormulario`. Dentro do `Row` da cabeça essa coluna fica com ~400 de largura. Por isso o título parte em "Os meus / seguros" e o apoio fica em 4 linhas de ~210 px. No render, o botão fica à largura própria, à direita, e a razão aparece numa linha própria por baixo da cabeça, a toda a coluna de 640 | Em `_head`, fora do compacto e com `reason != null`: `Column[Row(Expanded(texts), s24, PrimaryButton(label, onPressed: null, semanticsLabel: '${InsurancesCopy.add}. $reason'))`, depois `s12`, depois `ExcludeSemantics(Text(reason, corpoPequeno tintaMedia))` à esquerda]`. Neste ramo, o botão vai sem `disabledReason`, para a razão não ser lida duas vezes. O compacto fica como está | `lib/features/insurances/presentation/insurances_page.dart` (`_head`) | flutter-dev |
| P2 | Alta | Lista da seguradora aberta (`form-escolher-seguradora-telemovel`, `-desktop`) | A caixa de procura no topo da lista não tem texto nem ícone. Quem não usa leitor de ecrã vê um campo vazio sem saber para que serve. No render e no `03-design` lê-se "Procurar seguradora", com `search` | Duas propriedades opcionais em `AppTextBox`: `hint` (texto em `corpo` `tintaMedia`, 8.0 sobre `papel` pela tabela do `DESIGN.md`, o mesmo tom das ajudas) e `leadingIcon` (`iconePequeno`, `tintaMedia`, `s12` até ao texto). O `ChoiceField` passa `hint: searchLabel` e `leadingIcon: Icons.search`. O `semanticsLabel` mantém-se. Hoje só a 008 usa `searchable`, por isso nenhum outro ecrã muda | `lib/core/widgets/text_box.dart`, `lib/core/widgets/choice_field.dart` (linha ~503) | flutter-dev |
| P3 | Média | Detalhe offline (`detalhe-offline-desktop`; o render tem o mesmo nome) | "Sem ligação. Pode editar ou apagar quando a ligação voltar." aparece duas vezes, por baixo de cada botão, cada vez em 3 linhas de ~190 px. No render aparece uma só vez, por baixo do par, a toda a largura da barra | Em `_actions`: os dois `SecondaryButton` sem `disabledReason` e com `semanticsLabel: '$label. $reason'`. Por baixo do `Row`, `s8` e um único `ExcludeSemantics(Text(reason, corpoPequeno tintaMedia))` | `lib/features/insurances/presentation/insurance_detail_page.dart` (`_actions`) | flutter-dev |
| P4 | Média | Formulário pelo atalho (`form-atalho-completo-telemovel`, `form-atalho-desktop`; o render é `atalho-form-telemovel`) | "Preenchido a partir do seu pedido público…" aparece num `InlineNotice` com fundo `realce`, por cima de dois campos também em `realce`. O `realce` passa a marcar três coisas, e o sinal "conferir estes dois valores" perde-se. O `03-design` pede "uma linha `info`", e o render mostra-a sem caixa | Trocar o `InlineNotice` por uma linha sem caixa, o padrão da nota de fim da lista: `Row(info_outline iconePequeno tintaMedia, s8, Expanded(Text(shortcut, corpo tintaMedia)))`. Mantém-se o `s24` até "Tipo de seguro" | `lib/features/insurances/presentation/insurance_form_page.dart` (linha ~345) | flutter-dev |
| P5 | Média | Lista a 1.3 e a 320 (`lista-completo-telemovel-1.3`, `lista-completo-desktop-1.3`, `lista-completo-320`) | O tipo tem `maxLines: 1`. "Acidentes de Trabalho (prémio variável)" passa a "Acidentes de Trabalho (prémi…" no telemóvel a 1.3 e a 320, e a "(prémio …" no desktop a 1.3. Perde-se a parte que distingue o seguro. Os tipos são um catálogo fechado, e o mais longo tem 39 caracteres | Tipo com `maxLines: 2` e reticências na forma empilhada e na lateral. A seguradora continua numa linha (o nome "Outra" pode ter 60 caracteres e o tooltip e a leitura de ecrã dão-no inteiro). **Alteração ao `03-design`** ("tipo 1 linha" passa a "até 2 linhas"): alinho-o quando o lead aprovar | `lib/features/insurances/presentation/insurance_row.dart` (`type`) | flutter-dev |
| P6 | Média | Grupo "Data a atualizar" (`lista-completo-*`, nos três tamanhos) | A frase de apoio tem a régua do grupo por cima, a `s12`, e outra régua colada por baixo, a 0 px (`RuledList(topRule: help)`). Fica entalada entre duas linhas e parece uma célula de tabela. No render, a frase fica a `s12` da régua do grupo e segue logo para a linha "Pets", sem régua no meio | `RuledList(topRule: false)` em todos os grupos. O espaço até à linha vem do padding `s16` da própria linha | `lib/features/insurances/presentation/insurances_page.dart` (`_group`) | flutter-dev |
| P7 | Baixa | Pé do detalhe no telemóvel (`detalhe-renovacao-completo-telemovel`, `detalhe-*-1.3`) | "Registado a 12 nov 2026 · Alterado a" / "2 dez 2026": a quebra cai dentro da 2.ª metade. O `03-design` pede "cada metade sem quebra", e o render quebra no "·" | Espaços que não quebram dentro de cada metade: `'Registado\u00A0a\u00A0${…}'` e `'Alterado\u00A0a\u00A0${…}'` (a data já os tem). O `' · '` continua com espaços normais | `lib/features/insurances/presentation/insurances_copy.dart` (`registered`, `changed`) | flutter-dev |
| P8 | Baixa | "Pedidos do mesmo tipo", pedido público (`detalhe-pedidos-*`; o render é `detalhe-renovacao-*`) | A data do pedido público diz "Pedido a 3 dez 2026". No render e em "Os meus pedidos" diz "Publicado a 3 dez 2026". O verbo é o da 006a | `date: PublicRequestsCopy.publishedOn(r.publishedAt)` na linha do pedido público. "Pedido a" fica só nos pedidos a escritórios | `insurance_detail_page.dart` (`_sameType`, linha ~319) | flutter-dev |
| P9 | Baixa | "Pedidos do mesmo tipo", pedido a escritório (`detalhe-pedidos-*`) | O estado é o nome da etapa ("Pedido criado"). No render é a frase da lista de "Os meus pedidos" ("3 de 6 itens respondidos"), e o `03-design` pede "a frase que esse ecrã já usa" | Se o `MyRequest` tiver a contagem de respondidos, usar `RespondCopy.answeredOf` / `notAnswered`, como a linha de "Os meus pedidos". Se não tiver, o nome da etapa aceita-se e não se acrescenta nenhum campo só por isto | `insurance_detail_page.dart` (`_sameType`) | flutter-dev |
| P10 | Baixa | Folha do detalhe a 1.3 (`detalhe-renovacao-desktop-1.3`) | Na coluna de 120 o rótulo parte-se em "Prémio / anual" | Largura do rótulo `AppSize.colunaNatureza × MediaQuery.textScalerOf(context).scale(1)` (156 a 1.3), ou rótulo por cima, como em compacto, quando a escala passa de 1.15. Prefiro a 1.ª, que mantém a grelha | `insurance_detail_page.dart` (`_DataRow`) | flutter-dev |
| P11 | Baixa | Prémio a 1.3 (`form-novo-telemovel-1.3`, `form-novo-desktop-1.3`) | O `SizedBox(width: colunaData)` envolve o campo inteiro: rótulo, ajuda e erro. "Só para si. Não aparece nos / avisos." parte-se a 248 quando a coluna tem 358. O erro "Indique o prémio em euros, por exemplo 412,30." fica em 3 linhas | Só a caixa fica em `colunaData` 248. Rótulo, ajuda e erro ocupam a largura da coluna. Por exemplo, um `boxWidth` em `_BoxField` aplicado só ao `AppTextBox` | `insurance_form_page.dart` (`_BoxField`, linha ~450) | flutter-dev |
| P12 | Baixa | Lista vazia no telemóvel (`lista-vazio-telemovel`, `-1.3`; o render é `lista-vazio-telemovel`) | No compacto, "Adicionar seguro" tem a largura própria e 48 de alto. O `03-design` (ecrã 2, três tamanhos) e o render pedem toda a largura com `alvoPrincipal` 56, como na cabeça da lista populada | `PrimaryButton(expand: compact, principal: compact, …)` no ramo `isEmpty` de `_body` | `insurances_page.dart` (`_body`) | flutter-dev |
| P13 | Baixa | "Novo pedido" no detalhe, telemóvel (`detalhe-renovacao-completo-telemovel`) | O botão tem a largura própria, e o render tem-no a toda a largura | `SecondaryButton(expand: compact, …)`. Em médio e largo, na folha, mantém a largura própria | `insurance_detail_page.dart` (`_sameType`, linha ~364) | flutter-dev |
| P14 | Baixa | Erros do formulário (`form-erros-*`) | "Corrija os 3 campos assinalados." vem sem ícone. A regra "Feedback e estados" do `DESIGN.md` ("frase a 600 `erro` com ícone") e o render têm `error_outline` | `Row(error_outline iconePequeno erro, s8, Expanded(texto atual))`. O `liveRegion` mantém-se | `insurance_form_page.dart` (linha ~303) | flutter-dev |
| P15 | Baixa | Linha de estado a 1.3 (`detalhe-*-1.3`, `lista-completo-*-1.3`) | O ícone de 18 tem `padding top: s4` fixo. A 1.3 a frase cresce e o ícone fica ~4 px acima do centro da 1.ª linha | Centrar o ícone na 1.ª linha: `top = (alturaDaLinha × escala − iconePequeno) / 2`, ou ícone num `WidgetSpan(alignment: PlaceholderAlignment.middle)` dentro do `Text.rich`. A frase tem no máximo 4 palavras, por isso não faz falta recuo pendente | `lib/features/insurances/presentation/renewal_line.dart` | flutter-dev |
| P16 | Baixa | Faixa offline da lista (`lista-offline-*`) | Quando a ligação cai com a lista já lida, a faixa mostra o texto geral ("Pode ver o que está no ecrã; as alterações ficam bloqueadas…"). O `03-design` e o render pedem "Está a ver os seus seguros como estavam às 10:32…". `offlineMessage` só se passa com `c.stale`, que pelos vistos só fica verdadeiro depois de uma releitura falhada | Passar `InsurancesCopy.offlineBar(c.syncedAt)` sempre que estiver offline e houver lista lida (`syncedAt != null`). **Confirmar** o significado de `stale` e `syncedAt` no controlador antes de mexer, porque é estado e não desenho | `insurances_page.dart` (linha ~119); `lib/features/insurances/application/insurances_controller.dart` se for preciso | flutter-dev |
| P17 | Média (a confirmar) | Editar um seguro cujo tipo já não está na lista ativa (`form-editar-desktop`, com um tipo fora da lista da fixture) | O campo "Tipo de seguro" aparece vazio com "Escolher", e a cliente julga que perdeu o dado. Pelo QA (M04), o servidor mantém ao editar o tipo e a seguradora desativados. Na app real só acontece se o admin desativar um tipo ou uma seguradora | Se `typeCode` não estiver em `options.types`, mostrar `insurance.typeName` como valor escolhido (opção só desse seguro, sem entrar na lista). O mesmo para a seguradora. Quem confirma que acontece com os dados reais é o flutter-dev | `lib/features/insurances/application/insurance_form_controller.dart`, `insurance_form_page.dart` | flutter-dev |
| P18 | Média | Cobertura dos goldens do repositório | Há 15 goldens, todos a 1.0 e só do ecrã visível. Nunca entraram no repositório: os estados de P1 a P17, a escala 1.3, o 320, a página inteira, a secção em "Os meus pedidos", o atalho e "Apagar a conta" | Acrescentar ao `insurances_review_test.dart` (só telemóvel e desktop, mais o tablet da lista):<ul><li>`lista-completo-*` com `growToFullPage`, com 5 seguros (um "Acidentes de Trabalho" com "Outra" longa e um com a data passada);</li><li>`lista-completo-telemovel-1.3`, `-desktop-1.3`, `lista-limite-desktop` e `lista-offline-desktop`;</li><li>`detalhe-pedidos-completo-telemovel` (um pedido a escritório e um público de Automóvel) e `detalhe-offline-desktop`;</li><li>`detalhe-renovacao-desktop-1.3`, `form-escolher-seguradora-*`, `form-atalho-completo-telemovel`, `form-erros-completo-telemovel` e `form-novo-telemovel-1.3`.</li></ul>Para o "Acidentes de Trabalho", a fake precisa de um tipo a mais (ou de um `ClientInsurance` com `typeName`), e de `createdAt`/`updatedAt` para o pé | `test/design_review/008_meus_seguros/insurances_review_test.dart`, `test/features/insurances/application/fake_insurances_repository.dart` | flutter-dev |

Ordem sugerida:
1. P1 e P2 (os que se veem e o campo sem rótulo).
2. P3 a P6.
3. Os baixos numa passagem: P7, P8 e P12 a P14 são de copy ou de uma propriedade.
4. P16 e P17 com o resto da lógica do flutter-dev, depois de confirmados.
5. P18 no fim, para regenerar os goldens uma vez só, e voltar ao designer.

## Decisão em aberto

**DP1. Peso da frase de erro dos campos.** Hoje está a 400. Nos campos, os três widgets partilhados (`LabeledField`, `ChoiceField`, `DateTriple`) põem a frase de erro em `corpoPequeno` 400 `erro`. O `DESIGN.md` ("Feedback e estados", ponto 1), o `03-design` e o render pedem 600. É assim em todos os formulários da app desde a 001.
- **A.** Aceitar o 400 como desvio e corrigir o texto do `DESIGN.md` e do `03-design`.
- **B.** Passar os três widgets a 600, numa tarefa pequena fora da 008. Muda todos os formulários (login, 004a, 006a, 007a e 008), e regeneram-se só os goldens com erros.
- **Recomendação: B.** A 14 px, o vermelho a 400 é a linha mais fraca de um campo com erro. A regra existe por isso, e o custo é um `fontWeight` em três sítios.

## Desvios aceites (o golden fica como está)

- **A lista da seguradora em compacto** fecha com "Cancelar" no fundo da folha. O render tem "Fechar" na cabeça. É o `ChoiceField` partilhado da 006a; fica.
- **Botões desativados de contorno** ("Editar" e "Apagar" offline) ficam com o contorno esbatido, quando no render têm fundo `esqueleto`. É o `SecondaryButton` partilhado; fica.
- **Título da folha** ("Automóvel") em `subtitulo`, um pouco menor do que no render. É a cabeça partilhada das folhas laterais (`InsuranceSheet`, como a `OfferSheet`), e está como o `03-design` pede; fica.
- **"(opcional)"** vai no peso do rótulo com `tintaMedia`; no render vai a 400. É o `LabeledField` partilhado; fica.

## Diferenças que são só das fixtures dos testes (não são da app)

- O sino sem o contador "2": a fake das notificações vem vazia.
- O colofão sem "Dossiê de …" na lista, no detalhe e no formulário: a sessão de teste é a sessão base, sem perfil.
- Saúde a 220 dias e Pets/Ageas a 52 dias nos goldens da F2, em vez das fixtures do `03-design`.
- "Preenchido a partir do seu pedido público de Pets": é um endereço sintético com `seguradora=` para um tipo sem pedido público; pela app não se chega lá.
- O atalho na 005a aparece por baixo do aviso "Enviado ao escritório…" da fixture da 005a; continua por baixo da cabeça, como o `03-design` pede.
- `lista-erro`: a falha da fake na leitura foi absorvida por uma releitura e o estado de erro não chegou a aparecer. Fica para o P18, com a `_FailingList` do QA.
- A 1.3, no telemóvel, o colofão do detalhe sai cortado no fundo do PNG. Parece ser o `growToFullPage` a medir antes de a secção "Pedidos do mesmo tipo" acabar de carregar. A confirmar no P18.

## Releitura (20/12/2026, depois do commit `609df47`)

> Lidos os 33 goldens de `test/design_review/008_meus_seguros/goldens/` (18 novos), sobretudo os que o flutter-dev só viu por amostragem: 1.3, 320 e a lista da seguradora. Lidos também os 6 goldens de outras features regenerados pela DP1 (`001_fundacao/entrar-erro-*`, `006a/formulario-incompleto-*`, `006b/mediador-oferta-erro-*`). Não regenerei nada e não mexi em `lib/`. O `03-design.md` ficou alinhado com P1, P3, P4, P5, P8, P9, P13 e a DP1, com as linhas marcadas **(polimento)**.

**Bate certo:**
- **P1:** no limite e offline, a cabeça fica numa linha ("Os meus seguros" inteiro), com o botão à direita e a razão numa linha própria por baixo, a toda a coluna, como no render.
- **P2:** a procura mostra `search` e "Procurar seguradora", na folha inferior e na lista ancorada.
- **P3:** no detalhe offline, uma só razão por baixo do par.
- **P4:** a linha `info` do atalho vai sem caixa, e só os dois campos ficam em `realce`.
- **P5:** o tipo longo passa a 2 linhas a 1.3, a 320 e no desktop a 1.3. A seguradora fica numa linha com reticências.
- **P6:** a ajuda de "Data a atualizar" já não tem régua por baixo.
- **P7:** o pé quebra no "·".
- **P8:** "Publicado a 3 dez 2026".
- **P10:** "Prémio anual" numa linha a 1.3.
- **P11:** a ajuda do prémio ocupa a coluna.
- **P12 e P13:** botão a toda a largura em compacto.
- **P14:** `error_outline` na frase por cima de "Guardar".
- **P15:** o ícone fica centrado na 1.ª linha a 1.3.
- **P16:** a faixa diz "Está a ver os seus seguros como estavam às …".
- **P9:** o nome da etapa fica, aceite (alinhado no `03-design`).
- **DP1:** nos 6 goldens de outras features, as frases de `LabeledField` e `ChoiceField` estão a 600 e nada mudou de sítio nem de largura.

**Teste de cara de IA:** 0 sinais.

| # | Sev. | Ecrã (golden) | O que está | Correção proposta | Ficheiro | Dono |
| --- | --- | --- | --- | --- | --- | --- |
| P19 | Média | Erros de grupos e de campos próprios (`006a/formulario-incompleto-telemovel`, `006b/mediador-oferta-erro-telemovel`) | A DP1 mudou só os três widgets partilhados. No mesmo formulário convivem agora dois pesos. No 006a, "Escolha o ano da matrícula." (`ChoiceField`) está a 600 e "Escolha o combustível." (grupo de rádios) a 400. No 006b, "Escolha a seguradora." e "O máximo não pode passar de 553,50 €." estão a 600 e "Escolha pelo menos uma cobertura." a 400. Há mais erros de campo escritos à mão a 400 fora da 008, por exemplo no prémio confirmado | Um widget partilhado `FieldError` (`error_outline` `iconePequeno` `erro`, `s8`, frase `corpoPequeno` 600 `erro`, `liveRegion`) em `lib/core/widgets/`, usado pelos três widgets da DP1 e pelas cópias locais. Depois regenerar só os goldens com erros dessas features. É fora da 008 e não bloqueia | `lib/features/public_requests/presentation/public_request_fields.dart` (~138), `lib/features/mediator/presentation/offer_form_page.dart` (~827), `lib/features/mediator/presentation/premium_confirm_section.dart` (~423); revistar com `grep -rn "Icons.error_outline" lib/features` | flutter-dev |
| P20 | Baixa | Botões desativados com a razão fora do botão (P1 e P3; sem golden, é semântica) | Para a razão sair do botão, a página deixou de passar `disabledReason`, e o `PrimaryButton`/`SecondaryButton` não aceita `semanticsLabel`. O leitor de ecrã lê "Adicionar seguro, desativado" e só depois, como texto solto, a razão; em "Editar" e "Apagar" lê duas vezes "desativado" antes da frase. Antes do polimento cada botão dizia o porquê. Concordo com o item | Em `_AppButton` (e nos três públicos), um `bool showReason = true`. Com `false`, a razão continua a entrar na etiqueta falada (`'$label. $disabledReason'`, como já faz a `TextAction` na linha ~414) mas não se desenha. As páginas do P1 e do P3 passam `disabledReason: reason, showReason: false` e envolvem a sua linha de razão em `ExcludeSemantics`. Não muda nada no ecrã nem nos goldens | `lib/core/widgets/app_buttons.dart` (`_AppButton.build`, `AppPressable.semanticsLabel`), `lib/features/insurances/presentation/insurances_page.dart` (`_head`), `insurance_detail_page.dart` (`_actions`) | flutter-dev |
| P21 | Baixa | Página inteira a 1.3 no telemóvel (`detalhe-renovacao-telemovel-1.3`, `lista-completo-telemovel-1.3`) | O colofão fica cortado no fundo do PNG: aparece "ProDossier" e falta a linha de baixo. A 1.0 sai inteiro. Parece ser o `growToFullPage` a medir antes do último layout (o colofão a 1.3 empilha em três linhas). É do teste e não da app: no ecrã real a página rola | Depois do `growToFullPage`, um segundo `pumpAndSettle` e nova medição; ou crescer até `maxScrollExtent` ficar a 0 | `test/design_review/002_novo_pedido/review_helpers.dart` (`growToFullPage`) | flutter-dev |

**Veredicto:** os goldens da 008 ficam aprovados como referência. P19 a P21 não bloqueiam o fecho da 008. O P20 cabe na próxima passagem do flutter-dev, sem regenerar goldens. O P19 é uma tarefa pequena à parte, que vale a pena fazer antes da próxima feature com formulários.
