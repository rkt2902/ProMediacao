-- =============================================================================
-- QA 003b URL assinada no servidor (decisão D1 = B): matriz de quem pode obter
-- uma URL e de quem ainda lê objetos diretamente
-- Ficheiro : supabase/tests/003b_sign_url_matrix.sql
-- Data     : 2026-11-30
-- Spec     : docs/features/003-responde-pedido/02-spec.md (6.3, 6.4, US 7, decisão 5)
-- Requer   : 001 a 001e, 002, 003 e 20261130120000_003b_sign_url aplicadas.
--
-- COMO CORRER (SQL Editor do Supabase, ou API de gestão, como postgres)
--   Colar o ficheiro inteiro e correr. TERMINA SEMPRE EM ERRO, de propósito: o
--   erro é o relatório ("QA 003b: N PASS, N FAIL ...") e faz o ROLLBACK de tudo
--   (utilizadores, escritórios, concessões, pedidos, objetos, ficheiros).
--
-- COMO SIMULA (igual à 003)
--   Papéis: set local role authenticated|anon + request.jwt.claims e
--   request.jwt.claim.sub. Upload = INSERT em storage.objects com o papel do
--   cliente. "Ler o objeto direto" = SELECT em storage.objects com o papel do
--   utilizador (é o que a Storage API exige para createSignedUrl/download).
--   "A função sign-file-url autoriza" = public.file_for_signed_url(file_id)
--   devolve 1 linha com a sessão do utilizador (é exatamente a chamada que a
--   função faz com o JWT antes de assinar; 0 linhas = 404 not_found). A
--   assinatura em si (service role, 60 s) é verificada ao vivo pelo QA com
--   curl, ver o README das funções.
--
-- Dados (novos, @example.invalid, nomes "qa003b-..."):
--   escritórios A e B; MA (A), MB (B); C1 (ativa com A; Vida enviado com o CC,
--   Automóvel em rascunho com um ficheiro), C2 (ativa com A, sem ficheiros),
--   ADM; anónimo.
-- =============================================================================

do $qa$
declare
  v_tag  text := 'qa003b-' || substr(replace(gen_random_uuid()::text, '-', ''), 1, 10);
  v_ver  text;
  v_a    uuid := gen_random_uuid();
  v_b    uuid := gen_random_uuid();
  v_ma   uuid := gen_random_uuid();
  v_mb   uuid := gen_random_uuid();
  v_c1   uuid := gen_random_uuid();
  v_c2   uuid := gen_random_uuid();
  v_adm  uuid := gen_random_uuid();
  g_c1a  uuid;
  j_auto jsonb; j_vida jsonb;
  r_auto uuid; r_vida uuid;
  i_vida_cc uuid; i_auto_cc uuid;
  p_sent text; f_sent uuid;   -- ficheiro enviado (Vida, etapa 2)
  p_draft text; f_draft uuid; -- ficheiro em rascunho (Automóvel, etapa 1)
  v_out  text[] := '{}';
  v_ok   boolean;
  v_t    text;
  v_pass int; v_fail int;
