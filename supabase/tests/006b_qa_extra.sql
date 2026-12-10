-- =============================================================================
-- QA 006b Ofertas, escolha, prémio firme, Recusar e Bloquear: casos extra do QA
-- (tarefa 5 de docs/features/006-pedido-publico/04-plan-006b.md)
-- Ficheiro : supabase/tests/006b_qa_extra.sql
-- Data     : 2026-12-06
-- Spec     : docs/features/006-pedido-publico/02-spec.md (stories 3.4-3.9,
--            5.6-5.10, 6, 7.3 e a matriz da story 9); completa
--            supabase/tests/006b_isolation_matrix.sql (não repete os casos dela)
-- Requer   : 001 a 006a2, 20261206120000_006b_offers,
--            20261206140000_006b2_qa_fixes (correções do BUG-2, R2, R3, R4/R5)
--            e 20261207140000_006b4_contact_filter (R4 em parte e R5, 07/12:
--            casos Q08e, Q08f e a Q08d nova).
--
-- COMO CORRER (lead; SQL Editor do Supabase ou API de gestão, como postgres)
--   Colar o ficheiro inteiro e correr. TERMINA SEMPRE EM ERRO, de propósito: o
--   erro é o relatório ("QA 006b extra: N PASS, N FAIL, N RISCO ...") e faz o
--   ROLLBACK de tudo (utilizadores, escritórios, adesões, pedidos públicos,
--   ofertas, escolhas, concessões, pedidos, recusas, bloqueios, notificações,
--   auditoria, o tipo Automóvel desativado por instantes em Q03 e as
--   auxiliares pg_temp.qa6bx_*).
--   Auth real: o email é único em auth.users; os emails levam uma etiqueta
--   aleatória (qa6bx-xxxxxxxxxx-...@example.invalid), por isso não colidem com
--   a matriz nem com corridas anteriores.
--
-- COMO SIMULA (igual à matriz 006b)
--   set local role authenticated|anon + request.jwt.claims e
--   request.jwt.claim.sub. now() não anda dentro da transação: o prazo de
--   confirmação vencido acerta-se como postgres com o trigger de guarda
--   desligado SÓ nesse UPDATE (desfeito pelo ROLLBACK).
--
-- Linhas
--   PASS  o comportamento é o da spec/contrato.
--   FAIL  diverge da spec (bug; ver 05-qa-006b.md).
--   RISCO o comportamento é o descrito em "esperado" e fica para decisão (não
--         é bug pela letra da spec; ver os riscos do 05-qa-006b.md).
--
-- Esperado depois da 006b4: "QA 006b extra: 20 PASS, 0 FAIL, 2 RISCO (de
-- 22 linhas)". RISCO: Q11 (R1, aceite pelo lead) e Q08d (contornos aceites).
-- Com a 006b2 mas sem a 006b4: 18 PASS, 3 FAIL (Q08e, Q08f e Q08d), 1 RISCO
-- (é esse o sinal de que falta aplicar a 006b4).
--
-- O que acrescenta à matriz
--   Q01  bloquear pelo resumo quando a pessoa já é conhecida pelo nome: a
--        oferta "Escolhida" continua em "As minhas ofertas", em "A sua
--        oferta" e em my_office_offer_ids (BUG-2, corrigido na 006b2)
--   Q02  bloquear: o 2.º pedido da mesma pessoa responde como um pedido
--        que não se vê (sem oráculo)
--   Q03  escolha atómica com falha a meio (decisão 3 "retirar"): nada fica
--   Q04  "retirar" na escolha: auditoria da 001, o escritório deixa de ver
--        a ficha; repetir depois = a mesma linha; mesma chave com "manter"
--   Q05  Recusar é final e o acesso mantém-se (concessão, ficha, pedido)
--   Q06  prémio: ceil e limiar de 10% nas fronteiras (572,00; 520,01; 572,01)
--   Q07  dias úteis: Natal, passagem de 2027 para 2028, feriados de 2028
--        (R3, 006b2)
--   Q08  filtro de contactos: variantes apanhadas; NFKC, "procure-nos" e
--        telefones internacionais (R4, 006b2); valores que não são telefone
--        (R5, 006b2); telefone com pontos, 351 sem "+", carateres invisíveis
--        (Q08e, 006b4); valores redondos sem € e outros números que não são
--        telefone (Q08f, 006b4); contornos aceites (Q08d, RISCO)
--   Q09  admin e outro escritório nas RPCs novas: 0 linhas / recusado
--   Q10  escritório que desliga a adesão: a oferta continua escolhível (4.3);
--        suspenso: "indisponível" e não se escolhe
--   Q11  os outros escritórios percebem que houve escolha (RISCO)
--   Q12  prémio confirmado e acesso retirado (3.9): o pedido volta a
--        para_escolher e B volta a "Enviada" (R2, 006b2); escolher B depois
--   Q15  acesso retirado a uma escolha não confirmada: para_escolher e
--        cancelar é aceite (consequência do R2)
--   Q13  bloqueio sem concessão: o "Novo pedido" (005a) responde como sem
--        acesso (não revela o bloqueio)
--   Q14  sino da 006b sem nomes, emails nem valores (todas as linhas do script)
-- =============================================================================

