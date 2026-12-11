-- =============================================================================
-- QA 006a Pedido público: casos extra do QA (tarefa 5)
-- Ficheiro : supabase/tests/006a_qa_extra.sql
-- Data     : 2026-12-04 (atualizado a 2026-12-05 para a 006a2: K01 e K02 passam
--            a PASS; P01 a P04 e o registo pendente G01 a G07)
-- Spec     : docs/features/006-pedido-publico/02-spec.md (stories 1, 2, 5, 7.1 e
--            a matriz da story 9); completa supabase/tests/006a_isolation_matrix.sql
-- Requer   : 001 a 005a, 20261204120000_006a_public_requests,
--            20261204130000_006a1b_register e 20261205120000_006a2_qa_fixes.
--
-- COMO CORRER (lead; SQL Editor do Supabase ou API de gestão, como postgres)
--   Colar o ficheiro inteiro e correr. TERMINA SEMPRE EM ERRO, de propósito: o
--   erro é o relatório ("QA 006a extra: N PASS, N FAIL, N RISCO ...") e faz o
--   ROLLBACK de tudo (utilizadores, escritórios, adesões, pedidos, leituras,
--   notificações, aceitações, tentativas de registo e a etiqueta de catálogo
--   alterada em E04).
--
-- O que acrescenta à matriz
--   E01-E02 idempotência da publicação (ordem das chaves; repetição depois de
--           cancelar)
--   E03     generalização encadeada em distrito de baixa densidade
--   E04     resumo publicado imutável quando o catálogo muda
--   E05     lista do mediador: só campos da lista fechada, sem marcas
--   E06     limite de leitura: página máxima, leituras que não contam
--   E07     cancelar: mediador, id inexistente, nulo
--   E08     sessão sem perfil (papel nulo): recusado
--   E09     respostas grandes demais
--   E10     retry_at do limite por tipo = o fecho mais próximo
--   E11-E15 registo aberto (006a2: só registo pendente, funções só da
--           service role): papel fixo, aviso versionado, mediador intocado,
--           conflito, limites por IP e por email, aceitações só do próprio
--   G01-G07 1.º início de sessão (trigger em auth.users): perfil cliente e
--           aceitação só aí (accepted_at = registo, confirmed_at = sessão);
--           cliente existente, pendente caducado, mediador, sem email
--           confirmado, erro que não bloqueia a sessão
--   E16     auditoria e limites sem conteúdo nem cliente nos limites
--   K01     (006a2, era RISCO) P3 fixado na publicação: o escritório que
--           recebe a concessão depois continua a ver o pedido (nada desaparece)
--   K02     (006a2, era RISCO) concessão pendente na publicação exclui
--   P01-P04 (006a2) excluído continua excluído depois de perder o acesso ou
--           de o convite ser recusado; retirada ou recusada antes de publicar
--           não exclui; a lista é do servidor e imutável
--   Linha RISCO (não é FAIL: aceite pelo Henrique até à 006c; ver 05-qa.md):
--   K03     a notificação do sino tem a data e hora exatas da publicação
--           (006c1, D1 B: fechado; com a 006c1 aplicada a linha passa a PASS
--           "sem notificação", porque o sino passa ao lote horário)
--   006c1: o fusível global (20 publicações por hora) é subido SÓ dentro deste
--   teste (publica mais de 20 pedidos na mesma transação; desfeito no ROLLBACK).
--
-- Dados (novos, @example.invalid, nomes "qa006x-...").
-- =============================================================================

do $qa$
declare
  v_tag   text := 'qa006x-' || substr(replace(gen_random_uuid()::text, '-', ''), 1, 10);
  v_ver   text;
  v_pub   text;
  v_terms text;
  v_notice text;
  v_a uuid := gen_random_uuid();  v_b uuid := gen_random_uuid();  v_h uuid := gen_random_uuid();
  v_ma uuid := gen_random_uuid(); v_mb uuid := gen_random_uuid();  v_mh uuid := gen_random_uuid();
  v_c1 uuid := gen_random_uuid(); v_c2 uuid := gen_random_uuid();  v_c3 uuid := gen_random_uuid();
  v_c4 uuid := gen_random_uuid(); v_nop uuid := gen_random_uuid(); v_adm uuid := gen_random_uuid();
  v_r1 uuid := gen_random_uuid(); v_r2 uuid := gen_random_uuid();  v_r3 uuid := gen_random_uuid();
  v_r4 uuid := gen_random_uuid(); v_c5 uuid := gen_random_uuid();
  r5 uuid; r6 uuid; r7 uuid;
  k1 uuid := gen_random_uuid();   k2 uuid := gen_random_uuid();    k3 uuid := gen_random_uuid();
  k4 uuid := gen_random_uuid();   k5 uuid := gen_random_uuid();
  v_auto  jsonb := '{"district":"braga","age":"30_39","licence_years":"10_mais","vehicle":"renault_clio","plate_year":"2019_2020","fuel":"hibrido","use":"particular","garage":"sim","claims":"nenhum","cover":"danos_proprios","renewal_month":"mar"}';
  v_auto_reordered text := '{ "renewal_month": "mar", "cover": "danos_proprios", "claims": "nenhum", "garage": "sim", "use": "particular", "fuel": "hibrido", "plate_year": "2019_2020", "vehicle": "renault_clio", "licence_years": "10_mais", "age": "30_39", "district": "braga" }';
  v_auto_bgc jsonb := '{"district":"braganca","age":"60_69","licence_years":"10_mais","vehicle":"mitsubishi_space_star","plate_year":"2011_2012","fuel":"gasolina","use":"particular","garage":"nao","claims":"nenhum","cover":"rc"}';
  v_home_bgc jsonb := '{"district":"braganca","zone":"urbana","property_type":"apartamento","area":"75_100","build_year":"1980_1989","tenure":"arrendatario","contents_capital":"10000_15000","works":"nao_sabe","alarm":"nao","age":"30_39"}';
  v_home_gem jsonb := '{"district":"braganca","zone":"rural","property_type":"moradia_geminada","area":"100_125","build_year":"1990_1999","tenure":"arrendatario","contents_capital":"10000_15000","works":"nao_sabe","alarm":"nao","age":"30_39"}';
  r1 uuid; r2 uuid; r3 uuid; r4 uuid;
  v_ts   timestamptz;
  v_ts2  timestamptz;
  v_out  text[] := '{}';
  v_t    text;
  v_t2   text;
  v_n    int;
  v_n2   int;
  v_ref  text;
  v_pass int; v_fail int; v_risk int;
