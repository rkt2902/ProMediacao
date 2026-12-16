# DESIGN.md: direção de arte

> Fonte de verdade do agente designer. Os tokens e componentes vivem no design system; aqui fica a intenção, as regras e o que já foi rejeitado.
> Estado: **aprovada no gate 2 da feature 001** (2026-11-26), incluindo as fontes. Acrescentos do polimento da 005a (2026-12-04): vocabulário "Pedir"/"Pedido feito" contra "Enviar ao escritório", etiquetas de origem "Pedido por si"/"Pedido pelo cliente" (D4 do gate 2 da 005a), rótulos de botão que cabem a 320 e a 1.3, número e palavra não separáveis. Acrescentos do polimento da 006a (2026-12-05, D4 do gate 2 da 006a): "Dados que saem do cliente" ("Quem vê / Fica consigo", o mesmo objeto dos dois lados, vocabulário "Oferta", exceção do Turnstile, listas de definição) e os componentes `PublicSummarySheet`, `ChoiceField` e `CheckRow` em rádio. Acrescentos do polimento da 006b (2026-12-07): `OfferSheet`, verde também para "Escolhida" (decisão 4 do gate 2 da 006b), números de registo sem quebra, par igual de uma decisão, sufixo de unidade nos campos. Acrescentos do polimento da 007a (2026-12-08, decisão 7 do gate 2 da 007a): "Confirmação escrita" e "Estado que bloqueia a conta". Acrescentos do polimento da 006c (2026-12-10, D9 do gate 2 da 006c2): `StatCountStrip`, carimbos inativos "Suspenso" e "Já não disponível", números à direita em colunas numéricas e frases do sino. Revista no mesmo dia para a decisão **web-first e responsiva** (`docs/decisions.md`). Acrescentos do gate 2 da feature 002 (2026-11-27): tokens de etapas, natureza dos itens, mensagem e notificações, carimbo "Acesso retirado" e os componentes de pedido (marcados "(proposto, 002)"). Os tokens existem em `lib/core/design/`; os marcados "(proposto)" ainda não, e o flutter-dev cria-os. Nenhum ecrã usa valores soltos: se faltar um token, propõe-se aqui primeiro.

## Personalidade

- Três adjetivos: **arrumada, franca, calma.**
  - Arrumada: parece um dossiê bem organizado por alguém cuidadoso. Tudo tem um lugar, uma data e um estado.
  - Franca: diz o que acontece aos dados em frases curtas, sem letra miudinha. O "não" tem o mesmo peso que o "sim".
  - Calma: pouca cor, pouco movimento, nada a pedir atenção sem motivo. A urgência é rara e por isso nota-se.
- O que a app NÃO é:
  - Não é uma seguradora nem um banco: nada de azul institucional, escudos, cadeados, pessoas sorridentes de banco de imagens, gráficos financeiros.
  - Não é uma app de produtividade genérica: nada de grelhas de cartões iguais, gradientes, glassmorphism, ícones em círculos coloridos.
  - Não é marketing: nenhum ecrã de trabalho abre com hero centrado, slogan e botão.

## Para quem

Todos entram pelo navegador, sem instalar nada. Clientes e mediadores usam telemóvel, tablet e desktop e cada ecrã deles é desenhado nos três tamanhos com a mesma qualidade (ver "Responsividade (web)").

- **Mediadores** (horas seguidas, muitos clientes; sobretudo desktop no escritório, mas também tablet e telemóvel na rua): densidade média, tabelas legíveis no desktop e no tablet, lista empilhada no telemóvel, ações onde o olho já está, teclado a funcionar (Tab, Enter, Esc).
- **Clientes** particulares e empresas (muitas vezes telemóvel, abrindo o link do email; alguns com pouca destreza digital ou mais velhos): texto base 17, alvos de toque de 48 no mínimo e 56 nas ações principais em todos os tamanhos, uma decisão por ecrã, nenhuma informação só por cor ou só por movimento, sem gestos escondidos (nada de swipe para retirar).
- **Admin** (o Henrique): desktop-first, mas utilizável em tablet e telemóvel (empilha, não esconde). Poucos números, nenhum dado pessoal no ecrã.
- Tratamento: **formal na 3.ª pessoa** ("Pode retirar quando quiser"), nunca "tu". É o registo esperado em seguros em Portugal e o mais seguro para clientes mais velhos.

## Assinatura visual

O que torna a app reconhecível num screenshot sem logótipo:

1. **Papel e tinta.** Fundo cor de papel (`papel`), texto quase preto (`tinta`), e a ação principal é um botão cheio a tinta. Não há "cor de marca" a pintar botões: a autoridade vem do contraste, não do azul.
2. **O separador de pasta.** O contexto do ecrã (o escritório, "Os meus dados" no cliente, ou "Acesso" antes de haver sessão) aparece num separador cor de cartolina (`cartolina`) colado ao topo da área de conteúdo, com cantos superiores arredondados (`AppRadius.separador`) e o resto reto. Por baixo, uma régua `regua` corre a largura da moldura (1040 em largo), mesmo quando a coluna é mais estreita: é a borda da pasta. O separador é a primeira linha do ecrã: não há cabeçalho nem marca por cima nos ecrãs com sessão; "Sair" (e o nome, onde couber) fica na mesma linha, encostado à direita da moldura e centrado com o separador. Sem sessão, o separador diz "Acesso". É a única forma "decorativa" da app e é sempre informativa: diz em nome de quem se está a ver. A marca não vive aqui: vive no colofão (ponto 7).
3. **Serifa nos títulos e nos números, sans legível no resto.** Títulos, nomes de escritórios e contagens em Source Serif 4; interface e corpo em Atkinson Hyperlegible Next; datas, versões e registos em Atkinson Hyperlegible Mono.
4. **O carimbo.** Estados de partilha (Ativo, Pendente, Recusado, Retirado, e "Acesso retirado" nos pedidos do cliente) são etiquetas retangulares de canto quase reto (`AppRadius.carimbo`), com ícone + palavra, contorno de 1.5 na cor do estado e fundo `folha`. Parecem carimbos num processo, não "pills" de app. As etapas de um pedido não são carimbos: são texto ("Etapa 1 de 4: Pedido criado") reforçado pelo trilho ou pela faixa de etapas.
5. **Réguas em vez de cartões.** Listas separadas por linhas finas (`regua`), sem sombras. Só há superfície elevada (`folha`) em formulários, folhas laterais e diálogos.
6. **A voz.** Frases curtas, verbos concretos, datas sempre por extenso curto ("26 nov 2026, 14:32"). Cada ação sensível diz o que acontece a seguir.
7. **O colofão** (escolhido pelo Henrique a 2026-11-26). A página acaba como a última folha de um livro: uma régua `regua` à largura da moldura e, por baixo, o wordmark "*Pro*Dossier", uma linha que diz de quem é o que se está a ver e, onde houver, uma data de registo. É o único sítio onde a marca aparece na app (também no fim dos emails). Nunca é cabeçalho, nunca é fixo, nunca compete com o conteúdo: está depois dele.

## Design system

Caminhos onde os tokens e widgets vão viver (o flutter-dev cria-os na feature 001):

- Tokens: `lib/core/design/tokens.dart` (classes `AppColors`, `AppSpace`, `AppRadius`, `AppStroke`, `AppSize`, `AppBreakpoints`)
- Tipografia: `lib/core/design/typography.dart` (`AppType`, com os estilos abaixo)
- Motion spec: `lib/core/design/motion.dart` (`AppMotion`); a especificação está na secção "Motion" deste ficheiro
- Tema: `lib/core/design/app_theme.dart` (`ThemeData` construído só a partir dos tokens; Material 3 como motor, nunca como aspeto)
- Widgets partilhados: `lib/core/widgets/` (lista em "Componentes partilhados")
- Fontes: `assets/fonts/` (ficheiros .ttf incluídos no projeto, licença OFL; **sem** o pacote `google_fonts`, para funcionar offline e nos golden tests)

### Cores (só tema claro na fase 1)

