-- =============================================================================
-- QA 006a Pedido público: matriz de isolamento e regras do servidor
-- Ficheiro : supabase/tests/006a_isolation_matrix.sql
-- Data     : 2026-12-04
-- Spec     : docs/features/006-pedido-publico/02-spec.md (story 9, linhas que se
--            aplicam à 006a; stories 2, 3.1 a 3.3, 4.1 a 4.3, 5.1 a 5.5, 7.1)
-- Requer   : 001 a 005a, 20261204120000_006a_public_requests e (desde 05/12)
--            20261205120000_006a2_qa_fixes (P3 fixado na publicação).
--
-- COMO CORRER (SQL Editor do Supabase, ou API de gestão, como postgres)
--   Colar o ficheiro inteiro e correr. TERMINA SEMPRE EM ERRO, de propósito: o
--   erro é o relatório ("QA 006a: N PASS, N FAIL ...") e faz o ROLLBACK de tudo
--   (utilizadores, escritórios, adesões, pedidos públicos, leituras,
--   notificações, auditoria, registo de limites e as auxiliares pg_temp.qa006_*).
--
-- COMO SIMULA (igual à 002 a 005a)
--   Papéis: set local role authenticated|anon + request.jwt.claims e
--   request.jwt.claim.sub. Auxiliares temporárias: act (muda de utilizador),
--   try (corre SQL e devolve 'ok' ou a mensagem do erro), err (mensagem/
--   SQLSTATE/details), val (1.º valor), chk (linha do relatório).
--   Os pedidos com prazo vencido e as leituras antigas são inseridos como
--   postgres (datas no passado); o resto passa pelas RPCs.
--
-- Dados (novos, @example.invalid, nomes "qa006a-..."):
--   escritórios A e B (aderentes, Automóvel, Braga), D (aderente, Multirriscos,
--   Lisboa), E (não aderente), F (aderente Automóvel Braga, com concessão ativa
--   de C1), S (aderente Automóvel Braga, suspenso), G (aderente Automóvel,
--   só Porto); MA e MA2 (A), MB, MD, ME, MF, MS, MG; C1 (publica Automóvel em
--   Braga), C2, C3 (email por confirmar), C4 (5 publicações em 30 dias), C5
--   (pedido com o prazo vencido), C6 (pedido novo para o limite de leitura);
--   ADM; anónimo.
-- =============================================================================

do $qa$
declare
  v_tag   text := 'qa006a-' || substr(replace(gen_random_uuid()::text, '-', ''), 1, 10);
  v_ver   text;
  v_pub   text;
  v_terms text;
  v_a uuid := gen_random_uuid();  v_b uuid := gen_random_uuid();  v_d uuid := gen_random_uuid();
  v_e uuid := gen_random_uuid();  v_f uuid := gen_random_uuid();  v_s uuid := gen_random_uuid();
  v_g uuid := gen_random_uuid();
  v_ma uuid := gen_random_uuid(); v_ma2 uuid := gen_random_uuid(); v_mb uuid := gen_random_uuid();
  v_md uuid := gen_random_uuid(); v_me uuid := gen_random_uuid();  v_mf uuid := gen_random_uuid();
  v_ms uuid := gen_random_uuid(); v_mg uuid := gen_random_uuid();
  v_c1 uuid := gen_random_uuid(); v_c2 uuid := gen_random_uuid();  v_c3 uuid := gen_random_uuid();
  v_c4 uuid := gen_random_uuid(); v_c5 uuid := gen_random_uuid();  v_c6 uuid := gen_random_uuid();
  v_adm uuid := gen_random_uuid();
  k1 uuid := gen_random_uuid();
  v_auto  jsonb := '{"district":"braga","age":"30_39","licence_years":"10_mais","vehicle":"mitsubishi_eclipse_cross","plate_year":"2019_2020","fuel":"hibrido","use":"particular","garage":"sim","claims":"nenhum","cover":"danos_proprios","renewal_month":"mar"}';
  v_auto2 jsonb := '{"district":"braga","age":"40_49","licence_years":"5_9","vehicle":"renault_clio","plate_year":"2015_2016","fuel":"gasoleo","use":"particular","garage":"nao","claims":"um","cover":"rc"}';
  v_home  jsonb := '{"district":"lisboa","zone":"urbana","property_type":"apartamento","area":"75_100","build_year":"1980_1989","tenure":"arrendatario","contents_capital":"10000_15000","works":"nao_sabe","alarm":"nao","age":"30_39"}';
  v_bhome jsonb := '{"district":"braganca","zone":"rural","property_type":"moradia_isolada","area":"150_175","build_year":"1990_1999","tenure":"proprietario","building_capital":"175000_200000","contents_capital":"25000_30000","works":"mais_30","alarm":"nao","age":"50_59"}';
  r1 uuid; r2 uuid; r3 uuid; r_c2 uuid; r_c5 uuid; r_c6 uuid;
  v_ref1 text; v_ref2 text;
  v_ts   timestamptz;
  v_ts2  timestamptz;
  v_j    jsonb;
  v_j2   jsonb;
  v_out  text[] := '{}';
  v_t    text;
  v_t2   text;
  v_n    int;
  v_n2   int;
  v_fn   text;
  v_pass int; v_fail int;
