-- =============================================================================
-- QA 006b Ofertas, escolha, prémio firme, Recusar e Bloquear: matriz de
-- isolamento e regras do servidor
-- Ficheiro : supabase/tests/006b_isolation_matrix.sql
-- Data     : 2026-12-06
-- Spec     : docs/features/006-pedido-publico/02-spec.md (story 9, linhas que se
--            aplicam à 006b; stories 3.4 a 3.9, 5.6 a 5.10, 6, 7.3)
-- Requer   : 001 a 006a2, 20261206120000_006b_offers e
--            20261206140000_006b2_qa_fixes (H01, B02 e D03 seguem a 006b2).
--
-- COMO CORRER (SQL Editor do Supabase, ou API de gestão, como postgres)
--   Colar o ficheiro inteiro e correr. TERMINA SEMPRE EM ERRO, de propósito: o
--   erro é o relatório ("QA 006b: N PASS, N FAIL ...") e faz o ROLLBACK de tudo
--   (utilizadores, escritórios, adesões, pedidos públicos, ofertas, escolhas,
--   concessões, pedidos, recusas, bloqueios, notificações, auditoria e as
--   auxiliares pg_temp.qa006b_*).
--
-- COMO SIMULA (igual à 006a)
--   Papéis: set local role authenticated|anon + request.jwt.claims e
--   request.jwt.claim.sub. Auxiliares temporárias: act, try, err, val, chk.
--   O tempo não passa dentro de uma transação (now() fixo). Para os casos com
--   prazo vencido: pedidos e ofertas antigos são inseridos como postgres com
--   datas no passado; a ordem de chegada das ofertas e o prazo de confirmação
--   vencido são acertados como postgres com o trigger de guarda desligado
--   SÓ nesse UPDATE (ALTER TABLE ... DISABLE/ENABLE TRIGGER, desfeito pelo
--   ROLLBACK; segura a tabela até ao fim do teste, alguns segundos).
--
-- Dados (novos, @example.invalid, nomes "qa006b-..."):
--   escritórios A, B, G, H (aderentes Automóvel/Braga), D (aderente
--   Multirriscos/Lisboa), E (não aderente), F (aderente Automóvel/Braga, com
--   concessão ativa de C1: excluído na publicação, P3); MA e MA2 (A), MB, MD,
--   ME, MF, MG, MH; C1 (publica r1, r2, r4), C2 (r3, r5), C3 (pedido expirado),
--   C4 (email por confirmar); ADM; anónimo.
-- =============================================================================

do $qa$
declare
  v_tag   text := 'qa006b-' || substr(replace(gen_random_uuid()::text, '-', ''), 1, 10);
  v_ver   text;
  v_pub   text;
  v_terms text;
  v_today date;
  v_cu    date;
  v_a uuid := gen_random_uuid();  v_b uuid := gen_random_uuid();  v_d uuid := gen_random_uuid();
  v_e uuid := gen_random_uuid();  v_f uuid := gen_random_uuid();  v_g uuid := gen_random_uuid();
  v_h uuid := gen_random_uuid();
  v_ma uuid := gen_random_uuid(); v_ma2 uuid := gen_random_uuid(); v_mb uuid := gen_random_uuid();
  v_md uuid := gen_random_uuid(); v_me uuid := gen_random_uuid();  v_mf uuid := gen_random_uuid();
  v_mg uuid := gen_random_uuid(); v_mh uuid := gen_random_uuid();
  v_c1 uuid := gen_random_uuid(); v_c2 uuid := gen_random_uuid();  v_c3 uuid := gen_random_uuid();
  v_c4 uuid := gen_random_uuid(); v_adm uuid := gen_random_uuid();
  kA1 uuid := gen_random_uuid();  kE1 uuid := gen_random_uuid();
  kc1 uuid := gen_random_uuid();  kc2 uuid := gen_random_uuid();
  v_auto  jsonb := '{"district":"braga","age":"30_39","licence_years":"10_mais","vehicle":"mitsubishi_eclipse_cross","plate_year":"2019_2020","fuel":"hibrido","use":"particular","garage":"sim","claims":"nenhum","cover":"danos_proprios","renewal_month":"mar"}';
  v_auto2 jsonb := '{"district":"braga","age":"40_49","licence_years":"5_9","vehicle":"renault_clio","plate_year":"2015_2016","fuel":"gasoleo","use":"particular","garage":"nao","claims":"um","cover":"rc"}';
  v_tpl   text := 'select * from public.create_public_request_offer(%L::uuid, %L::uuid, %L, %L, %L::numeric, %L::numeric, %L::text[], %L, %L::integer, %L)';
  v_tplu  text := 'select * from public.update_public_request_offer(%L::uuid, %L::uuid, %L, %L, %L::numeric, %L::numeric, %L::text[], %L, %L::integer, %L)';
  v_tplc  text := 'select * from public.choose_public_request_offer(%L::uuid, %L::uuid, %L, %L)';
  r1 uuid; r2 uuid; r3 uuid; r4 uuid; r5 uuid; r_exp uuid;
  oA1 uuid; oB1 uuid; oG1 uuid; oA2 uuid; oG2 uuid; oA3 uuid; oB3 uuid; oH3 uuid; oB5 uuid; oAx uuid;
  reqA1 uuid; reqB1 uuid; reqA2 uuid; reqA3 uuid; reqB3 uuid; reqP uuid;
  bA1 uuid; v_block uuid; v_item uuid;
  v_ref2  text;
  v_ts    timestamptz;
  v_out   text[] := '{}';
  v_t     text;
  v_n     int;
  v_n2    int;
  v_pass  int; v_fail int;
