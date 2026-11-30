# Estado do projeto

Atualizado: 2026-11-30 (**feature 002 Novo pedido fechada**: PR #4 com merge no `main`; polimento e goldens feitos, PR do polimento por fazer merge)

## Agora

- **003 O cliente responde ao pedido: EM CURSO (a fechar).** Gates 1 e 2 aprovados (29/11), gate 3 (migração 003 e 003b, função `sign-file-url`) aplicado e verificado ao vivo a 30/11. Pacote em `docs/features/003-responde-pedido/` (01 a 05 + renders). Branch `claude/eloquent-cannon-g46uwz`, tudo em commit e push.
  - Feito: backend (migração 003, 003b, função `sign-file-url`; matrizes 003 44/0 e 003b 11/0; regressão 001 66/0/1 RISCO, 001de 15, 002 35, 002b 13), compressão e upload (tarefa 2), ecrãs do cliente (3), vista do mediador e sino (4), QA (5: PASSA COM RESSALVAS, `05-qa.md`), bugs 1 a 4 corrigidos (`flutter analyze` limpo, 638 testes a passar).
  - Feito a 30/11 (uso ~80%): migração 003c aplicada (substituição atómica `replace_request_file` + bug 5), "Substituir" ligado a ela e aviso de saída a cobrir voltar, sino e "Sair" (644 testes, analyze limpo). Falta para fechar a 003: **tarefa 6** polimento e goldens (designer opus, `test/design_review/003_responde_pedido/`); revisão rápida do qa (smoke test ao vivo de "Substituir" com 5 ficheiros e da repetição `link_not_found`; atualizar bugs 1, 2 e 5 no `05-qa.md`); checklist manual do Henrique (iPhone/HEIC, 5 fotos reais, Abrir/Descarregar no navegador, arrastar ficheiros, câmara) em `05-qa.md`; depois o fecho do marco.
  - **Tarefa 7 (antes da 004):** adoção da regra "Hierarquia e separação" (DESIGN.md) na 001/002: designer lista as mudanças por ecrã (a partir de `renders/antes-depois/`), flutter-dev aplica.
- **002** e **001** no `main`.
- Uso (`docs/usage-log.md`): 51% às ~10.º registo; o QA e os bugs custaram ~15%. Pendente de registar nova % no próximo gate.

## Bugs e riscos em aberto

- 001: bug 14 (aviso offline só depois de um pedido falhar). O bug 16 (botões anunciados duas vezes, `app_pressable.dart:72`) não foi replicado nos widgets novos, mas continua no da 001.
- 002: email com sessão real por testar; o limite de 60 s faz falhar o email de um 2.º lote ao mesmo cliente em menos de 60 s; `_refresh` do `ClientsController` limita a 199 linhas; o motivo da retirada não é mostrado ao mediador ("Sem acesso", decisão D1).

## Decisões abertas

- SMTP/fornecedor de email (Brevo) e domínio (verificar ProDossier no INPI e .pt/.com); depois aplicar os templates de `supabase/templates/` e fechar o link mágico a mediador/admin no servidor (Send Email Hook).
- Parecer jurídico (briefing em `docs/business/research/08-juridico.md`; inclui X01, o apagamento RGPD e o anúncio aberto da 007).
- Notificações push no telemóvel: no backlog.

## O que o Henrique tem de fazer

Lista única e atualizada em **`docs/PENDENTES-HENRIQUE.md`** (merge do PR #5, Cloudflare, fornecedor de email, checklists manuais, jurista, marca).
