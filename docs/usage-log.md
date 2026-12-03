# Registo de uso (limite de 5 horas)

Regra no `CLAUDE.md` (secção "Limite de uso"): o lead pergunta a % ao Henrique sempre que para para perguntar algo, regista aqui e para perto dos **90%**. "Janela" = período de 5 horas do limite; "mudou" = começou uma janela nova desde o registo anterior.

## Registos

| Data e hora | % usado | Janela mudou? | Feito desde o registo anterior (agentes e modelos) |
| --- | --- | --- | --- |
| 2026-11-27 (1.º registo) | 64% | não (tudo na mesma janela) | Desde o início da janela, num só chat: retoma da 001 (STATUS, Cloudflare adiado), roadmap dos pedidos; 002 até ao gate 3: bizdev (sonnet), pm (sonnet, 2 voltas), designer modo 1 (opus, ~290k tokens, 163 renders) + ajustes do gate 2 (opus), supabase-dev migração (opus, ~230k), flutter-dev 3a e 3a-2 (sonnet, ~160k), aplicação e verificação ao vivo da migração pelo lead. Em curso: supabase-dev tarefa 2 (opus) e flutter-dev tarefa 3 (opus) |
| 2026-11-27 (2.º) | 100% (limite atingido; janela reiniciada às 15:30 UTC) | sim, depois do limite | De 64% a 100% na mesma janela: supabase-dev tarefa 2 (opus, ~280k), flutter-dev tarefa 3 (opus, ~280k), lead (aplicação e verificação ao vivo da migração, commits); o limite chegou logo a seguir a lançar as tarefas 4 e 5 (sonnet, em paralelo), que pararam a meio. **Falha da regra:** lancei trabalho sem confirmar a % depois das duas tarefas Opus |
| 2026-11-27 (3.º) | menos de 40% | sim (nova janela depois do limite) | Na janela nova: retoma das tarefas 4 (sonnet, ~350k no total) e 5 (sonnet, ~280k no total), ligação das rotas, testes e commits pelo lead. A seguir: publicar a função e o QA (opus) |
| 2026-11-28 (4.º, fecho da 002) | não indicado (o Henrique não escolheu) | n/d | Desde o 3.º: publicação da função, QA (opus, ~275k + reteste ~20k), correções dos bugs (sonnet, ~120k em 2 voltas), lead. Por prudência, o polimento (designer opus) ficou para a próxima janela |
| 2026-11-28 (5.º) | menos de 70% | não indicado | Desde o 4.º: merge do PR #4, designer modo 2 da 002 (opus, ~245k, 76 goldens e lista de polimento). A seguir: correções do polimento (sonnet) |

## Estimativas (a afinar com os registos)

