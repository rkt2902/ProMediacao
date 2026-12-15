# Polimento visual da 006c (tarefa T3, designer)

> 10/12/2026. Classificação: **refinamento**, ou seja, paridade com os renders aprovados no gate 2 da 006c2, também a 10/12. Não entra nenhum token, cor, fonte, ícone ou dependência nova.
>
> **Lido:**
> - os 20 goldens de `test/design_review/006c/goldens/`, da app no commit 4365c42;
> - os renders de `renders/006c/`;
> - `03-design-006c.md`, `05-qa-006c.md`, as decisões de 10/12 e `DESIGN.md`.
>
> Não regenerei goldens: `test/` não é desta tarefa, e o flutter-dev está a corrigir o BUG-1 a BUG-3 em paralelo. Por isso os achados ficam todos para o dono do ficheiro.
>
> Os nomes dos goldens são os do teste. `-completo` é a página inteira. `numeros-nunca` corresponde ao render `numeros-sem-dados`.

## Diagnóstico

A 006c está perto dos renders, e no essencial bate certo:

- A faixa de números lê-se como um funil: 5 colunas iguais com réguas, número a 56 sem cor e "de quantos" por baixo. Em compacto empilha em linhas, e o "min" fica alinhado pela base do número.
- Quando o escritório nunca deu ofertas, aparece uma frase em vez de cinco zeros, mais a nota dos 30% (D2 A).
- O "Bloquear cliente" pela ficha é um bloco no fim da ficha, e a confirmação é segura primeiro. A linha de estado na cabeça e o bloco "Bloqueou este cliente a …" com "Desbloquear" de contorno estão como no render.
- A copy do Bloquear já diz o que o lead decidiu: "Os pedidos públicos que publicar a partir de agora deixam de lhe aparecer. Os que já lhe aparecem, e as ofertas já dadas, continuam como estão." O mesmo vale para o "Reativar", onde as ofertas voltam.
- **Admin:**
  - os avisos (fusível e assinalado) aparecem primeiro;
  - a faixa do mercado tem 4 células;
  - a tabela de escritórios tem os números à direita, "Assinalado" em texto antes da frase com o ocre só no ícone, e o carimbo "Suspenso" com `block`;
  - "Suspender" e "Reativar" passam por `ConfirmSheet`, com as consequências escritas e o nome comprido a quebrar.

**Teste de cara de IA:** 0 sinais. Não há cartões nem gráficos, os ícones não estão em círculos, os números não têm cor nem seta, e não há `DataTable` com `Switch`.

**O que falha:**
- **Larguras:** as notas e as listas de definição esticam até 1040 em vez de 640, porque um `ConstrainedBox` numa coluna `stretch` é anulado. É a mesma armadilha do C6 da 006b. Por causa disto, a tabela "Por distrito" deixa ~600 px entre o nome e o número.
- **Copy:**
  - "ProMediacao" na app;
  - "mais de 20" no sino do fusível;
  - "0" ao lado de uma secção vazia;
  - números e datas partidos a meio da linha no telemóvel.
- **Goldens:** só há 20 para 91 renders, e estados importantes nunca foram vistos na app: o escritório suspenso, o sino, a escala de texto 1.3 e o tablet.

## Alinhado nos documentos (feito nesta tarefa)

- **`03-design-006c.md`** (as mudanças estão marcadas **(polimento)**):
  - **"Reativar":** três parágrafos, como o "Suspender". O segundo é "As ofertas que ainda não tinham sido escolhidas voltam a estar disponíveis nos pedidos que ainda aceitam escolhas."
  - **"Bloquear" pela ficha:** passa a usar a frase da app, que só vale para os pedidos publicados a partir de agora e não promete nada sobre as ofertas já dadas. Ficou também uma nota sobre o R3 no texto de "Desbloquear".
  - **Escritório suspenso:**
    - "Fale com a equipa do ProDossier.";
    - mais a oração "se a receção for reativada, voltam nos pedidos que ainda aceitam escolhas".
  - **Fusível:** a fixture passa de 23 para 20 (R5).
  - **Sino:** a tabela passa a ter a coluna "Corpo", com os corpos que o servidor grava e a app já mostra, porque são melhores do que o gate, que não os tinha. A frase do fusível passa a "20 na última hora".
  - **Contrato:** o item 4 fica resolvido. As decisões do gate ficam marcadas como aprovadas.
