-- =============================================================================
-- Migração 20261201120000_004a_review_sheet
-- Objetivo : feature 004a Revisão do mediador, ficha com leitura automática e
--            exportação. Revisão por item com histórico das notas; pedir de
--            novo ao cliente (itens reabertos) e novo envio; marca "enviado com
--            aviso" na ligação do ficheiro; ficha (campos com chave estável,
--            valor, origem, método de leitura, estado, candidatos, referência a
--            ficheiro/página/caixa); coberturas; regras de leitura por
--            escritório (só rótulos); confirmar campos; exportação recusada com
--            lidos por confirmar e auditoria sem conteúdo; etapas 2->3 e 3->4;
--            telefone do mediador; métricas só com contagens e agregado do admin.
-- Data     : 2026-12-01
-- Estado   : NÃO APLICADA (o lead aplica pela API de gestão depois de mostrar o
--            resumo ao Henrique; atualizar esta linha depois de aplicar).
--            Aplicar DEPOIS da 001 a 001e, 002, 003, 003b e 003c.
-- Spec     : docs/features/004-revisao-ficha/02-spec.md (US 1 a 6, 2.6 a 2.18,
--            4.25, métricas, Dados e permissões); 03-design.md (D6, D7, D8)
-- Testes   : supabase/tests/004a_isolation_matrix.sql (DO único, termina em erro
--            propositado = ROLLBACK)
--
-- =============================================================================
-- CONTRATO (para o flutter-dev)
-- =============================================================================
-- Regras gerais (iguais à 002/003)
--  * Sessão obrigatória (authenticated); anon sem EXECUTE em nada.
--  * Identidade SEMPRE de auth.uid(). Nenhuma RPC recebe o id do utilizador nem
--    o escritório.
--  * Erros: a app decide pelo `message` do PostgrestException (código estável
--    em inglês, abaixo); `details` traz contexto quando indicado. Nunca mostrar
--    `message` ao utilizador.
--  * Leituras sem acesso = 0 linhas (não revela existência). Escritas do
--    mediador sem acesso (outro escritório, concessão retirada, admin, cliente,
--    pedido inexistente) = request_not_found P0002, sempre igual.
--  * "Etapa errada" = wrong_stage P0001, details = etapa atual ('1'..'4').
--
-- ---- Valores (strings estáveis) --------------------------------------------
-- review status : 'por_rever' (omissão, sem linha) | 'aceite' | 'pedido_de_novo'
--                 pedido_de_novo com reopened_at null  = "por enviar ao cliente"
--                 pedido_de_novo com reopened_at !null = "à espera do cliente"
-- origem        : 'documento' | 'cliente' | 'mediador' | 'ia' (reservada à
--                 004b: o servidor recusa-a, também por trigger)
-- source_method : 'pdf_text' | 'ocr_mrz' | 'ocr_photo' (origem documento) |
--                 'client' (origem cliente) | 'mediator' (origem mediador)
--                 ocr_photo = carta de condução e DUA em foto (4.25): NUNCA se
--                 confirma em bloco, só um a um (regra do servidor).
-- field status  : 'a_confirmar' | 'confirmado'. "Em conflito" = in_conflict
--                 (sem valor, >= 2 valores diferentes nos candidatos).
-- coverage status: 'a_confirmar' | 'confirmado' | 'ignorada'
-- check_kind (marca "Enviado com aviso", lista fechada): 'desfocada' |
--                 'escura' | 'clara' | 'cortada' | 'tipo_incerto' |
--                 'lado_incerto' | 'mrz_ilegivel' | 'cc_falta_verso' |
--                 'cc_falta_frente' | 'campos_em_falta' | 'verificacao_nao_correu'
-- reading status: 'lido' | 'falhou' | 'ilegivel' | 'saude' | 'sem_leitura'
-- export format : 'pdf' | 'xlsx'
-- Formatos canónicos dos valores (validados no servidor, campo `validator`):
--   nif 9 dígitos com dígito de controlo · date 'dd/mm/aaaa' (1900-2100) ·
--   euro '185000' ou '185000,00' (sem milhares) · decimal '85' ou '85,5' ·
--   int até 6 dígitos · year 1800..ano seguinte · matricula PT com hífenes e
--   maiúsculas (AA-00-00, 00-00-AA, 00-AA-00, AA-00-AA) · vin 17 sem I/O/Q ·
--   sim_nao 'sim'|'nao' · email · phone '+351912345678' ou '912345678'.
--
-- ---- Catálogo de campos -----------------------------------------------------
-- Tabela form_field_defs (SELECT direto, qualquer autenticado): field_key,
--   block ('tomador'|'seguro'|'especificos'), insurance_type_code (null =
--   todos), label, required, validator, max_len, mediator_only, position.
--   Os outros 10 tipos ganham "Dados do pedido": chaves 'pedido.item_<N>'
--   (N = position do item Dado), sem validação, máx. 1000, não obrigatórias.
--
-- ---- Mediador: revisão (etapa 2 ou 3; pedir de novo só na etapa 2) ----------
-- get_request_review(p_request_id uuid)
--   -> setof (request_item_id uuid, position smallint, kind text, label text,
--             covered boolean, answered boolean, status text, note text|null,
--             reopened_at timestamptz|null, round smallint,
--             decided_by_name text|null, decided_at timestamptz|null,
--             history jsonb)  -- [{action, note, actor_name, created_at}]
--   covered = Documento coberto pelas condições particulares (não se revê).
--   0 linhas: etapa 1, sem acesso.
-- review_item(p_request_item_id uuid, p_action text, p_note text default null)
--   p_action: 'aceitar' | 'voltar_a_rever' | 'pedir_de_novo' (guarda o motivo,
--   ainda não enviado; repetir edita o motivo) | 'nao_pedir'.
--   -> (request_item_id uuid, status text, note text|null,
--       reopened_at timestamptz|null, decided_at timestamptz)
--   Erros: request_not_found P0002 · item_not_found P0002 · wrong_stage P0001 ·
--     item_not_reviewable 22023 (coberto pelas condições) ·
--     item_not_answered P0001 (aceitar sem resposta) ·
--     item_awaiting_client P0001 (já pedido ao cliente, à espera) ·
--     invalid_action 22023 (ação desconhecida ou não aplicável ao estado) ·
--     note_required 22023 (vazio ou só espaços) · note_too_long 22001 ('500')
-- accept_pending_items(p_request_id uuid, p_item_ids uuid[])
--   "Aceitar tudo": aceita só os da lista que estão por rever e com resposta.
--   -> setof (request_item_id uuid)   (os aceites agora)
--   Erros: request_not_found · wrong_stage · invalid_input 22023 (> 200 ids)
-- send_reopen_requests(p_request_id uuid, p_expected_count integer)
--   "Pedir de novo ao cliente (n)". Envia todos os motivos por enviar: os
--   itens ficam à espera do cliente, 1 notificação ao cliente (sem o motivo),
--   auditoria 'items_reopened'. Só etapa 2.
--   -> (reopened_count integer, notified boolean)
--   Erros: request_not_found · wrong_stage · nothing_to_send P0001 ·
--     review_changed P0001 (details = n real; o diálogo mostrava outro número)
--
-- ---- Cliente: itens reabertos e novo envio ---------------------------------
-- As RPCs da 003 (save_item_answer, attach_new_file, attach_archive_file,
-- remove_request_file, replace_request_file) passam a funcionar também na
-- etapa 2, MAS só em itens reabertos (pedido_de_novo à espera do cliente).
-- Fora disso: request_locked, como antes. Diferenças nos itens reabertos:
--   * save_item_answer grava um RASCUNHO (o mediador não o vê); a resposta
--     enviada só muda no resubmit_request.
--   * ficheiros novos ficam por enviar (sent=false) até ao resubmit_request;
--     os já enviados não se removem nem substituem (request_locked).
--   * ligar um ficheiro que já seguiu neste item: file_already_sent P0001.
-- get_my_reopened_items(p_request_id uuid)
--   -> setof (request_item_id uuid, position smallint, kind text, label text,
--             note text, requested_by_name text|null, reopened_at timestamptz,
--             draft_text text|null, draft_updated_at timestamptz|null,
--             new_file_count integer, ready boolean)
--   ready = tem resposta nova (rascunho, ou >= 1 ficheiro novo vivo).
-- resubmit_request(p_request_id uuid)   ("Enviar ao escritório" na etapa 2)
--   Atómico: valida que todos os reabertos têm resposta nova e que os objetos
--   existem; os ficheiros antigos desses itens deixam de estar acessíveis ao
--   mediador (superseded); os novos seguem; o rascunho passa a resposta; os
--   itens voltam a 'por_rever' (o motivo fica no histórico); candidatos e
--   leituras dos ficheiros antigos saem da ficha (campos confirmados ficam);
--   1 notificação por mediador do escritório; auditoria 'resubmitted'.
--   Ficheiro antigo sem outra ligação ativa passa a lápide: a app apaga os
--   objetos devolvidos (storage.remove), como na 003.
--   -> (request_id uuid, item_count integer, notified_count integer,
--       delete_object_paths text[])
--   Erros: request_not_found · access_withdrawn 42501 ·
--     nothing_to_resubmit P0001 (sem itens à espera) ·
--     incomplete P0001 (details = ids dos itens sem resposta nova, vírgulas) ·
--     file_missing P0001 (details = ids dos itens cujo objeto não existe)
-- set_file_check(p_link_id uuid, p_check_kind text)
--   Marca "Enviado com aviso" DEPOIS do upload ("Manter"/"Enviar assim").
--   Só o titular, só ligação ainda por enviar, na etapa 1 ou num item reaberto.
--   p_check_kind null limpa. A marca vive na ligação: substituir o ficheiro
--   (replace_request_file) cria ligação nova, sem marca.
--   -> (link_id uuid, check_kind text|null, checked_at timestamptz|null)
--   Erros: link_not_found P0002 · request_locked P0001 · access_withdrawn ·
--     invalid_check_kind 22023
--   Bloqueio (defeito certo): a app retira o ficheiro com remove_request_file.
-- record_upload_check(p_request_id uuid, p_outcome text, p_reason text,
--                     p_choice text)
--   Métrica da verificação no envio (2.17/2.18), só contagens.
--   p_outcome 'aviso' | 'bloqueio' | 'confirmacao'; p_reason: avisos = os
--   check_kind acima; confirmação antes de enviar = 'antes_de_enviar' com
--   p_choice 'rever_documentos' | 'enviar_assim' (1 chamada por vez mostrada);
--   bloqueios = 'corrompido' | 'protegido' | 'em_branco' | 'resolucao' |
--   'cc_fora_validade' | 'cc_falta_verso' | 'cc_falta_frente' |
--   'outro_documento' | 'doc_antigo' | 'docx_sem_imagens';
--   p_choice 'carregar_outra' | 'manter' (só aviso) | 'falar_mediador'.
--   -> boolean (true = contou; contador por linha limitado a 1000)
--   Erros: request_not_found · request_locked · access_withdrawn ·
--     invalid_input 22023
-- get_request_contacts(p_request_id uuid)   (D6, "Fale com o seu mediador")
--   -> setof (office_name text, mediator_name text|null, mediator_email
--             text|null, mediator_phone text|null)
--   Mediador = autor do pedido, se ainda for do escritório. Só o titular com
--   concessão ativa; senão 0 linhas.
--
-- ---- Mediador: ficha (escrita na etapa 2 ou 3; leitura 2 a 4) ---------------
-- get_form(p_request_id uuid)
--   Uma linha por campo do tipo (mesmo vazio), por position.
--   -> setof (field_key text, block text, label text, required boolean,
--             validator text|null, max_len integer, position integer,
--             value text|null, value_valid boolean|null, origin text|null,
--             status text, source_method text|null, source_doc_type text|null,
--             source_file_id uuid|null, source_item_id uuid|null,
--             source_page smallint|null, box jsonb|null, source_label text|null,
--             chosen boolean, in_conflict boolean, candidates jsonb,
--             confirmed_by_name text|null, confirmed_at timestamptz|null,
--             updated_at timestamptz|null)
--   box = {x,y,w,h} em fração da página (0..1). candidates = [{id, value,
--   origin, source_method, source_doc_type, source_file_id, source_item_id,
--   page, box, label, is_valid}]. Sem texto bruto do OCR nem recortes.
-- save_document_reading(p_request_id uuid, p_file_id uuid, p_reading jsonb)
--   Resultado da leitura de UM ficheiro (no navegador). Substitui o que esse
--   ficheiro tinha dado ("Ler de novo") e recalcula os campos afetados.
--   p_reading = {"status": 'lido'|'falhou'|'ilegivel'|'saude'|'sem_leitura',
--     "doc_type": "cc_verso" (a-z0-9_, opcional), "method": 'pdf_text'|
--     'ocr_mrz'|'ocr_photo' (obrigatório com 'lido'),
--     "fields": [{"key": "tomador.nif", "value": "123456789", "page": 1,
--                 "box": {"x":0.1,"y":0.2,"w":0.3,"h":0.05},  (opcional)
--                 "label": "Prémio Total",  (opcional, rótulo lido, <= 100)
--                 "method": "ocr_mrz"}],    (opcional; omissão = method)
--     "coverages": [{"canonical_key": "incendio"|null, "read_label": "...",
--                    "capital": "185000,00"|null, "franchise": "150 €"|null,
--                    "page": 2, "box": {...}}]}   (máx. 200 campos, 100 cob.)
--   Regras: o ficheiro tem de estar enviado a este pedido e vivo; itens de
--   saúde nunca 'lido' (health_document); valor que falha a validação NÃO
--   preenche (fica candidato is_valid=false, 4.3); campo 'confirmado' nunca
--   muda (o valor novo fica candidato, 4.4); 2+ valores diferentes = conflito
--   sem valor (3.8). Ordem de preferência com um só valor: documento > cliente;
--   ocr_mrz > pdf_text > ocr_photo.
--   -> (file_id uuid, status text, field_count integer, filled_count integer,
--       conflict_count integer, invalid_count integer, coverage_count integer)
--   Erros: request_not_found · wrong_stage · file_not_found P0002 ·
--     health_document 22023 · invalid_input 22023 ·
--     invalid_field 22023 (details = key ou índice: chave desconhecida, de
--       outro tipo, só do mediador, valor vazio/longo, página, caixa, método)
-- copy_client_answers(p_request_id uuid, p_map jsonb)
--   3.5: p_map = [{"item_id": "<uuid item Dado>", "key": "tomador.morada"}].
--   O SERVIDOR copia o texto da resposta tal como está (a app não manda o
--   valor), origem 'cliente', 'a_confirmar'.
--   -> setof (field_key text, value text|null, in_conflict boolean)
--   Erros: request_not_found · wrong_stage · invalid_input ·
--     invalid_field (details = key) · item_not_found (item não é Dado deste
--     pedido ou sem resposta)
-- save_form_field(p_request_id uuid, p_field_key text, p_value text)
--   Escrever/editar (3.2): origem 'mediador', 'confirmado'. Vazio = sem valor.
--   Valor inválido guarda-se (value_valid=false; conta como em falta).
--   -> (field_key text, value text|null, value_valid boolean|null,
--       origin text, status text, updated_at timestamptz)
--   Erros: request_not_found · wrong_stage · invalid_field ·
--     value_too_long 22001 (details = máximo)
-- choose_form_candidate(p_candidate_id uuid)   (conflito, 3.8)
--   -> mesmo retorno de save_form_field (chosen=true, 'confirmado')
--   Erros: request_not_found · wrong_stage · candidate_not_found P0002 ·
--     invalid_candidate 22023 (valor lido inválido não se escolhe)
-- confirm_form_field(p_request_id uuid, p_field_key text, p_value text)
--   Confirmar UM campo (qualquer método, incluindo ocr_photo). p_value = o
--   valor que o mediador viu.
--   -> (field_key text, status text, confirmed_at timestamptz)
--   Erros: request_not_found · wrong_stage · field_empty P0001 (sem valor ou
--     em conflito) · field_changed P0001 (o valor já não é o que viu)
-- confirm_form_fields_bulk(p_request_id uuid, p_fields jsonb)
--   "Confirmar todos (n)" / "Confirmar todos os lidos (n)".
--   p_fields = [{"key": "...", "value": "<o que viu>"}] (máx. 300).
--   NÃO confirma: vazios, em conflito, valor mudado, e ocr_photo (4.25).
--   -> setof (field_key text, result text)  result: 'confirmado' |
--      'ja_confirmado' | 'vazio' | 'em_conflito' | 'alterado' | 'ocr_foto' |
--      'inexistente'
--   Erros: request_not_found · wrong_stage · invalid_input
-- save_form_coverage(p_request_id uuid, p_coverage_id uuid, p_action text,
--                    p_canonical_key text default null,
--                    p_capital text default null, p_franchise text default null)
--   p_action 'confirmar' (associa se p_canonical_key; capital/franquia não
--   nulos substituem) | 'ignorar' | 'acrescentar' (p_coverage_id null; nova,
--   origem mediador, confirmada).
--   -> (coverage_id uuid, canonical_key text|null, capital text|null,
--       franchise text|null, origin text, status text)
--   Erros: request_not_found · wrong_stage · coverage_not_found P0002 ·
--     invalid_action · invalid_input (chave canónica, capital não euro,
--     franquia > 60, confirmar sem chave canónica)
-- get_form_status(p_request_id uuid)   (topo da ficha, "O que falta", 5.2)
--   -> (stage smallint, items_total int, items_accepted int,
--       items_por_rever int, items_pedido_de_novo int, required_total int,
--       required_confirmed int, missing_or_invalid int, conflicts int,
--       read_unconfirmed int, read_unconfirmed_ocr_photo int,
--       client_unconfirmed int, coverages_unassociated int,
--       unresolved_count int, export_count int,
--       last_export_at timestamptz|null)
--   read_unconfirmed (bloqueia a exportação) = campos origem documento com
--   valor e 'a_confirmar' + coberturas lidas reconhecidas 'a_confirmar'.
--   unresolved_count (5.3a) = missing_or_invalid (obrigatórios sem valor fora
--   de conflito + qualquer valor inválido) + conflicts + client_unconfirmed +
--   coverages_unassociated + itens não aceites (exceto cobertos).
-- register_form_export(p_request_id uuid, p_format text,
--                      p_expected_unresolved integer)
--   Chamar ANTES de descarregar o ficheiro gerado. O servidor recalcula.
--   -> (export_id uuid, exported_at timestamptz, unresolved_count integer)
--   Erros: request_not_found · wrong_stage (etapa 1) · invalid_input (formato)
--     · unconfirmed_read_fields P0001 (details = n lidos por confirmar) ·
--     form_changed P0001 (details = pontos por resolver do servidor)
-- Exportações: SELECT direto em form_exports (id, request_id, format,
--   unresolved_count, exported_by, exported_at) para "Exportado em …".
-- get_form_metrics(p_request_id uuid)
--   -> setof (doc_type text, method text, auto_filled bigint,
--             confirmed_unchanged bigint, corrected bigint)
-- Também por SELECT direto (RLS: mediador do escritório, concessão ativa,
-- etapa >= 2): form_fields, form_field_candidates, form_coverages,
-- file_readings, form_exports, request_item_reviews,
-- request_item_review_events.
--
-- ---- Mediador: regras de leitura (do escritório, só rótulos) ---------------
-- create_insurer_rule(p_insurer_key text, p_insurance_type_code text,
--                     p_source_label text, p_target_kind text, p_target_key text)
--   p_insurer_key a-z0-9_ (ex.: 'fidelidade'); p_target_kind 'campo' (chave
--   de form_field_defs do tipo) | 'cobertura' (chave canónica a-z0-9_).
--   O rótulo: 2 a 100 caracteres, com letras, sem forma de valor (mais de 4
--   dígitos, datas, montantes, €, matrícula, IBAN, email). Mesmo rótulo na
--   mesma seguradora e tipo = atualiza o destino.
--   -> (rule_id uuid, insurer_key text, insurance_type_code text,
--       source_label text, target_kind text, target_key text,
--       created_at timestamptz)
--   Erros: not_authorized 42501 (não é mediador com escritório, ou o
--     escritório não tem nenhum cliente com concessão ativa) ·
--     invalid_input · label_looks_like_value 22023
-- delete_insurer_rule(p_rule_id uuid) -> boolean   Erros: rule_not_found P0002
-- list_insurer_rules()
--   -> setof (rule_id, insurer_key, insurance_type_code, source_label,
--             target_kind, target_key, created_by_name, created_at)
--
-- ---- Mediador: etapas (só servidor, atómico) --------------------------------
-- start_review(p_request_id uuid)   2 -> 3 ("Passar a em análise")
--   -> (request_id uuid, stage smallint, review_started_at timestamptz)
--   Erros: request_not_found · stage_changed P0001 (details = etapa atual; a
--     app mostra "O pedido já mudou de estado" e recarrega) ·
--     items_pending P0001 (details = n itens não aceites)
-- mark_sent_to_insurers(p_request_id uuid)   3 -> 4
--   -> (request_id uuid, stage smallint, sent_to_insurers_at timestamptz)
--   Erros: request_not_found · stage_changed · export_required P0001
--   Cada passagem: 1 notificação ao cliente e auditoria 'stage_changed'
--   (from_stage, to_stage) em request_audit.
--
-- ---- Mediador: perfil ---------------------------------------------------------
-- set_my_phone(p_phone text) -> text   (D6; vazio apaga; espaços ignorados)
--   Erros: not_authorized 42501 · invalid_phone 22023
--   O próprio lê profiles.phone por SELECT (RLS da 001).
--
-- ---- Notificações novas (sino da 002, sem mudanças nas RPCs) ---------------
--   'itens_pedidos_de_novo' (cliente): "{escritório} pediu de novo {n} itens"
--   'itens_reenviados' (mediadores): "{cliente} enviou de novo {n} itens do
--      pedido de {tipo}"
--   'pedido_em_analise' (cliente): "O seu pedido de {tipo} está em análise"
--   'pedido_enviado_seguradoras' (cliente): "O seu pedido de {tipo} foi
--      enviado às seguradoras"
--   Sem notas, sem dados de saúde. object_type 'request', object_id = pedido.
--
-- ---- 003 alterada (mesmas assinaturas e retornos) --------------------------
-- get_request_responses: files[] ganha 'check_kind' e 'checked_at'; ligações
--   substituídas num novo envio deixam de aparecer (cliente e mediador).
--
-- ---- Admin --------------------------------------------------------------------
-- admin_review_metrics()  -> setof (metric text, dimension text, value bigint)
--   Só contagens agregadas de todos os escritórios; outros papéis 0 linhas.
--   metric: 'campos_preenchidos_auto' | 'campos_confirmados_sem_alteracao' |
--   'campos_corrigidos' (dimension 'doc_type:method') · 'itens_pedidos_de_novo'
--   · 'verificacao' ('outcome:reason:choice') · 'exportacoes' (formato) ·
--   'pedidos_por_etapa' (etapa).
--
-- =============================================================================
-- Notas de desenho
-- =============================================================================
--  * Validada a 01/12 num Postgres 16 local descartável (stub de auth e
--    storage igual ao das features anteriores): 001 a 003c + esta, esta duas
--    vezes sem erro; 004a_isolation_matrix 61 PASS / 0 FAIL; regressão 001
--    66 PASS / 1 RISCO (o de sempre), 001de 15, 002 35, 002b 13, 003 44,
--    003b 11, 003c 15 PASS. NÃO aplicada no projeto. O estado ao vivo NÃO foi
--    lido (MCP do Supabase sem ligação nesta sessão): o lead confirma antes de
--    aplicar que 003c está aplicada e que nada da 004a existe.
--  * Idempotente e numa só transação. Nada destrutivo: colunas novas nullable
--    (profiles.phone; request_files.check_kind/checked_at/superseded_at;
--    request_audit.from_stage/to_stage/item_count); CHECK de
--    request_audit.action alargado (superconjunto); funções da 003/003c
--    recriadas com a MESMA assinatura e retorno; a política de SELECT do
--    mediador em request_files recriada com a condição a mais
--    "superseded_at is null". Nenhum DROP de tabela, coluna ou dado.
--  * Itens reabertos: a etapa fica 2 (decisão 2). Os triggers da 003 passam a
--    aceitar escrita do cliente na etapa 2 só em itens reabertos; ligações
--    enviadas continuam a não se apagar.
--  * Ficha: valores resolvidos no servidor a partir dos candidatos (um por
--    ficheiro/item e campo). Nunca se guarda texto bruto do OCR nem recortes:
--    só o valor, o rótulo lido (<= 100) e a caixa (4 números 0..1).
--  * Escrita só por RPC SECURITY DEFINER; tabelas novas só com SELECT para
--    authenticated e RLS. Visibilidade do mediador = destino do seu escritório,
--    concessão ATIVA e etapa >= 2, avaliada em cada consulta (retirada: 0
--    linhas de imediato). Cliente: nunca vê a ficha; só lê o estado e o motivo
--    dos SEUS itens reabertos e os seus rascunhos. Admin: só agregados.
-- =============================================================================

