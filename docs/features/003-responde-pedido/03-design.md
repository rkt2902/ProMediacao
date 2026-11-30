# 03 Design: 003 O cliente responde ao pedido (documentos, dados e condições particulares, com progresso)

> **Gate 2, 2.ª volta.** 1.ª volta (2026-11-29): renders não aprovados por falta de hierarquia e separação; as 5 decisões em aberto ficaram fechadas com A. Esta volta aplica a regra nova "Hierarquia e separação" de `docs/design/DESIGN.md` (secção "Gate 2, 1.ª volta" no fim). Renders em `renders/` (índice e comando em `renders/README.md`).
> Classificação: **refinamento com extensão**. A identidade da 001/002 (papel e tinta, separador de pasta, carimbos só para partilha, réguas, colofão, trilho e faixa de etapas) mantém-se. A 003 transforma o pedido do cliente (ecrã 5 da 002, só leitura) num ecrã de resposta e acrescenta à vista do mediador os ficheiros e as respostas. Um token novo (`AppStroke.seccao` 2, da regra de hierarquia), nenhuma cor nova, nenhuma fonte nova. Ícones novos só do Material (lista em `renders/README.md`).
> Fonte do âmbito: `02-spec.md` (gate 1, 29/11).

## Diagnóstico

- **Tarefa principal:** o cliente, no telemóvel e sem ajuda, percebe o que falta, responde item a item (foto, ficheiro ou texto) e envia ao escritório em menos de 10 minutos; o mediador abre o que chegou.
- **O que falharia com o default:** uma lista de `ListTile` com `Checkbox`, um `LinearProgressIndicator` azul, um botão de upload com ícone de nuvem por item, `SnackBar` "Enviado!" a desaparecer (informação só em movimento), spinners por ficheiro, cadeado de "segurança" ao lado do upload, e "Enviado" por item a confundir-se com o envio ao escritório.

## Direção

- **Escolhida: "A lista de verificação do dossiê".** O pedido é uma lista com réguas em que cada item tem, à esquerda, a sua marca de estado (ícone 24 + palavra escrita) e, por baixo do texto, a resposta no próprio sítio: os ficheiros numa caixa `folha` (como papéis agrafados ao item), ou o campo de texto. Os itens agrupam-se em **Documentos** e **Dados a preencher**, porque se respondem de forma diferente (carregar / escrever) e porque as condições particulares cobrem exatamente o grupo Documentos. O progresso é **um segmento por item** (o vocabulário do trilho de etapas da 002, `AppStroke.etapa` 4), sempre com o texto "3 de 6 respondidos". "Enviar ao escritório" vive numa barra fixa (compacto e médio) ou numa **margem lateral** com a lista do que falta (largo), sempre visível.
- **Porquê:** mostra tudo o que falta de uma vez (o cliente vê o tamanho da tarefa antes de começar), responde no sítio sem mudar de ecrã, e a sugestão do arquivo e a cobertura das condições particulares aparecem exatamente no item que afetam. Nenhuma cor nova: os estados são palavra + forma.
- **Descartadas:**
  1. *Um item por ecrã (assistente "Item 1 de 6" com Seguinte):* a mais previsível e a mais GOV.UK; esconde o tamanho da tarefa, torna as condições particulares (que cobrem 4 itens de uma vez) e a revisão antes de enviar difíceis, e multiplica ecrãs no telemóvel.
  2. *Acordeão de itens fechados com uma "zona de upload" geral no topo que distribui ficheiros pelos itens:* esconde respostas atrás de toques e obriga a associar ficheiro a item depois, que é onde nascem os "associados ao pedido errado" que a métrica quer a zero.

## Fixtures (renders e goldens)

- As da 002 (Ribeira Seguros, Ana Martins, Maria do Carmo Figueiredo, mensagem de 156). Pedido de **Automóvel** com a lista editada da 002 e condições particulares ativas: 4 documentos (Dados do tomador (Cartão de Cidadão), Carta de condução, DUA / livrete, Fotografias do veículo) e 2 dados (Morada, Coberturas pretendidas).
- Ficheiros: "Cartão de Cidadão - frente e verso.jpg" (820 KB, do dossiê, enviado a 24 nov 2026 no pedido de Saúde do Gabinete … Vale do Sousa & Filhos, Lda.); "carta_conducao_maria_do_carmo_figueiredo_2019_digitalizada.pdf" (1,8 MB, caso de nome longo); "IMG_2041.jpg" (a enviar, 45%) e "IMG_2042.HEIC" (a reduzir, 5,1 MB); Frente/Traseira/Lado esquerdo/Lado direito.jpg; "Condições particulares Fidelidade 2025.pdf" (2,4 MB).
- Morada "Rua de Santa Catarina, 312, 3.º Esq. / 4000-447 Porto"; Coberturas "Danos próprios com franquia de 2%, quebra de vidros e assistência em viagem. Condutor habitual: eu."
- Os meus pedidos: Automóvel (3 de 6), Saúde (0 de 4, escritório de nome longo), Vida (enviado a 28 nov 2026, 18:20), Multirriscos Habitação (acesso retirado).
- Mediador: notificações de "Rui Teixeira Lopes" e "Construções Vale Verde, Lda." (lidas).

## Estrutura comum

- Igual à 002: regresso por cima da linha do separador, sino + "Sair" do cliente, colofão. **O sino passa a existir também no mediador** (6.1), entre o nome e "Sair", com as regras do sino da 002 (contador retangular ao lado, nunca sobreposto; "aberto" com fundo `cartolina`).
- Sai o aviso interino da 002 ("Para já, aqui só pode ver o que lhe pedem…") de Os meus pedidos e do pedido, como decidido no gate 2 da 002.

## Ecrãs

### 1. Os meus pedidos [cliente; evolução do ecrã 4 da 002]

- **Hierarquia:** 1.º o aviso "Tem 2 pedidos à espera da sua resposta."; 2.º os pedidos por responder, com quanto falta; 3.º enviados, acesso retirado e "Com quem partilho".
- **O que muda:** cabeça com o título e a identificação "Pedidos dos escritórios com quem partilha os seus dados." (`corpo` `tintaMedia`); aviso informativo (`corpoForte` "Tem 2 pedidos à espera da sua resposta." + "As respostas guardam-se sozinhas; só seguem para o escritório quando carregar em «Enviar ao escritório»."); quatro **secções** com régua de secção e `subtitulo` + contagem: **Por responder** (as linhas numa folha de trabalho), **Enviados ao escritório**, **Com o acesso retirado** e **Com quem partilho** (no papel). O nome do tipo em cada linha passa de `subtitulo` a `corpoForte`. Por responder: em vez do trilho (na etapa 1 o que interessa é quanto falta), `corpoPequeno` "3 de 6 itens respondidos" (ou "Ainda não respondeu · 4 itens") + `registo` "Pedido a 27 nov 2026" e o `ItemProgress` de `colunaEtapa` 200; botão `SecondaryButton` "Responder" (0 respondidos) ou "Continuar". Enviados: trilho "Etapa 2 de 4: Documentos enviados" + `registo` "Enviado a {data, hora}", "Ver o pedido". Retirado: como na 002. No fim, "Com quem partilho" ganha "Os documentos que enviar ficam no seu dossiê."
- **Tamanhos:** iguais à 002 (coluna 640; botão à direita em médio/largo, a toda a largura em compacto).

