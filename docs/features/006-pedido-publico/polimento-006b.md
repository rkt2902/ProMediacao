# Polimento visual da 006b (tarefa 6, designer)

> 07/12/2026. Classificação: **refinamento** (paridade com os renders aprovados no gate 2 da 006b, a 06/12). Nada de token, cor, fonte, ícone ou dependência nova.
>
> Lidos: 117 goldens novos (`test/design_review/006b/goldens/`) contra os renders (`renders/006b/`) e o `03-design.md` (da secção "Diagnóstico (006b)" em diante). Gerados com `flutter test --tags design-review test/design_review/006b --update-goldens`. Os nomes são os dos renders: sem sufixo é a janela, `-completo` é a página inteira, e `-1.3` é o texto a 1.3. Lado do cliente: ofertas (1, 3, indisponível, escolhida, prazo, trocar, recusado, confirmado, acima, retirar, terminou, offline), escolher (mais a partilhar, erro, outra, indisponível e offline), pedido feito (também com o prémio confirmado), Os meus pedidos, e o pedido recusado no envio e na resposta. Lado do mediador: resumo (antes, enviada, alterada, bloquear), Dar oferta (início, preenchida, erro, alterar), As minhas ofertas (5 carimbos, vazio), pedido nascido da escolha (confirmar, acima, diálogo, confirmado, prazo, recusar) e bloqueados.

## Diagnóstico

A 006b está muito perto dos renders, e no essencial bate certo:

- As 3 folhas lado a lado em largo têm as linhas alinhadas entre si (prémio, seguradora, coberturas, franquia, validade e nota começam à mesma altura nas três). Os botões "Escolher esta oferta" ficam todos à mesma altura, e nenhuma folha está em destaque.
- "Indicativo" aparece em todas as folhas, no mesmo sítio. As coberturas ausentes leem-se como texto ("Sem quebra de vidros"), não só pelo ícone.
- A escolha funciona como consentimento: o nome do escritório está no título, há "Quem passa a ver / Fica consigo", os 3 passos e a barra com dois botões iguais.
- No estado "escolhida", as outras ofertas ficam com o botão desativado e a razão escrita.
- O prémio aparece como "Indicativo | Confirmado". Acima do máximo, a percentagem e o motivo vêm em texto, sem cor no número.
- A pergunta da decisão 3 tem dois botões iguais, com a opção que não faz nada primeiro.
- "Dar oferta" mostra a pré-visualização ao vivo, em coluna fixa.
- "As minhas ofertas" tem os 5 carimbos, com "Escolhida" a verde.
- Recusar e Bloquear passam por `ConfirmSheet`.

O teste de cara de IA passa sem nenhum sinal: não há cartões com sombra, nem preço gigante ou colorido, nem "melhor oferta".

O que falhava:

- um rótulo de botão cortado no telemóvel;
- um número de registo e uma contagem partidos a meio da linha a 1.3;
- os botões da barra de "Dar oferta" com larguras diferentes;
- a área de trabalho "Confirmar o prémio" fora da folha;
- o "€" desalinhado nos campos de prémio;
- o estado "recusado" do cliente repetido na resposta e sem ícone no envio.

## 13% contra 14% (a nota antiga "renders ainda com 13%")

**O código está certo; os renders estão errados.** O limite é a percentagem acima do máximo, arredondada para cima: `ceil((590 − 520) / 520 × 100) = ceil(13,46) = 14`.

- **14% (certo):** servidor (`20261206120000_006b_offers.sql`, linhas 1219 e 1323, `ceil(…)`), app (`lib/features/requests/domain/offer_rules.dart`, `premiumAboveMaxPct`, a mesma conta em cêntimos), testes (`offers_client_test.dart`, `offers_chosen_test.dart`), `03-design.md` (linhas 549, 612, 615, 715 e 718 do ficheiro, e "Copy final": "arredondada para cima") e os goldens desta tarefa (`ofertas-acima-*`, `mediador-pedido-acima-*`, `mediador-pedido-confirmar-*`).
- **13% (errado), só nos renders:**
  - `renders/src/ofertas.html`, linhas 17, 52 e 62;
  - `renders/src/mediador-ofertas.html`, linhas 202 e 232;
  - `renders/src/fluxos-006b.html`, linha 72;
  - por isso também os PNG `renders/006b/ofertas-acima-*`, `ofertas-acima-completo-telemovel`, `ofertas-retirar-*`, `mediador-pedido-acima-*`, `mediador-pedido-confirmar-*` e `fluxo-006b.png`.
