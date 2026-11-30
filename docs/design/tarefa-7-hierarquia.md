# Tarefa 7: a regra "Hierarquia e separação" nos ecrãs da 001 e da 002

> Designer, 2026-11-30. Decisão do Henrique de 29/11 (opção B). Fonte da regra: `docs/design/DESIGN.md`, secção "Hierarquia e separação". Antes/depois de referência: `docs/features/003-responde-pedido/renders/antes-depois/`.
> Classificação: **refinamento**. A identidade fica igual: não mexemos em fluxos, cores, tokens nem copy, só no nível de cada elemento, nos espaços e nos widgets já criados na 003. **Nenhum token novo.**
> Dono do código: flutter-dev (sonnet). Dono deste ficheiro, do `DESIGN.md` e dos goldens de `test/design_review/`: designer.

## 0. Como ler e aplicar

- **P1** = viola a regra de forma visível (tem de entrar). **P2** = ajuste fino (entra se não complicar; se ficar de fora, diz-se no handoff).
- Cada mudança diz o ficheiro, o que está e o que passa a estar. Os números de linha são os de hoje (commit `924053c`) e servem só para encontrar o sítio.
- Ecrãs adaptados na 003 (não se mexe): **Os meus pedidos** (`my_requests_page.dart`), **Pedido do cliente / Responder** (`client_request_page.dart`, `respond_view.dart`) e **Pedido do lado do mediador** (`mediator_request_page.dart`, `request_responses.dart`). Os goldens `meus-pedidos-*`, `pedido-cliente-*` e `pedido-mediador-*` da pasta 002 já mostram a versão da 003.

### Convenções que valem para todas as entradas (tiradas do que a 003 implementou)

1. **Cabeça (nível 1):** título → `s8` → identificação em `corpo` `tintaMedia` → `s4` a `s8` → quem e quando (`corpoPequeno` `tintaMedia` + `registo`) → `s16` → estado (carimbo ou trilho). Como em `respond_view.dart` `_head` e `mediator_request_page.dart`.
2. **Avisos (nível 2):** o primeiro aviso fica a `s32` do fim da cabeça. Um aviso de uma só frase continua em `corpo` (é o que o `InlineNotice` faz sem `detail`); quando tem "o que aconteceu" e "o que fazer", usa `message` (`corpoForte`) + `detail` (`corpoPequeno`). Não se reescreve copy nesta tarefa para partir frases.
3. **Secção (nível 3):** sempre `SectionHeader` (`lib/core/widgets/section_header.dart`), nunca um `Text(..., style: AppType.subtitulo)` solto. `s48` antes da régua. Depois do título:
   - conteúdo que começa por uma `RuledList` com régua de topo: `s16` até essa régua (o padding da linha completa os `s24`), como o `_Group` de `my_requests_page.dart`;
   - conteúdo que começa por texto ou por cabeçalho de colunas: `s24`;
   - nota de apoio: `s12` por baixo do título, em `corpoPequeno` `tintaMedia`, e depois `s16`/`s24` como acima.
   - Quando uma secção está vazia, **não** se põe `AppRule()` por baixo da `SectionHeader` (seria régua dupla).
4. **Linha (nível 5):** nome em `corpoForte`, nunca em `subtitulo`. A tabela tipográfica do `DESIGN.md` foi corrigida nesta tarefa para dizer isto (`subtitulo` deixou de listar "nome do escritório numa linha de lista").
5. **Estado vazio:** título em `corpoForte`, explicação em `corpo` `tintaMedia` a `s8` (como Os meus pedidos e Com quem partilho). Nunca `subtitulo`: a serifa fica para título e secções.
6. **Área de trabalho:** só leva `WorkSheet` quando a página mistura leitura e trabalho. Páginas que são só um formulário (Entrar, Recuperar, Link expirado, Criar/Definir palavra-passe, Novo pedido) já são, inteiras, a área de trabalho: os campos já são `folha` e a barra fixa já tem `folha` + régua. Não se embrulham numa folha (seria folha sobre folha). Folhas laterais e diálogos também não mudam.

---

## 1. Ecrãs, violações e mudanças

### 1.1 Entrar (001)
`lib/features/auth/presentation/entry_page.dart` · golden `001_fundacao/goldens/entrar-desktop.png`, `entrar-erro-*`

Cumpre: título, formulário, ação principal cheia, alternativa do link separada por régua com frase-chave em `corpoForte` + apoio em `corpoPequeno`.

| # | P | Mudança |
| --- | --- | --- |
| E1 | P2 | Aviso "sessão terminada" (`AuthCopy.sessionEnded`, l. 142): `Padding(top: AppSpace.s24)` passa a `AppSpace.s32` (nível 2 a `s32` da cabeça). O `SizedBox(height: s24)` antes do formulário (l. 151) fica. |

### 1.2 Recuperar palavra-passe (001)
`lib/features/auth/presentation/forgot_password_page.dart` · golden `recuperar-desktop.png`

