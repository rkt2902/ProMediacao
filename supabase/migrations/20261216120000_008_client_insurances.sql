-- =============================================================================
-- Migração 20261216120000_008_client_insurances
-- Objetivo : feature 008 "Os meus seguros" (servidor). O cliente regista os
--            seguros que já tem (tipo, seguradora, data de renovação, prémio
--            e nota opcionais), lista-os, edita-os e apaga-os; avisos no sino
--            60 e 30 dias antes da renovação por uma tarefa diária (pg_cron);
--            lista de seguradoras de referência como dado; limite de 30
--            seguros por cliente; apagamento da conta (007a) passa a apagar e
--            contar os seguros.
-- Data     : 2026-12-16
-- Estado   : NÃO APLICADA (o lead aplica pela API de gestão depois de mostrar
--            o resumo ao Henrique no gate 3; atualizar esta linha depois).
--            Aplicar DEPOIS de todas as migrações até 20261215120000_006d.
-- Spec     : docs/features/008-meus-seguros/02-spec.md (stories 1 a 6,
--            "Estados", "Dados e permissões"); 04-plan.md ("Decisões técnicas
--            do lead", tarefa S1); decisions.md (gate 1 da 008, D1 a D6).
-- Contrato : docs/features/008-meus-seguros/04-contract.md
-- Testes   : supabase/tests/008_isolation_matrix.sql (DO único; termina em
--            erro propositado = ROLLBACK). Regressão: 007a, 007a extra, 006d.
--
-- =============================================================================
-- RESUMO PARA O HENRIQUE
-- =============================================================================
--  O que muda ao aplicar (NADA é apagado nem alterado nos dados existentes):
--   * Tabela nova "client_insurances": os seguros que cada cliente declara
--     (tipo, seguradora, data de renovação, prémio anual e nota opcionais).
--     Só o próprio cliente lê e escreve, e só pelas funções da app.
--     Mediadores e admin: ZERO acesso (nem leitura, nem contagens).
--   * Lista de seguradoras de referência (A REVER PELO HENRIQUE; é dado, muda
--     sem nova versão da app): as 20 da leitura de documentos (004a),
--     incluindo as de vida e saúde (Real Vida, MetLife, BNP Paribas Cardif,
--     Médis), + "Outra" com o nome escrito pelo cliente (até 60 caracteres).
--   * Regras no servidor (não só na app): tipo da lista dos 13 tipos ativos;
--     data de renovação entre hoje menos 1 ano e hoje mais 2 anos; prémio
--     maior que 0 e até 99 999,99 €; nota até 200 caracteres sem < nem >;
--     no máximo 30 seguros por cliente; toque duplo em "Guardar" grava 1 vez.
--   * Tarefa agendada nova "client-insurances-tick", 1 vez por dia às 08:07
--     UTC (08:07 em Lisboa no inverno, 09:07 no verão). Manda no sino
--     "Renovação a {data}: {tipo}" (ex. "Renovação a 9 jan 2027: Automóvel")
--     60 dias antes e de novo 30 dias antes, uma só vez cada por data de
--     renovação. Se o cliente mudar a data, os
--     avisos voltam a poder sair. Contas em apagamento não recebem avisos.
--     Os avisos não têm prémio nem seguradora.
--   * Apagar a conta (007a): no fim dos 7 dias os seguros e os seus avisos
--     são apagados de vez e entram na verificação "0 linhas"; durante os 7
--     dias ficam escondidos e sem avisos; cancelar devolve-os intactos; a
--     página de consequências passa a contar "N seguros registados".
--   * Apagar um seguro apaga-o de vez, com os avisos dele ainda por ler.
--   O QUE ESTA MIGRAÇÃO VAI APAGAR, E QUANDO: só o que o cliente apaga (o
--   seguro e os avisos por ler dele) e, no apagamento da conta (007a), os
--   seguros e avisos desse cliente. Ao aplicar: nada.
--
-- =============================================================================
-- CONTRATO (resumo; completo em docs/features/008-meus-seguros/04-contract.md)
-- =============================================================================
--   Cliente: get_client_insurance_options(), list_my_client_insurances(),
--            get_my_client_insurance(p_id), create_client_insurance(...),
--            update_client_insurance(...), delete_client_insurance(p_id),
--            find_my_client_insurances(p_type_code, p_insurer, p_insurer_other).
--   Muda:    get_account_deletion_preview() ganha a coluna `insurances` no fim.
--   Sino:    kinds renovacao_60 e renovacao_30, object_type 'client_insurance'.
--   Erros:   not_authorized 42501, account_deletion_pending 42501,
--            not_found P0002, invalid_input 22023 (details = campo),
--            idempotency_key_reused 22023, insurance_limit 54000 (details '30').
--
-- =============================================================================
-- NOTAS DE DESENHO (decisões técnicas do supabase-dev)
-- =============================================================================
--  * Estado lido ao vivo a 16/12 (só leitura, MCP; Postgres 17.12): nenhuma
--    tabela client_insurances; 13 tipos ativos em insurance_types; lista
--    offer_insurer da 006b com 17 valores; pg_cron com 3 tarefas
--    (account-deletion-tick, public-requests-tick, public-requests-retention);
--    os corpos de account_deletion_counts, get_account_deletion_preview,
--    account_erase_rows e account_erasure_registry ao vivo são iguais (md5)
--    aos do repositório (007a e, para o registo, 006c1). Nenhuma migração
--    posterior redefine estas funções.
--  * Validada a 16/12 num Postgres 16 local descartável (stubs de auth,
--    storage, Vault, pg_cron e pg_net) com todas as migrações por ordem:
--    aplicada duas vezes seguidas (idempotente); matriz 008 28 PASS, 0 FAIL;
--    regressão sem diferenças face à base sem a 008: 001 66/0 (1 RISCO),
--    002 35/0, 005a 38/0, 006a 42/0, 006b 43/0, 006b5 12/0, 006c1 30/0,
--    006d 9/0, 007a 35/0 (007a extra não corre no harness local, com ou sem
--    a 008: o stub de pg_net não tem a coluna body em bytea). V1 a V8 dão o
--    esperado.
--  * Acesso: a tabela nova tem RLS ativo SEM políticas e SEM privilégios para
--    anon, authenticated e service_role (molde da 006b/006c1): SELECT direto
--    é recusado a todos. Tudo passa pelas RPCs SECURITY DEFINER com
--    search_path vazio e identidade por auth.uid(). Nenhuma RPC recebe o id
--    do cliente. Mediador e admin: as leituras devolvem 0 linhas e as ações
--    not_authorized. Seguro de outro cliente ou inexistente: not_found
--    (igual nos dois casos, 3.4).
--  * Carência (007a): o pré-pedido da API (guard.pre_request) já recusa tudo
--    com account_deletion_pending. Defesa em profundidade: as RPCs desta
--    migração recusam também com o mesmo código, e a tarefa ignora estas
--    contas (4.6). Nada é alterado nos seguros durante a carência, por isso
--    cancelar devolve-os intactos.
--  * Datas: dias de Lisboa (private.pr_today da 006b). A regra -1/+2 anos
--    vale ao criar e sempre que a data muda; editar outro campo de um seguro
--    com a data antiga (mais de 1 ano passada) continua a gravar. CHECK de
--    sanidade na coluna (2000 a 2100), não com a data de hoje (um CHECK com
--    current_date falharia em restauros de cópias).
--  * Avisos: marcas na própria linha (notice_60_for, notice_30_for = a data
--    de renovação a que cada aviso se referiu). A tarefa olha para os
--    seguros com renovação entre hoje e hoje + 60 dias: com 0 a 30 dias
--    manda o de 30 (se ainda não saiu para esta data); com 31 a 60 manda o
--    de 60 (idem). Assim: exatamente aos 60/30 dias em uso normal; um seguro
--    registado já perto da renovação recebe só o aviso aplicável (4.3), no
--    máximo 1 por corrida; uma corrida falhada é recuperada no dia seguinte;
--    nunca para datas passadas. Texto igual nos dois kinds (gate 2, DD1 A do
--    design): título "Renovação a {data curta}: {tipo}", corpo fixo, sem
--    contagem de dias (não fica errado se for lido dias depois). A marca é
--    gravada com UPDATE
--    condicional (a data ainda é a lida) na mesma transação do aviso.
--  * Datas iguais: mudar a data e voltar à anterior não repete um aviso já
--    enviado para essa data (as marcas referem-se à data, não à edição).
--  * Tarefa: advisory lock (corridas sobrepostas são saltadas), um bloco por
--    seguro (uma falha desfaz só esse seguro e fica em
--    private.client_insurance_task_log, sem dados pessoais), limpeza do
--    registo com mais de 90 dias. Parâmetro p_today só para os testes (a
--    função é fechada a todos os papéis da app; o pg_cron chama sem ele).
--  * Toque duplo (1.4): p_idempotency_key, única por cliente; a mesma chave
--    com o mesmo conteúdo devolve o mesmo seguro (replayed = true); com
--    conteúdo diferente, idempotency_key_reused. O limite de 30 conta-se com
--    advisory lock por cliente (dois pedidos em paralelo não passam de 30).
--  * Lista de seguradoras na tabela de listas da 006a (public_request_options,
--    list_code 'client_insurer'), códigos iguais aos da 004a e da 006b (o
--    atalho 6.1 usa o código da oferta escolhida tal como está).
--  * 007a: account_deletion_counts e get_account_deletion_preview mudam o
--    tipo devolvido (coluna nova no fim), por isso são apagadas e criadas de
--    novo na mesma transação, com as mesmas permissões. account_erase_rows e
--    account_erasure_registry: create or replace a partir das últimas
--    definições (007a e 006c1), só com as linhas "008" acrescentadas.
--  * Idempotente e numa só transação (if not exists, on conflict, drop if
--    exists, cron.schedule por nome).
-- =============================================================================

begin;

-- -----------------------------------------------------------------------------
-- 1. Limites e lista de seguradoras
-- -----------------------------------------------------------------------------
create or replace function private.cin_limits()
returns table (max_insurances integer, insurer_other_max integer, note_max integer,
               premium_max numeric, notice_first_days integer, notice_last_days integer,
               past_years integer, future_years integer)
language sql immutable set search_path = ''
as $$
  select 30, 60, 200, 99999.99::numeric, 60, 30, 1, 2;
$$;

-- Seguradoras (A REVER PELO HENRIQUE): as 20 da 004a
-- (lib/features/extraction/rules/insurers.dart), incluindo vida/saúde, + Outra.
-- Rótulos iguais aos da lista offer_insurer da 006b. ON CONFLICT DO NOTHING:
-- não desfaz edições feitas depois nos dados.
insert into public.public_request_options (list_code, value, label, position) values
  ('client_insurer', 'ageas',          'Ageas',               10),
  ('client_insurer', 'allianz',        'Allianz',             20),
  ('client_insurer', 'axa',            'AXA',                 30),
  ('client_insurer', 'berkley',        'Berkley',             40),
  ('client_insurer', 'cardif',         'BNP Paribas Cardif',  50),
  ('client_insurer', 'fidelidade',     'Fidelidade',          60),
  ('client_insurer', 'generali',       'Generali',            70),
  ('client_insurer', 'liberty',        'Liberty Seguros',     80),
  ('client_insurer', 'logo',           'Logo',                90),
  ('client_insurer', 'lusitania',      'Lusitânia',          100),
  ('client_insurer', 'mapfre',         'Mapfre',             110),
  ('client_insurer', 'medis',          'Médis',              120),
  ('client_insurer', 'metlife',        'MetLife',            130),
  ('client_insurer', 'mutuamad',       'Mutuamad',           140),
  ('client_insurer', 'ok_teleseguros', 'OK! Teleseguros',    150),
  ('client_insurer', 'real_vida',      'Real Vida',          160),
  ('client_insurer', 'tranquilidade',  'Tranquilidade',      170),
  ('client_insurer', 'una',            'UNA Seguros',        180),
  ('client_insurer', 'victoria',       'Victoria',           190),
  ('client_insurer', 'zurich',         'Zurich',             200),
  ('client_insurer', 'outra',          'Outra',              999)
on conflict (list_code, value) do nothing;

-- -----------------------------------------------------------------------------
-- 2. Tabelas
-- -----------------------------------------------------------------------------
create table if not exists public.client_insurances (
  id                  uuid primary key default gen_random_uuid(),
  client_id           uuid not null references public.profiles (id) on delete cascade,
  type_code           text not null references public.insurance_types (code) on delete restrict,
  insurer             text not null check (insurer ~ '^[a-z0-9][a-z0-9_]{0,59}$'),
  insurer_other       text check (insurer_other is null
                                  or (char_length(insurer_other) between 1 and 60
                                      and insurer_other = btrim(insurer_other) and insurer_other !~ '[<>]')),
  renewal_date        date not null check (renewal_date between date '2000-01-01' and date '2100-12-31'),
  annual_premium      numeric(7, 2) check (annual_premium is null or (annual_premium > 0 and annual_premium <= 99999.99)),
  note                text check (note is null
                                  or (char_length(note) between 1 and 200 and note = btrim(note) and note !~ '[<>]')),
  idempotency_key     uuid not null,
  create_fingerprint  text not null check (create_fingerprint ~ '^[0-9a-f]{32}$'),
  notice_60_for       date,   -- data de renovação a que se referiu o aviso de 60 dias
  notice_30_for       date,   -- idem, aviso de 30 dias
  created_at          timestamptz not null default now(),
  updated_at          timestamptz not null default now(),
  constraint client_insurances_idempotency_key unique (client_id, idempotency_key),
  check ((insurer = 'outra') = (insurer_other is not null)),
  check (updated_at >= created_at)
);
create index if not exists client_insurances_client_idx on public.client_insurances (client_id, renewal_date);
create index if not exists client_insurances_renewal_idx on public.client_insurances (renewal_date);
create index if not exists client_insurances_type_idx on public.client_insurances (type_code);
comment on table public.client_insurances is
  '008: seguros declarados pelo cliente (dados indicados por ele, não confirmados). Só o próprio, só por RPC. Mediador e admin sem acesso.';

-- Registo das corridas da tarefa (sem dados pessoais: passo, SQLSTATE, contagens)
create table if not exists private.client_insurance_task_log (
  id      bigint generated always as identity primary key,
  ran_at  timestamptz not null default now(),
  step    text not null check (step in ('run', 'notice')),
  ok      boolean not null,
  code    text check (code is null or code ~ '^[0-9A-Z]{5}$'),
  counts  jsonb check (counts is null or jsonb_typeof(counts) = 'object')
);
create index if not exists client_insurance_task_log_ran_idx on private.client_insurance_task_log (ran_at);

-- RLS e privilégios: nenhuma das duas é lida ou escrita pela app (o ACL por
-- defeito do Supabase dá ALL a anon/authenticated/service_role: tudo revogado)
alter table public.client_insurances enable row level security;
alter table private.client_insurance_task_log enable row level security;
revoke all on table public.client_insurances from public, anon, authenticated, service_role;
revoke all on table private.client_insurance_task_log from public, anon, authenticated, service_role;
do $$
declare
  v_seq text := pg_get_serial_sequence('private.client_insurance_task_log', 'id');
begin
  if v_seq is not null then
    execute format('revoke all on sequence %s from public, anon, authenticated, service_role', v_seq);
  end if;
end;
$$;
-- Sem políticas de propósito: 0 linhas / recusado para todos os papéis da app.

-- -----------------------------------------------------------------------------
-- 3. Auxiliares privadas
-- -----------------------------------------------------------------------------

-- Cliente que chama (ações). Em carência: account_deletion_pending (igual ao pré-pedido).
create or replace function private.cin_client()
returns uuid
language plpgsql stable security definer set search_path = ''
as $$
declare
  v_uid uuid := auth.uid();
begin
  if v_uid is null or private.my_role() is distinct from 'cliente' then
    raise exception 'not_authorized' using errcode = '42501';
  end if;
  if exists (select 1 from public.account_deletions d where d.client_id = v_uid and d.status = 'pendente') then
    raise exception 'account_deletion_pending' using errcode = '42501';
  end if;
  return v_uid;
end;
$$;

-- Cliente que chama (leituras): null = não é cliente (0 linhas, sem erro)
create or replace function private.cin_reader()
returns uuid
language plpgsql stable security definer set search_path = ''
as $$
begin
  if auth.uid() is null or private.my_role() is distinct from 'cliente' then
    return null;
  end if;
  return private.cin_client();
end;
$$;

-- Data curta do DESIGN.md ("9 jan 2027": dia sem zero, mês abreviado), para
-- o título do aviso
create or replace function private.cin_date_short(p_day date)
returns text
language sql immutable set search_path = ''
as $$
  select extract(day from p_day)::integer || ' '
         || (array['jan','fev','mar','abr','mai','jun','jul','ago','set','out','nov','dez'])[extract(month from p_day)::integer]
         || ' ' || extract(year from p_day)::integer;
$$;

-- Validação e normalização (1.1, 1.2). p_cur_*: valores atuais na edição (null
-- ao criar): um tipo, seguradora ou data que não mudam não são revalidados.
create or replace function private.cin_check(p_type_code text, p_insurer text, p_insurer_other text,
                                             p_renewal_date date, p_annual_premium numeric, p_note text,
                                             p_cur_type text, p_cur_insurer text, p_cur_date date)
returns table (type_code text, insurer text, insurer_other text, renewal_date date,
               annual_premium numeric, note text, fingerprint text)
language plpgsql stable security definer set search_path = ''
as $$
declare
  l        record;
  v_today  date := private.pr_today();
  v_other  text;
  v_note   text;
begin
  select * into l from private.cin_limits();
  if p_type_code is null or not exists (
       select 1 from public.insurance_types t
       where t.code = p_type_code and (t.active or p_type_code = p_cur_type)) then
    raise exception 'invalid_input' using errcode = '22023', detail = 'type';
  end if;
  if p_insurer is null or not exists (
       select 1 from public.public_request_options o
       where o.list_code = 'client_insurer' and o.value = p_insurer and (o.active or p_insurer = p_cur_insurer)) then
    raise exception 'invalid_input' using errcode = '22023', detail = 'insurer';
  end if;
  if p_insurer = 'outra' then
    v_other := nullif(btrim(regexp_replace(coalesce(p_insurer_other, ''), '\s+', ' ', 'g')), '');
    if v_other is null or char_length(v_other) > l.insurer_other_max or v_other ~ '[<>]' then
      raise exception 'invalid_input' using errcode = '22023', detail = 'insurer_other';
    end if;
  end if;
  if p_renewal_date is null
     or (p_renewal_date is distinct from p_cur_date
         and (p_renewal_date < (v_today - make_interval(years => l.past_years))::date
              or p_renewal_date > (v_today + make_interval(years => l.future_years))::date)) then
    raise exception 'invalid_input' using errcode = '22023', detail = 'renewal_date';
  end if;
  if p_annual_premium is not null
     and (p_annual_premium <= 0 or p_annual_premium > l.premium_max
          or p_annual_premium <> round(p_annual_premium, 2)) then
    raise exception 'invalid_input' using errcode = '22023', detail = 'annual_premium';
  end if;
  v_note := nullif(btrim(coalesce(p_note, '')), '');
  if v_note is not null and (char_length(v_note) > l.note_max or v_note ~ '[<>]') then
    raise exception 'invalid_input' using errcode = '22023', detail = 'note';
  end if;
  type_code := p_type_code;
  insurer := p_insurer;
  insurer_other := v_other;
  renewal_date := p_renewal_date;
  annual_premium := round(p_annual_premium, 2);
  note := v_note;
  fingerprint := md5(concat_ws('|', p_type_code, p_insurer, coalesce(v_other, ''), p_renewal_date::text,
                               coalesce(round(p_annual_premium, 2)::text, ''), coalesce(v_note, '')));
  return next;
end;
$$;

-- Linhas de um cliente (CLIENT_INSURANCE_ROW), pela ordem da lista (2.2):
-- datas de hoje em diante primeiro (a mais próxima primeiro); depois as
-- passadas, "Data a atualizar" (a que passou há menos tempo primeiro).
create or replace function private.cin_rows(p_client uuid, p_id uuid default null)
returns table (insurance_id uuid, type_code text, type_name text, insurer text, insurer_label text,
               insurer_other text, renewal_date date, days_left integer, needs_update boolean,
               annual_premium numeric, note text, created_at timestamptz, updated_at timestamptz)
language sql stable security definer set search_path = ''
as $$
  select i.id, i.type_code, t.name, i.insurer,
         coalesce(i.insurer_other, private.pr_option_label('client_insurer', i.insurer), i.insurer),
         i.insurer_other, i.renewal_date, (i.renewal_date - d.today)::integer, i.renewal_date < d.today,
         i.annual_premium, i.note, i.created_at, i.updated_at
  from public.client_insurances i
  join public.insurance_types t on t.code = i.type_code
  cross join (select private.pr_today() as today) d
  where i.client_id = p_client and (p_id is null or i.id = p_id)
  order by (i.renewal_date < d.today), case when i.renewal_date >= d.today then i.renewal_date end,
           i.renewal_date desc, i.created_at, i.id;
$$;

-- -----------------------------------------------------------------------------
-- 4. RPCs do cliente
-- -----------------------------------------------------------------------------

-- 4.1 Opções do formulário (tipos, seguradoras, limites e datas permitidas)
create or replace function public.get_client_insurance_options()
returns table (types jsonb, insurers jsonb, max_insurances integer, insurances_count integer,
               insurer_other_max integer, note_max integer, premium_max numeric,
               today date, renewal_min date, renewal_max date)
language plpgsql stable security definer set search_path = ''
as $$
#variable_conflict use_column
declare
  v_uid   uuid := private.cin_reader();
  l       record;
  v_today date := private.pr_today();
begin
  if v_uid is null then
    return;
  end if;
  select * into l from private.cin_limits();
  return query
  select (select coalesce(jsonb_agg(jsonb_build_object('value', t.code, 'label', t.name,
                                                       'public_request', t.public_request)
                                    order by t.sort_order, t.code), '[]'::jsonb)
          from public.insurance_types t where t.active),
         (select coalesce(jsonb_agg(jsonb_build_object('value', o.value, 'label', o.label)
                                    order by (o.value = 'outra'), o.position, o.value), '[]'::jsonb)
          from public.public_request_options o where o.list_code = 'client_insurer' and o.active),
         l.max_insurances,
         (select count(*)::integer from public.client_insurances i where i.client_id = v_uid),
         l.insurer_other_max, l.note_max, l.premium_max, v_today,
         (v_today - make_interval(years => l.past_years))::date,
         (v_today + make_interval(years => l.future_years))::date;
end;
$$;

-- 4.2 Lista (story 2)
create or replace function public.list_my_client_insurances()
returns table (insurance_id uuid, type_code text, type_name text, insurer text, insurer_label text,
               insurer_other text, renewal_date date, days_left integer, needs_update boolean,
               annual_premium numeric, note text, created_at timestamptz, updated_at timestamptz)
language plpgsql stable security definer set search_path = ''
as $$
declare
  v_uid uuid := private.cin_reader();
begin
  if v_uid is null then
    return;
  end if;
  return query select * from private.cin_rows(v_uid, null);
end;
$$;

-- 4.3 Detalhe (3.1, 3.4, 4.5)
create or replace function public.get_my_client_insurance(p_id uuid)
returns table (insurance_id uuid, type_code text, type_name text, insurer text, insurer_label text,
               insurer_other text, renewal_date date, days_left integer, needs_update boolean,
               annual_premium numeric, note text, created_at timestamptz, updated_at timestamptz)
language plpgsql stable security definer set search_path = ''
as $$
declare
  v_uid uuid := private.cin_client();
begin
  if p_id is null or not exists (select 1 from public.client_insurances i
                                 where i.id = p_id and i.client_id = v_uid) then
    raise exception 'not_found' using errcode = 'P0002';
  end if;
  return query select * from private.cin_rows(v_uid, p_id);
end;
$$;

-- 4.4 Criar (1.1 a 1.4)
create or replace function public.create_client_insurance(
  p_idempotency_key uuid, p_type_code text, p_insurer text, p_insurer_other text,
  p_renewal_date date, p_annual_premium numeric default null, p_note text default null)
returns table (insurance_id uuid, type_code text, type_name text, insurer text, insurer_label text,
               insurer_other text, renewal_date date, days_left integer, needs_update boolean,
               annual_premium numeric, note text, created_at timestamptz, updated_at timestamptz,
               replayed boolean)
language plpgsql volatile security definer set search_path = ''
as $$
#variable_conflict use_column
declare
  v_uid uuid := private.cin_client();
  v     record;
  v_row public.client_insurances;
  v_n   integer;
begin
  if p_idempotency_key is null then
    raise exception 'invalid_input' using errcode = '22023', detail = 'idempotency_key';
  end if;
  select * into v from private.cin_check(p_type_code, p_insurer, p_insurer_other, p_renewal_date,
                                         p_annual_premium, p_note, null, null, null);
  perform pg_advisory_xact_lock(hashtextextended('client_insurances:' || v_uid::text, 0));

  select * into v_row from public.client_insurances i
  where i.client_id = v_uid and i.idempotency_key = p_idempotency_key;
  if found then
    if v_row.create_fingerprint <> v.fingerprint then
      raise exception 'idempotency_key_reused' using errcode = '22023';
    end if;
    return query select r.*, true from private.cin_rows(v_uid, v_row.id) r;
    return;
  end if;

  select count(*)::integer into v_n from public.client_insurances i where i.client_id = v_uid;
  if v_n >= (select l.max_insurances from private.cin_limits() l) then
    raise exception 'insurance_limit' using errcode = '54000',
      detail = (select l.max_insurances from private.cin_limits() l)::text;
  end if;

  insert into public.client_insurances (client_id, type_code, insurer, insurer_other, renewal_date,
                                        annual_premium, note, idempotency_key, create_fingerprint)
  values (v_uid, v.type_code, v.insurer, v.insurer_other, v.renewal_date, v.annual_premium, v.note,
          p_idempotency_key, v.fingerprint)
  returning * into v_row;
  return query select r.*, false from private.cin_rows(v_uid, v_row.id) r;
end;
$$;

-- 4.5 Editar (3.2, 4.4). Substitui todos os campos editáveis.
create or replace function public.update_client_insurance(
  p_id uuid, p_type_code text, p_insurer text, p_insurer_other text,
  p_renewal_date date, p_annual_premium numeric default null, p_note text default null)
returns table (insurance_id uuid, type_code text, type_name text, insurer text, insurer_label text,
               insurer_other text, renewal_date date, days_left integer, needs_update boolean,
               annual_premium numeric, note text, created_at timestamptz, updated_at timestamptz,
               date_changed boolean)
language plpgsql volatile security definer set search_path = ''
as $$
#variable_conflict use_column
declare
  v_uid uuid := private.cin_client();
  v_cur public.client_insurances;
  v     record;
begin
  select * into v_cur from public.client_insurances i
  where i.id = p_id and i.client_id = v_uid
  for update;
  if not found then
    raise exception 'not_found' using errcode = 'P0002';
  end if;
  select * into v from private.cin_check(p_type_code, p_insurer, p_insurer_other, p_renewal_date,
                                         p_annual_premium, p_note,
                                         v_cur.type_code, v_cur.insurer, v_cur.renewal_date);
  update public.client_insurances i
     set type_code = v.type_code, insurer = v.insurer, insurer_other = v.insurer_other,
         renewal_date = v.renewal_date, annual_premium = v.annual_premium, note = v.note,
         updated_at = greatest(now(), i.created_at)
   where i.id = v_cur.id;
  -- As marcas dos avisos não se tocam: referem-se à data. Data nova = avisos
  -- novos possíveis (4.4); a mesma data = sem repetição.
  return query select r.*, v_cur.renewal_date is distinct from v.renewal_date
               from private.cin_rows(v_uid, v_cur.id) r;
end;
$$;

-- 4.6 Apagar (3.3): o seguro e os seus avisos por ler
create or replace function public.delete_client_insurance(p_id uuid)
returns table (insurance_id uuid, deleted boolean, notifications_deleted integer)
language plpgsql volatile security definer set search_path = ''
as $$
#variable_conflict use_column
declare
  v_uid uuid := private.cin_client();
  v_n   integer;
begin
  perform 1 from public.client_insurances i where i.id = p_id and i.client_id = v_uid for update;
  if not found then
    raise exception 'not_found' using errcode = 'P0002';
  end if;
  delete from public.notifications n
  where n.recipient_id = v_uid and n.object_type = 'client_insurance' and n.object_id = p_id
    and n.read_at is null;
  get diagnostics v_n = row_count;
  delete from public.client_insurances i where i.id = p_id and i.client_id = v_uid;
  return query select p_id, true, v_n;
end;
$$;

-- 4.7 "Já tem este seguro registado?" (6.2). p_insurer null = qualquer
-- seguradora do tipo; 'outra' com p_insurer_other compara o nome sem
-- maiúsculas nem espaços nas pontas ('outra' sem nome = qualquer "Outra").
create or replace function public.find_my_client_insurances(p_type_code text, p_insurer text default null,
                                                           p_insurer_other text default null)
returns table (insurance_id uuid, type_code text, type_name text, insurer text, insurer_label text,
               insurer_other text, renewal_date date, days_left integer, needs_update boolean,
               annual_premium numeric, note text, created_at timestamptz, updated_at timestamptz)
language plpgsql stable security definer set search_path = ''
as $$
declare
  v_uid   uuid := private.cin_reader();
  v_other text := nullif(lower(btrim(regexp_replace(coalesce(p_insurer_other, ''), '\s+', ' ', 'g'))), '');
begin
  if v_uid is null or p_type_code is null then
    return;
  end if;
  return query
  select r.* from private.cin_rows(v_uid, null) r
  where r.type_code = p_type_code
    and (p_insurer is null
         or (r.insurer = p_insurer
             and (p_insurer <> 'outra' or v_other is null or lower(r.insurer_other) = v_other)));
end;
$$;

-- -----------------------------------------------------------------------------
-- 5. Tarefa diária: avisos de renovação (story 4)
-- -----------------------------------------------------------------------------
create or replace function private.client_insurances_tick(p_today date default null)
returns jsonb
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_today date := coalesce(p_today, private.pr_today());
  l       record;
  v_r     record;
  v_days  integer;
  v_kind  text;
  v_n     integer;
  v_60    integer := 0;
  v_30    integer := 0;
  v_fail  integer := 0;
  v_res   jsonb;
begin
  if not pg_try_advisory_xact_lock(hashtextextended('client_insurances_tick', 0)) then
    return jsonb_build_object('skipped', true);
  end if;
  select * into l from private.cin_limits();

  for v_r in
    select i.id, i.client_id, i.renewal_date, i.notice_60_for, i.notice_30_for, t.name as type_name
    from public.client_insurances i
    join public.profiles p on p.id = i.client_id and p.role = 'cliente' and p.deleted_at is null
    join public.insurance_types t on t.code = i.type_code
    where i.renewal_date between v_today and v_today + l.notice_first_days
      and i.notice_30_for is distinct from i.renewal_date
      and not exists (select 1 from public.account_deletions d
                      where d.client_id = i.client_id and d.status = 'pendente')   -- 4.6
    order by i.renewal_date, i.id
  loop
    begin
      v_days := v_r.renewal_date - v_today;
      if v_days <= l.notice_last_days then
        v_kind := 'renovacao_30';
        update public.client_insurances i set notice_30_for = i.renewal_date
         where i.id = v_r.id and i.renewal_date = v_r.renewal_date
           and i.notice_30_for is distinct from i.renewal_date;
      elsif v_r.notice_60_for is distinct from v_r.renewal_date then
        v_kind := 'renovacao_60';
        update public.client_insurances i set notice_60_for = i.renewal_date
         where i.id = v_r.id and i.renewal_date = v_r.renewal_date
           and i.notice_60_for is distinct from i.renewal_date;
      else
        continue;
      end if;
      get diagnostics v_n = row_count;
      continue when v_n = 0;
      perform private.notify(
        v_r.client_id, v_kind,
        'Renovação a ' || private.cin_date_short(v_r.renewal_date) || ': ' || v_r.type_name,
        'Data indicada por si. Abra o seguro para ver ou atualizar os dados.',
        'client_insurance', v_r.id);
      if v_kind = 'renovacao_30' then
        v_30 := v_30 + 1;
      else
        v_60 := v_60 + 1;
      end if;
    exception when others then
      v_fail := v_fail + 1;
      insert into private.client_insurance_task_log (step, ok, code)
      values ('notice', false, case when sqlstate ~ '^[0-9A-Z]{5}$' then sqlstate end);
    end;
  end loop;

  delete from private.client_insurance_task_log g where g.ran_at < now() - interval '90 days';
  v_res := jsonb_build_object('today', v_today, 'notices_60', v_60, 'notices_30', v_30, 'failures', v_fail);
  insert into private.client_insurance_task_log (step, ok, counts) values ('run', v_fail = 0, v_res);
  return v_res;
end;
$$;

-- Uma vez por dia, 08:07 UTC (fora de :00/:15/:30/:45: não se cruza com o
-- public-requests-tick). cron.schedule com o mesmo nome substitui.
select cron.schedule('client-insurances-tick', '7 8 * * *', 'select private.client_insurances_tick()');

-- -----------------------------------------------------------------------------
-- 6. Apagar a conta (007a): contagens, apagamento final e verificação
-- -----------------------------------------------------------------------------

-- 6.1 Contagens das consequências: + insurances (tipo devolvido muda: drop + create)
drop function if exists private.account_deletion_counts(uuid);
create function private.account_deletion_counts(p_client uuid)
returns table (offices_with_access integer, files integer, requests integer,
               open_public_requests integer, public_requests integer, insurances integer)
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
    (select count(*) from public.public_requests p where p.client_id = p_client)::integer,
    (select count(*) from public.client_insurances i where i.client_id = p_client)::integer;
$$;

-- 6.2 Página Apagar a conta: + insurances no fim ("N seguros registados")
drop function if exists public.get_account_deletion_preview();
create function public.get_account_deletion_preview()
returns table (email text, offices_with_access integer, files integer, requests integer,
               open_public_requests integer, public_requests integer, has_password boolean,
               session_recent boolean, session_auth_at timestamptz, session_recent_until timestamptz,
               consequences_version text, grace_days integer, scheduled_for_if_now timestamptz,
               already_pending boolean, insurances integer)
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
         exists (select 1 from public.account_deletions d where d.client_id = v_uid and d.status = 'pendente'),
         c.insurances
  from public.profiles p
  cross join private.account_deletion_counts(v_uid) c
  where p.id = v_uid;
end;
$$;

-- 6.3 Cobertura: client_insurances.client_id (última definição: 006c1, + 008)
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
    ('public.office_client_blocks',          'unblocked_by',          'fora',        'client'),
    -- 006c1
    ('public.office_client_blocks',          'ficha_blocked_by',      'fora',        'client'),
    ('private.public_request_marks',         'public_request_id',     'apagado',     'public_request'),
    ('private.public_request_marks',         'choice_id',             'apagado',     'choice'),
    -- 008
    ('public.client_insurances',             'client_id',             'apagado',     'client')
$$;

-- 6.4 Apagamento final (última definição: 007a, + linhas 008: seguros, avisos
--     deles, contagem e conjunto 'object' da verificação "0 linhas")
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
  v_ins     uuid[];   -- 008: seguros declarados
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
  select coalesce(array_agg(x.id), '{}') into v_ins from public.client_insurances x where x.client_id = p_client;
  select lower(u.email) into v_email from auth.users u where u.id = p_client;

  v_counts := jsonb_build_object('requests', coalesce(array_length(v_req, 1), 0),
                                 'public_requests', coalesce(array_length(v_pr, 1), 0),
                                 'files', coalesce(array_length(v_files, 1), 0),
                                 'offers', coalesce(array_length(v_offers, 1), 0),
                                 'insurances', coalesce(array_length(v_ins, 1), 0));

  -- Notificações do cliente e as dos escritórios que apontam para os seus pedidos
  -- (o título pode ter o nome do cliente)
  delete from public.notifications n
  where n.recipient_id = p_client
     or (n.object_type = 'request' and n.object_id = any (v_req))
     or (n.object_type = 'public_request' and n.object_id = any (v_pr))
     or (n.object_type = 'client_insurance' and n.object_id = any (v_ins));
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
  delete from public.client_insurances x where x.client_id = p_client;   -- 008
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
               when 'object' then v_req || v_pr || v_ins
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

-- -----------------------------------------------------------------------------
-- 7. Privilégios (sem EXECUTE para anon em nada desta migração)
-- -----------------------------------------------------------------------------
revoke all on function private.cin_limits() from public, anon, authenticated, service_role;
revoke all on function private.cin_client() from public, anon, authenticated, service_role;
revoke all on function private.cin_reader() from public, anon, authenticated, service_role;
revoke all on function private.cin_date_short(date) from public, anon, authenticated, service_role;
revoke all on function private.cin_check(text, text, text, date, numeric, text, text, text, date)
  from public, anon, authenticated, service_role;
revoke all on function private.cin_rows(uuid, uuid) from public, anon, authenticated, service_role;
revoke all on function private.client_insurances_tick(date) from public, anon, authenticated, service_role;
revoke all on function private.account_deletion_counts(uuid) from public, anon, authenticated, service_role;
revoke all on function private.account_erasure_registry() from public, anon, authenticated, service_role;
revoke all on function private.account_erase_rows(uuid) from public, anon, authenticated, service_role;

revoke all on function public.get_client_insurance_options() from public, anon;
revoke all on function public.list_my_client_insurances() from public, anon;
revoke all on function public.get_my_client_insurance(uuid) from public, anon;
revoke all on function public.create_client_insurance(uuid, text, text, text, date, numeric, text) from public, anon;
revoke all on function public.update_client_insurance(uuid, text, text, text, date, numeric, text) from public, anon;
revoke all on function public.delete_client_insurance(uuid) from public, anon;
revoke all on function public.find_my_client_insurances(text, text, text) from public, anon;
revoke all on function public.get_account_deletion_preview() from public, anon;
grant execute on function public.get_client_insurance_options() to authenticated;
grant execute on function public.list_my_client_insurances() to authenticated;
grant execute on function public.get_my_client_insurance(uuid) to authenticated;
grant execute on function public.create_client_insurance(uuid, text, text, text, date, numeric, text) to authenticated;
grant execute on function public.update_client_insurance(uuid, text, text, text, date, numeric, text) to authenticated;
grant execute on function public.delete_client_insurance(uuid) to authenticated;
grant execute on function public.find_my_client_insurances(text, text, text) to authenticated;
grant execute on function public.get_account_deletion_preview() to authenticated;

commit;

-- =============================================================================
-- VERIFICAÇÃO AO VIVO (lead, depois de aplicar; só leitura, como postgres)
-- =============================================================================
-- V1 Tabela, RLS, 0 políticas, sem privilégios para a app (esperado:
--    t | 0 | f f f f f f):
--   select c.relrowsecurity, (select count(*) from pg_policies where schemaname = 'public' and tablename = 'client_insurances'),
--          has_table_privilege('anon', 'public.client_insurances', 'select'),
--          has_table_privilege('authenticated', 'public.client_insurances', 'select'),
--          has_table_privilege('authenticated', 'public.client_insurances', 'insert'),
--          has_table_privilege('authenticated', 'public.client_insurances', 'update'),
--          has_table_privilege('authenticated', 'public.client_insurances', 'delete'),
--          has_table_privilege('service_role', 'public.client_insurances', 'select')
--   from pg_class c where c.oid = 'public.client_insurances'::regclass;
-- V2 Constraints (esperado 12: pk, 2 fk, unique da chave, 8 check):
--   select conname, contype, pg_get_constraintdef(oid) from pg_constraint
--   where conrelid = 'public.client_insurances'::regclass order by contype, conname;
-- V3 RPCs: 1 assinatura cada, definer, search_path vazio, anon sem EXECUTE,
--    authenticated com EXECUTE (esperado 8 linhas: 1 | t | t | f | t):
--   select p.proname, count(*), bool_and(p.prosecdef),
--          bool_and(coalesce('search_path=""' = any (p.proconfig), false)),
--          bool_or(has_function_privilege('anon', p.oid, 'execute')),
--          bool_and(has_function_privilege('authenticated', p.oid, 'execute'))
--   from pg_proc p join pg_namespace n on n.oid = p.pronamespace
--   where n.nspname = 'public'
--     and p.proname in ('get_client_insurance_options', 'list_my_client_insurances', 'get_my_client_insurance',
--                       'create_client_insurance', 'update_client_insurance', 'delete_client_insurance',
--                       'find_my_client_insurances', 'get_account_deletion_preview')
--   group by 1 order by 1;
-- V4 Auxiliares fechadas (esperado 0) e search_path fixo em tudo (esperado 0):
--   select count(*) from pg_proc p join pg_namespace n on n.oid = p.pronamespace
--   where n.nspname = 'private'
--     and (p.proname like 'cin\_%' or p.proname in ('client_insurances_tick', 'account_deletion_counts',
--                                                  'account_erase_rows', 'account_erasure_registry'))
--     and (has_function_privilege('authenticated', p.oid, 'execute')
--          or has_function_privilege('anon', p.oid, 'execute')
--          or has_function_privilege('service_role', p.oid, 'execute'));
--   select count(*) from pg_proc p join pg_namespace n on n.oid = p.pronamespace
--   where n.nspname in ('public', 'private') and p.prosecdef
--     and not coalesce('search_path=""' = any (p.proconfig), false);
-- V5 Tarefa agendada (esperado 4 linhas; client-insurances-tick | 7 8 * * * | t):
--   select jobname, schedule, command, active from cron.job order by jobname;
-- V6 Lista de seguradoras (esperado 21, 'outra' na posição 999):
--   select count(*), max(position) filter (where value = 'outra')
--   from public.public_request_options where list_code = 'client_insurer';
-- V7 Cobertura da 007a (esperado 0 linhas) e coluna nova na página:
--   select * from private.account_erasure_uncovered();
--   select pg_get_function_result('public.get_account_deletion_preview()'::regprocedure) like '%insurances integer)';
-- V8 Nada escrito (esperado 0 0):
--   select (select count(*) from public.client_insurances), (select count(*) from private.client_insurance_task_log);
-- V9 Matriz supabase/tests/008_isolation_matrix.sql ("QA 008: N PASS, 0 FAIL")
--    e regressão 007a, 007a extra e 006d com os mesmos números de antes.
-- V10 Primeira corrida (no dia seguinte, depois das 08:07 UTC; esperado ok = t):
--   select ran_at, step, ok, code, counts from private.client_insurance_task_log order by ran_at desc limit 5;
--   select status, return_message, start_time from cron.job_run_details
--   where jobid = (select jobid from cron.job where jobname = 'client-insurances-tick')
--   order by start_time desc limit 3;
-- =============================================================================
