-- =============================================================================
-- QA 006d: fecho dos pedidos escolhidos com o acesso retirado (R4) e frase do
-- fusível (P13)
-- Ficheiro : supabase/tests/006d_qa.sql
-- Data     : 2026-12-15
-- Requer   : todas as migrações até 20261215120000_006d_close_stale_chosen.
-- Plano    : docs/features/006-pedido-publico/04-plan-006c.md, secção "006d".
--
-- COMO CORRER (lead; SQL Editor do Supabase ou API de gestão, como postgres)
--   Colar o ficheiro inteiro e correr. TERMINA SEMPRE EM ERRO, de propósito: o
--   erro é o relatório ("QA 006d: N PASS, N FAIL ...") e faz o ROLLBACK de tudo
--   (utilizadores, escritório, pedidos, ofertas, escolhas, concessões,
--   contadores, marcas, avisos, notificações, configuração e as auxiliares
--   pg_temp.qa6d_*).
--   NÃO correr nos minutos certos :00, :15, :30, :45 (UTC): a tarefa agendada
--   real usa o mesmo advisory lock e a chamada direta à tarefa seria saltada.
--
-- COMO SIMULA (igual à 006c_qa_extra)
--   set local role authenticated + request.jwt.claims. O tempo não passa dentro
--   da transação: pedidos, ofertas e escolhas são "envelhecidos" como postgres
--   com os triggers de guarda desligados SÓ nesses UPDATE; o mesmo para o
--   withdrawn_at da concessão. A tarefa e a retenção são chamadas diretamente.
--   N = 30 dias (chosen_no_access_close_days) e retenção = 30 dias, fixados no
--   início.
--
-- Dados (novos, @example.invalid): escritório A aderente (Automóvel, Braga),
--   mediador MA, admin ADM, clientes C1 a C6 (um pedido cada, oferta de A
--   escolhida). Fim da escolha = escolha + 14 dias.
--     C1 escolheu há 60 dias, retirou o acesso há 31 (N+1)   -> fecha
--     C2 escolheu há 60 dias, retirou o acesso há 29 (N-1)   -> não fecha
--     C3 escolheu há 60 dias, acesso ativo                   -> não fecha
--     C4 escolheu há 43 dias, retirou dentro do prazo (há 40), a escolha
--        acabou há 29                                        -> não fecha
--     C5 escolheu há 100 dias, retirou há 70: fecha com prazo há 40 dias e a
--        retenção apaga-o
--     C6 escolheu há 60 dias, retirou há 45: com N = 60 não fecha; com N = 30
--        fecha
--
-- Esperado: "QA 006d: 9 PASS, 0 FAIL (de 9 linhas)".
--
-- Casos
--   Z01  servidor: 4 funções recriadas com 1 assinatura, search_path vazio,
--        definer como antes, sem anon; configuração N = 30 por defeito; marca
--        'choice_closed' aceite
--   D01  C1 (retirado há N+1): fecha; cliente vê "expirado" sem escolha e sem
--        poder escolher; escritório vê "nao_escolhida"; marca com o prazo
--        (retirada + N); pedido ao escritório (002) intacto
--   D02  C2 (retirado há N-1): continua "escolhido", sem marca
--   D03  C3 (acesso ativo): continua "escolhido", sem marca
--   D04  C4 (retirado dentro do prazo, prazo acabou há N-1): não fecha (conta
--        do fim da escolha)
--   D05  contagens e avisos: +2 "expired" na 1.ª corrida (C1 e C5), nenhum
--        aviso a clientes, mediador ou admin; mais 2 corridas não mudam nada
--   D06  retenção: C5 (fechado há 40 dias) apagado (pedido, ofertas, escolhas,
--        marcas, notificações do pedido), o 002 fica, contadores iguais; C1 a
--        C4 ficam; apagar uma escolha fora da retenção continua recusado
--   D07  N muda com UPDATE: C6 com N = 60 não fecha, com N = 30 fecha
--   D08  P13: frases novas do aviso do fusível ao admin (20 e 60, sem "mais de")
-- =============================================================================