| # | P | Mudança |
| --- | --- | --- |
| R1 | P2 | A frase por baixo do título (`AuthCopy.recoverHelp`, l. 93 a 96) é a identificação da página: passa de `corpoPequeno` `tintaMedia` para `corpo` `tintaMedia`. O espaço título → frase passa de `s16` para `s8`: tira o `SizedBox(height: s16)` da l. 63 e põe `s8` antes do `ListenableBuilder`; no estado "enviado" (`SentNotice`) o aviso fica então a `s8` do título, por isso nesse ramo acrescenta `s24` antes do `SentNotice` (fica a `s32`). Frase → campo continua `s16`. |

### 1.3 Link expirado (001)
`lib/features/auth/presentation/expired_link_page.dart` · golden `link-expirado-desktop.png`

| # | P | Mudança |
| --- | --- | --- |
| L1 | P2 | Nos dois ramos (`linkInvalidPassword` l. 73 e `linkInvalidClient` l. 101): a frase por baixo do título passa de `AppType.corpo` (tinta) para `AppType.corpo.copyWith(color: AppColors.tintaMedia)`, e o espaço título → frase de `s16` para `s8`. O resto (campo, botão, nota final em `corpoPequeno` `tintaMedia`) cumpre. |

### 1.4 Criar palavra-passe (cliente, 001)
`lib/features/auth/presentation/create_password_page.dart` · golden `criar-palavra-passe-desktop.png`

Cumpre (identificação em `corpo` `tintaMedia` a `s8`, regras como lista de verificação, "Agora não" do mesmo tamanho).

### 1.5 Definir palavra-passe (mediador convidado / recuperação, 001)
`lib/features/auth/presentation/set_password_page.dart` · sem golden

| # | P | Mudança |
| --- | --- | --- |
| D1 | P2 | Na frase de convite (l. 90 a 99), o nome do escritório deixa de ter `TextSpan(style: AppType.corpoForte)`: fica tudo em `corpo` `tintaMedia` (a identificação nunca em `corpoForte`). O `semanticsLabel` não muda. |

### 1.6 Porta de sessão e erro de configuração
`session_gate_page.dart`, `lib/app/config_error_app.dart` · sem golden

Fora do âmbito: não têm conteúdo hierárquico (papel + colofão; ecrã técnico).

### 1.7 Consentimento (cliente, 001)
`lib/features/consent/presentation/consent_page.dart` · goldens `consentimento-desktop.png`, `consentimento-telemovel.png`, `consentimento-aceite-telemovel.png`

Hoje: "pede acesso aos seus dados" em `corpoForte` logo por baixo do nome do escritório compete com o título; "Texto completo" é um `rotulo` de 14, o mesmo peso de um cabeçalho de coluna, para a divisão principal da página.

| # | P | Mudança |
| --- | --- | --- |
| C1 | P1 | Cabeça (l. 270 a 281): `Text(ConsentCopy.requestsAccess, style: AppType.corpoForte)` passa a `AppType.corpo.copyWith(color: AppColors.tintaMedia)`, com `SizedBox(height: AppSpace.s8)` entre o nome e esta linha (hoje 0). Continua dentro do mesmo `Semantics(header: true, label: ...)`. |
| C2 | P1 | "Texto completo" (l. 312 a 316): o `Semantics(header) + Text(rotulo)` passa a `const SectionHeader(title: ConsentCopy.fullText)`; o `s48` antes fica; o espaço até ao `ConsentTextView` passa de `s16` para `s24` (começa por texto). |
| C3 | P2 | Quem e quando (l. 289 a 292): "Enviado por {mediador}" passa a um `Wrap(spacing: s12, runSpacing: s4)` com o texto atual (`corpoPequeno` `tintaMedia`) e `Text(ConsentCopy.requestedOn(grant.createdAt), style: AppType.registo)`. Espaço identificação → esta linha: `s4` (hoje `s8` do título). Se `mediatorName` for nulo, a linha fica só com a data. Copy já existe. |
| C4 | n/a | Cumpre e fica: resumo com ícones (conteúdo da decisão, a `s32`), barra fixa em `folha` + régua com Recusar/Aceitar iguais, bloco de resultado no sítio da decisão (substitui a barra, por isso fica junto do resumo e não sobe para a cabeça). `_ConsentSkeleton` não muda. |

### 1.8 Com quem partilho (cliente, 001; inclui "A sua conta")
`lib/features/consent/presentation/client_home_page.dart`, `lib/features/auth/presentation/client_account_section.dart` · goldens `com-quem-partilho-desktop.png`, `com-quem-partilho-telemovel.png`, `acesso-retirado-telemovel.png`, `com-quem-partilho-vazio-telemovel.png`

Hoje: cinco tratamentos para quatro níveis. O bloco "À espera da sua resposta" tem título em serifa 21 dentro de uma caixa `realce` (parece secção e aviso ao mesmo tempo); a frase-resumo "Partilha os seus dados com 1 escritório." em `corpoForte` está solta entre o bloco e a lista; "Com acesso" / "Sem acesso" são `rotulo` de 14 (nível de grupo) mas são as divisões principais da página; e o nome do escritório em cada linha está em `subtitulo` (serifa 21), mais forte do que os próprios cabeçalhos. "A sua conta" é `subtitulo` sem régua.

