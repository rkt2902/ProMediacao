-- =============================================================================
-- QA 004a2 Correções da leitura: normalização sem acentos e a mesma chave
-- várias vezes na leitura de um ficheiro
-- Ficheiro : supabase/tests/004a2_reading_fixes.sql
-- Data     : 2026-12-01
-- Requer   : 001 a 001e, 002, 003, 003b, 003c, 004a e
--            20261201140000_004a2_reading_fixes.
--
-- COMO CORRER (SQL Editor do Supabase, ou API de gestão, como postgres)
--   Colar o ficheiro inteiro e correr. TERMINA SEMPRE EM ERRO, de propósito: o
--   erro é o relatório ("QA 004a2: N PASS, N FAIL ...") e faz o ROLLBACK de tudo
--   (utilizadores, escritórios, concessões, pedidos, objetos, ficheiros, ficha e
--   as funções auxiliares pg_temp.qa4a2_*).
--
-- COMO SIMULA (igual à 004a)
--   Papéis: set local role authenticated|anon + request.jwt.claims e
--   request.jwt.claim.sub. Upload = INSERT em storage.objects como postgres.
--
-- Dados (novos, @example.invalid, nomes "qa004a2-..."):
--   escritórios A e B; MA (A), MB (B); C1 (ativa A); anónimo.
--   R1 Automóvel de C1 para A (enviado: etapa 2).
-- =============================================================================

do $qa$
declare
  v_tag  text := 'qa004a2-' || substr(replace(gen_random_uuid()::text, '-', ''), 1, 10);
  v_ver  text;
  v_a    uuid := gen_random_uuid();
  v_b    uuid := gen_random_uuid();
  v_ma   uuid := gen_random_uuid();
  v_mb   uuid := gen_random_uuid();
  v_c1   uuid := gen_random_uuid();
  r1 uuid;
  i_cc uuid; i_morada uuid; i_carta uuid; i_dua uuid;
  f_cc uuid; f_carta uuid; f_dua uuid;
  c_id  uuid;
  v_out text[] := '{}';
  v_t   text;
  v_j   jsonb;
  v_pass int; v_fail int;
