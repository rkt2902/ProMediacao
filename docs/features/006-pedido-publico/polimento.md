# Polimento visual da 006a (tarefa 6, designer)

> 05/12/2026. Classificação: **refinamento** (paridade com os renders aprovados no gate 2 da 006a). Nada de token, cor, fonte, ícone ou dependência nova. No `DESIGN.md` entram as quatro regras da D4 do gate 2 ("Quem vê / Fica consigo", vocabulário "Oferta", exceção do Turnstile, listas de definição).
>
> Lidos: 62 goldens novos (`test/design_review/006a/goldens/`) contra os renders (`renders/`) e o `03-design.md`. As correções vão ao **flutter-dev** pelo lead (nenhuma toca em dados, providers ou servidor). Máximo 2 ciclos; no fim de cada um o designer regenera só os goldens afetados.

## Diagnóstico

A 006a está muito perto dos renders. Batem certo o registo (os 3 passos à direita em largo, o Turnstile no seu tamanho, o aviso em rascunho, a resposta neutra), o bloco novo em Entrar, a escolha do caminho com dois botões iguais e o formulário (rádios em linha e em linhas com régua, campos de escolha, erros no sítio, "Faltam 2 respostas: …" na barra). A folha pública é a mesma nos três sítios, letra a letra: na pré-visualização, no pedido da cliente e no resumo do mediador, e as marcas "Simplificámos isto…" só aparecem do lado da cliente. Também batem certo o pedido publicado com "À espera de ofertas", o vazio de Ofertas, o cancelar (com a ordem de botões de 04/12), a secção "Pedidos públicos" em Os meus pedidos, a linha da conta, a entrada por baixo da cabeça de Clientes, a lista e o sino. O teste de cara de IA passa sem nenhum sinal: não há cartões com sombra nem chips coloridos, e a única superfície elevada é a folha pública.

O que falha:

- um defeito que parte a folha lateral da adesão em médio e largo;
- uma contradição no erro de rede ao publicar;
- os botões da decisão Publicar / Alterar respostas, que não têm o mesmo tamanho nem a mesma ordem em todos os tamanhos;
- três frases que deixam de ser verdade, ou que ocupam o sítio errado, em estados que os renders não mostravam.

## Lista priorizada

P1 = defeito visível ou armadilha de uso. P2 = paridade com os renders ou com as regras do `DESIGN.md`. P3 = acabamento. P1 e P2 entram no ciclo 1; P3 entra se couber, senão fica como ressalva.

### P1

| # | Ecrã (golden) | O que está | O que devia estar | Ficheiro e correção | Dono |
| --- | --- | --- | --- | --- | --- |
| P1.1 | Adesão em médio e largo (`mediador-adesao-tablet`, `-desktop`: sem golden, o teste parte) | Ao abrir "Receber pedidos públicos" pela linha da conta em tablet ou desktop, a folha lateral lança `explicitChildNodes must be set to true if scopes route is true`. Em debug aparece o ecrã de erro no lugar da folha; em release a asserção não corre, mas a árvore de leitura de ecrã da folha fica mal formada (os filhos fundem-se no nó da rota). Os testes da tarefa 4 só abrem a variante `asPage: true` (compacto), por isso não o apanharam | A folha lateral de 440 abre como no render `mediador-adesao-desktop` | `lib/features/mediator/presentation/public_requests_adhesion_sheet.dart`, linhas 206-209: acrescentar `explicitChildNodes: true` ao `Semantics(scopesRoute: true, namesRoute: true, …)`, como em `confirm_sheet.dart:81` e `choice_field.dart:409`. Acrescentar um widget test que abra a folha a 1280 (sem `asPage`) | flutter-dev |
| P1.2 | Pré-visualização, erro de rede ao publicar (`previa-erro-publicar-telemovel`, `-desktop`) | Quando a rede falha, a `OfflineBar` diz "publicar fica disponível quando a ligação voltar" e "Publicar" fica desativado ("Sem ligação. Pode publicar quando a ligação voltar."). Ao mesmo tempo, o aviso de erro na barra diz "Pode tentar de novo" e mostra "Tentar de novo" ativo. São três mensagens sobre a mesma coisa (teste 4 de "Feedback e estados"), e a ação do aviso faz o que o botão desativado diz que não se pode fazer. Em compacto, a barra fixa passa a ocupar cerca de 410 dos 844 de altura | Uma só mensagem, e coerente. A faixa fica, porque é o estado da ligação. O aviso diz o que aconteceu e não oferece uma ação que a página bloqueia. "Publicar" continua a ser a forma de repetir quando a ligação voltar (a chave é a mesma, não fica repetido) | `lib/features/public_requests/presentation/public_request_preview_page.dart`, `_bar`, linhas 336-348: sem ligação (`!services.connectivity.online`), o aviso leva o texto novo `PublicRequestsCopy.publishOffline = 'Sem ligação. Nada foi publicado; quando a ligação voltar, carregue em «Publicar»: não fica repetido.'` e não tem `actionLabel`/`onAction`. Com ligação, fica como está ("Tentar de novo"). É o mesmo padrão do P2.2 da 005a | flutter-dev |