begin;

-- -----------------------------------------------------------------------------
-- 1. Colunas novas em tabelas existentes (aditivo)
-- -----------------------------------------------------------------------------
alter table public.profiles add column if not exists phone text;
do $$
begin
  if not exists (select 1 from pg_constraint where conrelid = 'public.profiles'::regclass
                 and conname = 'profiles_phone_check') then
    alter table public.profiles add constraint profiles_phone_check
      check (phone is null or phone ~ '^\+?[0-9]{9,15}$');
  end if;
end;
$$;

alter table public.request_files add column if not exists check_kind text;
alter table public.request_files add column if not exists checked_at timestamptz;
alter table public.request_files add column if not exists superseded_at timestamptz;
do $$
begin
  if not exists (select 1 from pg_constraint where conrelid = 'public.request_files'::regclass
                 and conname = 'request_files_check_kind_check') then
    alter table public.request_files add constraint request_files_check_kind_check
      check ((check_kind is null) = (checked_at is null)
             and (check_kind is null or check_kind in ('desfocada', 'escura', 'clara', 'cortada',
                                                       'tipo_incerto', 'lado_incerto', 'mrz_ilegivel',
                                                       'cc_falta_verso', 'cc_falta_frente', 'campos_em_falta',
                                                       'verificacao_nao_correu')));
  end if;
end;
$$;

alter table public.request_audit add column if not exists from_stage smallint;
alter table public.request_audit add column if not exists to_stage smallint;
alter table public.request_audit add column if not exists item_count integer;
alter table public.request_audit drop constraint if exists request_audit_action_check;
alter table public.request_audit add constraint request_audit_action_check
  check (action in ('created', 'submitted', 'file_removed', 'items_reopened', 'resubmitted', 'stage_changed'));

-- -----------------------------------------------------------------------------
-- 2. Tabelas novas
-- -----------------------------------------------------------------------------

-- 2.1 Revisão por item (sem linha = por rever)
create table if not exists public.request_item_reviews (
  request_item_id  uuid primary key references public.request_items (id) on delete restrict,
  request_id       uuid not null references public.requests (id) on delete restrict,
  status           text not null check (status in ('por_rever', 'aceite', 'pedido_de_novo')),
  note             text check (note is null or (char_length(note) between 1 and 500 and btrim(note) <> '')),
  reopened_at      timestamptz,
  round            smallint not null default 0 check (round >= 0),
  decided_by       uuid references public.profiles (id) on delete set null,
  decided_at       timestamptz not null default now(),
  created_at       timestamptz not null default now(),
  check ((status = 'pedido_de_novo') = (note is not null)),
  check (reopened_at is null or status = 'pedido_de_novo')
);
create index if not exists request_item_reviews_request_idx on public.request_item_reviews (request_id);

-- 2.2 Histórico da revisão (só INSERT; a nota fica para sempre)
create table if not exists public.request_item_review_events (
  id               bigint generated always as identity primary key,
  request_id       uuid not null,
  request_item_id  uuid not null,
  action           text not null check (action in ('aceite', 'voltar_a_rever', 'pedido_de_novo', 'nao_pedir',
                                                   'reaberto', 'reenviado')),
  note             text check (note is null or char_length(note) <= 500),
  actor_id         uuid,
  created_at       timestamptz not null default now()
);
create index if not exists request_item_review_events_item_idx on public.request_item_review_events (request_item_id, created_at);
create index if not exists request_item_review_events_request_idx on public.request_item_review_events (request_id);

-- 2.3 Rascunho da resposta de um item Dado reaberto (só o cliente)
create table if not exists public.request_item_answer_drafts (
  request_item_id  uuid primary key references public.request_items (id) on delete restrict,
  request_id       uuid not null references public.requests (id) on delete restrict,
  text_value       text not null check (char_length(text_value) between 1 and 1000 and btrim(text_value) <> ''),
  created_at       timestamptz not null default now(),
  updated_at       timestamptz not null default now()
);
create index if not exists request_item_answer_drafts_request_idx on public.request_item_answer_drafts (request_id);

-- 2.4 Métrica da verificação no envio (só contagens; sem leitura direta)
create table if not exists public.upload_check_counts (
  request_id  uuid not null references public.requests (id) on delete restrict,
  outcome     text not null check (outcome in ('aviso', 'bloqueio', 'confirmacao')),
  reason      text not null check (reason ~ '^[a-z][a-z0-9_]{1,49}$'),
  choice      text not null check (choice in ('carregar_outra', 'manter', 'falar_mediador',
                                              'rever_documentos', 'enviar_assim')),
  count       integer not null default 0 check (count between 0 and 1000),
  updated_at  timestamptz not null default now(),
  primary key (request_id, outcome, reason, choice)
);

-- 2.5 Catálogo de campos da ficha (chaves estáveis)
create table if not exists public.form_field_defs (
  field_key            text primary key check (field_key ~ '^[a-z][a-z0-9_]*\.[a-z][a-z0-9_]*$' and char_length(field_key) <= 80),
  block                text not null check (block in ('tomador', 'seguro', 'especificos')),
  insurance_type_code  text references public.insurance_types (code) on delete restrict,
  label                text not null check (char_length(label) between 1 and 120),
  required             boolean not null default false,
  validator            text check (validator is null or validator in ('nif', 'date', 'euro', 'decimal', 'int', 'year',
                                                                     'matricula', 'vin', 'sim_nao', 'email', 'phone')),
  max_len              integer not null default 500 check (max_len in (500, 1000)),
  mediator_only        boolean not null default false,
  position             smallint not null check (position between 1 and 999)
);
comment on table public.form_field_defs is
  '004a: campos da ficha por tipo (null = todos). Chave estável (não é o rótulo). Editável em dados.';

-- 2.6 Campos da ficha
create table if not exists public.form_fields (
  id               uuid primary key default gen_random_uuid(),
  request_id       uuid not null references public.requests (id) on delete restrict,
  field_key        text not null check (field_key ~ '^[a-z][a-z0-9_]*\.[a-z][a-z0-9_]*$' and char_length(field_key) <= 80),
  value            text check (value is null or (char_length(value) between 1 and 1000)),
  value_valid      boolean,
  origin           text check (origin is null or origin in ('documento', 'cliente', 'mediador', 'ia')),
  status           text not null default 'a_confirmar' check (status in ('a_confirmar', 'confirmado')),
  source_method    text check (source_method is null or source_method in ('pdf_text', 'ocr_mrz', 'ocr_photo', 'client', 'mediator')),
  source_doc_type  text check (source_doc_type is null or source_doc_type ~ '^[a-z][a-z0-9_]{1,49}$'),
  source_file_id   uuid references public.client_files (id) on delete restrict,
  source_item_id   uuid references public.request_items (id) on delete restrict,
  source_page      smallint check (source_page is null or source_page between 1 and 999),
  box_x            real, box_y real, box_w real, box_h real,
  source_label     text check (source_label is null or (char_length(source_label) between 1 and 100)),
  chosen           boolean not null default false,
  in_conflict      boolean not null default false,
  auto_filled      boolean not null default false,
  auto_doc_type    text check (auto_doc_type is null or auto_doc_type ~ '^[a-z][a-z0-9_]{1,49}$'),
  auto_method      text check (auto_method is null or auto_method in ('pdf_text', 'ocr_mrz', 'ocr_photo')),
  confirmed_by     uuid references public.profiles (id) on delete set null,
  confirmed_at     timestamptz,
  updated_by       uuid references public.profiles (id) on delete set null,
  created_at       timestamptz not null default now(),
  updated_at       timestamptz not null default now(),
  unique (request_id, field_key),
  check (num_nonnulls(box_x, box_y, box_w, box_h) in (0, 4)),
  check (box_x is null or (box_x between 0 and 1 and box_y between 0 and 1 and box_w > 0 and box_h > 0
                           and box_x + box_w <= 1.0001 and box_y + box_h <= 1.0001)),
  check (value is not null or origin is null or origin = 'mediador'),
  check (origin is null or source_method is not null),
  check (origin is distinct from 'documento' or source_method in ('pdf_text', 'ocr_mrz', 'ocr_photo')),
  check (origin is distinct from 'cliente' or source_method = 'client'),
  check (origin is distinct from 'mediador' or source_method = 'mediator')
);

-- 2.7 Candidatos (um por campo e fonte: ficheiro para documento, item para cliente)
create table if not exists public.form_field_candidates (
  id               uuid primary key default gen_random_uuid(),
  field_id         uuid not null references public.form_fields (id) on delete restrict,
  request_id       uuid not null references public.requests (id) on delete restrict,
  value            text not null check (char_length(value) between 1 and 1000),
  is_valid         boolean not null,
  origin           text not null check (origin in ('documento', 'cliente')),
  source_method    text not null check (source_method in ('pdf_text', 'ocr_mrz', 'ocr_photo', 'client')),
  source_doc_type  text check (source_doc_type is null or source_doc_type ~ '^[a-z][a-z0-9_]{1,49}$'),
  source_file_id   uuid references public.client_files (id) on delete restrict,
  source_item_id   uuid references public.request_items (id) on delete restrict,
  source_page      smallint check (source_page is null or source_page between 1 and 999),
  box_x            real, box_y real, box_w real, box_h real,
  source_label     text check (source_label is null or (char_length(source_label) between 1 and 100)),
  created_at       timestamptz not null default now(),
  unique nulls not distinct (field_id, origin, source_file_id, source_item_id),
  check (num_nonnulls(box_x, box_y, box_w, box_h) in (0, 4)),
  check (box_x is null or (box_x between 0 and 1 and box_y between 0 and 1 and box_w > 0 and box_h > 0
                           and box_x + box_w <= 1.0001 and box_y + box_h <= 1.0001)),
  check ((origin = 'documento') = (source_file_id is not null and source_page is not null
                                    and source_method in ('pdf_text', 'ocr_mrz', 'ocr_photo'))),
  check ((origin = 'cliente') = (source_item_id is not null and source_file_id is null and source_method = 'client'))
);
create index if not exists form_field_candidates_field_idx on public.form_field_candidates (field_id);
create index if not exists form_field_candidates_file_idx on public.form_field_candidates (request_id, source_file_id);

-- 2.8 Coberturas
create table if not exists public.form_coverages (
  id               uuid primary key default gen_random_uuid(),
  request_id       uuid not null references public.requests (id) on delete restrict,
  canonical_key    text check (canonical_key is null or canonical_key ~ '^[a-z][a-z0-9_]{1,59}$'),
  read_label       text check (read_label is null or (char_length(read_label) between 1 and 200)),
  capital          text check (capital is null or capital ~ '^[0-9]{1,12}(,[0-9]{2})?$'),
  franchise        text check (franchise is null or (char_length(franchise) between 1 and 60)),
  origin           text not null check (origin in ('documento', 'mediador')),
  source_method    text check (source_method is null or source_method in ('pdf_text', 'ocr_mrz', 'ocr_photo')),
  source_file_id   uuid references public.client_files (id) on delete restrict,
  source_page      smallint check (source_page is null or source_page between 1 and 999),
  box_x            real, box_y real, box_w real, box_h real,
  status           text not null default 'a_confirmar' check (status in ('a_confirmar', 'confirmado', 'ignorada')),
  confirmed_by     uuid references public.profiles (id) on delete set null,
  confirmed_at     timestamptz,
  created_at       timestamptz not null default now(),
  updated_at       timestamptz not null default now(),
  check (canonical_key is not null or read_label is not null),
  check ((origin = 'documento') = (source_file_id is not null)),
  check (num_nonnulls(box_x, box_y, box_w, box_h) in (0, 4)),
  check (box_x is null or (box_x between 0 and 1 and box_y between 0 and 1 and box_w > 0 and box_h > 0
                           and box_x + box_w <= 1.0001 and box_y + box_h <= 1.0001))
);
create index if not exists form_coverages_request_idx on public.form_coverages (request_id, created_at);

-- 2.9 Estado da leitura por ficheiro (sem valores)
create table if not exists public.file_readings (
  request_id   uuid not null references public.requests (id) on delete restrict,
  file_id      uuid not null references public.client_files (id) on delete restrict,
  status       text not null check (status in ('lido', 'falhou', 'ilegivel', 'saude', 'sem_leitura')),
  doc_type     text check (doc_type is null or doc_type ~ '^[a-z][a-z0-9_]{1,49}$'),
  method       text check (method is null or method in ('pdf_text', 'ocr_mrz', 'ocr_photo')),
  field_count  smallint not null default 0 check (field_count between 0 and 200),
  read_by      uuid references public.profiles (id) on delete set null,
  read_at      timestamptz not null default now(),
  primary key (request_id, file_id)
);

-- 2.10 Regras de leitura do escritório (só rótulos; nada do cliente)
create table if not exists public.insurer_rules (
  id                   uuid primary key default gen_random_uuid(),
  office_id            uuid not null references public.offices (id) on delete restrict,
  insurer_key          text not null check (insurer_key ~ '^[a-z][a-z0-9_]{1,49}$'),
  insurance_type_code  text not null references public.insurance_types (code) on delete restrict,
  source_label         text not null check (char_length(source_label) between 2 and 100),
  target_kind          text not null check (target_kind in ('campo', 'cobertura')),
  target_key           text not null check (char_length(target_key) <= 80
                                            and target_key ~ '^[a-z][a-z0-9_]*(\.[a-z][a-z0-9_]*)?$'),
  created_by           uuid references public.profiles (id) on delete set null,
  created_at           timestamptz not null default now()
);
create unique index if not exists insurer_rules_label_uidx
  on public.insurer_rules (office_id, insurer_key, insurance_type_code, lower(source_label));

-- 2.11 Exportações (auditoria sem conteúdo; só INSERT)
create table if not exists public.form_exports (
  id                uuid primary key default gen_random_uuid(),
  request_id        uuid not null references public.requests (id) on delete restrict,
  office_id         uuid not null references public.offices (id) on delete restrict,
  format            text not null check (format in ('pdf', 'xlsx')),
  unresolved_count  integer not null check (unresolved_count >= 0),
  exported_by       uuid,
  exported_at       timestamptz not null default now()
);
create index if not exists form_exports_request_idx on public.form_exports (request_id, exported_at desc);