do $qa$
declare
  v_tag   text := 'qa6bx-' || substr(replace(gen_random_uuid()::text, '-', ''), 1, 10);
  v_ver   text;
  v_pub   text;
  v_terms text;
  v_today date;
  v_a uuid := gen_random_uuid();  v_b uuid := gen_random_uuid();  v_g uuid := gen_random_uuid();
  v_h uuid := gen_random_uuid();
  v_ma uuid := gen_random_uuid(); v_mb uuid := gen_random_uuid(); v_mg uuid := gen_random_uuid();
  v_mh uuid := gen_random_uuid();
  v_c1 uuid := gen_random_uuid(); v_c2 uuid := gen_random_uuid(); v_c3 uuid := gen_random_uuid();
  v_c4 uuid := gen_random_uuid(); v_c5 uuid := gen_random_uuid();
  v_adm uuid := gen_random_uuid();
  v_auto  jsonb := '{"district":"braga","age":"30_39","licence_years":"10_mais","vehicle":"mitsubishi_eclipse_cross","plate_year":"2019_2020","fuel":"hibrido","use":"particular","garage":"sim","claims":"nenhum","cover":"danos_proprios","renewal_month":"mar"}';
  v_auto2 jsonb := '{"district":"braga","age":"40_49","licence_years":"5_9","vehicle":"renault_clio","plate_year":"2015_2016","fuel":"gasoleo","use":"particular","garage":"nao","claims":"um","cover":"rc"}';
  v_tplc  text := 'select * from public.choose_public_request_offer(%L::uuid, %L::uuid, %L, %L)';
  rA uuid; rB uuid; r2 uuid; r2b uuid; r3 uuid; r3b uuid; r3c uuid;
  oAa uuid; oAb uuid; oA2 uuid; oB2 uuid; oG2 uuid; oH2b uuid;
  oG3 uuid; oG3b uuid; oB3b uuid; oG3c uuid; oB3c uuid;
  reqAb uuid; reqA2 uuid; reqB2 uuid; reqG3 uuid; reqG3b uuid; reqG3c uuid;
  k uuid;
  v_blk uuid;
  v_out   text[] := '{}';
  v_t     text;
  v_t6    text;
  v_n     int;
  v_n2    int;
  v_pass  int; v_fail int; v_risk int;