- **`DESIGN.md`** (D9):
  - `StatCountStrip` em "Componentes partilhados", com o desenho, o layout pelo espaço, os estados, a acessibilidade e as notas em `larguraLeitura`;
  - os carimbos inativos "Suspenso" e "Já não disponível";
  - em "Regras", "Números alinhados à direita em colunas só numéricas", que inclui o limite de `larguraLeitura` para tabelas de nome + números, e "Frases do sino".
- **Renders** (riscos 4 e 6 do handoff do gate). Regenerei só os PNG que mudaram de copy: 28 e o `fluxo-006c`. A lista está em `03-design-006c.md`, secção "Renders":
  - a marca passa a ProDossier;
  - o colofão do sino da cliente passa a Joana Rebelo Antunes, através de `P6.colofaoJoana()`. O `colofao.js` partilhado da 002 não foi mexido;
  - o "Reativar" e o "Bloquear" levam a copy nova;
  - o fusível passa a 20;
  - o sino mostra os corpos.

## Para o dono do ficheiro (não corrigido aqui)

| # | Sev. | Ecrã (golden) | O que está | Correção proposta | Ficheiro | Dono |
| --- | --- | --- | --- | --- | --- | --- |
| P1 | Média | Números do escritório (`numeros-completo-desktop`) | As duas notas por baixo da faixa ("Contam todas as ofertas…", "Confirmar acima do máximo…") ocupam os 1040 da moldura. O `ConstrainedBox(maxWidth: larguraLeitura)` está numa coluna `stretch`, que lhe passa uma largura fixa e anula o máximo. A 2.ª nota fica com ~870 px numa linha, quando a regra é `larguraLeitura` 640 | Envolver em `Align(alignment: AlignmentDirectional.centerStart)`, como no C6 da 006b. Rever os outros `ConstrainedBox(maxWidth: …)` dos ficheiros da 006c dentro de colunas `stretch` | `lib/features/mediator/presentation/office_stats_group.dart` (`_notes`) | flutter-dev |
| P2 | Média | Admin, Mercado e Limites (`admin-pp-completo-desktop`) | As listas de definição ("Registos de clientes 52" … "Cancelados pelo cliente 6" e "Publicações / Registos / Consultas / Tarefa agendada") ocupam 1040. O render tem-nas em 640. A causa é a mesma do P1 | `Align` à volta do `ConstrainedBox(larguraLeitura)` | `lib/features/admin/presentation/admin_public_page.dart` (`_definitions` e a lista dos limites) | flutter-dev |
| P3 | Média | Admin, Por distrito (`admin-pp-completo-desktop`) | A tabela estica até 1040. "Porto" fica à esquerda e "14 · 25 · 6" encostados à direita, com ~600 px de papel entre o nome e o número: lê-se mal a linha | A tabela fica em `larguraLeitura` 640, com o nome do distrito na coluna flexível e 3 × `colunaNatureza` 120 à direita, como no render. É a regra nova "Números alinhados à direita" do `DESIGN.md` | `admin_public_page.dart` (`_byDistrict`) | flutter-dev |
| P4 | Baixa | Admin, listas de definição | Os rótulos ("Registos de clientes", "Confirmadas dentro do intervalo", "Publicações", …) estão em `rotulo` (600). Pela regra "Listas de definição", o rótulo que é nome de campo vai em `corpoPequeno` `tintaMedia` na `colunaData`, e o render faz isso. Em `rotulo` competem com os valores | `corpoPequeno` `tintaMedia` | `admin_public_page.dart` (`_Def`, linha ~868, e a linha dos limites) | flutter-dev |
| P5 | Baixa | Números, escritório que nunca deu ofertas (`numeros-nunca-*`) | "As minhas ofertas" leva um "0" ao lado do título, o que viola a regra "Secção vazia: sem contagem 0". No render não há contagem | `count: null` quando `totalCount == 0` | `lib/features/mediator/presentation/my_offers_section.dart` (linha 69) | flutter-dev |
| P6 | Baixa | Período (`numeros-completo-*`, `admin-pp-*`) | "11 nov 2026 a 10 dez 2026": o ano aparece duas vezes | "11 nov a 10 dez 2026" quando os dois anos são iguais (render e copy do `03-design`). Com anos diferentes mantém-se o ano nos dois | `lib/features/mediator/presentation/stats_copy.dart` (`range`) e o equivalente do admin | flutter-dev |
| P7 | Baixa | Faixa, apoio | "de 18 dadas", "de 7 escolhidas" e "de 5 confirmadas" levam um espaço normal. O `03-design` pede um espaço que não quebra entre o número e a palavra (regra "Número e palavra não se separam") | U+00A0 em `ofGiven`, `ofChosen` e `ofConfirmed`, e em "4 acima do máximo" do admin (`aboveMax`) | `stats_copy.dart`, `lib/features/admin/presentation/admin_public_copy.dart` | flutter-dev |
| P8 | Baixa | Ficha bloqueada (`ficha-bloqueado-telemovel`) | A 390, a data parte-se a meio: "Bloqueado por este escritório a 9 dez" / "2026, 10:00" e "Bloqueou este cliente a 9 dez 2026," / "10:00." | U+00A0 dentro da data ("9 dez 2026,", e entre a vírgula e a hora), para a data descer inteira. Ver a decisão em aberto 2: pode passar a regra geral | `stats_copy.dart` (linhas 97 e 106) ou `AppDates` se a regra for geral | flutter-dev |
| P9 | Baixa | Admin, Escritórios aderentes | A linha de âmbito diz "2 tipos · 3 distritos". O `03-design` e o render dizem que tipos: "Automóvel e Multirriscos Habitação · 3 distritos". O admin sabe o que o escritório recebe sem abrir nada | Nomes dos tipos a partir de `type_codes` pelo catálogo que a app já tem, juntos com "e"; os distritos continuam a contagem | `admin_public_copy.dart` (`officeScope`), `lib/features/admin/presentation/admin_public_offices.dart` | flutter-dev |
| P10 | Baixa | Admin, Escritórios aderentes | "Porto · ASF 407 285 113" | "Porto · N.º ASF 407 285 113", com os espaços que não quebram (regra "Números de registo não se partem"; render) | `admin_public_copy.dart` (`officeMeta`) | flutter-dev |
| P11 | Média | Escritório suspenso, visto pelo mediador (sem golden, ver P18), e o erro `office_suspended` ao ligar | "Fale com a ProMediacao.": a marca na app é ProDossier | "Fale com a equipa do ProDossier." No aviso, depois de "…deixaram de estar disponíveis", acrescentar "; se a receção for reativada, voltam nos pedidos que ainda aceitam escolhas." (frase completa no `03-design-006c.md`, ecrã 19) | `stats_copy.dart` (`suspendedBody`), `lib/features/mediator/presentation/public_requests_copy.dart` (linha 98) | flutter-dev |
| P12 | Baixa | Reativar (`admin-pp-reativar-*`) | O sentido está certo, mas a frase é longa e tem uma oração intercalada: "As ofertas que ainda não tinham sido escolhidas, e cujo pedido ainda recebe escolhas, voltam a estar disponíveis. Fica registado quem reativou e quando." | Dois parágrafos, como no "Suspender": "As ofertas que ainda não tinham sido escolhidas voltam a estar disponíveis nos pedidos que ainda aceitam escolhas." / "Fica registado quem reativou e quando." (render regenerado) | `admin_public_copy.dart` (`reactivateBody2`) | flutter-dev |
| P13 | Baixa | Sino do admin (fusível) | "Publicações paradas pelo limite global: mais de 20 na última hora" é falso: o fusível aceita a 20.ª e recusa a 21.ª, por isso a contagem nunca passa de 20 (QA R5). A frase vem do servidor | "…: 20 na última hora" e "Registos parados pelo limite global: 60 na última hora". Só afeta os avisos novos; os gravados ficam. Também se pode deixar para quando se mexer no painel (R5) | `supabase/migrations/` (migração nova com `create or replace` da função do trigger que chama `pr_alert_admins('global_*')`) | supabase-dev |
| P14 | Baixa | Admin no telemóvel (`admin-pp-completo-telemovel`) | Os filtros Tipo e Distrito estão empilhados, cada um a toda a largura; o `03-design` pede-os lado a lado. Na lista 2 × 2 dos escritórios, "Acima do máx." e "Mediana" estão abreviados, quando há espaço para "Acima do máximo" e "Tempo mediano" (render) | Lado a lado em `ButtonPair`/`Row` com `Expanded` quando cada um tem pelo menos 160 de largura; rótulos completos no 2 × 2. As abreviaturas ficam só no cabeçalho da tabela larga | `admin_public_page.dart`, `admin_public_offices.dart` | flutter-dev |
| P15 | Baixa | Admin, mercado vazio (`admin-pp-vazio-*`) | "Confirmações 0" vem com o apoio "0 acima do máximo" | Sem apoio quando não há confirmações (render) | `admin_public_page.dart` (células da faixa) | flutter-dev |
| P16 | Baixa | Admin, filtros do mercado (`admin-pp-*-desktop`) | Tipo e Distrito têm ~404 de largura e o Período 248, na mesma página | Os três em `colunaData` 248, como pede o `03-design` | `admin_public_page.dart` | flutter-dev |
| P17 | Baixa | Faixa empilhada (`numeros-completo-telemovel`) | O rótulo e o apoio começam no topo da caixa do número. O `03-design` e o render alinham-nos pela base do número, e a linha lê-se "18 · Ofertas dadas" | `CrossAxisAlignment.end` (ou baseline) na linha empilhada | `lib/core/widgets/stat_count_strip.dart` (`_cell`, `row: true`) | flutter-dev |
| P18 | Média | Cobertura dos goldens | Há 20 goldens para 91 renders. **Nunca vistos na app:** <ul><li>o escritório suspenso (o aviso, "Já não disponível" em As minhas ofertas e "Suspenso" na linha da conta);</li><li>poucos dados;</li><li>números a carregar, com erro e offline;</li><li>o sino nos três perfis, com os corpos;</li><li>a entrada "Pedidos públicos" na Plataforma;</li><li>sem permissão;</li><li>o tablet da faixa (4 + 1);</li><li>a escala 1.3.</li></ul> | Acrescentar ao `review_006c_test.dart`: <ul><li>`numeros-suspenso-*` e `numeros-poucos-*` (telemóvel, tablet, desktop);</li><li>`numeros-a-carregar-telemovel`, `numeros-erro-desktop` e `numeros-offline-telemovel`;</li><li>`sino-{mediador,cliente,admin}-*`;</li><li>`admin-plataforma-desktop` e `admin-sem-permissao-desktop`;</li><li>`numeros-completo-telemovel-1.3` e `ficha-bloquear-telemovel-1.3`.</li></ul>Depois volta ao designer, que os lê | `test/design_review/006c/review_006c_test.dart` | flutter-dev |