-- -----------------------------------------------------------------------------
-- 3. Catálogo de campos (seed; ON CONFLICT DO NOTHING)
-- -----------------------------------------------------------------------------
insert into public.form_field_defs (field_key, block, insurance_type_code, label, required, validator, max_len, mediator_only, position)
values
  ('tomador.nome_completo',    'tomador', null, 'Nome completo', true, null, 500, false, 101),
  ('tomador.sexo',             'tomador', null, 'Sexo', false, null, 500, false, 102),
  ('tomador.nacionalidade',    'tomador', null, 'Nacionalidade', false, null, 500, false, 103),
  ('tomador.nif',              'tomador', null, 'NIF', true, 'nif', 500, false, 104),
  ('tomador.data_nascimento',  'tomador', null, 'Data de nascimento', true, 'date', 500, false, 105),
  ('tomador.morada',           'tomador', null, 'Morada', true, null, 500, false, 106),
  ('tomador.doc_numero',       'tomador', null, 'N.º do documento de identificação', false, null, 500, false, 107),
  ('tomador.doc_validade',     'tomador', null, 'Validade do documento', false, 'date', 500, false, 108),
  ('tomador.seguranca_social', 'tomador', null, 'N.º de Segurança Social', false, null, 500, false, 109),
  ('tomador.utente_saude',     'tomador', null, 'N.º de utente de saúde', false, null, 500, false, 110),
  ('tomador.email',            'tomador', null, 'Email', false, 'email', 500, false, 111),
  ('tomador.telefone',         'tomador', null, 'Telefone', false, 'phone', 500, false, 112),
  ('seguro.data_inicio_pretendida', 'seguro', null, 'Data de início pretendida', false, 'date', 500, false, 201),
  ('apolice.seguradora',       'seguro', null, 'Seguradora atual', false, null, 500, false, 211),
  ('apolice.numero',           'seguro', null, 'N.º da apólice atual', false, null, 500, false, 212),
  ('apolice.data_inicio',      'seguro', null, 'Início da apólice atual', false, 'date', 500, false, 213),
  ('apolice.data_fim',         'seguro', null, 'Fim da apólice atual', false, 'date', 500, false, 214),
  ('apolice.premio',           'seguro', null, 'Prémio da apólice atual', false, 'euro', 500, false, 215),
  ('seguro.observacoes',       'seguro', null, 'Observações', false, null, 1000, false, 299),
  -- Automóvel
  ('veiculo.matricula',        'especificos', 'automovel', 'Matrícula', true, 'matricula', 500, false, 301),
  ('veiculo.vin',              'especificos', 'automovel', 'VIN', false, 'vin', 500, false, 302),
  ('veiculo.marca_modelo',     'especificos', 'automovel', 'Marca e modelo', true, null, 500, false, 303),
  ('veiculo.data_matricula',   'especificos', 'automovel', 'Data da matrícula', true, 'date', 500, false, 304),
  ('carta.numero',             'especificos', 'automovel', 'N.º da carta de condução', true, null, 500, false, 311),
  ('carta.data_emissao',       'especificos', 'automovel', 'Data da carta de condução', true, 'date', 500, false, 312),
  ('carta.validade',           'especificos', 'automovel', 'Validade da carta de condução', false, 'date', 500, false, 313),
  ('carta.data_categoria_b',   'especificos', 'automovel', 'Data da 1.ª emissão da categoria B', false, 'date', 500, false, 314),
  ('sinistralidade.seguradora_anterior', 'especificos', 'automovel', 'Seguradora anterior', false, null, 500, false, 321),
  ('sinistralidade.anos_sem_sinistros',  'especificos', 'automovel', 'Anos sem sinistros', false, 'int', 500, false, 322),
  ('sinistralidade.sinistros_culpa',     'especificos', 'automovel', 'Sinistros com culpa', false, 'int', 500, false, 323),
  ('sinistralidade.data_emissao',        'especificos', 'automovel', 'Data da declaração de sinistralidade', false, 'date', 500, false, 324),
  ('automovel.coberturas_pretendidas',   'especificos', 'automovel', 'Coberturas pretendidas', true, null, 1000, false, 331),
  ('automovel.franquias',                'especificos', 'automovel', 'Franquias (danos próprios)', false, null, 500, false, 332),
  ('condutor.diferente_tomador',         'especificos', 'automovel', 'Condutor diferente do tomador', false, 'sim_nao', 500, false, 341),
  ('condutor.nome',                      'especificos', 'automovel', 'Nome do condutor', false, null, 500, false, 342),
  ('condutor.data_nascimento',           'especificos', 'automovel', 'Data de nascimento do condutor', false, 'date', 500, false, 343),
  ('condutor.carta_numero',              'especificos', 'automovel', 'N.º da carta do condutor', false, null, 500, false, 344),
  -- Multirriscos Habitação
  ('imovel.morada_risco',      'especificos', 'multirriscos_habitacao', 'Morada do risco', true, null, 500, false, 401),
  ('imovel.area_m2',           'especificos', 'multirriscos_habitacao', 'Área (m²)', true, 'decimal', 500, false, 402),
  ('imovel.assoalhadas',       'especificos', 'multirriscos_habitacao', 'N.º de assoalhadas', false, 'int', 500, false, 403),
  ('imovel.wc',                'especificos', 'multirriscos_habitacao', 'N.º de WC', false, 'int', 500, false, 404),
  ('imovel.ano_construcao',    'especificos', 'multirriscos_habitacao', 'Ano de construção', true, 'year', 500, false, 405),
  ('imovel.ano_obras',         'especificos', 'multirriscos_habitacao', 'Ano das obras', false, 'year', 500, false, 406),
  ('imovel.artigo_matricial',  'especificos', 'multirriscos_habitacao', 'Artigo matricial', false, null, 500, false, 407),
  ('imovel.capital_edificio',  'especificos', 'multirriscos_habitacao', 'Capital do edifício', true, 'euro', 500, false, 408),
  ('imovel.capital_recheio',   'especificos', 'multirriscos_habitacao', 'Capital do recheio', true, 'euro', 500, false, 409),
  -- Vida
  ('vida.capital',             'especificos', 'vida', 'Capital seguro ou em dívida', true, 'euro', 500, false, 501),
  ('vida.profissao',           'especificos', 'vida', 'Profissão', true, null, 500, false, 502),
  ('vida.prazo_anos',          'especificos', 'vida', 'Prazo (anos)', true, 'int', 500, false, 503),
  ('vida.fumador',             'especificos', 'vida', 'Fumador', false, 'sim_nao', 500, false, 504),
  ('vida.nota_saude',          'especificos', 'vida', 'Nota de saúde', false, null, 1000, true, 505)
on conflict (field_key) do nothing;

-- -----------------------------------------------------------------------------
-- 4. Auxiliares em private
-- -----------------------------------------------------------------------------

-- 4.1 Valor válido para um validador (null = sem valor; sem validador = true)
create or replace function private.value_is_valid(p_validator text, p_value text)
returns boolean
language plpgsql stable set search_path = ''
as $$
declare
  v_sum  integer := 0;
  v_chk  integer;
  v_date date;
  i      integer;
begin
  if p_value is null then return null; end if;
  if p_validator is null then return true; end if;
  case p_validator
    when 'nif' then
      if p_value !~ '^[0-9]{9}$' then return false; end if;
      for i in 1..8 loop
        v_sum := v_sum + substr(p_value, i, 1)::integer * (10 - i);
      end loop;
      v_chk := 11 - (v_sum % 11);
      if v_chk >= 10 then v_chk := 0; end if;
      return v_chk = substr(p_value, 9, 1)::integer;
    when 'date' then
      if p_value !~ '^[0-9]{2}/[0-9]{2}/[0-9]{4}$' then return false; end if;
      begin
        v_date := make_date(substr(p_value, 7, 4)::integer, substr(p_value, 4, 2)::integer, substr(p_value, 1, 2)::integer);
      exception when others then
        return false;
      end;
      return extract(year from v_date) between 1900 and 2100;
    when 'euro' then return p_value ~ '^[0-9]{1,12}(,[0-9]{2})?$';
    when 'decimal' then return p_value ~ '^[0-9]{1,9}(,[0-9]{1,2})?$';
    when 'int' then return p_value ~ '^[0-9]{1,6}$';
    when 'year' then
      return p_value ~ '^[0-9]{4}$'
         and p_value::integer between 1800 and extract(year from now())::integer + 1;
    when 'matricula' then
      return p_value ~ '^([A-Z]{2}-[0-9]{2}-[0-9]{2}|[0-9]{2}-[0-9]{2}-[A-Z]{2}|[0-9]{2}-[A-Z]{2}-[0-9]{2}|[A-Z]{2}-[0-9]{2}-[A-Z]{2})$';
    when 'vin' then return p_value ~ '^[A-HJ-NPR-Z0-9]{17}$';
    when 'sim_nao' then return p_value in ('sim', 'nao');
    when 'email' then return p_value ~ '^[^@[:space:]]+@[^@[:space:]]+\.[^@[:space:]]+$' and char_length(p_value) <= 320;
    when 'phone' then return p_value ~ '^\+?[0-9]{9,15}$';
    else return false;
  end case;
end;
$$;

-- 4.2 Normalização para comparar valores (só para decidir conflitos)
create or replace function private.norm_value(p_value text)
returns text
language sql immutable set search_path = ''
as $$
  select lower(regexp_replace(btrim(p_value), '[[:space:]]+', ' ', 'g'));
$$;

-- 4.3 Rótulo com forma de valor (NIF, IBAN, datas, montantes, matrícula, email)
create or replace function private.label_looks_like_value(p_label text)
returns boolean
language sql immutable set search_path = ''
as $$
  select char_length(regexp_replace(p_label, '[^0-9]', '', 'g')) > 4
      or p_label ~ '[0-9]{1,2}[[:space:]]*[/.-][[:space:]]*[0-9]{1,2}[[:space:]]*[/.-][[:space:]]*[0-9]{2,4}'
      or p_label ~ '€'
      or p_label ~* '[0-9][[:space:]]*eur'
      or p_label ~ '[0-9][.,][0-9]{2}([^0-9]|$)'
      or (p_label ~* '(^|[^a-z0-9])[a-z0-9]{2}-[a-z0-9]{2}-[a-z0-9]{2}([^a-z0-9]|$)' and p_label ~ '[0-9]')
      or p_label ~ '(^|[^A-Za-z])[A-Z]{2}[0-9]{2}[[:space:]]?[0-9A-Z]{4}'
      or p_label ~ '@';
$$;

-- 4.4 Item reaberto ao cliente (pedido de novo, à espera do cliente)
create or replace function private.item_reopened(p_item uuid)
returns boolean
language sql stable security definer set search_path = ''
as $$
  select exists (select 1 from public.request_item_reviews v
                 where v.request_item_id = p_item and v.status = 'pedido_de_novo' and v.reopened_at is not null);
$$;

-- 4.5 Item com resposta enviada (Documento: ficheiro enviado vivo; Dado: resposta)
create or replace function private.item_answered(p_item uuid)
returns boolean
language sql stable security definer set search_path = ''
as $$
  select case i.kind
           when 'I' then exists (select 1 from public.request_item_answers a where a.request_item_id = i.id)
           else exists (select 1 from public.request_files l
                        where l.request_item_id = i.id and l.sent_at is not null
                          and l.removed_at is null and l.superseded_at is null)
         end
  from public.request_items i where i.id = p_item;
$$;

-- 4.6 Mediador: bloqueia o pedido do seu escritório com concessão ativa.
--     Sem acesso (qualquer motivo) = request_not_found.
create or replace function private.lock_mediator_request(p_request uuid)
returns public.requests
language plpgsql volatile security definer set search_path = ''
as $$
declare
  v_req    public.requests%rowtype;
  v_office uuid;
begin
  if auth.uid() is null or private.my_role() is distinct from 'mediador' then
    raise exception 'request_not_found' using errcode = 'P0002';
  end if;
  v_office := private.my_office_id();
  if v_office is null or p_request is null
     or not exists (select 1 from public.request_recipients r
                    where r.request_id = p_request and r.office_id = v_office) then
    raise exception 'request_not_found' using errcode = 'P0002';
  end if;
  select * into v_req from public.requests q where q.id = p_request for update;
  if not found then
    raise exception 'request_not_found' using errcode = 'P0002';
  end if;
  perform 1 from public.consent_grants g
  where g.client_id = v_req.client_id and g.office_id = v_office and g.status = 'ativa'
  for share;
  if not found then
    raise exception 'request_not_found' using errcode = 'P0002';
  end if;
  return v_req;
end;
$$;

-- 4.7 Informação de uma chave da ficha para um pedido
create or replace function private.form_key_info(p_request uuid, p_key text,
  out ok boolean, out validator text, out max_len integer, out mediator_only boolean, out item_position smallint)
language plpgsql stable security definer set search_path = ''
as $$
declare
  v_type     text;
  v_specific boolean;
begin
  ok := false; validator := null; max_len := 500; mediator_only := false; item_position := null;
  if p_key is null then return; end if;
  select q.insurance_type_code into v_type from public.requests q where q.id = p_request;
  if not found then return; end if;
  if p_key ~ '^pedido\.item_[0-9]{1,3}$' then
    v_specific := exists (select 1 from public.form_field_defs d where d.insurance_type_code = v_type);
    item_position := substring(p_key from '([0-9]+)$')::smallint;
    if not v_specific and exists (select 1 from public.request_items i
                                  where i.request_id = p_request and i.position = item_position and i.kind = 'I') then
      ok := true; max_len := 1000;
    end if;
    return;
  end if;
  select true, d.validator, d.max_len, d.mediator_only into ok, validator, max_len, mediator_only
  from public.form_field_defs d
  where d.field_key = p_key and (d.insurance_type_code is null or d.insurance_type_code = v_type);
  ok := coalesce(ok, false);
  max_len := coalesce(max_len, 500);
  mediator_only := coalesce(mediator_only, false);
end;
$$;

-- 4.8 Linha do campo (cria se não existir)
create or replace function private.form_field_row(p_request uuid, p_key text)
returns uuid
language plpgsql volatile security definer set search_path = ''
as $$
declare
  v_id uuid;
begin
  insert into public.form_fields (request_id, field_key) values (p_request, p_key)
  on conflict (request_id, field_key) do nothing;
  select f.id into v_id from public.form_fields f where f.request_id = p_request and f.field_key = p_key;
  return v_id;
end;
$$;

-- 4.9 Resolve o valor de um campo a partir dos candidatos (não toca em confirmados)
create or replace function private.resolve_form_field(p_field uuid)
returns void
language plpgsql volatile security definer set search_path = ''
as $$
declare
  v_f public.form_fields%rowtype;
  v_c public.form_field_candidates%rowtype;
  v_n integer;
begin
  select * into v_f from public.form_fields f where f.id = p_field for update;
  if not found or v_f.status = 'confirmado' then
    return;
  end if;
  select count(distinct private.norm_value(x.value)) into v_n
  from public.form_field_candidates x
  where x.field_id = p_field and (x.origin = 'cliente' or x.is_valid);

  if v_n = 0 then
    update public.form_fields f
       set value = null, value_valid = null, origin = null, source_method = null, source_doc_type = null,
           source_file_id = null, source_item_id = null, source_page = null,
           box_x = null, box_y = null, box_w = null, box_h = null, source_label = null,
           in_conflict = false, chosen = false, updated_at = now()
     where f.id = p_field;
  elsif v_n = 1 then
    select * into v_c from public.form_field_candidates x
    where x.field_id = p_field and (x.origin = 'cliente' or x.is_valid)
    order by (x.origin = 'documento') desc,
             case x.source_method when 'ocr_mrz' then 0 when 'pdf_text' then 1 when 'ocr_photo' then 2 else 3 end,
             x.created_at, x.id
    limit 1;
    update public.form_fields f
       set value = v_c.value, value_valid = v_c.is_valid, origin = v_c.origin, source_method = v_c.source_method,
           source_doc_type = v_c.source_doc_type, source_file_id = v_c.source_file_id,
           source_item_id = v_c.source_item_id, source_page = v_c.source_page,
           box_x = v_c.box_x, box_y = v_c.box_y, box_w = v_c.box_w, box_h = v_c.box_h,
           source_label = v_c.source_label, in_conflict = false, chosen = false,
           auto_doc_type = case when not f.auto_filled and v_c.origin = 'documento' then v_c.source_doc_type else f.auto_doc_type end,
           auto_method = case when not f.auto_filled and v_c.origin = 'documento' then v_c.source_method else f.auto_method end,
           auto_filled = f.auto_filled or v_c.origin = 'documento',
           updated_at = now()
     where f.id = p_field;
  else
    update public.form_fields f
       set value = null, value_valid = null, origin = null, source_method = null, source_doc_type = null,
           source_file_id = null, source_item_id = null, source_page = null,
           box_x = null, box_y = null, box_w = null, box_h = null, source_label = null,
           in_conflict = true, chosen = false, updated_at = now()
     where f.id = p_field;
  end if;
end;
$$;

-- 4.10 Caixa {x,y,w,h} em fração da página -> 4 números (ou null)
create or replace function private.parse_box(p_box jsonb)
returns real[]
language plpgsql immutable set search_path = ''
as $$
declare
  v real[];
begin
  if p_box is null or jsonb_typeof(p_box) = 'null' then return null; end if;
  if jsonb_typeof(p_box) <> 'object'
     or jsonb_typeof(p_box -> 'x') is distinct from 'number' or jsonb_typeof(p_box -> 'y') is distinct from 'number'
     or jsonb_typeof(p_box -> 'w') is distinct from 'number' or jsonb_typeof(p_box -> 'h') is distinct from 'number'
     or (select count(*) from jsonb_object_keys(p_box)) <> 4 then
    raise exception 'invalid_box';
  end if;
  v := array[(p_box ->> 'x')::real, (p_box ->> 'y')::real, (p_box ->> 'w')::real, (p_box ->> 'h')::real];
  if not (v[1] between 0 and 1 and v[2] between 0 and 1 and v[3] > 0 and v[4] > 0
          and v[1] + v[3] <= 1.0001 and v[2] + v[4] <= 1.0001) then
    raise exception 'invalid_box';
  end if;
  return v;
end;
$$;

-- 4.11 Contagens da ficha (base de get_form_status e da exportação)
create or replace function private.form_counts(p_request uuid)
returns table (items_total integer, items_accepted integer, items_por_rever integer, items_pedido_de_novo integer,
               required_total integer, required_confirmed integer, missing_or_invalid integer, conflicts integer,
               read_unconfirmed integer, read_unconfirmed_ocr_photo integer, client_unconfirmed integer,
               coverages_unassociated integer, unresolved_count integer)
