-- =============================================================================
-- QA 003 O cliente responde ao pedido: matriz de isolamento (US 7) do
-- armazenamento e das respostas + limites, envio, cobertura, arquivo,
-- notificações ao mediador, auditoria e imutabilidade
-- Ficheiro : supabase/tests/003_isolation_matrix.sql
-- Data     : 2026-11-29
-- Spec     : docs/features/003-responde-pedido/02-spec.md (US 1 a 7)
-- Requer   : migrações 001 a 001e, 002 e 20261129120000_003_responses aplicadas.
--
-- COMO CORRER (SQL Editor do Supabase, ou API de gestão, como postgres)
--   1. Colar o ficheiro inteiro e correr. Não é preciso selecionar nada.
--   2. TERMINA SEMPRE EM ERRO, de propósito: o erro é o relatório
--      ("QA 003: N PASS, N FAIL ...") seguido de uma linha por teste. O erro faz
--      o ROLLBACK de tudo: utilizadores, escritórios, concessões, pedidos,
--      objetos em storage.objects, ficheiros, respostas, notificações e
--      auditoria de teste desaparecem.
--   3. Copiar o texto do erro para o 05-qa.md.
--
-- COMO SIMULA
--   Papéis: igual à 001/002 (set local role authenticated|anon +
--   request.jwt.claims e request.jwt.claim.sub). Os S* confirmam a simulação.
--   Upload: INSERT direto em storage.objects com o papel do utilizador (é o
--   que a Storage API faz, sob as mesmas políticas). Os limites do BUCKET
--   (10 MiB, tipos) são aplicados pela Storage API antes do INSERT: aqui
--   verifica-se a configuração do bucket (K01) e a revalidação do servidor
--   em attach_new_file (metadados fora dos limites, U04).
--   Apagar objeto: storage.objects tem o trigger protect_delete; o script
--   liga storage.allow_delete_query só nesta transação para testar a política
--   de DELETE (a Storage API faz o mesmo internamente).
--   URL assinada: a Storage API só a gera se o SELECT do objeto passar a RLS;
--   "gerar URL" = SELECT do objeto com o papel do utilizador.
--
-- Dados (novos, @example.invalid, nomes "qa003-..."):
--   escritórios A e B; MA e MA2 (A), MB (B); C1 (ativa A), C2 (ativa A e B),
--   C3 (pendente A; usado no limite de objetos não registados), C4 (ativa A,
--   retira depois do envio), C5 (ativa A; quotas), C6 (cliente sem concessão;
--   limite de bytes do upload), ADM; anónimo.
--   Pedidos: C1 Automóvel (condições ativas; fica na etapa 1) e Vida (enviado:
--   etapa 2); C2 Saúde (A, etapa 1) e Automóvel (B, condições, enviado só com
--   as condições); C4 Pets (enviado e depois retirado); C5 Vida Habitação e
--   Obras (quotas).
-- =============================================================================

do $qa$
declare
  v_tag  text := 'qa003-' || substr(replace(gen_random_uuid()::text, '-', ''), 1, 10);
  v_ver  text;
  v_a    uuid := gen_random_uuid();
  v_b    uuid := gen_random_uuid();
  v_ma   uuid := gen_random_uuid();
  v_ma2  uuid := gen_random_uuid();
  v_mb   uuid := gen_random_uuid();
  v_c1   uuid := gen_random_uuid();
  v_c2   uuid := gen_random_uuid();
  v_c3   uuid := gen_random_uuid();
  v_c4   uuid := gen_random_uuid();
  v_c5   uuid := gen_random_uuid();
  v_c6   uuid := gen_random_uuid();
  v_adm  uuid := gen_random_uuid();
  g_c1a  uuid;  g_c4a uuid;
  j_auto jsonb; j_vida jsonb; j_saude jsonb; j_pets jsonb; j_vh jsonb; j_obras jsonb;
  r_auto uuid; r_vida uuid; r_c2a uuid; r_c2b uuid; r_c4 uuid; r_c5 uuid; r_c5b uuid;
  -- itens
  i_auto_cc uuid; i_auto_morada uuid; i_auto_carta uuid; i_auto_dua uuid; i_auto_cob uuid; i_auto_fr uuid;
  i_vida_cc uuid; i_vida_morada uuid;
  i_c2b_carta uuid;
  i_c4_cc uuid; i_c4_livro uuid; i_c4_tipo uuid;
  i_c5_cc uuid; i_c5_exames uuid; i_c5b_plantas uuid;
  -- ficheiros / ligações / objetos
  p_cc text; f_cc uuid; l_cc uuid; l_cc2 uuid;
  p_carta1 text; l_carta1 uuid;
  p_cond text; l_cond uuid;
  p_dua text;
  p_c2cond text; p_c2carta text;
  p_c4 text;
  p_x text;
  -- trabalho
  v_out  text[] := '{}';
  v_ok   boolean;
  v_t    text;
  v_det  text;
  v_n    bigint;
  v_n2   bigint;
  v_u    uuid;
  v_i    int;
  v_pass int; v_fail int;