### 2. Responder ao pedido [cliente; substitui o ecrã 5 da 002 na etapa 1]

- **Hierarquia:** 1.º tipo + "Faltam 3 de 6 itens." (e o progresso na barra/margem); 2.º os itens com a resposta no sítio; 3.º mensagem do mediador, notas, etapas.
- **Composição** (coluna `larguraLeitura` 640):
  - **Cabeça:** regresso "Os meus pedidos", título com o tipo, "Pedido do escritório {escritório}" em `corpo` `tintaMedia`, "{mediador}, mediadora" + `registo` data numa linha, trilho etapa 1 a `s16`.
  - **Avisos** (só quando há: enviado, acesso retirado, falha) logo a seguir, a `s32`.
  - **Mensagem do mediador** a `s32`: `MessageNote` (fundo `folha`, barra `cartolina` de 4 à esquerda, "Mensagem de {mediador}" + data, texto `corpo`).
  - **Secção "O que lhe pedem"** (régua de secção 2 a `tinta`, `subtitulo`). Por baixo do título, `corpoForte` "Faltam {n} de {N} itens." (0 respondidos: "Faltam os {N} itens."; 1: "Falta 1 de {N} itens."; tudo: "Tem tudo respondido. Reveja e envie ao escritório."). Depois o bloco de apoio, a `s16`: "As respostas guardam-se sozinhas: pode sair e continuar mais tarde." e três notas com ícone 18 em `corpoPequeno` `tintaMedia`: a nota do tipo; **quem vê** (1.3): "Só o escritório {escritório} vê o que enviar, e só depois de carregar em «Enviar ao escritório». Os ficheiros ficam no seu dossiê e pode apagá-los quando quiser." + ligação "Com quem partilho" (sem cadeados nem escudos, regra da DESIGN.md); **limites** (`upload_file_outlined`): "PDF, JPG, PNG ou HEIC, até 5 ficheiros por item. As fotos são reduzidas antes de sair do aparelho; um PDF pode ter até 10 MB."
  - A `s24`, a **folha de trabalho** (`folha`, régua, raio `superficie`; em compacto sangra até às bordas) com os dois grupos. Dentro dela, caixas de ficheiros e a caixa das condições particulares são `papel` com régua `fino` e raio `controlo` (nunca folha sobre folha).
  - **Grupo Documentos** (cabeçalho `rotulo` `tintaMedia` + `registo` com o número, régua por baixo). Se as condições particulares estiverem ativas, a primeira linha é a delas, numa caixa `papel`: "Condições particulares da apólice atual", "Documento · Opcional · em vez dos 4 documentos", explicação e os controlos de envio. Depois os itens Documento.
  - **Grupo Dados a preencher**, com os itens Dado.
  - **Secção "Etapas"** (`StageStrip` da 002) no fim, no papel.
- **Item (`ResponseItem`):** grelha `icone` 24 + `s12` + texto. Ícone de estado: `circle_outlined` `tintaMedia` (por responder), `check_circle` `tinta` (respondido), `remove_circle_outline` `tintaMedia` (coberto). Texto do item em `corpoForte` (coberto: `corpo` `tintaMedia`); por baixo, a `s4`, `corpoPequeno` `tintaMedia` "{Documento|Dado} · {estado}", com o estado a 600 `tinta` quando respondido ("Respondido · 2 ficheiros"). A resposta começa a `s12`, alinhada com o texto. Padding `s24` em cima e em baixo (era `s16`), régua por baixo; o último item de cada grupo não leva régua. Linha de estado nunca só por ícone.
- **Documento, sem ficheiros:** telemóvel e tablet (aparelhos com câmara): dois `SecondaryButton` iguais (48) "Tirar foto" (`photo_camera_outlined`) e "Escolher ficheiro" (`upload_file_outlined`), lado a lado em médio, empilhados a toda a largura em compacto. Desktop (sem câmara, com rato): **zona de largar**, contorno tracejado `reguaForte` 1 e raio `controlo`, com `cloud_upload_outlined` 24, "Arraste o ficheiro para aqui, ou" e `SecondaryButton` "Escolher ficheiro". A arrastar por cima: contorno `tinta` 1.5 sólido, fundo `realce`, texto "Largue para carregar {n} ficheiros". "Tirar foto" decide-se pela câmara do aparelho, não pela largura.
- **Ficheiros (`FileRow` numa caixa `folha`, régua `regua` 1, raio `controlo`):** ícone 18 (`image_outlined` / `picture_as_pdf_outlined`), nome em `corpo` numa linha com reticências (nome completo no tooltip e na leitura de ecrã), por baixo `registo` `tintaTenue`. Estados por ficheiro:
  - a reduzir: "A reduzir o tamanho (5,1 MB)…" + barra vazia; a enviar: "A enviar · 45%" + barra `AppStroke.etapa` 4 a `tinta` sobre `regua` (é a única barra contínua da app: mede bytes, não itens); ambos com `TextAction` "Cancelar". **Sem spinners** (regra: spinner só em botões).
  - carregado (só com confirmação do servidor): "JPG · 690 KB · ✓ Carregado" (+ "do seu dossiê" se reutilizado); ações `TextAction` "Substituir" (`swap_horiz`) e "Remover" (`delete_outline`).
  - falhou: ícone `error_outline` `erro`, "Não foi carregado: a ligação falhou." em `corpoPequeno` 600 `erro`; "Tentar novamente" (`refresh`) e "Remover".
  - Compacto: as ações descem para a linha de baixo, alinhadas com o nome. Padding vertical `s4` (o alvo de 48 já dá o ar, regra da DESIGN.md).
  - Por baixo da caixa: acrescentar outro ("Tirar foto" e "Escolher ficheiro" como `TextAction`, ou no desktop "Escolher ficheiro" + "também pode arrastar para aqui") e `registo` "{n} de 5". A 5: em vez disso, `corpoPequeno` `tintaMedia` "Máximo de 5 ficheiros por item. Para acrescentar outro, remova um."
