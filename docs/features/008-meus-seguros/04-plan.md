# 04 Plano: 008 Os meus seguros

Gate 1 aprovado a 16/12 (D1 B, D2 A, D3 A; lead: D4 A, D5 A, D6 A; ver `docs/decisions.md`). Spec: `02-spec.md`. Design: `03-design.md` e `renders/` (gate 2).

## Decisões técnicas do lead

- **Lista de seguradoras (D4):** fica no servidor, como dado (muda sem nova versão da app), no molde das opções da 006b (`code`/`label`, `outra` no fim). Base: a lista completa da 004a (`lib/features/extraction/rules/insurers.dart`), **incluindo** as de vida/saúde, porque a 008 aceita todos os tipos. A app lê-a por RPC; não há cópia em Dart para a 008.
- **Acesso aos dados:** como no resto do projeto, a app não tem privilégios diretos nas tabelas novas; tudo passa por RPCs `security definer` com `search_path` vazio e identidade por `auth.uid()`. Seguro de outro cliente, ou inexistente: a mesma resposta (`not_found`), nunca "sem permissão" (3.4).
- **Avisos:** função diária num `pg_cron` novo (`client-insurances-tick`, uma vez por dia, fora de :00/:15/:30/:45 para não se cruzar com o `public-requests-tick`). Idempotência pelas marcas na própria linha (data a que se refere cada aviso), para que editar a data reabra os avisos (4.4). Ignora contas em carência (4.6). Datas em dias de Lisboa.
- **007a:** a migração altera, com `create or replace`, as **versões mais recentes** das funções de apagamento (procurar a última definição em todas as migrações, não só na `007a`): apagar `client_insurances` e as notificações `client_insurance` no fim da carência, incluí-las na verificação "0 linhas", escondê-las e calar avisos durante a carência, e juntar `insurances` às contagens das consequências.
- **"Pedir propostas" (5.1):** parâmetro `tipo` nas rotas `/cliente/pedir` e no novo pedido da 005a; só pré-seleciona, não salta passos nem limites (5.3).

## Tarefas

| # | Tarefa | Dono (modelo) | Ficheiros permitidos | Depende de | Feito quando |
| --- | --- | --- | --- | --- | --- |
| S1 | Servidor: tabela `client_insurances`, lista de seguradoras, RPCs (listar, ler, criar, editar, apagar, opções, "já existe este tipo + seguradora" para 6.2), CHECKs e limite de 30 no servidor, kinds `renovacao_60`/`renovacao_30`, tarefa diária, alterações à 007a; contrato para a app | supabase-dev (opus) | `supabase/migrations/20261216120000_008_client_insurances.sql`, `supabase/tests/008_*.sql`, `docs/features/008-meus-seguros/04-contract.md` | Gate 1 | Migração escrita e **não aplicada**; matriz `008_isolation_matrix.sql` (ROLLBACK) cobre RLS/RPCs, avisos (60, 30, 4.3, 4.4, carência) e o apagamento da 007a; contrato com assinaturas, erros e exemplos |
| G3 | Gate 3: resumo ao Henrique, aplicação pelo lead, verificação ao vivo, regressão das matrizes (007a incluída), registo em `decisions.md` | lead | `docs/decisions.md`, `docs/STATUS.md` | S1 | Aplicada e verificada |
| F1 | App, base: domínio, repositório Supabase (pelo `04-contract.md`), controlador, rotas `/cliente/seguros*` com guardas, entrada na navegação do cliente, abrir notificações `client_insurance` no detalhe, parâmetro `tipo` na escolha (006a) e no novo pedido (005a); páginas mínimas que compilam | flutter-dev (opus: rotas, guardas e muitos estados) | `lib/features/insurances/domain/**`, `lib/features/insurances/data/**`, `lib/features/insurances/application/**`, `lib/app/router.dart`, `lib/app/routes.dart`, `lib/features/notifications/**` (só o encaminhamento do kind), ficheiros de rota/escolha da 006a e 005a que recebem `tipo`, `test/features/insurances/application/**` | Gate 2, S1 (contrato) | `flutter analyze` sem problemas novos; testes do controlador e das rotas (guardas, 3.4, 4.5, `tipo`) verdes |
| F2 | App, ecrãs: lista, vazio, formulário (novo/editar, erros 1.2/1.4, "Outra"), detalhe com "Pedidos do mesmo tipo", folha de apagar, "Pedir propostas", estados (a carregar, erro, offline), tablet/desktop com painel; atalho "Já tenho este seguro" (6.1/6.2) no pedido concluído (005a) e na escolha confirmada (006b); contagem de seguros nas consequências da 007a; goldens em `test/design_review/` | flutter-dev (sonnet) | `lib/features/insurances/presentation/**`, os ecrãs de pedido concluído (005a), escolha confirmada (006b) e consequências (007a) só no ponto do atalho/contagem, `test/features/insurances/presentation/**`, `test/design_review/008_*` | F1 | Ecrãs iguais aos renders aprovados com os widgets de `lib/core/widgets/`; testes de widget verdes; `flutter analyze` e `flutter test --exclude-tags design-review` verdes uma vez no fim |
| Q1 | QA: critérios 1.1 a 6.2 e estados, matriz ao vivo (ROLLBACK) e regressão 007a, isolamento entre clientes e zero acesso de mediador/admin; veredicto | qa (opus: isolamento e permissões) | `docs/features/008-meus-seguros/05-qa.md`, `supabase/tests/008_qa_extra.sql`, `test/features/insurances/qa/**` | G3, F2 | `05-qa.md` com veredicto e checklist manual de 8 passos |
| D2 | Polimento (designer modo 2) e releitura do qa só nos ecrãs mexidos | designer (opus), depois qa (sonnet) | `docs/features/008-meus-seguros/polimento.md`; correções voltam ao flutter-dev | Q1 | P-itens fechados |

## Ordem e paralelismo

1. S1 pode começar já (não depende do visual; os dados e regras estão fechados na spec). O designer trabalha em paralelo.
2. Gate 2 (renders) e gate 3 (migração) podem acontecer na mesma paragem.
3. F1 depois do gate 2 e do contrato de S1 (pode usar um repositório falso nos testes antes da aplicação). F2 depois de F1 (nunca em paralelo: partilham as páginas mínimas).
4. Q1 depois de G3 e F2; D2 no fim; gate 4.

## Gates

- [x] Gate 1: âmbito aprovado (16/12)
- [ ] Gate 2: design aprovado
- [ ] Gate 3: migração aplicada pelo lead com o OK do Henrique
- [ ] Gate 4: release aprovada