do $qa$
declare
  v_tag   text := 'qa6d-' || substr(replace(gen_random_uuid()::text, '-', ''), 1, 10);
  v_ver   text;
  v_pub   text;
  v_terms text;
  v_a   uuid := gen_random_uuid();
  v_ma  uuid := gen_random_uuid();
  v_adm uuid := gen_random_uuid();
  v_c1 uuid := gen_random_uuid(); v_c2 uuid := gen_random_uuid(); v_c3 uuid := gen_random_uuid();
  v_c4 uuid := gen_random_uuid(); v_c5 uuid := gen_random_uuid(); v_c6 uuid := gen_random_uuid();
  v_auto  jsonb := '{"district":"braga","age":"40_49","licence_years":"5_9","vehicle":"renault_clio","plate_year":"2015_2016","fuel":"gasoleo","use":"particular","garage":"nao","claims":"um","cover":"rc"}';
  r1 uuid; r2 uuid; r3 uuid; r4 uuid; r5 uuid; r6 uuid;
  q1 uuid; q5 uuid;
  ch1 uuid;
  v_out   text[] := '{}';
  v_t     text;
  v_t2    text;
  v_t3    text;
  v_n     int;
  v_pass  int; v_fail int;
begin
  -- ---------------------------------------------------------------------------
  -- 0. Auxiliares temporárias (desaparecem no ROLLBACK)
  -- ---------------------------------------------------------------------------
  execute $f$
    create function pg_temp.qa6d_act(p_uid uuid) returns void language plpgsql as $b$
    begin
      reset role;
      perform set_config('request.jwt.claims', json_build_object('sub', p_uid, 'role', 'authenticated')::text, true);
      perform set_config('request.jwt.claim.sub', p_uid::text, true);
      set local role authenticated;
    end $b$ $f$;
  execute $f$
    create function pg_temp.qa6d_err(p_sql text) returns text language plpgsql as $b$
    begin
      execute p_sql;
      return 'ok';
    exception when others then
      return sqlerrm || '/' || sqlstate;
    end $b$ $f$;
  execute $f$
    create function pg_temp.qa6d_chk(p_id text, p_who text, p_desc text, p_exp text, p_got text) returns text
    language sql as $b$
      select format('%s | %s | %s | %s | esperado: %s | obtido: %s',
                    case when p_exp = p_got then 'PASS' else 'FAIL' end, p_id, p_who, p_desc, p_exp, p_got)
    $b$ $f$;
  -- Envelhece um pedido (e as suas ofertas e escolhas, com o prazo de confirmar), como postgres
  execute $f$
    create function pg_temp.qa6d_shift(p_pr uuid, p_iv interval) returns void language plpgsql as $b$
    begin
      reset role;
      alter table public.public_requests disable trigger public_requests_guard;
      update public.public_requests set published_at = published_at - p_iv, open_until = open_until - p_iv
       where id = p_pr;
      alter table public.public_requests enable trigger public_requests_guard;
      alter table public.public_request_offers disable trigger public_request_offers_guard;
      update public.public_request_offers set created_at = created_at - p_iv where public_request_id = p_pr;
      alter table public.public_request_offers enable trigger public_request_offers_guard;
      alter table public.public_request_choices disable trigger public_request_choices_guard;
      update public.public_request_choices
         set chosen_at = chosen_at - p_iv, confirm_until = confirm_until - extract(day from p_iv)::integer
       where public_request_id = p_pr;
      alter table public.public_request_choices enable trigger public_request_choices_guard;
    end $b$ $f$;
  -- Publica (cliente), dá a oferta (MA), escolhe (cliente) e envelhece; devolve o pedido
  execute $f$
    create function pg_temp.qa6d_chosen(p_client uuid, p_med uuid, p_answers jsonb, p_pub text, p_ver text,
                                        p_age interval) returns uuid language plpgsql as $b$
    declare v_pr uuid; v_of uuid;
    begin
      perform pg_temp.qa6d_act(p_client);
      select x.public_request_id into v_pr from public.publish_public_request(gen_random_uuid(), 'automovel', p_answers, p_pub) x;
      perform pg_temp.qa6d_act(p_med);
      select x.offer_id into v_of from public.create_public_request_offer(gen_random_uuid(), v_pr, 'axa', null, 400, 450,
                                                                          array['rc'], 'fixa_300', 15, null) x;
      perform pg_temp.qa6d_act(p_client);
      perform 1 from public.choose_public_request_offer(gen_random_uuid(), v_of, p_ver, null);
      perform pg_temp.qa6d_shift(v_pr, p_age);
      return v_pr;
    end $b$ $f$;
  -- O cliente retira o acesso (caminho real) e a retirada é envelhecida
  execute $f$
    create function pg_temp.qa6d_withdraw(p_client uuid, p_office uuid, p_ago interval) returns text language plpgsql as $b$
    declare v_r text;
    begin
      perform pg_temp.qa6d_act(p_client);
      v_r := pg_temp.qa6d_err(format($s$update public.consent_grants set status = 'retirada'
                                         where client_id = %L and office_id = %L and status = 'ativa'$s$, p_client, p_office));
      reset role;
      alter table public.consent_grants disable trigger consent_grants_before_update;
      update public.consent_grants set withdrawn_at = now() - p_ago
       where client_id = p_client and office_id = p_office and status = 'retirada';
      alter table public.consent_grants enable trigger consent_grants_before_update;
      return v_r;
    end $b$ $f$;
  execute $f$
    create function pg_temp.qa6d_state(p_client uuid, p_pr uuid) returns text language plpgsql as $b$
    declare v text;
    begin
      perform pg_temp.qa6d_act(p_client);
      select format('%s/%s/%s/%s', x.status, x.can_choose::text, coalesce(x.choice_state, '-'), (x.chosen_offer_id is null)::text)
        into v from public.get_my_public_request(p_pr) x;
      reset role;
      return coalesce(v, 'sem linha');
    end $b$ $f$;
  execute $f$
    create function pg_temp.qa6d_marks(p_pr uuid) returns integer language sql as $b$
      select count(*)::integer from private.public_request_marks k where k.public_request_id = p_pr and k.kind = 'choice_closed'
    $b$ $f$;
  execute $f$
    create function pg_temp.qa6d_snap(p_users uuid[]) returns text language sql as $b$
      select coalesce((select string_agg(format('%s=%s', e, n), ',' order by e)
                       from (select event e, sum(n) n from public.public_request_counters group by event) z), '')
             || ' marcas=' || (select count(*) from private.public_request_marks)
             || ' avisos=' || (select count(*) from public.notifications n where n.recipient_id = any (p_users))
             || ' trocas=' || (select count(*) from public.public_request_choices c where c.superseded_at is not null)
    $b$ $f$;

  -- ---------------------------------------------------------------------------
  -- 1. Preparação (como postgres)
  -- ---------------------------------------------------------------------------
  perform set_config('request.jwt.claims', '', true);
  perform set_config('request.jwt.claim.sub', '', true);
  if not exists (select 1 from information_schema.columns where table_schema = 'private'
                 and table_name = 'public_request_ops_config' and column_name = 'chosen_no_access_close_days') then
    raise exception 'Preparação: migração 006d por aplicar';
  end if;
  v_ver   := public.current_consent_version();
  v_pub   := private.pr_text_version('publicacao');
  v_terms := private.pr_text_version('termos_escritorio');

  -- ---------------------------------------------------------------------------
  -- Z01. Servidor (antes de mexer na configuração)
  -- ---------------------------------------------------------------------------
  select string_agg(format('%s:%s%s%s', z.proname, z.n, z.anon_x::int, z.def::int), ',' order by z.proname)
    into v_t
  from (select p.proname, count(*) over (partition by p.proname) n,
               has_function_privilege('anon', p.oid, 'execute') anon_x,
               p.proconfig = array['search_path=""']
                 and p.prosecdef = (p.proname <> 'trg_public_request_choices_guard') def
        from pg_proc p join pg_namespace n on n.oid = p.pronamespace
        where (n.nspname, p.proname) in (('public', 'trg_public_request_choices_guard'),
                                         ('private', 'public_requests_tick'), ('private', 'public_requests_retention'),
                                         ('private', 'trg_pr_counters_limits'))) z;
  v_t := v_t || ' N=' || (select c.chosen_no_access_close_days from private.public_request_ops_config c where c.id)
      || ' default=' || (select column_default from information_schema.columns where table_schema = 'private'
                           and table_name = 'public_request_ops_config' and column_name = 'chosen_no_access_close_days')
      || ' marca=' || (position('choice_closed' in (select pg_get_constraintdef(oid) from pg_constraint
                                                    where conrelid = 'private.public_request_marks'::regclass
                                                      and conname = 'public_request_marks_kind_check')) > 0);
  v_out := v_out || pg_temp.qa6d_chk('Z01', 'servidor', 'funções recriadas: 1 assinatura, sem anon, search_path vazio, definer como antes (a guarda não); N = 30 por defeito; marca choice_closed aceite',
    'public_requests_retention:101,public_requests_tick:101,trg_pr_counters_limits:101,trg_public_request_choices_guard:101 N=30 default=30 marca=true', v_t);

  update private.public_request_ops_config
     set fuse_publish_per_hour = 100000, fuse_register_per_hour = 100000,
         retention_days = 30, chosen_no_access_close_days = 30
   where id;
  update private.public_request_digest_state set digested_until = date_trunc('hour', now()) where id;

  insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at,
                          raw_app_meta_data, raw_user_meta_data, created_at, updated_at, is_sso_user, is_anonymous,
                          last_sign_in_at)
  select u.id, '00000000-0000-0000-0000-000000000000'::uuid, 'authenticated', 'authenticated',
         v_tag || '-' || u.k || '@example.invalid', '', now(),
         '{"provider":"email","providers":["email"]}'::jsonb, '{}'::jsonb, now(), now(), false, false, now()
  from (values (v_ma, 'ma', 'mediador'), (v_adm, 'adm', 'admin'),
               (v_c1, 'c1', 'cliente'), (v_c2, 'c2', 'cliente'), (v_c3, 'c3', 'cliente'),
               (v_c4, 'c4', 'cliente'), (v_c5, 'c5', 'cliente'), (v_c6, 'c6', 'cliente')) as u(id, k, r);
  insert into public.profiles (id, role, full_name, email)
  select u.id, u.r::public.app_role, v_tag || ' ' || upper(u.k), v_tag || '-' || u.k || '@example.invalid'
  from (values (v_ma, 'ma', 'mediador'), (v_adm, 'adm', 'admin'),
               (v_c1, 'c1', 'cliente'), (v_c2, 'c2', 'cliente'), (v_c3, 'c3', 'cliente'),
               (v_c4, 'c4', 'cliente'), (v_c5, 'c5', 'cliente'), (v_c6, 'c6', 'cliente')) as u(id, k, r);
  insert into public.offices (id, name) values (v_a, v_tag || ' A');
  insert into public.office_members (user_id, office_id) values (v_ma, v_a);
  perform pg_temp.qa6d_act(v_ma);
  perform 1 from public.save_office_public_settings('braga', '408600001', array['automovel'], array['braga'], v_terms);

  r1 := pg_temp.qa6d_chosen(v_c1, v_ma, v_auto, v_pub, v_ver, interval '60 days');
  r2 := pg_temp.qa6d_chosen(v_c2, v_ma, v_auto, v_pub, v_ver, interval '60 days');
  r3 := pg_temp.qa6d_chosen(v_c3, v_ma, v_auto, v_pub, v_ver, interval '60 days');
  r4 := pg_temp.qa6d_chosen(v_c4, v_ma, v_auto, v_pub, v_ver, interval '43 days');
  r5 := pg_temp.qa6d_chosen(v_c5, v_ma, v_auto, v_pub, v_ver, interval '100 days');
  v_t := pg_temp.qa6d_withdraw(v_c1, v_a, interval '31 days')
      || pg_temp.qa6d_withdraw(v_c2, v_a, interval '29 days')
      || pg_temp.qa6d_withdraw(v_c4, v_a, interval '40 days')
      || pg_temp.qa6d_withdraw(v_c5, v_a, interval '70 days');
  if v_t <> 'okokokok' then
    raise exception 'Preparação: retirar o acesso falhou: %', v_t;
  end if;
  reset role;
  select c.id, c.request_id into ch1, q1 from public.public_request_choices c where c.public_request_id = r1;
  select c.request_id into q5 from public.public_request_choices c where c.public_request_id = r5;
  -- Notificação ligada ao pedido de C5 (para ver a retenção apagá-la)
  perform private.notify(v_c5, 'pedido_publico_fechado', 'qa', null, 'public_request', r5);

  -- ---------------------------------------------------------------------------
  -- 2. 1.ª corrida da tarefa
  -- ---------------------------------------------------------------------------
  v_t3 := (select coalesce(sum(n), 0)::text from public.public_request_counters where event = 'expired');
  v_n := (select count(*) from public.notifications n where n.recipient_id in (v_c1, v_c2, v_c3, v_c4, v_c5, v_ma, v_adm));
  perform private.public_requests_tick();

  -- D01
  v_t := 'C1:' || pg_temp.qa6d_state(v_c1, r1);
  perform pg_temp.qa6d_act(v_ma);
  v_t := v_t || ' MA:' || coalesce((select x.status from public.get_my_office_offer(r1) x), 'sem linha');
  reset role;
  v_t := v_t || ' marca=' || pg_temp.qa6d_marks(r1)
      || '/' || (select k.result || '/' || (k.event_at = g.withdrawn_at + interval '30 days')
                 from private.public_request_marks k
                 cross join (select max(withdrawn_at) withdrawn_at from public.consent_grants
                             where client_id = v_c1 and office_id = v_a) g
                 where k.public_request_id = r1 and k.kind = 'choice_closed')
      || ' troca=' || (select (c.superseded_at is not null)::text from public.public_request_choices c where c.id = ch1)
      || ' pedido002=' || (select count(*) from public.requests where id = q1);
  v_out := v_out || pg_temp.qa6d_chk('D01', 'C1, MA', 'escolhido, acesso retirado há N+1 dias: fecha como expirado (sem escolha, sem escolher); oferta "nao_escolhida" para o escritório; marca com prazo = retirada + N; o pedido 002 fica',
    'C1:expirado/false/-/true MA:nao_escolhida marca=1/expirado/true troca=true pedido002=1', v_t);

  -- D02
  v_t := 'C2:' || pg_temp.qa6d_state(v_c2, r2) || ' marca=' || pg_temp.qa6d_marks(r2);
  perform pg_temp.qa6d_act(v_ma);
  v_t := v_t || ' MA:' || coalesce((select x.status from public.get_my_office_offer(r2) x), 'sem linha');
  reset role;
  v_out := v_out || pg_temp.qa6d_chk('D02', 'C2, MA', 'escolhido, acesso retirado há N-1 dias: não fecha',
    'C2:escolhido/false/acesso_retirado/false marca=0 MA:escolhida', v_t);

  -- D03
  v_t := 'C3:' || pg_temp.qa6d_state(v_c3, r3) || ' marca=' || pg_temp.qa6d_marks(r3)
      || ' acesso=' || private.has_active_grant(v_c3, v_a);
  v_out := v_out || pg_temp.qa6d_chk('D03', 'C3', 'escolhido há 60 dias com o acesso ativo: não fecha',
    'C3:escolhido/false/prazo_passado/false marca=0 acesso=true', v_t);

  -- D04
  v_t := 'C4:' || pg_temp.qa6d_state(v_c4, r4) || ' marca=' || pg_temp.qa6d_marks(r4);
  v_out := v_out || pg_temp.qa6d_chk('D04', 'C4', 'acesso retirado dentro do prazo (há 40 dias), a escolha acabou há N-1: não fecha (conta do fim da escolha)',
    'C4:escolhido/false/acesso_retirado/false marca=0', v_t);

  -- D05
  v_t := 'expired+' || ((select coalesce(sum(n), 0) from public.public_request_counters where event = 'expired') - v_t3::numeric)
      || ' C5marca=' || pg_temp.qa6d_marks(r5)
      || ' avisos=' || (v_n = (select count(*) from public.notifications n
                               where n.recipient_id in (v_c1, v_c2, v_c3, v_c4, v_c5, v_ma, v_adm)));
  v_t2 := pg_temp.qa6d_snap(array[v_c1, v_c2, v_c3, v_c4, v_c5, v_ma, v_adm]);
  perform private.public_requests_tick();
  perform private.public_requests_tick();
  v_t := v_t || ' iguais=' || (v_t2 = pg_temp.qa6d_snap(array[v_c1, v_c2, v_c3, v_c4, v_c5, v_ma, v_adm]))
      || ' log=' || (select (l.counts ->> 'closed_chosen') from private.public_request_task_log l
                     where l.job = 'tick' and l.step = 'run' order by l.id desc limit 1);
  v_out := v_out || pg_temp.qa6d_chk('D05', 'servidor', 'contagens: +2 expirados (C1, C5) na 1.ª corrida, nenhum aviso novo a clientes, mediador ou admin; mais 2 corridas não mudam contadores, marcas, avisos nem escolhas',
    'expired+2 C5marca=1 avisos=true iguais=true log=0', v_t);

  -- ---------------------------------------------------------------------------
  -- D06. Retenção
  -- ---------------------------------------------------------------------------
  v_t2 := pg_temp.qa6d_snap(array[]::uuid[]);
  v_t2 := split_part(v_t2, ' marcas=', 1);
  perform private.public_requests_retention();
  v_t := 'C5:' || (select count(*) from public.public_requests where id = r5)
      || '/' || (select count(*) from public.public_request_offers where public_request_id = r5)
      || '/' || (select count(*) from public.public_request_choices where public_request_id = r5)
      || '/' || (select count(*) from private.public_request_marks where public_request_id = r5)
      || '/' || (select count(*) from public.notifications where object_type = 'public_request' and object_id = r5)
      || ' pedido002=' || (select count(*) from public.requests where id = q5)
      || ' contadores=' || (v_t2 = split_part(pg_temp.qa6d_snap(array[]::uuid[]), ' marcas=', 1))
      || ' restam=' || (select count(*) from public.public_requests where id in (r1, r2, r3, r4))
      || ' guarda=' || pg_temp.qa6d_err(format('delete from public.public_request_choices where id = %L', ch1));
  v_out := v_out || pg_temp.qa6d_chk('D06', 'servidor', 'retenção: C5 (fechado há 40 dias) apagado: pedido, ofertas, escolhas, marcas e notificações do pedido; o pedido 002 fica; contadores iguais; C1 (fechado há 1 dia), C2, C3, C4 ficam; apagar uma escolha fora da retenção recusado',
    'C5:0/0/0/0/0 pedido002=1 contadores=true restam=4 guarda=A escolha não se apaga/42501', v_t);

  -- ---------------------------------------------------------------------------
  -- D07. N muda com UPDATE
  -- ---------------------------------------------------------------------------
  r6 := pg_temp.qa6d_chosen(v_c6, v_ma, v_auto, v_pub, v_ver, interval '60 days');
  v_t := pg_temp.qa6d_withdraw(v_c6, v_a, interval '45 days');
  reset role;
  update private.public_request_ops_config set chosen_no_access_close_days = 60 where id;
  perform private.public_requests_tick();
  v_t := v_t || ' N60:' || pg_temp.qa6d_state(v_c6, r6) || '/' || pg_temp.qa6d_marks(r6);
  update private.public_request_ops_config set chosen_no_access_close_days = 30 where id;
  perform private.public_requests_tick();
  v_t := v_t || ' N30:' || pg_temp.qa6d_state(v_c6, r6) || '/' || pg_temp.qa6d_marks(r6);
  v_out := v_out || pg_temp.qa6d_chk('D07', 'C6', 'retirado há 45 dias: com N = 60 não fecha; depois do UPDATE para N = 30 fecha',
    'ok N60:escolhido/false/acesso_retirado/false/0 N30:expirado/false/-/true/1', v_t);

  -- ---------------------------------------------------------------------------
  -- D08. P13: frase do aviso do fusível (valores reais da configuração)
  -- ---------------------------------------------------------------------------
  reset role;
  update private.public_request_ops_config set fuse_publish_per_hour = 20, fuse_register_per_hour = 60 where id;
  delete from private.public_request_alerts where hour = date_trunc('hour', now()) and kind in ('global_publish', 'global_register');
  insert into public.public_request_limit_events (kind, type_code) values ('global_limit', 'automovel');
  insert into public.public_request_limit_events (kind, type_code) values ('global_limit', null);
  select string_agg(n.title, ' | ' order by n.title) into v_t
  from public.notifications n where n.recipient_id = v_adm and n.kind = 'limite_global';
  v_out := v_out || pg_temp.qa6d_chk('D08', 'ADM', 'aviso do fusível ao admin: "20 na última hora" e "60 na última hora", sem "mais de"',
    'Publicações paradas pelo limite global: 20 na última hora | Registos parados pelo limite global: 60 na última hora',
    coalesce(v_t, 'nenhum'));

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
    message = format(E'QA 006d: %s PASS, %s FAIL (de %s linhas). Erro propositado: ROLLBACK feito, nada ficou gravado.\n%s',
                     v_pass, v_fail, cardinality(v_out), array_to_string(v_out, E'\n'));
end
$qa$;
