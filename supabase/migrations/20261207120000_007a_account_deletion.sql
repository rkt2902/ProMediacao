-- =============================================================================
-- Migração 20261207120000_007a_account_deletion
-- Objetivo : feature 007a Apagar a conta (cliente). Pedido com carência de 7
--            dias e cancelamento, efeitos imediatos (escritórios sem acesso,
--            pedido público cancelado, sessões noutros aparelhos terminadas),
--            bloqueio da conta durante a carência, apagamento final atómico e
--            repetível (Storage pela função de servidor), perfil anonimizado,
--            auth.users apagado, conservação só do que o D2 diz, auditoria,
--            tarefa agendada (pg_cron) e teste de cobertura.
-- Data     : 2026-12-07
-- Estado   : APLICADA a 2026-12-07 pelo lead (API de gestão) e verificada ao
--            vivo (queries 1 a 7; matriz 007a 35/0).
-- Spec     : docs/features/007-apagar-conta/02-spec.md (stories 1 a 6),
--            03-design.md ("Notas para o plano", matriz de estados),
--            decisions.md (gates 1 e 2 da 007, 06/12).
-- Requer   : 001 a 006b aplicadas. Função de servidor account-deletion
--            (supabase/functions/account-deletion) publicada a seguir.
--
-- =============================================================================
-- RESUMO PARA O HENRIQUE
-- =============================================================================
--  O que esta migração faz ao ser aplicada (nada é apagado ao aplicar):
--   * ATIVA DUAS EXTENSÕES: pg_cron (tarefas agendadas) e pg_net (a base de
--     dados chama a função de servidor). Agenda uma tarefa de 5 em 5 minutos,
--     "account-deletion-tick", que só faz alguma coisa quando há apagamentos
--     com a data vencida ou emails por enviar.
--   * Cria as tabelas account_deletions (o pedido e a data) e
--     account_deletion_audit (registo sem nome, email nem conteúdo).
--   * Liga um filtro em TODOS os pedidos da app à base de dados
--     (pgrst.db_pre_request): uma conta em apagamento só consegue ler o
--     estado do apagamento e cancelar. Para as outras contas nada muda.
--   * Muda a ligação do perfil a auth.users: o perfil pode ficar (anonimizado)
--     depois de o utilizador de Auth ser apagado. Para as contas normais o
--     comportamento é o mesmo de antes.
--   * Abre uma exceção controlada nas regras "não se apaga" das tabelas de
--     pedidos, concessões, ofertas e envios: só a função de apagamento final,
--     dentro da sua própria transação, consegue apagar essas linhas. As
--     auditorias que se conservam continuam impossíveis de apagar.
--
--  O que acontece quando um cliente pede para apagar a conta:
--   * Logo: os escritórios deixam de ver os dados (concessões ativas e
--     pendentes passam a retiradas), recebem "Um cliente retirou o acesso"
--     (sem nome), o pedido público aberto é cancelado, as sessões noutros
--     aparelhos terminam e a conta fica parada 7 dias (pode cancelar). Os
--     pedidos por enviar e as escolhas da 006b à espera do prémio ficam sem
--     acesso (a concessão foi retirada). Cancelar não devolve os acessos.
--   * Ao fim de 7 dias, APAGADO DEFINITIVAMENTE (sem recuperação):
--       - todos os ficheiros no Storage e as linhas dos ficheiros;
--       - todos os pedidos (também os já enviados ao escritório, D3 A) com
--         respostas, rascunhos, revisões, fichas, leituras e exportações;
--       - pedidos públicos, resumos, ofertas e escolhas (D8 B);
--       - concessões, notas dos escritórios sobre o cliente (D2 A), bloqueios,
--         envios, notificações do cliente e as notificações dos escritórios
--         que tinham o nome dele;
--       - o utilizador de Auth (email, sessões, identidades, registo de
--         entradas do Auth) e o contador de envios do email.
--   * Fica, 5 anos provisórios (D2 A, a rever com o parecer), sem nome, email
--     nem conteúdo: o perfil com o mesmo id e o nome "Conta apagada", as
--     aceitações do aviso de privacidade, consent_audit, request_audit,
--     public_request_audit, public_request_offer_audit, o pedido de
--     apagamento e a sua auditoria. O email fica livre para uma conta nova.
--   * A eliminação automática ao fim dos 5 anos NÃO está nesta migração
--     (fica para quando o parecer fixar o prazo).
--
--  Depois de aplicar (lead, gate 3), uma vez:
--   1. Publicar a função account-deletion e definir o segredo
--      ACCOUNT_DELETION_CRON_SECRET (valor aleatório longo).
--   2. Guardar no Vault (SQL Editor) três segredos com estes nomes:
--        select vault.create_secret('https://aboducqavmsmlzslrseu.supabase.co/functions/v1/account-deletion', 'account_deletion_function_url');
--        select vault.create_secret('<a chave anon do projeto>', 'account_deletion_anon_key');
--        select vault.create_secret('<o mesmo valor de ACCOUNT_DELETION_CRON_SECRET>', 'account_deletion_cron_secret');
--      Sem eles a tarefa agendada não chama a função (aviso no registo) e os
--      apagamentos ficam em atraso (contagem "overdue" no admin).
--   3. Authentication > URL Configuration: acrescentar
--      {origem da app}/cliente/conta/apagar às Redirect URLs; e o ramo
--      "apagar" no template do Magic Link (decisão 3 do design). Passo a passo
--      em supabase/functions/README.md, secção account-deletion.
--
-- =============================================================================
-- CONTRATO PARA O FLUTTER-DEV (app)
-- =============================================================================
--  Erros: a mensagem do erro (PostgrestException.message) é o código estável.
--  A app nunca calcula a data do apagamento nem a idade da sessão.
--
--  1. public.get_account_deletion_preview()  [cliente; página Apagar a conta]
--     returns table (
--       email                 text,        -- da conta (cabeça da página)
--       offices_with_access   integer,     -- concessões ativas
--       files                 integer,     -- ficheiros no arquivo (não apagados)
--       requests              integer,     -- pedidos a escritórios
--       open_public_requests  integer,     -- pedidos públicos abertos ("Quem deixa de ver")
--       public_requests       integer,     -- todos os pedidos públicos ("O que é apagado"; 0 = sem a linha)
--       has_password          boolean,     -- false: "Nome, email e o registo de entrada."
--       session_recent        boolean,     -- true = passo 2 (escrever APAGAR)
--       session_auth_at       timestamptz, -- "Confirmou que é você às {hora}" (null se não recente)
--       session_recent_until  timestamptz, -- "Pode apagar até às {hora}" (null se não recente)
--       consequences_version  text,        -- 'v0.1': mandar igual no pedido
--       grace_days            integer,     -- 7
--       scheduled_for_if_now  timestamptz, -- "A {data}" se pedir agora
--       already_pending       boolean)     -- true: ir para a carência
--     Erros: not_authorized (não é cliente ou sem sessão).
--
--  2. public.request_account_deletion(p_idempotency_key uuid,
--                                     p_confirmation text,
--                                     p_consequences_version text)
--     returns table (deletion_id uuid, status text, requested_at timestamptz,
--                    scheduled_for timestamptz, outcome text, replayed boolean,
--                    email_status text)
--       outcome 'requested'       : pedido novo (ou a mesma chave repetida:
--                                   replayed = true). Aviso "Apagamento pedido."
--       outcome 'already_pending' : já havia um pedido (outra chave): ir para a
--                                   carência com "O apagamento já tinha sido pedido."
--     p_confirmation: o texto do campo; o servidor aceita maiúsculas/minúsculas e
--     ignora espaços nas pontas. A chave nova por cada toque em "Apagar a conta"
--     (a mesma em "Tentar de novo" depois de um erro de rede).
--     Erros (ordem de verificação):
--       not_authorized         não é cliente ou sem sessão
--       invalid_input          chave nula, ou chave já usada num pedido antigo
--                              (cancelado): gerar uma chave nova
--       invalid_confirmation   a palavra não é APAGAR (erro no campo)
--       consequences_outdated  a versão do texto mudou: recarregar a página
--       reauth_required        a sessão não foi confirmada nos últimos 10 min:
--                              folha volta ao passo 1 ("Passaram mais de 10 minutos...")
--
--  3. public.get_my_account_deletion()  [arranque da app e ecrã da carência]
--     returns table (deletion_id uuid, status text, email text,
--                    requested_at timestamptz, scheduled_for timestamptz,
--                    email_status text, offices_withdrawn integer,
--                    public_requests_cancelled integer, files integer,
--                    requests integer)
--       0 linhas = conta normal. 1 linha (status 'pendente') = só o ecrã da carência.
--       email_status: 'a_enviar' | 'a_tentar' | 'enviado' | 'falhou'
--                     ('falhou' = aviso "Não conseguimos enviar o email...").
--       As contagens são as do momento do pedido ("Os {n} escritórios...").
--     Erros: not_authorized.
--
--  4. public.cancel_account_deletion()
--     returns table (deletion_id uuid, status text, cancelled_at timestamptz,
--                    replayed boolean)
--       status 'cancelado'. Repetir depois de cancelado (até 1 h) devolve o
--       mesmo com replayed = true. As concessões retiradas NÃO voltam.
--       Esta sessão continua; vai para "Com quem partilho" com o aviso.
--     Erros: not_authorized; not_found (não há pedido para cancelar).
--
--  5. Bloqueio durante a carência: qualquer outro pedido à API de dados (tabelas
--     e RPCs) de uma conta em apagamento falha com HTTP 403 e
--     code/message 'account_deletion_pending'. A app trata-o como "ir para o
--     ecrã da carência" (chamar get_my_account_deletion). Ficam permitidas só as
--     RPCs 2 a 4 (a 1 também é recusada: com already_pending a app já está na
--     carência). O Storage também recusa ler e carregar objetos. As funções de
--     servidor (sign-file-url, etc.) não leem nada de uma conta em apagamento
--     porque os escritórios já não têm concessão ativa.
--
--  6. Função de servidor account-deletion (contrato completo no cabeçalho de
--     supabase/functions/account-deletion/index.ts e no README das funções):
--       { action: 'reauth' }  com sessão de cliente: envia o link mágico de
--         confirmação, que volta a /cliente/conta/apagar. 200 { ok, next_allowed_at };
--         429 too_soon { retry_after_seconds }; 409 already_pending; 502 send_failed.
--       { action: 'cancel_by_link', token }  SEM sessão (chave anon), na página
--         aberta pelo link do email: /cancelar-apagamento#t=<token>.
--         200 { ok: true, outcome: 'cancelled', email } ("Apagamento cancelado")
--         200 { ok: true, outcome: 'invalid' }          ("Este link já não é válido")
--         O cancelamento pelo link termina TODAS as sessões da conta (os
--         tokens de acesso já emitidos valem até expirarem, como em qualquer
--         "terminar sessão" do Supabase).
--       { action: 'run' } é só da tarefa agendada (cabeçalho x-cron-secret).
--
--  7. Admin: public.admin_account_deletion_counts() returns table (pending,
--     cancelled, completed, failed_30d, overdue) só contagens, nunca ids.
--
-- =============================================================================
-- NOTAS DE DESENHO
-- =============================================================================
--  * Estado real lido ao vivo a 06/12 (só leitura, MCP): 001 a 006b aplicadas;
--    pg_cron e pg_net disponíveis mas não instalados; Vault instalado e vazio;
--    postgres com DELETE em auth.users e auth.sessions; storage.objects com o
--    trigger protect_delete (apagar por SQL é recusado); nenhum db_pre_request;
--    publicação do Realtime sem tabelas.
--  * Storage: apagar linhas de storage.objects por SQL não apaga o ficheiro
--    (documentação do Supabase, "Delete Objects": "should always be done via
--    the Storage API") e o trigger protect_delete recusa-o. Por isso a tarefa
--    agendada só chama a função de servidor (pg_net), que remove os objetos
--    pela Storage API (service role) e SÓ DEPOIS chama erase_account. O
--    erase_account confirma 0 objetos com o prefixo do cliente em todos os
--    buckets; se houver algum, falha sem apagar nada e repete-se.
--  * Atómico e repetível: erase_account apaga tudo numa transação; um erro a
--    meio desfaz tudo (bloco com EXCEPTION = savepoint), regista a falha
--    (código, sem dados) e a próxima corrida (5 min) repete. Repetir depois de
--    concluído devolve 'already_completed'.
--  * Regras "não se apaga": as funções de trigger existentes passam a aceitar o
--    DELETE só quando a transação corrente está registada em
--    private.account_erasure_context (linha escrita por erase_account e apagada
--    no fim; impossível de escrever pela app). As auditorias conservadas
--    (consent_audit, request_audit, public_request_audit,
--    public_request_offer_audit, privacy_notice_acceptances,
--    account_deletion_audit) continuam sem exceção nenhuma.
--  * Concessões pendentes passam a retiradas só neste contexto (fase 'start').
--    O motivo "conta_apagada" fica em account_deletion_audit e NUNCA numa
--    tabela que o escritório lê (consent_audit é visível ao escritório): D6 A.
--  * Bloqueio durante a carência: pgrst.db_pre_request (guard.pre_request)
--    recusa todos os pedidos à API de dados de uma conta em apagamento, exceto
--    as RPCs 2 a 4 do contrato; política RESTRICTIVE em storage.objects para o
--    Storage (que não passa pelo db_pre_request). Os escritórios já perdem o
--    acesso pela retirada das concessões (as regras da 001 a 006b).
--  * Sessão recente: claim amr do JWT (hora da autenticação desta sessão, por
--    link mágico) e a sessão (session_id) ainda existe em auth.sessions.
--    Nunca o relógio do aparelho.
--  * Perfil: a FK profiles.id -> auth.users sai; um trigger em auth.users
--    (AFTER DELETE) apaga o perfil não anonimizado, como o ON DELETE CASCADE
--    antigo, e um trigger em profiles exige o utilizador de Auth ao inserir.
--  * Pedidos por enviar ("cancelados" na spec): o modelo não tem estado
--    cancelado; ficam sem acesso pela retirada e são apagados no fim. Escolhas
--    da 006b à espera do prémio: a retirada põe-nas em 'acesso_retirado' (o
--    estado neutro que a 006b já mostra). Ver DECISÕES EM ABERTO no handoff.
--  * Cobertura: private.account_erasure_registry() diz o tratamento de cada
--    coluna uuid com dados de pessoas; private.account_erasure_uncovered()
--    devolve as colunas novas sem tratamento (o teste da matriz falha).
--  * Não cobre (fora do SQL): register_attempts guarda HMAC do email com chave
--    da função (não recalculável aqui) e expira em 1 dia; cópias de segurança
--    do fornecedor (rotação normal, texto das consequências).
--  * Validada a 06/12 num Postgres 16 local descartável (stubs de auth,
--    storage e Vault; pg_cron real; pg_net falso que regista as chamadas):
--    aplicada duas vezes seguidas (idempotente); matriz 007a 35 PASS, 0 FAIL;
--    regressão 001 a 006b (15 matrizes) sem nenhuma diferença face à base sem a
--    007a; teste da função (007a_deletion_check.mjs) 29 PASS, 0 FAIL.
-- =============================================================================

begin;

-- -----------------------------------------------------------------------------
-- 0. Extensões
-- -----------------------------------------------------------------------------
create extension if not exists pg_cron with schema pg_catalog;
create extension if not exists pg_net;
create extension if not exists pgcrypto with schema extensions;  -- já existe no projeto

-- -----------------------------------------------------------------------------
-- 1. Tabelas novas
-- -----------------------------------------------------------------------------
create table if not exists public.account_deletions (
  id                         uuid primary key default gen_random_uuid(),
  client_id                  uuid not null references public.profiles (id) on delete restrict,
  status                     text not null default 'pendente'
                               check (status in ('pendente', 'cancelado', 'concluido')),
  idempotency_key            uuid not null,
  consequences_version       text not null check (consequences_version ~ '^v[0-9]{1,3}(\.[0-9]{1,3})?$'),
  requested_at               timestamptz not null default now(),
  scheduled_for              timestamptz not null,
  session_auth_at            timestamptz,  -- quando confirmou por email (prova da reautenticação)
  offices_withdrawn          integer not null default 0 check (offices_withdrawn >= 0),
  grants_pending_withdrawn   integer not null default 0 check (grants_pending_withdrawn >= 0),
  public_requests_cancelled  integer not null default 0 check (public_requests_cancelled >= 0),
  files_count                integer not null default 0 check (files_count >= 0),
  requests_count             integer not null default 0 check (requests_count >= 0),
  sessions_ended             integer not null default 0 check (sessions_ended >= 0),
  cancel_token_hash          text check (cancel_token_hash is null or cancel_token_hash ~ '^[0-9a-f]{64}$'),
  cancelled_at               timestamptz,
  cancelled_via              text check (cancelled_via in ('app', 'link')),
  completed_at               timestamptz,
  request_email_status       text not null default 'a_enviar'
                               check (request_email_status in ('a_enviar', 'a_tentar', 'enviado', 'falhou')),
  request_email_attempts     smallint not null default 0 check (request_email_attempts between 0 and 10),
  cancel_email_status        text check (cancel_email_status in ('a_enviar', 'a_tentar', 'enviado', 'falhou')),
  cancel_email_attempts      smallint not null default 0 check (cancel_email_attempts between 0 and 10),
  completion_email_status    text check (completion_email_status in ('enviado', 'falhou')),
  email_last_attempt_at      timestamptz,
  erase_attempts             integer not null default 0 check (erase_attempts >= 0),
  erase_claimed_until        timestamptz,
  last_failure_code          text check (last_failure_code is null or last_failure_code ~ '^[a-z0-9_]{1,60}$'),
  last_failure_at            timestamptz,
  unique (client_id, idempotency_key),
  check (scheduled_for > requested_at),
  check ((status = 'cancelado') = (cancelled_at is not null and cancelled_via is not null)),
  check ((status = 'concluido') = (completed_at is not null)),
  check (status = 'pendente' or cancel_token_hash is null)
);
create unique index if not exists account_deletions_one_pending_uidx
  on public.account_deletions (client_id) where status = 'pendente';
create index if not exists account_deletions_due_idx
  on public.account_deletions (scheduled_for) where status = 'pendente';
create index if not exists account_deletions_client_idx on public.account_deletions (client_id);
comment on table public.account_deletions is
  '007a: pedidos de apagamento da conta (carência de 7 dias). Escrita só por funções.';

-- Auditoria do apagamento: só identificador pseudónimo, ação, contagens e data.
create table if not exists public.account_deletion_audit (
  id           bigint generated always as identity primary key,
  deletion_id  uuid not null,  -- sem FK de propósito: sobrevive
  subject_id   uuid not null,  -- id do perfil (anonimizado no fim)
  action       text not null check (action in (
                 'requested', 'grants_withdrawn', 'public_requests_cancelled', 'sessions_ended',
                 'cancelled', 'storage_removed', 'completed', 'failed',
                 'email_sent', 'email_failed')),
  actor        text not null check (actor in ('cliente', 'link', 'tarefa')),
  counts       jsonb not null default '{}'::jsonb check (jsonb_typeof(counts) = 'object'),
  code         text check (code is null or code ~ '^[a-z0-9_]{1,60}$'),
  created_at   timestamptz not null default now()
);
create index if not exists account_deletion_audit_deletion_idx on public.account_deletion_audit (deletion_id);
create index if not exists account_deletion_audit_action_idx on public.account_deletion_audit (action, created_at);

-- Contexto do apagamento: uma linha por transação de erase_account (ou do início
-- da carência), apagada no fim. Só funções do dono escrevem aqui.
create table if not exists private.account_erasure_context (
  xact       xid8 primary key,
  client_id  uuid not null,
  phase      text not null check (phase in ('start', 'erase'))
);

alter table public.account_deletions enable row level security;
alter table public.account_deletion_audit enable row level security;
alter table private.account_erasure_context enable row level security;

revoke all on table public.account_deletions from public, anon, authenticated, service_role;
revoke all on table public.account_deletion_audit from public, anon, authenticated, service_role;
revoke all on table private.account_erasure_context from public, anon, authenticated, service_role;
revoke all on sequence public.account_deletion_audit_id_seq from public, anon, authenticated, service_role;

-- O cliente lê o seu estado (nunca o hash do token nem a chave): colunas e RLS.
grant select (id, client_id, status, requested_at, scheduled_for, cancelled_at, cancelled_via,
              completed_at, request_email_status)
  on public.account_deletions to authenticated;
drop policy if exists account_deletions_select_own on public.account_deletions;
create policy account_deletions_select_own on public.account_deletions
  for select to authenticated using (client_id = (select auth.uid()));
-- account_deletion_audit: RLS sem políticas (ninguém pela app; admin só agregados).

-- -----------------------------------------------------------------------------
-- 2. Auxiliares privadas
-- -----------------------------------------------------------------------------
create or replace function private.account_deletion_grace()
returns interval language sql immutable set search_path = ''
as $$ select interval '7 days' $$;

create or replace function private.account_deletion_reauth_window()
returns interval language sql immutable set search_path = ''
as $$ select interval '10 minutes' $$;

-- Versão do texto das consequências (03-design.md: "v0.1 rascunho até ao parecer").
create or replace function private.account_deletion_text_version()
returns text language sql immutable set search_path = ''
as $$ select 'v0.1'::text $$;

-- Cliente em apagamento nesta transação e nesta fase (null = fora do contexto).
create or replace function private.account_erasure_client(p_phase text)
returns uuid
language sql volatile security definer set search_path = ''
as $$
  select c.client_id from private.account_erasure_context c
  where c.xact = pg_catalog.pg_current_xact_id() and c.phase = p_phase;
$$;

create or replace function private.account_erasure_begin(p_client uuid, p_phase text)
returns void
language sql volatile security definer set search_path = ''
as $$
  insert into private.account_erasure_context (xact, client_id, phase)
  values (pg_catalog.pg_current_xact_id(), p_client, p_phase)
  on conflict (xact) do update set client_id = excluded.client_id, phase = excluded.phase;
$$;

create or replace function private.account_erasure_end()
returns void
language sql volatile security definer set search_path = ''
as $$
  delete from private.account_erasure_context c where c.xact = pg_catalog.pg_current_xact_id();
$$;

-- Hora da autenticação DESTA sessão (claim amr do JWT), se a sessão ainda existir.
create or replace function private.session_auth_at()
returns timestamptz
language plpgsql stable security definer set search_path = ''
as $$
declare
  v_claims jsonb := auth.jwt();
  v_sid    text;
  v_ts     bigint;
begin
  if auth.uid() is null or v_claims is null then
    return null;
  end if;
  v_sid := v_claims ->> 'session_id';
  if v_sid is null or v_sid !~ '^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$'
     or not exists (select 1 from auth.sessions s where s.id = v_sid::uuid and s.user_id = auth.uid()) then
    return null;
  end if;
  select max((e ->> 'timestamp')::bigint) into v_ts
  from jsonb_array_elements(case when jsonb_typeof(v_claims -> 'amr') = 'array'
                                 then v_claims -> 'amr' else '[]'::jsonb end) e
  where jsonb_typeof(e) = 'object' and (e ->> 'timestamp') ~ '^[0-9]{1,12}$';
  if v_ts is null then
    return null;
  end if;
  return to_timestamp(v_ts);
end;
$$;

-- A conta de quem chama está em apagamento? (Storage e pré-pedido)
create or replace function private.account_deletion_blocked()
returns boolean
language sql stable security definer set search_path = ''
as $$
  select auth.uid() is not null
     and exists (select 1 from public.account_deletions d
                 where d.client_id = auth.uid() and d.status = 'pendente');
$$;

-- Contagens do ecrã de consequências (sem nomes)
create or replace function private.account_deletion_counts(p_client uuid)
returns table (offices_with_access integer, files integer, requests integer,
               open_public_requests integer, public_requests integer)
language sql stable security definer set search_path = ''
as $$
  select
    (select count(distinct g.office_id) from public.consent_grants g
      where g.client_id = p_client and g.status = 'ativa')::integer,
    (select count(*) from public.client_files f
      where f.client_id = p_client and f.deleted_at is null)::integer,
    (select count(*) from public.requests r where r.client_id = p_client)::integer,
    (select count(*) from public.public_requests p
      where p.client_id = p_client and p.cancelled_at is null
        and private.pr_status(p) in ('a_espera', 'com_ofertas', 'para_escolher'))::integer,
    (select count(*) from public.public_requests p where p.client_id = p_client)::integer;
$$;

-- Pede à função de servidor que trabalhe já (emails, apagamentos vencidos).
-- Nunca falha quem a chama; sem configuração no Vault só deixa um aviso.
-- O corpo do pedido não leva dados pessoais.
create or replace function private.account_deletion_ping()
returns boolean
language plpgsql volatile security definer set search_path = ''
as $$
declare
  v_url    text;
  v_key    text;
  v_secret text;
begin
  select max(s.decrypted_secret) filter (where s.name = 'account_deletion_function_url'),
         max(s.decrypted_secret) filter (where s.name = 'account_deletion_anon_key'),
         max(s.decrypted_secret) filter (where s.name = 'account_deletion_cron_secret')
    into v_url, v_key, v_secret
  from vault.decrypted_secrets s
  where s.name in ('account_deletion_function_url', 'account_deletion_anon_key', 'account_deletion_cron_secret');
  if v_url is null or v_key is null or v_secret is null or v_url !~ '^https?://' then
    raise warning 'account_deletion_not_configured';
    return false;
  end if;
  perform net.http_post(
    url := v_url,
    body := jsonb_build_object('action', 'run'),
    params := '{}'::jsonb,
    headers := jsonb_build_object('Content-Type', 'application/json', 'apikey', v_key,
                                  'Authorization', 'Bearer ' || v_key, 'x-cron-secret', v_secret),
    timeout_milliseconds := 60000);
  return true;
exception when others then
  raise warning 'account_deletion_ping_failed %', sqlstate;
  return false;
end;
$$;

-- -----------------------------------------------------------------------------
-- 3. Perfil e auth.users: o perfil anonimizado sobrevive ao utilizador de Auth
-- -----------------------------------------------------------------------------
alter table public.profiles add column if not exists deleted_at timestamptz;
comment on column public.profiles.deleted_at is
  '007a: conta apagada. Perfil anonimizado ("Conta apagada"), sem utilizador de Auth.';
alter table public.profiles drop constraint if exists profiles_id_fkey;

create or replace function private.trg_profiles_integrity()
returns trigger
language plpgsql security definer set search_path = ''
as $$
begin
  if tg_op = 'INSERT' then
    if new.deleted_at is not null or not exists (select 1 from auth.users u where u.id = new.id) then
      raise exception 'O perfil precisa de um utilizador de Auth' using errcode = '23503';
    end if;
    return new;
  end if;
  if new.id <> old.id then
    raise exception 'O id do perfil não muda' using errcode = '42501';
  end if;
  if (old.deleted_at is not null or new.deleted_at is not null)
     and private.account_erasure_client('erase') is distinct from old.id then
    raise exception 'O perfil de uma conta apagada não se altera' using errcode = '42501';
  end if;
  return new;
end;
$$;
drop trigger if exists profiles_integrity on public.profiles;
create trigger profiles_integrity
  before insert or update on public.profiles
  for each row execute function private.trg_profiles_integrity();

-- Igual ao ON DELETE CASCADE antigo para as contas normais (as FKs restrict dos
-- registos continuam a impedir apagar um perfil com histórico, como antes).
create or replace function private.trg_auth_users_after_delete()
returns trigger
language plpgsql security definer set search_path = ''
as $$
begin
  delete from public.profiles p where p.id = old.id and p.deleted_at is null;
  return null;
end;
$$;
drop trigger if exists auth_users_delete_profile on auth.users;
create trigger auth_users_delete_profile
  after delete on auth.users
  for each row execute function private.trg_auth_users_after_delete();

-- -----------------------------------------------------------------------------
-- 4. Regras "não se apaga": exceção só no contexto do apagamento
--    (corpos iguais aos atuais, lidos ao vivo, mais as linhas marcadas 007a)
-- -----------------------------------------------------------------------------
create or replace function public.trg_consent_audit_immutable()
returns trigger
language plpgsql set search_path = ''
as $$
begin
  -- 007a: só estas três (filhas de pedidos apagados); as auditorias conservadas nunca
  if tg_op = 'DELETE' and tg_level = 'ROW'
     and tg_table_name in ('request_refusals', 'form_exports', 'request_item_review_events')
     and private.account_erasure_client('erase') is not null then
    return old;
  end if;
  raise exception 'A auditoria só aceita INSERT' using errcode = '42501';
end;
$$;

create or replace function public.trg_requests_no_delete()
returns trigger
language plpgsql set search_path = ''
as $$
begin
  if tg_op = 'DELETE' and private.account_erasure_client('erase') is not null then  -- 007a
    return old;
  end if;
  raise exception 'Os pedidos não se apagam' using errcode = '42501';
end;
$$;

create or replace function public.trg_consent_grants_no_delete()
returns trigger
language plpgsql set search_path = ''
as $$
begin
  if old.client_id = private.account_erasure_client('erase') then  -- 007a
    return old;
  end if;
  raise exception 'As concessões não se apagam' using errcode = '42501';
end;
$$;

create or replace function public.trg_client_batches_immutable()
returns trigger
language plpgsql set search_path = ''
as $$
begin
  if tg_op = 'DELETE' and private.account_erasure_client('erase') is not null then  -- 007a
    return old;
  end if;
  raise exception 'O envio do cliente não se altera nem se apaga' using errcode = '42501';
end;
$$;

create or replace function public.trg_public_requests_guard()
returns trigger
language plpgsql set search_path = ''
as $$
begin
  if tg_op = 'DELETE' then
    if old.client_id = private.account_erasure_client('erase') then  -- 007a
      return old;
    end if;
    raise exception 'O pedido público não se apaga' using errcode = '42501';
  end if;
  if (new.id, new.ref, new.client_id, new.type_code, new.district, new.answers, new.summary,
      new.simplified, new.consent_version, new.idempotency_key, new.fingerprint,
      new.published_at, new.open_until, new.excluded_office_ids)
     is distinct from
     (old.id, old.ref, old.client_id, old.type_code, old.district, old.answers, old.summary,
      old.simplified, old.consent_version, old.idempotency_key, old.fingerprint,
      old.published_at, old.open_until, old.excluded_office_ids) then
    raise exception 'O pedido público publicado não muda' using errcode = '42501';
  end if;
  if old.cancelled_at is not null and new.cancelled_at is distinct from old.cancelled_at then
    raise exception 'O cancelamento não se altera' using errcode = '42501';
  end if;
  return new;
end;
$$;

create or replace function public.trg_public_request_offers_guard()
returns trigger
language plpgsql set search_path = ''
as $$
begin
  if tg_op = 'DELETE' then
    if private.account_erasure_client('erase') is not null then  -- 007a
      return old;
    end if;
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

create or replace function public.trg_public_request_choices_guard()
returns trigger
language plpgsql set search_path = ''
as $$
begin
  if tg_op = 'DELETE' then
    if old.client_id = private.account_erasure_client('erase') then  -- 007a
      return old;
    end if;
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

create or replace function public.trg_office_client_blocks_guard()
returns trigger
language plpgsql set search_path = ''
as $$
begin
  if tg_op = 'DELETE' then
    if old.client_id = private.account_erasure_client('erase') then  -- 007a
      return old;
    end if;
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
    if private.account_erasure_client('erase') is not null then  -- 007a
      return old;
    end if;
    select q.stage into v_stage from public.requests q where q.id = old.request_id;
    if v_stage is distinct from 1
       and not (old.sent_at is null and old.request_item_id is not null and private.item_reopened(old.request_item_id)) then
      raise exception 'Ficheiros de um pedido enviado não se desligam' using errcode = '42501';
    end if;
    return old;
  end if;
end;
$$;

create or replace function public.trg_request_item_answers_guard()
returns trigger
language plpgsql set search_path = ''
as $$
declare
  v_stage smallint;
  v_item  uuid := case when tg_op = 'DELETE' then old.request_item_id else new.request_item_id end;
begin
  if tg_op = 'DELETE' and private.account_erasure_client('erase') is not null then  -- 007a
    return old;
  end if;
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

-- Concessões: no início da carência, também pendente -> retirada (só nesse contexto)
create or replace function public.trg_consent_grants_before_update()
returns trigger
language plpgsql security definer set search_path = ''
as $$
begin
  -- só o cliente titular (service role, com auth.uid() nulo, não precisa de mudar estados)
  if auth.uid() is not null and auth.uid() <> old.client_id then
    raise exception 'Só o cliente titular pode alterar a concessão' using errcode = '42501';
  end if;
  if new.client_id <> old.client_id or new.office_id <> old.office_id
     or new.created_by is distinct from old.created_by or new.created_at <> old.created_at
     or new.accepted_at is distinct from old.accepted_at
     or new.declined_at is distinct from old.declined_at
     or new.withdrawn_at is distinct from old.withdrawn_at
     or new.invited_name is distinct from old.invited_name then
    raise exception 'Campos da concessão não alteráveis' using errcode = '42501';
  end if;
  if new.status = old.status then
    -- sem mudança de estado nada muda (nem a versão do texto)
    if new.consent_version <> old.consent_version then
      raise exception 'A versão só muda ao aceitar' using errcode = '42501';
    end if;
    return new;
  end if;
  if not ((old.status = 'pendente' and new.status in ('ativa', 'recusada'))
       or (old.status = 'ativa' and new.status = 'retirada')
       -- 007a: início da carência do apagamento da conta
       or (old.status = 'pendente' and new.status = 'retirada'
           and coalesce(old.client_id = private.account_erasure_client('start'), false))) then
    raise exception 'Transição de estado não permitida: % -> %', old.status, new.status using errcode = '23514';
  end if;
  if new.status <> 'ativa' and new.consent_version <> old.consent_version then
    raise exception 'A versão só muda ao aceitar' using errcode = '42501';
  end if;
  new.updated_at := now();
  if new.status = 'ativa'    then new.accepted_at  := now(); end if;
  if new.status = 'recusada' then new.declined_at  := now(); end if;
  if new.status = 'retirada' then new.withdrawn_at := now(); end if;
  return new;
end;
$$;

-- Durante a carência nenhum escritório ganha uma concessão nova (create-client,
-- escolha de oferta, voltar a aceitar).
create or replace function private.trg_consent_grants_account_deletion()
returns trigger
language plpgsql security definer set search_path = ''
as $$
begin
  if exists (select 1 from public.account_deletions d
             where d.client_id = new.client_id and d.status = 'pendente') then
    raise exception 'client_unavailable' using errcode = '55000';
  end if;
  return new;
end;
$$;
drop trigger if exists consent_grants_account_deletion on public.consent_grants;
create trigger consent_grants_account_deletion
  before insert on public.consent_grants
  for each row execute function private.trg_consent_grants_account_deletion();

-- Pedido de apagamento: chaves e datas fixas, transições só pendente -> cancelado|concluido
create or replace function private.trg_account_deletions_guard()
returns trigger
language plpgsql set search_path = ''
as $$
begin
  if tg_op = 'DELETE' then
    raise exception 'O pedido de apagamento não se apaga' using errcode = '42501';
  end if;
  if (new.id, new.client_id, new.idempotency_key, new.consequences_version, new.requested_at,
      new.scheduled_for, new.session_auth_at)
     is distinct from
     (old.id, old.client_id, old.idempotency_key, old.consequences_version, old.requested_at,
      old.scheduled_for, old.session_auth_at) then
    raise exception 'O pedido de apagamento não muda' using errcode = '42501';
  end if;
  if new.status <> old.status and not (old.status = 'pendente' and new.status in ('cancelado', 'concluido')) then
    raise exception 'Transição de estado não permitida' using errcode = '23514';
  end if;
  return new;
end;
$$;
drop trigger if exists account_deletions_guard on public.account_deletions;
create trigger account_deletions_guard
  before update or delete on public.account_deletions
  for each row execute function private.trg_account_deletions_guard();
drop trigger if exists account_deletions_no_truncate on public.account_deletions;
create trigger account_deletions_no_truncate
  before truncate on public.account_deletions
  for each statement execute function public.trg_consent_audit_immutable();

drop trigger if exists account_deletion_audit_no_update_delete on public.account_deletion_audit;
create trigger account_deletion_audit_no_update_delete
  before update or delete on public.account_deletion_audit
  for each row execute function public.trg_consent_audit_immutable();
drop trigger if exists account_deletion_audit_no_truncate on public.account_deletion_audit;
create trigger account_deletion_audit_no_truncate
  before truncate on public.account_deletion_audit
  for each statement execute function public.trg_consent_audit_immutable();

-- -----------------------------------------------------------------------------
-- 5. Bloqueio durante a carência
-- -----------------------------------------------------------------------------
-- 5.1 API de dados: pgrst.db_pre_request corre antes de cada pedido (tabelas e RPCs)
create schema if not exists guard;
revoke all on schema guard from public;
grant usage on schema guard to anon, authenticated, service_role, authenticator;

create or replace function guard.pre_request()
returns void
language plpgsql volatile security definer set search_path = ''
as $$
declare
  v_blocked boolean := false;
  v_path    text;
begin
  begin
    if auth.uid() is null then
      return;  -- anon e service role: nada muda
    end if;
    select exists (select 1 from public.account_deletions d
                   where d.client_id = auth.uid() and d.status = 'pendente')
      into v_blocked;
  exception when others then
    -- Nunca derrubar a API por causa desta verificação (sem dados no registo)
    raise warning 'account_deletion_pre_request_error %', sqlstate;
    return;
  end;
  if not v_blocked then
    return;
  end if;
  v_path := regexp_replace(coalesce(current_setting('request.path', true), ''), '^/*(rest/v1/+)?', '');
  if v_path in ('rpc/get_my_account_deletion', 'rpc/cancel_account_deletion', 'rpc/request_account_deletion') then
    return;
  end if;
  raise sqlstate 'PGRST' using
    message = json_build_object('code', 'account_deletion_pending',
                                'message', 'account_deletion_pending',
                                'details', null, 'hint', null)::text,
    detail = json_build_object('status', 403, 'headers', json_build_object())::text;
end;
$$;
revoke all on function guard.pre_request() from public;
grant execute on function guard.pre_request() to anon, authenticated, service_role, authenticator;

alter role authenticator set pgrst.db_pre_request = 'guard.pre_request';
notify pgrst, 'reload config';

-- 5.2 Storage (não passa pelo db_pre_request): política RESTRICTIVE para todos os buckets
drop policy if exists account_deletion_block on storage.objects;
create policy account_deletion_block on storage.objects
  as restrictive for all to authenticated
  using (not (select private.account_deletion_blocked()))
  with check (not (select private.account_deletion_blocked()));

-- -----------------------------------------------------------------------------
-- 6. Cobertura: o que acontece a cada coluna com ids de pessoas ou dos seus dados
--    treatment: apagado | conservado (D2) | anonimizado | fora (nunca é um
--    cliente: mediador, admin, escritório). key = conjunto usado na verificação
--    final (client, request, public_request, file, batch, grant, offer, choice,
--    item, field, object); null = coberta por outra coluna da mesma linha.
--    Coluna nova com ids sem linha aqui => private.account_erasure_uncovered()
--    devolve-a e a matriz 007a falha (regra para a 006c e seguintes).
-- -----------------------------------------------------------------------------
create or replace function private.account_erasure_registry()
returns table (table_name text, column_name text, treatment text, key text)
language sql immutable set search_path = ''
as $$
  values
    ('private.pending_registrations',        'user_id',               'apagado',     'client'),
    ('private.account_erasure_context',      'client_id',             'fora',        null),  -- transitório
    ('public.account_deletions',             'client_id',             'conservado',  null),
    ('public.account_deletion_audit',        'subject_id',            'conservado',  null),
    ('public.account_deletion_audit',        'deletion_id',           'conservado',  null),
    ('public.profiles',                      'id',                    'anonimizado', null),
    ('public.client_files',                  'client_id',             'apagado',     'client'),
    ('public.client_office_notes',           'client_id',             'apagado',     'client'),
    ('public.client_office_notes',           'author_id',             'fora',        'client'),
    ('public.client_request_batches',        'client_id',             'apagado',     'client'),
    ('public.client_request_batch_items',    'batch_id',              'apagado',     'batch'),
    ('public.client_request_batch_items',    'request_id',            'apagado',     'request'),
    ('public.consent_grants',                'client_id',             'apagado',     'client'),
    ('public.consent_grants',                'created_by',            'apagado',     'client'),
    ('public.consent_audit',                 'client_id',             'conservado',  null),
    ('public.consent_audit',                 'actor_id',              'conservado',  null),
    ('public.consent_audit',                 'grant_id',              'conservado',  null),
    ('public.privacy_notice_acceptances',    'user_id',               'conservado',  null),
    ('public.office_members',                'user_id',               'fora',        'client'),
    ('public.notifications',                 'recipient_id',          'apagado',     'client'),
    ('public.notifications',                 'object_id',             'apagado',     'object'),
    ('public.requests',                      'client_id',             'apagado',     'client'),
    ('public.requests',                      'author_id',             'apagado',     'client'),
    ('public.requests',                      'batch_id',              'apagado',     null),
    ('public.request_items',                 'request_id',            'apagado',     'request'),
    ('public.request_recipients',            'request_id',            'apagado',     'request'),
    ('public.proposals',                     'request_id',            'apagado',     'request'),
    ('public.proposals',                     'created_by',            'fora',        'client'),
    ('public.request_audit',                 'request_id',            'conservado',  null),
    ('public.request_audit',                 'client_id',             'conservado',  null),
    ('public.request_audit',                 'actor_id',              'conservado',  null),
    ('public.request_files',                 'request_id',            'apagado',     'request'),
    ('public.request_files',                 'request_item_id',       'apagado',     'item'),
    ('public.request_files',                 'file_id',               'apagado',     'file'),
    ('public.request_item_answers',          'request_id',            'apagado',     'request'),
    ('public.request_item_answers',          'request_item_id',       'apagado',     'item'),
    ('public.request_submissions',           'request_id',            'apagado',     'request'),
    ('public.request_submissions',           'submitted_by',          'apagado',     'client'),
    ('public.request_item_reviews',          'request_id',            'apagado',     'request'),
    ('public.request_item_reviews',          'request_item_id',       'apagado',     'item'),
    ('public.request_item_reviews',          'decided_by',            'fora',        'client'),
    ('public.request_item_review_events',    'request_id',            'apagado',     'request'),
    ('public.request_item_review_events',    'request_item_id',       'apagado',     'item'),
    ('public.request_item_review_events',    'actor_id',              'apagado',     null),
    ('public.request_item_answer_drafts',    'request_id',            'apagado',     'request'),
    ('public.request_item_answer_drafts',    'request_item_id',       'apagado',     'item'),
    ('public.upload_check_counts',           'request_id',            'apagado',     'request'),
    ('public.form_fields',                   'request_id',            'apagado',     'request'),
    ('public.form_fields',                   'source_file_id',        'apagado',     'file'),
    ('public.form_fields',                   'source_item_id',        'apagado',     'item'),
    ('public.form_fields',                   'confirmed_by',          'fora',        'client'),
    ('public.form_fields',                   'updated_by',            'fora',        'client'),
    ('public.form_field_candidates',         'request_id',            'apagado',     'request'),
    ('public.form_field_candidates',         'field_id',              'apagado',     'field'),
    ('public.form_field_candidates',         'source_file_id',        'apagado',     'file'),
    ('public.form_field_candidates',         'source_item_id',        'apagado',     'item'),
    ('public.form_coverages',                'request_id',            'apagado',     'request'),
    ('public.form_coverages',                'source_file_id',        'apagado',     'file'),
    ('public.form_coverages',                'confirmed_by',          'fora',        'client'),
    ('public.file_readings',                 'request_id',            'apagado',     'request'),
    ('public.file_readings',                 'file_id',               'apagado',     'file'),
    ('public.file_readings',                 'read_by',               'fora',        'client'),
    ('public.form_exports',                  'request_id',            'apagado',     'request'),
    ('public.form_exports',                  'exported_by',           'fora',        'client'),
    ('public.insurer_rules',                 'created_by',            'fora',        'client'),
    ('public.request_refusals',              'request_id',            'apagado',     'request'),
    ('public.request_refusals',              'refused_by',            'fora',        'client'),
    ('public.public_requests',               'client_id',             'apagado',     'client'),
    ('public.public_request_views',          'public_request_id',     'apagado',     'public_request'),
    ('public.public_request_audit',          'public_request_id',     'conservado',  null),
    ('public.public_request_audit',          'client_id',             'conservado',  null),
    ('public.public_request_audit',          'actor_id',              'conservado',  null),
    ('public.public_request_office_settings','terms_accepted_by',     'fora',        'client'),
    ('public.public_request_office_settings','updated_by',            'fora',        'client'),
    ('public.public_request_offers',         'public_request_id',     'apagado',     'public_request'),
    ('public.public_request_offers',         'created_by',            'fora',        'client'),
    ('public.public_request_offers',         'edited_by',             'fora',        'client'),
    ('public.public_request_choices',        'client_id',             'apagado',     'client'),
    ('public.public_request_choices',        'public_request_id',     'apagado',     'public_request'),
    ('public.public_request_choices',        'offer_id',              'apagado',     'offer'),
    ('public.public_request_choices',        'request_id',            'apagado',     'request'),
    ('public.public_request_choices',        'batch_id',              'apagado',     'batch'),
    ('public.public_request_choices',        'grant_id',              'apagado',     'grant'),
    ('public.public_request_choices',        'previous_choice_id',    'apagado',     'choice'),
    ('public.public_request_choices',        'confirmed_by',          'fora',        'client'),
    ('public.public_request_offer_audit',    'public_request_id',     'conservado',  null),
    ('public.public_request_offer_audit',    'offer_id',              'conservado',  null),
    ('public.public_request_offer_audit',    'request_id',            'conservado',  null),
    ('public.public_request_offer_audit',    'client_id',             'conservado',  null),
    ('public.public_request_offer_audit',    'actor_id',              'conservado',  null),
    ('public.office_client_blocks',          'client_id',             'apagado',     'client'),
    ('public.office_client_blocks',          'via_public_request_id', 'apagado',     'public_request'),
    ('public.office_client_blocks',          'blocked_by',            'fora',        'client'),
    ('public.office_client_blocks',          'unblocked_by',          'fora',        'client')
$$;

-- Colunas com ids (uuid) nas tabelas de public e private, ou com FK para
-- profiles / auth.users, que o registo acima não trata.
create or replace function private.account_erasure_uncovered()
returns table (table_name text, column_name text)
language sql stable security definer set search_path = ''
as $$
  select n.nspname || '.' || c.relname, a.attname::text
  from pg_catalog.pg_attribute a
  join pg_catalog.pg_class c on c.oid = a.attrelid
  join pg_catalog.pg_namespace n on n.oid = c.relnamespace
  where c.relkind in ('r', 'p')
    and n.nspname in ('public', 'private')
    and a.attnum > 0 and not a.attisdropped
    and a.atttypid in ('pg_catalog.uuid'::pg_catalog.regtype, 'pg_catalog._uuid'::pg_catalog.regtype)
    and a.attname <> 'id'
    and a.attname !~ '(^office_id$|^office_ids$|^excluded_office_ids$|^catalog_item_id$|idempotency_key$)'
  union
  select n.nspname || '.' || c.relname, a.attname::text
  from pg_catalog.pg_constraint k
  join pg_catalog.pg_class c on c.oid = k.conrelid
  join pg_catalog.pg_namespace n on n.oid = c.relnamespace
  join pg_catalog.pg_attribute a on a.attrelid = k.conrelid and a.attnum = any (k.conkey)
  where k.contype = 'f'
    and n.nspname in ('public', 'private')
    and k.confrelid in ('public.profiles'::pg_catalog.regclass, 'auth.users'::pg_catalog.regclass)
  except
  select r.table_name, r.column_name from private.account_erasure_registry() r;
$$;

-- -----------------------------------------------------------------------------
-- 7. RPCs do cliente
-- -----------------------------------------------------------------------------

-- 7.1 Página Apagar a conta: contagens, sessão recente e até quando, versão
create or replace function public.get_account_deletion_preview()
returns table (email text, offices_with_access integer, files integer, requests integer,
               open_public_requests integer, public_requests integer, has_password boolean,
               session_recent boolean, session_auth_at timestamptz, session_recent_until timestamptz,
               consequences_version text, grace_days integer, scheduled_for_if_now timestamptz,
               already_pending boolean)
language plpgsql stable security definer set search_path = ''
as $$
#variable_conflict use_column
declare
  v_uid    uuid := auth.uid();
  v_auth   timestamptz;
  v_recent boolean;
begin
  if v_uid is null or private.my_role() is distinct from 'cliente' then
    raise exception 'not_authorized' using errcode = '42501';
  end if;
  v_auth := private.session_auth_at();
  v_recent := v_auth is not null
              and v_auth > now() - private.account_deletion_reauth_window()
              and v_auth <= now() + interval '1 minute';
  return query
  select p.email,
         c.offices_with_access, c.files, c.requests, c.open_public_requests, c.public_requests,
         coalesce((select coalesce(u.encrypted_password, '') <> '' from auth.users u where u.id = v_uid), false),
         v_recent,
         case when v_recent then v_auth end,
         case when v_recent then v_auth + private.account_deletion_reauth_window() end,
         private.account_deletion_text_version(),
         extract(day from private.account_deletion_grace())::integer,
         now() + private.account_deletion_grace(),
         exists (select 1 from public.account_deletions d where d.client_id = v_uid and d.status = 'pendente')
  from public.profiles p
  cross join private.account_deletion_counts(v_uid) c
  where p.id = v_uid;
end;
$$;

-- 7.2 Pedir o apagamento (atómico: pedido + efeitos imediatos)
create or replace function public.request_account_deletion(
  p_idempotency_key uuid, p_confirmation text, p_consequences_version text)
returns table (deletion_id uuid, status text, requested_at timestamptz, scheduled_for timestamptz,
               outcome text, replayed boolean, email_status text)
language plpgsql volatile security definer set search_path = ''
as $$
#variable_conflict use_column
declare
  v_uid       uuid := auth.uid();
  v_d         public.account_deletions;
  v_auth      timestamptz;
  v_sid       text;
  v_counts    record;
  v_active    integer := 0;
  v_pending   integer := 0;
  v_offices   uuid[];
  v_office    uuid;
  v_m         uuid;
  v_pr        public.public_requests;
  v_pr_n      integer := 0;
  v_sessions  integer := 0;
begin
  if v_uid is null or private.my_role() is distinct from 'cliente' then
    raise exception 'not_authorized' using errcode = '42501';
  end if;
  if p_idempotency_key is null then
    raise exception 'invalid_input' using errcode = '22023';
  end if;

  -- Serializa pedidos simultâneos da mesma conta
  perform 1 from public.profiles p where p.id = v_uid for update;

  select * into v_d from public.account_deletions d where d.client_id = v_uid and d.status = 'pendente';
  if found then
    return query select v_d.id, v_d.status, v_d.requested_at, v_d.scheduled_for,
      case when v_d.idempotency_key = p_idempotency_key then 'requested' else 'already_pending' end,
      true, v_d.request_email_status;
    return;
  end if;
  if exists (select 1 from public.account_deletions d
             where d.client_id = v_uid and d.idempotency_key = p_idempotency_key) then
    raise exception 'invalid_input' using errcode = '22023';
  end if;

  if p_confirmation is null or upper(btrim(p_confirmation)) <> 'APAGAR' then
    raise exception 'invalid_confirmation' using errcode = '22023';
  end if;
  if p_consequences_version is distinct from private.account_deletion_text_version() then
    raise exception 'consequences_outdated' using errcode = '22023';
  end if;
  v_auth := private.session_auth_at();
  if v_auth is null or v_auth <= now() - private.account_deletion_reauth_window()
     or v_auth > now() + interval '1 minute' then
    raise exception 'reauth_required' using errcode = '42501';
  end if;

  select * into v_counts from private.account_deletion_counts(v_uid);

  insert into public.account_deletions (client_id, idempotency_key, consequences_version, requested_at,
                                        scheduled_for, session_auth_at, files_count, requests_count)
  values (v_uid, p_idempotency_key, p_consequences_version, now(), now() + private.account_deletion_grace(),
          v_auth, v_counts.files, v_counts.requests)
  returning * into v_d;

  perform private.account_erasure_begin(v_uid, 'start');

  -- Concessões ativas e pendentes: retiradas (os escritórios deixam de ver já)
  select coalesce(array_agg(distinct g.office_id) filter (where g.status = 'ativa'), '{}'),
         count(*) filter (where g.status = 'ativa'),
         count(*) filter (where g.status = 'pendente')
    into v_offices, v_active, v_pending
  from public.consent_grants g
  where g.client_id = v_uid and g.status in ('ativa', 'pendente');
  update public.consent_grants g set status = 'retirada'
  where g.client_id = v_uid and g.status in ('ativa', 'pendente');

  -- Aviso neutro aos escritórios que tinham acesso (D6 A: sem nome, sem motivo)
  foreach v_office in array v_offices loop
    for v_m in select m.user_id from public.office_members m where m.office_id = v_office loop
      perform private.notify(v_m, 'acesso_retirado', 'Um cliente retirou o acesso', null, null, null);
    end loop;
  end loop;

  -- Pedidos públicos abertos: cancelados (as ofertas deixam de ser editáveis)
  for v_pr in select * from public.public_requests r
              where r.client_id = v_uid and r.cancelled_at is null for update loop
    if private.pr_status(v_pr) in ('a_espera', 'com_ofertas', 'para_escolher') then
      update public.public_requests r set cancelled_at = now() where r.id = v_pr.id;
      insert into public.public_request_audit (action, public_request_id, client_id, actor_id)
      values ('cancelled', v_pr.id, v_uid, v_uid);
      v_pr_n := v_pr_n + 1;
    end if;
  end loop;

  -- Sessões noutros aparelhos: terminam (esta continua, para poder desistir)
  v_sid := auth.jwt() ->> 'session_id';
  delete from auth.sessions s
  where s.user_id = v_uid
    and s.id::text is distinct from v_sid;
  get diagnostics v_sessions = row_count;

  perform private.account_erasure_end();

  update public.account_deletions d
     set offices_withdrawn = coalesce(array_length(v_offices, 1), 0),
         grants_pending_withdrawn = v_pending,
         public_requests_cancelled = v_pr_n,
         sessions_ended = v_sessions
   where d.id = v_d.id
  returning * into v_d;

  insert into public.account_deletion_audit (deletion_id, subject_id, action, actor, counts) values
    (v_d.id, v_uid, 'requested', 'cliente',
     jsonb_build_object('files', v_counts.files, 'requests', v_counts.requests,
                        'public_requests', v_counts.public_requests)),
    (v_d.id, v_uid, 'grants_withdrawn', 'cliente',
     jsonb_build_object('active', v_active, 'pending', v_pending,
                        'offices', coalesce(array_length(v_offices, 1), 0))),
    (v_d.id, v_uid, 'public_requests_cancelled', 'cliente', jsonb_build_object('count', v_pr_n)),
    (v_d.id, v_uid, 'sessions_ended', 'cliente', jsonb_build_object('count', v_sessions));

  perform private.account_deletion_ping();

  return query select v_d.id, v_d.status, v_d.requested_at, v_d.scheduled_for, 'requested'::text,
                      false, v_d.request_email_status;
end;
$$;

-- 7.3 Estado da carência (0 linhas = conta normal)
create or replace function public.get_my_account_deletion()
returns table (deletion_id uuid, status text, email text, requested_at timestamptz,
               scheduled_for timestamptz, email_status text, offices_withdrawn integer,
               public_requests_cancelled integer, files integer, requests integer)
language plpgsql stable security definer set search_path = ''
as $$
#variable_conflict use_column
declare
  v_uid uuid := auth.uid();
begin
  if v_uid is null or private.my_role() is distinct from 'cliente' then
    raise exception 'not_authorized' using errcode = '42501';
  end if;
  return query
  select d.id, d.status, p.email, d.requested_at, d.scheduled_for, d.request_email_status,
         d.offices_withdrawn, d.public_requests_cancelled, d.files_count, d.requests_count
  from public.account_deletions d
  join public.profiles p on p.id = d.client_id
  where d.client_id = v_uid and d.status = 'pendente';
end;
$$;

-- 7.4 Cancelar na app
create or replace function public.cancel_account_deletion()
returns table (deletion_id uuid, status text, cancelled_at timestamptz, replayed boolean)
language plpgsql volatile security definer set search_path = ''
as $$
#variable_conflict use_column
declare
  v_uid uuid := auth.uid();
  v_d   public.account_deletions;
begin
  if v_uid is null or private.my_role() is distinct from 'cliente' then
    raise exception 'not_authorized' using errcode = '42501';
  end if;
  select * into v_d from public.account_deletions d
  where d.client_id = v_uid and d.status = 'pendente' for update;
  if not found then
    select * into v_d from public.account_deletions d
    where d.client_id = v_uid and d.status = 'cancelado' and d.cancelled_at > now() - interval '1 hour'
    order by d.cancelled_at desc limit 1;
    if found then
      return query select v_d.id, v_d.status, v_d.cancelled_at, true;
      return;
    end if;
    raise exception 'not_found' using errcode = 'P0002';
  end if;
  update public.account_deletions d
     set status = 'cancelado', cancelled_at = now(), cancelled_via = 'app', cancel_token_hash = null,
         cancel_email_status = 'a_enviar', cancel_email_attempts = 0, erase_claimed_until = null
   where d.id = v_d.id
  returning * into v_d;
  insert into public.account_deletion_audit (deletion_id, subject_id, action, actor)
  values (v_d.id, v_uid, 'cancelled', 'cliente');
  perform private.account_deletion_ping();
  return query select v_d.id, v_d.status, v_d.cancelled_at, false;
end;
$$;

-- -----------------------------------------------------------------------------
-- 8. Funções da função de servidor (só service role)
-- -----------------------------------------------------------------------------

-- 8.1 Trabalho por fazer (sem dados pessoais)
create or replace function public.account_deletion_pending_work(p_limit integer default 20)
returns table (deletion_id uuid, kind text)
language sql stable security definer set search_path = ''
as $$
  select w.id, w.kind from (
    select d.id, 'erase'::text as kind, d.scheduled_for as at
    from public.account_deletions d
    where d.status = 'pendente' and d.scheduled_for <= now()
      and (d.erase_claimed_until is null or d.erase_claimed_until < now())
    union all
    select d.id, 'email_pedido', d.requested_at
    from public.account_deletions d
    where d.status = 'pendente' and d.request_email_status in ('a_enviar', 'a_tentar')
      and d.request_email_attempts < 3
      and (d.request_email_attempts = 0 or d.email_last_attempt_at < now() - interval '4 minutes')
    union all
    select d.id, 'email_cancelado', d.cancelled_at
    from public.account_deletions d
    where d.status = 'cancelado' and d.cancel_email_status in ('a_enviar', 'a_tentar')
      and d.cancel_email_attempts < 3
      and (d.cancel_email_attempts = 0 or d.email_last_attempt_at < now() - interval '4 minutes')
  ) w
  order by w.at
  limit least(greatest(coalesce(p_limit, 20), 1), 100);
$$;

-- 8.2 Reservar um email (gera um token novo de cancelamento só para 'pedido').
--     0 linhas = nada a enviar. O token só existe em memória na função.
create or replace function public.account_deletion_claim_email(p_deletion_id uuid, p_kind text)
returns table (email text, token text, requested_at timestamptz, scheduled_for timestamptz,
               cancelled_at timestamptz, offices_withdrawn integer, attempt integer)
language plpgsql volatile security definer set search_path = ''
as $$
#variable_conflict use_column
declare
  v_d     public.account_deletions;
  v_email text;
  v_token text;
begin
  if p_kind not in ('pedido', 'cancelado') then
    raise exception 'invalid_input' using errcode = '22023';
  end if;
  select * into v_d from public.account_deletions d where d.id = p_deletion_id for update;
  if not found then
    return;
  end if;
  if p_kind = 'pedido' and not (v_d.status = 'pendente'
       and v_d.request_email_status in ('a_enviar', 'a_tentar') and v_d.request_email_attempts < 3) then
    return;
  end if;
  if p_kind = 'cancelado' and not (v_d.status = 'cancelado'
       and v_d.cancel_email_status in ('a_enviar', 'a_tentar') and v_d.cancel_email_attempts < 3) then
    return;
  end if;
  -- outra corrida acabou de tentar este mesmo email (a 1.ª tentativa de cada um sai logo)
  if v_d.email_last_attempt_at > now() - interval '30 seconds'
     and (case p_kind when 'pedido' then v_d.request_email_attempts else v_d.cancel_email_attempts end) > 0 then
    return;
  end if;
  select lower(u.email) into v_email from auth.users u where u.id = v_d.client_id;
  if v_email is null then
    return;
  end if;
  if p_kind = 'pedido' then
    v_token := translate(encode(extensions.gen_random_bytes(32), 'base64'), '+/=', '-_');
    update public.account_deletions d
       set cancel_token_hash = encode(extensions.digest(v_token, 'sha256'), 'hex'),
           request_email_status = 'a_tentar',
           request_email_attempts = d.request_email_attempts + 1,
           email_last_attempt_at = now()
     where d.id = v_d.id
    returning * into v_d;
    return query select v_email, v_token, v_d.requested_at, v_d.scheduled_for, null::timestamptz,
                        v_d.offices_withdrawn, v_d.request_email_attempts::integer;
  else
    update public.account_deletions d
       set cancel_email_status = 'a_tentar',
           cancel_email_attempts = d.cancel_email_attempts + 1,
           email_last_attempt_at = now()
     where d.id = v_d.id
    returning * into v_d;
    return query select v_email, null::text, v_d.requested_at, v_d.scheduled_for, v_d.cancelled_at,
                        v_d.offices_withdrawn, v_d.cancel_email_attempts::integer;
  end if;
end;
$$;

-- 8.3 Resultado de um envio. p_result: 'sent' | 'failed' | 'not_configured'
--     (sem fornecedor: 'falhou' logo, sem repetir).
create or replace function public.account_deletion_record_email(
  p_deletion_id uuid, p_kind text, p_result text)
returns text
language plpgsql volatile security definer set search_path = ''
as $$
declare
  v_d      public.account_deletions;
  v_status text;
begin
  if p_kind not in ('pedido', 'cancelado', 'concluido') or p_result not in ('sent', 'failed', 'not_configured') then
    raise exception 'invalid_input' using errcode = '22023';
  end if;
  select * into v_d from public.account_deletions d where d.id = p_deletion_id for update;
  if not found then
    raise exception 'not_found' using errcode = 'P0002';
  end if;
  if p_kind = 'pedido' then
    v_status := case when p_result = 'sent' then 'enviado'
                     when p_result = 'not_configured' or v_d.request_email_attempts >= 3 then 'falhou'
                     else 'a_tentar' end;
    update public.account_deletions d set request_email_status = v_status where d.id = v_d.id;
  elsif p_kind = 'cancelado' then
    v_status := case when p_result = 'sent' then 'enviado'
                     when p_result = 'not_configured' or v_d.cancel_email_attempts >= 3 then 'falhou'
                     else 'a_tentar' end;
    update public.account_deletions d set cancel_email_status = v_status where d.id = v_d.id;
  else
    v_status := case when p_result = 'sent' then 'enviado' else 'falhou' end;
    update public.account_deletions d set completion_email_status = v_status where d.id = v_d.id;
  end if;
  insert into public.account_deletion_audit (deletion_id, subject_id, action, actor, code)
  values (v_d.id, v_d.client_id, case when p_result = 'sent' then 'email_sent' else 'email_failed' end,
          'tarefa', p_kind || case when p_result = 'not_configured' then '_not_configured' else '' end);
  return v_status;
end;
$$;

-- 8.4 Reservar um apagamento vencido (10 min) e devolver os objetos do Storage a
--     remover pela Storage API. 0 linhas = nada a fazer (não vencido, já
--     reservado, cancelado ou concluído).
create or replace function public.account_deletion_claim_erase(p_deletion_id uuid)
returns table (client_id uuid, bucket_id text, object_names text[])
language plpgsql volatile security definer set search_path = ''
as $$
#variable_conflict use_column
declare
  v_d public.account_deletions;
begin
  select * into v_d from public.account_deletions d where d.id = p_deletion_id for update;
  if not found or v_d.status <> 'pendente' or v_d.scheduled_for > now()
     or (v_d.erase_claimed_until is not null and v_d.erase_claimed_until >= now()) then
    return;
  end if;
  update public.account_deletions d
     set erase_claimed_until = now() + interval '10 minutes', erase_attempts = d.erase_attempts + 1
   where d.id = v_d.id;
  return query
  select v_d.client_id, b.bucket_id, coalesce(b.names, '{}'::text[])
  from (select o.bucket_id, array_agg(o.name order by o.name) as names
        from storage.objects o
        where split_part(o.name, '/', 1) = v_d.client_id::text
        group by o.bucket_id) b
  union all
  select v_d.client_id, null::text, '{}'::text[]
  where not exists (select 1 from storage.objects o where split_part(o.name, '/', 1) = v_d.client_id::text);
end;
$$;

-- 8.5 Registar uma falha fora da base de dados (ex.: Storage) e libertar a reserva
create or replace function public.account_deletion_record_failure(p_deletion_id uuid, p_code text)
returns void
language plpgsql volatile security definer set search_path = ''
as $$
declare
  v_d    public.account_deletions;
  v_code text := case when p_code ~ '^[a-z0-9_]{1,60}$' then p_code else 'unknown' end;
begin
  select * into v_d from public.account_deletions d where d.id = p_deletion_id for update;
  if not found then
    raise exception 'not_found' using errcode = 'P0002';
  end if;
  update public.account_deletions d
     set last_failure_code = v_code, last_failure_at = now(), erase_claimed_until = null
   where d.id = v_d.id;
  insert into public.account_deletion_audit (deletion_id, subject_id, action, actor, code)
  values (v_d.id, v_d.client_id, 'failed', 'tarefa', v_code);
end;
$$;

-- 8.6 Núcleo do apagamento (dentro da transação de erase_account). Levanta
--     exceção (código) se alguma coisa ficar; nada fica a meio.
create or replace function private.account_erase_rows(p_client uuid)
returns jsonb
language plpgsql volatile security definer set search_path = ''
as $$
declare
  v_req     uuid[];
  v_pr      uuid[];
  v_files   uuid[];
  v_batches uuid[];
  v_grants  uuid[];
  v_offers  uuid[];
  v_choices uuid[];
  v_items   uuid[];
  v_fields  uuid[];
  v_email   text;
  v_n       integer;
  v_counts  jsonb := '{}'::jsonb;
  v_reg     record;
  v_set     uuid[];
begin
  if not exists (select 1 from public.profiles p
                 where p.id = p_client and p.role = 'cliente' and p.deleted_at is null) then
    raise exception 'not_a_client' using errcode = '42501';
  end if;
  if exists (select 1 from storage.objects o where split_part(o.name, '/', 1) = p_client::text) then
    raise exception 'storage_not_empty' using errcode = '55000';
  end if;

  perform private.account_erasure_begin(p_client, 'erase');

  select coalesce(array_agg(r.id), '{}') into v_req from public.requests r where r.client_id = p_client;
  select coalesce(array_agg(p.id), '{}') into v_pr from public.public_requests p where p.client_id = p_client;
  select coalesce(array_agg(f.id), '{}') into v_files from public.client_files f where f.client_id = p_client;
  select coalesce(array_agg(b.id), '{}') into v_batches from public.client_request_batches b where b.client_id = p_client;
  select coalesce(array_agg(g.id), '{}') into v_grants from public.consent_grants g where g.client_id = p_client;
  select coalesce(array_agg(o.id), '{}') into v_offers from public.public_request_offers o where o.public_request_id = any (v_pr);
  select coalesce(array_agg(c.id), '{}') into v_choices from public.public_request_choices c
    where c.client_id = p_client or c.public_request_id = any (v_pr) or c.request_id = any (v_req);
  select coalesce(array_agg(i.id), '{}') into v_items from public.request_items i where i.request_id = any (v_req);
  select coalesce(array_agg(x.id), '{}') into v_fields from public.form_fields x where x.request_id = any (v_req);
  select lower(u.email) into v_email from auth.users u where u.id = p_client;

  v_counts := jsonb_build_object('requests', coalesce(array_length(v_req, 1), 0),
                                 'public_requests', coalesce(array_length(v_pr, 1), 0),
                                 'files', coalesce(array_length(v_files, 1), 0),
                                 'offers', coalesce(array_length(v_offers, 1), 0));

  -- Notificações do cliente e as dos escritórios que apontam para os seus pedidos
  -- (o título pode ter o nome do cliente)
  delete from public.notifications n
  where n.recipient_id = p_client
     or (n.object_type = 'request' and n.object_id = any (v_req))
     or (n.object_type = 'public_request' and n.object_id = any (v_pr));
  get diagnostics v_n = row_count;
  v_counts := v_counts || jsonb_build_object('notifications', v_n);

  -- Escolhas (006b): a cadeia previous_choice_id apaga-se das pontas para trás
  loop
    delete from public.public_request_choices c
    where c.id = any (v_choices)
      and not exists (select 1 from public.public_request_choices x where x.previous_choice_id = c.id);
    exit when not found;
  end loop;

  delete from public.request_refusals x where x.request_id = any (v_req);
  delete from public.office_client_blocks x where x.client_id = p_client;
  delete from public.public_request_views x where x.public_request_id = any (v_pr);
  delete from public.public_request_offers x where x.public_request_id = any (v_pr);
  delete from public.public_requests x where x.client_id = p_client;

  -- Pedidos e tudo o que lhes pertence (D3 A: também os já enviados)
  delete from public.form_field_candidates x where x.request_id = any (v_req);
  delete from public.form_fields x where x.request_id = any (v_req);
  delete from public.form_coverages x where x.request_id = any (v_req);
  delete from public.file_readings x where x.request_id = any (v_req);
  delete from public.form_exports x where x.request_id = any (v_req);
  delete from public.upload_check_counts x where x.request_id = any (v_req);
  delete from public.request_item_review_events x where x.request_id = any (v_req);
  delete from public.request_item_reviews x where x.request_id = any (v_req);
  delete from public.request_item_answer_drafts x where x.request_id = any (v_req);
  delete from public.request_item_answers x where x.request_id = any (v_req);
  delete from public.request_files x where x.request_id = any (v_req);
  delete from public.request_submissions x where x.request_id = any (v_req);
  delete from public.request_recipients x where x.request_id = any (v_req);
  delete from public.proposals x where x.request_id = any (v_req);
  delete from public.client_request_batch_items x where x.request_id = any (v_req) or x.batch_id = any (v_batches);
  delete from public.request_items x where x.request_id = any (v_req);
  delete from public.requests x where x.client_id = p_client;
  delete from public.client_request_batches x where x.client_id = p_client;

  delete from public.client_files x where x.client_id = p_client;
  delete from public.client_office_notes x where x.client_id = p_client;
  delete from public.consent_grants x where x.client_id = p_client;

  -- Perfil: fica com o mesmo id (FKs dos registos conservados), sem dados pessoais
  update public.profiles p
     set full_name = 'Conta apagada',
         email = 'apagada-' || replace(gen_random_uuid()::text, '-', '') || '@conta-apagada.invalid',
         phone = null,
         deleted_at = now()
   where p.id = p_client;

  -- Contador de envios (hash do email, 001b) e registo de entradas do Auth
  if v_email is not null then
    delete from public.send_throttle t
    where t.recipient_hash = encode(extensions.digest(v_email, 'sha256'), 'hex');
  end if;
  if to_regclass('auth.audit_log_entries') is not null
     and has_table_privilege('auth.audit_log_entries', 'delete') then
    execute 'delete from auth.audit_log_entries a
             where a.payload ->> ''actor_id'' = $1 or a.payload -> ''traits'' ->> ''user_id'' = $1'
      using p_client::text;
  end if;

  -- Utilizador de Auth (sessões, identidades, tokens e o registo pendente vão em cascata)
  delete from auth.users u where u.id = p_client;

  -- Verificação: 0 linhas fora das conservadas
  for v_reg in select * from private.account_erasure_registry() g
           where g.treatment in ('apagado', 'fora') and g.key is not null loop
    v_set := case v_reg.key
               when 'client' then array[p_client]
               when 'request' then v_req
               when 'public_request' then v_pr
               when 'file' then v_files
               when 'batch' then v_batches
               when 'grant' then v_grants
               when 'offer' then v_offers
               when 'choice' then v_choices
               when 'item' then v_items
               when 'field' then v_fields
               when 'object' then v_req || v_pr
             end;
    if v_set is null then
      raise exception 'verification_unknown_key' using errcode = '55000';
    end if;
    if coalesce(array_length(v_set, 1), 0) = 0 then
      continue;
    end if;
    execute format('select count(*) from %s t where t.%I = any ($1)',
                   v_reg.table_name, v_reg.column_name)
      into v_n using v_set;
    if v_n > 0 then
      raise exception 'verification_failed' using errcode = '55000';
    end if;
  end loop;
  if exists (select 1 from auth.users u where u.id = p_client)
     or exists (select 1 from auth.sessions s where s.user_id = p_client)
     or exists (select 1 from storage.objects o where split_part(o.name, '/', 1) = p_client::text)
     or exists (select 1 from public.profiles p
                where p.id = p_client and (p.full_name <> 'Conta apagada' or p.phone is not null
                                           or p.email not like 'apagada-%@conta-apagada.invalid')) then
    raise exception 'verification_failed' using errcode = '55000';
  end if;

  perform private.account_erasure_end();
  return v_counts;
end;
$$;

-- 8.7 Apagamento final (service role, depois de o Storage estar vazio).
--     Devolve o email UMA vez, só para o último email; não fica guardado.
create or replace function public.erase_account(p_deletion_id uuid)
returns table (outcome text, email text, requested_at timestamptz, completed_at timestamptz, code text)
language plpgsql volatile security definer set search_path = ''
as $$
#variable_conflict use_column
declare
  v_d      public.account_deletions;
  v_email  text;
  v_counts jsonb;
  v_state  text;
  v_msg    text;
  v_code   text;
begin
  select * into v_d from public.account_deletions d where d.id = p_deletion_id for update;
  if not found then
    return query select 'not_found'::text, null::text, null::timestamptz, null::timestamptz, null::text;
    return;
  end if;
  if v_d.status = 'concluido' then
    return query select 'already_completed'::text, null::text, v_d.requested_at, v_d.completed_at, null::text;
    return;
  end if;
  if v_d.status = 'cancelado' then
    return query select 'cancelled'::text, null::text, v_d.requested_at, null::timestamptz, null::text;
    return;
  end if;
  if v_d.scheduled_for > now() then
    return query select 'not_due'::text, null::text, v_d.requested_at, null::timestamptz, null::text;
    return;
  end if;

  select lower(u.email) into v_email from auth.users u where u.id = v_d.client_id;
  begin
    v_counts := private.account_erase_rows(v_d.client_id);
    update public.account_deletions d
       set status = 'concluido', completed_at = now(), cancel_token_hash = null,
           erase_claimed_until = null, last_failure_code = null
     where d.id = v_d.id
    returning * into v_d;
    insert into public.account_deletion_audit (deletion_id, subject_id, action, actor, counts)
    values (v_d.id, v_d.client_id, 'completed', 'tarefa', v_counts);
    return query select 'completed'::text, v_email, v_d.requested_at, v_d.completed_at, null::text;
  exception when others then
    get stacked diagnostics v_state = returned_sqlstate, v_msg = message_text;
    v_code := case when v_msg ~ '^[a-z_]{3,60}$' then v_msg else 'sqlstate_' || lower(v_state) end;
    update public.account_deletions d
       set last_failure_code = v_code, last_failure_at = now(), erase_claimed_until = null
     where d.id = v_d.id;
    insert into public.account_deletion_audit (deletion_id, subject_id, action, actor, code)
    values (v_d.id, v_d.client_id, 'failed', 'tarefa', v_code);
    return query select 'failed'::text, null::text, v_d.requested_at, null::timestamptz, v_code;
  end;
end;
$$;

-- 8.8 Cancelar pelo link do email (token de uso único). Termina TODAS as sessões.
create or replace function public.cancel_account_deletion_by_token(p_token text)
returns table (outcome text, deletion_id uuid, email text, cancelled_at timestamptz)
language plpgsql volatile security definer set search_path = ''
as $$
#variable_conflict use_column
declare
  v_d     public.account_deletions;
  v_n     integer;
  v_email text;
begin
  if p_token is null or p_token !~ '^[A-Za-z0-9_-]{43}$' then
    return query select 'invalid'::text, null::uuid, null::text, null::timestamptz;
    return;
  end if;
  select * into v_d from public.account_deletions d
  where d.cancel_token_hash = encode(extensions.digest(p_token, 'sha256'), 'hex')
    and d.status = 'pendente' and d.scheduled_for > now()
  for update;
  if not found then
    return query select 'invalid'::text, null::uuid, null::text, null::timestamptz;
    return;
  end if;
  update public.account_deletions d
     set status = 'cancelado', cancelled_at = now(), cancelled_via = 'link', cancel_token_hash = null,
         cancel_email_status = 'a_enviar', cancel_email_attempts = 0, erase_claimed_until = null
   where d.id = v_d.id
  returning * into v_d;
  delete from auth.sessions s where s.user_id = v_d.client_id;
  get diagnostics v_n = row_count;
  insert into public.account_deletion_audit (deletion_id, subject_id, action, actor, counts)
  values (v_d.id, v_d.client_id, 'cancelled', 'link', jsonb_build_object('sessions_ended', v_n));
  select lower(u.email) into v_email from auth.users u where u.id = v_d.client_id;
  return query select 'cancelled'::text, v_d.id, v_email, v_d.cancelled_at;
end;
$$;

-- -----------------------------------------------------------------------------
-- 9. Admin: só contagens agregadas, nunca identificadores
-- -----------------------------------------------------------------------------
create or replace function public.admin_account_deletion_counts()
returns table (pending integer, cancelled integer, completed integer, failed_30d integer, overdue integer)
language plpgsql stable security definer set search_path = ''
as $$
begin
  if auth.uid() is null or private.my_role() is distinct from 'admin' then
    raise exception 'not_authorized' using errcode = '42501';
  end if;
  return query
  select (count(*) filter (where d.status = 'pendente'))::integer,
         (count(*) filter (where d.status = 'cancelado'))::integer,
         (count(*) filter (where d.status = 'concluido'))::integer,
         (select count(distinct a.deletion_id) from public.account_deletion_audit a
           where a.action = 'failed' and a.created_at > now() - interval '30 days')::integer,
         (count(*) filter (where d.status = 'pendente' and d.scheduled_for < now() - interval '1 hour'))::integer
  from public.account_deletions d;
end;
$$;

-- -----------------------------------------------------------------------------
-- 10. Tarefa agendada: de 5 em 5 minutos; só chama a função se houver trabalho
-- -----------------------------------------------------------------------------
create or replace function private.account_deletion_tick()
returns boolean
language plpgsql volatile security definer set search_path = ''
as $$
begin
  if exists (select 1 from public.account_deletion_pending_work(1)) then
    return private.account_deletion_ping();
  end if;
  return false;
end;
$$;

select cron.schedule('account-deletion-tick', '*/5 * * * *', 'select private.account_deletion_tick()');

-- -----------------------------------------------------------------------------
-- 11. Privilégios (sem EXECUTE para anon em nada desta feature)
-- -----------------------------------------------------------------------------
revoke all on function private.account_deletion_grace() from public, anon;
revoke all on function private.account_deletion_reauth_window() from public, anon;
revoke all on function private.account_deletion_text_version() from public, anon;
revoke all on function private.account_erasure_begin(uuid, text) from public, anon, authenticated, service_role;
revoke all on function private.account_erasure_end() from public, anon, authenticated, service_role;
revoke all on function private.session_auth_at() from public, anon, authenticated, service_role;
revoke all on function private.account_deletion_counts(uuid) from public, anon, authenticated, service_role;
revoke all on function private.account_deletion_ping() from public, anon, authenticated, service_role;
revoke all on function private.account_deletion_tick() from public, anon, authenticated, service_role;
revoke all on function private.account_erase_rows(uuid) from public, anon, authenticated, service_role;
revoke all on function private.account_erasure_registry() from public, anon, authenticated, service_role;
revoke all on function private.account_erasure_uncovered() from public, anon, authenticated, service_role;
revoke all on function private.trg_profiles_integrity() from public, anon, authenticated, service_role;
revoke all on function private.trg_auth_users_after_delete() from public, anon, authenticated, service_role;
revoke all on function private.trg_consent_grants_account_deletion() from public, anon, authenticated, service_role;
revoke all on function private.trg_account_deletions_guard() from public, anon, authenticated, service_role;
-- Chamadas por triggers e políticas que correm como quem escreve ou lê
revoke all on function private.account_erasure_client(text) from public, anon;
grant execute on function private.account_erasure_client(text) to authenticated, service_role;
revoke all on function private.account_deletion_blocked() from public, anon;
grant execute on function private.account_deletion_blocked() to authenticated, service_role;

revoke all on function public.get_account_deletion_preview() from public, anon;
revoke all on function public.request_account_deletion(uuid, text, text) from public, anon;
revoke all on function public.get_my_account_deletion() from public, anon;
revoke all on function public.cancel_account_deletion() from public, anon;
revoke all on function public.admin_account_deletion_counts() from public, anon;
grant execute on function public.get_account_deletion_preview() to authenticated;
grant execute on function public.request_account_deletion(uuid, text, text) to authenticated;
grant execute on function public.get_my_account_deletion() to authenticated;
grant execute on function public.cancel_account_deletion() to authenticated;
grant execute on function public.admin_account_deletion_counts() to authenticated;

revoke all on function public.account_deletion_pending_work(integer) from public, anon, authenticated;
revoke all on function public.account_deletion_claim_email(uuid, text) from public, anon, authenticated;
revoke all on function public.account_deletion_record_email(uuid, text, text) from public, anon, authenticated;
revoke all on function public.account_deletion_claim_erase(uuid) from public, anon, authenticated;
revoke all on function public.account_deletion_record_failure(uuid, text) from public, anon, authenticated;
revoke all on function public.erase_account(uuid) from public, anon, authenticated;
revoke all on function public.cancel_account_deletion_by_token(text) from public, anon, authenticated;
grant execute on function public.account_deletion_pending_work(integer) to service_role;
grant execute on function public.account_deletion_claim_email(uuid, text) to service_role;
grant execute on function public.account_deletion_record_email(uuid, text, text) to service_role;
grant execute on function public.account_deletion_claim_erase(uuid) to service_role;
grant execute on function public.account_deletion_record_failure(uuid, text) to service_role;
grant execute on function public.erase_account(uuid) to service_role;
grant execute on function public.cancel_account_deletion_by_token(text) to service_role;

commit;

-- =============================================================================
-- VERIFICAÇÃO AO VIVO (lead, depois de aplicar; só leitura)
-- =============================================================================
-- 1. Extensões e tarefa agendada
--   select extname, extversion from pg_extension where extname in ('pg_cron', 'pg_net');      -- 2 linhas
--   select jobname, schedule, command, active from cron.job where jobname = 'account-deletion-tick';
--     -- '*/5 * * * *', 'select private.account_deletion_tick()', true
-- 2. Tabelas, RLS e políticas
--   select relname, relrowsecurity from pg_class
--   where oid in ('public.account_deletions'::regclass, 'public.account_deletion_audit'::regclass,
--                 'private.account_erasure_context'::regclass);                                -- 3 x true
--   select policyname, cmd, roles, qual from pg_policies
--   where (schemaname, tablename) in (('public','account_deletions'), ('public','account_deletion_audit'),
--                                     ('storage','objects')) order by 1;
--     -- account_deletions_select_own (SELECT), account_deletion_block (ALL, RESTRICTIVE) + as 3 da 003
--   select grantee, privilege_type from information_schema.role_table_grants
--   where table_name in ('account_deletions', 'account_deletion_audit') and grantee in ('anon', 'authenticated');
--     -- 0 linhas (o SELECT do cliente é por coluna)
-- 3. Funções, SECURITY DEFINER, search_path e EXECUTE
--   select p.proname, pg_get_function_identity_arguments(p.oid) args, p.prosecdef, p.proconfig,
--          has_function_privilege('anon', p.oid, 'execute') anon,
--          has_function_privilege('authenticated', p.oid, 'execute') auth,
--          has_function_privilege('service_role', p.oid, 'execute') svc
--   from pg_proc p join pg_namespace n on n.oid = p.pronamespace
--   where n.nspname in ('public', 'private', 'guard')
--     and (p.proname like '%account_delet%' or p.proname like '%account_eras%' or p.proname in
--          ('erase_account', 'pre_request', 'session_auth_at', 'cancel_account_deletion_by_token'))
--   order by 1;
--     -- anon = false em todas, exceto guard.pre_request; prosecdef true e search_path="" nas SD
-- 4. Pré-pedido da API e FK do perfil
--   select rolconfig from pg_roles where rolname = 'authenticator';   -- inclui pgrst.db_pre_request=guard.pre_request
--   select conname from pg_constraint where conname = 'profiles_id_fkey';   -- 0 linhas
--   select tgname from pg_trigger where tgrelid = 'auth.users'::regclass and not tgisinternal;
--     -- auth_users_complete_registration e auth_users_delete_profile
-- 5. Cobertura: 0 colunas sem tratamento
--   select * from private.account_erasure_uncovered();                  -- 0 linhas
-- 6. Vault configurado (depois do passo 2 do resumo)
--   select name from vault.secrets where name like 'account_deletion_%' order by 1;   -- 3 linhas
--   select private.account_deletion_ping();   -- true; e em net._http_response um 200 da função
-- 7. Matriz: supabase/tests/007a_isolation_matrix.sql (termina em erro "QA 007a: N PASS, 0 FAIL")
--
-- 8. Depois de o primeiro cliente pedir (só contagens, sem dados):
--   select status, request_email_status, last_failure_code, count(*)
--   from public.account_deletions group by 1, 2, 3;
--   select action, code, count(*) from public.account_deletion_audit group by 1, 2 order by 1;
-- =============================================================================