begin
  -- ---------------------------------------------------------------------------
  -- 0. Auxiliares temporárias (desaparecem no ROLLBACK)
  -- ---------------------------------------------------------------------------
  execute $f$
    create function pg_temp.qa6bx_act(p_uid uuid) returns void language plpgsql as $b$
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
    create function pg_temp.qa6bx_err(p_sql text) returns text language plpgsql as $b$
    declare v_d text;
    begin
      execute p_sql;
      return 'ok';
    exception when others then
      get stacked diagnostics v_d = pg_exception_detail;
      return sqlerrm || '/' || sqlstate || coalesce('/' || nullif(v_d, ''), '');
    end $b$ $f$;
  execute $f$
    create function pg_temp.qa6bx_val(p_sql text) returns text language plpgsql as $b$
    declare v text;
    begin
      execute p_sql into v;
      return coalesce(v, 'null');
    exception when others then
      return 'ERR:' || sqlerrm;
    end $b$ $f$;
  execute $f$
    create function pg_temp.qa6bx_chk(p_id text, p_who text, p_desc text, p_exp text, p_got text) returns text
    language sql as $b$
      select format('%s | %s | %s | %s | esperado: %s | obtido: %s',
                    case when p_exp = p_got then 'PASS' else 'FAIL' end, p_id, p_who, p_desc, p_exp, p_got)
    $b$ $f$;
  -- RISCO: o comportamento é o descrito (p_exp); a linha fica para decisão.
  execute $f$
    create function pg_temp.qa6bx_risk(p_id text, p_who text, p_desc text, p_exp text, p_got text) returns text
    language sql as $b$
      select format('%s | %s | %s | %s | esperado: %s | obtido: %s',
                    case when p_exp = p_got then 'RISCO' else 'FAIL' end, p_id, p_who, p_desc, p_exp, p_got)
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

  insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at,
                          raw_app_meta_data, raw_user_meta_data, created_at, updated_at, is_sso_user, is_anonymous,
                          last_sign_in_at)
  select u.id, '00000000-0000-0000-0000-000000000000'::uuid, 'authenticated', 'authenticated',
         v_tag || '-' || u.k || '@example.invalid', '', now(),
         '{"provider":"email","providers":["email"]}'::jsonb, '{}'::jsonb, now(), now(), false, false, now()
  from (values (v_ma, 'ma'), (v_mb, 'mb'), (v_mg, 'mg'), (v_mh, 'mh'),
               (v_c1, 'c1'), (v_c2, 'c2'), (v_c3, 'c3'), (v_c4, 'c4'), (v_c5, 'c5'),
               (v_adm, 'adm')) as u(id, k);
  insert into public.profiles (id, role, full_name, email)
  select u.id, u.r::public.app_role, v_tag || ' Nome ' || upper(u.k), v_tag || '-' || u.k || '@example.invalid'
  from (values (v_ma, 'ma', 'mediador'), (v_mb, 'mb', 'mediador'), (v_mg, 'mg', 'mediador'),
               (v_mh, 'mh', 'mediador'), (v_c1, 'c1', 'cliente'), (v_c2, 'c2', 'cliente'),
               (v_c3, 'c3', 'cliente'), (v_c4, 'c4', 'cliente'), (v_c5, 'c5', 'cliente'),
               (v_adm, 'adm', 'admin')) as u(id, k, r);
  insert into public.offices (id, name) values
    (v_a, v_tag || ' A'), (v_b, v_tag || ' B'), (v_g, v_tag || ' G'), (v_h, v_tag || ' H');
  insert into public.office_members (user_id, office_id) values
    (v_ma, v_a), (v_mb, v_b), (v_mg, v_g), (v_mh, v_h);

  perform pg_temp.qa6bx_act(v_ma);
  perform 1 from public.save_office_public_settings('braga', '417000001', array['automovel'], array['braga'], v_terms);
  perform pg_temp.qa6bx_act(v_mb);
  perform 1 from public.save_office_public_settings('braga', '417000002', array['automovel'], array['braga'], v_terms);
  perform pg_temp.qa6bx_act(v_mg);
  perform 1 from public.save_office_public_settings('braga', '417000003', array['automovel'], array['braga'], v_terms);
  perform pg_temp.qa6bx_act(v_mh);
  perform 1 from public.save_office_public_settings('braga', '417000004', array['automovel'], array['braga'], v_terms);

  -- C1: dois pedidos (rA, rB) antes de qualquer concessão; C2: r2; C3: r3
  perform pg_temp.qa6bx_act(v_c1);
  select x.public_request_id into rA from public.publish_public_request(gen_random_uuid(), 'automovel', v_auto, v_pub) x;
  select x.public_request_id into rB from public.publish_public_request(gen_random_uuid(), 'automovel', v_auto2, v_pub) x;
  perform pg_temp.qa6bx_act(v_c2);
  select x.public_request_id into r2 from public.publish_public_request(gen_random_uuid(), 'automovel', v_auto, v_pub) x;
  perform pg_temp.qa6bx_act(v_c3);
  select x.public_request_id into r3 from public.publish_public_request(gen_random_uuid(), 'automovel', v_auto2, v_pub) x;
  -- C4 e C5: um pedido cada (Q06, Q11, Q12), publicados antes de qualquer concessão (P3)
  perform pg_temp.qa6bx_act(v_c4);
  select x.public_request_id into r3b from public.publish_public_request(gen_random_uuid(), 'automovel', v_auto, v_pub) x;
  perform pg_temp.qa6bx_act(v_c5);
  select x.public_request_id into r3c from public.publish_public_request(gen_random_uuid(), 'automovel', v_auto2, v_pub) x;

  -- ---------------------------------------------------------------------------
  -- Q01/Q02. Bloquear pelo resumo quando o escritório já conhece a pessoa
  --   A dá oferta em rA e em rB (as duas de C1, anónimas para A). C1 escolhe
  --   a de A em rB: A recebe a concessão e passa a ver C1 com nome. rA foi
  --   publicado antes (P3 fixo na publicação): A continua a vê-lo. A bloqueia
  --   "quem publicou rA" sem saber quem é.
  -- ---------------------------------------------------------------------------
  perform pg_temp.qa6bx_act(v_ma);
  select x.offer_id into oAa from public.create_public_request_offer(gen_random_uuid(), rA, 'fidelidade', null, 400, 500,
         array['rc'], 'fixa_300', 15, null) x;
  select x.offer_id into oAb from public.create_public_request_offer(gen_random_uuid(), rB, 'fidelidade', null, 300, 400,
         array['rc'], 'fixa_300', 15, null) x;
  perform pg_temp.qa6bx_act(v_c1);
  select x.request_id into reqAb from public.choose_public_request_offer(gen_random_uuid(), oAb, v_ver, null) x;
  perform pg_temp.qa6bx_act(v_ma);
  select format('antes=%s/%s vê_rA=%s ficha=%s', count(*), string_agg(x.status, ',' order by x.status),
                (select count(*) from public.list_public_requests(null, null, 50, 0) l where l.public_request_id = rA),
                pg_temp.qa6bx_val(format('select private.mediator_sees_client(%L)', v_c1)))
    into v_t from public.list_my_office_offers(25, 0) x;
  perform 1 from public.block_public_request_client(rA);
  select v_t || format(' depois=%s/%s ctx=%s', count(*), coalesce(string_agg(x.status, ',' order by x.status), '-'),
                       (select count(*) from public.get_request_public_context(reqAb)))
    into v_t from public.list_my_office_offers(25, 0) x;
  v_t := v_t || ' oferta_rB=' || pg_temp.qa6bx_val(format('select count(*) from public.get_my_office_offer(%L)', rB))
      || ' ids=' || pg_temp.qa6bx_val(format('select count(*) || '':'' || bool_and(public_request_id = %L) from public.my_office_offer_ids(array[%L, %L]::uuid[])', rB, rA, rB));
  -- Esperado pela 6.4 ("não revela a identidade") com a decisão do lead
  -- (BUG-2, opção A): bloquear rA não muda nada no que A já sabe de C1 (a
  -- oferta escolhida em rB fica em As minhas ofertas, em A sua oferta e em
  -- my_office_offer_ids). A oferta de rA, o pedido bloqueado, sai.
  v_out := v_out || pg_temp.qa6bx_chk('Q01', 'MA',
    '6.4: bloquear pelo resumo não pode revelar quem é; com C1 já conhecido (escolheu A em rB), a oferta Escolhida de rB continua visível em todas as leituras; só sai a de rA',
    'antes=2/enviada,escolhida vê_rA=1 ficha=true depois=1/escolhida ctx=1 oferta_rB=1 ids=1:true', v_t);

  v_t := pg_temp.qa6bx_err(format('select * from public.block_public_request_client(%L)', rB))
      || ' ' || pg_temp.qa6bx_err(format('select * from public.block_public_request_client(%L)', gen_random_uuid()));
  v_out := v_out || pg_temp.qa6bx_chk('Q02', 'MA',
    'bloquear outro pedido da mesma pessoa responde igual a um pedido que não se vê (sem oráculo)',
    'request_not_found/P0002 request_not_found/P0002', v_t);

  -- ---------------------------------------------------------------------------
  -- Q05. Recusar é final e o acesso mantém-se (6.3, 005 2.5)
  -- ---------------------------------------------------------------------------
  perform pg_temp.qa6bx_act(v_ma);
  perform 1 from public.refuse_client_request(reqAb);
  select format('replay=%s', x.replayed) into v_t from public.refuse_client_request(reqAb) x;
  v_t := v_t || ' vê_pedido=' || pg_temp.qa6bx_val(format('select private.mediator_sees_request(%L)', reqAb))
      || ' ficha=' || pg_temp.qa6bx_val(format('select private.mediator_sees_client(%L)', v_c1))
      || ' ' || pg_temp.qa6bx_err(format('select * from public.confirm_public_request_premium(%L, 350, null)', reqAb));
  reset role;
  v_t := v_t || ' concessão=' || (select string_agg(status::text, ',') from public.consent_grants
                                   where client_id = v_c1 and office_id = v_a);
  perform pg_temp.qa6bx_act(v_c1);
  select v_t || format(' C1:%s/%s/%s', x.choice_state, x.can_choose, x.refused_at is not null)
    into v_t from public.get_my_public_request(rB) x;
  v_out := v_out || pg_temp.qa6bx_chk('Q05', 'MA, C1',
    'recusar: final (repetir = mesma; confirmar recusado), o acesso mantém-se (concessão ativa, ficha e pedido visíveis); C1 pode escolher outra',
    'replay=t vê_pedido=true ficha=true request_refused/55000 concessão=ativa C1:recusado/t/t', v_t);

  -- ---------------------------------------------------------------------------
  -- Q03/Q04. Escolha atómica com a decisão 3 ("retirar")
  -- ---------------------------------------------------------------------------
  perform pg_temp.qa6bx_act(v_ma);
  select x.offer_id into oA2 from public.create_public_request_offer(gen_random_uuid(), r2, 'axa', null, 300, 400,
         array['rc'], 'fixa_150', 20, null) x;
  perform pg_temp.qa6bx_act(v_mb);
  select x.offer_id into oB2 from public.create_public_request_offer(gen_random_uuid(), r2, 'allianz', null, 320, 400,
         array['rc'], 'fixa_150', 20, null) x;
  perform pg_temp.qa6bx_act(v_mg);
  select x.offer_id into oG2 from public.create_public_request_offer(gen_random_uuid(), r2, 'ageas', null, 330, 400,
         array['rc'], 'fixa_150', 20, null) x;
  perform pg_temp.qa6bx_act(v_c2);
  select x.request_id into reqA2 from public.choose_public_request_offer(gen_random_uuid(), oA2, v_ver, null) x;
  reset role;
  alter table public.public_request_choices disable trigger public_request_choices_guard;
  update public.public_request_choices set confirm_until = v_today - 1 where request_id = reqA2;
  alter table public.public_request_choices enable trigger public_request_choices_guard;
  select count(*) into v_n from public.client_request_batches where client_id = v_c2;
  select count(*) into v_n2 from public.notifications where recipient_id = v_mb;
  -- Falha a meio: o tipo deixa de estar ativo e o pedido normal não se cria
  update public.insurance_types set active = false where code = 'automovel';
  k := gen_random_uuid();
  perform pg_temp.qa6bx_act(v_c2);
  v_t := pg_temp.qa6bx_err(format(v_tplc, k, oB2, v_ver, 'retirar'));
  reset role;
  update public.insurance_types set active = true where code = 'automovel';
  v_t := v_t || format(' A=%s B=%s escolhas=%s em_vigor_A=%s envios=+%s sino_MB=+%s',
    (select string_agg(status::text, ',') from public.consent_grants where client_id = v_c2 and office_id = v_a),
    coalesce((select string_agg(status::text, ',') from public.consent_grants where client_id = v_c2 and office_id = v_b), '-'),
    (select count(*) from public.public_request_choices where public_request_id = r2),
    (select superseded_at is null from public.public_request_choices where request_id = reqA2),
    (select count(*) from public.client_request_batches where client_id = v_c2) - v_n,
    (select count(*) from public.notifications where recipient_id = v_mb) - v_n2);
  v_out := v_out || pg_temp.qa6bx_chk('Q03', 'C2',
    'escolha com falha a meio (decisão 3 "retirar"): nada criado, a concessão anterior continua ativa, a escolha anterior em vigor',
    'invalid_input/22023/automovel A=ativa B=- escolhas=1 em_vigor_A=t envios=+0 sino_MB=+0', v_t);

  -- A mesma chave, agora com sucesso; repetir depois; a mesma chave com "manter"
  perform pg_temp.qa6bx_act(v_c2);
  select x.request_id, format('%s/%s', x.previous_access, x.replayed) into reqB2, v_t
  from public.choose_public_request_offer(k, oB2, v_ver, 'retirar') x;
  select v_t || ' ' || format('%s/%s', x.request_id = reqB2, x.replayed) into v_t
  from public.choose_public_request_offer(k, oB2, v_ver, 'retirar') x;
  v_t := v_t || ' ' || pg_temp.qa6bx_err(format(v_tplc, k, oB2, v_ver, 'manter'));
  reset role;
  v_t := v_t || ' audit=' || (select string_agg(a.action, ',' order by a.id) from public.consent_audit a
                              where a.client_id = v_c2 and a.office_id = v_a);
  perform pg_temp.qa6bx_act(v_ma);
  v_t := v_t || ' MA_ficha=' || pg_temp.qa6bx_val(format('select private.mediator_sees_client(%L)', v_c2))
      || ' MA_pedido=' || pg_temp.qa6bx_val(format('select private.mediator_sees_request(%L)', reqA2));
  v_out := v_out || pg_temp.qa6bx_chk('Q04', 'C2, MA',
    '"retirar" na mesma operação: auditado como na 001; A deixa de ver ficha e pedido; repetir = a mesma linha; a mesma chave com "manter" recusada',
    'retirado/f t/t idempotency_key_reused/22023 audit=created,accepted,withdrawn MA_ficha=false MA_pedido=false', v_t);

  -- ---------------------------------------------------------------------------
  -- Q13. Bloqueio sem concessão: o "Novo pedido" (005a) não o revela
  -- ---------------------------------------------------------------------------
  perform pg_temp.qa6bx_act(v_mg);
  perform 1 from public.block_public_request_client(r2);
  perform pg_temp.qa6bx_act(v_c2);
  v_t := pg_temp.qa6bx_err(format('select * from public.create_client_requests(%L, array[%L]::uuid[], array[''automovel''], null)',
                                  gen_random_uuid(), v_g))
      || ' ' || pg_temp.qa6bx_err(format('select * from public.create_client_requests(%L, array[%L]::uuid[], array[''automovel''], null)',
                                  gen_random_uuid(), gen_random_uuid()))
      || ' listado=' || (select count(*) from public.client_request_offices() o where o.office_id = v_g);
  v_out := v_out || pg_temp.qa6bx_chk('Q13', 'C2',
    'escritório que bloqueou sem ter concessão: a recusa do 005a é igual à de um escritório sem acesso',
    format('office_not_available/42501/%s office_not_available/42501 listado=0', v_g),
    regexp_replace(v_t, 'office_not_available/42501/[0-9a-f-]{36} listado', 'office_not_available/42501 listado'));

  -- ---------------------------------------------------------------------------
  -- Q06. Prémio firme: ceil e limiar de 10% nas fronteiras (3.8, 3.9, 6.1)
  -- ---------------------------------------------------------------------------
  perform pg_temp.qa6bx_act(v_mg);
  select x.offer_id into oG3 from public.create_public_request_offer(gen_random_uuid(), r3, 'ageas', null, 400, 520,
         array['rc'], 'fixa_150', 20, null) x;
  perform pg_temp.qa6bx_act(v_c3);
  select x.request_id into reqG3 from public.choose_public_request_offer(gen_random_uuid(), oG3, v_ver, null) x;
  perform pg_temp.qa6bx_act(v_mg);
  v_t6 := pg_temp.qa6bx_err(format('select * from public.confirm_public_request_premium(%L, 520.01, null)', reqG3));
  select v_t6 || format(' 572.00:%s/%s/%s', x.above_max_pct, x.over_threshold, x.confirm_reason_label) into v_t6
  from public.confirm_public_request_premium(reqG3, 572.00, 'outro') x;
  -- r3b: duas ofertas (G e B) para Q11; G é escolhida e confirma 520,01
  select x.offer_id into oG3b from public.create_public_request_offer(gen_random_uuid(), r3b, 'ageas', null, 400, 520,
         array['rc'], 'fixa_150', 20, null) x;
  perform pg_temp.qa6bx_act(v_mb);
  select x.offer_id into oB3b from public.create_public_request_offer(gen_random_uuid(), r3b, 'axa', null, 410, 520,
         array['rc'], 'fixa_150', 20, null) x;
  perform pg_temp.qa6bx_act(v_c4);
  select x.request_id into reqG3b from public.choose_public_request_offer(gen_random_uuid(), oG3b, v_ver, null) x;

  -- Q11 (antes de G confirmar): o que B percebe
  perform pg_temp.qa6bx_act(v_mb);
  select format('%s/%s', x.status, x.can_edit) into v_t from public.get_my_office_offer(r3b) x;
  v_t := v_t || ' lista=' || (select count(*) from public.list_public_requests(null, null, 50, 0) l where l.public_request_id = r3b)
      || ' resumo=' || pg_temp.qa6bx_val(format('select count(*) from public.get_public_request_summary(%L)', r3b));
  v_out := v_out || pg_temp.qa6bx_risk('Q11', 'MB',
    'escolha feita com 2 de 3 ofertas e antes dos 5 dias: B não sabe quem, mas o pedido sai da lista e "Alterar" desaparece (percebe que houve escolha)',
    'enviada/f lista=0 resumo=0', v_t);

  perform pg_temp.qa6bx_act(v_mg);
  select v_t6 || format(' 520.01:%s/%s', x.above_max_pct, x.over_threshold) into v_t6
  from public.confirm_public_request_premium(reqG3b, 520.01, 'dados_diferentes') x;
  -- r3c: G (escolhida, 572,01) e B
  perform pg_temp.qa6bx_act(v_mg);
  select x.offer_id into oG3c from public.create_public_request_offer(gen_random_uuid(), r3c, 'ageas', null, 400, 520,
         array['rc'], 'fixa_150', 20, null) x;
  perform pg_temp.qa6bx_act(v_mb);
  select x.offer_id into oB3c from public.create_public_request_offer(gen_random_uuid(), r3c, 'axa', null, 410, 520,
         array['rc'], 'fixa_150', 20, null) x;
  perform pg_temp.qa6bx_act(v_c5);
  select x.request_id into reqG3c from public.choose_public_request_offer(gen_random_uuid(), oG3c, v_ver, null) x;
  perform pg_temp.qa6bx_act(v_mg);
  select v_t6 || format(' 572.01:%s/%s', x.above_max_pct, x.over_threshold) into v_t6
  from public.confirm_public_request_premium(reqG3c, 572.01, 'historico_sinistros') x;
  perform pg_temp.qa6bx_act(v_c5);
  select v_t6 || format(' C5:%s/%s/%s', x.above_max_pct, x.over_threshold, x.confirm_reason_label) into v_t6
  from public.get_my_public_request(r3c) x;
  v_out := v_out || pg_temp.qa6bx_chk('Q06', 'MG, C5',
    'acima do máximo exige motivo; % por ceil (520,01 = 1%); limiar de 10% estrito (572,00 não, 572,01 sim); a cliente vê o mesmo',
    'reason_required/22023 572.00:10/f/Outro 520.01:1/f 572.01:11/t C5:11/t/Histórico de sinistros', v_t6);

  -- ---------------------------------------------------------------------------
  -- Q12. Confirmado acima de 10% e a cliente retira o acesso (3.9)
  -- ---------------------------------------------------------------------------
  perform pg_temp.qa6bx_act(v_mb);
  select format('B_antes=%s', x.status) into v_t from public.get_my_office_offer(r3c) x;
  perform pg_temp.qa6bx_act(v_c5);
  perform pg_temp.qa6bx_err(format($s$update public.consent_grants set status = 'retirada' where client_id = %L and office_id = %L and status = 'ativa'$s$, v_c5, v_g));
  select v_t || format(' C5:%s/%s/%s/%s', x.status, x.choice_state, x.can_choose, x.closed_at is null) into v_t
  from public.get_my_public_request(r3c) x;
  select v_t || ' ' || string_agg(format('%s:%s:%s', right(x.office_name, 1), x.status, x.can_choose), ',' order by right(x.office_name, 1))
    into v_t from public.list_my_public_request_offers(r3c) x;
  perform pg_temp.qa6bx_act(v_mb);
  select v_t || format(' B_depois=%s', x.status) into v_t from public.get_my_office_offer(r3c) x;
  v_out := v_out || pg_temp.qa6bx_chk('Q12', 'C5, MB',
    '3.9 retirar depois de confirmado (R2, 006b2): o pedido volta a para_escolher (sem fecho), B continua escolhível e volta a "Enviada"',
    'B_antes=nao_escolhida C5:para_escolher/acesso_retirado/t/t B:disponivel:t,G:escolhida:f B_depois=enviada', v_t);

  -- Q12b. Escolher B a seguir: sem a decisão 3 (o acesso a G já não está ativo)
  perform pg_temp.qa6bx_act(v_c5);
  select format('%s/%s/%s', right(x.office_name, 1), coalesce(x.previous_access, '-'), x.previous_office_id = v_g)
    into v_t from public.choose_public_request_offer(gen_random_uuid(), oB3c, v_ver, null) x;
  select v_t || format(' C5:%s/%s/%s', x.status, x.choice_state, right(x.chosen_office_name, 1)) into v_t
  from public.get_my_public_request(r3c) x;
  perform pg_temp.qa6bx_act(v_mb);
  select v_t || format(' MB:%s', x.status) into v_t from public.get_my_office_offer(r3c) x;
  perform pg_temp.qa6bx_act(v_mg);
  select v_t || format(' MG:%s', x.status) into v_t from public.get_my_office_offer(r3c) x;
  v_out := v_out || pg_temp.qa6bx_chk('Q12b', 'C5, MB, MG',
    'depois de retirar o acesso ao confirmado, escolher outra oferta sem a decisão 3; B passa a escolhida e G a não escolhida',
    'B/-/t C5:escolhido/a_confirmar/B MB:escolhida MG:nao_escolhida', v_t);

  -- ---------------------------------------------------------------------------
  -- Q07. Dias úteis (prazo de 3 dias úteis contado no servidor)
  -- ---------------------------------------------------------------------------
  reset role;
  v_t := private.pr_add_working_days('2026-12-24', 3) || ' ' || private.pr_add_working_days('2027-12-30', 3)
      || ' ' || private.pr_add_working_days('2026-06-03', 1) || ' ' || private.pr_add_working_days('2027-12-07', 1);
  v_out := v_out || pg_temp.qa6bx_chk('Q07a', 'servidor',
    'Natal 2026 (25, fim de semana) e passagem de 2027 para 2028; Corpo de Deus 2026; Imaculada Conceição 2027',
    '2026-12-30 2028-01-04 2026-06-05 2027-12-09', v_t);
  v_t := private.pr_add_working_days('2028-04-12', 3)::text;
  v_t := v_t || ' ' || private.pr_add_working_days('2028-06-14', 1);
  v_out := v_out || pg_temp.qa6bx_chk('Q07b', 'servidor',
    'feriados de 2028 (R3, 006b2): Sexta-feira Santa (14/4) e Corpo de Deus (15/6) não contam como dias úteis',
    '2028-04-18 2028-06-16', v_t);

  -- ---------------------------------------------------------------------------
  -- Q08. Filtro de contactos da nota (5.7)
  -- ---------------------------------------------------------------------------
  v_t := (select string_agg(private.offer_text_has_contact(s)::text, ',' order by n)
          from unnest(array['Contacte-nos depois', 'Fale connosco', 'liga-me amanhã', 'mande whats app',
                            'veja o Instagram', 'ligue para 22 345 67 89', 'telemóvel 912-345-678',
                            'escreva para joao(arroba)exemplo', 'exemplo.pt']) with ordinality as t(s, n));
  v_out := v_out || pg_temp.qa6bx_chk('Q08a', 'servidor',
    'nota: variantes de contacto apanhadas (verbos, redes, telefone com separadores, arroba, domínio)',
    'true,true,true,true,true,true,true,true,true', v_t);
  v_t := (select string_agg(private.offer_text_has_contact(s)::text, ',' order by n)
          from unnest(array['９１２３４５６７８', 'procure-nos no Google: Ribeira Seguros Braga',
                            'siga-nos no LinkedIn', 'pesquise' || chr(8209) || 'nos',
                            'ＥＭＡＩＬ ａｎａ＠ｅｘｅｍｐｌｏ．ｐｔ', '+351 912 345 678', '(+351) 912345678',
                            '00351 912 345 678', 'Ligue 253-123-456', 'chame-nos', '9 1 2 3 4 5 6 7 8',
                            'número 800 200 300']) with ordinality as t(s, n));
  v_out := v_out || pg_temp.qa6bx_chk('Q08b', 'servidor',
    'nota (R4, 006b2): largura total (NFKC), "procure-nos" e afins com hífen tipográfico, +351/00351, fixo com hífen, algarismos espaçados, 800',
    'true,true,true,true,true,true,true,true,true,true,true,true', v_t);
  v_t := (select string_agg(private.offer_text_has_contact(s)::text, ',' order by n)
          from unnest(array['Franquia de 150 / 300 / 500 € conforme o capital.', 'Capital de RC 100.000.000 €.',
                            'Sem sinistros nos últimos 3 anos, desconto de 15%.', 'Capital de 250 000 000 €',
                            'Capital 250 000 000 euros', 'Capital de RC de 250.000.000', 'Capital 1 250 000 000 €',
                            'Franquias 250 / 300 / 500 / 750 / 900', 'Falta-me confirmar o capital',
                            'Anos 2019 2020 2021']) with ordinality as t(s, n));
  v_out := v_out || pg_temp.qa6bx_chk('Q08c', 'servidor',
    'nota (R5, 006b2): valores com espaço, / ou ponto, ou seguidos de €/euros, não são telefone; "Falta-me" não é contacto',
    'false,false,false,false,false,false,false,false,false,false', v_t);
  -- Q08e/Q08f (006b4, decisão do lead de 07/12: R4 em parte, R5)
  v_t := (select string_agg(private.offer_text_has_contact(s)::text, ',' order by n)
          from unnest(array['912.345.678', '22.345.67.89', '9 1 2.3 4 5-6 7 8', '+351.912.345.678',
                            '00351.912.345.678', '351 912 345 678', '351912345678', '(351) 912 345 678',
                            '９１２.３４５.６７８', '9' || chr(8203) || '1' || chr(8203) || '2345678',
                            '912' || chr(173) || '345' || chr(65279) || '678', 'Procurem-nos em Braga',
                            'PROCURE' || chr(8212) || 'NOS', 'procura-me', 'Linha 213 450 000',
                            'fixo 253 000 001']) with ordinality as t(s, n));
  v_out := v_out || pg_temp.qa6bx_chk('Q08e', 'servidor',
    'nota (R4/R5, 006b4): telefone com pontos, 351 com ou sem +/00, largura total com pontos, carateres invisíveis, "procurem-nos" com travessão, acabado em 000',
    'true,true,true,true,true,true,true,true,true,true,true,true,true,true,true,true', v_t);
  v_t := (select string_agg(private.offer_text_has_contact(s)::text, ',' order by n)
          from unnest(array['Capital de 250 000 000', 'Capital 900.000.000', 'Capital 1.250.000.000 €',
                            'Capital ３００.０００.０００', 'Capital 100 000 000', 'Apólice 9123456789',
                            'Apólice 1234567890', 'Válida de 2026-12-07 a 2027-01-06',
                            'Código postal 4700-123 Braga', 'Prémio entre 312,50 € e 380,00 €',
                            'Franquia 2.500 €', 'NIF 501 234 567']) with ordinality as t(s, n));
  v_out := v_out || pg_temp.qa6bx_chk('Q08f', 'servidor',
    'nota (R5, 006b4): 9 algarismos acabados em seis zeros (com espaço ou ponto, sem €), 10 algarismos, datas, código postal, valores e NIF não são telefone',
    'false,false,false,false,false,false,false,false,false,false,false,false', v_t);
  v_t := (select string_agg(private.offer_text_has_contact(s)::text, ',' order by n)
          from unnest(array['nove um dois três quatro cinco seis sete oito', 'joao silva no gmail',
                            'linha 213 000 000', 'Capital de 250 500 000']) with ordinality as t(s, n));
  if to_regclass('private.public_request_ops_config') is not null then
    -- 006c1 (D4 A): o número por extenso passa a ser apanhado; "gmail" sem
    -- ponto nem "com" continua a passar (contorno aceite)
    v_out := v_out || pg_temp.qa6bx_risk('Q08d', 'servidor',
      'nota (006c1): número por extenso apanhado; contornos aceites que ficam ("gmail" sem ponto nem "com", telefone acabado em seis zeros) e o falso positivo que sobra (9 algarismos começados por 2/3/8/9, sem €, não redondos)',
      'true,false,false,true', v_t);
  else
    v_out := v_out || pg_temp.qa6bx_risk('Q08d', 'servidor',
      'nota: contornos aceites pelo lead (número por extenso, email sem @, telefone acabado em seis zeros) e o falso positivo que sobra (9 algarismos começados por 2/3/8/9, sem €, não redondos)',
      'false,false,false,true', v_t);
  end if;

  -- ---------------------------------------------------------------------------
  -- Q09. Admin e outro escritório nas RPCs novas
  -- ---------------------------------------------------------------------------
  perform pg_temp.qa6bx_act(v_adm);
  v_t := (select count(*) from public.list_my_office_offers(25, 0))
      || '/' || (select count(*) from public.get_my_office_offer(r2))
      || '/' || (select count(*) from public.get_request_public_context(reqB2))
      || '/' || (select count(*) from public.list_public_request_blocks())
      || '/' || (select count(*) from public.get_request_refusals(array[reqAb]))
      || '/' || (select count(*) from public.list_my_public_request_offers(r2))
      || '/' || (select count(*) from public.my_office_offer_ids(array[r2]))
      || ' ' || pg_temp.qa6bx_err(format('select * from public.block_public_request_client(%L)', r2))
      || ' ' || pg_temp.qa6bx_err(format('select * from public.confirm_public_request_premium(%L, 350, null)', reqB2))
      || ' ' || pg_temp.qa6bx_err(format('select * from public.refuse_client_request(%L)', reqB2));
  reset role;
  select b.id into v_blk from public.office_client_blocks b where b.office_id = v_g limit 1;
  perform pg_temp.qa6bx_act(v_mh);
  v_t := v_t || ' MH:' || (select count(*) from public.get_request_public_context(reqB2))
      || '/' || (select count(*) from public.get_request_refusals(array[reqAb, reqB2]))
      || ' ' || pg_temp.qa6bx_err(format('select * from public.refuse_client_request(%L)', reqB2))
      || ' ' || pg_temp.qa6bx_err(format('select * from public.confirm_public_request_premium(%L, 350, null)', reqB2))
      || ' ' || pg_temp.qa6bx_err(format('select * from public.unblock_public_request_client(%L)', v_blk));
  v_out := v_out || pg_temp.qa6bx_chk('Q09', 'ADM, MH',
    'admin: 0 linhas e recusado em tudo; outro escritório: 0 linhas, não recusa, não confirma, não desbloqueia o bloqueio de G',
    '0/0/0/0/0/0/0 not_authorized/42501 not_authorized/42501 not_authorized/42501 MH:0/0 request_not_found/P0002 request_not_found/P0002 block_not_found/P0002',
    v_t);

  -- ---------------------------------------------------------------------------
  -- Q10. Adesão desligada depois de dar a oferta (4.3) e escritório suspenso
  -- ---------------------------------------------------------------------------
  perform pg_temp.qa6bx_act(v_c2);
  select x.public_request_id into r2b from public.publish_public_request(gen_random_uuid(), 'automovel', v_auto2, v_pub) x;
  perform pg_temp.qa6bx_act(v_mh);
  select x.offer_id into oH2b from public.create_public_request_offer(gen_random_uuid(), r2b, 'zurich', null, 300, 400,
         array['rc'], 'fixa_150', 20, null) x;
  perform 1 from public.disable_office_public_requests();
  perform pg_temp.qa6bx_act(v_c2);
  select format('desligado=%s:%s', x.status, x.can_choose) into v_t from public.list_my_public_request_offers(r2b) x;
  reset role;
  update public.public_request_office_settings set suspended_at = now() where office_id = v_h;
  perform pg_temp.qa6bx_act(v_c2);
  select v_t || format(' suspenso=%s:%s:%s', x.status, x.can_choose, x.premium_min is null)
    into v_t from public.list_my_public_request_offers(r2b) x;
  v_t := v_t || ' ' || pg_temp.qa6bx_err(format(v_tplc, gen_random_uuid(), oH2b, v_ver, null));
  v_out := v_out || pg_temp.qa6bx_chk('Q10', 'C2',
    '4.3: desligar a adesão não tira a oferta já dada; suspenso pelo admin: "indisponível" sem valores e não se escolhe',
    'desligado=disponivel:t suspenso=indisponivel:f:t offer_not_available/55000', v_t);

  -- ---------------------------------------------------------------------------
  -- Q15. Acesso retirado a uma escolha não confirmada (R2): para_escolher e
  --      cancelar é aceite (C2 escolheu B em r2 em Q04)
  -- ---------------------------------------------------------------------------
  perform pg_temp.qa6bx_act(v_c2);
  perform pg_temp.qa6bx_err(format($s$update public.consent_grants set status = 'retirada' where client_id = %L and office_id = %L and status = 'ativa'$s$, v_c2, v_b));
  select format('%s/%s/%s', x.status, x.choice_state, x.can_choose) into v_t from public.get_my_public_request(r2) x;
  select v_t || format(' cancel=%s/%s', x.status, x.replayed) into v_t from public.cancel_public_request(r2) x;
  select v_t || format(' %s/%s', x.status, x.can_choose) into v_t from public.get_my_public_request(r2) x;
  perform pg_temp.qa6bx_act(v_mb);
  select v_t || format(' MB:%s', x.status) into v_t from public.get_my_office_offer(r2) x;
  v_out := v_out || pg_temp.qa6bx_chk('Q15', 'C2, MB',
    'acesso retirado ao escolhido (não confirmado): para_escolher; cancelar é aceite e fecha; B vê cancelado',
    'para_escolher/acesso_retirado/t cancel=cancelado/f cancelado/f MB:cancelado', v_t);

  -- ---------------------------------------------------------------------------
  -- Q14. Sino da 006b: sem nomes, emails nem valores
  -- ---------------------------------------------------------------------------
  reset role;
  select count(*),
         count(*) filter (where n.title ~* 'Nome' or n.title ~ '@' or replace(n.title, v_tag, '') ~ '[0-9]'
                          or n.title ~ '€' or coalesce(n.body, '') <> '')
    into v_n, v_n2
  from public.notifications n
  where n.recipient_id in (v_ma, v_mb, v_mg, v_mh, v_c1, v_c2, v_c3, v_c4, v_c5)
    and n.kind in ('oferta_nova', 'oferta_escolhida', 'premio_confirmado', 'pedido_recusado');
  v_out := v_out || pg_temp.qa6bx_chk('Q14', 'servidor',
    'todas as notificações da 006b deste script: nenhuma com nome de cliente, email, algarismos, € ou corpo',
    'com_dados=0', format('com_dados=%s', v_n2) || case when v_n = 0 then ' (nenhuma!)' else '' end);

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
    message = format(E'QA 006b extra: %s PASS, %s FAIL, %s RISCO (de %s linhas). Erro propositado: ROLLBACK feito, nada ficou gravado.\n%s',
                     v_pass, v_fail, v_risk, cardinality(v_out), array_to_string(v_out, E'\n'));
end
$qa$;