Ordem sugerida: P11 e P1 a P3 primeiro, porque são os que mais se veem; os de copy (P5 a P10, P12, P15) cabem numa passagem só. O P18 pode ir no fim, com a correção do BUG-1 a BUG-3, para só regenerar os goldens uma vez.

## Desvios aceites (o golden fica como está)

- **Botões das confirmações em largo** (`ficha-bloquear-desktop`, `admin-pp-suspender-desktop`): no golden, "Cancelar" e "Bloquear"/"Suspender" ficam à direita com a largura própria; no render, ocupam metade cada um. É o `ConfirmSheet` partilhado (`Wrap` à direita) e é assim em todas as confirmações da app desde a 002. Mudar só aqui criava duas formas; fica.
- **Ações dos avisos sem `arrow_forward`** ("Ver limites", "Ver o escritório"): o `InlineNotice` partilhado não tem ícone na ação. Também é assim em toda a app; fica.
- **Contagem de "Ofertas" em "Ofertas · 1"** em vez de "Ofertas 5" em `registo`: é o `GroupHeader` da 006b; fica.

## Diferenças que são só das fixtures dos testes (não são da app)

- **Mediador:** os números (18/7/5/1 em vez de 12/3/2/1), uma oferta na lista em vez de cinco, e a ficha sem pedidos ("Sem pedidos" + "Novo pedido" no corpo, e não na cabeça).
- **Admin:** "Ainda sem corridas" na tarefa agendada, "1 tipo · 1 distrito" e as datas de "Desde".
- **Datas:** a data do bloqueio é "9 dez 2026, 10:00" e o intervalo dos 30 dias começa a 10 nov.