begin
  -- ---------------------------------------------------------------------------
  -- 0. Auxiliares temporárias (desaparecem no ROLLBACK)
  -- ---------------------------------------------------------------------------
  execute $f$
    create function pg_temp.qa006_act(p_uid uuid) returns void language plpgsql as $b$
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
    create function pg_temp.qa006_try(p_sql text) returns text language plpgsql as $b$
    begin
      execute p_sql;
      return 'ok';
    exception when others then
      return sqlerrm;
    end $b$ $f$;
  execute $f$
    create function pg_temp.qa006_err(p_sql text) returns text language plpgsql as $b$
    declare v_d text;
    begin
      execute p_sql;
      return 'ok';
    exception when others then
      get stacked diagnostics v_d = pg_exception_detail;
      return sqlerrm || '/' || sqlstate || coalesce('/' || nullif(v_d, ''), '');
    end $b$ $f$;
  execute $f$
    create function pg_temp.qa006_val(p_sql text) returns text language plpgsql as $b$
    declare v text;
    begin
      execute p_sql into v;
      return coalesce(v, 'null');
    exception when others then
      return 'ERR:' || sqlerrm;
    end $b$ $f$;
  execute $f$
    create function pg_temp.qa006_chk(p_id text, p_who text, p_desc text, p_exp text, p_got text) returns text
    language sql as $b$
      select format('%s | %s | %s | %s | esperado: %s | obtido: %s',
                    case when p_exp = p_got then 'PASS' else 'FAIL' end, p_id, p_who, p_desc, p_exp, p_got)
    $b$ $f$;

  -- ---------------------------------------------------------------------------
  -- 1. Preparação (como postgres)
  -- ---------------------------------------------------------------------------
  perform set_config('request.jwt.claims', '', true);
  perform set_config('request.jwt.claim.sub', '', true);
  if to_regprocedure('public.publish_public_request(uuid, text, jsonb, text)') is null then
    raise exception 'Preparação: migração 006a por aplicar';
  end if;
  v_ver   := public.current_consent_version();
  v_pub   := private.pr_text_version('publicacao');
  v_terms := private.pr_text_version('termos_escritorio');

  insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at,
                          raw_app_meta_data, raw_user_meta_data, created_at, updated_at, is_sso_user, is_anonymous,
                          last_sign_in_at)
  select u.id, '00000000-0000-0000-0000-000000000000'::uuid, 'authenticated', 'authenticated',
         v_tag || '-' || u.k || '@example.invalid', '', case when u.k = 'c3' then null else now() end,
         '{"provider":"email","providers":["email"]}'::jsonb, '{}'::jsonb, now(), now(), false, false, now()
  from (values (v_ma, 'ma'), (v_ma2, 'ma2'), (v_mb, 'mb'), (v_md, 'md'), (v_me, 'me'), (v_mf, 'mf'),
               (v_ms, 'ms'), (v_mg, 'mg'), (v_c1, 'c1'), (v_c2, 'c2'), (v_c3, 'c3'), (v_c4, 'c4'),
               (v_c5, 'c5'), (v_c6, 'c6'), (v_adm, 'adm')) as u(id, k);
  insert into public.profiles (id, role, full_name, email)
  select u.id, u.r::public.app_role, v_tag || ' ' || upper(u.k), v_tag || '-' || u.k || '@example.invalid'
  from (values (v_ma, 'ma', 'mediador'), (v_ma2, 'ma2', 'mediador'), (v_mb, 'mb', 'mediador'),
               (v_md, 'md', 'mediador'), (v_me, 'me', 'mediador'), (v_mf, 'mf', 'mediador'),
               (v_ms, 'ms', 'mediador'), (v_mg, 'mg', 'mediador'),
               (v_c1, 'c1', 'cliente'), (v_c2, 'c2', 'cliente'), (v_c3, 'c3', 'cliente'),
               (v_c4, 'c4', 'cliente'), (v_c5, 'c5', 'cliente'), (v_c6, 'c6', 'cliente'),
               (v_adm, 'adm', 'admin')) as u(id, k, r);
  insert into public.offices (id, name) values
    (v_a, v_tag || ' A'), (v_b, v_tag || ' B'), (v_d, v_tag || ' D'), (v_e, v_tag || ' E'),
    (v_f, v_tag || ' F'), (v_s, v_tag || ' S'), (v_g, v_tag || ' G');
  insert into public.office_members (user_id, office_id) values
    (v_ma, v_a), (v_ma2, v_a), (v_mb, v_b), (v_md, v_d), (v_me, v_e), (v_mf, v_f), (v_ms, v_s), (v_mg, v_g);
  -- F tem concessão ativa de C1 (P3)
  insert into public.consent_grants (client_id, office_id, status, consent_version, created_by)
  values (v_c1, v_f, 'ativa', v_ver, v_mf);

  -- ---------------------------------------------------------------------------
  -- 2. Adesão (4.1 a 4.3)
  -- ---------------------------------------------------------------------------
  perform pg_temp.qa006_act(v_mb);
  select format('%s/%s/%s', s.enabled, s.office_district is null, s.terms_current_version = v_terms)
    into v_t from public.get_office_public_settings() s;
  v_out := v_out || pg_temp.qa006_chk('S01', 'MB', 'sem adesão: desligado por defeito, 1 linha', 'f/t/t', v_t);

  perform pg_temp.qa006_act(v_ma);
  select format('%s/%s/%s/%s/%s/%s/%s', s.enabled, s.suspended, s.office_district_label, s.asf_number,
                array_to_string(s.type_codes, ','), array_to_string(s.districts, ','), s.terms_outdated)
    into v_t from public.save_office_public_settings('braga', '407 285 113', array['automovel'], array['braga'], v_terms) s;
  v_out := v_out || pg_temp.qa006_chk('S02', 'MA', 'ligar: distrito, n.º ASF normalizado, tipos, distritos, termos',
    't/f/Braga/407285113/automovel/braga/f', v_t);
  perform 1 from public.save_office_public_settings('braga', '407285113', array['automovel'], array['braga'], null);
  reset role;
  select count(*) into v_n from public.public_request_audit where office_id = v_a;
  v_out := v_out || pg_temp.qa006_chk('S03', 'MA', 'guardar os mesmos valores sem termos: idempotente (1 auditoria)', '1', v_n::text);

  perform pg_temp.qa006_act(v_ma2);
  select format('%s/%s', s.enabled, s.asf_number) into v_t from public.get_office_public_settings() s;
  v_out := v_out || pg_temp.qa006_chk('S04', 'MA2', 'outro mediador do mesmo escritório vê a adesão', 't/407285113', v_t);

  perform pg_temp.qa006_act(v_mb);
  v_t := pg_temp.qa006_err($s$select * from public.save_office_public_settings('braga', '40728511', array['automovel'], array['braga'], '$s$ || v_terms || $s$')$s$)
      || ' ' || pg_temp.qa006_err($s$select * from public.save_office_public_settings('braga', '407285113', array['vida'], array['braga'], '$s$ || v_terms || $s$')$s$)
      || ' ' || pg_temp.qa006_err($s$select * from public.save_office_public_settings('braga', '407285113', array['automovel'], array['braga', 'atlantida'], '$s$ || v_terms || $s$')$s$)
      || ' ' || pg_temp.qa006_err($s$select * from public.save_office_public_settings('xx', '407285113', array['automovel'], array['braga'], '$s$ || v_terms || $s$')$s$)
      || ' ' || pg_temp.qa006_err($s$select * from public.save_office_public_settings('braga', '407285113', array['automovel'], array['braga'], null)$s$)
      || ' ' || pg_temp.qa006_err($s$select * from public.save_office_public_settings('braga', '407285113', array['automovel'], array['braga'], 'v-velha')$s$);
  v_out := v_out || pg_temp.qa006_chk('S05', 'MB', 'ASF inválido, tipo não público, distrito inválido, distrito do escritório, sem termos, termos velhos',
    'invalid_asf_number/22023 invalid_input/22023/types invalid_input/22023/districts invalid_input/22023/office_district terms_outdated/23514 terms_outdated/23514', v_t);

  perform pg_temp.qa006_act(v_c1);
  v_t := pg_temp.qa006_err($s$select * from public.save_office_public_settings('braga', '407285113', array['automovel'], array['braga'], '$s$ || v_terms || $s$')$s$)
      || ' ' || pg_temp.qa006_val('select count(*) from public.get_office_public_settings()')
      || ' ' || pg_temp.qa006_err('select * from public.disable_office_public_requests()');
  perform pg_temp.qa006_act(v_adm);
  v_t := v_t || ' ' || pg_temp.qa006_err($s$select * from public.save_office_public_settings('braga', '407285113', array['automovel'], array['braga'], '$s$ || v_terms || $s$')$s$)
      || ' ' || pg_temp.qa006_val('select count(*) from public.get_office_public_settings()');
  v_out := v_out || pg_temp.qa006_chk('S06', 'C1, ADM', 'cliente e admin não gerem nem leem adesões',
    'not_authorized/42501 0 not_authorized/42501 not_authorized/42501 0', v_t);

  -- Restantes adesões pelos próprios mediadores
  perform pg_temp.qa006_act(v_mb);
  perform 1 from public.save_office_public_settings('braga', '407000001', array['automovel'], array['braga'], v_terms);
  perform pg_temp.qa006_act(v_md);
  perform 1 from public.save_office_public_settings('lisboa', '407000002', array['multirriscos_habitacao'], array['lisboa'], v_terms);
  perform pg_temp.qa006_act(v_mf);
  perform 1 from public.save_office_public_settings('braga', '407000003', array['automovel'], array['braga'], v_terms);
  perform pg_temp.qa006_act(v_ms);
  perform 1 from public.save_office_public_settings('braga', '407000004', array['automovel'], array['braga'], v_terms);
  perform pg_temp.qa006_act(v_mg);
  perform 1 from public.save_office_public_settings('porto', '407000005', array['automovel'], array['porto'], v_terms);
  reset role;
  update public.public_request_office_settings set suspended_at = now() where office_id = v_s;  -- 006c (admin)
  perform pg_temp.qa006_act(v_ms);
  v_t := pg_temp.qa006_err($s$select * from public.save_office_public_settings('braga', '407000004', array['automovel'], array['braga'], '$s$ || v_terms || $s$')$s$)
      || ' ' || pg_temp.qa006_val('select suspended::text from public.get_office_public_settings()');
  v_out := v_out || pg_temp.qa006_chk('S07', 'MS', 'escritório suspenso não pode religar nem alterar (4.4)', 'office_suspended/42501 true', v_t);

  -- ---------------------------------------------------------------------------
  -- 3. Catálogo
  -- ---------------------------------------------------------------------------
  perform pg_temp.qa006_act(v_c1);
  select string_agg(format('%s:%s', c.type_code, jsonb_array_length(c.fields)), ',' order by c.sort_order)
    into v_t from public.get_public_request_catalog() c;
  select v_t || ' moradia_escolhivel=' || exists (
           select 1 from public.get_public_request_catalog() c, jsonb_array_elements(c.fields) f,
                         jsonb_array_elements(f -> 'options') o
           where o ->> 'value' = 'moradia')
         || ' marca=' || (select o ->> 'group' from public.get_public_request_catalog() c,
                            jsonb_array_elements(c.fields) f, jsonb_array_elements(f -> 'options') o
                          where c.type_code = 'automovel' and f ->> 'key' = 'vehicle' and o ->> 'value' = 'renault_clio')
         || ' M7_so_se=' || (select (f -> 'only_if')::text from public.get_public_request_catalog() c,
                               jsonb_array_elements(c.fields) f where f ->> 'key' = 'building_capital')
         || ' distritos=' || (select count(*) from public.public_request_districts())
    into v_t;
  v_out := v_out || pg_temp.qa006_chk('K01', 'C1', 'catálogo: só Multirriscos e Automóvel, 11 campos cada, listas fechadas',
    'multirriscos_habitacao:11,automovel:11 moradia_escolhivel=false marca=Renault M7_so_se={"field": "tenure", "value": "proprietario"} distritos=20', v_t);

  -- ---------------------------------------------------------------------------
  -- 4. Pré-visualização (2.3, 2.4): gerada e generalizada no servidor, sem gravar
  -- ---------------------------------------------------------------------------
  select string_agg(format('%s=%s%s', p.ref, p.value_label, case when p.simplified then '*(' || p.original_label || ')' else '' end),
                    '; ' order by p.field_position)
    into v_t from public.preview_public_request('automovel', v_auto) p;
  v_out := v_out || pg_temp.qa006_chk('P01', 'C1', 'Automóvel: modelo fora da lista passa a segmento, marcado para o cliente',
    'A1=Braga; A2=30 a 39 anos; A3=10 ou mais anos; A4=SUV*(Mitsubishi Eclipse Cross); A5=2019 a 2020; A6=Híbrido; A7=Particular; A8=Sim; A9=Nenhum; A10=Com danos próprios (com franquia); A11=Março', v_t);

  select string_agg(format('%s=%s', p.ref, p.value_label), '; ' order by p.field_position) filter (where p.simplified)
    into v_t from public.preview_public_request('multirriscos_habitacao', v_bhome) p;
  select v_t || ' | ' || string_agg(format('%s=%s', p.ref, p.value_label), '; ' order by p.field_position) filter (where p.simplified)
    into v_t from public.preview_public_request('automovel', jsonb_set(v_auto2, '{district}', '"braganca"')) p;
  select v_t || ' | ' || coalesce(string_agg(p.ref, ',') filter (where p.simplified), 'nada') || ' A11=' ||
         max(p.value_label) filter (where p.ref = 'A11')
    into v_t from public.preview_public_request('automovel', v_auto2) p;
  v_out := v_out || pg_temp.qa006_chk('P02', 'C1', 'baixa densidade (Bragança): moradia isolada -> moradia, modelo comum -> segmento; Braga não mexe; A11 em falta = Não indicado',
    'M3=Moradia | A4=Citadino | nada A11=Não indicado', v_t);

  v_t := pg_temp.qa006_err($s$select * from public.preview_public_request('automovel', '$s$ || (v_auto - 'plate_year' - 'fuel')::text || $s$')$s$)
      || ' ' || pg_temp.qa006_err($s$select * from public.preview_public_request('automovel', '$s$ || jsonb_set(v_auto, '{fuel}', '"diesel"')::text || $s$')$s$)
      || ' ' || pg_temp.qa006_err($s$select * from public.preview_public_request('automovel', '$s$ || jsonb_set(v_auto, '{vehicle}', '"O meu Clio azul, matrícula 12-AB-34"')::text || $s$')$s$)
      || ' ' || pg_temp.qa006_err($s$select * from public.preview_public_request('automovel', '$s$ || (v_auto || '{"name":"Joana"}')::text || $s$')$s$)
      || ' ' || pg_temp.qa006_err($s$select * from public.preview_public_request('automovel', '$s$ || jsonb_set(v_auto, '{age}', '35')::text || $s$')$s$)
      || ' ' || pg_temp.qa006_err($s$select * from public.preview_public_request('saude', '{}')$s$)
      || ' ' || pg_temp.qa006_err($s$select * from public.preview_public_request('multirriscos_habitacao', '$s$ || (v_home || '{"building_capital":"ate_25000"}')::text || $s$')$s$)
      || ' ' || pg_temp.qa006_err($s$select * from public.preview_public_request('multirriscos_habitacao', '$s$ || jsonb_set(v_home, '{property_type}', '"moradia"')::text || $s$')$s$)
      || ' ' || pg_temp.qa006_err($s$select * from public.preview_public_request('automovel', '[1,2]')$s$)
      || ' ' || pg_temp.qa006_val($s$select count(*) from public.preview_public_request('multirriscos_habitacao', '$s$ || v_home::text || $s$')$s$);
  v_out := v_out || pg_temp.qa006_chk('P03', 'C1', 'só escolhas de lista: em falta, valor fora da lista, texto livre, campo a mais, número, tipo não público, M7 com arrendatário, valor não escolhível, não objeto',
    'missing_answers/22023/plate_year,fuel invalid_answer/22023/fuel invalid_answer/22023/vehicle invalid_answer/22023/name invalid_answer/22023/age invalid_type/22023/saude invalid_answer/22023/building_capital invalid_answer/22023/property_type invalid_answer/22023/answers 10', v_t);

  reset role;
  select count(*) into v_n from public.public_requests r where r.client_id in (v_c1, v_c2, v_c3, v_c4, v_c5, v_c6);
  perform pg_temp.qa006_act(v_ma);
  v_t := pg_temp.qa006_err($s$select * from public.preview_public_request('automovel', '$s$ || v_auto::text || $s$')$s$);
  perform pg_temp.qa006_act(v_adm);
  v_t := v_n || ' ' || v_t || ' ' || pg_temp.qa006_err($s$select * from public.preview_public_request('automovel', '$s$ || v_auto::text || $s$')$s$);
  v_out := v_out || pg_temp.qa006_chk('P04', 'C1, MA, ADM', 'pré-visualizar não grava nada; mediador e admin recusados',
    '0 not_authorized/42501 not_authorized/42501', v_t);

  -- ---------------------------------------------------------------------------
  -- 5. Publicar (2.5): consentimento, idempotência, notificação
  -- ---------------------------------------------------------------------------
  perform pg_temp.qa006_act(v_c1);
  select x.public_request_id, x.ref,
         format('%s/%s/%s/%s/%s', x.outcome, x.status, x.replayed, x.ref ~ '^[2-9A-HJ-NP-Z]{3}-[2-9A-HJ-NP-Z]{3}$',
                x.open_until - x.published_at)
    into r1, v_ref1, v_t
  from public.publish_public_request(k1, 'automovel', v_auto, v_pub) x;
  v_out := v_out || pg_temp.qa006_chk('U01', 'C1', 'publicar: À espera de ofertas, 5 dias, referência aleatória', 'created/a_espera/f/t/5 days', v_t);

  reset role;
  select jsonb_agg(jsonb_build_object('key', p.field_key, 'ref', p.ref, 'label', p.label, 'value', p.value,
                                      'value_label', p.value_label) order by p.field_position)
    into v_j from private.pr_build('automovel', v_auto) p;
  select format('%s/%s/%s/%s/%s', r.summary = v_j, r.simplified::text, r.consent_version = v_pub,
                r.answers = v_auto, r.district)
    into v_t from public.public_requests r where r.id = r1;
  v_out := v_out || pg_temp.qa006_chk('U02', 'servidor', 'resumo gravado = pré-visualização; marcas e respostas só no pedido; versão do consentimento registada',
    't/[{"key": "vehicle", "original_label": "Mitsubishi Eclipse Cross", "original_value": "mitsubishi_eclipse_cross"}]/t/t/braga', v_t);

  select count(*) into v_n from public.notifications n where n.object_id = r1;
  perform pg_temp.qa006_act(v_c1);
  select format('%s/%s/%s', x.public_request_id = r1, x.outcome, x.replayed) into v_t
    from public.publish_public_request(k1, 'automovel', v_auto, v_pub) x;
  v_t := v_t || ' ' || pg_temp.qa006_err($s$select * from public.publish_public_request('$s$ || k1 || $s$', 'automovel', '$s$ || jsonb_set(v_auto, '{fuel}', '"gasolina"')::text || $s$', '$s$ || v_pub || $s$')$s$);
  reset role;
  v_t := v_t || format(' pedidos=%s notif=%s', (select count(*) from public.public_requests r where r.client_id = v_c1),
                       (select count(*) from public.notifications n where n.object_id = r1) - v_n);
  v_out := v_out || pg_temp.qa006_chk('U03', 'C1', 'duplo toque (mesma chave): mesmo pedido, sem duplicar nem notificar; conteúdo diferente recusado',
    't/created/t idempotency_key_reused/22023 pedidos=1 notif=0', v_t);

  perform pg_temp.qa006_act(v_c1);
  v_t := pg_temp.qa006_err($s$select * from public.publish_public_request(gen_random_uuid(), 'automovel', '$s$ || v_auto2::text || $s$', 'v-velha')$s$)
      || ' ' || pg_temp.qa006_err($s$select * from public.publish_public_request(gen_random_uuid(), 'automovel', '$s$ || v_auto2::text || $s$', null)$s$)
      || ' ' || pg_temp.qa006_err($s$select * from public.publish_public_request(null, 'automovel', '$s$ || v_auto2::text || $s$', '$s$ || v_pub || $s$')$s$)
      || ' ' || pg_temp.qa006_err($s$select * from public.publish_public_request(gen_random_uuid(), 'automovel', '$s$ || (v_auto2 - 'cover')::text || $s$', '$s$ || v_pub || $s$')$s$);
  perform pg_temp.qa006_act(v_c3);
  v_t := v_t || ' ' || pg_temp.qa006_err($s$select * from public.publish_public_request(gen_random_uuid(), 'automovel', '$s$ || v_auto::text || $s$', '$s$ || v_pub || $s$')$s$);
  perform pg_temp.qa006_act(v_ma);
  v_t := v_t || ' ' || pg_temp.qa006_err($s$select * from public.publish_public_request(gen_random_uuid(), 'automovel', '$s$ || v_auto::text || $s$', '$s$ || v_pub || $s$')$s$);
  perform pg_temp.qa006_act(v_adm);
  v_t := v_t || ' ' || pg_temp.qa006_err($s$select * from public.publish_public_request(gen_random_uuid(), 'automovel', '$s$ || v_auto::text || $s$', '$s$ || v_pub || $s$')$s$);
  reset role;
  v_t := v_t || ' pedidos=' || (select count(*) from public.public_requests r where r.client_id in (v_c1, v_c3));
  v_out := v_out || pg_temp.qa006_chk('U04', 'C1, C3, MA, ADM', 'texto velho/sem versão, sem chave, resposta em falta, email por confirmar, mediador, admin: recusado, nada criado',
    'consent_outdated/23514 consent_outdated/23514 invalid_input/22023/idempotency_key missing_answers/22023/cover email_not_confirmed/42501 not_authorized/42501 not_authorized/42501 pedidos=1', v_t);

  -- Notificação (5.4): 1 por mediador dos escritórios elegíveis, sem dados pessoais
  select string_agg(format('%s:%s', u.k, (select count(*) from public.notifications n
                                          where n.recipient_id = u.id and n.object_id = r1)), ',' order by u.k)
    into v_t
  from (values ('ma', v_ma), ('ma2', v_ma2), ('mb', v_mb), ('md', v_md), ('me', v_me), ('mf', v_mf),
               ('ms', v_ms), ('mg', v_mg), ('c1', v_c1), ('adm', v_adm)) u(k, id);
  select v_t || ' ' || coalesce(string_agg(distinct format('%s|%s|%s|%s', n.kind, n.title, coalesce(n.body, 'null'), n.object_type), ','), 'sem notificações')
    into v_t from public.notifications n where n.object_id = r1;
  if to_regclass('private.public_request_ops_config') is not null then
    -- 006c1 (D1 B): nada na hora da publicação; os escritórios elegíveis
    -- recebem o lote horário (provado em supabase/tests/006c1_isolation_matrix.sql, T10 a T12)
    v_out := v_out || pg_temp.qa006_chk('U05', 'servidor', '006c1 (D1 B): sem notificação por pedido na publicação (lote horário)',
      'adm:0,c1:0,ma:0,ma2:0,mb:0,md:0,me:0,mf:0,mg:0,ms:0 sem notificações', v_t);
  else
    v_out := v_out || pg_temp.qa006_chk('U05', 'servidor', 'sino: A e B (todos os mediadores), não D, E, F (P3), S (suspenso), G (outro distrito); só tipo e distrito',
      'adm:0,c1:0,ma:1,ma2:1,mb:1,md:0,me:0,mf:0,mg:0,ms:0 pedido_publico|Novo pedido público: Automóvel, Braga|null|public_request', v_t);
  end if;
  select format('%s/%s', count(*), string_agg(a.action || ':' || (a.client_id = v_c1) || ':' || (a.office_id is null), ','))
    into v_t from public.public_request_audit a where a.public_request_id = r1;
  v_out := v_out || pg_temp.qa006_chk('U06', 'servidor', 'auditoria da publicação (sem conteúdo do resumo)', '1/published:true:true', v_t);

  -- ---------------------------------------------------------------------------
  -- 6. Mediador lê o resumo (5.1 a 5.3) e nada mais
  -- ---------------------------------------------------------------------------
  perform pg_temp.qa006_act(v_ma);
  select format('%s/%s/%s/%s/%s/%s/%s/%s', x.outcome, x.ref = v_ref1, x.type_name, x.district_label,
                x.published_days_ago, x.offers_count || ' de ' || x.offers_max,
                x.offers_until = ((now() + interval '5 days') at time zone 'Europe/Lisbon')::date, x.total_count)
    into v_t from public.list_public_requests() x;
  v_out := v_out || pg_temp.qa006_chk('R01', 'MA', 'lista: referência, tipo, distrito, há 0 dias, Ofertas 0 de 3, prazo (só data)',
    'ok/t/Automóvel/Braga/0/0 de 3/t/1', v_t);

  select x.summary into v_j from public.get_public_request_summary(r1) x;
  reset role;
  select r.summary into v_j2 from public.public_requests r where r.id = r1;
  select format('%s/%s/%s/%s', v_j = v_j2, jsonb_array_length(v_j),
                (select string_agg(distinct k, ',' order by k) from jsonb_array_elements(v_j) e, jsonb_object_keys(e) k),
                v_j::text ~* ('mitsubishi|eclipse|' || v_tag))
    into v_t;
  v_out := v_out || pg_temp.qa006_chk('R02', 'MA', 'resumo = o publicado, só 5 chaves por campo, sem o original nem o nome',
    't/11/key,label,ref,value,value_label/f', v_t);

  perform pg_temp.qa006_act(v_mb);
  select format('%s/%s', x.ref = v_ref1, x.summary = v_j2) into v_t from public.get_public_request_summary(r1) x;
  v_out := v_out || pg_temp.qa006_chk('R03', 'MB', 'outro escritório elegível vê o mesmo resumo e a mesma referência', 't/t', v_t);

  reset role;
  select format('lista=%s resumo=%s',
                (select string_agg(n || ':' || format_type(t, null), ',' order by o) from pg_proc p,
                   unnest(p.proargnames, p.proallargtypes::oid[], p.proargmodes::text[]) with ordinality as a(n, t, m, o)
                 where p.oid = 'public.list_public_requests(text, text, integer, integer)'::regprocedure and m = 't'
                   and (n ~* 'client|email|name_|answer|simplif|original' or format_type(t, null) like 'timestamp%')),
                (select string_agg(n || ':' || format_type(t, null), ',' order by o) from pg_proc p,
                   unnest(p.proargnames, p.proallargtypes::oid[], p.proargmodes::text[]) with ordinality as a(n, t, m, o)
                 where p.oid = 'public.get_public_request_summary(uuid)'::regprocedure and m = 't'
                   and (n ~* 'client|email|name_|answer|simplif|original' or format_type(t, null) like 'timestamp%')))
    into v_t;
  v_out := v_out || pg_temp.qa006_chk('R04', 'servidor', 'as funções do mediador não têm colunas de cliente nem datas exatas (só retry_at)',
    'lista=retry_at:timestamp with time zone resumo=retry_at:timestamp with time zone', v_t);

  v_t := '';
  foreach v_fn in array array['md', 'me', 'mf', 'ms', 'mg'] loop
    perform pg_temp.qa006_act(case v_fn when 'md' then v_md when 'me' then v_me when 'mf' then v_mf
                                        when 'ms' then v_ms else v_mg end);
    v_t := v_t || format('%s:%s/%s/%s ', v_fn,
             pg_temp.qa006_val('select count(*) from public.list_public_requests()'),
             pg_temp.qa006_val(format('select count(*) from public.get_public_request_summary(%L)', r1)),
             pg_temp.qa006_val('select public.office_public_request_count()'));
  end loop;
  v_out := v_out || pg_temp.qa006_chk('R05', 'MD, ME, MF, MS, MG', 'outro tipo, não aderente, com concessão do cliente (P3), suspenso, outro distrito: 0 linhas',
    'md:0/0/0 me:0/0/0 mf:0/0/0 ms:0/0/0 mg:0/0/0 ', v_t);

  perform pg_temp.qa006_act(v_ma);
  v_t := pg_temp.qa006_try('select count(*) from public.public_requests')
      || ' | ' || pg_temp.qa006_try('select count(*) from public.public_request_office_settings')
      || ' | ' || pg_temp.qa006_try('select count(*) from public.public_request_views')
      || ' | ' || pg_temp.qa006_try('select count(*) from public.public_request_audit')
      || ' | ' || pg_temp.qa006_try('select count(*) from public.public_request_limit_events')
      || ' | ' || pg_temp.qa006_val(format('select count(*) from public.profiles where id = %L', v_c1))
      || pg_temp.qa006_val(format('select count(*) from public.consent_grants where client_id = %L', v_c1))
      || pg_temp.qa006_val(format('select count(*) from public.requests where client_id = %L', v_c1))
      || pg_temp.qa006_val(format('select count(*) from public.consent_audit where client_id = %L', v_c1))
      || pg_temp.qa006_val(format('select count(*) from public.client_request_batches where client_id = %L', v_c1))
      || ' | ' || pg_temp.qa006_val(format('select count(*) from public.get_my_public_request(%L)', r1))
      || pg_temp.qa006_val('select count(*) from public.list_my_public_requests()')
      || ' | ' || pg_temp.qa006_err(format('select * from public.cancel_public_request(%L)', r1));
  v_out := v_out || pg_temp.qa006_chk('R06', 'MA', 'tabelas recusadas; perfil, concessões, pedidos, auditoria e envios de C1: 0; funções do cliente: 0/recusado',
    'permission denied for table public_requests | permission denied for table public_request_office_settings | permission denied for table public_request_views | permission denied for table public_request_audit | permission denied for table public_request_limit_events | 00000 | 00 | not_authorized/42501', v_t);

  v_t := pg_temp.qa006_val('select public.office_public_request_count()')
      || ' ' || pg_temp.qa006_val($s$select count(*) from public.list_public_requests('multirriscos_habitacao')$s$)
      || ' ' || pg_temp.qa006_val($s$select count(*) from public.list_public_requests(null, 'porto')$s$)
      || ' ' || pg_temp.qa006_val($s$select count(*) from public.list_public_requests('automovel', 'braga')$s$)
      || ' ' || pg_temp.qa006_val('select count(*) from public.get_public_request_summary(gen_random_uuid())');
  v_out := v_out || pg_temp.qa006_chk('R07', 'MA', 'contagem da entrada, filtros por tipo e distrito, id inexistente', '1 0 0 1 0', v_t);

  -- Dois pedidos públicos do mesmo cliente não se ligam (5.2, matriz)
  perform pg_temp.qa006_act(v_c1);
  select x.public_request_id, x.ref into r2, v_ref2
    from public.publish_public_request(gen_random_uuid(), 'automovel', v_auto2, v_pub) x;
  perform pg_temp.qa006_act(v_ma);
  select format('%s linhas, refs diferentes=%s, ids diferentes=%s', count(*),
                count(distinct x.ref) = 2, count(distinct x.public_request_id) = 2)
    into v_t from public.list_public_requests() x;
  -- colunas (fora do conteúdo do resumo) com o mesmo valor nas 2 linhas
  select coalesce(string_agg(z.k, ',' order by z.k), 'nenhuma') into v_t2 from (
    select j.k from public.list_public_requests() y, jsonb_each_text(to_jsonb(y)) j(k, v)
    where j.k not in ('summary', 'total_count', 'outcome', 'offers_count', 'offers_max', 'type_code', 'type_name',
                      'district', 'district_label', 'published_days_ago', 'offers_until', 'retry_at')
    group by j.k having count(distinct j.v) < 2) z;
  v_out := v_out || pg_temp.qa006_chk('R08', 'MA', '2 pedidos de C1: sem identificador comum (só o conteúdo do resumo)',
    '2 linhas, refs diferentes=t, ids diferentes=t colunas comuns=nenhuma', v_t || ' colunas comuns=' || v_t2);

  -- ---------------------------------------------------------------------------
  -- 7. Outros clientes, admin e anónimo
  -- ---------------------------------------------------------------------------
  perform pg_temp.qa006_act(v_c2);
  v_t := pg_temp.qa006_val(format('select count(*) from public.get_my_public_request(%L)', r1))
      || ' ' || pg_temp.qa006_val('select count(*) from public.list_my_public_requests()')
      || ' ' || pg_temp.qa006_err(format('select * from public.cancel_public_request(%L)', r1))
      || ' ' || pg_temp.qa006_try('select count(*) from public.public_requests')
      || ' ' || pg_temp.qa006_val('select count(*) from public.list_public_requests()')
      || ' ' || pg_temp.qa006_val(format('select count(*) from public.get_public_request_summary(%L)', r1));
  v_out := v_out || pg_temp.qa006_chk('X01', 'C2', 'outro cliente: pedido, resumo e lista de C1 invisíveis; cancelar recusado sem distinguir',
    '0 0 not_found/P0002 permission denied for table public_requests 0 0', v_t);

  perform pg_temp.qa006_act(v_adm);
  v_t := pg_temp.qa006_val('select count(*) from public.list_public_requests()')
      || ' ' || pg_temp.qa006_val(format('select count(*) from public.get_public_request_summary(%L)', r1))
      || ' ' || pg_temp.qa006_val('select public.office_public_request_count()')
      || ' ' || pg_temp.qa006_val(format('select count(*) from public.get_my_public_request(%L)', r1))
      || ' ' || pg_temp.qa006_val('select count(*) from public.list_my_public_requests()')
      || ' ' || pg_temp.qa006_val('select count(*) from public.public_request_quota()')
      || ' ' || pg_temp.qa006_try('select count(*) from public.public_requests')
      || ' ' || pg_temp.qa006_try('select count(*) from public.public_request_office_settings');
  v_out := v_out || pg_temp.qa006_chk('X02', 'ADM', 'admin: respostas, resumos, pedidos e adesões: 0 linhas / recusado',
    '0 0 0 0 0 0 permission denied for table public_requests permission denied for table public_request_office_settings', v_t);

  perform pg_temp.qa006_act(null);
  select count(*) filter (where pg_temp.qa006_try(format('select %s', x)) like 'permission denied%'), count(*)
    into v_n, v_n2
  from unnest(array[
    'public.get_public_request_catalog()', 'public.public_request_districts()', 'public.get_public_request_texts()',
    $s$public.preview_public_request('automovel', '{}')$s$,
    $s$public.publish_public_request(gen_random_uuid(), 'automovel', '{}', 'x')$s$,
    'public.cancel_public_request(gen_random_uuid())', 'public.list_my_public_requests()',
    'public.get_my_public_request(gen_random_uuid())', 'public.public_request_quota()',
    'public.get_office_public_settings()',
    $s$public.save_office_public_settings('braga', '407285113', array['automovel'], array['braga'], 'x')$s$,
    'public.disable_office_public_requests()', 'public.office_public_request_count()',
    'public.list_public_requests()', 'public.get_public_request_summary(gen_random_uuid())']) x;
  v_t := v_n || '/' || v_n2;
  select v_t || ' tabelas=' || count(*) filter (where pg_temp.qa006_try(format('select count(*) from %s', x)) like 'permission denied%')
    into v_t
  from unnest(array['public.public_requests', 'public.public_request_options', 'public.public_request_fields',
                    'public.public_request_texts', 'public.public_request_office_settings', 'public.public_request_views',
                    'public.public_request_limit_events', 'public.public_request_audit']) x;
  v_out := v_out || pg_temp.qa006_chk('X03', 'anónimo', 'as 15 funções e as 8 tabelas: recusado', '15/15 tabelas=8', v_t);

  perform pg_temp.qa006_act(v_c1);
  select format('%s/%s/%s/%s/%s', x.status, x.consent_version = v_pub, x.closed_at is null,
                (select string_agg(e ->> 'ref' || ':' || (e ->> 'original_label'), ',')
                 from jsonb_array_elements(x.summary) e where (e ->> 'simplified')::boolean),
                jsonb_array_length(x.summary))
    into v_t from public.get_my_public_request(r1) x;
  select v_t || format(' lista=%s em_curso=%s', count(*), max(x.ongoing_count)) into v_t from public.list_my_public_requests() x;
  v_out := v_out || pg_temp.qa006_chk('X04', 'C1', 'o titular vê o seu resumo com as marcas de simplificação e a lista (3.1, 3.2)',
    'a_espera/t/t/A4:Mitsubishi Eclipse Cross/11 lista=2 em_curso=2', v_t);

  -- ---------------------------------------------------------------------------
  -- 8. Limites (7.1)
  -- ---------------------------------------------------------------------------
  reset role;
  select count(*) into v_n from public.public_request_limit_events;
  perform pg_temp.qa006_act(v_c1);
  select format('%s/%s/%s', x.outcome, x.public_request_id is null,
                x.retry_at = (select min(r.open_until) from public.list_my_public_requests() r where r.type_code = 'automovel'))
    into v_t from public.publish_public_request(gen_random_uuid(), 'automovel', jsonb_set(v_auto, '{fuel}', '"eletrico"'), v_pub) x;
  select x.public_request_id, v_t || ' ' || x.outcome into r3, v_t
    from public.publish_public_request(gen_random_uuid(), 'multirriscos_habitacao', v_home, v_pub) x;
  reset role;
  v_t := v_t || format(' pedidos=%s eventos=%s', (select count(*) from public.public_requests r where r.client_id = v_c1),
                       (select string_agg(e.kind || ':' || e.type_code, ',') from public.public_request_limit_events e
                        where e.id > coalesce((select max(id) from public.public_request_limit_events) - (select count(*) from public.public_request_limit_events) + v_n, 0)));
  v_out := v_out || pg_temp.qa006_chk('L01', 'C1', '3.º Automóvel em curso: recusado e registado (sem cliente); outro tipo publica',
    'type_limit/t/t created pedidos=3 eventos=type_limit:automovel', v_t);

  -- C4: 5 publicações nos últimos 30 dias (canceladas, inseridas no passado)
  insert into public.public_requests (ref, client_id, type_code, district, answers, summary, consent_version,
                                      idempotency_key, fingerprint, published_at, open_until, cancelled_at)
  select private.pr_new_ref(), v_c4, 'automovel', 'braga', v_auto, '[]', v_pub, gen_random_uuid(), md5(i::text),
         now() - make_interval(days => 25 - i), now() - make_interval(days => 20 - i),
         now() - make_interval(days => 25 - i) + interval '1 hour'
  from generate_series(1, 5) i;
  perform pg_temp.qa006_act(v_c4);
  select format('%s/%s', x.outcome, x.retry_at = date_trunc('second', now()) - interval '24 days' + interval '30 days'
                                     or x.retry_at = now() - interval '24 days' + interval '30 days')
    into v_t from public.publish_public_request(gen_random_uuid(), 'multirriscos_habitacao', v_home, v_pub) x;
  select v_t || format(' quota=%s/%s/%s', q.count_30d, q.max_per_30d, q.can_publish)
    into v_t from public.public_request_quota() q where q.type_code = 'multirriscos_habitacao';
  reset role;
  v_t := v_t || format(' pedidos=%s', (select count(*) from public.public_requests r where r.client_id = v_c4));
  v_out := v_out || pg_temp.qa006_chk('L02', 'C4', '6.ª publicação em 30 dias (os cancelados contam): recusada, volta a poder quando a 1.ª sai da janela',
    'monthly_limit/t quota=5/5/f pedidos=5', v_t);

  perform pg_temp.qa006_act(v_c1);
  select string_agg(format('%s:%s/%s/%s/%s', q.type_code, q.open_count, q.max_open_per_type, q.count_30d, q.can_publish), ' ' order by q.type_code)
    into v_t from public.public_request_quota() q;
  perform pg_temp.qa006_act(v_c3);
  select v_t || ' C3:' || bool_or(q.can_publish) || '/' || bool_or(q.email_confirmed) into v_t from public.public_request_quota() q;
  v_out := v_out || pg_temp.qa006_chk('L03', 'C1, C3', 'quota para avisar antes (o servidor revalida); email por confirmar não pode publicar',
    'automovel:2/2/3/f multirriscos_habitacao:1/2/3/t C3:false/false', v_t);

  -- ---------------------------------------------------------------------------
  -- 9. Cancelar (2.6), imutabilidade, prazos
  -- ---------------------------------------------------------------------------
  perform pg_temp.qa006_act(v_c1);
  select format('%s/%s', x.status, x.replayed), x.cancelled_at into v_t, v_ts from public.cancel_public_request(r2) x;
  select v_t || format(' %s/%s/%s', x.status, x.replayed, x.cancelled_at = v_ts) into v_t from public.cancel_public_request(r2) x;
  select v_t || format(' em_curso=%s', q.open_count) into v_t from public.public_request_quota() q where q.type_code = 'automovel';
  perform pg_temp.qa006_act(v_ma);
  v_t := v_t || ' MA:' || pg_temp.qa006_val('select count(*) from public.list_public_requests()')
      || '/' || pg_temp.qa006_val(format('select count(*) from public.get_public_request_summary(%L)', r2));
  reset role;
  v_t := v_t || ' audit=' || (select count(*) from public.public_request_audit a where a.public_request_id = r2 and a.action = 'cancelled');
  v_out := v_out || pg_temp.qa006_chk('C01', 'C1, MA', 'cancelar: Cancelado, repetir é idempotente, deixa de contar e os escritórios deixam de o ver',
    'cancelado/f cancelado/t/t em_curso=1 MA:1/0 audit=1', v_t);

  v_t := pg_temp.qa006_try(format($s$update public.public_requests set summary = '[]' where id = %L$s$, r1))
      || ' | ' || pg_temp.qa006_try(format($s$update public.public_requests set open_until = now() + interval '30 days' where id = %L$s$, r1))
      || ' | ' || pg_temp.qa006_try(format($s$update public.public_requests set cancelled_at = now() + interval '1 day' where id = %L$s$, r2))
      || ' | ' || pg_temp.qa006_try(format($s$delete from public.public_requests where id = %L$s$, r1))
      || ' | ' || pg_temp.qa006_try('delete from public.public_request_audit');
  v_out := v_out || pg_temp.qa006_chk('C02', 'postgres', 'resumo e prazos imutáveis, cancelamento definitivo, sem DELETE, auditoria só INSERT',
    'O pedido público publicado não muda | O pedido público publicado não muda | O cancelamento não se altera | O pedido público não se apaga | A auditoria só aceita INSERT', v_t);

  -- C5: pedido cujo prazo de 5 dias já passou (sem tarefa agendada)
  insert into public.public_requests (ref, client_id, type_code, district, answers, summary, consent_version,
                                      idempotency_key, fingerprint, published_at, open_until)
  values (private.pr_new_ref(), v_c5, 'automovel', 'braga', v_auto, (select summary from public.public_requests where id = r1),
          v_pub, gen_random_uuid(), md5('c5'), now() - interval '6 days', now() - interval '1 day')
  returning id into r_c5;
  perform pg_temp.qa006_act(v_c5);
  select format('%s/%s', x.status, x.closed_at = now() - interval '1 day') into v_t from public.get_my_public_request(r_c5) x;
  v_t := v_t || ' ' || pg_temp.qa006_err(format('select * from public.cancel_public_request(%L)', r_c5));
  select v_t || ' em_curso=' || q.open_count into v_t from public.public_request_quota() q where q.type_code = 'automovel';
  perform pg_temp.qa006_act(v_ma);
  v_t := v_t || ' MA:' || pg_temp.qa006_val(format('select count(*) from public.get_public_request_summary(%L)', r_c5))
      || '/' || pg_temp.qa006_val('select public.office_public_request_count()');
  v_out := v_out || pg_temp.qa006_chk('D01', 'C5, MA', 'prazo vencido: Sem ofertas, não cancela, não conta, escritórios deixam de o ver (3.3)',
    'sem_ofertas/t request_closed/55000 em_curso=0 MA:0/1', v_t);

  -- ---------------------------------------------------------------------------
  -- 10. P3 fixado na publicação (006a2) e adesão desligada (4.3)
  -- ---------------------------------------------------------------------------
  perform pg_temp.qa006_act(v_c2);
  select x.public_request_id into r_c2 from public.publish_public_request(gen_random_uuid(), 'automovel', v_auto2, v_pub) x;
  perform pg_temp.qa006_act(v_ma);
  v_t := pg_temp.qa006_val(format('select count(*) from public.get_public_request_summary(%L)', r_c2));
  reset role;
  insert into public.consent_grants (client_id, office_id, status, consent_version, created_by)
  values (v_c2, v_a, 'ativa', v_ver, v_ma);
  perform pg_temp.qa006_act(v_ma);
  v_t := v_t || ' ' || pg_temp.qa006_val(format('select count(*) from public.get_public_request_summary(%L)', r_c2))
      || ' ' || pg_temp.qa006_val(format('select count(*) from public.list_public_requests() where public_request_id = %L', r_c2));
  perform pg_temp.qa006_act(v_mb);
  v_t := v_t || ' MB:' || pg_temp.qa006_val(format('select count(*) from public.get_public_request_summary(%L)', r_c2));
  -- 006a2 (R1): a exclusão é a do momento da publicação. A recebe o acesso
  -- DEPOIS: continua a ver (o pedido não desaparece e não denuncia o cliente).
  v_out := v_out || pg_temp.qa006_chk('P3', 'MA, MB', 'C2 dá acesso a A depois de publicar: A continua a ver o pedido (exclusão fixada na publicação); B continua',
    '1 1 1 MB:1', v_t);

  reset role;
  select r.ref into v_ref2 from public.public_requests r where r.id = r3;
  perform pg_temp.qa006_act(v_md);
  select format('%s/%s', count(*), string_agg(x.ref, '') = v_ref2)
    into v_t from public.list_public_requests() x;
  v_out := v_out || pg_temp.qa006_chk('A01', 'MD', 'escritório de Multirriscos em Lisboa vê só o Multirriscos de Lisboa', '1/t', v_t);

  perform pg_temp.qa006_act(v_mb);
  select format('%s/%s/%s', s.enabled, array_to_string(s.type_codes, ','), s.enabled_at is null)
    into v_t from public.disable_office_public_requests() s;
  perform 1 from public.disable_office_public_requests();
  v_t := v_t || ' ' || pg_temp.qa006_val('select count(*) from public.list_public_requests()')
      || '/' || pg_temp.qa006_val('select public.office_public_request_count()');
  reset role;
  v_t := v_t || ' audit=' || (select string_agg(a.action, ',' order by a.id) from public.public_request_audit a where a.office_id = v_b);
  perform pg_temp.qa006_act(v_mb);
  v_t := v_t || ' ' || pg_temp.qa006_err('select * from public.save_office_public_settings(''braga'', ''407000001'', array[''automovel''], array[''braga''], null)');
  select v_t || ' religado=' || s.enabled into v_t
    from public.save_office_public_settings('braga', '407000001', array['automovel'], array['braga'], v_terms) s;
  v_out := v_out || pg_temp.qa006_chk('A02', 'MB', 'deixar de receber: efeito imediato, idempotente, guarda as escolhas; religar pede os termos',
    'f/automovel/t 0/0 audit=office_enabled,office_disabled terms_outdated/23514 religado=true', v_t);

  -- ---------------------------------------------------------------------------
  -- 11. Limite de leitura (5.3, 7.4): 300 resumos diferentes por escritório e hora
  -- ---------------------------------------------------------------------------
  perform pg_temp.qa006_act(v_c6);
  select x.public_request_id into r_c6 from public.publish_public_request(gen_random_uuid(), 'automovel', v_auto, v_pub) x;
  reset role;
  v_ts2 := now() - interval '50 minutes';
  select count(*) into v_n from public.public_request_views v where v.office_id = v_b and v.viewed_at > now() - interval '1 hour';
  insert into public.public_request_views (office_id, public_request_id, viewed_at)
  select v_b, gen_random_uuid(), v_ts2 from generate_series(1, 300 - v_n);
  select count(*) into v_n2 from public.public_request_limit_events;
  perform pg_temp.qa006_act(v_mb);
  select format('%s/%s', x.outcome, x.summary is null and x.public_request_id is null and x.retry_at = v_ts2 + interval '1 hour')
    into v_t from public.get_public_request_summary(r_c6) x;
  select v_t || ' ' || string_agg(x.outcome, ',') into v_t from public.list_public_requests() x;
  select v_t || ' ' || format('%s/%s', x.outcome, x.ref = v_ref1) into v_t from public.get_public_request_summary(r1) x;
  reset role;
  v_t := v_t || format(' leituras=%s eventos=%s colunas=%s',
                       (select count(*) from public.public_request_views v where v.office_id = v_b and v.viewed_at > now() - interval '1 hour'),
                       (select count(*) from public.public_request_limit_events e where e.kind = 'read_limit' and e.office_id = v_b),
                       (select string_agg(column_name, ',' order by ordinal_position) from information_schema.columns
                        where table_schema = 'public' and table_name = 'public_request_views'));
  perform pg_temp.qa006_act(v_ma);
  v_t := v_t || ' MA:' || pg_temp.qa006_val(format('select outcome from public.get_public_request_summary(%L)', r_c6));
  v_out := v_out || pg_temp.qa006_chk('RL1', 'MB, MA', '301.º resumo na hora: limitado (lista e resumo), registado; reler um já lido não conta; o limite é por escritório',
    'read_limit/t read_limit ok/t leituras=300 eventos=2 colunas=id,office_id,public_request_id,viewed_at MA:ok', v_t);

  -- ---------------------------------------------------------------------------
  -- 12. Estrutura (RLS, políticas, privilégios, overloads, search_path, anon)
  -- ---------------------------------------------------------------------------
  reset role;
  select format('rls=%s pol=%s priv_app=%s',
                (select count(*) filter (where c.relrowsecurity) || '/' || count(*) from pg_class c
                  where c.oid in ('public.public_request_options'::regclass, 'public.public_request_fields'::regclass,
                                  'public.public_request_texts'::regclass, 'public.public_request_office_settings'::regclass,
                                  'public.public_requests'::regclass, 'public.public_request_views'::regclass,
                                  'public.public_request_limit_events'::regclass, 'public.public_request_audit'::regclass)),
                (select string_agg(p.tablename || ':' || p.cmd, ',' order by p.tablename) from pg_policies p
                  where p.schemaname = 'public' and p.tablename like 'public_request%'),
                (select string_agg(t || ':' || pr, ',' order by t, pr) from
                   unnest(array['public_request_options', 'public_request_fields', 'public_request_texts',
                                'public_request_office_settings', 'public_requests', 'public_request_views',
                                'public_request_limit_events', 'public_request_audit']) t,
                   unnest(array['select', 'insert', 'update', 'delete']) pr
                 where has_table_privilege('authenticated', 'public.' || t, pr)
                    or has_table_privilege('anon', 'public.' || t, pr)))
    into v_t;
  v_out := v_out || pg_temp.qa006_chk('Z01', 'servidor', 'RLS em todas, políticas só de leitura do catálogo e textos, a app só lê o catálogo',
    'rls=8/8 pol=public_request_fields:SELECT,public_request_options:SELECT,public_request_texts:SELECT priv_app=public_request_fields:select,public_request_options:select,public_request_texts:select', v_t);

  select format('overloads=%s definer_sem_path=%s anon_exec=%s auth_exec_private=%s',
                (select string_agg(distinct c::text, ',') from (select count(*) c from pg_proc p join pg_namespace n on n.oid = p.pronamespace
                   where n.nspname in ('public', 'private') and (p.proname like '%public_request%' or p.proname like 'pr\_%')
                   group by n.nspname, p.proname) z),
                (select count(*) from pg_proc p join pg_namespace n on n.oid = p.pronamespace
                   where n.nspname = 'public' and p.prosecdef and (p.proname like '%public_request%' or p.proname like '%office_public%')
                     and not coalesce(p.proconfig @> array['search_path=""'], false)),
                (select count(*) from pg_proc p join pg_namespace n on n.oid = p.pronamespace
                   where n.nspname in ('public', 'private') and (p.proname like '%public_request%' or p.proname like '%office_public%' or p.proname like 'pr\_%')
                     and has_function_privilege('anon', p.oid, 'execute')),
                (select count(*) from pg_proc p join pg_namespace n on n.oid = p.pronamespace
                   where n.nspname = 'private' and (p.proname like '%public_request%' or p.proname like 'pr\_%')
                     and has_function_privilege('authenticated', p.oid, 'execute')))
    into v_t;
  v_out := v_out || pg_temp.qa006_chk('Z02', 'servidor', '1 overload, search_path fixo, anon sem EXECUTE, auxiliares sem EXECUTE para a app',
    'overloads=1 definer_sem_path=0 anon_exec=0 auth_exec_private=0', v_t);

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
    message = format(E'QA 006a: %s PASS, %s FAIL (de %s linhas). Erro propositado: ROLLBACK feito, nada ficou gravado.\n%s',
                     v_pass, v_fail, cardinality(v_out), array_to_string(v_out, E'\n'));
end
$qa$;