| Token | Hex | Uso | Contraste |
| --- | --- | --- | --- |
| `papel` | #F6F3EC | Fundo de todos os ecrãs | n/a |
| `folha` | #FDFCF9 | Superfícies: formulários, folhas laterais, diálogos, fundo dos carimbos | n/a |
| `cartolina` | #EADBB2 | Separador de pasta e (proposto, 003) a barra de 4 das mensagens do escritório: é a cor de quem fala. Só texto `tinta` ou `tintaMedia` por cima | tinta 12.1, tintaMedia 6.5 |
| `realce` | #F3E6C4 | Fundo de linha acabada de criar/alterar (desvanece) e de aviso informativo. Na 004a (gate 2): também **valor lido pela app e ainda não conferido** (campo da ficha, valor da revisão final, capital e franquia de uma cobertura lida); desvanece em `AppMotion.realce` ao confirmar. Nunca para estados vazios nem decoração | tinta 13.5 |
| `tinta` | #1B1E24 | Texto principal, botão principal cheio, faixa de offline | 15.1 sobre papel |
| `tintaMedia` | #454A55 | Texto secundário (emails, explicações) | 8.0 sobre papel |
| `tintaTenue` | #62666F | Metadados (datas, versões, contagens pequenas). Nunca sobre `cartolina` | 5.2 sobre papel |
| `regua` | #D8D1C1 | Divisores de lista e de secção | decorativo |
| `reguaForte` | #8E8778 | Contorno de campos e de botões secundários | 3.2 (não texto, mínimo 3) |
| `foco` | #8F6200 | Anel de foco de teclado (2 de espessura, 2 de afastamento) | 4.8 |
| `estadoAtivo` | #2E6A4E | Carimbo "Ativo"; na 006b também o carimbo "Escolhida" do mediador (a oferta escolhida é uma concessão ativa) | 6.2 sobre folha |
| `estadoPendente` | #7F5600 | Carimbo "Pendente", avisos. Na 004a (gate 2): conflito entre documentos e dúvida na verificação ("Enviado com aviso"), só em ícone e contorno, sempre com palavra | 6.3 sobre folha |
| `estadoInativo` | = `tintaTenue` | Carimbos "Recusado" e "Retirado" | 5.6 sobre folha |
| `erro` | #A3311C | Erros de campo, ação destrutiva ("Retirar acesso") | 6.3 sobre papel |
| `sobreTinta` | = `papel` | Texto sobre botão cheio e faixa offline | 15.1 |
| `esqueleto` | #ECE7DB | Blocos de skeleton | n/a |
| `sombra` | #1B1E24 a 12% (0x1F1B1E24) | Cor da sombra `AppShadow.superficie` | n/a |
| `veu` | #1B1E24 a 40% (0x661B1E24) | Véu atrás de diálogos, folhas inferiores e folhas laterais (`scrim`); na 004a também por cima da página de um documento, à volta da caixa do campo | n/a |
| `nenhuma` | transparente (0x00000000) | Ponto de partida/chegada ao animar um fundo (ex.: `realce` a desvanecer) e para anular tints, hover e highlight do Material. Nunca como "cor" visível | n/a |

Regra: verde só para "Ativo" (e "Escolhida", que é o mesmo estado visto do escritório). Ocre só para "Pendente" e avisos. Vermelho-lacre só para erro e retirar. Nenhuma outra cor entra sem passar por aqui. Exceção única: o widget do Cloudflare Turnstile no registo, com as cores dele (ver "Dados que saem do cliente").

### Tipografia

Famílias: **Source Serif 4** (títulos, nomes, números), **Atkinson Hyperlegible Next** (interface e corpo; desenhada para baixa visão, o que justifica acrescentar uma fonte), **Atkinson Hyperlegible Mono** (datas, versões, registos). Números tabulares em contagens e datas.

| Token | Família | Tamanho / altura de linha | Peso | Uso |
| --- | --- | --- | --- | --- |
| `numero` | Serif | 56 / 60 | 500 | Contagens do admin |
| `titulo` | Serif | 30 / 36 (compacto: 26 / 32) | 600 | Título do ecrã, nome do escritório no consentimento |
| `subtitulo` | Serif | 21 / 28 | 600 | Título de secção (com a régua `seccao`, ver "Hierarquia e separação"), título de diálogo e de folha lateral. Nunca nomes em linhas de lista (revisto na tarefa 7, 2026-11-30) |
| `corpoForte` | Sans | 17 / 26 | 600 | Nome em qualquer linha de lista (cliente, escritório, tipo de seguro, folha de pedido), frase-chave, 1.ª linha de um aviso |
| `corpo` | Sans | 17 / 26 | 400 | Texto corrido, campos |
| `corpoPequeno` | Sans | 15 / 22 | 400 | Emails, explicações secundárias |
| `rotulo` | Sans | 14 / 20 | 600, +0.2 de espaçamento | Rótulos de campo, cabeçalhos de coluna e de grupo, texto de botão secundário |
| `botao` | Sans | 17 / 24 | 600 | Texto de botões |
| `carimbo` | Sans | 13 / 16 | 700, +0.6, maiúsculas | Texto dentro dos carimbos de estado |
| `registo` | Mono | 13 / 18 | 400 | Datas, versão do texto, horas de envio. Cor `tintaTenue` por defeito (metadado); `tinta` nunca |
| `marca` | Serif | 19 / 24, -0.2 de espaçamento | "Pro" 400 itálico `tintaMedia` + "Dossier" 600 `tinta` | Só o wordmark "ProDossier" (colofão, emails). Lido como uma palavra pela leitura de ecrã |

Reticências: sempre o glifo "…" (U+2026), nunca três pontos; existe nas três famílias (Atkinson Hyperlegible Next 0,67 em, Source Serif 4 0,82 em, Mono 0,632 em), confirmado nos goldens da tarefa 9 ("A criar…" com spinner mede cerca de 136 no botão, com padding).

A escala de texto do sistema é respeitada até 1.3 sem cortar ações; acima disso o texto pode fazer scroll, os botões nunca saem do ecrã.

### Espaço, raios, traços e tamanhos

- `AppSpace`: `s4`=4, `s8`=8, `s12`=12, `s16`=16, `s24`=24, `s32`=32, `s48`=48, `s72`=72. Ritmo: 8 dentro de um componente, 16 a 24 entre elementos de um grupo, 32 da régua do separador ao título, 48 entre grupos. Topo da janela ao separador: `s16` em compacto, `s24` em médio/largo (não há linha de cabeçalho). `s72` é a distância do fim do conteúdo à régua do colofão em médio/largo (`s48` em compacto); não volta a ser usado como vazio acima de formulários (rejeitado).
- `AppRadius`: `carimbo`=3, `controlo`=6 (botões, campos), `superficie`=10 (folhas, diálogos), `separador`=10 só nos cantos superiores. Listas e linhas não têm raio.
- `AppStroke`: `fino`=1 (réguas), `controlo`=1.5 (campos, botão secundário, carimbos), `foco`=2, `focoAfastamento`=2 (distância entre o controlo e o anel de foco). Proposto, 002: `etapa`=4 (espessura do trilho de etapas e da barra de cada coluna da faixa de etapas). Proposto, 003: `seccao`=2 (régua de secção a `tinta`; ver "Hierarquia e separação").
- `AppSize`: `alvoMinimo`=48, `alvoPrincipal`=56 (ações principais do cliente em todos os tamanhos; de mediador e admin em compacto), `campo`=52, `larguraLeitura`=640 (texto de consentimento, listas de leitura do cliente, diálogo só de leitura), `larguraLista`=1040 (também largura máxima da moldura em largo), `folhaLateral`=440, `separadorAltura`=40, `icone`=24 (ícones de interface: resumo do consentimento, spinner), `iconePequeno`=18 (ícones dentro de carimbos, campos, avisos e botões), `dialogo`=480 (diálogo de confirmação em médio/largo).
- `AppSize` (proposto, para a feature 001): `larguraFormulario`=400 (coluna de Entrar, recuperar/definir/criar palavra-passe, link expirado; largura máxima do separador de pasta em médio/largo), `textoMinimo`=240 (largura mínima da zona de texto de uma linha antes de passar ao layout seguinte, mais empilhado), `linhaTabela`=72 (altura mínima de linha de tabela), `colunaEstado`=152 (revisto de 140: o carimbo "PENDENTE"/"RECUSADO" mede ~150 com a fonte real), `colunaData`=248 (também a coluna Estado + data da tabela em médio; revisto de 200 nos renders da tarefa 4b: "Recusado a 20 nov 2026, 09:12" em `registo` mede 238), `colunaAcao`=160.
- `AppSize` (004a): `recorte`=96 (altura do recorte do documento na revisão final e na margem da ficha; dois alvos de 48).
- `AppSize` (proposto, 008, por aprovar no gate 2): `campoCurto`=72 (largura dos campos Dia e Mês da data em três campos, `DateTriple`; o Ano usa `colunaNatureza` 120). Detalhe em `docs/features/008-meus-seguros/03-design.md`.
- `AppSize` (proposto, 002): `colunaEtapa`=200 (coluna Pedidos em Clientes e Etapa na ficha do cliente, largo), `segmentoEtapa`=16 (largura de cada um dos 4 segmentos do trilho), `colunaNatureza`=120 ("Documento" / "Dado" com ícone à esquerda de cada item de pedido), `campoMensagem`=128 (altura mínima do campo de mensagem, 4 linhas), `marcaNaoLida`=8 (quadrado a `tinta` das notificações por ler). O contador do sino não tem token próprio: altura e largura mínima `iconePequeno`, texto `AppType.carimbo`.
- `AppBreakpoints`: `compacto` < 640 (telemóvel), `medio` 640 a 1100 (tablet), `largo` > 1100 (desktop). 640 exato já é médio (a decisão diz "até 640"; 1 px sem efeito prático). Margens laterais: 16 / 32 / 48. Proposto: `alturaBaixa`=480 (altura da janela abaixo da qual as barras fixas encolhem: telemóvel deitado).
- Sombras: nenhuma, exceto diálogos, folhas inferiores e folhas laterais (`AppShadow.superficie`: deslocamento 0 8, desfoque 24, cor `sombra`). Cartões com elevação estão proibidos.

