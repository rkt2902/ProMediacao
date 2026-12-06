-- =============================================================================
-- QA 005a O cliente pede um seguro: matriz de isolamento e regras do servidor
-- Ficheiro : supabase/tests/005a_isolation_matrix.sql
-- Data     : 2026-12-03
-- Spec     : docs/features/005-pedidos-cliente/02-spec.md (US 1, 4.1 a 4.3, 5,
--            6.1, 6.4, 6.5 na parte da 005a, 7)
-- Requer   : 001 a 004a2 e 20261203120000_005a_client_requests.
--
-- COMO CORRER (SQL Editor do Supabase, ou API de gestão, como postgres)
--   Colar o ficheiro inteiro e correr. TERMINA SEMPRE EM ERRO, de propósito: o
--   erro é o relatório ("QA 005a: N PASS, N FAIL ...") e faz o ROLLBACK de tudo
--   (utilizadores, escritórios, concessões, pedidos, envios, notificações,
--   auditoria, registo de limites e as funções auxiliares pg_temp.qa005_*).
--
-- COMO SIMULA (igual à 002/003/004a)
--   Papéis: set local role authenticated|anon + request.jwt.claims e
--   request.jwt.claim.sub. Auxiliares temporárias: act (muda de utilizador),
--   try (corre SQL e devolve 'ok' ou a mensagem do erro), val (1.º valor).
--   O duplo toque é simulado por repetição sequencial com a mesma chave (a
--   concorrência real é serializada por pg_advisory_xact_lock e pela chave
--   única (client_id, idempotency_key)).
--
-- Dados (novos, @example.invalid, nomes "qa005a-..."):
--   escritórios A, B, D e X (X ordena-se entre A e B: "A", "AX", "B", "D");
--   MA e MA2 (A), MB (B), MD (D); C1 (ativa A), C2 (ativa A, B e D),
--   C3 (pendente A), C4 (retirada A), C5 (sem concessão), C6 (ativa A, email
--   por confirmar), C7 (ativa A; 1 envio antigo, de há 25 h), C8 (ativa A e B),
--   ADM; anónimo.
-- =============================================================================

do $qa$
declare
  v_tag  text := 'qa005a-' || substr(replace(gen_random_uuid()::text, '-', ''), 1, 10);
  v_ver  text;
  v_a    uuid := gen_random_uuid();
  v_b    uuid := gen_random_uuid();
  v_d    uuid := gen_random_uuid();
  v_x    uuid := gen_random_uuid();
  v_ma   uuid := gen_random_uuid();
  v_ma2  uuid := gen_random_uuid();
  v_mb   uuid := gen_random_uuid();
  v_md   uuid := gen_random_uuid();
  v_c1   uuid := gen_random_uuid();
  v_c2   uuid := gen_random_uuid();
  v_c3   uuid := gen_random_uuid();
  v_c4   uuid := gen_random_uuid();
  v_c5   uuid := gen_random_uuid();
  v_c6   uuid := gen_random_uuid();
  v_c7   uuid := gen_random_uuid();
  v_c8   uuid := gen_random_uuid();
  v_adm  uuid := gen_random_uuid();
  k_c2   uuid := gen_random_uuid();
  v_note text := 'Tenho diabetes e comprei uma bicicleta elétrica; adotei um cão.';
  b_c2   uuid;
  ids_a  uuid[];
  ids_b  uuid[];
  ids_c2 uuid[];
  r_c1   uuid;
  v_old  uuid;
  v_out  text[] := '{}';
  v_t    text;
  v_t2   text;
  v_n    int;
  v_n2   int;
  i      int;
  v_pass int; v_fail int;