## Teste de cara de IA

0 sinais:
- não há `Card`, `AppBar`, FAB nem `ListTile` por defeito;
- os números não têm cor;
- não há gráficos nem ícones decorativos;
- só há uma ação cheia por ecrã ("Novo pedido" na ficha; nenhuma no admin e nos números);
- "Suspender" e "Bloquear" são ações de linha com confirmação.

## Revisão dos goldens do P18

> 15/12/2026. Lidos os 20 goldens novos do P18 em `test/design_review/006c/goldens/` e comparados com os renders de `renders/006c/`, com `03-design-006c.md` e com `DESIGN.md`. Não regenerei goldens e não mexi em código.
>
> **Bate certo com o render:**
> - o aviso de suspenso no telemóvel e o carimbo "Já não disponível" com "Desde a suspensão, a 10 dez 2026";
> - a faixa empilhada, com o rótulo pela base do número (o P17 está resolvido) e as notas em 640 (o P1 também);
> - o erro no sítio da faixa, com a lista a carregar à parte;
> - o sino do cliente e o do admin no desktop, já com "20 na última hora";
> - a confirmação "Bloquear" a 1.3, que cabe sem cortes e com "Cancelar" primeiro;
> - o "Pedidos públicos" na Plataforma.
>
> **Teste de cara de IA:** 0 sinais.