## Motion

Princípio: só se move o que mudou de estado, e o movimento mostra de onde vem e para onde vai. Nada de animações de entrada em ecrãs inteiros, nada decorativo. Com `MediaQuery.disableAnimations` (ou "reduzir movimento"), todas as durações passam a 0 e os desvanecimentos passam a corte seco; nenhuma informação se perde.

| Token | Valor | Uso |
| --- | --- | --- |
| `AppMotion.rapido` | 120 ms | Hover, pressão, foco, troca de texto num botão |
| `AppMotion.base` | 200 ms | Mudança de carimbo, aparecer/desaparecer de faixas e mensagens inline |
| `AppMotion.lento` | 320 ms | Folha lateral/inferior a entrar, linha a mudar de grupo |
| `AppMotion.realce` | 1600 ms | Desvanecer do fundo `realce` de uma linha acabada de alterar |
| `AppMotion.pulsar` | 1200 ms (ida e volta) | Opacidade do skeleton 1.0 a `pulsarMinimo`; nunca shimmer |
| `AppMotion.pulsarMinimo` | 0.55 | Opacidade mínima do skeleton |
| `AppMotion.toast` (proposto, 004a tarefa 9) | 6000 ms | Tempo visível do `StatusToast`; pausa com hover e foco (ver "Feedback e estados") |
| `AppMotion.escalaDialogo` | 0.98 | Escala inicial do diálogo de confirmação (0.98 a 1.0, em `base`) |
| `AppMotion.entrar` | `Curves.easeOutCubic` | Tudo o que aparece |
| `AppMotion.sair` | `Curves.easeInCubic` | Tudo o que sai |
| `AppMotion.mudar` | `Curves.easeInOutCubic` | Mudanças de estado e de posição |

Padrão de saída de listas: `ExitingList` (ver "Componentes partilhados"); par de entrada: `Entering`.

## Componentes partilhados

A criar em `lib/core/widgets/` na feature 001:

- `FolderTab` (separador de pasta com o contexto), `PageFrame` (papel + `s16`/`s24` de topo + linha do separador com a conta à direita + régua à largura da moldura + margens por breakpoint + largura máxima). `FolderTabs` (separadores escolhíveis) deixou de ser usado a 2026-11-26, quando Entrar passou a um só formulário para todos os perfis; não se usa separadores de pasta como controlo de navegação sem uma razão nova.
- Geometria da linha do separador (tarefa 9): a linha tem a altura do alvo de "Sair" (`alvoMinimo` 48), o separador (`separadorAltura` 40) começa a 4 do topo dela e a régua (`fino` 1) fica a 44. Os 3 que sobram por baixo da régua (48 − 4 − 40 − 1) contam para o espaço até ao título: o título fica a `s32` da régua, não a `s32` + 3. O `PageFrame` compensa isto (expõe o espaço já gasto, ou o conteúdo começa a `s32` − 3), em vez de cada ecrã somar `s32` por conta própria.
- `StatusStamp` (carimbo: ativo, pendente, recusado, retirado e, proposto na 002, `acessoRetirado` "ACESSO RETIRADO" com `Icons.undo` em `estadoInativo`; ícone + palavra, nunca só cor).
- Propostos na 002 (detalhe em `docs/features/002-novo-pedido/03-design.md`): `StageTrack` (trilho de 4 segmentos + palavra), `StageStrip` (faixa de 4 etapas com réguas, como as contagens do admin), `CheckRow` (lista de verificação com réguas e caixa própria de `icone` 24; nunca `CheckboxListTile` por defeito), `TagLabel` (etiqueta neutra: contorno `reguaForte` 1, `rotulo` `tintaMedia`, sem maiúsculas, para "Condições particulares" e "Origem"), `NotificationBell` (ícone + palavra + contador retangular a `tinta` ao lado, nunca `Badge` sobreposto; oculto a 0, "9+" acima de 9).
- Propostos na 003 (detalhe em `docs/features/003-responde-pedido/03-design.md`, sem tokens novos): `ItemProgress` (um segmento por item, `AppStroke.etapa` 4, sempre com "n de N" escrito), `ResponseItem` (estado com ícone 24 + palavra, resposta no sítio), `FileRow` (caixa `folha` de ficheiros; barra de bytes em vez de spinner), `UploadControls` (dois `SecondaryButton` iguais com câmara; zona de largar tracejada no desktop), `ArchiveSuggestion`. O tracejado (`reguaForte` 1) continua a ser exceção e só marca um lugar vazio onde algo vai aparecer: a folha do Novo pedido e a zona de largar ficheiros.
- `PrimaryButton` (cheio a tinta, spinner só aqui dentro), `SecondaryButton` (contorno `reguaForte` 1.5), `DestructiveButton` (cheio a `erro`), `TextAction` (sublinhado, para ações de linha).
- **Ícone no botão** (polimento da 004a, 2026-12-02): os três botões aceitam `icon` (`iconePequeno` 18, antes da palavra, `s8` entre os dois, cor do texto; com spinner, o spinner ocupa o lugar do ícone). No `PrimaryButton` o ícone só entra quando diz algo que a palavra não diz: `arrow_forward` quando o botão leva a outra página ("Rever os 10 campos lidos", "Abrir a ficha"), `done_all` numa confirmação em bloco ("Confirmar todos os lidos (7)"), `picture_as_pdf` / `table_chart` quando distingue o formato ("Exportar PDF" / "Exportar Excel"). Mudanças de estado ("Passar a em análise", "Marcar como enviado às seguradoras") não levam ícone. Desativado mantém o ícone (a cor muda com o texto).
- **Texto de botão nunca quebra** (polimento da 004a): uma linha só, em todos os tamanhos e a 1.3. Dois botões lado a lado ("Aceitar" / "Pedir de novo", "Exportar PDF" / "Exportar Excel", "Confirmar" / "Corrigir") ficam lado a lado só se as larguras próprias couberem (`ButtonPair`); senão empilham, **cada um à largura da coluna**, com `s8` entre eles. Numa margem ou barra em que o par é a ação principal (exportar), lado a lado ficam com larguras iguais e enchem a coluna (a decisão é por espaço, não por breakpoint, como as tabelas com `textoMinimo`). Padding horizontal `s24`; `s12` quando dois `SecondaryButton` partilham a linha em compacto.
- **O rótulo de um botão cabe a 320 e a 1.3** (polimento da 005a): se não cabe, encurta-se o rótulo (a frase por cima já dá o contexto), nunca se corta.
- **Número e palavra não se separam** (polimento da 005a): entre um número e a palavra que conta ("2 escritórios", "4 listas", "3 itens") vai um espaço que não quebra (U+00A0), para a quebra de linha não deixar o número sozinho.
- **`TextAction` dentro de uma linha de texto** (polimento da 004a): quando a ação continua uma frase ("A confirmar · Lido de Cartão de Cidadão (verso) · Ver", "Lido · 9 campos · Ler de novo", "A confirmar · Escrito pelo cliente · Confirmar"), vai na mesma linha de texto (`WidgetSpan` alinhado à linha de base) e segue a última palavra quando a frase quebra. A altura de layout é a da linha de texto (não empurra o texto nem soma altura à linha); a escala de texto aplica-se uma vez só (a do parágrafo). Inline vai sem ícone (a palavra sublinhada no fim da frase chega), salvo quando o ícone distingue a ação (`refresh` em "Ler de novo"). O espaço antes da ação é um espaço de texto, não uma margem: na quebra de linha a ação começa no início da linha. Nunca uma linha só para "Ver" por baixo de uma frase que ainda tinha espaço. **Alvo (aceite no ciclo 2 do polimento, 2026-12-02):** o Flutter não deixa a área de toque passar a caixa do parágrafo, por isso o alvo inline tem 48 de largura e a altura da linha (~22 a 1.0). Aceita-se só em linhas de apoio do mediador (origem de um valor, leitura de um ficheiro, nota da seguradora), que é a exceção "inline" do WCAG 2.5.8; nunca no cliente, nunca para uma decisão (Aceitar, Confirmar um valor lido na revisão final, Enviar) e nunca como única forma de chegar a uma ação.
- Criados na 006a em `lib/core/widgets/`: `PublicSummarySheet` (a folha pública: tipo em `subtitulo`, "Pedido público em {distrito}", referência em `registo`, lista de definição e pé em `registo`; `showSimplifications` só no cliente, `selectable` falso do lado de quem recebe), `ChoiceField` (campo de 52 com o valor e "Escolher"/"Alterar" à direita; abre uma lista de rádios numa folha inferior em compacto e ancorada ao campo em médio e largo; com procura quando a lista é longa; nunca `DropdownButton`) e `CheckRow` com `radio: true` (o mesmo desenho, com `radio_button_checked`/`unchecked`). Regras em "Dados que saem do cliente".
- Criado na 006b em `lib/core/widgets/`: `OfferSheet` / `OfferSheetGroup` (a folha da oferta: `folha`, régua `fino`, raio `superficie`, sem sombra; linhas sempre pela mesma ordem: cabeça, prémio + `TagLabel` "Indicativo", seguradora, coberturas, franquia, validade, nota, pé). Com 2 ou 3 em largo, as folhas ficam em colunas iguais e cada linha tem a altura da mais alta das três: compara-se pelo alinhamento, nunca pela cor. A ausência escreve-se ("Sem quebra de vidros" com `remove_circle_outline`). Nenhum botão cheio dentro da secção de ofertas. O rótulo "Nota do escritório" fica fora da caixa da nota, para alinhar com os rótulos das outras linhas. A mesma folha serve ao cliente e ao escritório ("Assim o cliente vê a sua oferta").
- Criado na 006c em `lib/core/widgets/stat_count_strip.dart`: **`StatCountStrip`** (faixa de contagens). É a faixa do admin da 001, generalizada, e é a forma de mostrar contagens na app; não se fazem cartões de KPI nem gráficos.
  - **Desenho:** células `StatCell {valor, unidade?, rótulo, apoio?}`, réguas `fino` em cima e em baixo, colunas iguais separadas por réguas verticais, sem cartões nem sombra.
    - Número em `numero` 56 com algarismos tabulares, sem cor.
    - Unidade ("min", "h") em `corpo` `tintaMedia`, alinhada pela base do número.
    - Rótulo em `rotulo` `tintaMedia`.
    - Apoio, o "de quantos" ("de 12 dadas"), em `registo` `tintaMedia`.
  - **Lê-se como um funil**, da esquerda para a direita. Cada célula diz "de quantos" em vez de uma percentagem: com poucos dados, uma percentagem não quer dizer nada. Sem valor, a célula mostra "—", lido "sem valor".
  - **Layout pelo espaço:**
    - em largo, todas as células numa linha;
    - com 5 células e espaço para 4 colunas, 4 em colunas e a 5.ª numa linha por baixo;
    - em compacto, ou quando uma coluna ficaria abaixo de 128 × escala de texto, as células empilham com réguas entre elas, o número numa caixa mínima de `s72` + `s32` e o rótulo e o apoio ao lado.
  - **Estados:**
    - a carregar: `esqueleto` de 56 no lugar de cada número, com os rótulos já escritos, e nunca um "0" provisório;
    - ao mudar de período, os valores trocam em fade `base` / `mudar` e nunca contam nem sobem;
    - sem dados nenhuns (nunca houve contagem), a faixa dá lugar a uma frase de estado vazio, e não a uma fila de zeros. Os zeros só aparecem quando há histórico e o período está vazio.
  - **Acessibilidade:** cada célula é um só nó de leitura, numa frase ("3 escolhidas, de 12 dadas").
  - **Texto à volta:** as notas por baixo da faixa ficam em `corpoPequeno` `tintaMedia` com `larguraLeitura`. A faixa ocupa a largura da coluna, mas as notas não.
