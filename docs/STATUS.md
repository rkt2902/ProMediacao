# Estado do projeto

Atualizado: 2026-11-30 (**tarefa 7 fechada**; ponto de retoma: feature 004 com `/feature`)

## Agora

- **Tarefa 7 (regra "Hierarquia e separação" na 001/002): FECHADA a 30/11.** Pacote: `docs/design/tarefa-7-hierarquia.md` (lista P1/P2, veredicto do designer "aprovado com ressalvas", QA "passa", com o bug de acessibilidade do bloco de acesso pendente já corrigido). Pedido de acesso pendente passa a `InlineNotice` com "Responder" dentro e título "Pedido de acesso aos seus dados" (Com quem partilho e topo de Os meus pedidos). Três convenções novas aprovadas no `DESIGN.md`. `SectionHeader` com `number` e `action`; `SectionTitle` apagado. Goldens da 001/002 regenerados e `meus-pedidos-acesso-pendente-*` novo na 003. `flutter analyze` limpo, 659 testes a passar.
- Branch `claude/kind-albattani-8w87lc` (tudo em commit e push); **por abrir PR para o `main`** (o merge é do Henrique).
- **001, 002 e 003** no `main` (003 pelo PR #6).
- Uso: último registo 71% (16.º); ver `docs/usage-log.md`.

## Como retomar (chat novo)

1. Lê `CLAUDE.md`, este ficheiro, `docs/PENDENTES-HENRIQUE.md`, `docs/decisions.md`, `docs/usage-log.md` e `docs/business/roadmap.md`. Se o Flutter faltar: `bash docs/cloud/setup-flutter.sh`. Pergunta ao Henrique a % de uso antes de lançar trabalho Opus.
2. Lembra o Henrique do PR da tarefa 7 (branch `claude/kind-albattani-8w87lc`).
3. **Próxima feature (004):** "Revisão do mediador, extração com IA e ficha (PDF e Excel)" (`docs/business/roadmap.md`). Correr `/feature` com bizdev e pm (sonnet); design primeiro com renders (designer opus), seguindo as regras de "Hierarquia e separação" do `DESIGN.md`.
4. **Publicar a app no Cloudflare Pages** (adiado até o Henrique criar a conta). Token: My Profile > API Tokens > Custom Token com só Account > Cloudflare Pages > Edit, pedido por `request_credential` para `api.cloudflare.com`. Projeto `promediacao` criado pelo lead (upload direto). Chave publishable: API de gestão, `GET /v1/projects/aboducqavmsmlzslrseu/api-keys`. Depois: `flutter build web` com `SUPABASE_URL`, `SUPABASE_ANON_KEY` (publishable) e `AUTH_REDIRECT_URL`; trocar `ALLOWED_ORIGINS`, `AUTH_REDIRECT_URL` e `APP_URL` (segredos das funções), `site_url` e Redirect URLs do Auth pelo endereço `*.pages.dev`.
5. **Fornecedor de email (Brevo) + domínio:** sem ele o email do pedido não sai. Segredos `NOTICE_EMAIL_API_KEY`, `NOTICE_EMAIL_FROM`, `NOTICE_EMAIL_API_URL`; detalhe em `supabase/functions/README.md`.
6. Com a app online: checklists manuais do Henrique (001, 002 e 003 em `docs/features/*/05-qa.md`; a da 003 inclui iPhone/HEIC, 5 fotos reais e o tamanho após compressão, Abrir/Descarregar no navegador, arrastar ficheiros, câmara) e smoke test ao vivo de `sign-file-url` e de "Substituir" com 5 ficheiros.

## Bugs e riscos em aberto

- 001: bug 14 (aviso offline só depois de um pedido falhar). O bug 16 (botões anunciados duas vezes, `app_pressable.dart:72`) não foi replicado nos widgets novos, mas continua no da 001.
- 003: ver ressalvas do `05-qa.md`: teto de 2 MB por imagem por confirmar com fotos reais (D2: se alguma passar, recomprimir a q70); `url_launcher` em falta para abrir/descarregar fora da web; HEIC escolhido em "Escolher ficheiro" não é lido na app nativa; cancelar durante a troca deixa a troca feita; objeto novo órfão se o antigo sair noutro aparelho (limpeza passada 1 h); o aviso de saída só cobre uploads ativos.
- 002: email com sessão real por testar; o limite de 60 s faz falhar o email de um 2.º lote ao mesmo cliente em menos de 60 s; `_refresh` do `ClientsController` limita a 199 linhas; o motivo da retirada não é mostrado ao mediador ("Sem acesso", decisão D1).

## Decisões abertas

- SMTP/fornecedor de email (Brevo) e domínio (verificar ProDossier no INPI e .pt/.com); depois aplicar os templates de `supabase/templates/` e fechar o link mágico a mediador/admin no servidor (Send Email Hook).
- Parecer jurídico (briefing em `docs/business/research/08-juridico.md`; inclui X01, o apagamento RGPD e o anúncio aberto da 007).
- Notificações push no telemóvel: no backlog.

## O que o Henrique tem de fazer

Lista única e atualizada em **`docs/PENDENTES-HENRIQUE.md`** (PR da tarefa 7, Cloudflare, fornecedor de email, checklists manuais, jurista, marca).