- **Comentário desatualizado** no cabeçalho da migração (linha 508: "o texto do design diz 13%"). O design já diz 14%. Só o supabase-dev mexe nele.
- **Proposta:** corrigir os 6 sítios do HTML e regenerar só esses PNG (`node docs/features/006-pedido-publico/renders/src/shoot.js 006b ofertas-acima* ofertas-retirar* mediador-pedido-acima* mediador-pedido-confirmar*` e, no fim, `fluxo-006b`). Os renders são de arquivo e não mudam a app. Não o fiz nesta tarefa, porque `renders/` não estava nos ficheiros permitidos.

## Corrigido nesta tarefa (só apresentação)

Goldens afetados regenerados e relidos. `flutter analyze` e `flutter test --exclude-tags design-review` correram no fim (ver o handoff).

| # | Sev. | Ecrã (golden) | O que estava | O que ficou | Ficheiro |
| --- | --- | --- | --- | --- | --- |
| C1 | Média | Prémio acima de 10% (`ofertas-acima-telemovel`, e o render `ofertas-acima-telemovel` também transbordava a caixa do aviso) | O rótulo "Retirar acesso e voltar às ofertas" ficava cortado a 390 com texto a 1.0 ("…voltar às ofer"). Viola "o rótulo de um botão cabe a 320 e a 1.3" | "Retirar o acesso". A frase do aviso já diz que se volta às outras ofertas. O diálogo que abre já usa "Retirar o acesso" como ação; é o padrão de "Recusar o pedido" no mediador. Cabe a 320 a 1.0 (~150 de rótulo para 172) e a 390 a 1.3 (~195 para 242) | `lib/features/public_requests/presentation/offers_copy.dart` (`withdrawAndBack`) |
| C2 | Média | 3 ofertas em desktop a 1.3 (`ofertas-completo-desktop-1.3`) | O n.º ASF partia-se a meio da linha: "N.º ASF 407 285" / "113" | Espaços que não quebram dentro do número e em "N.º ASF". Se a linha não cabe, o número desce inteiro | `lib/features/public_requests/presentation/offer_sheet_data.dart` (`formatAsf`, `offerSheetData`) |
| C3 | Baixa | Cabeça do pedido no telemóvel a 1.3 (`ofertas-telemovel-1.3`, `ofertas-acima-telemovel-1.3`) | "Publicado a 3 dez 2026, 10:40 · 3" / "ofertas": o número ficava sozinho no fim da linha | U+00A0 entre o número e a palavra em `subtitleOffers`, `withOffers` e `notSeenThree` (regra "Número e palavra não se separam") | `lib/features/public_requests/presentation/offers_copy.dart` |
| C4 | Média | Barra de "Dar oferta" em médio e largo (`mediador-oferta-*-desktop`, `-tablet`) | "Cancelar" com 120 de largura e "Enviar oferta" com 147, afastados um do outro dentro dos 400. O render tem os dois com 194 | Os dois com 194, lado a lado, com 12 entre eles. Os botões passam a `expand: true` e o `ButtonPair(fill)` iguala-os | `lib/features/mediator/presentation/offer_form_page.dart` (`_bar`) |
| C5 | Baixa | Campos de prémio (`mediador-oferta-completo-*`, `mediador-pedido-*`) | O "€" ficava encostado ao topo do campo. Era um `Text` dentro de um sufixo com 48 de altura mínima | Centrado na altura do campo (`Center(widthFactor: 1)`), como no render | `offer_form_page.dart` (mínimo e máximo), `lib/features/mediator/presentation/premium_confirm_section.dart` |
| C6 | Média | Pedido nascido da escolha (`mediador-pedido-*`) | O formulário "Confirmar o prémio" estava no `papel`, com o mesmo peso da secção só de leitura "Pedido público". O campo tinha 640, porque o `ConstrainedBox(400)` numa coluna `stretch` era anulado | A área de trabalho (de "A sua oferta" até "Confirmar prémio") passa a uma `WorkSheet` (`folha`, régua, raio `superficie`; em compacto sangra até às bordas). A introdução e o prazo ficam por cima, no `papel`. O campo tem 400 (`Align` + `larguraFormulario`). É o que pedem o `03-design` ("área de trabalho `folha`") e o render | `premium_confirm_section.dart` (`_form`) |
| C7 | Baixa | Envio da 005a recusado (`envio-recusado-*`) | "Este escritório não pode aceitar este pedido" em `corpoPequeno` cinzento, sem ícone | O ícone `block` (`iconePequeno`, `tintaMedia`) antes da frase, como a linha de estado "não pode aceitar" do pedido público (estado com ícone + palavra) | `lib/features/client_requests/presentation/client_request_group_page.dart` (`_OfficeRow`) |
| C8 | Média | Ecrã de resposta recusado (`resposta-recusado-*`) | A mesma frase aparecia duas vezes seguidas: na cabeça (`corpoForte`) e como título do aviso por baixo. Viola o teste 4 de "Feedback e estados" | A cabeça deixa de a repetir. O aviso (`block` + o que fazer) é o único sítio do estado. O caso "acesso retirado" mantém o carimbo | `lib/features/client_requests/presentation/respond_view.dart` |

