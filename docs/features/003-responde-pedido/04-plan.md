# 04 Plano: 003 O cliente responde ao pedido

Entradas comuns a todas as tarefas: `CLAUDE.md`, `docs/decisions.md` (gates 1 e 2 de 29/11), `02-spec.md`, `03-design.md`, `renders/` (aprovados no gate 2, 2.ª volta), `docs/design/DESIGN.md` (regra "Hierarquia e separação"), contrato de dados abaixo e no topo de `supabase/migrations/20261129120000_003_responses.sql`. Migrações e funções: só escritas como ficheiros, nunca aplicadas nem publicadas pelos agentes (aplica o lead, gate 3).

| # | Tarefa | Dono (modelo) | Ficheiros permitidos | Depende de | Feito quando |
| --- | --- | --- | --- | --- | --- |
| 1 | **Esquema 003 e matriz**: arquivo do cliente, ligação ficheiro-item por referência, respostas de Dado, envio (etapa 1 para 2) com métrica, bucket privado `request-files` e políticas em `storage.objects` pela concessão ativa, notificação ao mediador, limites (tipo, 10 MiB, 5 por item, 50 MiB por pedido, 200 MiB por cliente, 10 uploads por registar), auditoria `submitted` / `file_removed`, sugestões do arquivo, métrica do admin. Matriz de isolamento em transação com ROLLBACK | supabase-dev (opus) | `supabase/migrations/20261129120000_003_responses.sql`, `supabase/tests/003_isolation_matrix.sql` | nada | **Escrita (29/11)**: idempotente, validada em Postgres 16 local (44 PASS / 0 FAIL; 001, 001de, 002, 002b sem regressões). Fica feita quando o lead a aplicar e a matriz der 44 PASS ao vivo |
| 1b | **(Só se a decisão D1 for B)** função `sign-file-url` (URL assinada de 60 s gerada no servidor) e migração 003b que retira a política de SELECT do mediador em `storage.objects` | supabase-dev (opus) | `supabase/functions/sign-file-url/**`, `supabase/functions/_shared/**` (só ficheiros novos), `supabase/functions/README.md`, `supabase/migrations/*003b*.sql`, `supabase/tests/003b*` | 1, gate de D1 | Mediador sem concessão: 404; com concessão: URL de 60 s; matriz 003 adaptada (MA lê 0 objetos direto, URL só pela função) |
| 2 | **Base Flutter, compressão e upload**: camada de dados contra o contrato (RPCs abaixo); serviço de imagem no cliente (EXIF aplicado, máx. 2000 px no lado maior sem ampliar, JPEG 80, EXIF removido incluindo GPS, HEIC convertido ou recusado com a mensagem de 2.7; PDF sem alterar, máx. 10 MB; entrada máx. 25 MB); máquina de estados por ficheiro (a reduzir, a enviar n%, carregado só com resposta de `attach_new_file`, falhou + tentar novamente sem duplicados, cancelar); caminho `<uid>/<uuid>.<ext>` gerado na app, `upsert: false`; limpeza com `my_pending_file_deletions`; gravação automática do texto (1 s) e fila offline do texto; rotas novas | flutter-dev (opus: muitos estados, dados pessoais) | `lib/app/**`, `lib/features/requests/{domain,data,application}/**`, `pubspec.yaml`, `test/app/**`, `test/features/requests/**` | 1 (contrato escrito) | **Feita (30/11)**: dados, compressão, uploads, Dados e rotas com testes unitários; `flutter analyze` 0, `flutter test` 559 PASS; por validar: 5 amostras reais e HEIC no iPhone (qa). Critério: `flutter analyze` limpo; serviço de compressão testado com as 5 amostras de 2.4/2.5 (≤ 2 MB, lado maior ≥ 1600 quando o original tinha, sem EXIF/GPS); HEIC validado num iPhone real (decisão 3 da spec); repositórios testados com fakes, incluindo cada erro do contrato |
| 3 | **Ecrãs do cliente**: Os meus pedidos (progresso, Responder/Continuar, enviados, retirado), Responder ao pedido (grupos, `ResponseItem`, `FileRow`, `UploadControls`, sugestão do arquivo, condições particulares, Dados com "Guardado às", barra fixa e margem lateral, confirmar, enviado, apagar do dossiê com "Está usado em", acesso retirado, retirado ao enviar, já enviado noutro aparelho, falha ao enviar com item em falta); widgets novos de `lib/core` (`ItemProgress`, `AppStroke.seccao`) | flutter-dev (sonnet) | `lib/features/client_requests/**`, `lib/core/design/**`, `lib/core/widgets/**`, `test/features/client_requests/**`, `test/core/**` | 2 | Igual aos renders nos três tamanhos e na escala 1.3; todos os estados da matriz do `03-design.md`; "Carregado"/"Enviado" só com confirmação do servidor; widget tests |
| 4 | **Vista do mediador e sino**: pedido na etapa 2 (Respostas por item, Abrir/Descarregar por URL de 60 s, "A preparar…", "A ligação expirou" + Abrir de novo, "Removido pelo cliente"), etapa 1 ("Ainda não enviado" + progresso), sino do mediador na linha da conta (lista e painel), "Documentos enviados" em Clientes e na ficha | flutter-dev (sonnet) | `lib/features/mediator/**`, `lib/features/notifications/presentation/**`, `test/features/mediator/**`, `test/features/notifications/**` | 2, 3 (usa `ItemProgress` e `ResponseItem` de leitura: pede ao lead se precisar de mudar algo de 3) | Igual aos renders (desktop e telemóvel); URL nunca guardada nem reutilizada depois de 60 s; widget tests |
| 5 | **QA**: matriz 003 ao vivo (scripts com ROLLBACK, corridos pelo lead), limites (tipo, 10 MB, 25 MB de entrada, 5 por item, 50/200 MiB), envio atómico e duplo clique, retirada a meio, cobertura pelas condições, apagar do dossiê, compressão (5 amostras, legibilidade a 100%, revisão manual), HEIC no iPhone, offline, `flutter analyze` e `flutter test`, responsividade; veredicto em `05-qa.md` | qa (opus) | `docs/features/003-responde-pedido/05-qa.md`, `supabase/tests/**` (novos), `test/**` só para testes novos | gate 3, 3, 4 | Veredicto PASSA/FALHA com a matriz; 0 divergências de isolamento |
| 6 | **Polimento e goldens** dos ecrãs da 003 | designer (opus) | `test/design_review/003_responde_pedido/**`, `docs/design/DESIGN.md` | 5 | Goldens lidos; correções vão ao dono do ficheiro (máx. 2 ciclos) |
| 7 | **Adoção da regra "Hierarquia e separação" na 001/002** (tarefa separada, ANTES da 004): designer lista as mudanças por ecrã (a partir de `renders/antes-depois/`), flutter-dev aplica | designer (opus) + flutter-dev (sonnet) | designer: `docs/design/DESIGN.md`, `test/design_review/001_fundacao/**`, `test/design_review/002_novo_pedido/**`; flutter-dev: `lib/features/{auth,consent,admin}/**`, ecrãs da 002 em `lib/features/{mediator,client_requests}/**` | 6 (ficheiros de 3 e 4 livres) | Ecrãs da 001/002 com secções, avisos e mensagens no tratamento da regra; goldens regenerados só nos afetados; `flutter analyze` e `flutter test` limpos |

