-- =============================================================================
-- QA 006c Pedido público, qualidade e limites: casos extra do QA
-- (tarefa T2 de docs/features/006-pedido-publico/04-plan-006c.md)
-- Ficheiro : supabase/tests/006c_qa_extra.sql
-- Data     : 2026-12-10
-- Spec     : docs/features/006-pedido-publico/02-spec-006c.md (stories 1 a 6),
--            contrato em 04-plan-006c.md ("Contrato 006c1"), decisões do lead
--            de 10/12 em docs/decisions.md (o Bloquear pela ficha só vale para
--            pedidos publicados depois; reativar devolve as ofertas por
--            escolher). Completa supabase/tests/006c1_isolation_matrix.sql
--            (não repete os casos dela).
-- Requer   : todas as migrações até 20261211120000_006c1_quality_limits.
--
-- COMO CORRER (lead; SQL Editor do Supabase ou API de gestão, como postgres)
--   Colar o ficheiro inteiro e correr. TERMINA SEMPRE EM ERRO, de propósito: o
--   erro é o relatório ("QA 006c extra: N PASS, N FAIL, N RISCO ...") e faz o
--   ROLLBACK de tudo (utilizadores, escritórios, pedidos, ofertas, escolhas,
--   concessões, bloqueios, contadores, marcas, notificações, configuração e as
--   auxiliares pg_temp.qa6cx_*).
--   NÃO correr nos minutos certos :00, :15, :30, :45 (UTC): a tarefa agendada
--   real usa o mesmo advisory lock e a chamada direta à tarefa seria saltada.
--
-- COMO SIMULA (igual à matriz 006c1)
--   set local role authenticated|anon|service_role + request.jwt.claims.
--   O tempo não passa dentro da transação: os pedidos são "envelhecidos" como
--   postgres com os triggers de guarda desligados SÓ nesses UPDATE. A tarefa e
--   a retenção são chamadas diretamente. Fusíveis subidos no início.
--
-- Esperado (ao vivo a 10/12, 22:0x UTC): "QA 006c extra: 14 PASS, 0 FAIL, 1 RISCO
-- (de 15 linhas)". RISCO: N12 (aviso D7 repetido em ciclos de suspensão).
--
-- Linhas
--   PASS  o comportamento é o da spec/contrato.
--   FAIL  diverge da spec ou do contrato (bug; ver 05-qa-006c.md).
--   RISCO o comportamento é o descrito em "esperado" e fica para decisão (não
--         é bug pela letra da spec; ver os riscos do 05-qa-006c.md).
--
-- Casos
--   Z01  funções mudadas pela 006c1 (fora das 10 novas): 1 assinatura, sem anon
--   N01  números: um mediador nunca vê os de outro escritório (também com
--        contadores antigos de outro escritório); períodos
--   N02  admin: nenhuma coluna nem valor com dados pessoais nas RPCs do painel;
--        as RPCs de cliente/mediador com ids reais dão 0 linhas ao admin
--   N03  fuga 6.2: um cliente bloqueado pelo resumo e um sem bloqueio dão
--        exatamente as mesmas respostas na ficha (estado, Bloquear, Desbloquear)
--   N04  6.2: desbloquear pela lista do resumo mantém o da ficha; Desbloquear na
--        ficha mantém o do resumo e responde igual a um da ficha só
--   N05  bloqueio pela ficha: pedido já visível continua a aceitar ofertas
--        novas; pedido escondido responde como um id que não existe
--   N06  isolamento do bloqueio pela ficha entre escritórios e papéis
--   N07  tarefa idempotente: 3 corridas = 1 corrida (avisos, contadores,
--        marcas), incluindo sem ofertas, fecho, expiração e lembretes
--   N08  lote horário: sem objeto, sem corpo e sem hora do pedido
--   N09  retenção: só fechados sem escolha há mais de 30 dias contados do fecho
--        (não da publicação); com escolha nunca; auditoria fica
--   N10  fusível: janela deslizante (liberta sozinho), retry_at, a chave da
--        recusa serve depois (sem duplicar), o limite do cliente vem primeiro
--   N11  suspensão: só as ofertas por escolher; D7 só a quem tem uma; escolher
--        recusado; mediador mantém "enviada" e os números; reativar devolve a
--        oferta e escolhe-se; desligado + suspenso + reativado continua
--        desligado e volta a poder ligar
--   N12  suspender duas vezes a mesma oferta pendente: D7 repete (RISCO)
--   N13  contadores, números do mediador e painel do admin iguais antes e
--        depois do apagamento de conta (007a), com escolha confirmada e durações
--   N14  painel do admin: limites de paginação
-- =============================================================================

do $qa$
declare
  v_tag   text := 'qa6cx-' || substr(replace(gen_random_uuid()::text, '-', ''), 1, 10);
  v_ptag  text := 'pessoa' || substr(replace(gen_random_uuid()::text, '-', ''), 1, 10);
  v_ver   text;
  v_pub   text;
  v_terms text;
  v_today date;
  v_a uuid := gen_random_uuid();  v_b uuid := gen_random_uuid();  v_s uuid := gen_random_uuid();
  v_s2 uuid := gen_random_uuid(); v_e uuid := gen_random_uuid();
  v_ma uuid := gen_random_uuid(); v_mb uuid := gen_random_uuid(); v_ms uuid := gen_random_uuid();
  v_ms2 uuid := gen_random_uuid(); v_me uuid := gen_random_uuid();
  v_adm uuid := gen_random_uuid();
  v_cx uuid := gen_random_uuid(); v_cy uuid := gen_random_uuid(); v_cz uuid := gen_random_uuid();
  v_cn uuid := gen_random_uuid(); v_cf uuid := gen_random_uuid(); v_ce uuid := gen_random_uuid();
  v_cr uuid := gen_random_uuid();
  v_k1 uuid := gen_random_uuid(); v_k2 uuid := gen_random_uuid(); v_k3 uuid := gen_random_uuid();
  v_k4 uuid := gen_random_uuid(); v_k5 uuid := gen_random_uuid();
  v_f1 uuid := gen_random_uuid(); v_f2 uuid := gen_random_uuid();
  v_s1 uuid := gen_random_uuid(); v_sx uuid := gen_random_uuid(); v_sc uuid := gen_random_uuid();
  v_d1 uuid := gen_random_uuid();
  v_auto  jsonb := '{"district":"braga","age":"40_49","licence_years":"5_9","vehicle":"renault_clio","plate_year":"2015_2016","fuel":"gasoleo","use":"particular","garage":"nao","claims":"um","cover":"rc"}';
  v_auto2 jsonb;
  v_tplo  text := 'select * from public.create_public_request_offer(%L::uuid, %L::uuid, %L, %L, %L::numeric, %L::numeric, %L::text[], %L, %L::integer, %L)';
  rX uuid; rY uuid; rZ uuid; rZ2 uuid; rN1 uuid; rF1 uuid; rE1 uuid; rR1 uuid;
  rK1 uuid; rK2 uuid; rK3 uuid; rK4 uuid; rK5 uuid; rS1 uuid; rSx uuid; rSc uuid; rD1 uuid; rCE uuid;
  oA uuid; oB uuid; oS uuid; oSx uuid; oSc uuid; oAs uuid; oCEa uuid;
  reqCE uuid;
  v_blkY uuid;
  v_key  uuid := gen_random_uuid();
  v_out   text[] := '{}';
  v_t     text;
  v_t2    text;
  v_t3    text;
  v_n     int;
  v_n2    int;
  v_pass  int; v_fail int; v_risk int;