| # | P | Mudança |
| --- | --- | --- |
| P1a | P1 | **Cabeça.** A frase-resumo `ConsentCopy.summary(active.length)` sai do `_body` (l. 325 a 326) e passa para logo por baixo do título, a `s8`, em `AppType.corpo.copyWith(color: AppColors.tintaMedia)`. Só aparece quando a lista carregou e não está vazia (no vazio, a carregar e no erro, não há linha; nada de skeleton nela). |
| P1b | P1 | **Pedido pendente = aviso com ações dentro.** `PendingConsentBlock` (l. 371 a 431) deixa de ser um `Container` `realce` com título `subtitulo` e passa a usar `InlineNotice`: `InlineNotice(kind: NoticeKind.info, message: ConsentCopy.pendingTitle, detail: ConsentCopy.pendingHelp(n), actions: <lista>)`. Fica o ícone por defeito (`info_outline` a `tinta`, 24), o título em `corpoForte` e a explicação em `corpoPequeno` `tintaMedia` (é o que o `InlineNotice` faz com `detail`). A `<lista>` é a `RuledList(bottomRule: false)` de hoje com `_PendingRow`, com `SizedBox(height: s16)` antes; as linhas mantêm `top: s24` / `bottom: s24` (a última sem fundo). O recuo de `icone` + `s12` vem do próprio `InlineNotice`. O `Semantics(container, label: pendingAnnounce)` de fora fica, **sem** `liveRegion` (o `InlineNotice` já o tem). Padding da caixa passa a `s16` em todos os tamanhos (o do `InlineNotice`). "Responder" continua `PrimaryButton` `principal`. **Atenção:** este widget também aparece no topo de Os meus pedidos (003, l. 135 de `my_requests_page.dart`): lá a posição não muda, só o aspeto. |
| P1c | P1 | Espaço cabeça → aviso: com pendentes, o bloco fica a `s32` do fim da cabeça (l. 314: `s24` → `s32`). O aviso de sucesso de "acesso retirado" (`_notice`, l. 224 a 233) também passa de `s24` para `s32`; quando há os dois, `s16` entre eles. |
| P1d | P1 | **Secções.** `_Group` (l. 481 a 505) passa a: `SectionHeader(title: title, count: '${children.length}')` → `SizedBox(height: s16)` → `RuledList(children: children)`. Espaços entre o que vem antes e cada secção: `s48` (hoje `s32` entre "Com acesso" e "Sem acesso", e `s48`/`s24` antes delas consoante haja pendentes: passa tudo a `s48`). |
| P1e | P1 | **Linhas.** `_GrantRow` (l. 557): `_OfficeName(..., style: AppType.subtitulo)` passa a `AppType.corpoForte` (igual à `_PendingRow`). |
| P1f | P2 | **Apoio.** A nota de fim `ConsentCopy.footer` (l. 359 a 365) sai do fim da lista e passa a nota de apoio da 1.ª secção que existir ("Com acesso", senão "Sem acesso"): a `s12` por baixo do título, `corpoPequeno` `tintaMedia`, e depois `s16` até à lista. Para isso o `_Group` recebe `help` (String?). |
| P1g | P1 | **"A sua conta"** (`client_account_section.dart`, l. 34 a 38): `Semantics + Text(subtitulo)` passa a `const SectionHeader(title: AuthCopy.accountTitle)`; `s16` até à `RuledList` fica. O `s48` antes já existe em `client_home_page.dart` l. 247. |
| P1h | n/a | Cumpre e fica: estado vazio (`corpoForte` + `corpo` `tintaMedia`), carimbos e datas nas linhas, "Retirar acesso" / "Ler o texto aceite", folha de retirar e de texto aceite (`ConfirmSheet`). |

### 1.9 Clientes (mediador, 001/002)
`lib/features/mediator/presentation/mediator_home_page.dart`, `clients_list.dart` · goldens `002_novo_pedido/goldens/clientes-desktop.png`, `001_fundacao/goldens/clientes-vazio-telemovel.png`, `clientes-reenviado-app-desktop.png`

A página é uma tabela só: título + contagem em `registo` + ações à direita, cabeçalho de colunas e linhas com o nome em `corpoForte`. Não precisa de secção. Cumpre, menos:

| # | P | Mudança |
| --- | --- | --- |
| K1 | P1 | Estado vazio (`_emptyState`, l. 308 a 311): `MediatorCopy.emptyTitle` passa de `AppType.subtitulo` para `AppType.corpoForte` (hoje duas linhas de serifa seguidas, "Clientes" e "Ainda não tem clientes"). Mantém `Semantics(header: true)`. O `s32` título → vazio e a explicação em `corpo` `tintaMedia` ficam. |
| K2 | P2 | Aviso da lista (`notice`, l. 143 a 154) e do vazio (l. 303 a 306): `SizedBox(height: s24)` antes passa a `s32`. O `s32` até à tabela fica. |