- **Carimbos inativos com `block`** (006c): `StatusStamp` inativo (`estadoInativo`, ícone `block`) para dois estados novos, que são estados e não avisos.
  - **"Suspenso":** o escritório suspenso pela administração. Aparece na tabela do admin, com "A {data, hora}" e "Reativar", e na linha da conta do mediador, sem "Alterar".
  - **"Já não disponível":** a oferta por escolher de um escritório suspenso. Do lado do mediador vem com "Desde a suspensão, a {data}"; do lado do cliente é o carimbo da folha da 006b.
  - Nenhum dos dois diz o motivo a quem não decidiu: o cliente nunca vê "suspenso", e um bloqueio nunca muda o carimbo do lado do mediador (6.2). Concordam em género com o que marcam: "Suspenso" vai com "Ligado"/"Desligado".
- Criados na 004a (tarefa 4) em `lib/core/widgets/`: `StatusToast`, `StickyPanelLayout` (coluna da esquerda com scroll e painel da direita fixo, com scroll interno), `DocumentCrop` / `DocumentPage`, `ReasonNote`, `AppTextBox`, `showSideSheet`, `showActionSheet`.
- **`DocumentCrop`** (polimento da 004a): caixa de `recorte` 96, raio `controlo`, régua `fino`, fundo `papel` (nunca `esqueleto`: esse é só para "a carregar"). A legenda ("Verso · faixa de baixo, linha 2") fica numa faixa própria de `s24` no topo, em `registo` `tintaMedia`; o valor é centrado na área por baixo dela, por isso a legenda nunca tapa o documento. A carregar: a mesma caixa com "A preparar o documento…" (texto, sem spinner). **Sem caixa guardada** (o valor foi lido mas a app não sabe onde): a mesma caixa, `corpoPequeno` `tintaMedia` "Sem recorte para este valor." e `TextAction` "Ver o documento" (`visibility_outlined`), que abre o documento inteiro como o "Ver" da ficha. Nunca um espaço vazio onde devia estar o recorte.
- `LabeledField` (rótulo por cima, nunca só placeholder; erro por baixo com ícone).
- `RuledList` / `RuledRow` (lista com réguas), `SkeletonRows`.
- Proposto na 004a (tarefa 9): `StatusToast` (um de cada vez, só para o que acabou fora do ecrã visível; desenho e regras em "Feedback e estados"). Criado em `lib/core/widgets/` pela tarefa 4 da 004a, se ainda não existir.
- `OfflineBar` (faixa a tinta no topo), `InlineNotice` (mensagem dentro do fluxo, com ação), `ConfirmSheet` (folha inferior em compacto, diálogo de `dialogo` 480 em médio/largo; variante só de leitura: folha alta em compacto, diálogo de `larguraLeitura` 640 em médio/largo). **Ordem dos botões (decisão do Henrique, 04/12/2026):** em todas as folhas de confirmação e em todos os tamanhos, a opção segura ("Cancelar", "Rever antes", "Voltar ao pedido") vem primeiro e a ação depois. Em compacto empilhadas, a opção segura em cima e a ação por baixo (perto do polegar); em médio e largo lado a lado, a opção segura à esquerda e a ação à direita. A ordem de Tab é a de leitura e é igual em todos os tamanhos; o foco inicial fica no título.
- `PageFrame` em largo: moldura de `larguraLista` 1040 centrada na janela; a barra fixa de baixo (`bottom`) tem o fundo à largura da janela e o conteúdo alinhado com a coluna do ecrã.
- `ExitingList` (polimento da 002, `lib/core/widgets/exiting_list.dart`): o padrão de saída. É uma coluna em que o filho tirado de `children` fica no sítio a recolher (opacidade + altura, `base` / `sair`) e só depois sai da árvore; o espaço entre filhos anima em `base` / `mudar`. Cada filho tem `Key` (é pela chave que se sabe quem saiu); `ruled: true` desenha as réguas da `RuledList`, que saem com o filho. A entrada não é dela: os filhos novos vêm envolvidos em `Entering` (`lento` / `entrar`). Com "reduzir movimento", corte seco. Usar sempre que algo sai de uma lista por ação do utilizador (folhas e itens do Novo pedido; nas features seguintes, documentos retirados, notificações apagadas), em vez de remover a seco ou escrever outra animação de saída.
- `Wordmark` ("ProDossier" em `AppType.marca`, com `semanticsLabel` "ProDossier") e `Colophon` (régua + wordmark + linha de identidade + registo opcional). O `PageFrame` desenha o `Colophon` como último elemento do scroll, depois do conteúdo; quando o conteúdo é mais curto do que a janela, o colofão fica encostado ao fundo dela. Regras em "Colofão".

## Colofão

Decisão do Henrique (2026-11-26), entre três propostas (as outras duas estão em "Rejeitado").

- **Onde:** em todos os ecrãs de página (sem sessão, cliente, mediador, admin), como último elemento do scroll do `PageFrame`, depois do conteúdo e antes de qualquer barra fixa. Nunca dentro de folhas, diálogos ou formulários em ecrã inteiro do compacto (são passagens, não páginas); por trás de um véu continua onde está.
- **Composição:** a `s72` do fim do conteúdo (`s48` em compacto), régua `regua` `fino` à largura da moldura (como a da pasta, mesmo quando a coluna é 400 ou 640); a `s16` dela, numa linha alinhada pela base: `Wordmark` (`marca`), a `s16` a linha de identidade em `corpoPequeno` `tintaMedia`, a `s16` o registo em `registo` `tintaTenue`. Por baixo, `s32` (`s24` em compacto) até ao fim da página. Em compacto, ou quando a linha não cabe (escala 1.3), os três empilham à esquerda com `s4`. Sem ícones, sem ligações, sem versão nem copyright.
- **Linha de identidade e registo por perfil:** sem sessão "O dossiê dos seus seguros, partilhado só com quem autorizar." (sem registo); cliente "Dossiê de {nome}" + "Aberto a {data de criação da conta}"; mediador "{nome}, {escritório}" + "Na equipa desde {data de entrada no escritório}"; admin "Administração da plataforma" (sem nome nem registo, pela regra de privacidade do admin).
- **Altura da janela:** quando o conteúdo é curto, o colofão encosta ao fundo da janela; quando é longo, só aparece no fim do scroll. Nunca fixo, nunca sobreposto ao conteúdo.
- **Estados:** a carregar (cliente e mediador), só o wordmark até o perfil chegar, e a linha entra em `base` / `entrar` (nunca skeleton no colofão); erro, vazio e offline não mudam o colofão (a `OfflineBar` fica no topo).
- **Fora da app:** emails transacionais acabam com o mesmo colofão em texto (wordmark em serifa com alternativa Georgia, a frase sem sessão e "Enviado a {data, hora}"); o ecrã de arranque (enquanto a sessão é lida) é `papel` vazio com o colofão sem sessão no fundo, sem nada ao centro e sem animação.