### P2

| # | Ecrã (golden) | O que está | O que devia estar | Ficheiro e correção | Dono |
| --- | --- | --- | --- | --- | --- |
| P2.1 | Barra da pré-visualização, todos os tamanhos (`previa-*`, `previa-a-publicar-*`) | "Publicar" e "Alterar respostas" têm a largura do rótulo: 115 contra 188 em largo, 134 contra 228 empilhados a 1.3. A ordem também muda com a largura: em compacto vem "Publicar" primeiro (à esquerda, ou em cima a 1.3), e em médio e largo vem "Alterar respostas" primeiro. Em largo, o par ocupa espaço que falta à frase, que parte em 2 linhas ("…vejam este / resumo.") | Uma decisão da cliente sobre os seus dados: os dois botões com o mesmo tamanho e a mesma ordem em todos os tamanhos (regras "Uma ação principal…" e "Ordem dos botões" do `DESIGN.md`; a ordem de Tab não pode mudar com o zoom). Em compacto, empilhados à largura da coluna, com "Alterar respostas" em cima e "Publicar" por baixo (perto do polegar, como as folhas de confirmação desde 04/12). Em médio e largo, lado a lado com larguras iguais, "Alterar respostas" à esquerda e "Publicar" à direita, e a frase numa linha | `public_request_preview_page.dart`, `_bar`, linhas 393-397 e 420-427. Em compacto: `Column(stretch)` com `edit` (`expand: true`), `s8`, `publish` (`expand: true`). Em médio e largo: `ButtonPair(fill: true, first: edit, second: publish)` dentro de um `SizedBox(width: AppSize.larguraFormulario)` (cada botão fica com 194 e a frase com 616). **Muda a ordem do render aprovado em compacto** (o render tinha "Publicar" em cima): ver "Decisão em aberto" | flutter-dev |
| P2.2 | Adesão, compacto (`mediador-adesao-telemovel`), e a folha lateral depois do P1.1 | "O escritório", "Tipos de seguro", "Distritos" e "Termos dos escritórios" usam o nível 3 (régua de secção de 2 a `tinta` + `subtitulo` em serifa): são quatro réguas pretas e quatro títulos serifados num formulário de 440. "Tipos de seguro 0" e "Distritos 0 escolhidos" mostram a contagem a zero | Nível 4, grupo (`rotulo` `tintaMedia` + contagem, régua `fino` por baixo, `s32` entre grupos), como no render `mediador-adesao-completo-telemovel`. É uma folha só de trabalho e já tem o título; os grupos não são secções de página. Sem contagem enquanto for 0 (regra "Secção vazia: … sem contagem 0") | `public_requests_adhesion_sheet.dart`, linhas 302, 330, 346 e 357: trocar `SectionHeader` pelo cabeçalho de grupo usado em `account_group.dart` ("A sua conta e o escritório"), e passar `count: null` quando for 0 | flutter-dev |
| P2.3 | Formulário em largo (`formulario-desktop`, `formulario-casa-desktop`, `formulario-inicio-desktop`) | "O que os escritórios veem" fica sem régua de secção. O título flutua ao lado da régua de "1 Tipo de seguro", sem nada que o prenda | A régua de secção (`AppStroke.seccao`, `tinta`) por cima do título, alinhada com a régua da secção 1, como no render `formulario-completo-desktop`. É o par de leitura do formulário e tem de começar à mesma altura | `public_request_form_page.dart`, `_SidePanel` (linhas 433-454): usar `SectionHeader(title: PublicRequestsCopy.sideTitle)` em vez do `Text` com `subtitulo` | flutter-dev |
| P2.4 | Pedido terminado ou cancelado (`pedido-sem-ofertas-*`) | Por baixo de "O que os escritórios veem" continua "Veem-no os escritórios aderentes que recebem pedidos de Automóvel em Porto…", no presente, num pedido que já não está visível para ninguém. Isto contradiz o estado da cabeça e é exatamente a frase de confiança que tem de ser verdade | Fechado ou cancelado: "Já não é visto por nenhum escritório: o pedido terminou." (render `pedido-sem-ofertas-desktop`); cancelado: "Já não é visto por nenhum escritório: cancelou o pedido." | `public_request_page.dart`, linha 287: escolher a frase por `r.status` (`waiting` mantém `whoSeesRequest`). Copy nova em `public_requests_copy.dart`: `notSeenAnymore` e `notSeenCancelled` | flutter-dev |
| P2.5 | Escolher o caminho (`novo-pedido-*`) | Os rótulos "Quem vê", "O que vê" e "Depois" estão em `corpoPequeno` 400, com o mesmo peso de uma nota de apoio | `rotulo` (14/20, 600, `tintaMedia`), como no render `novo-pedido-desktop`. São três categorias repetidas nas duas colunas e é o peso delas que torna as colunas comparáveis de relance (regra nova "Listas de definição") | `lib/features/public_requests/presentation/definition_row.dart`, linha 19: `AppType.rotulo.copyWith(color: AppColors.tintaMedia)`. No mesmo ficheiro, tirar o `AppSpace.s4 / 2` da linha 45 (é um valor solto) e alinhar rótulo e texto pela linha de base: `Row(crossAxisAlignment: CrossAxisAlignment.baseline, textBaseline: TextBaseline.alphabetic)`, sem padding de topo | flutter-dev |