| # | Sev. | Ecrã (golden) | O que está | Correção proposta | Ficheiro | Dono |
| --- | --- | --- | --- | --- | --- | --- |
| P19 | Alta | Faixa no tablet (`numeros-completo-tablet`, `numeros-suspenso-tablet`, `numeros-poucos-tablet`) | A 768 a faixa põe as 5 células numa linha, porque 704 / 5 = 140 ≥ `minColumn` 128. Cada coluna fica com ~104 de texto, e as palavras partem-se a meio: "de 7 escolhi / das", "de 5 confirm / adas". Também quebram "Acima do / máximo" e "Tempo / mediano", e o apoio do tempo mediano fica em 4 linhas. O `03-design` e o render pedem, no médio, 4 colunas e a 5.ª numa linha por baixo | Decidir o número de colunas pelo breakpoint: largo, todas; médio com 5 células, 4 + 1; compacto, empilhada. A regra dos 128 × escala fica só como salvaguarda para a 1.3. Nenhuma palavra pode partir-se a meio | `lib/core/widgets/stat_count_strip.dart` (`build`, escolha de `perRow`) | flutter-dev (feito 15/12) |
| P20 | Média | Sino do mediador no telemóvel (`sino-mediador-telemovel`) | O golden não mostra o sino, só blocos vermelhos com sublinhado amarelo. Em compacto o sino navega para `AppRoutes.mediatorNotifications`, e o `pumpPage` regista essa rota com um `Text('NOTIFICAÇÕES')` sem `Material` à volta. É um problema do teste e não da app, mas o sino do mediador no telemóvel continua por ver | No teste, abrir o `MediatorNotificationsPage` real: usar um harness que registe a página verdadeira, ou montar a página diretamente com `_mediatorBell()` | `test/design_review/006c/review_006c_test.dart` (e, se for preciso, `test/features/mediator/request_test_helpers.dart`) | flutter-dev (feito 15/12) |
| P21 | Média | A carregar (`numeros-a-carregar-telemovel`) | O golden mostra o topo da página: a lista de pedidos públicos e os filtros. A faixa com os blocos `esqueleto` e os rótulos fica abaixo da dobra e não aparece, por isso o estado continua por ver | Antes do `shoot`, `ensureVisible` em "Números do escritório" (ou `growToFullPage` com `settle: false`) | `review_006c_test.dart` | flutter-dev (feito 15/12) |
| P22 | Média | Suspenso no desktop (`numeros-suspenso-desktop`, `-tablet`) | O `InlineNotice` "A receção de pedidos públicos está suspensa." ocupa os 1040 da moldura e fica com linhas de ~150 caracteres. No render tem `larguraLeitura` 640, como os outros avisos da 006c | `Align(alignment: AlignmentDirectional.centerStart)` + `ConstrainedBox(maxWidth: AppSize.larguraLeitura)` à volta do aviso, a mesma correção do P1 | `lib/features/mediator/presentation/public_requests_list_page.dart` (bloco `if (suspended)`) | flutter-dev (feito 15/12) |
| P23 | Média | Poucos dados (`numeros-poucos-*`) | Com 1 escolhida, a faixa diz "de 1 escolhidas": falha a concordância no estado onde mais aparecem uns. Pode acontecer o mesmo com "de 1 dadas" e "de 1 confirmadas" | Singular quando n = 1: "de 1 dada", "de 1 escolhida", "de 1 confirmada" (o render dos poucos dados diz "de 1 escolhida"). Aproveitar para pôr o U+00A0 do P7 | `lib/features/mediator/presentation/stats_copy.dart` (`ofGiven`, `ofChosen`, `ofConfirmed`) | flutter-dev (feito 15/12) |
| P24 | Média | Sino no desktop (`sino-mediador-desktop`) | O corpo da suspensão corta com reticências a 2 linhas: "As escolhas em curso seguem: pode confi…". Fica escondida a parte que diz ao mediador o que ainda pode fazer | Tirar o `maxLines: 2` do corpo, que tem no máximo ~3 linhas a 360. Se preferirem manter o limite, passar a 3 | `lib/features/notifications/presentation/notifications_body.dart` (linha ~217) | flutter-dev (feito 15/12) |
| P25 | Baixa | Poucos dados (`numeros-poucos-*`) | A nota "São só 3 ofertas…" substitui "Contam todas as ofertas do período…", que deixa de aparecer. O render mantém as três notas, e a dos pedidos apagados continua a ser precisa quando a faixa diz 3 e a lista mostra 1 | Pôr "São só N ofertas…" antes das outras duas, sem tirar nenhuma | `lib/features/mediator/presentation/office_stats_group.dart` (`_notes`) | flutter-dev (feito 15/12) |
| P26 | Baixa | Suspenso (`numeros-suspenso-*`) | A linha de âmbito ("Automóvel · Braga") desaparece com a suspensão. O `03-design` só tira "Alterar tipos e distritos", e o render mantém o âmbito: é para esses tipos e distritos que a receção volta se for reativada | Mostrar o âmbito também quando `suspended`; só o `TextAction` "Alterar tipos e distritos" fica escondido | `public_requests_list_page.dart` (condição `!suspended` da linha de âmbito) | flutter-dev (feito 15/12) |
| P27 | Baixa | Faixa a 1.3 (`numeros-completo-telemovel-1.3`) | Na linha "18 min" o número e a unidade passam a caixa mínima de 104 (`s72` + `s32`), e o rótulo "Tempo mediano" começa ~14 px mais à direita do que os outros quatro. A coluna dos rótulos deixa de estar alinhada | Multiplicar a largura mínima da caixa do número pela escala de texto, ou dar a todas as linhas a largura da caixa mais larga | `stat_count_strip.dart` (`_cell`, `row: true`) | flutter-dev (feito 15/12) |
| P28 | Baixa | Offline (`numeros-offline-telemovel`) | A barra diz "Está a ver a lista carregada às …; pode não estar atualizada.", e o `03-design` pede "Está a ver os números e as ofertas carregados às …; podem não estar atualizados." O "Números de …" com `cloud_off` aparece por baixo do título do grupo, e não à direita dele, como no render | Na página Pedidos públicos, com o grupo de números visível, usar a frase do `03-design`. Pôr o carimbo na linha do título do grupo, alinhado à direita, e deixá-lo descer só em compacto se não couber | `lib/features/mediator/presentation/public_requests_copy.dart` (linha ~168), `office_stats_group.dart` | flutter-dev (feito 15/12) |
| P29 | Baixa | Sino do admin no telemóvel (`sino-admin-telemovel`) | O painel abre a toda a largura, por cima do separador, sem "← Plataforma", "Sair" nem o sino ativo. O mediador e o cliente abrem um ecrã próprio com o separador, e é isso que o render mostra | Em compacto, abrir um ecrã de notificações do admin como no mediador e no cliente (rota nova). Se ficar para depois, registar como desvio aceite: o admin usa-se sobretudo no desktop | `lib/features/admin/presentation/admin_frame.dart` (`_bell`), rota no router | flutter-dev (feito 15/12 (rota `/admin/notificacoes`, `AdminNotificationsPage`)) |
| P30 | Baixa | Plataforma (`admin-plataforma-desktop`) | A entrada "Pedidos públicos" tem o título e o apoio em duas linhas. No render (a linha `entrada-pp` da 006a) estão na mesma linha: "**Pedidos públicos**  4 escritórios aderentes · 38 publicações…" | Em médio e largo, título e apoio numa `Wrap` com `s16` entre eles. Em compacto ficam empilhados, como agora | `lib/features/admin/presentation/admin_home_page.dart` (`_publicEntry`) | flutter-dev (feito 15/12) |
| P31 | Baixa | Sem permissão (`admin-sem-permissao-desktop`) | O golden mostra um admin com `forbidden`, e não o caso do `03-design`: um mediador ou um cliente no endereço do admin, com o separador do próprio perfil e "Ver os seus clientes". Além disso, o voltar "Plataforma" e o botão "Plataforma" levam ao mesmo sítio, um por cima do outro | No teste, acrescentar o caso do mediador no endereço do admin. Na página, quando há voltar, o botão passa a "Voltar à Plataforma" ou sai | `review_006c_test.dart`; `lib/features/admin/presentation/admin_public_page.dart` (estado sem permissão) | flutter-dev (feito 15/12 (caso do mediador no teste; voltar da moldura sai quando há botão)) |
| P32 | Baixa | Sino, fixtures (`sino-*`) | As fixtures não trazem as frases novas que mais importam: "Último dia para escolher uma oferta: Automóvel", "Escolha uma oferta até 19 dez 2026: Automóvel", "Pedido por confirmar até 10 dez 2026: Automóvel, Braga" e "Ribeira Seguros atingiu o limite de consultas (300 por hora)" | Acrescentá-las a `_clientBell`, `_mediatorBell` e `_adminBell` | `review_006c_test.dart` | flutter-dev (feito 15/12) |

