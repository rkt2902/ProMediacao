-- =============================================================================
-- Migração 20261203120000_005a_client_requests
-- Objetivo : feature 005a O cliente existente pede um seguro a escritórios onde
--            já tem concessão ativa. Envio do cliente (client_request_batches,
--            o `batch_id` que só o cliente vê), ligação envio-pedido,
--            registo de recusas por limite (sem dados pessoais), criação
--            atómica e idempotente de 1 pedido por tipo e escritório
--            (origin 'cliente'), limites no servidor, notificação a cada
--            mediador do escritório destinatário, leituras para o "Novo
--            pedido", para o ecrã por pedido e para agrupar "Os meus pedidos".
-- Data     : 2026-12-03
-- Estado   : NÃO APLICADA (o lead aplica pela API de gestão depois de mostrar
--            o resumo ao Henrique no gate 3; atualizar esta linha depois).
--            Aplicar DEPOIS da 001 a 001e, 002, 003, 003b, 003c, 004a e 004a2.
-- Spec     : docs/features/005-pedidos-cliente/02-spec.md (US 1, 4.1 a 4.3, 5,
--            6.1, 6.4, 6.5 na parte da 005a, 7)
-- Design   : docs/features/005-pedidos-cliente/03-design.md (ecrãs 2, 4, 5, 6)
-- Testes   : supabase/tests/005a_isolation_matrix.sql (DO único, termina em
--            erro propositado = ROLLBACK)
--
-- =============================================================================
-- CONTRATO (para o flutter-dev)
-- =============================================================================
-- Regras gerais (iguais à 002/003)
--  * Sessão obrigatória (authenticated); anon sem EXECUTE.
--  * Identidade SEMPRE de auth.uid(). Nenhuma RPC recebe o id do cliente.
--  * Erros: a app decide pelo `message` do PostgrestException (código estável
--    em inglês, lista abaixo); `code` = SQLSTATE; `details` = contexto quando
--    indicado. Nunca mostrar `message` ao utilizador.
--  * Leituras sem acesso = 0 linhas (não revela existência). Mediador e admin
--    recebem sempre 0 linhas nas RPCs desta migração.
--  * "batch" nesta migração = ENVIO DO CLIENTE (client_request_batches.id).
--    NÃO é requests.batch_id: num pedido de origem cliente, requests.batch_id
--    é um lote POR ESCRITÓRIO (só os pedidos desse envio a esse escritório,
--    que esse escritório já vê). Assim o mediador nunca vê o id do envio nem
--    chega aos pedidos irmãos a outros escritórios (D4).
--
-- ---- Limites (uma só configuração: private.client_request_limits) ---------
--   até 3 escritórios e 5 tipos por envio; 5 envios por 24 h (janela móvel);
--   10 pedidos em curso de origem cliente (etapa 1 a 3, com concessão ativa
--   no escritório; um envio de 2 tipos a 2 escritórios conta 4);
--   nota até 500 caracteres (char_length, depois de aparar).
--
-- ---- Novo pedido: escritórios escolhíveis ---------------------------------
-- client_request_offices()
--   -> setof (office_id uuid, office_name text,
--             access text,            -- 'ativa' | 'pendente' | 'retirada'
--             selectable boolean,     -- true só com access = 'ativa'
--             unavailable_reason text|null, -- null | 'retirada' | 'pendente'
--                                           -- (reservado 005b: 'not_accepting')
--             grant_id uuid,          -- ativa/pendente: a concessão aberta
--                                     -- (pendente: responder com o fluxo da 001);
--                                     -- retirada: a última retirada
--             access_since timestamptz|null,  -- ativa: accepted_at
--             requested_at timestamptz|null,  -- pendente: quando foi pedido
--             withdrawn_at timestamptz|null,  -- retirada: quando retirou
--             open_type_codes text[], -- tipos com pedido em curso (etapa 1 a 3)
--                                     -- a este escritório: "Em curso com {nome}"
--             previous_type_names text[]) -- retirada: tipos dos pedidos antigos
--                                         -- a este escritório ("Volta a ver o
--                                         -- pedido que já tinha..."); senão {}
--   Ordem: ativas primeiro, depois por nome. Recusada sem concessão aberta
--   (última decisão = recusar): não aparece. "Dar acesso de novo" usa o
--   reaccept_grant(p_office_id, p_version) da 001, sem mudanças.
--
-- client_request_quota()   (limites "antes" na app; o servidor revalida)
--   -> (max_offices int, max_types int, max_sends_24h int, sends_24h int,
--       sends_retry_at timestamptz|null, -- quando volta a poder enviar (só
--                                        -- quando sends_24h >= max)
--       max_open int, open_count int, note_max int, can_send boolean)
--   can_send = sends_24h < max_sends_24h e open_count < max_open.
--
-- ---- Pedir --------------------------------------------------------------
-- create_client_requests(p_idempotency_key uuid, p_office_ids uuid[],
--                        p_type_codes text[], p_note text default null)
--   p_idempotency_key: gerado pela app UMA vez por intenção de pedir (ao abrir
--     a confirmação) e reenviado igual em "Tentar de novo". Repetir a chamada
--     com a mesma chave e o mesmo conteúdo devolve as MESMAS linhas
--     (replayed = true) sem criar nada nem notificar de novo: duplo toque e
--     repetição depois de uma falha de rede não duplicam.
--   p_office_ids: 1 a 3, sem repetir. p_type_codes: 1 a 5 códigos do catálogo
--     ativos, sem repetir. A ordem não conta.
--   p_note: opcional; aparada; vazia = null; vai como `message` em cada pedido
--     (o mediador vê-a como "Nota de {cliente}"); NUNCA vai na notificação.
--   Cria atomicamente 1 pedido por tipo e escritório (etapa 1, origin
--   'cliente', lista = itens ativos do catálogo do tipo, 1 destinatário),
--   auditoria 'created' por pedido (actor = cliente) e 1 notificação por
--   mediador do escritório destinatário. Tudo ou nada.
--   -> setof (outcome text, batch_id uuid, request_id uuid, office_id uuid,
--             office_name text, type_code text, type_name text,
--             created_at timestamptz, replayed boolean, retry_at timestamptz)
--     outcome = 'created': 1 linha por pedido criado (ordem: escritório por
--       nome, tipo pela ordem do catálogo); retry_at null.
--     outcome = 'daily_limit' | 'open_limit': RECUSA POR LIMITE. NÃO é erro
--       (tem de ficar registada, e um erro desfaria o registo): devolve UMA
--       linha com as outras colunas a null, exceto retry_at (daily_limit:
--       quando volta a poder pedir; open_limit: null). Nada foi criado.
--       Copy: "Atingiu o limite de pedidos por hoje." (as duas).
--     A app só mostra "Pedido feito" com outcome = 'created'.
--   Erros (message / SQLSTATE / details):
--     not_authorized        42501  quem chama não é cliente
--     email_not_confirmed   42501  conta sem email confirmado (6.4)
--     invalid_input         22023  chave em falta; escritórios 0, >3, nulos ou
--                                  repetidos (details 'offices'); tipos 0, >5,
--                                  repetidos, desconhecidos ou inativos
--                                  (details 'types' ou o type_code)
--     note_too_long         22001  nota > 500 (details '500')
--     office_not_available  42501  um dos escritórios não tem concessão ATIVA
--                                  agora (não existe, pendente, recusada,
--                                  retirada; não distingue). details = id do
--                                  escritório (o 1.º encontrado). Nada criado.
--                                  Copy: "Este escritório já não tem acesso aos
--                                  seus dados."
--     idempotency_key_reused 22023 a mesma chave com conteúdo diferente (a
--                                  app gera uma chave nova quando a escolha muda)
--     (reservado 005b) office_not_accepting 42501 details = id do escritório:
--                                  cliente bloqueado por esse escritório.
--                                  Copy: "Este escritório não está a aceitar
--                                  novos pedidos seus neste momento."
--
-- ---- Ecrã por pedido ------------------------------------------------------
-- get_client_request_batch(p_batch_id uuid, p_type_code text default null)
--   Linhas do próprio envio (p_type_code filtra um tipo: o ecrã por pedido é
--   por envio e tipo). 0 linhas = "Pedido não encontrado".
--   -> setof (batch_id uuid, batch_created_at timestamptz, note text|null,
--             request_id uuid, office_id uuid, office_name text,
--             type_code text, type_name text, type_sort integer,
--             added_via text,        -- 'pedido' (reservado: 'oferta')
--             stage smallint,
--             status text,           -- 'por_responder' (etapa 1) |
--                                    -- 'documentos_enviados' (2) |
--                                    -- 'em_analise' (3) |
--                                    -- 'enviado_seguradoras' (4) |
--                                    -- 'sem_acesso' (concessão já não ativa;
--                                    --   a app não mostra o estado, 4.3)
--                                    -- (reservado 005b: 'recusado')
--             access_withdrawn boolean, access_withdrawn_at timestamptz|null,
--             documents_sent_at timestamptz|null,
--             item_count integer, required_count integer,
--             answered_count integer,  -- de get_requests_progress (003)
--             reopened_count integer)  -- itens pedidos de novo (004a)
--   Ordem: tipo (catálogo), escritório (nome). Abrir uma linha = ecrã de
--   resposta da 003 com request_id (get_request, get_request_responses).
--
-- get_my_request_batches(p_request_ids uuid[])   (máx. 200 ids)
--   Para agrupar "Os meus pedidos" (5.4): passar os request_id da página de
--   list_my_requests. Pedidos que não são de um envio do cliente: sem linha.
--   -> setof (request_id uuid, batch_id uuid, batch_created_at timestamptz,
--             type_code text,
--             group_office_count integer,  -- escritórios do envio com este tipo
--             batch_type_count integer)    -- tipos diferentes no envio
--   Um grupo partido entre páginas: completar com get_client_request_batch.
--   Erros: invalid_input 22023 (> 200 ids).
--
-- ---- Mediador ---------------------------------------------------------------
-- Sem RPC nova. O pedido aparece nas leituras da 002/003/004a (origin =
-- 'cliente'; message = nota da cliente; author_name = nome da cliente).
-- Sino: kind nova 'pedido_cliente', title "{cliente} iniciou um pedido de
-- {tipo}", body null, object_type 'request', object_id = pedido.
-- ATENÇÃO: o edge function send-request-email (002) não deve ser chamado
-- para pedidos de origem cliente (é o email "o escritório pediu-lhe ...").
--
-- ---- Admin ------------------------------------------------------------------
-- Sem RPC nova nesta fase. client_request_limit_events (kind, data, sem
-- cliente) fica para os agregados do admin (6.5/6.6).
--
-- =============================================================================
-- Notas de desenho
-- =============================================================================
--  * Estado real lido ao vivo a 03/12 (só leitura): 004a2 aplicada; requests
--    com batch_id NOT NULL e SELECT de tabela para authenticated (por isso
--    uma coluna nova em requests seria visível ao mediador: o envio fica
--    numa tabela própria, com RLS só do cliente); 0 pedidos; nenhuma tabela
--    client_request_*; 1 overload por função.
--  * Validada a 03/12 num Postgres 16 local descartável (stub de auth e
--    storage, ACL por defeito como o projeto): 001 a 004a2 + esta, esta duas
--    vezes sem erro; 005a_isolation_matrix 38 PASS / 0 FAIL (e 5 FAIL com
--    uma política permissiva de propósito: a matriz deteta a fuga);
--    regressões 001 66/0/1 RISCO, 001de 15, 002 35, 002b 13, 003 44, 003b 11,
--    003c 15, 004a 61, 004a2 17 (0 FAIL); duplo toque real em 2 sessões
--    simultâneas com a mesma chave: 1 envio, a 2.ª devolve replayed = true.
--    NÃO foi aplicada nem testada no projeto Supabase.
--  * Idempotente e numa só transação. Nada destrutivo: só tabelas e funções
--    novas; nenhuma função existente é alterada.
--  * Reutiliza: itens do catálogo como a 002 (kind/label copiados pelo
--    servidor, source 'catalogo', catalog_item_id), o trigger de auditoria
--    de request_recipients (002), private.notify (002),
--    private.has_active_grant (001d), get_requests_progress (003),
--    private.item_reopened (004a), reaccept_grant (001d).
--  * Concessão: FOR SHARE em cada concessão ativa (como a 002): uma retirada
--    em simultâneo espera pelo fim da criação. pg_advisory_xact_lock por
--    cliente serializa os envios do mesmo cliente (limites e chave de
--    idempotência consistentes).
--  * Escrita só por RPC SECURITY DEFINER; as tabelas novas só dão SELECT a
--    authenticated (as do envio) ou nada (registo de limites). Envio e ligação
--    imutáveis; o registo de limites só aceita INSERT.
--  * PREPARADO PARA A 005b (sem implementar): em create_client_requests, o
--    ponto marcado "005b: bloqueio" é onde entra a verificação do bloqueio
--    do cliente por escritório (erro office_not_accepting, antes de criar
--    nada); em get_client_request_batch, o estado 'recusado' entra antes de
--    'sem_acesso' quando houver recusa do pedido; no limite de pedidos em
--    curso, os recusados deixam de contar (private.client_open_request_count).
--  * ROADMAP (nota do lead, 03/12; não implementado): depois da 005a vem o
--    "pedido público" com ofertas de escritórios sem acesso; aceitar uma
--    oferta dá a concessão e cria um pedido normal (origin 'cliente') a esse
--    escritório, NO MESMO ENVIO. Por isso: (1) o envio não guarda contagens
--    nem lista fechada; os pedidos entram por client_request_batch_items, que
--    aceita linhas novas mais tarde (added_via: hoje só 'pedido'; a versão
--    futura alarga o CHECK para 'oferta'); (2) a criação de UM pedido está em
--    private.add_client_request (envio, escritório, tipo, nota, added_via),
--    sem limites, chave de idempotência nem formato da RPC: a aceitação de
--    uma oferta chama-a depois de criar a concessão. A única regra dentro
--    dela é a concessão ativa nesse momento (4.1). Os limites de envios por
--    24 h contam envios (não pedidos acrescentados depois).
-- =============================================================================

begin;

-- -----------------------------------------------------------------------------
-- 1. Tabelas
-- -----------------------------------------------------------------------------

-- Envio do cliente: o "batch_id" que só o cliente vê.
create table if not exists public.client_request_batches (
  id               uuid primary key default gen_random_uuid(),
  client_id        uuid not null references public.profiles (id) on delete restrict,
  idempotency_key  uuid not null,
  fingerprint      text not null check (fingerprint ~ '^[0-9a-f]{32}$'),  -- md5 do conteúdo pedido
  note             text check (note is null or char_length(note) between 1 and 500),
  created_at       timestamptz not null default now(),
  unique (client_id, idempotency_key)
);
create index if not exists client_request_batches_client_created_idx
  on public.client_request_batches (client_id, created_at desc);
comment on table public.client_request_batches is
  '005a: envio do cliente (1 pedido por tipo e escritório). Só o cliente titular lê. Pode ganhar pedidos mais tarde (client_request_batch_items).';

-- Pedidos de cada envio (1 linha por pedido). Aceita linhas novas mais tarde.
create table if not exists public.client_request_batch_items (
  request_id  uuid primary key references public.requests (id) on delete restrict,
  batch_id    uuid not null references public.client_request_batches (id) on delete restrict,
  added_via   text not null default 'pedido' check (added_via in ('pedido')),
  created_at  timestamptz not null default now()
);
create index if not exists client_request_batch_items_batch_idx
  on public.client_request_batch_items (batch_id);

-- Recusas por limite (6.5): sem cliente, sem pedido, só o tipo e a data.
create table if not exists public.client_request_limit_events (
  id          bigint generated always as identity primary key,
  kind        text not null check (kind in ('daily_limit', 'open_limit')),
  office_id   uuid,  -- reservado para limites por escritório; null nos limites do cliente
  created_at  timestamptz not null default now()
);
create index if not exists client_request_limit_events_created_idx
  on public.client_request_limit_events (created_at);

-- -----------------------------------------------------------------------------
-- 2. Triggers (envio e ligação imutáveis; registo de limites só INSERT)
-- -----------------------------------------------------------------------------
create or replace function public.trg_client_batches_immutable()
returns trigger
language plpgsql set search_path = ''
as $$
begin
  raise exception 'O envio do cliente não se altera nem se apaga' using errcode = '42501';
end;
$$;

drop trigger if exists client_request_batches_immutable on public.client_request_batches;
create trigger client_request_batches_immutable
  before update or delete on public.client_request_batches
  for each row execute function public.trg_client_batches_immutable();
drop trigger if exists client_request_batch_items_immutable on public.client_request_batch_items;
create trigger client_request_batch_items_immutable
  before update or delete on public.client_request_batch_items
  for each row execute function public.trg_client_batches_immutable();

drop trigger if exists client_request_limit_events_no_update_delete on public.client_request_limit_events;
create trigger client_request_limit_events_no_update_delete
  before update or delete on public.client_request_limit_events
  for each row execute function public.trg_consent_audit_immutable();
drop trigger if exists client_request_limit_events_no_truncate on public.client_request_limit_events;
create trigger client_request_limit_events_no_truncate
  before truncate on public.client_request_limit_events
  for each statement execute function public.trg_consent_audit_immutable();

-- -----------------------------------------------------------------------------
-- 3. RLS e privilégios
-- -----------------------------------------------------------------------------
alter table public.client_request_batches      enable row level security;
alter table public.client_request_batch_items  enable row level security;
alter table public.client_request_limit_events enable row level security;

revoke all on public.client_request_batches, public.client_request_batch_items,
              public.client_request_limit_events
  from public, anon, authenticated;
grant select on public.client_request_batches     to authenticated;
grant select on public.client_request_batch_items to authenticated;
-- client_request_limit_events: nada (RLS ativo, sem políticas)

do $$
declare
  v_seq text := pg_get_serial_sequence('public.client_request_limit_events', 'id');
begin
  if v_seq is not null then
    execute format('revoke all on sequence %s from public, anon, authenticated', v_seq);
  end if;
end;
$$;

drop policy if exists client_request_batches_select_client on public.client_request_batches;
create policy client_request_batches_select_client on public.client_request_batches
  for select to authenticated using (client_id = auth.uid());

drop policy if exists client_request_batch_items_select_client on public.client_request_batch_items;
create policy client_request_batch_items_select_client on public.client_request_batch_items
  for select to authenticated using (
    exists (select 1 from public.client_request_batches b
            where b.id = batch_id and b.client_id = auth.uid())
  );
-- Mediador e admin: sem política = 0 linhas. INSERT/UPDATE/DELETE: sem
-- privilégio (só as RPCs SECURITY DEFINER escrevem).

-- -----------------------------------------------------------------------------
-- 4. Auxiliares em private (só chamadas dentro de funções SECURITY DEFINER)
-- -----------------------------------------------------------------------------

-- 4.1 Limites (uma só configuração, 6.5)
create or replace function private.client_request_limits()
returns table (max_offices integer, max_types integer, max_sends_24h integer,
               max_open integer, note_max integer)
language sql immutable set search_path = ''
as $$
  select 3, 5, 5, 10, 500;
$$;

-- 4.2 Pedidos em curso de origem cliente que contam para o limite.
--     (005b: excluir aqui os pedidos recusados pelo escritório.)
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
    and private.has_active_grant(q.client_id, r.office_id);
$$;

-- 4.3 Envios na janela de 24 h e quando volta a haver vaga
create or replace function private.client_send_window(p_client uuid)
returns table (sends integer, retry_at timestamptz)
language sql stable set search_path = ''
as $$
  with w as (
    select b.created_at from public.client_request_batches b
    where b.client_id = p_client and b.created_at > now() - interval '24 hours'
  ), lim as (select l.max_sends_24h from private.client_request_limits() l)
  select (select count(*)::integer from w),
         case when (select count(*) from w) >= (select max_sends_24h from lim) then
           (select w.created_at from w order by w.created_at
            offset greatest((select count(*) from w) - (select max_sends_24h from lim), 0) limit 1)
           + interval '24 hours'
         end;
$$;

-- 4.4 Copia a lista do catálogo do tipo (itens ativos, pela ordem), como a
--     002 faz para os itens do catálogo: o servidor copia kind e label.
create or replace function private.copy_catalog_items(p_request uuid, p_type_code text)
returns integer
language plpgsql volatile set search_path = ''
as $$
declare
  v_n integer;
begin
  insert into public.request_items (request_id, position, kind, label, source, catalog_item_id)
  select p_request, (row_number() over (order by ci.position))::smallint, ci.kind, ci.label, 'catalogo', ci.id
  from public.insurance_type_items ci
  where ci.type_code = p_type_code and ci.active;
  get diagnostics v_n = row_count;
  if v_n = 0 then
    raise exception 'invalid_input' using errcode = '22023', detail = left(p_type_code, 50);
  end if;
  return v_n;
end;
$$;

-- 4.5 Cria UM pedido de origem cliente dentro de um envio. Sem limites nem
--     idempotência (são de quem chama). Única regra própria: concessão ATIVA
--     do cliente com o escritório neste momento (4.1). Também o caminho da
--     futura aceitação de oferta (ver ROADMAP no cabeçalho).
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
  -- sem dados de saúde)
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

  return v_req;
