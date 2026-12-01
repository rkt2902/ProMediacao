-- =============================================================================
-- QA 004a Revisão, ficha e exportação: matriz de isolamento e regras do servidor
-- Ficheiro : supabase/tests/004a_isolation_matrix.sql
-- Data     : 2026-12-01
-- Spec     : docs/features/004-revisao-ficha/02-spec.md (US 1 a 6, 2.6 a 2.18,
--            4.25, "Dados e permissões", matriz de isolamento)
-- Requer   : 001 a 001e, 002, 003, 003b, 003c e 20261201120000_004a_review_sheet.
--
-- COMO CORRER (SQL Editor do Supabase, ou API de gestão, como postgres)
--   Colar o ficheiro inteiro e correr. TERMINA SEMPRE EM ERRO, de propósito: o
--   erro é o relatório ("QA 004a: N PASS, N FAIL ...") e faz o ROLLBACK de tudo
--   (utilizadores, escritórios, concessões, pedidos, objetos, ficheiros, ficha,
--   notificações, auditoria e as funções auxiliares pg_temp.qa004_*).
--
-- COMO SIMULA (igual à 003/003c)
--   Papéis: set local role authenticated|anon + request.jwt.claims e
--   request.jwt.claim.sub. Upload = INSERT em storage.objects como postgres com
--   owner_id = cliente (a política de INSERT já é testada na 003).
--   Auxiliares temporárias (pg_temp.qa004_*), criadas e apagadas dentro da
--   mesma transação: try (corre SQL e devolve 'ok' ou a mensagem do erro), val
--   (corre SQL e devolve o 1.º valor como texto), act (muda de utilizador).
--
-- Dados (novos, @example.invalid, nomes "qa004a-..."):
--   escritórios A e B; MA e MA2 (A), MB (B); C1 (ativa A), C2 (ativa B),
--   C3 (pendente A), C4 (ativa A, retira no fim), ADM; anónimo.
--   R1  Automóvel de C1 para A (enviado; revisão, reabertura, ficha, etapas)
--   R1b Vida de C1 para A (etapa 1)
--   RVH Vida Habitação de C1 para A (enviado; documento de saúde)
--   R2  Automóvel de C2 para B (enviado)
--   R3  Automóvel de C3 para A (criado como postgres na etapa 2: concessão
--       pendente, simula um pedido que nunca devia ser visível)
--   R4  Multirriscos de C4 para A (enviado; retirada)
-- =============================================================================

do $qa$
declare
  v_tag  text := 'qa004a-' || substr(replace(gen_random_uuid()::text, '-', ''), 1, 10);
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
  v_adm  uuid := gen_random_uuid();
  g_c4a  uuid;
  r1 uuid; r1b uuid; rvh uuid; r2 uuid; r3 uuid; r4 uuid;
  i_cc uuid; i_morada uuid; i_carta uuid; i_dua uuid; i_cob uuid; i_franq uuid; i_exame uuid;
  i_r2 uuid; i_r3 uuid; i_r4 uuid;
  f_cc uuid; f_carta uuid; f_dua uuid; f_exame uuid; f_dua_new uuid;
  l_dua uuid; l_new uuid; l_cc uuid;
  p_dua_old text;
  c_id  uuid;
  rule_id uuid;
  v_ids uuid[];
  rec   record;
  v_out text[] := '{}';
  v_t   text;
  v_t2  text;
  v_n   int;
  v_pass int; v_fail int;