**Desvio aceite (o golden fica):** no erro dos números, "Tentar de novo" é a ação de texto do `InlineNotice` partilhado e não um `SecondaryButton` com `refresh`, como no render. Vale a mesma razão do `arrow_forward` nos avisos: é assim em toda a app. O intervalo de datas falta ao lado do Período no erro porque vem do servidor, e aceita-se.

**Só das fixtures:** o 10 nov (em vez de 11 nov), o 18/7/5/1, uma oferta na lista, o "—" no tempo mediano dos poucos dados (a fixture não tem `medianOfferSeconds`) e a hora real (22:22) na barra offline. Esta última convém fixar no teste.

Ordem sugerida:
1. P19 (componente partilhado, afeta o tablet inteiro).
2. P22, P23 e P24.
3. Os de copy e layout baixos numa passagem.
4. P20, P21, P31 e P32 no teste.

No fim, regenerar só os `numeros-*-tablet`, `numeros-suspenso-*`, `numeros-poucos-*`, `numeros-a-carregar-telemovel`, `sino-*` e `admin-sem-permissao-desktop`, e voltar ao designer.

**Releitura de 15/12, depois das correções:** P19 a P32 estão confirmados nos goldens, exceto o P30, que só se viu no fundo de `sino-admin-desktop`, porque `admin-plataforma-desktop` não foi regenerado. Ficam três achados baixos novos (P33 a P35) e nenhum impede que os goldens sirvam de referência.

