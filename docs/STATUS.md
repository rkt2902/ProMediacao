# Estado do projeto

Atualizado: 2026-12-01 (**004a: gates 1, 2 e 3 aprovados; migração por aplicar**; ponto de retoma abaixo)

## Agora

- **Feature 004 partida em 004a e 004b** (gate 1, 30/11). **004a** = revisão do mediador + ficha com **leitura automática sem IA** (texto de PDFs, regras por documento, validações, OCR local do CC, carta e DUA em foto; perfis de seguradora ensinados pelo mediador) + confirmação final humana + exportação PDF/Excel + **verificação no envio do cliente** (upload primeiro, depois verificação; bloqueia defeitos certos, avisa nas dúvidas; confirmação antes de enviar com a lista dos documentos com flag; .docx convertido). **004b** (IA) adiada, prioridades em `docs/decisions.md`.
- Pacote: `docs/features/004-revisao-ficha/` (01 a 04, `spike-extracao.md`, `renders/` com 176 PNG). Gate 2 aprovado com: desktop com a esquerda em scroll e o painel da direita fixo.
- **Feito:** tarefa 0 (spike: CC 90%, carta e DUA passam, "falta um lado" só avisa) e tarefa 1 (migração `supabase/migrations/20261201120000_004a_review_sheet.sql` + `supabase/tests/004a_isolation_matrix.sql`, validada localmente 61/0). **Gate 3 aprovado a 01/12, mas a migração NÃO está aplicada.**
- **Todo o trabalho da 004a está no branch `ccr-5571d44a-bungwk`** (não no `main`).
- Uso: último registo menos de 20% (21.º); ver `docs/usage-log.md`.

## Como retomar (chat novo)

1. **Sessão nova no ambiente cloud "Default" antigo** (o que tem o segredo "Supabase access token (ProMediacao, novo)" para `api.supabase.com`, a ligação MCP e o script do Flutter). Trabalhar no branch `ccr-5571d44a-bungwk`: `git fetch origin ccr-5571d44a-bungwk && git checkout ccr-5571d44a-bungwk` (ou um branch novo a partir dele).
2. Lê `CLAUDE.md`, este ficheiro, `docs/PENDENTES-HENRIQUE.md`, `docs/decisions.md` e `docs/usage-log.md`. Pergunta a % de uso antes de lançar trabalho Opus.
3. **Aplicar a migração 004a (gate 3 já aprovado):** confirmar ao vivo que a 003c está aplicada e que nada da 004a existe (`to_regclass('public.form_fields')` nulo); aplicar o ficheiro pela API de gestão (`POST /v1/projects/aboducqavmsmlzslrseu/database/query`); correr ao vivo `supabase/tests/004a_isolation_matrix.sql` (esperado 61 PASS / 0 FAIL) e as regressões 001, 001de, 002, 002b, 003, 003b e 003c; verificar `relrowsecurity` nas 11 tabelas novas, as políticas (`request_files` e `request_item_reviews` com 2, `upload_check_counts` com 0, as restantes com 1) e 1 overload por RPC; registar em `docs/decisions.md`.
4. **Tarefa 9** (designer opus): regra "Feedback e estados" no `DESIGN.md`, renders do upload → verificação → visto/aviso/bloqueio e da confirmação antes de enviar; mostrar ao Henrique.
5. Seguir o `04-plan.md`: 2a (sonnet) e 2b (opus) do motor; 3 (dados, opus); 4, 5 e 6; 7 qa; 8 polimento. Contrato de dados no cabeçalho da migração.
6. Pendentes de sempre: Cloudflare Pages, Brevo + domínio, amostras anonimizadas, checklists manuais (ver `docs/PENDENTES-HENRIQUE.md`).

## Bugs e riscos em aberto

- 001: bug 14 (aviso offline só depois de um pedido falhar). O bug 16 (botões anunciados duas vezes, `app_pressable.dart:72`) não foi replicado nos widgets novos, mas continua no da 001.
- 003: ver ressalvas do `05-qa.md`: teto de 2 MB por imagem por confirmar com fotos reais (D2: se alguma passar, recomprimir a q70); `url_launcher` em falta para abrir/descarregar fora da web; HEIC escolhido em "Escolher ficheiro" não é lido na app nativa; cancelar durante a troca deixa a troca feita; objeto novo órfão se o antigo sair noutro aparelho (limpeza passada 1 h); o aviso de saída só cobre uploads ativos.
- 002: email com sessão real por testar; o limite de 60 s faz falhar o email de um 2.º lote ao mesmo cliente em menos de 60 s; `_refresh` do `ClientsController` limita a 199 linhas; o motivo da retirada não é mostrado ao mediador ("Sem acesso", decisão D1).

## Decisões abertas

- SMTP/fornecedor de email (Brevo) e domínio (verificar ProDossier no INPI e .pt/.com); depois aplicar os templates de `supabase/templates/` e fechar o link mágico a mediador/admin no servidor (Send Email Hook).
- Parecer jurídico (briefing em `docs/business/research/08-juridico.md`; inclui X01, o apagamento RGPD e o anúncio aberto da 007).
- Notificações push no telemóvel: no backlog.

## O que o Henrique tem de fazer

Lista única e atualizada em **`docs/PENDENTES-HENRIQUE.md`** (Cloudflare, fornecedor de email, checklists manuais, jurista, marca).
