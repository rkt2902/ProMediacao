-- =============================================================================
-- QA 007a Apagar a conta: matriz de isolamento e regras do servidor
-- Ficheiro : supabase/tests/007a_isolation_matrix.sql
-- Data     : 2026-12-07
-- Spec     : docs/features/007-apagar-conta/02-spec.md (stories 1 a 6, 9)
-- Requer   : 001 a 006b e 20261207120000_007a_account_deletion.
--
-- COMO CORRER (SQL Editor do Supabase, ou API de gestão, como postgres)
--   Colar o ficheiro inteiro e correr. TERMINA SEMPRE EM ERRO, de propósito: o
--   erro é o relatório ("QA 007a: N PASS, N FAIL ...") e faz o ROLLBACK de tudo
--   (utilizadores, sessões, escritórios, concessões, pedidos, ficheiros,
--   pedidos públicos, ofertas, apagamentos, auditoria, segredos do Vault de
--   teste, a tabela falsa do teste de cobertura e as auxiliares pg_temp).
--
-- COMO SIMULA
--   Papéis: set local role authenticated|anon|service_role + request.jwt.claims
--   (com session_id e amr, como o JWT do Supabase) e request.jwt.claim.sub.
--   O tempo não passa dentro de uma transação (now() fixo): o fim da carência é
--   simulado recuando requested_at/scheduled_for como postgres com o trigger de
--   guarda desligado SÓ nesse UPDATE (desfeito pelo ROLLBACK). O pré-pedido da
--   API (guard.pre_request) é chamado diretamente com request.path definido,
--   como o PostgREST faz. Os objetos do Storage são linhas em storage.objects;
--   no projeto real a função de servidor remove-os pela Storage API antes de
--   erase_account (aqui são apagados como postgres com o trigger
--   storage.protect_delete desligado só nesse DELETE, quando existe).
--
-- Dados (novos, @example.invalid, nomes "qa007a-..."):
--   escritórios A (MA, MA2; concessão ativa de C1, C2 e C3), B (MB; aderente a
--   pedidos públicos) e G (MG; concessão pendente de C1); C1 (apaga a conta: pedido enviado com
--   ficheiro, notas, pedido público com oferta), C2 (controlo, nunca muda), C3
--   (escolheu uma oferta de B na 006b; falha a meio e repete), C4 (conta nova
--   com o email de C1), ADM; anónimo.
-- =============================================================================

do $qa$
declare
  v_tag   text := 'qa007a-' || substr(replace(gen_random_uuid()::text, '-', ''), 1, 10);
  v_ver   text;
  v_cv    text;   -- versão do texto das consequências (lida do servidor)
  v_pub   text;
  v_terms text;
  v_a uuid := gen_random_uuid();  v_b uuid := gen_random_uuid();  v_g uuid := gen_random_uuid();
  v_mg uuid := gen_random_uuid();
  v_ma uuid := gen_random_uuid(); v_ma2 uuid := gen_random_uuid(); v_mb uuid := gen_random_uuid();
  v_c1 uuid := gen_random_uuid(); v_c2 uuid := gen_random_uuid(); v_c3 uuid := gen_random_uuid();
  v_c4 uuid := gen_random_uuid(); v_adm uuid := gen_random_uuid();
  s1 uuid := gen_random_uuid();  s1b uuid := gen_random_uuid(); s1c uuid := gen_random_uuid();
  s2 uuid := gen_random_uuid();  s3 uuid := gen_random_uuid();
  k1 uuid := gen_random_uuid();  k2 uuid := gen_random_uuid(); k3 uuid := gen_random_uuid();
  k4 uuid := gen_random_uuid();
  v_now   bigint := extract(epoch from now())::bigint;
  v_auto  jsonb := '{"district":"braga","age":"30_39","licence_years":"10_mais","vehicle":"renault_clio","plate_year":"2019_2020","fuel":"gasoleo","use":"particular","garage":"sim","claims":"nenhum","cover":"rc"}';
  j_auto  jsonb;
  r1 uuid; r2 uuid; r3 uuid; pr1 uuid; pr2 uuid; pr3 uuid; o1 uuid; o3 uuid; i1 uuid; f1 uuid;
  d1 uuid; d2 uuid; d3 uuid; d4 uuid;
  p1 text; p2 text; p3 text;
  v_email1 text;
  v_token text;
  v_out   text[] := '{}';
  v_t     text;
  v_n     int;
  v_pass  int; v_fail int;
