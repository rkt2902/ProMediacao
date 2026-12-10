-- =============================================================================
-- Verificação 006b3: estado 'recusado' e refused_at no get_request (BUG-6 da
-- 006b, opção B)
-- Ficheiro : supabase/tests/006b3_request_refused_check.sql
-- Data     : 2026-12-06
-- Requer   : 001 a 006b2 e 20261206160000_006b3_request_refused.
--
-- COMO CORRER (SQL Editor do Supabase, ou API de gestão, como postgres)
--   Colar o ficheiro inteiro e correr. TERMINA SEMPRE EM ERRO, de propósito: o
--   erro é o relatório ("QA 006b3: N PASS, N FAIL ...") e faz o ROLLBACK de
--   tudo (utilizadores, escritórios, concessões, pedidos, recusas, pedido
--   público, oferta, escolha, notificações, auditoria e as auxiliares
--   pg_temp.qa006b3_*).
--
-- COMO SIMULA (igual à 006b): set local role authenticated|anon +
--   request.jwt.claims e request.jwt.claim.sub.
--
-- Dados (novos, @example.invalid, nomes "qa006b3-..."):
--   escritórios A e B (concessões ativas de C1), G (aderente Automóvel/Braga,
--   dá a oferta que C1 escolhe) e X (sem relação); MA, MB, MG, MX; C1, C2;
--   ADM; anónimo.
-- Esperado: 10 PASS, 0 FAIL.
-- =============================================================================

do $qa$
declare
  v_tag   text := 'qa006b3-' || substr(replace(gen_random_uuid()::text, '-', ''), 1, 10);
  v_ver   text;
  v_pub   text;
  v_terms text;
  v_a uuid := gen_random_uuid();  v_b uuid := gen_random_uuid();
  v_g uuid := gen_random_uuid();  v_x uuid := gen_random_uuid();
  v_ma uuid := gen_random_uuid(); v_mb uuid := gen_random_uuid();
  v_mg uuid := gen_random_uuid(); v_mx uuid := gen_random_uuid();
  v_c1 uuid := gen_random_uuid(); v_c2 uuid := gen_random_uuid(); v_adm uuid := gen_random_uuid();
  v_auto  jsonb := '{"district":"braga","age":"30_39","licence_years":"10_mais","vehicle":"mitsubishi_eclipse_cross","plate_year":"2019_2020","fuel":"hibrido","use":"particular","garage":"sim","claims":"nenhum","cover":"danos_proprios","renewal_month":"mar"}';
  v_old   text := 'request_id uuid, client_id uuid, client_name text, office_id uuid, office_name text, type_code text, type_name text, type_note text, origin text, stage smallint, allow_policy_conditions boolean, message text, author_name text, created_at timestamp with time zone, documents_sent_at timestamp with time zone, review_started_at timestamp with time zone, sent_to_insurers_at timestamp with time zone, access_withdrawn boolean, access_withdrawn_at timestamp with time zone, items jsonb';
  v_row   text := 'select coalesce(string_agg(format(''%%s/%%s/%%s'', status, coalesce((refused_at = %L::timestamptz)::text, ''null''), access_withdrawn::text), '',''), ''0 linhas'') from public.get_request(%L)';
  r1 uuid; oG uuid;
  reqA uuid; reqB uuid; reqO uuid; reqM uuid; bAB uuid;
  fA timestamptz; fO timestamptz;
  v_t     text;
  v_out   text[] := '{}';
  v_pass  int; v_fail int;