### P3

| # | Ecrã (golden) | O que está | O que devia estar | Ficheiro e correção | Dono |
| --- | --- | --- | --- | --- | --- |
| P3.1 | Escolher o caminho e lista do mediador em largo (`novo-pedido-desktop`, `mediador-lista-desktop`) | A nota dos tipos (762 de largura) e a introdução da lista (810) correm uma linha só, mais larga do que a coluna de leitura | Máximo `larguraLeitura` 640 (2 linhas), como nos renders | `new_request_choice_page.dart`, linhas 178-181, e `public_requests_list_page.dart`, linhas 115-120: envolver o `Text` em `Align(alignment: AlignmentDirectional.centerStart, child: ConstrainedBox(maxWidth: AppSize.larguraLeitura, …))`. É o mesmo padrão do P2.1 da 005a | flutter-dev |
| P3.2 | Pé da folha (`pedido-publicado-*` contra `mediador-resumo-*`) | Cliente: "Publicado há 2 dias · Ofertas: 0 de 3 · Aceita ofertas até 8 dez 2026". Mediador: "Hoje · Ofertas: 0 de 3 · Ofertas até 8 dez 2026". O pé faz parte da folha, e a promessa do design é que a cliente vê o que o escritório vê, letra a letra | O mesmo texto dos dois lados: "Publicado hoje" / "Publicado há n dias" e "Aceita ofertas até {data}" | `lib/features/mediator/presentation/public_request_summary_page.dart`, linhas 196-201: usar `publishedLower` com maiúscula ("Publicado há 1 dia") e "Aceita ofertas até". Na lista ficam "Hoje" e "Ofertas até", porque são colunas e não a folha | flutter-dev |
| P3.3 | Formulário sem tipo escolhido (`formulario-inicio-*`) | A barra mostra "Nenhum seguro escolhido" + "Os escritórios veem só estas respostas, sem o seu nome." + botão + razão. Em compacto são cerca de 200 de altura e tapam "Por agora, o pedido público é só para estes dois seguros." | Sem tipo, só "Nenhum seguro escolhido" (render `formulario-inicio-telemovel`): ainda não há respostas, e a frase de privacidade já está no topo | `public_request_form_page.dart`, barra: mostrar `barPrivacy` só quando há tipo | flutter-dev |
| P3.4 | Linha de estado do pedido (`pedido-sem-ofertas-desktop`, `pedido-publicado-*`) | O ícone de 18 encosta ao topo da linha de 26 e fica cerca de 4 acima do centro do texto | O ícone centrado com a primeira linha | `public_request_page.dart`, `_StatusLine`: `Padding(padding: EdgeInsets.only(top: AppSpace.s4), child: Icon(…))` (26 − 18 = 8, metade 4). Ver o mesmo no `CheckRow` em rádio a 1.3 (`formulario-telemovel-1.3`: o círculo fica acima de "Nenhum" e de "Sim") | flutter-dev |
| P3.5 | Os meus pedidos vazio (`meus-pedidos-vazio-telemovel`) | Em "Com quem partilho" aparecem "Os documentos que enviar ficam no seu dossiê." e "Ver com quem partilho" para uma página que só diria o mesmo | Só a frase "Ainda não partilha os seus dados com nenhum escritório." (render `meus-pedidos-vazio-telemovel`) | `lib/features/client_requests/presentation/my_requests_page.dart`, secção "Com quem partilho": sem nota nem botão quando não há concessões | flutter-dev |
| P3.6 | Adesão (`mediador-adesao-telemovel`) | "Versão 2026-12-03 (rascunho)", quando a cliente lê "Versão do texto: 2026-12-03 · rascunho" e o registo "Versão 2026-12-03 · rascunho" | A mesma forma em todos os textos versionados: "Versão 2026-12-03 · rascunho" | `lib/features/mediator/presentation/public_requests_copy.dart`, `termsVersion` | flutter-dev |
| P3.7 | Pedido sem ofertas em largo (`pedido-sem-ofertas-desktop`) | "Fazer novo pedido público" e "Pedir a um escritório" empilhados, à largura de 640 | Lado a lado quando cabem (`ButtonPair`, regra "Texto de botão nunca quebra"), como no render; empilhados em compacto | `public_request_page.dart`, bloco das saídas sem ofertas: `ButtonPair(fill: true, …)` | flutter-dev |
| P3.8 | Lista do mediador (`mediador-lista-*`) | Entre "Automóvel Ref. 7KQ-4M2" e a linha de resumo há cerca de 24; cada linha fica com 125 de altura | `s4` a `s8` entre o nome e o resumo, como no render (linhas de ~105) | `public_requests_list_page.dart`, linha da tabela | flutter-dev |
| P3.9 | Os meus pedidos, "A carregar…" em "Mostrar mais" (sem golden) | `PublicRequestsCopy.loadingMore` e `MediatorPublicCopy.loadingMore` dizem "A carregar…" | "A mostrar mais…" (vocabulário: "Carregar" é só o upload do cliente) | `public_requests_copy.dart` (cliente e mediador), `loadingMore` | flutter-dev |