## Ordem e paralelismo

- **1** feito (escrito). **2** começa já, contra o contrato. **GATE 3** logo que o lead puder: resumo ao Henrique, aplicar pela API de gestão, correr `supabase/tests/003_isolation_matrix.sql` ao vivo (44 PASS esperado) e as matrizes 001/002 (regressão), registar em `docs/decisions.md`.
- **1b** só se D1 = B, em paralelo com **2**. D1 = B aprovada: 1b escrita a 30/11 (migração 003b NÃO aplicada, função NÃO publicada; contrato no bloco "URL assinada" abaixo).
- **3** depois do **2**; **4** depois do **3** (usa widgets de `lib/core` que só o 3 toca). Se o 3 já tiver publicado os widgets partilhados, o 4 pode correr em paralelo com o resto do 3.
- **5** depois do gate 3, **3** e **4**; **6** no fim; **7** depois do **6** e antes de abrir a 004.

## Decisões do lead (fora dos gates)

- Caminho no Storage gerado pela app: `<auth.uid()>/<uuid v4>.<pdf|jpg|png>` (minúsculas). O nome original só vai em `attach_new_file`.
- O upload é o normal (`uploadBinary`, ficheiros ≤ 10 MiB), nunca o resumável (TUS), e sempre com `upsert: false`.
- Fotos HEIC e PNG saem sempre como `.jpg` / `image/jpeg` (compressão 2.3); PDF sai como `.pdf` / `application/pdf`.
- Só a tarefa 2 toca em `lib/app/**` e `pubspec.yaml`; só a 3 em `lib/core/**`.