## Hierarquia e separação (proposta da 003, regra geral)

Origem: gate 2 da 003 (2026-11-29), o Henrique rejeitou páginas em que título, mensagem, avisos, cabeçalhos e informação de apoio estavam no mesmo papel e com o mesmo peso. Vale para todos os ecrãs; os da 001/002 adaptam-se quando forem tocados (antes/depois em `docs/features/003-responde-pedido/renders/antes-depois/`).

Cada página lê-se em cinco níveis, e cada nível tem um tratamento que nenhum outro usa:

1. **Cabeça da página:** título (`titulo`), identificação por baixo em `corpo` `tintaMedia` (a quem/de quem é, email), quem e quando numa linha (`corpoPequeno` `tintaMedia` + `registo`), estado (trilho ou carimbo) a `s16`. A identificação nunca em `corpoForte`: não compete com o título nem com as linhas.
2. **Mensagens e avisos** (logo a seguir à cabeça, a `s32`):
   - *Mensagem de uma pessoa* (mediador para cliente; nas features seguintes, cliente para mediador): `MessageNote`, com fundo `folha`, barra à esquerda de `AppStroke.etapa` 4 a `cartolina`, rótulo "Mensagem de {nome}" + data em `registo` e texto em `corpo`. É a voz do escritório; nunca leva ícone.
   - *Aviso do sistema* (`InlineNotice`): fundo `realce` (ou `folha` com contorno `erro`), ícone 24, o que aconteceu em `corpoForte` e o que fazer em `corpoPequeno`, ações dentro da caixa. Nunca usado para palavras de uma pessoa.
3. **Secção:** régua de secção `AppStroke.seccao` 2 a `tinta` à largura da coluna, título `subtitulo` a `s16` dela (contagem em `registo` ao lado), conteúdo a `s24`, `s48` antes da régua. É o único separador forte; as réguas `fino` ficam para linhas e grupos.
4. **Grupo** (dentro de uma secção): `rotulo` `tintaMedia` + contagem, régua `fino` por baixo, `s32` entre grupos.
5. **Linha:** nome em `corpoForte` (nunca `subtitulo`: a serifa fica para título e secções), apoio por baixo.

- **Área de trabalho:** o que o utilizador preenche ou onde decide (responder a um pedido, pedidos por responder) vive numa folha: `folha`, régua `fino`, raio `superficie`, sem sombra, padding `s24`. Em compacto sangra até às bordas do ecrã (sem raio nem contorno lateral). O que só se lê fica no `papel`. Dentro da folha, caixas internas (ficheiros, condições particulares) são `papel` com régua: nunca folha sobre folha.
- **Informação de apoio** (notas, limites, quem vê): bloco `corpoPequeno` `tintaMedia` com `s8` entre notas, logo por baixo do título da secção a que diz respeito.
- **Ação principal:** uma por ecrã, cheia a `tinta`; quando está numa barra fixa ou margem lateral, essa zona tem fundo `folha` e régua, para se distinguir do conteúdo.
- **Folha só quando a página mistura leitura e trabalho** (aprovado a 2026-11-30, tarefa 7): uma página que é só um formulário (Entrar, palavra-passe, Novo pedido) já é a área de trabalho; os campos são `folha` e a barra fixa tem `folha` + régua, sem `WorkSheet` à volta (seria folha sobre folha). A `WorkSheet` separa o que se preenche do que só se lê na mesma página (Responder, Por responder).
- **Espaço até ao conteúdo de uma secção** (2026-11-30): conteúdo que começa por uma lista com régua de topo fica a `s16` do título (o padding da linha completa os `s24`); texto ou cabeçalho de colunas a `s24`; nota de apoio a `s12` do título. Secção vazia: sem régua fina por baixo da régua de secção e sem contagem "0".
- **Aviso de uma só frase fica em `corpo`** (2026-11-30): `corpoForte` + `corpoPequeno` é só para avisos com duas partes (o que aconteceu + o que fazer); uma frase não se parte em duas para ganhar negrito.

## Feedback e estados (proposta da tarefa 9 da 004a, regra geral)

Origem: pedido do Henrique a 2026-11-30 ("feedback bom e consistente em toda a app; toasts só quando o estado não está visível e sem excesso"). Vale para todos os ecrãs; os da 001 a 003 corrigem-se pela lista em `docs/design/feedback-auditoria.md`. Referência visual: `docs/features/004-revisao-ficha/renders/componentes-feedback-*.png`.

**Princípio:** o estado vive no elemento que mudou. Sobe um degrau só quando o de baixo não chega, e nunca aparece em dois degraus ao mesmo tempo (exceto o toast, que só aponta).

| Degrau | Quando | Como |
| --- | --- | --- |
| 1. **No próprio elemento** (por omissão) | Qualquer operação sobre uma coisa que está no ecrã: campo, ficheiro, linha, botão | Ícone `iconePequeno` + palavra do vocabulário, no sítio onde a coisa está (metadado em `registo`, linha de estado em `corpoPequeno`, texto do botão). Antes, durante, depois e falha, sempre no mesmo sítio. Erro: frase a 600 `erro` com ícone, e a ação de repetir ao lado ("Tentar de novo") |
| 2. **Aviso na página** (`InlineNotice`) | Precisa de explicação ou de uma ação que não cabe no elemento; ou toca na página inteira (etapa mudou, não abriu, acesso retirado); ou confirma uma ação feita numa folha que fechou **e** traz o passo seguinte | Na cabeça da página (regra "Hierarquia e separação") ou junto do grupo a que diz respeito, com as ações dentro. Fica até se resolver ou até à próxima ação do utilizador na página; **nunca desaparece por tempo**. Quando aparece fora da janela visível, a página leva-o à vista (`ensureVisible`, `lento` / `mudar`) e dá-lhe foco |
| 3. **Faixa** (`OfflineBar`) | Só o estado da ligação | Uma por página, no topo. A explicação do que fica parado nesta página vai na mensagem da faixa, não num segundo aviso |
| 4. **Diálogo** (`ConfirmSheet`) | Só **antes** de uma ação com consequências que o utilizador não vê (irreversível, notifica alguém, envia com avisos) | Nunca para dizer que correu bem. O erro da ação que o diálogo confirma aparece **dentro** do diálogo, que fica aberto com "Tentar de novo" |
| 5. **Toast** (`StatusToast`) | Só para confirmar algo que (a) terminou em segundo plano com o elemento fora da janela visível (ex.: verificação de mais de 5 s), ou (b) foi feito numa folha ou diálogo que fechou e não deixa rasto no ecrã de trás (ex.: um email enviado) | Um de cada vez (o novo substitui o anterior; nunca empilhados). Nunca para um erro que pede ação, nunca o único sítio da informação (o estado continua no elemento) e nunca para um resultado que o utilizador está a ver. Pode ter **uma** ação, "Ver", que leva ao elemento e lhe dá foco |

**Testes (cada ecrã passa em todos):**

1. Cada operação assíncrona mostra os quatro momentos (antes, a decorrer, feito, falhou) **no elemento**, com ícone + palavra do vocabulário.
2. Um erro aparece onde se carregou (elemento, ou o diálogo que confirmou a ação), diz o que fazer e tem "Tentar de novo" quando repetir faz sentido. Nunca só num toast, nunca só a cor.
3. Um resultado que o utilizador vê (linha nova com `realce`, campo "Guardado") não tem aviso nem toast a repeti-lo.
4. Nunca dois avisos para a mesma coisa (ex.: aviso "por enviar" + aviso de erro do reenvio por baixo): o erro substitui o detalhe dentro da mesma caixa.
5. Um aviso na página que nasce de uma ação feita lá em baixo é trazido à vista; se não puder ser, o estado fica no elemento.
6. Toast: no máximo um visível; tem sempre o estado equivalente no elemento; desaparece em `AppMotion.toast`, pausa com hover ou foco, fecha com Esc; leitura de ecrã educada (`liveRegion` polite). Nunca aparece se o elemento está visível no momento em que acaba.
7. "Feito" só depois de o servidor (ou o trabalho local) confirmar: "Guardado", "Enviado", "Verificado" nunca otimistas.
8. Indeterminado = texto com "…" (sem spinner fora de botões); bytes = barra; listas a carregar = skeleton.

**Vocabulário fixo** (as mesmas palavras em toda a app; o verbo no gerúndio com "…" enquanto decorre, o particípio quando acaba, "Por …" quando espera por algo, "Não …" quando falhou):