begin
  -- ---------------------------------------------------------------------------
  -- 0. Auxiliares temporárias (desaparecem no ROLLBACK)
  -- ---------------------------------------------------------------------------
  execute $f$
    create function pg_temp.qa006b3_act(p_uid uuid) returns void language plpgsql as $b$
    begin
      reset role;
      if p_uid is null then
        perform set_config('request.jwt.claims', '{"role":"anon"}', true);
        perform set_config('request.jwt.claim.sub', '', true);
        set local role anon;
      else
        perform set_config('request.jwt.claims', json_build_object('sub', p_uid, 'role', 'authenticated')::text, true);
        perform set_config('request.jwt.claim.sub', p_uid::text, true);
        set local role authenticated;
      end if;
    end $b$ $f$;
  execute $f$
    create function pg_temp.qa006b3_val(p_sql text) returns text language plpgsql as $b$
    declare v text;
    begin
      execute p_sql into v;
      return coalesce(v, 'null');
    exception when others then
      return 'ERR:' || sqlerrm;
    end $b$ $f$;
  execute $f$
    create function pg_temp.qa006b3_chk(p_id text, p_who text, p_desc text, p_exp text, p_got text) returns text
    language sql as $b$
      select format('%s | %s | %s | %s | esperado: %s | obtido: %s',
                    case when p_exp = p_got then 'PASS' else 'FAIL' end, p_id, p_who, p_desc, p_exp, p_got)
    $b$ $f$;

  -- ---------------------------------------------------------------------------
  -- 1. Preparação (como postgres)
  -- ---------------------------------------------------------------------------
  perform set_config('request.jwt.claims', '', true);
  perform set_config('request.jwt.claim.sub', '', true);
  if to_regprocedure('public.refuse_client_request(uuid)') is null then
    raise exception 'Preparação: migração 006b por aplicar';
  end if;
  v_ver   := public.current_consent_version();
  v_pub   := private.pr_text_version('publicacao');
  v_terms := private.pr_text_version('termos_escritorio');

  insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at,
                          raw_app_meta_data, raw_user_meta_data, created_at, updated_at, is_sso_user, is_anonymous,
                          last_sign_in_at)
  select u.id, '00000000-0000-0000-0000-000000000000'::uuid, 'authenticated', 'authenticated',
         v_tag || '-' || u.k || '@example.invalid', '', now(),
         '{"provider":"email","providers":["email"]}'::jsonb, '{}'::jsonb, now(), now(), false, false, now()
  from (values (v_ma, 'ma'), (v_mb, 'mb'), (v_mg, 'mg'), (v_mx, 'mx'), (v_c1, 'c1'), (v_c2, 'c2'),
               (v_adm, 'adm')) as u(id, k);
  insert into public.profiles (id, role, full_name, email)
  select u.id, u.r::public.app_role, v_tag || ' ' || upper(u.k), v_tag || '-' || u.k || '@example.invalid'
  from (values (v_ma, 'ma', 'mediador'), (v_mb, 'mb', 'mediador'), (v_mg, 'mg', 'mediador'),
               (v_mx, 'mx', 'mediador'), (v_c1, 'c1', 'cliente'), (v_c2, 'c2', 'cliente'),
               (v_adm, 'adm', 'admin')) as u(id, k, r);
  insert into public.offices (id, name) values
    (v_a, v_tag || ' A'), (v_b, v_tag || ' B'), (v_g, v_tag || ' G'), (v_x, v_tag || ' X');
  insert into public.office_members (user_id, office_id) values
    (v_ma, v_a), (v_mb, v_b), (v_mg, v_g), (v_mx, v_x);
  insert into public.consent_grants (client_id, office_id, status, consent_version, created_by)
  values (v_c1, v_a, 'ativa', v_ver, v_ma), (v_c1, v_b, 'ativa', v_ver, v_mb);

  -- Pedidos normais da 005a (1 envio, A e B)
  perform pg_temp.qa006b3_act(v_c1);
  select max(x.request_id::text) filter (where x.office_id = v_a)::uuid,
         max(x.request_id::text) filter (where x.office_id = v_b)::uuid, max(x.batch_id::text)::uuid
    into reqA, reqB, bAB
  from public.create_client_requests(gen_random_uuid(), array[v_a, v_b], array['pets'], null) x;

  -- Pedido nascido de uma escolha (006b): G dá a oferta, C1 escolhe
  perform pg_temp.qa006b3_act(v_mg);
  perform 1 from public.save_office_public_settings('braga', '407000097', array['automovel'], array['braga'], v_terms);
  perform pg_temp.qa006b3_act(v_c1);
  select x.public_request_id into r1 from public.publish_public_request(gen_random_uuid(), 'automovel', v_auto, v_pub) x;
  perform pg_temp.qa006b3_act(v_mg);
  select x.offer_id into oG
  from public.create_public_request_offer(gen_random_uuid(), r1, 'fidelidade', null, 450, 520,
         array['rc', 'danos_proprios'], 'fixa_300', 15, null) x;
  perform pg_temp.qa006b3_act(v_c1);
  select x.request_id into reqO from public.choose_public_request_offer(gen_random_uuid(), oG, v_ver, null) x;

  -- Pedido do mediador (002)
  perform pg_temp.qa006b3_act(v_ma);
  select x.request_id into reqM from public.create_requests(v_c1, jsonb_build_array(jsonb_build_object('type_code', 'vida',
    'items', (select jsonb_agg(jsonb_build_object('catalog_item_id', i.id) order by i.position)
              from public.insurance_type_items i where i.type_code = 'vida' and i.active))), false, null) x;

  -- ---------------------------------------------------------------------------
  -- 2. Assinatura (compatível: as 20 colunas da 002 e 2 novas no fim)
  -- ---------------------------------------------------------------------------
  reset role;
  select format('%s/%s/%s/%s/%s/%s/%s', count(*), max(pg_get_function_identity_arguments(p.oid)),
                -- 006b5: aceita colunas novas depois de refused_at (client_email)
                bool_and(pg_get_function_result(p.oid) = 'TABLE(' || v_old || ', status text, refused_at timestamp with time zone)'
                         or pg_get_function_result(p.oid) like 'TABLE(' || v_old || ', status text, refused_at timestamp with time zone, %'),
                bool_and(p.prosecdef), bool_and(coalesce('search_path=""' = any (p.proconfig), false)),
                bool_or(has_function_privilege('anon', p.oid, 'execute')),
                bool_and(has_function_privilege('authenticated', p.oid, 'execute')))
    into v_t
  from pg_proc p join pg_namespace n on n.oid = p.pronamespace
  where n.nspname = 'public' and p.proname = 'get_request';
  v_out := v_out || pg_temp.qa006b3_chk('S01', 'servidor', '1 só get_request(uuid); as 20 colunas iguais e status, refused_at a seguir (006b5: client_email depois); definer, search_path fixo; anon sem EXECUTE, authenticated com',
    '1/p_request_id uuid/t/t/t/f/t', v_t);

  -- ---------------------------------------------------------------------------
  -- 3. Antes de recusar
  -- ---------------------------------------------------------------------------
  perform pg_temp.qa006b3_act(v_c1);
  v_t := pg_temp.qa006b3_val(format(v_row, null, reqA)) || ' ' || pg_temp.qa006b3_val(format(v_row, null, reqO));
  perform pg_temp.qa006b3_act(v_ma);
  v_t := v_t || ' MA:' || pg_temp.qa006b3_val(format(v_row, null, reqA)) || ' ' || pg_temp.qa006b3_val(format(v_row, null, reqM));
  v_out := v_out || pg_temp.qa006b3_chk('S02', 'C1, MA', 'antes da recusa: por_responder, refused_at null (005a, escolha e pedido do mediador)',
    'por_responder/null/false por_responder/null/false MA:por_responder/null/false por_responder/null/false', v_t);

  -- ---------------------------------------------------------------------------
  -- 4. Recusar o pedido normal da 005a (A)
  -- ---------------------------------------------------------------------------
  perform pg_temp.qa006b3_act(v_ma);
  select x.refused_at into fA from public.refuse_client_request(reqA) x;
  perform pg_temp.qa006b3_act(v_c1);
  v_t := pg_temp.qa006b3_val(format(v_row, fA, reqA))
      || ' ' || pg_temp.qa006b3_val(format('select (refused_at = %L::timestamptz)::text from public.get_request_refusals(array[%L]::uuid[])', fA, reqA))
      || ' ' || pg_temp.qa006b3_val(format('select status from public.get_client_request_batch(%L, ''pets'') where request_id = %L', bAB, reqA));
  v_out := v_out || pg_temp.qa006b3_chk('S03', 'C1', '005a recusado por A: recusado com o mesmo refused_at de get_request_refusals; igual ao estado do envio',
    'recusado/true/false true recusado', v_t);

  v_t := pg_temp.qa006b3_val(format(v_row, null, reqB));
  perform pg_temp.qa006b3_act(v_mb);
  v_t := v_t || ' MB:' || pg_temp.qa006b3_val(format(v_row, null, reqB)) || ' ' || pg_temp.qa006b3_val(format(v_row, fA, reqA));
  v_out := v_out || pg_temp.qa006b3_chk('S04', 'C1, MB', 'o pedido a B do mesmo envio não fica recusado; B não vê o pedido de A',
    'por_responder/null/false MB:por_responder/null/false 0 linhas', v_t);

  perform pg_temp.qa006b3_act(v_ma);
  v_t := pg_temp.qa006b3_val(format(v_row, fA, reqA));
  v_out := v_out || pg_temp.qa006b3_chk('S05', 'MA', 'o escritório que recusou vê recusado (já o via por get_request_refusals)',
    'recusado/true/false', v_t);

  perform pg_temp.qa006b3_act(v_mx);
  v_t := 'MX:' || pg_temp.qa006b3_val(format(v_row, fA, reqA));
  perform pg_temp.qa006b3_act(v_c2);
  v_t := v_t || ' C2:' || pg_temp.qa006b3_val(format(v_row, fA, reqA));
  perform pg_temp.qa006b3_act(v_adm);
  v_t := v_t || ' ADM:' || pg_temp.qa006b3_val(format(v_row, fA, reqA));
  perform pg_temp.qa006b3_act(null);
  v_t := v_t || ' anon:' || pg_temp.qa006b3_val(format(v_row, fA, reqA));
  v_out := v_out || pg_temp.qa006b3_chk('S06', 'MX, C2, ADM, anon', 'sem acesso: 0 linhas (outro escritório, outra cliente, admin); anónimo sem permissão',
    'MX:0 linhas C2:0 linhas ADM:0 linhas anon:ERR:permission denied for function get_request', v_t);

  -- ---------------------------------------------------------------------------
  -- 5. Recusar o pedido nascido da escolha (G)
  -- ---------------------------------------------------------------------------
  perform pg_temp.qa006b3_act(v_mg);
  select x.refused_at into fO from public.refuse_client_request(reqO) x;
  v_t := 'MG:' || pg_temp.qa006b3_val(format(v_row, fO, reqO));
  perform pg_temp.qa006b3_act(v_c1);
  v_t := v_t || ' C1:' || pg_temp.qa006b3_val(format(v_row, fO, reqO))
      || ' ' || pg_temp.qa006b3_val(format('select choice_state || ''/'' || (refused_at = %L::timestamptz) from public.get_my_public_request(%L)', fO, r1));
  v_out := v_out || pg_temp.qa006b3_chk('S07', 'MG, C1', 'pedido de uma escolha recusado por G: recusado para G e para a cliente, coerente com o pedido público',
    'MG:recusado/true/false C1:recusado/true/false recusado/true', v_t);

  -- ---------------------------------------------------------------------------
  -- 6. Etapas 2 a 4 (o mesmo vocabulário do envio; acertadas como postgres com
  --    os triggers de guarda desligados SÓ nestes UPDATE, desfeito no ROLLBACK)
  -- ---------------------------------------------------------------------------
  reset role;
  alter table public.requests disable trigger user;
  update public.requests set stage = 2 where id in (reqM, reqO);
  perform pg_temp.qa006b3_act(v_c1);
  v_t := pg_temp.qa006b3_val(format('select status from public.get_request(%L)', reqO))
      || ' ' || pg_temp.qa006b3_val(format('select status from public.get_request(%L)', reqM));
  reset role;
  update public.requests set stage = 3 where id = reqM;
  perform pg_temp.qa006b3_act(v_c1);
  v_t := v_t || ' ' || pg_temp.qa006b3_val(format('select status from public.get_request(%L)', reqM));
  reset role;
  update public.requests set stage = 4 where id = reqM;
  alter table public.requests enable trigger user;
  perform pg_temp.qa006b3_act(v_ma);
  v_t := v_t || ' MA:' || pg_temp.qa006b3_val(format(v_row, null, reqM));
  v_out := v_out || pg_temp.qa006b3_chk('S08', 'C1, MA', 'recusado vence a etapa; sem recusa: etapas 2, 3 e 4 com o vocabulário do envio',
    'recusado documentos_enviados em_analise MA:enviado_seguradoras/null/false', v_t);

  -- ---------------------------------------------------------------------------
  -- 7. Acesso retirado (001)
  -- ---------------------------------------------------------------------------
  perform pg_temp.qa006b3_act(v_c1);
  execute format($s$update public.consent_grants set status = 'retirada' where client_id = %L and office_id = %L and status = 'ativa'$s$, v_c1, v_a);
  execute format($s$update public.consent_grants set status = 'retirada' where client_id = %L and office_id = %L and status = 'ativa'$s$, v_c1, v_b);
  v_t := pg_temp.qa006b3_val(format(v_row, fA, reqA))
      || ' ' || pg_temp.qa006b3_val(format('select (access_withdrawn_at is not null)::text from public.get_request(%L)', reqA));
  perform pg_temp.qa006b3_act(v_ma);
  v_t := v_t || ' MA:' || pg_temp.qa006b3_val(format(v_row, fA, reqA));
  v_out := v_out || pg_temp.qa006b3_chk('S09', 'C1, MA', 'recusado e acesso retirado: a cliente vê recusado (access_withdrawn verdadeiro, com data); A deixa de ver',
    'recusado/true/true true MA:0 linhas', v_t);

  perform pg_temp.qa006b3_act(v_c1);
  v_t := pg_temp.qa006b3_val(format(v_row, null, reqB)) || ' ' || pg_temp.qa006b3_val(format(v_row, null, reqM));
  perform pg_temp.qa006b3_act(v_mb);
  v_t := v_t || ' MB:' || pg_temp.qa006b3_val(format(v_row, null, reqB));
  v_out := v_out || pg_temp.qa006b3_chk('S10', 'C1, MB', 'acesso retirado sem recusa: sem_acesso (005a e pedido do mediador); B deixa de ver',
    'sem_acesso/null/true sem_acesso/null/true MB:0 linhas', v_t);

  -- ---------------------------------------------------------------------------
  -- Relatório. O erro é propositado: obriga ao ROLLBACK de tudo.
  -- ---------------------------------------------------------------------------
  reset role;
  perform set_config('request.jwt.claims', '', true);
  perform set_config('request.jwt.claim.sub', '', true);
  select count(*) filter (where x like 'PASS%'), count(*) filter (where x like 'FAIL%')
    into v_pass, v_fail
  from unnest(v_out) as x;

  raise exception using
    errcode = 'P0001',
    message = format(E'QA 006b3: %s PASS, %s FAIL (de %s linhas). Erro propositado: ROLLBACK feito, nada ficou gravado.\n%s',
                     v_pass, v_fail, cardinality(v_out), array_to_string(v_out, E'\n'));
end
$qa$;
