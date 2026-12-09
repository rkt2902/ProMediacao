# Estado do projeto

Atualizado: 2026-12-07 (chat novo; branch `ccr-c95f89eb-7an7f3` a partir do `main`)

## Agora

- **005a (cliente pede a escritórios com acesso)** em `docs/features/005-pedidos-cliente/`: gates 1 e 2 aprovados (03/12); plano em `04-plan.md`; tarefa 1 (migração `20261203120000_005a_client_requests.sql` + matriz, supabase-dev opus) em curso. A seguir: gate 3 (aplicar e verificar ao vivo), tarefas 2 a 6.
- **006 Pedido público com ofertas** (`docs/features/006-pedido-publico/`): substitui a 005b/005c e junta o essencial das antigas 006/007 (roadmap revisto a 03/12, `docs/business/roadmap.md`). Gate 1 (03/12) e gate 2 da 006a (03/12) aprovados; porta falsa em `porta-falsa.md`. A seguir: `04-plan.md` da 006a pelo lead e supabase-dev (opus), depois de fechar a 005a. Branch da sessão: `ccr-bd31650b-6ydnwu` (a partir do `main`).
- **004a no `main`** (PR #9). Pacote: `docs/features/004-revisao-ficha/` (01 a 05, `spike-extracao.md`, `polimento.md`, `renders/`). Migrações `20261201120000_004a_review_sheet.sql` e `20261201140000_004a2_reading_fixes.sql` aplicadas e verificadas ao vivo.
- Feito: motor de leitura sem IA (regras + plataforma no navegador, pdf.js e tesseract.js locais, 0 pedidos a terceiros), revisão do mediador por item, ficha com origens/candidatos/conflitos, coberturas, regras de leitura por escritório, revisão final, exportação PDF/Excel, etapas, telefone do mediador, verificação no envio do cliente (bloqueia só defeitos certos, avisa nas dúvidas, confirmação antes de enviar, .docx convertido), coberturas pretendidas com opções e ideias, regra "Feedback e estados" aplicada também à 001 a 003.
- Testes: `flutter test --exclude-tags design-review` 1190 verdes; `flutter analyze` só com os 6 erros antigos de `spike/004_extraction/pdfrx_probe`. Goldens da 001 a 004a regenerados (`test/design_review/`).
- Uso: último registo (36.º, 02/12) janela nova; ver `docs/usage-log.md`.

## Ponto de retoma (07/12)

Branch: `ccr-c95f89eb-7an7f3` (a partir do `main`, PR #11).

1. **007a Apagar a conta** (`docs/features/007-apagar-conta/04-plan.md`):
   - **Gate 3 FEITO a 07/12** (ver `docs/decisions.md`): migração aplicada e verificada ao vivo (matriz 007a 35/0, regressão toda verde), `account-deletion` v1 e `create-client` v6 publicadas, segredo do cron e Vault definidos (ping 200), Redirect URL `localhost:8080/cliente/conta/apagar`. Falta só o template do Magic Link (ramo "apagar"), quando houver Brevo e domínio.
   - **App (tarefa 2) FEITA a 07/12** (flutter-dev opus, commit 266474c): causa das falhas era o `SessionController` a usar `SharedPreferences` por defeito (preso nos testes); `lib/main.dart` liga o store persistente e o `AccountDeletionHttpClient` (403 `account_deletion_pending`); ecrãs acertados pelos renders; 1973 testes verdes; `docs/wip/` apagado. Decisões do lead: `LabeledField` com `textCapitalization`/`autocorrect`/`enableSuggestions` para o campo APAGAR (A) e colofão sem transbordo a 1280 ×1.3 (A), feitas (commit 7193bdf, 1974 testes verdes). **QA da 007a a 07/12: PASSA COM RESSALVAS** (`05-qa.md`; matriz 35/0, extra 4/1/2, varrimento sem email nem nome depois de apagar, 1985 testes). BUG-4 e BUG-5 corrigidos (a47ea95). **Migração `007a2` APLICADA a 09/12** (BUG-1 + R1; verificações 1 a 6, matriz 35/0, extra 10/0/1, regressão completa verde). **BUG-3 = A (Henrique, 09/12): migração `007a3` escrita** (`supabase/migrations/20261209120000_007a3_withdrawal_notice.sql`: trigger `ativa`→`retirada` com o aviso neutro, sem aviso a mais no apagamento; provada em ROLLBACK, 007a extra 11/0/0, regressão verde; matriz 002 M06 ajustada) **NÃO aplicada, à espera do OK do Henrique**. Lead: o sino do mediador já mostra o aviso (A); só concessões `ativa` (como no apagamento). **Reteste do QA da 007a (09/12): FALHA só pelo BUG-6 novo** (Alta, app: cliente em carência que reabre a app fica em "Não foi possível ligar"; o postgrest perde o código num `.maybeSingle()`). Servidor certo: BUG-1, R1, BUG-2, 4, 5 confirmados; 103 RPCs revistas. **BUG-6 corrigido a 09/12** (opção B: `accountGuardOf` lê o código também do `message`/`details`; testes BUG-6 sem `skip`; 2010 testes verdes). **`007a3` APLICADA a 09/12** (BUG-3 corrigido; extra 11/0/0, regressão verde). **Em curso:** fecho do veredicto pelo QA (opus, retomado). A seguir: gate 4 da 006b e da 007a (PR do branch para o `main`). Nota: o X02 dos extra conta como FAIL (não RISCO) até a 007a3 ser aplicada. Lead: `session_not_found` com 403 (A). BUG-2 corrigido na app (9e26e7d, 1996 testes; Entrar mostra o aviso neutro "A sua sessão terminou" no `session_not_found`, lead A). **Polimento da 007a feito a 08/12** (`polimento.md`, 90 goldens em `test/design_review/007a/`, texto novo do BUG-4 e do link inválido aceite pelo lead). A seguir: aplicar a `007a3` e correr X02 (11/0/0), 002 (35/0) e a regressão; gate 4. **BUG-3 por decidir no gate** (A: a retirada da 001 também gera o aviso neutro, recomendado; B: tirar o aviso da 007a).
2. **006b** (`docs/features/006-pedido-publico/04-plan-006b.md`, QA em `05-qa-006b.md`): `006b2` e `006b3` aplicadas e verificadas ao vivo a 06/12 (006b3 10/0, 006b 43/0). **BUG-6 da app corrigido a 07/12** (commit b9be278: `RequestDetail.refused`/`refusedAt` lidos do `get_request`, ecrã de resposta com o aviso 6.3 e sem barra "Enviar"; a página de grupo já desenhava `declined`; 1779 testes verdes na worktree). **Reteste do QA a 07/12: PASSA COM RISCOS** (BUG-1 a BUG-7 fechados; R1 aceite; R4/R5 numa migração `006b4`, ver `decisions.md`). **Polimento da 006b feito a 07/12** (45d054e: 117 goldens, 8 correções; lead: aceite o desvio da barra "Escolher a oferta" (A) e o rótulo "Retirar o acesso"). A1, A2, A4 a A8 feitos a 08/12 (A3 adiado: precisa de `client_email` no `get_request`, migração futura). A9/A10 feitos (renders com 14% e "Retirar o acesso"). **`006b4` APLICADA a 09/12** (V1 a V6 certos, 006b extra 20/0/2). Falta: polimento (designer opus; renders 13% → 14%) e gate 4. Itens antigos desta linha, já feitos: flutter-dev usa `status`/`refused_at` do `get_request` no BUG-6 da app (`client_request_group_page.dart`, `respond_view.dart`) e a barra fixa "Enviar" escondida num pedido recusado (`client_request_page.dart`), e tira o `skip` de `test/features/client_requests/qa_006b_refused_test.dart`; reteste do QA; polimento (designer opus; renders ainda com 13% → 14%); gate 4 com o risco Q11 (o escritório percebe que houve uma escolha).
3. Antes de clientes reais: chave Turnstile (registo fechado desde 05/12), Brevo + domínio (emails da 007a), parecer jurídico, rever as listas da 006b (`PENDENTES-HENRIQUE.md`).

## Como retomar (chat novo)

1. Sessão no ambiente cloud com o segredo do Supabase para `api.supabase.com` e o Flutter. Partir do branch `ccr-bd31650b-6ydnwu` (ou do `main`, se já tiver sido integrado).
2. Lê `CLAUDE.md`, este ficheiro, `docs/PENDENTES-HENRIQUE.md`, `docs/decisions.md` e `docs/usage-log.md`. Pergunta a % de uso antes de lançar trabalho Opus.
3. **005a:** seguir o `docs/features/005-pedidos-cliente/04-plan.md` (estado de cada tarefa na tabela).
3b. **006a:** escrever `docs/features/006-pedido-publico/04-plan.md` (sem `04-plan.md` preenchido = ainda não feito), depois supabase-dev (opus) com a migração e a matriz do resumo.
4. (004b com IA continua adiada; roadmap em `docs/business/roadmap.md`.)
5. Ressalvas da 004a (`05-qa.md` e `polimento.md`): sem amostras reais nem telemóvel real; recortes dos goldens vêm de uma página fictícia; voltar a abrir o pedido verifica de novo os ficheiros por enviar; HEIC no Chrome do computador não é verificado; o designer viu os botões empilhados a 1.3 com a largura própria, mas o código já os estica (confirmar na checklist); `pdfrx_probe` do spike com 6 erros de análise (apagar o spike quando já não for preciso).
6. Pendentes do Henrique: Cloudflare Pages, Brevo + domínio, amostras anonimizadas, checklists manuais (ver `docs/PENDENTES-HENRIQUE.md`).

## Bugs e riscos em aberto


- 001: bug 14 (aviso offline só depois de um pedido falhar). O bug 16 (botões anunciados duas vezes) foi corrigido a 06/12 (`AppPressable`, confirmado no build web: um nó de botão por ação); falta o teste à mão com TalkBack/VoiceOver (checklist 8 da 001).
- 003: ver ressalvas do `05-qa.md`: teto de 2 MB por imagem por confirmar com fotos reais (D2: se alguma passar, recomprimir a q70); `url_launcher` em falta para abrir/descarregar fora da web; HEIC escolhido em "Escolher ficheiro" não é lido na app nativa; cancelar durante a troca deixa a troca feita; objeto novo órfão se o antigo sair noutro aparelho (limpeza passada 1 h); o aviso de saída só cobre uploads ativos.
- 002: email com sessão real por testar; o limite de 60 s faz falhar o email de um 2.º lote ao mesmo cliente em menos de 60 s; `_refresh` do `ClientsController` limita a 199 linhas; o motivo da retirada não é mostrado ao mediador ("Sem acesso", decisão D1).

## Decisões abertas

- SMTP/fornecedor de email (Brevo) e domínio (verificar ProDossier no INPI e .pt/.com); depois aplicar os templates de `supabase/templates/` e fechar o link mágico a mediador/admin no servidor (Send Email Hook).
- Parecer jurídico (briefing em `docs/business/research/08-juridico.md`; inclui X01, o apagamento RGPD e o anúncio aberto da 007).
- Notificações push no telemóvel: no backlog.

## O que o Henrique tem de fazer

Lista única e atualizada em **`docs/PENDENTES-HENRIQUE.md`** (Cloudflare, fornecedor de email, checklists manuais, jurista, marca).
