-- =============================================================================
-- Verificação 006b5: client_email no get_request (ponto A3 do polimento da
-- 006b)
-- Ficheiro : supabase/tests/006b5_client_email.sql
-- Data     : 2026-12-10
-- Requer   : 001 a 007a3 e 20261210120000_006b5_request_client_email.
--
-- COMO CORRER (SQL Editor do Supabase, ou API de gestão, como postgres)
--   Colar o ficheiro inteiro e correr. TERMINA SEMPRE EM ERRO, de propósito: o
--   erro é o relatório ("QA 006b5: N PASS, N FAIL ...") e faz o ROLLBACK de
--   tudo (utilizadores, sessões, escritórios, concessões, pedidos, pedido
--   público, oferta, escolha, pedido de apagamento, notificações, auditoria,
--   fila do pg_net e as auxiliares pg_temp.qa006b5_*).
--
-- COMO SIMULA (igual à 006b3 e à 007a): set local role authenticated|anon|
--   service_role + request.jwt.claims (com session_id e amr para o pedido de
--   apagamento) e request.jwt.claim.sub.
--
-- Dados (novos, @example.invalid, nomes "qa006b5-..."):
--   escritórios A (concessão ativa de C1, C3 e C4), B (concessão de C1:
--   ativa, depois retirada, depois pendente e recusada), G (aderente
--   Automóvel/Braga, dá a oferta que C1 escolhe) e X (sem relação);
--   MA, MB, MG, MX; C1, C2, C3, C4; ADM; anónimo.
--
-- Casos
--   E01  assinatura: 1 só get_request(uuid), as 22 colunas de antes e
--        client_email no fim; definer, search_path ''; permissões iguais às
--        de antes (anon e public sem EXECUTE)
--   E02  MA, concessão ativa, pedido 005a: vê o email de C1
--   E03  MG, pedido nascido da escolha (006b, o caso do A3): vê o email
--   E04  MA, pedido do mediador (002): vê o email
--   E05  o próprio cliente C1: null (decisão da 006b5)
--   E06  outro escritório (MX), outra cliente (C2), admin: 0 linhas; anónimo
--        sem permissão
--   E07  igual ao de list_office_clients (mesma fonte, profiles.email)
--   E08  concessão retirada (B): MB 0 linhas; C1 vê sem_acesso e null
--   E09  concessão pendente e depois recusada (B outra vez): MB 0 linhas
--   E10  reforço: perfil apagado (deleted_at) com concessão ainda ativa
--        (estado impossível, forçado): a linha vem, o email não
--   E11  conta em carência (007a, pedido de apagamento real): MA 0 linhas
--   E12  conta apagada (erase_account real): MA 0 linhas, sem email
--
-- Esperado: 12 PASS, 0 FAIL.
-- =============================================================================

do $qa$
declare
  v_tag   text := 'qa006b5-' || substr(replace(gen_random_uuid()::text, '-', ''), 1, 10);
  v_ver   text;
  v_cv    text;   -- versão do texto das consequências (lida do servidor)
  v_pub   text;
  v_terms text;
  v_a uuid := gen_random_uuid();  v_b uuid := gen_random_uuid();
  v_g uuid := gen_random_uuid();  v_x uuid := gen_random_uuid();
  v_ma uuid := gen_random_uuid(); v_mb uuid := gen_random_uuid();
  v_mg uuid := gen_random_uuid(); v_mx uuid := gen_random_uuid();
  v_c1 uuid := gen_random_uuid(); v_c2 uuid := gen_random_uuid();
  v_c3 uuid := gen_random_uuid(); v_c4 uuid := gen_random_uuid();
  v_adm uuid := gen_random_uuid();
  s_c4 uuid := gen_random_uuid();
  v_auto  jsonb := '{"district":"braga","age":"30_39","licence_years":"10_mais","vehicle":"mitsubishi_eclipse_cross","plate_year":"2019_2020","fuel":"hibrido","use":"particular","garage":"sim","claims":"nenhum","cover":"danos_proprios","renewal_month":"mar"}';
  v_old   text := 'request_id uuid, client_id uuid, client_name text, office_id uuid, office_name text, type_code text, type_name text, type_note text, origin text, stage smallint, allow_policy_conditions boolean, message text, author_name text, created_at timestamp with time zone, documents_sent_at timestamp with time zone, review_started_at timestamp with time zone, sent_to_insurers_at timestamp with time zone, access_withdrawn boolean, access_withdrawn_at timestamp with time zone, items jsonb, status text, refused_at timestamp with time zone';
  -- uma linha por resultado: "<email|null>", ou "0 linhas"
  v_row   text := 'select coalesce(string_agg(coalesce(client_email, ''null''), '',''), ''0 linhas'') from public.get_request(%L)';
  v_e1    text;
  r1 uuid; oG uuid;
  reqA uuid; reqB uuid; reqO uuid; reqM uuid; reqC3 uuid; reqC4 uuid;
  d_c4 uuid;
  j_vida  jsonb;
  v_t     text;
  v_out   text[] := '{}';
  v_pass  int; v_fail int;