language sql stable security definer set search_path = ''
as $$
  with q as (
    select r.id, r.insurance_type_code, coalesce(s.used_policy_conditions, false) as covered
    from public.requests r left join public.request_submissions s on s.request_id = r.id
    where r.id = p_request
  ),
  it as (
    select coalesce(v.status, 'por_rever') as st
    from q join public.request_items i on i.request_id = q.id
    left join public.request_item_reviews v on v.request_item_id = i.id
    where not (q.covered and i.kind = 'D')
  ),
  req as (
    select d.field_key from q join public.form_field_defs d
      on d.required and (d.insurance_type_code is null or d.insurance_type_code = q.insurance_type_code)
  ),
  ff as (select f.* from public.form_fields f where f.request_id = p_request),
  cv as (select c.* from public.form_coverages c where c.request_id = p_request),
  n as (
    select
      (select count(*) from it)::integer as items_total,
      (select count(*) from it where st = 'aceite')::integer as items_accepted,
      (select count(*) from it where st = 'por_rever')::integer as items_por_rever,
      (select count(*) from it where st = 'pedido_de_novo')::integer as items_pedido_de_novo,
      (select count(*) from req)::integer as required_total,
      (select count(*) from req join ff on ff.field_key = req.field_key
        where ff.value is not null and ff.value_valid is not false and ff.status = 'confirmado')::integer as required_confirmed,
      ((select count(*) from req left join ff on ff.field_key = req.field_key
         where ff.id is null or (not ff.in_conflict and ff.value is null))
       + (select count(*) from ff where ff.value is not null and ff.value_valid = false))::integer as missing_or_invalid,
      (select count(*) from ff where ff.in_conflict and ff.status = 'a_confirmar')::integer as conflicts,
      ((select count(*) from ff where ff.origin = 'documento' and ff.status = 'a_confirmar' and ff.value is not null)
       + (select count(*) from cv where cv.origin = 'documento' and cv.status = 'a_confirmar'
                                    and cv.canonical_key is not null))::integer as read_unconfirmed,
      (select count(*) from ff where ff.origin = 'documento' and ff.status = 'a_confirmar' and ff.value is not null
                                 and ff.source_method = 'ocr_photo')::integer as read_unconfirmed_ocr_photo,
      (select count(*) from ff where ff.origin = 'cliente' and ff.status = 'a_confirmar' and ff.value is not null
                                 and ff.value_valid is not false)::integer as client_unconfirmed,
      (select count(*) from cv where cv.status = 'a_confirmar' and cv.canonical_key is null)::integer as coverages_unassociated
    from q
  )
  select n.items_total, n.items_accepted, n.items_por_rever, n.items_pedido_de_novo, n.required_total,
         n.required_confirmed, n.missing_or_invalid, n.conflicts, n.read_unconfirmed, n.read_unconfirmed_ocr_photo,
         n.client_unconfirmed, n.coverages_unassociated,
         (n.missing_or_invalid + n.conflicts + n.client_unconfirmed + n.coverages_unassociated
          + (n.items_total - n.items_accepted))::integer
  from n;
$$;

-- 4.12 Retira da ficha o que veio de ficheiros (candidatos, coberturas por
--      confirmar, leituras) e recalcula os campos afetados
create or replace function private.drop_file_readings(p_request uuid, p_files uuid[])
returns void
language plpgsql volatile security definer set search_path = ''
as $$
declare
  v_ids uuid[];
  v_id  uuid;
begin
  if p_files is null or cardinality(p_files) = 0 then return; end if;
  with d as (
    delete from public.form_field_candidates x
    where x.request_id = p_request and x.source_file_id = any (p_files)
    returning x.field_id
  )
  select array_agg(distinct d.field_id) into v_ids from d;
  delete from public.form_coverages c
  where c.request_id = p_request and c.source_file_id = any (p_files)
    and c.origin = 'documento' and c.status = 'a_confirmar';
  delete from public.file_readings r where r.request_id = p_request and r.file_id = any (p_files);
  foreach v_id in array coalesce(v_ids, '{}') loop
    perform private.resolve_form_field(v_id);
  end loop;
end;
$$;

revoke execute on all functions in schema private from public, anon;
grant execute on function private.item_reopened(uuid) to authenticated;  -- (não usada em políticas; inofensiva)
revoke execute on function
  private.value_is_valid(text, text), private.norm_value(text), private.label_looks_like_value(text),
  private.item_reopened(uuid), private.item_answered(uuid), private.lock_mediator_request(uuid),
  private.form_key_info(uuid, text), private.form_field_row(uuid, text), private.resolve_form_field(uuid),
  private.parse_box(jsonb), private.form_counts(uuid), private.drop_file_readings(uuid, uuid[])
  from authenticated;

-- -----------------------------------------------------------------------------
-- 5. Triggers
-- -----------------------------------------------------------------------------

-- 5.1 Ligações (substitui a função da 003): criar/apagar na etapa 1 ou, depois,
--     só ligações por enviar de itens reabertos. sent_at, removed_at e
--     superseded_at carimbam-se uma vez; a marca de aviso só por enviar.
create or replace function public.trg_request_files_guard()
returns trigger
language plpgsql set search_path = ''
as $$
declare
  v_stage smallint;
begin
  if tg_op = 'INSERT' then
    select q.stage into v_stage from public.requests q where q.id = new.request_id;
    if v_stage is distinct from 1
       and not (new.request_item_id is not null and private.item_reopened(new.request_item_id)) then
      raise exception 'O pedido já foi enviado' using errcode = '42501';
    end if;
    if new.request_item_id is not null and not exists (
         select 1 from public.request_items i
         where i.id = new.request_item_id and i.request_id = new.request_id and i.kind = 'D') then
      raise exception 'Item inválido para ficheiros' using errcode = '42501';
    end if;
    if not exists (select 1 from public.client_files f join public.requests q on q.client_id = f.client_id
                   where f.id = new.file_id and q.id = new.request_id and f.deleted_at is null) then
      raise exception 'O ficheiro não é do titular do pedido' using errcode = '42501';
    end if;
    new.created_at := now();
    new.sent_at := null;
    new.removed_at := null;
    new.superseded_at := null;
    new.check_kind := null;
    new.checked_at := null;
    return new;
  elsif tg_op = 'UPDATE' then
    if new.id <> old.id or new.request_id <> old.request_id
       or new.request_item_id is distinct from old.request_item_id or new.target <> old.target
       or new.file_id <> old.file_id or new.from_archive <> old.from_archive
       or new.created_at <> old.created_at
       or (old.sent_at is not null and new.sent_at is distinct from old.sent_at)
       or (old.removed_at is not null and new.removed_at is distinct from old.removed_at)
       or (new.removed_at is null and old.removed_at is not null)
       or (old.superseded_at is not null and new.superseded_at is distinct from old.superseded_at)
       or (new.superseded_at is not null and new.sent_at is null)
       or (old.sent_at is not null and (new.check_kind is distinct from old.check_kind
                                        or new.checked_at is distinct from old.checked_at)) then
      raise exception 'Ligação de ficheiro não alterável' using errcode = '42501';
    end if;
    return new;
  else
    select q.stage into v_stage from public.requests q where q.id = old.request_id;
    if v_stage is distinct from 1
       and not (old.sent_at is null and old.request_item_id is not null and private.item_reopened(old.request_item_id)) then
      raise exception 'Ficheiros de um pedido enviado não se desligam' using errcode = '42501';
    end if;
    return old;
  end if;
end;
$$;

-- 5.2 Respostas (substitui a função da 003): etapa 1, ou item reaberto
create or replace function public.trg_request_item_answers_guard()
returns trigger
language plpgsql set search_path = ''
as $$
declare
  v_stage smallint;
  v_item  uuid := case when tg_op = 'DELETE' then old.request_item_id else new.request_item_id end;
begin
  select q.stage into v_stage from public.requests q
  where q.id = case when tg_op = 'DELETE' then old.request_id else new.request_id end;
  if v_stage is distinct from 1 and not private.item_reopened(v_item) then
    raise exception 'As respostas de um pedido enviado não se alteram' using errcode = '42501';
  end if;
  if tg_op = 'DELETE' then
    return old;
  end if;
  if tg_op = 'UPDATE' and (new.request_item_id <> old.request_item_id or new.request_id <> old.request_id
                           or new.created_at <> old.created_at) then
    raise exception 'Resposta não alterável' using errcode = '42501';
  end if;
  if not exists (select 1 from public.request_items i
                 where i.id = new.request_item_id and i.request_id = new.request_id and i.kind = 'I') then
    raise exception 'Item inválido para resposta' using errcode = '42501';
  end if;
  if tg_op = 'INSERT' then
    new.created_at := now();
  end if;
  new.updated_at := now();
  return new;
end;
$$;

-- 5.3 Rascunhos: só em itens Dado reabertos
create or replace function public.trg_answer_drafts_guard()
returns trigger
language plpgsql set search_path = ''
as $$
begin
  if tg_op = 'DELETE' then
    return old;
  end if;
  if not private.item_reopened(new.request_item_id)
     or not exists (select 1 from public.request_items i
                    where i.id = new.request_item_id and i.request_id = new.request_id and i.kind = 'I') then
    raise exception 'Só itens Dado reabertos têm rascunho' using errcode = '42501';
  end if;
  if tg_op = 'UPDATE' and (new.request_item_id <> old.request_item_id or new.request_id <> old.request_id) then
    raise exception 'Rascunho não alterável' using errcode = '42501';
  end if;
  if tg_op = 'INSERT' then new.created_at := now(); end if;
  new.updated_at := now();
  return new;
end;
$$;
drop trigger if exists request_item_answer_drafts_guard on public.request_item_answer_drafts;
create trigger request_item_answer_drafts_guard
  before insert or update or delete on public.request_item_answer_drafts
  for each row execute function public.trg_answer_drafts_guard();

-- 5.4 Ficha: origem 'ia' recusada até à 004b (vale também para o service role)
create or replace function public.trg_form_no_ia()
returns trigger
language plpgsql set search_path = ''
as $$
begin
  if new.origin = 'ia' then
    raise exception 'A origem ia ainda não é aceite (004b)' using errcode = '42501';
  end if;
  return new;
end;
$$;
drop trigger if exists form_fields_no_ia on public.form_fields;
create trigger form_fields_no_ia
  before insert or update on public.form_fields
  for each row execute function public.trg_form_no_ia();

-- 5.5 Histórico e exportações imutáveis (função da 001)
drop trigger if exists request_item_review_events_immutable on public.request_item_review_events;
create trigger request_item_review_events_immutable
  before update or delete on public.request_item_review_events
  for each row execute function public.trg_consent_audit_immutable();
drop trigger if exists request_item_review_events_no_truncate on public.request_item_review_events;
create trigger request_item_review_events_no_truncate
  before truncate on public.request_item_review_events
  for each statement execute function public.trg_consent_audit_immutable();
drop trigger if exists form_exports_immutable on public.form_exports;
create trigger form_exports_immutable
  before update or delete on public.form_exports
  for each row execute function public.trg_consent_audit_immutable();
drop trigger if exists form_exports_no_truncate on public.form_exports;
create trigger form_exports_no_truncate
  before truncate on public.form_exports
  for each statement execute function public.trg_consent_audit_immutable();

-- 5.6 Revisões e campos não se apagam (histórico)
drop trigger if exists request_item_reviews_no_delete on public.request_item_reviews;
create trigger request_item_reviews_no_delete
  before delete on public.request_item_reviews
  for each row execute function public.trg_requests_no_delete();
drop trigger if exists form_fields_no_delete on public.form_fields;
create trigger form_fields_no_delete
  before delete on public.form_fields
  for each row execute function public.trg_requests_no_delete();

-- -----------------------------------------------------------------------------
-- 6. Auxiliares da 003 recriados (mesma assinatura)
-- -----------------------------------------------------------------------------

-- 6.1 Editável pelo titular: etapa 1, ou etapa 2 com itens reabertos (o item
--     concreto é verificado por quem chama)
create or replace function private.lock_editable_request(p_request uuid)
returns uuid
language plpgsql volatile security definer set search_path = ''
as $$
declare
  v_client uuid;
  v_stage  smallint;
  v_office uuid;
begin
  if auth.uid() is null or private.my_role() is distinct from 'cliente' then
    raise exception 'request_not_found' using errcode = 'P0002';
  end if;
  select q.client_id, q.stage into v_client, v_stage
  from public.requests q where q.id = p_request
  for update;
  if not found or v_client <> auth.uid() then
    raise exception 'request_not_found' using errcode = 'P0002';
  end if;
  if v_stage <> 1 and not (v_stage = 2 and exists (
       select 1 from public.request_item_reviews v
       where v.request_id = p_request and v.status = 'pedido_de_novo' and v.reopened_at is not null)) then
    raise exception 'request_locked' using errcode = 'P0001';
  end if;
  select r.office_id into v_office
  from public.request_recipients r where r.request_id = p_request
  order by r.created_at, r.office_id limit 1;
  perform 1 from public.consent_grants g
  where g.client_id = v_client and g.office_id = v_office and g.status = 'ativa'
  for share;
  if not found then
    raise exception 'access_withdrawn' using errcode = '42501';
  end if;
  return v_office;
end;
$$;

-- 6.2 Destino válido; depois da etapa 1 só itens reabertos
create or replace function private.check_file_slot(p_request uuid, p_item uuid)
returns text
language plpgsql stable security definer set search_path = ''
as $$
declare
  v_kind    text;
  v_source  text;
  v_doc_key text;
  v_stage   smallint;
begin
  select q.stage into v_stage from public.requests q where q.id = p_request;
  if p_item is null then
    if v_stage is distinct from 1 then
      raise exception 'request_locked' using errcode = 'P0001';
    end if;
    if not exists (select 1 from public.requests q where q.id = p_request and q.allow_policy_conditions) then
      raise exception 'policy_conditions_not_allowed' using errcode = '22023';
    end if;
    return null;
  end if;
  select i.kind, i.source, ci.doc_key into v_kind, v_source, v_doc_key
  from public.request_items i
  left join public.insurance_type_items ci on ci.id = i.catalog_item_id
  where i.id = p_item and i.request_id = p_request;
  if not found then
    raise exception 'item_not_found' using errcode = 'P0002';
  end if;
  if v_stage is distinct from 1 and not private.item_reopened(p_item) then
    raise exception 'request_locked' using errcode = 'P0001';
  end if;
  if v_kind <> 'D' then
    raise exception 'wrong_item_kind' using errcode = '22023';
  end if;
  return case when v_source = 'catalogo' then v_doc_key end;
end;
$$;

-- 6.3 Ligar (idempotente); contagens sem ligações substituídas nem removidas
create or replace function private.link_file(p_request uuid, p_item uuid, p_file uuid, p_from_archive boolean)
returns uuid
language plpgsql volatile security definer set search_path = ''
as $$
declare
  v_link  uuid;
  v_sent  timestamptz;
  v_gone  boolean;
  v_n     integer;
  v_bytes bigint;
begin
  select l.id, l.sent_at, (l.superseded_at is not null or l.removed_at is not null)
    into v_link, v_sent, v_gone
  from public.request_files l
  where l.request_id = p_request and l.request_item_id is not distinct from p_item and l.file_id = p_file;
  if found then
    if v_gone or (v_sent is not null and p_item is not null and private.item_reopened(p_item)) then
      raise exception 'file_already_sent' using errcode = 'P0001';
    end if;
    return v_link;
  end if;

  select count(*) into v_n from public.request_files l
  where l.request_id = p_request and l.request_item_id is not distinct from p_item
    and l.superseded_at is null and l.removed_at is null;
  if v_n >= 5 then
    raise exception 'too_many_files' using errcode = 'P0001', detail = '5';
  end if;

  select coalesce(sum(f.size_bytes), 0) into v_bytes
  from public.client_files f
  where f.deleted_at is null
    and (f.id = p_file
         or f.id in (select l.file_id from public.request_files l
                     where l.request_id = p_request and l.superseded_at is null));
  if v_bytes > 52428800 then
    raise exception 'request_quota_exceeded' using errcode = 'P0001', detail = '52428800';
  end if;

  insert into public.request_files (request_id, request_item_id, target, file_id, from_archive)
  values (p_request, p_item, case when p_item is null then 'condicoes' else 'item' end, p_file, p_from_archive)
  returning id into v_link;
  return v_link;
end;
$$;

create or replace function private.request_live_bytes(p_request uuid)
returns bigint
language sql stable security definer set search_path = ''
as $$
  select coalesce(sum(f.size_bytes), 0)::bigint
  from public.client_files f
  where f.deleted_at is null
    and f.id in (select l.file_id from public.request_files l
                 where l.request_id = p_request and l.superseded_at is null);
$$;

-- 6.4 Ficheiro/objeto visível ao mediador: sem ligações substituídas
create or replace function private.mediator_sees_file(p_file uuid)
returns boolean
language sql stable security definer set search_path = ''
as $$
  select private.my_role() = 'mediador'
     and exists (
       select 1
       from public.client_files f
       join public.request_files l on l.file_id = f.id
       where f.id = p_file
         and f.deleted_at is null
         and l.sent_at is not null
         and l.removed_at is null
         and l.superseded_at is null
         and private.mediator_sees_submitted_request(l.request_id)
     );
$$;

create or replace function private.mediator_sees_object(p_name text)
returns boolean
language sql stable security definer set search_path = ''
as $$
  select private.my_role() = 'mediador'
     and exists (
       select 1
       from public.client_files f
       join public.request_files l on l.file_id = f.id
       where f.storage_path = p_name
         and f.deleted_at is null
         and l.sent_at is not null
         and l.removed_at is null
         and l.superseded_at is null
         and private.mediator_sees_submitted_request(l.request_id)
     );
$$;

revoke execute on function private.lock_editable_request(uuid), private.check_file_slot(uuid, uuid),
  private.link_file(uuid, uuid, uuid, boolean), private.request_live_bytes(uuid)
  from public, anon, authenticated;
revoke execute on function private.mediator_sees_file(uuid), private.mediator_sees_object(text) from public, anon;
grant execute on function private.mediator_sees_file(uuid), private.mediator_sees_object(text) to authenticated;

-- -----------------------------------------------------------------------------
-- 7. RLS, privilégios e políticas
-- -----------------------------------------------------------------------------
alter table public.request_item_reviews        enable row level security;
alter table public.request_item_review_events  enable row level security;
alter table public.request_item_answer_drafts  enable row level security;
alter table public.upload_check_counts         enable row level security;
alter table public.form_field_defs             enable row level security;
alter table public.form_fields                 enable row level security;
alter table public.form_field_candidates       enable row level security;
alter table public.form_coverages              enable row level security;
alter table public.file_readings               enable row level security;
alter table public.insurer_rules               enable row level security;
alter table public.form_exports                enable row level security;

revoke all on public.request_item_reviews, public.request_item_review_events, public.request_item_answer_drafts,
              public.upload_check_counts, public.form_field_defs, public.form_fields,
              public.form_field_candidates, public.form_coverages, public.file_readings,
              public.insurer_rules, public.form_exports
  from public, anon, authenticated;

grant select on public.request_item_reviews, public.request_item_review_events, public.request_item_answer_drafts,
                public.form_field_defs, public.form_fields, public.form_field_candidates, public.form_coverages,
                public.file_readings, public.insurer_rules, public.form_exports
  to authenticated;
-- upload_check_counts: nada (só RPC e agregado do admin)

do $$
declare
  v_seq text := pg_get_serial_sequence('public.request_item_review_events', 'id');
begin
  if v_seq is not null then
    execute format('revoke all on sequence %s from public, anon, authenticated', v_seq);
  end if;
end;
$$;

-- Revisão: mediador (pedido enviado, concessão ativa); cliente só os seus
-- itens reabertos (estado e motivo)
drop policy if exists request_item_reviews_select_mediator on public.request_item_reviews;
create policy request_item_reviews_select_mediator on public.request_item_reviews
  for select to authenticated using (private.mediator_sees_submitted_request(request_id));
drop policy if exists request_item_reviews_select_client on public.request_item_reviews;
create policy request_item_reviews_select_client on public.request_item_reviews
  for select to authenticated using (
    status = 'pedido_de_novo' and reopened_at is not null and private.client_owns_request(request_id));