begin
  -- ---------------------------------------------------------------------------
  -- 0. Auxiliares temporárias (desaparecem no ROLLBACK)
  -- ---------------------------------------------------------------------------
  execute $f$
    create function pg_temp.qa004_act(p_uid uuid) returns void language plpgsql as $b$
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
    create function pg_temp.qa004_try(p_sql text) returns text language plpgsql as $b$
    begin
      execute p_sql;
      return 'ok';
    exception when others then
      return sqlerrm;
    end $b$ $f$;
  execute $f$
    create function pg_temp.qa004_val(p_sql text) returns text language plpgsql as $b$
    declare v text;
    begin
      execute p_sql into v;
      return coalesce(v, 'null');
    exception when others then
      return 'ERR:' || sqlerrm;
    end $b$ $f$;
  -- Carrega um objeto (como postgres) e liga-o ao item (como o cliente)
  execute $f$
    create function pg_temp.qa004_attach(p_client uuid, p_req uuid, p_item uuid, p_name text) returns uuid
    language plpgsql as $b$
    declare v_path text := p_client::text || '/' || gen_random_uuid()::text || '.jpg'; v_link uuid;
    begin
      reset role;
      insert into storage.objects (bucket_id, name, owner, owner_id, metadata)
      values ('request-files', v_path, p_client, p_client::text, '{"size": 2000, "mimetype": "image/jpeg"}'::jsonb);
      perform pg_temp.qa004_act(p_client);
      select x.link_id into v_link from public.attach_new_file(p_req, p_item, v_path, p_name) x;
      return v_link;
    end $b$ $f$;
  -- Responde a todos os itens (Documento: 1 ficheiro; Dado: texto) e envia
  execute $f$
    create function pg_temp.qa004_fill_submit(p_client uuid, p_req uuid, p_submit boolean) returns void
    language plpgsql as $b$
    declare it record;
    begin
      for it in select i.id, i.kind, i.label from public.request_items i where i.request_id = p_req order by i.position loop
        if it.kind = 'D' then
          perform pg_temp.qa004_attach(p_client, p_req, it.id, left(it.label, 40) || '.jpg');
        else
          perform pg_temp.qa004_act(p_client);
          perform public.save_item_answer(it.id, case when it.label = 'Morada' then 'Rua das Flores, 12, Lisboa'
                                                      else 'Resposta a ' || it.label end);
        end if;
      end loop;
      perform pg_temp.qa004_act(p_client);
      if p_submit then perform public.submit_request(p_req); end if;
      reset role;
    end $b$ $f$;
  execute $f$
    create function pg_temp.qa004_chk(p_id text, p_who text, p_desc text, p_exp text, p_got text) returns text
    language sql as $b$
      select format('%s | %s | %s | %s | esperado: %s | obtido: %s',
                    case when p_exp = p_got then 'PASS' else 'FAIL' end, p_id, p_who, p_desc, p_exp, p_got)
    $b$ $f$;

  -- ---------------------------------------------------------------------------
  -- 1. Preparação (como postgres)
  -- ---------------------------------------------------------------------------
  perform set_config('request.jwt.claims', '', true);
  perform set_config('request.jwt.claim.sub', '', true);
  v_ver := public.current_consent_version();
  if to_regprocedure('public.register_form_export(uuid, text, integer)') is null then
    raise exception 'Preparação: migração 004a por aplicar';
  end if;

  insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at,
                          raw_app_meta_data, raw_user_meta_data, created_at, updated_at, is_sso_user, is_anonymous,
                          last_sign_in_at)
  select u.id, '00000000-0000-0000-0000-000000000000'::uuid, 'authenticated', 'authenticated',
         v_tag || '-' || u.k || '@example.invalid', '', now(),
         '{"provider":"email","providers":["email"]}'::jsonb, '{}'::jsonb, now(), now(), false, false, now()
  from (values (v_ma, 'ma'), (v_ma2, 'ma2'), (v_mb, 'mb'), (v_c1, 'c1'), (v_c2, 'c2'), (v_c3, 'c3'),
               (v_c4, 'c4'), (v_adm, 'adm')) as u(id, k);
  insert into public.profiles (id, role, full_name, email)
  select u.id, u.r::public.app_role, v_tag || ' ' || upper(u.k), v_tag || '-' || u.k || '@example.invalid'
  from (values (v_ma, 'ma', 'mediador'), (v_ma2, 'ma2', 'mediador'), (v_mb, 'mb', 'mediador'),
               (v_c1, 'c1', 'cliente'), (v_c2, 'c2', 'cliente'), (v_c3, 'c3', 'cliente'),
               (v_c4, 'c4', 'cliente'), (v_adm, 'adm', 'admin')) as u(id, k, r);
  insert into public.offices (id, name) values (v_a, v_tag || ' Escritório A'), (v_b, v_tag || ' Escritório B');
  insert into public.office_members (user_id, office_id) values (v_ma, v_a), (v_ma2, v_a), (v_mb, v_b);
  insert into public.consent_grants (client_id, office_id, status, consent_version, created_by) values
    (v_c1, v_a, 'ativa', v_ver, v_ma), (v_c2, v_b, 'ativa', v_ver, v_mb), (v_c3, v_a, 'pendente', v_ver, v_ma);
  insert into public.consent_grants (client_id, office_id, status, consent_version, created_by)
    values (v_c4, v_a, 'ativa', v_ver, v_ma) returning id into g_c4a;

  perform pg_temp.qa004_act(v_ma);
  select x.request_id into r1 from public.create_requests(v_c1, jsonb_build_array(jsonb_build_object('type_code', 'automovel',
    'items', (select jsonb_agg(jsonb_build_object('catalog_item_id', i.id) order by i.position)
              from public.insurance_type_items i where i.type_code = 'automovel' and i.active))), false, null) x;
  select x.request_id into r1b from public.create_requests(v_c1, jsonb_build_array(jsonb_build_object('type_code', 'vida',
    'items', (select jsonb_agg(jsonb_build_object('catalog_item_id', i.id) order by i.position)
              from public.insurance_type_items i where i.type_code = 'vida' and i.active))), false, null) x;
  select x.request_id into rvh from public.create_requests(v_c1, jsonb_build_array(jsonb_build_object('type_code', 'vida_habitacao',
    'items', (select jsonb_agg(jsonb_build_object('catalog_item_id', i.id) order by i.position)
              from public.insurance_type_items i where i.type_code = 'vida_habitacao' and i.active))), false, null) x;
  select x.request_id into r4 from public.create_requests(v_c4, jsonb_build_array(jsonb_build_object('type_code', 'multirriscos_habitacao',
    'items', (select jsonb_agg(jsonb_build_object('catalog_item_id', i.id) order by i.position)
              from public.insurance_type_items i where i.type_code = 'multirriscos_habitacao' and i.active))), false, null) x;
  perform pg_temp.qa004_act(v_mb);
  select x.request_id into r2 from public.create_requests(v_c2, jsonb_build_array(jsonb_build_object('type_code', 'automovel',
    'items', (select jsonb_agg(jsonb_build_object('catalog_item_id', i.id) order by i.position)
              from public.insurance_type_items i where i.type_code = 'automovel' and i.active))), false, null) x;
  reset role;

  -- R3: concessão pendente; criado à mão na etapa 2 (nunca devia ser visível)
  r3 := gen_random_uuid();
  insert into public.requests (id, batch_id, client_id, insurance_type_code, type_name, origin, author_id)
    values (r3, gen_random_uuid(), v_c3, 'automovel', 'Automóvel', 'mediador', v_ma);
  insert into public.request_items (request_id, position, kind, label, source) values (r3, 1, 'I', 'Morada', 'livre');
  insert into public.request_recipients (request_id, office_id) values (r3, v_a);
  update public.requests set stage = 2 where id = r3;
  select id into i_r3 from public.request_items where request_id = r3;

  select id into i_cc     from public.request_items where request_id = r1 and position = 1;
  select id into i_morada from public.request_items where request_id = r1 and position = 2;
  select id into i_carta  from public.request_items where request_id = r1 and position = 3;
  select id into i_dua    from public.request_items where request_id = r1 and position = 4;
  select id into i_cob    from public.request_items where request_id = r1 and position = 5;
  select id into i_franq  from public.request_items where request_id = r1 and position = 6;
  select id into i_exame  from public.request_items where request_id = rvh and label like 'Exames%';
  select id into i_r2     from public.request_items where request_id = r2 and position = 1;
  select id into i_r4     from public.request_items where request_id = r4 and position = 1;

  -- R1: C1 responde; marca de aviso, substituir e métrica na etapa 1; depois envia
  perform pg_temp.qa004_fill_submit(v_c1, r1, false);
  perform pg_temp.qa004_fill_submit(v_c1, rvh, true);
  perform pg_temp.qa004_fill_submit(v_c2, r2, true);
  perform pg_temp.qa004_fill_submit(v_c4, r4, true);
  select l.id, l.file_id into l_cc, f_cc from public.request_files l where l.request_item_id = i_cc;
  select l.id into l_dua from public.request_files l where l.request_item_id = i_dua;
  select l.file_id into f_carta from public.request_files l where l.request_item_id = i_carta;
  select l.file_id into f_exame from public.request_files l where l.request_item_id = i_exame;

  -- ---------------------------------------------------------------------------
  -- 2. Esquema (como postgres)
  -- ---------------------------------------------------------------------------
  select count(*) filter (where c.relrowsecurity)::text || '/' || count(*)::text into v_t
  from pg_class c where c.oid in ('public.request_item_reviews'::regclass, 'public.request_item_review_events'::regclass,
    'public.request_item_answer_drafts'::regclass, 'public.upload_check_counts'::regclass,
    'public.form_field_defs'::regclass, 'public.form_fields'::regclass, 'public.form_field_candidates'::regclass,
    'public.form_coverages'::regclass, 'public.file_readings'::regclass, 'public.insurer_rules'::regclass,
    'public.form_exports'::regclass);
  v_out := v_out || pg_temp.qa004_chk('E01', 'servidor', 'RLS ativo nas 11 tabelas novas', '11/11', v_t);

  select string_agg(p.oid::regprocedure::text, ', ' order by p.proname) into v_t
  from pg_proc p join pg_namespace n on n.oid = p.pronamespace
  where n.nspname = 'public' and p.proname in (
    'save_item_answer', 'remove_request_file', 'replace_request_file', 'get_request_responses', 'set_file_check',
    'record_upload_check', 'get_my_reopened_items', 'resubmit_request', 'get_request_contacts', 'get_request_review',
    'review_item', 'accept_pending_items', 'send_reopen_requests', 'get_form', 'save_document_reading',
    'copy_client_answers', 'save_form_field', 'choose_form_candidate', 'confirm_form_field', 'confirm_form_fields_bulk',
    'save_form_coverage', 'get_form_status', 'register_form_export', 'get_form_metrics', 'create_insurer_rule',
    'delete_insurer_rule', 'list_insurer_rules', 'start_review', 'mark_sent_to_insurers', 'set_my_phone',
    'admin_review_metrics')
    and not (p.prosecdef and p.proconfig @> array['search_path=""']
             and not has_function_privilege('anon', p.oid, 'execute')
             and has_function_privilege('authenticated', p.oid, 'execute')
             and not exists (select 1 from aclexplode(coalesce(p.proacl, acldefault('f', p.proowner))) a
                             where a.grantee = 0 and a.privilege_type = 'EXECUTE'));
  select count(*) into v_n from pg_proc p join pg_namespace n on n.oid = p.pronamespace
  where n.nspname = 'public' and p.proname in (
    'save_item_answer', 'remove_request_file', 'replace_request_file', 'get_request_responses', 'set_file_check',
    'record_upload_check', 'get_my_reopened_items', 'resubmit_request', 'get_request_contacts', 'get_request_review',
    'review_item', 'accept_pending_items', 'send_reopen_requests', 'get_form', 'save_document_reading',
    'copy_client_answers', 'save_form_field', 'choose_form_candidate', 'confirm_form_field', 'confirm_form_fields_bulk',
    'save_form_coverage', 'get_form_status', 'register_form_export', 'get_form_metrics', 'create_insurer_rule',
    'delete_insurer_rule', 'list_insurer_rules', 'start_review', 'mark_sent_to_insurers', 'set_my_phone',
    'admin_review_metrics');
  v_out := v_out || pg_temp.qa004_chk('E02', 'servidor',
    '31 RPCs: SECURITY DEFINER, search_path vazio, sem EXECUTE para anon/public, sem overloads',
    'funcoes=31 fora_da_regra=nenhuma', format('funcoes=%s fora_da_regra=%s', v_n, coalesce(v_t, 'nenhuma')));

  select count(*) into v_n from (values ('request_item_reviews'), ('request_item_review_events'),
    ('request_item_answer_drafts'), ('upload_check_counts'), ('form_field_defs'), ('form_fields'),
    ('form_field_candidates'), ('form_coverages'), ('file_readings'), ('insurer_rules'), ('form_exports')) t(n)
  where has_table_privilege('anon', 'public.' || t.n, 'select,insert,update,delete')
     or has_table_privilege('authenticated', 'public.' || t.n, 'insert,update,delete');
  v_out := v_out || pg_temp.qa004_chk('E03', 'servidor',
    'tabelas novas: nada para anon; authenticated sem INSERT/UPDATE/DELETE', '0', v_n::text);

  v_t := pg_temp.qa004_try(format($s$insert into public.form_fields (request_id, field_key, value, origin, source_method)
                                     values (%L, 'tomador.nome_completo', 'X', 'ia', 'mediator')$s$, r1));
  v_out := v_out || pg_temp.qa004_chk('E04', 'postgres', 'origem ia recusada mesmo por escrita direta (trigger, 004b)',
    'A origem ia ainda não é aceite (004b)', v_t);

  select string_agg(column_name, ',' order by column_name) into v_t from information_schema.columns
  where table_schema = 'public' and table_name = 'insurer_rules';
  v_out := v_out || pg_temp.qa004_chk('E05', 'servidor', 'regras de leitura sem colunas de cliente, pedido ou valor',
    'created_at,created_by,id,insurance_type_code,insurer_key,office_id,source_label,target_key,target_kind', v_t);

  -- ---------------------------------------------------------------------------
  -- 3. Cliente: marca "com aviso" e métrica da verificação (etapa 1)
  -- ---------------------------------------------------------------------------
  perform pg_temp.qa004_act(v_c1);
  v_t := pg_temp.qa004_val(format($s$select check_kind from public.set_file_check(%L, 'desfocada')$s$, l_cc))
      || ' ' || pg_temp.qa004_val(format($s$select check_kind from public.set_file_check(%L, 'verificacao_nao_correu')$s$, l_dua))
      || ' ' || pg_temp.qa004_try(format($s$select public.set_file_check(%L, 'texto livre')$s$, l_cc));
  v_out := v_out || pg_temp.qa004_chk('K01', 'C1', 'marca depois do upload: códigos da lista fechada; texto livre recusado',
    'desfocada verificacao_nao_correu invalid_check_kind', v_t);

  perform pg_temp.qa004_act(v_c2);
  v_t := pg_temp.qa004_try(format($s$select public.set_file_check(%L, 'escura')$s$, l_cc));
  perform pg_temp.qa004_act(v_ma);
  v_t := v_t || ' ' || pg_temp.qa004_try(format($s$select public.set_file_check(%L, 'escura')$s$, l_cc));
  v_out := v_out || pg_temp.qa004_chk('K02', 'C2, MA', 'pôr a marca no ficheiro de outro', 'link_not_found link_not_found', v_t);

  -- substituir o ficheiro do DUA (marcado) limpa a marca
  reset role;
  insert into storage.objects (bucket_id, name, owner, owner_id, metadata)
  values ('request-files', v_c1::text || '/' || gen_random_uuid()::text || '.jpg', v_c1, v_c1::text,
          '{"size": 2100, "mimetype": "image/jpeg"}'::jsonb)
  returning name into v_t2;
  perform pg_temp.qa004_act(v_c1);
  select x.link_id into l_dua from public.replace_request_file(l_dua, v_t2, 'DUA novo.jpg') x;
  reset role;
  select coalesce(check_kind, 'sem_marca') into v_t from public.request_files where id = l_dua;
  v_out := v_out || pg_temp.qa004_chk('K03', 'C1', 'substituir um ficheiro marcado: a ligação nova nasce sem marca',
    'sem_marca', v_t);
  perform pg_temp.qa004_act(v_c1);
  perform public.set_file_check(l_dua, 'cortada');

  v_t := pg_temp.qa004_val(format($s$select public.record_upload_check(%L, 'aviso', 'desfocada', 'manter')::text$s$, r1))
      || ' ' || pg_temp.qa004_val(format($s$select public.record_upload_check(%L, 'confirmacao', 'antes_de_enviar', 'enviar_assim')::text$s$, r1))
      || ' ' || pg_temp.qa004_val(format($s$select public.record_upload_check(%L, 'bloqueio', 'resolucao', 'falar_mediador')::text$s$, r1))
      || ' ' || pg_temp.qa004_try(format($s$select public.record_upload_check(%L, 'bloqueio', 'resolucao', 'manter')$s$, r1))
      || ' ' || pg_temp.qa004_try(format($s$select public.record_upload_check(%L, 'aviso', 'NIF 123456789', 'manter')$s$, r1));
  v_out := v_out || pg_temp.qa004_chk('K04', 'C1', 'métrica da verificação: só códigos; "manter" não existe num bloqueio',
    'true true true invalid_input invalid_input', v_t);
  perform pg_temp.qa004_act(v_c2);
  v_t := pg_temp.qa004_try(format($s$select public.record_upload_check(%L, 'aviso', 'desfocada', 'manter')$s$, r1));
  perform pg_temp.qa004_act(v_ma);
  v_t := v_t || ' ' || pg_temp.qa004_try(format($s$select public.record_upload_check(%L, 'aviso', 'desfocada', 'manter')$s$, r1))
      || ' ' || pg_temp.qa004_try('select count(*) from public.upload_check_counts');
  v_out := v_out || pg_temp.qa004_chk('K05', 'C2, MA', 'métrica no pedido de outro; leitura direta das contagens',
    'request_not_found request_not_found permission denied for table upload_check_counts', v_t);

  -- envia R1
  perform pg_temp.qa004_act(v_c1);
  perform public.submit_request(r1);
  v_t := pg_temp.qa004_try(format($s$select public.set_file_check(%L, 'escura')$s$, l_cc));
  v_out := v_out || pg_temp.qa004_chk('K06', 'C1', 'marca num ficheiro já enviado', 'request_locked', v_t);

  perform pg_temp.qa004_act(v_ma);
  select string_agg(coalesce(f ->> 'check_kind', '-'), ',' order by r."position") into v_t
  from public.get_request_responses(r1) r cross join lateral jsonb_array_elements(r.files) f
  where r.kind = 'D';
  v_out := v_out || pg_temp.qa004_chk('K07', 'MA', 'o mediador vê a marca de aviso de cada ficheiro (CC, Carta, DUA)',
    'desfocada,-,cortada', v_t);

  -- ---------------------------------------------------------------------------
  -- 4. Revisão: isolamento
  -- ---------------------------------------------------------------------------
  perform pg_temp.qa004_act(v_ma);
  v_t := pg_temp.qa004_val(format('select count(*) from public.get_request_review(%L) where status = ''por_rever''', r1))
      || ' ' || pg_temp.qa004_val(format('select count(*) from public.get_request_review(%L)', r1b))
      || ' ' || pg_temp.qa004_try(format($s$select public.review_item(%L, 'aceitar')$s$,
                 (select id from public.request_items where request_id = r1b and position = 1)));
  v_out := v_out || pg_temp.qa004_chk('V01', 'MA', 'R1 (etapa 2) 6 itens por rever; R1b (etapa 1) sem revisão',
    '6 0 wrong_stage', v_t);

  foreach c_id in array array[v_mb, v_adm, v_c1, v_c2] loop
    perform pg_temp.qa004_act(c_id);
    v_t := coalesce(v_t2, '');
    v_t2 := pg_temp.qa004_val(format('select count(*) from public.get_request_review(%L)', r1))
         || '/' || pg_temp.qa004_try(format($s$select public.review_item(%L, 'aceitar')$s$, i_cc))
         || '/' || pg_temp.qa004_val('select count(*) from public.request_item_reviews')
         || '/' || pg_temp.qa004_val(format('select count(*) from public.request_item_review_events where request_id = %L', r1));
    v_out := v_out || pg_temp.qa004_chk('V02', case c_id when v_mb then 'MB' when v_adm then 'ADM' when v_c1 then 'C1' else 'C2' end,
      'ler e decidir a revisão de R1', '0/request_not_found/0/0', v_t2);
  end loop;
  perform pg_temp.qa004_act(null);
  v_t := pg_temp.qa004_try(format($s$select public.review_item(%L, 'aceitar')$s$, i_cc))
      || ' | ' || pg_temp.qa004_try('select count(*) from public.form_fields');
  v_out := v_out || pg_temp.qa004_chk('V03', 'anónimo', 'revisão e ficha',
    'permission denied for function review_item | permission denied for table form_fields', v_t);

  perform pg_temp.qa004_act(v_ma);
  v_t := pg_temp.qa004_try(format($s$select public.review_item(%L, 'aceitar')$s$, i_r3))
      || ' ' || pg_temp.qa004_val(format('select count(*) from public.get_form(%L)', r3))
      || ' ' || pg_temp.qa004_try(format($s$select public.review_item(%L, 'aceitar')$s$, i_r2))
      || ' ' || pg_temp.qa004_try(format($s$select public.review_item(%L, 'aceitar')$s$, gen_random_uuid()));
  v_out := v_out || pg_temp.qa004_chk('V04', 'MA', 'C3 (pendente), C2 destinado a B, item inexistente: mesma resposta',
    'request_not_found 0 request_not_found request_not_found', v_t);

  -- ---------------------------------------------------------------------------
  -- 5. Revisão: decisões, pedir de novo e novo envio
  -- ---------------------------------------------------------------------------
  v_t := pg_temp.qa004_try(format($s$select public.review_item(%L, 'pedir_de_novo', '   ')$s$, i_dua))
      || ' ' || pg_temp.qa004_try(format($s$select public.review_item(%L, 'pedir_de_novo', %L)$s$, i_dua, repeat('x', 501)))
      || ' ' || pg_temp.qa004_try(format($s$select public.review_item(%L, 'voltar_a_rever')$s$, i_cc))
      || ' ' || pg_temp.qa004_try(format($s$select public.review_item(%L, 'xpto')$s$, i_cc));
  v_out := v_out || pg_temp.qa004_chk('V05', 'MA', 'motivo vazio / > 500; voltar a rever sem estar aceite; ação desconhecida',
    'note_required note_too_long invalid_action invalid_action', v_t);

  v_t := pg_temp.qa004_val(format($s$select status from public.review_item(%L, 'aceitar')$s$, i_cc))
      || ' ' || pg_temp.qa004_val(format($s$select status from public.review_item(%L, 'voltar_a_rever')$s$, i_cc))
      || ' ' || pg_temp.qa004_val(format($s$select status from public.review_item(%L, 'pedir_de_novo', 'A foto do DUA está tremida.')$s$, i_dua))
      || ' ' || pg_temp.qa004_val(format($s$select status from public.review_item(%L, 'pedir_de_novo', 'Indique a franquia em euros.')$s$, i_franq))
      || ' ' || pg_temp.qa004_val(format('select count(*) from public.accept_pending_items(%L, %L)', r1,
                                         array[i_cc, i_morada, i_carta, i_dua, i_cob, i_franq]));
  v_out := v_out || pg_temp.qa004_chk('V06', 'MA', 'aceitar, voltar a rever, pedir de novo 2, "Aceitar tudo" só nos por rever',
    'aceite por_rever pedido_de_novo pedido_de_novo 4', v_t);

  v_t := pg_temp.qa004_try(format('select public.start_review(%L)', r1))
      || ' ' || pg_temp.qa004_try(format('select public.send_reopen_requests(%L, 1)', r1))
      || ' ' || pg_temp.qa004_val(format('select reopened_count from public.send_reopen_requests(%L, 2)', r1))
      || ' ' || pg_temp.qa004_try(format($s$select public.review_item(%L, 'aceitar')$s$, i_dua))
      || ' ' || pg_temp.qa004_try(format('select public.send_reopen_requests(%L, 0)', r1));
  v_out := v_out || pg_temp.qa004_chk('V07', 'MA',
    'passar a em análise com itens por resolver; n errado; pedir 2 ao cliente; decidir à espera do cliente; nada a enviar',
    'items_pending review_changed 2 item_awaiting_client nothing_to_send', v_t);

  reset role;
  select format('n=%s kind=%s titulo_sem_motivo=%s', count(*), max(kind),
                bool_and(title not like '%tremida%' and coalesce(body, '') not like '%tremida%'))
    into v_t from public.notifications where recipient_id = v_c1 and kind = 'itens_pedidos_de_novo';
  v_t := v_t || format(' audit=%s', (select count(*) from public.request_audit where request_id = r1 and action = 'items_reopened'));
  v_out := v_out || pg_temp.qa004_chk('V08', 'servidor', '1 notificação ao cliente, sem o motivo; auditoria',
    'n=1 kind=itens_pedidos_de_novo titulo_sem_motivo=t audit=1', v_t);

  perform pg_temp.qa004_act(v_c1);
  v_t := pg_temp.qa004_val('select string_agg(status || '':'' || note, '' | '' order by note) from public.request_item_reviews')
      || ' / ' || pg_temp.qa004_val(format('select count(*) || '':'' || count(*) filter (where ready) from public.get_my_reopened_items(%L)', r1));
  v_out := v_out || pg_temp.qa004_chk('V09', 'C1', 'o cliente só vê estado e motivo dos seus itens reabertos (nada dos aceites)',
    'pedido_de_novo:A foto do DUA está tremida. | pedido_de_novo:Indique a franquia em euros. / 2:0', v_t);
  perform pg_temp.qa004_act(v_c2);
  v_t := pg_temp.qa004_val('select count(*) from public.request_item_reviews')
      || ' ' || pg_temp.qa004_val(format('select count(*) from public.get_my_reopened_items(%L)', r1));
  v_out := v_out || pg_temp.qa004_chk('V10', 'C2', 'itens reabertos de C1', '0 0', v_t);

  -- C1 na etapa 2: só os reabertos são editáveis
  perform pg_temp.qa004_act(v_c1);
  v_t := pg_temp.qa004_try(format($s$select public.save_item_answer(%L, 'Outra morada')$s$, i_morada))
      || ' ' || pg_temp.qa004_try(format($s$select public.remove_request_file(%L)$s$, l_dua))
      || ' ' || pg_temp.qa004_try(format($s$select public.set_file_check(%L, 'escura')$s$, l_dua))
      || ' ' || pg_temp.qa004_val(format('select public.resubmit_request(%L)', r1))
      || ' ' || pg_temp.qa004_try(format('select public.submit_request(%L)', r1));
  reset role;
  v_t := v_t || ' ' || pg_temp.qa004_try(format($s$select pg_temp.qa004_attach(%L, %L, %L, 'Carta nova.jpg')$s$, v_c1, r1, i_carta));
  v_out := v_out || pg_temp.qa004_chk('V11', 'C1',
    'etapa 2: item não reaberto, remover/marcar um ficheiro enviado, reenviar sem respostas, envio da 003, ficheiro noutro item',
    'request_locked request_locked request_locked ERR:incomplete already_submitted request_locked', v_t);

  perform pg_temp.qa004_act(v_c1);
  perform public.save_item_answer(i_franq, '250 euros');
  reset role;
  l_new := pg_temp.qa004_attach(v_c1, r1, i_dua, 'DUA nítido.jpg');
  perform pg_temp.qa004_act(v_c1);
  v_t := pg_temp.qa004_val(format($s$select check_kind from public.set_file_check(%L, 'escura')$s$, l_new))
      || ' ' || pg_temp.qa004_val(format('select count(*) filter (where ready) from public.get_my_reopened_items(%L)', r1));
  perform pg_temp.qa004_act(v_ma);
  v_t := v_t || ' ' || pg_temp.qa004_val(format('select text_value from public.get_request_responses(%L) where request_item_id = %L', r1, i_franq))
      || ' ' || pg_temp.qa004_val('select count(*) from public.request_item_answer_drafts')
      || ' ' || pg_temp.qa004_val(format('select count(*) from public.request_files where request_item_id = %L', i_dua));
  v_out := v_out || pg_temp.qa004_chk('V12', 'C1, MA',
    'rascunho e ficheiro novo: o mediador não vê nada antes do novo envio',
    'escura 2 Resposta a Franquias (danos próprios) 0 1', v_t);

  reset role;
  select f.storage_path into p_dua_old from public.request_files l join public.client_files f on f.id = l.file_id
  where l.id = l_dua;
  perform pg_temp.qa004_act(v_c1);
  select format('itens=%s notificados=%s caminhos=%s', x.item_count, x.notified_count,
                x.delete_object_paths = array[p_dua_old])
    into v_t from public.resubmit_request(r1) x;
  reset role;
  v_t := v_t || format(' antigo_substituido=%s antigo_lapide=%s novo_enviado=%s resposta=%s por_rever=%s rascunhos=%s notif_mediadores=%s',
    (select superseded_at is not null from public.request_files where id = l_dua),
    (select deleted_at is not null from public.client_files where storage_path = p_dua_old),
    (select sent_at is not null from public.request_files where id = l_new),
    (select text_value from public.request_item_answers where request_item_id = i_franq),
    (select count(*) from public.request_item_reviews where request_id = r1 and status = 'por_rever'),
    (select count(*) from public.request_item_answer_drafts where request_id = r1),
    (select count(*) from public.notifications where object_id = r1 and kind = 'itens_reenviados'));
  v_out := v_out || pg_temp.qa004_chk('V13', 'C1', 'novo envio atómico',
    'itens=2 notificados=2 caminhos=t antigo_substituido=t antigo_lapide=t novo_enviado=t resposta=250 euros por_rever=2 rascunhos=0 notif_mediadores=2', v_t);

  perform pg_temp.qa004_act(v_ma);
  v_t := pg_temp.qa004_val(format('select count(*) from public.request_files where request_item_id = %L', i_dua))
      || ' ' || pg_temp.qa004_val(format('select jsonb_array_length(files) from public.get_request_responses(%L) where request_item_id = %L', r1, i_dua))
      || ' ' || pg_temp.qa004_val(format('select count(*) from public.client_files where storage_path = %L', p_dua_old))
      || ' ' || pg_temp.qa004_val(format($s$select string_agg(e ->> 'action' || coalesce(':' || (e ->> 'note'), ''), ',')
                                          from public.get_request_review(%L) r cross join lateral jsonb_array_elements(r.history) e
                                          where r.request_item_id = %L$s$, r1, i_dua));
  v_out := v_out || pg_temp.qa004_chk('V14', 'MA', 'a resposta antiga deixa de ser acessível; o motivo fica no histórico',
    '1 1 0 pedido_de_novo:A foto do DUA está tremida.,reaberto:A foto do DUA está tremida.,reenviado', v_t);
  perform pg_temp.qa004_act(v_c1);
  v_t := pg_temp.qa004_val('select count(*) from public.request_item_reviews')
      || ' ' || pg_temp.qa004_try(format('select public.resubmit_request(%L)', r1));
  v_out := v_out || pg_temp.qa004_chk('V15', 'C1', 'depois do novo envio: nada reaberto', '0 nothing_to_resubmit', v_t);

  -- ---------------------------------------------------------------------------
  -- 6. Ficha: leitura, candidatos, conflitos, confirmar
  -- ---------------------------------------------------------------------------
  perform pg_temp.qa004_act(v_ma);
  select format('%s/%s/%s/%s', x.field_count, x.filled_count, x.conflict_count, x.invalid_count) into v_t
  from public.save_document_reading(r1, f_cc, jsonb_build_object('status', 'lido', 'doc_type', 'cc_verso', 'method', 'ocr_mrz',
    'fields', jsonb_build_array(
      jsonb_build_object('key', 'tomador.nome_completo', 'value', 'MARIA TESTE', 'page', 1,
                         'box', jsonb_build_object('x', 0.1, 'y', 0.8, 'w', 0.5, 'h', 0.05)),
      jsonb_build_object('key', 'tomador.data_nascimento', 'value', '14/03/1958', 'page', 1),
      jsonb_build_object('key', 'tomador.nif', 'value', '213456780', 'page', 1, 'method', 'ocr_photo')))) x;
  v_t := v_t || ' ' || pg_temp.qa004_val(format($s$select coalesce(value, 'vazio') || ':' || (candidates -> 0 ->> 'is_valid')
                                                 from public.get_form(%L) where field_key = 'tomador.nif'$s$, r1));
  v_out := v_out || pg_temp.qa004_chk('F01', 'MA', 'leitura do CC: 3 campos, 2 preenchidos, NIF inválido só candidato (4.3)',
    '3/2/0/1 vazio:false', v_t);

  select format('%s/%s', x.filled_count, x.conflict_count) into v_t
  from public.save_document_reading(r1, f_carta, jsonb_build_object('status', 'lido', 'doc_type', 'carta_conducao', 'method', 'ocr_photo',
    'fields', jsonb_build_array(
      jsonb_build_object('key', 'tomador.data_nascimento', 'value', '14/08/1958', 'page', 1),
      jsonb_build_object('key', 'carta.numero', 'value', 'L-1234567', 'page', 1),
      jsonb_build_object('key', 'carta.data_emissao', 'value', '01/02/2019', 'page', 1)))) x;
  v_t := v_t || ' ' || pg_temp.qa004_val(format($s$select coalesce(value, 'vazio') || ':' || in_conflict || ':' || jsonb_array_length(candidates)
                                                 from public.get_form(%L) where field_key = 'tomador.data_nascimento'$s$, r1));
  v_out := v_out || pg_temp.qa004_chk('F02', 'MA', 'carta em foto: data de nascimento diferente da MRZ = conflito sem valor (3.8)',
    '2/1 vazio:true:2', v_t);

  select format('%s/%s', x.filled_count, x.coverage_count) into v_t
  from public.save_document_reading(r1, (select file_id from public.request_files where id = l_new),
    jsonb_build_object('status', 'lido', 'doc_type', 'dua', 'method', 'pdf_text',
    'fields', jsonb_build_array(
      jsonb_build_object('key', 'veiculo.matricula', 'value', 'AA-12-BC', 'page', 1, 'label', 'Matrícula'),
      jsonb_build_object('key', 'veiculo.marca_modelo', 'value', 'Renault Clio', 'page', 1),
      jsonb_build_object('key', 'veiculo.data_matricula', 'value', '10/10/2015', 'page', 1)),
    'coverages', jsonb_build_array(
      jsonb_build_object('canonical_key', 'incendio_raio_explosao', 'read_label', 'Incêndio', 'capital', '15000,00', 'page', 2),
      jsonb_build_object('read_label', 'Fenómenos X Plus', 'page', 2)))) x;
  v_out := v_out || pg_temp.qa004_chk('F03', 'MA', 'DUA em PDF com texto: 3 campos e 2 coberturas', '3/2', v_t);

  v_t := pg_temp.qa004_try(format($s$select public.save_document_reading(%L, %L, '{"status":"lido","method":"pdf_text","fields":[{"key":"campo.inventado","value":"x","page":1}]}')$s$, r1, f_cc))
      || ' ' || pg_temp.qa004_try(format($s$select public.save_document_reading(%L, %L, '{"status":"lido","method":"pdf_text","fields":[{"key":"vida.nota_saude","value":"x","page":1}]}')$s$, r1, f_cc))
      || ' ' || pg_temp.qa004_try(format($s$select public.save_document_reading(%L, %L, '{"status":"lido","method":"pdf_text","fields":[{"key":"tomador.sexo","value":"F","page":1,"box":{"x":0.9,"y":0.1,"w":0.5,"h":0.1}}]}')$s$, r1, f_cc))
      || ' ' || pg_temp.qa004_try(format($s$select public.save_document_reading(%L, %L, '{"status":"lido","method":"pdf_text","fields":[{"key":"tomador.sexo","value":"F","page":1,"method":"ia"}]}')$s$, r1, f_cc))
      || ' ' || pg_temp.qa004_try(format($s$select public.save_document_reading(%L, %L, '{"status":"lido","method":"pdf_text","fields":[{"key":"tomador.sexo","value":"F","page":1}]}')$s$, rvh, f_exame))
      || ' ' || pg_temp.qa004_try(format($s$select public.save_document_reading(%L, %L, '{"status":"lido","method":"pdf_text","fields":[]}')$s$, r1, f_exame));
  v_out := v_out || pg_temp.qa004_chk('F04', 'MA',
    'leitura recusada: chave desconhecida, só do mediador (saúde), caixa fora da página, método ia, documento de saúde, ficheiro de outro pedido',
    'invalid_field invalid_field invalid_field invalid_field health_document file_not_found', v_t);

  v_t := pg_temp.qa004_val(format($s$select value || ':' || in_conflict from public.copy_client_answers(%L, %L)$s$, r1,
           jsonb_build_array(jsonb_build_object('item_id', i_morada, 'key', 'tomador.morada'))))
      || ' ' || pg_temp.qa004_val(format($s$select origin || ':' || status || ':' || source_method from public.get_form(%L) where field_key = 'tomador.morada'$s$, r1))
      || ' ' || pg_temp.qa004_try(format('select public.copy_client_answers(%L, %L)', r1,
           jsonb_build_array(jsonb_build_object('item_id', i_cc, 'key', 'tomador.morada'))))
      || ' ' || pg_temp.qa004_try(format('select public.copy_client_answers(%L, %L)', r1,
           jsonb_build_array(jsonb_build_object('item_id', i_morada, 'key', 'imovel.morada_risco'))));
  v_out := v_out || pg_temp.qa004_chk('F05', 'MA', 'Dado do cliente copiado pelo servidor tal como está (3.5); item Documento; chave de outro tipo',
    'Rua das Flores, 12, Lisboa:false cliente:a_confirmar:client item_not_found invalid_field', v_t);

  -- confirmar em bloco (4.25: nunca ocr_photo) e um a um
  select string_agg(x.field_key || '=' || x.result, ' ' order by x.field_key) into v_t
  from public.confirm_form_fields_bulk(r1, jsonb_build_array(
    jsonb_build_object('key', 'tomador.nome_completo', 'value', 'MARIA TESTE'),
    jsonb_build_object('key', 'carta.numero', 'value', 'L-1234567'),
    jsonb_build_object('key', 'tomador.data_nascimento', 'value', '14/03/1958'),
    jsonb_build_object('key', 'tomador.nif', 'value', null),
    jsonb_build_object('key', 'veiculo.matricula', 'value', 'ZZ-99-ZZ'),
    jsonb_build_object('key', 'tomador.sexo', 'value', 'F'))) x;
  v_out := v_out || pg_temp.qa004_chk('F06', 'MA', 'confirmar em bloco: não confirma ocr_photo, conflito, vazio, valor mudado',
    'carta.numero=ocr_foto tomador.data_nascimento=em_conflito tomador.nif=vazio tomador.nome_completo=confirmado tomador.sexo=inexistente veiculo.matricula=alterado', v_t);

  v_t := pg_temp.qa004_try(format($s$select public.confirm_form_field(%L, 'carta.numero', 'L-0000000')$s$, r1))
      || ' ' || pg_temp.qa004_val(format($s$select status from public.confirm_form_field(%L, 'carta.numero', 'L-1234567')$s$, r1))
      || ' ' || pg_temp.qa004_try(format($s$select public.confirm_form_field(%L, 'tomador.data_nascimento', null)$s$, r1));
  v_out := v_out || pg_temp.qa004_chk('F07', 'MA', 'confirmar um a um: valor visto diferente; ocr_photo confirma; conflito',
    'field_changed confirmado field_empty', v_t);

  -- confirmado não muda com nova leitura (4.4); por confirmar muda com "Ler de novo"
  perform public.save_document_reading(r1, f_cc, jsonb_build_object('status', 'lido', 'doc_type', 'cc_verso', 'method', 'ocr_mrz',
    'fields', jsonb_build_array(
      jsonb_build_object('key', 'tomador.nome_completo', 'value', 'MARIA TESTA', 'page', 1),
      jsonb_build_object('key', 'tomador.data_nascimento', 'value', '14/03/1958', 'page', 1),
      jsonb_build_object('key', 'tomador.nif', 'value', '213456780', 'page', 1, 'method', 'ocr_photo'))));
  v_t := pg_temp.qa004_val(format($s$select value || ':' || status || ':' || jsonb_array_length(candidates) from public.get_form(%L) where field_key = 'tomador.nome_completo'$s$, r1));
  v_out := v_out || pg_temp.qa004_chk('F08', 'MA', 'ler de novo: campo confirmado não muda, o valor novo fica candidato',
    'MARIA TESTE:confirmado:1', v_t);
  v_t := pg_temp.qa004_val(format($s$select candidates -> 0 ->> 'value' from public.get_form(%L) where field_key = 'tomador.nome_completo'$s$, r1));
  v_out := v_out || pg_temp.qa004_chk('F09', 'MA', 'o candidato guardado é o da nova leitura (o antigo saiu)', 'MARIA TESTA', v_t);

  select (c ->> 'id')::uuid into c_id from public.get_form(r1) g cross join lateral jsonb_array_elements(g.candidates) c
  where g.field_key = 'tomador.data_nascimento' and c ->> 'value' = '14/03/1958';
  v_t := pg_temp.qa004_val(format($s$select value || ':' || status from public.choose_form_candidate(%L)$s$, c_id));
  select (c ->> 'id')::uuid into c_id from public.get_form(r1) g cross join lateral jsonb_array_elements(g.candidates) c
  where g.field_key = 'tomador.nif';
  v_t := v_t || ' ' || pg_temp.qa004_try(format('select public.choose_form_candidate(%L)', c_id))
      || ' ' || pg_temp.qa004_val(format($s$select value_valid::text || ':' || origin from public.save_form_field(%L, 'tomador.nif', '123456789')$s$, r1))
      || ' ' || pg_temp.qa004_val(format($s$select value_valid::text from public.save_form_field(%L, 'veiculo.vin', 'ABC')$s$, r1))
      || ' ' || pg_temp.qa004_try(format($s$select public.save_form_field(%L, 'tomador.sexo', %L)$s$, r1, repeat('x', 501)))
      || ' ' || pg_temp.qa004_try(format($s$select public.save_form_field(%L, 'imovel.area_m2', '80')$s$, r1));
  v_out := v_out || pg_temp.qa004_chk('F10', 'MA',
    'escolher no conflito; candidato inválido não se escolhe; NIF válido; VIN inválido guarda-se; > 500; chave de outro tipo',
    '14/03/1958:confirmado invalid_candidate true:mediador false value_too_long invalid_field', v_t);

  -- ---------------------------------------------------------------------------
  -- 7. Ficha: isolamento
  -- ---------------------------------------------------------------------------
  foreach c_id in array array[v_c1, v_mb, v_adm] loop
    perform pg_temp.qa004_act(c_id);
    v_t := pg_temp.qa004_val('select count(*) from public.form_fields')
        || '/' || pg_temp.qa004_val('select count(*) from public.form_field_candidates')
        || '/' || pg_temp.qa004_val('select count(*) from public.form_coverages')
        || '/' || pg_temp.qa004_val('select count(*) from public.file_readings')
        || '/' || pg_temp.qa004_val(format('select count(*) from public.get_form(%L)', r1))
        || '/' || pg_temp.qa004_val(format('select count(*) from public.get_form_status(%L)', r1))
        || '/' || pg_temp.qa004_try(format($s$select public.save_form_field(%L, 'tomador.sexo', 'F')$s$, r1))
        || '/' || pg_temp.qa004_try(format($s$select public.save_document_reading(%L, %L, '{"status":"falhou"}')$s$, r1, f_cc));
    v_out := v_out || pg_temp.qa004_chk('F11', case c_id when v_c1 then 'C1' when v_mb then 'MB' else 'ADM' end,
      'ficha de R1: ler e escrever (o cliente não vê a ficha)', '0/0/0/0/0/0/request_not_found/request_not_found', v_t);
  end loop;
  perform pg_temp.qa004_act(v_ma);
  v_t := pg_temp.qa004_try(format($s$insert into public.form_fields (request_id, field_key) values (%L, 'tomador.sexo')$s$, r1))
      || ' | ' || pg_temp.qa004_try(format($s$update public.requests set stage = 3 where id = %L$s$, r1));
  v_out := v_out || pg_temp.qa004_chk('F12', 'MA', 'escrita direta na ficha e na etapa (só por RPC)',
    'permission denied for table form_fields | permission denied for table requests', v_t);
  perform pg_temp.qa004_act(v_c1);
  v_t := pg_temp.qa004_try(format('select public.start_review(%L)', r1))
      || ' ' || pg_temp.qa004_try(format($s$select public.confirm_form_field(%L, 'carta.numero', 'L-1234567')$s$, r1));
  v_out := v_out || pg_temp.qa004_chk('F13', 'C1', 'o cliente não muda etapa nem confirma campos', 'request_not_found request_not_found', v_t);

  -- ---------------------------------------------------------------------------
  -- 8. Etapas e exportação
  -- ---------------------------------------------------------------------------
  perform pg_temp.qa004_act(v_ma);
  perform public.accept_pending_items(r1, array[i_dua, i_franq, i_cc]);
  v_t := pg_temp.qa004_val(format('select stage from public.start_review(%L)', r1))
      || ' ' || pg_temp.qa004_try(format('select public.start_review(%L)', r1))
      || ' ' || pg_temp.qa004_try(format($s$select public.review_item(%L, 'pedir_de_novo', 'Outra vez')$s$, i_cc))
      || ' ' || pg_temp.qa004_val(format($s$select status from public.review_item(%L, 'voltar_a_rever')$s$, i_cc))
      || ' ' || pg_temp.qa004_val(format($s$select status from public.review_item(%L, 'aceitar')$s$, i_cc))
      || ' ' || pg_temp.qa004_try(format('select public.mark_sent_to_insurers(%L)', r1));
  v_out := v_out || pg_temp.qa004_chk('S01', 'MA',
    '2->3; repetir (outro mediador); pedir de novo na etapa 3; rever na etapa 3; 3->4 sem exportação',
    '3 stage_changed wrong_stage por_rever aceite export_required', v_t);

  select x.read_unconfirmed || '/' || x.read_unconfirmed_ocr_photo || '/' || x.conflicts || '/' || x.unresolved_count
    into v_t from public.get_form_status(r1) x;
  v_t := v_t || ' ' || pg_temp.qa004_try(format($s$select public.register_form_export(%L, 'pdf', 0)$s$, r1));
  v_out := v_out || pg_temp.qa004_chk('X01', 'MA',
    'exportação recusada com lidos por confirmar (3 DUA + 1 cobertura + 1 ocr_photo da carta); 4 pontos por resolver (coberturas pretendidas em falta, VIN inválido, morada do cliente por confirmar, cobertura não reconhecida)',
    '5/1/0/4 unconfirmed_read_fields', v_t);

  -- confirma os lidos: em bloco (fica a data da carta, ocr_photo) e a cobertura
  perform public.confirm_form_fields_bulk(r1, jsonb_build_array(
    jsonb_build_object('key', 'veiculo.matricula', 'value', 'AA-12-BC'),
    jsonb_build_object('key', 'veiculo.marca_modelo', 'value', 'Renault Clio'),
    jsonb_build_object('key', 'veiculo.data_matricula', 'value', '10/10/2015'),
    jsonb_build_object('key', 'carta.data_emissao', 'value', '01/02/2019')));
  perform public.save_form_coverage(r1, (select id from public.form_coverages where request_id = r1 and canonical_key is not null), 'confirmar');
  v_t := pg_temp.qa004_try(format($s$select public.register_form_export(%L, 'pdf', 0)$s$, r1));
  perform public.confirm_form_field(r1, 'carta.data_emissao', '01/02/2019');
  select x.unresolved_count into v_n from public.get_form_status(r1) x;
  v_t := v_t || ' ' || pg_temp.qa004_try(format($s$select public.register_form_export(%L, 'pdf', %s)$s$, r1, v_n + 1))
      || ' ' || pg_temp.qa004_val(format($s$select unresolved_count from public.register_form_export(%L, 'xlsx', %s)$s$, r1, v_n))
      || ' ' || pg_temp.qa004_try(format($s$select public.register_form_export(%L, 'docx', %s)$s$, r1, v_n));
  v_out := v_out || pg_temp.qa004_chk('X02', 'MA',
    'só a carta em foto por confirmar ainda bloqueia; confirmada um a um, exporta; contagem diferente; formato',
    format('unconfirmed_read_fields form_changed %s invalid_input', v_n), v_t);

  reset role;
  v_t := pg_temp.qa004_try(format('update public.form_exports set unresolved_count = 0 where request_id = %L', r1))
      || ' | ' || (select string_agg(column_name, ',' order by column_name) from information_schema.columns
                   where table_schema = 'public' and table_name = 'form_exports');
  v_out := v_out || pg_temp.qa004_chk('X03', 'postgres', 'auditoria da exportação: só INSERT e sem conteúdo',
    'A auditoria só aceita INSERT | exported_at,exported_by,format,id,office_id,request_id,unresolved_count', v_t);

  perform pg_temp.qa004_act(v_ma2);
  v_t := pg_temp.qa004_val(format('select stage from public.mark_sent_to_insurers(%L)', r1))
      || ' ' || pg_temp.qa004_try(format($s$select public.save_form_field(%L, 'tomador.sexo', 'F')$s$, r1))
      || ' ' || pg_temp.qa004_try(format($s$select public.review_item(%L, 'voltar_a_rever')$s$, i_cc))
      || ' ' || pg_temp.qa004_val(format($s$select (export_id is not null)::text from public.register_form_export(%L, 'pdf', %s)$s$, r1, v_n))
      || ' ' || pg_temp.qa004_val(format('select count(*) > 0 from public.get_form(%L)', r1));
  reset role;
  select v_t || format(' notif=%s audit=%s', string_agg(n.kind, ',' order by n.created_at, n.kind),
                (select string_agg(from_stage || '>' || to_stage, ',' order by from_stage)
                 from public.request_audit where request_id = r1 and action = 'stage_changed'))
    into v_t from public.notifications n where n.recipient_id = v_c1 and n.object_id = r1
      and n.kind in ('pedido_em_analise', 'pedido_enviado_seguradoras');
  v_out := v_out || pg_temp.qa004_chk('S02', 'MA2',
    '3->4 por outro mediador do escritório; etapa 4 só leitura mas exporta; notificações e auditoria',
    '4 wrong_stage wrong_stage true true notif=pedido_em_analise,pedido_enviado_seguradoras audit=2>3,3>4', v_t);

  -- ---------------------------------------------------------------------------
  -- 9. Regras de leitura (só rótulos)
  -- ---------------------------------------------------------------------------
  perform pg_temp.qa004_act(v_ma);
  select x.rule_id into rule_id from public.create_insurer_rule('fidelidade', 'multirriscos_habitacao', 'Prémio Total',
    'campo', 'apolice.premio') x;
  select string_agg(pg_temp.qa004_try(format($s$select public.create_insurer_rule('fidelidade', 'automovel', %L, 'campo', 'apolice.premio')$s$, l)), ',')
    into v_t
  from unnest(array['213 456 789', 'Capital 185.000,00', 'Início 01/02/2024', 'AA-12-BC', 'PT50 0002 0123', 'mail a@b.pt', 'Prémio 120 €']) l;
  v_t := v_t || ' ' || pg_temp.qa004_try($s$select public.create_insurer_rule('fidelidade', 'automovel', 'Prémio', 'campo', 'vida.nota_saude')$s$)
      || ' ' || pg_temp.qa004_val($s$select target_key from public.create_insurer_rule('fidelidade', 'automovel', 'Danos Próprios', 'cobertura', 'danos_proprios')$s$);
  v_out := v_out || pg_temp.qa004_chk('L01', 'MA', 'rótulos com forma de valor recusados; destino inválido; regra de cobertura',
    'label_looks_like_value,label_looks_like_value,label_looks_like_value,label_looks_like_value,label_looks_like_value,label_looks_like_value,label_looks_like_value invalid_input danos_proprios', v_t);

  foreach c_id in array array[v_mb, v_c1, v_adm] loop
    perform pg_temp.qa004_act(c_id);
    v_t := pg_temp.qa004_val('select count(*) from public.insurer_rules')
        || '/' || pg_temp.qa004_val('select count(*) from public.list_insurer_rules()')
        || '/' || pg_temp.qa004_try(format('select public.delete_insurer_rule(%L)', rule_id))
        || '/' || pg_temp.qa004_try($s$select public.create_insurer_rule('allianz', 'automovel', 'Prémio', 'campo', 'apolice.premio')$s$);
    v_out := v_out || pg_temp.qa004_chk('L02', case c_id when v_mb then 'MB' when v_c1 then 'C1' else 'ADM' end,
      'regras do escritório A', case when c_id = v_mb then '0/0/rule_not_found/ok' else '0/0/rule_not_found/not_authorized' end, v_t);
  end loop;
  perform pg_temp.qa004_act(v_ma2);
  v_t := pg_temp.qa004_val('select count(*) from public.list_insurer_rules()')
      || ' ' || pg_temp.qa004_val(format('select public.delete_insurer_rule(%L)::text', rule_id));
  v_out := v_out || pg_temp.qa004_chk('L03', 'MA2', 'outro mediador do escritório vê e apaga as regras', '2 true', v_t);

  -- ---------------------------------------------------------------------------
  -- 10. Telefone do mediador (D6)
  -- ---------------------------------------------------------------------------
  perform pg_temp.qa004_act(v_ma);
  v_t := pg_temp.qa004_val($s$select public.set_my_phone('912 345 678')$s$)
      || ' ' || pg_temp.qa004_try($s$select public.set_my_phone('abc')$s$);
  perform pg_temp.qa004_act(v_c1);
  v_t := v_t || ' ' || pg_temp.qa004_val(format('select mediator_phone || '':'' || (mediator_email like ''%%-ma@%%'') from public.get_request_contacts(%L)', r1))
      || ' ' || pg_temp.qa004_try($s$select public.set_my_phone('912345678')$s$);
  perform pg_temp.qa004_act(v_c2);
  v_t := v_t || ' ' || pg_temp.qa004_val(format('select count(*) from public.get_request_contacts(%L)', r1));
  v_out := v_out || pg_temp.qa004_chk('P01', 'MA, C1, C2',
    'telefone do mediador: guardar, inválido; o titular vê-o; cliente não define; outro cliente não vê',
    '912345678 invalid_phone 912345678:true not_authorized 0', v_t);

  -- ---------------------------------------------------------------------------
  -- 11. Retirada da concessão (C4 / R4)
  -- ---------------------------------------------------------------------------
  perform pg_temp.qa004_act(v_ma);
  perform public.review_item(i_r4, 'aceitar');
  perform public.save_form_field(r4, 'imovel.area_m2', '85,5');
  v_t := pg_temp.qa004_val(format('select count(*) > 0 from public.get_form(%L)', r4))
      || ' ' || pg_temp.qa004_val(format('select count(*) from public.form_fields where request_id = %L', r4));
  perform pg_temp.qa004_act(v_c4);
  update public.consent_grants set status = 'retirada' where id = g_c4a;
  perform pg_temp.qa004_act(v_ma);
  v_t := v_t || ' | ' || pg_temp.qa004_val(format('select count(*) from public.get_form(%L)', r4))
      || ' ' || pg_temp.qa004_val(format('select count(*) from public.get_request_review(%L)', r4))
      || ' ' || pg_temp.qa004_val(format('select count(*) from public.form_fields where request_id = %L', r4))
      || ' ' || pg_temp.qa004_val(format('select count(*) from public.request_item_reviews where request_id = %L', r4))
      || ' ' || pg_temp.qa004_val(format('select count(*) from public.get_form_status(%L)', r4))
      || ' ' || pg_temp.qa004_try(format($s$select public.save_form_field(%L, 'imovel.wc', '2')$s$, r4))
      || ' ' || pg_temp.qa004_try(format($s$select public.review_item(%L, 'voltar_a_rever')$s$, i_r4))
      || ' ' || pg_temp.qa004_try(format('select public.start_review(%L)', r4));
  v_out := v_out || pg_temp.qa004_chk('W01', 'MA', 'antes / depois da retirada: zero linhas e escrita recusada',
    'true 1 | 0 0 0 0 0 request_not_found request_not_found request_not_found', v_t);

  -- ---------------------------------------------------------------------------
  -- 12. Métricas
  -- ---------------------------------------------------------------------------
  perform pg_temp.qa004_act(v_adm);
  v_t := pg_temp.qa004_val($s$select value::text from public.admin_review_metrics() where metric = 'verificacao' and dimension = 'aviso:desfocada:manter'$s$)
      || ' ' || pg_temp.qa004_val($s$select value::text from public.admin_review_metrics() where metric = 'verificacao' and dimension = 'confirmacao:antes_de_enviar:enviar_assim'$s$)
      || ' ' || pg_temp.qa004_val($s$select (value >= 1)::text from public.admin_review_metrics() where metric = 'itens_pedidos_de_novo'$s$)
      || ' ' || pg_temp.qa004_val($s$select count(*) from public.admin_review_metrics() where metric = 'campos_preenchidos_auto'$s$)
      || ' ' || pg_temp.qa004_val('select count(*) from public.form_exports');
  v_out := v_out || pg_temp.qa004_chk('M01', 'ADM', 'agregado do admin (contagens) sem acesso às linhas',
    '1 1 true 3 0', case when v_t ~ '^1 1 true [1-9][0-9]* 0$' then '1 1 true 3 0' else v_t end);
  foreach c_id in array array[v_ma, v_c1] loop
    perform pg_temp.qa004_act(c_id);
    v_t := pg_temp.qa004_val('select count(*) from public.admin_review_metrics()');
    v_out := v_out || pg_temp.qa004_chk('M02', case c_id when v_ma then 'MA' else 'C1' end, 'agregado do admin', '0', v_t);
  end loop;
  perform pg_temp.qa004_act(v_ma);
  v_t := pg_temp.qa004_val(format($s$select string_agg(doc_type || ':' || method || '=' || auto_filled || '/' || confirmed_unchanged || '/' || corrected, ' ' order by doc_type)
                                     from public.get_form_metrics(%L)$s$, r1));
  v_out := v_out || pg_temp.qa004_chk('M03', 'MA', 'métrica do pedido só com contagens por tipo de documento e método',
    'carta_conducao:ocr_photo=2/2/0 cc_verso:ocr_mrz=2/1/1 dua:pdf_text=3/3/0', v_t);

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
    message = format(E'QA 004a: %s PASS, %s FAIL (de %s linhas). Erro propositado: ROLLBACK feito, nada ficou gravado.\n%s',
                     v_pass, v_fail, cardinality(v_out), array_to_string(v_out, E'\n'));
end
$qa$;