end;
$$;

revoke execute on function
  private.client_request_limits(), private.client_open_request_count(uuid),
  private.client_send_window(uuid), private.copy_catalog_items(uuid, text),
  private.add_client_request(uuid, uuid, uuid, uuid, text, text, text)
  from public, anon, authenticated;

-- -----------------------------------------------------------------------------
-- 5. RPCs (identidade sempre por auth.uid())
-- -----------------------------------------------------------------------------

-- 5.1 Escritórios do cliente para o "Novo pedido"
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
  select g.office_id, o.name, g.status::text, g.status = 'ativa',
         case g.status when 'ativa' then null else g.status::text end,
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

-- 5.2 Limites e uso atual (para a app avisar antes; o servidor revalida)
create or replace function public.client_request_quota()
returns table (max_offices integer, max_types integer, max_sends_24h integer, sends_24h integer,
               sends_retry_at timestamptz, max_open integer, open_count integer, note_max integer,
               can_send boolean)
language sql stable security definer set search_path = ''
as $$
  select l.max_offices, l.max_types, l.max_sends_24h, w.sends, w.retry_at,
         l.max_open, oc.n, l.note_max,
         w.sends < l.max_sends_24h and oc.n < l.max_open
  from private.client_request_limits() l
  cross join private.client_send_window(auth.uid()) w
  cross join (select private.client_open_request_count(auth.uid()) as n) oc
  where auth.uid() is not null and private.my_role() = 'cliente';