drop policy if exists request_item_review_events_select_mediator on public.request_item_review_events;
create policy request_item_review_events_select_mediator on public.request_item_review_events
  for select to authenticated using (private.mediator_sees_submitted_request(request_id));

drop policy if exists request_item_answer_drafts_select_client on public.request_item_answer_drafts;
create policy request_item_answer_drafts_select_client on public.request_item_answer_drafts
  for select to authenticated using (private.client_owns_request(request_id));

drop policy if exists form_field_defs_select on public.form_field_defs;
create policy form_field_defs_select on public.form_field_defs
  for select to authenticated using (true);

-- Ficha: só mediadores (decisão 1: o cliente não vê a ficha; admin nada)
drop policy if exists form_fields_select_mediator on public.form_fields;
create policy form_fields_select_mediator on public.form_fields
  for select to authenticated using (private.mediator_sees_submitted_request(request_id));
drop policy if exists form_field_candidates_select_mediator on public.form_field_candidates;
create policy form_field_candidates_select_mediator on public.form_field_candidates
  for select to authenticated using (private.mediator_sees_submitted_request(request_id));
drop policy if exists form_coverages_select_mediator on public.form_coverages;
create policy form_coverages_select_mediator on public.form_coverages
  for select to authenticated using (private.mediator_sees_submitted_request(request_id));
drop policy if exists file_readings_select_mediator on public.file_readings;
create policy file_readings_select_mediator on public.file_readings
  for select to authenticated using (private.mediator_sees_submitted_request(request_id));
drop policy if exists form_exports_select_mediator on public.form_exports;
create policy form_exports_select_mediator on public.form_exports
  for select to authenticated using (private.mediator_sees_submitted_request(request_id));

-- Regras: mediadores do escritório dono
drop policy if exists insurer_rules_select_mediator on public.insurer_rules;
create policy insurer_rules_select_mediator on public.insurer_rules
  for select to authenticated using (private.my_role() = 'mediador' and office_id = private.my_office_id());

-- Ligações (003): o mediador deixa de ver as substituídas num novo envio
drop policy if exists request_files_select_mediator on public.request_files;
create policy request_files_select_mediator on public.request_files
  for select to authenticated using (
    sent_at is not null and superseded_at is null and private.mediator_sees_submitted_request(request_id));

-- -----------------------------------------------------------------------------
-- 8. RPCs da 003 recriadas (mesma assinatura e retorno)
-- -----------------------------------------------------------------------------

-- 8.1 Guardar resposta: etapa 1 como antes; item reaberto = rascunho
create or replace function public.save_item_answer(p_request_item_id uuid, p_text text)
returns table (request_item_id uuid, answered boolean, updated_at timestamptz)
language plpgsql volatile security definer set search_path = ''
as $$
#variable_conflict use_column
declare
  v_request uuid;
  v_kind    text;
  v_stage   smallint;
  v_updated timestamptz;
begin
  select i.request_id, i.kind into v_request, v_kind
  from public.request_items i
  join public.requests q on q.id = i.request_id
  where i.id = p_request_item_id and q.client_id = auth.uid();
  if not found then
    raise exception 'request_not_found' using errcode = 'P0002';
  end if;
  perform private.lock_editable_request(v_request);
  select q.stage into v_stage from public.requests q where q.id = v_request;
  if v_stage <> 1 and not private.item_reopened(p_request_item_id) then
    raise exception 'request_locked' using errcode = 'P0001';
  end if;
  if v_kind <> 'I' then
    raise exception 'wrong_item_kind' using errcode = '22023';
  end if;
  if char_length(coalesce(p_text, '')) > 1000 then
    raise exception 'text_too_long' using errcode = '22001', detail = '1000';
  end if;

  if btrim(coalesce(p_text, ''), E' \t\r\n') = '' then
    if v_stage = 1 then
      delete from public.request_item_answers a where a.request_item_id = p_request_item_id;
    else
      delete from public.request_item_answer_drafts d where d.request_item_id = p_request_item_id;
    end if;
    request_item_id := p_request_item_id;
    answered := false;
    updated_at := null;
    return next;
    return;
  end if;

  if v_stage = 1 then
    insert into public.request_item_answers as a (request_item_id, request_id, text_value)
    values (p_request_item_id, v_request, p_text)
    on conflict on constraint request_item_answers_pkey
    do update set text_value = excluded.text_value
    returning a.updated_at into v_updated;
  else
    insert into public.request_item_answer_drafts as d (request_item_id, request_id, text_value)
    values (p_request_item_id, v_request, p_text)
    on conflict on constraint request_item_answer_drafts_pkey
    do update set text_value = excluded.text_value
    returning d.updated_at into v_updated;
  end if;

  request_item_id := p_request_item_id;
  answered := true;
  updated_at := v_updated;
  return next;
end;
$$;

-- 8.2 Remover um ficheiro: etapa 1, ou ligação por enviar de um item reaberto
create or replace function public.remove_request_file(p_link_id uuid)
returns table (link_id uuid, file_deleted boolean, delete_object_path text)
language plpgsql volatile security definer set search_path = ''
as $$
#variable_conflict use_column
declare
  v_request uuid;
  v_file    uuid;
  v_item    uuid;
  v_sent    timestamptz;
  v_stage   smallint;
  v_path    text;
begin
  perform pg_advisory_xact_lock(hashtextextended('client_files:' || coalesce(auth.uid()::text, ''), 0));
  select l.request_id, l.file_id, l.request_item_id, l.sent_at into v_request, v_file, v_item, v_sent
  from public.request_files l
  join public.requests q on q.id = l.request_id
  where l.id = p_link_id and q.client_id = auth.uid();
  if not found then
    raise exception 'link_not_found' using errcode = 'P0002';
  end if;
  perform private.lock_editable_request(v_request);
  select q.stage into v_stage from public.requests q where q.id = v_request;
  if v_stage <> 1 and (v_sent is not null or v_item is null or not private.item_reopened(v_item)) then
    raise exception 'request_locked' using errcode = 'P0001';
  end if;

  delete from public.request_files l where l.id = p_link_id;

  if not exists (select 1 from public.request_files l where l.file_id = v_file) then
    update public.client_files f
       set deleted_at = now(), deleted_reason = 'removido', original_name = null
     where f.id = v_file and f.deleted_at is null
    returning f.storage_path into v_path;
  end if;

  link_id := p_link_id;
  file_deleted := v_path is not null;
  delete_object_path := v_path;
  return next;
end;
$$;

-- 8.3 Substituir (003c): mais a regra dos itens reabertos (só ligações por
--     enviar). A ligação nova nasce sem marca de aviso (trigger).
create or replace function public.replace_request_file(
  p_link_id uuid, p_object_name text, p_original_name text)
returns table (link_id uuid, file_id uuid, original_name text, mime_type text, size_bytes bigint,
               added_at timestamptz, from_archive boolean, slot_file_count integer,
               request_bytes bigint, client_bytes bigint,
               replaced_link_id uuid, old_file_deleted boolean, delete_object_path text)
language plpgsql volatile security definer set search_path = ''
as $$
#variable_conflict use_column
declare
  v_uid       uuid := auth.uid();
  v_request   uuid;
  v_item      uuid;
  v_old_file  uuid;
  v_old_sent  timestamptz;
  v_old_size  bigint;
  v_old_only  boolean;
  v_stage     smallint;
  v_doc_key   text;
  v_file      public.client_files%rowtype;
  v_meta      jsonb;
  v_owner     text;
  v_ext       text;
  v_mime      text;
  v_size      bigint;
  v_used      bigint;
  v_name      text;
  v_link      uuid;
  v_path      text;
begin
  if v_uid is null or private.my_role() is distinct from 'cliente' then
    raise exception 'link_not_found' using errcode = 'P0002';
  end if;
  perform pg_advisory_xact_lock(hashtextextended('client_files:' || v_uid::text, 0));

  select l.request_id, l.request_item_id, l.file_id into v_request, v_item, v_old_file
  from public.request_files l
  join public.requests q on q.id = l.request_id
  where l.id = p_link_id and q.client_id = v_uid;
  if not found then
    raise exception 'link_not_found' using errcode = 'P0002';
  end if;
  perform private.lock_editable_request(v_request);
  select l.sent_at into v_old_sent from public.request_files l where l.id = p_link_id;
  if not found then
    raise exception 'link_not_found' using errcode = 'P0002';
  end if;
  select q.stage into v_stage from public.requests q where q.id = v_request;
  if v_stage <> 1 and v_old_sent is not null then
    raise exception 'request_locked' using errcode = 'P0001';
  end if;
  v_doc_key := private.check_file_slot(v_request, v_item);

  if p_object_name is null
     or p_object_name !~ ('^' || v_uid::text
                          || '/[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}\.(pdf|jpg|png)$') then
    raise exception 'file_not_found' using errcode = 'P0002';
  end if;

  select f.size_bytes into v_old_size from public.client_files f where f.id = v_old_file;
  v_old_only := not exists (select 1 from public.request_files l
                            where l.file_id = v_old_file and l.id <> p_link_id);

  select * into v_file from public.client_files f where f.storage_path = p_object_name;
  if found then
    if v_file.client_id <> v_uid or v_file.deleted_at is not null then
      raise exception 'file_not_found' using errcode = 'P0002';
    end if;
  else
    select o.metadata, coalesce(o.owner_id, o.owner::text) into v_meta, v_owner
    from storage.objects o
    where o.bucket_id = 'request-files' and o.name = p_object_name and not o.is_delete_marker
    order by o.created_at desc limit 1;
    if not found or v_meta is null or v_owner is distinct from v_uid::text then
      raise exception 'file_not_found' using errcode = 'P0002';
    end if;

    v_ext := substring(p_object_name from '\.([a-z]+)$');
    v_mime := lower(v_meta ->> 'mimetype');
    if v_mime is distinct from (case v_ext when 'pdf' then 'application/pdf'
                                           when 'jpg' then 'image/jpeg'
                                           when 'png' then 'image/png' end) then
      raise exception 'invalid_file_type' using errcode = '22023';
    end if;
    if coalesce(v_meta ->> 'size', '') !~ '^[0-9]{1,15}$' then
      raise exception 'file_not_found' using errcode = 'P0002';
    end if;
    v_size := (v_meta ->> 'size')::bigint;
    if v_size < 1 then
      raise exception 'file_not_found' using errcode = 'P0002';
    end if;
    if v_size > 10485760 then
      raise exception 'file_too_large' using errcode = '22023', detail = '10485760';
    end if;

    select coalesce(sum(f.size_bytes), 0) into v_used
    from public.client_files f where f.client_id = v_uid and f.deleted_at is null;
    if v_old_only then
      v_used := v_used - coalesce(v_old_size, 0);
    end if;
    if v_used + v_size > 209715200 then
      raise exception 'client_quota_exceeded' using errcode = 'P0001', detail = '209715200';
    end if;

    v_name := btrim(regexp_replace(coalesce(p_original_name, ''), '[[:cntrl:]/\\]', '', 'g'));
    v_name := left(v_name, 255);
    if v_name = '' then
      v_name := 'documento.' || v_ext;
    end if;

    insert into public.client_files (id, client_id, storage_path, original_name, mime_type, size_bytes, doc_key)
    values (substring(p_object_name from '/([0-9a-f-]{36})\.')::uuid, v_uid, p_object_name, v_name,
            v_mime, v_size, v_doc_key)
    returning * into v_file;
  end if;

  if v_file.id = v_old_file then
    v_link := p_link_id;
  else
    delete from public.request_files l where l.id = p_link_id;
    v_link := private.link_file(v_request, v_item, v_file.id, false);

    if v_old_only then
      update public.client_files f
         set deleted_at = now(), deleted_reason = 'removido', original_name = null
       where f.id = v_old_file and f.deleted_at is null
      returning f.storage_path into v_path;
    end if;
  end if;

  return query
    select l.id, f.id, f.original_name, f.mime_type, f.size_bytes, l.created_at, l.from_archive,
           (select count(*)::integer from public.request_files x
            where x.request_id = l.request_id and x.request_item_id is not distinct from l.request_item_id
              and x.superseded_at is null and x.removed_at is null),
           private.request_live_bytes(l.request_id),
           (select coalesce(sum(y.size_bytes), 0)::bigint from public.client_files y
            where y.client_id = v_uid and y.deleted_at is null),
           p_link_id, v_path is not null, v_path
    from public.request_files l
    join public.client_files f on f.id = l.file_id
    where l.id = v_link;
end;
$$;

-- 8.4 Respostas item a item: sem ligações substituídas; marca de aviso nos files
create or replace function public.get_request_responses(p_request_id uuid)
returns table (row_kind text, request_item_id uuid, "position" smallint, kind text, label text,
               state text, text_value text, text_updated_at timestamptz, files jsonb)
language sql stable security definer set search_path = ''
as $$
  with ctx as (
    select q.id, q.stage, q.allow_policy_conditions, (q.client_id = auth.uid()) as is_client,
           case when q.stage >= 2 then coalesce(s.used_policy_conditions, false)
                else q.allow_policy_conditions
                     and exists (select 1 from public.request_files l
                                 where l.request_id = q.id and l.target = 'condicoes')
           end as covered
    from public.requests q
    left join public.request_submissions s on s.request_id = q.id
    where q.id = p_request_id
      and (q.client_id = auth.uid() or private.mediator_sees_submitted_request(q.id))
  ),
  links as (
    select l.id, l.request_item_id, l.target, l.created_at, l.from_archive, l.sent_at, l.removed_at,
           l.check_kind, l.checked_at,
           f.id as file_id, f.original_name, f.mime_type, f.size_bytes, f.storage_path
    from ctx
    join public.request_files l on l.request_id = ctx.id
    join public.client_files f on f.id = l.file_id
    where (ctx.is_client or l.sent_at is not null) and l.superseded_at is null
  ),
  slots as (
    select 'condicoes'::text as row_kind, null::uuid as item_id, 0::smallint as pos, 'D'::text as kind,
           null::text as label
    from ctx where ctx.allow_policy_conditions
    union all
    select 'item', i.id, i.position, i.kind, i.label
    from ctx join public.request_items i on i.request_id = ctx.id
  )
  select sl.row_kind, sl.item_id, sl.pos, sl.kind, sl.label,
         case
           when sl.kind = 'I' then case when a.request_item_id is not null then 'respondido' else 'por_responder' end
           when sl.row_kind = 'item' and ctx.covered then 'coberto'
           when exists (select 1 from links k where k.request_item_id is not distinct from sl.item_id
                          and k.target = sl.row_kind and k.removed_at is null) then 'respondido'
           when exists (select 1 from links k where k.request_item_id is not distinct from sl.item_id
                          and k.target = sl.row_kind) then 'removido_pelo_cliente'
           else 'por_responder'
         end,
         a.text_value, a.updated_at,
         coalesce((select jsonb_agg(jsonb_build_object(
                     'link_id', k.id, 'file_id', k.file_id,
                     'name', case when k.removed_at is null then k.original_name end,
                     'mime_type', case when k.removed_at is null then k.mime_type end,
                     'size_bytes', case when k.removed_at is null then k.size_bytes end,
                     'added_at', k.created_at, 'from_archive', k.from_archive,
                     'storage_path', case when k.removed_at is null then k.storage_path end,
                     'sent', k.sent_at is not null, 'removed_at', k.removed_at,
                     'check_kind', k.check_kind, 'checked_at', k.checked_at)
                     order by k.created_at, k.id)
                   from links k
                   where k.request_item_id is not distinct from sl.item_id and k.target = sl.row_kind),
                  '[]'::jsonb)
  from ctx
  cross join slots sl
  left join public.request_item_answers a on a.request_item_id = sl.item_id and sl.kind = 'I'
  order by sl.pos;
$$;

-- -----------------------------------------------------------------------------
-- 9. RPCs novas: cliente
-- -----------------------------------------------------------------------------

-- 9.1 Marca "Enviado com aviso" depois do upload
create or replace function public.set_file_check(p_link_id uuid, p_check_kind text)
returns table (link_id uuid, check_kind text, checked_at timestamptz)
language plpgsql volatile security definer set search_path = ''
as $$
#variable_conflict use_column
declare
  v_request uuid;
  v_item    uuid;
  v_stage   smallint;
  v_at      timestamptz;
begin
  if auth.uid() is null or private.my_role() is distinct from 'cliente' then
    raise exception 'link_not_found' using errcode = 'P0002';
  end if;
  select l.request_id, l.request_item_id into v_request, v_item
  from public.request_files l join public.requests q on q.id = l.request_id
  where l.id = p_link_id and q.client_id = auth.uid();
  if not found then
    raise exception 'link_not_found' using errcode = 'P0002';
  end if;
  perform private.lock_editable_request(v_request);
  select q.stage into v_stage from public.requests q where q.id = v_request;
  if exists (select 1 from public.request_files l where l.id = p_link_id
             and (l.sent_at is not null or l.removed_at is not null or l.superseded_at is not null))
     or (v_stage <> 1 and (v_item is null or not private.item_reopened(v_item))) then
    raise exception 'request_locked' using errcode = 'P0001';
  end if;
  if p_check_kind is not null and p_check_kind not in ('desfocada', 'escura', 'clara', 'cortada',
                                                       'tipo_incerto', 'lado_incerto', 'mrz_ilegivel',
                                                       'cc_falta_verso', 'cc_falta_frente', 'campos_em_falta',
                                                       'verificacao_nao_correu') then
    raise exception 'invalid_check_kind' using errcode = '22023';
  end if;
  update public.request_files l
     set check_kind = p_check_kind, checked_at = case when p_check_kind is null then null else now() end
   where l.id = p_link_id
  returning l.checked_at into v_at;
  link_id := p_link_id;
  check_kind := p_check_kind;
  checked_at := v_at;
  return next;
end;
$$;

-- 9.2 Métrica da verificação (só contagens)
create or replace function public.record_upload_check(p_request_id uuid, p_outcome text, p_reason text, p_choice text)
returns boolean
language plpgsql volatile security definer set search_path = ''
as $$
declare
  v_n integer;
begin
  perform private.lock_editable_request(p_request_id);
  if p_outcome is null or p_reason is null or p_choice is null
     or not ((p_outcome = 'aviso' and p_reason in ('desfocada', 'escura', 'clara', 'cortada', 'tipo_incerto',
                                                   'lado_incerto', 'mrz_ilegivel', 'cc_falta_verso', 'cc_falta_frente',
                                                   'campos_em_falta', 'verificacao_nao_correu')
              and p_choice in ('carregar_outra', 'manter', 'falar_mediador'))
          or (p_outcome = 'confirmacao' and p_reason = 'antes_de_enviar'
              and p_choice in ('rever_documentos', 'enviar_assim'))
          or (p_outcome = 'bloqueio' and p_reason in ('corrompido', 'protegido', 'em_branco', 'resolucao',
                                                      'cc_fora_validade', 'cc_falta_verso', 'cc_falta_frente',
                                                      'outro_documento', 'doc_antigo', 'docx_sem_imagens')
              and p_choice in ('carregar_outra', 'falar_mediador'))) then
    raise exception 'invalid_input' using errcode = '22023';
  end if;
  insert into public.upload_check_counts as c (request_id, outcome, reason, choice, count)
  values (p_request_id, p_outcome, p_reason, p_choice, 1)
  on conflict (request_id, outcome, reason, choice)
  do update set count = c.count + 1, updated_at = now() where c.count < 1000
  returning c.count into v_n;
  return v_n is not null;
end;
$$;