## Sem correção (verificado e certo)

- **Paridade:**
  - Registo nos 3 tamanhos e a 1.3, incluindo a resposta neutra.
  - Entrar com "Ainda não tem conta?".
  - Formulário de Automóvel e de Multirriscos, incluindo o incompleto: a página desce até "Ano da matrícula", os erros aparecem no sítio e a frase da barra também.
  - Os dois "sem escritórios": a introdução própria e a linha dos tipos.
  - A folha pública igual nos três sítios, com a referência e as marcas de simplificação só do lado da cliente.
  - "A publicar…" com o spinner no botão e "Alterar respostas" desativado.
  - Pedido publicado com um só aviso e sem a 1.ª frase das Ofertas.
  - Confirmação de cancelar: a opção segura primeiro, e em compacto a ação por baixo.
  - A secção "Pedidos públicos" depois de "Por responder", com `TagLabel` e estados com ícone e palavra.
  - Linha da conta desligada e ligada; entrada "6 abertos nos seus tipos e distritos"; lista com "0 de 3" e a barra de 3 segmentos; resumo com "O que o escritório não vê" e sem marcas; sino com "Novo pedido público: Automóvel, Braga".
- **Diferenças aceites:**
  - "Ver o resumo" e "Pedir a um escritório": encurtados pelo lead para caberem a 320 e a 1.3.
  - O painel lateral do formulário não fica fixo em largo: aceite pelo lead.
  - Os botões da escolha do caminho à largura de cada coluna (no render tinham a largura do rótulo): ficam com o mesmo tamanho, o que cumpre melhor "as duas opções têm o mesmo tamanho".
  - Copy do painel "Veem": segue o `03-design.md` ("As respostas e o distrito.", "Há quantos dias publicou…") e não o texto do render.
  - O pé "Publicado hoje…" do render da pré-visualização não existe na app. Está certo: antes de publicar não há data.
  - "Terminou sem ofertas a …" em `tintaMedia` e sem negrito: segue o `03-design.md` (o render tinha `corpoForte`).
  - Distritos da adesão por colunas (Aveiro a Leiria à esquerda) e não por linhas: lê-se por ordem alfabética, e a ordem de Tab segue a coluna.
  - O recuo de 4 dos `TextAction` sem ícone ("Ler o aviso de privacidade", "Alterar tipos e distritos"): já existe desde a 001 e o render de Entrar mostra o mesmo.