| # | Sev. | Ecrã (golden) | O que está | Correção proposta | Ficheiro | Dono |
| --- | --- | --- | --- | --- | --- | --- |
| P33 | Baixa | Faixa no tablet (`numeros-completo-tablet`, `numeros-poucos-tablet`) | O 4 + 1 está certo, mas a 5.ª célula, sozinha numa linha de 704, continua com o desenho de coluna: o número em cima e o rótulo e o apoio por baixo, numa coluna de ~176. Por isso "do resumo aberto à / oferta enviada" e "sem dados / suficientes" partem-se sem necessidade. No render, essa célula usa o desenho de linha: o número à esquerda e o rótulo e o apoio ao lado, pela base | Em `_columns`, quando uma linha tem uma só célula, desenhá-la com `_cell(row: true)`, como na faixa empilhada | `lib/core/widgets/stat_count_strip.dart` (`_columns`) | flutter-dev (feito 15/12) |
| P34 | Baixa | Sino do admin no telemóvel (`sino-admin-telemovel`) | O ecrã novo mostra só "Notificações", sem o "2 por ler" que o sino conta. O ecrã do mediador e o do cliente, e o render, mostram-no ao lado do título | O mesmo cabeçalho de `NotificationsBody` / `NotificationsPage` (`NotificationsCopy.unreadCount`) | `lib/features/notifications/presentation/admin_notifications_page.dart` | flutter-dev (feito 15/12) |
| P35 | Baixa | Sem permissão, mediador (`admin-sem-permissao-mediador-desktop`) | O separador "Ribeira Seguros" e "Ana Martins" estão certos, mas falta "Notificações" com o contador: o render tem-no, e é o que o mediador vê em todas as outras páginas | Na moldura do perfil que não é admin, mostrar o `NotificationBell` do perfil, como no `MediatorFrame` | `lib/features/admin/presentation/admin_frame.dart` (ramo para quem não é admin) | flutter-dev (feito 15/12) |

**Veredicto:** os goldens do P18 ficam aprovados como referência. P33 a P35 entram na próxima passagem do flutter-dev, sem bloquear. Depois dela, regenerar `numeros-*-tablet`, `sino-admin-telemovel`, `admin-sem-permissao-mediador-desktop` e `admin-plataforma-desktop` (que confirma o P30).