### 1.10 Criar cliente (folha lateral / ecrã inteiro, 001)
`lib/features/mediator/presentation/create_client_form.dart` · goldens `criar-cliente-desktop.png`, `criar-cliente-telemovel.png`

| # | P | Mudança |
| --- | --- | --- |
| F1 | P2 | `InlineNotice(message: MediatorCopy.sheetNote)` (l. 351 a 352) é um limite ("até o cliente aceitar, vê apenas…"), não algo que aconteceu: passa a nota de apoio. Sai do fim do formulário e vem para logo por baixo da introdução (l. 316 a 320): `SizedBox(height: s8)` + `Text(MediatorCopy.sheetNote, style: corpoPequeno tintaMedia)`; depois o `s24` até ao 1.º campo. O aviso de erro (`_formError`) continua `InlineNotice` erro onde está. |

### 1.11 Ficha do cliente (mediador, 002)
`lib/features/mediator/presentation/client_file_page.dart` · goldens `ficha-desktop.png`, `ficha-pedidos-criados-desktop.png`, `ficha-email-falhou-*`, `ficha-telemovel.png`; referência `docs/features/003-responde-pedido/renders/antes-depois/comparar-002-ficha.png`

Hoje: "Pedidos deste escritório" é `subtitulo` sem régua, a `s16` da tabela; o email por baixo do nome é `corpoPequeno` (mais pequeno do que a identificação das outras cabeças); carimbo a `s12`; aviso de criação a `s24`.

| # | P | Mudança |
| --- | --- | --- |
| H1 | P1 | **Secção.** Em `_requestsSection` (l. 314 a 341), `SectionTitle(...)` passa a `SectionHeader(title: RequestCopy.requestsOfOffice, count: <igual ao trailing de hoje>)` (a contagem passa de `registo` `tintaTenue` a `tintaMedia`, que é o que a `SectionHeader` faz). O espaço título → conteúdo passa de `s16` para `s24` (começa pelo cabeçalho de colunas). O `s48` antes (l. 148) já existe. |
| H2 | P1 | **Vazio da secção** (`_empty`, l. 343 a 372): tira o `const AppRule()` e o `s24` do início (a régua de secção já separa); fica `corpoForte` + explicação + botão. A explicação passa de `corpoPequeno` para `corpo` `tintaMedia` (convenção 5). |
| H3 | P2 | **Cabeça** (`_header`, l. 157 a 235): título → email `s4` → `s8`; email de `corpoPequeno` para `corpo` `tintaMedia`; email → carimbo + "Desde…" `s12` → `s16`. O botão "Novo pedido" à direita (médio/largo) e por baixo a `s24` (compacto) fica. |
| H4 | P2 | **Aviso de criação** (`_createdNotice`, l. 262): `SizedBox(height: s24)` antes passa a `s32`. Os avisos já têm `message` + `detail` e o "Reenviar email" dentro da caixa: cumprem. |
| H5 | P2 | Depois de H1, `SectionTitle` (`request_parts.dart`, l. 206 a 224) fica sem uso: apagar (um só cabeçalho de secção na app: `SectionHeader`). |

`NoAccessBlock` (sem acesso) cumpre.

### 1.12 Novo pedido (mediador, 002)
`lib/features/mediator/presentation/new_request_page.dart`, `new_request_sections.dart`, `lib/core/widgets/request_sheet.dart` · goldens `novo-pedido-completo-desktop.png`, `novo-pedido-telemovel.png`, `novo-pedido-escolher-cliente-*`, `novo-pedido-repetido-*`

A página é um formulário inteiro (convenção 6): sem `WorkSheet`. Hoje as secções 1 a 4 e "O cliente vai receber" são `subtitulo` sem régua, a `s32` umas das outras; e o título de cada folha de pedido ("Vida", "Automóvel") usa o mesmo `subtitulo` das secções, por isso a secção e o que está dentro dela têm o mesmo peso.