- **Erros antes do envio** (2.1, 2.6, 2.7, 2.8): por cima dos controlos do item, mensagem de campo (`error_outline` + `corpoPequeno` 600 `erro`) com o nome do ficheiro: "{nome}: formato não suportado. Use PDF, JPG, PNG ou HEIC." / "{nome}: o PDF tem mais de 10 MB. Digitalize em menor qualidade ou envie fotos das páginas." / "{nome}: ficheiro demasiado grande (máximo 25 MB). Tire a foto de novo com menos resolução." / "{nome}: não foi possível ler esta foto. Tire-a de novo ou guarde-a como JPG." Nada fica a meio: o ficheiro recusado não aparece na caixa. A mensagem sai quando o cliente carrega outro ficheiro nesse item.
- **Sugestão do arquivo (4.1)**, no item, no lugar dos controlos: `InlineNotice` informativo (`realce`, ícone `history`): "Já tem este documento no seu dossiê." (600) + "{nome do ficheiro}, enviado a {data} no pedido de {tipo}. Confirme que continua válido antes de o usar." e, dentro do aviso, dois `SecondaryButton` iguais: "Usar este documento" / "Carregar outro" (é uma decisão do cliente sobre os seus dados: mesmo tamanho). "Carregar outro" troca o aviso pelos controlos normais; "Usar" põe o ficheiro na caixa com "do seu dossiê". Só itens de catálogo; itens acrescentados pelo mediador não têm sugestão.
- **Câmara negada:** aviso informativo no item (`no_photography_outlined`): "O navegador não deixou usar a câmara." + "Pode escolher fotos já tiradas em «Escolher ficheiro», ou permitir a câmara nas definições do navegador e tentar de novo.", com os controlos por baixo.
- **Dado:** campo `folha` com contorno `reguaForte` 1.5 e raio `controlo`, altura mínima `campo` 52, cresce até 6 linhas e depois faz scroll; **o texto do item é o rótulo** (ligado por `Semantics`, sem placeholder). Por baixo, `registo` `tintaTenue`: "A guardar…" → "✓ Guardado às 10:42" (1 s depois de parar de escrever); contador "912 / 1000" só a partir de 900 (passa a `erro` acima de 1000 e não guarda o excedente: "Encurte para 1000 caracteres."). Respondido = texto não vazio.
- **Condições particulares (4.2):** carregadas, a linha delas fica "Respondido · 1 ficheiro" + "Os 4 documentos abaixo ficam cobertos pelas condições particulares. Se remover este ficheiro, voltam a ser pedidos."; cada documento passa a "Coberto pelas condições particulares", sem controlos (os ficheiros que já tivessem ficam guardados mas não seguem; decisão 3 = A) e sai da contagem: "1 de 2 respondidos".
- **Progresso e Enviar:**
  - *Compacto e médio:* barra fixa da 002 (fundo `folha`, régua em cima). Compacto: linha 1 `corpoForte` "3 de 6 respondidos" + `ItemProgress` a encher o resto; linha 2 `PrimaryButton` "Enviar ao escritório" a toda a largura (56); razão por baixo. Médio: resumo + `ItemProgress` de 200 à esquerda, botão à direita com a razão por baixo.
  - *Largo:* sem barra. **Margem lateral** à direita da coluna (o resto da moldura, 352, `s48` de distância), fixa a `s24` do topo ao fazer scroll, com régua `regua` à esquerda: `rotulo` "O seu progresso"; "3 de 6" em serifa `titulo` (número tabular) + `corpo` `tintaMedia` "itens respondidos"; `ItemProgress` à largura; "Falta responder" + um `TextAction` (`chevron_right`) por item em falta, no máximo 3, e "e mais {n}" em `corpoPequeno`; cada um leva ao item e dá-lhe foco; `PrimaryButton` à largura; razão; "Antes de enviar, confirma numa janela o que vai seguir. Depois de enviar, já não pode alterar as respostas."
  - Razões do botão desativado: "Faltam {n} itens." / "Falta 1 item." / "Sem ligação. Pode enviar quando a ligação voltar." / "Espere que os ficheiros acabem de carregar." (com uploads em curso e o resto respondido).
- **Confirmar (5.3):** `ConfirmSheet` (folha inferior em compacto, diálogo 480 em médio/largo): "Enviar ao escritório {escritório}?" + "Vai enviar o pedido de {tipo}: {d} documentos ({f} ficheiros) e {i} dados." + "Depois de enviar, o escritório é avisado e passa a ver o que enviou. Já não pode alterar as respostas." Botões do mesmo tamanho: `PrimaryButton` "Enviar" e `SecondaryButton` "Rever antes" (compacto: empilhados, 56). A enviar: "A enviar…" com spinner no botão, "Rever antes" desativado, a folha não fecha até o servidor confirmar (duplo toque não envia duas vezes).
- **Enviado (5.3, 1.4):** a página fica em leitura: trilho "Etapa 2 de 4: Documentos enviados"; `InlineNotice` de sucesso (`check_circle_outline`) "Enviado ao escritório {escritório} a {data, hora}." + "O escritório foi avisado e já pode ver o que enviou. Não precisa de enviar nada por mensagem." (fica, não desaparece); "O que enviou" + `registo` "4 documentos · 2 dados"; itens "Enviado · 2 ficheiros" com os ficheiros (nome, tipo, tamanho, data) e um `TextAction` "Apagar" por ficheiro; dados como texto (`corpo`, selecionável); faixa de etapas com as 2 primeiras feitas. Sem barra nem margem.
- **Apagar do dossiê (4.3):** `ConfirmSheet`: "Apagar este documento do seu dossiê?" + "{nome}, carregado a {data}." + `rotulo` "Está usado em" e a lista com réguas ("{tipo}, {escritório}" + `registo` "Enviado a {data}" / "Por enviar") + "O ficheiro é apagado de vez. Nos pedidos já enviados, o escritório passa a ver «Removido pelo cliente»." Botões iguais: `DestructiveButton` "Apagar documento" / `SecondaryButton` "Cancelar".
- **Remover (etapa 1):** sem diálogo (é reversível: volta-se a carregar); o ficheiro sai com `ExitingList`. Se for o único sítio onde o ficheiro está usado, apaga-o do Storage (2.11); a leitura de ecrã anuncia "{nome} removido".
- **Acesso retirado:** carimbo "Acesso retirado" + data e a explicação da 002, mais "As respostas ficam guardadas no seu dossiê; se voltar a dar acesso, o pedido continua onde estava." e `SecondaryButton` "Ver com quem partilho". A lista mostra só o estado de cada item, sem ficheiros nem controlos (1.4).
- **Retirado ao enviar:** `InlineNotice` erro no topo "O pedido não foi enviado: o escritório {escritório} já não tem acesso aos seus dados." + "As respostas ficam guardadas no seu dossiê. Se voltar a dar acesso ao escritório, pode enviar o pedido." + "Ver com quem partilho"; o resto como acesso retirado.
- **Já enviado noutro aparelho:** a página passa a Enviado com `InlineNotice` informativo "Este pedido já foi enviado a {data, hora}. Está a ver o que foi enviado." (sem render; mesmo desenho do aviso de sucesso).
- **Falha ao enviar:** `InlineNotice` erro por cima da barra/margem, dentro do fluxo: "Não foi possível enviar. Nada mudou e as respostas estão guardadas. Tente de novo." + "Tentar de novo"; se o servidor encontrar um item em falta (5.2), "Falta responder a {item}." com ligação ao item, e o item fica com a linha de estado a `erro`.

### 3. Pedido do lado do mediador [mediador; evolução do ecrã 3b da 002; desktop e telemóvel]