- **Duas tarefas Opus pesadas (~280k tokens cada, ~15 a 18 min) custaram cerca de 35% da janela** (64% para ~100%). Uma tarefa Opus deste tamanho ≈ 15 a 18%. Perguntar a % depois de cada tarefa Opus e antes de lançar mais trabalho em paralelo.
- Primeira impressão: o designer com renders (opus) e a migração (opus) são as tarefas mais caras; specs e docs (sonnet) são baratas.
| 2026-11-29 (5.º, gate 1 da 003) | 9% | não indicado | Desde o 4.º: retoma pelo STATUS, verificação da 002 (PR #5 já no main), bizdev da 003 (sonnet, ~48k) |
| 2026-11-29 (6.º, gate 2 da 003) | 24% | não | Desde o 5.º: pm da 003 (sonnet, ~45k), designer modo 1 (opus, ~240k, 74 renders, ~14 min) → de 9% para 24% (~15%, em linha com a estimativa Opus) |
| 2026-11-29 (7.º, gate 2 aprovado) | 36% | não | Desde o 6.º: designer 2.ª volta (opus, ~325k, ~6 min): de 24% para 36% (~12%) |
| 2026-11-30 (8.º, gate 3 da 003) | ~0% (janela reiniciada) | sim | Desde o 7.º: supabase-dev (opus, ~314k, ~19 min): de 36% para ≥ 50% estimado, depois reset |
| 2026-11-30 (9.º) | 27% | não (janela do reset) | Desde o 8.º: 1b supabase-dev (opus, ~152k) e tarefa 2 flutter-dev (opus, ~255k, ~18 min); em curso tarefa 3 (sonnet) |
| 2026-11-30 (10.º) | 51% | não | Desde o 9.º: tarefas 3 (sonnet, ~384k) e 4 (sonnet, ~259k): de 27% para 51% (~24% em 2 sonnet grandes, ~12% cada). Decisão: só o QA (opus) nesta janela; o polimento fica para depois |
| 2026-11-30 (11.º) | 64% | não | Desde o 10.º: QA (opus, ~250k) e correção dos bugs 1 a 4 (sonnet, ~111k): de 51% para 64% (~13%). Próximo: 003c (opus) e a parte Flutter (sonnet); parar perto dos 85-90% |
| 2026-11-30 (12.º) | 74% | não | Desde o 11.º: supabase-dev 003c (opus, ~181k): de 64% para 74% (~10%); em curso flutter-dev (sonnet). Planeado: parar depois dele (~80%) |
| 2026-11-30 (13.º) | ~0% (janela reiniciada) | sim | Desde o 12.º: flutter-dev (sonnet, ~121k); parou-se aos ~80%. Agora: tarefa 6 (designer opus) e revisão do qa (opus) em paralelo |
| 2026-11-30 (14.º, fecho da 003) | não indicado | não | Desde o 13.º: designer polimento (opus, ~257k) + 2.º ciclo (opus, ~104k), qa revisão (sonnet, ~121k), flutter-dev correções (sonnet, ~174k + ~88k). Estimativa do lead: ~55% da janela nova |
| 2026-11-30 (15.º, retoma: tarefa 7) | 44% | não indicado (desde o fecho da 003 só a leitura do STATUS) | Chat novo: retoma pelo STATUS. A seguir: tarefa 7, designer (opus) lista e flutter-dev (sonnet) aplica |
| 2026-11-30 (16.º, tarefa 7) | 71% | não | Desde o 15.º: designer lista (opus, ~206k) + confirmação dos goldens (opus, ~263k), flutter-dev aplicação (sonnet, ~138k), lead (correção do admin, goldens): de 44% para 71% (~27%; ~10% por volta Opus do designer). Em curso: qa (sonnet). Decisão: fechar a tarefa 7 e começar a 004 numa janela nova |
| 2026-11-30 (17.º, gate 1 da 004; confirmado 3 vezes, a última no fecho do gate 1 com a spec do CC) | menos de 30% | sim (janela nova desde os 71% do 16.º) | Chat novo: retoma pelo STATUS, bizdev 004 (sonnet, ~31k), pm 004 (sonnet, ~50k). A seguir: pm revê a spec (extração sem IA), depois designer (opus) |
| 2026-11-30 (18.º, durante o design da 004a) | 49% | não | Desde o 17.º: pm 4 revisões da spec (sonnet, ~115k no total), designer modo 1 em curso (opus), spike de OCR/PDF em curso (sonnet): de <30% para 49%. Planeado: gate 2 a seguir; sem novos Opus até lá |
| 2026-11-30 (19.º, gate 2 da 004a) | 66% | não | Desde o 18.º: designer modo 1 (opus, ~405k, 176 renders, ~30 min) e spike em curso (sonnet): de 49% para 66% (~17%). Planeado: plano (lead) e supabase-dev (opus) se couber; parar perto dos 85% |
| 2026-12-01 (20.º) | 100% (limite atingido; reinício às 00:50 UTC) | sim, depois do limite | Desde o 19.º (66%): supabase-dev migração 004a (opus, parou a meio no limite), fim do spike (sonnet, ~262k no total) e as revisões da spec pelo lead. **Falha da regra:** a estimativa de ~85% falhou; o spike longo (~48 min) e o supabase-dev em paralelo gastaram mais do que o previsto. Na janela nova: retomar o supabase-dev |
| 2026-12-01 (21.º, gate 3 da 004a) | menos de 20% | não (janela das 00:50 UTC) | Desde o 20.º: fim da migração 004a (supabase-dev opus, ~407k no total, incluindo a parte antes do limite). A seguir: sessão nova no ambiente com o token para aplicar |
| 2026-12-01 (22.º, aplicação da 004a) | menos de 30% | não indicado | Chat novo: retoma pelo STATUS, aplicação e verificação ao vivo da migração 004a pelo lead (sem agentes). A seguir: tarefa 9 (designer opus) |
| 2026-12-01 (23.º, mini-gate da tarefa 9) | menos de 50% | não | Desde o 22.º: designer tarefa 9 (opus, ~281k, ~14 min) e flutter-dev 2a (sonnet) em paralelo. A seguir: 2b (opus) e 004a2 (supabase-dev opus) em paralelo; depois perguntar a % antes da tarefa 3 |
| 2026-12-01 (24.º, 004a2) | menos de 60% | não | Desde o 23.º: supabase-dev 004a2 (opus, ~159k, ~6 min), 2b em curso (opus), aplicação da 004a2 pelo lead. A seguir: designer 9b (opus) em paralelo com a 2b |
| 2026-12-01 (25.º, mini-gate da 9b) | menos de 70% | não | Desde o 24.º: designer 9b (opus, ~220k, ~10 min) e flutter-dev 2b (opus, longa). Decisão: parar antes da tarefa 3 (opus pesada, ~15-20%), para não repetir o limite do 20.º registo |
| 2026-12-01 (26.º, antes da tarefa 3) | 62% | não | Desde o 25.º: só commits e STATUS pelo lead. Lançada a tarefa 3 (flutter-dev opus); planeado parar logo a seguir (~80%) |
| 2026-12-01 (27.º, fim da tarefa 3) | não perguntado (estimado ~80%) | não | Desde o 26.º: tarefa 3 (flutter-dev opus, ~479k, ~31 min: a maior até agora, provavelmente 20-25%). Parado aqui como planeado; a seguir 2c, 4 e 5 numa janela nova |
| 2026-12-02 (28.º) | não indicado (provável janela nova) | provável | O Henrique pediu para continuar sozinho pelos pontos sem decisões dele. Lançadas 2c e 5 (sonnet) em paralelo; depois a 4 (sonnet) e a 6 (sonnet) |
| 2026-12-02 (29.º) | 60% | não indicado | Desde o 28.º: 2c (sonnet, ~94k), 5 (sonnet, ~236k), 4 (sonnet, ~576k, ~34 min: a maior em sonnet). Em curso: ajustes da 4 (sonnet). Plano: 6 (sonnet) e parar antes do QA opus se passar dos ~80% |
| 2026-12-02 (30.º, estimado) | ~70-75% (estimado pelo lead, a partir dos 60%) | não | Desde o 29.º: ajustes da 4 (sonnet, ~22k), tarefa 6 (sonnet, ~338k). Em curso: ajustes da 6 (sonnet). O QA (opus) só com confirmação da % |
| 2026-12-02 (31.º, fim das tarefas 4 a 6) | 75% ou mais | não | Desde o 30.º: ajustes da 6 (sonnet, ~12k a mais). De 60% para ≥75% com: ajustes da 4, tarefa 6 e ajustes da 6 (sonnet, ~370k no total) e o lead. Parado antes do QA (opus) |
| 2026-12-02 (32.º, retoma) | ~0% (janela reiniciada) | sim | Lançado o QA da 004a (opus). A seguir: correções do QA, polimento (designer opus) e correção da auditoria de feedback (sonnet), um de cada vez para não baralhar a regressão |
| 2026-12-02 (33.º, estimado) | não perguntado | não | Desde o 32.º (reset): QA (opus, ~367k), bugs 1-2 (sonnet, ~85k), polimento ciclo 1 (designer opus, ~294k). Em curso: correções do polimento (sonnet). Perguntar a % antes do ciclo 2 (opus) |
| 2026-12-02 (34.º) | 60% a 80% | não | Desde o 32.º (reset): QA (opus, ~367k), bugs 1-2 (sonnet, ~85k), polimento ciclo 1 designer (opus, ~294k) e correções (sonnet, ~338k). Em curso: ciclo 2 do designer (opus). Depois parar e guardar o ponto de retoma |
| 2026-12-02 (35.º, fim do ciclo 2 do polimento) | 80% ou mais | não | Desde o 34.º: designer ciclo 2 (opus, retomado, ~57k a mais). Parado; o último ciclo do polimento e a auditoria de feedback ficam para a janela seguinte |
| 2026-12-02 (36.º) | ~0% (janela reiniciada) | sim | Em curso: último ciclo do polimento (sonnet). A seguir: correção da auditoria de feedback (sonnet), depois fecho da 004a |
| 2026-12-03 (37.º, pré-gate 1 da 005) | menos de 30% | não indicado (registo anterior: janela nova a 02/12) | Chat novo: retoma pelo STATUS, 004a já no main (PR #9), bizdev 005 (sonnet, ~39k). A seguir: pm 005 (sonnet), gate 1, designer (opus) |
| 2026-12-03 (38.º, gate 1 da 005) | menos de 30% | não | Desde o 37.º: pm 005 (sonnet, ~53k). A seguir: designer modo 1 da 005a (opus) e ajuste da spec com o gate 1 (pm, sonnet) |
| 2026-12-03 (39.º, gate 2 da 005a) | menos de 50% | não | Desde o 38.º (<30%): designer modo 1 da 005a (opus, ~90k, ~24 min, 98 renders) e ajuste da spec (pm sonnet, ~8k). A seguir: supabase-dev 005a (opus) |
| 2026-12-03 (40.º, roadmap revisto) | menos de 60% | não | Desde o 39.º (<50%): supabase-dev 005a em curso (opus). Lançado o bizdev da 006 pedido público (sonnet) em paralelo |
| 2026-12-03 (41.º, gate 1 da 006) | menos de 70% | não | Desde o 40.º (<60%): supabase-dev 005a (opus, ~280k, ~12 min), bizdev 006 (sonnet, ~81k), pm 006 (opus, ~103k), tarefa 1c (sonnet, ~80k), aplicação e verificação da 005a pelo lead. Em curso: flutter-dev tarefa 2 (opus). A seguir: designer 006a (opus) e bizdev porta falsa (sonnet) |
