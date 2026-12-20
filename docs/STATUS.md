# Estado do projeto

Atualizado: 2026-12-20 (008 "Os meus seguros": correções e polimento)

## Agora

- **008 Os meus seguros: EM CURSO (16/12), construção.** Gates 1, 2 e 3 aprovados (`decisions.md`). Pasta `docs/features/008-meus-seguros/` (01 a 04, `04-contract.md`, renders). Migração `20261216120000_008_client_insurances.sql` **aplicada** (16/12 18:23 UTC) e verificada (V1 a V8; 008 28/0, 007a 35/0, 007a extra 11/0/0, 006d 9/0). V10 conforme (17/12). F1 feita e em commit (2172 testes verdes). 008b (`v0.2` do texto de apagar a conta) aplicada a 17/12. F2 feita e em commit (2181 testes verdes; 15 goldens em `test/design_review/008_meus_seguros/`). QA: PASSA COM RISCOS (`05-qa.md`; servidor sem bugs). Em commit: BUG-1 a BUG-5 corrigidos, R7 (ciclo de releituras) corrigido em `lib/app/connectivity.dart`, polimento P1-P18 aplicado (P9 fica; DP1 B). Em curso: releitura do designer (opus, `polimento.md` secção "Releitura" e `03-design.md`) e reteste do qa (sonnet, secção "Reteste (20/12)" no `05-qa.md`). A seguir: itens da releitura (incluindo a razão do botão desativado em `app_buttons.dart`), gate 4 com PR.
- **006d: FECHADA (15/12).** Gate 4 aprovado pelo Henrique; PR #15 integrado no `main` pelo lead. Migração `20261215120000_006d_close_stale_chosen.sql` aplicada (R4: fecho aos 30 dias de escolhidos sem acesso; P13) e verificada ao vivo (W1 a W5; `006d_qa.sql` 9/0, 006c1 30/0, 006c extra 14/0/1). Goldens do P18 aprovados pelo designer depois de P19 a P35. 2113 testes verdes (também com o relógio em 15/01/2027).
- **006c Pedido público: qualidade e limites: FECHADA.** Gates 1 a 4 aprovados (10 e 11/12, `decisions.md`); PR para o `main` integrado pelo lead a pedido do Henrique (11/12).
  - Servidor: migração `20261211120000_006c1_quality_limits.sql` aplicada e verificada ao vivo (V1 a V10); tarefas `public-requests-tick` (15 min) e `public-requests-retention` (03:17 UTC) a correr; retenção de 30 dias ativa **[parecer]** (configuração em `private.public_request_ops_config`).
  - App: números do escritório, Bloquear/Desbloquear pela ficha, página "Pedidos públicos" do admin (mercado, escritórios, fusível, suspender/reativar), sino novo nos três perfis, erro `global_limit`. Polimento aplicado (`polimento-006c.md`, P1-P12 e P14-P18; regra "Datas não se partem" em `AppDates`).
  - QA: PASSA COM RISCOS (`docs/features/006-pedido-publico/05-qa-006c.md`; BUG-1 a BUG-3 corrigidos). Riscos aceites: R1 (aviso D7 repetido em suspender/reativar/suspender), R2 (painel sem recusas por tipo e mensais), goldens novos do P18 não revistos pelo designer.
- Testes: `flutter test --exclude-tags design-review` 2113 verdes; `flutter analyze` só com os 6 erros antigos de `spike/004_extraction/pdfrx_probe`. Regressão ao vivo (10/12): 006c1 30/0, 006c extra 14/0/1 RISCO (R1), 006a 42, 006a extra 30/0/0 (K03 resolvido), 006b 43, 006b extra 20/0/2, 006b3 10, 006b5 12, 007a 35, 007a extra 11/0/0, 005a 38, 005a extra 12, 004a 61, 004a2 17, 003 44, 003b 11, 003c 15, 002 35, 002b 13, 001 66/0/1 RISCO, 001de 15. O `006c_qa_extra.sql` não deve correr em :00, :15, :30 nem :45 (cruza-se com a tarefa).
- No `main`: 001 a 004a, 005a, 006a, 006b, 006c, 006d, 007a.
- Uso: último registo (76.º, 15/12) 30% a 60%; ver `docs/usage-log.md`.

## Ponto de retoma (chat novo)

1. Partir do `main` (006d integrada a 15/12).
2. **Em curso: 008 Os meus seguros** (pipeline `/feature`, construção). Ver as tarefas S1, G3, F1, F2, Q1, D2 em `docs/features/008-meus-seguros/04-plan.md`; confirmar se a migração 008 já está aplicada com `select to_regclass('public.client_insurances')`. Outros candidatos para depois: painel de admin geral, avisos de documentos a atualizar, 004b com IA (precisa das amostras reais), 007b (fase B), eliminação aos 5 anos (parecer). Roadmap em `docs/business/roadmap.md`, backlog em `docs/business/backlog.md`.
3. Pequenos pendentes técnicos: 007a (conta apagada num navegador sem a data guardada vai para Entrar sem explicação); feriados de 2029 em diante até ao fim de 2027 (`006b`); R2 da 006c (recusas por tipo e mensais no painel).
4. Quando houver Brevo e domínio (`PENDENTES-HENRIQUE.md`): `NOTICE_EMAIL_*`, templates, ramo "apagar" do Magic Link (007a), emails da 006c ("oferta nova" e lembretes, D3), trocar `APP_URL`/Redirect URLs `localhost:8080`; depois checklists manuais.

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