| Palavra | Quando | Ícone |
| --- | --- | --- |
| A preparar… | Antes de enviar ou abrir: reduzir uma foto, converter um Word, gerar a ligação de um ficheiro | sem ícone |
| A enviar · 45 % / A enviar… | Bytes a subir (barra) / num botão (spinner) | barra; spinner no botão |
| Carregado | O ficheiro está no servidor (sem verificação, ou a verificação não correu) | `check_circle_outline` |
| Na fila para verificar | À espera de vez para uma verificação demorada | `schedule` |
| A verificar… / A ler… | Verificação no aparelho do cliente / leitura no navegador do mediador | `document_scanner` |
| Verificado | Passou a verificação | `check_circle` a `tinta` |
| Com aviso | O cliente manteve um ficheiro com dúvida | `warning_amber` a `estadoPendente` |
| Retirado / Não carregado | Bloqueio: a app tirou o ficheiro do servidor / nunca chegou a subir | `block` a `erro` |
| A guardar… / Guardado às 15:24 | Gravação automática | `check_circle` |
| Por guardar | Alteração feita sem ligação; guarda-se quando voltar | `cloud_off` |
| Não guardado | A gravação falhou; o texto continua no campo | `error_outline` a `erro` |
| A criar… / A gerar PDF… | Ação de um botão em curso | spinner no botão |
| Enviado a {data} / Exportado a {data} | O servidor confirmou | `check_circle` |
| Tentar de novo | A única forma de repetir (nunca "Tentar novamente", "Repetir", "Recarregar") | `refresh` |

**Criar um pedido contra enviar respostas** (D4 do gate 2 da 005a, 2026-12-03): são dois verbos diferentes, porque pedir não é o fim e a cliente não pode achar que já acabou.

| Palavra | Quando | Ícone |
| --- | --- | --- |
| Pedir / Pedir a {n} escritórios / Pedir ao escritório | A cliente cria o pedido (botão da barra e da confirmação) | sem ícone |
| A pedir… | Criação em curso | spinner no botão |
| Pedido feito | O servidor criou o pedido (aviso no destino: "Pedido feito: {tipos}, a {n} escritórios." / "Pedido feito ao escritório {nome}.") | `check_circle_outline` |
| Enviar ao escritório | Só o envio das respostas da cliente (003); nunca para criar um pedido | sem ícone |

"Enviar pedido", "A enviar…" e "Pedido enviado" não se usam para a criação pela cliente. Do lado do mediador, criar um pedido continua a ser "Criar pedido" / "Criar {n} pedidos" (002).

"Carregar" é a palavra do upload do cliente ("Carregar outro", "Carregado"); não se usa para dados a chegar ("A carregar…" passa a skeleton, ou ao verbo da ação: "A mostrar mais…"). "Guardar", nunca "gravar". Contagens no fim do passo: "1 de 2 verificados", "A enviar 2 ficheiros · a verificar 3 ficheiros…".

**`StatusToast` (proposto, 004a):** fundo `tinta`, texto `corpo` `sobreTinta`, ícone `iconePequeno` `sobreTinta` (`check_circle_outline` para feito, `warning_amber` para "precisa da sua atenção"), ação `TextAction` sublinhada em `sobreTinta`, raio `controlo`, altura mínima `alvoMinimo`, padding `s4` `s8` `s4` `s16`, sem sombra (o contraste com `papel` chega). Posição: em compacto e médio à largura da coluna, a `s16` acima da barra fixa (ou do fundo da janela); em largo, encostado à esquerda da moldura, a `s24` do fundo, largura do conteúdo até `dialogo` 480. Entra e sai só com opacidade (`base` / `entrar`, `base` / `sair`; nada desliza); com "reduzir movimento", corte seco. Token proposto: **`AppMotion.toast` = 6000 ms** (tempo visível).

## Dados que saem do cliente (polimento da 006a, regra geral)

Origem: D4 do gate 2 da 006a (03/12/2026), aplicada no polimento de 05/12. A direção "o mesmo papel dos dois lados" passa a regra para tudo o que mostra a um terceiro algo que veio do cliente (pedido público e, nas features seguintes, ofertas e partilhas).

- **"Quem vê / Fica consigo até escolher".** Ao lado de qualquer dado que sai do cliente para alguém que ele ainda não escolheu, há sempre dois grupos:
  - "Quem vê este resumo", com o ícone `visibility`;
  - "Fica consigo até escolher", com o ícone `visibility_off`.

  Cada grupo é um cabeçalho de grupo (nível 4: `rotulo` `tintaMedia`, ícone `iconePequeno` à esquerda, régua `fino`) e linhas com régua de uma frase cada, em `corpo`. Em largo vão à direita do objeto, a `s48`. Em compacto e médio vão por baixo dele, e por cima do objeto fica uma linha `visibility_off` + "Nunca veem o seu nome, contactos, morada, … nem documentos." em `corpoPequeno` `tintaMedia`.
  - O que não vai diz-se, não se esconde.
  - As frases são fixas e repetem-se de propósito: "sem o seu nome", "Só os partilha se escolher uma oferta, e só com esse escritório.", "Não o veem os escritórios que já têm acesso aos seus dados."
  - Têm de ser verdade no estado atual: num pedido fechado ou cancelado passam ao passado ("Já não é visto por nenhum escritório: o pedido terminou.").
  - Do lado de quem recebe, o par é um só grupo: "O que o escritório não vê", com `visibility_off`.
- **O objeto é o mesmo dos dois lados.** O que um terceiro vai ver mostra-se ao cliente como esse terceiro o vê, no mesmo componente (`PublicSummarySheet`: `folha`, régua `fino`, raio `superficie`, sem sombra).
  - A pré-visualização, o ecrã do cliente e o ecrã de quem recebe usam a mesma folha, com o mesmo texto, incluindo o pé.
  - Só muda o que está à volta.
  - As marcas que só o cliente pode ver ("Simplificámos isto para não ser reconhecido. Escolheu {valor}.", com `visibility_off`) vão por baixo do valor e nunca aparecem do outro lado.
  - Do lado de quem recebe, o texto da folha não é selecionável.
- **A autorização é o botão.** Publicar uma coisa a terceiros não leva caixa "Li e aceito".
  - A frase do que se autoriza fica colada ao botão (na barra fixa e como descrição do botão para a leitura de ecrã), com a versão do texto em `registo`.
  - As duas saídas (fazer e voltar atrás para mudar) têm o mesmo tamanho e seguem a "Ordem dos botões" das folhas de confirmação: primeiro a que não faz nada, depois a ação. Vale em todos os tamanhos, também quando a barra fixa tem as duas (decisão do Henrique, 05/12, P2.1 da 006a: "Alterar respostas" e depois "Publicar"; em compacto empilhados, em médio e largo lado a lado em `ButtonPair(fill)` de `larguraFormulario`, cada botão com `expand: true`).
- **Datas do lado de quem recebe** nunca identificam a pessoa: "Hoje", "Há n dias" e prazos do objeto ("Aceita ofertas até {data}"). Nunca a data e a hora da publicação.

**Vocabulário do pedido público** (proibido: "proposta" e "orçamento", porque "proposta de seguro" é outro documento; "responder" é o verbo da 003):

| Palavra | Quando |
| --- | --- |
| Oferta / Ofertas / "Ofertas: 0 de 3" | O que um escritório dá a um pedido público. Só existe no pedido público: os pedidos a escritórios com acesso não têm secção de ofertas |
| Pedido público | Título, `TagLabel` e secção em Os meus pedidos |
| Publicar / A publicar… / Pedido publicado. | Criar o pedido público (botão, spinner no botão, aviso no destino) |
| Cancelar o pedido / A cancelar… / Cancelado por si a {data} | Fechar o pedido pela cliente |
| Escritórios aderentes | Quem recebe pedidos públicos |
| Receber pedidos públicos · Ligado / Desligado | A adesão do escritório e o seu estado |
| Nenhum escritório deu uma oferta. | O pedido terminou sem ofertas |

**Exceção do Turnstile (único elemento de terceiros na interface).** A verificação contra programas no registo aberto é o widget do Cloudflare Turnstile.
- Entra no seu tamanho (300 × 65), com as cores, o texto e o logótipo dele, e não se estiliza nem se imita.
- À volta segue as regras de qualquer campo: rótulo "Verificação" por cima, ajuda por baixo em `corpoPequeno` `tintaMedia`, erro do servidor por baixo, com ícone e "Tentar de novo".
- Num contentor de 65 de altura, alinhado à esquerda da coluna, sem moldura nossa.
- Com escala de texto 1.3 não cresce (é um iframe); o resto da coluna cresce.
- É a única exceção às regras de cor, fonte e "valores sempre via tokens". Qualquer outro widget externo tem de passar por aqui antes de entrar.