begin
  -- ---------------------------------------------------------------------------
  -- 0. Preparação (como postgres)
  -- ---------------------------------------------------------------------------
  perform set_config('request.jwt.claims', '', true);
  perform set_config('request.jwt.claim.sub', '', true);
  v_ver := public.current_consent_version();
  if v_ver is null then raise exception 'Preparação: consent_texts vazio'; end if;
  if to_regprocedure('public.file_for_signed_url(uuid)') is null then
    raise exception 'Preparação: public.file_for_signed_url não existe (migração 003b por aplicar?)';
  end if;

  insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at,
                          raw_app_meta_data, raw_user_meta_data, created_at, updated_at, is_sso_user, is_anonymous,
                          last_sign_in_at)
  select u.id, '00000000-0000-0000-0000-000000000000'::uuid, 'authenticated', 'authenticated',
         v_tag || '-' || u.k || '@example.invalid', '', now(),
         '{"provider":"email","providers":["email"]}'::jsonb, '{}'::jsonb, now(), now(), false, false, now()
  from (values (v_ma, 'ma'), (v_mb, 'mb'), (v_c1, 'c1'), (v_c2, 'c2'), (v_adm, 'adm')) as u(id, k);

  insert into public.profiles (id, role, full_name, email)
  select u.id, u.r::public.app_role, v_tag || ' ' || upper(u.k), v_tag || '-' || u.k || '@example.invalid'
  from (values (v_ma, 'ma', 'mediador'), (v_mb, 'mb', 'mediador'), (v_c1, 'c1', 'cliente'),
               (v_c2, 'c2', 'cliente'), (v_adm, 'adm', 'admin')) as u(id, k, r);

  insert into public.offices (id, name) values (v_a, v_tag || ' Escritório A'), (v_b, v_tag || ' Escritório B');
  insert into public.office_members (user_id, office_id) values (v_ma, v_a), (v_mb, v_b);

  insert into public.consent_grants (client_id, office_id, status, consent_version, created_by)
    values (v_c1, v_a, 'ativa', v_ver, v_ma) returning id into g_c1a;
  insert into public.consent_grants (client_id, office_id, status, consent_version, created_by)
    values (v_c2, v_a, 'ativa', v_ver, v_ma);

  select jsonb_agg(jsonb_build_object('catalog_item_id', i.id) order by i.position) into j_auto
    from public.insurance_type_items i where i.type_code = 'automovel' and i.active;
  select jsonb_agg(jsonb_build_object('catalog_item_id', i.id) order by i.position) into j_vida
    from public.insurance_type_items i where i.type_code = 'vida' and i.active;

  perform set_config('request.jwt.claims', json_build_object('sub', v_ma, 'role', 'authenticated')::text, true);
  perform set_config('request.jwt.claim.sub', v_ma::text, true);
  set local role authenticated;
  select x.request_id into r_auto from public.create_requests(v_c1,
    jsonb_build_array(jsonb_build_object('type_code', 'automovel', 'items', j_auto)), true, null) x;
  select x.request_id into r_vida from public.create_requests(v_c1,
    jsonb_build_array(jsonb_build_object('type_code', 'vida', 'items', j_vida)), false, null) x;
  reset role;

  select id into i_vida_cc from public.request_items where request_id = r_vida and position = 1;
  select id into i_auto_cc from public.request_items where request_id = r_auto and position = 1;

  -- C1 carrega o CC no Vida (e envia) e outro ficheiro no Automóvel (rascunho)
  perform set_config('request.jwt.claims', json_build_object('sub', v_c1, 'role', 'authenticated')::text, true);
  perform set_config('request.jwt.claim.sub', v_c1::text, true);
  set local role authenticated;
  p_sent := v_c1::text || '/' || gen_random_uuid()::text || '.jpg';
  insert into storage.objects (bucket_id, name, owner, owner_id, metadata)
  values ('request-files', p_sent, v_c1, v_c1::text, jsonb_build_object('size', 200000, 'mimetype', 'image/jpeg'));
  select x.file_id into f_sent from public.attach_new_file(r_vida, i_vida_cc, p_sent, 'CC.jpg') x;
  p_draft := v_c1::text || '/' || gen_random_uuid()::text || '.pdf';
  insert into storage.objects (bucket_id, name, owner, owner_id, metadata)
  values ('request-files', p_draft, v_c1, v_c1::text, jsonb_build_object('size', 3000, 'mimetype', 'application/pdf'));
  select x.file_id into f_draft from public.attach_new_file(r_auto, i_auto_cc, p_draft, 'CC rascunho.pdf') x;
  perform public.save_item_answer(i.id, 'Resposta ' || i.position) from public.request_items i
   where i.request_id = r_vida and i.kind = 'I';
  perform public.submit_request(r_vida);
  reset role;
  perform set_config('request.jwt.claims', '', true);
  perform set_config('request.jwt.claim.sub', '', true);

  if (select stage from public.requests where id = r_vida) <> 2 then
    raise exception 'Preparação: o pedido Vida não ficou na etapa 2';
  end if;

  -- ---------------------------------------------------------------------------
  -- 1. Esquema (como postgres)
  -- ---------------------------------------------------------------------------
  select format('mediador=%s cliente_select=%s cliente_insert=%s cliente_delete=%s',
           (select count(*) from pg_policies where schemaname = 'storage' and tablename = 'objects'
              and policyname = 'request_files_obj_select_mediator'),
           (select count(*) from pg_policies where schemaname = 'storage' and tablename = 'objects'
              and policyname = 'request_files_obj_select_client'),
           (select count(*) from pg_policies where schemaname = 'storage' and tablename = 'objects'
              and policyname = 'request_files_obj_insert_client'),
           (select count(*) from pg_policies where schemaname = 'storage' and tablename = 'objects'
              and policyname = 'request_files_obj_delete_client'))
    into v_t;
  v_ok := v_t = 'mediador=0 cliente_select=1 cliente_insert=1 cliente_delete=1';
  v_out := v_out || format('%s | B01 | servidor | política de SELECT do mediador em storage.objects retirada; as do cliente ficam | esperado: mediador=0, cliente 1/1/1 | obtido: %s',
                           case when v_ok then 'PASS' else 'FAIL' end, v_t);

  select format('invoker=%s search_path=%s anon=%s authenticated=%s public=%s overloads=%s',
           not p.prosecdef,
           coalesce(array_to_string(p.proconfig, ','), 'null'),
           has_function_privilege('anon', p.oid, 'execute'),
           has_function_privilege('authenticated', p.oid, 'execute'),
           exists (select 1 from aclexplode(coalesce(p.proacl, acldefault('f', p.proowner))) a
                    where a.grantee = 0 and a.privilege_type = 'EXECUTE'),
           (select count(*) from pg_proc q join pg_namespace m on m.oid = q.pronamespace
             where m.nspname = 'public' and q.proname = 'file_for_signed_url'))
    into v_t
  from pg_proc p where p.oid = 'public.file_for_signed_url(uuid)'::regprocedure;
  v_ok := v_t = 'invoker=t search_path=search_path="" anon=f authenticated=t public=f overloads=1';
  v_out := v_out || format('%s | B02 | servidor | RPC de autorização: invoker, search_path fixo, sem anon/public, sem overloads | esperado: invoker=t search_path="" anon=f authenticated=t public=f 1 | obtido: %s',
                           case when v_ok then 'PASS' else 'FAIL' end, v_t);

  -- ---------------------------------------------------------------------------
  -- 2. C1 (titular)
  -- ---------------------------------------------------------------------------
  perform set_config('request.jwt.claims', json_build_object('sub', v_c1, 'role', 'authenticated')::text, true);
  perform set_config('request.jwt.claim.sub', v_c1::text, true);
  set local role authenticated;
  v_ok := auth.uid() = v_c1 and private.my_role() = 'cliente';
  v_out := v_out || format('%s | S1 | C1 | simulação de sessão | esperado: uid=C1 cliente | obtido: %s',
                           case when v_ok then 'PASS' else 'FAIL' end, private.my_role());

  select format('enviado=%s rascunho=%s caminho=%s nome=%s objetos_diretos=%s',
           (select count(*) from public.file_for_signed_url(f_sent)),
           (select count(*) from public.file_for_signed_url(f_draft)),
           (select x.storage_path = p_sent from public.file_for_signed_url(f_sent) x),
           (select x.original_name from public.file_for_signed_url(f_sent) x),
           (select count(*) from storage.objects where bucket_id = 'request-files' and name in (p_sent, p_draft)))
    into v_t;
  v_ok := v_t = 'enviado=1 rascunho=1 caminho=t nome=CC.jpg objetos_diretos=2';
  v_out := v_out || format('%s | T01 | C1 | URL dos seus ficheiros (enviado e rascunho); continua a ler os seus objetos | esperado: 1, 1, caminho certo, objetos=2 | obtido: %s',
                           case when v_ok then 'PASS' else 'FAIL' end, v_t);
  reset role;

  -- ---------------------------------------------------------------------------
  -- 3. MA (escritório A, concessão ativa)
  -- ---------------------------------------------------------------------------
  perform set_config('request.jwt.claims', json_build_object('sub', v_ma, 'role', 'authenticated')::text, true);
  perform set_config('request.jwt.claim.sub', v_ma::text, true);
  set local role authenticated;
  v_ok := auth.uid() = v_ma and private.my_role() = 'mediador';
  v_out := v_out || format('%s | S2 | MA | simulação de sessão | esperado: uid=MA mediador | obtido: %s',
                           case when v_ok then 'PASS' else 'FAIL' end, private.my_role());

  select format('url=%s caminho=%s objeto_direto=%s objetos_de_c1=%s',
           (select count(*) from public.file_for_signed_url(f_sent)),
           (select x.storage_path = p_sent from public.file_for_signed_url(f_sent) x),
           (select count(*) from storage.objects where bucket_id = 'request-files' and name = p_sent),
           (select count(*) from storage.objects where bucket_id = 'request-files' and name like v_c1::text || '/%'))
    into v_t;
  v_ok := v_t = 'url=1 caminho=t objeto_direto=0 objetos_de_c1=0';
  v_out := v_out || format('%s | T02 | MA | ficheiro enviado de C1 (etapa 2, ativa): URL só pela função; ler o objeto direto | esperado: função autoriza (1), objeto direto 0 (createSignedUrl da app recusado) | obtido: %s',
                           case when v_ok then 'PASS' else 'FAIL' end, v_t);

  select format('rascunho=%s inexistente=%s nulo=%s',
           (select count(*) from public.file_for_signed_url(f_draft)),
           (select count(*) from public.file_for_signed_url(gen_random_uuid())),
           (select count(*) from public.file_for_signed_url(null)))
    into v_t;
  v_ok := v_t = 'rascunho=0 inexistente=0 nulo=0';
  v_out := v_out || format('%s | T03 | MA | ficheiro de C1 em rascunho (etapa 1), id inexistente, null | esperado: 0, 0, 0 (404 igual) | obtido: %s',
                           case when v_ok then 'PASS' else 'FAIL' end, v_t);
  reset role;

  -- ---------------------------------------------------------------------------
  -- 4. MB, C2, ADM, anónimo
  -- ---------------------------------------------------------------------------
  v_t := '';
  declare v_who uuid; v_k text; begin
    foreach v_k in array array['MB', 'C2', 'ADM'] loop
      v_who := case v_k when 'MB' then v_mb when 'C2' then v_c2 else v_adm end;
      perform set_config('request.jwt.claims', json_build_object('sub', v_who, 'role', 'authenticated')::text, true);
      perform set_config('request.jwt.claim.sub', v_who::text, true);
      set local role authenticated;
      v_t := v_t || format('%s=%s/%s/%s ', v_k,
               (select count(*) from public.file_for_signed_url(f_sent)),
               (select count(*) from public.file_for_signed_url(f_draft)),
               (select count(*) from storage.objects where bucket_id = 'request-files' and name in (p_sent, p_draft)));
      reset role;
    end loop;
  end;
  v_ok := v_t = 'MB=0/0/0 C2=0/0/0 ADM=0/0/0 ';
  v_out := v_out || format('%s | T04 | MB, C2, ADM | URL e leitura direta dos ficheiros de C1 (outro escritório, outro cliente, admin) | esperado: 0 em tudo | obtido: %s',
                           case when v_ok then 'PASS' else 'FAIL' end, v_t);

  perform set_config('request.jwt.claims', json_build_object('role', 'anon')::text, true);
  perform set_config('request.jwt.claim.sub', '', true);
  set local role anon;
  begin
    perform public.file_for_signed_url(f_sent);
    v_t := 'executou';
  exception when others then v_t := sqlstate;
  end;
  v_t := v_t || format(' objetos=%s',
           (select count(*) from storage.objects where bucket_id = 'request-files' and name in (p_sent, p_draft)));
  reset role;
  v_ok := v_t = '42501 objetos=0';
  v_out := v_out || format('%s | T05 | anónimo | chamar a RPC; ler objetos | esperado: 42501 (a função dá 401 antes), 0 objetos | obtido: %s',
                           case when v_ok then 'PASS' else 'FAIL' end, v_t);

  -- ---------------------------------------------------------------------------
  -- 5. Retirada: C1 retira; MA perde a URL de imediato, C1 não
  -- ---------------------------------------------------------------------------
  perform set_config('request.jwt.claims', json_build_object('sub', v_c1, 'role', 'authenticated')::text, true);
  perform set_config('request.jwt.claim.sub', v_c1::text, true);
  set local role authenticated;
  update public.consent_grants set status = 'retirada' where id = g_c1a;
  v_t := format('C1=%s ', (select count(*) from public.file_for_signed_url(f_sent)));
  reset role;
  perform set_config('request.jwt.claims', json_build_object('sub', v_ma, 'role', 'authenticated')::text, true);
  perform set_config('request.jwt.claim.sub', v_ma::text, true);
  set local role authenticated;
  v_t := v_t || format('MA=%s/%s',
           (select count(*) from public.file_for_signed_url(f_sent)),
           (select count(*) from storage.objects where bucket_id = 'request-files' and name = p_sent));
  reset role;
  v_ok := v_t = 'C1=1 MA=0/0';
  v_out := v_out || format('%s | W01 | C1+MA | depois da retirada: nova URL | esperado: C1 continua (1); MA recusado no pedido seguinte (0, 404) | obtido: %s',
                           case when v_ok then 'PASS' else 'FAIL' end, v_t);

  -- ---------------------------------------------------------------------------
  -- 6. Apagar do dossiê: nem o titular obtém URL da lápide
  -- ---------------------------------------------------------------------------
  perform set_config('request.jwt.claims', json_build_object('sub', v_c1, 'role', 'authenticated')::text, true);
  perform set_config('request.jwt.claim.sub', v_c1::text, true);
  set local role authenticated;
  perform public.delete_my_file(f_sent);
  v_t := format('lapide=%s rascunho=%s',
           (select count(*) from public.file_for_signed_url(f_sent)),
           (select count(*) from public.file_for_signed_url(f_draft)));
  reset role;
  v_ok := v_t = 'lapide=0 rascunho=1';
  v_out := v_out || format('%s | D01 | C1 | URL de um ficheiro apagado do dossiê (objeto ainda por apagar) | esperado: 0; os outros continuam (1) | obtido: %s',
                           case when v_ok then 'PASS' else 'FAIL' end, v_t);

  -- ---------------------------------------------------------------------------
  -- Relatório. O erro é propositado: obriga ao ROLLBACK de tudo.
  -- ---------------------------------------------------------------------------
  perform set_config('request.jwt.claims', '', true);
  perform set_config('request.jwt.claim.sub', '', true);
  select count(*) filter (where x like 'PASS%'), count(*) filter (where x like 'FAIL%')
    into v_pass, v_fail
  from unnest(v_out) as x;

  raise exception using
    errcode = 'P0001',
    message = format(E'QA 003b: %s PASS, %s FAIL (de %s linhas). Erro propositado: ROLLBACK feito, nada ficou gravado.\n%s',
                     v_pass, v_fail, cardinality(v_out), array_to_string(v_out, E'\n'));
end
$qa$;
