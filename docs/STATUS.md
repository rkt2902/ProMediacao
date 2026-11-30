# Estado do projeto

Atualizado: 2026-11-30 (**feature 003 fechada**; ponto de retoma: tarefa 7 e PR da 003)

## Agora

- **003 O cliente responde ao pedido: FECHADA (marco de 30/11), à espera de PR e dos testes manuais do Henrique.** Gates 1 a 3 aprovados (29 e 30/11). Pacote: `docs/features/003-responde-pedido/` (01 a 05 + renders + goldens). Branch `claude/eloquent-cannon-g46uwz` (tudo em commit e push; **por abrir PR para o `main`**, o merge é do Henrique).
  - Supabase ao vivo: migrações `003`, `003b` (sem leitura direta de storage pelo mediador), `003c` (substituição atómica e bug 5) aplicadas; função `sign-file-url` publicada (URL de 60 s, 401 sem sessão). Matrizes: 003 44/0, 003b 11/0, 003c 15/0; regressão 001 66/0/1 RISCO, 001de 15, 002 35, 002b 13.
  - App: cliente (Os meus pedidos com progresso, Responder com compressão e upload, substituir, apagar, sugestão do arquivo, condições particulares, aviso de saída), mediador (respostas por item, Abrir/Descarregar, sino, "Documentos enviados"). `flutter analyze` limpo, 647 testes a passar.
  - QA: PASSA COM RESSALVAS (`05-qa.md`, bugs 1 a 5 corrigidos; falta só o que depende de dispositivo real). Design: aprovado com ressalvas (`03-design.md`, polimento em 2 ciclos). Regra "Hierarquia e separação" no `DESIGN.md`, com `AppStroke.seccao` e `cartolina`.
- **002** e **001** no `main`.
- Uso: último registo 74% (12.º) e janela reiniciada; ver `docs/usage-log.md`.

## Como retomar (chat novo)

1. Lê `CLAUDE.md`, este ficheiro, `docs/PENDENTES-HENRIQUE.md`, `docs/decisions.md`, `docs/usage-log.md` e `docs/business/roadmap.md`. Se o Flutter faltar: `bash docs/cloud/setup-flutter.sh`. Pergunta ao Henrique a % de uso antes de lançar trabalho Opus.
2. Lembra o Henrique de abrir o PR da 003 (branch `claude/eloquent-cannon-g46uwz`) e de fazer o merge.
3. **Tarefa 7, antes da 004:** adoção da regra "Hierarquia e separação" (`docs/design/DESIGN.md`) na 001/002. `designer` (opus) lista as mudanças por ecrã a partir de `docs/features/003-responde-pedido/renders/antes-depois/` e dos goldens de `test/design_review/{001_fundacao,002_novo_pedido}/`; flutter-dev (sonnet) aplica em `lib/features/{auth,consent,admin,...}`; designer confirma os goldens (máx. 2 ciclos); qa só nos ecrãs mexidos. Decisão do Henrique (29/11, opção B).
4. **Publicar a app no Cloudflare Pages** (adiado até o Henrique criar a conta). Token: My Profile > API Tokens > Custom Token com só Account > Cloudflare Pages > Edit, pedido por `request_credential` para `api.cloudflare.com`. Projeto `promediacao` criado pelo lead (upload direto). Chave publishable: API de gestão, `GET /v1/projects/aboducqavmsmlzslrseu/api-keys`. Depois: `flutter build web` com `SUPABASE_URL`, `SUPABASE_ANON_KEY` (publishable) e `AUTH_REDIRECT_URL`; trocar `ALLOWED_ORIGINS`, `AUTH_REDIRECT_URL` e `APP_URL` (segredos das funções), `site_url` e Redirect URLs do Auth pelo endereço `*.pages.dev`.
5. **Fornecedor de email (Brevo) + domínio:** sem ele o email do pedido não sai. Segredos `NOTICE_EMAIL_API_KEY`, `NOTICE_EMAIL_FROM`, `NOTICE_EMAIL_API_URL`; detalhe em `supabase/functions/README.md`.
6. Com a app online: checklists manuais do Henrique (001, 002 e 003 em `docs/features/*/05-qa.md`; a da 003 inclui iPhone/HEIC, 5 fotos reais e o tamanho após compressão, Abrir/Descarregar no navegador, arrastar ficheiros, câmara) e smoke test ao vivo de `sign-file-url` e de "Substituir" com 5 ficheiros.
7. **Próxima feature (004):** "Revisão do mediador, extração com IA e ficha (PDF e Excel)" (`docs/business/roadmap.md`). Correr `/feature` com bizdev e pm; design primeiro com renders.

## Bugs e riscos em aberto

- 001: bug 14 (aviso offline só depois de um pedido falhar). O bug 16 (botões anunciados duas vezes, `app_pressable.dart:72`) não foi replicado nos widgets novos, mas continua no da 001.
- 003: ver ressalvas do `05-qa.md`: teto de 2 MB por imagem por confirmar com fotos reais (D2: se alguma passar, recomprimir a q70); `url_launcher` em falta para abrir/descarregar fora da web; HEIC escolhido em "Escolher ficheiro" não é lido na app nativa; cancelar durante a troca deixa a troca feita; objeto novo órfão se o antigo sair noutro aparelho (limpeza passada 1 h); o aviso de saída só cobre uploads ativos.
- 002: email com sessão real por testar; o limite de 60 s faz falhar o email de um 2.º lote ao mesmo cliente em menos de 60 s; `_refresh` do `ClientsController` limita a 199 linhas; o motivo da retirada não é mostrado ao mediador ("Sem acesso", decisão D1).

## Decisões abertas

- SMTP/fornecedor de email (Brevo) e domínio (verificar ProDossier no INPI e .pt/.com); depois aplicar os templates de `supabase/templates/` e fechar o link mágico a mediador/admin no servidor (Send Email Hook).
- Parecer jurídico (briefing em `docs/business/research/08-juridico.md`; inclui X01, o apagamento RGPD e o anúncio aberto da 007).
- Notificações push no telemóvel: no backlog.

## O que o Henrique tem de fazer

Lista única e atualizada em **`docs/PENDENTES-HENRIQUE.md`** (merge do PR #5, Cloudflare, fornecedor de email, checklists manuais, jurista, marca).