begin
  -- ---------------------------------------------------------------------------
  -- 0. Auxiliares temporárias (desaparecem no ROLLBACK)
  -- ---------------------------------------------------------------------------
  -- p_auth_age: segundos desde a autenticação desta sessão (null = sem amr)
  execute $f$
    create function pg_temp.qa007a_act(p_uid uuid, p_sid uuid default null, p_auth_age int default null,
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
  execute $f$
    create function pg_temp.qa007a_err(p_sql text) returns text language plpgsql as $b$
    begin
      execute p_sql;
      return 'ok';
    exception when others then
      return sqlerrm || '/' || sqlstate;
    end $b$ $f$;
  execute $f$
    create function pg_temp.qa007a_val(p_sql text) returns text language plpgsql as $b$
    declare v text;
    begin
      execute p_sql into v;
      return coalesce(v, 'null');
    exception when others then
      return 'ERR:' || sqlerrm;
    end $b$ $f$;
  execute $f$
    create function pg_temp.qa007a_chk(p_id text, p_who text, p_desc text, p_exp text, p_got text) returns text
    language sql as $b$
      select format('%s | %s | %s | %s | esperado: %s | obtido: %s',
                    case when p_exp = p_got then 'PASS' else 'FAIL' end, p_id, p_who, p_desc, p_exp, p_got)
    $b$ $f$;
  -- O que fica de um cliente (linhas por tabela), como postgres
  execute $f$
    create function pg_temp.qa007a_left(p_c uuid) returns text language sql as $b$
      select format('u=%s s=%s g=%s r=%s f=%s pr=%s n=%s notas=%s obj=%s',
        (select count(*) from auth.users where id = p_c),
        (select count(*) from auth.sessions where user_id = p_c),
        (select count(*) from public.consent_grants where client_id = p_c),
        (select count(*) from public.requests where client_id = p_c),
        (select count(*) from public.client_files where client_id = p_c),
        (select count(*) from public.public_requests where client_id = p_c),
        (select count(*) from public.notifications where recipient_id = p_c),
        (select count(*) from public.client_office_notes where client_id = p_c),
        (select count(*) from storage.objects where split_part(name, '/', 1) = p_c::text))
    $b$ $f$;
  -- Fim da carência simulado (o tempo não passa numa transação)
  execute $f$
    create function pg_temp.qa007a_due(p_d uuid) returns void language plpgsql as $b$
    begin
      reset role;
      alter table public.account_deletions disable trigger account_deletions_guard;
      update public.account_deletions
         set requested_at = now() - interval '7 days 2 minutes', scheduled_for = now() - interval '1 minute'
       where id = p_d;
      alter table public.account_deletions enable trigger account_deletions_guard;
    end $b$ $f$;
  -- A função de servidor remove os objetos pela Storage API; aqui, como postgres
  execute $f$
    create function pg_temp.qa007a_rm_objects(p_c uuid) returns void language plpgsql as $b$
    begin
      -- protect_delete só deixa apagar por SQL com storage.allow_delete_query
      -- (o postgres não é dono de storage.objects; local à transação, desfeita no fim)
      reset role;
      perform set_config('storage.allow_delete_query', 'true', true);
      delete from storage.objects where split_part(name, '/', 1) = p_c::text;
      perform set_config('storage.allow_delete_query', 'false', true);
    end $b$ $f$;

  -- ---------------------------------------------------------------------------
  -- 1. Preparação (como postgres)
  -- ---------------------------------------------------------------------------
  perform set_config('request.jwt.claims', '', true);
  perform set_config('request.jwt.claim.sub', '', true);
  if to_regprocedure('public.erase_account(uuid)') is null then
    raise exception 'Preparação: migração 007a por aplicar';
  end if;
  v_ver   := public.current_consent_version();
  v_cv := private.account_deletion_text_version();
  v_pub   := private.pr_text_version('publicacao');
  v_terms := private.pr_text_version('termos_escritorio');
  v_email1 := v_tag || '-c1@example.invalid';

  insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at,
                          raw_app_meta_data, raw_user_meta_data, created_at, updated_at, is_sso_user, is_anonymous,
                          last_sign_in_at)
  select u.id, '00000000-0000-0000-0000-000000000000'::uuid, 'authenticated', 'authenticated',
         v_tag || '-' || u.k || '@example.invalid', '', now(),
         '{"provider":"email","providers":["email"]}'::jsonb, '{}'::jsonb, now(), now(), false, false, now()
  from (values (v_ma, 'ma'), (v_ma2, 'ma2'), (v_mb, 'mb'), (v_c1, 'c1'), (v_c2, 'c2'), (v_c3, 'c3'),
               (v_mg, 'mg'), (v_adm, 'adm')) as u(id, k);
  insert into public.profiles (id, role, full_name, email, phone)
  select u.id, u.r::public.app_role, v_tag || ' ' || upper(u.k), v_tag || '-' || u.k || '@example.invalid', u.ph
  from (values (v_ma, 'ma', 'mediador', null), (v_ma2, 'ma2', 'mediador', null), (v_mb, 'mb', 'mediador', null),
               (v_mg, 'mg', 'mediador', null),
               (v_c1, 'c1', 'cliente', '+351912345678'), (v_c2, 'c2', 'cliente', null),
               (v_c3, 'c3', 'cliente', null), (v_adm, 'adm', 'admin', null)) as u(id, k, r, ph);
  insert into auth.sessions (id, user_id) values (s1, v_c1), (s1b, v_c1), (s2, v_c2), (s3, v_c3);
  insert into public.offices (id, name) values (v_a, v_tag || ' A'), (v_b, v_tag || ' B'), (v_g, v_tag || ' G');
  insert into public.office_members (user_id, office_id) values (v_ma, v_a), (v_ma2, v_a), (v_mb, v_b), (v_mg, v_g);
  insert into public.consent_grants (client_id, office_id, status, consent_version, created_by) values
    (v_c1, v_a, 'ativa', v_ver, v_ma), (v_c1, v_g, 'pendente', v_ver, v_mg),
    (v_c2, v_a, 'ativa', v_ver, v_ma), (v_c3, v_a, 'ativa', v_ver, v_ma);
  insert into public.client_office_notes (client_id, office_id, notes) values (v_c1, v_a, 'nota de C1');
  insert into public.privacy_notice_acceptances (user_id, notice_version)
  select v_c1, t.version from public.public_request_texts t where t.kind = 'aviso_privacidade' limit 1;

  select jsonb_agg(jsonb_build_object('catalog_item_id', i.id) order by i.position) into j_auto
    from (select * from public.insurance_type_items where type_code = 'automovel' and active and kind = 'D'
          order by position limit 1) i;

  perform pg_temp.qa007a_act(v_ma);
  select x.request_id into r1 from public.create_requests(v_c1,
    jsonb_build_array(jsonb_build_object('type_code', 'automovel', 'items', j_auto)), false, null) x;
  select x.request_id into r2 from public.create_requests(v_c2,
    jsonb_build_array(jsonb_build_object('type_code', 'automovel', 'items', j_auto)), false, null) x;
  select x.request_id into r3 from public.create_requests(v_c3,
    jsonb_build_array(jsonb_build_object('type_code', 'automovel', 'items', j_auto)), false, null) x;
  perform pg_temp.qa007a_act(v_mb);
  perform 1 from public.save_office_public_settings('braga', '407000001', array['automovel'], array['braga'], v_terms);

  -- C1: ficheiro no pedido, enviado; pedido público com uma oferta
  perform pg_temp.qa007a_act(v_c1, s1, 3600);
  select id into i1 from public.request_items where request_id = r1 order by position limit 1;
  p1 := v_c1::text || '/' || gen_random_uuid()::text || '.pdf';
  insert into storage.objects (bucket_id, name, owner, owner_id, metadata)
  values ('request-files', p1, v_c1, v_c1::text, '{"size": 1000, "mimetype": "application/pdf"}'::jsonb);
  select x.file_id into f1 from public.attach_new_file(r1, i1, p1, 'carta.pdf') x;
  perform public.submit_request(r1);
  select x.public_request_id into pr1 from public.publish_public_request(gen_random_uuid(), 'automovel', v_auto, v_pub) x;
  perform pg_temp.qa007a_act(v_mb);
  select x.offer_id into o1 from public.create_public_request_offer(gen_random_uuid(), pr1, 'axa', null, 400, 450,
    array['rc'], 'sem_franquia', 15, null) x;
  -- C2 e C3: um ficheiro cada; C2 também um pedido público
  perform pg_temp.qa007a_act(v_c2, s2, 3600);
  p2 := v_c2::text || '/' || gen_random_uuid()::text || '.pdf';
  insert into storage.objects (bucket_id, name, owner, owner_id, metadata)
  values ('request-files', p2, v_c2, v_c2::text, '{"size": 1000, "mimetype": "application/pdf"}'::jsonb);
  perform public.attach_new_file(r2, (select id from public.request_items where request_id = r2 order by position limit 1), p2, 'c2.pdf');
  select x.public_request_id into pr2 from public.publish_public_request(gen_random_uuid(), 'automovel', v_auto, v_pub) x;
  perform pg_temp.qa007a_act(v_c3, s3, 3600);
  p3 := v_c3::text || '/' || gen_random_uuid()::text || '.pdf';
  insert into storage.objects (bucket_id, name, owner, owner_id, metadata)
  values ('request-files', p3, v_c3, v_c3::text, '{"size": 1000, "mimetype": "application/pdf"}'::jsonb);
  perform public.attach_new_file(r3, (select id from public.request_items where request_id = r3 order by position limit 1), p3, 'c3.pdf');
  -- C3 escolhe a oferta de B (006b): concessão nova, pedido e escolha à espera do prémio
  select x.public_request_id into pr3 from public.publish_public_request(gen_random_uuid(), 'automovel', v_auto, v_pub) x;
  perform pg_temp.qa007a_act(v_mb);
  select x.offer_id into o3 from public.create_public_request_offer(gen_random_uuid(), pr3, 'axa', null, 400, 450,
    array['rc'], 'sem_franquia', 15, null) x;
  perform pg_temp.qa007a_act(v_c3, s3, 3600);
  perform 1 from public.choose_public_request_offer(gen_random_uuid(), o3, v_ver, null);
  reset role;
  perform set_config('request.jwt.claims', '', true);

  select format('%s|%s', (select stage from public.requests where id = r1),
                (select count(*) from public.notifications where object_type = 'request' and object_id = r1))
    into v_t;
  v_out := v_out || pg_temp.qa007a_chk('S01', 'preparação', 'pedido de C1 enviado (etapa 2) e notificação ao escritório sobre ele',
    '2|true', split_part(v_t, '|', 1) || '|' || (split_part(v_t, '|', 2)::int > 0)::text);

  -- ---------------------------------------------------------------------------
  -- 2. Página de consequências (story 1, 2)
  -- ---------------------------------------------------------------------------
  perform pg_temp.qa007a_act(v_c1, s1, 3600);
  select format('%s/%s/%s/%s/%s/%s/%s/%s/%s/%s/%s/%s', x.email = v_email1, x.offices_with_access, x.files, x.requests,
                x.open_public_requests, x.public_requests, x.has_password, x.session_recent,
                x.session_recent_until is null, x.consequences_version, x.grace_days,
                x.scheduled_for_if_now = now() + interval '7 days')
    into v_t from public.get_account_deletion_preview() x;
  v_out := v_out || pg_temp.qa007a_chk('P01', 'C1', 'consequências com contagens (só escritórios com acesso ativo), sessão de há 1 h não é recente',
    't/1/1/1/1/1/f/f/t/v0.2/7/t', v_t);

  perform pg_temp.qa007a_act(v_c1, s1, 120);
  select format('%s/%s/%s', x.session_recent, x.session_auth_at = to_timestamp(v_now - 120),
                x.session_recent_until = to_timestamp(v_now - 120) + interval '10 minutes')
    into v_t from public.get_account_deletion_preview() x;
  perform pg_temp.qa007a_act(v_c1, gen_random_uuid(), 120);
  v_t := v_t || ' ' || pg_temp.qa007a_val('select session_recent from public.get_account_deletion_preview()');
  perform pg_temp.qa007a_act(v_c1, null, 120);
  v_t := v_t || ' ' || pg_temp.qa007a_val('select session_recent from public.get_account_deletion_preview()');
  perform pg_temp.qa007a_act(v_c1, s2, 120);
  v_t := v_t || ' ' || pg_temp.qa007a_val('select session_recent from public.get_account_deletion_preview()');
  perform pg_temp.qa007a_act(v_c1, s1, -300);
  v_t := v_t || ' ' || pg_temp.qa007a_val('select session_recent from public.get_account_deletion_preview()');
  v_out := v_out || pg_temp.qa007a_chk('P02', 'C1', 'sessão recente pelo JWT (amr) e até quando; sessão inexistente, sem session_id, sessão de outro, data no futuro',
    't/t/t false false false false', v_t);

  perform pg_temp.qa007a_act(v_ma);
  v_t := pg_temp.qa007a_err('select * from public.get_account_deletion_preview()');
  perform pg_temp.qa007a_act(v_adm);
  v_t := v_t || ' ' || pg_temp.qa007a_err('select * from public.get_account_deletion_preview()')
      || ' ' || pg_temp.qa007a_err('select * from public.get_my_account_deletion()');
  perform pg_temp.qa007a_act(null, null, null, 'anon');
  v_t := v_t || ' ' || pg_temp.qa007a_err('select * from public.get_account_deletion_preview()')
      || ' ' || pg_temp.qa007a_err(format('select * from public.request_account_deletion(gen_random_uuid(), ''APAGAR'', %L)', v_cv));
  v_out := v_out || pg_temp.qa007a_chk('P03', 'MA, ADM, anon', 'só clientes; anónimo sem EXECUTE',
    'not_authorized/42501 not_authorized/42501 not_authorized/42501 permission denied for function get_account_deletion_preview/42501 permission denied for function request_account_deletion/42501', v_t);

  -- ---------------------------------------------------------------------------
  -- 3. Pedir o apagamento: validações (story 3)
  -- ---------------------------------------------------------------------------
  perform pg_temp.qa007a_act(v_c1, s1, 3600);
  v_t := pg_temp.qa007a_err(format('select * from public.request_account_deletion(%L, %L, %L)', k1, 'APAGAR', v_cv));
  perform pg_temp.qa007a_act(v_c1, s1, 120);
  v_t := v_t || ' ' || pg_temp.qa007a_err(format('select * from public.request_account_deletion(null, %L, %L)', 'APAGAR', v_cv))
      || ' ' || pg_temp.qa007a_err(format('select * from public.request_account_deletion(%L, %L, %L)', k1, 'APAGA', v_cv))
      || ' ' || pg_temp.qa007a_err(format('select * from public.request_account_deletion(%L, null, %L)', k1, v_cv))
      || ' ' || pg_temp.qa007a_err(format('select * from public.request_account_deletion(%L, %L, %L)', k1, 'APAGAR', 'v0.0'));
  perform pg_temp.qa007a_act(v_c1, gen_random_uuid(), 120);
  v_t := v_t || ' ' || pg_temp.qa007a_err(format('select * from public.request_account_deletion(%L, %L, %L)', k1, 'APAGAR', v_cv));
  perform pg_temp.qa007a_act(v_ma);
  v_t := v_t || ' ' || pg_temp.qa007a_err(format('select * from public.request_account_deletion(%L, %L, %L)', k1, 'APAGAR', v_cv));
  reset role;
  select count(*) into v_n from public.account_deletions where client_id = v_c1;
  v_t := v_t || ' linhas=' || v_n;
  v_out := v_out || pg_temp.qa007a_chk('R01', 'C1, MA', 'sessão antiga, sem chave, palavra errada ou vazia, versão do texto antiga, sessão terminada, mediador: nada é criado',
    'reauth_required/42501 invalid_input/22023 invalid_confirmation/22023 invalid_confirmation/22023 consequences_outdated/22023 reauth_required/42501 not_authorized/42501 linhas=0', v_t);

  -- ---------------------------------------------------------------------------
  -- 4. Pedir: efeitos imediatos e atómicos (story 3, 4)
  -- ---------------------------------------------------------------------------
  perform pg_temp.qa007a_act(v_c1, s1, 120);
  select x.deletion_id, format('%s/%s/%s/%s/%s/%s', x.status, x.outcome, x.replayed, x.email_status,
                               x.requested_at = now(), x.scheduled_for = now() + interval '7 days')
    into d1, v_t from public.request_account_deletion(k1, '  apagar ', v_cv) x;
  select v_t || ' ' || format('%s/%s/%s', x.deletion_id = d1, x.outcome, x.replayed) into v_t
    from public.request_account_deletion(k1, 'APAGAR', v_cv) x;
  select v_t || ' ' || format('%s/%s/%s', x.deletion_id = d1, x.outcome, x.replayed) into v_t
    from public.request_account_deletion(k2, 'APAGAR', v_cv) x;
  v_out := v_out || pg_temp.qa007a_chk('R02', 'C1', 'pedido criado (palavra sem maiúsculas e com espaços aceite), data marcada pelo servidor; repetir = o mesmo; outra chave = já pendente',
    'pendente/requested/f/a_enviar/t/t t/requested/t t/already_pending/t', v_t);

  reset role;
  select format('%s|%s|%s|%s|%s|%s',
    (select string_agg(o.name || ':' || g.status, ',' order by o.name) from public.consent_grants g
       join public.offices o on o.id = g.office_id where g.client_id = v_c1),
    (select count(*) from public.notifications n where n.recipient_id in (v_ma, v_ma2) and n.kind = 'acesso_retirado'
       and n.title = 'Um cliente retirou o acesso' and n.body is null and n.object_id is null),
    (select count(*) from public.notifications n where n.recipient_id in (v_mb, v_mg) and n.kind = 'acesso_retirado'),
    (select (cancelled_at = now())::text from public.public_requests where id = pr1),
    (select count(*) from public.public_request_audit where public_request_id = pr1 and action = 'cancelled' and actor_id = v_c1),
    ((select string_agg(id::text, ',') from auth.sessions where user_id = v_c1) = s1::text)::text)
    into v_t;
  v_out := v_out || pg_temp.qa007a_chk('R03', 'servidor', 'concessões ativa e pendente retiradas; aviso neutro aos 2 membros de A (sem nome, sem objeto), nada a G (pendente) nem a B; pedido público cancelado e auditado; só a sessão atual fica',
    format('%s A:retirada,%s G:retirada|2|0|true|1|true', v_tag, v_tag), v_t);

  select format('%s/%s/%s/%s/%s/%s/%s/%s/%s', d.offices_withdrawn, d.grants_pending_withdrawn, d.public_requests_cancelled,
                d.files_count, d.requests_count, d.sessions_ended, d.session_auth_at = to_timestamp(v_now - 120),
                d.cancel_token_hash is null, d.consequences_version)
    into v_t from public.account_deletions d where d.id = d1;
  select v_t || ' ' || string_agg(a.action || ':' || a.actor, ',' order by a.id) into v_t
    from public.account_deletion_audit a where a.deletion_id = d1;
  select v_t || ' consent_audit=' || count(*) into v_t from public.consent_audit a
   where a.client_id = v_c1 and a.action = 'withdrawn';
  v_out := v_out || pg_temp.qa007a_chk('R04', 'servidor', 'contagens guardadas, prova da reautenticação, sem token ainda; auditoria do pedido; retiradas também na auditoria do consentimento',
    '1/1/1/1/1/1/t/t/' || v_cv || ' requested:cliente,grants_withdrawn:cliente,public_requests_cancelled:cliente,sessions_ended:cliente consent_audit=2', v_t);

  -- Os escritórios deixam de ver; a oferta já não se altera
  perform pg_temp.qa007a_act(v_ma);
  v_t := pg_temp.qa007a_val(format('select count(*) from public.requests where client_id = %L', v_c1))
      || ' ' || pg_temp.qa007a_val(format('select count(*) from public.profiles where id = %L', v_c1))
      || ' ' || pg_temp.qa007a_val(format('select count(*) from public.client_files where client_id = %L', v_c1))
      || ' ' || pg_temp.qa007a_val('select count(*) from public.account_deletions')
      || ' ' || pg_temp.qa007a_err('select count(*) from public.account_deletion_audit');
  perform pg_temp.qa007a_act(v_mb);
  v_t := v_t || ' ' || split_part(pg_temp.qa007a_err(format('select * from public.update_public_request_offer(gen_random_uuid(), %L, %L, null, 400, 440, %L::text[], %L, 15, null)',
                         o1, 'axa', '{rc}', 'sem_franquia')), '/', 2);
  v_out := v_out || pg_temp.qa007a_chk('R05', 'MA, MB', 'o escritório A já não vê pedidos, perfil nem ficheiros de C1; ninguém vê o apagamento nem a auditoria; oferta de B fechada',
    '0 0 0 0 permission denied for table account_deletion_audit/42501 55000', v_t);

  -- ---------------------------------------------------------------------------
  -- 5. Bloqueio durante a carência (story 4)
  -- ---------------------------------------------------------------------------
  perform pg_temp.qa007a_act(v_c1, s1, 120);
  v_t := '';
  foreach p2 in array array['/requests', '/rpc/list_my_requests', '/rpc/get_account_deletion_preview', '/client_files',
                            '/rest/v1/rpc/get_my_account_deletion', '/rpc/get_my_account_deletion',
                            '/rpc/cancel_account_deletion', '/rpc/request_account_deletion'] loop
    perform set_config('request.path', p2, true);
    v_t := v_t || replace(pg_temp.qa007a_err('select guard.pre_request()'), '{"code" : "account_deletion_pending", "message" : "account_deletion_pending", "details" : null, "hint" : null}/PGRST', 'bloqueado') || ';';
  end loop;
  p2 := null;
  perform set_config('request.path', '/requests', true);
  perform pg_temp.qa007a_act(v_c2, s2, 3600);
  v_t := v_t || ' C2:' || pg_temp.qa007a_err('select guard.pre_request()');
  perform pg_temp.qa007a_act(v_ma);
  v_t := v_t || ' MA:' || pg_temp.qa007a_err('select guard.pre_request()');
  perform pg_temp.qa007a_act(null, null, null, 'anon');
  v_t := v_t || ' anon:' || pg_temp.qa007a_err('select guard.pre_request()');
  perform set_config('request.path', '', true);
  v_out := v_out || pg_temp.qa007a_chk('B01', 'C1, C2, MA, anon', 'API de dados: tudo recusado (403 account_deletion_pending) exceto estado, desistir e pedir; outros sem efeito',
    'bloqueado;bloqueado;bloqueado;bloqueado;ok;ok;ok;ok; C2:ok MA:ok anon:ok', v_t);

  reset role;
  select format('%s/%s', s.setting is not null, (select count(*) from pg_db_role_setting r join pg_roles o on o.oid = r.setrole
                                                  where o.rolname = 'authenticator'
                                                    and 'pgrst.db_pre_request=guard.pre_request' = any (r.setconfig)))
    into v_t from (select 1) z left join lateral (select 1 as setting) s on true;
  v_out := v_out || pg_temp.qa007a_chk('B02', 'servidor', 'PostgREST configurado com o pré-pedido',
    't/1', v_t);

  perform pg_temp.qa007a_act(v_c1, s1, 120);
  v_t := pg_temp.qa007a_val(format('select count(*) from storage.objects where name = %L', p1))
      || ' ' || pg_temp.qa007a_err(format('insert into storage.objects (bucket_id, name, owner, owner_id, metadata) values (''request-files'', %L, %L, %L, ''{"size": 1, "mimetype": "application/pdf"}'')',
                                          v_c1::text || '/' || gen_random_uuid()::text || '.pdf', v_c1, v_c1::text));
  perform pg_temp.qa007a_act(v_c2, s2, 3600);
  v_t := v_t || ' C2:' || pg_temp.qa007a_val(format('select count(*) from storage.objects where name = %L', (select name from storage.objects where split_part(name, '/', 1) = v_c2::text limit 1)));
  v_out := v_out || pg_temp.qa007a_chk('B03', 'C1, C2', 'Storage: C1 já não lê nem carrega; C2 continua a ler os seus',
    '0 new row violates row-level security policy "account_deletion_block" for table "objects"/42501 C2:1', v_t);

  reset role;
  v_t := pg_temp.qa007a_err(format('insert into public.consent_grants (client_id, office_id, status, consent_version, created_by) values (%L, %L, ''pendente'', %L, %L)',
                                   v_c1, v_b, v_ver, v_mb));
  perform pg_temp.qa007a_act(v_c1, s1, 120);
  v_t := v_t || ' ' || split_part(pg_temp.qa007a_err(format('select public.reaccept_grant(%L, %L)', v_a, v_ver)), '/', 2);
  reset role;
  select v_t || ' ativas=' || count(*) into v_t from public.consent_grants where client_id = v_c1 and status in ('ativa', 'pendente');
  v_out := v_out || pg_temp.qa007a_chk('B04', 'servidor, C1', 'nenhuma concessão nova nem reativada durante a carência',
    'client_unavailable/55000 55000 ativas=0', v_t);

  perform pg_temp.qa007a_act(v_c1, s1, 120);
  select format('%s/%s/%s/%s/%s/%s/%s/%s', x.deletion_id = d1, x.status, x.email = v_email1, x.email_status,
                x.offices_withdrawn, x.public_requests_cancelled, x.files, x.requests)
    into v_t from public.get_my_account_deletion() x;
  v_t := v_t || ' ' || pg_temp.qa007a_err('select cancel_token_hash from public.account_deletions')
      || ' ' || pg_temp.qa007a_val('select count(*) from public.account_deletions');
  perform pg_temp.qa007a_act(v_c2, s2, 3600);
  v_t := v_t || ' C2:' || pg_temp.qa007a_val('select count(*) from public.get_my_account_deletion()')
      || '/' || pg_temp.qa007a_val('select count(*) from public.account_deletions');
  v_out := v_out || pg_temp.qa007a_chk('G01', 'C1, C2', 'estado da carência só para o próprio; token e chave nunca legíveis',
    't/pendente/t/a_enviar/1/1/1/1 permission denied for table account_deletions/42501 1 C2:0/0', v_t);

  -- ---------------------------------------------------------------------------
  -- 6. Desistir na app (story 5)
  -- ---------------------------------------------------------------------------
  perform pg_temp.qa007a_act(v_c1, s1, 3600);
  select format('%s/%s/%s/%s', x.deletion_id = d1, x.status, x.cancelled_at = now(), x.replayed) into v_t
    from public.cancel_account_deletion() x;
  select v_t || ' ' || format('%s/%s', x.deletion_id = d1, x.replayed) into v_t from public.cancel_account_deletion() x;
  v_t := v_t || ' ' || pg_temp.qa007a_val('select count(*) from public.get_my_account_deletion()')
      || ' ' || pg_temp.qa007a_val('select already_pending from public.get_account_deletion_preview()');
  perform set_config('request.path', '/requests', true);
  v_t := v_t || ' ' || pg_temp.qa007a_err('select guard.pre_request()');
  perform set_config('request.path', '', true);
  perform pg_temp.qa007a_act(v_c2, s2, 3600);
  v_t := v_t || ' C2:' || pg_temp.qa007a_err('select * from public.cancel_account_deletion()');
  reset role;
  select v_t || format(' %s/%s/%s/%s', d.cancelled_via, d.cancel_email_status, d.cancel_token_hash is null,
                       (select count(*) from public.consent_grants g where g.client_id = v_c1 and g.status = 'retirada'))
    into v_t from public.account_deletions d where d.id = d1;
  v_out := v_out || pg_temp.qa007a_chk('C01', 'C1, C2', 'desistir (sem nova reautenticação), repetir = o mesmo, conta volta ao normal; acessos retirados não voltam; sem pedido = not_found',
    't/cancelado/t/f t/t 0 false ok C2:not_found/P0002 app/a_enviar/t/2', v_t);

  -- ---------------------------------------------------------------------------
  -- 7. Pedir de novo, email e desistir pelo link (story 3, 5, 9)
  -- ---------------------------------------------------------------------------
  perform pg_temp.qa007a_act(v_c1, s1, 120);
  v_t := pg_temp.qa007a_err(format('select * from public.request_account_deletion(%L, %L, %L)', k1, 'APAGAR', v_cv));
  select x.deletion_id, v_t || ' ' || format('%s/%s/%s', x.deletion_id <> d1, x.outcome, x.replayed)
    into d2, v_t from public.request_account_deletion(k3, 'APAGAR', v_cv) x;
  v_out := v_out || pg_temp.qa007a_chk('C02', 'C1', 'chave de um pedido antigo recusada; pedido novo depois de desistir',
    'invalid_input/22023 t/requested/f', v_t);

  perform pg_temp.qa007a_act(null, null, null, 'service_role');
  select format('%s/%s/%s/%s', x.email = v_email1, x.token ~ '^[A-Za-z0-9_-]{43}$', x.attempt, x.scheduled_for = now() + interval '7 days'),
         x.token
    into v_t, v_token from public.account_deletion_claim_email(d2, 'pedido') x;
  v_t := v_t || ' ' || pg_temp.qa007a_val(format('select count(*) from public.account_deletion_claim_email(%L, ''pedido'')', d2))
      || ' ' || pg_temp.qa007a_val(format('select count(*) from public.account_deletion_claim_email(%L, ''cancelado'')', d2))
      || ' ' || public.account_deletion_record_email(d2, 'pedido', 'not_configured');
  reset role;
  select v_t || ' ' || format('%s/%s', d.cancel_token_hash = encode(extensions.digest(v_token, 'sha256'), 'hex'),
                              d.request_email_attempts) into v_t
    from public.account_deletions d where d.id = d2;
  perform pg_temp.qa007a_act(v_c1, s1, 120);
  v_t := v_t || ' ' || pg_temp.qa007a_val('select email_status from public.get_my_account_deletion()');
  v_out := v_out || pg_temp.qa007a_chk('M01', 'service_role, C1', 'email do pedido: endereço, token de 43 car. (só o hash fica), 1 tentativa; repetir já = nada; sem fornecedor = falhou e o cliente vê',
    't/t/1/t 0 0 falhou t/1 falhou', v_t);

  perform pg_temp.qa007a_act(null, null, null, 'service_role');
  v_t := pg_temp.qa007a_val('select outcome from public.cancel_account_deletion_by_token(''curto'')')
      || ' ' || pg_temp.qa007a_val(format('select outcome from public.cancel_account_deletion_by_token(%L)', repeat('A', 43)))
      || ' ' || pg_temp.qa007a_val('select outcome from public.cancel_account_deletion_by_token(null)');
  perform pg_temp.qa007a_act(null, null, null, 'anon');
  v_t := v_t || ' ' || pg_temp.qa007a_err(format('select * from public.cancel_account_deletion_by_token(%L)', v_token));
  perform pg_temp.qa007a_act(v_c1, s1, 120);
  v_t := v_t || ' ' || pg_temp.qa007a_err(format('select * from public.cancel_account_deletion_by_token(%L)', v_token));
  perform pg_temp.qa007a_act(null, null, null, 'service_role');
  select v_t || ' ' || format('%s/%s/%s/%s', x.outcome, x.deletion_id = d2, x.email = v_email1, x.cancelled_at = now()) into v_t
    from public.cancel_account_deletion_by_token(v_token) x;
  v_t := v_t || ' ' || pg_temp.qa007a_val(format('select outcome from public.cancel_account_deletion_by_token(%L)', v_token));
  reset role;
  select v_t || format(' %s/%s/sessões=%s', d.status, d.cancelled_via,
                       (select count(*) from auth.sessions where user_id = v_c1))
    into v_t from public.account_deletions d where d.id = d2;
  select v_t || ' ' || string_agg(a.action || ':' || a.actor, ',' order by a.id) into v_t
    from public.account_deletion_audit a where a.deletion_id = d2 and a.action in ('cancelled', 'email_failed');
  v_out := v_out || pg_temp.qa007a_chk('T01', 'service_role, anon, C1', 'link: token inválido ou com forma errada = inválido; só a função; token certo cancela e termina TODAS as sessões; uso único',
    'invalid invalid invalid permission denied for function cancel_account_deletion_by_token/42501 permission denied for function cancel_account_deletion_by_token/42501 cancelled/t/t/t invalid cancelado/link/sessões=0 email_failed:tarefa,cancelled:link', v_t);

  perform pg_temp.qa007a_act(null, null, null, 'service_role');
  select string_agg(w.kind, ',' order by w.kind) into v_t from public.account_deletion_pending_work(50) w
   where w.deletion_id in (d1, d2);
  select v_t || ' ' || format('%s/%s', x.email = v_email1, x.token is null) into v_t
    from public.account_deletion_claim_email(d1, 'cancelado') x;
  v_t := v_t || ' ' || public.account_deletion_record_email(d1, 'cancelado', 'sent')
      || ' ' || public.account_deletion_record_email(d1, 'cancelado', 'failed');
  v_out := v_out || pg_temp.qa007a_chk('M02', 'service_role', 'trabalho pendente: os 2 emails de desistência (a 1.ª tentativa sai logo); enviar o de d1; um falhado posterior fica a_tentar',
    'email_cancelado,email_cancelado t/t enviado a_tentar', v_t);

  -- ---------------------------------------------------------------------------
  -- 8. Apagamento final (story 6)
  -- ---------------------------------------------------------------------------
  reset role;
  insert into auth.sessions (id, user_id) values (s1c, v_c1);
  perform pg_temp.qa007a_act(v_c1, s1c, 60);
  select x.deletion_id into d3 from public.request_account_deletion(k4, 'APAGAR', v_cv) x;
  perform pg_temp.qa007a_act(null, null, null, 'service_role');
  v_t := pg_temp.qa007a_val(format('select outcome from public.erase_account(%L)', d3))
      || ' ' || pg_temp.qa007a_val(format('select count(*) from public.account_deletion_claim_erase(%L)', d3))
      || ' ' || pg_temp.qa007a_val(format('select outcome from public.erase_account(%L)', d1))
      || ' ' || pg_temp.qa007a_val(format('select outcome from public.erase_account(%L)', gen_random_uuid()));
  v_out := v_out || pg_temp.qa007a_chk('E01', 'service_role', 'antes da data: nada; pedido desistido e inexistente: nada',
    'not_due 0 cancelled not_found', v_t);

  perform pg_temp.qa007a_act(v_c1, s1c, 60);
  v_t := pg_temp.qa007a_err(format('select * from public.erase_account(%L)', d3));
  perform pg_temp.qa007a_act(null, null, null, 'anon');
  v_t := v_t || ' ' || pg_temp.qa007a_err(format('select * from public.erase_account(%L)', d3))
      || ' ' || pg_temp.qa007a_err('select * from public.account_deletion_pending_work(5)');
  perform pg_temp.qa007a_act(v_adm);
  v_t := v_t || ' ' || pg_temp.qa007a_err(format('select * from public.account_deletion_claim_erase(%L)', d3));
  v_out := v_out || pg_temp.qa007a_chk('E02', 'C1, anon, ADM', 'funções do apagamento só para a função de servidor',
    'permission denied for function erase_account/42501 permission denied for function erase_account/42501 permission denied for function account_deletion_pending_work/42501 permission denied for function account_deletion_claim_erase/42501', v_t);

  perform pg_temp.qa007a_due(d3);
  perform pg_temp.qa007a_act(null, null, null, 'service_role');
  select string_agg(w.kind, ',' order by w.kind) into v_t from public.account_deletion_pending_work(50) w where w.deletion_id = d3;
  select v_t || ' ' || format('%s/%s/%s', x.client_id = v_c1, x.bucket_id, x.object_names = array[p1]) into v_t
    from public.account_deletion_claim_erase(d3) x;
  v_t := v_t || ' ' || pg_temp.qa007a_val(format('select count(*) from public.account_deletion_claim_erase(%L)', d3));
  select v_t || ' ' || format('%s/%s/%s', x.outcome, x.code, x.email is null) into v_t from public.erase_account(d3) x;
  reset role;
  v_t := v_t || ' ' || pg_temp.qa007a_left(v_c1)
      || ' ' || (select format('%s/%s/%s', full_name = v_tag || ' C1', d.last_failure_code, d.erase_claimed_until is null)
                 from public.profiles p, public.account_deletions d where p.id = v_c1 and d.id = d3);
  v_out := v_out || pg_temp.qa007a_chk('E03', 'service_role', 'vencido: na lista, reserva devolve os objetos a remover (reserva única); com objetos ainda no Storage falha sem apagar nada',
    'email_pedido,erase t/request-files/t 0 failed/storage_not_empty/t u=1 s=1 g=2 r=1 f=1 pr=1 n=2 notas=1 obj=1 t/storage_not_empty/t', v_t);

  perform pg_temp.qa007a_rm_objects(v_c1);
  perform pg_temp.qa007a_act(null, null, null, 'service_role');
  select format('%s/%s/%s/%s', x.outcome, x.email = v_email1, x.completed_at = now(), x.code is null) into v_t
    from public.erase_account(d3) x;
  v_t := v_t || ' ' || pg_temp.qa007a_val(format('select outcome || ''/'' || coalesce(email, ''-'') from public.erase_account(%L)', d3))
      || ' ' || pg_temp.qa007a_val(format('select count(*) from public.account_deletion_pending_work(50) where deletion_id = %L', d3));
  reset role;
  v_t := v_t || ' ' || pg_temp.qa007a_left(v_c1);
  v_out := v_out || pg_temp.qa007a_chk('E04', 'service_role', 'Storage vazio: apagado de uma vez (email devolvido só agora); repetir = já concluído, sem email; fora da lista; nada fica',
    'completed/t/t/t already_completed/- 0 u=0 s=0 g=0 r=0 f=0 pr=0 n=0 notas=0 obj=0', v_t);

  select format('%s/%s/%s/%s/%s',
    (select format('%s/%s/%s/%s', p.full_name, p.email like 'apagada-%@conta-apagada.invalid', p.phone is null, p.deleted_at = now())
       from public.profiles p where p.id = v_c1),
    (select count(*) from public.public_request_offers where id = o1),
    (select count(*) from public.notifications where object_id in (r1, pr1)),
    (select count(*) from public.request_files where file_id = f1) + (select count(*) from public.request_items where request_id = r1)
      + (select count(*) from public.request_submissions where request_id = r1) + (select count(*) from public.request_recipients where request_id = r1),
    (select count(*) from public.client_request_batches where client_id = v_c1))
    into v_t;
  v_out := v_out || pg_temp.qa007a_chk('E05', 'servidor', 'perfil "Conta apagada" com o mesmo id, sem email real nem telefone; ofertas, notificações sobre os pedidos e tudo do pedido enviado apagados',
    'Conta apagada/t/t/t/0/0/0/0', v_t);

  select format('ca=%s ra=%s pra=%s avisos=%s apag=%s/%s aud=%s',
    (select count(*) > 0 from public.consent_audit where client_id = v_c1),
    (select count(*) > 0 from public.request_audit where client_id = v_c1),
    (select count(*) from public.public_request_audit where client_id = v_c1),
    (select count(*) from public.privacy_notice_acceptances where user_id = v_c1),
    (select string_agg(status, ',' order by status) from public.account_deletions where client_id = v_c1),
    (select count(*) from public.account_deletions where client_id = v_c1 and cancel_token_hash is not null),
    (select string_agg(action, ',' order by id) from public.account_deletion_audit where deletion_id = d3))
    into v_t;
  v_out := v_out || pg_temp.qa007a_chk('E06', 'servidor', 'fica só o que D2 conserva (auditorias sem conteúdo, aceitação do aviso, histórico do apagamento sem tokens)',
    'ca=t ra=t pra=2 avisos=1 apag=cancelado,cancelado,concluido/0 aud=requested,grants_withdrawn,public_requests_cancelled,sessions_ended,failed,completed', v_t);

  select format('%s %s %s/%s', pg_temp.qa007a_left(v_c2),
    (select count(*) from public.consent_grants where client_id = v_c2 and status = 'ativa'),
    (select cancelled_at is null from public.public_requests where id = pr2),
    (select count(*) from public.requests where id = r2))
    into v_t;
  v_out := v_out || pg_temp.qa007a_chk('E07', 'C2', 'outro cliente intacto',
    'u=1 s=1 g=1 r=1 f=1 pr=1 n=1 notas=0 obj=1 1 t/1', v_t);

  -- O email volta a poder registar-se; o perfil apagado não se altera
  v_t := pg_temp.qa007a_err(format($s$insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at,
                          raw_app_meta_data, raw_user_meta_data, created_at, updated_at, is_sso_user, is_anonymous)
           values (%L, '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', %L, '', now(),
                   '{"provider":"email","providers":["email"]}', '{}', now(), now(), false, false)$s$, v_c4, v_email1))
      || ' ' || pg_temp.qa007a_err(format('insert into public.profiles (id, role, full_name, email) values (%L, ''cliente'', ''Nova'', %L)', v_c4, v_email1))
      || ' ' || pg_temp.qa007a_err(format('update public.profiles set full_name = ''x'' where id = %L', v_c1))
      || ' ' || pg_temp.qa007a_err(format('insert into public.profiles (id, role, full_name, email) values (%L, ''cliente'', ''Sem auth'', %L)', gen_random_uuid(), v_tag || '-x@example.invalid'))
      || ' ' || pg_temp.qa007a_err(format('update public.profiles set id = gen_random_uuid() where id = %L', v_c4));
  delete from auth.users where id = v_c4;
  v_t := v_t || ' ' || (select count(*) from public.profiles where id = v_c4);
  v_out := v_out || pg_temp.qa007a_chk('E08', 'servidor', 'mesmo email numa conta nova; perfil apagado imutável; perfil sem Auth recusado; id fixo; apagar um utilizador sem histórico ainda leva o perfil',
    'ok ok O perfil de uma conta apagada não se altera/42501 O perfil precisa de um utilizador de Auth/23503 O id do perfil não muda/42501 0', v_t);

  -- ---------------------------------------------------------------------------
  -- 9. Falha a meio: tudo desfeito, depois repete (story 6)
  -- ---------------------------------------------------------------------------
  perform pg_temp.qa007a_act(v_c3, s3, 60);
  select x.deletion_id into d4 from public.request_account_deletion(gen_random_uuid(), 'APAGAR', v_cv) x;
  reset role;
  select format('%s/%s', (select string_agg(g.status::text, ',' order by g.status::text) from public.consent_grants g where g.client_id = v_c3),
                (select count(*) from public.public_request_choices c where c.client_id = v_c3))
    into v_t;
  v_out := v_out || pg_temp.qa007a_chk('R06', 'servidor', 'C3 com uma escolha (006b) à espera do prémio: as duas concessões, incluindo a da escolha, ficam retiradas',
    'retirada,retirada/1', v_t);
  perform pg_temp.qa007a_due(d4);
  perform pg_temp.qa007a_rm_objects(v_c3);
  execute $f$create function pg_temp.qa007a_boom() returns trigger language plpgsql as $b$
    begin raise exception 'qa_boom'; end $b$ $f$;
  create trigger qa007a_boom before delete on public.client_files for each row execute function pg_temp.qa007a_boom();
  perform pg_temp.qa007a_act(null, null, null, 'service_role');
  select format('%s/%s', x.outcome, x.code) into v_t from public.erase_account(d4) x;
  reset role;
  v_t := v_t || ' ' || pg_temp.qa007a_left(v_c3)
      || ' ' || (select format('%s/%s/%s', p.full_name = v_tag || ' C3', p.deleted_at is null, d.status)
                 from public.profiles p, public.account_deletions d where p.id = v_c3 and d.id = d4)
      || ' ctx=' || (select count(*) from private.account_erasure_context);
  drop trigger qa007a_boom on public.client_files;
  perform pg_temp.qa007a_act(null, null, null, 'service_role');
  v_t := v_t || ' ' || pg_temp.qa007a_val(format('select outcome from public.erase_account(%L)', d4));
  reset role;
  v_t := v_t || ' ' || pg_temp.qa007a_left(v_c3) || ' ctx=' || (select count(*) from private.account_erasure_context)
      || ' esc=' || (select count(*) from public.public_request_choices where client_id = v_c3 or offer_id = o3)
      || ' of=' || (select count(*) from public.public_request_offers where id = o3);
  v_out := v_out || pg_temp.qa007a_chk('E09', 'service_role', 'erro a meio: nada fica a meio (conta, dados e perfil intactos), falha registada só com código; a corrida seguinte conclui',
    'failed/qa_boom u=1 s=1 g=2 r=2 f=1 pr=1 n=2 notas=0 obj=0 t/t/pendente ctx=0 completed u=0 s=0 g=0 r=0 f=0 pr=0 n=0 notas=0 obj=0 ctx=0 esc=0 of=0', v_t);

  -- As regras "não se apaga" continuam fora do apagamento
  v_t := pg_temp.qa007a_err(format('delete from public.requests where id = %L', r2))
      || ' ' || pg_temp.qa007a_err(format('delete from public.consent_grants where client_id = %L', v_c2))
      || ' ' || pg_temp.qa007a_err(format('delete from public.public_requests where id = %L', pr2))
      || ' ' || pg_temp.qa007a_err('delete from public.consent_audit where id = (select min(id) from public.consent_audit)')
      || ' ' || pg_temp.qa007a_err(format('delete from public.account_deletions where id = %L', d1))
      || ' ' || pg_temp.qa007a_err(format('update public.account_deletions set scheduled_for = now() where id = %L', d1))
      || ' ' || pg_temp.qa007a_err(format('update public.account_deletions set status = ''pendente'' where id = %L', d1))
      || ' ' || pg_temp.qa007a_err('delete from public.account_deletion_audit')
      || ' ' || pg_temp.qa007a_err(format('update public.consent_grants set status = ''retirada'' where client_id = %L and status = ''ativa''', v_ma));
  insert into public.consent_grants (client_id, office_id, status, consent_version, created_by)
    values (v_c2, v_b, 'pendente', v_ver, v_mb);
  v_t := v_t || ' ' || split_part(pg_temp.qa007a_err(format('update public.consent_grants set status = ''retirada'' where client_id = %L and office_id = %L', v_c2, v_b)), '/', 2);
  v_out := v_out || pg_temp.qa007a_chk('N01', 'postgres', 'fora do contexto do apagamento: pedidos, concessões, pedidos públicos, auditorias e o pedido de apagamento não se apagam nem mudam; pendente -> retirada continua proibida',
    'Os pedidos não se apagam/42501 As concessões não se apagam/42501 O pedido público não se apaga/42501 A auditoria só aceita INSERT/42501 O pedido de apagamento não se apaga/42501 O pedido de apagamento não muda/42501 Transição de estado não permitida/23514 A auditoria só aceita INSERT/42501 ok 23514', v_t);

  -- ---------------------------------------------------------------------------
  -- 10. Admin, tarefa agendada e Vault
  -- ---------------------------------------------------------------------------
  perform pg_temp.qa007a_act(v_adm);
  select format('%s/%s/%s/%s/%s', x.pending >= 0, x.cancelled >= 2, x.completed >= 2, x.failed_30d >= 2, x.overdue >= 0)
    into v_t from public.admin_account_deletion_counts() x;
  perform pg_temp.qa007a_act(v_ma);
  v_t := v_t || ' ' || pg_temp.qa007a_err('select * from public.admin_account_deletion_counts()');
  v_out := v_out || pg_temp.qa007a_chk('A01', 'ADM, MA', 'admin: só contagens agregadas; mediador não',
    't/t/t/t/t not_authorized/42501', v_t);

  reset role;
  select format('%s/%s/%s', j.schedule, j.command, j.active) into v_t from cron.job j where j.jobname = 'account-deletion-tick';
  v_out := v_out || pg_temp.qa007a_chk('K01', 'servidor', 'tarefa agendada de 5 em 5 minutos',
    '*/5 * * * */select private.account_deletion_tick()/t', v_t);

  -- ---------------------------------------------------------------------------
  -- 11. Cobertura, privilégios e RLS
  -- ---------------------------------------------------------------------------
  select count(*) into v_n from private.account_erasure_uncovered();
  create table public.qa007a_fake (id uuid primary key, client_id uuid references public.profiles (id), owner_ref uuid);
  select v_n || ' ' || string_agg(u.table_name || '.' || u.column_name, ',' order by u.column_name) into v_t
    from private.account_erasure_uncovered() u;
  drop table public.qa007a_fake;
  v_out := v_out || pg_temp.qa007a_chk('V01', 'servidor', 'cobertura: 0 colunas sem tratamento; uma tabela nova com ids de cliente é detetada',
    '0 public.qa007a_fake.client_id,public.qa007a_fake.owner_ref', v_t);

  select format('rls=%s defsp=%s anon=%s svc_only=%s/%s cli=%s',
    (select count(*) from pg_class where relrowsecurity and oid in ('public.account_deletions'::regclass,
       'public.account_deletion_audit'::regclass, 'private.account_erasure_context'::regclass)),
    (select count(*) from pg_proc p join pg_namespace n on n.oid = p.pronamespace
      where n.nspname in ('public', 'private', 'guard') and p.prosecdef
        and (p.proname like '%account_delet%' or p.proname like '%account_eras%' or p.proname in ('erase_account', 'pre_request', 'session_auth_at'))
        and not (coalesce(p.proconfig, '{}') @> array['search_path=""'])),
    (select count(*) from pg_proc p join pg_namespace n on n.oid = p.pronamespace
      where n.nspname in ('public', 'private')
        and (p.proname like '%account_delet%' or p.proname like '%account_eras%' or p.proname in ('erase_account', 'session_auth_at'))
        and has_function_privilege('anon', p.oid, 'execute')),
    (select count(*) from pg_proc p join pg_namespace n on n.oid = p.pronamespace
      where n.nspname = 'public' and p.proname in ('account_deletion_pending_work', 'account_deletion_claim_email',
        'account_deletion_record_email', 'account_deletion_claim_erase', 'account_deletion_record_failure', 'erase_account',
        'cancel_account_deletion_by_token')
        and has_function_privilege('service_role', p.oid, 'execute') and not has_function_privilege('authenticated', p.oid, 'execute')),
    (select count(*) from pg_proc p join pg_namespace n on n.oid = p.pronamespace
      where n.nspname = 'public' and p.proname in ('account_deletion_pending_work', 'account_deletion_claim_email',
        'account_deletion_record_email', 'account_deletion_claim_erase', 'account_deletion_record_failure', 'erase_account',
        'cancel_account_deletion_by_token')),
    (select count(*) from pg_proc p join pg_namespace n on n.oid = p.pronamespace
      where n.nspname = 'public' and p.proname in ('get_account_deletion_preview', 'request_account_deletion',
        'get_my_account_deletion', 'cancel_account_deletion', 'admin_account_deletion_counts')
        and has_function_privilege('authenticated', p.oid, 'execute')))
    into v_t;
  v_out := v_out || pg_temp.qa007a_chk('Z01', 'servidor', 'RLS nas 3 tabelas novas; SECURITY DEFINER com search_path vazio; anon sem EXECUTE; 7 funções só da função de servidor; 5 RPCs da app',
    'rls=3 defsp=0 anon=0 svc_only=7/7 cli=5', v_t);

  perform pg_temp.qa007a_act(v_c2, s2, 3600);
  v_t := pg_temp.qa007a_err('insert into public.account_deletions (client_id, idempotency_key, consequences_version, scheduled_for) values (auth.uid(), gen_random_uuid(), ' || quote_literal(v_cv) || ', now() + interval ''1 day'')')
      || ' ' || pg_temp.qa007a_err('update public.account_deletions set status = ''cancelado''')
      || ' ' || pg_temp.qa007a_err('select count(*) from private.account_erasure_context')
      || ' ' || pg_temp.qa007a_err(format('select private.account_erasure_begin(%L, ''erase'')', v_c1))
      || ' ' || pg_temp.qa007a_err('select private.account_deletion_ping()');
  v_out := v_out || pg_temp.qa007a_chk('Z02', 'C2', 'a app não escreve no apagamento nem abre o contexto do apagamento',
    'permission denied for table account_deletions/42501 permission denied for table account_deletions/42501 permission denied for table account_erasure_context/42501 permission denied for function account_erasure_begin/42501 permission denied for function account_deletion_ping/42501', v_t);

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
    message = format(E'QA 007a: %s PASS, %s FAIL (de %s linhas). Erro propositado: ROLLBACK feito, nada ficou gravado.\n%s',
                     v_pass, v_fail, cardinality(v_out), array_to_string(v_out, E'\n'));
end
$qa$;
