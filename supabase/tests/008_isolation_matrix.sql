-- =============================================================================
-- QA 008 Os meus seguros: matriz de isolamento, validações, avisos e 007a
-- Ficheiro : supabase/tests/008_isolation_matrix.sql
-- Data     : 2026-12-16
-- Spec     : docs/features/008-meus-seguros/02-spec.md (stories 1 a 6, "Dados
--            e permissões"); contrato: 04-contract.md
-- Requer   : todas as migrações até 20261216120000_008_client_insurances.
--
-- COMO CORRER (lead; SQL Editor do Supabase ou API de gestão, como postgres)
--   Colar o ficheiro inteiro e correr. TERMINA SEMPRE EM ERRO, de propósito: o
--   erro é o relatório ("QA 008: N PASS, N FAIL ...") e faz o ROLLBACK de tudo
--   (utilizadores, sessões, escritório, concessão, seguros, notificações,
--   pedidos de apagamento, auditoria, registo da tarefa e as auxiliares
--   pg_temp.qa8_*).
--   NÃO correr às 08:07 UTC: a tarefa agendada real usa o mesmo advisory lock
--   e as chamadas diretas à tarefa seriam saltadas.
--
-- COMO SIMULA
--   Papéis: set local role authenticated|anon|service_role + request.jwt.claims
--   (com session_id e amr, como o JWT do Supabase) e request.jwt.claim.sub.
--   O tempo não passa numa transação: a tarefa diária é chamada com p_today
--   (hoje + N dias de Lisboa) para simular os dias seguintes; datas antigas
--   (mais de 1 ano) são postas como postgres. O fim da carência da 007a é
--   simulado como na matriz 007a (requested_at/scheduled_for recuados com o
--   trigger de guarda desligado só nesse UPDATE). O pré-pedido da API
--   (guard.pre_request) é chamado diretamente com request.path.
--
-- Dados (novos, @example.invalid, nomes "qa8-..."):
--   C1 (validações, edição, isolamento), C2 (limite de 30 e carência com
--   cancelamento), C3 (apagamento final da conta), C5 (ordem da lista),
--   C6 (avisos), MA (mediador do escritório A, com concessão ATIVA de C1),
--   ADM (admin), anónimo.
--
-- Esperado: "QA 008: 28 PASS, 0 FAIL (de 28 linhas)" (local a 16/12: 28/0).
--
-- Casos
--   Z01-Z03 servidor: RLS sem políticas e sem privilégios; RPCs (1 assinatura,
--           definer, search_path vazio, sem anon); auxiliares e tarefa
--           fechadas; cron diário; lista de seguradoras; cobertura 007a
--   O01-O02 opções do formulário; mediador/admin 0 linhas; anónimo recusado
--   V01-V07 criar, toque duplo, datas -1/+2 anos, prémio, nota, seguradora
--           e "Outra", tipo, limite de 30
--   L01     lista ordenada e "Data a atualizar"
--   I01-I03 isolamento entre clientes (3.4), mediador com concessão ativa e
--           admin sem acesso, tabela fechada a todos
--   E01-E03 editar (date_changed), data com mais de 1 ano, procura 6.2
--   N01-N06 avisos: 60, 30, 4.3, sem repetir, 4.4 com e sem mudança de data,
--           dias seguintes, texto sem prémio/seguradora, apagar (3.3, 4.5)
--   A01-A03 007a: carência (tudo recusado, sem avisos), cancelar devolve
--           intactos, apagamento final (seguros e avisos, "0 linhas",
--           auditoria, contagem na página)
-- =============================================================================

do $qa$
declare
  v_tag   text := 'qa8-' || substr(replace(gen_random_uuid()::text, '-', ''), 1, 10);
  v_ver   text;
  v_cv    text;   -- versão do texto das consequências (lida do servidor)
  v_today date;
  v_a   uuid := gen_random_uuid();
  v_ma  uuid := gen_random_uuid(); v_adm uuid := gen_random_uuid();
  v_c1  uuid := gen_random_uuid(); v_c2 uuid := gen_random_uuid(); v_c3 uuid := gen_random_uuid();
  v_c5  uuid := gen_random_uuid(); v_c6 uuid := gen_random_uuid();
  s2 uuid := gen_random_uuid(); s3 uuid := gen_random_uuid();
  k1 uuid := gen_random_uuid();
  i1 uuid; i2 uuid; i3 uuid; i4 uuid; x uuid;
  a60 uuid; a30 uuid; a45 uuid; a20 uuid; a61 uuid; apast uuid; a0 uuid; a1 uuid;
  e1 uuid; e2 uuid;
  d2 uuid; d3 uuid;
  v_out   text[] := '{}';
  v_t     text;
  v_t2    text;
  v_n     int;
  v_pass  int; v_fail int;
begin
  -- ---------------------------------------------------------------------------
  -- 0. Auxiliares temporárias (desaparecem no ROLLBACK)
  -- ---------------------------------------------------------------------------
  execute $f$
    create function pg_temp.qa8_act(p_uid uuid, p_sid uuid default null, p_auth_age int default null,
                                    p_role text default 'authenticated') returns void language plpgsql as $b$
    begin
      reset role;
      if p_role = 'anon' then
        perform set_config('request.jwt.claims', '{"role":"anon"}', true);
        perform set_config('request.jwt.claim.sub', '', true);
        set local role anon;
      elsif p_role = 'service_role' then
        perform set_config('request.jwt.claims', '{"role":"service_role"}', true);
        perform set_config('request.jwt.claim.sub', '', true);
        set local role service_role;
      else
        perform set_config('request.jwt.claims', jsonb_strip_nulls(jsonb_build_object(
          'sub', p_uid, 'role', 'authenticated', 'session_id', p_sid,
          'amr', case when p_auth_age is null then null else jsonb_build_array(jsonb_build_object(
                   'method', 'otp', 'timestamp', extract(epoch from now())::bigint - p_auth_age)) end))::text, true);
        perform set_config('request.jwt.claim.sub', p_uid::text, true);
        set local role authenticated;
      end if;
    end $b$ $f$;
  -- erro: mensagem/SQLSTATE/detail (detail vazio quando não há)
  execute $f$
    create function pg_temp.qa8_err(p_sql text) returns text language plpgsql as $b$
    declare v_d text;
    begin
      execute p_sql;
      return 'ok';
    exception when others then
      get stacked diagnostics v_d = pg_exception_detail;
      return sqlerrm || '/' || sqlstate || case when coalesce(v_d, '') <> '' then '/' || v_d else '' end;
    end $b$ $f$;
  execute $f$
    create function pg_temp.qa8_val(p_sql text) returns text language plpgsql as $b$
    declare v text;
    begin
      execute p_sql into v;
      return coalesce(v, 'null');
    exception when others then
      return 'ERR:' || sqlerrm;
    end $b$ $f$;
  execute $f$
    create function pg_temp.qa8_chk(p_id text, p_who text, p_desc text, p_exp text, p_got text) returns text
    language sql as $b$
      select format('%s | %s | %s | %s | esperado: %s | obtido: %s',
                    case when p_exp = p_got then 'PASS' else 'FAIL' end, p_id, p_who, p_desc, p_exp, p_got)
    $b$ $f$;
  -- Criar um seguro como o utilizador corrente (devolve o id)
  execute $f$
    create function pg_temp.qa8_new(p_type text, p_insurer text, p_date date, p_premium numeric default null,
                                    p_other text default null, p_note text default null) returns uuid
    language sql as $b$
      select x.insurance_id from public.create_client_insurance(gen_random_uuid(), p_type, p_insurer, p_other,
                                                                p_date, p_premium, p_note) x
    $b$ $f$;
  -- Avisos de um cliente (como postgres): "seguro:kind" por ordem, com o título
  execute $f$
    create function pg_temp.qa8_notes(p_c uuid, p_ids uuid[], p_names text[]) returns text language sql as $b$
      select coalesce(string_agg(p_names[array_position(p_ids, n.object_id)] || ':' || n.kind || ':' || n.title,
                                 ', ' order by array_position(p_ids, n.object_id), n.created_at, n.kind desc), '-')
      from public.notifications n
      where n.recipient_id = p_c and n.object_type = 'client_insurance'
    $b$ $f$;
  -- Título esperado de um aviso (gate 2, DD1 A): "Renovação a 9 jan 2027: Automóvel"
  execute $f$
    create function pg_temp.qa8_t(p_day date, p_type text) returns text language sql as $b$
      select 'Renovação a ' || private.cin_date_short(p_day) || ': ' || p_type
    $b$ $f$;
  -- Número de avisos de seguros de um cliente (como postgres)
  execute $f$
    create function pg_temp.qa8_cnt(p_c uuid) returns int language sql as $b$
      select count(*)::int from public.notifications n
      where n.recipient_id = p_c and n.object_type = 'client_insurance'
    $b$ $f$;
  -- Corre a tarefa no dia simulado e devolve quantos avisos novos o cliente recebeu
  execute $f$
    create function pg_temp.qa8_tick(p_c uuid, p_day date) returns text language plpgsql as $b$
    declare v_before int := pg_temp.qa8_cnt(p_c); v_res jsonb;
    begin
      v_res := private.client_insurances_tick(p_day);
      return (pg_temp.qa8_cnt(p_c) - v_before)::text
             || case when coalesce((v_res ->> 'failures')::int, -1) <> 0 then '!' || v_res::text else '' end;
    end $b$ $f$;
  -- Fim da carência simulado (como na matriz 007a)
  execute $f$
    create function pg_temp.qa8_due(p_d uuid) returns void language plpgsql as $b$
    begin
      reset role;
      alter table public.account_deletions disable trigger account_deletions_guard;
      update public.account_deletions
         set requested_at = now() - interval '7 days 2 minutes', scheduled_for = now() - interval '1 minute'
       where id = p_d;
      alter table public.account_deletions enable trigger account_deletions_guard;
    end $b$ $f$;

  -- ---------------------------------------------------------------------------
  -- 1. Preparação (como postgres)
  -- ---------------------------------------------------------------------------
  perform set_config('request.jwt.claims', '', true);
  perform set_config('request.jwt.claim.sub', '', true);
  if to_regclass('public.client_insurances') is null then
    raise exception 'Preparação: migração 008 por aplicar';
  end if;
  v_ver := public.current_consent_version();
  v_cv := private.account_deletion_text_version();
  v_today := private.pr_today();

  insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at,
                          raw_app_meta_data, raw_user_meta_data, created_at, updated_at, is_sso_user, is_anonymous,
                          last_sign_in_at)
  select u.id, '00000000-0000-0000-0000-000000000000'::uuid, 'authenticated', 'authenticated',
         v_tag || '-' || u.k || '@example.invalid', '', now(),
         '{"provider":"email","providers":["email"]}'::jsonb, '{}'::jsonb, now(), now(), false, false, now()
  from (values (v_ma, 'ma'), (v_adm, 'adm'), (v_c1, 'c1'), (v_c2, 'c2'), (v_c3, 'c3'), (v_c5, 'c5'),
               (v_c6, 'c6')) as u(id, k);
  insert into public.profiles (id, role, full_name, email)
  select u.id, u.r::public.app_role, v_tag || ' ' || upper(u.k), v_tag || '-' || u.k || '@example.invalid'
  from (values (v_ma, 'ma', 'mediador'), (v_adm, 'adm', 'admin'), (v_c1, 'c1', 'cliente'),
               (v_c2, 'c2', 'cliente'), (v_c3, 'c3', 'cliente'), (v_c5, 'c5', 'cliente'),
               (v_c6, 'c6', 'cliente')) as u(id, k, r);
  insert into auth.sessions (id, user_id) values (s2, v_c2), (s3, v_c3);
  insert into public.offices (id, name) values (v_a, v_tag || ' A');
  insert into public.office_members (user_id, office_id) values (v_ma, v_a);
  insert into public.consent_grants (client_id, office_id, status, consent_version, created_by)
  values (v_c1, v_a, 'ativa', v_ver, v_ma);

  -- ---------------------------------------------------------------------------
  -- Z. Servidor
  -- ---------------------------------------------------------------------------
  select format('rls=%s pol=%s app=%s%s%s%s%s%s',
                c.relrowsecurity,
                (select count(*) from pg_policies where schemaname = 'public' and tablename = 'client_insurances'),
                has_table_privilege('anon', 'public.client_insurances', 'select'),
                has_table_privilege('authenticated', 'public.client_insurances', 'select'),
                has_table_privilege('authenticated', 'public.client_insurances', 'insert'),
                has_table_privilege('authenticated', 'public.client_insurances', 'update'),
                has_table_privilege('authenticated', 'public.client_insurances', 'delete'),
                has_table_privilege('service_role', 'public.client_insurances', 'select'))
    into v_t from pg_class c where c.oid = 'public.client_insurances'::regclass;
  v_out := v_out || pg_temp.qa8_chk('Z01', 'servidor', 'tabela com RLS, sem políticas e sem privilégios para anon, authenticated e service_role',
    'rls=t pol=0 app=ffffff', v_t);

  select string_agg(format('%s:%s%s%s%s%s', p.proname, count, sd, sp, an, au), ' ' order by p.proname) into v_t
  from (select p.proname, count(*) as count, bool_and(p.prosecdef)::int as sd,
               bool_and(coalesce('search_path=""' = any (p.proconfig), false))::int as sp,
               bool_or(has_function_privilege('anon', p.oid, 'execute'))::int as an,
               bool_and(has_function_privilege('authenticated', p.oid, 'execute'))::int as au
        from pg_proc p join pg_namespace n on n.oid = p.pronamespace
        where n.nspname = 'public'
          and p.proname in ('get_client_insurance_options', 'list_my_client_insurances', 'get_my_client_insurance',
                            'create_client_insurance', 'update_client_insurance', 'delete_client_insurance',
                            'find_my_client_insurances', 'get_account_deletion_preview')
        group by p.proname) p;
  v_out := v_out || pg_temp.qa8_chk('Z02', 'servidor', 'RPCs: 1 assinatura, definer, search_path vazio, sem anon, com authenticated (nome:n definer path anon auth)',
    'create_client_insurance:11101 delete_client_insurance:11101 find_my_client_insurances:11101 get_account_deletion_preview:11101 get_client_insurance_options:11101 get_my_client_insurance:11101 list_my_client_insurances:11101 update_client_insurance:11101', v_t);

  select format('fechadas=%s semPath=%s cron=%s seg=%s/%s/%s cobertura=%s',
    (select count(*) from pg_proc p join pg_namespace n on n.oid = p.pronamespace
     where n.nspname = 'private'
       and (p.proname like 'cin\_%' or p.proname in ('client_insurances_tick', 'account_deletion_counts',
                                                    'account_erase_rows', 'account_erasure_registry'))
       and (has_function_privilege('authenticated', p.oid, 'execute') or has_function_privilege('anon', p.oid, 'execute')
            or has_function_privilege('service_role', p.oid, 'execute'))),
    (select count(*) from pg_proc p join pg_namespace n on n.oid = p.pronamespace
     where n.nspname in ('public', 'private') and p.prosecdef and not coalesce('search_path=""' = any (p.proconfig), false)),
    (select string_agg(j.schedule || '|' || j.command || '|' || j.active, ',') from cron.job j where j.jobname = 'client-insurances-tick'),
    (select count(*) from public.public_request_options o where o.list_code = 'client_insurer'),
    (select o.position from public.public_request_options o where o.list_code = 'client_insurer' and o.value = 'outra'),
    (select count(*) from public.public_request_options o where o.list_code = 'client_insurer'
       and o.value in ('medis', 'metlife', 'real_vida', 'cardif')),
    (select count(*) from private.account_erasure_uncovered()))
    into v_t;
  v_out := v_out || pg_temp.qa8_chk('Z03', 'servidor', 'auxiliares e tarefa fechadas a todos os papéis da app; search_path fixo em tudo; tarefa diária 08:07 UTC; 21 seguradoras com vida/saúde e Outra no fim; cobertura 007a completa',
    'fechadas=0 semPath=0 cron=7 8 * * *|select private.client_insurances_tick()|true seg=21/999/4 cobertura=0', v_t);

  -- ---------------------------------------------------------------------------
  -- O. Opções do formulário
  -- ---------------------------------------------------------------------------
  perform pg_temp.qa8_act(v_c1);
  select format('tipos=%s saude=%s seg=%s ultima=%s medis=%s max=%s n=%s other=%s nota=%s premio=%s hoje=%s min=%s max=%s',
                jsonb_array_length(o.types), o.types @> '[{"value":"saude"}]',
                jsonb_array_length(o.insurers), o.insurers -> -1 ->> 'value', o.insurers @> '[{"value":"medis","label":"Médis"}]',
                o.max_insurances, o.insurances_count, o.insurer_other_max, o.note_max, o.premium_max,
                o.today = v_today, o.renewal_min = (v_today - interval '1 year')::date,
                o.renewal_max = (v_today + interval '2 years')::date)
    into v_t from public.get_client_insurance_options() o;
  v_out := v_out || pg_temp.qa8_chk('O01', 'C1', 'opções: 13 tipos (com Saúde), 21 seguradoras (Médis incluída, Outra no fim), limites e datas permitidas (hoje -1 ano a +2 anos, Lisboa)',
    'tipos=13 saude=t seg=21 ultima=outra medis=t max=30 n=0 other=60 nota=200 premio=99999.99 hoje=t min=t max=t', v_t);

  perform pg_temp.qa8_act(v_ma);
  v_t := pg_temp.qa8_val('select count(*) from public.get_client_insurance_options()');
  perform pg_temp.qa8_act(v_adm);
  v_t := v_t || ' ' || pg_temp.qa8_val('select count(*) from public.get_client_insurance_options()');
  perform pg_temp.qa8_act(null, null, null, 'anon');
  v_t := v_t || ' ' || pg_temp.qa8_err('select * from public.get_client_insurance_options()');
  v_out := v_out || pg_temp.qa8_chk('O02', 'MA, ADM, anon', 'opções: mediador e admin 0 linhas; anónimo sem acesso',
    '0 0 permission denied for function get_client_insurance_options/42501', v_t);

  -- ---------------------------------------------------------------------------
  -- V. Criar e validações (1.1 a 1.4)
  -- ---------------------------------------------------------------------------
  perform pg_temp.qa8_act(v_c1);
  select x.insurance_id,
         format('%s/%s/%s/%s/%s/%s/%s/%s/%s/%s/%s', x.type_code, x.type_name, x.insurer, x.insurer_label,
                x.insurer_other is null, x.renewal_date = v_today + 100, x.days_left, x.needs_update,
                x.annual_premium, x.note, x.replayed)
    into i1, v_t
  from public.create_client_insurance(k1, 'automovel', 'fidelidade', 'ignorado', v_today + 100, 350.5, '  nota da apólice  ') x;
  v_out := v_out || pg_temp.qa8_chk('V01', 'C1', 'criar: tipo, seguradora (texto de Outra ignorado), data, prémio com 2 casas, nota aparada; 100 dias; não repetido',
    'automovel/Automóvel/fidelidade/Fidelidade/t/t/100/f/350.50/nota da apólice/f', v_t);

  select format('%s/%s', x.insurance_id = i1, x.replayed) into v_t
  from public.create_client_insurance(k1, 'automovel', 'fidelidade', null, v_today + 100, 350.50, 'nota da apólice') x;
  v_t := v_t || ' ' || pg_temp.qa8_err(format('select * from public.create_client_insurance(%L, ''automovel'', ''fidelidade'', null, %L, 351, null)', k1, v_today + 100))
      || ' ' || pg_temp.qa8_err(format('select * from public.create_client_insurance(null, ''automovel'', ''fidelidade'', null, %L)', v_today + 100))
      || ' n=' || pg_temp.qa8_val('select count(*) from public.list_my_client_insurances()');
  v_out := v_out || pg_temp.qa8_chk('V02', 'C1', 'toque duplo: a mesma chave e conteúdo devolvem o mesmo seguro; a mesma chave com outro conteúdo é recusada; sem chave recusado; 1 seguro',
    't/t idempotency_key_reused/22023 invalid_input/22023/idempotency_key n=1', v_t);

  v_t := pg_temp.qa8_val(format('select days_left || ''/'' || needs_update from public.create_client_insurance(gen_random_uuid(), ''vida'', ''real_vida'', null, %L)', (v_today - interval '1 year')::date))
      || ' ' || pg_temp.qa8_err(format('select * from public.create_client_insurance(gen_random_uuid(), ''vida'', ''real_vida'', null, %L)', (v_today - interval '1 year')::date - 1))
      || ' ' || pg_temp.qa8_val(format('select needs_update from public.create_client_insurance(gen_random_uuid(), ''saude'', ''medis'', null, %L)', (v_today + interval '2 years')::date))
      || ' ' || pg_temp.qa8_err(format('select * from public.create_client_insurance(gen_random_uuid(), ''saude'', ''medis'', null, %L)', (v_today + interval '2 years')::date + 1))
      || ' ' || pg_temp.qa8_err('select * from public.create_client_insurance(gen_random_uuid(), ''saude'', ''medis'', null, null)');
  v_out := v_out || pg_temp.qa8_chk('V03', 'C1', 'datas (1.2): hoje - 1 ano grava ("Data a atualizar"); um dia antes recusa; hoje + 2 anos grava; um dia depois recusa; sem data recusa (Vida e Saúde aceites)',
    (v_today - (v_today - interval '1 year')::date) * -1 || '/true invalid_input/22023/renewal_date false invalid_input/22023/renewal_date invalid_input/22023/renewal_date', v_t);

  v_t := pg_temp.qa8_err(format('select * from public.create_client_insurance(gen_random_uuid(), ''automovel'', ''axa'', null, %L, 0)', v_today + 10))
      || ' ' || pg_temp.qa8_err(format('select * from public.create_client_insurance(gen_random_uuid(), ''automovel'', ''axa'', null, %L, -1)', v_today + 10))
      || ' ' || pg_temp.qa8_err(format('select * from public.create_client_insurance(gen_random_uuid(), ''automovel'', ''axa'', null, %L, 100000)', v_today + 10))
      || ' ' || pg_temp.qa8_err(format('select * from public.create_client_insurance(gen_random_uuid(), ''automovel'', ''axa'', null, %L, 10.555)', v_today + 10))
      || ' ' || pg_temp.qa8_val(format('select annual_premium from public.create_client_insurance(gen_random_uuid(), ''automovel'', ''axa'', null, %L, 99999.99)', v_today + 10))
      || ' ' || pg_temp.qa8_val(format('select coalesce(annual_premium::text, ''sem'') from public.create_client_insurance(gen_random_uuid(), ''automovel'', ''axa'', null, %L, null)', v_today + 10));
  v_out := v_out || pg_temp.qa8_chk('V04', 'C1', 'prémio (1.1): 0, negativo, acima de 99 999,99 e 3 casas recusados; 99 999,99 e vazio gravam',
    'invalid_input/22023/annual_premium invalid_input/22023/annual_premium invalid_input/22023/annual_premium invalid_input/22023/annual_premium 99999.99 sem', v_t);

  v_t := pg_temp.qa8_err(format('select * from public.create_client_insurance(gen_random_uuid(), ''pets'', ''axa'', null, %L, null, %L)', v_today + 10, repeat('a', 201)))
      || ' ' || pg_temp.qa8_err(format('select * from public.create_client_insurance(gen_random_uuid(), ''pets'', ''axa'', null, %L, null, ''<b>olá</b>'')', v_today + 10))
      || ' ' || pg_temp.qa8_val(format('select char_length(note) from public.create_client_insurance(gen_random_uuid(), ''pets'', ''axa'', null, %L, null, %L)', v_today + 10, repeat('a', 200)))
      || ' ' || pg_temp.qa8_val(format('select coalesce(note, ''sem'') from public.create_client_insurance(gen_random_uuid(), ''pets'', ''axa'', null, %L, null, ''   '')', v_today + 10));
  v_out := v_out || pg_temp.qa8_chk('V05', 'C1', 'nota (1.1): 201 caracteres e < > recusados; 200 grava; só espaços fica vazia',
    'invalid_input/22023/note invalid_input/22023/note 200 sem', v_t);

  v_t := pg_temp.qa8_err(format('select * from public.create_client_insurance(gen_random_uuid(), ''obras'', ''xpto'', null, %L)', v_today + 10))
      || ' ' || pg_temp.qa8_err(format('select * from public.create_client_insurance(gen_random_uuid(), ''obras'', null, null, %L)', v_today + 10))
      || ' ' || pg_temp.qa8_err(format('select * from public.create_client_insurance(gen_random_uuid(), ''obras'', ''outra'', ''  '', %L)', v_today + 10))
      || ' ' || pg_temp.qa8_err(format('select * from public.create_client_insurance(gen_random_uuid(), ''obras'', ''outra'', %L, %L)', repeat('b', 61), v_today + 10))
      || ' ' || pg_temp.qa8_err(format('select * from public.create_client_insurance(gen_random_uuid(), ''obras'', ''outra'', ''<x>'', %L)', v_today + 10))
      || ' ' || pg_temp.qa8_val(format('select insurer || ''|'' || insurer_label || ''|'' || insurer_other from public.create_client_insurance(gen_random_uuid(), ''obras'', ''outra'', %L, %L)', E'  Seguros \n  Açor  ', v_today + 10))
      || ' ' || pg_temp.qa8_err(format('select * from public.create_client_insurance(gen_random_uuid(), ''xpto'', ''axa'', null, %L)', v_today + 10))
      || ' ' || pg_temp.qa8_err(format('select * from public.create_client_insurance(gen_random_uuid(), null, ''axa'', null, %L)', v_today + 10));
  v_out := v_out || pg_temp.qa8_chk('V06', 'C1', 'seguradora e tipo: código fora da lista e vazio recusados; Outra exige nome de 1 a 60 sem < >; o nome é aparado e os espaços juntos; tipo fora da lista e vazio recusados',
    'invalid_input/22023/insurer invalid_input/22023/insurer invalid_input/22023/insurer_other invalid_input/22023/insurer_other invalid_input/22023/insurer_other outra|Seguros Açor|Seguros Açor invalid_input/22023/type invalid_input/22023/type', v_t);

  -- Limite de 30 (C2; datas a 40 dias, para a carência mais abaixo)
  perform pg_temp.qa8_act(v_c2, s2, 120);
  for v_n in 1..30 loop
    x := pg_temp.qa8_new(case when v_n % 2 = 0 then 'automovel' else 'multirriscos_habitacao' end, 'allianz', v_today + 40,
                         100 + v_n, null, 'n' || v_n);
  end loop;
  v_t := pg_temp.qa8_err(format('select * from public.create_client_insurance(gen_random_uuid(), ''pets'', ''axa'', null, %L)', v_today + 40))
      || ' ' || pg_temp.qa8_val('select insurances_count from public.get_client_insurance_options()');
  perform public.delete_client_insurance(x);
  v_t := v_t || ' ' || pg_temp.qa8_val(format('select count(*) from public.create_client_insurance(gen_random_uuid(), ''automovel'', ''allianz'', null, %L, 130, ''n30'')', v_today + 40))
      || ' ' || pg_temp.qa8_err(format('select * from public.create_client_insurance(gen_random_uuid(), ''pets'', ''axa'', null, %L)', v_today + 40));
  v_out := v_out || pg_temp.qa8_chk('V07', 'C2', 'limite (1.4): o 31.º é recusado com o limite em details; apagar um deixa criar outro; de novo no limite',
    'insurance_limit/54000/30 30 1 insurance_limit/54000/30', v_t);

  -- ---------------------------------------------------------------------------
  -- L. Lista ordenada (2.1, 2.2)
  -- ---------------------------------------------------------------------------
  perform pg_temp.qa8_act(v_c5);
  v_t := pg_temp.qa8_val('select count(*) from public.list_my_client_insurances()');
  perform pg_temp.qa8_new('automovel', 'axa', v_today + 10);
  perform pg_temp.qa8_new('pets', 'axa', v_today - 3);
  perform pg_temp.qa8_new('saude', 'medis', v_today);
  perform pg_temp.qa8_new('vida', 'metlife', v_today - 40);
  perform pg_temp.qa8_new('obras', 'zurich', v_today + 200);
  perform pg_temp.qa8_new('responsabilidade_civil', 'outra', v_today + 1, null, 'Seguradora Local');
  select v_t || ' ' || string_agg(l.type_code || ':' || l.days_left || ':' || l.needs_update, ' ' order by l.ord) into v_t
  from (select r.*, row_number() over () as ord from public.list_my_client_insurances() r) l;
  v_out := v_out || pg_temp.qa8_chk('L01', 'C5', 'vazio = 0 linhas; ordem: hoje em diante pela data mais próxima, depois as passadas ("Data a atualizar", a mais recente primeiro); dias por linha',
    '0 saude:0:false responsabilidade_civil:1:false automovel:10:false obras:200:false pets:-3:true vida:-40:true', v_t);

  -- ---------------------------------------------------------------------------
  -- I. Isolamento (3.4, D2 A)
  -- ---------------------------------------------------------------------------
  perform pg_temp.qa8_act(v_c2, s2, 120);
  x := gen_random_uuid();
  v_t := pg_temp.qa8_err(format('select * from public.get_my_client_insurance(%L)', i1))
      || ' ' || pg_temp.qa8_err(format('select * from public.get_my_client_insurance(%L)', x))
      || ' ' || pg_temp.qa8_err('select * from public.get_my_client_insurance(null)')
      || ' ' || pg_temp.qa8_err(format('select * from public.update_client_insurance(%L, ''automovel'', ''axa'', null, %L)', i1, v_today + 5))
      || ' ' || pg_temp.qa8_err(format('select * from public.update_client_insurance(%L, ''xpto'', null, null, null)', i1))
      || ' ' || pg_temp.qa8_err(format('select * from public.delete_client_insurance(%L)', i1))
      || ' lista=' || pg_temp.qa8_val(format('select count(*) from public.list_my_client_insurances() where insurance_id = %L', i1))
      || ' procura=' || pg_temp.qa8_val(format('select count(*) from public.find_my_client_insurances(''automovel'', ''fidelidade'') where insurance_id = %L', i1));
  perform pg_temp.qa8_act(v_c1);
  select v_t || ' C1:' || format('%s/%s/%s', x.insurer, x.renewal_date = v_today + 100, x.annual_premium)
    into v_t from public.get_my_client_insurance(i1) x;
  v_out := v_out || pg_temp.qa8_chk('I01', 'C2, C1', 'seguro de outro cliente: ler, editar (mesmo com dados inválidos) e apagar dão not_found, igual a um id que não existe; não aparece na lista nem na procura; o de C1 fica igual',
    'not_found/P0002 not_found/P0002 not_found/P0002 not_found/P0002 not_found/P0002 not_found/P0002 lista=0 procura=0 C1:fidelidade/t/350.50', v_t);

  v_t := '';
  foreach x in array array[v_ma, v_adm] loop
    perform pg_temp.qa8_act(x);
    v_t := v_t || pg_temp.qa8_val('select count(*) from public.list_my_client_insurances()')
        || '/' || pg_temp.qa8_val('select count(*) from public.find_my_client_insurances(''automovel'')')
        || '/' || pg_temp.qa8_err(format('select * from public.get_my_client_insurance(%L)', i1))
        || '/' || pg_temp.qa8_err(format('select * from public.create_client_insurance(gen_random_uuid(), ''automovel'', ''axa'', null, %L)', v_today + 5))
        || '/' || pg_temp.qa8_err(format('select * from public.update_client_insurance(%L, ''automovel'', ''axa'', null, %L)', i1, v_today + 5))
        || '/' || pg_temp.qa8_err(format('select * from public.delete_client_insurance(%L)', i1))
        || '/' || pg_temp.qa8_err('select count(*) from public.client_insurances') || ' ';
  end loop;
  v_out := v_out || pg_temp.qa8_chk('I02', 'MA (com concessão ativa de C1), ADM', 'mediador e admin: listas vazias, ações not_authorized, tabela recusada',
    '0/0/not_authorized/42501/not_authorized/42501/not_authorized/42501/not_authorized/42501/permission denied for table client_insurances/42501 '
    || '0/0/not_authorized/42501/not_authorized/42501/not_authorized/42501/not_authorized/42501/permission denied for table client_insurances/42501 ', v_t);

  perform pg_temp.qa8_act(null, null, null, 'anon');
  v_t := pg_temp.qa8_err('select * from public.list_my_client_insurances()')
      || ' ' || pg_temp.qa8_err(format('select * from public.get_my_client_insurance(%L)', i1))
      || ' ' || pg_temp.qa8_err('select count(*) from public.client_insurances');
  perform pg_temp.qa8_act(v_c1);
  v_t := v_t || ' C1:' || pg_temp.qa8_err('select count(*) from public.client_insurances')
      || ' ' || pg_temp.qa8_err(format('insert into public.client_insurances (client_id, type_code, insurer, renewal_date, idempotency_key, create_fingerprint) values (%L, ''automovel'', ''axa'', %L, gen_random_uuid(), md5(''x''))', v_c1, v_today))
      || ' ' || pg_temp.qa8_err(format('update public.client_insurances set notice_60_for = null where id = %L', i1))
      || ' ' || pg_temp.qa8_err(format('select private.client_insurances_tick(%L)', v_today));
  perform pg_temp.qa8_act(null, null, null, 'service_role');
  v_t := v_t || ' SR:' || pg_temp.qa8_err('select count(*) from public.client_insurances')
      || ' ' || pg_temp.qa8_err(format('select private.client_insurances_tick(%L)', v_today));
  v_out := v_out || pg_temp.qa8_chk('I03', 'anon, C1, service_role', 'anónimo sem RPCs nem tabela; o próprio cliente não lê nem escreve a tabela diretamente nem corre a tarefa; service_role também não',
    'permission denied for function list_my_client_insurances/42501 permission denied for function get_my_client_insurance/42501 permission denied for table client_insurances/42501 '
    || 'C1:permission denied for table client_insurances/42501 permission denied for table client_insurances/42501 permission denied for table client_insurances/42501 permission denied for function client_insurances_tick/42501 '
    || 'SR:permission denied for table client_insurances/42501 permission denied for schema private/42501', v_t);

  -- ---------------------------------------------------------------------------
  -- E. Editar (3.2) e procurar (6.2)
  -- ---------------------------------------------------------------------------
  perform pg_temp.qa8_act(v_c1);
  select format('%s/%s/%s/%s', x.note, x.date_changed, x.updated_at >= x.created_at, x.insurance_id = i1) into v_t
  from public.update_client_insurance(i1, 'automovel', 'fidelidade', null, v_today + 100, 350.5, 'nota nova') x;
  select v_t || ' ' || format('%s/%s/%s/%s', x.days_left, x.date_changed, x.insurer_label, coalesce(x.annual_premium::text, 'sem'))
    into v_t from public.update_client_insurance(i1, 'automovel', 'outra', 'Mútua dos Pescadores', v_today + 90, null, 'nota nova') x;
  v_t := v_t || ' ' || pg_temp.qa8_err(format('select * from public.update_client_insurance(%L, ''automovel'', ''outra'', null, %L)', i1, v_today + 90))
      || ' ' || pg_temp.qa8_val(format('select insurer_other || ''/'' || days_left from public.get_my_client_insurance(%L)', i1));
  v_out := v_out || pg_temp.qa8_chk('E01', 'C1', 'editar sem mudar a data (date_changed false), mudar seguradora para Outra, data e tirar o prémio; edição inválida não muda nada',
    'nota nova/f/t/t 90/t/Mútua dos Pescadores/sem invalid_input/22023/insurer_other Mútua dos Pescadores/90', v_t);

  -- Data antiga (mais de 1 ano) posta como postgres: editar outro campo continua a gravar
  e1 := pg_temp.qa8_new('pets', 'ageas', v_today + 5);
  reset role;
  update public.client_insurances set renewal_date = v_today - 400 where id = e1;
  perform pg_temp.qa8_act(v_c1);
  v_t := pg_temp.qa8_val(format('select note || ''/'' || date_changed || ''/'' || needs_update from public.update_client_insurance(%L, ''pets'', ''ageas'', null, %L, null, ''só a nota'')', e1, v_today - 400))
      || ' ' || pg_temp.qa8_err(format('select * from public.update_client_insurance(%L, ''pets'', ''ageas'', null, %L)', e1, v_today - 401))
      || ' ' || pg_temp.qa8_err(format('select * from public.update_client_insurance(%L, ''pets'', ''ageas'', null, %L)', i1, v_today - 400));
  v_out := v_out || pg_temp.qa8_chk('E02', 'C1', 'data com mais de 1 ano: editar só a nota grava; mudar para outra data fora do intervalo recusa (também noutro seguro)',
    'só a nota/false/true invalid_input/22023/renewal_date invalid_input/22023/renewal_date', v_t);

  v_t := pg_temp.qa8_val('select count(*) from public.find_my_client_insurances(''automovel'', ''outra'', ''  mútua DOS pescadores '')')
      || ' ' || pg_temp.qa8_val('select count(*) from public.find_my_client_insurances(''automovel'', ''outra'', ''Outra Mútua'')')
      || ' ' || pg_temp.qa8_val('select count(*) from public.find_my_client_insurances(''automovel'', ''outra'')')
      || ' ' || pg_temp.qa8_val('select count(*) from public.find_my_client_insurances(''automovel'', ''axa'')')
      || ' ' || pg_temp.qa8_val('select count(*) from public.find_my_client_insurances(''automovel'')')
      || ' ' || pg_temp.qa8_val('select count(*) from public.find_my_client_insurances(''saude'', ''medis'')')
      || ' ' || pg_temp.qa8_val('select count(*) from public.find_my_client_insurances(null)');
  v_out := v_out || pg_temp.qa8_chk('E03', 'C1', 'procura 6.2: Outra pelo nome (sem maiúsculas nem espaços), Outra sem nome = qualquer Outra, por código, só pelo tipo, sem tipo = 0',
    '1 0 1 2 3 1 0', v_t);

  -- ---------------------------------------------------------------------------
  -- N. Avisos (story 4). C6, tarefa com o dia simulado.
  -- ---------------------------------------------------------------------------
  perform pg_temp.qa8_act(v_c6);
  a60 := pg_temp.qa8_new('automovel', 'fidelidade', v_today + 60, 1234.56, null, 'nota privada');
  a30 := pg_temp.qa8_new('multirriscos_habitacao', 'allianz', v_today + 30);
  a45 := pg_temp.qa8_new('saude', 'medis', v_today + 45);
  a20 := pg_temp.qa8_new('pets', 'axa', v_today + 20);
  a61 := pg_temp.qa8_new('vida', 'real_vida', v_today + 61);
  apast := pg_temp.qa8_new('obras', 'zurich', v_today - 2);
  a0 := pg_temp.qa8_new('acidentes_pessoais', 'generali', v_today);
  a1 := pg_temp.qa8_new('responsabilidade_civil', 'outra', v_today + 1, null, 'Seguros do Bairro');
  reset role;
  perform set_config('request.jwt.claims', '', true);
  perform set_config('request.jwt.claim.sub', '', true);
  v_t := pg_temp.qa8_tick(v_c6, v_today);
  v_t := v_t || ' ' || pg_temp.qa8_notes(v_c6, array[a60, a30, a45, a20, a61, apast, a0, a1],
                                         array['a60', 'a30', 'a45', 'a20', 'a61', 'past', 'a0', 'a1']);
  v_out := v_out || pg_temp.qa8_chk('N01', 'tarefa', 'dia 0: 60 dias -> aviso de 60; 30 -> 30; 45 -> só o de 60 (4.3); 20, amanhã e hoje -> só o de 30; 61 e data passada -> nada; título "Renovação a {data curta}: {tipo}" igual nos dois kinds',
    '6 a60:renovacao_60:' || pg_temp.qa8_t(v_today + 60, 'Automóvel')
    || ', a30:renovacao_30:' || pg_temp.qa8_t(v_today + 30, 'Multirriscos Habitação')
    || ', a45:renovacao_60:' || pg_temp.qa8_t(v_today + 45, 'Saúde')
    || ', a20:renovacao_30:' || pg_temp.qa8_t(v_today + 20, 'Pets')
    || ', a0:renovacao_30:' || pg_temp.qa8_t(v_today, 'Acidentes Pessoais')
    || ', a1:renovacao_30:' || pg_temp.qa8_t(v_today + 1, 'Responsabilidade Civil'), v_t);

  select format('%s|%s|%s|%s', n.body = 'Data indicada por si. Abra o seguro para ver ou atualizar os dados.',
                (n.title || coalesce(n.body, '')) ~* '(1234|fidelidade|nota privada|€)', n.object_type, n.read_at is null)
    into v_t from public.notifications n where n.object_id = a60 and n.kind = 'renovacao_60';
  v_t := v_t || ' ' || private.cin_date_short(date '2027-01-09') || ' ' || private.cin_date_short(date '2026-12-01')
      || ' ' || private.cin_date_short(date '2027-03-12');
  v_out := v_out || pg_temp.qa8_chk('N02', 'tarefa', 'texto do aviso: corpo fixo, data curta do DESIGN.md (dia sem zero), sem prémio, seguradora nem nota; object_type client_insurance; por ler',
    't|f|client_insurance|t 9 jan 2027 1 dez 2026 12 mar 2027', v_t);

  v_n := (select count(*) from private.client_insurance_task_log where step = 'run' and ok);
  v_t := pg_temp.qa8_tick(v_c6, v_today) || ' ' || pg_temp.qa8_tick(v_c6, v_today);
  v_t := v_t || ' n=' || pg_temp.qa8_cnt(v_c6)
      || ' corridas=' || ((select count(*) from private.client_insurance_task_log where step = 'run' and ok) - v_n);
  v_out := v_out || pg_temp.qa8_chk('N03', 'tarefa', 'correr de novo no mesmo dia (2 vezes): nenhum aviso repetido (4.4); cada corrida fica registada sem falhas',
    '0 0 n=6 corridas=2', v_t);

  -- 4.4: editar sem mudar a data não reabre; mudar a data reabre; voltar à data anterior não repete
  perform pg_temp.qa8_act(v_c6);
  perform public.update_client_insurance(a20, 'pets', 'axa', null, v_today + 20, 50, 'com prémio');
  reset role;
  v_t := 'igual:' || pg_temp.qa8_tick(v_c6, v_today) || pg_temp.qa8_tick(v_c6, v_today);
  perform pg_temp.qa8_act(v_c6);
  perform public.update_client_insurance(a20, 'pets', 'axa', null, v_today + 50, 50, 'com prémio');
  reset role;
  v_t := v_t || ' nova:' || pg_temp.qa8_tick(v_c6, v_today) || pg_temp.qa8_tick(v_c6, v_today);
  perform pg_temp.qa8_act(v_c6);
  perform public.update_client_insurance(a20, 'pets', 'axa', null, v_today + 20, 50, 'com prémio');
  reset role;
  v_t := v_t || ' volta:' || pg_temp.qa8_tick(v_c6, v_today) || pg_temp.qa8_tick(v_c6, v_today)
      || ' ' || pg_temp.qa8_notes(v_c6, array[a20], array['a20']);
  v_out := v_out || pg_temp.qa8_chk('N04', 'C6, tarefa', 'editar sem mudar a data: sem aviso; data nova (50 dias): aviso de 60 sai de novo; voltar à data anterior: o de 30 já saído para essa data não se repete',
    'igual:00 nova:10 volta:00 a20:renovacao_60:' || pg_temp.qa8_t(v_today + 50, 'Pets')
    || ', a20:renovacao_30:' || pg_temp.qa8_t(v_today + 20, 'Pets'), v_t);

  -- O tempo passa (dias simulados)
  v_t := '';
  foreach v_n in array array[1, 15, 30, 31, 31, 61] loop
    v_t := v_t || 'd' || v_n || ':' || pg_temp.qa8_tick(v_c6, v_today + v_n) || pg_temp.qa8_tick(v_c6, v_today + v_n) || ' ';
  end loop;
  v_t := v_t || pg_temp.qa8_notes(v_c6, array[a60, a45, a61, apast, a0],
                                  array['a60', 'a45', 'a61', 'past', 'a0']);
  v_out := v_out || pg_temp.qa8_chk('N05', 'tarefa', 'dias seguintes (2 corridas por dia): d1 a61 chega aos 60; d15 a45 chega aos 30; d30 a60 chega aos 30; d31 a61 chega aos 30; a 2.ª corrida e o dia 61 (datas passadas) nada; no máximo 1 aviso de 60 e 1 de 30 por data',
    'd1:10 d15:10 d30:10 d31:10 d31:00 d61:00 a60:renovacao_60:' || pg_temp.qa8_t(v_today + 60, 'Automóvel')
    || ', a60:renovacao_30:' || pg_temp.qa8_t(v_today + 60, 'Automóvel')
    || ', a45:renovacao_60:' || pg_temp.qa8_t(v_today + 45, 'Saúde')
    || ', a45:renovacao_30:' || pg_temp.qa8_t(v_today + 45, 'Saúde')
    || ', a61:renovacao_60:' || pg_temp.qa8_t(v_today + 61, 'Vida')
    || ', a61:renovacao_30:' || pg_temp.qa8_t(v_today + 61, 'Vida')
    || ', a0:renovacao_30:' || pg_temp.qa8_t(v_today, 'Acidentes Pessoais'), v_t);

  -- Apagar (3.3) e abrir o aviso de um seguro apagado (4.5)
  perform pg_temp.qa8_act(v_c6);
  perform public.set_notification_read(n.id, true)
  from public.notifications n where n.object_id = a1 and n.recipient_id = v_c6;
  v_t := pg_temp.qa8_val(format('select deleted || ''/'' || notifications_deleted from public.delete_client_insurance(%L)', a30))
      || ' ' || pg_temp.qa8_val(format('select deleted || ''/'' || notifications_deleted from public.delete_client_insurance(%L)', a1))
      || ' ' || pg_temp.qa8_err(format('select * from public.get_my_client_insurance(%L)', a30))
      || ' ' || pg_temp.qa8_err(format('select * from public.delete_client_insurance(%L)', a30))
      || ' avisos=' || pg_temp.qa8_val(format('select count(*) from public.notifications where object_id in (%L, %L)', a30, a1))
      || ' lista=' || pg_temp.qa8_val('select count(*) from public.list_my_client_insurances()');
  reset role;
  v_t := v_t || ' linhas=' || (select count(*) from public.client_insurances where id in (a30, a1));
  v_out := v_out || pg_temp.qa8_chk('N06', 'C6', 'apagar: seguro e avisos por ler desaparecem (o lido fica e abre "já não existe": not_found); apagar de novo not_found',
    'true/1 true/0 not_found/P0002 not_found/P0002 avisos=1 lista=6 linhas=0', v_t);

  -- ---------------------------------------------------------------------------
  -- A. Apagar a conta (007a): carência, cancelar, apagamento final
  -- ---------------------------------------------------------------------------
  -- C2: 30 seguros a 40 dias (os avisos de 60 já saíram na corrida do dia 0,
  -- que é global). Troca-se um por um seguro novo a 50 dias, ainda sem aviso.
  perform pg_temp.qa8_act(v_c2, s2, 120);
  perform public.delete_client_insurance((select insurance_id from public.list_my_client_insurances() limit 1));
  e2 := pg_temp.qa8_new('pets', 'outra', v_today + 50, 12.5, 'Seguradora X', 'cão');
  select x.insurances, md5(string_agg(r::text, ',' order by r.insurance_id)) into v_n, v_t2
  from public.get_account_deletion_preview() x, public.list_my_client_insurances() r group by x.insurances;
  v_t := 'antes=' || v_n;
  select x.deletion_id into d2 from public.request_account_deletion(gen_random_uuid(), 'APAGAR', v_cv) x;
  v_t := v_t || ' ' || pg_temp.qa8_err('select * from public.list_my_client_insurances()')
      || ' ' || pg_temp.qa8_err(format('select * from public.get_my_client_insurance(%L)', e2))
      || ' ' || pg_temp.qa8_err(format('select * from public.create_client_insurance(gen_random_uuid(), ''pets'', ''axa'', null, %L)', v_today + 9))
      || ' ' || pg_temp.qa8_err(format('select * from public.delete_client_insurance(%L)', e2))
      || ' ' || pg_temp.qa8_val('select count(*) from public.get_client_insurance_options()');
  perform set_config('request.path', '/rpc/list_my_client_insurances', true);
  v_t := v_t || ' api=' || split_part(pg_temp.qa8_err('select guard.pre_request()'), '/', 2);
  perform set_config('request.path', '', true);
  reset role;
  v_t := v_t || ' tarefa=' || pg_temp.qa8_tick(v_c2, v_today)
      || ' avisos=' || (select count(*) from public.notifications where object_id = e2)
      || ' linhas=' || (select count(*) from public.client_insurances where client_id = v_c2);
  v_out := v_out || pg_temp.qa8_chk('A01', 'C2, tarefa', 'carência (4.6): a contagem mostra 30 seguros; depois do pedido tudo recusado com account_deletion_pending (RPCs e pré-pedido da API); a tarefa não avisa; os 30 seguros ficam',
    'antes=30 account_deletion_pending/42501 account_deletion_pending/42501 account_deletion_pending/42501 account_deletion_pending/42501 ERR:account_deletion_pending api=PGRST tarefa=0 avisos=0 linhas=30', v_t);

  perform pg_temp.qa8_act(v_c2, s2, 120);
  perform public.cancel_account_deletion();
  select md5(string_agg(r::text, ',' order by r.insurance_id)) into v_t from public.list_my_client_insurances() r;
  v_t := (v_t = v_t2)::text;
  reset role;
  v_t := v_t || ' tarefa=' || pg_temp.qa8_tick(v_c2, v_today)
      || ' ' || pg_temp.qa8_notes(v_c2, array[e2], array['e2']);
  v_out := v_out || pg_temp.qa8_chk('A02', 'C2, tarefa', 'cancelar: os 30 seguros voltam intactos (iguais campo a campo) e o aviso que ficou por dar sai na corrida seguinte',
    'true tarefa=1 e2:renovacao_60:' || pg_temp.qa8_t(v_today + 50, 'Pets'), v_t);

  -- C3: apagamento final
  perform pg_temp.qa8_act(v_c3, s3, 120);
  i3 := pg_temp.qa8_new('automovel', 'axa', v_today + 10);
  i4 := pg_temp.qa8_new('saude', 'medis', v_today + 300, 80, null, 'nota');
  reset role;
  perform private.client_insurances_tick(v_today);
  perform pg_temp.qa8_act(v_c3, s3, 120);
  v_t := 'contagem=' || pg_temp.qa8_val('select insurances from public.get_account_deletion_preview()');
  select x.deletion_id into d3 from public.request_account_deletion(gen_random_uuid(), 'APAGAR', v_cv) x;
  reset role;
  v_t := v_t || ' antes=' || (select count(*) from public.client_insurances where client_id = v_c3)
      || '/' || (select count(*) from public.notifications where object_type = 'client_insurance' and object_id in (i3, i4));
  v_n := (select count(*) from public.client_insurances where client_id in (v_c1, v_c2, v_c5, v_c6));
  perform pg_temp.qa8_due(d3);
  perform pg_temp.qa8_act(null, null, null, 'service_role');
  select v_t || ' ' || x.outcome into v_t from public.erase_account(d3) x;
  reset role;
  v_t := v_t || ' depois=' || (select count(*) from public.client_insurances where client_id = v_c3 or id in (i3, i4))
      || '/' || (select count(*) from public.notifications where recipient_id = v_c3 or object_id in (i3, i4))
      || ' auditoria=' || (select a.counts ->> 'insurances' from public.account_deletion_audit a
                           where a.deletion_id = d3 and a.action = 'completed')
      || ' registo=' || (select count(*) from private.account_erasure_registry() r
                         where r.table_name = 'public.client_insurances' and r.column_name = 'client_id'
                           and r.treatment = 'apagado' and r.key = 'client')
      || ' cobertura=' || (select count(*) from private.account_erasure_uncovered())
      || ' outros=' || ((select count(*) from public.client_insurances where client_id in (v_c1, v_c2, v_c5, v_c6)) = v_n);
  v_out := v_out || pg_temp.qa8_chk('A03', 'C3, service_role', 'apagamento final: contagem na página (2), seguros e avisos apagados de vez, verificação "0 linhas" passa com a tabela no registo, contagem na auditoria, cobertura completa, os outros clientes intactos',
    'contagem=2 antes=2/1 completed depois=0/0 auditoria=2 registo=1 cobertura=0 outros=true', v_t);

  -- ---------------------------------------------------------------------------
  -- Relatório. O erro é propositado: obriga ao ROLLBACK de tudo.
  -- ---------------------------------------------------------------------------
  reset role;
  perform set_config('request.jwt.claims', '', true);
  perform set_config('request.jwt.claim.sub', '', true);
  select count(*) filter (where o like 'PASS%'), count(*) filter (where o like 'FAIL%')
    into v_pass, v_fail
  from unnest(v_out) as o;

  raise exception using
    errcode = 'P0001',
    message = format(E'QA 008: %s PASS, %s FAIL (de %s linhas). Erro propositado: ROLLBACK feito, nada ficou gravado.\n%s',
                     v_pass, v_fail, cardinality(v_out), array_to_string(v_out, E'\n'));
end
$qa$;
