# Estado do projeto

Atualizado: 2026-12-21 (008 fechada: gate 4 aprovado e integrada no `main`)

## Agora

- **008 Os meus seguros: FECHADA (21/12).** Gates 1 a 4 aprovados (`decisions.md`); PR #16 integrado no `main` pelo lead. O cliente regista os seus seguros (tipo, seguradora, renovação, prémio e nota opcionais) e recebe avisos no sino a 60 e 30 dias; só ele os vê; "Novo pedido" neutro com o tipo pré-escolhido; atalho "Já tenho este seguro" (005a, 006b).
  - Servidor: migrações `20261216120000_008_client_insurances.sql` e `20261216130000_008b_deletion_text_v02.sql` aplicadas e verificadas ao vivo; tarefa `client-insurances-tick` às 08:07 UTC (primeira corrida 17/12 ok, 0 avisos); apagamento da 007a cobre os seguros; texto de apagar a conta `v0.2`.
  - App: `lib/features/insurances/`; correção transversal do ciclo de releituras em `lib/app/connectivity.dart` (R7, R8); `FieldError` partilhado; razão falada nos botões desativados.
  - QA: PASSA COM RISCOS (`docs/features/008-meus-seguros/05-qa.md`); riscos aceites R2 a R6 (R5: ver os primeiros avisos reais no piloto).
- **006d: FECHADA (15/12).** Gate 4 aprovado pelo Henrique; PR #15 integrado no `main` pelo lead. Migração `20261215120000_006d_close_stale_chosen.sql` aplicada (R4: fecho aos 30 dias de escolhidos sem acesso; P13) e verificada ao vivo (W1 a W5; `006d_qa.sql` 9/0, 006c1 30/0, 006c extra 14/0/1). Goldens do P18 aprovados pelo designer depois de P19 a P35. 2113 testes verdes (também com o relógio em 15/01/2027).
- **006c Pedido público: qualidade e limites: FECHADA.** Gates 1 a 4 aprovados (10 e 11/12, `decisions.md`); PR para o `main` integrado pelo lead a pedido do Henrique (11/12).
  - Servidor: migração `20261211120000_006c1_quality_limits.sql` aplicada e verificada ao vivo (V1 a V10); tarefas `public-requests-tick` (15 min) e `public-requests-retention` (03:17 UTC) a correr; retenção de 30 dias ativa **[parecer]** (configuração em `private.public_request_ops_config`).
  - App: números do escritório, Bloquear/Desbloquear pela ficha, página "Pedidos públicos" do admin (mercado, escritórios, fusível, suspender/reativar), sino novo nos três perfis, erro `global_limit`. Polimento aplicado (`polimento-006c.md`, P1-P12 e P14-P18; regra "Datas não se partem" em `AppDates`).
  - QA: PASSA COM RISCOS (`docs/features/006-pedido-publico/05-qa-006c.md`; BUG-1 a BUG-3 corrigidos). Riscos aceites: R1 (aviso D7 repetido em suspender/reativar/suspender), R2 (painel sem recusas por tipo e mensais), goldens novos do P18 não revistos pelo designer.
- Testes: `flutter test --exclude-tags design-review` 2245 verdes (21/12); `flutter analyze` só com os 6 erros antigos de `spike/004_extraction/pdfrx_probe`. Regressão ao vivo (10/12): 006c1 30/0, 006c extra 14/0/1 RISCO (R1), 006a 42, 006a extra 30/0/0 (K03 resolvido), 006b 43, 006b extra 20/0/2, 006b3 10, 006b5 12, 007a 35, 007a extra 11/0/0, 005a 38, 005a extra 12, 004a 61, 004a2 17, 003 44, 003b 11, 003c 15, 002 35, 002b 13, 001 66/0/1 RISCO, 001de 15. O `006c_qa_extra.sql` não deve correr em :00, :15, :30 nem :45 (cruza-se com a tarefa).
- No `main`: 001 a 004a, 005a, 006a, 006b, 006c, 006d, 007a, 008.
- Uso: último registo (87.º, 21/12) menos de 30% (janela nova a 20/12); ver `docs/usage-log.md`.

## Ponto de retoma (chat novo)

1. Partir do `main` (008 integrada a 21/12).
2. **Próximo: outra feature, decisão do Henrique** (`/feature <ideia>`). Candidatos: painel de admin geral, avisos de documentos a atualizar, 004b com IA (precisa das amostras reais), 007b (fase B), eliminação aos 5 anos (parecer), email dos avisos de renovação da 008 (quando houver Brevo). Roadmap em `docs/business/roadmap.md`, backlog em `docs/business/backlog.md`.
3. Pequenos pendentes técnicos: 008 (ver os primeiros avisos reais em `private.client_insurance_task_log` e `cron.job_run_details`, R5; goldens `*-completo-*-1.3` de outras features podem ter o colofão cortado até serem regenerados); 007a (conta apagada num navegador sem a data guardada vai para Entrar sem explicação); feriados de 2029 em diante até ao fim de 2027 (`006b`); R2 da 006c (recusas por tipo e mensais no painel).
4. Quando houver Brevo e domínio (`PENDENTES-HENRIQUE.md`): `NOTICE_EMAIL_*`, templates, ramo "apagar" do Magic Link (007a), emails da 006c ("oferta nova" e lembretes, D3), email dos avisos de renovação da 008 (D3 da 008), trocar `APP_URL`/Redirect URLs `localhost:8080`; depois checklists manuais.

## Como retomar (chat novo)

1. Sessão no ambiente cloud com o segredo do Supabase para `api.supabase.com` e o Flutter. Partir do `main`.
2. Lê `CLAUDE.md`, este ficheiro, `docs/PENDENTES-HENRIQUE.md`, `docs/decisions.md` e `docs/usage-log.md`.
3. Para correr SQL ao vivo pela API de gestão: `POST https://api.supabase.com/v1/projects/aboducqavmsmlzslrseu/database/query` com `{"query": ...}` (credencial injetada pelo proxy). Ler o SQL de um ficheiro (com `node` e `fs`): o node trata argumentos que começam por `--` como opções. O `fetch` do node só passa pelo proxy com `NODE_USE_ENV_PROXY=1 NODE_EXTRA_CA_CERTS=/root/.ccr/ca-bundle.crt`. Não há tabela de histórico de migrações: confirmar se uma está aplicada pelo que ela cria (ex. `select to_regclass('public.client_insurances')`). Funções publicam-se por `POST /v1/projects/{ref}/functions/deploy?slug=X` (multipart com `metadata` e os ficheiros de `X/` e `_shared/`).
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