| # | P | Mudança |
| --- | --- | --- |
| N1 | P1 | **Secções numeradas.** `_Section` (`new_request_page.dart`, l. 481 a 550): o `Semantics + Row(número, título)` passa a `SectionHeader(number: number, title: title)` (parâmetro novo, ver 3.1). O corpo continua recuado por `_indent` em médio/largo e encostado em compacto; a dica (`hint`) passa de `s4` para `s12` do título; título (ou dica) → corpo: `s16` (o corpo começa por `RuledList`, caixa do cliente ou campo, convenção 3). A régua de secção corre a largura toda da coluna, número incluído. |
| N2 | P1 | Espaço entre secções em `_Choices` (l. 442, 450, 467): `s32` → `s48`. |
| N3 | P1 | **"O cliente vai receber"** (`SheetsZone`, `new_request_sections.dart` l. 560 a 569): `Semantics + Text(subtitulo)` passa a `const SectionHeader(title: RequestCopy.willReceive)`; a nota de apoio fica a `s12` (hoje `s8`) e as folhas a `s16` dela (fica). Em largo, a régua desta secção fica à mesma altura da régua da secção 1 (as duas colunas começam no mesmo `y`). |
| N4 | P1 | **Título de cada folha de pedido** (`request_sheet.dart`, l. 71): `AppType.subtitulo` → `AppType.corpoForte`. "Pedido 1 de 2" (`registo`) continua à direita, alinhado pela base. Só o Novo pedido usa `title` (o pedido do mediador passa `title: null`), por isso não muda mais nenhum ecrã. |
| N5 | P1 | **Sem clientes ativos** (`_NoActiveClients`, l. 569 a 572): `RequestCopy.noActiveTitle` de `subtitulo` para `corpoForte` (convenção 5). |
| N6 | P2 | **Cliente sem acesso** (`_Unavailable`, l. 636): nome de `subtitulo` para `corpoForte`. |
| N7 | P2 | **Cliente perdido** (`c.clientLost`, l. 231 a 239): quando existe, o aviso fica a `s32` da cabeça e não a `s48`: o `s48` do fim de `head` (l. 195) passa a `s32` só nesse caso, e o `s32` depois do aviso passa a `s48` (antes da 1.ª régua de secção). |
| N8 | n/a | Cumpre e fica: introdução em `corpo` `tintaMedia` a `s8`, notas das folhas com `info_outline` pequeno em `corpoPequeno` `tintaMedia` (como na 003), linhas Documento/Dado, caixa do cliente, aviso de pedido repetido, barra fixa em `folha` + régua com "Criar n pedidos". |

### 1.13 Notificações (cliente e mediador, 002)
`notifications_page.dart`, `mediator_notifications_page.dart`, `notifications_panel.dart`, `notifications_body.dart` · goldens `notificacoes-desktop.png`, `notificacoes-telemovel.png`

Cumpre: título + "2 por ler" em `registo`, uma lista só (sem secções), linhas com título em `corpoForte` (lidas em `corpo` `tintaMedia`) e data em `registo`. O painel lateral usa `subtitulo` como título de folha lateral, que é o seu uso.

### 1.14 Administração (001/002)
`lib/features/admin/presentation/admin_home_page.dart` · goldens `002_novo_pedido/goldens/admin-desktop.png`, `admin-telemovel.png`, `001_fundacao/goldens/admin-*.png`

Hoje: "Escritórios" é `subtitulo` sem régua, com "Criar escritório" à direita; a nota de privacidade está em `tintaTenue`.

| # | P | Mudança |
| --- | --- | --- |
| A1 | P1 | **Secção** (`_officesSection`, l. 168 a 220): o `heading` e a `Row(heading, createButton)` passam a `SectionHeader(title: AdminCopy.offices, count: loading ? null : '${c.offices.length}', action: empty ? null : createButton)` (parâmetro `action` novo, ver 3.1; em compacto o botão desce a `s16`, à largura da coluna, como hoje). A razão "offline" fica por baixo a `s12`. Título → lista: `s24` → `s16` (a lista começa pela régua da `RuledList`); título → vazio: `s24` (e tira o `AppRule()` do início de `_emptyBlock`, l. 223, como na H2). |
| A2 | P2 | Nota de privacidade (l. 134 a 140): `tintaTenue` → `tintaMedia` (apoio). |
| A3 | P2 | Aviso de sucesso (l. 118 a 121): `s16` → `s32` antes; e `s32` depois dele até às contagens (hoje `s24`). Sem aviso, título → contagens fica `s24`. |

### 1.15 Criar escritório e Convidar mediador (folhas, 001)
`lib/features/admin/presentation/admin_forms.dart` · goldens `admin-criar-escritorio-*`, `admin-convidar-mediador-*`

| # | P | Mudança |
| --- | --- | --- |
| G1 | P2 | Introdução da folha (l. 119 a 124): `s12` → `s8` e `corpoPequeno` → `corpo` (`tintaMedia` fica), igual à folha "Criar cliente". |

### 1.16 Retirar acesso, Ler o texto aceite, diálogos
`lib/core/widgets/confirm_sheet.dart` · goldens `retirar-acesso-*`

Cumpre (título de diálogo em `subtitulo`, ação destrutiva cheia, cancelar do mesmo tamanho).

---

## 2. Prioridades (resumo)

| P1 (entra) | P2 (ajuste fino) |
| --- | --- |
| C1, C2 (consentimento) | E1 (entrar) |
| P1a, P1b, P1c, P1d, P1e, P1g (com quem partilho) | R1 (recuperar), L1 (link expirado), D1 (definir palavra-passe) |
| K1 (clientes vazio) | C3 (consentimento, quem e quando) |
| H1, H2 (ficha) | P1f (com quem partilho, nota de apoio) |
| N1, N2, N3, N4, N5 (novo pedido) | K2 (clientes), F1 (criar cliente) |
| A1 (admin) | H3, H4, H5 (ficha) |
| | N6, N7 (novo pedido), A2, A3 (admin), G1 (folhas do admin) |

Fora de âmbito: fluxos, copy (nenhuma frase nova; C3 usa `ConsentCopy.requestedOn`, que já existe), cores, tokens, motion.