$$;

-- 5.3 Pedir (atómico e idempotente)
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
    -- 005b: bloqueio. Aqui entra a verificação "o cliente está bloqueado por
    -- este escritório?" -> raise 'office_not_accepting' (42501, details = id),
    -- antes de criar nada.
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

-- 5.4 Ecrã por pedido: linhas do próprio envio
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
           not private.has_active_grant(q.client_id, r.office_id) as withdrawn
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
           -- 005b: 'recusado' entra aqui, antes de 'sem_acesso'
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

-- 5.5 Agrupar "Os meus pedidos" (5.4)
create or replace function public.get_my_request_batches(p_request_ids uuid[])
returns table (request_id uuid, batch_id uuid, batch_created_at timestamptz, type_code text,
               group_office_count integer, batch_type_count integer)
language plpgsql stable security definer set search_path = ''
as $$
#variable_conflict use_column
begin
  if cardinality(p_request_ids) > 200 then
    raise exception 'invalid_input' using errcode = '22023';
  end if;
  return query
    select bi.request_id, b.id, b.created_at, q.insurance_type_code,
           (select count(*)::integer from public.client_request_batch_items bi2
            join public.requests q2 on q2.id = bi2.request_id
            where bi2.batch_id = b.id and q2.insurance_type_code = q.insurance_type_code),
           (select count(distinct q3.insurance_type_code)::integer from public.client_request_batch_items bi3
            join public.requests q3 on q3.id = bi3.request_id
            where bi3.batch_id = b.id)
    from public.client_request_batch_items bi
    join public.client_request_batches b on b.id = bi.batch_id
    join public.requests q on q.id = bi.request_id
    where bi.request_id = any (coalesce(p_request_ids, '{}'))
      and b.client_id = auth.uid();
end;
$$;

-- -----------------------------------------------------------------------------
-- 6. Execução: nada para public/anon; authenticated nas RPCs
-- -----------------------------------------------------------------------------
revoke execute on function
  public.client_request_offices(),
  public.client_request_quota(),
  public.create_client_requests(uuid, uuid[], text[], text),
  public.get_client_request_batch(uuid, text),
  public.get_my_request_batches(uuid[])
  from public, anon;
grant execute on function
  public.client_request_offices(),
  public.client_request_quota(),
  public.create_client_requests(uuid, uuid[], text[], text),
  public.get_client_request_batch(uuid, text),
  public.get_my_request_batches(uuid[])
  to authenticated;

revoke execute on function public.trg_client_batches_immutable() from public, anon, authenticated;

commit;