## Contrato de dados para o flutter-dev

Detalhe completo (retornos e erros) no cabeçalho da migração. Regras da 002 mantêm-se: identidade só por `auth.uid()`, a app decide pelo `message` do erro (código estável), leituras sem acesso = 0 linhas.

**Storage**: bucket `request-files` (privado, 10 MiB, PDF/JPEG/PNG). Carregar: `uploadBinary(path, bytes, contentType, upsert: false)` e depois `attach_new_file`; só a resposta da RPC dá "Carregado". Se a RPC falhar com erro de limite, a app apaga o objeto (`remove([path])`). Abrir/Descarregar (tarefa 1b, D1 = B): função `sign-file-url`, ver o bloco "URL assinada" abaixo; **não** usar `createSignedUrl` (para o mediador é recusado depois da 003b). Apagar objeto: só o `path` devolvido por `remove_request_file` / `delete_my_file`, ou listado por `my_pending_file_deletions()`. Recusa da política no upload (403 da Storage API) = quota ou limite de uploads por registar: "Não foi possível guardar o ficheiro agora…".

**RPCs do cliente**

| RPC | Para quê | Erros que a app trata |
| --- | --- | --- |
| `save_item_answer(p_request_item_id, p_text)` -> `request_item_id, answered, updated_at` | Dado, gravação automática; vazio apaga | `request_locked`, `access_withdrawn`, `text_too_long` |
| `attach_new_file(p_request_id, p_request_item_id, p_object_name, p_original_name)` -> `link_id, file_id, original_name, mime_type, size_bytes, added_at, from_archive, slot_file_count, request_bytes, client_bytes` | regista e liga (item null = condições particulares); repetir é seguro | `invalid_file_type`, `file_too_large`, `too_many_files`, `request_quota_exceeded`, `client_quota_exceeded`, `file_not_found`, `request_locked`, `access_withdrawn`, `policy_conditions_not_allowed` |
| `attach_archive_file(p_request_id, p_request_item_id, p_file_id)` | "Usar este documento" | iguais, menos os de tipo/tamanho |
| `remove_request_file(p_link_id)` -> `link_id, file_deleted, delete_object_path` | "Remover" na etapa 1 | `link_not_found`, `request_locked`, `access_withdrawn` |
| `delete_my_file(p_file_id)` -> `file_id, delete_object_path, sent_request_count, draft_request_count` | "Apagar do dossiê" (qualquer etapa) | `file_not_found` |
| `get_file_usage(p_file_id)` -> `request_id, type_name, office_name, stage, documents_sent_at` | "Está usado em" | n/a |
| `list_archive_suggestions(p_request_id)` -> `request_item_id, file_id, original_name, mime_type, size_bytes, uploaded_at, source_item_label, source_type_name, source_sent_at` | sugestão 4.1 (só itens de catálogo sem ficheiros) | n/a |
| `submit_request(p_request_id)` -> `request_id, stage, documents_sent_at, file_count, byte_count, notified_count` | "Enviar ao escritório" | `incomplete` (details = ids dos itens), `file_missing` (details = ids ou `condicoes`), `already_submitted` (details = data ISO: mostrar "já enviado"), `access_withdrawn` |
| `my_storage_usage()` -> `used_bytes, file_count, client_limit_bytes, request_limit_bytes, file_limit_bytes, files_per_item` | limites e uso | n/a |
| `my_pending_file_deletions()` -> `storage_path` | limpeza ao abrir o pedido, sem uploads em curso | n/a |

**Cliente e mediador**

