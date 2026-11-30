# Estado do projeto

Atualizado: 2026-11-30 (**feature 004a em curso**: gates 1 e 2 aprovados; ponto de retoma abaixo)

## Agora

- **Feature 004 partida em 004a e 004b** (gate 1, 30/11). **004a** = revisão do mediador + ficha com **leitura automática sem IA** (texto de PDFs, regras por documento, validações, OCR local do CC e, se o spike passar, carta e DUA em foto; perfis de seguradora ensinados pelo mediador nas condições particulares) + confirmação final humana + exportação PDF/Excel + **verificação no envio do cliente** (bloqueia defeitos certos, avisa nas dúvidas; .docx convertido). **004b** (IA) adiada, prioridades em `docs/decisions.md`.
- Pacote: `docs/features/004-revisao-ficha/` (01-business, 02-spec, 03-design, 04-plan, renders/ com 176 PNG). **Gate 2 aprovado** com o pedido: no desktop, esquerda em scroll e painel da direita fixo.
- Em curso (agentes): **tarefa 0** spike (flutter-dev sonnet, `spike/004_extraction/` e `spike-extracao.md`) e **tarefa 1** migração (supabase-dev opus, `supabase/migrations/20261201120000_004a_review_sheet.sql` + `supabase/tests/004a_isolation_matrix.sql`).
- 001, 002, 003 e tarefa 7 no `main`. Branch de trabalho: `ccr-5571d44a-bungwk`.
- Uso: último registo 66% (19.º); ver `docs/usage-log.md`.

## Como retomar (chat novo)

1. Lê `CLAUDE.md`, este ficheiro, `docs/PENDENTES-HENRIQUE.md`, `docs/decisions.md` e `docs/usage-log.md`. Se o Flutter faltar: `bash docs/cloud/setup-flutter.sh`. Pergunta a % de uso antes de lançar trabalho Opus.
2. Confirma se existem `spike-extracao.md` (veredictos) e a migração 004a. Se faltarem ou estiverem a meio, relança a tarefa correspondente do `04-plan.md`.
3. **Gate 3:** resumo da migração ao Henrique, aplicar pela API de gestão, correr a matriz 004a e as regressões ao vivo, registar em `docs/decisions.md`.
4. Seguir o `04-plan.md`: 2a e 2b (motor) depois do spike; 3 (dados, opus); 4, 5 e 6; 7 qa; 8 polimento.
5. Pendentes de sempre: Cloudflare Pages, Brevo + domínio, checklists manuais (ver `docs/PENDENTES-HENRIQUE.md`).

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
