# Estado do projeto

Atualizado: 2026-12-05 (005a no PR #10 à espera do merge; 006a: tarefas 1 a 5 feitas; polimento ciclo 1 em correção; **gate 3 da 006a2 e P2.1 à espera do Henrique**)

## Agora

- **005a (cliente pede a escritórios com acesso)** em `docs/features/005-pedidos-cliente/`: gates 1 e 2 aprovados (03/12); plano em `04-plan.md`; tarefa 1 (migração `20261203120000_005a_client_requests.sql` + matriz, supabase-dev opus) em curso. A seguir: gate 3 (aplicar e verificar ao vivo), tarefas 2 a 6.
- **006 Pedido público com ofertas** (`docs/features/006-pedido-publico/`): substitui a 005b/005c e junta o essencial das antigas 006/007 (roadmap revisto a 03/12, `docs/business/roadmap.md`). Gate 1 (03/12) e gate 2 da 006a (03/12) aprovados; porta falsa em `porta-falsa.md`. A seguir: `04-plan.md` da 006a pelo lead e supabase-dev (opus), depois de fechar a 005a. Branch da sessão: `ccr-bd31650b-6ydnwu` (a partir do `main`).
- **004a no `main`** (PR #9). Pacote: `docs/features/004-revisao-ficha/` (01 a 05, `spike-extracao.md`, `polimento.md`, `renders/`). Migrações `20261201120000_004a_review_sheet.sql` e `20261201140000_004a2_reading_fixes.sql` aplicadas e verificadas ao vivo.
- Feito: motor de leitura sem IA (regras + plataforma no navegador, pdf.js e tesseract.js locais, 0 pedidos a terceiros), revisão do mediador por item, ficha com origens/candidatos/conflitos, coberturas, regras de leitura por escritório, revisão final, exportação PDF/Excel, etapas, telefone do mediador, verificação no envio do cliente (bloqueia só defeitos certos, avisa nas dúvidas, confirmação antes de enviar, .docx convertido), coberturas pretendidas com opções e ideias, regra "Feedback e estados" aplicada também à 001 a 003.
- Testes: `flutter test --exclude-tags design-review` 1190 verdes; `flutter analyze` só com os 6 erros antigos de `spike/004_extraction/pdfrx_probe`. Goldens da 001 a 004a regenerados (`test/design_review/`).
- Uso: último registo (36.º, 02/12) janela nova; ver `docs/usage-log.md`.

## Ponto de retoma (05/12)

1. **Gate 3 curto da 006a2, à espera do Henrique:** migração `supabase/migrations/20261205120000_006a2_qa_fixes.sql` (R1/R3 P3 fixado na publicação, R4 registo pendente, R6 IPv6 /64; resumo no cabeçalho, nada destrutivo para dados, remove `register_client_account`). Com o OK: aplicar, **publicar logo a seguir** `register-client`, correr as queries do handoff (no fim do cabeçalho/`05-qa.md`) e `006a_isolation_matrix.sql` (42/0) e `006a_qa_extra.sql` (29 PASS, 0 FAIL, 1 RISCO K03), registar em `docs/decisions.md`.
2. **Polimento 006a, ciclo 1:** flutter-dev (sonnet) a aplicar P1/P2/P3 de `docs/features/006-pedido-publico/polimento.md` **exceto P2.1** (ordem dos botões Publicar/Alterar respostas, decisão do Henrique: rec. "Alterar respostas" primeiro em todos os tamanhos). Depois: designer põe `_sheetBroken = false` e regenera só os goldens afetados (ciclo 2).
3. **006a, gate 4** depois de 1 e 2.
4. **005a, gate 4:** PR #10 à espera do merge do Henrique. Antes do merge, confirmar testes verdes no último commit (o branch leva a 006a por cima).

## Como retomar (chat novo)

1. Sessão no ambiente cloud com o segredo do Supabase para `api.supabase.com` e o Flutter. Partir do branch `ccr-bd31650b-6ydnwu` (ou do `main`, se já tiver sido integrado).
2. Lê `CLAUDE.md`, este ficheiro, `docs/PENDENTES-HENRIQUE.md`, `docs/decisions.md` e `docs/usage-log.md`. Pergunta a % de uso antes de lançar trabalho Opus.
3. **005a:** seguir o `docs/features/005-pedidos-cliente/04-plan.md` (estado de cada tarefa na tabela).
3b. **006a:** escrever `docs/features/006-pedido-publico/04-plan.md` (sem `04-plan.md` preenchido = ainda não feito), depois supabase-dev (opus) com a migração e a matriz do resumo.
4. (004b com IA continua adiada; roadmap em `docs/business/roadmap.md`.)
5. Ressalvas da 004a (`05-qa.md` e `polimento.md`): sem amostras reais nem telemóvel real; recortes dos goldens vêm de uma página fictícia; voltar a abrir o pedido verifica de novo os ficheiros por enviar; HEIC no Chrome do computador não é verificado; o designer viu os botões empilhados a 1.3 com a largura própria, mas o código já os estica (confirmar na checklist); `pdfrx_probe` do spike com 6 erros de análise (apagar o spike quando já não for preciso).
6. Pendentes do Henrique: Cloudflare Pages, Brevo + domínio, amostras anonimizadas, checklists manuais (ver `docs/PENDENTES-HENRIQUE.md`).

## Bugs e riscos em aberto

- 003: `respond_copy.dart` ainda sem espaço não separável entre número e palavra (`confirmSummary`, `confirmSummaryShort`, `reasonMissing`, `andMore`); depois regenerar `responder-confirmar-*` da 003 (sobra do polimento da 005a, baixa).

- 001: bug 14 (aviso offline só depois de um pedido falhar). O bug 16 (botões anunciados duas vezes, `app_pressable.dart:72`) não foi replicado nos widgets novos, mas continua no da 001.
- 003: ver ressalvas do `05-qa.md`: teto de 2 MB por imagem por confirmar com fotos reais (D2: se alguma passar, recomprimir a q70); `url_launcher` em falta para abrir/descarregar fora da web; HEIC escolhido em "Escolher ficheiro" não é lido na app nativa; cancelar durante a troca deixa a troca feita; objeto novo órfão se o antigo sair noutro aparelho (limpeza passada 1 h); o aviso de saída só cobre uploads ativos.
- 002: email com sessão real por testar; o limite de 60 s faz falhar o email de um 2.º lote ao mesmo cliente em menos de 60 s; `_refresh` do `ClientsController` limita a 199 linhas; o motivo da retirada não é mostrado ao mediador ("Sem acesso", decisão D1).

## Decisões abertas

- SMTP/fornecedor de email (Brevo) e domínio (verificar ProDossier no INPI e .pt/.com); depois aplicar os templates de `supabase/templates/` e fechar o link mágico a mediador/admin no servidor (Send Email Hook).
- Parecer jurídico (briefing em `docs/business/research/08-juridico.md`; inclui X01, o apagamento RGPD e o anúncio aberto da 007).
- Notificações push no telemóvel: no backlog.

## O que o Henrique tem de fazer

Lista única e atualizada em **`docs/PENDENTES-HENRIQUE.md`** (Cloudflare, fornecedor de email, checklists manuais, jurista, marca).
