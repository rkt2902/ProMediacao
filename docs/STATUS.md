# Estado do projeto

Atualizado: 2026-12-02 (**004a: QA PASSA COM RESSALVAS; polimento em 2 ciclos feito e aprovado; falta o último ciclo pequeno de polimento e a correção da auditoria de feedback**; ponto de retoma abaixo)

## Agora

- **Feature 004 partida em 004a e 004b** (gate 1, 30/11). **004a** = revisão do mediador + ficha com **leitura automática sem IA** (texto de PDFs, regras por documento, validações, OCR local do CC, carta e DUA em foto; perfis de seguradora ensinados pelo mediador) + confirmação final humana + exportação PDF/Excel + **verificação no envio do cliente** (upload primeiro, depois verificação; bloqueia defeitos certos, avisa nas dúvidas; confirmação antes de enviar com a lista dos documentos com flag; .docx convertido). **004b** (IA) adiada, prioridades em `docs/decisions.md`.
- Pacote: `docs/features/004-revisao-ficha/` (01 a 04, `spike-extracao.md`, `renders/` com 176 PNG). Gate 2 aprovado com: desktop com a esquerda em scroll e o painel da direita fixo.
- **Feito:** tarefa 0 (spike: CC 90%, carta e DUA passam, "falta um lado" só avisa) e tarefa 1 (migração `supabase/migrations/20261201120000_004a_review_sheet.sql` + `supabase/tests/004a_isolation_matrix.sql`, validada localmente 61/0). **Gate 3 aprovado a 01/12; migração aplicada e verificada ao vivo a 01/12** (matriz 004a 61/0, regressões 001 a 003c sem falhas).
- **Todo o trabalho da 004a está no branch `ccr-bb0cf544-23uqpe`** (continua o `ccr-5571d44a-bungwk`, que ficou no commit `aa0ee3d`; não está no `main`).
- Uso: último registo 80% ou mais (35.º, 02/12); ver `docs/usage-log.md`.

## Como retomar (chat novo)

1. **Sessão nova no ambiente cloud "Default" antigo** (o que tem o segredo "Supabase access token (ProMediacao, novo)" para `api.supabase.com`, a ligação MCP e o script do Flutter). Trabalhar a partir do branch `ccr-bb0cf544-23uqpe`: `git fetch origin ccr-bb0cf544-23uqpe && git checkout -B <branch da sessão> FETCH_HEAD`.
2. Lê `CLAUDE.md`, este ficheiro, `docs/PENDENTES-HENRIQUE.md`, `docs/decisions.md` e `docs/usage-log.md`. Pergunta a % de uso antes de lançar trabalho Opus.
3. Migrações 004a e 004a2 já aplicadas e verificadas ao vivo (ver `docs/decisions.md`).
4. Feitas a 01/12: tarefa 9 (regra de feedback, D11 a D14 em A), 9b (coberturas pretendidas, D15 e D16 em A), 2a (regras, 181 testes), 2b (plataforma, 892 testes no total), migração `004a2` aplicada ao vivo. Decisões em `docs/decisions.md`.
5. Tarefa 3 feita a 01/12 (1018 testes; API para os ecrãs em `docs/decisions.md`, última linha da tarefa 3). 2c e 5 feitas a 02/12 (motor com `unassigned`; exportação PDF/Excel com coluna Revisão). Tarefa 4 feita a 02/12 (1124 testes). Ajustes da 4 feitos (D5 lista, telefone do mediador em `SheetFrame`, `showActionSheet` em `lib/core`; 1136 testes). Tarefa 6 feita a 02/12 (1160 testes). Ajustes da 6 feitos (texto sem género, `url_launcher` com `tel:`/`mailto:`, lado do CC; 1161 testes). Tarefa 7 (QA) feita a 02/12: **PASSA COM RESSALVAS** depois de corrigidos os bugs 1 e 2 (`05-qa.md`). Tarefa 8 ciclo 1: lista de 24 itens em `polimento.md` (designer). Correções do ciclo 1 feitas (1180 testes); ciclo 2 do designer feito (39 goldens regenerados, 3 novos de Clientes; diferenças aprovadas pelo Henrique). **Próximo (janela nova, parado a 02/12 com ≥80%):** (a) **último ciclo do polimento** (flutter-dev sonnet) com os itens por fazer de `docs/features/004-revisao-ficha/polimento.md`: P1.7 (escala aplicada duas vezes nas ações inline a 1.3, `lib/core/widgets/app_buttons.dart`), P2.12, P2.13, P3.8 a P3.11, mais P1.4 (foco na primeira cobertura por confirmar) e P2.10 (`sizeBytes` em `WithdrawnFile`, `lib/features/requests/application`); depois o designer regenera só os goldens a 1.3 (retomar, sonnet chega se for só regenerar e ler); (b) correção da auditoria de feedback da 001 a 003 (`docs/design/feedback-auditoria.md`, flutter-dev sonnet: F1 e F2 primeiro, depois V1 a V3); (c) fecho da 004a: checklist manual no `05-qa.md`, `PENDENTES-HENRIQUE.md`, merge para o `main` com PR se o Henrique pedir. e o Henrique vê só `ficha-coberturas-completo-*` e o grupo "A sua conta e o escritório" em Clientes. O QA deve cobrir: matriz 004a e 004a2 ao vivo (o lead corre os scripts), critérios da spec, leitura com os fixtures, 0 pedidos a terceiros, verificação do cliente no telemóvel, PDF/Excel exportados, regressão 001 a 003, e a comparação visual com os renders nos 3 tamanhos e escala 1.3 com fontes reais (o Henrique dispensou ver capturas se estiver igual aos renders), depois 8 (polimento, designer opus) e a correção da auditoria de feedback. Para a tarefa de correção da auditoria: acrescentar a entrada "O meu telefone" também na `MediatorFrame` (`lib/features/notifications/presentation/mediator_frame.dart`, ecrãs Clientes e ficha do cliente). Instrução do Henrique (02/12): continuar pelos pontos que não precisam de decisão dele sempre que houver créditos. **Próximo, por ordem:** (a) **2c** (flutter-dev sonnet, curta): `unassigned` no `ReadingResult` da 2a; (b) **4** (ecrãs do mediador, sonnet; cria o `StatusToast` em `lib/core`) e **5** (exportação, sonnet) em paralelo; (c) **6** (ecrãs do cliente, sonnet: liga `verifier: services.uploadVerifier` em `client_request_page.dart` e implementa o `CoverageWishField` da secção 9 do `03-design.md`); (d) **7** qa (opus); (e) **8** polimento (designer opus); (f) correção a partir de `docs/design/feedback-auditoria.md`. Deploy: `flutter build web --no-web-resources-cdn`. As rotas novas mostram um ecrã vazio até a 4 as ligar.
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