- **Artefactos dos goldens, não da app:**
  - O Turnstile é um falso de 300 × 65 desenhado no teste (o real é um iframe da Cloudflare).
  - "Publicado há 2 dias" num pedido acabado de publicar: o pé usa `DateTime.now()` e a fixture está a 3 dez.
  - O sino sem contador, exceto em `mediador-sino-*`: as outras fixtures não têm notificações.
  - "Partilha os seus dados com 1 escritório": o repositório de consentimentos falso só tem uma concessão.
  - A sombra do diálogo com contorno duro: o `flutter_test` desliga o desfoque.

## Decisão (fechada no ciclo 2)

**P2.1, ordem de Publicar / Alterar respostas em compacto.** Decidido pelo Henrique: **A**. A mesma ordem em todos os tamanhos e a mesma largura nos dois botões. Isto substitui o render aprovado `previa-*-telemovel`, que tinha "Publicar" em cima. As opções eram:

- **A) (recomendado)** A mesma ordem em todos os tamanhos: "Alterar respostas" primeiro e "Publicar" depois (em compacto, por baixo). É a regra das folhas de confirmação decidida a 04/12, a ordem de Tab deixa de mudar com o zoom, e "Publicar" fica perto do polegar.
- B) Manter "Publicar" em cima em compacto, só com larguras iguais. A ordem de Tab continua a mudar entre compacto e largo.

## Goldens

- `test/design_review/006a/` (tag `design-review`, fora da regressão; os PNG mudam entre Linux e Windows):
  - `client_review_test.dart` (46 casos):
    - `registo`, `novo-pedido`, `formulario`, `previa`, `pedido-publicado` e `meus-pedidos`: telemóvel, tablet, desktop e telemóvel a 1.3;
    - `entrar`: os 3 tamanhos;
    - `registo-enviado`, `formulario-casa`, `-inicio`, `-incompleto`, `previa-casa`, `-a-publicar`, `-erro-publicar`, `pedido-sem-ofertas` e `pedido-cancelar`: telemóvel e desktop;
    - `meus-pedidos-vazio-telemovel`.
  - `mediator_review_test.dart` (16 casos, mais 2 à espera do P1.1):
    - `mediador-clientes-desligado`, `-clientes-ligado`, `-lista` e `-resumo`: os 3 tamanhos;
    - `mediador-adesao-telemovel`;
    - `mediador-resumo-telemovel-1.3`;
    - `mediador-sino`: telemóvel e desktop (folha lateral).
    - `mediador-adesao-tablet` e `-desktop`: gerados desde o ciclo 2 (`_sheetBroken = false`, depois do P1.1).
  - Fixtures em `review_fixtures.dart`: o catálogo real da migração 006a e o `ReviewPublicRepo` (resumo generalizado, referência `7KQ-4M2`).
- Gerar: `flutter test --tags design-review test/design_review/006a --update-goldens`. Para regenerar só os afetados, acrescentar `--name "<prefixo>"`.
- Depois do ciclo 1:
  - P1.1 → `mediador-adesao-*`;
  - P1.2 → `previa-erro-publicar-*`;
  - P2.1 → `previa-*`;
  - P2.2 → `mediador-adesao-*`;
  - P2.3 → `formulario-*`;
  - P2.4 → `pedido-sem-ofertas-*`;
  - P2.5 → `novo-pedido-*`;
  - P3 → os do ecrã de cada ponto.

## Ciclo 2 (05/12)

Correções nos commits `eb39324`, `d5d96e1` e `c781c6b`. Goldens regenerados só nos ecrãs afetados: `mediador-adesao-*` (agora também em tablet e desktop), `previa-*`, `formulario-*`, `pedido-sem-ofertas-*`, `pedido-publicado-*`, `novo-pedido-*`, `mediador-lista-*`, `mediador-resumo-*` e `meus-pedidos-vazio-telemovel`.