begin
  -- ---------------------------------------------------------------------------
  -- 0. Auxiliares temporárias (desaparecem no ROLLBACK)
  -- ---------------------------------------------------------------------------
  execute $f$
    create function pg_temp.qa6cx_act(p_uid uuid) returns void language plpgsql as $b$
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
    create function pg_temp.qa6cx_err(p_sql text) returns text language plpgsql as $b$
    declare v_d text;
    begin
      execute p_sql;
      return 'ok';
    exception when others then
      get stacked diagnostics v_d = pg_exception_detail;
      return sqlerrm || '/' || sqlstate || coalesce('/' || nullif(v_d, ''), '');
    end $b$ $f$;
  execute $f$
    create function pg_temp.qa6cx_val(p_sql text) returns text language plpgsql as $b$
    declare v text;
    begin
      execute p_sql into v;
      return coalesce(v, 'null');
    exception when others then
      return 'ERR:' || sqlerrm;
    end $b$ $f$;
  execute $f$
    create function pg_temp.qa6cx_chk(p_id text, p_who text, p_desc text, p_exp text, p_got text) returns text
    language sql as $b$
      select format('%s | %s | %s | %s | esperado: %s | obtido: %s',
                    case when p_exp = p_got then 'PASS' else 'FAIL' end, p_id, p_who, p_desc, p_exp, p_got)
    $b$ $f$;
  execute $f$
    create function pg_temp.qa6cx_risk(p_id text, p_who text, p_desc text, p_exp text, p_got text) returns text
    language sql as $b$
      select format('%s | %s | %s | %s | esperado: %s | obtido: %s',
                    case when p_exp = p_got then 'RISCO' else 'FAIL' end, p_id, p_who, p_desc, p_exp, p_got)
    $b$ $f$;
  execute $f$
    create function pg_temp.qa6cx_n(p_uid uuid, p_kind text) returns integer language sql as $b$
      select count(*)::integer from public.notifications n where n.recipient_id = p_uid and n.kind = p_kind
    $b$ $f$;
  -- Envelhece um pedido (e as suas ofertas, escolhas e leituras), como postgres
  execute $f$
    create function pg_temp.qa6cx_shift(p_pr uuid, p_iv interval) returns void language plpgsql as $b$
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
  execute $f$
    create function pg_temp.qa6cx_snap() returns text language sql as $b$
      select coalesce(string_agg(format('%s=%s', e, n), ',' order by e), '') || ' dur=' ||
             (select count(*) from public.public_request_offer_durations)
      from (select event e, sum(n) n from public.public_request_counters group by event) z
    $b$ $f$;
  execute $f$
    create function pg_temp.qa6cx_pub(p_client uuid, p_answers jsonb, p_ver text) returns uuid language plpgsql as $b$
    declare v uuid;
    begin
      perform pg_temp.qa6cx_act(p_client);
      select x.public_request_id into v from public.publish_public_request(gen_random_uuid(), 'automovel', p_answers, p_ver) x;
      return v;
    end $b$ $f$;
  execute $f$
    create function pg_temp.qa6cx_offer(p_med uuid, p_pr uuid) returns uuid language plpgsql as $b$
    declare v uuid;
    begin
      perform pg_temp.qa6cx_act(p_med);
      select x.offer_id into v from public.create_public_request_offer(gen_random_uuid(), p_pr, 'axa', null, 400, 450,
                                                                       array['rc'], 'fixa_300', 15, null) x;
      return v;
    end $b$ $f$;

  -- ---------------------------------------------------------------------------
  -- 1. Preparação (como postgres)
  -- ---------------------------------------------------------------------------
  perform set_config('request.jwt.claims', '', true);
  perform set_config('request.jwt.claim.sub', '', true);
  if to_regclass('private.public_request_ops_config') is null then
    raise exception 'Preparação: migração 006c1 por aplicar';
  end if;
  v_ver   := public.current_consent_version();
  v_pub   := private.pr_text_version('publicacao');
  v_terms := private.pr_text_version('termos_escritorio');
  v_today := private.pr_today();
  v_auto2 := v_auto - 'age' || '{"age":"50_59"}';
  update private.public_request_ops_config
     set fuse_publish_per_hour = 100000, fuse_register_per_hour = 100000,
         notify_office_suspension = true, notify_client_offer_unavailable = true
   where id;
  update private.public_request_digest_state set digested_until = date_trunc('hour', now()) where id;

  insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at,
                          raw_app_meta_data, raw_user_meta_data, created_at, updated_at, is_sso_user, is_anonymous,
                          last_sign_in_at)
  select u.id, '00000000-0000-0000-0000-000000000000'::uuid, 'authenticated', 'authenticated',
         case when u.r = 'cliente' then v_ptag else v_tag end || '-' || u.k || '@example.invalid', '', now(),
         '{"provider":"email","providers":["email"]}'::jsonb, '{}'::jsonb, now(), now(), false, false, now()
  from (values (v_ma, 'ma', 'mediador'), (v_mb, 'mb', 'mediador'), (v_ms, 'ms', 'mediador'),
               (v_ms2, 'ms2', 'mediador'), (v_me, 'me', 'mediador'), (v_adm, 'adm', 'admin'),
               (v_cx, 'cx', 'cliente'), (v_cy, 'cy', 'cliente'), (v_cz, 'cz', 'cliente'), (v_cn, 'cn', 'cliente'),
               (v_cf, 'cf', 'cliente'), (v_ce, 'ce', 'cliente'), (v_cr, 'cr', 'cliente'),
               (v_k1, 'k1', 'cliente'), (v_k2, 'k2', 'cliente'), (v_k3, 'k3', 'cliente'), (v_k4, 'k4', 'cliente'),
               (v_k5, 'k5', 'cliente'), (v_f1, 'f1', 'cliente'), (v_f2, 'f2', 'cliente'),
               (v_s1, 's1', 'cliente'), (v_sx, 'sx', 'cliente'), (v_sc, 'sc', 'cliente'),
               (v_d1, 'd1', 'cliente')) as u(id, k, r);
  insert into public.profiles (id, role, full_name, email)
  select u.id, u.r::public.app_role,
         case when u.r = 'cliente' then v_ptag || ' ' || upper(u.k) else v_tag || ' ' || upper(u.k) end,
         case when u.r = 'cliente' then v_ptag else v_tag end || '-' || u.k || '@example.invalid'
  from (values (v_ma, 'ma', 'mediador'), (v_mb, 'mb', 'mediador'), (v_ms, 'ms', 'mediador'),
               (v_ms2, 'ms2', 'mediador'), (v_me, 'me', 'mediador'), (v_adm, 'adm', 'admin'),
               (v_cx, 'cx', 'cliente'), (v_cy, 'cy', 'cliente'), (v_cz, 'cz', 'cliente'), (v_cn, 'cn', 'cliente'),
               (v_cf, 'cf', 'cliente'), (v_ce, 'ce', 'cliente'), (v_cr, 'cr', 'cliente'),
               (v_k1, 'k1', 'cliente'), (v_k2, 'k2', 'cliente'), (v_k3, 'k3', 'cliente'), (v_k4, 'k4', 'cliente'),
               (v_k5, 'k5', 'cliente'), (v_f1, 'f1', 'cliente'), (v_f2, 'f2', 'cliente'),
               (v_s1, 's1', 'cliente'), (v_sx, 'sx', 'cliente'), (v_sc, 'sc', 'cliente'),
               (v_d1, 'd1', 'cliente')) as u(id, k, r);
  insert into public.offices (id, name) values
    (v_a, v_tag || ' A'), (v_b, v_tag || ' B'), (v_s, v_tag || ' S'), (v_s2, v_tag || ' S2'), (v_e, v_tag || ' E');
  insert into public.office_members (user_id, office_id) values
    (v_ma, v_a), (v_mb, v_b), (v_ms, v_s), (v_ms2, v_s2), (v_me, v_e);

  perform pg_temp.qa6cx_act(v_ma);
  perform 1 from public.save_office_public_settings('braga', '408100001', array['automovel'], array['braga'], v_terms);
  perform pg_temp.qa6cx_act(v_mb);
  perform 1 from public.save_office_public_settings('braga', '408100002', array['automovel'], array['braga'], v_terms);
  perform pg_temp.qa6cx_act(v_ms);
  perform 1 from public.save_office_public_settings('braga', '408100003', array['automovel'], array['braga'], v_terms);
  perform pg_temp.qa6cx_act(v_ms2);
  perform 1 from public.save_office_public_settings('braga', '408100004', array['automovel'], array['braga'], v_terms);

  -- ---------------------------------------------------------------------------
  -- Z01. Funções mudadas pela 006c1 (as 10 novas estão na Z01 da matriz)
  -- ---------------------------------------------------------------------------
  reset role;
  select string_agg(format('%s:%s%s%s', p.proname, count_ov, anon_x::int, def::int), ',' order by p.proname)
    into v_t
  from (select p.proname, count(*) over (partition by p.proname) count_ov,
               has_function_privilege('anon', p.oid, 'execute') anon_x,
               p.prosecdef and p.proconfig = array['search_path=""'] def
        from pg_proc p join pg_namespace n on n.oid = p.pronamespace
        where n.nspname = 'public' and p.proname in ('publish_public_request', 'block_public_request_client',
          'unblock_public_request_client', 'list_public_request_blocks', 'client_request_offices',
          'create_client_requests', 'claim_register_slot')) p;
  v_t := v_t || ' auth_claim=' || has_function_privilege('authenticated', 'public.claim_register_slot(text, text)', 'execute');
  v_out := v_out || pg_temp.qa6cx_chk('Z01', 'servidor', 'funções recriadas pela 006c1: 1 assinatura cada, sem anon, definer com search_path vazio; claim_register_slot fechado à app',
    'block_public_request_client:101,claim_register_slot:101,client_request_offices:101,create_client_requests:101,list_public_request_blocks:101,publish_public_request:101,unblock_public_request_client:101 auth_claim=false', v_t);

  -- ---------------------------------------------------------------------------
  -- N01. Números: um mediador nunca vê os de outro escritório
  -- ---------------------------------------------------------------------------
  rX := pg_temp.qa6cx_pub(v_cx, v_auto, v_pub);
  oA := pg_temp.qa6cx_offer(v_ma, rX);
  reset role;
  -- Contadores antigos de A (fora dos 30 dias) e de um escritório sem adesão (E)
  insert into public.public_request_counters (day, event, type_code, district, office_id, n) values
    (v_today - 40, 'offer', 'automovel', 'braga', v_a, 7),
    (v_today - 2,  'offer', 'automovel', 'braga', v_e, 3);
  perform pg_temp.qa6cx_act(v_ma);
  select format('MA:%s/%s/%s', (select offers from public.get_office_public_stats('30d')),
                (select offers from public.get_office_public_stats('all')),
                (select offers_all from public.get_office_public_stats('7d'))) into v_t;
  perform pg_temp.qa6cx_act(v_mb);
  select v_t || format(' MB:%s/%s/%s', x.offers, x.offers_all, coalesce(x.median_offer_seconds::text, '-'))
    into v_t from public.get_office_public_stats('all') x;
  perform pg_temp.qa6cx_act(v_me);
  select v_t || format(' ME:%s/%s', x.offers, x.offers_all) into v_t from public.get_office_public_stats('30d') x;
  perform pg_temp.qa6cx_act(v_cx);
  v_t := v_t || ' CX:' || pg_temp.qa6cx_val('select count(*) from public.get_office_public_stats(''all'')');
  v_out := v_out || pg_temp.qa6cx_chk('N01', 'MA, MB, ME, CX', 'números só do escritório de quem pede (A 1 no período e 8 desde o início; B nada; E só os seus 3); cliente 0 linhas',
    'MA:1/8/8 MB:0/0/- ME:3/3 CX:0', v_t);

  -- ---------------------------------------------------------------------------
  -- N02. Admin: sem dados pessoais nas RPCs do painel
  -- ---------------------------------------------------------------------------
  reset role;
  select count(*) into v_n
  from pg_proc p join pg_namespace n on n.oid = p.pronamespace
  where n.nspname = 'public'
    and p.proname in ('admin_public_request_overview', 'admin_public_request_breakdown', 'admin_public_request_offices',
                      'admin_suspend_office_public_requests', 'admin_reactivate_office_public_requests',
                      'get_office_public_stats', 'get_office_public_suspension')
    and pg_get_function_result(p.oid) ~ '\m(client_id|public_request_id|offer_id|request_id|email|full_name|summary|answers|note|ref|user_id)\M';
  v_t3 := (select ref from public.public_requests where id = rX);
  perform pg_temp.qa6cx_act(v_adm);
  select coalesce(string_agg(t, ' '), '') into v_t2 from (
    select to_jsonb(x)::text t from public.admin_public_request_overview('all') x
    union all select to_jsonb(x)::text from public.admin_public_request_breakdown('all') x
    union all select to_jsonb(x)::text from public.admin_public_request_offices('all', 100, 0) x) z;
  v_t := format('colunas=%s', v_n)
      || ' valores=' || ((position(v_ptag in v_t2) > 0) or (position(rX::text in v_t2) > 0) or (position(oA::text in v_t2) > 0)
                         or (position(v_cx::text in v_t2) > 0) or (position('renault' in lower(v_t2)) > 0)
                         or (position(v_t3 in v_t2) > 0));
  v_t := v_t || ' leituras=' || pg_temp.qa6cx_val(format('select count(*) from public.get_public_request_summary(%L) where summary is not null', rX))
      || '/' || pg_temp.qa6cx_val(format('select count(*) from public.list_my_public_request_offers(%L)', rX))
      || '/' || pg_temp.qa6cx_val(format('select count(*) from public.get_my_office_offer(%L)', rX))
      || '/' || pg_temp.qa6cx_val(format('select count(*) from public.get_my_public_request(%L)', rX))
      || '/' || pg_temp.qa6cx_val('select count(*) from public.list_public_requests() where summary is not null')
      || '/' || pg_temp.qa6cx_val('select count(*) from public.list_my_office_offers()')
      || '/' || pg_temp.qa6cx_val(format('select count(*) from public.get_client_block(%L)', v_cx))
      || ' ' || pg_temp.qa6cx_err(format('select * from public.block_client(%L)', v_cx));
  v_out := v_out || pg_temp.qa6cx_chk('N02', 'ADM', 'admin: nenhuma coluna de pessoas, pedidos ou ofertas nas RPCs do painel e dos números; nenhum nome, email, ref, id ou resposta nos valores; RPCs de cliente e mediador com ids reais = 0 linhas; Bloquear recusado',
    'colunas=0 valores=false leituras=0/0/0/0/0/0/0 not_authorized/42501', v_t);

  -- ---------------------------------------------------------------------------
  -- N03. Fuga 6.2: bloqueado pelo resumo (CY) e sem bloqueio (CZ) respondem igual
  -- ---------------------------------------------------------------------------
  rY := pg_temp.qa6cx_pub(v_cy, v_auto, v_pub);
  rZ := pg_temp.qa6cx_pub(v_cz, v_auto, v_pub);
  perform pg_temp.qa6cx_act(v_mb);
  select x.block_id into v_blkY from public.block_public_request_client(rY) x;
  reset role;
  insert into public.consent_grants (client_id, office_id, status, consent_version, created_by) values
    (v_cy, v_b, 'ativa', v_ver, v_mb), (v_cz, v_b, 'ativa', v_ver, v_mb);
  -- A mesma sequência de passos na ficha das duas pessoas
  v_t := '';
  foreach v_n in array array[1, 2] loop
    perform pg_temp.qa6cx_act(v_mb);
    v_t2 := case v_n when 1 then v_cy::text else v_cz::text end;
    select format('%s/%s', x.blocked, coalesce(x.blocked_at::text, '-')) into v_t3 from public.get_client_block(v_t2::uuid) x;
    select v_t3 || ' ' || format('%s/%s/%s', x.blocked, x.unblocked_at is null, x.replayed) into v_t3 from public.unblock_client(v_t2::uuid) x;
    select v_t3 || ' ' || format('%s/%s/%s', x.blocked, x.blocked_at = now(), x.replayed) into v_t3 from public.block_client(v_t2::uuid) x;
    select v_t3 || ' ' || format('%s/%s/%s', x.blocked, x.blocked_at = now(), x.replayed) into v_t3 from public.block_client(v_t2::uuid) x;
    select v_t3 || ' ' || format('%s/%s', x.blocked, x.blocked_at = now()) into v_t3 from public.get_client_block(v_t2::uuid) x;
    select v_t3 || ' ' || format('%s/%s/%s', x.blocked, x.unblocked_at = now(), x.replayed) into v_t3 from public.unblock_client(v_t2::uuid) x;
    select v_t3 || ' ' || format('%s/%s/%s', x.blocked, x.unblocked_at is null, x.replayed) into v_t3 from public.unblock_client(v_t2::uuid) x;
    select v_t3 || ' ' || format('%s/%s', x.blocked, coalesce(x.blocked_at::text, '-')) into v_t3 from public.get_client_block(v_t2::uuid) x;
    v_t := v_t || case v_n when 1 then 'CY[' else ' CZ[' end || v_t3 || ']';
  end loop;
  v_t := v_t || ' iguais=' || (split_part(split_part(v_t, 'CY[', 2), ']', 1) = split_part(split_part(v_t, 'CZ[', 2), ']', 1));
  v_out := v_out || pg_temp.qa6cx_chk('N03', 'MB', 'fuga 6.2: na ficha, a pessoa bloqueada pelo resumo e uma sem bloqueio dão as mesmas respostas, passo a passo (estado, Desbloquear sem bloqueio, Bloquear, repetir, Desbloquear, repetir)',
    'CY[f/- f/t/t t/t/f t/t/t t/t f/t/f f/t/t f/-] CZ[f/- f/t/t t/t/f t/t/t t/t f/t/f f/t/t f/-] iguais=true', v_t);

  -- ---------------------------------------------------------------------------
  -- N04. Duas origens: cada uma só se desfaz no seu sítio
  -- ---------------------------------------------------------------------------
  perform pg_temp.qa6cx_act(v_mb);
  perform 1 from public.block_client(v_cy);
  select format('%s/%s', x.unblocked_at = now(), x.replayed) into v_t from public.unblock_public_request_client(v_blkY) x;
  select v_t || ' ficha=' || format('%s', x.blocked) into v_t from public.get_client_block(v_cy) x;
  v_t := v_t || ' lista=' || pg_temp.qa6cx_val('select count(*) from public.list_public_request_blocks()')
      || ' diretos=' || pg_temp.qa6cx_val(format('select count(*) from public.office_client_blocks where client_id = %L', v_cy));
  reset role;
  v_t := v_t || ' ativo=' || (select format('%s/%s', from_resumo, from_ficha) from public.office_client_blocks
                              where office_id = v_b and client_id = v_cy and unblocked_at is null);
  -- O id do bloqueio da ficha (nunca exposto à app) não serve na lista do resumo
  perform pg_temp.qa6cx_act(v_mb);
  perform 1 from public.block_client(v_cz);
  reset role;
  v_t2 := (select id::text from public.office_client_blocks where office_id = v_b and client_id = v_cz and unblocked_at is null);
  perform pg_temp.qa6cx_act(v_mb);
  v_t := v_t || ' id_ficha=' || pg_temp.qa6cx_err(format('select * from public.unblock_public_request_client(%L)', v_t2));
  v_out := v_out || pg_temp.qa6cx_chk('N04', 'MB', 'desbloquear pela lista do resumo deixa o bloqueio da ficha (e sai da lista); a app não consegue mexer num bloqueio só da ficha pela lista; tabela fechada à app',
    't/f ficha=t lista=0 diretos=ERR:permission denied for table office_client_blocks ativo=f/t id_ficha=block_not_found/P0002', v_t);

  -- ---------------------------------------------------------------------------
  -- N05. Bloqueio pela ficha: pedido já visível continua; escondido = inexistente
  -- ---------------------------------------------------------------------------
  -- CZ (bloqueado pela ficha em B): rZ era visível antes do bloqueio
  v_t := 'oferta_nova=' || pg_temp.qa6cx_err(format(v_tplo, gen_random_uuid(), rZ, 'axa', null, 400, 450, '{rc}', 'fixa_300', 15, null));
  -- Pedido de CZ publicado depois (concessão retirada para não cair na P3)
  perform pg_temp.qa6cx_act(v_cz);   -- a guarda da concessão só deixa a titular
  reset role;
  update public.consent_grants set status = 'retirada' where client_id = v_cz and office_id = v_b;
  rZ2 := pg_temp.qa6cx_pub(v_cz, v_auto2, v_pub);
  perform pg_temp.qa6cx_act(v_mb);
  v_t2 := pg_temp.qa6cx_val(format('select string_agg(coalesce(outcome, ''-'') || ''/'' || (summary is null), '','') from public.get_public_request_summary(%L)', rZ2));
  v_t3 := pg_temp.qa6cx_val(format('select string_agg(coalesce(outcome, ''-'') || ''/'' || (summary is null), '','') from public.get_public_request_summary(%L)', gen_random_uuid()));
  v_t := v_t || ' bloquear_escondido=' || pg_temp.qa6cx_err(format('select * from public.block_public_request_client(%L)', rZ2))
      || ' bloquear_inexistente=' || pg_temp.qa6cx_err(format('select * from public.block_public_request_client(%L)', gen_random_uuid()))
      || ' resumo_igual_inexistente=' || (v_t2 = v_t3)
      || ' lista=' || pg_temp.qa6cx_val(format('select count(*) from public.list_public_requests() where public_request_id = %L', rZ2));
  reset role;
  v_t := v_t || ' D7=' || pg_temp.qa6cx_n(v_cz, 'pedido_publico_oferta_indisponivel');
  v_out := v_out || pg_temp.qa6cx_chk('N05', 'MB, CZ', 'bloqueado pela ficha: o pedido já visível ainda aceita uma oferta nova; o publicado depois responde como um id inexistente (bloquear e resumo) e não está na lista; sem aviso à cliente',
    'oferta_nova=ok bloquear_escondido=request_not_found/P0002 bloquear_inexistente=request_not_found/P0002 resumo_igual_inexistente=true lista=0 D7=0', v_t);

  -- ---------------------------------------------------------------------------
  -- N06. Bloqueio pela ficha: isolamento entre escritórios e papéis
  -- ---------------------------------------------------------------------------
  reset role;
  insert into public.consent_grants (client_id, office_id, status, consent_version, created_by) values
    (v_cx, v_a, 'ativa', v_ver, v_ma);
  perform pg_temp.qa6cx_act(v_ma);
  perform 1 from public.block_client(v_cx);
  perform pg_temp.qa6cx_act(v_mb);   -- B sem concessão com CX
  v_t := 'MB:' || pg_temp.qa6cx_val(format('select count(*) from public.get_client_block(%L)', v_cx))
      || '/' || pg_temp.qa6cx_err(format('select * from public.block_client(%L)', v_cx))
      || '/' || pg_temp.qa6cx_err(format('select * from public.unblock_client(%L)', v_cx));
  reset role;
  insert into public.consent_grants (client_id, office_id, status, consent_version, created_by) values
    (v_cx, v_b, 'ativa', v_ver, v_mb);
  perform pg_temp.qa6cx_act(v_mb);   -- B com concessão: o bloqueio de A não aparece nem se desfaz
  v_t := v_t || ' MB2:' || pg_temp.qa6cx_val(format('select blocked::text from public.get_client_block(%L)', v_cx))
      || '/' || pg_temp.qa6cx_val(format('select blocked || ''/'' || replayed from public.unblock_client(%L)', v_cx));
  perform pg_temp.qa6cx_act(v_ma);
  v_t := v_t || ' MA:' || pg_temp.qa6cx_val(format('select blocked::text from public.get_client_block(%L)', v_cx));
  perform pg_temp.qa6cx_act(v_cx);
  v_t := v_t || ' CX:' || pg_temp.qa6cx_val(format('select count(*) from public.get_client_block(%L)', v_cx))
      || '/' || pg_temp.qa6cx_err(format('select * from public.block_client(%L)', v_cx))
      || ' B_aceita=' || pg_temp.qa6cx_val(format('select selectable::text from public.client_request_offices() where office_id = %L', v_b))
      || ' A_aceita=' || pg_temp.qa6cx_val(format('select selectable || ''/'' || unavailable_reason from public.client_request_offices() where office_id = %L', v_a));
  perform pg_temp.qa6cx_act(null);
  v_t := v_t || ' anon:' || pg_temp.qa6cx_err(format('select * from public.get_client_block(%L)', v_cx));
  v_out := v_out || pg_temp.qa6cx_chk('N06', 'MA, MB, CX, anónimo', 'bloqueio pela ficha só do escritório que o fez: outro escritório sem concessão não lê nem mexe; com concessão vê "não bloqueado" e o seu Desbloquear não toca no de A; cliente e anónimo recusados',
    'MB:0/client_not_found/P0002/client_not_found/P0002 MB2:false/false/true MA:true CX:0/not_authorized/42501 B_aceita=true A_aceita=false/not_accepting anon:permission denied for function get_client_block/42501', v_t);

  -- ---------------------------------------------------------------------------
  -- N07. Tarefa: 3 corridas = 1 corrida (avisos, contadores, marcas)
  -- ---------------------------------------------------------------------------
  rN1 := pg_temp.qa6cx_pub(v_cn, v_auto, v_pub);              -- sem ofertas, 121 h
  rF1 := pg_temp.qa6cx_pub(v_cf, v_auto, v_pub);              -- fechado com 1 oferta, 7 dias antes do fim
  perform pg_temp.qa6cx_offer(v_ma, rF1);
  rE1 := pg_temp.qa6cx_pub(v_ce, v_auto, v_pub);              -- expirado (19 dias)
  perform pg_temp.qa6cx_offer(v_ma, rE1);
  perform pg_temp.qa6cx_shift(rN1, interval '121 hours');
  perform pg_temp.qa6cx_shift(rF1, interval '12 days 1 hour');
  perform pg_temp.qa6cx_shift(rE1, interval '19 days 1 hour');
  -- Lote: rY (de CY) publicado há 90 minutos, janela com 2 horas completas
  perform pg_temp.qa6cx_shift(rY, interval '90 minutes');
  update private.public_request_digest_state set digested_until = date_trunc('hour', now()) - interval '2 hours' where id;
  perform private.public_requests_tick();
  v_t := format('1.ª: CN=%s CF=%s/%s CE=%s/%s', pg_temp.qa6cx_n(v_cn, 'pedido_publico_sem_ofertas'),
                pg_temp.qa6cx_n(v_cf, 'pedido_publico_fechado'), pg_temp.qa6cx_n(v_cf, 'lembrete_escolha'),
                pg_temp.qa6cx_n(v_ce, 'pedido_publico_terminou'), pg_temp.qa6cx_n(v_ce, 'lembrete_escolha'));
  v_t2 := pg_temp.qa6cx_snap()
       || ' marcas=' || (select count(*) from private.public_request_marks where public_request_id in (rN1, rF1, rE1))
       || ' avisos=' || (select count(*) from public.notifications where recipient_id in (v_cn, v_cf, v_ce, v_ma, v_mb, v_ms, v_ms2, v_adm));
  perform private.public_requests_tick();
  perform private.public_requests_tick();
  v_t3 := pg_temp.qa6cx_snap()
       || ' marcas=' || (select count(*) from private.public_request_marks where public_request_id in (rN1, rF1, rE1))
       || ' avisos=' || (select count(*) from public.notifications where recipient_id in (v_cn, v_cf, v_ce, v_ma, v_mb, v_ms, v_ms2, v_adm));
  v_t := v_t || ' iguais=' || (v_t2 = v_t3) || ' marcas=' || split_part(v_t3, ' marcas=', 2);
  v_out := v_out || pg_temp.qa6cx_chk('N07', 'servidor', 'tarefa idempotente: depois da 1.ª corrida (sem ofertas, fecho + 1.º lembrete, expirado com aviso), mais 2 corridas não mudam contadores, durações, marcas nem avisos',
    '1.ª: CN=1 CF=1/1 CE=1/0 iguais=true marcas=' || split_part(v_t3, ' marcas=', 2), v_t);

  -- ---------------------------------------------------------------------------
  -- N08. Lote horário: sem objeto, sem corpo, sem hora do pedido
  -- ---------------------------------------------------------------------------
  reset role;
  select format('%s:%s/%s/%s', count(*), bool_and(object_type is null and object_id is null), bool_and(body is null),
                bool_and(title !~ '[0-9]{1,2}:[0-9]{2}'))
    into v_t from public.notifications where recipient_id in (v_ma, v_mb, v_ms, v_ms2) and kind = 'pedidos_publicos_novos';
  v_out := v_out || pg_temp.qa6cx_chk('N08', 'MA, MB, MS, MS2', 'lote horário: 1 aviso por mediador aderente, sem pedido ligado, sem corpo e sem hora no título',
    '4:t/t/t', v_t);

  -- ---------------------------------------------------------------------------
  -- N09. Retenção: só fechados sem escolha há mais de 30 dias desde o fecho
  -- ---------------------------------------------------------------------------
  -- K1 cancelado há 31 dias; K2 publicado há 33 e cancelado há 29; K3 terminado
  -- sem escolha há 29 dias; K4 terminado sem escolha há 31; K5 com escolha por
  -- confirmar (prazo passado) há 60 dias.
  rK1 := pg_temp.qa6cx_pub(v_k1, v_auto, v_pub);
  perform pg_temp.qa6cx_act(v_k1);
  perform 1 from public.cancel_public_request(rK1);
  perform pg_temp.qa6cx_shift(rK1, interval '31 days');
  rK2 := pg_temp.qa6cx_pub(v_k2, v_auto, v_pub);
  perform pg_temp.qa6cx_shift(rK2, interval '33 days');
  update public.public_requests set cancelled_at = now() - interval '29 days' where id = rK2;
  rK3 := pg_temp.qa6cx_pub(v_k3, v_auto, v_pub);
  perform pg_temp.qa6cx_offer(v_ma, rK3);
  perform pg_temp.qa6cx_shift(rK3, interval '48 days');
  rK4 := pg_temp.qa6cx_pub(v_k4, v_auto, v_pub);
  perform pg_temp.qa6cx_offer(v_ma, rK4);
  perform pg_temp.qa6cx_shift(rK4, interval '50 days');
  rK5 := pg_temp.qa6cx_pub(v_k5, v_auto, v_pub);
  oAs := pg_temp.qa6cx_offer(v_ma, rK5);
  perform pg_temp.qa6cx_act(v_k5);
  perform 1 from public.choose_public_request_offer(gen_random_uuid(), oAs, v_ver, null);
  perform pg_temp.qa6cx_shift(rK5, interval '60 days');
  perform private.public_requests_tick();
  v_t2 := pg_temp.qa6cx_snap();
  v_n := (select count(*) from public.public_request_audit where public_request_id in (rK1, rK2, rK3, rK4, rK5));
  v_n2 := (select count(*) from public.public_request_offer_audit where public_request_id in (rK3, rK4, rK5));
  perform private.public_requests_retention();
  v_t := 'restam=' || coalesce((select string_agg(case id when rK1 then 'K1' when rK2 then 'K2' when rK3 then 'K3' when rK4 then 'K4' else 'K5' end, ',' order by 1)
                               from public.public_requests where id in (rK1, rK2, rK3, rK4, rK5)), '-')
      || ' ofertas=' || (select count(*) from public.public_request_offers where public_request_id in (rK3, rK4, rK5))
      || ' auditoria=' || ((select count(*) from public.public_request_audit where public_request_id in (rK1, rK2, rK3, rK4, rK5)) = v_n)
      || '/' || ((select count(*) from public.public_request_offer_audit where public_request_id in (rK3, rK4, rK5)) = v_n2)
      || ' contadores=' || (v_t2 = pg_temp.qa6cx_snap())
      || ' outros=' || (select count(*) from public.public_requests where id in (rN1, rF1, rE1, rX));
  v_out := v_out || pg_temp.qa6cx_chk('N09', 'servidor', 'retenção conta do fecho (cancelado ou fim da escolha), não da publicação: K1 e K4 apagados; K2 (cancelado há 29 dias), K3 (terminou há 29) e K5 (com escolha) ficam; auditoria e contadores intactos; pedidos recentes intactos',
    'restam=K2,K3,K5 ofertas=2 auditoria=true/true contadores=true outros=4', v_t);

  -- ---------------------------------------------------------------------------
  -- N10. Fusível das publicações
  -- ---------------------------------------------------------------------------
  reset role;
  v_n := (select count(*) from public.public_requests where published_at > now() - interval '1 hour');
  update private.public_request_ops_config set fuse_publish_per_hour = v_n where id;
  v_t3 := (select (min(published_at) + interval '1 hour')::text from public.public_requests
           where published_at > now() - interval '1 hour');
  perform pg_temp.qa6cx_act(v_f1);
  select format('%s/%s', x.outcome, x.retry_at::text = v_t3)
    into v_t from public.publish_public_request(v_key, 'automovel', v_auto, v_pub) x;
  -- Cliente no limite dela (2 abertos por tipo): o limite dela vem primeiro
  perform pg_temp.qa6cx_act(v_cz);
  select v_t || ' CZ:' || x.outcome into v_t from public.publish_public_request(gen_random_uuid(), 'automovel', v_auto - 'garage' || '{"garage":"sim"}', v_pub) x;
  -- Janela deslizante: 1 pedido sai da última hora -> volta sozinho, a mesma chave cria 1
  perform pg_temp.qa6cx_shift(rX, interval '61 minutes');
  perform pg_temp.qa6cx_act(v_f1);
  select v_t || ' ' || format('%s/%s', x.outcome, x.replayed) into v_t from public.publish_public_request(v_key, 'automovel', v_auto, v_pub) x;
  select v_t || ' ' || format('%s/%s', x.outcome, x.replayed) into v_t from public.publish_public_request(v_key, 'automovel', v_auto, v_pub) x;
  reset role;
  v_t := v_t || ' criados=' || (select count(*) from public.public_requests where client_id = v_f1);
  perform pg_temp.qa6cx_act(v_f2);
  v_t := v_t || ' outro:' || pg_temp.qa6cx_val(format('select outcome from public.publish_public_request(%L::uuid, ''automovel'', %L::jsonb, %L)',
                                                     gen_random_uuid(), v_auto, v_pub));
  reset role;
  v_t := v_t || ' eventos=' || (select count(*) from public.public_request_limit_events where kind = 'global_limit'
                                  and created_at = now() and type_code = 'automovel');
  update private.public_request_ops_config set fuse_publish_per_hour = 100000 where id;
  v_out := v_out || pg_temp.qa6cx_chk('N10', 'F1, F2, CZ', 'fusível: recusa com retry_at = 1.ª publicação da janela + 1 h; o limite da cliente vem antes; quando 1 pedido sai da última hora volta sozinho; a chave da recusa cria 1 só pedido e depois repete; o seguinte volta a parar',
    'global_limit/t CZ:type_limit created/f created/t criados=1 outro:global_limit eventos=2', v_t);

  -- ---------------------------------------------------------------------------
  -- N11. Suspensão e reativação com as ofertas por escolher
  -- ---------------------------------------------------------------------------
  -- S tem: oferta por escolher em rS1 (com uma de A), oferta em rSx (terminou
  -- sem escolha) e oferta escolhida em rSc.
  rS1 := pg_temp.qa6cx_pub(v_s1, v_auto, v_pub);
  oS := pg_temp.qa6cx_offer(v_ms, rS1);
  perform pg_temp.qa6cx_offer(v_ma, rS1);
  rSx := pg_temp.qa6cx_pub(v_sx, v_auto, v_pub);
  oSx := pg_temp.qa6cx_offer(v_ms, rSx);
  perform pg_temp.qa6cx_shift(rSx, interval '20 days');
  rSc := pg_temp.qa6cx_pub(v_sc, v_auto, v_pub);
  oSc := pg_temp.qa6cx_offer(v_ms, rSc);
  perform pg_temp.qa6cx_act(v_sc);
  perform 1 from public.choose_public_request_offer(gen_random_uuid(), oSc, v_ver, null);
  perform pg_temp.qa6cx_act(v_adm);
  select format('pend=%s', x.pending_offers) into v_t from public.admin_suspend_office_public_requests(v_s) x;
  reset role;
  v_t := v_t || format(' D7=%s/%s/%s', pg_temp.qa6cx_n(v_s1, 'pedido_publico_oferta_indisponivel'),
                       pg_temp.qa6cx_n(v_sx, 'pedido_publico_oferta_indisponivel'),
                       pg_temp.qa6cx_n(v_sc, 'pedido_publico_oferta_indisponivel'));
  perform pg_temp.qa6cx_act(v_s1);
  select v_t || ' S1:' || string_agg(format('%s:%s:%s', right(x.office_name, 1), x.status, x.can_choose), ',' order by right(x.office_name, 1))
    into v_t from public.list_my_public_request_offers(rS1) x;
  v_t := v_t || ' escolher=' || pg_temp.qa6cx_err(format('select * from public.choose_public_request_offer(%L::uuid, %L::uuid, %L, null)', gen_random_uuid(), oS, v_ver));
  perform pg_temp.qa6cx_act(v_ms);
  v_t := v_t || ' MS:' || pg_temp.qa6cx_val(format('select status from public.list_my_office_offers(100, 0) where offer_id = %L', oS))
      || '/' || pg_temp.qa6cx_val('select offers from public.get_office_public_stats(''30d'')')
      || '/' || pg_temp.qa6cx_val(format('select status from public.list_my_office_offers(100, 0) where offer_id = %L', oSc));
  -- Desligado pelo escritório e depois suspenso: reativar não volta a ligar
  perform pg_temp.qa6cx_act(v_ms2);
  perform 1 from public.disable_office_public_requests();
  perform pg_temp.qa6cx_act(v_adm);
  select v_t || ' S2:' || format('%s', x.suspended) into v_t from public.admin_suspend_office_public_requests(v_s2) x;
  perform pg_temp.qa6cx_act(v_ms2);
  v_t := v_t || '/' || pg_temp.qa6cx_err(format('select * from public.save_office_public_settings(%L, %L, %L::text[], %L::text[], %L)',
                                               'braga', '408100004', '{automovel}', '{braga}', v_terms));
  perform pg_temp.qa6cx_act(v_adm);
  select v_t || '/' || format('%s', x.suspended) into v_t from public.admin_reactivate_office_public_requests(v_s2) x;
  perform pg_temp.qa6cx_act(v_ms2);
  v_t := v_t || '/' || pg_temp.qa6cx_val('select enabled || ''-'' || suspended from public.get_office_public_settings()')
      || '/' || pg_temp.qa6cx_err(format('select * from public.save_office_public_settings(%L, %L, %L::text[], %L::text[], %L)',
                                         'braga', '408100004', '{automovel}', '{braga}', v_terms));
  -- Reativar S: a oferta volta e pode ser escolhida
  perform pg_temp.qa6cx_act(v_adm);
  select v_t || ' reativar=' || format('%s/%s', x.suspended, x.pending_offers) into v_t from public.admin_reactivate_office_public_requests(v_s) x;
  perform pg_temp.qa6cx_act(v_s1);
  select v_t || ' S1:' || string_agg(format('%s:%s:%s', right(x.office_name, 1), x.status, x.can_choose), ',' order by right(x.office_name, 1))
    into v_t from public.list_my_public_request_offers(rS1) x;
  v_t := v_t || ' escolher=' || pg_temp.qa6cx_err(format('select * from public.choose_public_request_offer(%L::uuid, %L::uuid, %L, null)', gen_random_uuid(), oS, v_ver));
  v_out := v_out || pg_temp.qa6cx_chk('N11', 'ADM, S1, SX, SC, MS, MS2', 'suspender: só a oferta por escolher conta e avisa (nem a do pedido terminado nem a escolhida); escolher recusado; S mantém "enviada", a escolhida e os números; desligado+suspenso: reativar deixa-o desligado e volta a poder ligar; reativar S devolve a oferta e escolhe-se',
    'pend=1 D7=1/0/0 S1:A:disponivel:t,S:indisponivel:f escolher=offer_not_available/55000 MS:enviada/3/escolhida S2:t/office_suspended/42501/f/false-false/ok reativar=f/1 S1:A:disponivel:t,S:disponivel:t escolher=ok', v_t);

  -- ---------------------------------------------------------------------------
  -- N12. Dois ciclos de suspensão com a mesma oferta por escolher: D7 repete
  -- ---------------------------------------------------------------------------
  rD1 := pg_temp.qa6cx_pub(v_d1, v_auto, v_pub);
  perform pg_temp.qa6cx_offer(v_ms, rD1);
  perform pg_temp.qa6cx_act(v_adm);
  perform 1 from public.admin_suspend_office_public_requests(v_s);
  perform 1 from public.admin_reactivate_office_public_requests(v_s);
  perform 1 from public.admin_suspend_office_public_requests(v_s);
  reset role;
  v_t := 'D7=' || pg_temp.qa6cx_n(v_d1, 'pedido_publico_oferta_indisponivel')
      || ' MS=' || pg_temp.qa6cx_n(v_ms, 'pedidos_publicos_suspensos') || '/' || pg_temp.qa6cx_n(v_ms, 'pedidos_publicos_reativados');
  perform pg_temp.qa6cx_act(v_adm);
  perform 1 from public.admin_reactivate_office_public_requests(v_s);
  v_out := v_out || pg_temp.qa6cx_risk('N12', 'ADM, D1, MS', 'suspender, reativar e suspender de novo com a mesma oferta por escolher: a cliente recebe 2 vezes "Uma oferta deixou de estar disponível" (a spec diz 1 por pedido, por evento)',
    'D7=2 MS=3/2', v_t);

  -- ---------------------------------------------------------------------------
  -- N13. Apagamento de conta (007a): números e painel iguais antes e depois
  -- ---------------------------------------------------------------------------
  rCE := gen_random_uuid();
  perform pg_temp.qa6cx_act(v_cr);
  select x.public_request_id into rCE from public.publish_public_request(gen_random_uuid(), 'automovel', v_auto, v_pub) x;
  perform pg_temp.qa6cx_act(v_ma);
  perform 1 from public.get_public_request_summary(rCE);
  reset role;
  alter table public.public_request_views disable trigger public_request_views_no_update;
  update public.public_request_views set viewed_at = viewed_at - interval '20 minutes' where public_request_id = rCE;
  alter table public.public_request_views enable trigger public_request_views_no_update;
  oCEa := pg_temp.qa6cx_offer(v_ma, rCE);
  perform pg_temp.qa6cx_offer(v_mb, rCE);
  perform pg_temp.qa6cx_act(v_cr);
  select x.request_id into reqCE from public.choose_public_request_offer(gen_random_uuid(), oCEa, v_ver, null) x;
  perform pg_temp.qa6cx_act(v_ma);
  perform 1 from public.confirm_public_request_premium(reqCE, 500, 'agravamento_seguradora');
  -- Antes
  perform pg_temp.qa6cx_act(v_ma);
  select string_agg(to_jsonb(x)::text, '|' order by x.period) into v_t2
  from (select * from public.get_office_public_stats('7d') union all select * from public.get_office_public_stats('all')) x;
  perform pg_temp.qa6cx_act(v_adm);
  select v_t2 || '#' || (to_jsonb(x) - array['publish_last_hour', 'publish_stopped_since', 'publish_refused_last_hour',
                                             'register_last_hour', 'register_stopped_since', 'register_refused_last_hour',
                                             'offices_suspended', 'offices_enabled', 'offices_adhering'])::text
    into v_t2 from public.admin_public_request_overview('all') x;
  select v_t2 || '#' || coalesce(string_agg(to_jsonb(x)::text, '|' order by x.type_code, x.district), '') into v_t2
  from public.admin_public_request_breakdown('all') x;
  select v_t2 || '#' || coalesce(string_agg((to_jsonb(x) - array['pending_offers', 'total_count'])::text, '|' order by x.office_id), '') into v_t2
  from public.admin_public_request_offices('all', 100, 0) x where x.office_id in (v_a, v_b);
  reset role;
  v_t := pg_temp.qa6cx_err(format('select private.account_erase_rows(%L)', v_cr));
  -- Depois
  perform pg_temp.qa6cx_act(v_ma);
  select string_agg(to_jsonb(x)::text, '|' order by x.period) into v_t3
  from (select * from public.get_office_public_stats('7d') union all select * from public.get_office_public_stats('all')) x;
  perform pg_temp.qa6cx_act(v_adm);
  select v_t3 || '#' || (to_jsonb(x) - array['publish_last_hour', 'publish_stopped_since', 'publish_refused_last_hour',
                                             'register_last_hour', 'register_stopped_since', 'register_refused_last_hour',
                                             'offices_suspended', 'offices_enabled', 'offices_adhering'])::text
    into v_t3 from public.admin_public_request_overview('all') x;
  select v_t3 || '#' || coalesce(string_agg(to_jsonb(x)::text, '|' order by x.type_code, x.district), '') into v_t3
  from public.admin_public_request_breakdown('all') x;
  select v_t3 || '#' || coalesce(string_agg((to_jsonb(x) - array['pending_offers', 'total_count'])::text, '|' order by x.office_id), '') into v_t3
  from public.admin_public_request_offices('all', 100, 0) x where x.office_id in (v_a, v_b);
  reset role;
  v_t := v_t || ' pedido=' || (select count(*) from public.public_requests where id = rCE)
      || ' ofertas=' || (select count(*) from public.public_request_offers where public_request_id = rCE)
      || ' iguais=' || (v_t2 = v_t3)
      || ' durA=' || (select count(*) from public.public_request_offer_durations where office_id = v_a and seconds = 1200);
  if v_t2 <> v_t3 then
    v_t := v_t || ' antes=' || left(v_t2, 600) || ' depois=' || left(v_t3, 600);
  end if;
  v_out := v_out || pg_temp.qa6cx_chk('N13', 'MA, ADM', 'apagar a conta de uma cliente com escolha confirmada acima do máximo e duas ofertas: Os meus números (7 dias e desde o início), mercado, por tipo e distrito e escritórios iguais antes e depois (pedido e ofertas apagados)',
    'ok pedido=0 ofertas=0 iguais=true durA=1', v_t);

  -- ---------------------------------------------------------------------------
  -- N14. Painel: paginação limitada
  -- ---------------------------------------------------------------------------
  perform pg_temp.qa6cx_act(v_adm);
  v_t := pg_temp.qa6cx_val('select count(*) from public.admin_public_request_offices(''all'', 0, 0)')
      || '/' || pg_temp.qa6cx_val('select (count(*) <= 100)::text from public.admin_public_request_offices(''all'', 1000, 0)')
      || '/' || pg_temp.qa6cx_val('select (count(*) = (select count(*) from public.admin_public_request_offices(''all'', 100, 0)))::text from public.admin_public_request_offices(''all'', 100, -5)')
      || '/' || pg_temp.qa6cx_val('select (min(total_count) = max(total_count))::text from public.admin_public_request_offices(''all'', 2, 1)');
  v_out := v_out || pg_temp.qa6cx_chk('N14', 'ADM', 'escritórios aderentes: limite 0 vira 1, 1000 fica em 100, offset negativo vira 0, total igual em todas as linhas',
    '1/true/true/true', v_t);

  -- ---------------------------------------------------------------------------
  -- Relatório. O erro é propositado: obriga ao ROLLBACK de tudo.
  -- ---------------------------------------------------------------------------
  reset role;
  perform set_config('request.jwt.claims', '', true);
  perform set_config('request.jwt.claim.sub', '', true);
  select count(*) filter (where x like 'PASS%'), count(*) filter (where x like 'FAIL%'),
         count(*) filter (where x like 'RISCO%')
    into v_pass, v_fail, v_risk
  from unnest(v_out) as x;

  raise exception using
    errcode = 'P0001',
    message = format(E'QA 006c extra: %s PASS, %s FAIL, %s RISCO (de %s linhas). Erro propositado: ROLLBACK feito, nada ficou gravado.\n%s',
                     v_pass, v_fail, v_risk, cardinality(v_out), array_to_string(v_out, E'\n'));
end
$qa$;
