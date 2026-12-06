# 04 Plano: 007a Apagar a conta (cliente)

Só a fase **007a** (gate 1 e gate 2 de 06/12). A 007b (mediador e admin) está fora (D4 A).

Entradas comuns: `CLAUDE.md`, `docs/decisions.md` (gates 1 e 2 da 007, 06/12), `02-spec.md` (stories 1 a 6), `03-design.md` (sobretudo "Notas para o plano"), `renders/` (tabela do gate em `renders/README.md`), `docs/design/DESIGN.md`. Tabelas e funções a cobrir: todas as migrações em `supabase/migrations/` até à 006b. Migrações e funções: só ficheiros, nunca aplicados nem publicados pelos agentes (aplica e publica o lead, gate 3).

Decisões dos gates (06/12): carência de 7 dias com cancelamento (D1 B), conservar só prova de consentimento e auditorias sem conteúdo durante 5 anos provisórios, a rever com o parecer (D2 A), apagar também os pedidos já enviados ao escritório (D3 A), mediador, admin e exportação fora (D4 A, D7 A), confirmação "APAGAR" com sessão recente de 10 min e email com cancelamento (D5 A), aviso neutro aos escritórios (D6 A), ofertas apagadas com o pedido (D8 B). Design: botão sempre ativo com erro no campo; depois de cancelar volta a "Com quem partilho" com aviso; email de reautenticação com ramo próprio no template do link mágico; 3.º email "Apagamento cancelado"; cancelar pelo link termina todas as sessões; prazo das cópias de segurança com o número que o plano do Supabase garantir; regras novas no `DESIGN.md` no polimento.

| # | Tarefa | Dono (modelo) | Ficheiros permitidos | Depende de | Feito quando |
| --- | --- | --- | --- | --- | --- |
| 1 | **Esquema e funções da 007a**: estado "em apagamento" no perfil com `requested_at` e `scheduled_for` (contados no servidor); RPCs do cliente (consequências com contagens, sessão recente e até quando, pedir com idempotência, cancelar, estado da carência); início da carência atómico (concessões ativas e pendentes retiradas com motivo `conta_apagada`, notificação neutra aos escritórios, pedidos públicos abertos cancelados e ofertas descartadas, pedidos por enviar cancelados, pedidos da 006b à espera do prémio terminados; sessões terminadas); bloqueio de tudo o resto enquanto em apagamento (RLS/funções); apagamento final atómico e repetível (Storage, linhas do cliente, pedidos públicos e ofertas, perfil anonimizado "Conta apagada", `auth.users` apagado, email livre para nova conta) com conservação só do que o D2 diz; verificação automática de 0 linhas fora das conservadas; tarefa agendada (`pg_cron`, a ativar na migração; frequência que cumpra a hora prometida); auditoria; teste que falha se aparecer uma tabela com `client_id`/`user_id` sem tratamento. Matriz em transação com ROLLBACK e regressão 001 a 006b | supabase-dev (opus) | `supabase/migrations/20261207120000_007a_account_deletion.sql`, `supabase/tests/007a_isolation_matrix.sql` | nada | Idempotente, validada em Postgres local com a matriz 007a a 0 FAIL e sem regressões; contrato, resumo para o Henrique e queries de verificação ao vivo no cabeçalho |
| 1b | **Emails e cancelamento por link**: função de servidor para os 3 emails (pedido com link de cancelar, concluído, cancelado) e o ramo de reautenticação no link mágico, com o `_shared/mailer.ts` existente (sem fornecedor configurado: falha registada e estado do email "falhou", nunca bloqueia o pedido); cancelar pelo link (token de uso único, termina todas as sessões) | supabase-dev (opus, mesmo agente da 1) | `supabase/functions/account-deletion/**`, `supabase/functions/_shared/**` (só ficheiros novos), `supabase/functions/README.md` (só a secção nova), `supabase/tests/007a_deletion_check.mjs`, e a parte de servidor que precisar dentro da migração da 1 | 1 | Teste local verde; contrato no cabeçalho |
| 2 | **App: dados, estado, rotas e ecrãs**: repositório contra o contrato; máquinas de estado (pedir com "A pedir…", reautenticação por email, duplo toque, offline, erro; carência; cancelar); rotas (apagar, carência que prende a sessão em apagamento, páginas sem sessão: cancelado pelo link, link inválido, conta apagada); ecrãs 1 a 5 de `03-design.md` iguais aos renders | flutter-dev (opus: sessão, rotas, estados destrutivos) | `lib/app/**`, `lib/features/account/**` (novo), `lib/features/auth/**` (só o necessário para a sessão em apagamento), `lib/features/consent/presentation/**` (entrada em "A sua conta"), `test/**` correspondentes | 1, 1b (contratos escritos) | Widget tests dos estados a 320/390/768/1280 e 1.3; analyze só com os 6 antigos; testes verdes |
| 3 | **QA**: matriz 007a e extras ao vivo (scripts com ROLLBACK, corridos pelo lead), apagamento completo numa conta de teste criada e apagada dentro de uma transação, carência e cancelamento, escritórios sem acesso logo no pedido, nada fica a meio, conservação conforme D2, regressão; veredicto em `05-qa.md` | qa (opus: dados pessoais) | `docs/features/007-apagar-conta/05-qa.md`, `supabase/tests/**` (novos), `test/**` só testes novos | gate 3, 2 | Veredicto; 0 dados do cliente fora do conservado |
| 4 | **Polimento e goldens** da 007a; regras "Confirmação escrita" e "Estado que bloqueia a conta" no `DESIGN.md` | designer (opus) | `test/design_review/007*/**`, `docs/design/DESIGN.md`, `docs/features/007-apagar-conta/polimento.md` | 3 | Goldens lidos; correções vão ao dono (máx. 2 ciclos) |

## Ordem e paralelismo

- **1** e depois **1b** (o mesmo agente). **2** começa logo que os contratos estejam escritos. **GATE 3**: resumo ao Henrique (ativar `pg_cron`; apagamento definitivo de dados de quem o pedir), aplicar, publicar a função, correr as matrizes ao vivo, registar em `docs/decisions.md`.
- **3** depois do gate 3 e da 2. **4** no fim.
- O email só funciona com o Brevo e o domínio (pendente do Henrique); até lá, o estado "falhou" aparece na carência e o cancelamento faz-se na app.

## Decisões do lead (fora dos gates)

- Código da app num módulo novo `lib/features/account/**`.
- Uma só tarefa de app (dados + ecrãs) porque a feature é pequena e os estados são o difícil.

## Gates

- [x] Gate 1: âmbito aprovado (06/12)
- [x] Gate 2: design aprovado (06/12)
- [ ] Gate 3: migração 007a aplicada e função publicada
- [ ] Gate 4: release aprovada