begin
  -- ---------------------------------------------------------------------------
  -- 0. Auxiliares temporárias (desaparecem no ROLLBACK)
  -- ---------------------------------------------------------------------------
  execute $f$
    create function pg_temp.qa005_act(p_uid uuid) returns void language plpgsql as $b$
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
    create function pg_temp.qa005_try(p_sql text) returns text language plpgsql as $b$
    begin
      execute p_sql;
      return 'ok';
    exception when others then
      return sqlerrm;
    end $b$ $f$;
  -- Como try, mas com o SQLSTATE e o details: "message/sqlstate/details"
  execute $f$
    create function pg_temp.qa005_err(p_sql text) returns text language plpgsql as $b$
    declare v_d text;
    begin
      execute p_sql;
      return 'ok';
    exception when others then
      get stacked diagnostics v_d = pg_exception_detail;
      return sqlerrm || '/' || sqlstate || coalesce('/' || nullif(v_d, ''), '');
    end $b$ $f$;
  execute $f$
    create function pg_temp.qa005_val(p_sql text) returns text language plpgsql as $b$
    declare v text;
    begin
      execute p_sql into v;
      return coalesce(v, 'null');
    exception when others then
      return 'ERR:' || sqlerrm;
    end $b$ $f$;
  execute $f$
    create function pg_temp.qa005_chk(p_id text, p_who text, p_desc text, p_exp text, p_got text) returns text
    language sql as $b$
      select format('%s | %s | %s | %s | esperado: %s | obtido: %s',
                    case when p_exp = p_got then 'PASS' else 'FAIL' end, p_id, p_who, p_desc, p_exp, p_got)
    $b$ $f$;

  -- ---------------------------------------------------------------------------
  -- 1. Preparação (como postgres)
  -- ---------------------------------------------------------------------------
  perform set_config('request.jwt.claims', '', true);
  perform set_config('request.jwt.claim.sub', '', true);
  v_ver := public.current_consent_version();
  if to_regprocedure('public.create_client_requests(uuid, uuid[], text[], text)') is null then
    raise exception 'Preparação: migração 005a por aplicar';
  end if;

  insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at,
                          raw_app_meta_data, raw_user_meta_data, created_at, updated_at, is_sso_user, is_anonymous,
                          last_sign_in_at)
  select u.id, '00000000-0000-0000-0000-000000000000'::uuid, 'authenticated', 'authenticated',
         v_tag || '-' || u.k || '@example.invalid', '', case when u.k = 'c6' then null else now() end,
         '{"provider":"email","providers":["email"]}'::jsonb, '{}'::jsonb, now(), now(), false, false, now()
  from (values (v_ma, 'ma'), (v_ma2, 'ma2'), (v_mb, 'mb'), (v_md, 'md'), (v_c1, 'c1'), (v_c2, 'c2'),
               (v_c3, 'c3'), (v_c4, 'c4'), (v_c5, 'c5'), (v_c6, 'c6'), (v_c7, 'c7'), (v_c8, 'c8'),
               (v_adm, 'adm')) as u(id, k);
  insert into public.profiles (id, role, full_name, email)
  select u.id, u.r::public.app_role, v_tag || ' ' || upper(u.k), v_tag || '-' || u.k || '@example.invalid'
  from (values (v_ma, 'ma', 'mediador'), (v_ma2, 'ma2', 'mediador'), (v_mb, 'mb', 'mediador'),
               (v_md, 'md', 'mediador'), (v_c1, 'c1', 'cliente'), (v_c2, 'c2', 'cliente'),
               (v_c3, 'c3', 'cliente'), (v_c4, 'c4', 'cliente'), (v_c5, 'c5', 'cliente'),
               (v_c6, 'c6', 'cliente'), (v_c7, 'c7', 'cliente'), (v_c8, 'c8', 'cliente'),
               (v_adm, 'adm', 'admin')) as u(id, k, r);
  insert into public.offices (id, name) values
    (v_a, v_tag || ' A'), (v_x, v_tag || ' AX'), (v_b, v_tag || ' B'), (v_d, v_tag || ' D');
  insert into public.office_members (user_id, office_id) values
    (v_ma, v_a), (v_ma2, v_a), (v_mb, v_b), (v_md, v_d);
  insert into public.consent_grants (client_id, office_id, status, consent_version, created_by) values
    (v_c1, v_a, 'ativa', v_ver, v_ma),
    (v_c2, v_a, 'ativa', v_ver, v_ma), (v_c2, v_b, 'ativa', v_ver, v_mb), (v_c2, v_d, 'ativa', v_ver, v_md),
    (v_c3, v_a, 'pendente', v_ver, v_ma),
    (v_c4, v_a, 'ativa', v_ver, v_ma),
    (v_c6, v_a, 'ativa', v_ver, v_ma),
    (v_c7, v_a, 'ativa', v_ver, v_ma),
    (v_c8, v_a, 'ativa', v_ver, v_ma), (v_c8, v_b, 'ativa', v_ver, v_mb);
  -- C4 retira o acesso a A
  perform pg_temp.qa005_act(v_c4);
  update public.consent_grants set status = 'retirada' where client_id = v_c4 and office_id = v_a;
  reset role;
  -- C7: um envio antigo (há 25 h), fora da janela de 24 h
  insert into public.client_request_batches (client_id, idempotency_key, fingerprint, created_at)
    values (v_c7, gen_random_uuid(), md5('antigo'), now() - interval '25 hours');

  -- ---------------------------------------------------------------------------
  -- 2. Criar (story 1, 4.1, matriz: C2 a A e B)
  -- ---------------------------------------------------------------------------
  perform pg_temp.qa005_act(v_c2);
  select string_agg(x.outcome || ':' || x.replayed, ',') , count(distinct x.batch_id), count(*)
    into v_t, v_n2, v_n
  from public.create_client_requests(k_c2, array[v_b, v_a], array['pets', 'acidentes_pessoais'], '  ' || v_note || '  ') x;
  v_out := v_out || pg_temp.qa005_chk('T01', 'C2', 'pedir 2 tipos a A e B no mesmo envio: 4 pedidos, 1 envio',
    '4 linhas created:false, 1 envio', format('%s linhas %s, %s envio', v_n,
      case when v_t = 'created:false,created:false,created:false,created:false' then 'created:false' else v_t end, v_n2));

  reset role;
  select b.id into b_c2 from public.client_request_batches b where b.client_id = v_c2;
  select array_agg(bi.request_id order by bi.request_id) into ids_c2
    from public.client_request_batch_items bi where bi.batch_id = b_c2;
  select array_agg(r.request_id) into ids_a from public.request_recipients r
    where r.request_id = any (ids_c2) and r.office_id = v_a;
  select array_agg(r.request_id) into ids_b from public.request_recipients r
    where r.request_id = any (ids_c2) and r.office_id = v_b;
  select format('rec=%s origem=%s nota=%s etapa=%s lista_catalogo=%s autor=%s batch_A=%s batch_B=%s batch_AeB_diferentes=%s envio_fora=%s',
                (select string_agg(distinct c::text, '/') from (select count(*) c from public.request_recipients r
                   where r.request_id = any (ids_c2) group by r.request_id) z),
                (select string_agg(distinct q.origin, '/') from public.requests q where q.id = any (ids_c2)),
                (select bool_and(q.message = v_note) from public.requests q where q.id = any (ids_c2)),
                (select string_agg(distinct q.stage::text, '/') from public.requests q where q.id = any (ids_c2)),
                (select bool_and(n.items = n.cat) from (
                   select q.id, (select count(*) from public.request_items i where i.request_id = q.id and i.source = 'catalogo') items,
                          (select count(*) from public.insurance_type_items ci where ci.type_code = q.insurance_type_code and ci.active) cat
                   from public.requests q where q.id = any (ids_c2)) n),
                (select bool_and(q.author_id = v_c2) from public.requests q where q.id = any (ids_c2)),
                (select count(distinct q.batch_id) from public.requests q where q.id = any (ids_a)),
                (select count(distinct q.batch_id) from public.requests q where q.id = any (ids_b)),
                (select count(distinct q.batch_id) from public.requests q where q.id = any (ids_c2)) = 2,
                (select count(*) from public.requests q where q.batch_id = b_c2))
    into v_t;
  v_out := v_out || pg_temp.qa005_chk('T02', 'servidor', 'cada pedido: 1 destinatário, origem cliente, nota aparada, etapa 1, lista do catálogo, lote por escritório (≠ envio)',
    'rec=1 origem=cliente nota=t etapa=1 lista_catalogo=t autor=t batch_A=1 batch_B=1 batch_AeB_diferentes=t envio_fora=0', v_t);

  -- Notificações (1.5): 1 por pedido e por mediador do destinatário, sem nota
  select format('MA=%s MA2=%s MB=%s MD=%s titulo=%s corpo_nulo=%s sem_nota=%s objeto=%s',
                (select count(*) from public.notifications n where n.recipient_id = v_ma and n.kind = 'pedido_cliente'),
                (select count(*) from public.notifications n where n.recipient_id = v_ma2 and n.kind = 'pedido_cliente'),
                (select count(*) from public.notifications n where n.recipient_id = v_mb and n.kind = 'pedido_cliente'),
                (select count(*) from public.notifications n where n.recipient_id = v_md and n.kind = 'pedido_cliente'),
                (select bool_and(n.title in (v_tag || ' C2 iniciou um pedido de Pets', v_tag || ' C2 iniciou um pedido de Acidentes Pessoais'))
                   from public.notifications n where n.kind = 'pedido_cliente' and n.object_id = any (ids_c2)),
                (select bool_and(n.body is null) from public.notifications n where n.object_id = any (ids_c2)),
                (select bool_and(n.title not ilike '%diabetes%' and n.title not ilike '%bicicleta%')
                   from public.notifications n where n.object_id = any (ids_c2)),
                (select bool_and((n.recipient_id in (v_ma, v_ma2) and n.object_id = any (ids_a))
                              or (n.recipient_id = v_mb and n.object_id = any (ids_b)))
                   from public.notifications n where n.object_id = any (ids_c2)))
    into v_t;
  v_out := v_out || pg_temp.qa005_chk('T03', 'servidor', 'notificação a cada mediador do destinatário, só nome e tipo, sem a nota',
    'MA=2 MA2=2 MB=2 MD=0 titulo=t corpo_nulo=t sem_nota=t objeto=t', v_t);

  -- Auditoria (como na 002)
  select format('%s/%s', count(*), count(*) filter (where a.actor_id = v_c2 and a.action = 'created'))
    into v_t from public.request_audit a where a.request_id = any (ids_c2);
  v_out := v_out || pg_temp.qa005_chk('T04', 'servidor', 'auditoria created por pedido, actor = cliente', '4/4', v_t);

  -- ---------------------------------------------------------------------------
  -- 3. Idempotência (duplo toque, repetição depois de falha de rede)
  -- ---------------------------------------------------------------------------
  perform pg_temp.qa005_act(v_c2);
  select format('%s %s mesmo_envio=%s mesmos_pedidos=%s', count(*), string_agg(distinct x.outcome || ':' || x.replayed, ','),
                bool_and(x.batch_id = b_c2),
                (select array_agg(y order by y) from unnest(array_agg(x.request_id)) y) = ids_c2)
    into v_t
  from public.create_client_requests(k_c2, array[v_a, v_b], array['acidentes_pessoais', 'pets'], v_note) x;
  reset role;
  v_t := v_t || format(' pedidos=%s envios=%s notif=%s',
    (select count(*) from public.requests q where q.client_id = v_c2),
    (select count(*) from public.client_request_batches b where b.client_id = v_c2),
    (select count(*) from public.notifications n where n.kind = 'pedido_cliente' and n.object_id in
       (select q.id from public.requests q where q.client_id = v_c2)));
  v_out := v_out || pg_temp.qa005_chk('T05', 'C2', 'mesma chave e mesmo conteúdo (ordem diferente): devolve o mesmo, nada novo',
    '4 created:true mesmo_envio=t mesmos_pedidos=t pedidos=4 envios=1 notif=6', v_t);

  perform pg_temp.qa005_act(v_c2);
  v_t := pg_temp.qa005_err(format('select * from public.create_client_requests(%L, array[%L]::uuid[], array[''pets''], null)', k_c2, v_a));
  v_out := v_out || pg_temp.qa005_chk('T06', 'C2', 'mesma chave com conteúdo diferente', 'idempotency_key_reused/22023', v_t);

  -- ---------------------------------------------------------------------------
  -- 4. Recusados: sem concessão, papel, email, forma (matriz e 1.4)
  -- ---------------------------------------------------------------------------
  perform pg_temp.qa005_act(v_c1);
  v_t := pg_temp.qa005_err(format('select * from public.create_client_requests(gen_random_uuid(), array[%L]::uuid[], array[''vida''], null)', v_b));
  v_out := v_out || pg_temp.qa005_chk('T07', 'C1', 'pedir a B (sem concessão)', 'office_not_available/42501/' || v_b, v_t);
  v_t := '';
  foreach v_old in array array[v_c3, v_c4, v_c5] loop
    perform pg_temp.qa005_act(v_old);
    v_t := v_t || pg_temp.qa005_err(format('select * from public.create_client_requests(gen_random_uuid(), array[%L]::uuid[], array[''vida''], null)', v_a)) || ';';
  end loop;
  v_out := v_out || pg_temp.qa005_chk('T08', 'C3/C4/C5', 'pedir a A com concessão pendente, retirada ou sem concessão',
    repeat('office_not_available/42501/' || v_a || ';', 3), v_t);
  perform pg_temp.qa005_act(v_c1);
  v_t := pg_temp.qa005_err(format('select * from public.create_client_requests(gen_random_uuid(), array[%L]::uuid[], array[''vida''], null)', gen_random_uuid()));
  v_out := v_out || pg_temp.qa005_chk('T09', 'C1', 'escritório inexistente: mesma resposta que sem concessão',
    'office_not_available/42501', regexp_replace(v_t, '/[0-9a-f-]{36}$', ''));

  -- Atomicidade: escritório sem concessão no meio (A, AX, B por nome)
  perform pg_temp.qa005_act(v_c2);
  v_t := pg_temp.qa005_err(format('select * from public.create_client_requests(gen_random_uuid(), array[%L, %L, %L]::uuid[], array[''vida'', ''saude''], null)', v_b, v_x, v_a));
  reset role;
  v_t := v_t || format(' pedidos=%s envios=%s notif=%s audit=%s',
    (select count(*) from public.requests q where q.client_id = v_c2),
    (select count(*) from public.client_request_batches b where b.client_id = v_c2),
    (select count(*) from public.notifications n where n.kind = 'pedido_cliente' and n.object_id in
       (select q.id from public.requests q where q.client_id = v_c2)),
    (select count(*) from public.request_audit a where a.client_id = v_c2));
  v_out := v_out || pg_temp.qa005_chk('T10', 'C2', 'envio a A, AX (sem concessão) e B: recusado e nada criado (nem A)',
    'office_not_available/42501/' || v_x || ' pedidos=4 envios=1 notif=6 audit=4', v_t);

  -- Papéis
  v_t := '';
  foreach v_old in array array[v_ma, v_adm] loop
    perform pg_temp.qa005_act(v_old);
    v_t := v_t || pg_temp.qa005_err(format('select * from public.create_client_requests(gen_random_uuid(), array[%L]::uuid[], array[''vida''], null)', v_a)) || ';';
  end loop;
  v_out := v_out || pg_temp.qa005_chk('T11', 'MA/ADM', 'mediador ou admin a pedir como cliente', 'not_authorized/42501;not_authorized/42501;', v_t);
  perform pg_temp.qa005_act(v_c6);
  v_t := pg_temp.qa005_err(format('select * from public.create_client_requests(gen_random_uuid(), array[%L]::uuid[], array[''vida''], null)', v_a));
  v_out := v_out || pg_temp.qa005_chk('T12', 'C6', 'email por confirmar (6.4)', 'email_not_confirmed/42501', v_t);

  -- Forma
  perform pg_temp.qa005_act(v_c2);
  v_t := pg_temp.qa005_err(format('select * from public.create_client_requests(gen_random_uuid(), array[%L,%L,%L,%L]::uuid[], array[''vida''], null)', v_a, v_b, v_d, v_x))
    || ';' || pg_temp.qa005_err(format('select * from public.create_client_requests(gen_random_uuid(), array[%L,%L]::uuid[], array[''vida''], null)', v_a, v_a))
    || ';' || pg_temp.qa005_err(format('select * from public.create_client_requests(gen_random_uuid(), array[]::uuid[], array[''vida''], null)'))
    || ';' || pg_temp.qa005_err(format('select * from public.create_client_requests(gen_random_uuid(), array[%L]::uuid[], array[''vida'',''saude'',''pets'',''obras'',''automovel'',''doencas_graves''], null)', v_a))
    || ';' || pg_temp.qa005_err(format('select * from public.create_client_requests(gen_random_uuid(), array[%L]::uuid[], array[''vida'',''vida''], null)', v_a))
    || ';' || pg_temp.qa005_err(format('select * from public.create_client_requests(gen_random_uuid(), array[%L]::uuid[], array[''nao_existe''], null)', v_a))
    || ';' || pg_temp.qa005_err(format('select * from public.create_client_requests(gen_random_uuid(), array[%L]::uuid[], array[''vida''], %L)', v_a, repeat('x', 501)))
    || ';' || pg_temp.qa005_err(format('select * from public.create_client_requests(null, array[%L]::uuid[], array[''vida''], null)', v_a));
  v_out := v_out || pg_temp.qa005_chk('T13', 'C2', 'forma: 4 escritórios, repetido, nenhum, 6 tipos, tipo repetido, desconhecido, nota 501, sem chave',
    'invalid_input/22023/offices;invalid_input/22023/offices;invalid_input/22023/offices;invalid_input/22023/types;'
    || 'invalid_input/22023/types;invalid_input/22023/nao_existe;note_too_long/22001/500;invalid_input/22023/idempotency_key', v_t);
  -- Nota com 500 caracteres passa; 3 escritórios passam
  select count(*) into v_n from public.create_client_requests(gen_random_uuid(), array[v_a, v_b, v_d], array['vida'], repeat('y', 500)) x
    where x.outcome = 'created';
  v_out := v_out || pg_temp.qa005_chk('T14', 'C2', '3 escritórios e nota de 500 caracteres: permitido', '3', v_n::text);
  reset role;

  -- ---------------------------------------------------------------------------
  -- 5. Isolamento (matriz: MA, MB, ADM, anónimo)
  -- ---------------------------------------------------------------------------
  perform pg_temp.qa005_act(v_ma);
  select format('req_B=%s rec_B=%s envios=%s ligacoes=%s envio_rpc=%s lotes_rpc=%s pelo_batch=%s req_A=%s lote_A_so_A=%s grants_B=%s limites=%s',
                (select count(*) from public.requests q where q.id = any (ids_b)),
                (select count(*) from public.request_recipients r where r.request_id = any (ids_b)),
                (select count(*) from public.client_request_batches),
                (select count(*) from public.client_request_batch_items),
                (select count(*) from public.get_client_request_batch(b_c2)),
                (select count(*) from public.get_my_request_batches(ids_c2)),
                (select count(*) from public.requests q where q.batch_id = b_c2),
                (select count(*) from public.requests q where q.id = any (ids_a)),
                (select count(*) from public.requests q where q.batch_id in
                   (select q2.batch_id from public.requests q2 where q2.id = any (ids_a))),
                (select count(*) from public.consent_grants g where g.client_id = v_c2 and g.office_id <> v_a),
                pg_temp.qa005_try('select count(*) from public.client_request_limit_events'))
    into v_t;
  v_out := v_out || pg_temp.qa005_chk('T15', 'MA', 'pedidos, destinatários, envio e batch de C2 com B; concessões de C2 com B',
    'req_B=0 rec_B=0 envios=0 ligacoes=0 envio_rpc=0 lotes_rpc=0 pelo_batch=0 req_A=2 lote_A_so_A=2 grants_B=0 limites=permission denied for table client_request_limit_events', v_t);
  select format('nota=%s origem=%s rec=%s', bool_and(g.message = v_note), string_agg(distinct g.origin, '/'),
                (select count(*) from public.request_recipients r where r.request_id = any (ids_a)))
    into v_t from unnest(ids_a) rid cross join lateral public.get_request(rid) g;
  v_out := v_out || pg_temp.qa005_chk('T16', 'MA', 'lê os seus 2 pedidos com a nota da cliente e 1 destinatário cada', 'nota=t origem=cliente rec=2', v_t);

  perform pg_temp.qa005_act(v_mb);
  select format('req_A=%s rec_A=%s envios=%s notif_A=%s req_B=%s',
                (select count(*) from public.requests q where q.id = any (ids_a)),
                (select count(*) from public.request_recipients r where r.request_id = any (ids_a)),
                (select count(*) from public.client_request_batches),
                (select count(*) from public.notifications n where n.object_id = any (ids_a)),
                (select count(*) from public.requests q where q.id = any (ids_b)))
    into v_t;
  v_out := v_out || pg_temp.qa005_chk('T17', 'MB', 'pedidos destinados a A', 'req_A=0 rec_A=0 envios=0 notif_A=0 req_B=2', v_t);

  perform pg_temp.qa005_act(v_md);
  v_t := pg_temp.qa005_val(format('select count(*) from public.requests q where q.client_id = %L', v_c2));
  v_out := v_out || pg_temp.qa005_chk('T18', 'MD', 'D tem concessão de C2 mas só vê o pedido a D (Vida)', '1', v_t);

  perform pg_temp.qa005_act(v_c1);
  select format('envio=%s lotes=%s req=%s batches=%s', (select count(*) from public.get_client_request_batch(b_c2)),
                (select count(*) from public.get_my_request_batches(ids_c2)),
                (select count(*) from public.requests q where q.id = any (ids_c2)),
                (select count(*) from public.client_request_batches))
    into v_t;
  v_out := v_out || pg_temp.qa005_chk('T19', 'C1', 'envio e pedidos de outro cliente', 'envio=0 lotes=0 req=0 batches=0', v_t);

  perform pg_temp.qa005_act(v_adm);
  select format('envios=%s ligacoes=%s req=%s rpc=%s/%s/%s/%s admin_counts=%s',
                (select count(*) from public.client_request_batches),
                (select count(*) from public.client_request_batch_items),
                (select count(*) from public.requests),
                (select count(*) from public.client_request_offices()),
                (select count(*) from public.client_request_quota()),
                (select count(*) from public.get_client_request_batch(b_c2)),
                (select count(*) from public.get_my_request_batches(ids_c2)),
                (select count(*) from public.admin_counts()))
    into v_t;
  v_out := v_out || pg_temp.qa005_chk('T20', 'ADM', 'sem dados pessoais: 0 linhas; só agregados', 'envios=0 ligacoes=0 req=0 rpc=0/0/0/0 admin_counts=1', v_t);

  perform pg_temp.qa005_act(null);
  v_t := pg_temp.qa005_try('select count(*) from public.client_request_batches') || ';'
      || pg_temp.qa005_try('select count(*) from public.client_request_batch_items') || ';'
      || pg_temp.qa005_try('select * from public.client_request_offices()') || ';'
      || pg_temp.qa005_try('select * from public.client_request_quota()') || ';'
      || pg_temp.qa005_try(format('select * from public.create_client_requests(gen_random_uuid(), array[%L]::uuid[], array[''vida''], null)', v_a)) || ';'
      || pg_temp.qa005_try(format('select * from public.get_client_request_batch(%L)', b_c2)) || ';'
      || pg_temp.qa005_try('select * from public.get_my_request_batches(array[]::uuid[])');
  v_out := v_out || pg_temp.qa005_chk('T21', 'anónimo', 'tabelas e RPCs novas',
    'permission denied for table client_request_batches;permission denied for table client_request_batch_items;'
    || 'permission denied for function client_request_offices;permission denied for function client_request_quota;'
    || 'permission denied for function create_client_requests;permission denied for function get_client_request_batch;'
    || 'permission denied for function get_my_request_batches', v_t);

  -- Escrita direta (só por RPC)
  perform pg_temp.qa005_act(v_c2);
  v_t := pg_temp.qa005_try(format('insert into public.client_request_batches (client_id, idempotency_key, fingerprint) values (%L, gen_random_uuid(), md5(''x''))', v_c2))
    || ';' || pg_temp.qa005_try(format('insert into public.client_request_batch_items (request_id, batch_id) values (%L, %L)', ids_a[1], b_c2))
    || ';' || pg_temp.qa005_try(format('update public.requests set message = ''x'' where id = %L', ids_a[1]))
    || ';' || pg_temp.qa005_try('select private.add_client_request(null, null, null, null, null, null)');
  v_out := v_out || pg_temp.qa005_chk('T22', 'C2', 'escrever diretamente no envio, na ligação, no pedido, ou chamar a auxiliar privada',
    'permission denied for table client_request_batches;permission denied for table client_request_batch_items;'
    || 'permission denied for table requests;permission denied for function add_client_request', v_t);
  reset role;
  v_t := pg_temp.qa005_try(format('update public.client_request_batches set note = ''x'' where id = %L', b_c2))
    || ';' || pg_temp.qa005_try(format('delete from public.client_request_batch_items where batch_id = %L', b_c2));
  v_out := v_out || pg_temp.qa005_chk('T23', 'postgres', 'envio e ligação imutáveis também para o servidor',
    'O envio do cliente não se altera nem se apaga;O envio do cliente não se altera nem se apaga', v_t);

  -- ---------------------------------------------------------------------------
  -- 6. Ecrã por pedido, retirada a meio (4.3) e Novo pedido (1.2, 1.3)
  -- ---------------------------------------------------------------------------
  perform pg_temp.qa005_act(v_c2);
  select string_agg(format('%s:%s:%s:%s/%s', x.office_name = v_tag || ' A', x.status, x.note = v_note,
                           x.answered_count, x.required_count), ' ' order by x.office_name)
    into v_t from public.get_client_request_batch(b_c2, 'acidentes_pessoais') x;
  v_out := v_out || pg_temp.qa005_chk('T24', 'C2', 'ecrã por pedido (AP): 1 linha por escritório, estado e progresso',
    't:por_responder:t:0/4 f:por_responder:t:0/4', v_t);
  select count(*) into v_n from public.get_client_request_batch(b_c2);
  select format('%s grupo=%s tipos=%s', count(*), min(x.group_office_count), max(x.batch_type_count))
    into v_t from public.get_my_request_batches(ids_c2) x;
  v_out := v_out || pg_temp.qa005_chk('T25', 'C2', 'envio inteiro = 4 linhas; agrupar Os meus pedidos', '4: 4 grupo=2 tipos=2', v_n || ': ' || v_t);

  -- C2 retira o acesso a B a meio
  update public.consent_grants set status = 'retirada' where client_id = v_c2 and office_id = v_b;
  select string_agg(format('%s:%s:%s', x.office_name = v_tag || ' A', x.status, x.access_withdrawn_at is not null), ' ' order by x.office_name)
    into v_t from public.get_client_request_batch(b_c2, 'pets') x;
  v_out := v_out || pg_temp.qa005_chk('T26', 'C2', 'retirada a B: linha de B "Sem acesso", A intacta (4.3)',
    't:por_responder:f f:sem_acesso:t', v_t);
  select string_agg(format('%s=%s/%s/%s/%s', right(o.office_name, 1), o.access, o.selectable,
                           coalesce(o.unavailable_reason, '-'),
                           case when o.access = 'retirada' then array_to_string(o.previous_type_names, '+')
                                else array_to_string(o.open_type_codes, '+') end), ' ' order by o.office_name)
    into v_t from public.client_request_offices() o;
  v_out := v_out || pg_temp.qa005_chk('T27', 'C2', 'Novo pedido: escritórios com estado (B retirado, com os pedidos antigos)',
    'A=ativa/t/-/acidentes_pessoais+pets+vida B=retirada/f/retirada/Acidentes Pessoais+Pets+Vida D=ativa/t/-/vida', v_t);
  perform pg_temp.qa005_act(v_mb);
  select format('req=%s rec=%s audit=%s', (select count(*) from public.requests q where q.id = any (ids_b)),
                (select count(*) from public.request_recipients r where r.request_id = any (ids_b)),
                (select count(*) from public.request_audit a where a.request_id = any (ids_b)))
    into v_t;
  v_out := v_out || pg_temp.qa005_chk('T28', 'MB', 'depois da retirada: pedidos de C2 a B deixam de ser legíveis', 'req=0 rec=0 audit=0', v_t);
  perform pg_temp.qa005_act(v_ma);
  v_t := pg_temp.qa005_val(format('select count(*) from public.requests q where q.client_id = %L', v_c2));
  v_out := v_out || pg_temp.qa005_chk('T29', 'MA', 'retirada a B não afeta A', '3', v_t);
  -- C2 a pedir a B depois de retirar; depois volta a dar acesso
  perform pg_temp.qa005_act(v_c2);
  v_t := pg_temp.qa005_err(format('select * from public.create_client_requests(gen_random_uuid(), array[%L]::uuid[], array[''obras''], null)', v_b));
  perform public.reaccept_grant(v_b, v_ver);
  select v_t || ' ' || string_agg(x.status, ',' order by x.office_name) into v_t
    from public.get_client_request_batch(b_c2, 'pets') x;
  v_out := v_out || pg_temp.qa005_chk('T30', 'C2', 'retirada: pedir a B recusado; Dar acesso de novo repõe a linha',
    'office_not_available/42501/' || v_b || ' por_responder,por_responder', v_t);

  perform pg_temp.qa005_act(v_c3);
  select string_agg(format('%s/%s/%s', o.access, o.selectable, o.grant_id is not null and o.requested_at is not null), ',')
    into v_t from public.client_request_offices() o;
  v_out := v_out || pg_temp.qa005_chk('T31', 'C3', 'pendente: não escolhível, com a concessão para responder', 'pendente/f/t', v_t);
  perform pg_temp.qa005_act(v_c5);
  v_t := pg_temp.qa005_val('select count(*) from public.client_request_offices()');
  v_out := v_out || pg_temp.qa005_chk('T32', 'C5', 'sem concessão: nenhum escritório (sem lista de outros)', '0', v_t);

  -- 1 escritório (C1 a A): 1 pedido; MA lê-o com autor = cliente
  perform pg_temp.qa005_act(v_c1);
  select x.request_id into r_c1 from public.create_client_requests(gen_random_uuid(), array[v_a], array['automovel'], null) x;
  perform pg_temp.qa005_act(v_ma);
  select format('%s/%s/%s', g.origin, g.author_name = v_tag || ' C1', g.message is null) into v_t from public.get_request(r_c1) g;
  v_out := v_out || pg_temp.qa005_chk('T33', 'MA', '1 escritório: pedido de C1 visível ao destinatário, sem nota', 'cliente/t/t', v_t);

  -- ---------------------------------------------------------------------------
  -- 7. Limites (6.1, 6.5)
  -- ---------------------------------------------------------------------------
  reset role;
  select count(*) into v_n2 from public.client_request_limit_events;
  perform pg_temp.qa005_act(v_c7);
  for i in 1 .. 5 loop
    perform 1 from public.create_client_requests(gen_random_uuid(), array[v_a],
      array[(array['vida', 'saude', 'pets', 'obras', 'automovel'])[i]], null) x where x.outcome = 'created';
  end loop;
  select format('%s sends=%s pode=%s', x.outcome, (select q.sends_24h from public.client_request_quota() q),
                (select q.can_send from public.client_request_quota() q))
         || format(' retry_ok=%s', x.retry_at between now() + interval '23 hours 59 minutes' and now() + interval '24 hours 1 minute')
    into v_t
  from public.create_client_requests(gen_random_uuid(), array[v_a], array['doencas_graves'], null) x;
  reset role;
  v_t := v_t || format(' pedidos=%s envios=%s eventos=%s', (select count(*) from public.requests q where q.client_id = v_c7),
                       (select count(*) from public.client_request_batches b where b.client_id = v_c7),
                       (select count(*) from public.client_request_limit_events) - v_n2);
  v_out := v_out || pg_temp.qa005_chk('T34', 'C7', '6.º envio em 24 h (o de há 25 h não conta): recusado e registado',
    'daily_limit sends=5 pode=f retry_ok=t pedidos=5 envios=6 eventos=1', v_t);

  perform pg_temp.qa005_act(v_c8);
  select count(*) into v_n from public.create_client_requests(gen_random_uuid(), array[v_a, v_b],
    array['vida', 'saude', 'pets', 'obras', 'automovel'], null) x where x.outcome = 'created';
  select format('%s/%s', x.outcome, x.request_id is null) into v_t
    from public.create_client_requests(gen_random_uuid(), array[v_a], array['doencas_graves'], null) x;
  select v_t || format(' aberto=%s/%s pode=%s', q.open_count, q.max_open, q.can_send) into v_t from public.client_request_quota() q;
  reset role;
  v_t := v_n || ' ' || v_t || format(' pedidos=%s eventos=%s', (select count(*) from public.requests q where q.client_id = v_c8),
                                     (select count(*) from public.client_request_limit_events) - v_n2);
  v_out := v_out || pg_temp.qa005_chk('T35', 'C8', '10 pedidos em curso (2 escritórios x 5 tipos) e um 11.º: recusado e registado',
    '10 open_limit/t aberto=10/10 pode=f pedidos=10 eventos=2', v_t);
  -- Retirar o acesso a B liberta 5 vagas (pedidos sem acesso não contam)
  perform pg_temp.qa005_act(v_c8);
  update public.consent_grants set status = 'retirada' where client_id = v_c8 and office_id = v_b;
  select string_agg(x.outcome, ',') into v_t
    from public.create_client_requests(gen_random_uuid(), array[v_a], array['doencas_graves'], null) x;
  v_out := v_out || pg_temp.qa005_chk('T36', 'C8', 'pedidos a escritório sem acesso não contam para os 10', 'created', v_t);
  reset role;
  select format('%s colunas=%s', count(*), (select string_agg(column_name, ',' order by ordinal_position)
                 from information_schema.columns where table_schema = 'public' and table_name = 'client_request_limit_events'))
    into v_t from public.client_request_limit_events where created_at > now() - interval '1 minute';
  v_out := v_out || pg_temp.qa005_chk('T37', 'servidor', 'registo de limites sem dados pessoais (só tipo, escritório reservado e data)',
    '2 colunas=id,kind,office_id,created_at', regexp_replace(v_t, '^[0-9]+', '2'));

  -- ---------------------------------------------------------------------------
  -- 8. Estrutura (RLS, políticas, overloads, search_path, anon)
  -- ---------------------------------------------------------------------------
  select format('rls=%s pol=%s/%s/%s overloads=%s definer_sem_path=%s anon_exec=%s',
                (select string_agg(c.relname || ':' || c.relrowsecurity, ',' order by c.relname) from pg_class c
                  where c.oid in ('public.client_request_batches'::regclass, 'public.client_request_batch_items'::regclass,
                                  'public.client_request_limit_events'::regclass)),
                (select count(*) from pg_policies p where p.schemaname = 'public' and p.tablename = 'client_request_batches'),
                (select count(*) from pg_policies p where p.schemaname = 'public' and p.tablename = 'client_request_batch_items'),
                (select count(*) from pg_policies p where p.schemaname = 'public' and p.tablename = 'client_request_limit_events'),
                (select string_agg(distinct c::text, ',') from (select count(*) c from pg_proc p join pg_namespace n on n.oid = p.pronamespace
                   where n.nspname in ('public', 'private') and p.proname in ('client_request_offices', 'client_request_quota',
                     'create_client_requests', 'get_client_request_batch', 'get_my_request_batches', 'add_client_request',
                     'copy_catalog_items', 'client_send_window', 'client_open_request_count', 'client_request_limits')
                   group by p.proname) z),
                (select count(*) from pg_proc p join pg_namespace n on n.oid = p.pronamespace
                   where n.nspname = 'public' and p.prosecdef and p.proname in ('client_request_offices', 'client_request_quota',
                     'create_client_requests', 'get_client_request_batch', 'get_my_request_batches')
                     and not coalesce(p.proconfig @> array['search_path=""'], false)),
                (select count(*) from pg_proc p join pg_namespace n on n.oid = p.pronamespace
                   where n.nspname in ('public', 'private') and p.proname in ('client_request_offices', 'client_request_quota',
                     'create_client_requests', 'get_client_request_batch', 'get_my_request_batches', 'add_client_request')
                     and has_function_privilege('anon', p.oid, 'execute')))
    into v_t;
  v_out := v_out || pg_temp.qa005_chk('T38', 'servidor', 'RLS ativo, políticas, 1 overload, search_path fixo, anon sem EXECUTE',
    'rls=client_request_batch_items:true,client_request_batches:true,client_request_limit_events:true pol=1/1/0 overloads=1 definer_sem_path=0 anon_exec=0', v_t);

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
    message = format(E'QA 005a: %s PASS, %s FAIL (de %s linhas). Erro propositado: ROLLBACK feito, nada ficou gravado.\n%s',
                     v_pass, v_fail, cardinality(v_out), array_to_string(v_out, E'\n'));
end
$qa$;