## Para o dono do ficheiro (não corrigido aqui)

| # | Sev. | Ecrã (golden) | O que está | Correção proposta | Ficheiro | Dono |
| --- | --- | --- | --- | --- | --- | --- |
| A1 | Baixa | As minhas ofertas e lista de pedidos públicos (`mediador-ofertas-*`) | O tipo do pedido é um `NameLink` com alvo de 48 em cada linha. Empurra o distrito ~36 para baixo, e todas as linhas parecem ligações, quando só "Abrir o pedido" é a ação pedida | O bloco tipo + ref + distrito passa a ser o alvo (regra "Ligações de nome em tabelas usam o bloco … como alvo, em vez de acrescentar altura"), com o distrito a `s4` do tipo, como no render. A lista da 006a (`public_requests_list_page.dart`) tem o mesmo padrão; mudar as duas juntas | `lib/features/mediator/presentation/my_offers_section.dart` | flutter-dev |
| A2 | Baixa | As minhas ofertas | A data por baixo do carimbo vem sem verbo ("28 nov 2026"), e a seguradora está em `registo` mono | Como no render: "Enviada a …" / "Válida até …", "Escolhida a …", "Pedido fechado a …", "Pelo cliente, a …"; a seguradora em `corpoPequeno` `tintaMedia`. Confirmar antes o que `statusAt` é em cada estado | `my_offers_section.dart`, `lib/features/mediator/presentation/offers_copy.dart` | flutter-dev |
| A3 | Baixa | Pedido nascido da escolha (`mediador-pedido-*`) | A cabeça diz "De Joana Rebelo Antunes" sem o email (o `03-design`, ecrã 16, e o render mostram-no). O `RequestDetail` não traz o email do cliente | Ler o email (regras da 001: o escritório com acesso vê-o) e mostrá-lo por baixo, em `corpo` `tintaMedia`. Toca no modelo e no contrato, não é só apresentação | `lib/features/mediator/presentation/request_head.dart`, `RequestDetail` | flutter-dev (e supabase-dev, se `get_request` não o devolver) |
| A4 | Baixa | Pedido feito (`pedido-feito-desktop`) | A nota da margem é a genérica da 005a ("Antes de enviar, confirma numa janela…") | Num pedido nascido de uma escolha: "O escritório confirma o prémio depois de ver os seus dados, até {data}." (render) | `lib/features/client_requests/presentation/respond_view.dart` (margem; precisa do `RequestPublicContext`) | flutter-dev |
| A5 | Baixa | Dar oferta (`mediador-oferta-*`) | Na secção 1 repete-se o rótulo "Seguradora" por cima do campo, e a ajuda vem antes do campo | Sem rótulo visível (o título da secção já o diz; o rótulo fica na leitura de ecrã) e a ajuda por baixo, como no `03-design` (ecrã 14) e no render | `lib/features/mediator/presentation/offer_form_page.dart` | flutter-dev |
| A6 | Baixa | Confirmar o prémio, acima do máximo | "14% acima do máximo da oferta (520 €). Indique o motivo." vem sem ícone (o render tem `warning_amber`) | Ícone `warning_amber` `estadoPendente` `iconePequeno` antes da frase (aviso: ocre só em ícone, sempre com palavra) | `premium_confirm_section.dart` | flutter-dev |
| A7 | Baixa | Bloqueados, folha lateral (`mediador-bloqueados-desktop`, `-tablet`) | Régua dupla por baixo do cabeçalho: a da folha mais a régua de topo da `RuledList` | Tirar a régua de topo da lista dentro da folha (ou o padding duplicado) | `lib/features/mediator/presentation/public_blocks_view.dart` | flutter-dev |
| A8 | Baixa | Pedido com ofertas, escolhida (`ofertas-escolhida-*`) | "Responder ao pedido" alinhado à coluna; no render está recuado como o texto da linha de estado (depois do ícone) | Recuar o botão `iconePequeno` + `s8`, como as ações de um aviso. É opcional: o golden atual também lê bem | `lib/features/public_requests/presentation/public_request_status.dart` | flutter-dev |
| A9 | Baixa | `renders/src/*` e PNG | 13% em vez de 14% (ver acima) | Corrigir e regenerar os PNG afetados | `docs/features/006-pedido-publico/renders/**` | designer (outra tarefa) |
| A10 | Baixa | `03-design.md`, ecrã 9 ("Acima de 10%") | A copy ainda diz "Retirar acesso e voltar às ofertas" | Passar a "Retirar o acesso" (C1) | `docs/features/006-pedido-publico/03-design.md` | designer (outra tarefa) |

