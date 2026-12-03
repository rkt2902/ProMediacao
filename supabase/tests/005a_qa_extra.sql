-- =============================================================================
-- QA 005a (tarefa 5): casos extra ao servidor, para além da matriz da tarefa 1
-- Ficheiro : supabase/tests/005a_qa_extra.sql
-- Data     : 2026-12-03
-- Spec     : docs/features/005-pedidos-cliente/02-spec.md (1.4, 4.1, 4.3, 5, 6.1, 7)
-- Requer   : 001 a 004a2 e 20261203120000_005a_client_requests.
--
-- COMO CORRER (só o lead; SQL Editor ou API de gestão, como postgres)
--   Colar o ficheiro inteiro e correr. TERMINA SEMPRE EM ERRO, de propósito: o
--   erro é o relatório ("QA 005a extra: N PASS, N FAIL ...") e faz o ROLLBACK
--   de tudo (utilizadores, escritórios, concessões, pedidos, envios,
--   notificações, auditoria, registo de limites, a mudança ao catálogo e as
--   funções auxiliares pg_temp.qa5x_*). Nada fica gravado.
--   Validado pelo QA num Postgres 16 local descartável (stub de auth, as 12
--   migrações por ordem): ver o resultado no 05-qa.md.
--
-- COMO SIMULA: igual à matriz 005a (set local role + request.jwt.claims).
--
-- Casos
--   E01 C1  mesma chave depois de retirar o acesso: devolve o mesmo (replayed),
--           nada novo (a resposta perdida não cria nem notifica de novo)
--   E02 C1  ecrã por pedido depois de retirar: a linha fica, "sem_acesso" (4.3)
--   E03 C1  envio de outro tipo / tipo que não existe no envio: 0 linhas
--   E04 C12 no limite diário, a repetição do 5.º envio (resposta perdida)
--           continua a devolver "created" replayed, não "daily_limit"
--   E05 C2  usa a chave de outro cliente: cria o seu (chaves por cliente)
--   E06 C1  tipo desativado no catálogo entre escolher e pedir
--   E07 C10 escritório sem mediadores: cria, 0 notificações
--   E08 C11 nome com < > e nota com HTML: título sem < >, nota guardada tal qual
--           e nunca na notificação
--   E09 MA  RPCs do cliente chamadas pelo mediador: 0 linhas (sem fuga do envio)
--   E10 C1  get_my_request_batches: > 200 ids recusado; nulo = 0 linhas
--   E11 C13 concessão recusada: o escritório não aparece no Novo pedido
--   E12 C9  RISCO: retirar e voltar a dar acesso passa o limite de 10 pedidos em
--           curso (o contrato só conta os escritórios com acesso ativo)
-- =============================================================================

do $qa$
declare
  v_tag  text := 'qa5x-' || substr(replace(gen_random_uuid()::text, '-', ''), 1, 10);
  v_ver  text;
  v_a    uuid := gen_random_uuid();
  v_b    uuid := gen_random_uuid();
  v_e    uuid := gen_random_uuid();
  v_ma   uuid := gen_random_uuid();
  v_mb   uuid := gen_random_uuid();
  v_c1   uuid := gen_random_uuid();
  v_c2   uuid := gen_random_uuid();
  v_c9   uuid := gen_random_uuid();
  v_c10  uuid := gen_random_uuid();
  v_c11  uuid := gen_random_uuid();
  v_c12  uuid := gen_random_uuid();
  v_c13  uuid := gen_random_uuid();
  k_c1   uuid := gen_random_uuid();
  k_c12  uuid := gen_random_uuid();
  b_c1   uuid;
  r_c1   uuid;
  r_ma   uuid[];
  v_out  text[] := '{}';
  v_t    text;
  v_n    int;
  v_n2   int;
  v_n3   int;
  i      int;
  v_pass int; v_fail int;