- **Hierarquia:** 1.º tipo, cliente e "Documentos enviados" com a data; 2.º as respostas, item a item; 3.º mensagem, etapas.
- **Etapa 2+:** cabeça (título, "Para {cliente}" em `corpo` `tintaMedia`, quem criou, etiquetas, trilho etapa 2 + `registo` "Enviado a {data, hora}"); `MessageNote` "A sua mensagem"; secção **"Respostas"** + `registo` "4 documentos (8 ficheiros, 6,6 MB) · 2 dados"; nota "Não usou as condições particulares: enviou os documentos um a um." (ou "Enviou as condições particulares: os documentos ficam cobertos.") + "«Abrir» e «Descarregar» preparam uma ligação que vale 60 segundos."; grupos Documentos e Dados com o mesmo `ResponseItem` em leitura ("Enviado · 2 ficheiros"); cada ficheiro com `TextAction` "Abrir" (`open_in_new`, abre noutro separador) e "Descarregar" (`download_outlined`). Dados em `corpo` selecionável. Rodapé "Só leitura: as respostas não se alteram depois de enviadas."
  - A pedir a ligação: "Abrir" passa a "A preparar…" (`tintaTenue`, inativo; sem spinner). Ligação expirada (a página ficou aberta): `registo` com `schedule` "A ligação expirou." e "Abrir de novo".
  - Removido pelo cliente: ícone `delete_outline`, "Ficheiro apagado pelo cliente" + `registo` "A 30 nov 2026, 09:12. O ficheiro já não existe."; o item fica "Removido pelo cliente", sem ações.
- **Etapa 1 (6.5):** trilho etapa 1; aviso (`schedule`) `corpoForte` "Ainda não enviado" + "3 de 6 itens respondidos. Os ficheiros e as respostas aparecem aqui depois do envio; até lá são rascunho e não se mostram." + `ItemProgress` de `larguraFormulario` 400; depois a secção "Lista pedida" da 002. Nada respondido: "Ainda sem respostas" + "Nenhum item respondido. …". Frases neutras, sem género (decisão 4 = A).
- **Sino do mediador (6.1):** igual ao do cliente; notificação "{cliente} enviou o pedido de {tipo}" (`corpoForte` por ler), `registo` "Por ler · {data, hora}"; abre o pedido. Folha lateral 440 em médio/largo; ecrã inteiro com regresso "Clientes" em compacto.
- **Clientes e ficha (6.2):** sem desenho novo. A etapa 2 aparece pelo `StageTrack` da 002 com a palavra "Documentos enviados" (por baixo dos segmentos na coluna de 200, polimento N3 da 002: aplicar sempre por baixo nesta coluna).
- **Tamanhos:** largo e médio, coluna 640 como na 3b; compacto, empilhado, ações dos ficheiros na linha de baixo.

## Componentes novos e alterados (para o flutter-dev)

| Widget | Onde | Notas |
| --- | --- | --- |
| `ItemProgress` (novo) | `lib/core/widgets/` | N segmentos iguais (`s4` entre eles) de altura `AppStroke.etapa` 4, feitos a `tinta`, outros a `regua`; largura dada pelo pai (`colunaEtapa` 200, `larguraFormulario` 400 ou a largura disponível). Nunca sozinho: o texto "n de N" está sempre ao lado ou por cima. `Semantics`: "{n} de {N} itens respondidos" (segmentos excluídos). Itens cobertos não contam. |
| `ResponseItem` (novo) | `lib/features/requests/presentation/` | Estado (ícone 24) + texto + linha "natureza · estado" + filho de resposta. Modos: responder, leitura (cliente enviado), mediador. `Semantics` do estado: "Carta de condução, documento, respondido, 1 ficheiro". |
| `FileRow` / caixa de ficheiros (novo) | idem | Estados: a reduzir, a enviar (com %), carregado, falhou, leitura, a preparar, expirada, removido. Barra de bytes com `AppStroke.etapa`. Ações `TextAction` com o nome do ficheiro na leitura de ecrã ("Remover IMG_2041.jpg"). |
| `UploadControls` (novo) | idem | Dois `SecondaryButton` iguais (com câmara) ou zona de largar (desktop). A zona usa contorno tracejado `reguaForte` 1 (exceção do tracejado alargada, ver DESIGN.md). Razão por baixo quando desativado. |
| `ArchiveSuggestion` (novo) | idem | `InlineNotice` com dois `SecondaryButton` iguais dentro da caixa (regra das ações do aviso). |
| `ConfirmSheet` | existente | Variante com dois botões iguais e destrutiva (já existe a destrutiva). |
| `InlineNotice` | existente | Variante de sucesso (`check_circle_outline`, `realce`), já usada na 001. |
| `NotificationBell` / `NotificationsPanel` | existentes (002) | Passam a servir o mediador (linha da conta do mediador: nome, sino, Sair). |
| `RequestSheet` modo leitura | existente (002) | Continua na etapa 1 do mediador ("Lista pedida"). |
| `PageFrame.bottom` | existente | Barra do cliente: resumo + `ItemProgress` + botão; oculta em largo, onde a margem lateral a substitui. |

## Tokens

Nenhum novo. Usados: `AppColors` papel, folha, realce, tinta, tintaMedia, tintaTenue, regua, reguaForte, erro, veu, esqueleto; `AppStroke.etapa`, `fino`, `controlo`; `AppSize.larguraLeitura`, `larguraFormulario`, `colunaEtapa`, `icone`, `iconePequeno`, `alvoMinimo`, `alvoPrincipal`, `campo`, `dialogo`, `folhaLateral`; `AppRadius.controlo`, `superficie`; `AppSpace` s4 a s48. A margem lateral em largo é o resto da moldura (1040 − 640 − 48 = 352), sem token próprio.

## Responsividade por ecrã

| Ecrã | Compacto (< 640) | Médio (640 a 1100) | Largo (> 1100) | Folhas e diálogos | Teclado e foco |
| --- | --- | --- | --- | --- | --- |
| Os meus pedidos | Como na 002; Responder/Continuar 48 a toda a largura | Coluna 640, botão à direita | Idem na moldura | Notificações como na 002 | Sino, Sair, cada botão por ordem |
| Responder | Coluna toda; botões de envio empilhados; barra fixa: progresso numa linha + Enviar 56 + razão | Coluna 640; botões lado a lado; barra fixa com resumo à esquerda | Coluna 640 + margem lateral 352 fixa; zona de largar | Confirmar e Apagar: folha inferior (compacto), diálogo 480 (médio/largo) | Ordem: regresso, conta, Com quem partilho, cada item (controlos, ficheiros e as suas ações, campo), Etapas, Enviar. "Falta responder" leva o foco ao item. Enter no campo não envia; Esc fecha diálogos. Sem foco automático em compacto |
| Mediador | Empilhado; ações dos ficheiros na linha de baixo | Coluna 640 | Idem na moldura | Notificações: folha lateral 440 / ecrã inteiro | Abrir e Descarregar por ficheiro, pela ordem |

Escala 1.3: a barra fixa cresce (nunca corta o botão); a linha "3 de 6 respondidos" quebra e o `ItemProgress` passa para baixo dela; as ações dos ficheiros descem para a linha de baixo pela regra de `textoMinimo`.

## Matriz de estados

Ação principal entre parênteses. Offline: `OfflineBar` com "Sem ligação à internet. Pode continuar a escrever; carregar ficheiros e enviar ficam disponíveis quando a ligação voltar."

