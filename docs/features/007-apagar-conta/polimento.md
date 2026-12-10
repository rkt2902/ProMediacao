# Polimento da 007a: apagar a conta (tarefa 4)

Goldens lidos contra `renders/` (aprovados no gate 2) e contra o `03-design.md`, com a checklist de `flutter-art-direction`.

- **Goldens:** 90 PNG em `test/design_review/007a/goldens/`, gerados por `test/design_review/007a/client_review_test.dart` (tag `design-review`, fora da regressão).
- **Para gerar de novo:** `flutter test --tags design-review test/design_review/007a --update-goldens`.
- **Tamanhos:** telemóvel 390, tablet 768 e desktop 1280; telemóvel a 1.3 nos ecrãs principais; 320 em "apagar-pronto" e "carencia" para ver os rótulos dos botões. Os nomes seguem os dos renders.
- **Estados cobertos:** a entrada em "A sua conta" (`conta-*`); a página inteira (`apagar-completo-*`, `apagar-vazio-completo-*`); a carregar; erro ao abrir; os dois passos da folha (`apagar-confirmar-email-*`, `apagar-confirmado-*`, `apagar-pronto-*`); link enviado; sem a palavra; a pedir; erro; expirou; offline (página e folha); a carência (chegada, visita, já pedido, a cancelar, erro, offline, sem email); cancelado na app; cancelado pelo link; link inválido; "A sua sessão terminou" em Entrar; conta apagada.

**Veredicto:** o teste de cara de IA passa (0 sinais). A página é papel e tinta, a única superfície é a folha da decisão e o lacre só aparece no botão de entrada, no botão final e nos erros. Não há contagem decrescente nem toasts. A hierarquia (título, secções por ordem de tempo, folha) é a dos renders. Ficaram 7 diferenças, todas corrigidas por mim e todas só de apresentação. Sobram 3 observações baixas.

## Diferenças e correções

| # | Sev. | Onde (golden) | Diferença | Correção | Ficheiro | Estado |
| --- | --- | --- | --- | --- | --- | --- |
| P1 | Média | `apagar-completo-desktop`, `-tablet`, `apagar-confirmar-email-*`, `apagar-expirou-*` (médio e largo) | O par "Manter a conta" / "Confirmar por email" tinha 169 e 207 de largura, contra a regra "Par igual de uma decisão". O render mostra 194 + 194, mas só cabia porque usava um padding de cerca de 14 em vez de `s24` (é o mesmo caso do "Dar acesso e escolher" da 006b) | Antes de pôr o par em `larguraFormulario`, a página mede os rótulos possíveis com `AppType.botao`, à escala de texto do utilizador e com padding `s24`. Se algum não cabe em metade (194), o par vai à largura da folha (290 + 290 em médio e largo). "Manter a conta" / "Apagar a conta" / "Tentar de novo" cabem e continuam com 194 + 194 | `lib/features/account/presentation/delete_account_page.dart` (`_fitsHalf`, `_pair`) | Feito |
| P2 | Baixa | Listas de definição "Quando", "O que é apagado" e "O que fica conservado"; linhas de "Quem deixa de ver" e da carência | Padding vertical `s16` por linha, contra `s12` no DESIGN.md ("Listas de definição") e nos renders. A página saía cerca de 70 mais alta no telemóvel | `s12` nas duas linhas da feature | `lib/features/account/presentation/deletion_widgets.dart` (`DeletionDefinitionRow`, `DeletionIconRow`) | Feito |
| P3 | Baixa | `carencia-*` ("O que já aconteceu" e "O que acontece a seguir") | Ícones com `icone` 24: pesavam mais do que o texto e ficavam abaixo da 1.ª linha. O render usa 18, como as linhas de "Quem deixa de ver" | `iconePequeno` 18 (o valor por omissão do `DeletionIconRow`), alinhado com a 1.ª linha | `lib/features/account/presentation/grace_page.dart` | Feito |
| P4 | Baixa | `carencia-*` (cabeça) | O registo "Pedido a … · apagamento a …" estava a `tintaMedia`. O DESIGN.md pede `registo` a `tintaTenue` por omissão, e os renders também o usam | `tintaTenue` (5.2 sobre `papel`) | `grace_page.dart` | Feito |
| P5 | Baixa (copy, BUG-4 da QA) | `carencia-*`, "O que já aconteceu" | A frase da QA, "O seu pedido público foi cancelado. As ofertas recebidas são apagadas com a conta.", juntava um facto passado (com `check_circle`) e um futuro, numa secção que só diz o que já é verdade. Também trocava "que recebeu" (o vocabulário da página) por "recebidas" e partia em 2 linhas no desktop | Passou a duas frases, cada uma no seu tempo. Em "O que já aconteceu": "O seu pedido público foi cancelado." Em "O que acontece a seguir", com `schedule`, numa linha nova (`nextOffers`) que só aparece com pedido público: "As ofertas que recebeu no pedido público são apagadas com a conta." Fica verdade também se cancelar o apagamento (as ofertas só saem no fim). Regra nova no DESIGN.md: "uma frase nunca mistura os dois tempos" | `account_copy.dart` (`donePublic`, `nextOffers` novo), `grace_page.dart` | Feito |
| P6 | Baixa | `link-invalido-*` | Do título ao texto havia `s8` (o espaço da identificação, não o de um parágrafo) e do texto ao botão `s24`. As outras páginas sem sessão ("Conta apagada") e o render usam `s16` e `s32` | `s16` e `s32` | `lib/features/account/presentation/deletion_cancel_link_page.dart` | Feito |
| P7 | Baixa (copy, observação da QA) | `link-invalido-*` | O texto mandava entrar "na sua conta", mas depois do apagamento a conta já não existe e o mesmo link cai aqui | "Se a conta ainda existir, entre para ver o estado do apagamento. Enquanto estiver marcado, pode cancelá-lo lá." Serve aos dois casos e continua sem dizer porquê | `account_copy.dart` (`linkInvalidBody`) | Feito |

