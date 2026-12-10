# Estado do projeto

Atualizado: 2026-12-10 (006c: gates 1 a 3 aprovados; servidor e app feitos; QA em curso)

## Agora

- **006c Pedido público: qualidade e limites.** Gates 1, 2 e **3 aprovados a 10/12** (`decisions.md`). **006c1 aplicada e verificada ao vivo** (`20261211120000_006c1_quality_limits.sql`; 20 matrizes verdes; falta só ver a V10, a 1.ª corrida da tarefa: `select * from private.public_request_task_log order by ran_at desc limit 5`). Contrato das RPCs em `docs/features/006-pedido-publico/04-plan-006c.md`. **App da 006c2 feita** (4365c42; 2105 testes verdes; 20 goldens em `test/design_review/006c/`); V10 certa (tarefa a correr de 15 em 15 min, ok). **QA da 006c: PASSA COM RISCOS** (`05-qa-006c.md`; `006c_qa_extra.sql` 14/0/1 ao vivo; 6ea190c). Lead: BUG-2 A, R1 e R2 aceites por agora, R4 ao gate 4. BUG-1 a BUG-3 corrigidos (104dce8; 2110 testes). Polimento feito (`polimento-006c.md`, 495fb11; `DESIGN.md` com a D9). **Em curso:** P1-P12 e P14-P18 do polimento (flutter-dev sonnet, retomado). P13 (frase do sino do fusível, servidor) fica como pendente técnico pequeno. Lead: polimento D1 A (sem aviso quando a oferta volta), D2 A (regra "Datas não se partem" em `AppDates`). A seguir: commit, gate 4 (R4) e PR.
- **006b Ofertas do pedido público** e **007a Apagar a conta (cliente)**: código, migrações e funções prontos; **gate 4 aprovado a 10/12 e PR #12 integrado no `main`**: as duas features estão fechadas.
  - 006b: QA PASSA COM RISCOS (reteste 07/12, `docs/features/006-pedido-publico/05-qa-006b.md`); polimento feito (`polimento-006b.md`, 117 goldens em `test/design_review/006b/`); migrações `006b`, `006b2`, `006b3` e `006b4` aplicadas e verificadas ao vivo.
  - 007a: QA PASSA COM RISCOS (reteste 09/12, `docs/features/007-apagar-conta/05-qa.md`; BUG-1 a BUG-6 corrigidos); polimento feito (`polimento.md`, 90 goldens em `test/design_review/007a/`); migrações `007a`, `007a2` e `007a3` aplicadas e verificadas ao vivo; funções `account-deletion` v1 e `create-client` v6 publicadas; tarefa agendada de 5 em 5 min ativa (pg_cron + pg_net, segredos no Vault).
- Testes: `flutter test --exclude-tags design-review` 2010 verdes; `flutter analyze` só com os 6 erros antigos de `spike/004_extraction/pdfrx_probe`. Regressão ao vivo (09/12): 001 66/0/1 RISCO, 001de 15, 002 35, 002b 13, 003 44, 003b 11, 003c 15, 004a 61, 004a2 17, 005a 38, 005a extra 12, 006a 42, 006a extra 29/0/1, 006b 43, 006b extra 20/0/2, 006b3 10, 007a 35, 007a extra 11/0/0.
- Já no `main` antes deste marco: 001 a 004a, 005a, 006a.
- Uso: último registo (66.º, 09/12) janela nova; ver `docs/usage-log.md`.

## Ponto de retoma (chat novo, depois do merge)

1. Partir do `main` (PR #12 e PR #13, com o A3 e o A1, integrados a 10/12).
2. **Próxima feature: decisão do Henrique** (`/feature <ideia>` ou `/ideias`). Roadmap em `docs/business/roadmap.md`. Candidatos já conhecidos:
   - 006c (pedido público, ronda seguinte): K03 aceite até lá (`06a_qa_extra`), mais fugas do filtro de contactos (número por extenso, "gmail" sem "@") se a moderação por denúncia não chegar.
   - 007b (apagar contas de mediador e admin, D4 da 007): só se o Henrique quiser.
   - Eliminação automática ao fim dos 5 anos (007a, D2): depende do parecer jurídico.
3. Pequenos pendentes técnicos (sem pipeline). **Em curso a 10/12:** A3: migração `006b5` escrita e provada em ROLLBACK (`supabase/migrations/20261210120000_006b5_request_client_email.sql`; teste `006b5_client_email.sql` 12/0; regressão igual) **APLICADA a 10/12** (V1 a V5 certos); parte da app FEITA (1e27167: `RequestDetail.clientEmail`, email por baixo do nome em `request_head.dart` só quando vem). A1 na lista da 006a FEITO a 10/12 (goldens `mediador-lista-*` regenerados; 2014 testes). Restam:
   - 007a: conta apagada num navegador sem a data guardada vai para Entrar sem explicação (risco baixo, `05-qa.md`).
   - Feriados de 2029 em diante até ao fim de 2027 (`006b`).
4. Quando houver Brevo e domínio (`PENDENTES-HENRIQUE.md`): `NOTICE_EMAIL_*`, templates, ramo "apagar" do Magic Link (007a), trocar `APP_URL`/Redirect URLs `localhost:8080`; depois checklists manuais.

## Como retomar (chat novo)

1. Sessão no ambiente cloud com o segredo do Supabase para `api.supabase.com` e o Flutter. Partir do `main`.
2. Lê `CLAUDE.md`, este ficheiro, `docs/PENDENTES-HENRIQUE.md`, `docs/decisions.md` e `docs/usage-log.md`.
3. Para correr SQL ao vivo pela API de gestão: `POST https://api.supabase.com/v1/projects/aboducqavmsmlzslrseu/database/query` com `{"query": ...}` (credencial injetada pelo proxy). Ler o SQL de um ficheiro (com `node` e `fs`): o node trata argumentos que começam por `--` como opções. Funções publicam-se por `POST /v1/projects/{ref}/functions/deploy?slug=X` (multipart com `metadata` e os ficheiros de `X/` e `_shared/`).
4. Em commits do lead, `git add` só com caminhos explícitos (há worktrees de agentes em `.claude/worktrees/`, ignoradas).
5. (004b com IA continua adiada.) Ressalvas antigas da 004a: ver `docs/features/004-revisao-ficha/05-qa.md` e `polimento.md`.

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