begin
  -- ---------------------------------------------------------------------------
  -- 0. Auxiliares temporárias (desaparecem no ROLLBACK)
  -- ---------------------------------------------------------------------------
  execute $f$
    create function pg_temp.qa5x_act(p_uid uuid) returns void language plpgsql as $b$
    begin
      reset role;
      perform set_config('request.jwt.claims', json_build_object('sub', p_uid, 'role', 'authenticated')::text, true);
      perform set_config('request.jwt.claim.sub', p_uid::text, true);
      set local role authenticated;
    end $b$ $f$;
  execute $f$
    create function pg_temp.qa5x_err(p_sql text) returns text language plpgsql as $b$
    declare v_d text;
    begin
      execute p_sql;
      return 'ok';
    exception when others then
      get stacked diagnostics v_d = pg_exception_detail;
      return sqlerrm || '/' || sqlstate || coalesce('/' || nullif(v_d, ''), '');
    end $b$ $f$;
  execute $f$
    create function pg_temp.qa5x_chk(p_id text, p_who text, p_desc text, p_exp text, p_got text) returns text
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
         v_tag || '-' || u.k || '@example.invalid', '', now(),
         '{"provider":"email","providers":["email"]}'::jsonb, '{}'::jsonb, now(), now(), false, false, now()
  from (values (v_ma, 'ma'), (v_mb, 'mb'), (v_c1, 'c1'), (v_c2, 'c2'), (v_c9, 'c9'), (v_c10, 'c10'),
               (v_c11, 'c11'), (v_c12, 'c12'), (v_c13, 'c13')) as u(id, k);
  insert into public.profiles (id, role, full_name, email)
  select u.id, u.r::public.app_role, u.n, v_tag || '-' || u.k || '@example.invalid'
  from (values (v_ma, 'ma', 'mediador', v_tag || ' MA'), (v_mb, 'mb', 'mediador', v_tag || ' MB'),
               (v_c1, 'c1', 'cliente', v_tag || ' C1'), (v_c2, 'c2', 'cliente', v_tag || ' C2'),
               (v_c9, 'c9', 'cliente', v_tag || ' C9'), (v_c10, 'c10', 'cliente', v_tag || ' C10'),
               (v_c11, 'c11', 'cliente', 'Ana <b>Lima</b> ' || v_tag),
               (v_c12, 'c12', 'cliente', v_tag || ' C12'), (v_c13, 'c13', 'cliente', v_tag || ' C13'))
       as u(id, k, r, n);
  insert into public.offices (id, name) values
    (v_a, v_tag || ' A'), (v_b, v_tag || ' B'), (v_e, v_tag || ' E sem mediadores');
  insert into public.office_members (user_id, office_id) values (v_ma, v_a), (v_mb, v_b);
  insert into public.consent_grants (client_id, office_id, status, consent_version, created_by) values
    (v_c1, v_a, 'ativa', v_ver, v_ma),
    (v_c2, v_a, 'ativa', v_ver, v_ma),
    (v_c9, v_a, 'ativa', v_ver, v_ma), (v_c9, v_b, 'ativa', v_ver, v_mb),
    (v_c10, v_e, 'ativa', v_ver, v_c10),
    (v_c11, v_a, 'ativa', v_ver, v_ma),
    (v_c12, v_a, 'ativa', v_ver, v_ma),
    (v_c13, v_a, 'pendente', v_ver, v_ma), (v_c13, v_b, 'ativa', v_ver, v_mb);
  -- C13 recusa o pedido de acesso de A (como na app: pendente -> recusada)
  perform pg_temp.qa5x_act(v_c13);
  update public.consent_grants set status = 'recusada' where client_id = v_c13 and office_id = v_a;
  reset role;

  -- ---------------------------------------------------------------------------
  -- E01/E02/E03: C1 pede a A; retira; repete com a mesma chave
  -- ---------------------------------------------------------------------------
  perform pg_temp.qa5x_act(v_c1);
  select x.batch_id, x.request_id into b_c1, r_c1
    from public.create_client_requests(k_c1, array[v_a], array['vida'], 'Nota de teste') x;
  reset role;
  select count(*) into v_n from public.notifications n where n.object_id = r_c1;
  perform pg_temp.qa5x_act(v_c1);
  update public.consent_grants set status = 'retirada' where client_id = v_c1 and office_id = v_a;
  select format('%s:%s mesmo=%s', x.outcome, x.replayed, x.request_id = r_c1) into v_t
    from public.create_client_requests(k_c1, array[v_a], array['vida'], 'Nota de teste') x;
  reset role;
  v_t := v_t || format(' pedidos=%s notif_novas=%s',
    (select count(*) from public.requests q where q.client_id = v_c1),
    (select count(*) from public.notifications n where n.object_id = r_c1) - v_n);
  v_out := v_out || pg_temp.qa5x_chk('E01', 'C1', 'mesma chave depois de retirar o acesso: devolve o mesmo, nada novo',
    'created:t mesmo=t pedidos=1 notif_novas=0', v_t);

  perform pg_temp.qa5x_act(v_c1);
  select string_agg(format('%s/%s/%s', x.status, x.access_withdrawn, x.access_withdrawn_at is not null), ',') into v_t
    from public.get_client_request_batch(b_c1) x;
  v_out := v_out || pg_temp.qa5x_chk('E02', 'C1', 'ecrã por pedido depois de retirar: a linha fica, sem estado (4.3)',
    'sem_acesso/t/t', v_t);

  select format('outro_tipo=%s inexistente=%s', (select count(*) from public.get_client_request_batch(b_c1, 'saude')),
                (select count(*) from public.get_client_request_batch(gen_random_uuid())))
    into v_t;
  v_out := v_out || pg_temp.qa5x_chk('E03', 'C1', 'envio filtrado por outro tipo, ou envio que não existe', 'outro_tipo=0 inexistente=0', v_t);

  -- E10: limites do agrupamento
  v_t := pg_temp.qa5x_err('select * from public.get_my_request_batches((select array_agg(gen_random_uuid()) from generate_series(1, 201)))')
    || ';' || (select count(*)::text from public.get_my_request_batches(null));
  v_out := v_out || pg_temp.qa5x_chk('E10', 'C1', 'agrupar: mais de 200 ids recusado; nulo = 0 linhas', 'invalid_input/22023;0', v_t);

  -- ---------------------------------------------------------------------------
  -- E04: no limite diário, a repetição do último envio continua "created"
  -- ---------------------------------------------------------------------------
  perform pg_temp.qa5x_act(v_c12);
  for i in 1 .. 4 loop
    perform 1 from public.create_client_requests(gen_random_uuid(), array[v_a],
      array[(array['vida', 'saude', 'pets', 'obras'])[i]], null);
  end loop;
  perform 1 from public.create_client_requests(k_c12, array[v_a], array['automovel'], null);
  select format('novo=%s', x.outcome) into v_t
    from public.create_client_requests(gen_random_uuid(), array[v_a], array['doencas_graves'], null) x;
  select v_t || format(' repeticao=%s:%s', x.outcome, x.replayed) into v_t
    from public.create_client_requests(k_c12, array[v_a], array['automovel'], null) x;
  reset role;
  v_t := v_t || format(' envios=%s', (select count(*) from public.client_request_batches b where b.client_id = v_c12));
  v_out := v_out || pg_temp.qa5x_chk('E04', 'C12', 'no limite diário, repetir o 5.º envio (resposta perdida) devolve-o',
    'novo=daily_limit repeticao=created:t envios=5', v_t);

  -- ---------------------------------------------------------------------------
  -- E05: a chave de outro cliente não devolve o envio dele
  -- ---------------------------------------------------------------------------
  perform pg_temp.qa5x_act(v_c2);
  select format('%s:%s outro_envio=%s', x.outcome, x.replayed, x.batch_id <> b_c1) into v_t
    from public.create_client_requests(k_c1, array[v_a], array['vida'], 'Nota de teste') x;
  v_out := v_out || pg_temp.qa5x_chk('E05', 'C2', 'chave igual à de outro cliente: cria o seu envio, nunca devolve o de C1',
    'created:f outro_envio=t', v_t);

  -- ---------------------------------------------------------------------------
  -- E06: tipo desativado no catálogo entre escolher e pedir
  -- ---------------------------------------------------------------------------
  reset role;
  update public.insurance_types set active = false where code = 'obras';
  perform pg_temp.qa5x_act(v_c2);
  v_t := pg_temp.qa5x_err(format('select * from public.create_client_requests(gen_random_uuid(), array[%L]::uuid[], array[''saude'', ''obras''], null)', v_a));
  reset role;
  v_t := v_t || format(' pedidos_saude=%s', (select count(*) from public.requests q where q.client_id = v_c2 and q.insurance_type_code = 'saude'));
  v_out := v_out || pg_temp.qa5x_chk('E06', 'C2', 'tipo desativado entre escolher e pedir: recusado, nada criado',
    'invalid_input/22023/obras pedidos_saude=0', v_t);
  update public.insurance_types set active = true where code = 'obras';

  -- ---------------------------------------------------------------------------
  -- E07: escritório sem mediadores
  -- ---------------------------------------------------------------------------
  perform pg_temp.qa5x_act(v_c10);
  select string_agg(x.outcome, ',') into v_t
    from public.create_client_requests(gen_random_uuid(), array[v_e], array['vida'], null) x;
  reset role;
  v_t := v_t || format(' notif=%s', (select count(*) from public.notifications n
    join public.requests q on q.id = n.object_id where q.client_id = v_c10));
  v_out := v_out || pg_temp.qa5x_chk('E07', 'C10', 'escritório sem mediadores: pedido criado, 0 notificações', 'created notif=0', v_t);

  -- ---------------------------------------------------------------------------
  -- E08: nome com < > e nota com HTML
  -- ---------------------------------------------------------------------------
  perform pg_temp.qa5x_act(v_c11);
  select x.request_id into r_c1
    from public.create_client_requests(gen_random_uuid(), array[v_a], array['pets'], '<script>x</script> linha 1' || chr(10) || 'linha 2') x;
  reset role;
  select format('titulo_sem_ltgt=%s titulo=%s sem_nota=%s nota_igual=%s',
                bool_and(n.title !~ '[<>]'), bool_and(n.title = 'Ana bLima/b ' || v_tag || ' iniciou um pedido de Pets'),
                bool_and(n.title not like '%script%' and n.body is null),
                (select q.message = '<script>x</script> linha 1' || chr(10) || 'linha 2' from public.requests q where q.id = r_c1))
    into v_t
  from public.notifications n where n.object_id = r_c1;
  v_out := v_out || pg_temp.qa5x_chk('E08', 'C11', 'nome com < > e nota com HTML: título limpo, nota tal qual e fora da notificação',
    'titulo_sem_ltgt=t titulo=t sem_nota=t nota_igual=t', v_t);

  -- ---------------------------------------------------------------------------
  -- E09: o mediador chama as RPCs do cliente com o que vê
  -- ---------------------------------------------------------------------------
  perform pg_temp.qa5x_act(v_ma);
  select array_agg(q.id) into r_ma from public.requests q;
  select format('vê=%s escritorios=%s quota=%s agrupar=%s envio_c1=%s',
                cardinality(coalesce(r_ma, '{}')) > 0,
                (select count(*) from public.client_request_offices()),
                (select count(*) from public.client_request_quota()),
                (select count(*) from public.get_my_request_batches(r_ma)),
                (select count(*) from public.get_client_request_batch(b_c1)))
    into v_t;
  v_out := v_out || pg_temp.qa5x_chk('E09', 'MA', 'RPCs do cliente com os pedidos que o mediador vê: 0 linhas',
    'vê=t escritorios=0 quota=0 agrupar=0 envio_c1=0', v_t);

  -- ---------------------------------------------------------------------------
  -- E11: concessão recusada não aparece
  -- ---------------------------------------------------------------------------
  perform pg_temp.qa5x_act(v_c13);
  select string_agg(format('%s=%s', right(o.office_name, 1), o.access), ',' order by o.office_name) into v_t
    from public.client_request_offices() o;
  v_out := v_out || pg_temp.qa5x_chk('E11', 'C13', 'recusada com A, ativa com B: só B aparece', 'B=ativa', v_t);

  -- ---------------------------------------------------------------------------
  -- E12 (RISCO): retirar e voltar a dar acesso passa o limite de 10 em curso
  -- ---------------------------------------------------------------------------
  perform pg_temp.qa5x_act(v_c9);
  perform 1 from public.create_client_requests(gen_random_uuid(), array[v_a, v_b],
    array['vida', 'saude', 'pets', 'obras', 'automovel'], null);
  select q.open_count into v_n from public.client_request_quota() q;
  update public.consent_grants set status = 'retirada' where client_id = v_c9 and office_id = v_b;
  select string_agg(distinct x.outcome, ',') into v_t from public.create_client_requests(gen_random_uuid(), array[v_a],
    array['acidentes_pessoais', 'doencas_graves', 'responsabilidade_civil', 'vida_habitacao', 'multirriscos_habitacao'], null) x;
  perform public.reaccept_grant(v_b, v_ver);
  select q.open_count into v_n2 from public.client_request_quota() q;
  reset role;
  select count(*) into v_n3 from public.requests q where q.client_id = v_c9 and q.stage between 1 and 3;
  v_out := v_out || pg_temp.qa5x_chk('E12', 'C9', 'RISCO aceite pelo contrato: 10 em curso, retira B, pede mais, volta a dar acesso',
    'antes=10 depois=created em_curso_contados=15 reais=15', format('antes=%s depois=%s em_curso_contados=%s reais=%s',
    v_n, coalesce(v_t, 'nulo'), v_n2, v_n3));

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
    message = format(E'QA 005a extra: %s PASS, %s FAIL (de %s linhas). Erro propositado: ROLLBACK feito, nada ficou gravado.\n%s',
                     v_pass, v_fail, cardinality(v_out), array_to_string(v_out, E'\n'));
end
$qa$;
