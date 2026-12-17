-- =============================================================================
-- QA 008 Os meus seguros: casos extra (o que a matriz 008 não cobre)
-- Ficheiro : supabase/tests/008_qa_extra.sql
-- Data     : 2026-12-17
-- Spec     : docs/features/008-meus-seguros/02-spec.md (stories 1 a 6,
--            "Estados", "Dados e permissões"); contrato: 04-contract.md
-- Requer   : todas as migrações até 20261216130000_008b_deletion_text_v02.
--
-- COMO CORRER (SQL Editor do Supabase, ou API de gestão, como postgres)
--   Colar o ficheiro inteiro e correr. TERMINA SEMPRE EM ERRO, de propósito: o
--   erro é o relatório ("QA 008 extra: N PASS, N FAIL, N RISCO ...") e faz o
--   ROLLBACK de tudo (utilizadores, perfis, sessões, escritório, concessão,
--   seguros, notificações, pedidos de apagamento, registo da tarefa, mudanças
--   de catálogo e as auxiliares pg_temp.qx8_*).
--   NÃO correr às 08:07 UTC (a tarefa real usa o mesmo advisory lock), nem em
--   :00/:15/:30/:45 (public-requests-tick) nem nos minutos múltiplos de 5
--   (account-deletion-tick).
--   Simulação de papéis, do tempo (p_today da tarefa) e do fim da carência
--   igual à da matriz (supabase/tests/008_isolation_matrix.sql).
--   FAIL = o servidor faz o contrário da spec/contrato (bug no 05-qa.md).
--   RISCO = o comportamento é o descrito em "esperado" e fica para decisão.
--
-- Casos
--   P01  mediador e admin por TODAS as RPCs, com um id real e um inventado:
--        respostas iguais (sem oráculo de existência), 0 linhas nas leituras
--   P02  anónimo em todas as RPCs; utilizador sem perfil; perfil apagado
--        (deleted_at) com papel cliente
--   G01  3.4: seguro de outro, id inventado e nulo dão exatamente a mesma
--        resposta (mensagem, SQLSTATE, detail, hint) em ler/editar/apagar
--   G02  id que não é uuid ("abc", como num URL escrito à mão): erro de tipo
--        22P02, não not_found (a app tem de o tratar como "já não existe")
--   M01  limites do prémio: 0,01 grava; 3 casas, NaN, Infinity, -0 recusados
--   M02  datas infinity/-infinity recusadas; texto enorme recusado sem 500
--   M03  "Outra": 60 emojis grava, 61 recusa; só NBSP recusa; zero-width e
--        injeção SQL guardados como texto literal
--   M04  códigos: maiúsculas, espaços, valor de outra lista (district) e
--        tipo/seguradora desativados recusados; edição mantém os desativados
--   M05  nota: 200 emojis grava (o servidor conta caracteres), quebras de
--        linha guardadas, injeção literal
--   K01  idempotência: a chave de C1 usada por C2 cria o seguro de C2 (não
--        devolve o de C1); repetir no limite devolve replayed; nota com
--        espaços e 350.5 vs 350.50 contam como o mesmo conteúdo; depois de
--        apagar, a mesma chave cria outro; depois de editar devolve o editado
--   K02  limite 30 com concorrência: advisory lock por cliente antes da
--        contagem e unique (cliente, chave) (leitura do corpo ao vivo)
--   D01  apagar com aviso lido e por ler do mesmo seguro: sai só o por ler;
--        avisos de outros seguros e de outros tipos ficam; o lido continua no
--        sino e abre not_found
--   F01  find_my_client_insurances (6.2): acentos e maiúsculas, espaços no
--        meio, nome ignorado com código normal, tipo vazio/desconhecido,
--        mediador 0, outro cliente nunca, carência recusada
--   T01  avisos e carência: em carência nada; depois de cancelar, a corrida
--        seguinte manda só o aviso aplicável (30, não 60)
--   T02  avisos: cliente com apagamento cancelado no histórico recebe; perfil
--        apagado e perfil que deixou de ser cliente não recebem
--   T03  tarefa: tipo desativado continua a avisar com o nome; registo da
--        corrida sem dados pessoais; título dentro do CHECK (<= 200, sem <>)
--   C01  006b -> 008: todos os códigos da lista offer_insurer existem em
--        client_insurer (o atalho 6.1 pré-preenche sem perder a seguradora)
-- =============================================================================

do $qa$
declare
  v_tag   text := 'qx8-' || substr(replace(gen_random_uuid()::text, '-', ''), 1, 10);
  v_ver   text;
  v_cv    text;
  v_today date;
  v_a   uuid := gen_random_uuid();
  v_ma  uuid := gen_random_uuid(); v_adm uuid := gen_random_uuid();
  v_c1  uuid := gen_random_uuid(); v_c2 uuid := gen_random_uuid(); v_c3 uuid := gen_random_uuid();
  v_c4  uuid := gen_random_uuid(); v_c7 uuid := gen_random_uuid(); v_c8 uuid := gen_random_uuid();
  v_np  uuid := gen_random_uuid();   -- auth sem perfil
  v_cd  uuid := gen_random_uuid();   -- perfil apagado
  s3 uuid := gen_random_uuid(); s4 uuid := gen_random_uuid();
  k1 uuid := gen_random_uuid(); k2 uuid := gen_random_uuid(); k3 uuid := gen_random_uuid();
  i1 uuid; i2 uuid; i3 uuid; x uuid; y uuid; z uuid;
  t1 uuid; t2 uuid; t3 uuid; t4 uuid; t5 uuid;
  d1 uuid; d2 uuid;
  v_out   text[] := '{}';
  v_t     text;
  v_t2    text;
  v_n     int;
  v_pass  int; v_fail int; v_risk int;