-- 9.3 Itens reabertos do pedido (cliente)
create or replace function public.get_my_reopened_items(p_request_id uuid)
returns table (request_item_id uuid, "position" smallint, kind text, label text, note text,
               requested_by_name text, reopened_at timestamptz, draft_text text,
               draft_updated_at timestamptz, new_file_count integer, ready boolean)
language sql stable security definer set search_path = ''
as $$
  select i.id, i.position, i.kind, i.label, v.note, p.full_name, v.reopened_at,
         d.text_value, d.updated_at, nf.n,
         case when i.kind = 'I' then d.request_item_id is not null else nf.n > 0 end
  from public.requests q
  join public.request_items i on i.request_id = q.id
  join public.request_item_reviews v on v.request_item_id = i.id
  left join public.profiles p on p.id = v.decided_by
  left join public.request_item_answer_drafts d on d.request_item_id = i.id
  cross join lateral (
    select count(*)::integer as n from public.request_files l
    where l.request_item_id = i.id and l.sent_at is null and l.removed_at is null and l.superseded_at is null
  ) nf
  where q.id = p_request_id and q.client_id = auth.uid()
    and v.status = 'pedido_de_novo' and v.reopened_at is not null
  order by i.position;
$$;

-- 9.4 Novo envio dos itens reabertos
create or replace function public.resubmit_request(p_request_id uuid)
returns table (request_id uuid, item_count integer, notified_count integer, delete_object_paths text[])
language plpgsql volatile security definer set search_path = ''
as $$
#variable_conflict use_column
declare
  v_uid      uuid := auth.uid();
  v_req      public.requests%rowtype;
  v_office   uuid;
  v_items    uuid[];
  v_d_items  uuid[];
  v_i_items  uuid[];
  v_missing  text;
  v_old      uuid[];
  v_paths    text[];
  v_client   text;
  v_m        uuid;
  v_notified integer := 0;
begin
  if v_uid is null or private.my_role() is distinct from 'cliente' then
    raise exception 'request_not_found' using errcode = 'P0002';
  end if;
  perform pg_advisory_xact_lock(hashtextextended('client_files:' || v_uid::text, 0));
  select * into v_req from public.requests q where q.id = p_request_id for update;
  if not found or v_req.client_id <> v_uid then
    raise exception 'request_not_found' using errcode = 'P0002';
  end if;
  select r.office_id into v_office from public.request_recipients r
  where r.request_id = p_request_id order by r.created_at, r.office_id limit 1;
  perform 1 from public.consent_grants g
  where g.client_id = v_uid and g.office_id = v_office and g.status = 'ativa'
  for share;
  if not found then
    raise exception 'access_withdrawn' using errcode = '42501';
  end if;

  select array_agg(i.id order by i.position),
         coalesce(array_agg(i.id order by i.position) filter (where i.kind = 'D'), '{}'),
         coalesce(array_agg(i.id order by i.position) filter (where i.kind = 'I'), '{}')
    into v_items, v_d_items, v_i_items
  from public.request_items i
  join public.request_item_reviews v on v.request_item_id = i.id
  where i.request_id = p_request_id and v.status = 'pedido_de_novo' and v.reopened_at is not null;
  if v_req.stage <> 2 or v_items is null then
    raise exception 'nothing_to_resubmit' using errcode = 'P0001';
  end if;

  select string_agg(i.id::text, ',' order by i.position) into v_missing
  from public.request_items i
  where i.id = any (v_items)
    and ((i.kind = 'I' and not exists (select 1 from public.request_item_answer_drafts d where d.request_item_id = i.id))
      or (i.kind = 'D' and not exists (select 1 from public.request_files l
                                       where l.request_item_id = i.id and l.sent_at is null
                                         and l.removed_at is null and l.superseded_at is null)));
  if v_missing is not null then
    raise exception 'incomplete' using errcode = 'P0001', detail = v_missing;
  end if;

  select string_agg(distinct l.request_item_id::text, ',') into v_missing
  from public.request_files l
  join public.client_files f on f.id = l.file_id
  where l.request_item_id = any (v_d_items) and l.sent_at is null and l.removed_at is null
    and l.superseded_at is null
    and not exists (select 1 from storage.objects o
                    where o.bucket_id = 'request-files' and o.name = f.storage_path and not o.is_delete_marker);
  if v_missing is not null then
    raise exception 'file_missing' using errcode = 'P0001', detail = v_missing;
  end if;

  -- Documentos: os antigos deixam de seguir; os novos seguem
  with s as (
    update public.request_files l set superseded_at = now()
    where l.request_item_id = any (v_d_items) and l.sent_at is not null and l.superseded_at is null
    returning l.file_id
  )
  select coalesce(array_agg(distinct s.file_id), '{}') into v_old from s;
  update public.request_files l set sent_at = now()
  where l.request_item_id = any (v_d_items) and l.sent_at is null and l.removed_at is null
    and l.superseded_at is null;

  -- Dados: o rascunho passa a resposta (o item ainda está reaberto: o trigger deixa)
  insert into public.request_item_answers as a (request_item_id, request_id, text_value)
  select d.request_item_id, d.request_id, d.text_value
  from public.request_item_answer_drafts d where d.request_item_id = any (v_i_items)
  on conflict on constraint request_item_answers_pkey do update set text_value = excluded.text_value;
  delete from public.request_item_answer_drafts d where d.request_item_id = any (v_i_items);

  -- Ficha: o que veio dos ficheiros antigos sai (campos confirmados ficam)
  perform private.drop_file_readings(p_request_id, v_old);

  -- Ficheiros antigos sem outra ligação ativa: lápide (a app apaga o objeto)
  with t as (
    update public.client_files f
       set deleted_at = now(), deleted_reason = 'removido', original_name = null
     where f.id = any (v_old) and f.deleted_at is null
       and not exists (select 1 from public.request_files l
                       where l.file_id = f.id and l.removed_at is null and l.superseded_at is null)
    returning f.storage_path
  )
  select coalesce(array_agg(t.storage_path order by t.storage_path), '{}') into v_paths from t;

  -- Revisão: voltam a "por rever"; o motivo fica no histórico
  update public.request_item_reviews v
     set status = 'por_rever', note = null, reopened_at = null, decided_by = null, decided_at = now()
   where v.request_item_id = any (v_items);
  insert into public.request_item_review_events (request_id, request_item_id, action, note, actor_id)
  select p_request_id, x, 'reenviado', null, v_uid from unnest(v_items) as x;

  insert into public.request_audit (request_id, client_id, office_id, insurance_type_code, action, actor_id, item_count)
  values (p_request_id, v_uid, v_office, v_req.insurance_type_code, 'resubmitted', v_uid, cardinality(v_items));

  select p.full_name into v_client from public.profiles p where p.id = v_uid;
  for v_m in
    select m.user_id from public.office_members m
    join public.profiles p on p.id = m.user_id and p.role = 'mediador'
    where m.office_id = v_office order by m.user_id
  loop
    perform private.notify(v_m, 'itens_reenviados',
      v_client || ' enviou de novo ' || cardinality(v_items)
        || case when cardinality(v_items) = 1 then ' item do pedido de ' else ' itens do pedido de ' end
        || v_req.type_name,
      null, 'request', p_request_id);
    v_notified := v_notified + 1;
  end loop;

  request_id := p_request_id;
  item_count := cardinality(v_items);
  notified_count := v_notified;
  delete_object_paths := v_paths;
  return next;
end;
$$;

-- 9.5 Contactos do mediador para "Fale com o seu mediador" (D6)
create or replace function public.get_request_contacts(p_request_id uuid)
returns table (office_name text, mediator_name text, mediator_email text, mediator_phone text)
language sql stable security definer set search_path = ''
as $$
  select o.name, m.full_name, m.email, m.phone
  from public.requests q
  cross join lateral (
    select rr.office_id from public.request_recipients rr
    where rr.request_id = q.id order by rr.created_at, rr.office_id limit 1
  ) r
  join public.offices o on o.id = r.office_id
  left join public.office_members om on om.user_id = q.author_id and om.office_id = r.office_id
  left join public.profiles m on m.id = om.user_id and m.role = 'mediador'
  where q.id = p_request_id and q.client_id = auth.uid()
    and private.has_active_grant(q.client_id, r.office_id);
$$;

-- -----------------------------------------------------------------------------
-- 10. RPCs novas: mediador (revisão)
-- -----------------------------------------------------------------------------

create or replace function public.get_request_review(p_request_id uuid)
returns table (request_item_id uuid, "position" smallint, kind text, label text, covered boolean,
               answered boolean, status text, note text, reopened_at timestamptz, round smallint,
               decided_by_name text, decided_at timestamptz, history jsonb)
language sql stable security definer set search_path = ''
as $$
  select i.id, i.position, i.kind, i.label,
         (i.kind = 'D' and coalesce(s.used_policy_conditions, false)),
         private.item_answered(i.id),
         coalesce(v.status, 'por_rever'), v.note, v.reopened_at, coalesce(v.round, 0::smallint),
         dp.full_name, v.decided_at,
         coalesce((select jsonb_agg(jsonb_build_object('action', e.action, 'note', e.note,
                                                       'actor_name', ap.full_name, 'created_at', e.created_at)
                                    order by e.created_at, e.id)
                   from public.request_item_review_events e
                   left join public.profiles ap on ap.id = e.actor_id
                   where e.request_item_id = i.id), '[]'::jsonb)
  from public.requests q
  join public.request_items i on i.request_id = q.id
  left join public.request_submissions s on s.request_id = q.id
  left join public.request_item_reviews v on v.request_item_id = i.id
  left join public.profiles dp on dp.id = v.decided_by
  where q.id = p_request_id and private.mediator_sees_submitted_request(q.id)
  order by i.position;
$$;

create or replace function public.review_item(p_request_item_id uuid, p_action text, p_note text default null)
returns table (request_item_id uuid, status text, note text, reopened_at timestamptz, decided_at timestamptz)
language plpgsql volatile security definer set search_path = ''
as $$
#variable_conflict use_column
declare
  v_uid     uuid := auth.uid();
  v_request uuid;
  v_req     public.requests%rowtype;
  v_kind    text;
  v_covered boolean;
  v_rev     public.request_item_reviews%rowtype;
  v_status  text;
  v_note    text;
begin
  select i.request_id, i.kind into v_request, v_kind from public.request_items i where i.id = p_request_item_id;
  if not found then
    -- mesma resposta para "não existe" e "sem acesso"
    perform private.lock_mediator_request(null);
  end if;
  v_req := private.lock_mediator_request(v_request);
  if v_req.stage not in (2, 3) then
    raise exception 'wrong_stage' using errcode = 'P0001', detail = v_req.stage::text;
  end if;
  select coalesce(s.used_policy_conditions, false) into v_covered
  from public.requests q left join public.request_submissions s on s.request_id = q.id where q.id = v_request;
  if v_kind = 'D' and v_covered then
    raise exception 'item_not_reviewable' using errcode = '22023';
  end if;
  select * into v_rev from public.request_item_reviews v where v.request_item_id = p_request_item_id for update;
  v_status := coalesce(v_rev.status, 'por_rever');
  if v_status = 'pedido_de_novo' and v_rev.reopened_at is not null then
    raise exception 'item_awaiting_client' using errcode = 'P0001';
  end if;

  if p_action = 'aceitar' then
    if not private.item_answered(p_request_item_id) then
      raise exception 'item_not_answered' using errcode = 'P0001';
    end if;
    v_status := 'aceite'; v_note := null;
  elsif p_action = 'voltar_a_rever' and v_status = 'aceite' then
    v_status := 'por_rever'; v_note := null;
  elsif p_action = 'pedir_de_novo' then
    if v_req.stage <> 2 then
      raise exception 'wrong_stage' using errcode = 'P0001', detail = v_req.stage::text;
    end if;
    v_note := btrim(coalesce(p_note, ''), E' \t\r\n');
    if v_note = '' then
      raise exception 'note_required' using errcode = '22023';
    end if;
    if char_length(v_note) > 500 then
      raise exception 'note_too_long' using errcode = '22001', detail = '500';
    end if;
    v_status := 'pedido_de_novo';
  elsif p_action = 'nao_pedir' and v_status = 'pedido_de_novo' then
    v_status := 'por_rever'; v_note := null;
  else
    raise exception 'invalid_action' using errcode = '22023';
  end if;

  insert into public.request_item_reviews as v (request_item_id, request_id, status, note, decided_by, decided_at)
  values (p_request_item_id, v_request, v_status, v_note, v_uid, now())
  on conflict (request_item_id) do update
    set status = excluded.status, note = excluded.note, reopened_at = null,
        decided_by = excluded.decided_by, decided_at = excluded.decided_at;

  insert into public.request_item_review_events (request_id, request_item_id, action, note, actor_id)
  values (v_request, p_request_item_id,
          case p_action when 'aceitar' then 'aceite' when 'voltar_a_rever' then 'voltar_a_rever'
                        when 'pedir_de_novo' then 'pedido_de_novo' else 'nao_pedir' end,
          v_note, v_uid);

  return query
    select v.request_item_id, v.status, v.note, v.reopened_at, v.decided_at
    from public.request_item_reviews v where v.request_item_id = p_request_item_id;
end;
$$;

create or replace function public.accept_pending_items(p_request_id uuid, p_item_ids uuid[])
returns table (request_item_id uuid)
language plpgsql volatile security definer set search_path = ''
as $$
#variable_conflict use_column
declare
  v_uid uuid := auth.uid();
  v_req public.requests%rowtype;
  v_ids uuid[];
begin
  v_req := private.lock_mediator_request(p_request_id);
  if v_req.stage not in (2, 3) then
    raise exception 'wrong_stage' using errcode = 'P0001', detail = v_req.stage::text;
  end if;
  if p_item_ids is null or cardinality(p_item_ids) > 200 then
    raise exception 'invalid_input' using errcode = '22023';
  end if;
  select coalesce(array_agg(i.id order by i.position), '{}') into v_ids
  from public.request_items i
  left join public.request_submissions s on s.request_id = i.request_id
  left join public.request_item_reviews v on v.request_item_id = i.id
  where i.request_id = p_request_id and i.id = any (p_item_ids)
    and not (i.kind = 'D' and coalesce(s.used_policy_conditions, false))
    and coalesce(v.status, 'por_rever') = 'por_rever'
    and private.item_answered(i.id);

  insert into public.request_item_reviews as v (request_item_id, request_id, status, note, decided_by, decided_at)
  select x, p_request_id, 'aceite', null, v_uid, now() from unnest(v_ids) as x
  on conflict (request_item_id) do update
    set status = 'aceite', note = null, reopened_at = null, decided_by = excluded.decided_by, decided_at = now();
  insert into public.request_item_review_events (request_id, request_item_id, action, note, actor_id)
  select p_request_id, x, 'aceite', null, v_uid from unnest(v_ids) as x;

  return query select x from unnest(v_ids) as x;
end;
$$;

create or replace function public.send_reopen_requests(p_request_id uuid, p_expected_count integer)
returns table (reopened_count integer, notified boolean)
language plpgsql volatile security definer set search_path = ''
as $$
#variable_conflict use_column
declare
  v_uid    uuid := auth.uid();
  v_req    public.requests%rowtype;
  v_n      integer;
  v_office text;
begin
  v_req := private.lock_mediator_request(p_request_id);
  if v_req.stage <> 2 then
    raise exception 'wrong_stage' using errcode = 'P0001', detail = v_req.stage::text;
  end if;
  select count(*) into v_n from public.request_item_reviews v
  where v.request_id = p_request_id and v.status = 'pedido_de_novo' and v.reopened_at is null;
  if v_n = 0 then
    raise exception 'nothing_to_send' using errcode = 'P0001';
  end if;
  if p_expected_count is distinct from v_n then
    raise exception 'review_changed' using errcode = 'P0001', detail = v_n::text;
  end if;

  insert into public.request_item_review_events (request_id, request_item_id, action, note, actor_id)
  select v.request_id, v.request_item_id, 'reaberto', v.note, v_uid
  from public.request_item_reviews v
  where v.request_id = p_request_id and v.status = 'pedido_de_novo' and v.reopened_at is null;
  update public.request_item_reviews v
     set reopened_at = now(), round = v.round + 1
   where v.request_id = p_request_id and v.status = 'pedido_de_novo' and v.reopened_at is null;

  insert into public.request_audit (request_id, client_id, office_id, insurance_type_code, action, actor_id, item_count)
  values (p_request_id, v_req.client_id, private.my_office_id(), v_req.insurance_type_code, 'items_reopened', v_uid, v_n);

  select o.name into v_office from public.offices o where o.id = private.my_office_id();
  perform private.notify(v_req.client_id, 'itens_pedidos_de_novo',
    v_office || ' pediu de novo ' || v_n || case when v_n = 1 then ' item' else ' itens' end,
    'Pedido de ' || v_req.type_name, 'request', p_request_id);

  reopened_count := v_n;
  notified := true;
  return next;
end;
$$;

-- -----------------------------------------------------------------------------
-- 11. RPCs novas: mediador (ficha)
-- -----------------------------------------------------------------------------

create or replace function public.get_form(p_request_id uuid)
returns table (field_key text, block text, label text, required boolean, validator text, max_len integer,
               "position" integer, value text, value_valid boolean, origin text, status text,
               source_method text, source_doc_type text, source_file_id uuid, source_item_id uuid,
               source_page smallint, box jsonb, source_label text, chosen boolean, in_conflict boolean,
               candidates jsonb, confirmed_by_name text, confirmed_at timestamptz, updated_at timestamptz)
language sql stable security definer set search_path = ''
as $$
  with q as (
    select r.id, r.insurance_type_code,
           exists (select 1 from public.form_field_defs d where d.insurance_type_code = r.insurance_type_code) as specific
    from public.requests r
    where r.id = p_request_id and private.mediator_sees_submitted_request(r.id)
  ),
  keys as (
    select d.field_key, d.block, d.label, d.required, d.validator, d.max_len, d.position::integer as pos
    from q join public.form_field_defs d
      on d.insurance_type_code is null or d.insurance_type_code = q.insurance_type_code
    union all
    select 'pedido.item_' || i.position, 'especificos', i.label, false, null, 1000, 1000 + i.position
    from q join public.request_items i on i.request_id = q.id and i.kind = 'I'
    where not q.specific
  )
  select k.field_key, k.block, k.label, k.required, k.validator, k.max_len, k.pos,
         f.value, f.value_valid, f.origin, coalesce(f.status, 'a_confirmar'),
         f.source_method, f.source_doc_type, f.source_file_id, f.source_item_id, f.source_page,
         case when f.box_x is null then null
              else jsonb_build_object('x', f.box_x, 'y', f.box_y, 'w', f.box_w, 'h', f.box_h) end,
         f.source_label, coalesce(f.chosen, false), coalesce(f.in_conflict, false),
         coalesce((select jsonb_agg(jsonb_build_object(
                     'id', c.id, 'value', c.value, 'origin', c.origin, 'source_method', c.source_method,
                     'source_doc_type', c.source_doc_type, 'source_file_id', c.source_file_id,
                     'source_item_id', c.source_item_id, 'page', c.source_page,
                     'box', case when c.box_x is null then null
                                 else jsonb_build_object('x', c.box_x, 'y', c.box_y, 'w', c.box_w, 'h', c.box_h) end,
                     'label', c.source_label, 'is_valid', c.is_valid)
                     order by c.created_at, c.id)
                   from public.form_field_candidates c where c.field_id = f.id), '[]'::jsonb),
         p.full_name, f.confirmed_at, f.updated_at
  from keys k
  left join public.form_fields f on f.request_id = p_request_id and f.field_key = k.field_key
  left join public.profiles p on p.id = f.confirmed_by
  order by k.pos, k.field_key;