begin
  -- ---------------------------------------------------------------------------
  -- 0. Auxiliares temporárias (desaparecem no ROLLBACK)
  -- ---------------------------------------------------------------------------
  execute $f$
    create function pg_temp.qa4a2_act(p_uid uuid) returns void language plpgsql as $b$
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
    create function pg_temp.qa4a2_try(p_sql text) returns text language plpgsql as $b$
    begin
      execute p_sql;
      return 'ok';
    exception when others then
      return sqlerrm;
    end $b$ $f$;
  execute $f$
    create function pg_temp.qa4a2_val(p_sql text) returns text language plpgsql as $b$
    declare v text;
    begin
      execute p_sql into v;
      return coalesce(v, 'null');
    exception when others then
      return 'ERR:' || sqlerrm;
    end $b$ $f$;
  execute $f$
    create function pg_temp.qa4a2_attach(p_client uuid, p_req uuid, p_item uuid, p_name text) returns uuid
    language plpgsql as $b$
    declare v_path text := p_client::text || '/' || gen_random_uuid()::text || '.jpg'; v_link uuid;
    begin
      reset role;
      insert into storage.objects (bucket_id, name, owner, owner_id, metadata)
      values ('request-files', v_path, p_client, p_client::text, '{"size": 2000, "mimetype": "image/jpeg"}'::jsonb);
      perform pg_temp.qa4a2_act(p_client);
      select x.link_id into v_link from public.attach_new_file(p_req, p_item, v_path, p_name) x;
      return v_link;
    end $b$ $f$;
  execute $f$
    create function pg_temp.qa4a2_fill_submit(p_client uuid, p_req uuid) returns void
    language plpgsql as $b$
    declare it record;
    begin
      for it in select i.id, i.kind, i.label from public.request_items i where i.request_id = p_req order by i.position loop
        if it.kind = 'D' then
          perform pg_temp.qa4a2_attach(p_client, p_req, it.id, left(it.label, 40) || '.jpg');
        else
          perform pg_temp.qa4a2_act(p_client);
          perform public.save_item_answer(it.id, case when it.label = 'Morada' then 'Rua da Conceição, 3, Lisboa'
                                                      else 'Resposta a ' || it.label end);
        end if;
      end loop;
      perform pg_temp.qa4a2_act(p_client);
      perform public.submit_request(p_req);
      reset role;
    end $b$ $f$;
  -- leitura: devolve "field_count/filled_count/conflict_count/invalid_count" ou a mensagem do erro
  execute $f$
    create function pg_temp.qa4a2_read(p_req uuid, p_file uuid, p_reading jsonb) returns text
    language plpgsql as $b$
    declare v text;
    begin
      select format('%s/%s/%s/%s', x.field_count, x.filled_count, x.conflict_count, x.invalid_count) into v
      from public.save_document_reading(p_req, p_file, p_reading) x;
      return v;
    exception when others then
      return sqlerrm;
    end $b$ $f$;
  -- estado de um campo: "valor|em_conflito|estado|valores dos candidatos (pela ordem)"
  execute $f$
    create function pg_temp.qa4a2_field(p_req uuid, p_key text) returns text
    language plpgsql as $b$
    declare v text;
    begin
      select coalesce(g.value, 'vazio') || '|' || g.in_conflict || '|' || g.status || '|'
             || coalesce((select string_agg(c ->> 'value', ';' order by n) from jsonb_array_elements(g.candidates)
                          with ordinality as t(c, n)), '-')
        into v
      from public.get_form(p_req) g where g.field_key = p_key;
      return coalesce(v, 'sem_linha');
    exception when others then
      return 'ERR:' || sqlerrm;
    end $b$ $f$;
  execute $f$
    create function pg_temp.qa4a2_chk(p_id text, p_who text, p_desc text, p_exp text, p_got text) returns text
    language sql as $b$
      select format('%s | %s | %s | %s | esperado: %s | obtido: %s',
                    case when p_exp = p_got then 'PASS' else 'FAIL' end, p_id, p_who, p_desc, p_exp, p_got)
    $b$ $f$;

  -- ---------------------------------------------------------------------------
  -- 1. Preparação (como postgres)
  -- ---------------------------------------------------------------------------
  perform set_config('request.jwt.claims', '', true);
  perform set_config('request.jwt.claim.sub', '', true);
  if to_regclass('public.form_field_candidates_doc_value_uidx') is null then
    raise exception 'Preparação: migração 004a2 por aplicar';
  end if;
  v_ver := public.current_consent_version();

  insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at,
                          raw_app_meta_data, raw_user_meta_data, created_at, updated_at, is_sso_user, is_anonymous,
                          last_sign_in_at)
  select u.id, '00000000-0000-0000-0000-000000000000'::uuid, 'authenticated', 'authenticated',
         v_tag || '-' || u.k || '@example.invalid', '', now(),
         '{"provider":"email","providers":["email"]}'::jsonb, '{}'::jsonb, now(), now(), false, false, now()
  from (values (v_ma, 'ma'), (v_mb, 'mb'), (v_c1, 'c1')) as u(id, k);
  insert into public.profiles (id, role, full_name, email)
  select u.id, u.r::public.app_role, v_tag || ' ' || upper(u.k), v_tag || '-' || u.k || '@example.invalid'
  from (values (v_ma, 'ma', 'mediador'), (v_mb, 'mb', 'mediador'), (v_c1, 'c1', 'cliente')) as u(id, k, r);
  insert into public.offices (id, name) values (v_a, v_tag || ' Escritório A'), (v_b, v_tag || ' Escritório B');
  insert into public.office_members (user_id, office_id) values (v_ma, v_a), (v_mb, v_b);
  insert into public.consent_grants (client_id, office_id, status, consent_version, created_by)
    values (v_c1, v_a, 'ativa', v_ver, v_ma);

  perform pg_temp.qa4a2_act(v_ma);
  select x.request_id into r1 from public.create_requests(v_c1, jsonb_build_array(jsonb_build_object('type_code', 'automovel',
    'items', (select jsonb_agg(jsonb_build_object('catalog_item_id', i.id) order by i.position)
              from public.insurance_type_items i where i.type_code = 'automovel' and i.active))), false, null) x;
  reset role;
  select id into i_cc     from public.request_items where request_id = r1 and position = 1;
  select id into i_morada from public.request_items where request_id = r1 and position = 2;
  select id into i_carta  from public.request_items where request_id = r1 and position = 3;
  select id into i_dua    from public.request_items where request_id = r1 and position = 4;
  perform pg_temp.qa4a2_fill_submit(v_c1, r1);
  select l.file_id into f_cc    from public.request_files l where l.request_item_id = i_cc;
  select l.file_id into f_carta from public.request_files l where l.request_item_id = i_carta;
  select l.file_id into f_dua   from public.request_files l where l.request_item_id = i_dua;

  -- ---------------------------------------------------------------------------
  -- 2. Esquema e normalização (como postgres)
  -- ---------------------------------------------------------------------------
  v_t := (select n.nspname from pg_extension e join pg_namespace n on n.oid = e.extnamespace where e.extname = 'unaccent')
      || ' ' || (select p.provolatile::text || ':' || coalesce(array_to_string(p.proconfig, ','), '-') || ':'
                        || (not has_function_privilege('anon', p.oid, 'execute')
                            and not has_function_privilege('authenticated', p.oid, 'execute'))
                 from pg_proc p where p.oid = 'private.norm_value(text)'::regprocedure)
      || ' ' || (select count(*) from pg_depend d where d.refobjid = 'private.norm_value(text)'::regprocedure
                                                     and d.classid in ('pg_class'::regclass, 'pg_constraint'::regclass));
  v_out := v_out || pg_temp.qa4a2_chk('N01', 'servidor',
    'unaccent no esquema extensions; norm_value immutable, search_path vazio, sem EXECUTE para anon/authenticated; nenhum índice/constraint depende dela',
    'extensions i:search_path="":true 0', v_t);

  v_t := (private.norm_value('JOAO') = private.norm_value('João'))::text
      || ' ' || (private.norm_value('  Maria   da CONCEIÇÃO ') = private.norm_value('MARIA DA CONCEICAO'))::text
      || ' ' || (private.norm_value('Ângela Brás') = private.norm_value('ANGELA BRAS'))::text
      || ' ' || (private.norm_value('MARIA') = private.norm_value('MARIO'))::text
      || ' ' || (private.norm_value(null) is null)::text;
  v_out := v_out || pg_temp.qa4a2_chk('N02', 'servidor',
    'norm_value: "JOAO" = "João"; espaços, maiúsculas e ç/ã/â; valores diferentes continuam diferentes; null',
    'true true true false true', v_t);

  select count(*) filter (where p.prosecdef and p.proconfig = array['search_path=""']
                                and not has_function_privilege('anon', p.oid, 'execute')
                                and has_function_privilege('authenticated', p.oid, 'execute'))::text
         || '/' || count(*)::text into v_t
  from pg_proc p join pg_namespace n on n.oid = p.pronamespace
  where n.nspname = 'public' and p.proname = 'save_document_reading';
  v_t := v_t || ' ' || (select count(*) from pg_constraint c where c.conrelid = 'public.form_field_candidates'::regclass and c.contype = 'u')
      || ' ' || (select string_agg(indexrelid::regclass::text, ',' order by indexrelid::regclass::text)
                 from pg_index where indrelid = 'public.form_field_candidates'::regclass and indisunique and not indisprimary);
  v_out := v_out || pg_temp.qa4a2_chk('N03', 'servidor',
    'save_document_reading: 1 overload, SECURITY DEFINER, search_path vazio, anon sem EXECUTE; unicidade dos candidatos por índices parciais',
    '1/1 0 form_field_candidates_client_uidx,form_field_candidates_doc_value_uidx', v_t);

  -- ---------------------------------------------------------------------------
  -- 3. Mesma chave várias vezes no mesmo ficheiro (MA)
  -- ---------------------------------------------------------------------------
  perform pg_temp.qa4a2_act(v_ma);
  -- frente do CC "João Silva" e MRZ "JOAO SILVA": iguais sem acentos = 1 candidato, fica o primeiro
  v_t := pg_temp.qa4a2_read(r1, f_cc, jsonb_build_object('status', 'lido', 'doc_type', 'cc_verso', 'method', 'ocr_mrz',
    'fields', jsonb_build_array(
      jsonb_build_object('key', 'tomador.nome_completo', 'value', 'João Silva', 'page', 1,
                         'box', jsonb_build_object('x', 0.1, 'y', 0.2, 'w', 0.4, 'h', 0.05)),
      jsonb_build_object('key', 'tomador.nome_completo', 'value', 'JOAO  SILVA', 'page', 1,
                         'box', jsonb_build_object('x', 0.05, 'y', 0.85, 'w', 0.9, 'h', 0.05)))));
  v_t := v_t || ' ' || pg_temp.qa4a2_field(r1, 'tomador.nome_completo');
  v_out := v_out || pg_temp.qa4a2_chk('R01', 'MA', 'frente vs MRZ com o mesmo nome (só acentos/espaços): um candidato, sem conflito, fica o 1.º',
    '1/1/0/0 João Silva|false|a_confirmar|João Silva', v_t);

  -- valores diferentes da mesma chave no mesmo ficheiro = conflito (como entre ficheiros), ordem do array
  v_t := pg_temp.qa4a2_read(r1, f_cc, jsonb_build_object('status', 'lido', 'doc_type', 'cc_verso', 'method', 'ocr_mrz',
    'fields', jsonb_build_array(
      jsonb_build_object('key', 'tomador.nome_completo', 'value', 'Maria Teste', 'page', 1),
      jsonb_build_object('key', 'tomador.data_nascimento', 'value', '14/03/1958', 'page', 1),
      jsonb_build_object('key', 'tomador.nome_completo', 'value', 'MARIA TESTA', 'page', 1),
      jsonb_build_object('key', 'tomador.data_nascimento', 'value', '14/03/1958', 'page', 1))));
  v_t := v_t || ' ' || pg_temp.qa4a2_field(r1, 'tomador.nome_completo')
      || ' ' || pg_temp.qa4a2_field(r1, 'tomador.data_nascimento')
      || ' ' || pg_temp.qa4a2_val(format('select field_count from public.file_readings where request_id = %L and file_id = %L', r1, f_cc));
  v_out := v_out || pg_temp.qa4a2_chk('R02', 'MA',
    'mesmo ficheiro, nomes diferentes = conflito sem valor (2 candidatos pela ordem); data repetida igual = 1; field_count = chaves distintas',
    '2/1/1/0 vazio|true|a_confirmar|Maria Teste;MARIA TESTA 14/03/1958|false|a_confirmar|14/03/1958 2', v_t);

  -- escolher no conflito interno resolve-o como entre ficheiros
  select (c ->> 'id')::uuid into c_id from public.get_form(r1) g cross join lateral jsonb_array_elements(g.candidates) c
  where g.field_key = 'tomador.nome_completo' and c ->> 'value' = 'Maria Teste';
  v_t := pg_temp.qa4a2_val(format($s$select value || ':' || status from public.choose_form_candidate(%L)$s$, c_id))
      || ' ' || pg_temp.qa4a2_val(format($s$select chosen::text from public.get_form(%L) where field_key = 'tomador.nome_completo'$s$, r1));
  v_out := v_out || pg_temp.qa4a2_chk('R03', 'MA', 'escolher um dos valores do mesmo ficheiro', 'Maria Teste:confirmado true', v_t);

  -- confirmado não muda com nova leitura repetida; os valores novos ficam candidatos (4.4)
  v_t := pg_temp.qa4a2_read(r1, f_cc, jsonb_build_object('status', 'lido', 'doc_type', 'cc_verso', 'method', 'ocr_mrz',
    'fields', jsonb_build_array(
      jsonb_build_object('key', 'tomador.nome_completo', 'value', 'Maria Teste', 'page', 1),
      jsonb_build_object('key', 'tomador.nome_completo', 'value', 'Mária Testa', 'page', 1))));
  v_t := v_t || ' ' || pg_temp.qa4a2_field(r1, 'tomador.nome_completo');
  v_out := v_out || pg_temp.qa4a2_chk('R04', 'MA', 'campo confirmado não muda; candidatos novos guardados',
    '1/1/0/0 Maria Teste|false|confirmado|Maria Teste;Mária Testa', v_t);

  -- inválido primeiro, válido igual depois: fica o válido (matrícula em minúsculas vs maiúsculas)
  v_t := pg_temp.qa4a2_read(r1, f_dua, jsonb_build_object('status', 'lido', 'doc_type', 'dua', 'method', 'pdf_text',
    'fields', jsonb_build_array(
      jsonb_build_object('key', 'veiculo.matricula', 'value', 'aa-12-bc', 'page', 1),
      jsonb_build_object('key', 'veiculo.matricula', 'value', 'AA-12-BC', 'page', 2, 'label', 'Matrícula'),
      jsonb_build_object('key', 'tomador.nif', 'value', '123456789', 'page', 1),
      jsonb_build_object('key', 'tomador.nif', 'value', '123456789 ', 'page', 2),
      jsonb_build_object('key', 'veiculo.vin', 'value', 'VF1ABCDEFGH123456', 'page', 1),
      jsonb_build_object('key', 'veiculo.vin', 'value', 'vf1abcdefgh123456', 'page', 1))));
  v_t := v_t || ' ' || pg_temp.qa4a2_field(r1, 'veiculo.matricula')
      || ' ' || pg_temp.qa4a2_val(format($s$select (candidates -> 0 ->> 'page') || ':' || (candidates -> 0 ->> 'label') || ':' || (candidates -> 0 ->> 'is_valid')
                                          from public.get_form(%L) where field_key = 'veiculo.matricula'$s$, r1))
      || ' ' || pg_temp.qa4a2_field(r1, 'tomador.nif')
      || ' ' || pg_temp.qa4a2_field(r1, 'veiculo.vin');
  v_out := v_out || pg_temp.qa4a2_chk('R05', 'MA',
    'iguais depois de normalizar: inválido trocado pelo válido seguinte; válido primeiro fica (o inválido igual não entra)',
    '3/3/0/0 AA-12-BC|false|a_confirmar|AA-12-BC 2:Matrícula:true 123456789|false|a_confirmar|123456789 VF1ABCDEFGH123456|false|a_confirmar|VF1ABCDEFGH123456', v_t);

  -- "Ler de novo" com um só valor tira o conflito interno
  perform pg_temp.qa4a2_read(r1, f_carta, jsonb_build_object('status', 'lido', 'doc_type', 'carta_conducao', 'method', 'ocr_photo',
    'fields', jsonb_build_array(
      jsonb_build_object('key', 'carta.numero', 'value', 'L-1234567', 'page', 1),
      jsonb_build_object('key', 'carta.numero', 'value', 'L-7654321', 'page', 1))));
  v_t := pg_temp.qa4a2_field(r1, 'carta.numero');
  v_t := v_t || ' ' || pg_temp.qa4a2_read(r1, f_carta, jsonb_build_object('status', 'lido', 'doc_type', 'carta_conducao', 'method', 'ocr_photo',
    'fields', jsonb_build_array(jsonb_build_object('key', 'carta.numero', 'value', 'L-1234567', 'page', 1))))
      || ' ' || pg_temp.qa4a2_field(r1, 'carta.numero');
  v_out := v_out || pg_temp.qa4a2_chk('R06', 'MA', 'ler de novo: conflito interno some com um só valor',
    'vazio|true|a_confirmar|L-1234567;L-7654321 1/1/0/0 L-1234567|false|a_confirmar|L-1234567', v_t);

  -- entre ficheiros: acentos já não dão conflito; valor diferente continua a dar
  perform pg_temp.qa4a2_read(r1, f_cc, jsonb_build_object('status', 'lido', 'doc_type', 'cc_frente', 'method', 'ocr_mrz',
    'fields', jsonb_build_array(jsonb_build_object('key', 'tomador.morada', 'value', 'Rua da Conceição, 3', 'page', 1))));
  v_t := pg_temp.qa4a2_read(r1, f_dua, jsonb_build_object('status', 'lido', 'doc_type', 'dua', 'method', 'pdf_text',
    'fields', jsonb_build_array(jsonb_build_object('key', 'tomador.morada', 'value', 'RUA DA CONCEICAO, 3', 'page', 1))))
      || ' ' || pg_temp.qa4a2_field(r1, 'tomador.morada');
  v_t := v_t || ' ' || pg_temp.qa4a2_read(r1, f_carta, jsonb_build_object('status', 'lido', 'doc_type', 'carta_conducao', 'method', 'ocr_photo',
    'fields', jsonb_build_array(jsonb_build_object('key', 'tomador.morada', 'value', 'Rua da Paz, 3', 'page', 1))))
      || ' ' || pg_temp.qa4a2_val(format($s$select in_conflict || ':' || jsonb_array_length(candidates) from public.get_form(%L) where field_key = 'tomador.morada'$s$, r1));
  v_out := v_out || pg_temp.qa4a2_chk('R07', 'MA',
    'entre ficheiros: "Conceição" = "CONCEICAO" (prevalece o 1.º lido); morada diferente noutro ficheiro = conflito',
    '1/0/0/0 Rua da Conceição, 3|false|a_confirmar|Rua da Conceição, 3;RUA DA CONCEICAO, 3 1/0/1/0 true:3', v_t);

  -- ---------------------------------------------------------------------------
  -- 4. Validações e limites continuam (MA)
  -- ---------------------------------------------------------------------------
  select jsonb_agg(jsonb_build_object('key', 'tomador.nome_completo', 'value', 'Nome ' || g, 'page', 1)) into v_j
  from generate_series(1, 201) g;
  v_t := pg_temp.qa4a2_read(r1, f_dua, jsonb_build_object('status', 'lido', 'method', 'pdf_text', 'fields', v_j));
  select jsonb_agg(jsonb_build_object('key', 'tomador.sexo', 'value', case when g % 2 = 1 then 'F' else ' f ' end, 'page', 1)) into v_j
  from generate_series(1, 200) g;
  v_t := v_t || ' ' || pg_temp.qa4a2_read(r1, f_dua, jsonb_build_object('status', 'lido', 'method', 'pdf_text', 'fields', v_j))
      || ' ' || pg_temp.qa4a2_val(format($s$select jsonb_array_length(candidates) from public.get_form(%L) where field_key = 'tomador.sexo'$s$, r1));
  v_out := v_out || pg_temp.qa4a2_chk('L01', 'MA', 'limite: 201 elementos (mesma chave) recusado; 200 repetidos iguais = 1 candidato',
    'invalid_input 1/1/0/0 1', v_t);

  v_t := pg_temp.qa4a2_read(r1, f_dua, '{"status":"lido","method":"pdf_text","fields":[{"key":"tomador.sexo","value":"F","page":1},{"key":"tomador.sexo","value":"M","page":0}]}')
      || ' ' || pg_temp.qa4a2_read(r1, f_dua, '{"status":"lido","method":"pdf_text","fields":[{"key":"tomador.sexo","value":"F","page":1},{"key":"tomador.sexo","value":"","page":1}]}')
      || ' ' || pg_temp.qa4a2_read(r1, f_dua, '{"status":"lido","method":"pdf_text","fields":[{"key":"tomador.sexo","value":"F","page":1},{"key":"tomador.sexo","value":"M","page":1,"method":"ia"}]}')
      || ' ' || pg_temp.qa4a2_read(r1, f_dua, '{"status":"lido","method":"pdf_text","fields":[{"key":"tomador.sexo","value":"F","page":1},{"key":"tomador.sexo","value":"M","page":1,"box":{"x":0.9,"y":0.1,"w":0.5,"h":0.1}}]}')
      || ' ' || pg_temp.qa4a2_read(r1, f_dua, '{"status":"lido","method":"pdf_text","fields":[{"key":"tomador.sexo","value":"F","page":1},{"key":"vida.nota_saude","value":"x","page":1}]}')
      || ' ' || pg_temp.qa4a2_field(r1, 'tomador.sexo');
  v_out := v_out || pg_temp.qa4a2_chk('L02', 'MA',
    'repetição com página, valor vazio, método ia, caixa fora ou chave só do mediador: recusada e nada muda',
    'invalid_field invalid_field invalid_field invalid_field invalid_field F|false|a_confirmar|F', v_t);

  -- Dado do cliente: continua um candidato por campo (índice parcial do cliente)
  v_t := pg_temp.qa4a2_val(format($s$select coalesce(value, 'vazio') || ':' || in_conflict from public.copy_client_answers(%L, %L)$s$, r1,
           jsonb_build_array(jsonb_build_object('item_id', i_morada, 'key', 'tomador.morada'))))
      || ' ' || pg_temp.qa4a2_val(format($s$select coalesce(value, 'vazio') || ':' || in_conflict from public.copy_client_answers(%L, %L)$s$, r1,
           jsonb_build_array(jsonb_build_object('item_id', i_morada, 'key', 'tomador.morada'))))
      || ' ' || pg_temp.qa4a2_val(format($s$select count(*) from jsonb_array_elements((select candidates from public.get_form(%L) where field_key = 'tomador.morada')) c where c ->> 'origin' = 'cliente'$s$, r1));
  v_out := v_out || pg_temp.qa4a2_chk('L03', 'MA', 'copiar o Dado do cliente duas vezes: um só candidato do cliente',
    'vazio:true vazio:true 1', v_t);

  -- ---------------------------------------------------------------------------
  -- 5. Isolamento (a leitura repetida não abre portas)
  -- ---------------------------------------------------------------------------
  foreach c_id in array array[v_mb, v_c1] loop
    perform pg_temp.qa4a2_act(c_id);
    v_t := pg_temp.qa4a2_read(r1, f_cc, '{"status":"lido","method":"ocr_mrz","fields":[{"key":"tomador.nome_completo","value":"X","page":1},{"key":"tomador.nome_completo","value":"Y","page":1}]}')
        || ' ' || pg_temp.qa4a2_val('select count(*) from public.form_field_candidates');
    v_out := v_out || pg_temp.qa4a2_chk('I01', case c_id when v_mb then 'MB' else 'C1' end,
      'leitura com chave repetida no pedido de outro', 'request_not_found 0', v_t);
  end loop;
  perform pg_temp.qa4a2_act(null);
  v_t := pg_temp.qa4a2_read(r1, f_cc, '{"status":"lido","method":"ocr_mrz","fields":[{"key":"tomador.nome_completo","value":"X","page":1}]}')
      || ' | ' || pg_temp.qa4a2_try($s$select private.norm_value('x')$s$);
  v_out := v_out || pg_temp.qa4a2_chk('I02', 'anónimo', 'leitura e norm_value',
    'permission denied for function save_document_reading | permission denied for schema private', v_t);
  perform pg_temp.qa4a2_act(v_ma);
  v_t := pg_temp.qa4a2_try($s$select private.norm_value('x')$s$);
  v_out := v_out || pg_temp.qa4a2_chk('I03', 'MA', 'norm_value não se chama diretamente', 'permission denied for function norm_value', v_t);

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
    message = format(E'QA 004a2: %s PASS, %s FAIL (de %s linhas). Erro propositado: ROLLBACK feito, nada ficou gravado.\n%s',
                     v_pass, v_fail, cardinality(v_out), array_to_string(v_out, E'\n'));
end
$qa$;