## 3. Widgets partilhados

### 3.1 `SectionHeader` (`lib/core/widgets/section_header.dart`): dois parâmetros opcionais

Os ecrãs da 003 não mudam (os dois são opcionais e o aspeto por defeito fica igual).

- `number` (`int?`): número de passo à esquerda do título, numa caixa de largura `AppSpace.s16 + AppSpace.s12` (a mesma de `_Section._indent`), em `AppType.subtitulo` `tintaTenue`, alinhado pela base com o título. Semântica: um só cabeçalho com o rótulo "{n}, {título}" (como hoje em `_Section`). A régua de secção fica por cima dos dois e corre a largura toda.
- `action` (`Widget?`): em médio/largo, à direita na linha do título (`Row`: título + contagem em `Expanded`, `s16`, ação; centrado na vertical); em compacto, por baixo do título a `s16`, com a largura que quem chama der (o admin passa `expand: compact`). A régua corre sempre a largura toda, por cima da ação.

### 3.2 A reutilizar, sem mudanças
- `InlineNotice` (aviso com `message`/`detail`/`actions`): P1b.
- `RuledList` / `RuledRow`, `StatusStamp`, `StampWithDate`: sem mudanças.

### 3.3 A apagar
- `SectionTitle` (`request_parts.dart`), depois de H1 (H5).

### 3.4 Não se extrai
- **Cabeçalho de grupo (nível 4):** nenhum ecrã da 001/002 fica com grupos dentro de secções depois destas mudanças ("Com acesso" / "Sem acesso" passam a secções). O `_Group` privado de `request_responses.dart` (003) continua a ser o único; extrai-se quando aparecer o segundo.
- **Cabeça de página (nível 1):** cada cabeça tem peças diferentes (botão à direita, carimbo, trilho, contagem); um widget comum seria um redesenho. Fica a convenção 1.

### 3.5 Tokens
Nenhum novo. Só a descrição de uso de `subtitulo` e `corpoForte` na tabela tipográfica do `DESIGN.md` foi corrigida (já feita), para não contradizer o nível 5 da regra.

## 4. Goldens a regenerar (confirmação do designer no fim)

Comando (só estes ficheiros, fora da regressão):

```
flutter test --update-goldens --tags design-review \
  test/design_review/001_fundacao/auth_review_test.dart \
  test/design_review/001_fundacao/client_review_test.dart \
  test/design_review/001_fundacao/mediator_review_test.dart \
  test/design_review/001_fundacao/admin_review_test.dart \
  test/design_review/002_novo_pedido/mediator_review_test.dart \
  test/design_review/002_novo_pedido/new_request_review_test.dart \
  test/design_review/002_novo_pedido/admin_review_test.dart
```

| Ficheiro de teste | Goldens que devem mudar | Mudanças |
| --- | --- | --- |
| `001_fundacao/auth_review_test.dart` | `recuperar-*`, `link-expirado-*` (os `entrar-*` e `criar-palavra-passe-*` devem ficar iguais: o aviso de sessão terminada não tem golden) | R1, L1 |
| `001_fundacao/client_review_test.dart` | `consentimento-*`, `consentimento-aceite-telemovel`, `com-quem-partilho-*`, `com-quem-partilho-vazio-telemovel` (só se a conta mudar), `retirar-acesso-*` (fundo atrás do véu), `acesso-retirado-telemovel` | C1 a C3, P1a a P1g |
| `001_fundacao/mediator_review_test.dart` | `clientes-vazio-telemovel`, `clientes-reenviado-app-*`, `criar-cliente-*` | K1, K2, F1 |
| `001_fundacao/admin_review_test.dart` | `admin-*`, `admin-criar-escritorio-*`, `admin-convidar-mediador-*` | A1 a A3, G1 |
| `002_novo_pedido/mediator_review_test.dart` | `ficha-*` (todos). `clientes-*` e `pedido-mediador-*` devem ficar iguais | H1 a H4 |
| `002_novo_pedido/new_request_review_test.dart` | `novo-pedido-*` (todos) | N1 a N7 |
| `002_novo_pedido/admin_review_test.dart` | `admin-*` | A1 a A3 |

Não regenerar: `002_novo_pedido/client_review_test.dart` (Os meus pedidos, pedido do cliente e notificações não mudam; as fixtures não têm consentimento pendente) e `003_responde_pedido/` (nenhum golden mostra o `PendingConsentBlock`).

Na confirmação, o designer acrescenta um golden que hoje falta: Os meus pedidos com um consentimento pendente por cima do título (`meus-pedidos-acesso-pendente-telemovel` e `-desktop`, em `test/design_review/003_responde_pedido/client_review_test.dart`), para ver a P1b no outro sítio onde aparece.

---

## 5. Confirmação (designer, 2026-11-30, 1.º ciclo sobre o commit `49001ae`)

Goldens regenerados: os sete ficheiros da secção 4 e o novo `meus-pedidos-acesso-pendente-{telemovel,desktop}` (003). `clientes-*` e `pedido-mediador-*` da 002 ficaram iguais, como previsto.