$$;

create or replace function public.save_document_reading(p_request_id uuid, p_file_id uuid, p_reading jsonb)
returns table (file_id uuid, status text, field_count integer, filled_count integer, conflict_count integer,
               invalid_count integer, coverage_count integer)
language plpgsql volatile security definer set search_path = ''
as $$
#variable_conflict use_column
declare
  v_uid       uuid := auth.uid();
  v_req       public.requests%rowtype;
  v_label     text;
  v_status    text;
  v_doc_type  text;
  v_method    text;
  v_fmethod   text;
  v_elem      jsonb;
  v_key       text;
  v_value     text;
  v_page      integer;
  v_box       real[];
  v_rlabel    text;
  v_info      record;
  v_field     uuid;
  v_affected  uuid[] := '{}';
  v_keys      text[] := '{}';
  v_idx       integer := 0;
  v_cov       integer := 0;
  v_canon     text;
  v_capital   text;
  v_franchise text;
  v_id        uuid;
begin
  v_req := private.lock_mediator_request(p_request_id);
  if v_req.stage not in (2, 3) then
    raise exception 'wrong_stage' using errcode = 'P0001', detail = v_req.stage::text;
  end if;
  select i.label into v_label
  from public.request_files l left join public.request_items i on i.id = l.request_item_id
  where l.request_id = p_request_id and l.file_id = p_file_id and l.sent_at is not null
    and l.removed_at is null and l.superseded_at is null
  limit 1;
  if not found or not exists (select 1 from public.client_files f where f.id = p_file_id and f.deleted_at is null) then
    raise exception 'file_not_found' using errcode = 'P0002';
  end if;

  if p_reading is null or jsonb_typeof(p_reading) <> 'object'
     or jsonb_typeof(p_reading -> 'status') is distinct from 'string' then
    raise exception 'invalid_input' using errcode = '22023';
  end if;
  v_status := p_reading ->> 'status';
  v_doc_type := p_reading ->> 'doc_type';
  v_method := p_reading ->> 'method';
  if v_status not in ('lido', 'falhou', 'ilegivel', 'saude', 'sem_leitura')
     or (v_doc_type is not null and v_doc_type !~ '^[a-z][a-z0-9_]{1,49}$')
     or (v_method is not null and v_method not in ('pdf_text', 'ocr_mrz', 'ocr_photo'))
     or (v_status = 'lido' and v_method is null)
     or (p_reading ? 'fields' and jsonb_typeof(p_reading -> 'fields') not in ('array', 'null'))
     or (p_reading ? 'coverages' and jsonb_typeof(p_reading -> 'coverages') not in ('array', 'null'))
     or coalesce(jsonb_array_length(case when jsonb_typeof(p_reading -> 'fields') = 'array' then p_reading -> 'fields' end), 0) > 200
     or coalesce(jsonb_array_length(case when jsonb_typeof(p_reading -> 'coverages') = 'array' then p_reading -> 'coverages' end), 0) > 100
     or (v_status <> 'lido' and (coalesce(jsonb_array_length(case when jsonb_typeof(p_reading -> 'fields') = 'array' then p_reading -> 'fields' end), 0) > 0
                                 or coalesce(jsonb_array_length(case when jsonb_typeof(p_reading -> 'coverages') = 'array' then p_reading -> 'coverages' end), 0) > 0)) then
    raise exception 'invalid_input' using errcode = '22023';
  end if;
  -- 4.23: documentos de saúde nunca são lidos
  if v_status = 'lido' and v_label ~* '(exame|relat[óo]rio[s]? m[ée]dico|question[áa]rio cl[íi]nico|sa[úu]de|patologia)' then
    raise exception 'health_document' using errcode = '22023';
  end if;

  -- "Ler de novo": sai o que este ficheiro tinha dado
  select coalesce(array_agg(distinct x.field_id), '{}') into v_affected
  from public.form_field_candidates x where x.request_id = p_request_id and x.source_file_id = p_file_id;
  delete from public.form_field_candidates x where x.request_id = p_request_id and x.source_file_id = p_file_id;
  delete from public.form_coverages c
  where c.request_id = p_request_id and c.source_file_id = p_file_id and c.origin = 'documento' and c.status = 'a_confirmar';

  for v_elem in select e from jsonb_array_elements(coalesce(case when jsonb_typeof(p_reading -> 'fields') = 'array'
                                                               then p_reading -> 'fields' end, '[]'::jsonb)) as e loop
    v_idx := v_idx + 1;
    if jsonb_typeof(v_elem) <> 'object' or jsonb_typeof(v_elem -> 'key') is distinct from 'string'
       or jsonb_typeof(v_elem -> 'value') is distinct from 'string'
       or jsonb_typeof(v_elem -> 'page') is distinct from 'number' then
      raise exception 'invalid_field' using errcode = '22023', detail = v_idx::text;
    end if;
    v_key := v_elem ->> 'key';
    select * into v_info from private.form_key_info(p_request_id, v_key);
    if not v_info.ok or v_info.mediator_only or v_info.item_position is not null or v_key = any (v_keys) then
      raise exception 'invalid_field' using errcode = '22023', detail = left(v_key, 80);
    end if;
    v_keys := v_keys || v_key;
    v_value := btrim(v_elem ->> 'value');
    v_fmethod := coalesce(v_elem ->> 'method', v_method);
    v_rlabel := nullif(btrim(coalesce(v_elem ->> 'label', '')), '');
    if v_value = '' or char_length(v_value) > 500 or v_value ~ '[[:cntrl:]]'
       or (v_elem -> 'page')::text !~ '^[0-9]{1,3}$' or (v_elem ->> 'page')::integer not between 1 and 999
       or v_fmethod not in ('pdf_text', 'ocr_mrz', 'ocr_photo')
       or (v_rlabel is not null and (char_length(v_rlabel) > 100 or v_rlabel ~ '[[:cntrl:]]')) then
      raise exception 'invalid_field' using errcode = '22023', detail = v_key;
    end if;
    v_page := (v_elem ->> 'page')::integer;
    begin
      v_box := private.parse_box(v_elem -> 'box');
    exception when others then
      raise exception 'invalid_field' using errcode = '22023', detail = v_key;
    end;
    v_field := private.form_field_row(p_request_id, v_key);
    insert into public.form_field_candidates (field_id, request_id, value, is_valid, origin, source_method,
                                              source_doc_type, source_file_id, source_page,
                                              box_x, box_y, box_w, box_h, source_label)
    values (v_field, p_request_id, v_value, coalesce(private.value_is_valid(v_info.validator, v_value), false),
            'documento', v_fmethod, v_doc_type, p_file_id, v_page,
            v_box[1], v_box[2], v_box[3], v_box[4], v_rlabel);
    v_affected := v_affected || v_field;
  end loop;

  v_idx := 0;
  for v_elem in select e from jsonb_array_elements(coalesce(case when jsonb_typeof(p_reading -> 'coverages') = 'array'
                                                               then p_reading -> 'coverages' end, '[]'::jsonb)) as e loop
    v_idx := v_idx + 1;
    if jsonb_typeof(v_elem) <> 'object' or jsonb_typeof(v_elem -> 'page') is distinct from 'number' then
      raise exception 'invalid_input' using errcode = '22023', detail = 'coverage ' || v_idx;
    end if;
    v_canon := v_elem ->> 'canonical_key';
    v_rlabel := nullif(btrim(coalesce(v_elem ->> 'read_label', '')), '');
    v_capital := nullif(btrim(coalesce(v_elem ->> 'capital', '')), '');
    v_franchise := nullif(btrim(coalesce(v_elem ->> 'franchise', '')), '');
    if (v_canon is not null and v_canon !~ '^[a-z][a-z0-9_]{1,59}$')
       or (v_canon is null and v_rlabel is null)
       or (v_rlabel is not null and (char_length(v_rlabel) > 200 or v_rlabel ~ '[[:cntrl:]]'))
       or (v_capital is not null and v_capital !~ '^[0-9]{1,12}(,[0-9]{2})?$')
       or (v_franchise is not null and (char_length(v_franchise) > 60 or v_franchise ~ '[[:cntrl:]]'))
       or (v_elem -> 'page')::text !~ '^[0-9]{1,3}$' or (v_elem ->> 'page')::integer not between 1 and 999 then
      raise exception 'invalid_input' using errcode = '22023', detail = 'coverage ' || v_idx;
    end if;
    begin
      v_box := private.parse_box(v_elem -> 'box');
    exception when others then
      raise exception 'invalid_input' using errcode = '22023', detail = 'coverage ' || v_idx;
    end;
    insert into public.form_coverages (request_id, canonical_key, read_label, capital, franchise, origin,
                                       source_method, source_file_id, source_page, box_x, box_y, box_w, box_h)
    values (p_request_id, v_canon, v_rlabel, v_capital, v_franchise, 'documento', v_method, p_file_id,
            (v_elem ->> 'page')::integer, v_box[1], v_box[2], v_box[3], v_box[4]);
    v_cov := v_cov + 1;
  end loop;

  insert into public.file_readings as r (request_id, file_id, status, doc_type, method, field_count, read_by, read_at)
  values (p_request_id, p_file_id, v_status, v_doc_type, v_method, cardinality(v_keys), v_uid, now())
  on conflict (request_id, file_id) do update
    set status = excluded.status, doc_type = excluded.doc_type, method = excluded.method,
        field_count = excluded.field_count, read_by = excluded.read_by, read_at = excluded.read_at;

  foreach v_id in array (select coalesce(array_agg(distinct a), '{}') from unnest(v_affected) as a) loop
    perform private.resolve_form_field(v_id);
  end loop;

  return query
    select p_file_id, v_status, cardinality(v_keys),
           (select count(*)::integer from public.form_fields f
             where f.request_id = p_request_id and f.source_file_id = p_file_id),
           (select count(*)::integer from public.form_fields f
             where f.request_id = p_request_id and f.in_conflict and f.field_key = any (v_keys)),
           (select count(*)::integer from public.form_field_candidates x
             where x.request_id = p_request_id and x.source_file_id = p_file_id and not x.is_valid),
           v_cov;
end;
$$;

create or replace function public.copy_client_answers(p_request_id uuid, p_map jsonb)
returns table (field_key text, value text, in_conflict boolean)
language plpgsql volatile security definer set search_path = ''
as $$
#variable_conflict use_column
declare
  v_req    public.requests%rowtype;
  v_elem   jsonb;
  v_key    text;
  v_item   uuid;
  v_pos    smallint;
  v_text   text;
  v_info   record;
  v_field  uuid;
  v_keys   text[] := '{}';
begin
  v_req := private.lock_mediator_request(p_request_id);
  if v_req.stage not in (2, 3) then
    raise exception 'wrong_stage' using errcode = 'P0001', detail = v_req.stage::text;
  end if;
  if p_map is null or jsonb_typeof(p_map) <> 'array' or jsonb_array_length(p_map) > 100 then
    raise exception 'invalid_input' using errcode = '22023';
  end if;
  for v_elem in select e from jsonb_array_elements(p_map) as e loop
    if jsonb_typeof(v_elem) <> 'object' or jsonb_typeof(v_elem -> 'key') is distinct from 'string'
       or jsonb_typeof(v_elem -> 'item_id') is distinct from 'string'
       or (v_elem ->> 'item_id') !~* '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$' then
      raise exception 'invalid_input' using errcode = '22023';
    end if;
    v_key := v_elem ->> 'key';
    v_item := (v_elem ->> 'item_id')::uuid;
    select * into v_info from private.form_key_info(p_request_id, v_key);
    if not v_info.ok or v_info.mediator_only or v_key = any (v_keys) then
      raise exception 'invalid_field' using errcode = '22023', detail = left(v_key, 80);
    end if;
    select i.position, a.text_value into v_pos, v_text
    from public.request_items i
    join public.request_item_answers a on a.request_item_id = i.id
    where i.id = v_item and i.request_id = p_request_id and i.kind = 'I';
    if not found then
      raise exception 'item_not_found' using errcode = 'P0002';
    end if;
    if v_info.item_position is not null and v_info.item_position <> v_pos then
      raise exception 'invalid_field' using errcode = '22023', detail = v_key;
    end if;
    v_keys := v_keys || v_key;
    v_field := private.form_field_row(p_request_id, v_key);
    delete from public.form_field_candidates x where x.field_id = v_field and x.origin = 'cliente';
    insert into public.form_field_candidates (field_id, request_id, value, is_valid, origin, source_method, source_item_id)
    values (v_field, p_request_id, v_text, coalesce(private.value_is_valid(v_info.validator, v_text), false),
            'cliente', 'client', v_item);
    perform private.resolve_form_field(v_field);
  end loop;
  return query
    select f.field_key, f.value, f.in_conflict from public.form_fields f
    where f.request_id = p_request_id and f.field_key = any (v_keys)
    order by f.field_key;
end;
$$;

create or replace function public.save_form_field(p_request_id uuid, p_field_key text, p_value text)
returns table (field_key text, value text, value_valid boolean, origin text, status text, updated_at timestamptz)
language plpgsql volatile security definer set search_path = ''
as $$
#variable_conflict use_column
declare
  v_uid   uuid := auth.uid();
  v_req   public.requests%rowtype;
  v_info  record;
  v_value text;
  v_field uuid;
begin
  v_req := private.lock_mediator_request(p_request_id);
  if v_req.stage not in (2, 3) then
    raise exception 'wrong_stage' using errcode = 'P0001', detail = v_req.stage::text;
  end if;
  select * into v_info from private.form_key_info(p_request_id, p_field_key);
  if not v_info.ok then
    raise exception 'invalid_field' using errcode = '22023', detail = left(coalesce(p_field_key, ''), 80);
  end if;
  v_value := nullif(btrim(coalesce(p_value, '')), '');
  if char_length(v_value) > v_info.max_len then
    raise exception 'value_too_long' using errcode = '22001', detail = v_info.max_len::text;
  end if;
  v_field := private.form_field_row(p_request_id, p_field_key);
  update public.form_fields f
     set value = v_value, value_valid = private.value_is_valid(v_info.validator, v_value),
         origin = 'mediador', source_method = 'mediator', source_doc_type = null, source_file_id = null,
         source_item_id = null, source_page = null, box_x = null, box_y = null, box_w = null, box_h = null,
         source_label = null, status = 'confirmado', chosen = false, in_conflict = false,
         confirmed_by = v_uid, confirmed_at = now(), updated_by = v_uid, updated_at = now()
   where f.id = v_field;
  return query select f.field_key, f.value, f.value_valid, f.origin, f.status, f.updated_at
               from public.form_fields f where f.id = v_field;
end;
$$;

create or replace function public.choose_form_candidate(p_candidate_id uuid)
returns table (field_key text, value text, value_valid boolean, origin text, status text, updated_at timestamptz)
language plpgsql volatile security definer set search_path = ''
as $$
#variable_conflict use_column
declare
  v_uid uuid := auth.uid();
  v_c   public.form_field_candidates%rowtype;
  v_req public.requests%rowtype;
begin
  select * into v_c from public.form_field_candidates x where x.id = p_candidate_id;
  if not found then
    if auth.uid() is null or private.my_role() is distinct from 'mediador' then
      raise exception 'request_not_found' using errcode = 'P0002';
    end if;
    raise exception 'candidate_not_found' using errcode = 'P0002';
  end if;
  v_req := private.lock_mediator_request(v_c.request_id);
  if v_req.stage not in (2, 3) then
    raise exception 'wrong_stage' using errcode = 'P0001', detail = v_req.stage::text;
  end if;
  select * into v_c from public.form_field_candidates x where x.id = p_candidate_id;
  if not found then
    raise exception 'candidate_not_found' using errcode = 'P0002';
  end if;
  if v_c.origin = 'documento' and not v_c.is_valid then
    raise exception 'invalid_candidate' using errcode = '22023';
  end if;
  update public.form_fields f
     set value = v_c.value, value_valid = v_c.is_valid, origin = v_c.origin, source_method = v_c.source_method,
         source_doc_type = v_c.source_doc_type, source_file_id = v_c.source_file_id,
         source_item_id = v_c.source_item_id, source_page = v_c.source_page,
         box_x = v_c.box_x, box_y = v_c.box_y, box_w = v_c.box_w, box_h = v_c.box_h,
         source_label = v_c.source_label, status = 'confirmado', chosen = true, in_conflict = false,
         confirmed_by = v_uid, confirmed_at = now(), updated_by = v_uid, updated_at = now()
   where f.id = v_c.field_id;
  return query select f.field_key, f.value, f.value_valid, f.origin, f.status, f.updated_at
               from public.form_fields f where f.id = v_c.field_id;
end;
$$;

create or replace function public.confirm_form_field(p_request_id uuid, p_field_key text, p_value text)
returns table (field_key text, status text, confirmed_at timestamptz)
language plpgsql volatile security definer set search_path = ''
as $$
#variable_conflict use_column
declare
  v_uid uuid := auth.uid();
  v_req public.requests%rowtype;
  v_f   public.form_fields%rowtype;
begin
  v_req := private.lock_mediator_request(p_request_id);
  if v_req.stage not in (2, 3) then
    raise exception 'wrong_stage' using errcode = 'P0001', detail = v_req.stage::text;
  end if;
  select * into v_f from public.form_fields f
  where f.request_id = p_request_id and f.field_key = p_field_key for update;
  if not found or v_f.value is null then
    raise exception 'field_empty' using errcode = 'P0001';
  end if;
  if v_f.status = 'a_confirmar' then
    if p_value is distinct from v_f.value then
      raise exception 'field_changed' using errcode = 'P0001';
    end if;
    update public.form_fields f
       set status = 'confirmado', confirmed_by = v_uid, confirmed_at = now(), updated_by = v_uid, updated_at = now()
     where f.id = v_f.id;
  end if;
  return query select f.field_key, f.status, f.confirmed_at from public.form_fields f where f.id = v_f.id;
end;
$$;

create or replace function public.confirm_form_fields_bulk(p_request_id uuid, p_fields jsonb)
returns table (field_key text, result text)
language plpgsql volatile security definer set search_path = ''
as $$
#variable_conflict use_column
declare
  v_uid  uuid := auth.uid();
  v_req  public.requests%rowtype;
  v_elem jsonb;
  v_key  text;
  v_f    public.form_fields%rowtype;
  v_res  text;
begin
  v_req := private.lock_mediator_request(p_request_id);
  if v_req.stage not in (2, 3) then
    raise exception 'wrong_stage' using errcode = 'P0001', detail = v_req.stage::text;
  end if;
  if p_fields is null or jsonb_typeof(p_fields) <> 'array' or jsonb_array_length(p_fields) > 300 then
    raise exception 'invalid_input' using errcode = '22023';
  end if;
  for v_elem in select e from jsonb_array_elements(p_fields) as e loop
    if jsonb_typeof(v_elem) <> 'object' or jsonb_typeof(v_elem -> 'key') is distinct from 'string'
       or jsonb_typeof(v_elem -> 'value') not in ('string', 'null') then
      raise exception 'invalid_input' using errcode = '22023';
    end if;
    v_key := v_elem ->> 'key';
    select * into v_f from public.form_fields f
    where f.request_id = p_request_id and f.field_key = v_key for update;
    if not found then
      v_res := 'inexistente';
    elsif v_f.status = 'confirmado' then
      v_res := 'ja_confirmado';
    elsif v_f.in_conflict then
      v_res := 'em_conflito';
    elsif v_f.value is null then
      v_res := 'vazio';
    elsif v_f.source_method = 'ocr_photo' then
      v_res := 'ocr_foto';                 -- 4.25: só um a um
    elsif (v_elem ->> 'value') is distinct from v_f.value then
      v_res := 'alterado';
    else
      update public.form_fields f
         set status = 'confirmado', confirmed_by = v_uid, confirmed_at = now(), updated_by = v_uid, updated_at = now()
       where f.id = v_f.id;
      v_res := 'confirmado';
    end if;
    field_key := v_key;
    result := v_res;
    return next;
  end loop;
