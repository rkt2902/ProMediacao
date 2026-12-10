-- =============================================================================
-- QA 006c1 Pedido público com qualidade e limites: matriz do servidor
-- Ficheiro : supabase/tests/006c1_isolation_matrix.sql
-- Data     : 2026-12-10
-- Spec     : docs/features/006-pedido-publico/02-spec-006c.md (stories 1, 2, 5,
--            6.2, 6.3; RPCs de 3, 4 e 6.1), contrato em 04-plan-006c.md
--            ("Contrato 006c1"), gate 2 (D6 A, D7 A e a decisão do lead sobre
--            o Bloquear pela ficha) em docs/decisions.md.
-- Requer   : todas as migrações até 20261211120000_006c1_quality_limits.
--
-- COMO CORRER (SQL Editor do Supabase, ou API de gestão, como postgres)
--   Colar o ficheiro inteiro e correr. TERMINA SEMPRE EM ERRO, de propósito: o
--   erro é o relatório ("QA 006c1: N PASS, N FAIL ...") e faz o ROLLBACK de
--   tudo (utilizadores, escritórios, pedidos, ofertas, contadores, marcas,
--   notificações, configuração e as auxiliares pg_temp.qa6c_*).
--
-- COMO SIMULA (igual à 006a/006b)
--   Papéis: set local role authenticated|anon|service_role + request.jwt.claims.
--   O tempo não passa dentro de uma transação (now() fixo): os pedidos são
--   "envelhecidos" como postgres com os triggers de guarda desligados SÓ nesses
--   UPDATE (ALTER TABLE ... DISABLE/ENABLE TRIGGER, desfeito pelo ROLLBACK;
--   segura as tabelas até ao fim do teste, alguns segundos). A tarefa
--   agendada e a retenção são chamadas diretamente (private.public_requests_tick
--   e private.public_requests_retention), duas vezes para provar que não
--   repetem nada. A tarefa corre sobre TODOS os pedidos da base: as verificações
--   olham só para os utilizadores e escritórios deste teste.
--   Configuração: fusíveis subidos no início (a matriz publica muitos pedidos na
--   mesma hora) e baixados só nos casos F e G; marca d'água do lote acertada.
--
-- Dados (novos, @example.invalid, nomes "qa6c-..."):
--   escritórios A (MA, MA2), B (MB), S (MS; suspenso no caso S), aderentes
--   Automóvel/Braga; D (MD) aderente Multirriscos/Lisboa; E (ME) não aderente.
--   Clientes C1 a C9 (C7 com concessão ativa de A antes de publicar: P3),
--   CR (registo aberto), ADM.
-- =============================================================================

do $qa$
declare
  v_tag   text := 'qa6c-' || substr(replace(gen_random_uuid()::text, '-', ''), 1, 10);
  v_ver   text;
  v_pub   text;
  v_terms text;
  v_notice text;
  v_today date;
  v_a uuid := gen_random_uuid();  v_b uuid := gen_random_uuid();  v_s uuid := gen_random_uuid();
  v_d uuid := gen_random_uuid();  v_e uuid := gen_random_uuid();
  v_ma uuid := gen_random_uuid(); v_ma2 uuid := gen_random_uuid(); v_mb uuid := gen_random_uuid();
  v_ms uuid := gen_random_uuid(); v_md uuid := gen_random_uuid();  v_me uuid := gen_random_uuid();
  v_c1 uuid := gen_random_uuid(); v_c2 uuid := gen_random_uuid();  v_c3 uuid := gen_random_uuid();
  v_c4 uuid := gen_random_uuid(); v_c5 uuid := gen_random_uuid();  v_c6 uuid := gen_random_uuid();
  v_c7 uuid := gen_random_uuid(); v_c8 uuid := gen_random_uuid();  v_c9 uuid := gen_random_uuid();
  v_cr uuid := gen_random_uuid(); v_adm uuid := gen_random_uuid();
  v_auto  jsonb := '{"district":"braga","age":"40_49","licence_years":"5_9","vehicle":"renault_clio","plate_year":"2015_2016","fuel":"gasoleo","use":"particular","garage":"nao","claims":"um","cover":"rc"}';
  v_tplo  text := 'select * from public.create_public_request_offer(%L::uuid, %L::uuid, %L, %L, %L::numeric, %L::numeric, %L::text[], %L, %L::integer, %L)';
  r1 uuid; r2 uuid; r3 uuid; r4 uuid; r5 uuid; r6 uuid; r7 uuid; r8 uuid; r9 uuid; r9b uuid;
  oA1 uuid; oB1 uuid; oS1 uuid; oA3 uuid; oB3 uuid; oA4 uuid; oS4 uuid; oA5 uuid; oA9 uuid;
  reqA3 uuid; reqS4 uuid; v_blk uuid; v_blk9 uuid;
  v_snap  text;
  v_snap2 text;
  v_out   text[] := '{}';
  v_t     text;
  v_t2    text;
  v_n     int;
  v_n2    int;
  v_pass  int; v_fail int;