### O que bate com a lista

- **Com quem partilho** (`com-quem-partilho-desktop`, `-telemovel`, `-320-1.3`): a frase-resumo está na cabeça a `s8`, em `corpo` `tintaMedia`. O pedido pendente é um aviso com o ícone de 24, "À espera da sua resposta" em `corpoForte` e a explicação em `corpoPequeno`; a régua e as linhas estão recuadas como o texto (`icone` + `s12`), a régua a `s16` da explicação e o nome a `s24` da régua. "Com acesso 1", "Sem acesso" e "A sua conta" têm régua de secção, e o nome do escritório nas linhas está em `corpoForte`. A 320 com escala 1.3 nada corta.
- **Os meus pedidos com pedido de acesso pendente** (`meus-pedidos-acesso-pendente-*`, golden novo): o bloco fica igual ao de Com quem partilho (mesmo recuo e mesmos espaços), por cima do título, como decidido na 002.
- **Consentimento** (`consentimento-desktop`, `-320-1.3`): "pede acesso aos seus dados" em `corpo` `tintaMedia` a `s8` do nome, quem e quando numa linha, "Texto completo" como secção com régua.
- **Ficha** (`ficha-pedidos-criados-desktop`): email em `corpo` `tintaMedia`, carimbo a `s16`, aviso a `s32`, "Pedidos deste escritório" com régua e contagem "5 em curso", cabeçalho de colunas a `s24`.
- **Novo pedido** (`novo-pedido-completo-desktop`, `novo-pedido-telemovel`): as réguas da secção 1 e de "O cliente vai receber" ficam à mesma altura em largo. O número (`subtitulo` `tintaTenue`, caixa de 28) fica alinhado pela base com o título e o corpo continua recuado por baixo do título. Há `s48` entre secções. "Vida" e "Automóvel" nas folhas estão em `corpoForte`, por isso já não competem com as secções.
- **Admin** (`admin-desktop`, `admin-telemovel`): "Escritórios 3" com régua e "Criar escritório" na mesma linha; em compacto o botão desce a `s16`, à largura toda. A nota de privacidade está a `tintaMedia`.
- **Criar cliente, Recuperar, Link expirado, Clientes vazio**: como pedido (F1, R1, L1, K1).

### Correções feitas pelo designer neste ciclo (só apresentação)

| Ficheiro | O que estava | O que ficou |
| --- | --- | --- |
| `lib/features/consent/presentation/client_home_page.dart` (`_summaryGrants`) | A frase-resumo desaparecia sempre que a lista era relida (ao fechar qualquer folha ou ao voltar do pedido), e a cabeça saltava (a linha de 26 + `s8` entrava e saía) | Mantém a última frase confirmada durante a releitura. Só desaparece se a leitura falhar ou a lista vier vazia |
| `lib/features/consent/presentation/consent_copy.dart` (`requestedOn`) | A 320 com escala 1.3 a data partia a meio ("…2026," / "15:04") | Data e hora com espaços não separáveis (`AppDates.dateTimeUnbroken`, como na 003): parte depois de "Pedido a" |
| `lib/features/mediator/presentation/client_file_page.dart` (H1) | "0 em curso" ao lado do título com a ficha vazia | Sem contagem quando não há pedidos (o vazio já o diz). Com pedidos todos fechados, continua "0 em curso" |
| `lib/features/admin/presentation/admin_home_page.dart` (`_emptyBlock`) | Explicação do vazio em `corpoPequeno` | `corpo` `tintaMedia` (convenção 5) |
| `test/design_review/001_fundacao/client_review_test.dart` | `acesso-retirado-telemovel` era tirado a 400 ms, com a folha ainda a sair e a lista a meio da releitura | Tira-se depois de ~2,4 s (8 × 300 ms), com a lista já relida |

### Decisões deste ciclo

- **Frase-resumo com 0 escritórios:** não há "0 escritórios". Com 0 concessões ativas (só pendentes, recusadas ou retiradas) a frase é a que já existe, "Neste momento não partilha os seus dados com nenhum escritório." (`ConsentCopy.summary(0)`), e é útil: diz o estado a quem acabou de retirar ou ainda não respondeu (ver `acesso-retirado-telemovel`). Com a lista vazia, não há frase (o vazio tem título próprio).
- **Contagem "0" numa secção vazia:** não se mostra. A secção vazia tem o seu título de vazio, e o "0" ao lado do título repetia-o. Feito na ficha. **No admin fica para o flutter-dev:** em `admin_home_page.dart`, `count: loading ? null : …` passa a `count: loading || empty ? null : …`. Em `test/features/admin/admin_home_test.dart`, nos testes "vazio em …" (l. ~119), `findsNWidgets(5)` para o texto "0" passa a `4`. Não o fiz porque o teste não é meu; experimentei a mudança e esses três testes falham sem o ajuste.

### Ressalvas (para o gate, não bloqueiam)