| RPC | Notas |
| --- | --- |
| `get_request_responses(p_request_id)` -> `row_kind ('item'\|'condicoes'), request_item_id, position, kind, label, state, text_value, text_updated_at, files` | `state`: `por_responder`, `respondido`, `coberto`, `removido_pelo_cliente`. `files` = `[{link_id, file_id, name, mime_type, size_bytes, added_at, from_archive, storage_path, sent, removed_at}]`. Mediador: só etapa 2+ e só ficheiros enviados; removido = `name`/`storage_path` a null. Cliente: inclui ficheiros de itens cobertos com `sent=false` (esconder). Detalhe do pedido continua em `get_request` (002) |
| `get_requests_progress(p_request_ids uuid[])` (máx. 200) -> `request_id, stage, documents_sent_at, item_count, required_count, answered_count, covered, file_count, byte_count` | "n de N", barra, margem, "Os meus pedidos" (passar os ids da página), "Enviado a {data}". Mediador na etapa 1: `file_count`/`byte_count` null |

**Mediador**: sino com as RPCs da 002 sem mudanças (`list_my_notifications`, `my_unread_notification_count`, `set_notification_read`); kind novo `pedido_enviado`, título "{cliente} enviou o pedido de {tipo}", `object_type 'request'`. "Documentos enviados" em Clientes: `office_requests_summary.max_open_stage = 2` (002).

**URL assinada (tarefa 1b, D1 = B; migração `20261130120000_003b_sign_url.sql` + função `sign-file-url`)**: cliente e mediador usam a mesma chamada para "Abrir" e "Descarregar"; os 60 s são fixos no servidor.

| | |
| --- | --- |
| Nome | `functions.invoke('sign-file-url', body: {...})` com a sessão (JWT obrigatório) |
| Entrada | `{ "file_id": <files[].file_id de get_request_responses>, "download": true \| false }` (`download` opcional: `true` = "Descarregar" com o nome original; omitido = "Abrir"). Nunca o `storage_path`, nunca a duração |
| Saída (200) | `{ "ok": true, "signed_url": "...", "expires_in": 60, "expires_at": "<ISO>" }`. Abrir logo; não guardar; expirada = "Abrir de novo" chama outra vez ("A preparar" enquanto espera) |
| Erros | `401 unauthenticated` (sem sessão) · `403 forbidden` (admin) · `400 invalid_input` (`file_id` não UUID, `download` não booleano) · `404 not_found` (sem acesso, inexistente, apagado do dossiê, concessão retirada, objeto em falta: não distingue; mediador: "Este documento já não está disponível.") · `500 server_error` (genérico + "Tentar novamente") |

A função valida com a sessão (`public.file_for_signed_url`, SECURITY INVOKER: cliente titular ou mediador com concessão ativa, pedido na etapa 2+ e ficheiro enviado) e só depois assina com service role. Depois da 003b o mediador não lê objetos diretamente (`createSignedUrl`/`download` recusados). Detalhe no `supabase/functions/README.md`.

**Substituir um ficheiro (migração `20261130130000_003c_replace_file.sql`, bugs 1 e 5 do `05-qa.md`)**: NÃO aplicada até o lead a aplicar; a app só passa a chamá-la depois disso.

| | |
| --- | --- |
| RPC | `replace_request_file(p_link_id uuid, p_object_name text, p_original_name text)` |
| Fluxo | 1. `uploadBinary` do novo (caminho e `upsert: false` iguais a `attach_new_file`). 2. Chamar a RPC com o `link_id` do antigo. 3. Se devolver `delete_object_path` não nulo, `storage.remove([path])` (se falhar, `my_pending_file_deletions` repete). Em qualquer erro de validação ou limite: nada mudou, o antigo continua; a app apaga o objeto novo (`remove([path])`), como no `attach_new_file`. **Não** libertar o lugar na app nem remover o antigo antes: a RPC desliga o antigo e liga o novo na mesma transação (item com 5 funciona) |
| Retorno | `link_id, file_id, original_name, mime_type, size_bytes, added_at, from_archive, slot_file_count, request_bytes, client_bytes` (iguais a `attach_new_file`, da ligação **nova**) + `replaced_link_id` (= `p_link_id`), `old_file_deleted boolean`, `delete_object_path text\|null` (null quando o antigo continua usado noutro item/pedido) |
| Ordem | A ligação nova tem `link_id` novo e `added_at` = agora: aparece no fim da lista do item, não no lugar do antigo |
| Erros | `link_not_found` (não é seu, não é cliente, ou já substituída: repetir depois de um sucesso dá este erro; recarregar com `get_request_responses` mostra o novo e **não** apagar o objeto novo, que já está registado) · `request_locked` · `access_withdrawn` · `policy_conditions_not_allowed` · `file_not_found` · `invalid_file_type` · `file_too_large` (details `10485760`) · `request_quota_exceeded` (`52428800`) · `client_quota_exceeded` (`209715200`). As quotas contam a troca: o antigo sai antes de contar os 5 por item e os 50 MiB, e sai da quota de 200 MiB se não estiver ligado a mais nada. `too_many_files` não acontece |
| Auditoria | nenhuma (etapa 1, como remover e carregar) |