end;
$$;

create or replace function public.save_form_coverage(p_request_id uuid, p_coverage_id uuid, p_action text,
  p_canonical_key text default null, p_capital text default null, p_franchise text default null)
returns table (coverage_id uuid, canonical_key text, capital text, franchise text, origin text, status text)
language plpgsql volatile security definer set search_path = ''
as $$
#variable_conflict use_column
declare
  v_uid       uuid := auth.uid();
  v_req       public.requests%rowtype;
  v_c         public.form_coverages%rowtype;
  v_capital   text := nullif(btrim(coalesce(p_capital, '')), '');
  v_franchise text := nullif(btrim(coalesce(p_franchise, '')), '');
  v_id        uuid;
begin
  v_req := private.lock_mediator_request(p_request_id);
  if v_req.stage not in (2, 3) then
    raise exception 'wrong_stage' using errcode = 'P0001', detail = v_req.stage::text;
  end if;
  if (p_canonical_key is not null and p_canonical_key !~ '^[a-z][a-z0-9_]{1,59}$')
     or (v_capital is not null and v_capital !~ '^[0-9]{1,12}(,[0-9]{2})?$')
     or (v_franchise is not null and (char_length(v_franchise) > 60 or v_franchise ~ '[[:cntrl:]]')) then
    raise exception 'invalid_input' using errcode = '22023';
  end if;
  if p_action = 'acrescentar' then
    if p_coverage_id is not null or p_canonical_key is null then
      raise exception 'invalid_input' using errcode = '22023';
    end if;
    insert into public.form_coverages (request_id, canonical_key, capital, franchise, origin, status, confirmed_by, confirmed_at)
    values (p_request_id, p_canonical_key, v_capital, v_franchise, 'mediador', 'confirmado', v_uid, now())
    returning id into v_id;
  elsif p_action in ('confirmar', 'ignorar') then
    select * into v_c from public.form_coverages c
    where c.id = p_coverage_id and c.request_id = p_request_id for update;
    if not found then
      raise exception 'coverage_not_found' using errcode = 'P0002';
    end if;
    if p_action = 'confirmar' then
      if coalesce(p_canonical_key, v_c.canonical_key) is null then
        raise exception 'invalid_input' using errcode = '22023';
      end if;
      update public.form_coverages c
         set canonical_key = coalesce(p_canonical_key, c.canonical_key),
             capital = coalesce(v_capital, c.capital), franchise = coalesce(v_franchise, c.franchise),
             status = 'confirmado', confirmed_by = v_uid, confirmed_at = now(), updated_at = now()
       where c.id = v_c.id;
    else
      update public.form_coverages c
         set status = 'ignorada', confirmed_by = v_uid, confirmed_at = now(), updated_at = now()
       where c.id = v_c.id;
    end if;
    v_id := v_c.id;
  else
    raise exception 'invalid_action' using errcode = '22023';
  end if;
  return query select c.id, c.canonical_key, c.capital, c.franchise, c.origin, c.status
               from public.form_coverages c where c.id = v_id;
end;
$$;

create or replace function public.get_form_status(p_request_id uuid)
returns table (stage smallint, items_total integer, items_accepted integer, items_por_rever integer,
               items_pedido_de_novo integer, required_total integer, required_confirmed integer,
               missing_or_invalid integer, conflicts integer, read_unconfirmed integer,
               read_unconfirmed_ocr_photo integer, client_unconfirmed integer, coverages_unassociated integer,
               unresolved_count integer, export_count integer, last_export_at timestamptz)
language sql stable security definer set search_path = ''
as $$
  select q.stage, c.items_total, c.items_accepted, c.items_por_rever, c.items_pedido_de_novo, c.required_total,
         c.required_confirmed, c.missing_or_invalid, c.conflicts, c.read_unconfirmed, c.read_unconfirmed_ocr_photo,
         c.client_unconfirmed, c.coverages_unassociated, c.unresolved_count,
         (select count(*)::integer from public.form_exports e where e.request_id = q.id),
         (select max(e.exported_at) from public.form_exports e where e.request_id = q.id)
  from public.requests q
  cross join lateral private.form_counts(q.id) c
  where q.id = p_request_id and private.mediator_sees_submitted_request(q.id);
$$;

create or replace function public.register_form_export(p_request_id uuid, p_format text, p_expected_unresolved integer)
returns table (export_id uuid, exported_at timestamptz, unresolved_count integer)
language plpgsql volatile security definer set search_path = ''
as $$
#variable_conflict use_column
declare
  v_uid uuid := auth.uid();
  v_req public.requests%rowtype;
  v_c   record;
  v_id  uuid;
  v_at  timestamptz;
begin
  v_req := private.lock_mediator_request(p_request_id);
  if v_req.stage < 2 then
    raise exception 'wrong_stage' using errcode = 'P0001', detail = v_req.stage::text;
  end if;
  if p_format is null or p_format not in ('pdf', 'xlsx') then
    raise exception 'invalid_input' using errcode = '22023';
  end if;
  select * into v_c from private.form_counts(p_request_id);
  if v_c.read_unconfirmed > 0 then
    raise exception 'unconfirmed_read_fields' using errcode = 'P0001', detail = v_c.read_unconfirmed::text;
  end if;
  if p_expected_unresolved is distinct from v_c.unresolved_count then
    raise exception 'form_changed' using errcode = 'P0001', detail = v_c.unresolved_count::text;
  end if;
  insert into public.form_exports (request_id, office_id, format, unresolved_count, exported_by)
  values (p_request_id, private.my_office_id(), p_format, v_c.unresolved_count, v_uid)
  returning id, form_exports.exported_at into v_id, v_at;
  export_id := v_id;
  exported_at := v_at;
  unresolved_count := v_c.unresolved_count;
  return next;
end;
$$;

create or replace function public.get_form_metrics(p_request_id uuid)
returns table (doc_type text, method text, auto_filled bigint, confirmed_unchanged bigint, corrected bigint)
language sql stable security definer set search_path = ''
as $$
  select f.auto_doc_type, f.auto_method, count(*),
         count(*) filter (where f.status = 'confirmado' and f.origin = 'documento' and not f.chosen),
         count(*) filter (where f.status = 'confirmado' and (f.origin is distinct from 'documento' or f.chosen))
  from public.form_fields f
  where f.request_id = p_request_id and f.auto_filled and private.mediator_sees_submitted_request(f.request_id)
  group by f.auto_doc_type, f.auto_method
  order by 1, 2;
$$;

-- -----------------------------------------------------------------------------
-- 12. RPCs novas: regras de leitura
-- -----------------------------------------------------------------------------
create or replace function public.create_insurer_rule(p_insurer_key text, p_insurance_type_code text,
  p_source_label text, p_target_kind text, p_target_key text)
returns table (rule_id uuid, insurer_key text, insurance_type_code text, source_label text,
               target_kind text, target_key text, created_at timestamptz)
language plpgsql volatile security definer set search_path = ''
as $$
#variable_conflict use_column
declare
  v_uid    uuid := auth.uid();
  v_office uuid;
  v_label  text := btrim(regexp_replace(coalesce(p_source_label, ''), '[[:space:]]+', ' ', 'g'));
  v_id     uuid;
begin
  if v_uid is null or private.my_role() is distinct from 'mediador' then
    raise exception 'not_authorized' using errcode = '42501';
  end if;
  v_office := private.my_office_id();
  if v_office is null or not exists (select 1 from public.consent_grants g
                                     where g.office_id = v_office and g.status = 'ativa') then
    raise exception 'not_authorized' using errcode = '42501';
  end if;
  -- forma de valor primeiro: o motivo certo mesmo quando o "rótulo" é só um número
  if private.label_looks_like_value(v_label) then
    raise exception 'label_looks_like_value' using errcode = '22023';
  end if;
  if p_insurer_key is null or p_insurer_key !~ '^[a-z][a-z0-9_]{1,49}$'
     or not exists (select 1 from public.insurance_types t where t.code = p_insurance_type_code)
     or p_target_kind is null or p_target_kind not in ('campo', 'cobertura')
     or (p_target_kind = 'campo' and not exists (
           select 1 from public.form_field_defs d
           where d.field_key = p_target_key and not d.mediator_only
             and (d.insurance_type_code is null or d.insurance_type_code = p_insurance_type_code)))
     or (p_target_kind = 'cobertura' and coalesce(p_target_key, '') !~ '^[a-z][a-z0-9_]{1,59}$')
     or char_length(v_label) not between 2 and 100 or v_label ~ '[[:cntrl:]<>]' or v_label !~ '[[:alpha:]]' then
    raise exception 'invalid_input' using errcode = '22023';
  end if;
  insert into public.insurer_rules as r (office_id, insurer_key, insurance_type_code, source_label, target_kind,
                                         target_key, created_by)
  values (v_office, p_insurer_key, p_insurance_type_code, v_label, p_target_kind, p_target_key, v_uid)
  on conflict (office_id, insurer_key, insurance_type_code, lower(source_label)) do update
    set target_kind = excluded.target_kind, target_key = excluded.target_key,
        created_by = excluded.created_by, created_at = now(), source_label = excluded.source_label
  returning r.id into v_id;
  return query select r.id, r.insurer_key, r.insurance_type_code, r.source_label, r.target_kind, r.target_key,
                      r.created_at
               from public.insurer_rules r where r.id = v_id;
end;
$$;

create or replace function public.delete_insurer_rule(p_rule_id uuid)
returns boolean
language plpgsql volatile security definer set search_path = ''
as $$
begin
  if auth.uid() is null or private.my_role() is distinct from 'mediador' then
    raise exception 'rule_not_found' using errcode = 'P0002';
  end if;
  delete from public.insurer_rules r where r.id = p_rule_id and r.office_id = private.my_office_id();
  if not found then
    raise exception 'rule_not_found' using errcode = 'P0002';
  end if;
  return true;
end;
$$;

create or replace function public.list_insurer_rules()
returns table (rule_id uuid, insurer_key text, insurance_type_code text, source_label text, target_kind text,
               target_key text, created_by_name text, created_at timestamptz)
language sql stable security definer set search_path = ''
as $$
  select r.id, r.insurer_key, r.insurance_type_code, r.source_label, r.target_kind, r.target_key,
         p.full_name, r.created_at
  from public.insurer_rules r
  left join public.profiles p on p.id = r.created_by
  where private.my_role() = 'mediador' and r.office_id = private.my_office_id()
  order by r.insurer_key, r.insurance_type_code, lower(r.source_label);
$$;

-- -----------------------------------------------------------------------------
-- 13. RPCs novas: etapas
-- -----------------------------------------------------------------------------
create or replace function public.start_review(p_request_id uuid)
returns table (request_id uuid, stage smallint, review_started_at timestamptz)
language plpgsql volatile security definer set search_path = ''
as $$
#variable_conflict use_column
declare
  v_uid uuid := auth.uid();
  v_req public.requests%rowtype;
  v_c   record;
  v_at  timestamptz;
  v_office text;
begin
  v_req := private.lock_mediator_request(p_request_id);
  if v_req.stage <> 2 then
    raise exception 'stage_changed' using errcode = 'P0001', detail = v_req.stage::text;
  end if;
  select * into v_c from private.form_counts(p_request_id);
  if v_c.items_total - v_c.items_accepted > 0 then
    raise exception 'items_pending' using errcode = 'P0001', detail = (v_c.items_total - v_c.items_accepted)::text;
  end if;
  update public.requests q set stage = 3 where q.id = p_request_id returning q.review_started_at into v_at;
  insert into public.request_audit (request_id, client_id, office_id, insurance_type_code, action, actor_id,
                                    from_stage, to_stage)
  values (p_request_id, v_req.client_id, private.my_office_id(), v_req.insurance_type_code, 'stage_changed',
          v_uid, 2, 3);
  select o.name into v_office from public.offices o where o.id = private.my_office_id();
  perform private.notify(v_req.client_id, 'pedido_em_analise',
    'O seu pedido de ' || v_req.type_name || ' está em análise', v_office, 'request', p_request_id);
  request_id := p_request_id;
  stage := 3;
  review_started_at := v_at;
  return next;
end;
$$;

create or replace function public.mark_sent_to_insurers(p_request_id uuid)
returns table (request_id uuid, stage smallint, sent_to_insurers_at timestamptz)
language plpgsql volatile security definer set search_path = ''
as $$
#variable_conflict use_column
declare
  v_uid uuid := auth.uid();
  v_req public.requests%rowtype;
  v_at  timestamptz;
  v_office text;
begin
  v_req := private.lock_mediator_request(p_request_id);
  if v_req.stage <> 3 then
    raise exception 'stage_changed' using errcode = 'P0001', detail = v_req.stage::text;
  end if;
  if not exists (select 1 from public.form_exports e where e.request_id = p_request_id) then
    raise exception 'export_required' using errcode = 'P0001';
  end if;
  update public.requests q set stage = 4 where q.id = p_request_id returning q.sent_to_insurers_at into v_at;
  insert into public.request_audit (request_id, client_id, office_id, insurance_type_code, action, actor_id,
                                    from_stage, to_stage)
  values (p_request_id, v_req.client_id, private.my_office_id(), v_req.insurance_type_code, 'stage_changed',
          v_uid, 3, 4);
  select o.name into v_office from public.offices o where o.id = private.my_office_id();
  perform private.notify(v_req.client_id, 'pedido_enviado_seguradoras',
    'O seu pedido de ' || v_req.type_name || ' foi enviado às seguradoras', v_office, 'request', p_request_id);
  request_id := p_request_id;
  stage := 4;
  sent_to_insurers_at := v_at;
  return next;
end;
$$;

-- -----------------------------------------------------------------------------
-- 14. Perfil do mediador e agregados do admin
-- -----------------------------------------------------------------------------
create or replace function public.set_my_phone(p_phone text)
returns text
language plpgsql volatile security definer set search_path = ''
as $$
declare
  v_phone text := nullif(regexp_replace(coalesce(p_phone, ''), '[[:space:]]', '', 'g'), '');
begin
  if auth.uid() is null or private.my_role() is distinct from 'mediador' then
    raise exception 'not_authorized' using errcode = '42501';
  end if;
  if v_phone is not null and v_phone !~ '^\+?[0-9]{9,15}$' then
    raise exception 'invalid_phone' using errcode = '22023';
  end if;
  update public.profiles p set phone = v_phone where p.id = auth.uid();
  return v_phone;
end;
$$;

create or replace function public.admin_review_metrics()
returns table (metric text, dimension text, value bigint)
language sql stable security definer set search_path = ''
as $$
  select x.metric, x.dimension, x.value
  from (
    select 'campos_preenchidos_auto'::text as metric,
           coalesce(f.auto_doc_type, '-') || ':' || coalesce(f.auto_method, '-') as dimension, count(*) as value
    from public.form_fields f where f.auto_filled
    group by 2
    union all
    select 'campos_confirmados_sem_alteracao', coalesce(f.auto_doc_type, '-') || ':' || coalesce(f.auto_method, '-'),
           count(*)
    from public.form_fields f
    where f.auto_filled and f.status = 'confirmado' and f.origin = 'documento' and not f.chosen
    group by 2
    union all
    select 'campos_corrigidos', coalesce(f.auto_doc_type, '-') || ':' || coalesce(f.auto_method, '-'), count(*)
    from public.form_fields f
    where f.auto_filled and f.status = 'confirmado' and (f.origin is distinct from 'documento' or f.chosen)
    group by 2
    union all
    select 'itens_pedidos_de_novo', '', count(*)
    from public.request_item_review_events e where e.action = 'reaberto'
    union all
    select 'verificacao', c.outcome || ':' || c.reason || ':' || c.choice, sum(c.count)::bigint
    from public.upload_check_counts c group by 2
    union all
    select 'exportacoes', e.format, count(*) from public.form_exports e group by 2
    union all
    select 'pedidos_por_etapa', q.stage::text, count(*) from public.requests q group by 2
  ) x
  where private.my_role() = 'admin'
  order by 1, 2;
$$;

-- -----------------------------------------------------------------------------
-- 15. Execução: nada para public/anon; authenticated nas RPCs
-- -----------------------------------------------------------------------------
revoke execute on function
  public.save_item_answer(uuid, text), public.remove_request_file(uuid),
  public.replace_request_file(uuid, text, text), public.get_request_responses(uuid),
  public.set_file_check(uuid, text), public.record_upload_check(uuid, text, text, text),
  public.get_my_reopened_items(uuid), public.resubmit_request(uuid), public.get_request_contacts(uuid),
  public.get_request_review(uuid), public.review_item(uuid, text, text),
  public.accept_pending_items(uuid, uuid[]), public.send_reopen_requests(uuid, integer),
  public.get_form(uuid), public.save_document_reading(uuid, uuid, jsonb), public.copy_client_answers(uuid, jsonb),
  public.save_form_field(uuid, text, text), public.choose_form_candidate(uuid),
  public.confirm_form_field(uuid, text, text), public.confirm_form_fields_bulk(uuid, jsonb),
  public.save_form_coverage(uuid, uuid, text, text, text, text), public.get_form_status(uuid),
  public.register_form_export(uuid, text, integer), public.get_form_metrics(uuid),
  public.create_insurer_rule(text, text, text, text, text), public.delete_insurer_rule(uuid),
  public.list_insurer_rules(), public.start_review(uuid), public.mark_sent_to_insurers(uuid),
  public.set_my_phone(text), public.admin_review_metrics()
  from public, anon;

grant execute on function
  public.save_item_answer(uuid, text), public.remove_request_file(uuid),
  public.replace_request_file(uuid, text, text), public.get_request_responses(uuid),
  public.set_file_check(uuid, text), public.record_upload_check(uuid, text, text, text),
  public.get_my_reopened_items(uuid), public.resubmit_request(uuid), public.get_request_contacts(uuid),
  public.get_request_review(uuid), public.review_item(uuid, text, text),
  public.accept_pending_items(uuid, uuid[]), public.send_reopen_requests(uuid, integer),
  public.get_form(uuid), public.save_document_reading(uuid, uuid, jsonb), public.copy_client_answers(uuid, jsonb),
  public.save_form_field(uuid, text, text), public.choose_form_candidate(uuid),
  public.confirm_form_field(uuid, text, text), public.confirm_form_fields_bulk(uuid, jsonb),
  public.save_form_coverage(uuid, uuid, text, text, text, text), public.get_form_status(uuid),
  public.register_form_export(uuid, text, integer), public.get_form_metrics(uuid),
  public.create_insurer_rule(text, text, text, text, text), public.delete_insurer_rule(uuid),
  public.list_insurer_rules(), public.start_review(uuid), public.mark_sent_to_insurers(uuid),
  public.set_my_phone(text), public.admin_review_metrics()
  to authenticated;

revoke execute on function
  public.trg_request_files_guard(), public.trg_request_item_answers_guard(),
  public.trg_answer_drafts_guard(), public.trg_form_no_ia()
  from public, anon, authenticated;

commit;