## Desvios aceites (o golden fica como está)

- **Barra de "Escolher a oferta" em largo** (`escolher-desktop`): no render, a frase fica à esquerda e os dois botões à direita, em 400. No golden, a frase fica por cima e o par fica igual em 640. Experimentei o layout do render. Com o padding `s24` de qualquer botão, "Dar acesso e escolher" mede 222 e não cabe em metade de 400 (194). Os botões ficavam com 120 e 222, contra a regra "as duas saídas têm o mesmo tamanho". O render só cabia porque usava padding de 12. Reverti, e fica a regra nova no `DESIGN.md` ("Par igual de uma decisão").
- **"Nota do escritório" fora da caixa** (`ofertas-completo-desktop`): no render, o rótulo está dentro da caixa com a barra `cartolina`; no golden, está por cima dela. Fora da caixa, o rótulo alinha com os rótulos das outras linhas da folha (Seguradora, Franquia, Válida até), e é isso que faz a comparação linha a linha. Fica.
- **"Oferta enviada a …" em `corpoForte`** (no render, `corpo`): é a 1.ª linha de um estado com apoio por baixo, o que é coerente com "Feedback e estados". Fica.
- **Cabeça das folhas em 2 linhas** ("Oferta 1 de 3" / "Recebida a …"), quando o render as junta numa linha no modo compacto: fica. A quebra é limpa e igual nas três folhas.

## Diferenças que são só das fixtures dos testes (não são da app)

- Os valores do resumo vêm em minúsculas e abreviados ("30-39", "híbrido", "sim"). Os renders usam os rótulos do catálogo real. Os goldens da 006a, com o catálogo real, já os mostram certos.
- As minhas ofertas aparecem da mais antiga para a mais recente: o fake devolve-as ao contrário. O servidor ordena das mais recentes.
- O "Texto completo" da escolha mostra "Autoriza o {escritório} a ver os dados.", que vem do `FakeConsentRepository`. O texto real é o versionado da 001 (QA, resposta 5). **Não verificado com o texto real**: confirmar ao vivo que nenhum marcador fica por substituir.
- Na pré-visualização de "Dar oferta" falta "Porto ·" antes do n.º ASF, porque as definições do escritório no harness não trazem `officeDistrictLabel`. **Não verificado ao vivo.**

## Estados não renderizados no gate e agora vistos nos goldens

- **Texto a 1.3** (o gate deixou-o para aqui). Cliente: ofertas, escolher, acima e pedido feito no telemóvel; ofertas e escolher em desktop. Mediador: resumo, Dar oferta e "acima" no telemóvel; As minhas ofertas em desktop. Sem cortes nem sobreposições depois de C1 a C3; as linhas das folhas continuam alinhadas em desktop a 1.3.
- **Pedido feito com o prémio confirmado** (`pedido-feito-confirmado-completo-desktop`): "Indicativo | Confirmado" na secção "Pedido público", como descrito.
- **A variante "voltar a dar acesso"** continua sem golden (a fixture não tem uma concessão retirada antes). Fica para o checklist manual do QA.

## Teste de cara de IA

0 sinais. Não há `Card`, `AppBar`, FAB nem `ListTile` por defeito. As ofertas são folhas `folha` sem sombra, com réguas. Só há um botão cheio por ecrã: "Responder ao pedido" depois da escolha, "Dar acesso e escolher", "Dar oferta", "Enviar oferta" e "Confirmar prémio". Nenhum preço tem cor.