| # | Estado | O que se vê no golden |
| --- | --- | --- |
| P1.1 | Resolvido | A folha lateral de 440 abre a 768 e a 1280, sem ecrã de erro (`mediador-adesao-tablet`, `-desktop`) |
| P1.2 | Resolvido | Sem ligação fica a faixa, mais um só aviso ("Sem ligação. Nada foi publicado; quando a ligação voltar, carregue em «Publicar»: não fica repetido."), sem ação. "Tentar de novo" deixou de aparecer |
| P2.1 | Parcial (passa a P2.6) | A ordem está certa em todos os tamanhos. Em compacto, incluindo a 1.3, os botões estão empilhados à largura da coluna, com o mesmo tamanho. Em médio e largo ficam lado a lado (não empilham, com a fonte dos testes, a 768 nem a 1280) e a frase cabe numa linha. **Mas as larguras continuam diferentes:** "Alterar respostas" tem 188 e "Publicar" 115, porque os botões não enchem as casas de 194 do `ButtonPair` |
| P2.2 | Resolvido | Os quatro grupos estão ao nível 4 (`rotulo` com régua fina) e não mostram a contagem 0, em compacto e na folha lateral |
| P2.3 | Resolvido | "O que os escritórios veem" tem a régua de secção, à mesma altura da régua de "1 Tipo de seguro" |
| P2.4 | Resolvido (só "terminou") | "Já não é visto por nenhum escritório: o pedido terminou." O caso "cancelou o pedido" não tem golden e não foi visto |
| P2.5 | Resolvido | "Quem vê", "O que vê" e "Depois" em `rotulo`, alinhados pela linha de base com o texto |
| P3.1 | Resolvido | A nota dos tipos e a introdução da lista do mediador partem em 2 linhas dentro de 640 |
| P3.2 | Resolvido | O pé é igual dos dois lados: "Publicado hoje", "Ofertas: 0 de 3" e "Aceita ofertas até 8 dez 2026" (o "há 2 dias" da cliente é o artefacto da data, já conhecido) |
| P3.3 | Resolvido | Sem tipo, a barra tem só "Nenhum seguro escolhido", o botão desativado e a razão. A nota "Por agora, o pedido público é só para estes dois seguros." já não fica tapada |
| P3.4 | Resolvido no `_StatusLine` | O relógio de 18 fica centrado com "Terminou sem ofertas a 8 dez 2026". O `CheckRow` em rádio a 1.3 continua com o círculo um pouco acima do texto: é de `lib/core` e fica como ressalva para uma revisão do componente (não é desta feature) |
| P3.5 | Resolvido | "Com quem partilho" mostra só "Ainda não partilha os seus dados com nenhum escritório." |
| P3.6 | Resolvido | "Versão 2026-12-03 · rascunho" |
| P3.7 | Resolvido | "Fazer novo pedido público" e "Pedir a um escritório" lado a lado em largo, com 314 cada |
| P3.8 | Fica como ressalva (decisão do designer) | Os cerca de 24 entre o nome e o resumo vêm do alvo de toque de 48 do `NameLink`. O alvo ganha à paridade com o render: uma linha de 125 em vez de 105 não muda a leitura da tabela, e baixar o alvo seria pior. Não volta à lista |
| P3.9 | Resolvido | `loadingMore` diz "A mostrar mais…" na cliente e no mediador |

### Para o último ciclo

| # | Ecrã (golden) | O que está | O que devia estar | Ficheiro e correção | Dono |
| --- | --- | --- | --- | --- | --- |
| P2.6 | Barra da pré-visualização em médio e largo (`previa-tablet`, `-desktop`, `previa-casa-desktop`, `previa-a-publicar-desktop`, `previa-erro-publicar-desktop`) | O `ButtonPair(fill: true)` reparte bem as casas (194 + 12 + 194 nos 400), mas os botões levam `expand: compact`. Fora do compacto têm a largura do rótulo: 188 contra 115, encostados ao início de cada casa. Sem ligação, o par empilha (por causa da razão de "Publicar") e, outra vez, as larguras são diferentes | Os dois com 194 lado a lado e, empilhados, os dois com 400: é a decisão do Henrique ("com a mesma largura, em todos os tamanhos") | `lib/features/public_requests/presentation/public_request_preview_page.dart`, linhas 386 (`publish`) e 394 (`edit`): `expand: true` em vez de `expand: compact`. O `ButtonPair` com `fill` já dá a cada botão a sua casa. Regenerar `previa-*` | flutter-dev |

Nenhum P1 novo.

## Ciclo 3 (05/12, lead)

- **P2.6 feito:** `expand: true` nos dois botões da barra da pré-visualização; `previa-*` regenerados (5 PNG). Em `previa-desktop`: "Alterar respostas" e "Publicar" lado a lado com a mesma largura, a frase numa linha. P2.1 fechado.
- Polimento da 006a fechado: 0 P1 e 0 P2 em aberto. Ressalvas: P3.8 (alvo de toque de 48 do `NameLink`) e P3.4 (`CheckRow` a 1.3, revisão do componente); P2.4 "cancelou o pedido" sem golden.