| Ecrã | Populado | Vazio | A carregar | Erro | Offline | Desativado | Sem permissão |
| --- | --- | --- | --- | --- | --- | --- | --- |
| Os meus pedidos | Por responder com progresso, enviados, retirado (Responder/Continuar) | Como na 002 | Como na 002 | Como na 002 | Como na 002 | n/a | Sessão terminada (001) |
| Responder | A meio: ficheiros a reduzir, a enviar, carregados, dado guardado (Enviar desativado com razão); tudo respondido (Enviar) | Nada respondido; sugestão do arquivo onde houver | Skeleton com a forma (título, 6 itens com bloco de controlo); por ficheiro "A reduzir…", "A enviar n%"; "A enviar…" no botão do diálogo | Formato, tamanho, HEIC, falha de upload (Tentar novamente), falha de envio (Tentar de novo), item em falta no servidor, retirado ao enviar, já enviado noutro aparelho, quota/servidor ("Não foi possível guardar o ficheiro agora. Tente mais tarde; as outras respostas estão guardadas.") | Escrever continua e guarda ao voltar; carregar, remover, usar do arquivo e Enviar desativados com razão; uploads em curso passam a "Falhou" | Enviar até tudo respondido ou coberto e sem uploads em curso | Pedido de outro cliente: "Pedido não encontrado" (002); acesso retirado: só estados; câmara negada: aviso + Escolher ficheiro |
| Enviado (cliente) | Aviso com hora, leitura, Apagar por ficheiro | n/a | Como acima | Apagar falhou: "Não foi possível apagar. O documento continua no seu dossiê. Tente de novo." | Faixa; Apagar desativado | n/a | Como acima |
| Mediador | Etapa 2 com respostas (Abrir, Descarregar) | Etapa 1: "Ainda sem respostas" | Skeleton com a forma; "A preparar…" por ficheiro | Não abriu o pedido (Tentar de novo); ligação expirada (Abrir de novo); "Não foi possível preparar o ficheiro. Tente de novo." | Faixa; Abrir e Descarregar desativados ("Sem ligação.") | Etapa 1: sem ficheiros nem texto | "Sem acesso" sem revelar existência; ficheiro removido pelo cliente |

## Motion

Tokens de `AppMotion`; com "reduzir movimento", tudo a 0 e corte seco. Nenhuma informação só no movimento.

| Elemento | Gatilho | Duração / curva |
| --- | --- | --- |
| Linha de ficheiro | Escolhido / tirado | Entra `lento` / `entrar` (`Entering`); sai `base` / `sair` (`ExitingList`) |
| Texto de estado do ficheiro ("A reduzir" → "A enviar" → "Carregado") | Muda | Cross-fade `rapido` / `mudar` |
| Barra de bytes | Progresso do upload | Segue os bytes, sem curva (não é decoração); 100% só com o servidor a confirmar |
| Ícone e linha de estado do item | Respondido / por responder / coberto | Cross-fade `base` / `mudar` |
| Segmento do `ItemProgress` | Item respondido | `regua` → `tinta` em `base` / `mudar`; o número muda em cross-fade `base` |
| Controlos dos itens cobertos | Condições particulares carregadas / removidas | Recolhem `base` / `sair` (altura + opacidade); voltam `base` / `entrar` |
| Sugestão do arquivo → controlos | "Carregar outro" / "Usar" | Cross-fade `base` / `mudar` com ajuste de altura |
| Mensagem de erro do item | Ficheiro recusado | `base` / `entrar` |
| Zona de largar | Arrastar por cima / sair | Contorno e fundo em `rapido` / `mudar` |
| "Guardado às…" | Gravado | Cross-fade `rapido` |
| Botão Enviar | Desativado ↔ ativo; "A enviar…" | `rapido` / `mudar` |
| Folha / diálogo de confirmação | Abrir / fechar | Folha `lento` / `entrar`; diálogo `base` com escala `escalaDialogo`; fecha `base` / `sair` |
| Passagem a Enviado | Servidor confirma | Controlos e barra saem `base` / `sair`; aviso entra `base` / `entrar`; segmento 2 do trilho e da faixa a `tinta` em `base` / `mudar`. Foco no aviso |
| Ficheiro apagado | Confirmado | Sai com `ExitingList` |
| "Falta responder" (largo) | Ir ao item | Scroll `lento` / `mudar` até ao item e foco no 1.º controlo; com reduzir movimento, salto seco |
| Skeletons | A carregar | `pulsar` 1200, mínimo 0.55 |

## Copy final (resumo; o texto exato está acima e nos renders)

- Estados de item: "Por responder", "A carregar {n} ficheiro(s)", "Respondido", "Respondido · {n} ficheiro(s)", "Coberto pelas condições particulares", "Enviado · {n} ficheiro(s)", "Removido pelo cliente". Estados de ficheiro: "A reduzir o tamanho ({tamanho})…", "A enviar · {n}%", "Carregado", "Não foi carregado: a ligação falhou." / "…: sem ligação.", "A preparar…", "A ligação expirou."
- Ações: "Tirar foto", "Escolher ficheiro", "Arraste o ficheiro para aqui, ou", "Largue para carregar {n} ficheiros", "Substituir", "Remover", "Cancelar", "Tentar novamente", "Usar este documento", "Carregar outro", "Enviar ao escritório", "Enviar", "Rever antes", "Apagar", "Apagar documento", "Abrir", "Abrir de novo", "Descarregar", "Ver com quem partilho", "Responder", "Continuar".
- Notificação do mediador: "{cliente} enviou o pedido de {tipo}" (sem dados de saúde; o tipo "Saúde" é só o nome do seguro).

## Acessibilidade (verificar na implementação)

- Cada item é um grupo com nome ("Carta de condução, documento, respondido, 1 ficheiro"); o campo de um Dado tem como rótulo o texto do item.
- Progresso: live region educada "3 de 6 itens respondidos" quando muda; upload: "A enviar IMG_2041.jpg, 45%" anunciado a cada 25%, não a cada byte.
- Erros por ficheiro com `role=alert`; a razão do botão desativado ligada ao botão.
- Contraste: só pares já aprovados; `tintaTenue` nunca sobre `realce` em texto essencial (na sugestão, o texto é `tinta`).
- Alvos: todos os botões e ações ≥ 48; Enviar 56 em compacto e médio.

## Decisões do gate 2, 1.ª volta (fechadas a 2026-11-29: A em todas)

1. Estado do item: "Por responder" / "Respondido" e "Carregado" no ficheiro; "Enviado" só para o envio ao escritório.
2. Apagar do dossiê: "Apagar" por ficheiro nos pedidos já enviados, com "Está usado em".
3. Documentos já carregados quando entram as condições particulares: ficam escondidos e não seguem; voltam se as condições forem removidas.
4. Texto do mediador sem género ("Ainda não enviado", "Enviado a {data}", "A sua mensagem").
5. "Remover" sem diálogo na etapa 1.

## Renders

Índice e comando em `renders/README.md`. 84 PNG (com `antes-depois/`): os ecrãs do cliente nos três tamanhos (alguns estados só no tamanho onde existem: câmara negada no telemóvel, arrastar no desktop), o mediador em desktop e telemóvel, e o storyboard `fluxo-1-responder.png`. Os goldens do Modo 2 cobrem escala 1.3 e 320.

## Teste de cara de IA (renders)