**Listas de definição** (rótulo | valor), usadas na folha pública, na escolha do caminho e, nas features seguintes, nas ofertas:
- Em médio e largo, rótulo e valor ficam lado a lado, alinhados pela linha de base. Em compacto, o rótulo vai por cima do valor, a `s4`.
- As linhas levam régua `fino`, padding vertical `s12` e não levam raio.
- A leitura de ecrã lê rótulo e valor juntos ("Veículo. SUV.").
- Rótulo de **categoria curta** (até duas palavras, repetida em colunas paralelas: "Quem vê", "O que vê", "Depois"): `rotulo` `tintaMedia`, na coluna `colunaNatureza` (120).
- Rótulo que é **nome de campo** ("Sinistros nos últimos 3 anos"): `corpoPequeno` `tintaMedia`, na coluna `colunaData` (248).
- Valor em `corpo` `tinta`. Uma nota sobre o valor vai por baixo dele, em `corpoPequeno` `tintaMedia`, com ícone `iconePequeno` se for preciso.
- `colunaNatureza` e `colunaData` mantêm o valor. Esta é só uma extensão de uso, sem token novo.

## Responsividade (web)

Decisão de 2026-11-26: a app é usada no navegador. Regras para todos os ecrãs de cliente e de mediador (o admin segue-as no "utilizável"):

- **Três composições explícitas por ecrã** (compacto, médio, largo), escritas no `03-design.md` da feature com: colunas e larguras máximas, o que muda de sítio, alvos, rato, teclado e foco, conta e navegação, folhas e diálogos. Nenhum ecrã de cliente ou mediador tem um tamanho "primeiro"; não há "versão desktop esticada" nem "versão telemóvel encolhida".
- **Largura lógica da janela decide**, não o tipo de aparelho: zoom de 200% num desktop dá compacto; tablet deitado dá largo. Largura mínima suportada 320 sem scroll horizontal.
- **Moldura:** em largo, centrada com máximo `larguraLista`; dentro dela tudo alinha à esquerda (nada de colunas centradas), incluindo os formulários de entrada (nunca deslocados para uma fração da janela). Colunas de leitura e formulários mantêm a sua largura máxima (`larguraLeitura`, `larguraFormulario`) e deixam o resto em `papel` vazio, sem encher com decoração.
- **Layout por espaço disponível:** linhas e tabelas descem para uma forma mais empilhada quando a zona de texto fica abaixo de `textoMinimo`, seja por breakpoint, escala de texto ou zoom.
- **Alvos não encolhem em largo** (há toque em tablets deitados e portáteis táteis): 48 mínimo em todos os tamanhos.
- **Rato:** cursor de clique e hover só como reforço; nenhuma informação só em hover. Tooltips abrem também com foco e toque longo. Razão de botão desativado sempre escrita, não só em tooltip.
- **Teclado:** ordem de Tab = ordem de leitura; anel `foco` só com navegação por teclado; Enter submete formulários; Esc fecha folhas e diálogos; foco preso em folhas e diálogos e devolvido ao botão de origem. Em decisões do cliente não há botão por defeito.
- **Navegador:** cada ecrã tem endereço; "voltar" fecha primeiro a folha ou o diálogo; texto de consentimento, nomes e emails selecionáveis.
- **Teclado virtual:** campo com foco e botão de envio visíveis acima dele; sem foco automático em compacto; em formulários de ecrã inteiro (compacto) os botões vão no fluxo, não fixos.
- **Folhas e diálogos:** compacto = folha inferior (decisões, leitura) ou ecrã inteiro (formulários); médio e largo = diálogo centrado (decisões, leitura) ou folha lateral de `folhaLateral` (formulários).
- **Conta e navegação:** sem AppBar, sem barra de navegação e sem linha de cabeçalho em nenhum tamanho enquanto cada perfil tiver poucos ecrãs; a conta vive na linha do separador (compacto: só "Sair", com o nome na leitura de ecrã; médio/largo: nome + "Sair").
- **Goldens:** cada ecrã de cliente e mediador a 390 × 844, 768 × 1024 e 1280 × 800, escala 1.0 e 1.3.

## Regras

- Valores sempre via tokens, nunca soltos.
- Skeleton em listas; spinner só dentro de botões.
- Uma ação principal por ecrã. Em decisões do cliente sobre os seus dados (aceitar/recusar), as duas opções têm o mesmo tamanho e a mesma posição de destaque: o "não" nunca é um link pequeno.
- Estados com ícone + palavra. A cor reforça, nunca é o único sinal.
- Botão desativado tem sempre a razão escrita por baixo ("Sem ligação. Tente quando voltar a ligação.").
- Nunca mostrar como feito algo que o servidor não confirmou (sem updates otimistas em consentimento).
- Erros dizem o que aconteceu e o que fazer, em PT-PT, sem códigos técnicos.
- Nomes de escritório nunca levam artigo nem contração à frente ("da {escritório}" falha com "Gabinete …"): "o escritório {escritório}", "acesso a {escritório}", ou "este escritório" quando o contexto já o diz.
- Nomes e emails longos: em médio/largo, uma linha com reticências em tabelas; em compacto, até 2 linhas (emails quebram em qualquer caractere) e só depois reticências. O texto completo aparece no tooltip (hover, foco e toque longo) e na leitura de ecrã.
- Datas: "26 nov 2026" e "26 nov 2026, 14:32", em `registo`. Nada de "há 3 dias" em consentimento (tem de ser verificável).
- Ícones: Material Symbols Outlined (já incluídos no Flutter), traço uniforme, sempre com etiqueta visível quando o significado não é óbvio. Sem emoji.
- Nenhum `AppBar`, `Card`, `FloatingActionButton` ou `ListTile` com estilo por defeito a definir o aspeto de um ecrã.
- Admin: nunca mostrar nome nem email de pessoas, nem em tooltips.
- Palavra-passe: mínimo 10 caracteres com maiúscula, minúscula, número e carácter especial, sem campo de confirmação ("Mostrar" no campo). As regras estão sempre visíveis por baixo do campo e mudam em tempo real com ícone + texto (por cumprir `circle_outlined`, cumprida `check_circle`, em erro `error_outline` a `erro`). O botão de guardar nunca fica desativado por causa das regras: ao carregar, o erro diz quantas faltam.
- Mudança de ecrã: cross-fade `base` (entra `entrar`, sai `sair`); nada desliza entre ecrãs. Só folhas laterais e inferiores se deslocam, porque têm um sítio de onde vêm.
- O separador de pasta nunca leva reticências (polimento da 002, 2026-11-28). Quando a linha do separador não cabe (320, escala 1.3), encolhe primeiro a conta: "Sair" perde o ícone e fica a palavra (alvo 48), o sino fica só ícone + contador; só depois o separador passa a duas linhas.
- O alvo de 48 não soma ao espaço da linha: quando o alvo é o elemento mais alto da linha (ex.: item da folha com "Tirar"), o padding vertical é `s4` (o alvo já dá o ar); quando a linha já passa os 48 por outros motivos (carimbo + data + trilho), fica o padding normal. Numa tabela, todas as linhas têm o mesmo padding, com ou sem ligação. Ligações de nome em tabelas usam o bloco nome + email como alvo, em vez de acrescentar altura entre os dois.
- As ações de um aviso (`InlineNotice`) vivem dentro da caixa do aviso, recuadas como o texto; nunca soltas em `papel` por baixo dele.
- Estado vazio não é aviso (polimento da 004a): "Ainda não há regras", "Nenhuma cobertura lida." e afins são texto no `papel` (frase em `corpoForte`, como se cria em `corpo` `tintaMedia`), sem caixa `realce` nem ícone. O `InlineNotice` fica para o que aconteceu e pede atenção.
- Ações da conta e do escritório (polimento da 004a, proposto): o que se configura uma vez (o telefone do mediador, as regras de leitura) vive num grupo no fim de Clientes, nunca como ligação solta antes do colofão em cada página. O colofão continua sem ligações.
- Valor lido confirmado linha a linha fora da revisão final (coberturas das condições particulares, decisão do lead de 2026-12-02): a linha tem o mesmo tratamento do campo lido (valores lidos em `realce`, nunca um "—" de valor que não existe; "A confirmar · Lido como «…» · p. 2 · Ver") e "Confirmar" logo a seguir; "Ver" mostra o documento ao lado antes de confirmar. Nunca há "Confirmar todas" para estas linhas.
- Elementos pequenos dentro de um alvo maior (contador do sino, carimbos) têm altura própria e nunca esticam com o alvo nem atravessam réguas.
- A sombra nunca pinta a superfície (polimento da 003, 2026-11-30): `AppShadow.superficie` fica por fora do recorte da folha ou do diálogo, e o fundo visível é sempre `folha` puro.
- Elementos fixos (margem lateral, barras) funcionam em todas as plataformas do navegador: num PC o Flutter não liga o `PrimaryScrollController` ao scroll, por isso o comportamento fixo nunca depende dele. Os goldens de desktop correm com plataforma de desktop.
- **Origem de um pedido** (D4 do gate 2 da 005a, 2026-12-03): um pedido criado pela cliente leva sempre um `TagLabel` ao lado do nome do tipo, **"Pedido por si"** do lado da cliente e **"Pedido pelo cliente"** do lado do mediador (é a mesma etiqueta, escrita para quem lê). Os pedidos criados pelo escritório não levam etiqueta de origem: são o caso normal. No mediador, a etiqueta substitui "Origem: cliente" e a coluna Criado fica só com a data (quem criou já está na etiqueta); os do escritório mantêm "Mediador · {nome}". A cabeça de um pedido da cliente diz de onde vem e para onde vai: "Pedido ao escritório {nome}" na cliente (em vez de "Do escritório"), "De {cliente}" no mediador (em vez de "Para"). Do lado do mediador, nada diz se o pedido foi feito também a outros escritórios, nem o número.
- **O rótulo de um botão cabe a 320 e a 1.3** (polimento da 005a): a regra "Texto de botão nunca quebra" faz com que um rótulo longo fique cortado na largura da coluna. Por isso cada rótulo é verificado na coluna mais estreita onde aparece (320 a 1.0, 390 a 1.3, a coluna de 400 do Novo pedido em largo a 1.3) e, se não couber, encurta-se a copy (o contexto à volta já diz o resto). Nunca reticências nem letra mais pequena num botão.
- **Números de registo não se partem** (polimento da 006b): n.º ASF, referências e números agrupados ("N.º ASF 407 285 113") levam espaços que não quebram entre os grupos e depois de "N.º ASF". Se a linha não cabe, o número desce inteiro.
- **Par igual de uma decisão** (polimento da 006b): os dois botões de uma decisão do cliente ("Cancelar" | "Dar acesso e escolher", "Alterar respostas" | "Publicar") ficam lado a lado em `larguraFormulario` só se cada rótulo, com o padding `s24`, couber em metade (194). Senão, o par vai à largura da coluna, por baixo da frase da barra. Nunca se encolhe o padding e nunca ficam com larguras diferentes.
- **Números alinhados à direita em colunas só numéricas** (polimento da 006c): numa tabela em que uma coluna só tem contagens ou durações (admin: "Por distrito", "Escritórios aderentes"), o valor e o cabeçalho dessa coluna alinham à direita, com algarismos tabulares, em `colunaNatureza` 120. Assim as unidades ficam umas por baixo das outras. "1 de 2" e "2 h 05 min" também contam como numéricos.
  - As colunas de texto continuam à esquerda, e as outras tabelas da app também, incluindo datas e prémios em intervalo ("410 a 520 €").
  - Uma tabela só com nome + números não estica até à moldura: fica em `larguraLeitura`, para o nome e o número não ficarem separados por meio ecrã de papel.
  - Em compacto, as colunas viram uma linha de texto ("14 publicações · 25 ofertas · 6 escolhas") ou uma lista de definição 2 × 2, sem alinhamento à direita.
