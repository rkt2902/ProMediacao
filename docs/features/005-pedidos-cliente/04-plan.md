# 04 Plano: 005a O cliente existente pede um seguro

Só a fase **005a** (gates 1 e 2 de 03/12). A 005b e a 005c terão plano próprio depois do seu gate 2.

Entradas comuns: `CLAUDE.md`, `docs/decisions.md` (gates 1 e 2 da 005, 03/12), `02-spec.md` (stories 1, 4.1 a 4.3, 5, 6 na parte da 005a, 7), `03-design.md`, `renders/` (aprovados no gate 2), `docs/design/DESIGN.md`. Migrações: só escritas como ficheiros, nunca aplicadas pelos agentes (aplica o lead, gate 3).

Decisões do gate 2 que mudam a spec: com **1 escritório**, depois de pedir vai direto ao ecrã de resposta (aviso "Pedido feito ao escritório…"); o ecrã por pedido só existe com 2+ escritórios. **Vários escritórios (até 3) entre os que já têm concessão ativa entram na 005a.** Verbo "Pedir" / "A pedir…" / "Pedido feito"; "Enviar ao escritório" fica só para as respostas.

| # | Tarefa | Dono (modelo) | Ficheiros permitidos | Depende de | Feito quando |
| --- | --- | --- | --- | --- | --- |
| 1 | **Esquema 005a e matriz**: `batch_id` nos pedidos (um pedido por tipo e escritório; nunca visível a mediadores); nota do cliente (máx. 500); RPC atómica e idempotente de criação pelo cliente (revalida concessão ativa por escritório, papel cliente, tipos do catálogo, até 3 escritórios e 5 tipos por envio, 5 envios por 24 h, 10 pedidos abertos; erros com códigos estáveis); leitura para o "Novo pedido" (escritórios do cliente com o estado da concessão: ativa, retirada com `reaccept_grant`, sem acesso) e para o ecrã por pedido (linhas do próprio envio, com estado por escritório e "Sem acesso" quando a concessão foi retirada); notificação a cada mediador do destinatário sem dados de saúde; auditoria; prever no desenho (sem implementar) o bloqueio e a recusa da 005b. Matriz de isolamento em transação com ROLLBACK (mediador de B não vê pedido, nota nem `batch_id` de A; cliente não cria pedido a escritório sem concessão; limites; idempotência) e regressão das matrizes 001 a 004a | supabase-dev (opus) | `supabase/migrations/20261203120000_005a_client_requests.sql`, `supabase/tests/005a_isolation_matrix.sql` | nada | Idempotente, validada em Postgres local com a matriz 005a a 0 FAIL e sem regressões; contrato (RPCs, retornos, erros) no cabeçalho da migração. **Feita (03/12)**: aplicada e verificada ao vivo, matriz 38/0, regressões sem falhas |
| 1c | **`send-request-email` recusa pedidos `origin = 'cliente'`** (o mediador não pode mandar ao cliente o email "o escritório pediu-lhe…" de um pedido do cliente); publicação pelo lead | supabase-dev (sonnet) | `supabase/functions/send-request-email/**`, `supabase/tests/002_request_email_check.mjs` | 1 | Recusa com código estável; teste atualizado |
| 2 | **Dados, estado e rotas da 005a**: repositório e controladores contra o contrato da tarefa 1 (criar pedido, escritórios escolhíveis, envio agrupado), máquina de estados do "Novo pedido" (escolha, confirmar, a pedir, pedido feito, limite antes/no servidor, erro de rede com escolha mantida, offline, duplo toque sem duplicar), rotas novas (Novo pedido, ecrã por pedido, regresso do "Dar acesso de novo") e o salto direto para a resposta com 1 escritório | flutter-dev (opus: estados, rotas, dados pessoais) | `lib/app/**`, `lib/features/requests/{domain,data,application}/**`, `test/app/**`, `test/features/requests/**` | 1 (contrato escrito) | **Feita (03/12)**: `flutter analyze` só com os 6 antigos; 1257 testes verdes; repositório, máquina de estados (duplo toque, `replayed`) e rotas testados com fakes. A tarefa 3 herda `lib/app/route_builders.dart` (trocar os 3 placeholders) e apaga `lib/app/pending_pages.dart`. Decisões do lead: prévia do Novo pedido sem "Já tem no seu dossiê" na 005a (A); o pendente "Responder ao pedido de acesso" mantém a rota da 001 (A) |
| 3 | **Ecrãs do cliente**: `ClientNewRequestPage`, `ClientRequestGroupPage`, `MyRequestsPage` (ação na cabeça, linha agrupada, "Pedido por si", vazio), cabeça do `RespondView` para origem cliente, `ConsentPage` com a variante "voltar a dar acesso"; copy em `client_requests_copy.dart` / `respond_copy.dart` | flutter-dev (sonnet) | `lib/features/client_requests/**`, `lib/features/consent/presentation/**`, `test/features/client_requests/**`, `test/features/consent/**` | 2 | Igual aos renders nos três tamanhos e a 1.3; todos os estados da matriz do `03-design.md`; "Pedido feito" só com confirmação do servidor; widget tests |
| 4 | **Lado do mediador**: etiqueta "Pedido pelo cliente" (`RequestCopy.originClient`) nas listas e na ficha, cabeça do pedido ("De {cliente}", nota da cliente), "Criado" só com data, copy da notificação | flutter-dev (sonnet) | `lib/features/mediator/**`, `lib/features/notifications/presentation/**`, `test/features/mediator/**`, `test/features/notifications/**` | 2 (pode correr em paralelo com a 3) | Igual aos renders do mediador; nunca mostra outros destinatários; widget tests |
| 5 | **QA**: matriz 005a ao vivo (scripts com ROLLBACK, corridos pelo lead) e regressão 001 a 004a, criação atómica e idempotente, limites antes e no servidor, retirada a meio (4.3), 1 vs vários escritórios, offline, `flutter analyze` e `flutter test`, responsividade; veredicto em `05-qa.md` | qa (opus: isolamento) | `docs/features/005-pedidos-cliente/05-qa.md`, `supabase/tests/**` (novos), `test/**` só testes novos | gate 3, 3, 4 | Veredicto com a matriz; 0 divergências de isolamento |
| 6 | **Polimento e goldens** dos ecrãs da 005a; regra das etiquetas "Pedido por si"/"Pedido pelo cliente" e do vocabulário Pedir/Enviar no `DESIGN.md` | designer (opus) | `test/design_review/005*/**`, `docs/design/DESIGN.md`, `docs/features/005-pedidos-cliente/polimento.md` | 5 | Goldens lidos; correções vão ao dono do ficheiro (máx. 2 ciclos) |

## Ordem e paralelismo

- **1** primeiro. **2** começa logo que o contrato da 1 esteja escrito. **GATE 3**: resumo ao Henrique, aplicar pela API de gestão, correr a matriz 005a e as anteriores ao vivo, registar em `docs/decisions.md`.
- **3** e **4** depois da **2**, em paralelo (sem ficheiros comuns). **5** depois do gate 3, da 3 e da 4. **6** no fim.

## Decisões do lead (fora dos gates)

- Vocabulário "Pedir"/"Pedido feito" (D2 do designer, opção A) e regra das etiquetas no `DESIGN.md` (D4, opção A), aplicada na tarefa 6.
- Limites da spec aceites como ponto de partida; o limite de 10 pedidos abertos conta pedidos (2 tipos × 2 escritórios = 4).
- Só a tarefa 2 toca em `lib/app/**` e em `lib/features/requests/**`; só a 3 em `lib/features/client_requests/**`.

## Gates

- [x] Gate 1: âmbito aprovado (03/12)
- [x] Gate 2: design da 005a aprovado (03/12)
- [x] Gate 3: migração 005a aplicada (03/12)
- [ ] Gate 4: release da 005a aprovada