begin
  -- ---------------------------------------------------------------------------
  -- 0. Auxiliares temporárias (desaparecem no ROLLBACK)
  -- ---------------------------------------------------------------------------
  execute $f$
    create function pg_temp.qa6c_act(p_uid uuid) returns void language plpgsql as $b$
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
    create function pg_temp.qa6c_err(p_sql text) returns text language plpgsql as $b$
    declare v_d text;
    begin
      execute p_sql;
      return 'ok';
    exception when others then
      get stacked diagnostics v_d = pg_exception_detail;
      return sqlerrm || '/' || sqlstate || coalesce('/' || nullif(v_d, ''), '');
    end $b$ $f$;
  execute $f$
    create function pg_temp.qa6c_val(p_sql text) returns text language plpgsql as $b$
    declare v text;
    begin
      execute p_sql into v;
      return coalesce(v, 'null');
    exception when others then
      return 'ERR:' || sqlerrm;
    end $b$ $f$;
  execute $f$
    create function pg_temp.qa6c_chk(p_id text, p_who text, p_desc text, p_exp text, p_got text) returns text
    language sql as $b$
      select format('%s | %s | %s | %s | esperado: %s | obtido: %s',
                    case when p_exp = p_got then 'PASS' else 'FAIL' end, p_id, p_who, p_desc, p_exp, p_got)
    $b$ $f$;
  -- Notificações de um utilizador de um tipo: "n:título|título"
  execute $f$
    create function pg_temp.qa6c_n(p_uid uuid, p_kind text) returns text language sql as $b$
      select count(*) || coalesce(':' || string_agg(n.title, '|' order by n.created_at, n.title), '')
      from public.notifications n where n.recipient_id = p_uid and n.kind = p_kind
    $b$ $f$;
  -- Envelhece um pedido (e as suas ofertas, escolhas e leituras), como postgres
  execute $f$
    create function pg_temp.qa6c_shift(p_pr uuid, p_iv interval) returns void language plpgsql as $b$
    begin
      reset role;
      alter table public.public_requests disable trigger public_requests_guard;
      update public.public_requests set published_at = published_at - p_iv, open_until = open_until - p_iv,
                                        cancelled_at = cancelled_at - p_iv where id = p_pr;
      alter table public.public_requests enable trigger public_requests_guard;
      alter table public.public_request_offers disable trigger public_request_offers_guard;
      update public.public_request_offers set created_at = created_at - p_iv where public_request_id = p_pr;
      alter table public.public_request_offers enable trigger public_request_offers_guard;
      alter table public.public_request_choices disable trigger public_request_choices_guard;
      update public.public_request_choices set chosen_at = chosen_at - p_iv where public_request_id = p_pr;
      alter table public.public_request_choices enable trigger public_request_choices_guard;
      alter table public.public_request_views disable trigger public_request_views_no_update;
      update public.public_request_views set viewed_at = viewed_at - p_iv where public_request_id = p_pr;
      alter table public.public_request_views enable trigger public_request_views_no_update;
    end $b$ $f$;
  -- Leituras de um escritório recuadas (duração "resumo aberto até oferta")
  execute $f$
    create function pg_temp.qa6c_views_back(p_office uuid, p_iv interval) returns void language plpgsql as $b$
    begin
      reset role;
      alter table public.public_request_views disable trigger public_request_views_no_update;
      update public.public_request_views set viewed_at = viewed_at - p_iv where office_id = p_office;
      alter table public.public_request_views enable trigger public_request_views_no_update;
    end $b$ $f$;
  -- Soma dos contadores (para provar que retenção e apagamento não os mexem)
  execute $f$
    create function pg_temp.qa6c_snap() returns text language sql as $b$
      select coalesce(string_agg(format('%s=%s', e, n), ',' order by e), '') || ' dur=' ||
             (select count(*) from public.public_request_offer_durations)
      from (select event e, sum(n) n from public.public_request_counters group by event) z
    $b$ $f$;
  execute $f$
    create function pg_temp.qa6c_cnt(p_event text, p_office uuid) returns integer language sql as $b$
      select coalesce(sum(n), 0)::integer from public.public_request_counters
      where event = p_event and (p_office is null or office_id = p_office)
    $b$ $f$;

  -- ---------------------------------------------------------------------------
  -- 1. Preparação (como postgres)
  -- ---------------------------------------------------------------------------
  perform set_config('request.jwt.claims', '', true);
  perform set_config('request.jwt.claim.sub', '', true);
  if to_regclass('private.public_request_ops_config') is null then
    raise exception 'Preparação: migração 006c1 por aplicar';
  end if;
  v_ver    := public.current_consent_version();
  v_pub    := private.pr_text_version('publicacao');
  v_terms  := private.pr_text_version('termos_escritorio');
  v_notice := private.pr_text_version('aviso_privacidade');
  v_today  := private.pr_today();
  update private.public_request_ops_config
     set fuse_publish_per_hour = 100000, fuse_register_per_hour = 100000,
         notify_office_suspension = true, notify_client_offer_unavailable = true
   where id;
  update private.public_request_digest_state set digested_until = date_trunc('hour', now()) where id;

  insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at,
                          raw_app_meta_data, raw_user_meta_data, created_at, updated_at, is_sso_user, is_anonymous,
                          last_sign_in_at)
  select u.id, '00000000-0000-0000-0000-000000000000'::uuid, 'authenticated', 'authenticated',
         v_tag || '-' || u.k || '@example.invalid', '', now(),
         '{"provider":"email","providers":["email"]}'::jsonb, '{}'::jsonb, now(), now(), false, false,
         case when u.k = 'cr' then null else now() end
  from (values (v_ma, 'ma'), (v_ma2, 'ma2'), (v_mb, 'mb'), (v_ms, 'ms'), (v_md, 'md'), (v_me, 'me'),
               (v_c1, 'c1'), (v_c2, 'c2'), (v_c3, 'c3'), (v_c4, 'c4'), (v_c5, 'c5'), (v_c6, 'c6'),
               (v_c7, 'c7'), (v_c8, 'c8'), (v_c9, 'c9'), (v_cr, 'cr'), (v_adm, 'adm')) as u(id, k);
  insert into public.profiles (id, role, full_name, email)
  select u.id, u.r::public.app_role, v_tag || ' ' || upper(u.k), v_tag || '-' || u.k || '@example.invalid'
  from (values (v_ma, 'ma', 'mediador'), (v_ma2, 'ma2', 'mediador'), (v_mb, 'mb', 'mediador'),
               (v_ms, 'ms', 'mediador'), (v_md, 'md', 'mediador'), (v_me, 'me', 'mediador'),
               (v_c1, 'c1', 'cliente'), (v_c2, 'c2', 'cliente'), (v_c3, 'c3', 'cliente'), (v_c4, 'c4', 'cliente'),
               (v_c5, 'c5', 'cliente'), (v_c6, 'c6', 'cliente'), (v_c7, 'c7', 'cliente'), (v_c8, 'c8', 'cliente'),
               (v_c9, 'c9', 'cliente'), (v_adm, 'adm', 'admin')) as u(id, k, r);
  insert into public.offices (id, name) values
    (v_a, v_tag || ' A'), (v_b, v_tag || ' B'), (v_s, v_tag || ' S'), (v_d, v_tag || ' D'), (v_e, v_tag || ' E');
  insert into public.office_members (user_id, office_id) values
    (v_ma, v_a), (v_ma2, v_a), (v_mb, v_b), (v_ms, v_s), (v_md, v_d), (v_me, v_e);
  insert into public.consent_grants (client_id, office_id, status, consent_version, created_by)
  values (v_c7, v_a, 'ativa', v_ver, v_ma);

  perform pg_temp.qa6c_act(v_ma);
  perform 1 from public.save_office_public_settings('braga', '407100001', array['automovel'], array['braga'], v_terms);
  perform pg_temp.qa6c_act(v_mb);
  perform 1 from public.save_office_public_settings('braga', '407100002', array['automovel'], array['braga'], v_terms);
  perform pg_temp.qa6c_act(v_ms);
  perform 1 from public.save_office_public_settings('braga', '407100003', array['automovel'], array['braga'], v_terms);
  perform pg_temp.qa6c_act(v_md);
  perform 1 from public.save_office_public_settings('lisboa', '407100004', array['multirriscos_habitacao'], array['lisboa'], v_terms);

  -- ---------------------------------------------------------------------------
  -- 2. Segurança (Z)
  -- ---------------------------------------------------------------------------
  reset role;
  select string_agg(format('%s:%s%s%s%s', p.proname, has_function_privilege('anon', p.oid, 'execute')::int,
                           has_function_privilege('authenticated', p.oid, 'execute')::int, p.prosecdef::int,
                           (p.proconfig = array['search_path=""'])::int), ',' order by p.proname)
    into v_t
  from pg_proc p join pg_namespace n on n.oid = p.pronamespace
  where n.nspname = 'public' and p.proname in ('get_office_public_stats', 'get_office_public_suspension',
    'get_client_block', 'block_client', 'unblock_client', 'admin_suspend_office_public_requests',
    'admin_reactivate_office_public_requests', 'admin_public_request_overview', 'admin_public_request_breakdown',
    'admin_public_request_offices');
  v_out := v_out || pg_temp.qa6c_chk('Z01', 'servidor', 'RPCs novas: 1 assinatura cada, anon sem EXECUTE, authenticated com, SECURITY DEFINER e search_path vazio',
    'admin_public_request_breakdown:0111,admin_public_request_offices:0111,admin_public_request_overview:0111,admin_reactivate_office_public_requests:0111,admin_suspend_office_public_requests:0111,block_client:0111,get_client_block:0111,get_office_public_stats:0111,get_office_public_suspension:0111,unblock_client:0111', v_t);

  select count(*) into v_n
  from pg_proc p join pg_namespace n on n.oid = p.pronamespace
  where n.nspname = 'private'
    and p.proname in ('pr_day', 'pr_count', 'pr_period_since', 'pr_alert_admins', 'pr_task_failed',
                      'pr_retention_active', 'pr_office_mediators', 'pr_office_confirm_totals', 'pr_admin_suspension',
                      'pr_date_pt', 'pr_office_pending_offers', 'pr_notify_offer_unavailable', 'pr_client_blocked',
                      'pr_client_blocked_any', 'trg_pr_counters_requests', 'trg_pr_counters_offers',
                      'trg_pr_counters_choices', 'trg_pr_counters_limits', 'public_requests_tick',
                      'public_requests_retention')
    and (has_function_privilege('anon', p.oid, 'execute') or has_function_privilege('authenticated', p.oid, 'execute'));
  v_t := v_n || ' ' || has_function_privilege('authenticated', 'public.claim_register_slot(text, text)', 'execute')
      || ' ' || has_function_privilege('service_role', 'public.claim_register_slot(text, text)', 'execute')
      || ' ' || (select count(*) from cron.job where jobname in ('public-requests-tick', 'public-requests-retention') and active);
  v_out := v_out || pg_temp.qa6c_chk('Z02', 'servidor', 'funções privadas novas fechadas à app; claim_register_slot só service role; 2 tarefas agendadas ativas',
    '0 false true 2', v_t);

  perform pg_temp.qa6c_act(v_ma);
  v_t := pg_temp.qa6c_err('select count(*) from public.public_request_counters')
      || ' ' || pg_temp.qa6c_err('select count(*) from public.public_request_offer_durations')
      || ' ' || pg_temp.qa6c_err('select count(*) from private.public_request_marks');
  perform pg_temp.qa6c_act(null);
  v_t := v_t || ' anon:' || pg_temp.qa6c_err('select * from public.get_office_public_stats()')
      || ' ' || pg_temp.qa6c_err('select * from public.admin_public_request_overview()');
  v_out := v_out || pg_temp.qa6c_chk('Z03', 'MA, anónimo', 'contadores, durações e marcas fechados à app; anónimo sem as RPCs',
    'permission denied for table public_request_counters/42501 permission denied for table public_request_offer_durations/42501 permission denied for table public_request_marks/42501 anon:permission denied for function get_office_public_stats/42501 permission denied for function admin_public_request_overview/42501', v_t);

  -- ---------------------------------------------------------------------------
  -- 3. Publicar, ofertas, escolhas e contadores (A; stories 2.2, 3)
  -- ---------------------------------------------------------------------------
  reset role;
  v_snap := pg_temp.qa6c_cnt('published', null)::text;
  perform pg_temp.qa6c_act(v_c1);
  select x.public_request_id into r1 from public.publish_public_request(gen_random_uuid(), 'automovel', v_auto, v_pub) x;
  perform pg_temp.qa6c_act(v_c2);
  select x.public_request_id into r2 from public.publish_public_request(gen_random_uuid(), 'automovel', v_auto, v_pub) x;
  perform pg_temp.qa6c_act(v_c3);
  select x.public_request_id into r3 from public.publish_public_request(gen_random_uuid(), 'automovel', v_auto, v_pub) x;
  perform pg_temp.qa6c_act(v_c4);
  select x.public_request_id into r4 from public.publish_public_request(gen_random_uuid(), 'automovel', v_auto, v_pub) x;
  perform pg_temp.qa6c_act(v_c5);
  select x.public_request_id into r5 from public.publish_public_request(gen_random_uuid(), 'automovel', v_auto, v_pub) x;

  -- A abre os resumos 10 minutos antes de dar a oferta (durações); B e S não abrem
  perform pg_temp.qa6c_act(v_ma);
  perform 1 from public.list_public_requests();
  perform pg_temp.qa6c_views_back(v_a, interval '10 minutes');
  perform pg_temp.qa6c_act(v_ma);
  select x.offer_id into oA1 from public.create_public_request_offer(gen_random_uuid(), r1, 'axa', null, 400, 450, array['rc'], 'fixa_300', 15, null) x;
  select x.offer_id into oA3 from public.create_public_request_offer(gen_random_uuid(), r3, 'axa', null, 400, 450, array['rc'], 'fixa_300', 15, null) x;
  select x.offer_id into oA4 from public.create_public_request_offer(gen_random_uuid(), r4, 'axa', null, 400, 450, array['rc'], 'fixa_300', 15, null) x;
  select x.offer_id into oA5 from public.create_public_request_offer(gen_random_uuid(), r5, 'axa', null, 400, 450, array['rc'], 'fixa_300', 15, null) x;
  perform pg_temp.qa6c_act(v_mb);
  select x.offer_id into oB1 from public.create_public_request_offer(gen_random_uuid(), r1, 'axa', null, 400, 450, array['rc'], 'fixa_300', 15, null) x;
  select x.offer_id into oB3 from public.create_public_request_offer(gen_random_uuid(), r3, 'axa', null, 400, 450, array['rc'], 'fixa_300', 15, null) x;
  perform pg_temp.qa6c_act(v_ms);
  select x.offer_id into oS1 from public.create_public_request_offer(gen_random_uuid(), r1, 'axa', null, 400, 450, array['rc'], 'fixa_300', 15, null) x;
  select x.offer_id into oS4 from public.create_public_request_offer(gen_random_uuid(), r4, 'axa', null, 400, 450, array['rc'], 'fixa_300', 15, null) x;

  perform pg_temp.qa6c_act(v_c3);
  select x.request_id into reqA3 from public.choose_public_request_offer(gen_random_uuid(), oA3, v_ver, null) x;
  perform pg_temp.qa6c_act(v_c4);
  select x.request_id into reqS4 from public.choose_public_request_offer(gen_random_uuid(), oS4, v_ver, null) x;
  perform pg_temp.qa6c_act(v_ma);
  perform 1 from public.confirm_public_request_premium(reqA3, 500, 'agravamento_seguradora');

  reset role;
  v_t := format('pub+%s A:%s/%s/%s/%s B:%s/%s S:%s/%s dur A=%s B=%s',
                pg_temp.qa6c_cnt('published', null) - v_snap::int,
                pg_temp.qa6c_cnt('offer', v_a), pg_temp.qa6c_cnt('chosen', v_a), pg_temp.qa6c_cnt('confirmed_above', v_a),
                pg_temp.qa6c_cnt('confirmed_within', v_a), pg_temp.qa6c_cnt('offer', v_b), pg_temp.qa6c_cnt('chosen', v_b),
                pg_temp.qa6c_cnt('offer', v_s), pg_temp.qa6c_cnt('chosen', v_s),
                (select string_agg(seconds::text, '/' order by seconds) from public.public_request_offer_durations where office_id = v_a),
                (select count(*) from public.public_request_offer_durations where office_id = v_b));
  v_t := v_t || ' sem_ids=' || (select count(*) from information_schema.columns
                                where table_schema = 'public' and table_name in ('public_request_counters', 'public_request_offer_durations')
                                  and column_name in ('client_id', 'public_request_id', 'offer_id', 'request_id', 'user_id'));
  v_out := v_out || pg_temp.qa6c_chk('A01', 'servidor', 'contadores gravados no evento (publicar, oferta, escolha, confirmação acima) e durações por escritório; sem colunas de cliente ou pedido',
    'pub+5 A:4/1/1/0 B:2/0 S:2/1 dur A=600/600/600/600 B=0 sem_ids=0', v_t);

  perform pg_temp.qa6c_act(v_ma);
  select string_agg(format('%s:%s-%s:%s/%s/%s/%s/%s/%s/%s', x.period, x.since = v_today - case x.period when '7d' then 6 when '30d' then 29 end,
                           x.until = v_today, x.offers, x.chosen, x.confirmed, x.confirmed_above,
                           coalesce(x.median_offer_seconds::text, '-'), x.timed_offers, x.offers_all), ' ' order by x.period)
    into v_t
  from (select * from public.get_office_public_stats('7d') union all select * from public.get_office_public_stats('30d')
        union all select * from public.get_office_public_stats('all')) x;
  perform pg_temp.qa6c_act(v_mb);
  select v_t || ' MB:' || format('%s/%s/%s/%s', x.offers, coalesce(x.median_offer_seconds::text, '-'), x.timed_offers, x.offers_all)
    into v_t from public.get_office_public_stats() x;
  perform pg_temp.qa6c_act(v_md);
  select v_t || ' MD:' || format('%s/%s', x.offers, x.offers_all) into v_t from public.get_office_public_stats() x;
  perform pg_temp.qa6c_act(v_me);
  v_t := v_t || ' ME:' || pg_temp.qa6c_val('select count(*) from public.get_office_public_stats()');
  perform pg_temp.qa6c_act(v_c1);
  v_t := v_t || ' C1:' || pg_temp.qa6c_val('select count(*) from public.get_office_public_stats()');
  perform pg_temp.qa6c_act(v_adm);
  v_t := v_t || ' ADM:' || pg_temp.qa6c_val('select count(*) from public.get_office_public_stats()');
  perform pg_temp.qa6c_act(v_ma);
  v_t := v_t || ' ' || pg_temp.qa6c_err('select * from public.get_office_public_stats(''90d'')');
  v_out := v_out || pg_temp.qa6c_chk('A02', 'MA, MB, MD, ME, C1, ADM', 'Os meus números: só o próprio escritório, 3 períodos com o intervalo, mediana em segundos, "nunca deu ofertas" (offers_all = 0) distinto de zero no período; não mediadores 0 linhas (mediador sem adesão: zeros); período inválido',
    '30d:t-t:4/1/1/1/600/4/4 7d:t-t:4/1/1/1/600/4/4 all:-t:4/1/1/1/600/4/4 MB:2/-/0/2 MD:0/0 ME:1 C1:0 ADM:0 invalid_input/22023/period', v_t);

  -- ---------------------------------------------------------------------------
  -- 4. Suspender (S; stories 4.2, D2 B, D6 A, D7 A)
  -- ---------------------------------------------------------------------------
  perform pg_temp.qa6c_act(v_ma);
  v_t := pg_temp.qa6c_err(format('select * from public.admin_suspend_office_public_requests(%L)', v_s));
  perform pg_temp.qa6c_act(v_c1);
  v_t := v_t || ' ' || pg_temp.qa6c_err(format('select * from public.admin_suspend_office_public_requests(%L)', v_s));
  perform pg_temp.qa6c_act(v_adm);
  v_t := v_t || ' ' || pg_temp.qa6c_err(format('select * from public.admin_suspend_office_public_requests(%L)', v_e))
      || ' ' || pg_temp.qa6c_err(format('select * from public.admin_reactivate_office_public_requests(%L)', gen_random_uuid()));
  reset role;
  v_t := v_t || ' susp=' || (select count(*) from public.public_request_office_settings where office_id = v_s and suspended_at is not null);
  v_out := v_out || pg_temp.qa6c_chk('S01', 'MA, C1, ADM', 'só o admin suspende; escritório sem adesão ou inexistente',
    'not_authorized/42501 not_authorized/42501 office_not_found/P0002 office_not_found/P0002 susp=0', v_t);

  perform pg_temp.qa6c_act(v_adm);
  select format('%s/%s/%s/%s', x.suspended, x.suspended_at = now(), x.pending_offers, x.replayed)
    into v_t from public.admin_suspend_office_public_requests(v_s) x;
  select v_t || ' ' || format('%s/%s/%s', x.suspended, x.pending_offers, x.replayed)
    into v_t from public.admin_suspend_office_public_requests(v_s) x;
  reset role;
  v_t := v_t || ' audit=' || (select count(*) from public.public_request_audit where office_id = v_s and action = 'office_suspended' and actor_id = v_adm)
      || ' MS=' || pg_temp.qa6c_n(v_ms, 'pedidos_publicos_suspensos') || ' MA=' || pg_temp.qa6c_n(v_ma, 'pedidos_publicos_suspensos')
      || ' C1=' || pg_temp.qa6c_n(v_c1, 'pedido_publico_oferta_indisponivel')
      || ' obj=' || (select count(*) from public.notifications where recipient_id = v_c1 and kind = 'pedido_publico_oferta_indisponivel'
                     and object_type = 'public_request' and object_id = r1 and position(v_tag in title || coalesce(body, '')) = 0)
      || ' C4=' || pg_temp.qa6c_n(v_c4, 'pedido_publico_oferta_indisponivel');
  v_out := v_out || pg_temp.qa6c_chk('S02', 'ADM, MS, C1, C4', 'suspender: 1 oferta por escolher; repetir sem efeitos; auditado; D6 aos mediadores de S; D7 só à cliente com oferta por escolher (sem escritório), não à que já escolheu',
    't/t/1/f t/1/t audit=1 MS=1:A receção de pedidos públicos foi suspensa pela administração MA=0 C1=1:Uma oferta deixou de estar disponível: Automóvel obj=1 C4=0', v_t);

  perform pg_temp.qa6c_act(v_c1);
  select string_agg(format('%s:%s', right(x.office_name, 1), x.status), ',' order by right(x.office_name, 1))
    into v_t from public.list_my_public_request_offers(r1) x;
  perform pg_temp.qa6c_act(v_ms);
  v_t := v_t || ' MS:' || pg_temp.qa6c_val('select count(*) from public.list_public_requests()')
      || ' ' || pg_temp.qa6c_val('select suspended || ''/'' || (suspended_at = now()) from public.get_office_public_suspension()')
      || ' ' || pg_temp.qa6c_err(format(v_tplo, gen_random_uuid(), r2, 'axa', null, 400, 450, '{rc}', 'fixa_300', 15, null))
      || ' ' || pg_temp.qa6c_err(format('select * from public.save_office_public_settings(%L, %L, %L::text[], %L::text[], %L)',
                                         'braga', '407100003', '{automovel}', '{braga}', v_terms));
  perform pg_temp.qa6c_act(v_ma);
  v_t := v_t || ' MA:' || pg_temp.qa6c_val('select suspended::text from public.get_office_public_suspension()');
  perform pg_temp.qa6c_act(v_me);
  v_t := v_t || ' ME:' || pg_temp.qa6c_val('select count(*) from public.get_office_public_suspension()');
  v_out := v_out || pg_temp.qa6c_chk('S03', 'C1, MS, MA, ME', 'suspenso: a oferta de S fica "Já não disponível"; S não vê, não dá ofertas, não religa; o estado da suspensão só para o próprio escritório',
    'A:disponivel,B:disponivel,S:indisponivel MS:0 true/true offers_closed/55000 office_suspended/42501 MA:false ME:0', v_t);

  -- ---------------------------------------------------------------------------
  -- 5. Tarefa agendada, 1.ª corrida (T; stories 1.1, 1.3, 1.6)
  -- ---------------------------------------------------------------------------
  -- Lote: janela com 2 horas completas; r6 (C6) e r7 (C7, A excluído por P3)
  -- publicados há 90 minutos. Escolha de C4 (S) no último dia para confirmar.
  perform pg_temp.qa6c_act(v_c6);
  select x.public_request_id into r6 from public.publish_public_request(gen_random_uuid(), 'automovel', v_auto, v_pub) x;
  perform pg_temp.qa6c_act(v_c7);
  select x.public_request_id into r7 from public.publish_public_request(gen_random_uuid(), 'automovel', v_auto, v_pub) x;
  perform pg_temp.qa6c_shift(r6, interval '90 minutes');
  perform pg_temp.qa6c_shift(r7, interval '90 minutes');
  update private.public_request_digest_state set digested_until = date_trunc('hour', now()) - interval '2 hours' where id;
  alter table public.public_request_choices disable trigger public_request_choices_guard;
  update public.public_request_choices set confirm_until = v_today where public_request_id = r4;
  alter table public.public_request_choices enable trigger public_request_choices_guard;

  perform private.public_requests_tick();
  v_t := 'C1=' || pg_temp.qa6c_n(v_c1, 'pedido_publico_fechado')
      || ' C3=' || pg_temp.qa6c_n(v_c3, 'pedido_publico_fechado') || ' C2=' || pg_temp.qa6c_n(v_c2, 'pedido_publico_sem_ofertas')
      || ' marcas=' || (select string_agg(format('%s:%s', case p.id when r1 then 'r1' when r3 then 'r3' when r4 then 'r4' else '?' end, k.result), ',' order by case p.id when r1 then 1 when r3 then 3 else 4 end)
                        from private.public_request_marks k join public.public_requests p on p.id = k.public_request_id
                        where k.kind = 'offers_closed' and p.id in (r1, r2, r3, r4, r5, r6, r7));
  v_out := v_out || pg_temp.qa6c_chk('T01', 'C1, C2, C3', 'fecho pela 3.ª oferta: 1 aviso à cliente com o número de ofertas; escolhidos marcados sem aviso; abertos intactos',
    'C1=1:Pedido público fechado, com 3 ofertas: Automóvel C3=0 C2=0 marcas=r1:para_escolher,r3:confirmado,r4:escolhido', v_t);

  v_t := 'MS=' || pg_temp.qa6c_n(v_ms, 'lembrete_confirmacao') || ' MA=' || pg_temp.qa6c_n(v_ma, 'lembrete_confirmacao')
      || ' obj=' || (select count(*) from public.notifications where recipient_id = v_ms and kind = 'lembrete_confirmacao'
                     and object_type = 'request' and object_id = reqS4);
  v_out := v_out || pg_temp.qa6c_chk('T02', 'MS, MA', 'escolha por confirmar no último dia útil: 1 lembrete aos mediadores do escritório escolhido (também suspenso), com o prazo, sem valores nem nome',
    format('MS=1:Pedido por confirmar até %s: Automóvel, Braga MA=0 obj=1', private.pr_date_pt(v_today)), v_t);

  v_t := 'MA=' || pg_temp.qa6c_n(v_ma, 'pedidos_publicos_novos') || ' MA2=' || pg_temp.qa6c_n(v_ma2, 'pedidos_publicos_novos')
      || ' MB=' || pg_temp.qa6c_n(v_mb, 'pedidos_publicos_novos') || ' MS=' || pg_temp.qa6c_n(v_ms, 'pedidos_publicos_novos')
      || ' MD=' || pg_temp.qa6c_n(v_md, 'pedidos_publicos_novos') || ' ME=' || pg_temp.qa6c_n(v_me, 'pedidos_publicos_novos')
      || ' imediata=' || (select count(*) from public.notifications where recipient_id in (v_ma, v_mb, v_ms) and kind = 'pedido_publico')
      || ' marca=' || ((select digested_until from private.public_request_digest_state where id) = date_trunc('hour', now()));
  v_out := v_out || pg_temp.qa6c_chk('T03', 'MA, MA2, MB, MS, MD, ME', 'lote horário (D1 B): 1 aviso por mediador com a contagem das horas completas; P3 e suspensão excluem; sem aviso imediato; marca d''água avança',
    'MA=1:1 novo pedido público nos seus tipos e distritos MA2=1:1 novo pedido público nos seus tipos e distritos MB=1:2 novos pedidos públicos nos seus tipos e distritos MS=0 MD=0 ME=0 imediata=0 marca=true', v_t);

  select count(*) into v_n from public.notifications where recipient_id in (v_ma, v_ma2, v_mb, v_ms, v_md, v_me, v_c1, v_c2, v_c3, v_c4, v_c5, v_c6, v_c7);
  perform private.public_requests_tick();
  perform private.public_requests_tick();
  select count(*) into v_n2 from public.notifications where recipient_id in (v_ma, v_ma2, v_mb, v_ms, v_md, v_me, v_c1, v_c2, v_c3, v_c4, v_c5, v_c6, v_c7);
  v_t := format('novas=%s', v_n2 - v_n) || ' log=' || (select count(*) from private.public_request_task_log where job = 'tick' and ok and ran_at = now());
  v_out := v_out || pg_temp.qa6c_chk('T04', 'servidor', 'idempotente: mais 2 corridas não repetem avisos; cada corrida registada',
    'novas=0 log=3', v_t);

  -- Escolha em curso segue com o escritório suspenso; reativar
  perform pg_temp.qa6c_act(v_ms);
  v_t := pg_temp.qa6c_err(format('select * from public.confirm_public_request_premium(%L, 420, null)', reqS4));
  perform pg_temp.qa6c_act(v_adm);
  select v_t || ' ' || format('%s/%s/%s', x.suspended, x.pending_offers, x.replayed)
    into v_t from public.admin_reactivate_office_public_requests(v_s) x;
  select v_t || ' ' || format('%s/%s', x.suspended, x.replayed) into v_t from public.admin_reactivate_office_public_requests(v_s) x;
  reset role;
  v_t := v_t || ' audit=' || (select count(*) from public.public_request_audit where office_id = v_s and action = 'office_reactivated')
      || ' MS=' || pg_temp.qa6c_n(v_ms, 'pedidos_publicos_reativados')
      || ' C1=' || (select count(*) from public.notifications where recipient_id = v_c1 and kind = 'pedido_publico_oferta_indisponivel');
  perform pg_temp.qa6c_act(v_c1);
  select v_t || ' ' || string_agg(format('%s:%s', right(x.office_name, 1), x.status), ',' order by right(x.office_name, 1))
    into v_t from public.list_my_public_request_offers(r1) x;
  v_out := v_out || pg_temp.qa6c_chk('S04', 'MS, ADM, C1', 'suspenso confirma a escolha em curso; reativar (repetir sem efeitos), auditado, D6 aos mediadores; a oferta volta a disponível (regra da 006b), sem novo aviso à cliente',
    'ok f/1/f f/t audit=1 MS=1:A receção de pedidos públicos foi reativada pela administração C1=1 A:disponivel,B:disponivel,S:disponivel', v_t);

  -- ---------------------------------------------------------------------------
  -- 6. Bloqueios: resumo + ficha na mesma pessoa (B; 6.1, 6.2, decisão 2)
  -- ---------------------------------------------------------------------------
  perform pg_temp.qa6c_act(v_mb);
  select x.block_id into v_blk from public.block_public_request_client(r6) x;
  reset role;
  insert into public.consent_grants (client_id, office_id, status, consent_version, created_by)
  values (v_c6, v_b, 'ativa', v_ver, v_mb);
  perform pg_temp.qa6c_act(v_mb);
  select format('%s/%s', x.blocked, coalesce(x.blocked_at::text, '-')) into v_t from public.get_client_block(v_c6) x;
  select v_t || ' ' || format('%s/%s/%s', x.blocked, x.blocked_at = now(), x.replayed) into v_t from public.block_client(v_c6) x;
  select v_t || ' ' || format('%s/%s', x.blocked, x.blocked_at = now()) into v_t from public.get_client_block(v_c6) x;
  reset role;
  v_t := v_t || ' linhas=' || (select format('%s/%s/%s', count(*), bool_and(from_resumo), bool_and(from_ficha))
                               from public.office_client_blocks where office_id = v_b and client_id = v_c6);
  perform pg_temp.qa6c_act(v_mb);
  select v_t || ' ' || format('%s/%s', x.blocked, x.replayed) into v_t from public.unblock_client(v_c6) x;
  select v_t || ' ' || format('%s/%s/%s', x.blocked, x.unblocked_at is null, x.replayed) into v_t from public.unblock_client(v_c6) x;
  select v_t || ' ' || format('%s', x.blocked) into v_t from public.get_client_block(v_c6) x;
  v_t := v_t || ' lista=' || pg_temp.qa6c_val(format('select count(*) from public.list_public_request_blocks() where block_id = %L', v_blk));
  reset role;
  v_t := v_t || ' ativo=' || (select format('%s/%s', from_resumo, from_ficha) from public.office_client_blocks
                              where office_id = v_b and client_id = v_c6 and unblocked_at is null);
  v_out := v_out || pg_temp.qa6c_chk('B01', 'MB', 'bloqueado pelo resumo: a ficha não o mostra; Bloquear junta-se (resposta de bloqueio novo, 1 linha); Desbloquear na ficha só desfaz a ficha; sem bloqueio pela ficha responde igual (replayed)',
    'f/- t/t/f t/t linhas=1/t/t f/f f/t/t f lista=1 ativo=t/f', v_t);

  -- C9: o Bloquear pela ficha só vale para pedidos publicados depois (lead, 6.2)
  perform pg_temp.qa6c_act(v_c9);
  select x.public_request_id into r9 from public.publish_public_request(gen_random_uuid(), 'automovel', v_auto, v_pub) x;
  perform pg_temp.qa6c_act(v_ma);
  select x.offer_id into oA9 from public.create_public_request_offer(gen_random_uuid(), r9, 'axa', null, 400, 450, array['rc'], 'fixa_300', 15, null) x;
  perform pg_temp.qa6c_act(v_mb);
  v_t := pg_temp.qa6c_err(format('select * from public.block_client(%L)', v_c9))
      || ' ' || pg_temp.qa6c_val(format('select count(*) from public.get_client_block(%L)', v_c9));
  reset role;
  insert into public.consent_grants (client_id, office_id, status, consent_version, created_by)
  values (v_c9, v_a, 'ativa', v_ver, v_ma);
  perform pg_temp.qa6c_act(v_ma);
  select v_t || ' ' || format('%s', x.blocked) into v_t from public.get_client_block(v_c9) x;
  select v_t || ' ' || format('%s/%s', x.blocked, x.replayed) into v_t from public.block_client(v_c9) x;
  select v_t || ' ' || format('%s/%s', x.blocked, x.replayed) into v_t from public.block_client(v_c9) x;
  v_out := v_out || pg_temp.qa6c_chk('B02', 'MB, MA', 'Bloquear pela ficha precisa de concessão ativa (sem ela: client_not_found e 0 linhas); repetir',
    'client_not_found/P0002 0 f t/f t/t', v_t);

  perform pg_temp.qa6c_act(v_ma);
  v_t := pg_temp.qa6c_val(format('select count(*) from public.list_public_requests() where public_request_id = %L', r9))
      || ' ' || pg_temp.qa6c_val(format('select count(*) from public.my_office_offer_ids(array[%L]::uuid[])', r9))
      || ' ' || pg_temp.qa6c_val(format('select status from public.get_my_office_offer(%L)', r9));
  perform pg_temp.qa6c_act(v_c9);
  select v_t || ' C9:' || string_agg(format('%s:%s', right(x.office_name, 1), x.status), ',' order by right(x.office_name, 1))
    into v_t from public.list_my_public_request_offers(r9) x;
  v_t := v_t || ' ' || pg_temp.qa6c_err(format('select * from public.create_client_requests(%L::uuid, array[%L]::uuid[], array[%L]::text[], null)',
                                               gen_random_uuid(), v_a, 'automovel'))
      || ' ' || pg_temp.qa6c_val(format('select selectable || ''/'' || unavailable_reason from public.client_request_offices() where office_id = %L', v_a));
  reset role;
  v_t := v_t || ' D7=' || (select count(*) from public.notifications where recipient_id = v_c9 and kind = 'pedido_publico_oferta_indisponivel');
  v_out := v_out || pg_temp.qa6c_chk('B03', 'MA, C9', 'bloqueado pela ficha: o pedido já visível continua na lista, a oferta continua em "As minhas ofertas" e disponível para a cliente (sem aviso); pedidos diretos recusados de imediato',
    '1 1 enviada C9:A:disponivel office_not_accepting/42501/' || v_a || ' false/not_accepting D7=0', v_t);

  -- Pedido publicado depois do bloqueio (já sem concessão): A não o vê; B vê
  reset role;
  update public.consent_grants set status = 'retirada' where client_id = v_c9 and office_id = v_a;
  perform pg_temp.qa6c_act(v_c9);
  select x.public_request_id into r9b from public.publish_public_request(gen_random_uuid(), 'automovel',
         v_auto - 'age' || '{"age":"50_59"}', v_pub) x;
  perform pg_temp.qa6c_act(v_ma);
  v_t := pg_temp.qa6c_val(format('select count(*) from public.list_public_requests() where public_request_id = %L', r9b))
      || ' ' || pg_temp.qa6c_val(format('select count(*) from public.get_public_request_summary(%L)', r9b))
      || ' ' || pg_temp.qa6c_err(format(v_tplo, gen_random_uuid(), r9b, 'axa', null, 400, 450, '{rc}', 'fixa_300', 15, null));
  perform pg_temp.qa6c_act(v_mb);
  v_t := v_t || ' MB:' || pg_temp.qa6c_val(format('select count(*) from public.list_public_requests() where public_request_id = %L', r9b));
  perform pg_temp.qa6c_act(v_ma);
  select v_t || ' ' || format('%s/%s', x.blocked, x.replayed) into v_t from public.unblock_client(v_c9) x;
  v_t := v_t || ' ' || pg_temp.qa6c_val(format('select count(*) from public.list_public_requests() where public_request_id = %L', r9b))
      || ' ' || pg_temp.qa6c_val(format('select count(*) from public.list_public_requests() where public_request_id = %L', r9));
  reset role;
  v_t := v_t || ' excl=' || (select v_a = any (excluded_office_ids) from public.public_requests where id = r9b)
      || ' audit=' || (select string_agg(action, ',' order by id) from public.public_request_offer_audit
                       where client_id = v_c9 and office_id = v_a and action like 'client_%');
  v_out := v_out || pg_temp.qa6c_chk('B04', 'MA, MB', 'publicado depois do Bloquear pela ficha: A não vê nem dá oferta (B vê); desbloquear não o volta a mostrar (fixado na publicação); o anterior continua; auditado',
    '0 0 offers_closed/55000 MB:1 f/f 0 1 excl=true audit=client_blocked_profile,client_unblocked_profile', v_t);

  -- ---------------------------------------------------------------------------
  -- 7. Fusível global (F e G; story 5, D5 A) e limite de consultas (L)
  -- ---------------------------------------------------------------------------
  reset role;
  update private.public_request_ops_config
     set fuse_publish_per_hour = greatest((select count(*) from public.public_requests where published_at > now() - interval '1 hour'), 1)
   where id;
  perform pg_temp.qa6c_act(v_c8);
  select format('%s/%s/%s', x.outcome, x.public_request_id is null, x.retry_at > now())
    into v_t from public.publish_public_request(gen_random_uuid(), 'automovel', v_auto, v_pub) x;
  select v_t || ' ' || x.outcome into v_t from public.publish_public_request(gen_random_uuid(), 'automovel', v_auto, v_pub) x;
  reset role;
  v_t := v_t || ' criados=' || (select count(*) from public.public_requests where client_id = v_c8)
      || ' cont=' || pg_temp.qa6c_cnt('limit_global_publish', null)
      || ' ADM=' || (select count(*) from public.notifications where recipient_id = v_adm and kind = 'limite_global'
                     and title = 'Publicações paradas pelo limite global: mais de '
                                 || (select fuse_publish_per_hour from private.public_request_ops_config where id) || ' na última hora');
  perform pg_temp.qa6c_act(v_adm);
  select v_t || ' ' || format('%s/%s', x.publish_stopped_since = now(), x.publish_refused_last_hour) into v_t
  from public.admin_public_request_overview() x;
  reset role;
  update private.public_request_ops_config set fuse_publish_per_hour = 100000 where id;
  perform pg_temp.qa6c_act(v_c8);
  select v_t || ' ' || x.outcome, x.public_request_id into v_t, r8
  from public.publish_public_request(gen_random_uuid(), 'automovel', v_auto, v_pub) x;
  v_out := v_out || pg_temp.qa6c_chk('F01', 'C8, ADM', 'fusível das publicações: recusa com retry_at e nada criado, contador, 1 aviso ao admin por hora, painel "parado desde"; volta ao subir o limite',
    'global_limit/t/t global_limit criados=0 cont=2 ADM=1 t/2 created', v_t);

  reset role;
  set local role service_role;
  v_t := public.claim_register_slot('email', md5(v_tag || 'g1') || md5(v_tag || 'g1x'))::text;
  reset role;
  update private.public_request_ops_config
     set fuse_register_per_hour = (select count(*) from public.register_attempts
                                   where bucket = 'email' and not refused and created_at > now() - interval '1 hour')
   where id;
  set local role service_role;
  v_t := v_t || ' ' || (public.claim_register_slot('email', md5(v_tag || 'g2') || md5(v_tag || 'g2x')) > 0)
      || ' ' || (public.claim_register_slot('email', md5(v_tag || 'g3') || md5(v_tag || 'g3x')) > 0);
  reset role;
  v_t := v_t || ' cont=' || pg_temp.qa6c_cnt('limit_global_register', null)
      || ' ADM=' || (select count(*) from public.notifications where recipient_id = v_adm and kind = 'limite_global'
                     and title like 'Registos parados pelo limite global: mais de % na última hora');
  update private.public_request_ops_config set fuse_register_per_hour = 100000 where id;
  set local role service_role;
  v_t := v_t || ' ' || public.claim_register_slot('email', md5(v_tag || 'g4') || md5(v_tag || 'g4x'));
  reset role;
  v_out := v_out || pg_temp.qa6c_chk('G01', 'service role, ADM', 'fusível dos registos no claim_register_slot: recusa (segundos), contador, 1 aviso ao admin; volta ao subir o limite',
    '0 true true cont=2 ADM=1 0', v_t);

  -- L: B já tem 300 leituras na última hora; a lista de B é limitada, a de A não
  insert into public.public_request_views (office_id, public_request_id)
  select v_b, gen_random_uuid() from generate_series(1, 300);
  perform pg_temp.qa6c_act(v_mb);
  v_t := pg_temp.qa6c_val('select string_agg(outcome, '','') from public.list_public_requests()')
      || ' ' || pg_temp.qa6c_val('select string_agg(outcome, '','') from public.list_public_requests()');
  perform pg_temp.qa6c_act(v_ma);
  v_t := v_t || ' MA:' || pg_temp.qa6c_val('select min(outcome) from public.list_public_requests()');
  reset role;
  v_t := v_t || ' cont=' || pg_temp.qa6c_cnt('limit_read', v_b) || '/' || pg_temp.qa6c_cnt('limit_read', v_a)
      || ' ADM=' || pg_temp.qa6c_n(v_adm, 'limite_consultas');
  v_out := v_out || pg_temp.qa6c_chk('L01', 'MB, MA, ADM', 'limite de consultas (300/h): o 301.º é limitado, conta para o admin (1 aviso por hora e escritório, com o nome do escritório), os outros não são afetados',
    format('read_limit read_limit MA:ok cont=2/0 ADM=1:%s B atingiu o limite de consultas (300 por hora)', v_tag), v_t);

  -- ---------------------------------------------------------------------------
  -- 8. Painel do admin (P; story 4)
  -- ---------------------------------------------------------------------------
  insert into public.public_request_counters (day, event, type_code, district, office_id, n) values
    (v_today - 40, 'confirmed_within', 'automovel', 'braga', v_b, 6),
    (v_today - 40, 'confirmed_above', 'automovel', 'braga', v_b, 4),
    (v_today - 40, 'confirmed_above', 'multirriscos_habitacao', 'lisboa', v_d, 9);
  v_n2 := pg_temp.qa6c_cnt('published', null);
  perform pg_temp.qa6c_act(v_adm);
  select string_agg(format('%s:%s/%s/%s/%s/%s/%s/%s/%s/%s', right(x.office_name, 1),
                           case when x.suspended then 'suspenso' when x.enabled then 'ligado' else 'desligado' end,
                           x.state_since is not null, x.offers, x.chosen, x.confirmed_above, x.read_limited,
                           x.pending_offers, coalesce(x.above_max_pct_all::text, '-'), x.flagged), ' ' order by x.office_name)
    into v_t from public.admin_public_request_offices('30d', 100, 0) x where x.office_id in (v_a, v_b, v_s, v_d, v_e);
  v_t := v_t || ' só_limitados=' || pg_temp.qa6c_val(format('select string_agg(right(office_name, 1), '','') from public.admin_public_request_offices(''all'', 100, 0, true) where office_id in (%L, %L, %L)', v_a, v_b, v_s));
  v_out := v_out || pg_temp.qa6c_chk('P01', 'ADM', 'escritórios aderentes: estado e desde quando, contagens do período, limitado nas consultas, ofertas por escolher, marca 30% desde o início (B 40% de 10; D 9 abaixo do mínimo); filtro dos limitados',
    'A:ligado/t/5/1/1/0/3/100/f B:ligado/t/2/0/0/2/1/40/t D:ligado/t/0/0/0/0/0/100/f S:ligado/t/2/1/0/0/1/0/f só_limitados=B', v_t);

  select format('%s/%s/%s/%s/%s/%s', x.offices_suspended >= 0, x.publish_fuse_limit, x.register_fuse_limit,
                x.last_tick_at = now(), x.task_failures_24h >= 0, x.offices_read_limited >= 1)
         || ' pub=' || (x.published = v_n2)
    into v_t from public.admin_public_request_overview('all') x;
  v_t := v_t || ' br=' || pg_temp.qa6c_val('select count(*) > 0 from public.admin_public_request_breakdown(''7d'') where type_code = ''automovel'' and district = ''braga'' and published >= 8');
  v_t := v_t || ' ' || pg_temp.qa6c_err('select * from public.admin_public_request_breakdown(''x'')');
  foreach v_t2 in array array['ma', 'c1'] loop
    perform pg_temp.qa6c_act(case v_t2 when 'ma' then v_ma else v_c1 end);
    v_t := v_t || ' ' || v_t2 || ':' || pg_temp.qa6c_val('select count(*) from public.admin_public_request_overview()')
        || '/' || pg_temp.qa6c_val('select count(*) from public.admin_public_request_breakdown()')
        || '/' || pg_temp.qa6c_val('select count(*) from public.admin_public_request_offices()')
        || '/' || pg_temp.qa6c_err(format('select * from public.admin_reactivate_office_public_requests(%L)', v_s));
  end loop;
  v_out := v_out || pg_temp.qa6c_chk('P02', 'ADM, MA, C1', 'mercado e fusível para o admin; só contagens; outros papéis 0 linhas e ação recusada; período inválido',
    't/100000/100000/t/t/t pub=true br=true invalid_input/22023/period ma:0/0/0/not_authorized/42501 c1:0/0/0/not_authorized/42501', v_t);

  -- ---------------------------------------------------------------------------
  -- 9. Filtro de contactos reforçado (X; story 6.3, D4 A)
  -- ---------------------------------------------------------------------------
  reset role;
  select string_agg(private.offer_text_has_contact(s)::text, ',' order by n) into v_t
  from unnest(array['nove um dois tres quatro cinco seis', 'nove-um-dois-três-quatro-cinco-seis sete',
                    '9 1 2 três 4 5 6', 'joao gmail.com', 'ana hotmail ponto com', 'maria sapo pt arroba',
                    'Franquia de 150 / 300 / 500 €', 'Capital de 50.000 a 100.000 €', 'Ano 2019, 2 condutores',
                    'Um dois três: coberturas base', 'Lisboa, Porto e Braga', 'Desconto de 10% no 2.º ano'])
       with ordinality as t(s, n);
  perform pg_temp.qa6c_act(v_mb);
  v_t := v_t || ' ' || pg_temp.qa6c_err(format(v_tplo, gen_random_uuid(), r8, 'axa', null, 400, 450, '{rc}', 'fixa_300', 15,
                                              'Ligue nove um dois três quatro cinco seis'));
  v_out := v_out || pg_temp.qa6c_chk('X01', 'servidor, MB', 'números por extenso e emails disfarçados recusados; franquias, capitais, anos e frases comuns aceites (falsos positivos)',
    'true,true,true,true,true,true,false,false,false,false,false,false note_has_contact/22023/note', v_t);

  -- ---------------------------------------------------------------------------
  -- 10. Tempo: lembretes, sem ofertas, expiração e falha de um passo (T)
  -- ---------------------------------------------------------------------------
  -- Falha simulada só no fecho de r2 (trigger temporário nas marcas)
  reset role;
  execute $f$
    create function public.qa6c_fail_marks() returns trigger language plpgsql as $b$
    begin
      if new.public_request_id = current_setting('qa6c.fail', true)::uuid then
        raise exception 'qa6c falha simulada' using errcode = 'XX001';
      end if;
      return new;
    end $b$ $f$;
  create trigger qa6c_fail_marks before insert on private.public_request_marks
    for each row execute function public.qa6c_fail_marks();
  perform set_config('qa6c.fail', r2::text, true);
  v_n := pg_temp.qa6c_cnt('task_failed', null);
  perform pg_temp.qa6c_shift(r2, interval '121 hours');
  perform pg_temp.qa6c_shift(r1, interval '7 days 1 hour');
  perform private.public_requests_tick();
  v_t := 'C2=' || pg_temp.qa6c_n(v_c2, 'pedido_publico_sem_ofertas') || ' C1=' || pg_temp.qa6c_n(v_c1, 'lembrete_escolha')
      || ' falha=' || (pg_temp.qa6c_cnt('task_failed', null) - v_n)
      || ' log=' || (select string_agg(format('%s/%s/%s', step, ok, coalesce(code, '-')), ',' order by id)
                     from private.public_request_task_log where job = 'tick' and ran_at = now() and not ok);
  drop trigger qa6c_fail_marks on private.public_request_marks;
  perform private.public_requests_tick();
  v_t := v_t || ' depois: C2=' || pg_temp.qa6c_n(v_c2, 'pedido_publico_sem_ofertas')
      || ' cont=' || (select coalesce(sum(n), 0) from public.public_request_counters
                      where event = 'no_offers' and day = private.pr_day((select open_until from public.public_requests where id = r2)));
  v_out := v_out || pg_temp.qa6c_chk('T05', 'C2, C1, servidor', 'falha num pedido: só esse fica por fazer (registo sem dados, contador), os outros seguem (lembrete de C1); repete-se na corrida seguinte (sem ofertas, contador no dia do prazo)',
    format('C2=0 C1=1:Escolha uma oferta até %s: Automóvel falha=1 log=close/f/XX001,run/f/- depois: C2=1:O seu pedido público terminou sem ofertas: Automóvel cont=1',
           private.pr_date_pt(((select min(created_at) from public.public_request_offers where public_request_id = r1) + interval '14 days' + interval '0 second')::date)), v_t);

  perform pg_temp.qa6c_shift(r1, interval '6 days');
  perform private.public_requests_tick();
  perform private.public_requests_tick();
  v_t := 'C1=' || pg_temp.qa6c_n(v_c1, 'lembrete_escolha');
  v_n := pg_temp.qa6c_cnt('expired', null);
  perform pg_temp.qa6c_shift(r1, interval '1 day');
  perform private.public_requests_tick();
  perform private.public_requests_tick();
  v_t := v_t || ' fim=' || pg_temp.qa6c_n(v_c1, 'pedido_publico_terminou') || ' lembretes=' || split_part(pg_temp.qa6c_n(v_c1, 'lembrete_escolha'), ':', 1)
      || ' exp+' || (pg_temp.qa6c_cnt('expired', null) - v_n);
  v_out := v_out || pg_temp.qa6c_chk('T06', 'C1', 'lembretes de escolha: 7 dias e 24 h antes, no máximo 2, nunca repetidos; aos 14 dias termina sem escolha (1 aviso, contador), sem mais lembretes',
    format('C1=2:Escolha uma oferta até %s: Automóvel|Último dia para escolher uma oferta: Automóvel fim=1:O seu pedido público terminou sem escolha: Automóvel lembretes=2 exp+1',
           split_part(split_part(pg_temp.qa6c_n(v_c1, 'lembrete_escolha'), 'até ', 2), ':', 1)), v_t);

  -- r5 recuado de uma vez para dentro das 24 h: só o último lembrete
  perform pg_temp.qa6c_shift(r5, interval '18 days 1 hour');
  perform private.public_requests_tick();
  perform private.public_requests_tick();
  v_t := 'C5=' || pg_temp.qa6c_n(v_c5, 'lembrete_escolha')
      || ' marcas=' || (select string_agg(kind || '/' || result, ',' order by kind) from private.public_request_marks
                        where public_request_id = r5 and kind like 'client_reminder%')
      || ' C3=' || pg_temp.qa6c_n(v_c3, 'lembrete_escolha');
  v_out := v_out || pg_temp.qa6c_chk('T07', 'C5, C3', 'os dois prazos ao mesmo tempo: 1 só lembrete (o último); depois de escolher nenhum lembrete',
    'C5=1:Último dia para escolher uma oferta: Automóvel marcas=client_reminder_first/skipped,client_reminder_last/sent C3=0', v_t);

  -- ---------------------------------------------------------------------------
  -- 11. Retenção (R; story 2)
  -- ---------------------------------------------------------------------------
  perform pg_temp.qa6c_act(v_c6);
  perform 1 from public.cancel_public_request(r6);
  perform pg_temp.qa6c_shift(r6, interval '31 days');
  perform pg_temp.qa6c_shift(r1, interval '30 days');
  perform pg_temp.qa6c_shift(r2, interval '30 days');
  perform pg_temp.qa6c_shift(r3, interval '60 days');
  -- r7 fechado sem ofertas há mais de 30 dias, mas a tarefa ainda não gravou o fecho
  perform pg_temp.qa6c_shift(r7, interval '40 days');
  v_snap := pg_temp.qa6c_snap();
  perform private.public_requests_retention();
  v_snap2 := pg_temp.qa6c_snap();
  v_t := 'restam=' || (select string_agg(case id when r1 then 'r1' when r2 then 'r2' when r3 then 'r3' when r6 then 'r6' when r7 then 'r7' end, ',' order by case id when r1 then 1 when r2 then 2 when r3 then 3 when r6 then 6 else 7 end)
                       from public.public_requests where id in (r1, r2, r3, r6, r7))
      || ' ofertas=' || (select count(*) from public.public_request_offers where public_request_id in (r1, r2, r6))
      || ' leituras=' || (select count(*) from public.public_request_views where public_request_id in (r1, r2, r6))
      || ' sino=' || (select count(*) from public.notifications where object_type = 'public_request' and object_id in (r1, r2, r6))
      || ' marcas=' || (select count(*) from private.public_request_marks where public_request_id in (r1, r2, r6))
      || ' bloqueio=' || (select format('%s/%s', via_public_request_id is null, via_ref is not null) from public.office_client_blocks where id = v_blk)
      || ' contadores=' || (v_snap = v_snap2);
  perform pg_temp.qa6c_act(v_c1);
  v_t := v_t || ' C1:' || pg_temp.qa6c_val(format('select count(*) from public.get_my_public_request(%L)', r1))
      || '/' || pg_temp.qa6c_val(format('select count(*) from public.list_my_public_request_offers(%L)', r1));
  perform pg_temp.qa6c_act(v_ma);
  v_t := v_t || ' MA:' || pg_temp.qa6c_val(format('select count(*) from public.get_public_request_summary(%L)', r1))
      || '/' || pg_temp.qa6c_val(format('select count(*) from public.get_my_office_offer(%L)', r1));
  perform pg_temp.qa6c_act(v_mb);
  v_t := v_t || ' MB:' || pg_temp.qa6c_val(format('select count(*) from public.list_public_request_blocks() where block_id = %L and ref is not null', v_blk));
  v_out := v_out || pg_temp.qa6c_chk('R01', 'servidor, C1, MA, MB', 'retenção: apaga cancelados, sem ofertas e terminados sem escolha com 30 dias (respostas, ofertas, leituras, avisos, marcas); com escolha fica; sem o fecho gravado fica; contadores iguais; leituras 0 linhas; o bloqueio guarda a referência',
    'restam=r3,r7 ofertas=0 leituras=0 sino=0 marcas=0 bloqueio=t/t contadores=true C1:0/0 MA:0/0 MB:1', v_t);

  reset role;
  perform private.public_requests_tick();
  perform private.public_requests_retention();
  v_t := 'r7=' || (select count(*) from public.public_requests where id = r7)
      || ' ' || (select counts::text from private.public_request_task_log where job = 'retention' order by id desc limit 1);
  perform private.public_requests_retention();
  v_t := v_t || ' ' || (select counts::text from private.public_request_task_log where job = 'retention' order by id desc limit 1);
  v_out := v_out || pg_temp.qa6c_chk('R02', 'servidor', 'depois de a tarefa gravar o fecho, a retenção apaga-o; corrida seguinte não apaga nada',
    'r7=0 {"deleted": 1, "failures": 0} {"deleted": 0, "failures": 0}', v_t);

  -- ---------------------------------------------------------------------------
  -- 12. Apagamento de conta (E; story 2.3) e registo aberto (W)
  -- ---------------------------------------------------------------------------
  v_snap := pg_temp.qa6c_snap();
  v_t := pg_temp.qa6c_err(format('select private.account_erase_rows(%L)', v_c3))
      || ' ' || pg_temp.qa6c_err(format('select private.account_erase_rows(%L)', v_c9));
  v_t := v_t || ' contadores=' || (v_snap = pg_temp.qa6c_snap())
      || ' pedidos=' || (select count(*) from public.public_requests where client_id in (v_c3, v_c9))
      || ' bloqueios=' || (select count(*) from public.office_client_blocks where client_id = v_c9)
      || ' sem_cobertura=' || (select count(*) from private.account_erasure_uncovered());
  v_out := v_out || pg_temp.qa6c_chk('E01', 'servidor', 'apagar contas com pedido escolhido (C3) e com bloqueio pela ficha (C9): contadores e durações intactos; registo da 007a cobre as colunas novas',
    'ok ok contadores=true pedidos=0 bloqueios=0 sem_cobertura=0', v_t);

  v_n := pg_temp.qa6c_cnt('registered', null);
  insert into private.pending_registrations (user_id, full_name, notice_version, expires_at)
  values (v_cr, 'QA CR', v_notice, now() + interval '1 hour');
  update auth.users set last_sign_in_at = clock_timestamp() where id = v_cr;
  update auth.users set last_sign_in_at = clock_timestamp() where id = v_cr;
  v_t := format('perfil=%s registos+%s', (select role from public.profiles where id = v_cr),
                pg_temp.qa6c_cnt('registered', null) - v_n);
  v_out := v_out || pg_temp.qa6c_chk('W01', 'servidor', 'registo aberto concluído: contador "registos" +1 (só a conta nova; o 2.º início de sessão não conta)',
    'perfil=cliente registos+1', v_t);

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
    message = format(E'QA 006c1: %s PASS, %s FAIL (de %s linhas). Erro propositado: ROLLBACK feito, nada ficou gravado.\n%s',
                     v_pass, v_fail, cardinality(v_out), array_to_string(v_out, E'\n'));
end
$qa$;