0 sinais: sem widgets Material por defeito, sem grelha de cartões (a única superfície é a das condições particulares, que representa um documento, e as caixas de ficheiros), sem gradientes, sem emoji, fontes do projeto, sem hero, sem spinners em listas (só no botão do diálogo), copy concreta.

## Gate 2, 1.ª volta: o que mudou (2026-11-29)

Rejeição do Henrique: "faltam separações entre as coisas; as mensagens e os títulos não se distinguem do resto, que é informação". Resposta: a regra geral "Hierarquia e separação" em `docs/design/DESIGN.md` (cinco níveis, cada um com tratamento exclusivo) e o token `AppStroke.seccao` = 2. Aplicada a todos os ecrãs da 003:

- Identificação por baixo do título passou de `corpoForte` 17/600 para `corpo` 17/400 `tintaMedia`; "Enviado por … / data" juntou-se numa linha.
- Mensagem do mediador passou de rótulo + `corpo` solto no papel para `MessageNote` (fundo `folha`, barra `cartolina` 4, data no cabeçalho).
- Avisos: a 1.ª linha passou a `corpoForte`; ficam sempre logo depois da cabeça (acesso retirado deixou de ser carimbo + parágrafo solto e passou a aviso com ação).
- Secções ("O que lhe pedem", "Respostas", "Etapas", e as quatro de Os meus pedidos) ganharam a régua de 2 a `tinta`, título a `s16`, conteúdo a `s24`.
- A lista de resposta passou a viver numa folha de trabalho; em compacto sangra até às bordas. Caixas internas passaram de `folha` a `papel`.
- Itens: padding de 16 para 24; "3 de 6 respondidos" deixou de se repetir ao lado do título da secção (fica na frase, na barra e na margem).
- Os meus pedidos: o nome do tipo nas linhas desceu de `subtitulo` (serifa 21) para `corpoForte`, para não competir com os títulos de secção.
- Margem lateral (largo): "Falta responder" mostra no máximo 3 itens + "e mais {n}".

Antes e depois em ecrãs da 002 (só renders, o código não muda nesta feature): `renders/antes-depois/comparar-002-pedido-cliente.png` e `comparar-002-ficha.png`; e o da 003: `comparar-003-responder.png`. Os ecrãs da 001/002 adaptam-se à regra quando forem tocados (ou numa tarefa de polimento própria, a decidir pelo lead).

## Polimento (modo 2)

> Tarefa 6 do `04-plan.md`, 2026-11-30. Goldens da app real em `test/design_review/003_responde_pedido/goldens/` (74 PNG; gerar com `flutter test --update-goldens --tags design-review test/design_review/003_responde_pedido`; fora da regressão). Fixtures desta secção "Fixtures" (`review_helpers.dart`: Automóvel com condições, 4 documentos e 2 dados, a meio com IMG_2041 a 45% e IMG_2042.HEIC a reduzir). Tamanhos: 390, 768, 1280, 320 e escala 1.3 em 390 e 1280; desktop com plataforma macOS (sem câmara, zona de largar, como no navegador do PC). Comparado com `renders/` e com a regra "Hierarquia e separação". Nada em `lib/` foi alterado: cada item diz o ficheiro dono, para o flutter-dev.
> Teste de cara de IA: passa (0 sinais).

### O que bate com os renders

- Os meus pedidos: aviso com `corpoForte`, quatro secções com régua `seccao` e `subtitulo` + contagem, nome do tipo em `corpoForte`, "3 de 6 itens respondidos" + `ItemProgress`, Responder/Continuar, enviados com trilho e "Enviado a 28 nov 2026, 18:20", "Os documentos que enviar ficam no seu dossiê.". 320 e 1.3 sem cortes; separador inteiro.
- Responder (telemóvel): cabeça, `MessageNote`, "O que lhe pedem" + "Faltam 3 de 6 itens.", notas de apoio, folha de trabalho a sangrar, caixa das condições em `papel`, `ResponseItem` com ícone 24 + "Documento · Respondido · 1 ficheiro", `FileRow` a enviar com barra de bytes e a reduzir sem spinner, sugestão do arquivo com dois botões iguais dentro do aviso, erros por ficheiro a `erro`, "Falhou" com Tentar novamente, condições a cobrir 4 documentos ("Falta 1 de 2 itens."), barra fixa com progresso e razão; a 1.3 o `ItemProgress` desce para baixo de "3 de 6 respondidos" como pedido. Confirmar em folha inferior com botões de 56 empilhados. Enviado com aviso de sucesso, trilho etapa 2 e "Apagar" por ficheiro.
- Mediador: etapa 2 igual ao render (Respostas + `registo`, nota dos 60 s, Abrir/Descarregar, "Ficheiro apagado pelo cliente", "Só leitura…"); etapa 1 com "Ainda não enviado" + `ItemProgress`; sino na linha da conta (320: só ícone + contador), folha lateral 440 e ecrã inteiro com o sino "aberto" a `cartolina`.
- `ExitingList` (pendente M9 da 002): **verificado**. Com a página inteira na janela, `novo-pedido-tirar-80-desktop` mostra "Coberturas pretendidas" a recolher (texto já transparente, a linha com 70 em vez de 57 de altura, "1 item tirado" já escrito). Na 003, `responder-remover-um-100-telemovel` mostra "DUA verso.jpg" a recolher dentro da caixa. O defeito está só no último ficheiro de um item (M5).

### Crítico