begin
  -- ---------------------------------------------------------------------------
  -- 0. Preparação (como postgres)
  -- ---------------------------------------------------------------------------
  perform set_config('request.jwt.claims', '', true);
  perform set_config('request.jwt.claim.sub', '', true);
  v_ver := public.current_consent_version();
  if v_ver is null then raise exception 'Preparação: consent_texts vazio'; end if;
  if not exists (select 1 from storage.buckets where id = 'request-files') then
    raise exception 'Preparação: bucket request-files não existe (migração 003 por aplicar?)';
  end if;

  insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at,
                          raw_app_meta_data, raw_user_meta_data, created_at, updated_at, is_sso_user, is_anonymous,
                          last_sign_in_at)
  select u.id, '00000000-0000-0000-0000-000000000000'::uuid, 'authenticated', 'authenticated',
         v_tag || '-' || u.k || '@example.invalid', '', now(),
         '{"provider":"email","providers":["email"]}'::jsonb, '{}'::jsonb, now(), now(), false, false, now()
  from (values (v_ma, 'ma'), (v_ma2, 'ma2'), (v_mb, 'mb'), (v_c1, 'c1'), (v_c2, 'c2'), (v_c3, 'c3'),
               (v_c4, 'c4'), (v_c5, 'c5'), (v_c6, 'c6'), (v_adm, 'adm')) as u(id, k);

  insert into public.profiles (id, role, full_name, email)
  select u.id, u.r::public.app_role, v_tag || ' ' || upper(u.k), v_tag || '-' || u.k || '@example.invalid'
  from (values (v_ma, 'ma', 'mediador'), (v_ma2, 'ma2', 'mediador'), (v_mb, 'mb', 'mediador'),
               (v_c1, 'c1', 'cliente'), (v_c2, 'c2', 'cliente'), (v_c3, 'c3', 'cliente'),
               (v_c4, 'c4', 'cliente'), (v_c5, 'c5', 'cliente'), (v_c6, 'c6', 'cliente'),
               (v_adm, 'adm', 'admin')) as u(id, k, r);

  insert into public.offices (id, name) values (v_a, v_tag || ' Escritório A'), (v_b, v_tag || ' Escritório B');
  insert into public.office_members (user_id, office_id) values (v_ma, v_a), (v_ma2, v_a), (v_mb, v_b);

  insert into public.consent_grants (client_id, office_id, status, consent_version, created_by)
    values (v_c1, v_a, 'ativa', v_ver, v_ma) returning id into g_c1a;
  insert into public.consent_grants (client_id, office_id, status, consent_version, created_by)
    values (v_c4, v_a, 'ativa', v_ver, v_ma) returning id into g_c4a;
  insert into public.consent_grants (client_id, office_id, status, consent_version, created_by)
    values (v_c2, v_a, 'ativa', v_ver, v_ma), (v_c2, v_b, 'ativa', v_ver, v_mb),
           (v_c3, v_a, 'pendente', v_ver, v_ma), (v_c5, v_a, 'ativa', v_ver, v_ma);

  select jsonb_agg(jsonb_build_object('catalog_item_id', i.id) order by i.position) into j_auto
    from public.insurance_type_items i where i.type_code = 'automovel' and i.active;
  select jsonb_agg(jsonb_build_object('catalog_item_id', i.id) order by i.position) into j_vida
    from public.insurance_type_items i where i.type_code = 'vida' and i.active;
  select jsonb_agg(jsonb_build_object('catalog_item_id', i.id) order by i.position) into j_saude
    from public.insurance_type_items i where i.type_code = 'saude' and i.active;
  select jsonb_agg(jsonb_build_object('catalog_item_id', i.id) order by i.position) into j_pets
    from public.insurance_type_items i where i.type_code = 'pets' and i.active;
  select jsonb_agg(jsonb_build_object('catalog_item_id', i.id) order by i.position) into j_vh
    from public.insurance_type_items i where i.type_code = 'vida_habitacao' and i.active;
  select jsonb_agg(jsonb_build_object('catalog_item_id', i.id) order by i.position) into j_obras
    from public.insurance_type_items i where i.type_code = 'obras' and i.active;

  -- Pedidos criados pelos mediadores (RPC da 002)
  perform set_config('request.jwt.claims', json_build_object('sub', v_ma, 'role', 'authenticated')::text, true);
  perform set_config('request.jwt.claim.sub', v_ma::text, true);
  set local role authenticated;
  select x.request_id into r_auto from public.create_requests(v_c1,
    jsonb_build_array(jsonb_build_object('type_code', 'automovel', 'items', j_auto)), true, null) x;
  select x.request_id into r_vida from public.create_requests(v_c1,
    jsonb_build_array(jsonb_build_object('type_code', 'vida', 'items', j_vida)), false, null) x;
  select x.request_id into r_c2a from public.create_requests(v_c2,
    jsonb_build_array(jsonb_build_object('type_code', 'saude', 'items', j_saude)), false, null) x;
  select x.request_id into r_c4 from public.create_requests(v_c4,
    jsonb_build_array(jsonb_build_object('type_code', 'pets', 'items', j_pets)), false, null) x;
  select x.request_id into r_c5 from public.create_requests(v_c5,
    jsonb_build_array(jsonb_build_object('type_code', 'vida_habitacao', 'items', j_vh)), false, null) x;
  select x.request_id into r_c5b from public.create_requests(v_c5,
    jsonb_build_array(jsonb_build_object('type_code', 'obras', 'items', j_obras)), false, null) x;
  reset role;
  perform set_config('request.jwt.claims', json_build_object('sub', v_mb, 'role', 'authenticated')::text, true);
  perform set_config('request.jwt.claim.sub', v_mb::text, true);
  set local role authenticated;
  select x.request_id into r_c2b from public.create_requests(v_c2,
    jsonb_build_array(jsonb_build_object('type_code', 'automovel', 'items', j_auto)), true, null) x;
  reset role;
  perform set_config('request.jwt.claims', '', true);
  perform set_config('request.jwt.claim.sub', '', true);

  select id into i_auto_cc     from public.request_items where request_id = r_auto and position = 1;
  select id into i_auto_morada from public.request_items where request_id = r_auto and position = 2;
  select id into i_auto_carta  from public.request_items where request_id = r_auto and position = 3;
  select id into i_auto_dua    from public.request_items where request_id = r_auto and position = 4;
  select id into i_auto_cob    from public.request_items where request_id = r_auto and position = 5;
  select id into i_auto_fr     from public.request_items where request_id = r_auto and position = 6;
  select id into i_vida_cc     from public.request_items where request_id = r_vida and position = 1;
  select id into i_vida_morada from public.request_items where request_id = r_vida and position = 2;
  select id into i_c2b_carta   from public.request_items where request_id = r_c2b and position = 3;
  select id into i_c4_cc       from public.request_items where request_id = r_c4 and position = 1;
  select id into i_c4_livro    from public.request_items where request_id = r_c4 and position = 2;
  select id into i_c4_tipo     from public.request_items where request_id = r_c4 and position = 3;
  select id into i_c5_cc       from public.request_items where request_id = r_c5 and position = 1;
  select id into i_c5_exames   from public.request_items where request_id = r_c5 and position = 7;
  select id into i_c5b_plantas from public.request_items where request_id = r_c5b and position = 3;

  -- K01 configuração do bucket (limites aplicados pela Storage API)
  select format('public=%s limite=%s tipos=%s', b.public, b.file_size_limit,
                array_to_string(array(select unnest(b.allowed_mime_types) order by 1), ','))
    into v_t from storage.buckets b where b.id = 'request-files';
  v_ok := v_t = 'public=f limite=10485760 tipos=application/pdf,image/jpeg,image/png';
  v_out := v_out || format('%s | K01 | servidor | bucket privado, 10 MiB, só PDF/JPEG/PNG (URL pública impossível) | esperado: public=false limite=10485760 tipos=pdf,jpeg,png | obtido: %s',
                           case when v_ok then 'PASS' else 'FAIL' end, v_t);

  -- ===========================================================================
  -- C1: carregar, limites, respostas, envio
  -- ===========================================================================
  perform set_config('request.jwt.claims', json_build_object('sub', v_c1, 'role', 'authenticated')::text, true);
  perform set_config('request.jwt.claim.sub', v_c1::text, true);
  set local role authenticated;

  v_ok := auth.uid() = v_c1 and current_user = 'authenticated' and private.my_role() = 'cliente';
  v_out := v_out || format('%s | S1 | C1 | simulação de sessão | esperado: uid=C1 authenticated cliente | obtido: %s %s',
                           case when v_ok then 'PASS' else 'FAIL' end, current_user, private.my_role());

  -- U01 carregar para item do seu pedido (etapa 1)
  p_cc := v_c1::text || '/' || gen_random_uuid()::text || '.jpg';
  insert into storage.objects (bucket_id, name, owner, owner_id, metadata)
  values ('request-files', p_cc, v_c1, v_c1::text, jsonb_build_object('size', 839680, 'mimetype', 'image/jpeg'));
  select x.link_id, x.file_id, format('nome=%s tipo=%s bytes=%s n=%s pedido=%s arquivo=%s',
           x.original_name, x.mime_type, x.size_bytes, x.slot_file_count, x.request_bytes, x.from_archive)
    into l_cc, f_cc, v_t
    from public.attach_new_file(r_vida, i_vida_cc, p_cc, 'Cartão de Cidadão - frente e verso.jpg') x;
  v_ok := v_t = 'nome=Cartão de Cidadão - frente e verso.jpg tipo=image/jpeg bytes=839680 n=1 pedido=839680 arquivo=f';
  v_out := v_out || format('%s | U01 | C1 | carregar ficheiro para item do seu pedido (etapa 1) | esperado: registado, tipo e tamanho do Storage | obtido: %s',
                           case when v_ok then 'PASS' else 'FAIL' end, v_t);

  -- U02 repetir o registo (retry) não duplica
  select x.link_id into v_u from public.attach_new_file(r_vida, i_vida_cc, p_cc, 'outro nome.jpg') x;
  select count(*) into v_n from public.request_files where request_id = r_vida;
  select count(*) into v_n2 from public.client_files where storage_path = p_cc and original_name = 'Cartão de Cidadão - frente e verso.jpg';
  v_ok := v_u = l_cc and v_n = 1 and v_n2 = 1;
  v_out := v_out || format('%s | U02 | C1 | "Tentar novamente" com o mesmo objeto | esperado: mesma ligação, 1 linha, nome original mantido | obtido: mesma=%s ligacoes=%s nome=%s',
                           case when v_ok then 'PASS' else 'FAIL' end, v_u = l_cc, v_n, v_n2);

  -- U03 caminhos recusados pela política: nome pessoal, pasta de C2, HEIC, GIF, sem pasta
  v_t := '';
  foreach p_x in array array[
    v_c1::text || '/Maria do Carmo Figueiredo CC.jpg',
    v_c2::text || '/' || gen_random_uuid()::text || '.jpg',
    v_c1::text || '/' || gen_random_uuid()::text || '.heic',
    v_c1::text || '/' || gen_random_uuid()::text || '.gif',
    gen_random_uuid()::text || '.pdf'
  ] loop
    begin
      insert into storage.objects (bucket_id, name, owner, owner_id, metadata)
      values ('request-files', p_x, v_c1, v_c1::text, jsonb_build_object('size', 1000, 'mimetype', 'image/jpeg'));
      v_t := v_t || 'ok;';
    exception when others then v_t := v_t || sqlstate || ';';
    end;
  end loop;
  v_ok := v_t = repeat('42501;', 5);
  v_out := v_out || format('%s | U03 | C1 | carregar com nome pessoal no caminho, na pasta de C2, HEIC, GIF, fora da pasta | esperado: 5x recusado (42501) | obtido: %s',
                           case when v_ok then 'PASS' else 'FAIL' end, v_t);

  -- U04 revalidação do servidor: tipo real != extensão, PDF > 10 MiB, PNG com tipo PDF, objeto inexistente
  v_t := '';
  declare v_meta jsonb; v_ext text; v_k int := 0; begin
    foreach v_meta in array array[
      jsonb_build_object('size', 5000, 'mimetype', 'image/gif', 'ext', 'jpg'),
      jsonb_build_object('size', 10485761, 'mimetype', 'application/pdf', 'ext', 'pdf'),
      jsonb_build_object('size', 5000, 'mimetype', 'application/pdf', 'ext', 'png'),
      jsonb_build_object('size', 5000, 'mimetype', 'image/heic', 'ext', 'jpg')
    ] loop
      v_ext := v_meta ->> 'ext';
      p_x := v_c1::text || '/' || gen_random_uuid()::text || '.' || v_ext;
      insert into storage.objects (bucket_id, name, owner, owner_id, metadata)
      values ('request-files', p_x, v_c1, v_c1::text, v_meta - 'ext');
      begin
        perform public.attach_new_file(r_auto, i_auto_dua, p_x, 'x.' || v_ext);
        v_t := v_t || 'registado;';
      exception when others then
        get stacked diagnostics v_det = pg_exception_detail;
        v_t := v_t || sqlerrm || coalesce('(' || nullif(v_det, '') || ')', '') || ';';
      end;
    end loop;
    begin
      perform public.attach_new_file(r_auto, i_auto_dua, v_c1::text || '/' || gen_random_uuid()::text || '.pdf', 'x.pdf');
      v_t := v_t || 'registado;';
    exception when others then v_t := v_t || sqlerrm || ';';
    end;
  end;
  v_ok := v_t = 'invalid_file_type;file_too_large(10485760);invalid_file_type;invalid_file_type;file_not_found;';
  v_out := v_out || format('%s | U04 | C1 | registar GIF como .jpg, PDF de 10 MiB + 1, PDF como .png, HEIC, objeto inexistente | esperado: invalid_file_type, file_too_large(10485760), invalid_file_type x2, file_not_found | obtido: %s',
                           case when v_ok then 'PASS' else 'FAIL' end, v_t);

  -- U05 destinos recusados
  p_x := v_c1::text || '/' || gen_random_uuid()::text || '.pdf';
  insert into storage.objects (bucket_id, name, owner, owner_id, metadata)
  values ('request-files', p_x, v_c1, v_c1::text, jsonb_build_object('size', 3000, 'mimetype', 'application/pdf'));
  v_t := '';
  begin perform public.attach_new_file(r_vida, i_vida_morada, p_x, 'a.pdf'); v_t := v_t || 'registado;';
  exception when others then v_t := v_t || sqlerrm || ';'; end;
  begin perform public.attach_new_file(r_c2a, (select id from public.request_items where request_id = r_c2a and position = 1), p_x, 'a.pdf'); v_t := v_t || 'registado;';
  exception when others then v_t := v_t || sqlerrm || ';'; end;
  begin perform public.attach_new_file(r_vida, null, p_x, 'a.pdf'); v_t := v_t || 'registado;';
  exception when others then v_t := v_t || sqlerrm || ';'; end;
  begin perform public.attach_new_file(r_vida, i_auto_carta, p_x, 'a.pdf'); v_t := v_t || 'registado;';
  exception when others then v_t := v_t || sqlerrm || ';'; end;
  v_ok := v_t = 'wrong_item_kind;request_not_found;policy_conditions_not_allowed;item_not_found;';
  v_out := v_out || format('%s | U05 | C1 | ficheiro para item Dado, para pedido de C2, condições num pedido sem elas, item de outro pedido | esperado: wrong_item_kind, request_not_found, policy_conditions_not_allowed, item_not_found | obtido: %s',
                           case when v_ok then 'PASS' else 'FAIL' end, v_t);

  -- U06 máximo de 5 ficheiros por item
  v_t := '';
  for v_i in 1 .. 6 loop
    p_x := v_c1::text || '/' || gen_random_uuid()::text || '.jpg';
    insert into storage.objects (bucket_id, name, owner, owner_id, metadata)
    values ('request-files', p_x, v_c1, v_c1::text, jsonb_build_object('size', 100000, 'mimetype', 'image/jpeg'));
    begin
      select x.link_id into v_u from public.attach_new_file(r_auto, i_auto_carta, p_x, 'carta ' || v_i || '.jpg') x;
      if v_i = 1 then l_carta1 := v_u; p_carta1 := p_x; end if;
      v_t := v_t || 'ok;';
    exception when others then
      get stacked diagnostics v_det = pg_exception_detail;
      v_t := v_t || sqlerrm || '(' || v_det || ');';
    end;
  end loop;
  v_ok := v_t = repeat('ok;', 5) || 'too_many_files(5);';
  v_out := v_out || format('%s | U07 | C1 | 6.º ficheiro no mesmo item | esperado: 5x ok e too_many_files(5) | obtido: %s',
                           case when v_ok then 'PASS' else 'FAIL' end, v_t);

  -- A01 respostas a itens Dado
  v_t := '';
  begin perform public.save_item_answer(i_vida_cc, 'texto'); v_t := v_t || 'ok;';
  exception when others then v_t := v_t || sqlerrm || ';'; end;
  begin perform public.save_item_answer(i_vida_morada, repeat('a', 1001)); v_t := v_t || 'ok;';
  exception when others then v_t := v_t || sqlerrm || ';'; end;
  v_t := v_t || (select x.answered::text from public.save_item_answer(i_vida_morada, repeat('é', 1000)) x) || ';';
  v_t := v_t || (select x.answered::text from public.save_item_answer(i_vida_morada, '   ') x) || ';';
  v_t := v_t || (select count(*) from public.request_item_answers where request_item_id = i_vida_morada) || ';';
  begin perform public.save_item_answer((select id from public.request_items where request_id = r_c2a and position = 2), 'x'); v_t := v_t || 'ok;';
  exception when others then v_t := v_t || sqlerrm || ';'; end;
  v_ok := v_t = 'wrong_item_kind;text_too_long;true;false;0;request_not_found;';
  v_out := v_out || format('%s | A01 | C1 | responder: em Documento, 1001 car., 1000 car., só espaços (apaga), item de C2 | esperado: wrong_item_kind;text_too_long;true;false;0;request_not_found | obtido: %s',
                           case when v_ok then 'PASS' else 'FAIL' end, v_t);

  -- P01 enviar incompleto: details com os itens em falta, por ordem
  begin
    perform public.submit_request(r_vida);
    v_t := 'enviado';
  exception when others then
    get stacked diagnostics v_det = pg_exception_detail;
    v_t := sqlerrm || ' ' || v_det;
  end;
  select 'incomplete ' || string_agg(id::text, ',' order by position) into v_det
    from public.request_items where request_id = r_vida and kind = 'I';
  v_ok := v_t = v_det and (select stage from public.requests where id = r_vida) = 1;
  v_out := v_out || format('%s | P01 | C1 | enviar pedido incompleto (4 dados por responder) | esperado: incomplete com os 4 itens Dado; etapa fica 1 | obtido: %s',
                           case when v_ok then 'PASS' else 'FAIL' end, case when v_ok then 'incomplete com os 4 itens, etapa 1' else v_t end);

  -- P02 enviar pedido de outro cliente
  begin perform public.submit_request(r_c2a); v_t := 'enviado';
  exception when others then v_t := sqlerrm; end;
  v_ok := v_t = 'request_not_found';
  v_out := v_out || format('%s | P02 | C1 | enviar pedido de C2 | esperado: request_not_found | obtido: %s',
                           case when v_ok then 'PASS' else 'FAIL' end, v_t);

  -- P03 progresso e envio completo
  perform public.save_item_answer(i.id, 'Resposta ' || i.position) from public.request_items i
   where i.request_id = r_vida and i.kind = 'I';
  select format('%s/%s', p.answered_count, p.required_count) into v_t from public.get_requests_progress(array[r_vida]) p;
  select format('%s etapa=%s ficheiros=%s bytes=%s avisados=%s data=%s', v_t, x.stage, x.file_count, x.byte_count,
                x.notified_count, x.documents_sent_at is not null)
    into v_t from public.submit_request(r_vida) x;
  v_ok := v_t = '5/5 etapa=2 ficheiros=1 bytes=839680 avisados=2 data=t';
  v_out := v_out || format('%s | P03 | C1 | enviar com tudo respondido | esperado: 5/5, etapa 2, 1 ficheiro, 839680 bytes, 2 mediadores avisados | obtido: %s',
                           case when v_ok then 'PASS' else 'FAIL' end, v_t);

  -- P04 duplo clique / já enviado; P05 pedido enviado fica em leitura
  v_t := '';
  begin perform public.submit_request(r_vida); v_t := 'enviado;';
  exception when others then get stacked diagnostics v_det = pg_exception_detail;
    v_t := sqlerrm || '(' || (v_det ~ '^\d{4}-\d\d-\d\dT') || ');'; end;
  begin perform public.save_item_answer(i_vida_morada, 'mudar'); v_t := v_t || 'ok;';
  exception when others then v_t := v_t || sqlerrm || ';'; end;
  p_x := v_c1::text || '/' || gen_random_uuid()::text || '.jpg';
  insert into storage.objects (bucket_id, name, owner, owner_id, metadata)
  values ('request-files', p_x, v_c1, v_c1::text, jsonb_build_object('size', 1000, 'mimetype', 'image/jpeg'));
  begin perform public.attach_new_file(r_vida, i_vida_cc, p_x, 'b.jpg'); v_t := v_t || 'ok;';
  exception when others then v_t := v_t || sqlerrm || ';'; end;
  begin perform public.remove_request_file(l_cc); v_t := v_t || 'ok;';
  exception when others then v_t := v_t || sqlerrm || ';'; end;
  v_t := v_t || (select count(*) from public.notifications where kind = 'pedido_enviado');
  v_ok := v_t = 'already_submitted(true);request_locked;request_locked;request_locked;0';
  v_out := v_out || format('%s | P04 | C1 | enviar 2.ª vez; responder, carregar e remover em pedido enviado; ler notificações de mediador | esperado: already_submitted(data);request_locked x3;0 | obtido: %s',
                           case when v_ok then 'PASS' else 'FAIL' end, v_t);

  -- SG01 sugestão do arquivo (CC enviado no Vida sugerido no Automóvel) e reutilização sem cópia
  select format('n=%s item=%s ficheiro=%s origem=%s/%s enviado=%s',
                count(*), bool_and(s.request_item_id = i_auto_cc), bool_and(s.file_id = f_cc),
                max(s.source_type_name), max(s.source_item_label), bool_and(s.source_sent_at is not null))
    into v_t from public.list_archive_suggestions(r_auto) s;
  v_ok := v_t = 'n=1 item=t ficheiro=t origem=Vida/Cartão de Cidadão (NIF, nome completo, data de nascimento) enviado=t';
  v_out := v_out || format('%s | SG01 | C1 | sugestões do arquivo no Automóvel | esperado: 1 (CC do Vida, enviado); nada para DUA nem para a carta (já tem ficheiros) | obtido: %s',
                           case when v_ok then 'PASS' else 'FAIL' end, v_t);

  select count(*) into v_n from public.client_files where client_id = v_c1;
  select count(*) into v_n2 from storage.objects where bucket_id = 'request-files' and name like v_c1::text || '/%';
  select x.link_id, format('arquivo=%s bytes=%s', x.from_archive, x.size_bytes) into l_cc2, v_t
    from public.attach_archive_file(r_auto, i_auto_cc, f_cc) x;
  v_t := v_t || format(' ficheiros+%s objetos+%s',
           (select count(*) from public.client_files where client_id = v_c1) - v_n,
           (select count(*) from storage.objects where bucket_id = 'request-files' and name like v_c1::text || '/%') - v_n2);
  v_ok := v_t = 'arquivo=t bytes=839680 ficheiros+0 objetos+0';
  v_out := v_out || format('%s | SG02 | C1 | "Usar este documento" do arquivo | esperado: ligado, do arquivo, 0 ficheiros e 0 objetos novos | obtido: %s',
                           case when v_ok then 'PASS' else 'FAIL' end, v_t);

  -- CP01 condições particulares cobrem os Documentos e saem do progresso
  select format('%s/%s', p.answered_count, p.required_count) into v_t from public.get_requests_progress(array[r_auto]) p;
  p_cond := v_c1::text || '/' || gen_random_uuid()::text || '.pdf';
  insert into storage.objects (bucket_id, name, owner, owner_id, metadata)
  values ('request-files', p_cond, v_c1, v_c1::text, jsonb_build_object('size', 2516582, 'mimetype', 'application/pdf'));
  select x.link_id into l_cond from public.attach_new_file(r_auto, null, p_cond, 'Condições particulares Fidelidade 2025.pdf') x;
  select v_t || format(' -> %s/%s coberto=%s', p.answered_count, p.required_count, p.covered)
    into v_t from public.get_requests_progress(array[r_auto]) p;
  select v_t || ' estados=' || string_agg(r.state, ',' order by r.position) into v_t from public.get_request_responses(r_auto) r;
  v_ok := v_t = '2/6 -> 0/3 coberto=t estados=respondido,coberto,por_responder,coberto,coberto,por_responder,por_responder';
  v_out := v_out || format('%s | CP01 | C1 | carregar condições particulares | esperado: 2/6 -> 0/3, documentos "coberto" | obtido: %s',
                           case when v_ok then 'PASS' else 'FAIL' end, v_t);

  -- CP02 remover as condições: os itens voltam; o ficheiro (só usado ali) sai do arquivo e fica por apagar
  select format('apagado=%s caminho=%s', x.file_deleted, x.delete_object_path = p_cond) into v_t
    from public.remove_request_file(l_cond) x;
  select v_t || format(' -> %s/%s coberto=%s', p.answered_count, p.required_count, p.covered)
    into v_t from public.get_requests_progress(array[r_auto]) p;
  v_t := v_t || format(' pendente=%s', exists (select 1 from public.my_pending_file_deletions() d where d.storage_path = p_cond));
  perform set_config('storage.allow_delete_query', 'true', true);
  delete from storage.objects where bucket_id = 'request-files' and name = p_cond;
  get diagnostics v_n = row_count;
  perform set_config('storage.allow_delete_query', 'false', true);
  v_t := v_t || format(' apagou_objeto=%s pendente=%s', v_n,
                       exists (select 1 from public.my_pending_file_deletions() d where d.storage_path = p_cond));
  v_ok := v_t = 'apagado=t caminho=t -> 2/6 coberto=f pendente=t apagou_objeto=1 pendente=f';
  v_out := v_out || format('%s | CP02 | C1 | remover as condições (etapa 1) e apagar o objeto | esperado: itens voltam (2/6), objeto apagável e sai dos pendentes | obtido: %s',
                           case when v_ok then 'PASS' else 'FAIL' end, v_t);

  -- RM01 remover ficheiro único; apagar diretamente um ficheiro vivo não passa
  select format('apagado=%s', x.file_deleted) into v_t from public.remove_request_file(l_carta1) x;
  perform set_config('storage.allow_delete_query', 'true', true);
  delete from storage.objects where bucket_id = 'request-files' and name = p_carta1;
  get diagnostics v_n = row_count;
  delete from storage.objects where bucket_id = 'request-files' and name = p_cc;
  get diagnostics v_n2 = row_count;
  perform set_config('storage.allow_delete_query', 'false', true);
  v_t := v_t || format(' objeto_removido=%s objeto_vivo=%s carta=%s', v_n, v_n2,
           (select count(*) from public.request_files where request_item_id = i_auto_carta));
  v_ok := v_t = 'apagado=t objeto_removido=1 objeto_vivo=0 carta=4';
  v_out := v_out || format('%s | RM01 | C1 | remover 1 de 5 ficheiros; apagar pelo Storage o objeto removido e um vivo (CC) | esperado: removido apagável (1), vivo não (0), restam 4 | obtido: %s',
                           case when v_ok then 'PASS' else 'FAIL' end, v_t);

  -- FM01 enviar com o objeto apagado por fora: file_missing e nada muda
  perform public.save_item_answer(i.id, 'Resposta ' || i.position) from public.request_items i
   where i.request_id = r_auto and i.kind = 'I';
  p_dua := v_c1::text || '/' || gen_random_uuid()::text || '.jpg';
  insert into storage.objects (bucket_id, name, owner, owner_id, metadata)
  values ('request-files', p_dua, v_c1, v_c1::text, jsonb_build_object('size', 700000, 'mimetype', 'image/jpeg'));
  perform public.attach_new_file(r_auto, i_auto_dua, p_dua, 'DUA.jpg');
  reset role;
  perform set_config('storage.allow_delete_query', 'true', true);
  delete from storage.objects where bucket_id = 'request-files' and name = p_dua;  -- perda simulada (como postgres)
  perform set_config('storage.allow_delete_query', 'false', true);
  perform set_config('request.jwt.claims', json_build_object('sub', v_c1, 'role', 'authenticated')::text, true);
  perform set_config('request.jwt.claim.sub', v_c1::text, true);
  set local role authenticated;
  begin
    perform public.submit_request(r_auto);
    v_t := 'enviado';
  exception when others then
    get stacked diagnostics v_det = pg_exception_detail;
    v_t := sqlerrm || '(' || (v_det = i_auto_dua::text) || ')';
  end;
  v_t := v_t || format(' etapa=%s enviados=%s', (select stage from public.requests where id = r_auto),
                       (select count(*) from public.request_files where request_id = r_auto and sent_at is not null));
  v_ok := v_t = 'file_missing(true) etapa=1 enviados=0';
  v_out := v_out || format('%s | FM01 | C1 | enviar com um ficheiro cujo objeto desapareceu | esperado: file_missing(item DUA), etapa 1, nada marcado | obtido: %s',
                           case when v_ok then 'PASS' else 'FAIL' end, v_t);

  -- C01 C1 não lê nada de C2
  select format('objetos=%s ficheiros=%s ligacoes=%s respostas=%s rpc=%s progresso=%s sugestoes=%s uso=%s',
           (select count(*) from storage.objects where bucket_id = 'request-files' and name like v_c2::text || '/%'),
           (select count(*) from public.client_files where client_id = v_c2),
           (select count(*) from public.request_files where request_id in (r_c2a, r_c2b)),
           (select count(*) from public.request_item_answers where request_id in (r_c2a, r_c2b)),
           (select count(*) from public.get_request_responses(r_c2a)),
           (select count(*) from public.get_requests_progress(array[r_c2a, r_c2b])),
           (select count(*) from public.list_archive_suggestions(r_c2a)),
           (select count(*) from public.get_file_usage((select id from public.client_files where client_id = v_c1 limit 1)))
           )
    into v_t;
  v_ok := v_t like 'objetos=0 ficheiros=0 ligacoes=0 respostas=0 rpc=0 progresso=0 sugestoes=0 uso=%';
  v_out := v_out || format('%s | C01 | C1 | ler ficheiros, ligações, respostas, progresso e sugestões de C2 | esperado: 0 em tudo | obtido: %s',
                           case when v_ok then 'PASS' else 'FAIL' end, v_t);

  -- C02 escrita direta e notificação de mediador
  v_t := '';
  declare v_sql text; begin
    foreach v_sql in array array[
      format('insert into public.client_files (id, client_id, storage_path, original_name, mime_type, size_bytes) values (gen_random_uuid(), %L, %L, %L, %L, 1)', v_c1, v_c1::text || '/' || gen_random_uuid()::text || '.pdf', 'x.pdf', 'application/pdf'),
      format('update public.client_files set original_name = %L where id = %L', 'y', f_cc),
      format('insert into public.request_files (request_id, request_item_id, target, file_id) values (%L, %L, %L, %L)', r_auto, i_auto_dua, 'item', f_cc),
      format('delete from public.request_files where request_id = %L', r_auto),
      format('insert into public.request_item_answers (request_item_id, request_id, text_value) values (%L, %L, %L)', i_auto_morada, r_auto, 'x'),
      format('update public.request_item_answers set text_value = %L where request_id = %L', 'x', r_auto),
      format('insert into public.request_submissions (request_id, office_id, used_policy_conditions, document_count, data_count, file_count, byte_count) values (%L, %L, false, 0, 0, 0, 0)', r_auto, v_a),
      format('update public.requests set stage = 2 where id = %L', r_auto),
      format('insert into public.notifications (recipient_id, kind, title, object_type, object_id) values (%L, %L, %L, %L, %L)', v_ma, 'pedido_enviado', 'x', 'request', r_auto),
      format('update storage.objects set metadata = %L::jsonb where name = %L', '{"size": 1, "mimetype": "image/jpeg"}', p_cc)
    ] loop
      begin
        execute v_sql;
        get diagnostics v_n = row_count;
        v_t := v_t || format('ok(%s);', v_n);
      exception when others then v_t := v_t || sqlstate || ';';
      end;
    end loop;
  end;
  v_ok := v_t = repeat('42501;', 9) || 'ok(0);';
  v_out := v_out || format('%s | C02 | C1 | escrever direto nas tabelas, mudar etapa, criar notificação de mediador, substituir objeto (upsert) | esperado: 9x 42501 e 0 objetos alterados | obtido: %s',
                           case when v_ok then 'PASS' else 'FAIL' end, v_t);
  reset role;

  -- ===========================================================================
  -- C2: Saúde (A) fica na etapa 1 com 1 ficheiro; Automóvel (B) enviado só com
  -- as condições (o ficheiro da carta, carregado antes, não segue)
  -- ===========================================================================
  perform set_config('request.jwt.claims', json_build_object('sub', v_c2, 'role', 'authenticated')::text, true);
  perform set_config('request.jwt.claim.sub', v_c2::text, true);
  set local role authenticated;
  p_x := v_c2::text || '/' || gen_random_uuid()::text || '.jpg';
  insert into storage.objects (bucket_id, name, owner, owner_id, metadata)
  values ('request-files', p_x, v_c2, v_c2::text, jsonb_build_object('size', 50000, 'mimetype', 'image/jpeg'));
  perform public.attach_new_file(r_c2a, (select id from public.request_items where request_id = r_c2a and position = 1), p_x, 'cc.jpg');
  p_c2carta := v_c2::text || '/' || gen_random_uuid()::text || '.jpg';
  insert into storage.objects (bucket_id, name, owner, owner_id, metadata)
  values ('request-files', p_c2carta, v_c2, v_c2::text, jsonb_build_object('size', 60000, 'mimetype', 'image/jpeg'));
  perform public.attach_new_file(r_c2b, i_c2b_carta, p_c2carta, 'carta.jpg');
  p_c2cond := v_c2::text || '/' || gen_random_uuid()::text || '.pdf';
  insert into storage.objects (bucket_id, name, owner, owner_id, metadata)
  values ('request-files', p_c2cond, v_c2, v_c2::text, jsonb_build_object('size', 70000, 'mimetype', 'application/pdf'));
  perform public.attach_new_file(r_c2b, null, p_c2cond, 'condicoes.pdf');
  perform public.save_item_answer(i.id, 'Resposta ' || i.position) from public.request_items i
   where i.request_id = r_c2b and i.kind = 'I';
  select format('ficheiros=%s bytes=%s', x.file_count, x.byte_count) into v_t from public.submit_request(r_c2b) x;
  v_t := v_t || format(' coberto=%s', (select s.used_policy_conditions from public.request_submissions s where s.request_id = r_c2b));
  v_ok := v_t = 'ficheiros=1 bytes=70000 coberto=t';
  v_out := v_out || format('%s | CP03 | C2 | enviar só com as condições (documentos cobertos) | esperado: 1 ficheiro (as condições), 70000 bytes, coberto | obtido: %s',
                           case when v_ok then 'PASS' else 'FAIL' end, v_t);
  reset role;

  -- ===========================================================================
  -- C4: Pets enviado (depois retira a concessão)
  -- ===========================================================================
  perform set_config('request.jwt.claims', json_build_object('sub', v_c4, 'role', 'authenticated')::text, true);
  perform set_config('request.jwt.claim.sub', v_c4::text, true);
  set local role authenticated;
  p_c4 := v_c4::text || '/' || gen_random_uuid()::text || '.png';
  insert into storage.objects (bucket_id, name, owner, owner_id, metadata)
  values ('request-files', p_c4, v_c4, v_c4::text, jsonb_build_object('size', 40000, 'mimetype', 'image/png'));
  perform public.attach_new_file(r_c4, i_c4_cc, p_c4, 'cc.png');
  perform public.attach_archive_file(r_c4, i_c4_livro, (select id from public.client_files where storage_path = p_c4));
  perform public.save_item_answer(i_c4_tipo, 'Companhia');
  perform public.submit_request(r_c4);
  reset role;

  -- ===========================================================================
  -- MA (escritório A)
  -- ===========================================================================
  perform set_config('request.jwt.claims', json_build_object('sub', v_ma, 'role', 'authenticated')::text, true);
  perform set_config('request.jwt.claim.sub', v_ma::text, true);
  set local role authenticated;

  v_ok := auth.uid() = v_ma and private.my_role() = 'mediador';
  v_out := v_out || format('%s | S2 | MA | simulação de sessão | esperado: uid=MA mediador | obtido: %s',
                           case when v_ok then 'PASS' else 'FAIL' end, private.my_role());

  -- M01 pedido de C1 na etapa 2: objeto, metadados, respostas
  select format('objeto=%s metadados=%s nome=%s ligacoes=%s respostas=%s linhas=%s estado_cc=%s caminho=%s texto=%s envio=%s',
           (select count(*) from storage.objects where bucket_id = 'request-files' and name = p_cc),
           (select count(*) from public.client_files where id = f_cc),
           (select original_name from public.client_files where id = f_cc),
           (select count(*) from public.request_files where request_id = r_vida),
           (select count(*) from public.request_item_answers where request_id = r_vida),
           (select count(*) from public.get_request_responses(r_vida)),
           (select r.state || '/' || jsonb_array_length(r.files) from public.get_request_responses(r_vida) r where r.request_item_id = i_vida_cc),
           (select (r.files -> 0 ->> 'storage_path') = p_cc from public.get_request_responses(r_vida) r where r.request_item_id = i_vida_cc),
           (select r.text_value from public.get_request_responses(r_vida) r where r.request_item_id = i_vida_morada),
           (select count(*) from public.request_submissions where request_id = r_vida))
    into v_t;
  v_ok := v_t = 'objeto=0 metadados=1 nome=Cartão de Cidadão - frente e verso.jpg ligacoes=1 respostas=4 linhas=5 estado_cc=respondido/1 caminho=t texto=Resposta 2 envio=1';
  v_out := v_out || format('%s | M01 | MA | ler / gerar URL do ficheiro de C1 (etapa 2) e ler as respostas | esperado: objeto=0 (só pela sign-file-url, 003b), metadados com nome, 4 respostas, 5 linhas | obtido: %s',
                           case when v_ok then 'PASS' else 'FAIL' end, v_t);

  -- M02 pedido de C1 na etapa 1: só o progresso
  select format('objetos=%s ficheiros=%s ligacoes=%s respostas=%s rpc=%s progresso=%s',
           (select count(*) from storage.objects o where o.bucket_id = 'request-files' and o.name like v_c1::text || '/%' and o.name <> p_cc),
           (select count(*) from public.client_files where client_id = v_c1 and id <> f_cc),
           (select count(*) from public.request_files where request_id = r_auto),
           (select count(*) from public.request_item_answers where request_id = r_auto),
           (select count(*) from public.get_request_responses(r_auto)),
           (select format('%s/%s ficheiros=%s', p.answered_count, p.required_count, coalesce(p.file_count::text, 'null'))
              from public.get_requests_progress(array[r_auto]) p))
    into v_t;
  v_ok := v_t = 'objetos=0 ficheiros=0 ligacoes=0 respostas=0 rpc=0 progresso=6/6 ficheiros=null';
  v_out := v_out || format('%s | M02 | MA | pedido de C1 na etapa 1 (rascunho) | esperado: 0 ficheiros, 0 respostas; só "6 de 6" | obtido: %s',
                           case when v_ok then 'PASS' else 'FAIL' end, v_t);

  -- M03 C2 para B, C3, C4 (ainda ativa: vê), cobertos de C2 nunca
  select format('c2_b_objetos=%s c2_b_rpc=%s c2_a_etapa1=%s c3=%s c4_objeto=%s c4_linhas=%s',
           (select count(*) from storage.objects where bucket_id = 'request-files' and name in (p_c2cond, p_c2carta)),
           (select count(*) from public.get_request_responses(r_c2b)),
           (select count(*) from storage.objects where bucket_id = 'request-files' and name like v_c2::text || '/%'),
           (select count(*) from public.client_files where client_id = v_c3),
           (select count(*) from storage.objects where bucket_id = 'request-files' and name = p_c4),
           (select count(*) from public.get_request_responses(r_c4)))
    into v_t;
  v_ok := v_t = 'c2_b_objetos=0 c2_b_rpc=0 c2_a_etapa1=0 c3=0 c4_objeto=0 c4_linhas=3';
  v_out := v_out || format('%s | M03 | MA | ficheiros de C2 destinados a B, de C2 em etapa 1, de C3; C4 (ainda ativa) | esperado: 0, 0, 0, 0; C4 visível pelas RPCs (objeto direto 0, 003b) | obtido: %s',
                           case when v_ok then 'PASS' else 'FAIL' end, v_t);

  -- M04 MA não escreve nada
  v_t := '';
  begin
    insert into storage.objects (bucket_id, name, owner, owner_id, metadata)
    values ('request-files', v_c1::text || '/' || gen_random_uuid()::text || '.pdf', v_ma, v_ma::text, '{"size": 1, "mimetype": "application/pdf"}');
    v_t := v_t || 'ok;';
  exception when others then v_t := v_t || sqlstate || ';'; end;
  begin
    insert into storage.objects (bucket_id, name, owner, owner_id, metadata)
    values ('request-files', v_ma::text || '/' || gen_random_uuid()::text || '.pdf', v_ma, v_ma::text, '{"size": 1, "mimetype": "application/pdf"}');
    v_t := v_t || 'ok;';
  exception when others then v_t := v_t || sqlstate || ';'; end;
  update storage.objects set metadata = '{}'::jsonb where bucket_id = 'request-files' and name = p_cc;
  get diagnostics v_n = row_count;
  v_t := v_t || format('upd(%s);', v_n);
  perform set_config('storage.allow_delete_query', 'true', true);
  delete from storage.objects where bucket_id = 'request-files' and name = p_cc;
  get diagnostics v_n = row_count;
  perform set_config('storage.allow_delete_query', 'false', true);
  v_t := v_t || format('del(%s);', v_n);
  begin perform public.save_item_answer(i_auto_morada, 'x'); v_t := v_t || 'ok;'; exception when others then v_t := v_t || sqlerrm || ';'; end;
  begin perform public.attach_archive_file(r_auto, i_auto_dua, f_cc); v_t := v_t || 'ok;'; exception when others then v_t := v_t || sqlerrm || ';'; end;
  begin perform public.remove_request_file(l_cc2); v_t := v_t || 'ok;'; exception when others then v_t := v_t || sqlerrm || ';'; end;
  begin perform public.delete_my_file(f_cc); v_t := v_t || 'ok;'; exception when others then v_t := v_t || sqlerrm || ';'; end;
  begin perform public.submit_request(r_auto); v_t := v_t || 'ok;'; exception when others then v_t := v_t || sqlerrm || ';'; end;
  declare v_sql text; begin
    foreach v_sql in array array[
      format('update public.client_files set original_name = %L where id = %L', 'x', f_cc),
      format('delete from public.request_files where request_id = %L', r_vida),
      format('update public.request_item_answers set text_value = %L where request_id = %L', 'x', r_vida),
      format('delete from public.request_submissions where request_id = %L', r_vida)
    ] loop
      begin execute v_sql; get diagnostics v_n = row_count; v_t := v_t || format('ok(%s);', v_n);
      exception when others then v_t := v_t || sqlstate || ';'; end;
    end loop;
  end;
  v_ok := v_t = '42501;42501;upd(0);del(0);request_not_found;request_not_found;link_not_found;file_not_found;request_not_found;42501;42501;42501;42501;';
  v_out := v_out || format('%s | M04 | MA | carregar (pasta de C1 / própria), alterar e apagar objeto, responder, ligar, remover, apagar do arquivo, enviar, escrita direta | esperado: tudo recusado ou 0 linhas | obtido: %s',
                           case when v_ok then 'PASS' else 'FAIL' end, v_t);

  -- M05 notificação de envio (sino)
  select format('n=%s titulo=%s objeto=%s corpo=%s', count(*), max(l.title), bool_and(l.object_id = r_vida or l.object_id = r_c4),
                bool_and(l.body is null))
    into v_t from public.list_my_notifications(200, 0) l where l.kind = 'pedido_enviado' and l.object_id = r_vida;
  v_t := v_t || format(' total=%s', (select count(*) from public.list_my_notifications(200, 0) l where l.kind = 'pedido_enviado'));
  v_ok := v_t = format('n=1 titulo=%s C1 enviou o pedido de Vida objeto=t corpo=t total=2', v_tag);
  v_out := v_out || format('%s | M05 | MA | notificação ao mediador ao enviar | esperado: 1 por pedido enviado (Vida de C1 e Pets de C4), "{cliente} enviou o pedido de {tipo}", sem corpo | obtido: %s',
                           case when v_ok then 'PASS' else 'FAIL' end, replace(v_t, v_tag, 'TAG'));
  reset role;

  perform set_config('request.jwt.claims', json_build_object('sub', v_ma2, 'role', 'authenticated')::text, true);
  perform set_config('request.jwt.claim.sub', v_ma2::text, true);
  set local role authenticated;
  select count(*) into v_n from public.list_my_notifications(200, 0) l where l.kind = 'pedido_enviado';
  select count(*) into v_n2 from public.notifications where recipient_id = v_ma;
  v_ok := v_n = 2 and v_n2 = 0;
  v_out := v_out || format('%s | M06 | MA2 | o 2.º mediador do escritório também é avisado; não lê as de MA | esperado: 2 / 0 | obtido: %s / %s',
                           case when v_ok then 'PASS' else 'FAIL' end, v_n, v_n2);
  reset role;

  -- ===========================================================================
  -- MB (escritório B)
  -- ===========================================================================
  perform set_config('request.jwt.claims', json_build_object('sub', v_mb, 'role', 'authenticated')::text, true);
  perform set_config('request.jwt.claim.sub', v_mb::text, true);
  set local role authenticated;
  select format('a_objetos=%s a_rpc=%s a_ficheiros=%s a_respostas=%s notif_A=%s | b_condicoes=%s b_carta_coberta=%s b_estados=%s notif_B=%s',
           (select count(*) from storage.objects where bucket_id = 'request-files' and name in (p_cc, p_c4)),
           (select count(*) from public.get_request_responses(r_vida)),
           (select count(*) from public.client_files where client_id in (v_c1, v_c4)),
           (select count(*) from public.request_item_answers where request_id in (r_vida, r_c4)),
           (select count(*) from public.notifications where recipient_id in (v_ma, v_ma2)),
           (select count(*) from storage.objects where bucket_id = 'request-files' and name = p_c2cond),
           (select count(*) from storage.objects where bucket_id = 'request-files' and name = p_c2carta),
           (select string_agg(r.row_kind || ':' || r.state || ':' || jsonb_array_length(r.files), ',' order by r.position)
              from public.get_request_responses(r_c2b) r where r.kind = 'D'),
           (select count(*) from public.list_my_notifications(200, 0) l where l.kind = 'pedido_enviado' and l.object_id = r_c2b))
    into v_t;
  v_ok := v_t = 'a_objetos=0 a_rpc=0 a_ficheiros=0 a_respostas=0 notif_A=0 | b_condicoes=0 b_carta_coberta=0 b_estados=condicoes:respondido:1,item:coberto:0,item:coberto:0,item:coberto:0 notif_B=1';
  v_out := v_out || format('%s | B01 | MB | ficheiros e notificações destinados a A; o seu pedido de C2 (só condições seguem) | esperado: 0 em tudo de A; vê as condições, não a carta coberta | obtido: %s',
                           case when v_ok then 'PASS' else 'FAIL' end, v_t);
  reset role;

  -- ===========================================================================
  -- C1 apaga do arquivo o CC já enviado (4.3): "Removido pelo cliente"
  -- ===========================================================================
  perform set_config('request.jwt.claims', json_build_object('sub', v_c1, 'role', 'authenticated')::text, true);
  perform set_config('request.jwt.claim.sub', v_c1::text, true);
  set local role authenticated;
  select string_agg(u.type_name || ':' || u.stage, ',' order by u.stage) into v_t from public.get_file_usage(f_cc) u;
  select v_t || format(' | enviados=%s rascunhos=%s caminho=%s', x.sent_request_count, x.draft_request_count, x.delete_object_path = p_cc)
    into v_t from public.delete_my_file(f_cc) x;
  v_t := v_t || format(' nome=%s auto_cc=%s',
           coalesce((select original_name from public.client_files where id = f_cc), 'null'),
           (select r.state from public.get_request_responses(r_auto) r where r.request_item_id = i_auto_cc));
  perform set_config('storage.allow_delete_query', 'true', true);
  delete from storage.objects where bucket_id = 'request-files' and name = p_cc;
  get diagnostics v_n = row_count;
  perform set_config('storage.allow_delete_query', 'false', true);
  v_t := v_t || format(' objeto=%s', v_n);
  v_ok := v_t = 'Automóvel:1,Vida:2 | enviados=1 rascunhos=1 caminho=t nome=null auto_cc=por_responder objeto=1';
  v_out := v_out || format('%s | D01 | C1 | "Está usado em" e apagar do arquivo um documento enviado | esperado: 2 pedidos; 1 enviado marcado, 1 rascunho desligado, nome apagado, objeto apagável | obtido: %s',
                           case when v_ok then 'PASS' else 'FAIL' end, v_t);
  reset role;

  perform set_config('request.jwt.claims', json_build_object('sub', v_ma, 'role', 'authenticated')::text, true);
  perform set_config('request.jwt.claim.sub', v_ma::text, true);
  set local role authenticated;
  select format('estado=%s nome=%s removido=%s objeto=%s metadados=%s auditoria=%s',
           r.state, coalesce(r.files -> 0 ->> 'name', 'null'), (r.files -> 0 ->> 'removed_at') is not null,
           (select count(*) from storage.objects where bucket_id = 'request-files' and name = p_cc),
           (select count(*) from public.client_files where id = f_cc),
           (select count(*) from public.request_audit where request_id = r_vida and action = 'file_removed'))
    into v_t from public.get_request_responses(r_vida) r where r.request_item_id = i_vida_cc;
  v_ok := v_t = 'estado=removido_pelo_cliente nome=null removido=t objeto=0 metadados=0 auditoria=1';
  v_out := v_out || format('%s | D02 | MA | ver o item depois de o cliente apagar o documento | esperado: "Removido pelo cliente", sem nome nem ficheiro, auditoria 1 | obtido: %s',
                           case when v_ok then 'PASS' else 'FAIL' end, v_t);
  reset role;

  -- ===========================================================================
  -- Retirada: C4 retira; depois C1 retira
  -- ===========================================================================
  perform set_config('request.jwt.claims', json_build_object('sub', v_c4, 'role', 'authenticated')::text, true);
  perform set_config('request.jwt.claim.sub', v_c4::text, true);
  set local role authenticated;
  update public.consent_grants set status = 'retirada' where id = g_c4a;
  v_t := format('c4_le=%s ', (select count(*) from public.get_request_responses(r_c4)));
  reset role;
  perform set_config('request.jwt.claims', json_build_object('sub', v_ma, 'role', 'authenticated')::text, true);
  perform set_config('request.jwt.claim.sub', v_ma::text, true);
  set local role authenticated;
  select v_t || format('MA: objeto=%s ficheiros=%s ligacoes=%s respostas=%s rpc=%s progresso=%s envio=%s',
           (select count(*) from storage.objects where bucket_id = 'request-files' and name = p_c4),
           (select count(*) from public.client_files where client_id = v_c4),
           (select count(*) from public.request_files where request_id = r_c4),
           (select count(*) from public.request_item_answers where request_id = r_c4),
           (select count(*) from public.get_request_responses(r_c4)),
           (select count(*) from public.get_requests_progress(array[r_c4])),
           (select count(*) from public.request_submissions where request_id = r_c4))
    into v_t;
  v_ok := v_t = 'c4_le=3 MA: objeto=0 ficheiros=0 ligacoes=0 respostas=0 rpc=0 progresso=0 envio=0';
  v_out := v_out || format('%s | W01 | C4+MA | C4 retira depois do envio | esperado: C4 continua a ler (3); MA 0 em tudo, nova URL recusada | obtido: %s',
                           case when v_ok then 'PASS' else 'FAIL' end, v_t);
  reset role;

  perform set_config('request.jwt.claims', json_build_object('sub', v_c1, 'role', 'authenticated')::text, true);
  perform set_config('request.jwt.claim.sub', v_c1::text, true);
  set local role authenticated;
  update public.consent_grants set status = 'retirada' where id = g_c1a;
  v_t := '';
  begin perform public.save_item_answer(i_auto_morada, 'x'); v_t := v_t || 'ok;'; exception when others then v_t := v_t || sqlerrm || ';'; end;
  begin perform public.submit_request(r_auto); v_t := v_t || 'ok;'; exception when others then v_t := v_t || sqlerrm || ';'; end;
  begin perform public.remove_request_file(l_carta1); v_t := v_t || 'ok;'; exception when others then v_t := v_t || sqlerrm || ';'; end;
  select v_t || (select count(*) from public.get_request_responses(r_auto)) into v_t;
  reset role;
  perform set_config('request.jwt.claims', json_build_object('sub', v_ma, 'role', 'authenticated')::text, true);
  perform set_config('request.jwt.claim.sub', v_ma::text, true);
  set local role authenticated;
  select v_t || format(' | MA: rpc=%s progresso=%s ligacoes=%s respostas=%s',
           (select count(*) from public.get_request_responses(r_vida)),
           (select count(*) from public.get_requests_progress(array[r_vida, r_auto])),
           (select count(*) from public.request_files where request_id = r_vida),
           (select count(*) from public.request_item_answers where request_id = r_vida))
    into v_t;
  v_ok := v_t = 'access_withdrawn;access_withdrawn;link_not_found;7 | MA: rpc=0 progresso=0 ligacoes=0 respostas=0';
  v_out := v_out || format('%s | W02 | C1+MA | C1 retira: responder/enviar recusados (access_withdrawn), C1 lê o seu; MA 0 no pedido seguinte | esperado: access_withdrawn x2, link_not_found (já removido), 7 linhas | MA: 0 em tudo | obtido: %s',
                           case when v_ok then 'PASS' else 'FAIL' end, v_t);
  reset role;

  -- ===========================================================================
  -- Quotas: 50 MiB por pedido, 200 MiB por cliente, limites do upload
  -- ===========================================================================
  perform set_config('request.jwt.claims', json_build_object('sub', v_c5, 'role', 'authenticated')::text, true);
  perform set_config('request.jwt.claim.sub', v_c5::text, true);
  set local role authenticated;
  v_t := '';
  for v_i in 1 .. 7 loop
    p_x := v_c5::text || '/' || gen_random_uuid()::text || '.pdf';
    insert into storage.objects (bucket_id, name, owner, owner_id, metadata)
    values ('request-files', p_x, v_c5, v_c5::text,
            jsonb_build_object('size', case when v_i <= 5 then 10000000 when v_i = 6 then 2500000 else 2000000 end,
                               'mimetype', 'application/pdf'));
    begin
      perform public.attach_new_file(r_c5, case when v_i <= 5 then i_c5_cc else i_c5_exames end, p_x, 'doc ' || v_i || '.pdf');
      v_t := v_t || 'ok;';
    exception when others then
      get stacked diagnostics v_det = pg_exception_detail;
      v_t := v_t || sqlerrm || '(' || v_det || ');';
    end;
  end loop;
  v_t := v_t || (select p.byte_count from public.get_requests_progress(array[r_c5]) p);
  v_ok := v_t = repeat('ok;', 5) || 'request_quota_exceeded(52428800);ok;52000000';
  v_out := v_out || format('%s | Q01 | C5 | 50 MiB por pedido: 5x10 MB + 2,5 MB (recusado) + 2 MB | esperado: 5 ok, request_quota_exceeded(52428800), ok, 52000000 bytes | obtido: %s',
                           case when v_ok then 'PASS' else 'FAIL' end, v_t);
  reset role;

  -- 15 ficheiros de 10 MB já no arquivo de C5 (preparação como postgres; sem objetos)
  insert into public.client_files (id, client_id, storage_path, original_name, mime_type, size_bytes)
  select u.id, v_c5, v_c5::text || '/' || u.id::text || '.pdf', 'antigo.pdf', 'application/pdf', 10000000
  from (select gen_random_uuid() as id from generate_series(1, 15)) u;

  perform set_config('request.jwt.claims', json_build_object('sub', v_c5, 'role', 'authenticated')::text, true);
  perform set_config('request.jwt.claim.sub', v_c5::text, true);
  set local role authenticated;
  v_t := '';
  for v_i in 1 .. 2 loop
    p_x := v_c5::text || '/' || gen_random_uuid()::text || '.jpg';
    insert into storage.objects (bucket_id, name, owner, owner_id, metadata)
    values ('request-files', p_x, v_c5, v_c5::text,
            jsonb_build_object('size', case when v_i = 1 then 7000000 else 1000000 end, 'mimetype', 'image/jpeg'));
    begin
      perform public.attach_new_file(r_c5b, i_c5b_plantas, p_x, 'planta ' || v_i || '.jpg');
      v_t := v_t || 'ok;';
    exception when others then
      get stacked diagnostics v_det = pg_exception_detail;
      v_t := v_t || sqlerrm || '(' || v_det || ');';
    end;
  end loop;
  select v_t || format('usado=%s limites=%s/%s/%s/%s', u.used_bytes, u.client_limit_bytes, u.request_limit_bytes,
                       u.file_limit_bytes, u.files_per_item)
    into v_t from public.my_storage_usage() u;
  v_ok := v_t = 'ok;client_quota_exceeded(209715200);usado=209000000 limites=209715200/52428800/10485760/5';
  v_out := v_out || format('%s | Q02 | C5 | 200 MiB por cliente: 202 MB no arquivo + 7 MB (ok) + 1 MB (recusado) | esperado: ok, client_quota_exceeded(209715200), usado 209000000 | obtido: %s',
                           case when v_ok then 'PASS' else 'FAIL' end, v_t);
  reset role;

  -- Q03 limite de 10 objetos carregados e não registados (C3)
  perform set_config('request.jwt.claims', json_build_object('sub', v_c3, 'role', 'authenticated')::text, true);
  perform set_config('request.jwt.claim.sub', v_c3::text, true);
  set local role authenticated;
  v_t := '';
  for v_i in 1 .. 11 loop
    begin
      insert into storage.objects (bucket_id, name, owner, owner_id, metadata)
      values ('request-files', v_c3::text || '/' || gen_random_uuid()::text || '.jpg', v_c3, v_c3::text,
              '{"size": 1000, "mimetype": "image/jpeg"}');
      v_t := v_t || 'ok;';
    exception when others then v_t := v_t || sqlstate || ';';
    end;
  end loop;
  v_ok := v_t = repeat('ok;', 10) || '42501;';
  v_out := v_out || format('%s | Q03 | C3 | 11 uploads sem registar | esperado: 10 ok e o 11.º recusado (42501) | obtido: %s',
                           case when v_ok then 'PASS' else 'FAIL' end, v_t);
  reset role;

  -- Q04 limite de bytes no upload (C6 já com 200 MiB em objetos)
  insert into storage.objects (bucket_id, name, owner, owner_id, metadata)
  values ('request-files', v_c6::text || '/' || gen_random_uuid()::text || '.pdf', v_c6, v_c6::text,
          '{"size": 209715200, "mimetype": "application/pdf"}');
  perform set_config('request.jwt.claims', json_build_object('sub', v_c6, 'role', 'authenticated')::text, true);
  perform set_config('request.jwt.claim.sub', v_c6::text, true);
  set local role authenticated;
  begin
    insert into storage.objects (bucket_id, name, owner, owner_id, metadata)
    values ('request-files', v_c6::text || '/' || gen_random_uuid()::text || '.jpg', v_c6, v_c6::text,
            '{"size": 1000, "mimetype": "image/jpeg"}');
    v_t := 'ok';
  exception when others then v_t := sqlstate;
  end;
  v_ok := v_t = '42501';
  v_out := v_out || format('%s | Q04 | C6 | carregar com 200 MiB já ocupados | esperado: recusado (42501) | obtido: %s',
                           case when v_ok then 'PASS' else 'FAIL' end, v_t);
  reset role;

  -- ===========================================================================
  -- Admin
  -- ===========================================================================
  perform set_config('request.jwt.claims', json_build_object('sub', v_adm, 'role', 'authenticated')::text, true);
  perform set_config('request.jwt.claim.sub', v_adm::text, true);
  set local role authenticated;
  select format('objetos=%s buckets=%s ficheiros=%s ligacoes=%s respostas=%s envios=%s rpc=%s progresso=%s',
           (select count(*) from storage.objects where bucket_id = 'request-files'),
           (select count(*) from storage.buckets where id = 'request-files'),
           (select count(*) from public.client_files),
           (select count(*) from public.request_files),
           (select count(*) from public.request_item_answers),
           (select count(*) from public.request_submissions),
           (select count(*) from public.get_request_responses(r_c2b)),
           (select count(*) from public.get_requests_progress(array[r_c2a, r_c2b, r_c5])))
    into v_t;
  begin perform public.submit_request(r_c2a); v_t := v_t || ' enviar=ok';
  exception when others then v_t := v_t || ' enviar=' || sqlerrm; end;
  select v_t || format(' contagens=%s envios_ok=%s', count(*), bool_and(c.submitted_count >= 3 and c.file_count >= 1 and c.byte_count >= 1))
    into v_t from public.admin_storage_counts() c;
  v_ok := v_t = 'objetos=0 buckets=0 ficheiros=0 ligacoes=0 respostas=0 envios=0 rpc=0 progresso=0 enviar=request_not_found contagens=1 envios_ok=t';
  v_out := v_out || format('%s | AD01 | ADM | ler/listar objetos do bucket, ficheiros, respostas; enviar; métrica agregada | esperado: 0 em tudo, recusado, 1 linha de agregados | obtido: %s',
                           case when v_ok then 'PASS' else 'FAIL' end, v_t);
  reset role;

  perform set_config('request.jwt.claims', json_build_object('sub', v_ma, 'role', 'authenticated')::text, true);
  perform set_config('request.jwt.claim.sub', v_ma::text, true);
  set local role authenticated;
  select count(*) into v_n from public.admin_storage_counts();
  v_ok := v_n = 0;
  v_out := v_out || format('%s | AD02 | MA | métrica de armazenamento do admin | esperado: 0 linhas | obtido: %s',
                           case when v_ok then 'PASS' else 'FAIL' end, v_n);
  reset role;

  -- ===========================================================================
  -- Anónimo
  -- ===========================================================================
  perform set_config('request.jwt.claims', '', true);
  perform set_config('request.jwt.claim.sub', '', true);
  set local role anon;
  v_t := '';
  declare v_sql text; begin
    foreach v_sql in array array[
      'select count(*) from storage.objects where bucket_id = ''request-files''',
      'select count(*) from storage.buckets where id = ''request-files''',
      format('insert into storage.objects (bucket_id, name, metadata) values (''request-files'', %L, ''{"size": 1, "mimetype": "image/jpeg"}'') returning 1', v_c1::text || '/' || gen_random_uuid()::text || '.jpg'),
      'select count(*) from public.client_files',
      'select count(*) from public.request_files',
      'select count(*) from public.request_item_answers',
      'select count(*) from public.request_submissions',
      format('select count(*) from public.get_request_responses(%L)', r_c2b),
      format('select count(*) from public.get_requests_progress(array[%L]::uuid[])', r_c2b),
      format('select count(*) from public.save_item_answer(%L, %L)', i_auto_morada, 'x'),
      format('select count(*) from public.submit_request(%L)', r_auto),
      format('select count(*) from public.list_archive_suggestions(%L)', r_auto),
      'select count(*) from public.my_pending_file_deletions()',
      'select count(*) from public.admin_storage_counts()'
    ] loop
      begin
        execute v_sql into v_n;
        v_t := v_t || format('ok(%s);', v_n);
      exception when others then v_t := v_t || sqlstate || ';';
      end;
    end loop;
  end;
  reset role;
  v_ok := v_t = 'ok(0);ok(0);42501;' || repeat('42501;', 11);
  v_out := v_out || format('%s | X01 | anon | ler/listar o bucket (0), carregar, tabelas e RPCs novas | esperado: 0, 0 e 12x recusado (42501) | obtido: %s',
                           case when v_ok then 'PASS' else 'FAIL' end, v_t);

  -- ===========================================================================
  -- Servidor (postgres): métrica, auditoria, notificações, imutabilidade
  -- ===========================================================================
  select string_agg(format('%s:%s/%s/%s/%s/%s', case s.request_id when r_vida then 'vida' when r_c2b then 'c2b' when r_c4 then 'c4' end,
                           s.document_count, s.data_count, s.file_count, s.byte_count, s.used_policy_conditions),
                    ',' order by case s.request_id when r_vida then 1 when r_c2b then 2 else 3 end)
    into v_t from public.request_submissions s where s.request_id in (r_vida, r_c2b, r_c4);
  v_ok := v_t = 'vida:1/4/1/839680/f,c2b:3/3/1/70000/t,c4:2/1/1/40000/f';
  v_out := v_out || format('%s | E01 | servidor | métrica do envio (documentos/dados/ficheiros/bytes/condições), ficheiro reutilizado conta 1 vez | esperado: vida:1/4/1/839680/false,c2b:3/3/1/70000/true,c4:2/1/1/40000/false | obtido: %s',
                           case when v_ok then 'PASS' else 'FAIL' end, v_t);

  select format('submitted=%s autor=%s removed=%s notif MA=%s MA2=%s MB=%s C1=%s',
           (select count(*) from public.request_audit where request_id in (r_vida, r_c2b, r_c4) and action = 'submitted'),
           (select bool_and(actor_id = client_id) from public.request_audit where request_id in (r_vida, r_c2b, r_c4) and action = 'submitted'),
           (select count(*) from public.request_audit where request_id = r_vida and action = 'file_removed' and actor_id = v_c1),
           (select count(*) from public.notifications where recipient_id = v_ma and kind = 'pedido_enviado'),
           (select count(*) from public.notifications where recipient_id = v_ma2 and kind = 'pedido_enviado'),
           (select count(*) from public.notifications where recipient_id = v_mb and kind = 'pedido_enviado'),
           (select count(*) from public.notifications where recipient_id = v_c1 and kind = 'pedido_enviado'))
    into v_t;
  v_ok := v_t = 'submitted=3 autor=t removed=1 notif MA=2 MA2=2 MB=1 C1=0';
  v_out := v_out || format('%s | E02 | servidor | auditoria de envio e de apagar; 1 notificação por mediador do escritório | esperado: submitted=3 autor=cliente removed=1 MA=2 MA2=2 MB=1 C1=0 | obtido: %s',
                           case when v_ok then 'PASS' else 'FAIL' end, v_t);

  v_t := '';
  declare v_sql text; begin
    foreach v_sql in array array[
      format('update public.request_submissions set file_count = 9 where request_id = %L', r_vida),
      format('delete from public.request_submissions where request_id = %L', r_vida),
      format('delete from public.request_files where request_id = %L', r_vida),
      format('update public.request_files set sent_at = null where request_id = %L', r_c2b),
      format('update public.request_files set removed_at = null where request_id = %L', r_vida),
      format('insert into public.request_item_answers (request_item_id, request_id, text_value) values (%L, %L, %L)', i_c4_tipo, r_c4, 'x'),
      format('update public.request_item_answers set text_value = %L where request_id = %L', 'x', r_vida),
      format('delete from public.request_item_answers where request_id = %L', r_vida),
      format('update public.client_files set deleted_at = null, deleted_reason = null, original_name = %L where id = %L', 'x', f_cc),
      format('update public.client_files set original_name = %L where storage_path = %L', 'outro', p_c4),
      format('update public.client_files set size_bytes = 1 where storage_path = %L', p_c4),
      format('delete from public.request_audit where request_id = %L', r_vida)
    ] loop
      begin
        execute v_sql;
        get diagnostics v_n = row_count;
        v_t := v_t || format('ok(%s);', v_n);
      exception when others then v_t := v_t || sqlstate || ';';
      end;
    end loop;
  end;
  v_ok := v_t = repeat('42501;', 12);
  v_out := v_out || format('%s | E03 | servidor | imutáveis depois do envio: métrica, ligações, respostas, lápide, nome/tamanho, auditoria | esperado: 12x 42501 | obtido: %s',
                           case when v_ok then 'PASS' else 'FAIL' end, v_t);

  -- ---------------------------------------------------------------------------
  -- Relatório. O erro é propositado: obriga ao ROLLBACK de tudo.
  -- ---------------------------------------------------------------------------
  select count(*) filter (where x like 'PASS%'), count(*) filter (where x like 'FAIL%')
    into v_pass, v_fail
  from unnest(v_out) as x;

  raise exception using
    errcode = 'P0001',
    message = format(E'QA 003: %s PASS, %s FAIL (de %s linhas). Erro propositado: ROLLBACK feito, nada ficou gravado.\n%s',
                     v_pass, v_fail, cardinality(v_out), array_to_string(v_out, E'\n'));
end
$qa$;
