-- =============================================================================
-- QA 003c Substituir um ficheiro (bug 1) e auditoria de apagar do dossiê (bug 5)
-- Ficheiro : supabase/tests/003c_replace_matrix.sql
-- Data     : 2026-11-30
-- Spec     : docs/features/003-responde-pedido/02-spec.md (2.11, 4.3);
--            05-qa.md (bugs 1 e 5)
-- Requer   : 001 a 001e, 002, 003, 003b e 20261130130000_003c_replace_file.
--
-- COMO CORRER (SQL Editor do Supabase, ou API de gestão, como postgres)
--   Colar o ficheiro inteiro e correr. TERMINA SEMPRE EM ERRO, de propósito: o
--   erro é o relatório ("QA 003c: N PASS, N FAIL ...") e faz o ROLLBACK de tudo
--   (utilizadores, escritórios, concessões, pedidos, objetos, ficheiros).
--
-- COMO SIMULA (igual à 003 e à 003b)
--   Papéis: set local role authenticated|anon + request.jwt.claims e
--   request.jwt.claim.sub. Upload = INSERT em storage.objects (como postgres,
--   com owner_id = cliente, que é o que a Storage API grava; a política de
--   INSERT já é testada na 003). Os tamanhos vêm de metadata.size (não há
--   bytes reais), por isso 10 MiB custam o mesmo que 1 byte.
--
-- Dados (novos, @example.invalid, nomes "qa003c-..."):
--   escritórios A e B; MA (A), MB (B); C1 (ativa com A), C2 (ativa com A), ADM.
--   Pedidos de C1 (todos para A):
--     Automóvel (com condições): CC com 5 ficheiros (4 x 10 MiB + 8 MiB),
--       Carta 1 MiB, DUA 1 MiB = 50 MiB (pedido e item cheios).
--     Vida: CC com 1000 bytes; o arquivo de C1 é enchido até 200 MiB.
--     Animais (com condições): CC e livro ligados do arquivo, condições
--       particulares; enviado com os Documentos cobertos (não seguem).
-- =============================================================================

do $qa$
declare
  v_tag  text := 'qa003c-' || substr(replace(gen_random_uuid()::text, '-', ''), 1, 10);
  v_ver  text;
  v_a    uuid := gen_random_uuid();
  v_b    uuid := gen_random_uuid();
  v_ma   uuid := gen_random_uuid();
  v_mb   uuid := gen_random_uuid();
  v_c1   uuid := gen_random_uuid();
  v_c2   uuid := gen_random_uuid();
  v_adm  uuid := gen_random_uuid();
  g_c1a  uuid;
  j_auto jsonb; j_vida jsonb; j_pets jsonb;
  r_auto uuid; r_vida uuid; r_pets uuid;
  i_auto_cc uuid; i_auto_carta uuid; i_auto_dua uuid; i_vida_cc uuid; i_pets_1 uuid; i_pets_2 uuid;
  l_cc1 uuid; l_carta uuid; l_dua uuid; l_vida uuid; l_cond uuid; l_new uuid;
  f_cc1 uuid; f_carta uuid; f_dua uuid; f_vida uuid; f_cond uuid;
  p_cc1 text; p_x text; p_c2 text;
  v_fill uuid[] := '{}';
  v_used bigint;
  v_k    int;
  v_n    int;
  rec    record;
  v_out  text[] := '{}';
  v_ok   boolean;
  v_t    text;
  v_pass int; v_fail int;
  c_mib  constant bigint := 1048576;