| # | Ecrã | O que está diferente | Ficheiro dono | Correção proposta |
| --- | --- | --- | --- | --- |
| C1 | Responder, largo (`responder-desktop`, `-ficheiros-desktop`, `-inicio-desktop`) | A margem lateral não fica fixa: ao descer até aos itens, "O seu progresso", "Falta responder" e **"Enviar ao escritório" saem da janela** e, em largo, não há barra fixa. A ação principal só se vê no topo da página. Causa: `StickyAside` lê `PrimaryScrollController.maybeOf(context)`, que o Flutter só liga aos scrolls em Android/iOS; num navegador de PC (`defaultTargetPlatform` = Windows/macOS/Linux) fica sem controlador e o deslocamento é 0. Os widget tests correm como Android e não o apanham. | `lib/features/client_requests/presentation/respond_bar.dart` (`StickyAside`) | Ouvir a posição do scroll que contém a margem (`Scrollable.maybeOf(context)?.position`) em vez do `PrimaryScrollController`, ou receber o `ScrollController` do `PageFrame`. Teste em `test/features/client_requests/` com `debugDefaultTargetPlatformOverride = TargetPlatform.windows`: depois de descer 800, o botão continua dentro da janela a `s24` do topo. |
| C2 | Todos os diálogos em médio/largo (`responder-confirmar-desktop`; também `retirar-acesso-desktop` da 001) | A superfície do diálogo não é `folha`: fica cinzenta (#E2E1DD), com uma faixa clara de 8 no topo. A `AppShadow.superficie` está num `DecoratedBox` **dentro** do `Material` recortado, e uma `BoxShadow` pinta também por baixo da própria caixa: os 12% de `tinta` cobrem o fundo, deslocados 8 para baixo. Está assim desde a 001 em todas as confirmações. | `lib/core/widgets/confirm_sheet.dart` (`showGeneralDialog`, `pageBuilder`) | Sombra por fora: `DecoratedBox(decoration: BoxDecoration(borderRadius: superficieBorda, boxShadow: AppShadow.superficie), child: Material(color: folha, borderRadius, clipBehavior: antiAlias, child: …))`. Regra nova em DESIGN.md ("A sombra nunca pinta a superfície"). |

### Médio

| # | Ecrã | O que está diferente | Ficheiro dono | Correção proposta |
| --- | --- | --- | --- | --- |
| M1 | Os meus pedidos, médio e largo (`meus-pedidos-desktop`, `-tablet`) | Na folha "Por responder", o texto fica a 9 da borda da folha (render: 24). `WorkSheet(vertical: s8)` aplica o valor aos quatro lados (`EdgeInsets.all`) em médio/largo; em compacto já só é vertical. | `lib/core/widgets/work_sheet.dart` | `EdgeInsets.symmetric(horizontal: AppSpace.s24, vertical: vertical ?? AppSpace.s24)`. |
| M2 | Responder, médio (`responder-tablet`) | Na barra fixa, "Enviar ao escritório" fica a meio (x 364 a 567) e a razão à esquerda dele; no render o botão encosta à direita da coluna (672) e a razão alinha à direita por baixo dele. | `lib/features/client_requests/presentation/respond_bar.dart` (`RespondSummaryBar`, médio) | Resumo + `ItemProgress` 200 num `Expanded` à esquerda; botão e razão numa coluna com `CrossAxisAlignment.end`, à direita. |
| M3 | Responder enviado e acesso retirado (`responder-enviado-*`) | A lista em leitura continua dentro da folha de trabalho, com as caixas de ficheiros em `papel`. A regra diz que só o que se preenche vive na folha; no render a lista enviada está no `papel` e cada caixa de ficheiros é `folha` com régua (como no mediador). | `lib/features/client_requests/presentation/respond_view.dart` (`_asked`) e `file_row.dart` (`FileBox`) | `WorkSheet` só em `_Mode.respond`; nos outros modos a coluna dos grupos vai direta no papel e o `FileBox` em leitura usa fundo `folha`. |
| M4 | Pedido do mediador (`mediador-*`) | "Para Maria do Carmo Figueiredo" está em `corpoForte` (17/600): compete com o título e com os nomes dos itens. A regra (nível 1) e o render pedem `corpo` `tintaMedia`. | `lib/features/mediator/presentation/mediator_request_page.dart` (linha do `RequestCopy.forClient`) | `AppType.corpo.copyWith(color: AppColors.tintaMedia)`. |
| M5 | Remover o último ficheiro de um item (`responder-remover-ultimo-0-telemovel`, `-100-`) | No 1.º frame a caixa já desapareceu e os botões "Tirar foto / Escolher ficheiro" já estão lá; o `ExitingList` não chega a animar porque a `FileBox` sai da árvore quando fica vazia, e fica um buraco de ~90 a fechar por baixo dos botões. Com mais ficheiros na caixa a saída funciona. As linhas novas também entram a seco (a tabela de motion pede `Entering` `lento` / `entrar`). | `lib/features/client_requests/presentation/respond_view.dart` (`_docAnswer`) | A troca caixa ↔ controlos vazios num `AnimatedSize` + cross-fade `base` / `mudar` (a caixa só sai depois de a última linha recolher); linhas de ficheiro novas envolvidas em `Entering`. Com "reduzir movimento", corte seco. |
| M6 | Responder a carregar (`responder-a-carregar-*`) | O skeleton são 6 linhas genéricas iguais; o render (e a matriz) pedem a forma da página: título, 2 linhas da cabeça, bloco do progresso e itens com quadrado 24 + 2 linhas + bloco de controlo. Além disso, no colofão a frase sem sessão ("O dossiê dos seus seguros…") aparece em cross-fade por cima de "Dossiê de Maria…"; a regra é só o wordmark até o perfil chegar. | `respond_view.dart` / `client_request_page.dart` (skeleton); quem passa o perfil ao `Colophon` no frame do cliente (`lib/features/notifications/presentation/client_frame.dart` ou `page_frame.dart`) | Skeleton próprio com a forma (blocos `esqueleto`, `pulsar`). Colofão: enquanto a sessão do cliente não tem nome, linha de identidade vazia (só wordmark), nunca a frase sem sessão. |
| M7 | Responder offline (`responder-offline-telemovel`) | A faixa diz "Pode ver o que está no ecrã; as alterações ficam bloqueadas até a ligação voltar", mas escrever continua e grava ao voltar. Duas frases que se contradizem (o M5 da 002, agora noutro ecrã). | `respond_view.dart` / `client_request_page.dart` (`OfflineBar.message`) | "Sem ligação à internet. Pode continuar a escrever; carregar ficheiros e enviar ficam disponíveis quando a ligação voltar." (matriz de estados). |
| M8 | Mediador, etapa 1 (`mediador-por-enviar-*`, `-sem-respostas-*`) | O aviso "Ainda não enviado" vem depois da mensagem; a regra põe os avisos logo a seguir à cabeça e a mensagem a seguir (como no Responder do cliente). | `mediator_request_page.dart` | Ordem: cabeça, aviso (`s32`), `MessageNote` (`s32`), Lista pedida. |

### Menor

| # | Ecrã | O que está diferente | Ficheiro dono | Correção proposta |
| --- | --- | --- | --- | --- |
| m1 | Os meus pedidos, compacto | O `ItemProgress` ocupa a largura toda (358) e "Pedido a…" desce para outra linha; o render usa `colunaEtapa` 200 e a data ao lado da contagem. | `lib/features/client_requests/presentation/my_requests_page.dart` | `ItemProgress` sempre com largura `colunaEtapa`; contagem e data num `Wrap` (`s8`). |
| m2 | Responder, grupo Documentos | "Documentos 5": a contagem soma a caixa das condições; render "4" (as condições são alternativa, não um documento pedido). | `respond_view.dart` (`_group`) | Contar só `docs.length`. |
| m3 | Responder, notas de apoio | "Com quem partilho" está numa linha própria, recuado 4 em relação ao texto e com ~36 de ar a mais (alvo 48); no render vem logo a seguir à frase. | `respond_view.dart` (`_support`) | Alinhar com o texto da nota (sem recuo próprio do `TextAction`) e alvo de 48 sem padding vertical extra (regra "o alvo não soma ao espaço"). |
| m4 | Dado já respondido ao abrir | Sem "✓ Guardado às 10:42" (só aparece depois de escrever); o render mostra-o a partir de `textUpdatedAt`. | `lib/features/client_requests/presentation/data_answer_field.dart` | Estado inicial "Guardado às {hora de text_updated_at}" quando há texto do servidor. |
| m5 | Margem lateral, "Falta responder" | Ordem pela posição (DUA, Coberturas, Fotografias); a página mostra Documentos e depois Dados, por isso o render lista DUA, Fotografias, Coberturas. | `respond_view.dart` (`_missingItems`) | Ordenar como os grupos: documentos e depois dados. |
| m6 | Ficheiros em leitura | Cliente enviado: "29 nov 2026" sem hora (render e mediador: "29 nov 2026, 10:51"). Mediador em compacto: a hora parte sozinha para a linha de baixo. | `respond_view.dart` (`_readAnswer`); `lib/features/mediator/presentation/request_responses.dart` | `AppDates.dateTime` nos dois; a data e a hora unidas por espaço não separável, para partirem juntas. |
| m7 | Responder, acesso retirado | Ícone `info_outline` e "já não tem acesso a este pedido."; render e copy aprovada: ícone `undo` e "já não vê este pedido nem os seus dados." + "As respostas ficam guardadas no seu dossiê. Se voltar a dar acesso, o pedido continua onde estava." | `respond_copy.dart` / `respond_view.dart` | Copy e ícone do render. |
| m8 | Os meus pedidos, acesso retirado | "Criado a 20 nov 2026, 16:40" numa linha por baixo do carimbo; render "Pedido a 20 nov 2026" ao lado do carimbo, como nas outras secções. | `my_requests_page.dart` | Mesma linha de data das outras secções (`registo` "Pedido a {data}", `Wrap` com o carimbo). |

### 2.º ciclo (2026-11-30): estado depois das correções

Goldens regenerados pelo flutter-dev (commit `4404ad1`), revistos em PNG. O `responder-a-carregar-*` estava a ser tirado a 50 ms, a meio do fade `base` da porta de sessão para o pedido (as duas páginas sobrepostas, dois colofões); o teste passou a tirar a 600 ms (`client_review_test.dart`) e só esses 2 PNG foram regenerados.

| # | Estado | Como se confirmou |
| --- | --- | --- |
| C1 | Resolvido | `responder-desktop`: com a página descida até aos itens, "O seu progresso" está a 24 do topo da janela, "Falta responder" e "Enviar ao escritório" (342 a 398) visíveis. |
| C2 | Resolvido | `responder-confirmar-desktop` e `retirar-acesso-desktop` (001): superfície `folha` de ponta a ponta, sem faixa clara no topo; a sombra fica só por fora, 8 por baixo. |
| M1 | Resolvido | Folha "Por responder" com o texto a 24 da borda (`meus-pedidos-desktop` da 002 e 003). |
| M2 | Resolvido | `responder-tablet`: botão encostado à direita da coluna (x 469 a 672), "Faltam 3 itens." alinhado à direita por baixo; resumo e `ItemProgress` 200 à esquerda. |
| M3 | Resolvido | `responder-enviado-tablet` e `-completo-telemovel`: a lista enviada está no `papel` sem folha de trabalho; cada `FileBox` é `folha` com régua, como no mediador. |
| M4 | Resolvido | "Para Maria do Carmo Figueiredo" em `corpo` `tintaMedia`. |
| M5 | Resolvido | `responder-remover-ultimo-100`: a linha recolhe dentro da caixa (altura a fechar, texto já transparente) antes de a caixa sair; `Entering` nas linhas novas confirmado no código (`respond_view.dart`, sem golden). Ver n2. |
| M6 | Resolvido | `responder-a-carregar-*` (regenerados): título, 2 linhas da cabeça, bloco do progresso e 3 itens com quadrado 24 + 2 linhas + bloco de controlo; colofão só com o wordmark. Ver n3. |
| M7 | Resolvido | Faixa com o texto da matriz de estados. |
| M8 | Resolvido | `mediador-por-enviar-*`: cabeça, aviso "Ainda não enviado" + `ItemProgress`, `MessageNote`, "Lista pedida". |
| m1 | Resolvido | `ItemProgress` de 200 em compacto; contagem e "Pedido a…" na mesma linha quando cabe (Saúde parte, como esperado). |
| m2 | Resolvido | "Documentos 4". |
| m3 | Aceite | "Com quem partilho" alinhado com o texto da nota (x 58 no tablet, era 54) e com menos ar; continua numa linha própria, que é a do alvo de 48. Passa a desvio aceite. |
| m4 | Resolvido | "✓ Guardado às 10:42" ao abrir. |
| m5 | Resolvido | DUA, Fotografias, Coberturas. |
| m6 | Resolvido | Data e hora juntas em leitura, cliente e mediador. Ver n1. |
| m7 | Resolvido | Ícone `undo`, copy aprovada e "Ver com quem partilho". |
| m8 | Resolvido | "Pedido a 20 nov 2026" ao lado do carimbo. |

001/002 regenerados: o colofão com sessão não mudou ("Dossiê de Maria do Carmo Figueiredo" + registo, igual pixel a pixel na zona); as diferenças nos ecrãs do mediador são o sino novo na linha da conta e a palavra da etapa por baixo dos segmentos na coluna de 200 da ficha (N3 da 002, pedido nesta spec). Nada piorou.

Novos (menores, nenhum bloqueia):

| # | Ecrã | O que está diferente | Ficheiro dono | Correção proposta |
| --- | --- | --- | --- | --- |
| n1 | Ficheiros em leitura, compacto (`responder-enviado-completo-telemovel`, `mediador-pedido-enviado-completo-telemovel`) | A linha "JPG · 820 KB ·" acaba com o separador e a data desce sozinha: um "·" pendurado no fim da linha. | `file_row.dart` (linha de `registo` em leitura) | Partir antes do separador: o "· " vai colado ao segmento seguinte (espaço não separável depois do ponto), ou em compacto a data vai numa linha própria sem separador. |
| n2 | Remover o último ficheiro (`responder-remover-ultimo-0`) | No 1.º frame o contador já diz "0 de 5" com a linha ainda inteira na caixa. | `respond_view.dart` (`_docAnswer`) | Contador a partir das linhas visíveis, ou trocar junto com o cross-fade da linha de estado. Cosmético (200 ms). |
| n3 | Entrada a frio por link no pedido | A porta de sessão (`SessionGatePage`) usa `Colophon.signedOut`: durante o fade `base` para o pedido vê-se a frase sem sessão e dois colofões a alturas diferentes. Dentro da app (vindo de Os meus pedidos) não acontece. | `lib/features/auth/presentation/session_gate_page.dart` | Na porta, `Colophon()` só com o wordmark (ainda não se sabe se há sessão; a frase é dos ecrãs sem sessão). |

### Veredicto do design da 003

**Aprovado com ressalvas.** Os 2 críticos, os 8 médios e os 8 menores do 1.º ciclo estão resolvidos (m3 passou a desvio aceite). Ficam n1, n2 e n3, menores e independentes: podem ir numa tarefa de polimento pequena (sonnet) ou com a próxima feature que toque nestes ficheiros.

### Desvios aceites

- "Com quem partilho" numa linha própria por baixo da nota de quem vê, alinhado com o texto (m3): o alvo de 48 não cabe no fim da frase sem a partir mal a 390.
- Desktop: "Escolher ficheiro" na mesma linha de "Arraste o ficheiro para aqui, ou" (render: por baixo). Poupa ~60 por item vazio e lê-se como uma frase.
- Caixa de ficheiros em compacto com "Tirar foto / Escolher ficheiro" e "1 de 5" em duas linhas a 320: é a regra de `textoMinimo`.
- Texto de estado do item ("2 ficheiros" → "1 ficheiro") em cross-fade sobreposto durante 200 ms: é o que a tabela de motion pede; nenhum frame parado o mostra.