As correções P5 e P7 mudam o texto aprovado no gate 2. O `03-design.md` da 007a (ecrã 3, "O que já aconteceu", e ecrã 4, "Link inválido") ainda tem o texto antigo. Não o mudei, porque não está nos meus ficheiros desta tarefa.

## Observações sem correção

- **O1 (baixa):** em `apagar-link-enviado-*`, a razão "Pode pedir outro daqui a 47 s" sai em `corpoPequeno` sans. No render sai em `registo` mono. Vem do `TextAction` partilhado (`disabledReason`), usado em toda a app, por isso não mexi. Proposta: deixar assim, porque é uma frase, não um registo.
- **O2 (baixa, fixture):** em `carencia-*`, o colofão mostra só o wordmark. A sessão de teste em carência (`pendingClient()`) não tem nome nem data de abertura. Se no servidor o perfil não se ler durante a carência, é o comportamento previsto ("só o wordmark até o perfil chegar"). Se se ler, aparece "Dossiê de {nome}", como em `carencia-pedido-completo-*`. Ninguém precisa de fazer nada.
- **O3 (informação):** `conta-*` e `apagar-completo-*` mostram "Nome, email e o registo de entrada." (a Maria das fixtures não tem palavra-passe). O render do gate mostra a variante com palavra-passe. As duas estão certas pelo `03-design.md`.

## Conferido sem diferenças

- A entrada "Apagamento" em "A sua conta" (`conta-*`): botão à direita em médio e largo, por baixo e à largura em compacto.
- A ordem das secções, as contagens e a nota `info_outline`.
- A versão "v0.1" em `registo`.
- A folha a sangrar em compacto.
- Passo 2: "Manter a conta" e "Apagar a conta" com 194 + 194 (empilhados em compacto, a segura em cima). O erro no campo e o "Tentar de novo" no próprio botão.
- O aviso de expirou dentro da folha.
- Offline: a faixa e a razão por baixo do botão desativado.
- A carência a 320 e a 1.3: "Cancelar o apagamento" numa linha, título em 2 linhas, "3 pedidos" sem quebra.
- O depois de cancelar: o aviso na cabeça de Com quem partilho e os 2 escritórios com "Retirado a 6 dez 2026, 10:14".
- As páginas sem sessão: coluna 400, separador "Acesso" e colofão sem sessão.
- "A sua sessão terminou" em Entrar, com o email preenchido.

## Extra 006b (A9 e A10 de `polimento-006b.md`)

- **A9:** a percentagem passou de 13% para 14% (`ceil`) em `renders/src/ofertas.html` (linhas 17, 52 e 62), em `mediador-ofertas.html` (202 e 232) e em `fluxos-006b.html` (72).
  - No mesmo HTML, o botão e as legendas "Retirar acesso e voltar às ofertas" passaram a "Retirar o acesso", como na app (C1).
  - Regenerei só os PNG afetados: `ofertas-acima-*` (4), `ofertas-retirar-*` (3), `mediador-pedido-acima-*` (3), `mediador-pedido-confirmar-*` (3) e `fluxo-006b.png`.
- **A10:** no `03-design.md` da 006, linhas 560 e 615, "Retirar acesso e voltar às ofertas" passou a "Retirar o acesso".