1. **Dois avisos parecidos em Os meus pedidos** (`meus-pedidos-acesso-pendente-*`): quando há um pedido de acesso **e** pedidos por responder, aparecem duas caixas `realce` com o mesmo ícone, e as duas dizem "à espera da sua resposta". A ordem e os níveis estão certos, mas lê-se como repetição. Proposta de copy para o Henrique: `ConsentCopy.pendingTitle` passa a "Pedido de acesso aos seus dados" e mantém a explicação "Este escritório pede acesso… Nada é partilhado até responder.". Fica fora desta tarefa por ser copy.
2. A nota "Retirar é imediato…" fica sob "Sem acesso" quando não há nenhuma concessão ativa (`acesso-retirado-telemovel`). Continua verdadeira (fala também do registo das respostas). Não se mexe.

### Veredicto

**Aprovado com ressalvas.** Todas as P1 e P2 estão aplicadas e batem com a lista. As três correções de apresentação deste ciclo estão feitas e os goldens regenerados. Fica para o flutter-dev a contagem "0" do admin (código + teste, duas linhas), e para o gate as duas ressalvas acima. Não é preciso um 2.º ciclo de design.

## 6. Convenções novas (aprovadas pelo Henrique a 2026-11-30 e passadas ao `DESIGN.md`)

A aplicar à secção "Hierarquia e separação" se o Henrique aprovar. Até lá valem só como interpretação desta tarefa.

1. **Folha só quando a página mistura leitura e trabalho.** Uma página que é só um formulário (Entrar, palavra-passe, Novo pedido) já é a área de trabalho: os campos são `folha` e a barra fixa tem `folha` + régua. Não se embrulha numa `WorkSheet` (seria folha sobre folha). A `WorkSheet` separa o que se preenche do que só se lê na mesma página (Responder, Por responder).
2. **Espaço até ao conteúdo de uma secção.** Quando o conteúdo começa por uma lista com régua de topo, a régua fica a `s16` do título (o padding da linha completa os `s24`). Quando começa por texto ou por um cabeçalho de colunas, fica a `s24`. Nota de apoio a `s12` do título. Secção vazia: sem régua fina por baixo da régua de secção e sem contagem "0".
3. **Avisos de uma só frase ficam em `corpo`.** O `corpoForte` + `corpoPequeno` é para avisos com duas partes ("o que aconteceu" + "o que fazer"). Um aviso de uma frase ("Acesso retirado. O escritório … já não vê os seus dados.") não se parte em duas só para ganhar negrito.

## 7. QA (2026-11-30, sobre `49001ae` e `e3bd534`)

**Veredicto: PASSA COM RISCOS.** Sem verificação ao vivo (nada mudou no Supabase).

- **Lógica:** o diff de `lib/` é só apresentação (espaços, estilos, `SectionHeader`, `InlineNotice`, texto/ordem da frase-resumo, `Wrap` com a data no consentimento). Sem mudanças em providers, rotas, chamadas ao backend ou estados. Único acréscimo "lógico" é o getter `_summaryGrants` (derivado de `_grants`, só leitura).
- **Critérios 001/002:** consentimento (Aceitar/Recusar com o mesmo destaque, barra intacta), Retirar acesso, Novo pedido, ficha, admin e Os meus pedidos continuam cobertos pelos testes existentes (todos verdes).
- **Testes alterados:** as mudanças em `admin_home_test.dart` e `my_requests_page_test.dart` só ajustam contagens/contexto (o `'1'` do sino passou a ser procurado dentro de `NotificationBell`, mais específico). Sem perda de força. `my_requests_page_test.dart` passa a usar `ConsentCopy.pendingTitle` (novo título "Pedido de acesso aos seus dados").
- **Testes novos:** `test/features/consent/pending_access_notice_test.dart` (11 testes + 1 `skip`): ações dentro da caixa nos dois sítios, Responder abre o consentimento, offline desativado com razão, região viva/resumo anunciado, foco inicial no bloco, nó próprio de Responder.
- **Bug A11y (P2, aberto, teste `skip` já escrito):** na árvore de semântica, o nó do `InlineNotice` do pedido pendente sai com `isButton` + `tap` (anunciado como botão) e **sem** o resumo `pendingAnnounce`, que ficou num nó-pai sem live region. Antes (`924053c`) o resumo e o conteúdo estavam no mesmo nó, sem `isButton`. Causa provável: o `Semantics(container, label)` exterior de `PendingConsentBlock` com o `InlineNotice` (também `container` + `liveRegion`) a juntar a semântica do botão. Sugestão (flutter-dev): tirar o `Semantics` exterior e passar o resumo ao `InlineNotice` (ex. `semanticsLabel`), ou verificar o merge com `excludeSemantics`/`explicitChildNodes`. Depois remover o `skip` do teste "a caixa não é anunciada como botão".
- **Ressalva A11y (P3):** o título do bloco deixou de ser `Semantics(header: true)` (agora é o `message` do `InlineNotice`): navegação por cabeçalhos já não o encontra. Aceitável por ser um aviso, mas o designer deve confirmar.
- **Execução:** `flutter analyze` sem problemas; `flutter test --exclude-tags design-review`: 658 passam, 1 `skip` (o bug acima).