begin
  -- ---------------------------------------------------------------------------
  -- 0. Auxiliares temporárias (desaparecem no ROLLBACK)
  -- ---------------------------------------------------------------------------
  execute $f$
    create function pg_temp.qx8_act(p_uid uuid, p_sid uuid default null, p_auth_age int default null,
                                    p_role text default 'authenticated') returns void language plpgsql as $b$
    begin
      reset role;
      if p_role = 'anon' then
        perform set_config('request.jwt.claims', '{"role":"anon"}', true);
        perform set_config('request.jwt.claim.sub', '', true);
        set local role anon;
      elsif p_role = 'postgres' then
        perform set_config('request.jwt.claims', '', true);
        perform set_config('request.jwt.claim.sub', '', true);
      else
        perform set_config('request.jwt.claims', jsonb_strip_nulls(jsonb_build_object(
          'sub', p_uid, 'role', 'authenticated', 'session_id', p_sid,
          'amr', case when p_auth_age is null then null else jsonb_build_array(jsonb_build_object(
                   'method', 'otp', 'timestamp', extract(epoch from now())::bigint - p_auth_age)) end))::text, true);
        perform set_config('request.jwt.claim.sub', p_uid::text, true);
        set local role authenticated;
      end if;
    end $b$ $f$;
  -- erro completo: mensagem/SQLSTATE/detail/hint
  execute $f$
    create function pg_temp.qx8_err(p_sql text) returns text language plpgsql as $b$
    declare v_d text; v_h text;
    begin
      execute p_sql;
      return 'ok';
    exception when others then
      get stacked diagnostics v_d = pg_exception_detail, v_h = pg_exception_hint;
      return sqlerrm || '/' || sqlstate || case when coalesce(v_d, '') <> '' then '/' || v_d else '' end
             || case when coalesce(v_h, '') <> '' then '/h:' || v_h else '' end;
    end $b$ $f$;
  execute $f$
    create function pg_temp.qx8_val(p_sql text) returns text language plpgsql as $b$
    declare v text;
    begin
      execute p_sql into v;
      return coalesce(v, 'null');
    exception when others then
      return 'ERR:' || sqlerrm || '/' || sqlstate;
    end $b$ $f$;
  execute $f$
    create function pg_temp.qx8_chk(p_id text, p_who text, p_desc text, p_exp text, p_got text,
                                    p_risk boolean default false) returns text
    language sql as $b$
      select format('%s | %s | %s | %s | esperado: %s | obtido: %s',
                    case when p_exp is distinct from p_got then 'FAIL' when p_risk then 'RISCO' else 'PASS' end,
                    p_id, p_who, p_desc, p_exp, p_got)
    $b$ $f$;
  execute $f$
    create function pg_temp.qx8_new(p_type text, p_insurer text, p_date date, p_premium numeric default null,
                                    p_other text default null, p_note text default null) returns uuid
    language sql as $b$
      select x.insurance_id from public.create_client_insurance(gen_random_uuid(), p_type, p_insurer, p_other,
                                                                p_date, p_premium, p_note) x
    $b$ $f$;
  execute $f$
    create function pg_temp.qx8_cnt(p_c uuid) returns int language sql as $b$
      select count(*)::int from public.notifications n
      where n.recipient_id = p_c and n.object_type = 'client_insurance'
    $b$ $f$;
  execute $f$
    create function pg_temp.qx8_kinds(p_c uuid) returns text language sql as $b$
      select coalesce(string_agg(n.kind, ',' order by n.created_at, n.kind desc), '-')
      from public.notifications n where n.recipient_id = p_c and n.object_type = 'client_insurance'
    $b$ $f$;
  execute $f$
    create function pg_temp.qx8_tick(p_c uuid, p_day date) returns text language plpgsql as $b$
    declare v_before int := pg_temp.qx8_cnt(p_c); v_res jsonb;
    begin
      v_res := private.client_insurances_tick(p_day);
      return (pg_temp.qx8_cnt(p_c) - v_before)::text
             || case when coalesce((v_res ->> 'failures')::int, -1) <> 0 then '!' || v_res::text else '' end;
    end $b$ $f$;

  -- ---------------------------------------------------------------------------
  -- 1. Preparação (como postgres)
  -- ---------------------------------------------------------------------------
  perform set_config('request.jwt.claims', '', true);
  perform set_config('request.jwt.claim.sub', '', true);
  if to_regclass('public.client_insurances') is null then
    raise exception 'Preparação: migração 008 por aplicar';
  end if;
  v_ver := public.current_consent_version();
  v_cv := private.account_deletion_text_version();
  v_today := private.pr_today();

  insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at,
                          raw_app_meta_data, raw_user_meta_data, created_at, updated_at, is_sso_user, is_anonymous,
                          last_sign_in_at)
  select u.id, '00000000-0000-0000-0000-000000000000'::uuid, 'authenticated', 'authenticated',
         v_tag || '-' || u.k || '@example.invalid', '', now(),
         '{"provider":"email","providers":["email"]}'::jsonb, '{}'::jsonb, now(), now(), false, false, now()
  from (values (v_ma, 'ma'), (v_adm, 'adm'), (v_c1, 'c1'), (v_c2, 'c2'), (v_c3, 'c3'), (v_c4, 'c4'),
               (v_c7, 'c7'), (v_c8, 'c8'), (v_np, 'np'), (v_cd, 'cd')) as u(id, k);
  insert into public.profiles (id, role, full_name, email)
  select u.id, u.r::public.app_role, v_tag || ' ' || upper(u.k), v_tag || '-' || u.k || '@example.invalid'
  from (values (v_ma, 'ma', 'mediador'), (v_adm, 'adm', 'admin'), (v_c1, 'c1', 'cliente'),
               (v_c2, 'c2', 'cliente'), (v_c3, 'c3', 'cliente'), (v_c4, 'c4', 'cliente'),
               (v_c7, 'c7', 'cliente'), (v_c8, 'c8', 'cliente'), (v_cd, 'cd', 'cliente')) as u(id, k, r);
  insert into auth.sessions (id, user_id) values (s3, v_c3), (s4, v_c4);
  insert into public.offices (id, name) values (v_a, v_tag || ' A');
  insert into public.office_members (user_id, office_id) values (v_ma, v_a);
  insert into public.consent_grants (client_id, office_id, status, consent_version, created_by)
  values (v_c1, v_a, 'ativa', v_ver, v_ma);

  -- Seguros de C1 (o alvo das tentativas)
  perform pg_temp.qx8_act(v_c1);
  select x.insurance_id into i1
  from public.create_client_insurance(k1, 'automovel', 'fidelidade', null, v_today + 100, 350.5, 'nota c1') x;
  i2 := pg_temp.qx8_new('automovel', 'outra', v_today + 40, null, 'Mútua dos Pescadores');

  -- ---------------------------------------------------------------------------
  -- P. Papéis
  -- ---------------------------------------------------------------------------
  v_t := '';
  foreach x in array array[v_ma, v_adm] loop
    perform pg_temp.qx8_act(x);
    y := gen_random_uuid();
    v_t := v_t || pg_temp.qx8_val('select count(*) from public.get_client_insurance_options()')
        || '|' || pg_temp.qx8_val('select count(*) from public.list_my_client_insurances()')
        || '|' || pg_temp.qx8_val('select count(*) from public.find_my_client_insurances(''automovel'', ''outra'', ''Mútua dos Pescadores'')')
        || '|' || (pg_temp.qx8_err(format('select * from public.get_my_client_insurance(%L)', i1))
                   = pg_temp.qx8_err(format('select * from public.get_my_client_insurance(%L)', y)))
        || '|' || pg_temp.qx8_err(format('select * from public.get_my_client_insurance(%L)', i1))
        || '|' || (pg_temp.qx8_err(format('select * from public.update_client_insurance(%L, ''automovel'', ''axa'', null, %L)', i1, v_today + 5))
                   = pg_temp.qx8_err(format('select * from public.update_client_insurance(%L, ''automovel'', ''axa'', null, %L)', y, v_today + 5)))
        || '|' || (pg_temp.qx8_err(format('select * from public.delete_client_insurance(%L)', i1))
                   = pg_temp.qx8_err(format('select * from public.delete_client_insurance(%L)', y)))
        || '|' || pg_temp.qx8_err(format('select * from public.create_client_insurance(%L, ''automovel'', ''fidelidade'', null, %L, 350.5, ''nota c1'')', k1, v_today + 100))
        || '|' || pg_temp.qx8_err('select * from public.get_account_deletion_preview()')
        || ' ';
  end loop;
  perform pg_temp.qx8_act(null, null, null, 'postgres');
  v_t := v_t || 'c1=' || (select count(*) from public.client_insurances where client_id = v_c1)
      || '/' || (select count(*) from public.client_insurances where client_id in (v_ma, v_adm));
  v_out := v_out || pg_temp.qx8_chk('P01', 'MA (concessão ativa de C1), ADM',
    'todas as RPCs: opções, lista e procura com 0 linhas; ler/editar/apagar com id real e inventado dão a mesma resposta (sem oráculo); criar com a chave de C1 recusado; página de apagar recusada; nada mexido',
    '0|0|0|true|not_authorized/42501|true|true|not_authorized/42501|not_authorized/42501 '
    || '0|0|0|true|not_authorized/42501|true|true|not_authorized/42501|not_authorized/42501 c1=2/0', v_t);

  perform pg_temp.qx8_act(null, null, null, 'anon');
  v_t := split_part(pg_temp.qx8_err('select * from public.get_client_insurance_options()'), '/', 2)
      || split_part(pg_temp.qx8_err('select * from public.list_my_client_insurances()'), '/', 2)
      || split_part(pg_temp.qx8_err(format('select * from public.get_my_client_insurance(%L)', i1)), '/', 2)
      || split_part(pg_temp.qx8_err(format('select * from public.create_client_insurance(gen_random_uuid(), ''automovel'', ''axa'', null, %L)', v_today + 5)), '/', 2)
      || split_part(pg_temp.qx8_err(format('select * from public.update_client_insurance(%L, ''automovel'', ''axa'', null, %L)', i1, v_today + 5)), '/', 2)
      || split_part(pg_temp.qx8_err(format('select * from public.delete_client_insurance(%L)', i1)), '/', 2)
      || split_part(pg_temp.qx8_err('select * from public.find_my_client_insurances(''automovel'')'), '/', 2);
  v_t := 'anon=' || v_t;
  foreach x in array array[v_np, v_cd] loop
    perform pg_temp.qx8_act(x);
    if x = v_cd then
      -- perfil já apagado (como depois do fim da carência, antes de o token
      -- expirar); o trigger de integridade só deixa no contexto do apagamento
      reset role;
      perform private.account_erasure_begin(v_cd, 'erase');
      update public.profiles set deleted_at = now() where id = v_cd;
      perform private.account_erasure_end();
      perform pg_temp.qx8_act(x);
    end if;
    v_t := v_t || ' ' || pg_temp.qx8_val('select count(*) from public.get_client_insurance_options()')
        || '|' || pg_temp.qx8_val('select count(*) from public.list_my_client_insurances()')
        || '|' || pg_temp.qx8_val('select count(*) from public.find_my_client_insurances(''automovel'')')
        || '|' || pg_temp.qx8_err(format('select * from public.get_my_client_insurance(%L)', i1))
        || '|' || pg_temp.qx8_err(format('select * from public.create_client_insurance(gen_random_uuid(), ''automovel'', ''axa'', null, %L)', v_today + 5));
  end loop;
  v_out := v_out || pg_temp.qx8_chk('P02', 'anon, sem perfil, perfil apagado',
    'anónimo recusado (42501) nas 7 RPCs; utilizador sem perfil e perfil apagado (deleted_at) com papel cliente: leituras 0 linhas, ações not_authorized',
    'anon=42501425014250142501425014250142501 0|0|0|not_authorized/42501|not_authorized/42501 0|0|0|not_authorized/42501|not_authorized/42501', v_t);

  -- ---------------------------------------------------------------------------
  -- G. Ids adivinhados (3.4)
  -- ---------------------------------------------------------------------------
  perform pg_temp.qx8_act(v_c2);
  y := gen_random_uuid();
  v_t := '';
  foreach v_t2 in array array[
      'select * from public.get_my_client_insurance(%s)',
      'select * from public.update_client_insurance(%s, ''automovel'', ''axa'', null, current_date + 5)',
      'select * from public.update_client_insurance(%s, ''xpto'', ''nao_existe'', null, date ''1999-01-01'', -5, ''<x>'')',
      'select * from public.update_client_insurance(%s, ''automovel'', ''fidelidade'', null, current_date + 100, 350.5, ''nota c1'')',
      'select * from public.delete_client_insurance(%s)'] loop
    v_t := v_t || (pg_temp.qx8_err(format(v_t2, quote_literal(i1) || '::uuid'))
                   = pg_temp.qx8_err(format(v_t2, quote_literal(y) || '::uuid')))::text
        || (pg_temp.qx8_err(format(v_t2, quote_literal(i1) || '::uuid'))
                   = pg_temp.qx8_err(format(v_t2, 'null::uuid')))::text
        || ':' || pg_temp.qx8_err(format(v_t2, quote_literal(i1) || '::uuid')) || ' ';
  end loop;
  perform pg_temp.qx8_act(v_c1);
  select v_t || 'C1:' || x.note || '/' || x.annual_premium into v_t from public.get_my_client_insurance(i1) x;
  v_out := v_out || pg_temp.qx8_chk('G01', 'C2 contra C1',
    'ler, editar (válido, inválido, igual ao original) e apagar o seguro de outro dão exatamente o mesmo erro (mensagem, SQLSTATE, detail, hint) que um id inventado e que null; o de C1 fica igual',
    'truetrue:not_found/P0002 truetrue:not_found/P0002 truetrue:not_found/P0002 truetrue:not_found/P0002 truetrue:not_found/P0002 C1:nota c1/350.50', v_t);

  perform pg_temp.qx8_act(v_c2);
  v_t := split_part(pg_temp.qx8_err('select * from public.get_my_client_insurance(''abc'')'), '/', 2)
      || ' ' || split_part(pg_temp.qx8_err('select * from public.delete_client_insurance(''abc'')'), '/', 2);
  v_out := v_out || pg_temp.qx8_chk('G02', 'C2',
    'id que não é uuid (URL escrito à mão /cliente/seguros/abc): o servidor responde 22P02 (tipo), não not_found. A app tem de mapear 22P02 para "Este seguro já não existe" (ver BUG no 05-qa)',
    '22P02 22P02', v_t, true);

  -- ---------------------------------------------------------------------------
  -- M. Inputs nos limites e maliciosos (1.1, 1.2)
  -- ---------------------------------------------------------------------------
  perform pg_temp.qx8_act(v_c2);
  v_t := pg_temp.qx8_val(format('select annual_premium from public.create_client_insurance(gen_random_uuid(), ''pets'', ''axa'', null, %L, 0.01)', v_today + 10))
      || ' ' || pg_temp.qx8_err(format('select * from public.create_client_insurance(gen_random_uuid(), ''pets'', ''axa'', null, %L, 99999.994)', v_today + 10))
      || ' ' || pg_temp.qx8_err(format('select * from public.create_client_insurance(gen_random_uuid(), ''pets'', ''axa'', null, %L, ''NaN''::numeric)', v_today + 10))
      || ' ' || pg_temp.qx8_err(format('select * from public.create_client_insurance(gen_random_uuid(), ''pets'', ''axa'', null, %L, ''Infinity''::numeric)', v_today + 10))
      || ' ' || pg_temp.qx8_err(format('select * from public.create_client_insurance(gen_random_uuid(), ''pets'', ''axa'', null, %L, -0.0)', v_today + 10))
      || ' ' || pg_temp.qx8_err(format('select * from public.create_client_insurance(gen_random_uuid(), ''pets'', ''axa'', null, %L, 1.001)', v_today + 10));
  v_out := v_out || pg_temp.qx8_chk('M01', 'C2', 'prémio: 0,01 grava; 3 casas (99 999,994 e 1,001), NaN, Infinity e -0 recusados no campo',
    '0.01 invalid_input/22023/annual_premium invalid_input/22023/annual_premium invalid_input/22023/annual_premium invalid_input/22023/annual_premium invalid_input/22023/annual_premium', v_t);

  v_t := pg_temp.qx8_err('select * from public.create_client_insurance(gen_random_uuid(), ''pets'', ''axa'', null, ''infinity''::date)')
      || ' ' || pg_temp.qx8_err('select * from public.create_client_insurance(gen_random_uuid(), ''pets'', ''axa'', null, ''-infinity''::date)')
      || ' ' || pg_temp.qx8_err(format('select * from public.create_client_insurance(gen_random_uuid(), ''pets'', ''axa'', null, %L, null, %L)', v_today + 10, repeat('x', 100000)))
      || ' ' || pg_temp.qx8_err(format('select * from public.create_client_insurance(gen_random_uuid(), ''pets'', ''outra'', %L, %L)', repeat('y', 100000), v_today + 10));
  v_out := v_out || pg_temp.qx8_chk('M02', 'C2', 'datas infinity e -infinity recusadas; nota e nome de 100 000 caracteres recusados no campo (sem erro interno)',
    'invalid_input/22023/renewal_date invalid_input/22023/renewal_date invalid_input/22023/note invalid_input/22023/insurer_other', v_t);

  v_t := pg_temp.qx8_val(format('select char_length(insurer_other) from public.create_client_insurance(gen_random_uuid(), ''pets'', ''outra'', %L, %L)', repeat(U&'\+01F600', 60), v_today + 10))
      || ' ' || pg_temp.qx8_err(format('select * from public.create_client_insurance(gen_random_uuid(), ''pets'', ''outra'', %L, %L)', repeat(U&'\+01F600', 61), v_today + 10))
      || ' ' || pg_temp.qx8_err(format('select * from public.create_client_insurance(gen_random_uuid(), ''pets'', ''outra'', %L, %L)', U&'\00A0\00A0', v_today + 10))
      || ' ' || pg_temp.qx8_val(format('select char_length(insurer_other) from public.create_client_insurance(gen_random_uuid(), ''pets'', ''outra'', %L, %L)', U&'\200B', v_today + 10))
      || ' ' || pg_temp.qx8_val(format('select insurer_label from public.create_client_insurance(gen_random_uuid(), ''pets'', ''outra'', %L, %L)', $s$x'); drop table public.client_insurances; --$s$, v_today + 10));
  perform pg_temp.qx8_act(null, null, null, 'postgres');
  v_t := v_t || ' tabela=' || (to_regclass('public.client_insurances') is not null);
  v_out := v_out || pg_temp.qx8_chk('M03', 'C2', '"Outra": 60 emojis grava (60 caracteres), 61 recusa; só NBSP recusa; um zero-width (U+200B) grava como nome invisível de 1 caráter (RISCO: cartão com nome vazio à vista); injeção SQL fica texto literal',
    '60 invalid_input/22023/insurer_other invalid_input/22023/insurer_other 1 x''); drop table public.client_insurances; -- tabela=true', v_t, true);

  -- Desativar um tipo e uma seguradora (como postgres; desfeito no ROLLBACK)
  perform pg_temp.qx8_act(v_c2);
  x := pg_temp.qx8_new('obras', 'zurich', v_today + 10);
  reset role;
  update public.insurance_types set active = false where code = 'obras';
  update public.public_request_options set active = false where list_code = 'client_insurer' and value = 'zurich';
  perform pg_temp.qx8_act(v_c2);
  v_t := pg_temp.qx8_err(format('select * from public.create_client_insurance(gen_random_uuid(), ''AUTOMOVEL'', ''axa'', null, %L)', v_today + 10))
      || ' ' || pg_temp.qx8_err(format('select * from public.create_client_insurance(gen_random_uuid(), '' automovel'', ''axa'', null, %L)', v_today + 10))
      || ' ' || pg_temp.qx8_err(format('select * from public.create_client_insurance(gen_random_uuid(), ''automovel'', ''AXA'', null, %L)', v_today + 10))
      || ' ' || pg_temp.qx8_err(format('select * from public.create_client_insurance(gen_random_uuid(), ''automovel'', ''lisboa'', null, %L)', v_today + 10))
      || ' ' || pg_temp.qx8_err(format('select * from public.create_client_insurance(gen_random_uuid(), ''obras'', ''axa'', null, %L)', v_today + 10))
      || ' ' || pg_temp.qx8_err(format('select * from public.create_client_insurance(gen_random_uuid(), ''pets'', ''zurich'', null, %L)', v_today + 10))
      || ' ' || pg_temp.qx8_val(format('select type_name || ''/'' || insurer_label || ''/'' || note from public.update_client_insurance(%L, ''obras'', ''zurich'', null, %L, null, ''editada'')', x, v_today + 10))
      || ' ' || pg_temp.qx8_err(format('select * from public.update_client_insurance(%L, ''obras'', ''axa'', null, %L)', i1, v_today + 10))
      || ' opcoes=' || pg_temp.qx8_val('select (types @> ''[{"value":"obras"}]'')::text || (insurers @> ''[{"value":"zurich"}]'')::text from public.get_client_insurance_options()')
      || ' lista=' || pg_temp.qx8_val(format('select type_name from public.list_my_client_insurances() where insurance_id = %L', x));
  v_out := v_out || pg_temp.qx8_chk('M04', 'C2', 'códigos com maiúsculas, espaço à frente, valor de outra lista (lisboa) recusados; tipo e seguradora desativados recusados ao criar; um seguro que já os tem edita-se e continua na lista; noutro seguro (de outro) not_found; opções sem eles',
    'invalid_input/22023/type invalid_input/22023/type invalid_input/22023/insurer invalid_input/22023/insurer invalid_input/22023/type invalid_input/22023/insurer Obras/Zurich/editada not_found/P0002 opcoes=falsefalse lista=Obras', v_t);

  v_t := pg_temp.qx8_val(format('select char_length(note) from public.create_client_insurance(gen_random_uuid(), ''pets'', ''axa'', null, %L, null, %L)', v_today + 10, repeat(U&'\+01F436', 200)))
      || ' ' || pg_temp.qx8_err(format('select * from public.create_client_insurance(gen_random_uuid(), ''pets'', ''axa'', null, %L, null, %L)', v_today + 10, repeat(U&'\+01F436', 201)))
      || ' ' || pg_temp.qx8_val(format('select replace(replace(note, E''\n'', ''\n''), E''\t'', ''\t'') from public.create_client_insurance(gen_random_uuid(), ''pets'', ''axa'', null, %L, null, %L)', v_today + 10, E'linha 1\nlinha\t2'))
      || ' ' || pg_temp.qx8_val(format('select note from public.create_client_insurance(gen_random_uuid(), ''pets'', ''axa'', null, %L, null, %L)', v_today + 10, $s$'; delete from public.notifications; --$s$));
  v_out := v_out || pg_temp.qx8_chk('M05', 'C2', 'nota: 200 emojis grava (o servidor conta caracteres, a app conta unidades UTF-16: ver BUG), 201 recusa; quebra de linha e tab guardadas; injeção fica literal',
    '200 invalid_input/22023/note linha 1\nlinha\t2 ''; delete from public.notifications; --', v_t);

  -- ---------------------------------------------------------------------------
  -- K. Idempotência (1.4) e concorrência no limite
  -- ---------------------------------------------------------------------------
  perform pg_temp.qx8_act(v_c3, s3, 120);
  select (x.insurance_id = i1)::text || '/' || x.replayed::text into v_t
  from public.create_client_insurance(k1, 'automovel', 'fidelidade', null, v_today + 100, 350.5, 'nota c1') x;
  v_t := 'chaveC1=' || v_t;
  select x.insurance_id into y from public.create_client_insurance(k2, 'pets', 'axa', null, v_today + 10, 350.5, 'nota') x;
  select v_t || ' espacos=' || x.replayed || '/' || (x.insurance_id = y) into v_t
  from public.create_client_insurance(k2, 'pets', 'axa', null, v_today + 10, 350.50, '   nota   ') x;
  perform public.update_client_insurance(y, 'pets', 'axa', null, v_today + 12, null, 'editada');
  select v_t || ' editado=' || x.replayed || '/' || x.note || '/' || x.days_left into v_t
  from public.create_client_insurance(k2, 'pets', 'axa', null, v_today + 10, 350.5, 'nota') x;
  perform public.delete_client_insurance(y);
  select v_t || ' apagado=' || x.replayed || '/' || (x.insurance_id <> y) into v_t
  from public.create_client_insurance(k2, 'pets', 'axa', null, v_today + 10, 350.5, 'nota') x;
  -- encher até 30 e repetir a última chave no limite
  v_n := (select count(*) from public.list_my_client_insurances());
  for v_n in v_n + 1 .. 29 loop
    perform pg_temp.qx8_new('vida', 'metlife', v_today + 200);
  end loop;
  select x.insurance_id into z from public.create_client_insurance(k3, 'vida', 'real_vida', null, v_today + 300) x;
  select v_t || ' limite=' || pg_temp.qx8_val('select count(*) from public.list_my_client_insurances()')
      || '/' || x.replayed || '/' || (x.insurance_id = z) into v_t
  from public.create_client_insurance(k3, 'vida', 'real_vida', null, v_today + 300) x;
  v_t := v_t || ' novo=' || pg_temp.qx8_err(format('select * from public.create_client_insurance(gen_random_uuid(), ''vida'', ''real_vida'', null, %L)', v_today + 300))
      || ' outraCoisa=' || pg_temp.qx8_err(format('select * from public.create_client_insurance(%L, ''vida'', ''real_vida'', null, %L)', k3, v_today + 301));
  perform pg_temp.qx8_act(v_c1);
  v_t := v_t || ' C1=' || pg_temp.qx8_val('select count(*) from public.list_my_client_insurances()');
  v_out := v_out || pg_temp.qx8_chk('K01', 'C3 (e C1)',
    'a chave de C1 usada por C3 cria o seguro de C3 (não devolve o de C1); nota com espaços e 350.5/350.50 contam como o mesmo; depois de editar devolve o editado; depois de apagar cria outro; no limite a mesma chave devolve replayed, outra chave dá insurance_limit, a mesma chave com outro conteúdo dá idempotency_key_reused (a chave é verificada antes do limite)',
    'chaveC1=false/false espacos=true/true editado=true/editada/12 apagado=false/true limite=30/true/true novo=insurance_limit/54000/30 outraCoisa=idempotency_key_reused/22023 C1=2', v_t);

  select format('lock=%s antesDaContagem=%s unique=%s',
                (position('pg_advisory_xact_lock' in p.prosrc) > 0)::text,
                (position('pg_advisory_xact_lock' in p.prosrc) < position('count(*)' in p.prosrc))::text,
                (exists (select 1 from pg_constraint c where c.conrelid = 'public.client_insurances'::regclass
                        and c.contype = 'u' and pg_get_constraintdef(c.oid) = 'UNIQUE (client_id, idempotency_key)'))::text)
    into v_t
  from pg_proc p where p.oid = 'public.create_client_insurance(uuid, text, text, text, date, numeric, text)'::regprocedure;
  v_out := v_out || pg_temp.qx8_chk('K02', 'servidor',
    'limite 30 com pedidos em paralelo: advisory lock por cliente tomado antes de contar (o 2.º pedido espera e conta o 1.º); unique (cliente, chave) como rede para o toque duplo. Concorrência real não testável numa só transação',
    'lock=true antesDaContagem=true unique=true', v_t, true);

  -- ---------------------------------------------------------------------------
  -- D. Apagar com avisos lidos e por ler (3.3, 4.5)
  -- ---------------------------------------------------------------------------
  perform pg_temp.qx8_act(v_c7);
  t1 := pg_temp.qx8_new('automovel', 'axa', v_today + 45);   -- 60 hoje, 30 a d+15
  t2 := pg_temp.qx8_new('pets', 'axa', v_today + 20);        -- 30 hoje
  reset role;
  perform private.client_insurances_tick(v_today);
  perform private.client_insurances_tick(v_today + 15);
  -- um aviso de outro tipo ao mesmo cliente
  perform private.notify(v_c7, 'acesso_retirado', 'Outro aviso', null, null, null);
  perform pg_temp.qx8_act(v_c7);
  perform public.set_notification_read(n.id, true)
  from public.notifications n where n.recipient_id = v_c7 and n.object_id = t1 and n.kind = 'renovacao_60';
  v_t := 'antes=' || pg_temp.qx8_val('select count(*) from public.list_my_notifications(100, 0)')
      || ' ' || pg_temp.qx8_val(format('select deleted || ''/'' || notifications_deleted from public.delete_client_insurance(%L)', t1));
  reset role;
  v_t := v_t || ' ficam=' || (select string_agg(coalesce(n.kind, '?') || ':' || (n.read_at is not null), ',' order by n.kind)
                              from public.notifications n where n.recipient_id = v_c7);
  perform pg_temp.qx8_act(v_c7);
  v_t := v_t || ' sino=' || pg_temp.qx8_val('select count(*) from public.list_my_notifications(100, 0)')
      || ' abrir=' || pg_temp.qx8_err(format('select * from public.get_my_client_insurance(%L)', t1))
      || ' outro=' || pg_temp.qx8_val(format('select days_left from public.get_my_client_insurance(%L)', t2));
  v_out := v_out || pg_temp.qx8_chk('D01', 'C7',
    'seguro com o aviso de 60 lido e o de 30 por ler: apagar tira só o por ler; ficam o lido, o aviso do outro seguro e o aviso de outro tipo; o lido abre not_found ("Este seguro já não existe")',
    'antes=4 true/1 ficam=acesso_retirado:false,renovacao_30:false,renovacao_60:true sino=3 abrir=not_found/P0002 outro=20', v_t);

  -- ---------------------------------------------------------------------------
  -- F. Procura 6.2
  -- ---------------------------------------------------------------------------
  perform pg_temp.qx8_act(v_c1);
  v_t := pg_temp.qx8_val('select count(*) from public.find_my_client_insurances(''automovel'', ''outra'', ''MÚTUA DOS PESCADORES'')')
      || ' ' || pg_temp.qx8_val('select count(*) from public.find_my_client_insurances(''automovel'', ''outra'', ''Mútua   dos  Pescadores'')')
      || ' ' || pg_temp.qx8_val('select count(*) from public.find_my_client_insurances(''automovel'', ''fidelidade'', ''qualquer coisa'')')
      || ' ' || pg_temp.qx8_val('select count(*) from public.find_my_client_insurances(''automovel'', null, ''Mútua dos Pescadores'')')
      || ' ' || pg_temp.qx8_val('select count(*) from public.find_my_client_insurances('''')')
      || ' ' || pg_temp.qx8_val('select count(*) from public.find_my_client_insurances(''xpto'')')
      || ' ' || pg_temp.qx8_val('select count(*) from public.find_my_client_insurances(''pets'', ''axa'')');
  perform pg_temp.qx8_act(v_c3, s3, 120);
  v_t := v_t || ' C3=' || pg_temp.qx8_val(format('select count(*) from public.find_my_client_insurances(''automovel'') where insurance_id in (%L, %L)', i1, i2));
  select x.deletion_id into d1 from public.request_account_deletion(gen_random_uuid(), 'APAGAR', v_cv) x;
  v_t := v_t || ' carencia=' || pg_temp.qx8_err('select * from public.find_my_client_insurances(''pets'')')
      || ' ' || pg_temp.qx8_err('select * from public.get_client_insurance_options()');
  perform public.cancel_account_deletion();
  v_out := v_out || pg_temp.qx8_chk('F01', 'C1, C3',
    'procura: Outra com maiúsculas acentuadas e espaços no meio encontra; nome ignorado com código normal; sem seguradora = qualquer do tipo; tipo vazio e desconhecido 0; outro tipo 0; seguros de outro cliente nunca; em carência recusada com account_deletion_pending (leituras incluídas)',
    '1 1 1 2 0 0 0 C3=0 carencia=account_deletion_pending/42501 account_deletion_pending/42501', v_t);

  -- ---------------------------------------------------------------------------
  -- T. Avisos com conta em carência, cancelada, apagada e com outro papel
  -- ---------------------------------------------------------------------------
  perform pg_temp.qx8_act(v_c4, s4, 120);
  t3 := pg_temp.qx8_new('saude', 'medis', v_today + 31);   -- dia 0 seria o de 60
  select x.deletion_id into d2 from public.request_account_deletion(gen_random_uuid(), 'APAGAR', v_cv) x;
  reset role;
  v_t := 'carencia=' || pg_temp.qx8_tick(v_c4, v_today) || pg_temp.qx8_tick(v_c4, v_today + 1);
  perform pg_temp.qx8_act(v_c4, s4, 120);
  perform public.cancel_account_deletion();
  reset role;
  v_t := v_t || ' cancelada=' || pg_temp.qx8_tick(v_c4, v_today + 2) || pg_temp.qx8_tick(v_c4, v_today + 2)
      || ' ' || pg_temp.qx8_kinds(v_c4);
  v_out := v_out || pg_temp.qx8_chk('T01', 'C4, tarefa',
    'em carência (dias 0 e 1, 31 e 30 dias) nenhum aviso; depois de cancelar, a corrida seguinte (29 dias) manda só o de 30, uma vez (4.3, 4.6)',
    'carencia=00 cancelada=10 renovacao_30', v_t);

  -- C3 já tem um apagamento cancelado no histórico (F01): recebe avisos
  -- (C3 está no limite de 30 desde K01: apaga um antes)
  perform pg_temp.qx8_act(v_c3, s3, 120);
  perform public.delete_client_insurance(z);
  t4 := pg_temp.qx8_new('automovel', 'axa', v_today + 60);
  -- C8: seguro e depois o perfil passa a apagado / outro papel (como postgres)
  perform pg_temp.qx8_act(v_c8);
  t5 := pg_temp.qx8_new('automovel', 'axa', v_today + 30);
  reset role;
  perform private.account_erasure_begin(v_c8, 'erase');
  update public.profiles set deleted_at = now() where id = v_c8;
  perform private.account_erasure_end();
  v_t := 'historico=' || (select status from public.account_deletions where id = d1)
      || ':' || pg_temp.qx8_tick(v_c3, v_today + 3) || ' apagado=' || pg_temp.qx8_cnt(v_c8);
  perform private.account_erasure_begin(v_c8, 'erase');
  update public.profiles set deleted_at = null, role = 'mediador' where id = v_c8;
  perform private.account_erasure_end();
  v_t := v_t || ' mediador=' || pg_temp.qx8_tick(v_c8, v_today + 4);
  update public.profiles set role = 'cliente' where id = v_c8;
  v_t := v_t || ' cliente=' || pg_temp.qx8_tick(v_c8, v_today + 5);
  v_out := v_out || pg_temp.qx8_chk('T02', 'C3, C8, tarefa',
    'cliente com apagamento cancelado no histórico recebe (57 dias -> 60); perfil apagado e perfil que passou a mediador não recebem; de volta a cliente recebe (25 dias -> 30)',
    'historico=cancelado:1 apagado=0 mediador=0 cliente=1', v_t);

  -- T03: tipo desativado continua a avisar; registo sem dados pessoais; título
  perform pg_temp.qx8_act(v_c8);
  y := pg_temp.qx8_new('acidentes_trabalho_variavel', 'outra', v_today + 60, 9999.99, repeat('Z', 60), repeat('n', 200));
  reset role;
  v_n := (select coalesce(max(id), 0) from private.client_insurance_task_log);
  -- x (obras, de C2, 10 dias) recebeu o de 30 na corrida do dia 0 de D01,
  -- já com o tipo desativado (M04)
  v_t := 'novo=' || pg_temp.qx8_tick(v_c8, v_today);
  -- (instrução separada: a mesma instrução não vê o que a tarefa acabou de escrever)
  v_t := v_t || ' obrasDesativado=' || (select count(*) from public.notifications n
                                 where n.object_id = x and n.kind = 'renovacao_30' and n.title like '%: Obras')
      || ' longo=' || coalesce((select string_agg((char_length(n.title) <= 200 and n.title !~ '[<>]'
                                                   and position('ZZZ' in n.title) = 0)::text || ':' || n.title, ',')
                                from public.notifications n where n.object_id = y), 'sem aviso')
      || ' registo=' || coalesce((select string_agg(distinct k, ',' order by k)
                                  from private.client_insurance_task_log g, jsonb_object_keys(coalesce(g.counts, '{}')) k
                                  where g.id > v_n), 'vazio')
      || ' semIds=' || (not exists (select 1 from private.client_insurance_task_log g
                                    where g.id > v_n and g.counts::text ~ '[0-9a-f]{8}-[0-9a-f]{4}-'))::text;
  v_out := v_out || pg_temp.qx8_chk('T03', 'tarefa',
    'tipo desativado depois de registado continua a avisar (com o nome); título com o nome de tipo mais longo cabe no CHECK e não leva a seguradora; o registo da corrida só tem contagens (sem ids nem dados pessoais)',
    'novo=1 obrasDesativado=1 longo=true:' || 'Renovação a ' || private.cin_date_short(v_today + 60) || ': '
      || (select t.name from public.insurance_types t where t.code = 'acidentes_trabalho_variavel') || ' registo=failures,notices_30,notices_60,today semIds=true', v_t);

  -- ---------------------------------------------------------------------------
  -- C. 006b -> 008 (atalho 6.1)
  -- ---------------------------------------------------------------------------
  select format('fora=%s outra=%s',
                (select count(*) from public.public_request_options o where o.list_code = 'offer_insurer'
                   and not exists (select 1 from public.public_request_options c
                                   where c.list_code = 'client_insurer' and c.value = o.value)),
                (exists (select 1 from public.public_request_options o where o.list_code = 'offer_insurer' and o.value = 'outra'))::text)
    into v_t;
  v_out := v_out || pg_temp.qx8_chk('C01', 'servidor',
    'todos os códigos de seguradora das ofertas (006b) existem na lista dos seguros: o atalho 6.1 pré-preenche a seguradora sem a perder',
    'fora=0 outra=true', v_t);

  -- ---------------------------------------------------------------------------
  -- Relatório. O erro é propositado: obriga ao ROLLBACK de tudo.
  -- ---------------------------------------------------------------------------
  reset role;
  perform set_config('request.jwt.claims', '', true);
  perform set_config('request.jwt.claim.sub', '', true);
  select count(*) filter (where o like 'PASS%'), count(*) filter (where o like 'FAIL%'),
         count(*) filter (where o like 'RISCO%')
    into v_pass, v_fail, v_risk
  from unnest(v_out) as o;

  raise exception using
    errcode = 'P0001',
    message = format(E'QA 008 extra: %s PASS, %s FAIL, %s RISCO (de %s linhas). Erro propositado: ROLLBACK feito, nada ficou gravado.\n%s',
                     v_pass, v_fail, v_risk, cardinality(v_out), array_to_string(v_out, E'\n'));
end
$qa$;