begin
  -- ---------------------------------------------------------------------------
  -- 0. Preparação (como postgres)
  -- ---------------------------------------------------------------------------
  perform set_config('request.jwt.claims', '', true);
  perform set_config('request.jwt.claim.sub', '', true);
  v_ver := public.current_consent_version();
  if v_ver is null then raise exception 'Preparação: consent_texts vazio'; end if;
  if to_regprocedure('public.replace_request_file(uuid, text, text)') is null then
    raise exception 'Preparação: public.replace_request_file não existe (migração 003c por aplicar?)';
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
  select jsonb_agg(jsonb_build_object('catalog_item_id', i.id) order by i.position) into j_pets
    from public.insurance_type_items i where i.type_code = 'pets' and i.active;

  perform set_config('request.jwt.claims', json_build_object('sub', v_ma, 'role', 'authenticated')::text, true);
  perform set_config('request.jwt.claim.sub', v_ma::text, true);
  set local role authenticated;
  select x.request_id into r_auto from public.create_requests(v_c1,
    jsonb_build_array(jsonb_build_object('type_code', 'automovel', 'items', j_auto)), true, null) x;
  select x.request_id into r_vida from public.create_requests(v_c1,
    jsonb_build_array(jsonb_build_object('type_code', 'vida', 'items', j_vida)), false, null) x;
  select x.request_id into r_pets from public.create_requests(v_c1,
    jsonb_build_array(jsonb_build_object('type_code', 'pets', 'items', j_pets)), true, null) x;
  reset role;

  select id into i_auto_cc    from public.request_items where request_id = r_auto and position = 1;
  select id into i_auto_carta from public.request_items where request_id = r_auto and position = 3;
  select id into i_auto_dua   from public.request_items where request_id = r_auto and position = 4;
  select id into i_vida_cc    from public.request_items where request_id = r_vida and position = 1;
  select id into i_pets_1     from public.request_items where request_id = r_pets and position = 1;
  select id into i_pets_2     from public.request_items where request_id = r_pets and position = 2;
  if (select count(*) from public.request_items
       where id in (i_auto_cc, i_auto_carta, i_auto_dua, i_vida_cc, i_pets_1, i_pets_2) and kind = 'D') <> 6 then
    raise exception 'Preparação: itens Documento do catálogo não são os esperados';
  end if;

  -- Objetos "carregados" por C1 (e um por C2): 21 objetos de uma vez, caminhos
  -- p_obj[n]; tamanhos e tipos por n abaixo.
  create temp table if not exists qa003c_obj (n int primary key, path text, size bigint, mime text) on commit drop;
  truncate qa003c_obj;
  grant select on qa003c_obj to authenticated, anon;  -- lido dentro das chamadas com o papel do utilizador
  insert into qa003c_obj (n, path, size, mime)
  select n,
         case when n = 21 then v_c2::text else v_c1::text end || '/' || gen_random_uuid()::text
           || case when m = 'application/pdf' then '.pdf' else '.jpg' end,
         s, m
  from (values
    (1, 10 * c_mib, 'image/jpeg'), (2, 10 * c_mib, 'image/jpeg'), (3, 10 * c_mib, 'image/jpeg'),
    (4, 10 * c_mib, 'image/jpeg'), (5, 8 * c_mib, 'application/pdf'),          -- CC automóvel (5)
    (6, 1 * c_mib, 'image/jpeg'), (7, 1 * c_mib, 'image/jpeg'),                -- carta, DUA
    (8, 1000, 'image/jpeg'),                                                   -- CC vida
    (9, 50000, 'application/pdf'),                                             -- condições (animais)
    (10, 10 * c_mib, 'image/jpeg'),                                            -- R01 novo (cheio)
    (11, 1 * c_mib + 1, 'image/jpeg'),                                         -- R02 quota do pedido
    (12, 1000, 'application/pdf'),                                             -- R03 tipo (nome .jpg)
    (13, 10485761, 'image/jpeg'),                                              -- R04 > 10 MiB
    (14, 500000, 'image/jpeg'),                                                -- R05 DUA reutilizado
    (15, 60000, 'application/pdf'),                                            -- R06 condições
    (16, 1000, 'image/jpeg'),                                                  -- Q01 troca a 200 MiB
    (17, 1001, 'image/jpeg'),                                                  -- Q02 quota do cliente
    (18, 2000, 'image/jpeg'),                                                  -- isolamento (C1)
    (19, 2000, 'image/jpeg'),                                                  -- etapa 2 / retirada
    (20, 2000, 'image/jpeg'),                                                  -- repetir
    (21, 2000, 'image/jpeg')                                                   -- objeto de C2
  ) as v(n, s, m);
  -- R03: extensão .jpg mas o Storage diz PDF
  update qa003c_obj set path = regexp_replace(path, '\.pdf$', '.jpg') where n = 12;
  insert into storage.objects (bucket_id, name, owner, owner_id, metadata)
  select 'request-files', o.path, case when o.n = 21 then v_c2 else v_c1 end,
         case when o.n = 21 then v_c2 else v_c1 end::text,
         jsonb_build_object('size', o.size, 'mimetype', o.mime)
  from qa003c_obj o;
  select path into p_cc1 from qa003c_obj where n = 1;
  select path into p_c2  from qa003c_obj where n = 21;

  -- C1 liga os ficheiros
  perform set_config('request.jwt.claims', json_build_object('sub', v_c1, 'role', 'authenticated')::text, true);
  perform set_config('request.jwt.claim.sub', v_c1::text, true);
  set local role authenticated;
  for v_k in 1..5 loop
    perform public.attach_new_file(r_auto, i_auto_cc, (select path from qa003c_obj where n = v_k), 'CC ' || v_k || '.jpg');
  end loop;
  select x.link_id, x.file_id into l_carta, f_carta
    from public.attach_new_file(r_auto, i_auto_carta, (select path from qa003c_obj where n = 6), 'Carta.jpg') x;
  select x.link_id, x.file_id into l_dua, f_dua
    from public.attach_new_file(r_auto, i_auto_dua, (select path from qa003c_obj where n = 7), 'DUA.jpg') x;
  select x.link_id, x.file_id into l_vida, f_vida
    from public.attach_new_file(r_vida, i_vida_cc, (select path from qa003c_obj where n = 8), 'CC vida.jpg') x;
  select x.link_id, x.file_id into l_cond, f_cond
    from public.attach_new_file(r_pets, null, (select path from qa003c_obj where n = 9), 'Condições.pdf') x;
  perform public.attach_archive_file(r_pets, i_pets_2, f_dua);   -- DUA também usado nos Animais
  reset role;
  select l.id, l.file_id into l_cc1, f_cc1 from public.request_files l
    join public.client_files f on f.id = l.file_id where f.storage_path = p_cc1;

  select format('cc=%s pedido=%s', (select count(*) from public.request_files where request_item_id = i_auto_cc),
                private.request_live_bytes(r_auto)) into v_t;
  if v_t <> format('cc=5 pedido=%s', 50 * c_mib) then
    raise exception 'Preparação: automóvel não ficou cheio (%)', v_t;
  end if;

  -- ---------------------------------------------------------------------------
  -- 1. Esquema (como postgres)
  -- ---------------------------------------------------------------------------
  select format('definer=%s search_path=%s anon=%s authenticated=%s public=%s overloads=%s',
           p.prosecdef, coalesce(array_to_string(p.proconfig, ','), 'null'),
           has_function_privilege('anon', p.oid, 'execute'),
           has_function_privilege('authenticated', p.oid, 'execute'),
           exists (select 1 from aclexplode(coalesce(p.proacl, acldefault('f', p.proowner))) a
                    where a.grantee = 0 and a.privilege_type = 'EXECUTE'),
           (select count(*) from pg_proc q join pg_namespace m on m.oid = q.pronamespace
             where m.nspname = 'public' and q.proname = p.proname))
    into v_t
  from pg_proc p where p.oid = 'public.replace_request_file(uuid, text, text)'::regprocedure;
  select v_t || format(' | delete_my_file: definer=%s anon=%s authenticated=%s overloads=%s',
           p.prosecdef, has_function_privilege('anon', p.oid, 'execute'),
           has_function_privilege('authenticated', p.oid, 'execute'),
           (select count(*) from pg_proc q join pg_namespace m on m.oid = q.pronamespace
             where m.nspname = 'public' and q.proname = p.proname))
    into v_t
  from pg_proc p where p.oid = 'public.delete_my_file(uuid)'::regprocedure;
  v_ok := v_t = 'definer=t search_path=search_path="" anon=f authenticated=t public=f overloads=1 | delete_my_file: definer=t anon=f authenticated=t overloads=1';
  v_out := v_out || format('%s | E01 | servidor | replace_request_file: definer, search_path fixo, sem anon/public, sem overloads; delete_my_file igual | obtido: %s',
                           case when v_ok then 'PASS' else 'FAIL' end, v_t);

  -- ---------------------------------------------------------------------------
  -- 2. C1: substituir (etapa 1)
  -- ---------------------------------------------------------------------------
  perform set_config('request.jwt.claims', json_build_object('sub', v_c1, 'role', 'authenticated')::text, true);
  perform set_config('request.jwt.claim.sub', v_c1::text, true);
  set local role authenticated;

  -- R01 item cheio (5) e pedido cheio (50 MiB): 10 MiB por 10 MiB
  select format('slot=%s pedido_mib=%s apagado=%s caminho_antigo=%s', x.slot_file_count,
           x.request_bytes / c_mib, x.old_file_deleted, x.delete_object_path = p_cc1), x.link_id
    into v_t, l_new
  from public.replace_request_file(l_cc1, (select path from qa003c_obj where n = 10), 'CC novo.jpg') x;
  reset role;
  v_t := v_t || format(' cc=%s antigo_vivo=%s antigo_ligado=%s novo=%s',
           (select count(*) from public.request_files where request_item_id = i_auto_cc),
           (select deleted_at is null from public.client_files where id = f_cc1),
           (select count(*) from public.request_files where id = l_cc1),
           (select f.original_name from public.request_files l join public.client_files f on f.id = l.file_id
             where l.id = l_new));
  v_ok := v_t = 'slot=5 pedido_mib=50 apagado=t caminho_antigo=t cc=5 antigo_vivo=f antigo_ligado=0 novo=CC novo.jpg';
  v_out := v_out || format('%s | R01 | C1 | substituir num item com 5 ficheiros e o pedido a 50 MiB (bug 1) | esperado: continua 5, 50 MiB, antigo em lápide e desligado | obtido: %s',
                           case when v_ok then 'PASS' else 'FAIL' end, v_t);

  -- R01b retorno da RPC (nova chamada sobre o novo, com um objeto que é o mesmo ficheiro: nada muda)
  set local role authenticated;
  select format('mesmo=%s apagado=%s caminho=%s substituida=%s',
           x.link_id = l_new, x.old_file_deleted, coalesce(x.delete_object_path, 'null'), x.replaced_link_id = l_new)
    into v_t
  from public.replace_request_file(l_new, (select path from qa003c_obj where n = 10), 'ignorado') x;
  reset role;
  v_ok := v_t = 'mesmo=t apagado=f caminho=null substituida=t';
  v_out := v_out || format('%s | R01b | C1 | substituir pelo mesmo ficheiro | esperado: a mesma ligação, nada apagado | obtido: %s',
                           case when v_ok then 'PASS' else 'FAIL' end, v_t);

  -- Retorno completo: substituir a Carta 1 MiB por outra de 1 MiB (objeto 18)
  set local role authenticated;
  select format('slot=%s pedido_mib=%s apagado=%s caminho_certo=%s substituida=%s tipo=%s tamanho=%s arquivo=%s',
           x.slot_file_count, x.request_bytes / c_mib, x.old_file_deleted,
           x.delete_object_path = (select storage_path from public.client_files where id = f_carta),
           x.replaced_link_id = l_carta, x.mime_type, x.size_bytes, x.from_archive),
         x.link_id, x.file_id
    into v_t, l_carta, f_carta
  from public.replace_request_file(l_carta, (select path from qa003c_obj where n = 18), 'Carta nova.jpg') x;
  reset role;
  v_ok := v_t = 'slot=1 pedido_mib=49 apagado=t caminho_certo=t substituida=t tipo=image/jpeg tamanho=2000 arquivo=f';
  v_out := v_out || format('%s | R01c | C1 | retorno da RPC (colunas de attach_new_file + caminho do antigo) | obtido: %s',
                           case when v_ok then 'PASS' else 'FAIL' end, v_t);

  -- R02 quota do pedido: agora 49 MiB + 2000 B; trocar a Carta (2000 B) por 1 MiB + 1 B
  -- dá 50 MiB + 1 B > 50 MiB
  set local role authenticated;
  begin
    perform public.replace_request_file(l_carta, (select path from qa003c_obj where n = 11), 'Carta grande.jpg');
    v_t := 'executou';
  exception when others then v_t := sqlerrm || '/' || coalesce(nullif(sqlstate, ''), '');
  end;
  reset role;
  v_t := v_t || format(' carta_ligada=%s carta_viva=%s novo_registado=%s pedido_mib=%s',
           (select count(*) from public.request_files where id = l_carta),
           (select deleted_at is null from public.client_files where id = f_carta),
           (select count(*) from public.client_files where storage_path = (select path from qa003c_obj where n = 11)),
           round(private.request_live_bytes(r_auto)::numeric / c_mib, 3));
  v_ok := v_t like 'request_quota_exceeded/P0001 carta_ligada=1 carta_viva=t novo_registado=0 %';
  v_out := v_out || format('%s | R02 | C1 | substituir excede os 50 MiB do pedido | esperado: request_quota_exceeded, o antigo fica, nada registado | obtido: %s',
                           case when v_ok then 'PASS' else 'FAIL' end, v_t);

  -- R03 tipo: .jpg com metadados PDF; R04 > 10 MiB
  set local role authenticated;
  v_t := '';
  foreach v_k in array array[12, 13] loop
    begin
      perform public.replace_request_file(l_carta, (select path from qa003c_obj where n = v_k), 'x.jpg');
      v_t := v_t || 'executou ';
    exception when others then v_t := v_t || sqlerrm || ' ';
    end;
  end loop;
  reset role;
  v_t := v_t || format('carta_ligada=%s carta_viva=%s registados=%s',
           (select count(*) from public.request_files where id = l_carta),
           (select deleted_at is null from public.client_files where id = f_carta),
           (select count(*) from public.client_files where storage_path in
              (select path from qa003c_obj where n in (12, 13))));
  v_ok := v_t = 'invalid_file_type file_too_large carta_ligada=1 carta_viva=t registados=0';
  v_out := v_out || format('%s | R03 | C1 | tipo errado (.jpg com PDF) e 10 MiB + 1 | esperado: invalid_file_type, file_too_large; o antigo fica | obtido: %s',
                           case when v_ok then 'PASS' else 'FAIL' end, v_t);

  -- R05 o antigo também é usado noutro pedido (DUA nos Animais): não vai para lápide
  set local role authenticated;
  select format('apagado=%s caminho=%s', x.old_file_deleted, coalesce(x.delete_object_path, 'null'))
    into v_t
  from public.replace_request_file(l_dua, (select path from qa003c_obj where n = 14), 'DUA novo.jpg') x;
  reset role;
  v_t := v_t || format(' dua_vivo=%s nos_animais=%s no_auto=%s',
           (select deleted_at is null from public.client_files where id = f_dua),
           (select count(*) from public.request_files where request_item_id = i_pets_2 and file_id = f_dua),
           (select count(*) from public.request_files where request_item_id = i_auto_dua and file_id = f_dua));
  v_ok := v_t = 'apagado=f caminho=null dua_vivo=t nos_animais=1 no_auto=0';
  v_out := v_out || format('%s | R05 | C1 | o antigo está ligado noutro pedido | esperado: fica vivo e ligado lá, sem caminho a apagar | obtido: %s',
                           case when v_ok then 'PASS' else 'FAIL' end, v_t);

  -- R06 condições particulares (Animais)
  set local role authenticated;
  select format('slot=%s apagado=%s', x.slot_file_count, x.old_file_deleted), x.file_id, x.link_id
    into v_t, f_cond, l_cond
  from public.replace_request_file(l_cond, (select path from qa003c_obj where n = 15), 'Condições novas.pdf') x;
  reset role;
  -- (relido noutra instrução: a chamada não vê as suas próprias linhas no mesmo SELECT)
  v_t := format('alvo=%s ', (select target from public.request_files where id = l_cond)) || v_t;
  v_ok := v_t = 'alvo=condicoes slot=1 apagado=t';
  v_out := v_out || format('%s | R06 | C1 | substituir o ficheiro das condições particulares | obtido: %s',
                           case when v_ok then 'PASS' else 'FAIL' end, v_t);

  -- R07 repetir a chamada depois de um sucesso (resposta perdida)
  set local role authenticated;
  begin
    perform public.replace_request_file(l_cc1, (select path from qa003c_obj where n = 10), 'CC novo.jpg');
    v_t := 'executou';
  exception when others then v_t := sqlerrm;
  end;
  reset role;
  v_t := v_t || format(' cc=%s novo_ligado=%s', (select count(*) from public.request_files where request_item_id = i_auto_cc),
                       (select count(*) from public.request_files where id = l_new));
  v_ok := v_t = 'link_not_found cc=5 novo_ligado=1';
  v_out := v_out || format('%s | R07 | C1 | repetir com a ligação já substituída | esperado: link_not_found, nada muda | obtido: %s',
                           case when v_ok then 'PASS' else 'FAIL' end, v_t);

  -- R08 auditoria: substituir na etapa 1 não cria auditoria
  select format('auditoria_auto=%s', string_agg(action, ',' order by id)) into v_t
  from public.request_audit where request_id = r_auto;
  v_ok := v_t = 'auditoria_auto=created';
  v_out := v_out || format('%s | R08 | servidor | auditoria do pedido depois das substituições | esperado: só created | obtido: %s',
                           case when v_ok then 'PASS' else 'FAIL' end, v_t);

  -- ---------------------------------------------------------------------------
  -- 3. Quota do cliente (200 MiB) contando a troca
  -- ---------------------------------------------------------------------------
  select coalesce(sum(size_bytes), 0) into v_used from public.client_files where client_id = v_c1 and deleted_at is null;
  v_n := 0;
  while v_used < 209715200 loop
    declare v_id uuid := gen_random_uuid(); v_sz bigint := least(10 * c_mib, 209715200 - v_used); begin
      insert into public.client_files (id, client_id, storage_path, original_name, mime_type, size_bytes)
      values (v_id, v_c1, v_c1::text || '/' || v_id::text || '.pdf', 'enchimento.pdf', 'application/pdf', v_sz);
      v_fill := v_fill || v_id;
      v_used := v_used + v_sz;
    end;
  end loop;

  set local role authenticated;
  select format('cliente=%s apagado=%s', x.client_bytes = 209715200, x.old_file_deleted), x.link_id, x.file_id
    into v_t, l_vida, f_vida
  from public.replace_request_file(l_vida, (select path from qa003c_obj where n = 16), 'CC vida 2.jpg') x;
  begin
    perform public.replace_request_file(l_vida, (select path from qa003c_obj where n = 17), 'CC vida 3.jpg');
    v_t := v_t || ' executou';
  exception when others then v_t := v_t || ' ' || sqlerrm;
  end;
  reset role;
  v_t := v_t || format(' ligado=%s vivo=%s',
           (select count(*) from public.request_files where id = l_vida),
           (select deleted_at is null from public.client_files where id = f_vida));
  v_ok := v_t = 'cliente=t apagado=t client_quota_exceeded ligado=1 vivo=t';
  v_out := v_out || format('%s | Q01 | C1 | arquivo a 200 MiB: trocar 1000 B por 1000 B passa; por 1001 B não | esperado: passa, depois client_quota_exceeded e o antigo fica | obtido: %s',
                           case when v_ok then 'PASS' else 'FAIL' end, v_t);
  delete from public.client_files where id = any (v_fill);

  -- ---------------------------------------------------------------------------
  -- 4. Isolamento: outro cliente, mediadores, admin, anónimo, objeto de outro
  -- ---------------------------------------------------------------------------
  v_t := '';
  declare v_who uuid; v_lab text; begin
    foreach v_lab in array array['C2', 'MA', 'MB', 'ADM'] loop
      v_who := case v_lab when 'C2' then v_c2 when 'MA' then v_ma when 'MB' then v_mb else v_adm end;
      perform set_config('request.jwt.claims', json_build_object('sub', v_who, 'role', 'authenticated')::text, true);
      perform set_config('request.jwt.claim.sub', v_who::text, true);
      set local role authenticated;
      begin
        perform public.replace_request_file(l_carta,
          case when v_lab = 'C2' then p_c2 else (select path from qa003c_obj where n = 19) end, 'x.jpg');
        v_t := v_t || v_lab || '=executou ';
      exception when others then v_t := v_t || v_lab || '=' || sqlerrm || ' ';
      end;
      reset role;
    end loop;
  end;
  perform set_config('request.jwt.claims', json_build_object('role', 'anon')::text, true);
  perform set_config('request.jwt.claim.sub', '', true);
  set local role anon;
  begin
    perform public.replace_request_file(l_carta, (select path from qa003c_obj where n = 19), 'x.jpg');
    v_t := v_t || 'anon=executou ';
  exception when others then v_t := v_t || 'anon=' || sqlstate || ' ';
  end;
  reset role;
  -- C1 com o objeto de C2
  perform set_config('request.jwt.claims', json_build_object('sub', v_c1, 'role', 'authenticated')::text, true);
  perform set_config('request.jwt.claim.sub', v_c1::text, true);
  set local role authenticated;
  begin
    perform public.replace_request_file(l_carta, p_c2, 'x.jpg');
    v_t := v_t || 'C1_objeto_C2=executou';
  exception when others then v_t := v_t || 'C1_objeto_C2=' || sqlerrm;
  end;
  reset role;
  v_t := v_t || format(' carta_ligada=%s carta_viva=%s',
           (select count(*) from public.request_files where id = l_carta),
           (select deleted_at is null from public.client_files where id = f_carta));
  v_ok := v_t = 'C2=link_not_found MA=link_not_found MB=link_not_found ADM=link_not_found anon=42501 C1_objeto_C2=file_not_found carta_ligada=1 carta_viva=t';
  v_out := v_out || format('%s | I01 | C2, MA, MB, ADM, anónimo | substituir a Carta de C1; C1 com o objeto de C2 | esperado: link_not_found x4, 42501, file_not_found; nada muda | obtido: %s',
                           case when v_ok then 'PASS' else 'FAIL' end, v_t);

  -- ---------------------------------------------------------------------------
  -- 5. Envio (Vida e Animais) e pedido enviado bloqueado
  -- ---------------------------------------------------------------------------
  set local role authenticated;
  perform public.attach_archive_file(r_pets, i_pets_1, f_vida);   -- CC da Vida também nos Animais
  perform public.save_item_answer(i.id, 'Resposta ' || i.position) from public.request_items i
   where i.request_id in (r_vida, r_pets) and i.kind = 'I';
  perform public.submit_request(r_vida);
  perform public.submit_request(r_pets);
  begin
    perform public.replace_request_file(l_vida, (select path from qa003c_obj where n = 19), 'x.jpg');
    v_t := 'executou';
  exception when others then v_t := sqlerrm;
  end;
  reset role;
  v_t := v_t || format(' ligado=%s vivo=%s enviado=%s',
           (select count(*) from public.request_files where id = l_vida),
           (select deleted_at is null from public.client_files where id = f_vida),
           (select sent_at is not null from public.request_files where id = l_vida));
  v_ok := v_t = 'request_locked ligado=1 vivo=t enviado=t';
  v_out := v_out || format('%s | L01 | C1 | substituir num pedido enviado (etapa 2) | esperado: request_locked, nada muda | obtido: %s',
                           case when v_ok then 'PASS' else 'FAIL' end, v_t);

  select format('animais_itens_enviados=%s animais_condicoes_enviadas=%s',
           (select count(*) from public.request_files where request_id = r_pets and target = 'item' and sent_at is not null),
           (select count(*) from public.request_files where request_id = r_pets and target = 'condicoes' and sent_at is not null))
    into v_t;
  if v_t <> 'animais_itens_enviados=0 animais_condicoes_enviadas=1' then
    raise exception 'Preparação: os Animais não ficaram cobertos (%)', v_t;
  end if;

  -- ---------------------------------------------------------------------------
  -- 6. Bug 5: apagar do dossiê só audita onde o ficheiro seguiu
  -- ---------------------------------------------------------------------------
  set local role authenticated;
  -- CC da Vida: seguiu na Vida, coberto (não seguiu) nos Animais
  select format('vida_cc: enviados=%s', x.sent_request_count) into v_t from public.delete_my_file(f_vida) x;
  -- DUA antigo: só nos Animais, coberto (não seguiu)
  select v_t || format(' dua: enviados=%s', x.sent_request_count) from public.delete_my_file(f_dua) x into v_t;
  -- Condições dos Animais: seguiu
  select v_t || format(' condicoes: enviados=%s', x.sent_request_count) from public.delete_my_file(f_cond) x into v_t;
  reset role;
  v_t := v_t || format(' auditoria_vida=%s auditoria_animais=%s removidas_animais=%s',
           (select count(*) from public.request_audit where request_id = r_vida and action = 'file_removed'),
           (select count(*) from public.request_audit where request_id = r_pets and action = 'file_removed'),
           (select count(*) from public.request_files where request_id = r_pets and removed_at is not null));
  v_ok := v_t = 'vida_cc: enviados=1 dua: enviados=0 condicoes: enviados=1 auditoria_vida=1 auditoria_animais=1 removidas_animais=3';
  v_out := v_out || format('%s | A01 | C1 | bug 5: apagar ficheiros que seguiram e que estavam cobertos | esperado: Vida 1, Animais 1 (só as condições); os cobertos sem auditoria | obtido: %s',
                           case when v_ok then 'PASS' else 'FAIL' end, v_t);

  -- ---------------------------------------------------------------------------
  -- 7. Retirada: substituir no Automóvel depois de C1 retirar o acesso
  -- ---------------------------------------------------------------------------
  set local role authenticated;
  update public.consent_grants set status = 'retirada' where id = g_c1a;
  begin
    perform public.replace_request_file(l_carta, (select path from qa003c_obj where n = 20), 'x.jpg');
    v_t := 'executou';
  exception when others then v_t := sqlerrm;
  end;
  reset role;
  v_t := v_t || format(' carta_ligada=%s registado=%s',
           (select count(*) from public.request_files where id = l_carta),
           (select count(*) from public.client_files where storage_path = (select path from qa003c_obj where n = 20)));
  v_ok := v_t = 'access_withdrawn carta_ligada=1 registado=0';
  v_out := v_out || format('%s | W01 | C1 | substituir depois de retirar o acesso | esperado: access_withdrawn, nada muda | obtido: %s',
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
    message = format(E'QA 003c: %s PASS, %s FAIL (de %s linhas). Erro propositado: ROLLBACK feito, nada ficou gravado.\n%s',
                     v_pass, v_fail, cardinality(v_out), array_to_string(v_out, E'\n'));
end
$qa$;
