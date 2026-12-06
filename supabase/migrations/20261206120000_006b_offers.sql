-- =============================================================================
-- Migração 20261206120000_006b_offers
-- Objetivo : feature 006b Pedido público: ofertas indicativas (criar, editar 1
--            vez, intervalo com teto de 1,35x, nota sem contactos, máx. 3,
--            cegas entre escritórios, validade), leitura das ofertas pelo
--            titular, escolha atómica e idempotente (concessão + pedido normal
--            pelo private.add_client_request da 005a, com a decisão 3: retirar
--            ou manter o acesso do escritório anterior na mesma transação),
--            confirmação do prémio firme (desvio, motivo acima do máximo,
--            prazo de 3 dias úteis contado no servidor com feriados
--            nacionais), "Recusar" (final, o acesso mantém-se), "Bloquear
--            cliente" pelo resumo sem saber quem é e desbloquear,
--            notificações sem dados pessoais, auditoria.
-- Data     : 2026-12-06
-- Estado   : NÃO APLICADA (o lead aplica pela API de gestão depois de mostrar
--            o resumo ao Henrique no gate 3; atualizar esta linha depois).
--            Aplicar DEPOIS da 20261205120000_006a2_qa_fixes.
-- Spec     : docs/features/006-pedido-publico/02-spec.md (stories 3.4-3.9,
--            5.6-5.10, 6, 7.3; matriz da story 9 aplicável)
-- Design   : docs/features/006-pedido-publico/03-design.md ("Gate 2 da 006b",
--            ecrãs 9 a 18; decisões 1 a 7 aprovadas a 06/12)
-- Testes   : supabase/tests/006b_isolation_matrix.sql (DO único, termina em
--            erro propositado = ROLLBACK)
--
-- =============================================================================
-- RESUMO PARA O HENRIQUE
-- =============================================================================
--  * Os escritórios passam a poder dar UMA oferta indicativa por pedido
--    público (máx. 3 por pedido), alterá-la uma vez, e nunca veem as ofertas
--    dos outros nem quem é o cliente.
--  * A cliente vê as ofertas e escolhe uma. Escolher dá acesso aos dados a
--    esse escritório e cria-lhe um pedido normal, tudo de uma vez (ou nada).
--    Se já tinha escolhido outra (o escritório recusou ou não confirmou em 3
--    dias úteis), decide na mesma operação se retira ou mantém o acesso ao
--    anterior.
--  * O escritório escolhido confirma o prémio; acima do máximo da oferta tem
--    de dar um motivo. Pode recusar o pedido (final; o acesso mantém-se até a
--    cliente o retirar). Pode bloquear quem publicou um pedido sem saber quem
--    é, e desbloquear numa lista própria.
--  * Listas novas A REVER PELO HENRIQUE (são dados, mudam-se sem nova versão
--    da app): seguradoras (as da 004a sem as só de vida/saúde, + "Outra"),
--    franquias de Automóvel e de Multirriscos, motivos do prémio acima do
--    máximo. Feriados nacionais de 2026 e 2027 (acrescentar 2028 até ao fim
--    de 2027).
--  * NADA DESTRUTIVO PARA DADOS: 0 linhas apagadas ou alteradas. Tabelas
--    novas (ofertas, escolhas, recusas, bloqueios, feriados e a auditoria
--    própria da 006b, todas fechadas à app) e funções novas; uma regra de valores alargada (o tipo de entrada de um
--    envio passa a aceitar 'oferta'); funções existentes recriadas com o
--    mesmo nome (2 delas com colunas novas no fim, por isso são apagadas e
--    criadas de novo na mesma transação: get_my_public_request e
--    list_my_public_requests).
--
-- =============================================================================
-- CONTRATO (para o flutter-dev)
-- =============================================================================
-- Regras gerais (iguais à 006a)
--  * Sessão obrigatória; anon sem EXECUTE e sem tabelas. Identidade SEMPRE
--    de auth.uid(): nenhuma RPC recebe o id do cliente nem o escritório.
--  * Erros: a app decide pelo `message` do PostgrestException (código estável
--    em inglês); `code` = SQLSTATE; `details` = contexto quando indicado.
--    Nunca mostrar `message` ao utilizador.
--  * Leituras sem acesso = 0 linhas. O admin recebe 0 linhas em tudo.
--  * Tabelas novas SEM privilégios para a app: tudo por RPC. Chamar as RPCs
--    pelo rpc() normal (POST).
--  * Datas: `date` = dia em Europe/Lisbon (mostrar sem hora); timestamptz =
--    instante exato.
--  * Dinheiro: numeric com 2 casas (euros). Mensal = round(anual/12), inteiro.
--
-- ---- Estados do pedido público (006a + 006b; calculados a cada leitura) ----
--   a_espera      publicado, 0 ofertas, antes de offers_until
--   com_ofertas   1 ou 2 ofertas, antes de offers_until (pode escolher já)
--   para_escolher já não aceita ofertas (3.ª oferta ou offers_until), sem
--                 escolha, antes de choose_until
--   escolhido     há uma escolha em vigor sem prémio confirmado
--   confirmado    o escritório escolhido confirmou o prémio
--   sem_ofertas   offers_until passou com 0 ofertas
--   expirado      choose_until passou sem nenhuma escolha ("Terminou sem
--                 escolha a {choose_until}")
--   cancelado     a cliente cancelou (só antes da escolha)
--   offers_until  = o mais cedo entre open_until (5 dias), a chegada da 3.ª
--                   oferta e a 1.ª escolha. Antes de passar: "Aceita ofertas
--                   até {offers_until}".
--   choose_until  = offers_until + 14 dias.
--   "Em curso" (limite de 2 por tipo): a_espera, com_ofertas, para_escolher,
--   e escolhido enquanto now() < choose_until.
--   choice_state (só com escolha): 'a_confirmar' (dentro do prazo de 3 dias
--     úteis) | 'prazo_passado' | 'recusado' (o escritório recusou) |
--     'acesso_retirado' (a cliente retirou o acesso pela 001) | 'confirmado'.
--   can_choose: a cliente pode escolher (outra) oferta agora. choose_block
--     quando não pode: 'no_offers' | 'choice_pending' (escolha à espera da
--     confirmação, dentro do prazo) | 'choice_confirmed' (prémio confirmado e
--     acesso ativo: retirar primeiro) | 'closed' (cancelado, sem ofertas,
--     expirado ou choose_until passado).
--
-- ---- Catálogo das ofertas ---------------------------------------------------
-- get_offer_catalog()
--   -> setof (type_code text, type_name text,
--             insurers jsonb,       -- [{value, label}] por ordem; 'outra' no fim
--             coverages jsonb,      -- [{value, label}] as 5 do tipo, por ordem
--             deductibles jsonb,    -- [{value, label}]
--             confirm_reasons jsonb,-- [{value, label}] motivos acima do máximo
--             ratio_max numeric,    -- 1.35
--             valid_days_min int, valid_days_max int,  -- 7, 30
--             note_max int,         -- 200
--             premium_cap numeric)  -- 1000000 (teto de sanidade)
--   1 linha por tipo público. Qualquer autenticado.
--
-- ---- Linha de oferta do ESCRITÓRIO (OFFICE_OFFER_ROW) -------------------------
--   (offer_id uuid, public_request_id uuid, ref text, type_code text,
--    type_name text, district text, district_label text,
--    office_name text, office_district text, office_district_label text,
--    asf_number text,
--    insurer text,             -- código da lista ou 'outra'
--    insurer_label text,       -- o rótulo, ou o nome escrito com 'outra'
--    insurer_other text|null,
--    premium_min numeric, premium_max numeric, monthly_min int, monthly_max int,
--    coverages jsonb,          -- [{value, label, included boolean}] as 5 do
--                              -- tipo, pela ordem (para "Sem {cobertura}")
--    deductible text, deductible_label text,
--    valid_days int, valid_until date,   -- "Válida até {valid_until}"
--    note text|null,
--    created_at timestamptz,   -- "Enviada a {data, hora}"
--    edited_at timestamptz|null,  -- "Alterada a {data}"
--    can_edit boolean,         -- ainda não alterada E o pedido continua aberto
--                              -- a este escritório
--    status text,              -- 'enviada' | 'escolhida' | 'nao_escolhida' |
--                              -- 'expirada' | 'cancelado'
--    status_at timestamptz,    -- data do carimbo (envio, escolha, fecho,
--                              -- fim da validade, cancelamento)
--    request_id uuid|null)     -- só 'escolhida' com acesso ativo: "Abrir o
--                              -- pedido" (o pedido normal)
--   NUNCA client_id, nem quem foi escolhido, nem ofertas de outros. Um
--   escritório escolhido e depois trocado vê 'nao_escolhida'. Os outros veem
--   'enviada' até o pedido fechar (confirmado, expirado, ou escolhido com
--   choose_until passado) e depois 'nao_escolhida'. Ofertas a um cliente que o
--   escritório bloqueou não aparecem.
--
-- ---- Mediador: ofertas --------------------------------------------------------
-- create_public_request_offer(p_idempotency_key uuid, p_public_request_id uuid,
--     p_insurer text, p_insurer_other text, p_premium_min numeric,
--     p_premium_max numeric, p_coverages text[], p_deductible text,
--     p_valid_days integer, p_note text default null)
--   "Enviar oferta". p_idempotency_key: gerada uma vez ao abrir a página e
--   reenviada igual em "Tentar de novo"/duplo toque: mesma chave + mesmo
--   conteúdo = a mesma linha com replayed = true.
--   p_insurer: código de insurers; 'outra' exige p_insurer_other (1-60, sem
--   contactos), senão p_insurer_other é ignorado. Prémios > 0, 2 casas,
--   máx. <= round(1,35 x mín., 2) e máx. >= mín. Coberturas: 1 a 5 códigos do
--   tipo, sem repetir. Franquia: código da lista do tipo. Validade 7-30 dias:
--   valid_until = hoje (Lisboa) + p_valid_days. Nota: aparada, vazia = null,
--   até 200, sem contactos.
--   -> setof (OFFICE_OFFER_ROW, replayed boolean)   (1 linha)
--   Cria auditoria 'offer_created' e notifica a cliente (sino).
--   Erros:
--     not_authorized        42501  não é mediador com escritório
--     invalid_input         22023  details: 'idempotency_key' | 'insurer' |
--                                  'insurer_other' | 'coverages' |
--                                  'deductible' | 'valid_days' | 'note' (< >)
--     invalid_premium       22023  details: 'min' (<= 0, > teto, > 2 casas) |
--                                  'max' (idem) | 'order' (máx. < mín.) |
--                                  'ratio' (máx. > 1,35 x mín.)
--     note_too_long         22001  details '200'
--     note_has_contact      22023  details 'note' | 'insurer_other'
--                                  ("A nota não pode ter contactos. ...")
--     offers_closed         55000  o pedido já não aceita ofertas deste
--                                  escritório: fechado, 3 ofertas, já deu uma
--                                  (com outra chave), deixou de ser elegível,
--                                  não existe. Não distingue.
--     idempotency_key_reused 22023 a mesma chave com conteúdo diferente
--
-- update_public_request_offer(p_idempotency_key uuid, p_offer_id uuid,
--     p_insurer text, p_insurer_other text, p_premium_min numeric,
--     p_premium_max numeric, p_coverages text[], p_deductible text,
--     p_valid_days integer, p_note text default null)
--   "Guardar alterações" (1 só vez; valid_until recalculado a partir de hoje).
--   Mesma chave + mesmo conteúdo depois de guardar = replayed = true.
--   -> setof (OFFICE_OFFER_ROW, replayed boolean)   (1 linha)
--   Erros: os da criação (exceto offers_closed: ver abaixo) e
--     offer_not_found       P0002  não é do escritório
--     offer_already_edited  55000  já foi alterada (com outra chave)
--     offers_closed         55000  o pedido já não está aberto a este escritório
--
-- get_my_office_offer(p_public_request_id uuid)
--   "A sua oferta" no resumo (e para abrir "Alterar a oferta").
--   -> setof OFFICE_OFFER_ROW   (0 ou 1 linha)
--
-- list_my_office_offers(p_limit int default 25, p_offset int default 0)
--   "As minhas ofertas", das mais recentes (created_at desc).
--   -> setof (OFFICE_OFFER_ROW, total_count bigint)
--
-- my_office_offer_ids(p_public_request_ids uuid[])   (máx. 200 ids)
--   "1 de 3 · inclui a sua" na lista: passar os ids da página de
--   list_public_requests. -> setof (public_request_id uuid, offer_id uuid)
--   (só os pedidos onde o escritório deu oferta). Erros: invalid_input 22023
--   (> 200 ids).
-- list_public_requests / get_public_request_summary (006a): sem mudanças de
--   colunas; offers_count passa a ser real. No resumo, "A sua oferta" vem de
--   get_my_office_offer.
--
-- ---- Mediador: pedido nascido da escolha ------------------------------------
-- get_request_public_context(p_request_id uuid)
--   Secções "Confirmar o prémio" e "Pedido público" (mediador do escritório
--   escolhido que vê o pedido pela 001) e secção "Pedido público" no ecrã de
--   resposta da cliente titular. 0 linhas = o pedido não nasceu de uma
--   escolha, ou sem acesso.
--   -> setof REQUEST_CONTEXT_ROW =
--      (request_id uuid, public_request_id uuid, ref text, type_code text,
--       type_name text, district text, district_label text,
--       summary jsonb,          -- [{key, ref, label, value, value_label}]
--       offer jsonb,            -- a oferta escolhida: {offer_id, office_name,
--                               -- office_district_label, asf_number, insurer,
--                               -- insurer_label, premium_min, premium_max,
--                               -- monthly_min, monthly_max, coverages,
--                               -- deductible, deductible_label, valid_until,
--                               -- note, created_at, edited_at}
--       chosen_at timestamptz,
--       confirm_until date,     -- "Tem até {data} (3 dias úteis)"
--       confirm_deadline_passed boolean,  -- "Prazo de confirmação passado a
--                                         -- {confirm_until}"; ainda pode
--       is_current boolean,     -- false: "O cliente escolheu outra oferta.
--                               -- Este prémio já não pode ser confirmado."
--       can_confirm boolean,    -- is_current, sem confirmação, sem recusa
--       confirmed_premium numeric|null, confirmed_at timestamptz|null,
--       confirm_reason text|null, confirm_reason_label text|null,
--       above_max_pct int|null, -- ceil((firme - máx) / máx x 100), só acima
--       over_threshold boolean, -- firme > 1,10 x máximo (3.9)
--       refused_at timestamptz|null)
--
-- confirm_public_request_premium(p_request_id uuid, p_premium numeric,
--                                p_reason text default null)
--   "Confirmar prémio". p_reason obrigatório (código de confirm_reasons) só
--   quando p_premium > premium_max; senão é ignorado. Uma só vez: repetir com
--   o mesmo valor (e motivo) = a mesma linha com replayed = true. Possível
--   depois do prazo enquanto a cliente não escolher outra (6.2).
--   -> setof (REQUEST_CONTEXT_ROW, replayed boolean)   (1 linha)
--   Notifica a cliente; auditoria 'premium_confirmed'.
--   Erros: not_authorized 42501; request_not_found P0002 (não é do
--   escritório, sem acesso, ou não nasceu de uma escolha); invalid_premium
--   22023 details 'premium'; reason_required 22023; invalid_input 22023
--   details 'reason'; choice_superseded 55000 (a cliente escolheu outra);
--   request_refused 55000; already_confirmed 55000 (valor diferente).
--
-- refuse_client_request(p_request_id uuid)
--   "Recusar o pedido" (005 2.5 e 6.3): qualquer pedido de origem cliente ao
--   escritório, etapa 1 a 3. Final, sem motivo; o acesso mantém-se. Depois
--   disto o pedido não muda de etapa e a cliente não edita respostas
--   (request_locked). Idempotente (replayed = true).
--   -> setof (request_id uuid, refused_at timestamptz, replayed boolean)
--   Notifica a cliente ("{escritório} não pode aceitar o seu pedido de
--   {tipo}"); auditoria 'request_refused'.
--   Erros: not_authorized 42501; request_not_found P0002 (não o vê);
--   invalid_input 22023 details 'origin' (pedido do mediador);
--   request_closed 55000 (etapa 4); premium_confirmed 55000 (pedido de uma
--   escolha já com prémio confirmado).
--
-- get_request_refusals(p_request_ids uuid[])   (máx. 200 ids)
--   Para mostrar "Recusado" (mediador: pedidos que vê; cliente: os seus).
--   -> setof (request_id uuid, refused_at timestamptz)  (só os recusados)
--   Erros: invalid_input 22023 (> 200 ids).
--
-- ---- Mediador: bloquear -----------------------------------------------------
-- block_public_request_client(p_public_request_id uuid)
--   "Bloquear este cliente" no resumo (o pedido tem de estar visível ao
--   escritório, ou o escritório tem uma oferta nele que não é a escolhida).
--   Nunca devolve quem é. Idempotente: já bloqueado = replayed = true.
--   Efeitos: o escritório deixa de ver todos os pedidos públicos dessa
--   pessoa; as ofertas desse escritório a essa pessoa passam a
--   'indisponivel' para ela; create_client_requests (005a) recusa com
--   office_not_accepting; client_request_offices mostra o escritório com
--   unavailable_reason = 'not_accepting'. Sem notificação a ninguém.
--   -> setof (block_id uuid, ref text, type_code text, type_name text,
--             blocked_at timestamptz, replayed boolean)
--   Erros: not_authorized 42501; request_not_found P0002.
--
-- list_public_request_blocks()
--   "Bloqueados por pedido público" (bloqueios ativos do escritório feitos
--   pelo resumo), mais recentes primeiro. A linha da conta só aparece com 1+.
--   -> setof (block_id uuid, ref text, type_code text, type_name text,
--             blocked_at timestamptz)
--
-- unblock_public_request_client(p_block_id uuid)
--   "Desbloquear" (sem confirmação). Idempotente.
--   -> setof (block_id uuid, unblocked_at timestamptz, replayed boolean)
--   Erros: not_authorized 42501; block_not_found P0002.
--
-- ---- Cliente ----------------------------------------------------------------
-- get_my_public_request(p_id) e list_my_public_requests(p_limit, p_offset)
--   (006a): as mesmas colunas + no fim CLIENT_STATE_COLS =
--     (offers_until timestamptz, choose_until timestamptz,
--      can_choose boolean, choose_block text|null, choice_state text|null,
--      chosen_offer_id uuid, chosen_office_id uuid, chosen_office_name text,
--      chosen_at timestamptz, confirm_until date, chosen_request_id uuid,
--      chosen_batch_id uuid,       -- "Responder ao pedido":
--                                  -- get_client_request_batch(batch, tipo)
--      chosen_premium_min numeric, chosen_premium_max numeric,
--      confirmed_premium numeric, confirmed_at timestamptz,
--      above_max_pct int, over_threshold boolean,
--      confirm_reason text, confirm_reason_label text,
--      refused_at timestamptz,
--      confirm_until_if_chosen_now date)  -- passo 3 de "O que acontece a
--                                         -- seguir" na página de escolha
--   closed_at passa a cobrir expirado (choose_until) e confirmado
--   (confirmed_at). ongoing_count segue a regra "em curso" acima.
--
-- list_my_public_request_offers(p_public_request_id uuid)
--   Secção Ofertas, por ordem de chegada (position 1..3).
--   -> setof (offer_id uuid, position int, received_at timestamptz,
--             edited_at timestamptz|null,    -- "Alterada a {data}"
--             office_id uuid, office_name text, office_district_label text,
--             asf_number text,
--             insurer text, insurer_label text, premium_min numeric,
--             premium_max numeric, monthly_min int, monthly_max int,
--             coverages jsonb, deductible text, deductible_label text,
--             valid_until date, note text,
--             status text,       -- 'disponivel' | 'escolhida' (a escolha em
--                                -- vigor) | 'substituida' (escolhida antes)
--                                -- | 'expirada' | 'indisponivel' ("Já não
--                                -- disponível": sem valores; insurer, prémios,
--                                -- coberturas, franquia, validade e nota a
--                                -- null; sem motivo)
--             can_choose boolean,
--             chosen_at timestamptz|null,
--             access text|null,  -- concessão com este escritório agora:
--                                -- 'ativa' | 'pendente' | 'retirada' |
--                                -- 'recusada' | null
--             access_withdrawn_at timestamptz|null)  -- 'retirada': variante
--                                -- "voltar a dar acesso" ("Retirou o acesso a
--                                -- este escritório a {data}")
--   0 linhas: sem ofertas ou pedido que não é seu.
--
-- choose_public_request_offer(p_idempotency_key uuid, p_offer_id uuid,
--                             p_consent_version text,
--                             p_previous_access text default null)
--   "Dar acesso e escolher". Atómica: concessão ativa ao escritório da
--   oferta (cria, ativa a pendente, ou usa a ativa), 1 envio da 005a com 1
--   pedido (origin 'cliente', added_via 'oferta'), a escolha, auditoria e
--   notificação aos mediadores do escritório. Falha = nada criado.
--   p_consent_version: a versão em vigor do texto da 001
--     (current_consent_version()), mostrada com o nome do escritório.
--   p_previous_access (decisão 3): obrigatório ('retirar' | 'manter') quando
--     há uma escolha anterior e o acesso a esse escritório ainda está ativo;
--     senão é ignorado. 'retirar' retira a concessão anterior (como a 001,
--     auditada) na mesma transação.
--   Mesma chave + mesmos parâmetros = a mesma linha com replayed = true.
--   -> setof (public_request_id uuid, offer_id uuid, office_id uuid,
--             office_name text, request_id uuid, batch_id uuid,
--             grant_id uuid, chosen_at timestamptz, confirm_until date,
--             reaccess boolean,          -- havia acesso retirado antes
--             previous_office_id uuid|null,
--             previous_access text|null, -- 'retirado' | 'mantido' | null
--             replayed boolean)   (1 linha)
--   Erros:
--     not_authorized          42501
--     email_not_confirmed     42501
--     invalid_input           22023  details 'idempotency_key' |
--                                    'previous_access'
--     consent_outdated        23514  (reler current_consent_version)
--     offer_not_available     55000  a oferta não existe, não é de um pedido
--                                    seu, expirou, está indisponível, já foi
--                                    escolhida antes, ou o pedido não deixa
--                                    escolher (cancelado, sem ofertas,
--                                    expirado, choose_until passado). Não
--                                    distingue. "Esta oferta já não pode ser
--                                    escolhida."
--     choice_pending          55000  escolha em vigor dentro do prazo
--     choice_confirmed        55000  prémio confirmado e acesso ativo
--     previous_access_required 22023 falta a decisão 3
--     idempotency_key_reused  22023
--
-- Pedido nascido da escolha (cliente): get_client_request_batch (005a) mostra
--   added_via = 'oferta' e status 'recusado' quando o escritório recusou.
--   get_request_public_context(request_id) dá a secção "Pedido público".
--
-- ---- Sino (sem valores nem nomes de clientes) ------------------------------
--   cliente  'oferta_nova'        "Nova oferta no seu pedido público: {tipo}"
--                                 object 'public_request'
--            'premio_confirmado'  "Prémio confirmado: {tipo}, {escritório}"
--                                 object 'public_request'
--            'pedido_recusado'    "{escritório} não pode aceitar o seu pedido
--                                 de {tipo}"; object 'public_request' (pedido
--                                 de uma escolha) ou 'request'
--   mediador 'oferta_escolhida'   "A sua oferta foi escolhida: {tipo},
--                                 {distrito}" object 'request' (o pedido
--                                 normal). O 'pedido_cliente' da 005a NÃO é
--                                 enviado para pedidos de uma escolha.
--   O email "Tem uma oferta nova no seu pedido público" NÃO está nesta
--   migração (precisa de uma função de servidor; ver handoff).
--
-- ---- 005a (mesmas assinaturas, comportamento novo) --------------------------
--   create_client_requests: erro office_not_accepting 42501 details = id do
--     escritório quando esse escritório bloqueou a cliente (antes de criar).
--   client_request_offices: selectable = false e unavailable_reason =
--     'not_accepting' para esse escritório.
--   get_client_request_batch: status 'recusado' (antes de 'sem_acesso').
--   Limites da 005a: os pedidos recusados deixam de contar como em curso; o
--     envio criado por uma escolha não conta para os 5 envios por 24 h.
--
-- ---- Admin ------------------------------------------------------------------
--   Sem RPC nesta fase; 0 linhas em todas (agregados na 006c).
--
-- =============================================================================
-- VERIFICAÇÃO AO VIVO (QA, depois de o lead aplicar; só leitura)
-- =============================================================================
-- V1 Tabelas novas com RLS e SEM políticas (esperado: 6 linhas, t, 0):
--   select c.relname, c.relrowsecurity,
--          (select count(*) from pg_policies p
--            where p.schemaname = 'public' and p.tablename = c.relname) as policies
--   from pg_class c join pg_namespace n on n.oid = c.relnamespace
--   where n.nspname = 'public'
--     and c.relname in ('public_request_offers', 'public_request_choices', 'request_refusals',
--                       'office_client_blocks', 'public_request_offer_audit', 'public_holidays')
--   order by 1;
-- V2 Sem privilégios da app nessas tabelas (esperado: 0 linhas):
--   select table_name, grantee, privilege_type from information_schema.role_table_grants
--   where table_schema = 'public' and grantee in ('anon', 'authenticated')
--     and table_name in ('public_request_offers', 'public_request_choices', 'request_refusals',
--                        'office_client_blocks', 'public_request_offer_audit', 'public_holidays');
-- V3 Colunas e restrições (esperado: colunas offers 22, choices 21,
--   refusals 4, blocks 8, offer_audit 9, holidays 2; restrições offers 19,
--   choices 17, refusals 3, blocks 5, offer_audit 2, holidays 2):
--   select table_name, count(*) from information_schema.columns
--   where table_schema = 'public' and table_name in (<as 6 tabelas de V1>)
--   group by 1 order by 1;
--   select conrelid::regclass, count(*) from pg_constraint
--   where conrelid in ('public.public_request_offers'::regclass, 'public.public_request_choices'::regclass,
--                      'public.request_refusals'::regclass, 'public.office_client_blocks'::regclass,
--                      'public.public_request_offer_audit'::regclass, 'public.public_holidays'::regclass)
--   group by 1 order by 1;
-- V4 Regra alargada (esperado:
--   CHECK ((added_via = ANY (ARRAY['pedido'::text, 'oferta'::text])))):
--   select pg_get_constraintdef(oid) from pg_constraint
--   where conname = 'client_request_batch_items_added_via_check';
-- V5 As 17 RPCs da 006b (esperado: 17 linhas; overloads 1, definer t,
--   path_fixed t, anon_exec f, auth_exec t):
--   select p.proname, count(*) as overloads, bool_and(p.prosecdef) as definer,
--          bool_and(coalesce('search_path=""' = any (p.proconfig), false)) as path_fixed,
--          bool_or(has_function_privilege('anon', p.oid, 'execute')) as anon_exec,
--          bool_and(has_function_privilege('authenticated', p.oid, 'execute')) as auth_exec
--   from pg_proc p join pg_namespace n on n.oid = p.pronamespace
--   where n.nspname = 'public'
--     and p.proname in ('get_offer_catalog', 'create_public_request_offer', 'update_public_request_offer',
--                       'get_my_office_offer', 'list_my_office_offers', 'my_office_offer_ids',
--                       'list_my_public_request_offers', 'choose_public_request_offer',
--                       'get_request_public_context', 'confirm_public_request_premium',
--                       'refuse_client_request', 'get_request_refusals', 'block_public_request_client',
--                       'list_public_request_blocks', 'unblock_public_request_client',
--                       'get_my_public_request', 'list_my_public_requests')
--   group by 1 order by 1;
-- V6 Auxiliares fechadas e search_path fixo em tudo (esperado: 0 e 0):
--   select count(*) from pg_proc p join pg_namespace n on n.oid = p.pronamespace
--   where n.nspname = 'private' and (p.proname like 'offer\_%' or p.proname like 'pr\_%')
--     and (has_function_privilege('authenticated', p.oid, 'execute')
--          or has_function_privilege('anon', p.oid, 'execute'));
--   select count(*) from pg_proc p join pg_namespace n on n.oid = p.pronamespace
--   where n.nspname in ('public', 'private') and p.prosecdef
--     and not coalesce('search_path=""' = any (p.proconfig), false);
-- V7 Triggers de guarda (esperado: 11 linhas, 1 em requests):
--   select tgrelid::regclass, tgname from pg_trigger
--   where not tgisinternal and tgname ~ '(offers|choices|refus|blocks|offer_audit)'
--   order by 1, 2;
-- V8 Dados de referência (esperado: 2026 13, 2027 13; confirm_reason 4,
--   offer_coverage_automovel 5, offer_coverage_multirriscos_habitacao 5,
--   offer_deductible_automovel 7, offer_deductible_multirriscos_habitacao 6,
--   offer_insurer 17):
--   select extract(year from day)::int, count(*) from public.public_holidays group by 1 order by 1;
--   select list_code, count(*) from public.public_request_options
--   where list_code like 'offer\_%' or list_code = 'confirm_reason' group by 1 order by 1;
-- V9 Nada foi escrito nas tabelas novas (esperado: 0 0 0 0 0):
--   select (select count(*) from public.public_request_offers), (select count(*) from public.public_request_choices),
--          (select count(*) from public.request_refusals), (select count(*) from public.office_client_blocks),
--          (select count(*) from public.public_request_offer_audit);
-- V10 Matriz supabase/tests/006b_isolation_matrix.sql (esperado "QA 006b:
--   43 PASS, 0 FAIL") e as matrizes 001 a 006a2 (sem FAIL novos).
--
-- =============================================================================
-- Notas de desenho
-- =============================================================================
--  * Estado lido ao vivo a 06/12 (só leitura, Postgres 17.12): 006a, 1b e
--    006a2 aplicadas; 0 escritórios, 0 adesões, 0 pedidos públicos; nenhuma
--    tabela de ofertas, escolhas, recusas, bloqueios ou feriados;
--    client_request_batch_items.added_via CHECK só 'pedido';
--    public_request_audit_action_check com as 5 ações da 006a; consent_texts
--    só 'v0-rascunho'; os corpos das 18 funções que esta migração substitui
--    são iguais (md5) aos do repositório.
--  * Ofertas numa tabela nova (public_request_offers), não em proposals
--    (decisão aceite no gate 3 da 006a). Escolhas em public_request_choices
--    (histórico: a troca marca superseded_at na anterior e cria uma nova; a
--    confirmação do prémio fica na própria escolha). Recusas em
--    request_refusals (qualquer pedido de origem cliente: serve a 6.3 e a
--    005 2.5). Bloqueios em office_client_blocks (ativo = unblocked_at null;
--    o histórico fica). requests e public_requests NÃO ganham colunas:
--    requests tem SELECT de tabela para o mediador, e o pedido público é
--    imutável (guarda da 006a/006a2 sem mudanças).
--  * Todas as tabelas novas: RLS ativo SEM políticas e sem privilégios para
--    anon/authenticated (0 linhas por SELECT direto). Escrita e leitura só
--    pelas RPCs SECURITY DEFINER com search_path vazio. Guardas: ofertas
--    editáveis uma vez; escolhas imutáveis exceto superseded_at e a
--    confirmação (uma vez cada); recusas só INSERT; bloqueios só o
--    desbloqueio (uma vez). Nada se apaga.
--  * Estado calculado a cada leitura (private.pr_state): um prazo vencido
--    nunca aceita uma ação, mesmo sem tarefa agendada.
--  * Prazo de confirmação: 3 dias úteis a contar do dia seguinte ao da
--    escolha (Europe/Lisbon), sem sábados, domingos nem feriados nacionais
--    (public_holidays: 2026 e 2027). Guardado na escolha (confirm_until):
--    mudar a tabela de feriados depois não muda prazos já dados. Exemplo do
--    design: escolha a sábado 5 dez 2026 -> 7, 9 e 10 (8 é feriado) -> 10 dez.
--  * Percentagem acima do máximo: inteira, arredondada para cima
--    (ceil): 590 € para máx. 520 € dá 14% (o texto do design diz 13%, que é o
--    valor truncado; a regra do design é "arredondada para cima").
--  * Isolamento: nenhuma saída do mediador tem client_id, nome, email ou as
--    ofertas de outros. O bloqueio devolve só o id do bloqueio, a referência
--    e o tipo do pedido onde foi feito. As ofertas da cliente trazem o nome,
--    distrito e n.º ASF do escritório (spec 3.4), nunca mediadores nem
--    contactos. "Os outros escritórios não sabem que escolheu": a escolha só
--    muda o carimbo dos outros para 'nao_escolhida' quando o pedido fecha.
--  * Risco conhecido (aceite pela spec 6.4): ao bloquear, os outros pedidos
--    públicos da mesma pessoa desaparecem da lista desse escritório, o que
--    lhe diz que eram da mesma pessoa.
--  * Idempotente e numa só transação.
--  * Validação local (06/12, Postgres 16 com stub de auth/storage, 001 a
--    006a2 + esta migração aplicada DUAS vezes): matriz 006b 43 PASS, 0 FAIL;
--    regressão 001 66/0 (1 RISCO), 001de 15/0, 002 35/0, 002b 13/0, 003 42/2
--    (AD01 e X01: artefacto conhecido do stub, iguais sem a 006b), 003b
--    11/0, 003c 15/0, 004a 61/0, 004a2 17/0, 005a 38/0, 005a extra 12/0,
--    006a 42/0, 006a extra 29/0 (1 RISCO). As queries V1 a V9 dão o esperado.
-- =============================================================================

begin;

-- -----------------------------------------------------------------------------
-- 1. Configuração, listas fechadas e feriados
-- -----------------------------------------------------------------------------

-- 1.1 Limites das ofertas (uma só configuração; o máx. de 3 ofertas continua
--     em private.public_request_limits)
create or replace function private.offer_limits()
returns table (choose_days integer, confirm_working_days integer, ratio_max numeric,
               valid_days_min integer, valid_days_max integer, note_max integer,
               insurer_other_max integer, over_threshold numeric, premium_cap numeric)
language sql immutable set search_path = ''
as $$
  select 14, 3, 1.35::numeric, 7, 30, 200, 60, 1.10::numeric, 1000000::numeric;
$$;

-- 1.2 Listas fechadas das ofertas (A REVER PELO HENRIQUE). Conteúdo, sem
--     dados pessoais, na mesma tabela das listas da 006a. ON CONFLICT DO
--     NOTHING: não desfaz edições feitas depois nos dados.
insert into public.public_request_options (list_code, value, label, position) values
  -- Seguradoras: as da 004a (lib/features/extraction/rules/insurers.dart) sem
  -- as só de vida/saúde (Real Vida, MetLife, BNP Paribas Cardif, Médis)
  ('offer_insurer', 'ageas',          'Ageas',            10),
  ('offer_insurer', 'allianz',        'Allianz',          20),
  ('offer_insurer', 'axa',            'AXA',              30),
  ('offer_insurer', 'berkley',        'Berkley',          40),
  ('offer_insurer', 'fidelidade',     'Fidelidade',       50),
  ('offer_insurer', 'generali',       'Generali',         60),
  ('offer_insurer', 'liberty',        'Liberty Seguros',  70),
  ('offer_insurer', 'logo',           'Logo',             80),
  ('offer_insurer', 'lusitania',      'Lusitânia',        90),
  ('offer_insurer', 'mapfre',         'Mapfre',          100),
  ('offer_insurer', 'mutuamad',       'Mutuamad',        110),
  ('offer_insurer', 'ok_teleseguros', 'OK! Teleseguros', 120),
  ('offer_insurer', 'tranquilidade',  'Tranquilidade',   130),
  ('offer_insurer', 'una',            'UNA Seguros',     140),
  ('offer_insurer', 'victoria',       'Victoria',        150),
  ('offer_insurer', 'zurich',         'Zurich',          160),
  ('offer_insurer', 'outra',          'Outra',           999),
  -- Coberturas (spec 5.6), sempre pela mesma ordem
  ('offer_coverage_automovel', 'rc',                   'Responsabilidade civil',  1),
  ('offer_coverage_automovel', 'danos_proprios',       'Danos próprios',          2),
  ('offer_coverage_automovel', 'quebra_vidros',        'Quebra de vidros',        3),
  ('offer_coverage_automovel', 'assistencia_viagem',   'Assistência em viagem',   4),
  ('offer_coverage_automovel', 'veiculo_substituicao', 'Veículo de substituição', 5),
  ('offer_coverage_multirriscos_habitacao', 'incendio',           'Incêndio',                        1),
  ('offer_coverage_multirriscos_habitacao', 'danos_agua',         'Danos por água',                  2),
  ('offer_coverage_multirriscos_habitacao', 'fenomenos_sismicos', 'Fenómenos sísmicos',              3),
  ('offer_coverage_multirriscos_habitacao', 'roubo',              'Roubo',                           4),
  ('offer_coverage_multirriscos_habitacao', 'rc_familiar',        'Responsabilidade civil familiar', 5),
  -- Franquias (A REVER PELO HENRIQUE)
  ('offer_deductible_automovel', 'sem_franquia', 'Sem franquia',            1),
  ('offer_deductible_automovel', 'fixa_150',     'Fixa de 150 €',           2),
  ('offer_deductible_automovel', 'fixa_300',     'Fixa de 300 €',           3),
  ('offer_deductible_automovel', 'fixa_500',     'Fixa de 500 €',           4),
  ('offer_deductible_automovel', 'pct_1',        '1% do valor do veículo',  5),
  ('offer_deductible_automovel', 'pct_2',        '2% do valor do veículo',  6),
  ('offer_deductible_automovel', 'pct_4',        '4% do valor do veículo',  7),
  ('offer_deductible_multirriscos_habitacao', 'sem_franquia',   'Sem franquia',                    1),
  ('offer_deductible_multirriscos_habitacao', 'fixa_100',       'Fixa de 100 €',                   2),
  ('offer_deductible_multirriscos_habitacao', 'fixa_150',       'Fixa de 150 €',                   3),
  ('offer_deductible_multirriscos_habitacao', 'fixa_250',       'Fixa de 250 €',                   4),
  ('offer_deductible_multirriscos_habitacao', 'fixa_500',       'Fixa de 500 €',                   5),
  ('offer_deductible_multirriscos_habitacao', 'pct_10_min_150', '10% do prejuízo, mínimo de 150 €', 6),
  -- Motivos do prémio firme acima do máximo (spec 6.1)
  ('confirm_reason', 'dados_diferentes',       'Os dados completos diferem do resumo', 1),
  ('confirm_reason', 'historico_sinistros',    'Histórico de sinistros',               2),
  ('confirm_reason', 'agravamento_seguradora', 'Agravamento da seguradora',            3),
  ('confirm_reason', 'outro',                  'Outro',                                4)
on conflict (list_code, value) do nothing;

-- 1.3 Feriados nacionais (prazo de 3 dias úteis). Acrescentar o ano seguinte
--     antes de acabar o último (hoje: 2026 e 2027). Carnaval e feriados
--     municipais não contam.
create table if not exists public.public_holidays (
  day   date primary key,
  name  text not null check (char_length(name) between 1 and 100 and name !~ '[<>]')
);
comment on table public.public_holidays is
  '006b: feriados nacionais de Portugal, para os prazos em dias úteis. Conteúdo (sem dados pessoais); só o servidor lê.';

insert into public.public_holidays (day, name) values
  ('2026-01-01', 'Ano Novo'), ('2026-04-03', 'Sexta-feira Santa'), ('2026-04-05', 'Páscoa'),
  ('2026-04-25', 'Dia da Liberdade'), ('2026-05-01', 'Dia do Trabalhador'), ('2026-06-04', 'Corpo de Deus'),
  ('2026-06-10', 'Dia de Portugal'), ('2026-08-15', 'Assunção de Nossa Senhora'),
  ('2026-10-05', 'Implantação da República'), ('2026-11-01', 'Dia de Todos os Santos'),
  ('2026-12-01', 'Restauração da Independência'), ('2026-12-08', 'Imaculada Conceição'),
  ('2026-12-25', 'Natal'),
  ('2027-01-01', 'Ano Novo'), ('2027-03-26', 'Sexta-feira Santa'), ('2027-03-28', 'Páscoa'),
  ('2027-04-25', 'Dia da Liberdade'), ('2027-05-01', 'Dia do Trabalhador'), ('2027-05-27', 'Corpo de Deus'),
  ('2027-06-10', 'Dia de Portugal'), ('2027-08-15', 'Assunção de Nossa Senhora'),
  ('2027-10-05', 'Implantação da República'), ('2027-11-01', 'Dia de Todos os Santos'),
  ('2027-12-01', 'Restauração da Independência'), ('2027-12-08', 'Imaculada Conceição'),
  ('2027-12-25', 'Natal')
on conflict (day) do nothing;

-- -----------------------------------------------------------------------------
-- 2. Tabelas
-- -----------------------------------------------------------------------------

-- 2.1 Ofertas indicativas: 1 por escritório e pedido, editável 1 vez
create table if not exists public.public_request_offers (
  id                    uuid primary key default gen_random_uuid(),
  public_request_id     uuid not null references public.public_requests (id) on delete restrict,
  office_id             uuid not null references public.offices (id) on delete restrict,
  created_by            uuid,   -- mediador (sem FK: registo)
  idempotency_key       uuid not null,
  fingerprint           text not null check (fingerprint ~ '^[0-9a-f]{32}$'),
  office_district       text not null check (office_district ~ '^[a-z][a-z_]{1,49}$'),  -- cópia da adesão
  asf_number            text not null check (asf_number ~ '^[0-9]{9}$'),                -- cópia da adesão
  insurer               text not null check (insurer ~ '^[a-z0-9][a-z0-9_]{0,59}$'),
  insurer_other         text check (insurer_other is null
                                    or (char_length(insurer_other) between 1 and 60 and insurer_other !~ '[<>]')),
  premium_min           numeric(10,2) not null check (premium_min > 0),
  premium_max           numeric(10,2) not null,
  coverages             text[] not null check (cardinality(coverages) between 1 and 10),
  deductible            text not null check (deductible ~ '^[a-z0-9][a-z0-9_]{0,59}$'),
  valid_days            smallint not null check (valid_days between 1 and 90),
  valid_until           date not null,
  note                  text check (note is null or (char_length(note) between 1 and 200 and note !~ '[<>]')),
  created_at            timestamptz not null default now(),
  edited_at             timestamptz,
  edited_by             uuid,
  edit_idempotency_key  uuid,
  edit_fingerprint      text check (edit_fingerprint is null or edit_fingerprint ~ '^[0-9a-f]{32}$'),
  unique (public_request_id, office_id),
  check (premium_max >= premium_min),
  check (premium_max <= round(premium_min * 1.35, 2)),
  check ((insurer = 'outra') = (insurer_other is not null)),
  check ((edited_at is null) = (edit_idempotency_key is null))
);
create index if not exists public_request_offers_office_idx
  on public.public_request_offers (office_id, created_at desc);
comment on table public.public_request_offers is
  '006b: ofertas indicativas. Cegas entre escritórios: só por RPC (autor ou cliente titular). Editável 1 vez; sem DELETE.';

-- 2.2 Escolhas (histórico; a em vigor tem superseded_at null)
create table if not exists public.public_request_choices (
  id                  uuid primary key default gen_random_uuid(),
  public_request_id   uuid not null references public.public_requests (id) on delete restrict,
  offer_id            uuid not null unique references public.public_request_offers (id) on delete restrict,
  office_id           uuid not null references public.offices (id) on delete restrict,
  client_id           uuid not null references public.profiles (id) on delete restrict,
  request_id          uuid not null unique references public.requests (id) on delete restrict,
  batch_id            uuid not null references public.client_request_batches (id) on delete restrict,
  grant_id            uuid not null references public.consent_grants (id) on delete restrict,
  consent_version     text not null,
  idempotency_key     uuid not null,
  fingerprint         text not null check (fingerprint ~ '^[0-9a-f]{32}$'),
  reaccess            boolean not null default false,
  previous_choice_id  uuid references public.public_request_choices (id) on delete restrict,
  previous_access     text check (previous_access in ('retirado', 'mantido')),
  chosen_at           timestamptz not null default now(),
  confirm_until       date not null,
  superseded_at       timestamptz,
  confirmed_premium   numeric(10,2) check (confirmed_premium is null or confirmed_premium > 0),
  confirm_reason      text,
  confirmed_at        timestamptz,
  confirmed_by        uuid,
  unique (client_id, idempotency_key),
  check ((confirmed_premium is null) = (confirmed_at is null)),
  check (confirm_reason is null or confirmed_at is not null)
);
create unique index if not exists public_request_choices_current_uidx
  on public.public_request_choices (public_request_id) where superseded_at is null;
create index if not exists public_request_choices_pr_idx on public.public_request_choices (public_request_id);
comment on table public.public_request_choices is
  '006b: escolhas de ofertas (concessão + pedido normal). Uma em vigor por pedido público. Só por RPC.';

-- 2.3 Recusas de pedidos de origem cliente (finais, sem motivo)
create table if not exists public.request_refusals (
  request_id  uuid primary key references public.requests (id) on delete restrict,
  office_id   uuid not null references public.offices (id) on delete restrict,
  refused_by  uuid,
  refused_at  timestamptz not null default now()
);
comment on table public.request_refusals is
  '006b: "Recusar" do escritório (005 2.5, 006 6.3). Final; o acesso mantém-se. Só INSERT, só por RPC.';

-- 2.4 Bloqueios cliente-escritório
create table if not exists public.office_client_blocks (
  id                     uuid primary key default gen_random_uuid(),
  office_id              uuid not null references public.offices (id) on delete restrict,
  client_id              uuid not null references public.profiles (id) on delete restrict,
  via_public_request_id  uuid references public.public_requests (id) on delete restrict,
  blocked_by             uuid,
  blocked_at             timestamptz not null default now(),
  unblocked_by           uuid,
  unblocked_at           timestamptz,
  check (unblocked_at is null or unblocked_at >= blocked_at)
);
create unique index if not exists office_client_blocks_active_uidx
  on public.office_client_blocks (office_id, client_id) where unblocked_at is null;
create index if not exists office_client_blocks_office_idx on public.office_client_blocks (office_id, blocked_at desc);
comment on table public.office_client_blocks is
  '006b: bloqueio de um cliente por um escritório (pelo resumo, sem saber quem é). Ativo = unblocked_at null. Cliente e admin: 0 linhas.';

-- 2.5 Alargamentos de regras existentes (só CHECK; nenhuma linha muda)
alter table public.client_request_batch_items drop constraint if exists client_request_batch_items_added_via_check;
alter table public.client_request_batch_items add constraint client_request_batch_items_added_via_check
  check (added_via in ('pedido', 'oferta'));

-- 2.6 Auditoria da 006b (só INSERT; ids e ação, sem conteúdo da oferta nem
--     motivo). Tabela própria: a da 006a fica como está.
create table if not exists public.public_request_offer_audit (
  id                 bigint generated always as identity primary key,
  action             text not null check (action in ('offer_created', 'offer_edited', 'offer_chosen',
                                                     'premium_confirmed', 'request_refused',
                                                     'client_blocked', 'client_unblocked')),
  public_request_id  uuid,
  offer_id           uuid,
  request_id         uuid,
  client_id          uuid,
  office_id          uuid,
  actor_id           uuid,
  created_at         timestamptz not null default now()
);
create index if not exists public_request_offer_audit_request_idx
  on public.public_request_offer_audit (public_request_id);
create index if not exists public_request_offer_audit_office_idx
  on public.public_request_offer_audit (office_id);
comment on table public.public_request_offer_audit is
  '006b: auditoria de ofertas, escolhas, confirmações, recusas e bloqueios. Só INSERT; só o servidor escreve; sem leitura pela app.';

-- -----------------------------------------------------------------------------
-- 3. Triggers de guarda
-- -----------------------------------------------------------------------------

-- 3.1 Oferta: identidade imutável; o conteúdo muda UMA vez (edited_at null ->
--     data); sem DELETE
create or replace function public.trg_public_request_offers_guard()
returns trigger
language plpgsql set search_path = ''
as $$
begin
  if tg_op = 'DELETE' then
    raise exception 'A oferta não se apaga' using errcode = '42501';
  end if;
  if (new.id, new.public_request_id, new.office_id, new.created_by, new.idempotency_key, new.fingerprint,
      new.created_at)
     is distinct from
     (old.id, old.public_request_id, old.office_id, old.created_by, old.idempotency_key, old.fingerprint,
      old.created_at) then
    raise exception 'A oferta não muda de dono' using errcode = '42501';
  end if;
  if old.edited_at is not null or new.edited_at is null then
    raise exception 'A oferta só se altera uma vez' using errcode = '42501';
  end if;
  return new;
end;
$$;
drop trigger if exists public_request_offers_guard on public.public_request_offers;
create trigger public_request_offers_guard
  before update or delete on public.public_request_offers
  for each row execute function public.trg_public_request_offers_guard();

-- 3.2 Escolha: imutável exceto superseded_at e a confirmação (uma vez cada)
create or replace function public.trg_public_request_choices_guard()
returns trigger
language plpgsql set search_path = ''
as $$
begin
  if tg_op = 'DELETE' then
    raise exception 'A escolha não se apaga' using errcode = '42501';
  end if;
  if (new.id, new.public_request_id, new.offer_id, new.office_id, new.client_id, new.request_id, new.batch_id,
      new.grant_id, new.consent_version, new.idempotency_key, new.fingerprint, new.reaccess,
      new.previous_choice_id, new.previous_access, new.chosen_at, new.confirm_until)
     is distinct from
     (old.id, old.public_request_id, old.offer_id, old.office_id, old.client_id, old.request_id, old.batch_id,
      old.grant_id, old.consent_version, old.idempotency_key, old.fingerprint, old.reaccess,
      old.previous_choice_id, old.previous_access, old.chosen_at, old.confirm_until) then
    raise exception 'A escolha não muda' using errcode = '42501';
  end if;
  if old.superseded_at is not null and new.superseded_at is distinct from old.superseded_at then
    raise exception 'A troca não se altera' using errcode = '42501';
  end if;
  if old.confirmed_at is not null
     and (new.confirmed_premium, new.confirm_reason, new.confirmed_at, new.confirmed_by)
         is distinct from (old.confirmed_premium, old.confirm_reason, old.confirmed_at, old.confirmed_by) then
    raise exception 'O prémio confirmado não se altera' using errcode = '42501';
  end if;
  return new;
end;
$$;
drop trigger if exists public_request_choices_guard on public.public_request_choices;
create trigger public_request_choices_guard
  before update or delete on public.public_request_choices
  for each row execute function public.trg_public_request_choices_guard();

-- 3.3 Bloqueio: só o desbloqueio, uma vez; sem DELETE
create or replace function public.trg_office_client_blocks_guard()
returns trigger
language plpgsql set search_path = ''
as $$
begin
  if tg_op = 'DELETE' then
    raise exception 'O bloqueio não se apaga' using errcode = '42501';
  end if;
  if (new.id, new.office_id, new.client_id, new.via_public_request_id, new.blocked_by, new.blocked_at)
     is distinct from
     (old.id, old.office_id, old.client_id, old.via_public_request_id, old.blocked_by, old.blocked_at)
     or old.unblocked_at is not null or new.unblocked_at is null then
    raise exception 'O bloqueio só se desfaz uma vez' using errcode = '42501';
  end if;
  return new;
end;
$$;
drop trigger if exists office_client_blocks_guard on public.office_client_blocks;
create trigger office_client_blocks_guard
  before update or delete on public.office_client_blocks
  for each row execute function public.trg_office_client_blocks_guard();

-- 3.4 Recusas: só INSERT
drop trigger if exists request_refusals_no_update_delete on public.request_refusals;
create trigger request_refusals_no_update_delete
  before update or delete on public.request_refusals
  for each row execute function public.trg_consent_audit_immutable();

-- 3.5 Sem TRUNCATE nas tabelas novas de histórico
drop trigger if exists public_request_offers_no_truncate on public.public_request_offers;
create trigger public_request_offers_no_truncate
  before truncate on public.public_request_offers
  for each statement execute function public.trg_consent_audit_immutable();
drop trigger if exists public_request_choices_no_truncate on public.public_request_choices;
create trigger public_request_choices_no_truncate
  before truncate on public.public_request_choices
  for each statement execute function public.trg_consent_audit_immutable();
drop trigger if exists request_refusals_no_truncate on public.request_refusals;
create trigger request_refusals_no_truncate
  before truncate on public.request_refusals
  for each statement execute function public.trg_consent_audit_immutable();
drop trigger if exists office_client_blocks_no_truncate on public.office_client_blocks;
create trigger office_client_blocks_no_truncate
  before truncate on public.office_client_blocks
  for each statement execute function public.trg_consent_audit_immutable();

drop trigger if exists public_request_offer_audit_no_update_delete on public.public_request_offer_audit;
create trigger public_request_offer_audit_no_update_delete
  before update or delete on public.public_request_offer_audit
  for each row execute function public.trg_consent_audit_immutable();
drop trigger if exists public_request_offer_audit_no_truncate on public.public_request_offer_audit;
create trigger public_request_offer_audit_no_truncate
  before truncate on public.public_request_offer_audit
  for each statement execute function public.trg_consent_audit_immutable();

-- 3.6 Pedido recusado: a etapa já não muda (enviar, rever, enviar às
--     seguradoras), seja qual for o caminho
create or replace function public.trg_requests_refused_guard()
returns trigger
language plpgsql security definer set search_path = ''
as $$
begin
  if new.stage is distinct from old.stage
     and exists (select 1 from public.request_refusals f where f.request_id = old.id) then
    raise exception 'request_refused' using errcode = '55000';
  end if;
  return new;
end;
$$;
drop trigger if exists requests_refused_guard on public.requests;
create trigger requests_refused_guard
  before update of stage on public.requests
  for each row execute function public.trg_requests_refused_guard();

-- -----------------------------------------------------------------------------
-- 4. RLS e privilégios: tudo fechado à app (só RPC)
-- -----------------------------------------------------------------------------
alter table public.public_holidays         enable row level security;
alter table public.public_request_offers   enable row level security;
alter table public.public_request_choices  enable row level security;
alter table public.request_refusals        enable row level security;
alter table public.office_client_blocks    enable row level security;
alter table public.public_request_offer_audit enable row level security;

revoke all on public.public_holidays, public.public_request_offers, public.public_request_choices,
              public.request_refusals, public.office_client_blocks, public.public_request_offer_audit
  from public, anon, authenticated;

do $$
declare
  v_seq text := pg_get_serial_sequence('public.public_request_offer_audit', 'id');
begin
  if v_seq is not null then
    execute format('revoke all on sequence %s from public, anon, authenticated', v_seq);
  end if;
end;
$$;
-- Sem políticas: 0 linhas / recusado para anon e authenticated. Só as RPCs
-- SECURITY DEFINER (dono) leem e escrevem.

-- -----------------------------------------------------------------------------
-- 5. Auxiliares em private (só dentro de funções SECURITY DEFINER)
-- -----------------------------------------------------------------------------

-- 5.1 Hoje em Lisboa e dias úteis
create or replace function private.pr_today()
returns date
language sql stable set search_path = ''
as $$
  select (now() at time zone 'Europe/Lisbon')::date;
$$;

-- O n-ésimo dia útil depois de p_from (sem sábados, domingos e feriados)
create or replace function private.pr_add_working_days(p_from date, p_n integer)
returns date
language plpgsql stable set search_path = ''
as $$
declare
  v_d  date := p_from;
  v_k  integer := 0;
begin
  if p_from is null or coalesce(p_n, 0) <= 0 then
    return p_from;
  end if;
  loop
    v_d := v_d + 1;
    if extract(isodow from v_d) < 6
       and not exists (select 1 from public.public_holidays h where h.day = v_d) then
      v_k := v_k + 1;
      exit when v_k >= p_n;
    end if;
  end loop;
  return v_d;
end;
$$;

-- 5.2 Contactos num texto livre do escritório (nota, "Outra" seguradora):
--     email, URL, telefone (9+ algarismos com separadores) e pedidos de
--     contacto ("ligue-me" e variantes). Sem acentos e em minúsculas.
create or replace function private.offer_text_has_contact(p_text text)
returns boolean
language sql immutable set search_path = ''
as $$
  with t as (
    select lower(translate(coalesce(p_text, ''),
                           'ÁÀÂÃÄÉÈÊËÍÌÎÏÓÒÔÕÖÚÙÛÜÇáàâãäéèêëíìîïóòôõöúùûüç',
                           'AAAAAEEEEIIIIOOOOOUUUUCaaaaaeeeeiiiiooooouuuuc')) as s
  )
  select s ~ '@'
      or s ~ '\((at|arroba)\)|\[(at|arroba)\]|\marroba\M'
      or s ~ 'https?:|www\.'
      or s ~ '\m[a-z0-9-]+\.(pt|com|net|org|eu|io|info|biz|me|app|site|online|co|ly)\M'
      or s ~ '\+?[0-9]([[:space:].()/-]*[0-9]){8,}'
      or s ~ '\m(ligue|liguem|telefone|telefonem|telefonar|telemovel|telemoveis|telm|tlm|whatsapp|sms|telegram|messenger|instagram|facebook|email|mail|contacte|contactem|contactar|visite|site)\M'
      or s ~ '\me-mail\M'
      or s ~ '\mlig(a|ar|ue|uem)[[:space:]]*-[[:space:]]*(me|nos)\M'
      or s ~ 'whats[[:space:]]*app'
      or s ~ '\mfale[[:space:]]+(comigo|connosco|conosco)\M'
  from t;
$$;

-- 5.3 Rótulo de uma lista
create or replace function private.pr_option_label(p_list text, p_value text)
returns text
language sql stable set search_path = ''
as $$
  select o.label from public.public_request_options o where o.list_code = p_list and o.value = p_value;
$$;

-- 5.4 Coberturas do tipo com a marca "incluída", pela ordem da lista
create or replace function private.offer_coverages_json(p_type_code text, p_coverages text[])
returns jsonb
language sql stable set search_path = ''
as $$
  select coalesce(jsonb_agg(jsonb_build_object('value', o.value, 'label', o.label,
                                               'included', o.value = any (coalesce(p_coverages, '{}')))
                            order by o.position, o.value), '[]')
  from public.public_request_options o
  where o.list_code = 'offer_coverage_' || p_type_code and (o.active or o.value = any (coalesce(p_coverages, '{}')));
$$;

-- 5.5 Validação e normalização de uma oferta (criar e alterar)
create or replace function private.offer_check(
  p_type_code text, p_insurer text, p_insurer_other text, p_premium_min numeric, p_premium_max numeric,
  p_coverages text[], p_deductible text, p_valid_days integer, p_note text)
returns table (insurer text, insurer_other text, premium_min numeric, premium_max numeric, coverages text[],
               deductible text, valid_days integer, note text, fingerprint text)
language plpgsql stable set search_path = ''
as $$
#variable_conflict use_column
declare
  l       record;
  v_other text;
  v_cov   text[];
  v_note  text;
begin
  select * into l from private.offer_limits();

  if p_insurer is null or not exists (select 1 from public.public_request_options o
                                      where o.list_code = 'offer_insurer' and o.value = p_insurer and o.active) then
    raise exception 'invalid_input' using errcode = '22023', detail = 'insurer';
  end if;
  if p_insurer = 'outra' then
    v_other := nullif(btrim(coalesce(p_insurer_other, '')), '');
    if v_other is null or char_length(v_other) > l.insurer_other_max or v_other ~ '[<>]' then
      raise exception 'invalid_input' using errcode = '22023', detail = 'insurer_other';
    end if;
    if private.offer_text_has_contact(v_other) then
      raise exception 'note_has_contact' using errcode = '22023', detail = 'insurer_other';
    end if;
  end if;

  if p_premium_min is null or p_premium_min <= 0 or p_premium_min > l.premium_cap
     or p_premium_min <> round(p_premium_min, 2) then
    raise exception 'invalid_premium' using errcode = '22023', detail = 'min';
  end if;
  if p_premium_max is null or p_premium_max <= 0 or p_premium_max > l.premium_cap
     or p_premium_max <> round(p_premium_max, 2) then
    raise exception 'invalid_premium' using errcode = '22023', detail = 'max';
  end if;
  if p_premium_max < p_premium_min then
    raise exception 'invalid_premium' using errcode = '22023', detail = 'order';
  end if;
  if p_premium_max > round(p_premium_min * l.ratio_max, 2) then
    raise exception 'invalid_premium' using errcode = '22023', detail = 'ratio';
  end if;

  if p_coverages is null or cardinality(p_coverages) < 1
     or array_position(p_coverages, null) is not null
     or (select count(distinct x) from unnest(p_coverages) x) <> cardinality(p_coverages)
     or exists (select 1 from unnest(p_coverages) x
                where not exists (select 1 from public.public_request_options o
                                  where o.list_code = 'offer_coverage_' || p_type_code and o.value = x and o.active)) then
    raise exception 'invalid_input' using errcode = '22023', detail = 'coverages';
  end if;
  select array_agg(o.value order by o.position, o.value) into v_cov
  from public.public_request_options o
  where o.list_code = 'offer_coverage_' || p_type_code and o.value = any (p_coverages);

  if p_deductible is null or not exists (select 1 from public.public_request_options o
                                         where o.list_code = 'offer_deductible_' || p_type_code
                                           and o.value = p_deductible and o.active) then
    raise exception 'invalid_input' using errcode = '22023', detail = 'deductible';
  end if;

  if p_valid_days is null or p_valid_days < l.valid_days_min or p_valid_days > l.valid_days_max then
    raise exception 'invalid_input' using errcode = '22023', detail = 'valid_days';
  end if;

  v_note := nullif(btrim(coalesce(p_note, '')), '');
  if v_note is not null then
    if char_length(v_note) > l.note_max then
      raise exception 'note_too_long' using errcode = '22001', detail = l.note_max::text;
    end if;
    if v_note ~ '[<>]' then
      raise exception 'invalid_input' using errcode = '22023', detail = 'note';
    end if;
    if private.offer_text_has_contact(v_note) then
      raise exception 'note_has_contact' using errcode = '22023', detail = 'note';
    end if;
  end if;

  insurer := p_insurer;
  insurer_other := v_other;
  premium_min := round(p_premium_min, 2);
  premium_max := round(p_premium_max, 2);
  coverages := v_cov;
  deductible := p_deductible;
  valid_days := p_valid_days;
  note := v_note;
  fingerprint := md5(concat_ws('|', p_insurer, coalesce(v_other, ''), round(p_premium_min, 2)::text,
                               round(p_premium_max, 2)::text, array_to_string(v_cov, ','), p_deductible,
                               p_valid_days::text, coalesce(v_note, '')));
  return next;
end;
$$;

-- 5.6 O escritório bloqueou este cliente (bloqueio ativo)?
create or replace function private.pr_client_blocked(p_office uuid, p_client uuid)
returns boolean
language sql stable set search_path = ''
as $$
  select exists (select 1 from public.office_client_blocks b
                 where b.office_id = p_office and b.client_id = p_client and b.unblocked_at is null);
$$;

-- A oferta deste escritório já não pode ser escolhida por este cliente
-- (bloqueio, ou receção suspensa pelo admin). Sem motivo para o cliente.
create or replace function private.pr_offer_unavailable(p_office uuid, p_client uuid)
returns boolean
language sql stable set search_path = ''
as $$
  select private.pr_client_blocked(p_office, p_client)
      or exists (select 1 from public.public_request_office_settings s
                 where s.office_id = p_office and s.suspended_at is not null);
$$;

-- 5.7 Estado completo do pedido público (regra única; ver o contrato)
create or replace function private.pr_state(p public.public_requests)
returns table (status text, offers_count integer, offers_until timestamptz, choose_until timestamptz,
               choice_id uuid, choice_state text, can_choose boolean, choose_block text)
language plpgsql stable set search_path = ''
as $$
#variable_conflict use_column
declare
  v_max    integer;
  v_days   integer;
  v_full   timestamptz;
  v_first  timestamptz;
  v_cur    public.public_request_choices;
  v_has    boolean;
begin
  select l.max_offers into v_max from private.public_request_limits() l;
  select l.choose_days into v_days from private.offer_limits() l;

  select count(*)::integer into offers_count
  from public.public_request_offers o where o.public_request_id = p.id;
  if offers_count >= v_max then
    select o.created_at into v_full from public.public_request_offers o
    where o.public_request_id = p.id
    order by o.created_at, o.id offset v_max - 1 limit 1;
  end if;
  select min(c.chosen_at) into v_first from public.public_request_choices c where c.public_request_id = p.id;

  offers_until := least(p.open_until, v_full, v_first);
  choose_until := offers_until + make_interval(days => v_days);

  select * into v_cur from public.public_request_choices c
  where c.public_request_id = p.id and c.superseded_at is null;
  v_has := found;

  if p.cancelled_at is not null then
    status := 'cancelado';
    can_choose := false;
    choose_block := 'closed';
  elsif v_has then
    choice_id := v_cur.id;
    status := case when v_cur.confirmed_at is not null then 'confirmado' else 'escolhido' end;
    choice_state := case
      when not private.has_active_grant(p.client_id, v_cur.office_id) then 'acesso_retirado'
      when v_cur.confirmed_at is not null then 'confirmado'
      when exists (select 1 from public.request_refusals f where f.request_id = v_cur.request_id) then 'recusado'
      when private.pr_today() > v_cur.confirm_until then 'prazo_passado'
      else 'a_confirmar'
    end;
    can_choose := now() < choose_until and choice_state in ('acesso_retirado', 'recusado', 'prazo_passado');
    choose_block := case
      when can_choose then null
      when now() >= choose_until then 'closed'
      when choice_state = 'confirmado' then 'choice_confirmed'
      else 'choice_pending'
    end;
  elsif now() < offers_until then
    status := case when offers_count = 0 then 'a_espera' else 'com_ofertas' end;
    can_choose := offers_count > 0;
    choose_block := case when offers_count = 0 then 'no_offers' end;
  elsif offers_count = 0 then
    status := 'sem_ofertas';
    can_choose := false;
    choose_block := 'closed';
  elsif now() < choose_until then
    status := 'para_escolher';
    can_choose := true;
  else
    status := 'expirado';
    can_choose := false;
    choose_block := 'closed';
  end if;
  return next;
end;
$$;

-- "Em curso" para o limite por tipo
create or replace function private.pr_is_ongoing_state(p_status text, p_choose_until timestamptz)
returns boolean
language sql stable set search_path = ''
as $$
  select p_status in ('a_espera', 'com_ofertas', 'para_escolher')
      or (p_status = 'escolhido' and now() < p_choose_until);
$$;

-- 5.8 Estado para a cliente (CLIENT_STATE_COLS + status, closed_at, contagem)
create or replace function private.pr_client_state(p public.public_requests)
returns table (status text, closed_at timestamptz, offers_count integer,
               offers_until timestamptz, choose_until timestamptz, can_choose boolean, choose_block text,
               choice_state text, chosen_offer_id uuid, chosen_office_id uuid, chosen_office_name text,
               chosen_at timestamptz, confirm_until date, chosen_request_id uuid, chosen_batch_id uuid,
               chosen_premium_min numeric, chosen_premium_max numeric, confirmed_premium numeric,
               confirmed_at timestamptz, above_max_pct integer, over_threshold boolean, confirm_reason text,
               confirm_reason_label text, refused_at timestamptz, confirm_until_if_chosen_now date)
language sql stable set search_path = ''
as $$
  select s.status,
         case s.status when 'cancelado' then p.cancelled_at when 'sem_ofertas' then p.open_until
                       when 'expirado' then s.choose_until when 'confirmado' then c.confirmed_at end,
         s.offers_count, s.offers_until, s.choose_until, s.can_choose, s.choose_block, s.choice_state,
         c.offer_id, c.office_id, f.name, c.chosen_at, c.confirm_until, c.request_id, c.batch_id,
         o.premium_min, o.premium_max, c.confirmed_premium, c.confirmed_at,
         case when c.confirmed_premium > o.premium_max then
           ceil((c.confirmed_premium - o.premium_max) / o.premium_max * 100)::integer end,
         coalesce(c.confirmed_premium > o.premium_max * l.over_threshold, false),
         c.confirm_reason, private.pr_option_label('confirm_reason', c.confirm_reason), rf.refused_at,
         private.pr_add_working_days(private.pr_today(), l.confirm_working_days)
  from private.pr_state(p) s
  cross join private.offer_limits() l
  left join public.public_request_choices c on c.id = s.choice_id
  left join public.public_request_offers o on o.id = c.offer_id
  left join public.offices f on f.id = c.office_id
  left join public.request_refusals rf on rf.request_id = c.request_id;
$$;

-- 5.9 Linhas de oferta do escritório (OFFICE_OFFER_ROW). Nunca client_id.
--     Ofertas a clientes que o escritório bloqueou ficam de fora.
create or replace function private.pr_office_offer_rows(p_office uuid, p_ids uuid[])
returns table (offer_id uuid, public_request_id uuid, ref text, type_code text, type_name text, district text,
               district_label text, office_name text, office_district text, office_district_label text,
               asf_number text, insurer text, insurer_label text, insurer_other text, premium_min numeric,
               premium_max numeric, monthly_min integer, monthly_max integer, coverages jsonb, deductible text,
               deductible_label text, valid_days integer, valid_until date, note text, created_at timestamptz,
               edited_at timestamptz, can_edit boolean, status text, status_at timestamptz, request_id uuid)
language sql stable set search_path = ''
as $$
  select o.id, r.id, r.ref, r.type_code, t.name, r.district, private.pr_option_label('district', r.district),
         f.name, o.office_district, private.pr_option_label('district', o.office_district), o.asf_number,
         o.insurer, coalesce(o.insurer_other, private.pr_option_label('offer_insurer', o.insurer)), o.insurer_other,
         o.premium_min, o.premium_max, round(o.premium_min / 12)::integer, round(o.premium_max / 12)::integer,
         private.offer_coverages_json(r.type_code, o.coverages), o.deductible,
         private.pr_option_label('offer_deductible_' || r.type_code, o.deductible),
         o.valid_days::integer, o.valid_until, o.note, o.created_at, o.edited_at,
         o.edited_at is null and private.pr_office_sees(p_office, r),
         x.st, x.st_at,
         case when x.st = 'escolhida' and private.has_active_grant(r.client_id, o.office_id) then c.request_id end
  from public.public_request_offers o
  join public.public_requests r on r.id = o.public_request_id
  join public.insurance_types t on t.code = r.type_code
  join public.offices f on f.id = o.office_id
  left join public.public_request_choices c on c.offer_id = o.id
  cross join lateral private.pr_state(r) s
  left join public.public_request_choices cur on cur.id = s.choice_id
  cross join lateral (
    select case
             when r.cancelled_at is not null then 'cancelado'
             when c.id is not null and c.superseded_at is null then 'escolhida'
             when c.id is not null then 'nao_escolhida'
             when s.status in ('confirmado', 'expirado')
                  or (s.status = 'escolhido' and now() >= s.choose_until) then 'nao_escolhida'
             when private.pr_today() > o.valid_until then 'expirada'
             else 'enviada'
           end as st,
           case
             when r.cancelled_at is not null then r.cancelled_at
             when c.id is not null and c.superseded_at is null then c.chosen_at
             when c.id is not null then c.superseded_at
             when s.status = 'confirmado' then cur.confirmed_at
             when s.status in ('expirado', 'escolhido') and now() >= s.choose_until then s.choose_until
             when private.pr_today() > o.valid_until then (o.valid_until::timestamp at time zone 'Europe/Lisbon')
             else o.created_at
           end as st_at
  ) x
  where o.office_id = p_office
    and o.id = any (coalesce(p_ids, '{}'))
    and not private.pr_client_blocked(p_office, r.client_id);
$$;

-- 5.10 A oferta escolhida como a cliente a vê (jsonb)
create or replace function private.pr_offer_json(p_offer uuid)
returns jsonb
language sql stable set search_path = ''
as $$
  select jsonb_build_object(
           'offer_id', o.id, 'office_name', f.name,
           'office_district_label', private.pr_option_label('district', o.office_district),
           'asf_number', o.asf_number, 'insurer', o.insurer,
           'insurer_label', coalesce(o.insurer_other, private.pr_option_label('offer_insurer', o.insurer)),
           'premium_min', o.premium_min, 'premium_max', o.premium_max,
           'monthly_min', round(o.premium_min / 12)::integer, 'monthly_max', round(o.premium_max / 12)::integer,
           'coverages', private.offer_coverages_json(r.type_code, o.coverages),
           'deductible', o.deductible,
           'deductible_label', private.pr_option_label('offer_deductible_' || r.type_code, o.deductible),
           'valid_until', o.valid_until, 'note', o.note, 'created_at', o.created_at, 'edited_at', o.edited_at)
  from public.public_request_offers o
  join public.public_requests r on r.id = o.public_request_id
  join public.offices f on f.id = o.office_id
  where o.id = p_offer;
$$;

-- 5.11 Contexto do pedido nascido de uma escolha (REQUEST_CONTEXT_ROW)
create or replace function private.pr_request_context(p_request uuid)
returns table (request_id uuid, public_request_id uuid, ref text, type_code text, type_name text, district text,
               district_label text, summary jsonb, offer jsonb, chosen_at timestamptz, confirm_until date,
               confirm_deadline_passed boolean, is_current boolean, can_confirm boolean,
               confirmed_premium numeric, confirmed_at timestamptz, confirm_reason text,
               confirm_reason_label text, above_max_pct integer, over_threshold boolean, refused_at timestamptz)
language sql stable set search_path = ''
as $$
  select c.request_id, r.id, r.ref, r.type_code, t.name, r.district, private.pr_option_label('district', r.district),
         r.summary, private.pr_offer_json(c.offer_id), c.chosen_at, c.confirm_until,
         private.pr_today() > c.confirm_until,
         c.superseded_at is null,
         c.superseded_at is null and c.confirmed_at is null and f.request_id is null,
         c.confirmed_premium, c.confirmed_at, c.confirm_reason,
         private.pr_option_label('confirm_reason', c.confirm_reason),
         case when c.confirmed_premium > o.premium_max then
           ceil((c.confirmed_premium - o.premium_max) / o.premium_max * 100)::integer end,
         coalesce(c.confirmed_premium > o.premium_max * l.over_threshold, false),
         f.refused_at
  from public.public_request_choices c
  join public.public_requests r on r.id = c.public_request_id
  join public.public_request_offers o on o.id = c.offer_id
  join public.insurance_types t on t.code = r.type_code
  left join public.request_refusals f on f.request_id = c.request_id
  cross join private.offer_limits() l
  where c.request_id = p_request;
$$;

-- -----------------------------------------------------------------------------
-- 6. Funções da 006a/006a2 substituídas (mesma assinatura)
-- -----------------------------------------------------------------------------

create or replace function private.pr_offers_count(p_public_request uuid)
returns integer
language sql stable set search_path = ''
as $$
  select count(*)::integer from public.public_request_offers o where o.public_request_id = p_public_request;
$$;

create or replace function private.pr_status(p public.public_requests)
returns text
language sql stable set search_path = ''
as $$
  select s.status from private.pr_state(p) s;
$$;

-- Regra única (lista, resumo, contagem, notificação, dar e alterar ofertas):
-- igual à 006a2 + bloqueio
create or replace function private.pr_office_sees(p_office uuid, p public.public_requests)
returns boolean
language sql stable set search_path = ''
as $$
  select p_office is not null
     and private.pr_is_open(private.pr_status(p))
     and exists (
       select 1 from public.public_request_office_settings s
       where s.office_id = p_office
         and s.enabled
         and s.suspended_at is null
         and p.type_code = any (s.type_codes)
         and p.district = any (s.districts)
     )
     -- P3 (006a2): excluídos na publicação (concessão ativa ou pendente nesse
     -- instante). Fixo: quem ganha acesso depois continua a ver até fechar.
     and not (p_office = any (p.excluded_office_ids))
     -- 006b: o escritório bloqueou este cliente
     and not private.pr_client_blocked(p_office, p.client_id);
$$;

-- Uso do cliente: em curso por tipo (regra 006b) e publicações em 30 dias
create or replace function private.pr_client_usage(p_client uuid, p_type_code text)
returns table (open_count integer, open_retry_at timestamptz, count_30d integer, retry_30d timestamptz)
language sql stable set search_path = ''
as $$
  with lim as (select * from private.public_request_limits()),
  o as (
    select case when s.status = 'a_espera' then s.offers_until else s.choose_until end as closes_at
    from public.public_requests r
    cross join lateral private.pr_state(r) s
    where r.client_id = p_client and r.type_code = p_type_code
      and private.pr_is_ongoing_state(s.status, s.choose_until)
  ),
  m as (
    select r.published_at from public.public_requests r
    where r.client_id = p_client and r.published_at > now() - interval '30 days'
  )
  select (select count(*)::integer from o),
         (select min(o.closes_at) from o where o.closes_at > now()),
         (select count(*)::integer from m),
         case when (select count(*) from m) >= (select max_per_30d from lim) then
           (select m.published_at from m order by m.published_at
            offset greatest((select count(*) from m) - (select max_per_30d from lim), 0) limit 1)
           + interval '30 days'
         end;
$$;

revoke execute on function
  private.offer_limits(), private.pr_today(), private.pr_add_working_days(date, integer),
  private.offer_text_has_contact(text), private.pr_option_label(text, text),
  private.offer_coverages_json(text, text[]),
  private.offer_check(text, text, text, numeric, numeric, text[], text, integer, text),
  private.pr_client_blocked(uuid, uuid), private.pr_offer_unavailable(uuid, uuid),
  private.pr_state(public.public_requests), private.pr_is_ongoing_state(text, timestamptz),
  private.pr_client_state(public.public_requests), private.pr_office_offer_rows(uuid, uuid[]),
  private.pr_offer_json(uuid), private.pr_request_context(uuid),
  private.pr_offers_count(uuid), private.pr_status(public.public_requests),
  private.pr_office_sees(uuid, public.public_requests), private.pr_client_usage(uuid, text)
  from public, anon, authenticated;

-- -----------------------------------------------------------------------------
-- 7. RPCs da 006a com colunas novas no fim (apagadas e criadas de novo: o tipo
--    de retorno muda; as colunas antigas mantêm nome, tipo e ordem)
-- -----------------------------------------------------------------------------
drop function if exists public.list_my_public_requests(integer, integer);
drop function if exists public.get_my_public_request(uuid);

-- 7.1 Cliente: os seus pedidos públicos (+ CLIENT_STATE_COLS)
create function public.list_my_public_requests(p_limit integer default 25, p_offset integer default 0)
returns table (public_request_id uuid, ref text, type_code text, type_name text, district text,
               district_label text, status text, published_at timestamptz, open_until timestamptz,
               cancelled_at timestamptz, closed_at timestamptz, offers_count integer, offers_max integer,
               total_count bigint, ongoing_count bigint,
               offers_until timestamptz, choose_until timestamptz, can_choose boolean, choose_block text,
               choice_state text, chosen_offer_id uuid, chosen_office_id uuid, chosen_office_name text,
               chosen_at timestamptz, confirm_until date, chosen_request_id uuid, chosen_batch_id uuid,
               chosen_premium_min numeric, chosen_premium_max numeric, confirmed_premium numeric,
               confirmed_at timestamptz, above_max_pct integer, over_threshold boolean, confirm_reason text,
               confirm_reason_label text, refused_at timestamptz, confirm_until_if_chosen_now date)
language sql stable security definer set search_path = ''
as $$
  select r.id, r.ref, r.type_code, t.name, r.district, private.pr_option_label('district', r.district),
         s.status, r.published_at, r.open_until, r.cancelled_at, s.closed_at, s.offers_count,
         (select l.max_offers from private.public_request_limits() l),
         count(*) over (), count(*) filter (where private.pr_is_ongoing_state(s.status, s.choose_until)) over (),
         s.offers_until, s.choose_until, s.can_choose, s.choose_block, s.choice_state, s.chosen_offer_id,
         s.chosen_office_id, s.chosen_office_name, s.chosen_at, s.confirm_until, s.chosen_request_id,
         s.chosen_batch_id, s.chosen_premium_min, s.chosen_premium_max, s.confirmed_premium, s.confirmed_at,
         s.above_max_pct, s.over_threshold, s.confirm_reason, s.confirm_reason_label, s.refused_at,
         s.confirm_until_if_chosen_now
  from public.public_requests r
  cross join lateral private.pr_client_state(r) s
  join public.insurance_types t on t.code = r.type_code
  where r.client_id = auth.uid() and private.my_role() = 'cliente'
  order by r.published_at desc, r.id
  limit least(greatest(coalesce(p_limit, 25), 1), 200)
  offset greatest(coalesce(p_offset, 0), 0);
$$;

-- 7.2 Cliente: um pedido público (+ CLIENT_STATE_COLS)
create function public.get_my_public_request(p_public_request_id uuid)
returns table (public_request_id uuid, ref text, type_code text, type_name text, district text,
               district_label text, status text, published_at timestamptz, open_until timestamptz,
               cancelled_at timestamptz, closed_at timestamptz, offers_count integer, offers_max integer,
               consent_version text, summary jsonb,
               offers_until timestamptz, choose_until timestamptz, can_choose boolean, choose_block text,
               choice_state text, chosen_offer_id uuid, chosen_office_id uuid, chosen_office_name text,
               chosen_at timestamptz, confirm_until date, chosen_request_id uuid, chosen_batch_id uuid,
               chosen_premium_min numeric, chosen_premium_max numeric, confirmed_premium numeric,
               confirmed_at timestamptz, above_max_pct integer, over_threshold boolean, confirm_reason text,
               confirm_reason_label text, refused_at timestamptz, confirm_until_if_chosen_now date)
language sql stable security definer set search_path = ''
as $$
  select r.id, r.ref, r.type_code, t.name, r.district, private.pr_option_label('district', r.district),
         s.status, r.published_at, r.open_until, r.cancelled_at, s.closed_at, s.offers_count,
         (select l.max_offers from private.public_request_limits() l),
         r.consent_version,
         (select coalesce(jsonb_agg(e.e || jsonb_build_object(
                    'simplified', sm.e is not null,
                    'original_label', sm.e ->> 'original_label') order by e.ord), '[]')
          from jsonb_array_elements(r.summary) with ordinality as e(e, ord)
          left join lateral (select se as e from jsonb_array_elements(r.simplified) se
                             where se ->> 'key' = e.e ->> 'key' limit 1) sm on true),
         s.offers_until, s.choose_until, s.can_choose, s.choose_block, s.choice_state, s.chosen_offer_id,
         s.chosen_office_id, s.chosen_office_name, s.chosen_at, s.confirm_until, s.chosen_request_id,
         s.chosen_batch_id, s.chosen_premium_min, s.chosen_premium_max, s.confirmed_premium, s.confirmed_at,
         s.above_max_pct, s.over_threshold, s.confirm_reason, s.confirm_reason_label, s.refused_at,
         s.confirm_until_if_chosen_now
  from public.public_requests r
  cross join lateral private.pr_client_state(r) s
  join public.insurance_types t on t.code = r.type_code
  where r.id = p_public_request_id and r.client_id = auth.uid() and private.my_role() = 'cliente';
$$;

-- -----------------------------------------------------------------------------
-- 8. Funções da 005a/004a substituídas (mesma assinatura; os pontos
--    "005b: bloqueio" e "005b: recusado" passam a existir)
-- -----------------------------------------------------------------------------

-- 8.1 Pedido de origem cliente: igual à 005a, exceto que um pedido nascido de
--     uma escolha ('oferta') não envia o 'pedido_cliente' (o sino do
--     escritório é 'oferta_escolhida', enviado pela escolha)
create or replace function private.add_client_request(
  p_batch uuid, p_office_batch uuid, p_client uuid, p_office uuid,
  p_type_code text, p_note text, p_added_via text default 'pedido')
returns uuid
language plpgsql volatile set search_path = ''
as $$
declare
  v_type    public.insurance_types%rowtype;
  v_client  text;
  v_req     uuid;
  v_m       uuid;
begin
  perform 1 from public.consent_grants g
  where g.client_id = p_client and g.office_id = p_office and g.status = 'ativa'
  for share;
  if not found then
    raise exception 'office_not_available' using errcode = '42501', detail = p_office::text;
  end if;

  select * into v_type from public.insurance_types t where t.code = p_type_code and t.active;
  if not found then
    raise exception 'invalid_input' using errcode = '22023', detail = left(p_type_code, 50);
  end if;

  insert into public.requests (batch_id, client_id, insurance_type_code, type_name, type_note, origin,
                               allow_policy_conditions, message, list_edited, author_id)
  values (p_office_batch, p_client, v_type.code, v_type.name, v_type.note, 'cliente',
          false, p_note, false, p_client)
  returning id into v_req;

  perform private.copy_catalog_items(v_req, v_type.code);

  -- Destino (o trigger da 002 escreve a auditoria 'created', actor = cliente)
  insert into public.request_recipients (request_id, office_id) values (v_req, p_office);

  insert into public.client_request_batch_items (request_id, batch_id, added_via)
  values (v_req, p_batch, coalesce(p_added_via, 'pedido'));

  -- 1 notificação por mediador do escritório: só nome e tipo (sem nota,
  -- sem dados de saúde). 006b: não para pedidos de uma escolha.
  if coalesce(p_added_via, 'pedido') <> 'oferta' then
    select p.full_name into v_client from public.profiles p where p.id = p_client;
    for v_m in
      select m.user_id from public.office_members m
      join public.profiles p on p.id = m.user_id and p.role = 'mediador'
      where m.office_id = p_office
      order by m.user_id
    loop
      perform private.notify(v_m, 'pedido_cliente', v_client || ' iniciou um pedido de ' || v_type.name,
                             null, 'request', v_req);
    end loop;
  end if;

  return v_req;
end;
$$;

-- 8.2 Em curso de origem cliente: os recusados deixam de contar
create or replace function private.client_open_request_count(p_client uuid)
returns integer
language sql stable set search_path = ''
as $$
  select count(*)::integer
  from public.requests q
  join public.request_recipients r on r.request_id = q.id
  where q.client_id = p_client
    and q.origin = 'cliente'
    and q.stage between 1 and 3
    and private.has_active_grant(q.client_id, r.office_id)
    and not exists (select 1 from public.request_refusals f where f.request_id = q.id);
$$;

-- 8.3 Envios na janela de 24 h: o envio de uma escolha não conta
create or replace function private.client_send_window(p_client uuid)
returns table (sends integer, retry_at timestamptz)
language sql stable set search_path = ''
as $$
  with w as (
    select b.created_at from public.client_request_batches b
    where b.client_id = p_client and b.created_at > now() - interval '24 hours'
      and not exists (select 1 from public.client_request_batch_items bi
                      where bi.batch_id = b.id and bi.added_via = 'oferta')
  ), lim as (select l.max_sends_24h from private.client_request_limits() l)
  select (select count(*)::integer from w),
         case when (select count(*) from w) >= (select max_sends_24h from lim) then
           (select w.created_at from w order by w.created_at
            offset greatest((select count(*) from w) - (select max_sends_24h from lim), 0) limit 1)
           + interval '24 hours'
         end;
$$;

-- 8.4 Editável pelo titular (004a) + recusado = fechado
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
  -- 006b: recusado pelo escritório = final
  if exists (select 1 from public.request_refusals f where f.request_id = p_request) then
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

revoke execute on function
  private.add_client_request(uuid, uuid, uuid, uuid, text, text, text),
  private.client_open_request_count(uuid), private.client_send_window(uuid),
  private.lock_editable_request(uuid)
  from public, anon, authenticated;

-- 8.5 Escritórios do "Novo pedido": quem bloqueou a cliente fica indisponível
--     ('not_accepting', sem a palavra bloqueado)
create or replace function public.client_request_offices()
returns table (office_id uuid, office_name text, access text, selectable boolean,
               unavailable_reason text, grant_id uuid, access_since timestamptz,
               requested_at timestamptz, withdrawn_at timestamptz,
               open_type_codes text[], previous_type_names text[])
language sql stable security definer set search_path = ''
as $$
  with me as (
    select auth.uid() as uid where private.my_role() = 'cliente'
  ),
  -- Por escritório: a concessão aberta (pendente/ativa) se houver; senão a última fechada
  g as (
    select distinct on (cg.office_id)
           cg.office_id, cg.id, cg.status, cg.created_at, cg.accepted_at, cg.withdrawn_at
    from public.consent_grants cg
    join me on cg.client_id = me.uid
    order by cg.office_id, (cg.status in ('pendente', 'ativa')) desc, cg.created_at desc, cg.id
  )
  select g.office_id, o.name, g.status::text,
         g.status = 'ativa' and not private.pr_client_blocked(g.office_id, (select uid from me)),
         case
           when g.status = 'ativa' and private.pr_client_blocked(g.office_id, (select uid from me)) then 'not_accepting'
           when g.status = 'ativa' then null
           else g.status::text
         end,
         g.id,
         case when g.status = 'ativa' then g.accepted_at end,
         case when g.status = 'pendente' then g.created_at end,
         case when g.status = 'retirada' then g.withdrawn_at end,
         case when g.status = 'ativa' then
           coalesce((select array_agg(distinct q.insurance_type_code order by q.insurance_type_code)
                     from public.requests q
                     join public.request_recipients r on r.request_id = q.id and r.office_id = g.office_id
                     where q.client_id = (select uid from me) and q.stage between 1 and 3), '{}')
         else '{}'::text[] end,
         case when g.status = 'retirada' then
           coalesce((select array_agg(distinct q.type_name order by q.type_name)
                     from public.requests q
                     join public.request_recipients r on r.request_id = q.id and r.office_id = g.office_id
                     where q.client_id = (select uid from me)), '{}')
         else '{}'::text[] end
  from g
  join public.offices o on o.id = g.office_id
  where g.status in ('ativa', 'pendente', 'retirada')
  order by (g.status = 'ativa') desc, o.name, g.office_id;
$$;

-- 8.6 Pedir (005a): + verificação do bloqueio (office_not_accepting)
create or replace function public.create_client_requests(
  p_idempotency_key uuid,
  p_office_ids uuid[],
  p_type_codes text[],
  p_note text default null
)
returns table (outcome text, batch_id uuid, request_id uuid, office_id uuid, office_name text,
               type_code text, type_name text, created_at timestamptz, replayed boolean,
               retry_at timestamptz)
language plpgsql volatile security definer set search_path = ''
as $$
#variable_conflict use_column
declare
  v_uid         uuid := auth.uid();
  v_lim         record;
  v_note        text;
  v_fp          text;
  v_batch       uuid;
  v_batch_fp    text;
  v_office      uuid;
  v_office_bat  uuid;
  v_code        text;
  v_sends       integer;
  v_retry       timestamptz;
  v_open        integer;
  v_offices     uuid[];
  v_types       text[];
  v_bad         text;
begin
  -- Quem chama: cliente com email confirmado
  if v_uid is null or private.my_role() is distinct from 'cliente' then
    raise exception 'not_authorized' using errcode = '42501';
  end if;
  if not exists (select 1 from auth.users u where u.id = v_uid and u.email_confirmed_at is not null) then
    raise exception 'email_not_confirmed' using errcode = '42501';
  end if;
  if p_idempotency_key is null then
    raise exception 'invalid_input' using errcode = '22023', detail = 'idempotency_key';
  end if;

  select * into v_lim from private.client_request_limits();

  -- Envios do mesmo cliente em fila: limites e chave consistentes
  perform pg_advisory_xact_lock(hashtextextended('client_requests:' || v_uid::text, 0));

  -- Conteúdo normalizado (a ordem não conta) e impressão digital
  v_note := nullif(btrim(coalesce(p_note, '')), '');
  v_fp := md5(coalesce((select string_agg(x::text, ',' order by x::text) from unnest(p_office_ids) x), '')
              || '|' || coalesce((select string_agg(t, ',' order by t) from unnest(p_type_codes) t), '')
              || '|' || coalesce(v_note, ''));

  -- Repetição com a mesma chave: devolve o que já foi criado, sem efeitos
  select b.id, b.fingerprint into v_batch, v_batch_fp
  from public.client_request_batches b
  where b.client_id = v_uid and b.idempotency_key = p_idempotency_key;
  if found then
    if v_batch_fp <> v_fp then
      raise exception 'idempotency_key_reused' using errcode = '22023';
    end if;
    return query
      select 'created'::text, bi.batch_id, q.id, r.office_id, o.name, q.insurance_type_code, q.type_name,
             q.created_at, true, null::timestamptz
      from public.client_request_batch_items bi
      join public.requests q on q.id = bi.request_id
      join public.request_recipients r on r.request_id = q.id
      join public.offices o on o.id = r.office_id
      join public.insurance_types t on t.code = q.insurance_type_code
      where bi.batch_id = v_batch and bi.added_via = 'pedido'
      order by o.name, r.office_id, t.sort_order;
    return;
  end if;

  -- Forma: escritórios
  if p_office_ids is null or cardinality(p_office_ids) < 1 or cardinality(p_office_ids) > v_lim.max_offices
     or array_position(p_office_ids, null) is not null
     or (select count(distinct x) from unnest(p_office_ids) x) <> cardinality(p_office_ids) then
    raise exception 'invalid_input' using errcode = '22023', detail = 'offices';
  end if;
  -- Forma: tipos (do catálogo, ativos, sem repetir)
  if p_type_codes is null or cardinality(p_type_codes) < 1 or cardinality(p_type_codes) > v_lim.max_types
     or array_position(p_type_codes, null) is not null
     or (select count(distinct t) from unnest(p_type_codes) t) <> cardinality(p_type_codes) then
    raise exception 'invalid_input' using errcode = '22023', detail = 'types';
  end if;
  select t into v_bad from unnest(p_type_codes) t
  where not exists (select 1 from public.insurance_types it where it.code = t and it.active)
  limit 1;
  if v_bad is not null then
    raise exception 'invalid_input' using errcode = '22023', detail = left(v_bad, 50);
  end if;
  -- Nota
  if v_note is not null and char_length(v_note) > v_lim.note_max then
    raise exception 'note_too_long' using errcode = '22001', detail = v_lim.note_max::text;
  end if;

  -- Ordem estável: escritório por nome, tipo pela ordem do catálogo
  select array_agg(o.id order by o.name, o.id) into v_offices
  from public.offices o where o.id = any (p_office_ids);
  if cardinality(coalesce(v_offices, '{}')) <> cardinality(p_office_ids) then
    -- id de escritório que não existe: a mesma resposta de "sem concessão"
    select x into v_office from unnest(p_office_ids) x
    where not exists (select 1 from public.offices o where o.id = x) limit 1;
    raise exception 'office_not_available' using errcode = '42501', detail = v_office::text;
  end if;
  select array_agg(it.code order by it.sort_order) into v_types
  from public.insurance_types it where it.code = any (p_type_codes);

  -- Concessão ATIVA em cada escritório, agora (FOR SHARE: uma retirada em
  -- simultâneo espera). Um escritório sem concessão = nada é criado.
  foreach v_office in array v_offices loop
    perform 1 from public.consent_grants g
    where g.client_id = v_uid and g.office_id = v_office and g.status = 'ativa'
    for share;
    if not found then
      raise exception 'office_not_available' using errcode = '42501', detail = v_office::text;
    end if;
    -- 006b: o escritório bloqueou a cliente -> nada é criado
    if private.pr_client_blocked(v_office, v_uid) then
      raise exception 'office_not_accepting' using errcode = '42501', detail = v_office::text;
    end if;
  end loop;

  -- Limites do cliente (6.1). Recusa = linha com outcome, registada.
  select w.sends, w.retry_at into v_sends, v_retry from private.client_send_window(v_uid) w;
  if v_sends >= v_lim.max_sends_24h then
    insert into public.client_request_limit_events (kind) values ('daily_limit');
    outcome := 'daily_limit';
    retry_at := v_retry;
    return next;
    return;
  end if;
  v_open := private.client_open_request_count(v_uid);
  if v_open + cardinality(v_offices) * cardinality(v_types) > v_lim.max_open then
    insert into public.client_request_limit_events (kind) values ('open_limit');
    outcome := 'open_limit';
    return next;
    return;
  end if;

  -- Criação (tudo ou nada: qualquer erro desfaz a transação inteira)
  insert into public.client_request_batches (client_id, idempotency_key, fingerprint, note)
  values (v_uid, p_idempotency_key, v_fp, v_note)
  returning id into v_batch;

  foreach v_office in array v_offices loop
    v_office_bat := gen_random_uuid();  -- requests.batch_id: lote deste escritório
    foreach v_code in array v_types loop
      perform private.add_client_request(v_batch, v_office_bat, v_uid, v_office, v_code, v_note, 'pedido');
    end loop;
  end loop;

  return query
    select 'created'::text, bi.batch_id, q.id, r.office_id, o.name, q.insurance_type_code, q.type_name,
           q.created_at, false, null::timestamptz
    from public.client_request_batch_items bi
    join public.requests q on q.id = bi.request_id
    join public.request_recipients r on r.request_id = q.id
    join public.offices o on o.id = r.office_id
    join public.insurance_types t on t.code = q.insurance_type_code
    where bi.batch_id = v_batch
    order by o.name, r.office_id, t.sort_order;
end;
$$;

-- 8.7 Ecrã por pedido (005a): + estado 'recusado'
create or replace function public.get_client_request_batch(p_batch_id uuid, p_type_code text default null)
returns table (batch_id uuid, batch_created_at timestamptz, note text, request_id uuid,
               office_id uuid, office_name text, type_code text, type_name text, type_sort integer,
               added_via text, stage smallint, status text, access_withdrawn boolean,
               access_withdrawn_at timestamptz, documents_sent_at timestamptz,
               item_count integer, required_count integer, answered_count integer,
               reopened_count integer)
language sql stable security definer set search_path = ''
as $$
  with rows as (
    select b.id as batch_id, b.created_at as batch_created_at, b.note, bi.added_via,
           q.id as request_id, q.insurance_type_code, q.type_name, q.stage, q.documents_sent_at,
           q.client_id, r.office_id, o.name as office_name, t.sort_order,
           not private.has_active_grant(q.client_id, r.office_id) as withdrawn,
           exists (select 1 from public.request_refusals f where f.request_id = q.id) as refused
    from public.client_request_batches b
    join public.client_request_batch_items bi on bi.batch_id = b.id
    join public.requests q on q.id = bi.request_id
    join public.request_recipients r on r.request_id = q.id
    join public.offices o on o.id = r.office_id
    join public.insurance_types t on t.code = q.insurance_type_code
    where b.id = p_batch_id
      and b.client_id = auth.uid()
      and q.client_id = auth.uid()
      and (p_type_code is null or q.insurance_type_code = p_type_code)
  ),
  prog as (
    select * from public.get_requests_progress((select coalesce(array_agg(x.request_id), '{}') from rows x))
  )
  select x.batch_id, x.batch_created_at, x.note, x.request_id, x.office_id, x.office_name,
         x.insurance_type_code, x.type_name, x.sort_order::integer, x.added_via, x.stage,
         case
           when x.refused then 'recusado'
           when x.withdrawn then 'sem_acesso'
           when x.stage = 1 then 'por_responder'
           when x.stage = 2 then 'documentos_enviados'
           when x.stage = 3 then 'em_analise'
           else 'enviado_seguradoras'
         end,
         x.withdrawn,
         case when x.withdrawn then
           (select max(g.withdrawn_at) from public.consent_grants g
            where g.client_id = x.client_id and g.office_id = x.office_id)
         end,
         x.documents_sent_at,
         p.item_count, p.required_count, p.answered_count,
         (select count(*)::integer from public.request_items i
          where i.request_id = x.request_id and private.item_reopened(i.id))
  from rows x
  left join prog p on p.request_id = x.request_id
  order by x.sort_order, x.office_name, x.office_id;
$$;

-- -----------------------------------------------------------------------------
-- 9. RPCs novas (identidade sempre por auth.uid())
-- -----------------------------------------------------------------------------

-- 9.1 Catálogo das ofertas
create or replace function public.get_offer_catalog()
returns table (type_code text, type_name text, insurers jsonb, coverages jsonb, deductibles jsonb,
               confirm_reasons jsonb, ratio_max numeric, valid_days_min integer, valid_days_max integer,
               note_max integer, premium_cap numeric)
language sql stable security definer set search_path = ''
as $$
  select t.code, t.name,
         (select coalesce(jsonb_agg(jsonb_build_object('value', o.value, 'label', o.label)
                                    order by o.position, o.value), '[]')
          from public.public_request_options o where o.list_code = 'offer_insurer' and o.active),
         (select coalesce(jsonb_agg(jsonb_build_object('value', o.value, 'label', o.label)
                                    order by o.position, o.value), '[]')
          from public.public_request_options o where o.list_code = 'offer_coverage_' || t.code and o.active),
         (select coalesce(jsonb_agg(jsonb_build_object('value', o.value, 'label', o.label)
                                    order by o.position, o.value), '[]')
          from public.public_request_options o where o.list_code = 'offer_deductible_' || t.code and o.active),
         (select coalesce(jsonb_agg(jsonb_build_object('value', o.value, 'label', o.label)
                                    order by o.position, o.value), '[]')
          from public.public_request_options o where o.list_code = 'confirm_reason' and o.active),
         l.ratio_max, l.valid_days_min, l.valid_days_max, l.note_max, l.premium_cap
  from public.insurance_types t
  cross join private.offer_limits() l
  where auth.uid() is not null and t.active and t.public_request
  order by t.sort_order;
$$;

-- 9.2 Mediador: dar oferta (atómica e idempotente)
create or replace function public.create_public_request_offer(
  p_idempotency_key uuid,
  p_public_request_id uuid,
  p_insurer text,
  p_insurer_other text,
  p_premium_min numeric,
  p_premium_max numeric,
  p_coverages text[],
  p_deductible text,
  p_valid_days integer,
  p_note text default null
)
returns table (offer_id uuid, public_request_id uuid, ref text, type_code text, type_name text, district text,
               district_label text, office_name text, office_district text, office_district_label text,
               asf_number text, insurer text, insurer_label text, insurer_other text, premium_min numeric,
               premium_max numeric, monthly_min integer, monthly_max integer, coverages jsonb, deductible text,
               deductible_label text, valid_days integer, valid_until date, note text, created_at timestamptz,
               edited_at timestamptz, can_edit boolean, status text, status_at timestamptz, request_id uuid,
               replayed boolean)
language plpgsql volatile security definer set search_path = ''
as $$
#variable_conflict use_column
declare
  v_uid     uuid := auth.uid();
  v_office  uuid;
  v_pr      public.public_requests;
  v_off     public.public_request_offers;
  v_set     public.public_request_office_settings;
  v_v       record;
  v_lim     record;
  v_type    text;
begin
  if v_uid is null or private.my_role() is distinct from 'mediador' then
    raise exception 'not_authorized' using errcode = '42501';
  end if;
  v_office := private.my_office_id();
  if v_office is null then
    raise exception 'not_authorized' using errcode = '42501';
  end if;
  if p_idempotency_key is null then
    raise exception 'invalid_input' using errcode = '22023', detail = 'idempotency_key';
  end if;

  -- Ofertas do mesmo pedido em fila (máx. 3, escolha em simultâneo)
  select * into v_pr from public.public_requests r where r.id = p_public_request_id for update;
  if not found then
    raise exception 'offers_closed' using errcode = '55000';
  end if;

  -- Repetição: a mesma chave devolve a oferta já enviada
  select * into v_off from public.public_request_offers o
  where o.public_request_id = v_pr.id and o.office_id = v_office;
  if found then
    if v_off.idempotency_key is distinct from p_idempotency_key then
      raise exception 'offers_closed' using errcode = '55000';
    end if;
    select * into v_v from private.offer_check(v_pr.type_code, p_insurer, p_insurer_other, p_premium_min,
                                               p_premium_max, p_coverages, p_deductible, p_valid_days, p_note);
    if v_v.fingerprint <> v_off.fingerprint then
      raise exception 'idempotency_key_reused' using errcode = '22023';
    end if;
    return query select x.*, true from private.pr_office_offer_rows(v_office, array[v_off.id]) x;
    return;
  end if;

  -- Elegível agora (aberto, adesão, tipo e distrito, P3, sem bloqueio)
  select l.max_offers into v_lim from private.public_request_limits() l;
  if not private.pr_office_sees(v_office, v_pr)
     or private.pr_offers_count(v_pr.id) >= v_lim.max_offers then
    raise exception 'offers_closed' using errcode = '55000';
  end if;

  select * into v_v from private.offer_check(v_pr.type_code, p_insurer, p_insurer_other, p_premium_min,
                                             p_premium_max, p_coverages, p_deductible, p_valid_days, p_note);
  select * into v_set from public.public_request_office_settings s where s.office_id = v_office;

  insert into public.public_request_offers
    (public_request_id, office_id, created_by, idempotency_key, fingerprint, office_district, asf_number,
     insurer, insurer_other, premium_min, premium_max, coverages, deductible, valid_days, valid_until, note)
  values
    (v_pr.id, v_office, v_uid, p_idempotency_key, v_v.fingerprint, v_set.office_district, v_set.asf_number,
     v_v.insurer, v_v.insurer_other, v_v.premium_min, v_v.premium_max, v_v.coverages, v_v.deductible,
     v_v.valid_days, private.pr_today() + v_v.valid_days, v_v.note)
  returning * into v_off;

  insert into public.public_request_offer_audit (action, public_request_id, client_id, office_id, actor_id, offer_id)
  values ('offer_created', v_pr.id, v_pr.client_id, v_office, v_uid, v_off.id);

  -- Sino da cliente: só o tipo (sem valores nem escritório)
  select t.name into v_type from public.insurance_types t where t.code = v_pr.type_code;
  perform private.notify(v_pr.client_id, 'oferta_nova', 'Nova oferta no seu pedido público: ' || v_type,
                         null, 'public_request', v_pr.id);

  return query select x.*, false from private.pr_office_offer_rows(v_office, array[v_off.id]) x;
end;
$$;

-- 9.3 Mediador: alterar a oferta (uma vez)
create or replace function public.update_public_request_offer(
  p_idempotency_key uuid,
  p_offer_id uuid,
  p_insurer text,
  p_insurer_other text,
  p_premium_min numeric,
  p_premium_max numeric,
  p_coverages text[],
  p_deductible text,
  p_valid_days integer,
  p_note text default null
)
returns table (offer_id uuid, public_request_id uuid, ref text, type_code text, type_name text, district text,
               district_label text, office_name text, office_district text, office_district_label text,
               asf_number text, insurer text, insurer_label text, insurer_other text, premium_min numeric,
               premium_max numeric, monthly_min integer, monthly_max integer, coverages jsonb, deductible text,
               deductible_label text, valid_days integer, valid_until date, note text, created_at timestamptz,
               edited_at timestamptz, can_edit boolean, status text, status_at timestamptz, request_id uuid,
               replayed boolean)
language plpgsql volatile security definer set search_path = ''
as $$
#variable_conflict use_column
declare
  v_uid     uuid := auth.uid();
  v_office  uuid;
  v_pr      public.public_requests;
  v_off     public.public_request_offers;
  v_set     public.public_request_office_settings;
  v_v       record;
begin
  if v_uid is null or private.my_role() is distinct from 'mediador' then
    raise exception 'not_authorized' using errcode = '42501';
  end if;
  v_office := private.my_office_id();
  if v_office is null then
    raise exception 'not_authorized' using errcode = '42501';
  end if;
  if p_idempotency_key is null then
    raise exception 'invalid_input' using errcode = '22023', detail = 'idempotency_key';
  end if;

  select * into v_off from public.public_request_offers o where o.id = p_offer_id and o.office_id = v_office;
  if not found then
    raise exception 'offer_not_found' using errcode = 'P0002';
  end if;
  select * into v_pr from public.public_requests r where r.id = v_off.public_request_id for update;
  select * into v_off from public.public_request_offers o where o.id = p_offer_id for update;
  if private.pr_client_blocked(v_office, v_pr.client_id) then
    raise exception 'offer_not_found' using errcode = 'P0002';
  end if;

  if v_off.edited_at is not null and v_off.edit_idempotency_key is distinct from p_idempotency_key then
    raise exception 'offer_already_edited' using errcode = '55000';
  end if;

  select * into v_v from private.offer_check(v_pr.type_code, p_insurer, p_insurer_other, p_premium_min,
                                             p_premium_max, p_coverages, p_deductible, p_valid_days, p_note);

  if v_off.edited_at is not null then
    if v_v.fingerprint <> v_off.edit_fingerprint then
      raise exception 'idempotency_key_reused' using errcode = '22023';
    end if;
    return query select x.*, true from private.pr_office_offer_rows(v_office, array[v_off.id]) x;
    return;
  end if;

  if not private.pr_office_sees(v_office, v_pr) then
    raise exception 'offers_closed' using errcode = '55000';
  end if;

  select * into v_set from public.public_request_office_settings s where s.office_id = v_office;
  update public.public_request_offers o
     set insurer = v_v.insurer, insurer_other = v_v.insurer_other, premium_min = v_v.premium_min,
         premium_max = v_v.premium_max, coverages = v_v.coverages, deductible = v_v.deductible,
         valid_days = v_v.valid_days, valid_until = private.pr_today() + v_v.valid_days, note = v_v.note,
         office_district = v_set.office_district, asf_number = v_set.asf_number,
         edited_at = now(), edited_by = v_uid, edit_idempotency_key = p_idempotency_key,
         edit_fingerprint = v_v.fingerprint
   where o.id = v_off.id;

  insert into public.public_request_offer_audit (action, public_request_id, client_id, office_id, actor_id, offer_id)
  values ('offer_edited', v_pr.id, v_pr.client_id, v_office, v_uid, v_off.id);

  return query select x.*, false from private.pr_office_offer_rows(v_office, array[v_off.id]) x;
end;
$$;

-- 9.4 Mediador: a sua oferta num pedido
create or replace function public.get_my_office_offer(p_public_request_id uuid)
returns table (offer_id uuid, public_request_id uuid, ref text, type_code text, type_name text, district text,
               district_label text, office_name text, office_district text, office_district_label text,
               asf_number text, insurer text, insurer_label text, insurer_other text, premium_min numeric,
               premium_max numeric, monthly_min integer, monthly_max integer, coverages jsonb, deductible text,
               deductible_label text, valid_days integer, valid_until date, note text, created_at timestamptz,
               edited_at timestamptz, can_edit boolean, status text, status_at timestamptz, request_id uuid)
language sql stable security definer set search_path = ''
as $$
  select x.* from private.pr_office_offer_rows(
           private.my_office_id(),
           (select array_agg(o.id) from public.public_request_offers o
            where o.public_request_id = p_public_request_id and o.office_id = private.my_office_id())) x
  where private.my_role() = 'mediador';
$$;

-- 9.5 Mediador: as minhas ofertas
create or replace function public.list_my_office_offers(p_limit integer default 25, p_offset integer default 0)
returns table (offer_id uuid, public_request_id uuid, ref text, type_code text, type_name text, district text,
               district_label text, office_name text, office_district text, office_district_label text,
               asf_number text, insurer text, insurer_label text, insurer_other text, premium_min numeric,
               premium_max numeric, monthly_min integer, monthly_max integer, coverages jsonb, deductible text,
               deductible_label text, valid_days integer, valid_until date, note text, created_at timestamptz,
               edited_at timestamptz, can_edit boolean, status text, status_at timestamptz, request_id uuid,
               total_count bigint)
language sql stable security definer set search_path = ''
as $$
  select x.*, count(*) over ()
  from private.pr_office_offer_rows(
         private.my_office_id(),
         (select array_agg(o.id) from public.public_request_offers o
          where o.office_id = private.my_office_id())) x
  where private.my_role() = 'mediador'
  order by x.created_at desc, x.offer_id
  limit least(greatest(coalesce(p_limit, 25), 1), 200)
  offset greatest(coalesce(p_offset, 0), 0);
$$;

-- 9.5b Mediador: em que pedidos da lista deu oferta ("inclui a sua")
create or replace function public.my_office_offer_ids(p_public_request_ids uuid[])
returns table (public_request_id uuid, offer_id uuid)
language plpgsql stable security definer set search_path = ''
as $$
#variable_conflict use_column
begin
  if cardinality(p_public_request_ids) > 200 then
    raise exception 'invalid_input' using errcode = '22023', detail = 'ids';
  end if;
  return query
    select o.public_request_id, o.id
    from public.public_request_offers o
    join public.public_requests r on r.id = o.public_request_id
    where private.my_role() = 'mediador'
      and o.office_id = private.my_office_id()
      and o.public_request_id = any (coalesce(p_public_request_ids, '{}'))
      and not private.pr_client_blocked(o.office_id, r.client_id)
    order by o.public_request_id;
end;
$$;

-- 9.6 Cliente: as ofertas do seu pedido (por ordem de chegada)
create or replace function public.list_my_public_request_offers(p_public_request_id uuid)
returns table (offer_id uuid, "position" integer, received_at timestamptz, edited_at timestamptz,
               office_id uuid, office_name text, office_district_label text, asf_number text,
               insurer text, insurer_label text, premium_min numeric, premium_max numeric,
               monthly_min integer, monthly_max integer, coverages jsonb, deductible text,
               deductible_label text, valid_until date, note text, status text, can_choose boolean,
               chosen_at timestamptz, access text, access_withdrawn_at timestamptz)
language sql stable security definer set search_path = ''
as $$
  with pr as (
    select r.* from public.public_requests r
    where r.id = p_public_request_id and r.client_id = auth.uid() and private.my_role() = 'cliente'
  ),
  st as (
    select s.can_choose from pr cross join lateral private.pr_state(pr) s
  ),
  x as (
    select o.*, pr.type_code as tcode, pr.client_id as cid,
           row_number() over (order by o.created_at, o.id)::integer as pos,
           c.chosen_at as c_chosen_at,
           case
             when c.id is not null and c.superseded_at is null then 'escolhida'
             when c.id is not null then 'substituida'
             when private.pr_offer_unavailable(o.office_id, pr.client_id) then 'indisponivel'
             when private.pr_today() > o.valid_until then 'expirada'
             else 'disponivel'
           end as st
    from pr
    join public.public_request_offers o on o.public_request_id = pr.id
    left join public.public_request_choices c on c.offer_id = o.id
  )
  select x.id, x.pos, x.created_at, x.edited_at, x.office_id, f.name,
         private.pr_option_label('district', x.office_district), x.asf_number,
         case when x.st <> 'indisponivel' then x.insurer end,
         case when x.st <> 'indisponivel' then
           coalesce(x.insurer_other, private.pr_option_label('offer_insurer', x.insurer)) end,
         case when x.st <> 'indisponivel' then x.premium_min end,
         case when x.st <> 'indisponivel' then x.premium_max end,
         case when x.st <> 'indisponivel' then round(x.premium_min / 12)::integer end,
         case when x.st <> 'indisponivel' then round(x.premium_max / 12)::integer end,
         case when x.st <> 'indisponivel' then private.offer_coverages_json(x.tcode, x.coverages) end,
         case when x.st <> 'indisponivel' then x.deductible end,
         case when x.st <> 'indisponivel' then
           private.pr_option_label('offer_deductible_' || x.tcode, x.deductible) end,
         case when x.st <> 'indisponivel' then x.valid_until end,
         case when x.st <> 'indisponivel' then x.note end,
         x.st,
         x.st = 'disponivel' and coalesce((select st.can_choose from st), false),
         x.c_chosen_at,
         g.status::text,
         case when g.status = 'retirada' then g.withdrawn_at end
  from x
  join public.offices f on f.id = x.office_id
  left join lateral (
    select cg.status, cg.withdrawn_at from public.consent_grants cg
    where cg.client_id = x.cid and cg.office_id = x.office_id
    order by (cg.status in ('pendente', 'ativa')) desc, cg.created_at desc, cg.id
    limit 1
  ) g on true
  order by x.pos;
$$;

-- 9.7 Cliente: escolher uma oferta (atómica e idempotente; decisão 3)
create or replace function public.choose_public_request_offer(
  p_idempotency_key uuid,
  p_offer_id uuid,
  p_consent_version text,
  p_previous_access text default null
)
returns table (public_request_id uuid, offer_id uuid, office_id uuid, office_name text, request_id uuid,
               batch_id uuid, grant_id uuid, chosen_at timestamptz, confirm_until date, reaccess boolean,
               previous_office_id uuid, previous_access text, replayed boolean)
language plpgsql volatile security definer set search_path = ''
as $$
#variable_conflict use_column
declare
  v_uid         uuid := auth.uid();
  v_fp          text;
  v_ch          public.public_request_choices;
  v_offer       public.public_request_offers;
  v_pr          public.public_requests;
  v_st          record;
  v_prev        public.public_request_choices;
  v_has_prev    boolean;
  v_prev_access text;
  v_grant       uuid;
  v_reaccess    boolean;
  v_batch       uuid;
  v_req         uuid;
  v_days        integer;
  v_title       text;
  v_m           uuid;
begin
  if v_uid is null or private.my_role() is distinct from 'cliente' then
    raise exception 'not_authorized' using errcode = '42501';
  end if;
  if not exists (select 1 from auth.users u where u.id = v_uid and u.email_confirmed_at is not null) then
    raise exception 'email_not_confirmed' using errcode = '42501';
  end if;
  if p_idempotency_key is null then
    raise exception 'invalid_input' using errcode = '22023', detail = 'idempotency_key';
  end if;
  if p_previous_access is not null and p_previous_access not in ('retirar', 'manter') then
    raise exception 'invalid_input' using errcode = '22023', detail = 'previous_access';
  end if;

  -- Ações do mesmo cliente em fila (publicar, escolher)
  perform pg_advisory_xact_lock(hashtextextended('public_requests:' || v_uid::text, 0));

  -- Repetição com a mesma chave
  v_fp := md5(coalesce(p_offer_id::text, '') || '|' || coalesce(p_consent_version, '') || '|'
              || coalesce(p_previous_access, ''));
  select * into v_ch from public.public_request_choices c
  where c.client_id = v_uid and c.idempotency_key = p_idempotency_key;
  if found then
    if v_ch.fingerprint <> v_fp then
      raise exception 'idempotency_key_reused' using errcode = '22023';
    end if;
    return query
      select v_ch.public_request_id, v_ch.offer_id, v_ch.office_id, f.name, v_ch.request_id, v_ch.batch_id,
             v_ch.grant_id, v_ch.chosen_at, v_ch.confirm_until, v_ch.reaccess,
             (select pc.office_id from public.public_request_choices pc where pc.id = v_ch.previous_choice_id),
             v_ch.previous_access, true
      from public.offices f where f.id = v_ch.office_id;
    return;
  end if;

  -- A oferta, o pedido (bloqueado para escrita) e o estado agora
  select * into v_offer from public.public_request_offers o where o.id = p_offer_id;
  if not found then
    raise exception 'offer_not_available' using errcode = '55000';
  end if;
  select * into v_pr from public.public_requests r
  where r.id = v_offer.public_request_id and r.client_id = v_uid
  for update;
  if not found then
    raise exception 'offer_not_available' using errcode = '55000';
  end if;
  select * into v_st from private.pr_state(v_pr);
  if not v_st.can_choose then
    if v_st.choose_block = 'choice_pending' then
      raise exception 'choice_pending' using errcode = '55000';
    elsif v_st.choose_block = 'choice_confirmed' then
      raise exception 'choice_confirmed' using errcode = '55000';
    end if;
    raise exception 'offer_not_available' using errcode = '55000';
  end if;
  if exists (select 1 from public.public_request_choices c where c.offer_id = v_offer.id)
     or private.pr_offer_unavailable(v_offer.office_id, v_uid)
     or private.pr_today() > v_offer.valid_until then
    raise exception 'offer_not_available' using errcode = '55000';
  end if;

  -- Texto de consentimento da 001 em vigor
  if p_consent_version is null or p_consent_version is distinct from public.current_consent_version() then
    raise exception 'consent_outdated' using errcode = '23514';
  end if;

  -- Escolha anterior (decisão 3: retirar ou manter, na mesma transação)
  select * into v_prev from public.public_request_choices c
  where c.public_request_id = v_pr.id and c.superseded_at is null
  for update;
  v_has_prev := found;
  if v_has_prev then
    perform 1 from public.consent_grants g
    where g.client_id = v_uid and g.office_id = v_prev.office_id and g.status = 'ativa'
    for update;
    if found then
      if p_previous_access is null then
        raise exception 'previous_access_required' using errcode = '22023';
      end if;
      if p_previous_access = 'retirar' then
        update public.consent_grants g set status = 'retirada'
         where g.client_id = v_uid and g.office_id = v_prev.office_id and g.status = 'ativa';
        v_prev_access := 'retirado';
      else
        v_prev_access := 'mantido';
      end if;
    end if;
    update public.public_request_choices c set superseded_at = now() where c.id = v_prev.id;
  end if;

  -- Concessão ativa ao escritório da oferta (usa a ativa, ativa a pendente,
  -- ou cria uma nova; o trigger da 001 audita)
  v_reaccess := exists (select 1 from public.consent_grants g
                        where g.client_id = v_uid and g.office_id = v_offer.office_id and g.status = 'retirada')
                and not exists (select 1 from public.consent_grants g
                                where g.client_id = v_uid and g.office_id = v_offer.office_id
                                  and g.status in ('ativa', 'pendente'));
  select g.id into v_grant from public.consent_grants g
  where g.client_id = v_uid and g.office_id = v_offer.office_id and g.status = 'ativa'
  for update;
  if not found then
    select g.id into v_grant from public.consent_grants g
    where g.client_id = v_uid and g.office_id = v_offer.office_id and g.status = 'pendente'
    for update;
    if found then
      update public.consent_grants g set status = 'ativa', consent_version = p_consent_version
       where g.id = v_grant;
    else
      insert into public.consent_grants (client_id, office_id, status, consent_version, created_by)
      values (v_uid, v_offer.office_id, 'ativa', p_consent_version, v_uid)
      returning id into v_grant;
    end if;
  end if;

  -- 1 envio da 005a com 1 pedido a esse escritório (o resumo e a oferta
  -- chegam-lhe por get_request_public_context)
  insert into public.client_request_batches (client_id, idempotency_key, fingerprint, note)
  values (v_uid, gen_random_uuid(), md5('oferta|' || v_offer.id::text), null)
  returning id into v_batch;
  v_req := private.add_client_request(v_batch, gen_random_uuid(), v_uid, v_offer.office_id, v_pr.type_code,
                                      null, 'oferta');

  select l.confirm_working_days into v_days from private.offer_limits() l;
  insert into public.public_request_choices
    (public_request_id, offer_id, office_id, client_id, request_id, batch_id, grant_id, consent_version,
     idempotency_key, fingerprint, reaccess, previous_choice_id, previous_access, chosen_at, confirm_until)
  values
    (v_pr.id, v_offer.id, v_offer.office_id, v_uid, v_req, v_batch, v_grant, p_consent_version,
     p_idempotency_key, v_fp, v_reaccess, case when v_has_prev then v_prev.id end, v_prev_access, now(),
     private.pr_add_working_days(private.pr_today(), v_days))
  returning * into v_ch;

  insert into public.public_request_offer_audit (action, public_request_id, client_id, office_id, actor_id,
                                           offer_id, request_id)
  values ('offer_chosen', v_pr.id, v_uid, v_offer.office_id, v_uid, v_offer.id, v_req);

  -- Sino dos mediadores do escritório escolhido: só tipo e distrito
  select 'A sua oferta foi escolhida: ' || t.name || ', ' || coalesce(private.pr_option_label('district', v_pr.district), '')
    into v_title
  from public.insurance_types t where t.code = v_pr.type_code;
  for v_m in
    select m.user_id from public.office_members m
    join public.profiles p on p.id = m.user_id and p.role = 'mediador'
    where m.office_id = v_offer.office_id
    order by m.user_id
  loop
    perform private.notify(v_m, 'oferta_escolhida', v_title, null, 'request', v_req);
  end loop;

  return query
    select v_ch.public_request_id, v_ch.offer_id, v_ch.office_id, f.name, v_ch.request_id, v_ch.batch_id,
           v_ch.grant_id, v_ch.chosen_at, v_ch.confirm_until, v_ch.reaccess,
           case when v_has_prev then v_prev.office_id end, v_ch.previous_access, false
    from public.offices f where f.id = v_ch.office_id;
end;
$$;

-- 9.8 Contexto do pedido nascido de uma escolha (mediador escolhido ou cliente)
create or replace function public.get_request_public_context(p_request_id uuid)
returns table (request_id uuid, public_request_id uuid, ref text, type_code text, type_name text, district text,
               district_label text, summary jsonb, offer jsonb, chosen_at timestamptz, confirm_until date,
               confirm_deadline_passed boolean, is_current boolean, can_confirm boolean,
               confirmed_premium numeric, confirmed_at timestamptz, confirm_reason text,
               confirm_reason_label text, above_max_pct integer, over_threshold boolean, refused_at timestamptz)
language sql stable security definer set search_path = ''
as $$
  select x.* from private.pr_request_context(p_request_id) x
  where (private.my_role() = 'mediador' and private.mediator_sees_request(p_request_id))
     or (private.my_role() = 'cliente' and private.client_owns_request(p_request_id));
$$;

-- 9.9 Mediador: confirmar o prémio firme (uma vez)
create or replace function public.confirm_public_request_premium(
  p_request_id uuid,
  p_premium numeric,
  p_reason text default null
)
returns table (request_id uuid, public_request_id uuid, ref text, type_code text, type_name text, district text,
               district_label text, summary jsonb, offer jsonb, chosen_at timestamptz, confirm_until date,
               confirm_deadline_passed boolean, is_current boolean, can_confirm boolean,
               confirmed_premium numeric, confirmed_at timestamptz, confirm_reason text,
               confirm_reason_label text, above_max_pct integer, over_threshold boolean, refused_at timestamptz,
               replayed boolean)
language plpgsql volatile security definer set search_path = ''
as $$
#variable_conflict use_column
declare
  v_uid     uuid := auth.uid();
  v_office  uuid;
  v_c       public.public_request_choices;
  v_o       public.public_request_offers;
  v_reason  text;
  v_cap     numeric;
  v_title   text;
begin
  if v_uid is null or private.my_role() is distinct from 'mediador' then
    raise exception 'not_authorized' using errcode = '42501';
  end if;
  v_office := private.my_office_id();
  if v_office is null then
    raise exception 'not_authorized' using errcode = '42501';
  end if;

  select * into v_c from public.public_request_choices c
  where c.request_id = p_request_id and c.office_id = v_office;
  if not found or not private.mediator_sees_request(p_request_id) then
    raise exception 'request_not_found' using errcode = 'P0002';
  end if;
  perform 1 from public.public_requests r where r.id = v_c.public_request_id for update;
  select * into v_c from public.public_request_choices c where c.id = v_c.id for update;
  select * into v_o from public.public_request_offers o where o.id = v_c.offer_id;

  select l.premium_cap into v_cap from private.offer_limits() l;
  if p_premium is null or p_premium <= 0 or p_premium > v_cap or p_premium <> round(p_premium, 2) then
    raise exception 'invalid_premium' using errcode = '22023', detail = 'premium';
  end if;
  if p_premium > v_o.premium_max then
    if p_reason is null then
      raise exception 'reason_required' using errcode = '22023';
    end if;
    if not exists (select 1 from public.public_request_options o
                   where o.list_code = 'confirm_reason' and o.value = p_reason and o.active) then
      raise exception 'invalid_input' using errcode = '22023', detail = 'reason';
    end if;
    v_reason := p_reason;
  end if;

  if v_c.confirmed_at is not null then
    if v_c.confirmed_premium = round(p_premium, 2) and v_c.confirm_reason is not distinct from v_reason then
      return query select x.*, true from private.pr_request_context(p_request_id) x;
      return;
    end if;
    raise exception 'already_confirmed' using errcode = '55000';
  end if;
  if v_c.superseded_at is not null then
    raise exception 'choice_superseded' using errcode = '55000';
  end if;
  if exists (select 1 from public.request_refusals f where f.request_id = p_request_id) then
    raise exception 'request_refused' using errcode = '55000';
  end if;

  update public.public_request_choices c
     set confirmed_premium = round(p_premium, 2), confirm_reason = v_reason, confirmed_at = now(),
         confirmed_by = v_uid
   where c.id = v_c.id;

  insert into public.public_request_offer_audit (action, public_request_id, client_id, office_id, actor_id,
                                           offer_id, request_id)
  values ('premium_confirmed', v_c.public_request_id, v_c.client_id, v_office, v_uid, v_c.offer_id, p_request_id);

  select 'Prémio confirmado: ' || t.name || ', ' || f.name into v_title
  from public.public_requests r
  join public.insurance_types t on t.code = r.type_code
  join public.offices f on f.id = v_office
  where r.id = v_c.public_request_id;
  perform private.notify(v_c.client_id, 'premio_confirmado', v_title, null, 'public_request', v_c.public_request_id);

  return query select x.*, false from private.pr_request_context(p_request_id) x;
end;
$$;

-- 9.10 Mediador: recusar um pedido de origem cliente (final)
create or replace function public.refuse_client_request(p_request_id uuid)
returns table (request_id uuid, refused_at timestamptz, replayed boolean)
language plpgsql volatile security definer set search_path = ''
as $$
#variable_conflict use_column
declare
  v_uid     uuid := auth.uid();
  v_office  uuid;
  v_q       public.requests;
  v_f       public.request_refusals;
  v_c       public.public_request_choices;
  v_has_c   boolean;
  v_title   text;
begin
  if v_uid is null or private.my_role() is distinct from 'mediador' then
    raise exception 'not_authorized' using errcode = '42501';
  end if;
  v_office := private.my_office_id();
  if v_office is null then
    raise exception 'not_authorized' using errcode = '42501';
  end if;
  if not private.mediator_sees_request(p_request_id) then
    raise exception 'request_not_found' using errcode = 'P0002';
  end if;

  select * into v_c from public.public_request_choices c where c.request_id = p_request_id;
  v_has_c := found;
  if v_has_c then
    perform 1 from public.public_requests r where r.id = v_c.public_request_id for update;
    select * into v_c from public.public_request_choices c where c.id = v_c.id;
  end if;
  select * into v_q from public.requests q where q.id = p_request_id for update;

  select * into v_f from public.request_refusals f where f.request_id = p_request_id;
  if found then
    return query select v_f.request_id, v_f.refused_at, true;
    return;
  end if;
  if v_q.origin <> 'cliente' then
    raise exception 'invalid_input' using errcode = '22023', detail = 'origin';
  end if;
  if v_q.stage >= 4 then
    raise exception 'request_closed' using errcode = '55000';
  end if;
  if v_has_c and v_c.confirmed_at is not null then
    raise exception 'premium_confirmed' using errcode = '55000';
  end if;

  insert into public.request_refusals (request_id, office_id, refused_by)
  values (p_request_id, v_office, v_uid)
  returning * into v_f;

  insert into public.public_request_offer_audit (action, public_request_id, client_id, office_id, actor_id,
                                           offer_id, request_id)
  values ('request_refused', case when v_has_c then v_c.public_request_id end, v_q.client_id, v_office, v_uid,
          case when v_has_c then v_c.offer_id end, p_request_id);

  select f.name || ' não pode aceitar o seu pedido de ' || v_q.type_name into v_title
  from public.offices f where f.id = v_office;
  perform private.notify(v_q.client_id, 'pedido_recusado', v_title, null,
                         case when v_has_c then 'public_request' else 'request' end,
                         case when v_has_c then v_c.public_request_id else p_request_id end);

  return query select v_f.request_id, v_f.refused_at, false;
end;
$$;

-- 9.11 Recusas visíveis a quem vê o pedido
create or replace function public.get_request_refusals(p_request_ids uuid[])
returns table (request_id uuid, refused_at timestamptz)
language plpgsql stable security definer set search_path = ''
as $$
#variable_conflict use_column
begin
  if cardinality(p_request_ids) > 200 then
    raise exception 'invalid_input' using errcode = '22023', detail = 'ids';
  end if;
  return query
    select f.request_id, f.refused_at
    from public.request_refusals f
    where f.request_id = any (coalesce(p_request_ids, '{}'))
      and ((private.my_role() = 'mediador' and private.mediator_sees_request(f.request_id))
           or (private.my_role() = 'cliente' and private.client_owns_request(f.request_id)))
    order by f.refused_at, f.request_id;
end;
$$;

-- 9.12 Mediador: bloquear quem publicou (sem saber quem é)
create or replace function public.block_public_request_client(p_public_request_id uuid)
returns table (block_id uuid, ref text, type_code text, type_name text, blocked_at timestamptz,
               replayed boolean)
language plpgsql volatile security definer set search_path = ''
as $$
#variable_conflict use_column
declare
  v_uid     uuid := auth.uid();
  v_office  uuid;
  v_pr      public.public_requests;
  v_b       public.office_client_blocks;
begin
  if v_uid is null or private.my_role() is distinct from 'mediador' then
    raise exception 'not_authorized' using errcode = '42501';
  end if;
  v_office := private.my_office_id();
  if v_office is null then
    raise exception 'not_authorized' using errcode = '42501';
  end if;
  select * into v_pr from public.public_requests r where r.id = p_public_request_id;
  if not found then
    raise exception 'request_not_found' using errcode = 'P0002';
  end if;

  perform pg_advisory_xact_lock(hashtextextended('office_block:' || v_office::text || ':' || v_pr.client_id::text, 0));

  -- Repetição: só pelo mesmo pedido onde foi feito (não confirma outros
  -- pedidos da mesma pessoa)
  select * into v_b from public.office_client_blocks b
  where b.office_id = v_office and b.client_id = v_pr.client_id and b.unblocked_at is null;
  if found then
    if v_b.via_public_request_id is distinct from v_pr.id then
      raise exception 'request_not_found' using errcode = 'P0002';
    end if;
    return query select v_b.id, v_pr.ref, v_pr.type_code, t.name, v_b.blocked_at, true
                 from public.insurance_types t where t.code = v_pr.type_code;
    return;
  end if;

  if not (private.pr_office_sees(v_office, v_pr)
          or exists (select 1 from public.public_request_offers o
                     where o.public_request_id = v_pr.id and o.office_id = v_office
                       and v_pr.cancelled_at is null
                       and not exists (select 1 from public.public_request_choices c
                                       where c.offer_id = o.id and c.superseded_at is null))) then
    raise exception 'request_not_found' using errcode = 'P0002';
  end if;

  insert into public.office_client_blocks (office_id, client_id, via_public_request_id, blocked_by)
  values (v_office, v_pr.client_id, v_pr.id, v_uid)
  returning * into v_b;

  insert into public.public_request_offer_audit (action, public_request_id, client_id, office_id, actor_id)
  values ('client_blocked', v_pr.id, v_pr.client_id, v_office, v_uid);

  return query select v_b.id, v_pr.ref, v_pr.type_code, t.name, v_b.blocked_at, false
               from public.insurance_types t where t.code = v_pr.type_code;
end;
$$;

-- 9.13 Mediador: bloqueados por pedido público
create or replace function public.list_public_request_blocks()
returns table (block_id uuid, ref text, type_code text, type_name text, blocked_at timestamptz)
language sql stable security definer set search_path = ''
as $$
  select b.id, r.ref, r.type_code, t.name, b.blocked_at
  from public.office_client_blocks b
  join public.public_requests r on r.id = b.via_public_request_id
  join public.insurance_types t on t.code = r.type_code
  where private.my_role() = 'mediador'
    and b.office_id = private.my_office_id()
    and b.unblocked_at is null
  order by b.blocked_at desc, b.id;
$$;

-- 9.14 Mediador: desbloquear
create or replace function public.unblock_public_request_client(p_block_id uuid)
returns table (block_id uuid, unblocked_at timestamptz, replayed boolean)
language plpgsql volatile security definer set search_path = ''
as $$
#variable_conflict use_column
declare
  v_uid     uuid := auth.uid();
  v_office  uuid;
  v_b       public.office_client_blocks;
begin
  if v_uid is null or private.my_role() is distinct from 'mediador' then
    raise exception 'not_authorized' using errcode = '42501';
  end if;
  v_office := private.my_office_id();
  if v_office is null then
    raise exception 'not_authorized' using errcode = '42501';
  end if;
  select * into v_b from public.office_client_blocks b
  where b.id = p_block_id and b.office_id = v_office and b.via_public_request_id is not null
  for update;
  if not found then
    raise exception 'block_not_found' using errcode = 'P0002';
  end if;
  if v_b.unblocked_at is not null then
    return query select v_b.id, v_b.unblocked_at, true;
    return;
  end if;
  update public.office_client_blocks b set unblocked_at = now(), unblocked_by = v_uid
   where b.id = v_b.id
  returning * into v_b;
  insert into public.public_request_offer_audit (action, public_request_id, client_id, office_id, actor_id)
  values ('client_unblocked', v_b.via_public_request_id, v_b.client_id, v_office, v_uid);
  return query select v_b.id, v_b.unblocked_at, false;
end;
$$;

-- -----------------------------------------------------------------------------
-- 10. Execução: nada para public/anon; authenticated nas RPCs
-- -----------------------------------------------------------------------------
revoke execute on function
  public.list_my_public_requests(integer, integer),
  public.get_my_public_request(uuid),
  public.client_request_offices(),
  public.create_client_requests(uuid, uuid[], text[], text),
  public.get_client_request_batch(uuid, text),
  public.get_offer_catalog(),
  public.create_public_request_offer(uuid, uuid, text, text, numeric, numeric, text[], text, integer, text),
  public.update_public_request_offer(uuid, uuid, text, text, numeric, numeric, text[], text, integer, text),
  public.get_my_office_offer(uuid),
  public.list_my_office_offers(integer, integer),
  public.my_office_offer_ids(uuid[]),
  public.list_my_public_request_offers(uuid),
  public.choose_public_request_offer(uuid, uuid, text, text),
  public.get_request_public_context(uuid),
  public.confirm_public_request_premium(uuid, numeric, text),
  public.refuse_client_request(uuid),
  public.get_request_refusals(uuid[]),
  public.block_public_request_client(uuid),
  public.list_public_request_blocks(),
  public.unblock_public_request_client(uuid)
  from public, anon;
grant execute on function
  public.list_my_public_requests(integer, integer),
  public.get_my_public_request(uuid),
  public.client_request_offices(),
  public.create_client_requests(uuid, uuid[], text[], text),
  public.get_client_request_batch(uuid, text),
  public.get_offer_catalog(),
  public.create_public_request_offer(uuid, uuid, text, text, numeric, numeric, text[], text, integer, text),
  public.update_public_request_offer(uuid, uuid, text, text, numeric, numeric, text[], text, integer, text),
  public.get_my_office_offer(uuid),
  public.list_my_office_offers(integer, integer),
  public.my_office_offer_ids(uuid[]),
  public.list_my_public_request_offers(uuid),
  public.choose_public_request_offer(uuid, uuid, text, text),
  public.get_request_public_context(uuid),
  public.confirm_public_request_premium(uuid, numeric, text),
  public.refuse_client_request(uuid),
  public.get_request_refusals(uuid[]),
  public.block_public_request_client(uuid),
  public.list_public_request_blocks(),
  public.unblock_public_request_client(uuid)
  to authenticated;

revoke execute on function
  public.trg_public_request_offers_guard(), public.trg_public_request_choices_guard(),
  public.trg_office_client_blocks_guard(), public.trg_requests_refused_guard()
  from public, anon, authenticated;

commit;