begin
  -- ---------------------------------------------------------------------------
  -- 0. Auxiliares temporárias (desaparecem no ROLLBACK)
  -- ---------------------------------------------------------------------------
  execute $f$
    create function pg_temp.qa006x_act(p_uid uuid, p_role text default 'authenticated') returns void language plpgsql as $b$
    begin
      reset role;
      if p_uid is null and p_role = 'service_role' then
        perform set_config('request.jwt.claims', '{"role":"service_role"}', true);
        perform set_config('request.jwt.claim.sub', '', true);
        set local role service_role;
      elsif p_uid is null then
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
    create function pg_temp.qa006x_err(p_sql text) returns text language plpgsql as $b$
    declare v_d text;
    begin
      execute p_sql;
      return 'ok';
    exception when others then
      get stacked diagnostics v_d = pg_exception_detail;
      return sqlerrm || '/' || sqlstate || coalesce('/' || nullif(v_d, ''), '');
    end $b$ $f$;
  execute $f$
    create function pg_temp.qa006x_val(p_sql text) returns text language plpgsql as $b$
    declare v text;
    begin
      execute p_sql into v;
      return coalesce(v, 'null');
    exception when others then
      return 'ERR:' || sqlerrm;
    end $b$ $f$;
  execute $f$
    create function pg_temp.qa006x_chk(p_id text, p_who text, p_desc text, p_exp text, p_got text) returns text
    language sql as $b$
      select format('%s | %s | %s | %s | esperado: %s | obtido: %s',
                    case when p_exp = p_got then 'PASS' else 'FAIL' end, p_id, p_who, p_desc, p_exp, p_got)
    $b$ $f$;
  -- RISCO: o comportamento é o descrito (p_exp); a linha fica para decisão.
  -- Se o comportamento mudar, passa a FAIL para obrigar a rever a linha.
  execute $f$
    create function pg_temp.qa006x_risk(p_id text, p_who text, p_desc text, p_exp text, p_got text) returns text
    language sql as $b$
      select format('%s | %s | %s | %s | esperado: %s | obtido: %s',
                    case when p_exp = p_got then 'RISCO' else 'FAIL' end, p_id, p_who, p_desc, p_exp, p_got)
    $b$ $f$;

  -- ---------------------------------------------------------------------------
  -- 1. Preparação (como postgres)
  -- ---------------------------------------------------------------------------
  perform set_config('request.jwt.claims', '', true);
  perform set_config('request.jwt.claim.sub', '', true);
  if to_regprocedure('public.register_client_pending(text, text, text)') is null then
    raise exception 'Preparação: migração 006a2 por aplicar';
  end if;
  v_ver    := public.current_consent_version();
  v_pub    := private.pr_text_version('publicacao');
  v_terms  := private.pr_text_version('termos_escritorio');
  v_notice := private.pr_text_version('aviso_privacidade');
  -- 006c1: fusível global fora do caminho deste teste (só nesta transação)
  if to_regclass('private.public_request_ops_config') is not null then
    execute 'update private.public_request_ops_config set fuse_publish_per_hour = 100000 where id';
  end if;

  insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at,
                          raw_app_meta_data, raw_user_meta_data, created_at, updated_at, is_sso_user, is_anonymous,
                          last_sign_in_at)
  select u.id, '00000000-0000-0000-0000-000000000000'::uuid, 'authenticated', 'authenticated',
         v_tag || '-' || u.k || '@example.invalid', '', now(),
         '{"provider":"email","providers":["email"]}'::jsonb, '{}'::jsonb, now(), now(), false, false, now()
  from (values (v_ma, 'ma'), (v_mb, 'mb'), (v_mh, 'mh'), (v_c1, 'c1'), (v_c2, 'c2'), (v_c3, 'c3'),
               (v_c4, 'c4'), (v_nop, 'nop'), (v_adm, 'adm'),
               (v_r1, 'r1'), (v_r2, 'r2'), (v_r3, 'r3'), (v_r4, 'r4'), (v_c5, 'c5')) as u(id, k);
  -- r4: email por confirmar (G06)
  update auth.users set email_confirmed_at = null where id = v_r4;
  insert into public.profiles (id, role, full_name, email)
  select u.id, u.r::public.app_role, v_tag || ' ' || upper(u.k), v_tag || '-' || u.k || '@example.invalid'
  from (values (v_ma, 'ma', 'mediador'), (v_mb, 'mb', 'mediador'), (v_mh, 'mh', 'mediador'),
               (v_c1, 'c1', 'cliente'), (v_c2, 'c2', 'cliente'), (v_c3, 'c3', 'cliente'),
               (v_c4, 'c4', 'cliente'), (v_c5, 'c5', 'cliente'), (v_adm, 'adm', 'admin')) as u(id, k, r);
  -- v_nop: utilizador do Auth sem perfil. v_r1..v_r3: para o registo (1b).
  insert into public.offices (id, name) values
    (v_a, v_tag || ' A'), (v_b, v_tag || ' B'), (v_h, v_tag || ' H');
  insert into public.office_members (user_id, office_id) values (v_ma, v_a), (v_mb, v_b), (v_mh, v_h);

  perform pg_temp.qa006x_act(v_ma);
  perform 1 from public.save_office_public_settings('braga', '407285113', array['automovel'], array['braga'], v_terms);
  perform pg_temp.qa006x_act(v_mb);
  perform 1 from public.save_office_public_settings('braga', '407285114', array['automovel'], array['braga'], v_terms);
  perform pg_temp.qa006x_act(v_mh);
  perform 1 from public.save_office_public_settings('braganca', '407285115', array['automovel', 'multirriscos_habitacao'],
                                                    array['braganca'], v_terms);

  -- ---------------------------------------------------------------------------
  -- 2. Publicação: idempotência e generalização
  -- ---------------------------------------------------------------------------
  perform pg_temp.qa006x_act(v_c1);
  select p.public_request_id into r1 from public.publish_public_request(k1, 'automovel', v_auto, v_pub) p;
  select format('%s/%s', p.outcome, p.replayed) || ' ' || (p.public_request_id = r1)::text into v_t
  from public.publish_public_request(k1, 'automovel', v_auto_reordered::jsonb, v_pub) p;
  reset role;
  select count(*) into v_n from public.public_requests where client_id = v_c1;
  v_out := v_out || pg_temp.qa006x_chk('E01', 'C1', 'mesma chave, mesmas respostas noutra ordem e com espaços: repetição, sem duplicar',
    'created/t true pedidos=1', v_t || ' pedidos=' || v_n);

  perform pg_temp.qa006x_act(v_c1);
  perform 1 from public.cancel_public_request(r1);
  select format('%s/%s/%s', p.outcome, p.status, p.replayed) into v_t
  from public.publish_public_request(k1, 'automovel', v_auto, v_pub) p;
  v_out := v_out || pg_temp.qa006x_chk('E02', 'C1', 'repetir a publicação depois de cancelar devolve o pedido cancelado (a app não pode dizer "Pedido publicado" só pelo outcome)',
    'created/cancelado/t', v_t);

  select string_agg(format('%s=%s%s', b.ref, b.value_label, case when b.simplified then '*(' || b.original_label || ')' else '' end), '; ' order by b.field_position)
    into v_t from public.preview_public_request('automovel', v_auto_bgc) b where b.field_key in ('district', 'vehicle');
  select string_agg(format('%s=%s/%s', b.ref, b.value_label, b.simplified), '; ' order by b.field_position)
    into v_t2 from public.preview_public_request('multirriscos_habitacao', v_home_bgc) b where b.field_key = 'property_type';
  v_t := v_t || ' | ' || v_t2;
  select string_agg(format('%s=%s/%s', b.ref, b.value_label, b.simplified), '; ' order by b.field_position)
    into v_t2 from public.preview_public_request('multirriscos_habitacao', v_home_gem) b where b.field_key = 'property_type';
  v_out := v_out || pg_temp.qa006x_chk('E03', 'C1', 'baixa densidade: modelo fora da lista -> segmento (uma só marca, original visível ao cliente); apartamento e geminada não mexem',
    'A1=Bragança; A4=Citadino*(Mitsubishi Space Star) | M3=Apartamento/f | M3=Moradia geminada ou em banda/f',
    v_t || ' | ' || v_t2);

  -- E04: resumo imutável quando o catálogo muda
  select p.public_request_id into r2 from public.publish_public_request(k2, 'automovel', v_auto, v_pub) p;
  reset role;
  update public.public_request_options set label = 'Híbrido (QA)' where list_code = 'fuel' and value = 'hibrido';
  perform pg_temp.qa006x_act(v_ma);
  select e ->> 'value_label' into v_t
  from public.get_public_request_summary(r2) s, jsonb_array_elements(s.summary) e where e ->> 'key' = 'fuel';
  perform pg_temp.qa006x_act(v_c1);
  select e ->> 'value_label' into v_t2
  from public.get_my_public_request(r2) s, jsonb_array_elements(s.summary) e where e ->> 'key' = 'fuel';
  v_out := v_out || pg_temp.qa006x_chk('E04', 'MA, C1', 'mudar uma etiqueta do catálogo não muda o resumo já publicado (mediador e cliente)',
    'Híbrido/Híbrido', coalesce(v_t, 'null') || '/' || coalesce(v_t2, 'null'));
  reset role;
  update public.public_request_options set label = 'Híbrido' where list_code = 'fuel' and value = 'hibrido';

  -- E05: lista do mediador só com campos da lista fechada
  perform pg_temp.qa006x_act(v_ma);
  select format('linhas=%s chaves=%s fora_da_lista=%s',
                count(distinct l.public_request_id),
                (select string_agg(distinct k, ',' order by k)
                   from public.list_public_requests() l2, jsonb_array_elements(l2.summary) e2, jsonb_object_keys(e2) k),
                count(*) filter (where not exists (
                  select 1 from public.public_request_fields f
                  join public.public_request_options o on o.list_code = f.list_code
                  where f.type_code = l.type_code and f.field_key = e ->> 'key'
                    and o.value = e ->> 'value' and o.label = e ->> 'value_label')))
    into v_t
  from public.list_public_requests() l, jsonb_array_elements(l.summary) e;
  v_out := v_out || pg_temp.qa006x_chk('E05', 'MA', 'lista: cada valor é um código e uma etiqueta da lista fechada; só 5 chaves por campo',
    'linhas=1 chaves=key,label,ref,value,value_label fora_da_lista=0', v_t);

  -- E06: página máxima e leituras que não contam
  reset role;
  select count(*) into v_n from public.public_request_views where office_id = v_a;
  perform pg_temp.qa006x_act(v_ma);
  perform public.office_public_request_count();
  perform 1 from public.get_public_request_summary(r1);              -- cancelado: 0 linhas
  perform 1 from public.get_public_request_summary(gen_random_uuid()); -- inexistente
  perform 1 from public.list_public_requests('multirriscos_habitacao', null, 1000, 0); -- vazio
  reset role;
  select count(*) into v_n2 from public.public_request_views where office_id = v_a;
  v_t2 := (v_n2 = v_n)::text;
  -- 60 pedidos visíveis para H (Bragança): a página nunca passa de 50
  insert into public.public_requests (ref, client_id, type_code, district, answers, summary, consent_version,
                                      idempotency_key, fingerprint, published_at, open_until)
  select private.pr_new_ref(), v_c4, 'automovel', 'braganca', '{}'::jsonb, '[]'::jsonb, v_pub,
         gen_random_uuid(), md5(g::text), now() - make_interval(mins => g), now() + interval '4 days'
  from generate_series(1, 60) g;
  perform pg_temp.qa006x_act(v_mh);
  select count(*) into v_n from public.list_public_requests(null, null, 1000, 0);
  select max(l.total_count) into v_t from public.list_public_requests(null, null, 1000, 0) l;
  v_out := v_out || pg_temp.qa006x_chk('E06', 'MA, MH', 'contagem, resumo fechado/inexistente e lista vazia não contam leituras; página limitada a 50 com o total',
    'leituras_iguais=true pagina=50 total=60', format('leituras_iguais=%s pagina=%s total=%s', v_t2, v_n, v_t));

  -- E07: cancelar
  perform pg_temp.qa006x_act(v_ma);
  v_t := pg_temp.qa006x_err(format('select * from public.cancel_public_request(%L)', r2));
  perform pg_temp.qa006x_act(v_c1);
  v_t := v_t || ' ' || pg_temp.qa006x_err(format('select * from public.cancel_public_request(%L)', gen_random_uuid()))
       || ' ' || pg_temp.qa006x_err('select * from public.cancel_public_request(null)');
  v_out := v_out || pg_temp.qa006x_chk('E07', 'MA, C1', 'cancelar: mediador recusado; id inexistente e nulo sem distinguir',
    'not_authorized/42501 not_found/P0002 not_found/P0002', v_t);

  -- E08: sessão sem perfil
  perform pg_temp.qa006x_act(v_nop);
  v_t := pg_temp.qa006x_err($s$select * from public.preview_public_request('automovel', '{}'::jsonb)$s$)
      || ' ' || pg_temp.qa006x_err(format('select * from public.publish_public_request(%L, %L, %L::jsonb, %L)', k5, 'automovel', v_auto, v_pub))
      || ' ' || pg_temp.qa006x_val('select count(*) from public.list_my_public_requests()')
      || ' ' || pg_temp.qa006x_val('select count(*) from public.public_request_quota()')
      || ' ' || pg_temp.qa006x_val('select count(*) from public.list_public_requests()')
      || ' ' || pg_temp.qa006x_val('select count(*) from public.get_office_public_settings()');
  v_out := v_out || pg_temp.qa006x_chk('E08', 'sem perfil', 'utilizador do Auth sem perfil: pré-visualizar e publicar recusados; leituras 0',
    'not_authorized/42501 not_authorized/42501 0 0 0 0', v_t);

  -- E09: respostas grandes demais
  perform pg_temp.qa006x_act(v_c2);
  v_t := pg_temp.qa006x_err(format('select * from public.preview_public_request(%L, %L::jsonb)', 'automovel',
           (v_auto || jsonb_build_object('x', repeat('a', 5000)))::text));
  v_out := v_out || pg_temp.qa006x_chk('E09', 'C2', 'respostas com mais de 4 KB: recusadas como um todo',
    'invalid_answer/22023/answers', v_t);

  -- E10: retry_at do limite por tipo
  perform pg_temp.qa006x_act(v_c2);
  select p.open_until into v_ts from public.publish_public_request(k3, 'automovel', v_auto, v_pub) p;
  perform 1 from public.publish_public_request(k4, 'automovel', v_auto - 'renewal_month', v_pub);
  select format('%s/%s', p.outcome, p.retry_at = v_ts) into v_t
  from public.publish_public_request(gen_random_uuid(), 'automovel', v_auto - 'garage' || '{"garage":"nao"}', v_pub) p;
  select format('%s/%s', q.can_publish, q.retry_at = v_ts) into v_t2 from public.public_request_quota() q where q.type_code = 'automovel';
  v_out := v_out || pg_temp.qa006x_chk('E10', 'C2', '3.º em curso do mesmo tipo: retry_at = o fecho mais próximo (servidor e quota iguais)',
    'type_limit/t f/t', v_t || ' ' || v_t2);

  -- ---------------------------------------------------------------------------
  -- 3. P3 fixado na publicação (006a2: R1 e R3) e risco que fica (K03)
  -- ---------------------------------------------------------------------------
  -- K01: C3 publica; A e B veem. A recebe a concessão ativa de C3 DEPOIS: nada
  -- desaparece da lista de A (antes da 006a2 desaparecia exatamente o de C3).
  perform pg_temp.qa006x_act(v_c3);
  select p.ref into v_ref from public.publish_public_request(gen_random_uuid(), 'automovel',
         v_auto - 'age' || '{"age":"50_59"}', v_pub) p;
  perform pg_temp.qa006x_act(v_ma);
  select string_agg(l.ref, ',' order by l.ref) into v_t from public.list_public_requests() l;
  reset role;
  insert into public.consent_grants (client_id, office_id, status, consent_version, created_by)
  values (v_c3, v_a, 'ativa', v_ver, v_ma);
  perform pg_temp.qa006x_act(v_ma);
  select string_agg(l.ref, ',' order by l.ref) into v_t2 from public.list_public_requests() l;
  select string_agg(x, ',') into v_t
  from (select unnest(string_to_array(v_t, ',')) except select unnest(string_to_array(coalesce(v_t2, ''), ','))) d(x);
  v_out := v_out || pg_temp.qa006x_chk('K01', 'MA', 'P3 fixado na publicação: ao receber a concessão de C3 depois, nenhum pedido sai da lista de A (o resumo não fica ligado à pessoa)',
    'desapareceu=nada', 'desapareceu=' || case when v_t = v_ref then 'ref de C3' else coalesce(v_t, 'nada') end);

  -- K02: concessão pendente (B convidou C1) na publicação exclui
  reset role;
  insert into public.consent_grants (client_id, office_id, status, consent_version, created_by)
  values (v_c1, v_b, 'pendente', v_ver, v_mb);
  perform pg_temp.qa006x_act(v_c1);
  select p.public_request_id into r3 from public.publish_public_request(gen_random_uuid(), 'automovel', v_auto, v_pub) p;
  perform pg_temp.qa006x_act(v_mb);
  select count(*) into v_n from public.get_public_request_summary(r3);
  v_out := v_out || pg_temp.qa006x_chk('K02', 'MB', 'concessão pendente na publicação (o escritório convidou o cliente e sabe quem é) exclui do pedido público',
    'B vê=0', 'B vê=' || v_n);

  -- K03: o sino tem a hora exata da publicação (MA é notificado; MB não, K02)
  reset role;
  select n.created_at into v_ts2 from public.notifications n where n.object_id = r3 and n.recipient_id = v_ma;
  select format('%s', abs(extract(epoch from (v_ts2 - p.published_at))) < 1) into v_t
  from public.public_requests p where p.id = r3;
  if to_regclass('private.public_request_ops_config') is not null then
    -- 006c1 (D1 B): sem notificação imediata; o lote horário não tem a hora
    v_out := v_out || pg_temp.qa006x_chk('K03', 'MA', '006c1 (D1 B): sem "Novo pedido público" na hora da publicação (lote horário, sem hora exata)',
      'hora exata=sem notificação', 'hora exata=' || coalesce(nullif(v_t, ''), 'sem notificação'));
  else
    v_out := v_out || pg_temp.qa006x_risk('K03', 'MA', 'notifications.created_at do "Novo pedido público" = published_at ao segundo (data exata ao alcance do mediador)',
      'hora exata=t', 'hora exata=' || coalesce(v_t, 'sem notificação'));
  end if;

  -- P01: C3 publica com a concessão ativa de A (A excluído); C3 retira o acesso
  -- a A depois: A continua sem ver esse pedido e continua a ver o anterior.
  perform pg_temp.qa006x_act(v_c3);
  select p.public_request_id into r5 from public.publish_public_request(gen_random_uuid(), 'automovel',
         v_auto - 'age' || '{"age":"60_69"}', v_pub) p;
  reset role;
  perform pg_temp.qa006x_act(v_c3); reset role;  -- o titular muda a concessão (trigger da 001)
  update public.consent_grants set status = 'retirada' where client_id = v_c3 and office_id = v_a and status = 'ativa';
  perform pg_temp.qa006x_act(v_ma);
  v_t := pg_temp.qa006x_val(format('select count(*) from public.get_public_request_summary(%L)', r5))
      || ' ' || pg_temp.qa006x_val(format('select count(*) from public.list_public_requests() where ref = %L', v_ref));
  perform pg_temp.qa006x_act(v_mb);
  v_t := v_t || ' MB:' || pg_temp.qa006x_val(format('select count(*) from public.get_public_request_summary(%L)', r5));
  v_out := v_out || pg_temp.qa006x_chk('P01', 'MA, MB', 'excluído na publicação continua excluído depois de perder o acesso; o pedido anterior não muda; B vê',
    '0 1 MB:1', v_t);

  -- P02: C1 recusa o convite de B: B continua sem ver r3. Um pedido novo de C1
  -- (com a concessão já recusada) já é visível para B.
  reset role;
  perform pg_temp.qa006x_act(v_c1); reset role;  -- o titular muda a concessão (trigger da 001)
  update public.consent_grants set status = 'recusada' where client_id = v_c1 and office_id = v_b and status = 'pendente';
  perform pg_temp.qa006x_act(v_c1);
  perform 1 from public.cancel_public_request(r2);
  select p.public_request_id into r6 from public.publish_public_request(gen_random_uuid(), 'automovel',
         v_auto - 'claims' || '{"claims":"um"}', v_pub) p;
  perform pg_temp.qa006x_act(v_mb);
  v_t := pg_temp.qa006x_val(format('select count(*) from public.get_public_request_summary(%L)', r3))
      || ' ' || pg_temp.qa006x_val(format('select count(*) from public.get_public_request_summary(%L)', r6));
  v_out := v_out || pg_temp.qa006x_chk('P02', 'MB', 'convite recusado depois de publicar: B continua excluído desse pedido; pedido novo (concessão recusada) visível',
    '0 1', v_t);

  -- P03: concessão retirada ANTES de publicar não exclui (decisão de 05/12)
  reset role;
  insert into public.consent_grants (client_id, office_id, status, consent_version, created_by)
  values (v_c5, v_a, 'ativa', v_ver, v_ma);
  perform pg_temp.qa006x_act(v_c5); reset role;  -- o titular muda a concessão (trigger da 001)
  update public.consent_grants set status = 'retirada' where client_id = v_c5 and office_id = v_a;
  perform pg_temp.qa006x_act(v_c5);
  select p.public_request_id into r7 from public.publish_public_request(gen_random_uuid(), 'automovel', v_auto, v_pub) p;
  perform pg_temp.qa006x_act(v_ma);
  v_t := pg_temp.qa006x_val(format('select count(*) from public.get_public_request_summary(%L)', r7));
  reset role;
  select v_t || ' ' || cardinality(r.excluded_office_ids) into v_t from public.public_requests r where r.id = r7;
  v_out := v_out || pg_temp.qa006x_chk('P03', 'MA', 'concessão retirada antes de publicar não exclui (lista vazia)', '1 0', v_t);

  -- P04: a lista é do servidor (o valor enviado é ignorado) e imutável
  reset role;
  select (r.excluded_office_ids = array[v_a])::text into v_t from public.public_requests r where r.id = r5;
  v_t := v_t || ' ' || pg_temp.qa006x_err(format('update public.public_requests set excluded_office_ids = %L where id = %L', '{}', r5));
  insert into public.public_requests (ref, client_id, type_code, district, answers, summary, consent_version,
                                      idempotency_key, fingerprint, published_at, open_until, excluded_office_ids)
  values (private.pr_new_ref(), v_c5, 'automovel', 'braga', '{}'::jsonb, '[]'::jsonb, v_pub,
          gen_random_uuid(), md5('p04'), now(), now() + interval '1 day', array[v_h])
  returning cardinality(excluded_office_ids)::text into v_t2;
  v_out := v_out || pg_temp.qa006x_chk('P04', 'servidor', 'lista fixada na publicação = {A}; não se altera; valor enviado num INSERT é substituído pelo do servidor',
    'true O pedido público publicado não muda/42501 0', v_t || ' ' || v_t2);

  -- ---------------------------------------------------------------------------
  -- 4. Registo aberto (006a2: só pendente até ao início de sessão; service role)
  -- ---------------------------------------------------------------------------
  perform pg_temp.qa006x_act(v_c1);
  v_t := pg_temp.qa006x_err(format('select * from public.register_client_pending(%L, %L, %L)', v_tag || '-c1@example.invalid', 'X', v_notice))
      || ' ' || pg_temp.qa006x_err(format('select public.claim_register_slot(%L, %L)', 'ip', repeat('a', 64)))
      || ' ' || pg_temp.qa006x_err('select count(*) from public.register_attempts')
      || ' ' || pg_temp.qa006x_err('select count(*) from private.pending_registrations');
  perform pg_temp.qa006x_act(null);
  v_t := v_t || ' ' || pg_temp.qa006x_err(format('select public.claim_register_slot(%L, %L)', 'ip', repeat('a', 64)))
      || ' ' || pg_temp.qa006x_err('select count(*) from public.privacy_notice_acceptances');
  perform pg_temp.qa006x_act(null, 'service_role');
  v_t := v_t || ' ' || pg_temp.qa006x_err('select count(*) from private.pending_registrations')
      || ' ' || (to_regprocedure('public.register_client_account(uuid, text, text, text)') is null)::text;
  v_out := v_out || pg_temp.qa006x_chk('E11', 'C1, anónimo, service role', 'funções do registo, contadores e pendentes fora do alcance da app; pendentes nem com a service role por SQL; a função antiga já não existe',
    'permission denied for function register_client_pending/42501 permission denied for function claim_register_slot/42501 permission denied for table register_attempts/42501 permission denied for table pending_registrations/42501 permission denied for function claim_register_slot/42501 permission denied for table privacy_notice_acceptances/42501 permission denied for schema private/42501 true',
    v_t);

  perform pg_temp.qa006x_act(null, 'service_role');
  select string_agg(format('%s/%s', x.outcome, case when x.user_id is null then 'null' when x.user_id in (v_r1, v_c1) then 'true' else 'false' end), ' ' order by x.ord)
    into v_t
  from (select 1 ord, * from public.register_client_pending(upper(v_tag) || '-R1@EXAMPLE.INVALID ', ' Nova Pessoa ', v_notice)
        union all select 2, * from public.register_client_pending(v_tag || '-r1@example.invalid', 'Outro Nome', v_notice)
        union all select 3, * from public.register_client_pending(v_tag || '-ma@example.invalid', 'Intruso', v_notice)
        union all select 4, * from public.register_client_pending(v_tag || '-adm@example.invalid', 'Intruso', v_notice)
        union all select 5, * from public.register_client_pending(v_tag || '-c1@example.invalid', 'Outro Nome C1', v_notice)
        union all select 6, * from public.register_client_pending(v_tag || '-ninguem@example.invalid', 'Ninguém', v_notice)) x;
  reset role;
  select v_t || format(' perfil_r1=%s aceites=%s pendentes=%s nome=%s ma=%s/%s',
                       (select count(*) from public.profiles where id = v_r1),
                       (select count(*) from public.privacy_notice_acceptances a where a.user_id in (v_r1, v_c1, v_ma, v_adm)),
                       (select string_agg(w, ',' order by w) from (
                          select case pr.user_id when v_r1 then 'r1' when v_c1 then 'c1' else 'outro' end w
                          from private.pending_registrations pr where pr.user_id in (v_r1, v_c1, v_ma, v_adm)) z),
                       (select full_name from private.pending_registrations where user_id = v_r1),
                       (select role from public.profiles where id = v_ma),
                       (select full_name = v_tag || ' MA' from public.profiles where id = v_ma))
    into v_t;
  v_out := v_out || pg_temp.qa006x_chk('E12', 'service role', 'registo: só pendente (sem perfil nem aceitação); repetir atualiza; mediador e admin intocados; cliente existente pendente; sem Auth pede utilizador',
    'pending/true pending/true not_client/null not_client/null existing/true no_user/null perfil_r1=0 aceites=0 pendentes=c1,r1 nome=Outro Nome ma=mediador/t',
    v_t);

  perform pg_temp.qa006x_act(null, 'service_role');
  v_t := pg_temp.qa006x_err(format('select * from public.register_client_pending(%L, %L, %L)', v_tag || '-r2@example.invalid', 'R2', 'v-velha'))
      || ' ' || pg_temp.qa006x_err(format('select * from public.register_client_pending(%L, %L, %L)', v_tag || '-r2@example.invalid', 'R2 <b>', v_notice))
      || ' ' || pg_temp.qa006x_err(format('select * from public.register_client_pending(%L, %L, %L)', null, 'R2', v_notice))
      || ' ' || pg_temp.qa006x_err(format('select * from public.register_client_pending(%L, %L, %L)', v_tag || '-r2@example.invalid', '  ', v_notice));
  reset role;
  -- r3: utilizador do Auth novo com o email de um perfil que já existe (C2)
  -- (o Auth real tem email único: o utilizador de c2 muda de email no Auth,
  --  o perfil de c2 fica com o email antigo)
  update auth.users set email = v_tag || '-c2-auth@example.invalid' where id = v_c2;
  update auth.users set email = v_tag || '-c2@example.invalid' where id = v_r3;
  perform pg_temp.qa006x_act(null, 'service_role');
  select v_t || ' ' || string_agg(x.outcome || '/' || coalesce(x.user_id::text, 'null'), ' ') into v_t
  from (select * from public.register_client_pending(v_tag || '-c2@example.invalid', 'R3', v_notice)
        union all
        select * from public.register_client_pending(v_tag || '-c2-auth@example.invalid', 'R3', v_notice)) x;
  reset role;
  select v_t || format(' perfis=%s pendentes=%s', count(*) filter (where p.id in (v_r2, v_r3)),
                       (select count(*) from private.pending_registrations pr where pr.user_id in (v_r2, v_r3, v_c2)))
    into v_t from public.profiles p;
  v_out := v_out || pg_temp.qa006x_chk('E13', 'service role', 'aviso velho (com a versão em vigor), nome com < >, email nulo, nome vazio, email de outro perfil (nos dois sentidos): nada escrito',
    format('notice_outdated/23514/%s invalid_input/22023 invalid_input/22023 invalid_input/22023 conflict/null conflict/null perfis=0 pendentes=0', v_notice), v_t);

  perform pg_temp.qa006x_act(null, 'service_role');
  select string_agg(public.claim_register_slot('ip', repeat('b', 64))::text, ',') into v_t from generate_series(1, 6);
  select string_agg((public.claim_register_slot('email', repeat('c', 64)) > 0)::text, ',') into v_t2 from generate_series(1, 4);
  -- (between avaliaria a função duas vezes: subconsulta)
  v_t := pg_temp.qa006x_val(format('select (s between 1 and 3600)::text from (select public.claim_register_slot(%L, %L) s offset 0) z', 'ip', repeat('b', 64)))
      || ' ip=' || v_t || ' email=' || v_t2
      || ' outro=' || public.claim_register_slot('ip', repeat('d', 64))
      || ' ' || pg_temp.qa006x_err(format('select public.claim_register_slot(%L, %L)', 'phone', repeat('b', 64)))
      || ' ' || pg_temp.qa006x_err(format('select public.claim_register_slot(%L, %L)', 'ip', '1.2.3.4'));
  reset role;
  select v_t || format(' contam=%s recusas=%s', count(*) filter (where not refused), count(*) filter (where refused))
    into v_t from public.register_attempts where bucket = 'ip' and key_hash = repeat('b', 64);
  v_out := v_out || pg_temp.qa006x_chk('E14', 'service role', 'limites: 5 por IP e 3 por email por hora; recusas registadas sem contar; outro IP livre; só hashes',
    'true ip=0,0,0,0,0,X email=false,false,false,true outro=0 invalid_input/22023 invalid_input/22023 contam=5 recusas=2',
    regexp_replace(v_t, 'ip=0,0,0,0,0,[0-9]+ ', 'ip=0,0,0,0,0,X '));

  -- ---------------------------------------------------------------------------
  -- 4b. Início de sessão (o que o Auth faz: UPDATE de last_sign_in_at)
  --     Corre como postgres; ao vivo o Auth corre como supabase_auth_admin.
  -- ---------------------------------------------------------------------------
  reset role;
  -- G01: R1 entra pelo link 10 minutos depois do registo
  update private.pending_registrations set registered_at = now() - interval '10 minutes' where user_id = v_r1;
  update auth.users set last_sign_in_at = clock_timestamp() where id = v_r1;
  select format('%s/%s/%s aceite=%s/%s/%s/%s pendente=%s', p.role, p.full_name, p.email = v_tag || '-r1@example.invalid',
                a.notice_version = v_notice, a.accepted_at = now() - interval '10 minutes', a.confirmed_at = now(), a.source,
                (select count(*) from private.pending_registrations where user_id = v_r1))
    into v_t
  from public.profiles p join public.privacy_notice_acceptances a on a.user_id = p.id where p.id = v_r1;
  v_out := v_out || pg_temp.qa006x_chk('G01', 'R1', '1.º início de sessão: perfil cliente com o nome do registo e o email do Auth; aceitação com a data do registo e a da sessão; pendente consumido',
    'cliente/Outro Nome/t aceite=t/t/t/registo pendente=0', coalesce(v_t, 'sem perfil'));

  -- G02: cliente existente (C1) entra: só a aceitação; o perfil não muda
  update auth.users set last_sign_in_at = clock_timestamp() where id = v_c1;
  select format('%s/%s aceites=%s', p.role, p.full_name = v_tag || ' C1',
                (select count(*) from public.privacy_notice_acceptances a where a.user_id = v_c1 and a.confirmed_at = now()))
    into v_t from public.profiles p where p.id = v_c1;
  -- 2.º início de sessão de R1: nada de novo
  update auth.users set last_sign_in_at = clock_timestamp() where id = v_r1;
  v_t := v_t || ' r1_aceites=' || (select count(*) from public.privacy_notice_acceptances a where a.user_id = v_r1);
  v_out := v_out || pg_temp.qa006x_chk('G02', 'C1, R1', 'cliente existente: só a aceitação, perfil igual; 2.º início de sessão não repete nada',
    'cliente/t aceites=1 r1_aceites=1', v_t);

  -- G03: pendente caducado (mais de 24 h): nada criado, pendente consumido
  perform pg_temp.qa006x_act(null, 'service_role');
  perform 1 from public.register_client_pending(v_tag || '-r2@example.invalid', 'R2', v_notice);
  reset role;
  update private.pending_registrations
     set registered_at = now() - interval '25 hours', expires_at = now() - interval '1 hour' where user_id = v_r2;
  update auth.users set last_sign_in_at = clock_timestamp() where id = v_r2;
  v_t := format('perfil=%s aceites=%s pendente=%s',
                (select count(*) from public.profiles where id = v_r2),
                (select count(*) from public.privacy_notice_acceptances where user_id = v_r2),
                (select count(*) from private.pending_registrations where user_id = v_r2));
  v_out := v_out || pg_temp.qa006x_chk('G03', 'R2', 'pendente caducado: sem perfil nem aceitação (a app termina a sessão sem perfil)',
    'perfil=0 aceites=0 pendente=0', v_t);

  -- G04: pendente de um mediador (inserido à mão; a função nunca o grava): nada
  insert into private.pending_registrations (user_id, full_name, notice_version, expires_at)
  values (v_ma, 'Intruso', v_notice, now() + interval '1 hour');
  update auth.users set last_sign_in_at = clock_timestamp() where id = v_ma;
  v_t := format('%s/%s aceites=%s pendente=%s',
                (select role from public.profiles where id = v_ma),
                (select full_name = v_tag || ' MA' from public.profiles where id = v_ma),
                (select count(*) from public.privacy_notice_acceptances where user_id = v_ma),
                (select count(*) from private.pending_registrations where user_id = v_ma));
  v_out := v_out || pg_temp.qa006x_chk('G04', 'MA', 'pendente de um mediador: perfil intocado, sem aceitação',
    'mediador/t aceites=0 pendente=0', v_t);

  -- G05: sessão sem pendente (C3): nada muda
  update auth.users set last_sign_in_at = clock_timestamp() where id = v_c3;
  v_t := format('perfil=%s aceites=%s', (select role from public.profiles where id = v_c3),
                (select count(*) from public.privacy_notice_acceptances where user_id = v_c3));
  v_out := v_out || pg_temp.qa006x_chk('G05', 'C3', 'início de sessão sem registo pendente: nada muda', 'perfil=cliente aceites=0', v_t);

  -- G06: email por confirmar: nada (o pendente fica até caducar)
  perform pg_temp.qa006x_act(null, 'service_role');
  select x.outcome into v_t from public.register_client_pending(v_tag || '-r4@example.invalid', 'R4', v_notice) x;
  reset role;
  update auth.users set last_sign_in_at = clock_timestamp() where id = v_r4;
  v_t := v_t || format(' perfil=%s pendente=%s', (select count(*) from public.profiles where id = v_r4),
                       (select count(*) from private.pending_registrations where user_id = v_r4));
  v_out := v_out || pg_temp.qa006x_chk('G06', 'R4', 'utilizador do Auth com o email por confirmar: sem perfil', 'pending perfil=0 pendente=1', v_t);

  -- G07: erro dentro do trigger (o email já é de outro perfil) não bloqueia a sessão
  insert into private.pending_registrations (user_id, full_name, notice_version, expires_at)
  values (v_r3, 'R3', v_notice, now() + interval '1 hour');
  v_t := pg_temp.qa006x_err(format('update auth.users set last_sign_in_at = clock_timestamp() where id = %L', v_r3));
  v_t := v_t || format(' sessao=%s perfil=%s',
                       (select last_sign_in_at > now() from auth.users where id = v_r3),
                       (select count(*) from public.profiles where id = v_r3));
  v_out := v_out || pg_temp.qa006x_chk('G07', 'R3', 'falha a criar o perfil (email de outro perfil): o início de sessão passa, sem perfil, só um WARNING',
    'ok sessao=t perfil=0', v_t);

  perform pg_temp.qa006x_act(v_r1);
  select count(*)::text into v_t from public.privacy_notice_acceptances;
  perform pg_temp.qa006x_act(v_c3);
  v_t := v_t || ' ' || pg_temp.qa006x_val('select count(*) from public.privacy_notice_acceptances')
      || ' ' || pg_temp.qa006x_err(format('insert into public.privacy_notice_acceptances (user_id, notice_version) values (%L, %L)', v_c3, v_notice));
  v_out := v_out || pg_temp.qa006x_chk('E15', 'R1, C3', 'aceitações: o próprio lê as suas; outro cliente 0; a app não escreve',
    '1 0 permission denied for table privacy_notice_acceptances/42501', v_t);

  -- ---------------------------------------------------------------------------
  -- 5. Auditoria e limites sem conteúdo
  -- ---------------------------------------------------------------------------
  reset role;
  select format('audit=%s limites=%s',
                (select string_agg(column_name::text, ',' order by column_name) from information_schema.columns
                  where table_schema = 'public' and table_name = 'public_request_audit'),
                (select string_agg(column_name::text, ',' order by column_name) from information_schema.columns
                  where table_schema = 'public' and table_name = 'public_request_limit_events'))
    into v_t;
  v_out := v_out || pg_temp.qa006x_chk('E16', 'servidor', 'auditoria só com ids e ação; limites sem cliente nem pedido',
    'audit=action,actor_id,client_id,created_at,id,office_id,public_request_id limites=created_at,id,kind,office_id,type_code', v_t);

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
    message = format(E'QA 006a extra: %s PASS, %s FAIL, %s RISCO (de %s linhas). Erro propositado: ROLLBACK feito, nada ficou gravado.\n%s',
                     v_pass, v_fail, v_risk, cardinality(v_out), array_to_string(v_out, E'\n'));
end
$qa$;