`delete_my_file` (mesma assinatura e retorno): a auditoria `file_removed` passa a ser só por pedido onde o ficheiro **seguiu** (itens cobertos pelas condições não contam) e `sent_request_count` conta só esses pedidos.

**Admin**: `admin_storage_counts()` -> `file_count, byte_count, submitted_count, submitted_file_count, submitted_byte_count` (só agregados; a 4.ª contagem da 002 não muda).

**Tabelas novas (leitura direta possível, com RLS; escrita só por RPC)**: `client_files` (id, client_id, storage_path, original_name, mime_type, size_bytes, doc_key, created_at, deleted_at, deleted_reason), `request_files` (id, request_id, request_item_id, target, file_id, from_archive, created_at, sent_at, removed_at), `request_item_answers` (request_item_id, request_id, text_value, created_at, updated_at), `request_submissions` (request_id, office_id, submitted_by, submitted_at, used_policy_conditions, document_count, data_count, file_count, byte_count). Coluna nova `insurance_type_items.doc_key`. A app deve usar as RPCs, não as tabelas.

## Decisões em aberto (para o próximo gate)

| Decisão | A | B | Recomendação |
| --- | --- | --- | --- |
| D1. Quem fixa os 60 s da URL assinada | A app pede `createSignedUrl(path, 60)` com a política de SELECT do mediador (como está). Simples; mas um mediador com concessão ativa pode pedir à API uma URL de dias, que sobrevive à retirada | Função `sign-file-url` (tarefa 1b): o servidor valida com a sessão e assina sempre 60 s; o mediador deixa de ler objetos direto | **B** antes de haver clientes reais (cumpre a decisão 5 da spec no servidor); A serve para os testes da 003 |
| D2. Apagar o objeto do Storage | A app apaga pelo Storage API com o caminho devolvido (o Supabase recusa apagar por SQL); `my_pending_file_deletions` repete o que falhar | Função de servidor que apaga com service role logo a seguir à RPC | **A** na 003 (menos peças); rever com a métrica de órfãos do admin; juntar a B se D1 = B |
| D3. Notificação do mediador depois da retirada | Fica no sino com o nome do cliente (como as do cliente na 002); abrir dá "Sem acesso" | Esconder as notificações de clientes retirados | **A** (sem dados além do nome e do tipo; o histórico do sino não muda) |

## Riscos do plano

- `storage.objects` é do `supabase_storage_admin`; criar as políticas como `postgres` é o caminho documentado, mas se o projeto recusar ("must be owner"), a migração falha inteira e nada muda: criar então as 4 políticas no painel (Storage > Policies) com o mesmo texto.
- O tipo do ficheiro é o content-type do upload (limitado pelo bucket), não os bytes reais; antivírus e validação de conteúdo estão fora de âmbito.
- Conversão de HEIC no navegador por validar num iPhone real (decisão 3 da spec; plano B: pedir "Mais compatível").
- Sem clientes reais até ao parecer jurídico; a questão das cópias já descarregadas pelo mediador (decisão 2 da spec) vai ao jurista.

## Gates

- [x] Gate 1: âmbito aprovado (2026-11-29)
- [x] Gate 2: renders aprovados (2026-11-29, 2.ª volta)
- [ ] Gate 3: migração 003 aplicada e verificada ao vivo
- [ ] Gate 4: release aprovada