begin
  -- ---------------------------------------------------------------------------
  -- 0. Auxiliares temporárias (desaparecem no ROLLBACK)
  -- ---------------------------------------------------------------------------
  execute $f$
    create function pg_temp.qa006b_act(p_uid uuid) returns void language plpgsql as $b$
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
    create function pg_temp.qa006b_try(p_sql text) returns text language plpgsql as $b$
    begin
      execute p_sql;
      return 'ok';
    exception when others then
      return sqlerrm;
    end $b$ $f$;
  execute $f$
    create function pg_temp.qa006b_err(p_sql text) returns text language plpgsql as $b$
    declare v_d text;
    begin
      execute p_sql;
      return 'ok';
    exception when others then
      get stacked diagnostics v_d = pg_exception_detail;
      return sqlerrm || '/' || sqlstate || coalesce('/' || nullif(v_d, ''), '');
    end $b$ $f$;
  execute $f$
    create function pg_temp.qa006b_val(p_sql text) returns text language plpgsql as $b$
    declare v text;
    begin
      execute p_sql into v;
      return coalesce(v, 'null');
    exception when others then
      return 'ERR:' || sqlerrm;
    end $b$ $f$;
  execute $f$
    create function pg_temp.qa006b_chk(p_id text, p_who text, p_desc text, p_exp text, p_got text) returns text
    language sql as $b$
      select format('%s | %s | %s | %s | esperado: %s | obtido: %s',
                    case when p_exp = p_got then 'PASS' else 'FAIL' end, p_id, p_who, p_desc, p_exp, p_got)
    $b$ $f$;

  -- ---------------------------------------------------------------------------
  -- 1. Preparação (como postgres)
  -- ---------------------------------------------------------------------------
  perform set_config('request.jwt.claims', '', true);
  perform set_config('request.jwt.claim.sub', '', true);
  if to_regprocedure('public.choose_public_request_offer(uuid, uuid, text, text)') is null then
    raise exception 'Preparação: migração 006b por aplicar';
  end if;
  v_ver   := public.current_consent_version();
  v_pub   := private.pr_text_version('publicacao');
  v_terms := private.pr_text_version('termos_escritorio');
  v_today := private.pr_today();
  v_cu    := private.pr_add_working_days(v_today, 3);

  insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at,
                          raw_app_meta_data, raw_user_meta_data, created_at, updated_at, is_sso_user, is_anonymous,
                          last_sign_in_at)
  select u.id, '00000000-0000-0000-0000-000000000000'::uuid, 'authenticated', 'authenticated',
         v_tag || '-' || u.k || '@example.invalid', '', case when u.k = 'c4' then null else now() end,
         '{"provider":"email","providers":["email"]}'::jsonb, '{}'::jsonb, now(), now(), false, false, now()
  from (values (v_ma, 'ma'), (v_ma2, 'ma2'), (v_mb, 'mb'), (v_md, 'md'), (v_me, 'me'), (v_mf, 'mf'),
               (v_mg, 'mg'), (v_mh, 'mh'), (v_c1, 'c1'), (v_c2, 'c2'), (v_c3, 'c3'), (v_c4, 'c4'),
               (v_adm, 'adm')) as u(id, k);
  insert into public.profiles (id, role, full_name, email)
  select u.id, u.r::public.app_role, v_tag || ' ' || upper(u.k), v_tag || '-' || u.k || '@example.invalid'
  from (values (v_ma, 'ma', 'mediador'), (v_ma2, 'ma2', 'mediador'), (v_mb, 'mb', 'mediador'),
               (v_md, 'md', 'mediador'), (v_me, 'me', 'mediador'), (v_mf, 'mf', 'mediador'),
               (v_mg, 'mg', 'mediador'), (v_mh, 'mh', 'mediador'),
               (v_c1, 'c1', 'cliente'), (v_c2, 'c2', 'cliente'), (v_c3, 'c3', 'cliente'),
               (v_c4, 'c4', 'cliente'), (v_adm, 'adm', 'admin')) as u(id, k, r);
  insert into public.offices (id, name) values
    (v_a, v_tag || ' A'), (v_b, v_tag || ' B'), (v_d, v_tag || ' D'), (v_e, v_tag || ' E'),
    (v_f, v_tag || ' F'), (v_g, v_tag || ' G'), (v_h, v_tag || ' H');
  insert into public.office_members (user_id, office_id) values
    (v_ma, v_a), (v_ma2, v_a), (v_mb, v_b), (v_md, v_d), (v_me, v_e), (v_mf, v_f), (v_mg, v_g), (v_mh, v_h);
  insert into public.consent_grants (client_id, office_id, status, consent_version, created_by)
  values (v_c1, v_f, 'ativa', v_ver, v_mf);

  perform pg_temp.qa006b_act(v_ma);
  perform 1 from public.save_office_public_settings('braga', '407000001', array['automovel'], array['braga'], v_terms);
  perform pg_temp.qa006b_act(v_mb);
  perform 1 from public.save_office_public_settings('braga', '407000002', array['automovel'], array['braga'], v_terms);
  perform pg_temp.qa006b_act(v_md);
  perform 1 from public.save_office_public_settings('lisboa', '407000003', array['multirriscos_habitacao'], array['lisboa'], v_terms);
  perform pg_temp.qa006b_act(v_mf);
  perform 1 from public.save_office_public_settings('braga', '407000004', array['automovel'], array['braga'], v_terms);
  perform pg_temp.qa006b_act(v_mg);
  perform 1 from public.save_office_public_settings('braga', '407000005', array['automovel'], array['braga'], v_terms);
  perform pg_temp.qa006b_act(v_mh);
  perform 1 from public.save_office_public_settings('braga', '407000006', array['automovel'], array['braga'], v_terms);

  perform pg_temp.qa006b_act(v_c1);
  select x.public_request_id into r1 from public.publish_public_request(gen_random_uuid(), 'automovel', v_auto, v_pub) x;
  perform pg_temp.qa006b_act(v_c2);
  select x.public_request_id into r3 from public.publish_public_request(gen_random_uuid(), 'automovel', v_auto2, v_pub) x;

  -- ---------------------------------------------------------------------------
  -- 2. Catálogo e feriados
  -- ---------------------------------------------------------------------------
  perform pg_temp.qa006b_act(v_ma);
  select format('%s tipos | %s/%s/%s/%s/%s | %s %s-%s %s %s', (select count(*) from public.get_offer_catalog()),
                jsonb_array_length(c.insurers), c.insurers -> -1 ->> 'value', jsonb_array_length(c.coverages),
                jsonb_array_length(c.deductibles), jsonb_array_length(c.confirm_reasons),
                c.ratio_max, c.valid_days_min, c.valid_days_max, c.note_max, c.premium_cap)
    into v_t from public.get_offer_catalog() c where c.type_code = 'automovel';
  v_out := v_out || pg_temp.qa006b_chk('G01', 'MA', 'catálogo: 2 tipos; seguradoras com Outra no fim, 5 coberturas, 7 franquias, 4 motivos; limites',
    '2 tipos | 17/outra/5/7/4 | 1.35 7-30 200 1000000', v_t);

  reset role;
  v_t := (select string_agg(n::text, '/' order by y) from (select extract(year from day) y, count(*) n
           from public.public_holidays group by 1) z)
      || ' ' || private.pr_add_working_days('2026-12-05', 3)
      || ' ' || private.pr_add_working_days('2026-12-31', 3)
      || ' ' || private.pr_add_working_days('2027-03-25', 1)
      || ' ' || private.pr_add_working_days('2026-04-02', 1)
      || ' ' || private.pr_add_working_days('2028-04-12', 3);
  v_out := v_out || pg_temp.qa006b_chk('H01', 'servidor', '13 feriados por ano (2026 a 2028, 006b2); 3 dias úteis do sábado 5/12 (8/12 feriado); passagem de ano; Sexta-feira Santa 2027, 2026 e 2028',
    '13/13/13 2026-12-10 2027-01-06 2027-03-29 2026-04-06 2028-04-18', v_t);

  -- ---------------------------------------------------------------------------
  -- 3. Dar oferta (5.6, 5.7, 5.10): criar, repetir, validar, máx. 3
  -- ---------------------------------------------------------------------------
  perform pg_temp.qa006b_act(v_ma);
  select x.offer_id,
         format('%s/%s/%s/%s-%s/%s/%s/%s/%s/%s/%s/%s/%s', x.replayed, x.status, x.can_edit, x.monthly_min, x.monthly_max,
                x.insurer_label, x.deductible_label, x.office_district_label, x.asf_number,
                x.valid_until = v_today + 15, x.note = 'Com garagem e sem sinistros, o valor final deve ficar perto do mínimo.',
                x.edited_at is null,
                (select string_agg((e ->> 'value') || ':' || (e ->> 'included'), ',' order by ord)
                   from jsonb_array_elements(x.coverages) with ordinality as j(e, ord)))
    into oA1, v_t
  from public.create_public_request_offer(kA1, r1, 'fidelidade', null, 450, 520,
         array['danos_proprios', 'rc', 'quebra_vidros', 'assistencia_viagem'], 'fixa_300', 15,
         '  Com garagem e sem sinistros, o valor final deve ficar perto do mínimo.  ') x;
  v_out := v_out || pg_temp.qa006b_chk('O01', 'MA', 'criar: enviada, editável, mensal arredondado, rótulos, validade, nota aparada, 5 coberturas por ordem',
    'f/enviada/t/38-43/Fidelidade/Fixa de 300 €/Braga/407000001/t/t/t/rc:true,danos_proprios:true,quebra_vidros:true,assistencia_viagem:true,veiculo_substituicao:false', v_t);

  select format('%s/%s', x.offer_id = oA1, x.replayed) into v_t
  from public.create_public_request_offer(kA1, r1, 'fidelidade', null, 450.00, 520,
         array['rc', 'danos_proprios', 'quebra_vidros', 'assistencia_viagem'], 'fixa_300', 15,
         'Com garagem e sem sinistros, o valor final deve ficar perto do mínimo.') x;
  v_t := v_t || ' ' || pg_temp.qa006b_err(format(v_tpl, kA1, r1, 'fidelidade', null, 450, 500, '{rc}', 'fixa_300', 15, null))
      || ' ' || pg_temp.qa006b_err(format(v_tpl, gen_random_uuid(), r1, 'fidelidade', null, 450, 520, '{rc}', 'fixa_300', 15, null));
  reset role;
  select count(*) into v_n from public.public_request_offers where public_request_id = r1;
  select count(*) into v_n2 from public.notifications where recipient_id = v_c1 and kind = 'oferta_nova';
  v_t := v_t || format(' ofertas=%s sino=%s', v_n, v_n2);
  v_out := v_out || pg_temp.qa006b_chk('O02', 'MA', 'repetir (mesma chave e conteúdo) = a mesma; mesma chave com outro conteúdo; segunda oferta com outra chave',
    't/t idempotency_key_reused/22023 offers_closed/55000 ofertas=1 sino=1', v_t);

  perform pg_temp.qa006b_act(v_mb);
  v_t := pg_temp.qa006b_err(format(v_tpl, gen_random_uuid(), r1, 'axa', null, 450, 608, '{rc}', 'fixa_300', 15, null))
      || ' ' || pg_temp.qa006b_err(format(v_tpl, gen_random_uuid(), r1, 'axa', null, 500, 400, '{rc}', 'fixa_300', 15, null))
      || ' ' || pg_temp.qa006b_err(format(v_tpl, gen_random_uuid(), r1, 'axa', null, 0, 400, '{rc}', 'fixa_300', 15, null))
      || ' ' || pg_temp.qa006b_err(format(v_tpl, gen_random_uuid(), r1, 'axa', null, 450.123, 500, '{rc}', 'fixa_300', 15, null))
      || ' ' || pg_temp.qa006b_err(format(v_tpl, gen_random_uuid(), r1, 'axa', null, 450, 2000000, '{rc}', 'fixa_300', 15, null));
  v_out := v_out || pg_temp.qa006b_chk('O03', 'MB', 'prémios: teto 1,35x (607,50), ordem, mínimo 0, 3 casas, teto de sanidade',
    'invalid_premium/22023/ratio invalid_premium/22023/order invalid_premium/22023/min invalid_premium/22023/min invalid_premium/22023/max', v_t);

  v_t := pg_temp.qa006b_err(format(v_tpl, gen_random_uuid(), r1, 'xpto', null, 450, 500, '{rc}', 'fixa_300', 15, null))
      || ' ' || pg_temp.qa006b_err(format(v_tpl, gen_random_uuid(), r1, 'outra', '  ', 450, 500, '{rc}', 'fixa_300', 15, null))
      || ' ' || pg_temp.qa006b_err(format(v_tpl, gen_random_uuid(), r1, 'outra', 'Seguros 912345678', 450, 500, '{rc}', 'fixa_300', 15, null))
      || ' ' || pg_temp.qa006b_err(format(v_tpl, gen_random_uuid(), r1, 'axa', null, 450, 500, '{}', 'fixa_300', 15, null))
      || ' ' || pg_temp.qa006b_err(format(v_tpl, gen_random_uuid(), r1, 'axa', null, 450, 500, '{rc,rc}', 'fixa_300', 15, null))
      || ' ' || pg_temp.qa006b_err(format(v_tpl, gen_random_uuid(), r1, 'axa', null, 450, 500, '{rc,roubo}', 'fixa_300', 15, null))
      || ' ' || pg_temp.qa006b_err(format(v_tpl, gen_random_uuid(), r1, 'axa', null, 450, 500, '{rc}', 'fixa_100', 15, null))
      || ' ' || pg_temp.qa006b_err(format(v_tpl, gen_random_uuid(), r1, 'axa', null, 450, 500, '{rc}', 'fixa_300', 6, null))
      || ' ' || pg_temp.qa006b_err(format(v_tpl, gen_random_uuid(), r1, 'axa', null, 450, 500, '{rc}', 'fixa_300', 31, null))
      || ' ' || pg_temp.qa006b_err(format(v_tpl, null, r1, 'axa', null, 450, 500, '{rc}', 'fixa_300', 15, null));
  v_out := v_out || pg_temp.qa006b_chk('O04', 'MB', 'seguradora fora da lista, Outra vazia, Outra com contacto, coberturas vazias, repetidas e de outro tipo, franquia de outro tipo, validade 6 e 31, sem chave',
    'invalid_input/22023/insurer invalid_input/22023/insurer_other note_has_contact/22023/insurer_other invalid_input/22023/coverages invalid_input/22023/coverages invalid_input/22023/coverages invalid_input/22023/deductible invalid_input/22023/valid_days invalid_input/22023/valid_days invalid_input/22023/idempotency_key', v_t);

  v_t := pg_temp.qa006b_err(format(v_tpl, gen_random_uuid(), r1, 'axa', null, 450, 500, '{rc}', 'fixa_300', 15, 'Ligue-me: 912 345 678'))
      || ' ' || pg_temp.qa006b_err(format(v_tpl, gen_random_uuid(), r1, 'axa', null, 450, 500, '{rc}', 'fixa_300', 15, 'escreva para ana@exemplo.pt'))
      || ' ' || pg_temp.qa006b_err(format(v_tpl, gen_random_uuid(), r1, 'axa', null, 450, 500, '{rc}', 'fixa_300', 15, 'veja www.exemplo.pt'))
      || ' ' || pg_temp.qa006b_err(format(v_tpl, gen_random_uuid(), r1, 'axa', null, 450, 500, '{rc}', 'fixa_300', 15, repeat('a', 201)))
      || ' ' || pg_temp.qa006b_err(format(v_tpl, gen_random_uuid(), r1, 'axa', null, 450, 500, '{rc}', 'fixa_300', 15, 'ver <b>'));
  reset role;
  select count(*) into v_n from public.public_request_offers where public_request_id = r1;
  v_t := v_t || ' ' || private.offer_text_has_contact('Jantes de liga leve, 2019-2020, garagem.')
      || ' ' || private.offer_text_has_contact('Com garagem e sem sinistros, o valor final deve ficar perto do mínimo.')
      || ' ofertas=' || v_n;
  v_out := v_out || pg_temp.qa006b_chk('O05', 'MB', 'nota: telefone, email e endereço recusados; 201 caracteres; marcação; textos com números sem contacto passam',
    'note_has_contact/22023/note note_has_contact/22023/note note_has_contact/22023/note note_too_long/22001/200 invalid_input/22023/note false false ofertas=1', v_t);

  perform pg_temp.qa006b_act(v_md);
  v_t := pg_temp.qa006b_err(format(v_tpl, gen_random_uuid(), r1, 'axa', null, 450, 500, '{rc}', 'fixa_300', 15, null));
  perform pg_temp.qa006b_act(v_me);
  v_t := v_t || ' ' || pg_temp.qa006b_err(format(v_tpl, gen_random_uuid(), r1, 'axa', null, 450, 500, '{rc}', 'fixa_300', 15, null));
  perform pg_temp.qa006b_act(v_mf);
  v_t := v_t || ' ' || pg_temp.qa006b_err(format(v_tpl, gen_random_uuid(), r1, 'axa', null, 450, 500, '{rc}', 'fixa_300', 15, null))
      || ' ' || pg_temp.qa006b_err(format(v_tpl, gen_random_uuid(), gen_random_uuid(), 'axa', null, 450, 500, '{rc}', 'fixa_300', 15, null));
  perform pg_temp.qa006b_act(v_c1);
  v_t := v_t || ' ' || pg_temp.qa006b_err(format(v_tpl, gen_random_uuid(), r1, 'axa', null, 450, 500, '{rc}', 'fixa_300', 15, null));
  perform pg_temp.qa006b_act(v_adm);
  v_t := v_t || ' ' || pg_temp.qa006b_err(format(v_tpl, gen_random_uuid(), r1, 'axa', null, 450, 500, '{rc}', 'fixa_300', 15, null));
  perform pg_temp.qa006b_act(null);
  v_t := v_t || ' ' || pg_temp.qa006b_err(format(v_tpl, gen_random_uuid(), r1, 'axa', null, 450, 500, '{rc}', 'fixa_300', 15, null));
  v_out := v_out || pg_temp.qa006b_chk('O06', 'MD, ME, MF, C1, ADM, anon', 'outro tipo/distrito, não aderente, excluído (P3), pedido inexistente, cliente, admin, anónimo',
    'offers_closed/55000 offers_closed/55000 offers_closed/55000 offers_closed/55000 not_authorized/42501 not_authorized/42501 permission denied for function create_public_request_offer/42501', v_t);

  perform pg_temp.qa006b_act(v_mb);
  select x.offer_id, format('%s/%s/%s', x.insurer, x.insurer_label, x.insurer_other) into oB1, v_t
  from public.create_public_request_offer(gen_random_uuid(), r1, 'outra', '  Seguradora Exemplo ', 400, 520,
         array['rc'], 'sem_franquia', 30, '') x;
  v_out := v_out || pg_temp.qa006b_chk('O07', 'MB', '"Outra" com o nome escrito (aparado); nota vazia = null',
    'outra/Seguradora Exemplo/Seguradora Exemplo', v_t);

  -- Alterar uma vez (5.10)
  perform pg_temp.qa006b_act(v_ma);
  select format('%s/%s/%s/%s/%s/%s', x.replayed, x.edited_at is not null, x.can_edit, x.premium_min, x.note is null,
                x.valid_until = v_today + 20)
    into v_t
  from public.update_public_request_offer(kE1, oA1, 'fidelidade', null, 440, 520,
         array['rc', 'danos_proprios', 'quebra_vidros', 'assistencia_viagem'], 'fixa_300', 20, null) x;
  select v_t || ' ' || format('%s/%s', x.replayed, x.edited_at is not null) into v_t
  from public.update_public_request_offer(kE1, oA1, 'fidelidade', null, 440, 520,
         array['rc', 'danos_proprios', 'quebra_vidros', 'assistencia_viagem'], 'fixa_300', 20, null) x;
  v_t := v_t || ' ' || pg_temp.qa006b_err(format(v_tplu, kE1, oA1, 'fidelidade', null, 430, 520, '{rc}', 'fixa_300', 20, null))
      || ' ' || pg_temp.qa006b_err(format(v_tplu, gen_random_uuid(), oA1, 'fidelidade', null, 430, 520, '{rc}', 'fixa_300', 20, null));
  perform pg_temp.qa006b_act(v_mb);
  v_t := v_t || ' ' || pg_temp.qa006b_err(format(v_tplu, gen_random_uuid(), oA1, 'axa', null, 430, 520, '{rc}', 'fixa_300', 20, null));
  reset role;
  select count(*) into v_n from public.public_request_offer_audit where offer_id = oA1 and action = 'offer_edited';
  v_t := v_t || ' auditoria=' || v_n;
  v_out := v_out || pg_temp.qa006b_chk('O08', 'MA, MB', 'alterar 1 vez (validade recontada, nota apagada), repetir, outra chave, outro conteúdo, outro escritório',
    'f/t/f/440.00/t/t t/t idempotency_key_reused/22023 offer_already_edited/55000 offer_not_found/P0002 auditoria=1', v_t);

  -- Cegas entre escritórios e contagem (5.8, story 9)
  perform pg_temp.qa006b_act(v_ma);
  v_t := pg_temp.qa006b_val(format('select string_agg(right(office_name, 1), '','') from public.get_my_office_offer(%L)', r1))
      || ' ' || pg_temp.qa006b_val(format('select offers_count from public.get_public_request_summary(%L)', r1))
      || ' ' || pg_temp.qa006b_val(format('select count(*) from public.my_office_offer_ids(array[%L, %L]::uuid[])', r1, r3))
      || ' ' || pg_temp.qa006b_val(format('select count(*) from public.get_my_office_offer(%L)', r3))
      || ' ' || pg_temp.qa006b_val(format('select count(*) from public.profiles where id = %L', v_c1));
  perform pg_temp.qa006b_act(v_mb);
  v_t := v_t || ' MB:' || pg_temp.qa006b_val(format('select string_agg(right(office_name, 1), '','') from public.get_my_office_offer(%L)', r1))
      || ' ' || pg_temp.qa006b_val('select count(*) || '':'' || max(total_count) from public.list_my_office_offers()')
      || ' ' || pg_temp.qa006b_val(format('select count(*) from public.profiles where id = %L', v_c1));
  v_out := v_out || pg_temp.qa006b_chk('V01', 'MA, MB', 'cada escritório só vê a sua oferta; o resumo mostra só a contagem (2); "inclui a sua"; sem perfil do cliente',
    'A 2 1 0 0 MB:B 1:1 0', v_t);

  perform pg_temp.qa006b_act(v_ma);
  v_t := pg_temp.qa006b_err('select count(*) from public.public_request_offers')
      || ' ' || pg_temp.qa006b_err('select count(*) from public.public_request_choices')
      || ' ' || pg_temp.qa006b_err('select count(*) from public.request_refusals')
      || ' ' || pg_temp.qa006b_err('select count(*) from public.office_client_blocks')
      || ' ' || pg_temp.qa006b_err('select count(*) from public.public_request_offer_audit')
      || ' ' || pg_temp.qa006b_err('select count(*) from public.public_holidays')
      || ' ' || pg_temp.qa006b_err(format($s$insert into public.public_request_offers (public_request_id, office_id, idempotency_key, fingerprint, office_district, asf_number, insurer, premium_min, premium_max, coverages, deductible, valid_days, valid_until) values (%L, %L, gen_random_uuid(), md5('x'), 'braga', '407000001', 'axa', 1, 1, '{rc}', 'fixa_300', 7, current_date)$s$, r3, v_a));
  v_out := v_out || pg_temp.qa006b_chk('V02', 'MA', 'tabelas novas fechadas à app (SELECT e INSERT diretos recusados)',
    'permission denied for table public_request_offers/42501 permission denied for table public_request_choices/42501 permission denied for table request_refusals/42501 permission denied for table office_client_blocks/42501 permission denied for table public_request_offer_audit/42501 permission denied for table public_holidays/42501 permission denied for table public_request_offers/42501', v_t);

  -- 3.ª oferta fecha o pedido; a 4.ª é recusada
  perform pg_temp.qa006b_act(v_mg);
  select x.offer_id into oG1
  from public.create_public_request_offer(gen_random_uuid(), r1, 'zurich', null, 480, 600, array['rc', 'danos_proprios'],
         'pct_2', 7, null) x;
  perform pg_temp.qa006b_act(v_mh);
  v_t := pg_temp.qa006b_err(format(v_tpl, gen_random_uuid(), r1, 'axa', null, 450, 500, '{rc}', 'fixa_300', 15, null));
  perform pg_temp.qa006b_act(v_ma);
  v_t := v_t || ' ' || pg_temp.qa006b_err(format(v_tplu, gen_random_uuid(), oA1, 'fidelidade', null, 430, 520, '{rc}', 'fixa_300', 20, null))
      || ' ' || pg_temp.qa006b_val(format('select count(*) from public.get_public_request_summary(%L) where outcome = ''ok''', r1))
      || ' ' || pg_temp.qa006b_val(format('select status || ''/'' || can_edit from public.get_my_office_offer(%L)', r1));
  v_out := v_out || pg_temp.qa006b_chk('O09', 'MH, MA', '3.ª oferta fecha: 4.ª recusada, o pedido sai do resumo, já não se altera',
    'offers_closed/55000 offer_already_edited/55000 0 enviada/false', v_t);

  -- Ordem de chegada (now() é fixo dentro do teste): A, B, G com 3, 2, 1 h
  reset role;
  alter table public.public_request_offers disable trigger public_request_offers_guard;
  update public.public_request_offers set created_at = now() - interval '3 hours' where id = oA1;
  update public.public_request_offers set created_at = now() - interval '2 hours' where id = oB1;
  update public.public_request_offers set created_at = now() - interval '1 hour' where id = oG1;
  alter table public.public_request_offers enable trigger public_request_offers_guard;

  -- ---------------------------------------------------------------------------
  -- 4. Cliente: ver as ofertas (3.4, 3.5)
  -- ---------------------------------------------------------------------------
  perform pg_temp.qa006b_act(v_c1);
  select string_agg(format('%s:%s:%s:%s:%s:%s', x.position, right(x.office_name, 1), x.status, x.can_choose,
                           coalesce(x.access, '-'), x.edited_at is not null), ',' order by x.position)
         || ' ' || max(x.insurer_label) filter (where x.office_id = v_b)
         || ' ' || max(x.premium_min::text) filter (where x.office_id = v_a)
    into v_t from public.list_my_public_request_offers(r1) x;
  select v_t || ' ' || format('%s/%s/%s/%s/%s', x.status, x.offers_count, x.can_choose, x.choose_block is null,
                              x.confirm_until_if_chosen_now = v_cu)
    into v_t from public.get_my_public_request(r1) x;
  v_out := v_out || pg_temp.qa006b_chk('K01', 'C1', 'ofertas por ordem de chegada, disponíveis, "Alterada" só na de A; estado para escolher',
    '1:A:disponivel:t:-:t,2:B:disponivel:t:-:f,3:G:disponivel:t:-:f Seguradora Exemplo 440.00 para_escolher/3/t/t/t', v_t);

  perform pg_temp.qa006b_act(v_c2);
  v_t := pg_temp.qa006b_val(format('select count(*) from public.list_my_public_request_offers(%L)', r1));
  perform pg_temp.qa006b_act(v_ma);
  v_t := v_t || ' ' || pg_temp.qa006b_val(format('select count(*) from public.list_my_public_request_offers(%L)', r1));
  perform pg_temp.qa006b_act(v_adm);
  v_t := v_t || ' ' || pg_temp.qa006b_val(format('select count(*) from public.list_my_public_request_offers(%L)', r1))
      || ' ' || pg_temp.qa006b_val('select count(*) from public.list_my_office_offers()');
  v_out := v_out || pg_temp.qa006b_chk('K02', 'C2, MA, ADM', 'ofertas de um pedido alheio: 0 linhas',
    '0 0 0 0', v_t);

  -- ---------------------------------------------------------------------------
  -- 5. Escolher (3.6, 3.7): atómica, idempotente, sem acesso aos outros
  -- ---------------------------------------------------------------------------
  perform pg_temp.qa006b_act(v_c1);
  v_t := pg_temp.qa006b_err(format(v_tplc, gen_random_uuid(), oA1, 'v-velha', null))
      || ' ' || pg_temp.qa006b_err(format(v_tplc, null, oA1, v_ver, null))
      || ' ' || pg_temp.qa006b_err(format(v_tplc, gen_random_uuid(), oA1, v_ver, 'xpto'))
      || ' ' || pg_temp.qa006b_err(format(v_tplc, gen_random_uuid(), gen_random_uuid(), v_ver, null));
  perform pg_temp.qa006b_act(v_c2);
  v_t := v_t || ' ' || pg_temp.qa006b_err(format(v_tplc, gen_random_uuid(), oA1, v_ver, null));
  perform pg_temp.qa006b_act(v_c4);
  v_t := v_t || ' ' || pg_temp.qa006b_err(format(v_tplc, gen_random_uuid(), oA1, v_ver, null));
  perform pg_temp.qa006b_act(v_ma);
  v_t := v_t || ' ' || pg_temp.qa006b_err(format(v_tplc, gen_random_uuid(), oA1, v_ver, null));
  reset role;
  select count(*) into v_n from public.consent_grants where client_id = v_c1 and office_id = v_a;
  select count(*) into v_n2 from public.public_request_choices where public_request_id = r1;
  v_t := v_t || format(' concessões=%s escolhas=%s', v_n, v_n2);
  v_out := v_out || pg_temp.qa006b_chk('E01', 'C1, C2, C4, MA', 'texto velho, sem chave, decisão inválida, oferta inexistente, pedido alheio, email por confirmar, mediador; nada criado',
    'consent_outdated/23514 invalid_input/22023/idempotency_key invalid_input/22023/previous_access offer_not_available/55000 offer_not_available/55000 email_not_confirmed/42501 not_authorized/42501 concessões=0 escolhas=0', v_t);

  perform pg_temp.qa006b_act(v_c1);
  select x.request_id, x.batch_id,
         format('%s/%s/%s/%s/%s/%s/%s', right(x.office_name, 1), x.replayed, x.confirm_until = v_cu, x.reaccess,
                x.previous_office_id is null, x.previous_access is null, x.grant_id is not null)
    into reqA1, bA1, v_t
  from public.choose_public_request_offer(kc1, oA1, v_ver, null) x;
  reset role;
  v_t := v_t || ' ' || (select format('%s/%s/%s', count(*), max(status::text), max(consent_version))
                        from public.consent_grants where client_id = v_c1 and office_id = v_a)
      || ' ' || (select format('%s/%s/%s/%s', q.origin, q.client_id = v_c1, q.insurance_type_code, q.stage)
                 from public.requests q where q.id = reqA1)
      || ' ' || (select string_agg(i.added_via, ',') from public.client_request_batch_items i where i.request_id = reqA1)
      || ' ' || (select count(*) from public.public_request_offer_audit where public_request_id = r1 and action = 'offer_chosen');
  v_out := v_out || pg_temp.qa006b_chk('E02', 'C1', 'escolher A: concessão ativa + 1 pedido de origem cliente (via oferta), prazo de 3 dias úteis, auditoria',
    'A/f/t/f/t/t/t 1/ativa/' || v_ver || ' cliente/t/automovel/1 oferta 1', v_t);

  perform pg_temp.qa006b_act(v_c1);
  select format('%s/%s', x.request_id = reqA1, x.replayed) into v_t
  from public.choose_public_request_offer(kc1, oA1, v_ver, null) x;
  v_t := v_t || ' ' || pg_temp.qa006b_err(format(v_tplc, kc1, oB1, v_ver, null))
      || ' ' || pg_temp.qa006b_err(format(v_tplc, gen_random_uuid(), oB1, v_ver, null))
      || ' ' || pg_temp.qa006b_err(format(v_tplc, gen_random_uuid(), oA1, v_ver, null));
  reset role;
  select count(*) into v_n from public.public_request_choices where public_request_id = r1;
  select count(*) into v_n2 from public.client_request_batch_items i join public.requests q on q.id = i.request_id
   where q.client_id = v_c1;
  v_t := v_t || format(' escolhas=%s pedidos=%s', v_n, v_n2);
  v_out := v_out || pg_temp.qa006b_chk('E03', 'C1', 'repetir = o mesmo pedido; mesma chave com outra oferta; outra escolha dentro do prazo; a mesma oferta outra vez',
    't/t idempotency_key_reused/22023 choice_pending/55000 choice_pending/55000 escolhas=1 pedidos=1', v_t);

  -- Notificações da escolha: só aos mediadores de A, sem dados pessoais; sem
  -- o 'pedido_cliente' da 005a
  select format('%s/%s/%s/%s', count(*) filter (where kind = 'oferta_escolhida'),
                bool_and(object_type = 'request' and object_id = reqA1) filter (where kind = 'oferta_escolhida'),
                max(title) filter (where kind = 'oferta_escolhida'),
                count(*) filter (where kind = 'pedido_cliente'))
    into v_t from public.notifications where recipient_id in (v_ma, v_ma2, v_mb, v_mg);
  v_out := v_out || pg_temp.qa006b_chk('E04', 'servidor', 'sino: MA e MA2 (A sua oferta foi escolhida: tipo, distrito), nada a B e G, sem pedido_cliente',
    '2/t/A sua oferta foi escolhida: Automóvel, Braga/0', v_t);

  perform pg_temp.qa006b_act(v_ma);
  select format('%s/%s/%s/%s/%s/%s/%s', x.is_current, x.can_confirm, x.confirm_until = v_cu, x.confirm_deadline_passed,
                x.offer ->> 'premium_max', jsonb_array_length(x.summary) > 0, x.refused_at is null)
    into v_t from public.get_request_public_context(reqA1) x;
  v_t := coalesce(v_t, '0 linhas') || ' ' || pg_temp.qa006b_val(format('select private.mediator_sees_request(%L)', reqA1))
      || ' ' || pg_temp.qa006b_val(format('select count(*) from public.profiles where id = %L', v_c1))
      || ' ' || pg_temp.qa006b_val(format('select status || ''/'' || (request_id = %L) from public.get_my_office_offer(%L)', reqA1, r1));
  perform pg_temp.qa006b_act(v_mb);
  v_t := v_t || ' MB:' || pg_temp.qa006b_val(format('select count(*) from public.get_request_public_context(%L)', reqA1))
      || ' ' || pg_temp.qa006b_val(format('select private.mediator_sees_request(%L)', reqA1))
      || ' ' || pg_temp.qa006b_val(format('select count(*) from public.requests where id = %L', reqA1))
      || ' ' || pg_temp.qa006b_val(format('select count(*) from public.profiles where id = %L', v_c1))
      || ' ' || pg_temp.qa006b_val(format('select status || ''/'' || coalesce(request_id::text, ''-'') from public.get_my_office_offer(%L)', r1));
  perform pg_temp.qa006b_act(v_c2);
  v_t := v_t || ' C2:' || pg_temp.qa006b_val(format('select count(*) from public.get_request_public_context(%L)', reqA1));
  perform pg_temp.qa006b_act(v_adm);
  v_t := v_t || ' ADM:' || pg_temp.qa006b_val(format('select count(*) from public.get_request_public_context(%L)', reqA1));
  v_out := v_out || pg_temp.qa006b_chk('E05', 'MA, MB, C2, ADM', 'A vê o pedido, o contexto e a cliente (concessão); B não vê nada e a sua oferta continua "enviada"',
    't/t/t/f/520.00/t/t true 1 escolhida/true MB:0 false 0 0 enviada/- C2:0 ADM:0', v_t);

  perform pg_temp.qa006b_act(v_c1);
  select format('%s/%s/%s/%s/%s/%s', x.status, x.choice_state, x.can_choose, x.choose_block,
                right(x.chosen_office_name, 1), x.chosen_request_id = reqA1)
    into v_t from public.get_my_public_request(r1) x;
  select v_t || ' ' || string_agg(format('%s:%s:%s', right(x.office_name, 1), x.status, coalesce(x.access, '-')), ','
                                  order by x.position)
    into v_t from public.list_my_public_request_offers(r1) x;
  v_t := v_t || ' ' || pg_temp.qa006b_val(format('select count(*) from public.get_request_public_context(%L)', reqA1));
  v_out := v_out || pg_temp.qa006b_chk('E06', 'C1', 'estado escolhido, à espera da confirmação; A escolhida com acesso ativo; contexto do pedido',
    'escolhido/a_confirmar/f/choice_pending/A/t A:escolhida:ativa,B:disponivel:-,G:disponivel:- 1', v_t);

  -- ---------------------------------------------------------------------------
  -- 6. Recusar (6.3, 005 2.5) e trocar com a decisão 3 (3.8)
  -- ---------------------------------------------------------------------------
  perform pg_temp.qa006b_act(v_mb);
  v_t := pg_temp.qa006b_err(format('select * from public.refuse_client_request(%L)', reqA1));
  perform pg_temp.qa006b_act(v_ma);
  select v_t || ' ' || x.replayed into v_t from public.refuse_client_request(reqA1) x;
  select v_t || ' ' || x.replayed into v_t from public.refuse_client_request(reqA1) x;
  v_t := v_t || ' ' || pg_temp.qa006b_err(format('select * from public.confirm_public_request_premium(%L, 500, null)', reqA1))
      || ' ' || pg_temp.qa006b_val(format('select count(*) from public.get_request_refusals(array[%L]::uuid[])', reqA1));
  reset role;
  v_t := v_t || ' ' || (select format('%s/%s/%s', count(*), max(object_type), bool_and(object_id = r1))
                        from public.notifications where recipient_id = v_c1 and kind = 'pedido_recusado')
      || ' ' || pg_temp.qa006b_err(format('update public.requests set stage = 2 where id = %L', reqA1));
  v_out := v_out || pg_temp.qa006b_chk('R01', 'MB, MA', 'só o escritório escolhido recusa; repetir; confirmar depois de recusar; sino à cliente; a etapa já não muda',
    'request_not_found/P0002 false true request_refused/55000 1 1/public_request/t request_refused/55000', v_t);

  perform pg_temp.qa006b_act(v_c1);
  select format('%s/%s/%s/%s', x.choice_state, x.can_choose, x.choose_block is null, x.refused_at is not null)
    into v_t from public.get_my_public_request(r1) x;
  select v_t || ' ' || format('%s/%s', x.status, x.added_via) into v_t
  from public.get_client_request_batch(bA1) x;
  v_t := v_t || ' ' || pg_temp.qa006b_val(format('select count(*) from public.get_request_refusals(array[%L]::uuid[])', reqA1));
  select i.id into v_item from public.request_items i where i.request_id = reqA1 order by i.position limit 1;
  v_t := v_t || ' ' || coalesce(pg_temp.qa006b_err(format('select * from public.save_item_answer(%L, ''x'')', v_item)), 'sem item');
  perform pg_temp.qa006b_act(v_mb);
  v_t := v_t || ' MB:' || pg_temp.qa006b_val(format('select count(*) from public.get_request_refusals(array[%L]::uuid[])', reqA1));
  v_out := v_out || pg_temp.qa006b_chk('R02', 'C1, MB', 'recusado: pode escolher outra; envio mostra recusado; respostas fechadas; B não vê a recusa',
    'recusado/t/t/t recusado/oferta 1 request_locked/P0001 MB:0', v_t);

  perform pg_temp.qa006b_act(v_c1);
  v_t := pg_temp.qa006b_err(format(v_tplc, kc2, oB1, v_ver, null));
  select v_t || ' ' || format('%s/%s/%s/%s/%s', right(x.office_name, 1), x.previous_office_id = v_a, x.previous_access,
                              x.reaccess, x.replayed),
         x.request_id
    into v_t, reqB1
  from public.choose_public_request_offer(kc2, oB1, v_ver, 'manter') x;
  reset role;
  v_t := v_t || ' ' || (select string_agg(status::text, ',') from public.consent_grants where client_id = v_c1 and office_id = v_a)
      || ' ' || (select format('%s/%s', count(*), count(*) filter (where superseded_at is null))
                 from public.public_request_choices where public_request_id = r1)
      || ' ' || (select count(*) from public.notifications where recipient_id = v_mb and kind = 'oferta_escolhida');
  perform pg_temp.qa006b_act(v_ma);
  select v_t || ' MA:' || format('%s/%s', x.is_current, x.can_confirm) into v_t
  from public.get_request_public_context(reqA1) x;
  v_t := v_t || ' ' || pg_temp.qa006b_err(format('select * from public.confirm_public_request_premium(%L, 500, null)', reqA1))
      || ' ' || pg_temp.qa006b_val(format('select status || ''/'' || coalesce(request_id::text, ''-'') from public.get_my_office_offer(%L)', r1));
  perform pg_temp.qa006b_act(v_mg);
  v_t := v_t || ' MG:' || pg_temp.qa006b_val(format('select status from public.get_my_office_offer(%L)', r1));
  v_out := v_out || pg_temp.qa006b_chk('E07', 'C1, MA, MG', 'trocar para B: decisão 3 obrigatória; "manter" deixa A com acesso; A passa a não escolhida; G continua enviada',
    'previous_access_required/22023 B/t/mantido/f/f ativa 2/1 1 MA:f/f choice_superseded/55000 nao_escolhida/- MG:enviada', v_t);

  -- ---------------------------------------------------------------------------
  -- 7. Confirmar o prémio firme (6.1, 6.2, 3.9)
  -- ---------------------------------------------------------------------------
  perform pg_temp.qa006b_act(v_ma);
  v_t := pg_temp.qa006b_err(format('select * from public.confirm_public_request_premium(%L, 500, null)', reqB1));
  perform pg_temp.qa006b_act(v_mb);
  v_t := v_t || ' ' || pg_temp.qa006b_err(format('select * from public.confirm_public_request_premium(%L, 0, null)', reqB1))
      || ' ' || pg_temp.qa006b_err(format('select * from public.confirm_public_request_premium(%L, 500.123, null)', reqB1))
      || ' ' || pg_temp.qa006b_err(format('select * from public.confirm_public_request_premium(%L, 590, null)', reqB1))
      || ' ' || pg_temp.qa006b_err(format('select * from public.confirm_public_request_premium(%L, 590, ''xpto'')', reqB1));
  select v_t || ' ' || format('%s/%s', x.can_confirm, x.confirm_deadline_passed) into v_t
  from public.get_request_public_context(reqB1) x;
  select v_t || ' ' || format('%s/%s/%s/%s/%s/%s', x.replayed, x.confirmed_premium, x.above_max_pct, x.over_threshold,
                              x.confirm_reason_label, x.can_confirm)
    into v_t from public.confirm_public_request_premium(reqB1, 590, 'agravamento_seguradora') x;
  select v_t || ' ' || x.replayed into v_t from public.confirm_public_request_premium(reqB1, 590.00, 'agravamento_seguradora') x;
  v_t := v_t || ' ' || pg_temp.qa006b_err(format('select * from public.confirm_public_request_premium(%L, 600, ''outro'')', reqB1))
      || ' ' || pg_temp.qa006b_err(format('select * from public.confirm_public_request_premium(%L, 500, null)', reqB1))
      || ' ' || pg_temp.qa006b_err(format('select * from public.refuse_client_request(%L)', reqB1))
      || ' ' || pg_temp.qa006b_val(format('select status || ''/'' || (request_id = %L) from public.get_my_office_offer(%L)', reqB1, r1));
  v_out := v_out || pg_temp.qa006b_chk('P01', 'MA, MB', 'só o escolhido confirma; prémio inválido; acima do máx. exige motivo da lista; 590 sobre 520 = 14% e aviso; repetir; outro valor; recusar depois',
    'request_not_found/P0002 invalid_premium/22023/premium invalid_premium/22023/premium reason_required/22023 invalid_input/22023/reason t/f f/590.00/14/t/Agravamento da seguradora/f true already_confirmed/55000 already_confirmed/55000 premium_confirmed/55000 escolhida/true', v_t);

  perform pg_temp.qa006b_act(v_c1);
  select format('%s/%s/%s/%s/%s/%s/%s', x.status, x.choice_state, x.choose_block, x.above_max_pct, x.over_threshold,
                x.closed_at is not null, x.confirm_reason)
    into v_t from public.get_my_public_request(r1) x;
  v_t := v_t || ' ' || pg_temp.qa006b_err(format(v_tplc, gen_random_uuid(), oG1, v_ver, 'manter'));
  reset role;
  v_t := v_t || ' ' || (select format('%s/%s', count(*), max(title)) from public.notifications
                        where recipient_id = v_c1 and kind = 'premio_confirmado');
  perform pg_temp.qa006b_act(v_mg);
  v_t := v_t || ' MG:' || pg_temp.qa006b_val(format('select status from public.get_my_office_offer(%L)', r1));
  v_out := v_out || pg_temp.qa006b_chk('P02', 'C1, MG', 'confirmado: a cliente vê o desvio, já não escolhe outra; sino com tipo e escritório; G passa a não escolhida',
    'confirmado/confirmado/choice_confirmed/14/t/t/agravamento_seguradora choice_confirmed/55000 1/Prémio confirmado: Automóvel, ' || v_tag || ' B MG:nao_escolhida', v_t);

  -- ---------------------------------------------------------------------------
  -- 8. Prazo de confirmação vencido e "retirar" (6.2, 3.8 decisão 3)
  -- ---------------------------------------------------------------------------
  perform pg_temp.qa006b_act(v_ma);
  select x.offer_id into oA3 from public.create_public_request_offer(gen_random_uuid(), r3, 'axa', null, 300, 400,
         array['rc'], 'fixa_150', 10, null) x;
  perform pg_temp.qa006b_act(v_mb);
  select x.offer_id into oB3 from public.create_public_request_offer(gen_random_uuid(), r3, 'allianz', null, 350, 400,
         array['rc', 'quebra_vidros'], 'fixa_150', 10, null) x;
  reset role;
  -- Oferta de H com a validade já passada (inserida como postgres)
  insert into public.public_request_offers (public_request_id, office_id, created_by, idempotency_key, fingerprint,
                                            office_district, asf_number, insurer, premium_min, premium_max, coverages,
                                            deductible, valid_days, valid_until, created_at)
  values (r3, v_h, v_mh, gen_random_uuid(), md5('h3'), 'braga', '407000006', 'ageas', 300, 350, '{rc}', 'fixa_150', 7,
          v_today - 1, now() - interval '8 days')
  returning id into oH3;
  perform pg_temp.qa006b_act(v_c2);
  select string_agg(format('%s:%s:%s', right(x.office_name, 1), x.status, x.can_choose), ',' order by right(x.office_name, 1))
    into v_t from public.list_my_public_request_offers(r3) x;
  v_t := v_t || ' ' || pg_temp.qa006b_err(format(v_tplc, gen_random_uuid(), oH3, v_ver, null));
  select x.request_id into reqA3 from public.choose_public_request_offer(gen_random_uuid(), oA3, v_ver, null) x;
  reset role;
  alter table public.public_request_choices disable trigger public_request_choices_guard;
  update public.public_request_choices set confirm_until = v_today - 1 where request_id = reqA3;
  alter table public.public_request_choices enable trigger public_request_choices_guard;
  perform pg_temp.qa006b_act(v_c2);
  select v_t || ' ' || format('%s/%s/%s', x.choice_state, x.can_choose, x.choose_block is null) into v_t
  from public.get_my_public_request(r3) x;
  perform pg_temp.qa006b_act(v_ma);
  select v_t || ' MA:' || format('%s/%s', x.confirm_deadline_passed, x.can_confirm) into v_t
  from public.get_request_public_context(reqA3) x;
  v_out := v_out || pg_temp.qa006b_chk('D01', 'C2, MA', 'oferta com validade passada não se escolhe; prazo de 3 dias úteis vencido: a cliente pode trocar, o escritório ainda pode confirmar',
    'A:disponivel:t,B:disponivel:t,H:expirada:f offer_not_available/55000 prazo_passado/t/t MA:t/t', v_t);

  perform pg_temp.qa006b_act(v_c2);
  select format('%s/%s/%s', right(x.office_name, 1), x.previous_access, x.previous_office_id = v_a), x.request_id
    into v_t, reqB3
  from public.choose_public_request_offer(gen_random_uuid(), oB3, v_ver, 'retirar') x;
  reset role;
  v_t := v_t || ' ' || (select string_agg(status::text || '/' || (withdrawn_at is not null), ',')
                        from public.consent_grants where client_id = v_c2 and office_id = v_a);
  perform pg_temp.qa006b_act(v_ma);
  v_t := v_t || ' MA:' || pg_temp.qa006b_val(format('select private.mediator_sees_request(%L)', reqA3))
      || ' ' || pg_temp.qa006b_val(format('select count(*) from public.get_request_public_context(%L)', reqA3))
      || ' ' || pg_temp.qa006b_err(format('select * from public.confirm_public_request_premium(%L, 350, null)', reqA3))
      || ' ' || pg_temp.qa006b_err(format('select * from public.refuse_client_request(%L)', reqA3))
      || ' ' || pg_temp.qa006b_val(format('select status from public.get_my_office_offer(%L)', r3));
  perform pg_temp.qa006b_act(v_c2);
  select v_t || ' C2:' || string_agg(format('%s:%s:%s:%s', right(x.office_name, 1), x.status, coalesce(x.access, '-'),
                                            x.access_withdrawn_at is not null), ',' order by right(x.office_name, 1))
    into v_t from public.list_my_public_request_offers(r3) x;
  v_out := v_out || pg_temp.qa006b_chk('D02', 'C2, MA', '"retirar": a concessão de A é retirada na mesma operação; A deixa de ver o pedido; a cliente vê "voltar a dar acesso"',
    'B/retirado/t retirada/true MA:false 0 request_not_found/P0002 request_not_found/P0002 nao_escolhida C2:A:substituida:retirada:t,B:escolhida:ativa:f,H:expirada:-:f', v_t);

  -- Retirar o acesso pela 001 depois de escolher
  perform pg_temp.qa006b_act(v_c2);
  v_t := pg_temp.qa006b_try(format($s$update public.consent_grants set status = 'retirada' where client_id = %L and office_id = %L and status = 'ativa'$s$, v_c2, v_b));
  select v_t || ' ' || format('%s/%s/%s/%s', x.status, x.choice_state, x.can_choose, x.closed_at is null) into v_t
  from public.get_my_public_request(r3) x;
  perform pg_temp.qa006b_act(v_mb);
  v_t := v_t || ' MB:' || pg_temp.qa006b_val(format('select status || ''/'' || coalesce(request_id::text, ''-'') from public.get_my_office_offer(%L)', r3))
      || ' ' || pg_temp.qa006b_val(format('select count(*) from public.get_request_public_context(%L)', reqB3))
      || ' ' || pg_temp.qa006b_err(format('select * from public.confirm_public_request_premium(%L, 350, null)', reqB3));
  v_out := v_out || pg_temp.qa006b_chk('D03', 'C2, MB', 'a cliente retira o acesso (001): o pedido volta a para_escolher (006b2, R2), acesso_retirado, pode escolher; B deixa de ver o pedido e não confirma',
    'ok para_escolher/acesso_retirado/t/t MB:escolhida/- 0 request_not_found/P0002', v_t);

  -- ---------------------------------------------------------------------------
  -- 9. Pedido expirado e cancelado
  -- ---------------------------------------------------------------------------
  reset role;
  insert into public.public_requests (ref, client_id, type_code, district, answers, summary, consent_version,
                                      idempotency_key, fingerprint, published_at, open_until)
  values (private.pr_new_ref(), v_c3, 'automovel', 'braga', v_auto, (select summary from public.public_requests where id = r1),
          v_pub, gen_random_uuid(), md5('c3'), now() - interval '25 days', now() - interval '20 days')
  returning id into r_exp;
  insert into public.public_request_offers (public_request_id, office_id, created_by, idempotency_key, fingerprint,
                                            office_district, asf_number, insurer, premium_min, premium_max, coverages,
                                            deductible, valid_days, valid_until, created_at)
  values (r_exp, v_a, v_ma, gen_random_uuid(), md5('ax'), 'braga', '407000001', 'axa', 300, 350, '{rc}', 'fixa_150', 30,
          v_today + 5, now() - interval '21 days')
  returning id into oAx;
  perform pg_temp.qa006b_act(v_c3);
  select format('%s/%s/%s', x.status, x.choose_block, x.closed_at is not null) into v_t from public.get_my_public_request(r_exp) x;
  select v_t || ' ' || format('%s/%s', x.status, x.can_choose) into v_t from public.list_my_public_request_offers(r_exp) x;
  v_t := v_t || ' ' || pg_temp.qa006b_err(format(v_tplc, gen_random_uuid(), oAx, v_ver, null));
  perform pg_temp.qa006b_act(v_ma);
  v_t := v_t || ' MA:' || pg_temp.qa006b_val(format('select status || ''/'' || can_edit from public.get_my_office_offer(%L)', r_exp))
      || ' ' || pg_temp.qa006b_err(format(v_tplu, gen_random_uuid(), oAx, 'axa', null, 300, 350, '{rc}', 'fixa_150', 30, null));
  v_out := v_out || pg_temp.qa006b_chk('X01', 'C3, MA', 'prazo de escolha passado: expirado, não escolhe; a oferta passa a não escolhida e não se altera',
    'expirado/closed/t disponivel/f offer_not_available/55000 MA:nao_escolhida/false offers_closed/55000', v_t);

  perform pg_temp.qa006b_act(v_c2);
  select x.public_request_id into r5 from public.publish_public_request(gen_random_uuid(), 'automovel', v_auto, v_pub) x;
  perform pg_temp.qa006b_act(v_mb);
  select x.offer_id into oB5 from public.create_public_request_offer(gen_random_uuid(), r5, 'axa', null, 300, 400,
         array['rc'], 'fixa_150', 10, null) x;
  perform pg_temp.qa006b_act(v_c2);
  perform 1 from public.cancel_public_request(r5);
  v_t := pg_temp.qa006b_err(format(v_tplc, gen_random_uuid(), oB5, v_ver, null));
  perform pg_temp.qa006b_act(v_mb);
  v_t := v_t || ' ' || pg_temp.qa006b_val(format('select status from public.get_my_office_offer(%L)', r5));
  perform pg_temp.qa006b_act(v_ma);
  v_t := v_t || ' ' || pg_temp.qa006b_err(format(v_tpl, gen_random_uuid(), r5, 'axa', null, 300, 400, '{rc}', 'fixa_150', 10, null));
  v_out := v_out || pg_temp.qa006b_chk('X02', 'C2, MB, MA', 'pedido cancelado com uma oferta: não escolhe, a oferta fica "cancelado", não aceita mais',
    'offer_not_available/55000 cancelado offers_closed/55000', v_t);

  -- ---------------------------------------------------------------------------
  -- 10. Bloquear pelo resumo (6.4, 6.5, story 9)
  -- ---------------------------------------------------------------------------
  perform pg_temp.qa006b_act(v_c1);
  select x.request_id into reqP from public.create_client_requests(gen_random_uuid(), array[v_a], array['pets'], null) x;

  -- Recusar um pedido normal da 005a (sino com objeto 'request')
  perform pg_temp.qa006b_act(v_ma);
  select x.replayed::text into v_t from public.refuse_client_request(reqP) x;
  reset role;
  v_t := v_t || ' ' || (select format('%s/%s', max(object_type), bool_and(object_id = reqP)) from public.notifications
                        where recipient_id = v_c1 and kind = 'pedido_recusado' and object_type = 'request');
  perform pg_temp.qa006b_act(v_ma);
  select x.request_id into v_item from public.create_requests(v_c1, jsonb_build_array(jsonb_build_object('type_code', 'vida',
    'items', (select jsonb_agg(jsonb_build_object('catalog_item_id', i.id) order by i.position)
              from public.insurance_type_items i where i.type_code = 'vida' and i.active))), false, null) x;
  v_t := v_t || ' ' || pg_temp.qa006b_err(format('select * from public.refuse_client_request(%L)', v_item));
  v_out := v_out || pg_temp.qa006b_chk('R03', 'MA', 'recusar um pedido normal (005a): sino ao pedido; pedido do mediador não se recusa',
    'false request/t invalid_input/22023/origin', v_t);

  -- C1 retira o acesso a A (001) e publica r2: A pode ver (P3 só exclui
  -- concessões ativas ou pendentes na publicação); B e F ficam excluídos
  perform pg_temp.qa006b_act(v_c1);
  perform pg_temp.qa006b_try(format($s$update public.consent_grants set status = 'retirada' where client_id = %L and office_id = %L and status = 'ativa'$s$, v_c1, v_a));
  select x.public_request_id into r2 from public.publish_public_request(gen_random_uuid(), 'automovel', v_auto2, v_pub) x;
  perform pg_temp.qa006b_act(v_ma);
  select x.offer_id into oA2 from public.create_public_request_offer(gen_random_uuid(), r2, 'axa', null, 440, 520,
         array['rc'], 'fixa_150', 10, null) x;
  perform pg_temp.qa006b_act(v_mg);
  select x.offer_id into oG2 from public.create_public_request_offer(gen_random_uuid(), r2, 'axa', null, 400, 500,
         array['rc'], 'fixa_150', 10, null) x;

  reset role;
  -- 006c1 (gate 2, D7 A): o bloqueio pelo resumo avisa a cliente "Uma oferta
  -- deixou de estar disponível" (sem escritório nem motivo); conta-se à parte
  select count(*) into v_n from public.notifications where recipient_id = v_c1
    and kind <> 'pedido_publico_oferta_indisponivel';
  select ref into v_ref2 from public.public_requests where id = r2;
  perform pg_temp.qa006b_act(v_ma);
  select x.block_id, format('%s/%s/%s', x.ref = v_ref2, x.type_name, x.replayed)
    into v_block, v_t from public.block_public_request_client(r2) x;
  select v_t || ' ' || format('%s/%s', x.block_id = v_block, x.replayed) into v_t from public.block_public_request_client(r2) x;
  v_t := v_t || ' ' || pg_temp.qa006b_err(format('select * from public.block_public_request_client(%L)', r1))
      || ' ' || pg_temp.qa006b_err(format('select * from public.block_public_request_client(%L)', gen_random_uuid()));
  perform pg_temp.qa006b_act(v_md);
  v_t := v_t || ' MD:' || pg_temp.qa006b_err(format('select * from public.block_public_request_client(%L)', r2));
  perform pg_temp.qa006b_act(v_c1);
  v_t := v_t || ' C1:' || pg_temp.qa006b_err(format('select * from public.block_public_request_client(%L)', r2));
  reset role;
  select count(*) into v_n2 from public.notifications where recipient_id = v_c1
    and kind <> 'pedido_publico_oferta_indisponivel';
  v_t := v_t || format(' sino=%s', v_n2 - v_n);
  if to_regclass('private.public_request_ops_config') is not null then
    v_t := v_t || ' ' || (select format('D7=%s/%s', count(*), bool_and(object_id = r2 and position('Automóvel' in title) > 0
                                                         and position('qa006b' in title || coalesce(body, '')) = 0))
                          from public.notifications where recipient_id = v_c1 and kind = 'pedido_publico_oferta_indisponivel');
  else
    v_t := v_t || ' D7=1/t';
  end if;
  v_out := v_out || pg_temp.qa006b_chk('B01', 'MA, MD, C1', 'bloquear pelo resumo (ref e tipo, sem quem é); repetir só pelo mesmo pedido; quem não vê não bloqueia; sem notificação (com a 006c1: 1 aviso D7 neutro, sem escritório)',
    't/Automóvel/f t/t request_not_found/P0002 request_not_found/P0002 MD:request_not_found/P0002 C1:not_authorized/42501 sino=0 D7=1/t', v_t);

  perform pg_temp.qa006b_act(v_c1);
  select x.public_request_id into r4 from public.publish_public_request(gen_random_uuid(), 'automovel', v_auto, v_pub) x;
  perform pg_temp.qa006b_act(v_ma);
  v_t := pg_temp.qa006b_val(format('select count(*) from public.list_public_requests(''automovel'') where public_request_id in (%L, %L)', r2, r4))
      || ' ' || pg_temp.qa006b_val(format('select count(*) from public.get_public_request_summary(%L) where outcome = ''ok''', r2))
      || ' ' || pg_temp.qa006b_val(format('select count(*) from public.get_my_office_offer(%L)', r2))
      || ' ' || pg_temp.qa006b_val(format('select count(*) || '':'' || bool_or(public_request_id = %L) || '':'' || bool_or(public_request_id = %L) from public.my_office_offer_ids(array[%L, %L, %L]::uuid[])', r1, r2, r1, r2, r3))
      || ' ' || pg_temp.qa006b_val(format('select count(*) || '':'' || coalesce(string_agg((public_request_id = %L) || ''/'' || status, '',''), ''-'') from public.list_my_office_offers(200) where public_request_id in (%L, %L)', r1, r1, r2))
      || ' ' || pg_temp.qa006b_err(format(v_tplu, gen_random_uuid(), oA2, 'axa', null, 440, 500, '{rc}', 'fixa_150', 10, null))
      || ' ' || pg_temp.qa006b_err(format(v_tpl, gen_random_uuid(), r4, 'axa', null, 300, 400, '{rc}', 'fixa_150', 10, null))
      || ' ' || pg_temp.qa006b_val('select count(*) || '':'' || string_agg(type_name, '','') from public.list_public_request_blocks()');
  perform pg_temp.qa006b_act(v_mg);
  v_t := v_t || ' MG:' || pg_temp.qa006b_val(format('select count(*) from public.list_public_requests(''automovel'') where public_request_id in (%L, %L)', r2, r4))
      || ' ' || pg_temp.qa006b_val(format('select status from public.get_my_office_offer(%L)', r2))
      || ' ' || pg_temp.qa006b_val('select count(*) from public.list_public_request_blocks()');
  -- 006b2 (BUG-2): a oferta de A em r1 foi escolhida (relação nominal) e fica;
  -- a de r2 (não escolhida) fica escondida.
  v_out := v_out || pg_temp.qa006b_chk('B02', 'MA, MG', 'A deixa de ver todos os pedidos públicos dessa pessoa (incluindo novos) e as ofertas não escolhidas a ela; a escolhida (r1) fica; G não é afetado',
    '0 0 0 2:true:false 1:true/nao_escolhida offer_not_found/P0002 offers_closed/55000 1:Automóvel MG:2 enviada 0', v_t);

  -- Depois a cliente volta a dar acesso a A (convite aceite; inserido como
  -- postgres): A continua sem ver os seus pedidos públicos (bloqueio).
  reset role;
  insert into public.consent_grants (client_id, office_id, status, consent_version, created_by)
  values (v_c1, v_a, 'ativa', v_ver, v_ma);
  perform pg_temp.qa006b_act(v_c1);
  select string_agg(format('%s:%s:%s:%s:%s', right(x.office_name, 1), x.status, x.can_choose,
                           coalesce(x.premium_min::text, '-'), coalesce(x.insurer, '-')), ',' order by right(x.office_name, 1))
    into v_t from public.list_my_public_request_offers(r2) x;
  v_t := v_t || ' ' || pg_temp.qa006b_err(format(v_tplc, gen_random_uuid(), oA2, v_ver, null))
      || ' ' || pg_temp.qa006b_err(format('select * from public.create_client_requests(%L, array[%L]::uuid[], array[''acidentes_pessoais''], null)', gen_random_uuid(), v_a))
      || ' ' || pg_temp.qa006b_val(format('select selectable || ''/'' || unavailable_reason from public.client_request_offices() where office_id = %L', v_a))
      || ' ' || pg_temp.qa006b_val(format('select selectable || ''/'' || coalesce(unavailable_reason, ''-'') from public.client_request_offices() where office_id = %L', v_b))
      || ' ' || pg_temp.qa006b_val('select count(*) from public.list_public_request_blocks()');
  perform pg_temp.qa006b_act(v_adm);
  v_t := v_t || ' ADM:' || pg_temp.qa006b_val('select count(*) from public.list_public_request_blocks()')
      || ' ' || pg_temp.qa006b_err(format('select * from public.block_public_request_client(%L)', r2));
  v_out := v_out || pg_temp.qa006b_chk('B03', 'C1, ADM', 'a cliente vê a oferta de A "indisponível" sem valores nem motivo; não a escolhe; "Novo pedido" a A recusado (005a)',
    'A:indisponivel:f:-:-,G:disponivel:t:400.00:axa offer_not_available/55000 office_not_accepting/42501/' || v_a || ' false/not_accepting true/- 0 ADM:0 not_authorized/42501', v_t);

  perform pg_temp.qa006b_act(v_mb);
  v_t := pg_temp.qa006b_err(format('select * from public.unblock_public_request_client(%L)', v_block));
  perform pg_temp.qa006b_act(v_ma);
  select v_t || ' ' || x.replayed into v_t from public.unblock_public_request_client(v_block) x;
  select v_t || ' ' || x.replayed into v_t from public.unblock_public_request_client(v_block) x;
  v_t := v_t || ' ' || pg_temp.qa006b_val(format('select count(*) from public.list_public_requests(''automovel'') where public_request_id in (%L, %L)', r2, r4))
      || ' ' || pg_temp.qa006b_val('select count(*) from public.list_public_request_blocks()');
  perform pg_temp.qa006b_act(v_c1);
  v_t := v_t || ' C1:' || pg_temp.qa006b_val(format('select status from public.list_my_public_request_offers(%L) where office_id = %L', r2, v_a));
  reset role;
  v_t := v_t || ' ' || (select string_agg(action || '=' || n, ',' order by action) from (
           select action, count(*) n from public.public_request_offer_audit
           where action in ('client_blocked', 'client_unblocked') and office_id = v_a group by action) z);
  v_out := v_out || pg_temp.qa006b_chk('B04', 'MB, MA, C1', 'desbloquear: só o próprio escritório; repetir; A volta a ver; a oferta volta a disponível; auditoria',
    'block_not_found/P0002 false true 2 0 C1:disponivel client_blocked=1,client_unblocked=1', v_t);

  -- Voltar a dar acesso ao escolher (3.7 variante) e prémio dentro do intervalo
  perform pg_temp.qa006b_act(v_c1);
  perform 1 from public.consent_grants where client_id = v_c1 and office_id = v_a;
  v_t := pg_temp.qa006b_try(format($s$update public.consent_grants set status = 'retirada' where client_id = %L and office_id = %L and status = 'ativa'$s$, v_c1, v_a));
  select v_t || ' ' || format('%s:%s', x.access, x.access_withdrawn_at is not null) into v_t
  from public.list_my_public_request_offers(r2) x where x.office_id = v_a;
  select v_t || ' ' || format('%s/%s/%s', x.reaccess, x.previous_access is null, x.replayed), x.request_id
    into v_t, reqA2
  from public.choose_public_request_offer(gen_random_uuid(), oA2, v_ver, null) x;
  perform pg_temp.qa006b_act(v_ma);
  select v_t || ' ' || format('%s/%s/%s/%s', x.confirmed_premium, x.confirm_reason is null, x.above_max_pct is null, x.over_threshold)
    into v_t from public.confirm_public_request_premium(reqA2, 450, 'outro') x;
  v_out := v_out || pg_temp.qa006b_chk('E08', 'C1, MA', 'oferta de um escritório com acesso retirado: escolher volta a dar acesso; prémio dentro do intervalo ignora o motivo',
    'ok retirada:t t/t/f 450.00/t/t/f', v_t);

  -- ---------------------------------------------------------------------------
  -- 11. Guardas, notificações e auditoria (como postgres)
  -- ---------------------------------------------------------------------------
  reset role;
  v_t := pg_temp.qa006b_try(format('update public.public_request_offers set office_id = %L where id = %L', v_b, oA1))
      || ' | ' || pg_temp.qa006b_try(format('update public.public_request_offers set note = null, edited_at = now() where id = %L', oA1))
      || ' | ' || pg_temp.qa006b_try(format('delete from public.public_request_offers where id = %L', oG1))
      || ' | ' || pg_temp.qa006b_try(format('update public.public_request_choices set office_id = %L where request_id = %L', v_g, reqB1))
      || ' | ' || pg_temp.qa006b_try(format('update public.public_request_choices set confirmed_premium = 1 where request_id = %L', reqB1))
      || ' | ' || pg_temp.qa006b_try(format('delete from public.public_request_choices where request_id = %L', reqB1))
      || ' | ' || pg_temp.qa006b_try(format('delete from public.request_refusals where request_id = %L', reqA1))
      || ' | ' || pg_temp.qa006b_try(format('update public.office_client_blocks set unblocked_at = now() where id = %L', v_block))
      || ' | ' || pg_temp.qa006b_try(format('delete from public.office_client_blocks where id = %L', v_block))
      || ' | ' || pg_temp.qa006b_try('delete from public.public_request_offer_audit');
  v_out := v_out || pg_temp.qa006b_chk('T01', 'postgres', 'oferta: dono fixo, 1 alteração, sem DELETE; escolha e prémio imutáveis; recusa, bloqueio e auditoria são histórico',
    'A oferta não muda de dono | A oferta só se altera uma vez | A oferta não se apaga | A escolha não muda | O prémio confirmado não se altera | A escolha não se apaga | A auditoria só aceita INSERT | O bloqueio só se desfaz uma vez | O bloqueio não se apaga | A auditoria só aceita INSERT', v_t);

  select format('%s|%s|%s', string_agg(distinct kind, ',' order by kind),
                count(*) filter (where body is not null
                                   or title like '%' || v_tag || ' C%' or title like '%' || v_tag || ' M%'
                                   or title like '%@%' or replace(title, v_tag, '') ~ '[0-9]{3}'),
                count(*) filter (where kind in ('oferta_nova', 'premio_confirmado', 'pedido_recusado')
                                   and recipient_id not in (v_c1, v_c2, v_c3)))
    into v_t
  from public.notifications
  where kind in ('oferta_nova', 'oferta_escolhida', 'premio_confirmado', 'pedido_recusado')
    and recipient_id in (v_ma, v_ma2, v_mb, v_md, v_me, v_mf, v_mg, v_mh, v_c1, v_c2, v_c3, v_c4, v_adm);
  v_out := v_out || pg_temp.qa006b_chk('N01', 'servidor', 'sino da 006b: 4 tipos, sem corpo, sem nome/email de clientes ou mediadores, sem valores; os da cliente só a clientes',
    'oferta_escolhida,oferta_nova,pedido_recusado,premio_confirmado|0|0', v_t);

  select string_agg(action || '=' || n, ',' order by action) into v_t from (
    select action, count(*) n from public.public_request_offer_audit
    where office_id in (v_a, v_b, v_d, v_e, v_f, v_g, v_h) group by action) z;
  v_out := v_out || pg_temp.qa006b_chk('N02', 'servidor', 'auditoria: uma linha por ação feita pelas RPCs',
    'client_blocked=1,client_unblocked=1,offer_chosen=5,offer_created=8,offer_edited=1,premium_confirmed=2,request_refused=2', v_t);

  -- ---------------------------------------------------------------------------
  -- 12. Estrutura (RLS, políticas, privilégios, overloads, search_path, anon)
  -- ---------------------------------------------------------------------------
  select format('rls=%s pol=%s priv_app=%s',
                (select count(*) filter (where c.relrowsecurity) || '/' || count(*) from pg_class c
                  where c.oid in ('public.public_request_offers'::regclass, 'public.public_request_choices'::regclass,
                                  'public.request_refusals'::regclass, 'public.office_client_blocks'::regclass,
                                  'public.public_request_offer_audit'::regclass, 'public.public_holidays'::regclass)),
                (select count(*) from pg_policies p where p.schemaname = 'public'
                  and p.tablename in ('public_request_offers', 'public_request_choices', 'request_refusals',
                                      'office_client_blocks', 'public_request_offer_audit', 'public_holidays')),
                (select count(*) from
                   unnest(array['public_request_offers', 'public_request_choices', 'request_refusals',
                                'office_client_blocks', 'public_request_offer_audit', 'public_holidays']) t,
                   unnest(array['select', 'insert', 'update', 'delete']) pr
                 where has_table_privilege('authenticated', 'public.' || t, pr)
                    or has_table_privilege('anon', 'public.' || t, pr)))
    into v_t;
  v_out := v_out || pg_temp.qa006b_chk('Z01', 'servidor', 'RLS nas 6 tabelas novas, sem políticas, sem privilégios para a app',
    'rls=6/6 pol=0 priv_app=0', v_t);

  select format('rpcs=%s overloads=%s definer_sem_path=%s anon_exec=%s auth_exec=%s auth_exec_private=%s',
                count(*), count(*) filter (where z.n > 1), sum(z.nopath), sum(z.anon), sum(z.auth),
                (select count(*) from pg_proc p join pg_namespace n on n.oid = p.pronamespace
                  where n.nspname = 'private' and (p.proname like 'offer\_%' or p.proname like 'pr\_%')
                    and (has_function_privilege('authenticated', p.oid, 'execute')
                         or has_function_privilege('anon', p.oid, 'execute'))))
    into v_t
  from (select p.proname, count(*) n,
               count(*) filter (where not p.prosecdef or not coalesce('search_path=""' = any (p.proconfig), false)) nopath,
               count(*) filter (where has_function_privilege('anon', p.oid, 'execute')) anon,
               count(*) filter (where has_function_privilege('authenticated', p.oid, 'execute')) auth
        from pg_proc p join pg_namespace n on n.oid = p.pronamespace
        where n.nspname = 'public'
          and p.proname in ('get_offer_catalog', 'create_public_request_offer', 'update_public_request_offer',
                            'get_my_office_offer', 'list_my_office_offers', 'my_office_offer_ids',
                            'list_my_public_request_offers', 'choose_public_request_offer',
                            'get_request_public_context', 'confirm_public_request_premium', 'refuse_client_request',
                            'get_request_refusals', 'block_public_request_client', 'list_public_request_blocks',
                            'unblock_public_request_client', 'get_my_public_request', 'list_my_public_requests')
        group by p.proname) z;
  v_out := v_out || pg_temp.qa006b_chk('Z02', 'servidor', '17 RPCs, 1 overload, SECURITY DEFINER com search_path vazio, anon sem EXECUTE, auxiliares fechadas',
    'rpcs=17 overloads=0 definer_sem_path=0 anon_exec=0 auth_exec=17 auth_exec_private=0', v_t);

  select format('%s/%s',
                (select count(*) from pg_proc p join pg_namespace n on n.oid = p.pronamespace
                  where n.nspname = 'public'
                    and p.proname in ('create_public_request_offer', 'update_public_request_offer', 'get_my_office_offer',
                                      'list_my_office_offers', 'my_office_offer_ids', 'get_request_public_context',
                                      'confirm_public_request_premium', 'refuse_client_request', 'get_request_refusals',
                                      'block_public_request_client', 'list_public_request_blocks',
                                      'unblock_public_request_client')
                    and exists (select 1 from unnest(p.proargnames) a
                                where a ~ '^(client|email|full_name|phone|nif|name$)')),
                (select count(*) from pg_proc p join pg_namespace n on n.oid = p.pronamespace
                  where n.nspname = 'public' and p.prosecdef
                    and (p.proname like 'trg\_%offer%' or p.proname like 'trg\_%choices%' or p.proname like 'trg\_%blocks%'
                         or p.proname like 'trg\_requests\_refused%')
                    and (has_function_privilege('authenticated', p.oid, 'execute')
                         or has_function_privilege('anon', p.oid, 'execute'))))
    into v_t;
  v_out := v_out || pg_temp.qa006b_chk('Z03', 'servidor', 'nenhuma saída do mediador tem colunas do cliente; triggers sem EXECUTE para a app',
    '0/0', v_t);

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
    message = format(E'QA 006b: %s PASS, %s FAIL (de %s linhas). Erro propositado: ROLLBACK feito, nada ficou gravado.\n%s',
                     v_pass, v_fail, cardinality(v_out), array_to_string(v_out, E'\n'));
end
$qa$;