begin
  -- ---------------------------------------------------------------------------
  -- 0. Auxiliares temporárias (desaparecem no ROLLBACK)
  -- ---------------------------------------------------------------------------
  execute $f$
    create function pg_temp.qa006b5_act(p_uid uuid, p_sid uuid default null, p_auth_age int default null,
                                        p_role text default 'authenticated')
    returns void language plpgsql as $b$
    begin
      reset role;
      if p_role = 'service_role' then
        perform set_config('request.jwt.claims', '{"role":"service_role"}', true);
        perform set_config('request.jwt.claim.sub', '', true);
        set local role service_role;
      elsif p_uid is null then
        perform set_config('request.jwt.claims', '{"role":"anon"}', true);
        perform set_config('request.jwt.claim.sub', '', true);
        set local role anon;
      else
        perform set_config('request.jwt.claims', jsonb_strip_nulls(jsonb_build_object(
          'sub', p_uid, 'role', 'authenticated', 'session_id', p_sid,
          'amr', case when p_auth_age is null then null else jsonb_build_array(jsonb_build_object(
                   'method', 'otp', 'timestamp', extract(epoch from now())::bigint - p_auth_age)) end))::text, true);
        perform set_config('request.jwt.claim.sub', p_uid::text, true);
        set local role authenticated;
      end if;
    end $b$ $f$;
  execute $f$
    create function pg_temp.qa006b5_val(p_sql text) returns text language plpgsql as $b$
    declare v text;
    begin
      execute p_sql into v;
      return coalesce(v, 'null');
    exception when others then
      return 'ERR:' || sqlerrm;
    end $b$ $f$;
  execute $f$
    create function pg_temp.qa006b5_chk(p_id text, p_who text, p_desc text, p_exp text, p_got text) returns text
    language sql as $b$
      select format('%s | %s | %s | %s | esperado: %s | obtido: %s',
                    case when p_exp = p_got then 'PASS' else 'FAIL' end, p_id, p_who, p_desc, p_exp, p_got)
    $b$ $f$;
  execute $f$
    create function pg_temp.qa006b5_due(p_d uuid) returns void language plpgsql as $b$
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
  v_ver   := public.current_consent_version();
  v_cv := private.account_deletion_text_version();
  v_pub   := private.pr_text_version('publicacao');
  v_terms := private.pr_text_version('termos_escritorio');
  v_e1    := v_tag || '-c1@example.invalid';

  insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at,
                          raw_app_meta_data, raw_user_meta_data, created_at, updated_at, is_sso_user, is_anonymous,
                          last_sign_in_at)
  select u.id, '00000000-0000-0000-0000-000000000000'::uuid, 'authenticated', 'authenticated',
         v_tag || '-' || u.k || '@example.invalid', '', now(),
         '{"provider":"email","providers":["email"]}'::jsonb, '{}'::jsonb, now(), now(), false, false, now()
  from (values (v_ma, 'ma'), (v_mb, 'mb'), (v_mg, 'mg'), (v_mx, 'mx'), (v_c1, 'c1'), (v_c2, 'c2'),
               (v_c3, 'c3'), (v_c4, 'c4'), (v_adm, 'adm')) as u(id, k);
  insert into public.profiles (id, role, full_name, email)
  select u.id, u.r::public.app_role, v_tag || ' ' || upper(u.k), v_tag || '-' || u.k || '@example.invalid'
  from (values (v_ma, 'ma', 'mediador'), (v_mb, 'mb', 'mediador'), (v_mg, 'mg', 'mediador'),
               (v_mx, 'mx', 'mediador'), (v_c1, 'c1', 'cliente'), (v_c2, 'c2', 'cliente'),
               (v_c3, 'c3', 'cliente'), (v_c4, 'c4', 'cliente'), (v_adm, 'adm', 'admin')) as u(id, k, r);
  insert into auth.sessions (id, user_id) values (s_c4, v_c4);
  insert into public.offices (id, name) values
    (v_a, v_tag || ' A'), (v_b, v_tag || ' B'), (v_g, v_tag || ' G'), (v_x, v_tag || ' X');
  insert into public.office_members (user_id, office_id) values
    (v_ma, v_a), (v_mb, v_b), (v_mg, v_g), (v_mx, v_x);
  insert into public.consent_grants (client_id, office_id, status, consent_version, created_by)
  values (v_c1, v_a, 'ativa', v_ver, v_ma), (v_c1, v_b, 'ativa', v_ver, v_mb),
         (v_c3, v_a, 'ativa', v_ver, v_ma), (v_c4, v_a, 'ativa', v_ver, v_ma);

  -- Pedidos normais da 005a (1 envio, A e B)
  perform pg_temp.qa006b5_act(v_c1);
  select max(x.request_id::text) filter (where x.office_id = v_a)::uuid,
         max(x.request_id::text) filter (where x.office_id = v_b)::uuid
    into reqA, reqB
  from public.create_client_requests(gen_random_uuid(), array[v_a, v_b], array['pets'], null) x;

  -- Pedido nascido de uma escolha (006b): G dá a oferta, C1 escolhe
  perform pg_temp.qa006b5_act(v_mg);
  perform 1 from public.save_office_public_settings('braga', '407000097', array['automovel'], array['braga'], v_terms);
  perform pg_temp.qa006b5_act(v_c1);
  select x.public_request_id into r1 from public.publish_public_request(gen_random_uuid(), 'automovel', v_auto, v_pub) x;
  perform pg_temp.qa006b5_act(v_mg);
  select x.offer_id into oG
  from public.create_public_request_offer(gen_random_uuid(), r1, 'fidelidade', null, 450, 520,
         array['rc', 'danos_proprios'], 'fixa_300', 15, null) x;
  perform pg_temp.qa006b5_act(v_c1);
  select x.request_id into reqO from public.choose_public_request_offer(gen_random_uuid(), oG, v_ver, null) x;

  -- Pedidos do mediador (002): a C1, C3 e C4
  select jsonb_agg(jsonb_build_object('catalog_item_id', i.id) order by i.position) into j_vida
    from public.insurance_type_items i where i.type_code = 'vida' and i.active;
  perform pg_temp.qa006b5_act(v_ma);
  select x.request_id into reqM from public.create_requests(v_c1,
    jsonb_build_array(jsonb_build_object('type_code', 'vida', 'items', j_vida)), false, null) x;
  select x.request_id into reqC3 from public.create_requests(v_c3,
    jsonb_build_array(jsonb_build_object('type_code', 'vida', 'items', j_vida)), false, null) x;
  select x.request_id into reqC4 from public.create_requests(v_c4,
    jsonb_build_array(jsonb_build_object('type_code', 'vida', 'items', j_vida)), false, null) x;

  if reqA is null or reqB is null or reqO is null or reqM is null or reqC3 is null or reqC4 is null then
    raise exception 'Preparação: faltam pedidos (% % % % % %)', reqA, reqB, reqO, reqM, reqC3, reqC4;
  end if;

  -- ---------------------------------------------------------------------------
  -- E01. Assinatura e permissões
  -- ---------------------------------------------------------------------------
  reset role;
  select format('%s/%s/%s/%s/%s/%s/%s/%s/%s/%s', count(*), max(pg_get_function_identity_arguments(p.oid)),
                bool_and(pg_get_function_result(p.oid) = 'TABLE(' || v_old || ', client_email text)'),
                bool_and(p.prosecdef), bool_and(coalesce('search_path=""' = any (p.proconfig), false)),
                bool_or(has_function_privilege('anon', p.oid, 'execute')),
                bool_and(has_function_privilege('authenticated', p.oid, 'execute')),
                bool_and(has_function_privilege('service_role', p.oid, 'execute')),
                bool_or(exists (select 1 from aclexplode(p.proacl) a where a.grantee = 0)),
                max(p.proacl::text))
    into v_t
  from pg_proc p join pg_namespace n on n.oid = p.pronamespace
  where n.nspname = 'public' and p.proname = 'get_request';
  v_out := v_out || pg_temp.qa006b5_chk('E01', 'servidor', '1 só get_request(uuid); as 22 colunas de antes e client_email no fim; definer, search_path fixo; anon e public sem EXECUTE; authenticated e service_role com; ACL igual à de antes',
    '1/p_request_id uuid/t/t/t/f/t/t/f/{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}', v_t);

  -- ---------------------------------------------------------------------------
  -- E02 a E07. Concessões ativas
  -- ---------------------------------------------------------------------------
  perform pg_temp.qa006b5_act(v_ma);
  v_t := pg_temp.qa006b5_val(format(v_row, reqA));
  v_out := v_out || pg_temp.qa006b5_chk('E02', 'MA', 'concessão ativa, pedido 005a: vê o email do cliente', v_e1, v_t);

  perform pg_temp.qa006b5_act(v_mg);
  v_t := pg_temp.qa006b5_val(format(v_row, reqO))
      || ' ' || pg_temp.qa006b5_val(format('select origin from public.get_request(%L)', reqO));
  v_out := v_out || pg_temp.qa006b5_chk('E03', 'MG', 'pedido nascido da escolha (A3): vê o email do cliente',
    v_e1 || ' cliente', v_t);

  perform pg_temp.qa006b5_act(v_ma);
  v_t := pg_temp.qa006b5_val(format(v_row, reqM))
      || ' ' || pg_temp.qa006b5_val(format('select origin from public.get_request(%L)', reqM));
  v_out := v_out || pg_temp.qa006b5_chk('E04', 'MA', 'pedido do mediador (002): vê o email do cliente',
    v_e1 || ' mediador', v_t);

  perform pg_temp.qa006b5_act(v_c1);
  v_t := pg_temp.qa006b5_val(format(v_row, reqA)) || ' ' || pg_temp.qa006b5_val(format(v_row, reqO))
      || ' ' || pg_temp.qa006b5_val(format(v_row, reqM));
  v_out := v_out || pg_temp.qa006b5_chk('E05', 'C1', 'o próprio cliente: client_email null (decisão da 006b5)',
    'null null null', v_t);

  perform pg_temp.qa006b5_act(v_mx);
  v_t := 'MX:' || pg_temp.qa006b5_val(format(v_row, reqA));
  perform pg_temp.qa006b5_act(v_mb);
  v_t := v_t || ' MB:' || pg_temp.qa006b5_val(format(v_row, reqA)) || '/' || pg_temp.qa006b5_val(format(v_row, reqO));
  perform pg_temp.qa006b5_act(v_c2);
  v_t := v_t || ' C2:' || pg_temp.qa006b5_val(format(v_row, reqA));
  perform pg_temp.qa006b5_act(v_adm);
  v_t := v_t || ' ADM:' || pg_temp.qa006b5_val(format(v_row, reqA));
  perform pg_temp.qa006b5_act(null);
  v_t := v_t || ' anon:' || pg_temp.qa006b5_val(format(v_row, reqA));
  v_out := v_out || pg_temp.qa006b5_chk('E06', 'MX, MB, C2, ADM, anon', 'sem acesso: 0 linhas (outro escritório, escritório com acesso mas pedido de outro, outra cliente, admin); anónimo sem permissão',
    'MX:0 linhas MB:0 linhas/0 linhas C2:0 linhas ADM:0 linhas anon:ERR:permission denied for function get_request', v_t);

  perform pg_temp.qa006b5_act(v_ma);
  v_t := pg_temp.qa006b5_val(format(
           'select (g.client_email is not distinct from l.email)::text from public.get_request(%L) g '
           || 'join public.list_office_clients(200, 0) l on l.client_id = g.client_id', reqA));
  v_out := v_out || pg_temp.qa006b5_chk('E07', 'MA', 'o mesmo valor que list_office_clients dá em email', 'true', v_t);

  -- ---------------------------------------------------------------------------
  -- E08. Concessão retirada (B)
  -- ---------------------------------------------------------------------------
  perform pg_temp.qa006b5_act(v_mb);
  v_t := 'antes MB:' || pg_temp.qa006b5_val(format(v_row, reqB));
  perform pg_temp.qa006b5_act(v_c1);
  execute format($s$update public.consent_grants set status = 'retirada' where client_id = %L and office_id = %L and status = 'ativa'$s$, v_c1, v_b);
  v_t := v_t || ' C1:' || pg_temp.qa006b5_val(format('select status || ''/'' || coalesce(client_email, ''null'') from public.get_request(%L)', reqB));
  perform pg_temp.qa006b5_act(v_mb);
  v_t := v_t || ' MB:' || pg_temp.qa006b5_val(format(v_row, reqB));
  v_out := v_out || pg_temp.qa006b5_chk('E08', 'MB, C1', 'concessão retirada: B deixa de ver (sem email); a cliente vê sem_acesso e null',
    'antes MB:' || v_e1 || ' C1:sem_acesso/null MB:0 linhas', v_t);

  -- ---------------------------------------------------------------------------
  -- E09. Concessão pendente (novo convite de B) e depois recusada
  -- ---------------------------------------------------------------------------
  reset role;
  insert into public.consent_grants (client_id, office_id, status, consent_version, created_by)
  values (v_c1, v_b, 'pendente', v_ver, v_mb);
  perform pg_temp.qa006b5_act(v_mb);
  v_t := 'pendente:' || pg_temp.qa006b5_val(format(v_row, reqB));
  perform pg_temp.qa006b5_act(v_c1);
  execute format($s$update public.consent_grants set status = 'recusada' where client_id = %L and office_id = %L and status = 'pendente'$s$, v_c1, v_b);
  perform pg_temp.qa006b5_act(v_mb);
  v_t := v_t || ' recusada:' || pg_temp.qa006b5_val(format(v_row, reqB));
  reset role;
  v_t := v_t || ' estado:' || (select string_agg(status::text, ',' order by created_at) from public.consent_grants
                                where client_id = v_c1 and office_id = v_b);
  v_out := v_out || pg_temp.qa006b5_chk('E09', 'MB', 'concessão pendente e depois recusada: 0 linhas, sem email',
    'pendente:0 linhas recusada:0 linhas estado:retirada,recusada', v_t);

  -- ---------------------------------------------------------------------------
  -- E10. Reforço: perfil apagado com concessão ainda ativa (estado impossível,
  --      forçado como postgres com o trigger de integridade desligado SÓ neste
  --      UPDATE; desfeito no ROLLBACK)
  -- ---------------------------------------------------------------------------
  perform pg_temp.qa006b5_act(v_ma);
  v_t := 'antes:' || pg_temp.qa006b5_val(format(v_row, reqC3));
  reset role;
  alter table public.profiles disable trigger profiles_integrity;
  update public.profiles set deleted_at = now() where id = v_c3;
  alter table public.profiles enable trigger profiles_integrity;
  perform pg_temp.qa006b5_act(v_ma);
  v_t := v_t || ' apagado:' || pg_temp.qa006b5_val(format(v_row, reqC3));
  v_out := v_out || pg_temp.qa006b5_chk('E10', 'MA', 'reforço: perfil com deleted_at e concessão ativa: a linha vem, o email não',
    'antes:' || v_tag || '-c3@example.invalid apagado:null', v_t);

  -- ---------------------------------------------------------------------------
  -- E11. Conta em carência (pedido de apagamento real, 007a)
  -- ---------------------------------------------------------------------------
  perform pg_temp.qa006b5_act(v_ma);
  v_t := 'antes:' || pg_temp.qa006b5_val(format(v_row, reqC4));
  perform pg_temp.qa006b5_act(v_c4, s_c4, 60);
  select x.deletion_id into d_c4 from public.request_account_deletion(gen_random_uuid(), 'APAGAR', v_cv) x;
  if d_c4 is null then
    raise exception 'Preparação: pedido de apagamento de C4 não criado';
  end if;
  perform pg_temp.qa006b5_act(v_ma);
  v_t := v_t || ' carencia:' || pg_temp.qa006b5_val(format(v_row, reqC4));
  v_out := v_out || pg_temp.qa006b5_chk('E11', 'MA', 'conta em carência: o escritório deixa de ver o pedido (sem email)',
    'antes:' || v_tag || '-c4@example.invalid carencia:0 linhas', v_t);

  -- ---------------------------------------------------------------------------
  -- E12. Conta apagada (erase_account real, como a função de servidor)
  -- ---------------------------------------------------------------------------
  perform pg_temp.qa006b5_due(d_c4);
  perform pg_temp.qa006b5_act(null, null, null, 'service_role');
  select outcome into v_t from public.erase_account(d_c4);
  if v_t is distinct from 'completed' then
    raise exception 'Preparação: apagamento de C4 não concluiu (%)', v_t;
  end if;
  perform pg_temp.qa006b5_act(v_ma);
  v_t := 'apagada:' || pg_temp.qa006b5_val(format(v_row, reqC4));
  reset role;
  v_t := v_t || ' perfil_apagado:' || (select (deleted_at is not null)::text from public.profiles where id = v_c4);
  v_out := v_out || pg_temp.qa006b5_chk('E12', 'MA', 'conta apagada: 0 linhas, sem email',
    'apagada:0 linhas perfil_apagado:true', v_t);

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
    message = format(E'QA 006b5: %s PASS, %s FAIL (de %s linhas). Erro propositado: ROLLBACK feito, nada ficou gravado.\n%s',
                     v_pass, v_fail, cardinality(v_out), array_to_string(v_out, E'\n'));
end
$qa$;