- **Frases do sino** (polimento da 006c): cada notificação é uma frase fixa com o padrão **"{evento}: {tipo}"** ("Escolha uma oferta até 19 dez 2026: Automóvel", "Pedido por confirmar até 10 dez 2026: Automóvel, Braga").
  - Pode ter um corpo de uma frase em `corpoPequeno` `tintaMedia`, que diz o passo seguinte sem repetir o título ("Abra o pedido para ver as ofertas que pode escolher.").
  - **Prazos com data por extenso, nunca contagem decrescente:** "até 19 dez 2026", e não "faltam 7 dias". A notificação pode ser lida dias depois e a data não fica errada. A exceção é "Último dia para…", que só sai nesse dia.
  - **Avisos agrupados com a contagem certa no singular e no plural:** "1 novo pedido público…" / "3 novos pedidos públicos…", à hora certa do lote, e nunca a hora de um pedido.
  - **O que nunca vai numa notificação:** nomes, emails ou valores de clientes, o distrito do cliente do lado do cliente, o motivo de uma indisponibilidade ("Uma oferta deixou de estar disponível", sem escritório nem motivo) e números que não podem acontecer. Um limite que pára ao chegar a 20 escreve-se "20 na última hora", e não "mais de 20".
  - O destino é sempre o ecrã onde se age: o pedido, a lista, ou a secção "Limites" do admin.
- **Sufixo de unidade num campo** (polimento da 006b): "€" e afins ficam centrados na altura do campo (52), a `s8` da borda direita. Nunca encostados ao topo.
- **Ação e confirmação podem ter o mesmo verbo** (polimento da 006b): quando o rótulo longo não cabe ("Retirar acesso e voltar às ofertas"), o botão que abre o `ConfirmSheet` usa o verbo curto da ação final ("Retirar o acesso", como "Recusar o pedido"). A frase por cima diz o resto.
- **Confirmação escrita** (polimento da 007a): só para uma ação irreversível sobre a conta ou os dados do próprio cliente (apagar a conta).
  - As consequências são uma página própria em coluna de leitura (secções com réguas, por ordem de tempo), nunca um diálogo. A decisão vive numa `WorkSheet` no fim da página.
  - Se o servidor pede sessão recente, o 1.º passo da folha é confirmar por email. O servidor decide o passo e as horas; a app nunca as calcula.
  - A palavra é um verbo em maiúsculas ("APAGAR"), escrita no rótulo do campo. Aceita minúsculas e espaços nas pontas, sem autocorreção nem sugestões.
  - O botão final fica sempre ativo: sem a palavra, erro no campo e foco nele. Enter não submete.
  - A opção segura ("Manter a conta") e a ação formam um par igual, a segura primeiro. O lacre (`erro`) só aparece no botão final e no texto do botão que abre a página.
- **Estado que bloqueia a conta** (polimento da 007a): quando o servidor prende a conta num estado (em apagamento), qualquer endereço leva a um só ecrã.
  - O título diz a data, fixa: sem contagem decrescente e sem nada a mexer.
  - A ação principal é a que desfaz e é cheia a `tinta` (protege, não destrói). Não tem diálogo, e a consequência fica colada por baixo do botão.
  - Por baixo: "O que já aconteceu" (`check_circle`, só o que já é verdade) e "O que acontece a seguir" (`schedule`, com a data no registo). Uma frase nunca mistura os dois tempos.
  - O separador fica só com "Sair" (sem sino nem outras páginas).
- **Número e palavra não se separam** (polimento da 005a): em contagens dentro de frases ("4 listas", "a 2 escritórios", "3 itens"), o espaço entre o número e a palavra é não separável (U+00A0), para a quebra de linha não deixar o número sozinho no fim da linha.
- Entrada: um só formulário (email + palavra-passe) para todos os perfis; o link mágico é alternativa do cliente, com `SecondaryButton` à largura da coluna e "Só para clientes." escrito, nunca um link pequeno. Convites opcionais (ex.: criar palavra-passe) têm "Agora não" como `SecondaryButton` do mesmo tamanho, e nunca aparecem antes de uma decisão de consentimento.

## Referências

| App ou site | O que vale a pena roubar |
| --- | --- |
| GOV.UK Design System | Copy franca, uma pergunta por página, botões grandes, erros que dizem o que fazer |
| Gov.pt / Autenticação.gov (fluxo de consentimento de atributos) | Mostrar quem pede e o que vai ver antes do "Autorizar" |
| Linear (listas) | Densidade de tabela com réguas finas e estados discretos |
| Pastas de arquivo em cartolina | O separador como forma de contexto, a cor manila como único acento |

## Rejeitado

| Data | O quê | Porquê |
| --- | --- | --- |
| 2026-11-26 | Marca "ProDossier" visível num cabeçalho por cima do separador, com "Sair" à parte | Parecia nota de rodapé e o "Sair" flutuava sem relação; a marca sai dos ecrãs com sessão e a conta passa para a linha do separador |
| 2026-11-26 | Marca na "etiqueta da lombada": wordmark em serifa no separador sem sessão e monograma "pD" num campo próprio do separador com sessão | Proposta de marca não escolhida (o Henrique escolheu o colofão); não pôr a marca no separador |
| 2026-11-26 | Marca como "selo de registo": carimbo a tinta, contorno duplo e inclinado, com "PRODOSSIER" e a data, nos momentos registados (link enviado, consentimento, acesso retirado) | Proposta de marca não escolhida (o Henrique escolheu o colofão); não usar selos de marca nos avisos |
| 2026-11-26 | Vazio entre a linha do topo (marca + conta) e o separador de pasta: 24 + 16 nos ecrãs de lista e mais 32 / 48 / 72 nos formulários de entrada | Demasiado espaço vertical; o separador tem de ficar colado ao cabeçalho, como uma pasta |
| 2026-11-27 | Aviso ao cliente com promessa de data ("O envio pela app chega em breve") enquanto uma funcionalidade não existe | A app não promete prazos: diz o que se pode fazer agora ("Combine o envio com o escritório.") |
| 2026-11-29 | Hierarquia plana nas referências da 003: título, mensagem do mediador, avisos, cabeçalhos de grupo, cartões de item, metadados e etapas no mesmo papel e com o mesmo peso | Não se percebe de relance o que é título, mensagem, ação e apoio; nasce a regra "Hierarquia e separação" |
| 2026-11-27 | "Com quem partilho" como ecrã inicial do cliente quando já há pedidos, ou uma página única com pedidos e partilha | O cliente aterra em "Os meus pedidos"; a partilha tem ecrã próprio, ligado a partir do fim dessa página |

(Só rejeições do Henrique em gates. As direções descartadas pelo designer ficam no `03-design.md` de cada feature.)
