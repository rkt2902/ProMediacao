-- =============================================================================
-- QA 007a Apagar a conta: casos extra (o que a matriz 007a não cobre)
-- Ficheiro : supabase/tests/007a_qa_extra.sql
-- Data     : 2026-12-07
-- Spec     : docs/features/007-apagar-conta/02-spec.md (stories 2 a 6)
-- Requer   : 001 a 006b3, 20261207120000_007a_account_deletion e
--            20261207160000_007a2_deleted_account_guard (BUG-1 e R1) e
--            20261209120000_007a3_withdrawal_notice (BUG-3).
--
-- COMO CORRER (SQL Editor do Supabase, ou API de gestão, como postgres)
--   Colar o ficheiro inteiro e correr. TERMINA SEMPRE EM ERRO, de propósito: o
--   erro é o relatório ("QA 007a extra: N PASS, N FAIL, N RISCO ...") e faz o
--   ROLLBACK de tudo. Simulação de papéis, do tempo e do Storage igual à da
--   matriz (supabase/tests/007a_isolation_matrix.sql). Os pedidos à função de
--   servidor que request_account_deletion põe na fila do pg_net também são
--   desfeitos (a fila só é lida depois de um COMMIT).
--   FAIL = o servidor faz o contrário do que a spec pede (bug no 05-qa.md).
--   RISCO = o comportamento é o descrito em "esperado" e fica para decisão.
--
-- Casos
--   X01  depois do apagamento, o token de acesso ainda válido da sessão que
--        estava em carência é recusado no pré-pedido com account_deleted
--        (também nas RPCs da carência), o perfil apagado não tem papel nem se
--        lê, e o Storage recusa o carregamento (BUG-1, corrigido na 007a2)
--   X02  a retirada normal da 001 e o apagamento geram o mesmo aviso neutro
--        "Um cliente retirou o acesso" (um cada, mesma forma, sem dados do
--        cliente): o escritório não distingue (BUG-3 = A, 007a3; era RISCO)
--   X03  durante a carência o escritório não cria pedidos novos, não lê as
--        notas, não assina URLs de ficheiros do cliente
--   X04  token de acesso de uma sessão terminada noutro aparelho, em
--        carência: recusado com session_not_found em tudo, incluindo cancelar
--        (R1 = B, 007a2; antes era RISCO)
--   X05  o link de cancelar deixa de valer quando a data chega (mesmo antes
--        de a tarefa correr)
--   X06  varrimento: depois do apagamento, o email e o nome do cliente não
--        aparecem em nenhuma coluna de texto/json de public, private, auth,
--        storage nem na fila do pg_net
--   X07  o pedido à função (pg_net) não leva dados pessoais
--   X08  R1: em carência, a sessão viva continua a ver a carência e a poder
--        cancelar (account_deletion_pending no resto)
--   X09  R1: depois de cancelar (na app e pelo link), um token anterior ao
--        cancelamento só passa com a sessão viva (API e Storage); tokens
--        emitidos depois do cancelamento passam sem verificar a sessão
--   X10  R1: conta normal sem efeito nenhum: sessão inexistente ou sem
--        session_id passa, e o pré-pedido não lê auth.sessions nem profiles
--        (só a mesma leitura de account_deletions de antes)
--   X11  BUG-1, reforço sem o pré-pedido (RLS e RPCs diretas): a conta apagada
--        não lê as linhas conservadas (pedido de apagamento, consent_audit,
--        request_audit, aceitações do aviso), não muda o nome, não chama as
--        RPCs da carência, e o escritório não lhe cria uma concessão nova
--
-- Resultado ao vivo a 2026-12-07 (antes da 007a2): "QA 007a extra: 4 PASS,
-- 1 FAIL, 2 RISCO (de 7 linhas)". FAIL: X01 (BUG-1). RISCO: X02 (BUG-3) e X04.
-- Com a 007a2 (provado a 07/12 numa transação desfeita com o corpo da
-- migração): "QA 007a extra: 10 PASS, 0 FAIL, 1 RISCO (de 11 linhas)".
-- RISCO: X02 (BUG-3). Com a 007a3 (BUG-3 = A; provado a 09/12 numa transação
-- desfeita com o corpo da migração): "QA 007a extra: 11 PASS, 0 FAIL,
-- 0 RISCO (de 11 linhas)". X02 passa a PASS com "normal=1 apagamento=1
-- forma=1 sem_dados=true".
-- =============================================================================

do $qa$
declare
  v_tag   text := 'qa007ax-' || substr(replace(gen_random_uuid()::text, '-', ''), 1, 10);
  v_ver   text;
  v_cv    text;   -- versão do texto das consequências (lida do servidor)
  v_a uuid := gen_random_uuid();
  v_ma uuid := gen_random_uuid();
  v_c uuid := gen_random_uuid();  v_d uuid := gen_random_uuid(); v_e uuid := gen_random_uuid();
  s_c uuid := gen_random_uuid();  s_c2 uuid := gen_random_uuid(); s_d uuid := gen_random_uuid();
  s_e uuid := gen_random_uuid();
  v_f uuid := gen_random_uuid();
  s_f uuid := gen_random_uuid();  s_f2 uuid := gen_random_uuid(); s_f3 uuid := gen_random_uuid();
  d_f uuid; d_f2 uuid; p_f text; p_d text;
  v_now bigint := extract(epoch from now())::bigint;
  v_s0 bigint; v_p0 bigint; v_a0 bigint;
  v_email_c text;
  v_name_c  text;
  j_auto  jsonb;
  r_c uuid; i_c uuid; f_c uuid; p_c text; p_z text;
  d_c uuid; d_e uuid;
  v_token text;
  v_q0 bigint;
  v_out   text[] := '{}';
  v_t     text;
  v_n     bigint;
  v_tot   bigint;
  v_col   record;
  v_pass  int; v_fail int; v_risk int;
begin
  -- ---------------------------------------------------------------------------
  -- 0. Auxiliares temporárias (desaparecem no ROLLBACK)
  -- ---------------------------------------------------------------------------
  execute $f$
    create function pg_temp.qx_act(p_uid uuid, p_sid uuid default null, p_auth_age int default null,
                                   p_role text default 'authenticated', p_iat bigint default null)
    returns void language plpgsql as $b$
    begin
      reset role;
      if p_role = 'service_role' then
        perform set_config('request.jwt.claims', '{"role":"service_role"}', true);
        perform set_config('request.jwt.claim.sub', '', true);
        set local role service_role;
      else
        perform set_config('request.jwt.claims', jsonb_strip_nulls(jsonb_build_object(
          'sub', p_uid, 'role', 'authenticated', 'session_id', p_sid, 'iat', p_iat,
          'amr', case when p_auth_age is null then null else jsonb_build_array(jsonb_build_object(
                   'method', 'otp', 'timestamp', extract(epoch from now())::bigint - p_auth_age)) end))::text, true);
        perform set_config('request.jwt.claim.sub', p_uid::text, true);
        set local role authenticated;
      end if;
    end $b$ $f$;
  execute $f$
    create function pg_temp.qx_err(p_sql text) returns text language plpgsql as $b$
    begin
      execute p_sql;
      return 'ok';
    exception when others then
      return 'erro';
    end $b$ $f$;
  -- 'ok', ou o código do erro: o "code" do JSON do pré-pedido (PGRST), senão o SQLSTATE
  execute $f$
    create function pg_temp.qx_code(p_sql text) returns text language plpgsql as $b$
    declare v_msg text; v_state text;
    begin
      execute p_sql;
      return 'ok';
    exception when others then
      v_msg := sqlerrm; v_state := sqlstate;
      begin
        return coalesce(v_msg::jsonb ->> 'code', v_state);
      exception when others then
        return v_state;
      end;
    end $b$ $f$;
  execute $f$
    create function pg_temp.qx_val(p_sql text) returns text language plpgsql as $b$
    declare v text;
    begin
      execute p_sql into v;
      return coalesce(v, 'null');
    exception when others then
      return 'erro';
    end $b$ $f$;
  execute $f$
    create function pg_temp.qx_chk(p_id text, p_who text, p_desc text, p_exp text, p_got text) returns text
    language sql as $b$
      select format('%s | %s | %s | %s | esperado: %s | obtido: %s',
                    case when p_exp = p_got then 'PASS' else 'FAIL' end, p_id, p_who, p_desc, p_exp, p_got)
    $b$ $f$;
  execute $f$
    create function pg_temp.qx_risk(p_id text, p_who text, p_desc text, p_exp text, p_got text) returns text
    language sql as $b$
      select format('%s | %s | %s | %s | esperado: %s | obtido: %s',
                    case when p_exp = p_got then 'RISCO' else 'FAIL' end, p_id, p_who, p_desc, p_exp, p_got)
    $b$ $f$;
  execute $f$
    create function pg_temp.qx_upload(p_name text, p_owner uuid) returns text language sql as $b$
      select pg_temp.qx_err(format(
        'insert into storage.objects (bucket_id, name, owner, owner_id, metadata) values (''request-files'', %L, %L, %L, ''{"size": 1000, "mimetype": "application/pdf"}''::jsonb)',
        p_name, p_owner, p_owner::text))
    $b$ $f$;
  -- leituras (seq + índice) de uma tabela nesta transação
  execute $f$
    create function pg_temp.qx_reads(p_rel regclass) returns bigint language sql as $b$
      select coalesce(sum(coalesce(seq_scan, 0) + coalesce(idx_scan, 0)), 0)::bigint
      from pg_stat_xact_all_tables where relid = p_rel
    $b$ $f$;
  execute $f$
    create function pg_temp.qx_due(p_d uuid) returns void language plpgsql as $b$
    begin
      reset role;
      alter table public.account_deletions disable trigger account_deletions_guard;
      update public.account_deletions
         set requested_at = now() - interval '7 days 2 minutes', scheduled_for = now() - interval '1 minute'
       where id = p_d;
      alter table public.account_deletions enable trigger account_deletions_guard;
    end $b$ $f$;
  execute $f$
    create function pg_temp.qx_rm_objects(p_c uuid) returns void language plpgsql as $b$
    begin
      reset role;
      perform set_config('storage.allow_delete_query', 'true', true);
      delete from storage.objects where split_part(name, '/', 1) = p_c::text;
      perform set_config('storage.allow_delete_query', 'false', true);
    end $b$ $f$;

  -- ---------------------------------------------------------------------------
  -- 1. Preparação (como postgres)
  -- ---------------------------------------------------------------------------
  perform set_config('request.jwt.claims', '', true);
  perform set_config('request.jwt.claim.sub', '', true);
  v_ver := public.current_consent_version();
  v_cv := private.account_deletion_text_version();
  v_email_c := v_tag || '-c@example.invalid';
  v_name_c  := v_tag || ' Cliente C';
  select coalesce(max(id), 0) into v_q0 from net.http_request_queue;

  insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at,
                          raw_app_meta_data, raw_user_meta_data, created_at, updated_at, is_sso_user, is_anonymous,
                          last_sign_in_at)
  select u.id, '00000000-0000-0000-0000-000000000000'::uuid, 'authenticated', 'authenticated',
         v_tag || '-' || u.k || '@example.invalid', '', now(),
         '{"provider":"email","providers":["email"]}'::jsonb, '{}'::jsonb, now(), now(), false, false, now()
  from (values (v_ma, 'ma'), (v_c, 'c'), (v_d, 'd'), (v_e, 'e'), (v_f, 'f')) as u(id, k);
  insert into public.profiles (id, role, full_name, email, phone)
  values (v_ma, 'mediador', v_tag || ' MA', v_tag || '-ma@example.invalid', null),
         (v_c, 'cliente', v_name_c, v_email_c, '+351912000111'),
         (v_d, 'cliente', v_tag || ' D', v_tag || '-d@example.invalid', null),
         (v_e, 'cliente', v_tag || ' E', v_tag || '-e@example.invalid', null),
         (v_f, 'cliente', v_tag || ' F', v_tag || '-f@example.invalid', null);
  insert into auth.sessions (id, user_id) values (s_c, v_c), (s_c2, v_c), (s_d, v_d), (s_e, v_e),
                                                 (s_f, v_f), (s_f2, v_f);
  insert into public.privacy_notice_acceptances (user_id, notice_kind, notice_version)
  select v_c, t.kind, t.version from public.public_request_texts t
  where t.kind = 'aviso_privacidade' order by t.created_at desc limit 1;
  insert into public.offices (id, name) values (v_a, v_tag || ' A');
  insert into public.office_members (user_id, office_id) values (v_ma, v_a);
  insert into public.consent_grants (client_id, office_id, status, consent_version, created_by) values
    (v_c, v_a, 'ativa', v_ver, v_ma), (v_d, v_a, 'ativa', v_ver, v_ma), (v_e, v_a, 'ativa', v_ver, v_ma);
  insert into public.client_office_notes (client_id, office_id, notes) values (v_c, v_a, 'nota sobre ' || v_name_c);

  select jsonb_agg(jsonb_build_object('catalog_item_id', i.id) order by i.position) into j_auto
    from (select * from public.insurance_type_items where type_code = 'automovel' and active and kind = 'D'
          order by position limit 1) i;
  perform pg_temp.qx_act(v_ma);
  select x.request_id into r_c from public.create_requests(v_c,
    jsonb_build_array(jsonb_build_object('type_code', 'automovel', 'items', j_auto)), false, null) x;
  perform pg_temp.qx_act(v_c, s_c, 3600);
  select id into i_c from public.request_items where request_id = r_c order by position limit 1;
  p_c := v_c::text || '/' || gen_random_uuid()::text || '.pdf';
  insert into storage.objects (bucket_id, name, owner, owner_id, metadata)
  values ('request-files', p_c, v_c, v_c::text, '{"size": 1000, "mimetype": "application/pdf"}'::jsonb);
  select x.file_id into f_c from public.attach_new_file(r_c, i_c, p_c, v_tag || '-cartao.pdf') x;
  perform public.submit_request(r_c);

  -- ---------------------------------------------------------------------------
  -- X02. Retirada normal (001) de D e apagamento de C: o escritório recebe o
  --      mesmo aviso "Um cliente retirou o acesso", um em cada caso (o
  --      apagamento não o repete), com a mesma forma e sem dados do cliente.
  -- ---------------------------------------------------------------------------
  perform pg_temp.qx_act(v_d, s_d, 3600);
  update public.consent_grants set status = 'retirada' where client_id = v_d and office_id = v_a;
  reset role;
  select count(*) into v_n from public.notifications where recipient_id = v_ma and kind = 'acesso_retirado';
  v_t := 'normal=' || v_n;

  perform pg_temp.qx_act(v_c, s_c, 60);
  select x.deletion_id into d_c from public.request_account_deletion(gen_random_uuid(), 'APAGAR', v_cv) x;
  reset role;
  select count(*) into v_tot from public.notifications where recipient_id = v_ma and kind = 'acesso_retirado';
  v_t := v_t || ' apagamento=' || (v_tot - v_n);
  select v_t || ' forma=' || count(distinct (n.kind, n.title, coalesce(n.body, '-'), coalesce(n.object_type, '-'),
                                             coalesce(n.object_id::text, '-')))
             || ' sem_dados=' || coalesce(bool_and(n.title = 'Um cliente retirou o acesso' and n.body is null
                                                   and n.object_type is null and n.object_id is null), false)
    into v_t
  from public.notifications n where n.recipient_id = v_ma and n.kind = 'acesso_retirado';
  v_out := v_out || pg_temp.qx_chk('X02', 'MA', 'a retirada normal da 001 e o apagamento geram o mesmo aviso neutro "Um cliente retirou o acesso" (um cada, sem repetir, mesma forma, sem nome nem objeto): o escritório não distingue (BUG-3 = A)',
    'normal=1 apagamento=1 forma=1 sem_dados=true', v_t);

  -- ---------------------------------------------------------------------------
  -- X03. Durante a carência o escritório não cria pedidos novos, não lê as
  --      notas, não assina URLs dos ficheiros do cliente.
  -- ---------------------------------------------------------------------------
  perform pg_temp.qx_act(v_ma);
  v_t := pg_temp.qx_err(format('select * from public.create_requests(%L, %L::jsonb, false, null)', v_c,
           jsonb_build_array(jsonb_build_object('type_code', 'automovel', 'items', j_auto))))
      || ' notas=' || pg_temp.qx_val(format('select count(*) from public.client_office_notes where client_id = %L', v_c))
      || ' url=' || pg_temp.qx_val(format('select count(*) from public.file_for_signed_url(%L)', f_c));
  v_t := replace(v_t, 'ok', 'criado');
  v_out := v_out || pg_temp.qx_chk('X03', 'MA', 'carência: o escritório não cria pedidos para o cliente, não lê as notas nem assina URLs dos ficheiros (0 linhas = sign-file-url responde 404)',
    'erro notas=0 url=0', v_t);

  -- ---------------------------------------------------------------------------
  -- X04. Sessão terminada noutro aparelho (s_c2 apagada no pedido) com o
  --      token de acesso ainda válido: recusado em tudo (R1 = B, 007a2).
  -- ---------------------------------------------------------------------------
  reset role;
  select count(*) into v_n from auth.sessions where id = s_c2;
  perform pg_temp.qx_act(v_c, s_c2, 3600, 'authenticated', v_now - 60);
  perform set_config('request.path', '/requests', true);
  v_t := 'sessao=' || v_n || ' api=' || pg_temp.qx_code('select guard.pre_request()');
  perform set_config('request.path', '/rpc/get_my_account_deletion', true);
  v_t := v_t || ' estado=' || pg_temp.qx_code('select guard.pre_request()');
  perform set_config('request.path', '/rpc/cancel_account_deletion', true);
  v_t := v_t || ' cancelar=' || pg_temp.qx_code('select guard.pre_request()');
  perform set_config('request.path', '', true);
  v_out := v_out || pg_temp.qx_chk('X04', 'C (outro aparelho)', 'R1: token de uma sessão já terminada, em carência: recusado em tudo com session_not_found, também ver o estado e cancelar',
    'sessao=0 api=session_not_found estado=session_not_found cancelar=session_not_found', v_t);

  -- ---------------------------------------------------------------------------
  -- X08. R1: a sessão viva da carência (s_c) continua a funcionar como antes.
  -- ---------------------------------------------------------------------------
  perform pg_temp.qx_act(v_c, s_c, 60, 'authenticated', v_now - 60);
  perform set_config('request.path', '/requests', true);
  v_t := 'api=' || pg_temp.qx_code('select guard.pre_request()');
  perform set_config('request.path', '/rpc/get_my_account_deletion', true);
  v_t := v_t || ' estado=' || pg_temp.qx_code('select guard.pre_request()');
  perform set_config('request.path', '/rest/v1/rpc/cancel_account_deletion', true);
  v_t := v_t || ' cancelar=' || pg_temp.qx_code('select guard.pre_request()');
  perform set_config('request.path', '', true);
  v_t := v_t || ' upload=' || pg_temp.qx_upload(v_c::text || '/' || gen_random_uuid()::text || '.pdf', v_c);
  v_out := v_out || pg_temp.qx_chk('X08', 'C (sessão viva)', 'R1: em carência a sessão viva vê o estado e pode cancelar; o resto continua account_deletion_pending; Storage recusado',
    'api=account_deletion_pending estado=ok cancelar=ok upload=erro', v_t);

  -- ---------------------------------------------------------------------------
  -- X05. O link de cancelar deixa de valer quando chega a data, mesmo antes de
  --      a tarefa agendada correr.
  -- ---------------------------------------------------------------------------
  perform pg_temp.qx_act(v_e, s_e, 60);
  select x.deletion_id into d_e from public.request_account_deletion(gen_random_uuid(), 'APAGAR', v_cv) x;
  perform pg_temp.qx_act(null, null, null, 'service_role');
  select x.token into v_token from public.account_deletion_claim_email(d_e, 'pedido') x;
  perform pg_temp.qx_due(d_e);
  perform pg_temp.qx_act(null, null, null, 'service_role');
  v_t := pg_temp.qx_val(format('select outcome from public.cancel_account_deletion_by_token(%L)', v_token));
  reset role;
  v_t := v_t || '/' || (select status from public.account_deletions where id = d_e);
  v_out := v_out || pg_temp.qx_chk('X05', 'service_role', 'link de cancelar depois da data prevista: inválido, o pedido continua pendente para a tarefa',
    'invalid/pendente', v_t);

  -- ---------------------------------------------------------------------------
  -- X09. R1 depois de cancelar. F pede (s_f2 é terminada no pedido) e cancela
  --      na app com s_f; depois pede outra vez e cancela pelo link (termina
  --      todas as sessões). Tokens antigos = iat antes do cancelamento.
  -- ---------------------------------------------------------------------------
  perform pg_temp.qx_act(v_f, s_f, 60, 'authenticated', v_now - 60);
  select x.deletion_id into d_f from public.request_account_deletion(gen_random_uuid(), 'APAGAR', v_cv) x;
  perform public.cancel_account_deletion();
  perform set_config('request.path', '/requests', true);
  -- a) cancelado na app: s_f (viva, token antigo) passa; s_f2 (terminada, token antigo) não
  v_t := 'app: viva=' || pg_temp.qx_code('select guard.pre_request()');
  p_f := v_f::text || '/' || gen_random_uuid()::text || '.pdf';
  perform pg_temp.qx_act(v_f, s_f2, 60, 'authenticated', v_now - 60);
  v_t := v_t || ' terminada=' || pg_temp.qx_code('select guard.pre_request()')
      || ' terminada_upload=' || pg_temp.qx_upload(p_f, v_f)
      || ' terminada_sem_iat=';
  perform pg_temp.qx_act(v_f, s_f2, 60);
  v_t := v_t || pg_temp.qx_code('select guard.pre_request()');
  -- token emitido depois do cancelamento: não verifica a sessão
  perform pg_temp.qx_act(v_f, s_f2, 60, 'authenticated', v_now + 5);
  v_t := v_t || ' terminada_token_novo=' || pg_temp.qx_code('select guard.pre_request()');
  -- b) pedir outra vez e cancelar pelo link: todas as sessões terminam
  perform pg_temp.qx_act(v_f, s_f, 60, 'authenticated', v_now - 60);
  select x.deletion_id into d_f2 from public.request_account_deletion(gen_random_uuid(), 'APAGAR', v_cv) x;
  perform pg_temp.qx_act(null, null, null, 'service_role');
  select x.token into v_token from public.account_deletion_claim_email(d_f2, 'pedido') x;
  v_t := v_t || ' | link: ' || pg_temp.qx_val(format('select outcome from public.cancel_account_deletion_by_token(%L)', v_token));
  reset role;
  v_t := v_t || ' sessoes=' || (select count(*) from auth.sessions where user_id = v_f);
  insert into auth.sessions (id, user_id) values (s_f3, v_f);  -- entrar de novo
  perform pg_temp.qx_act(v_f, s_f, 60, 'authenticated', v_now - 60);
  perform set_config('request.path', '/requests', true);
  v_t := v_t || ' antiga=' || pg_temp.qx_code('select guard.pre_request()')
      || ' antiga_upload=' || pg_temp.qx_upload(v_f::text || '/' || gen_random_uuid()::text || '.pdf', v_f);
  perform pg_temp.qx_act(v_f, s_f3, 60, 'authenticated', v_now + 5);
  v_t := v_t || ' nova=' || pg_temp.qx_code('select guard.pre_request()');
  perform set_config('request.path', '', true);
  reset role;
  v_t := v_t || ' obj=' || (select count(*) from storage.objects where split_part(name, '/', 1) = v_f::text);
  v_out := v_out || pg_temp.qx_chk('X09', 'F', 'R1 depois de cancelar: token anterior ao cancelamento só passa com a sessão viva (API e Storage); token emitido depois passa sem verificar; pelo link todas as sessões terminam',
    'app: viva=ok terminada=session_not_found terminada_upload=erro terminada_sem_iat=session_not_found terminada_token_novo=ok | link: cancelled sessoes=0 antiga=session_not_found antiga_upload=erro nova=ok obj=0', v_t);

  -- ---------------------------------------------------------------------------
  -- X10. R1 sem efeito numa conta normal (D, sem pedido de apagamento): sessão
  --      inexistente ou sem session_id passa, e o pré-pedido só lê
  --      account_deletions (nem auth.sessions nem profiles)
  -- ---------------------------------------------------------------------------
  reset role;
  v_s0 := pg_temp.qx_reads('auth.sessions'::regclass);
  v_p0 := pg_temp.qx_reads('public.profiles'::regclass);
  v_a0 := pg_temp.qx_reads('public.account_deletions'::regclass);
  perform pg_temp.qx_act(v_d, gen_random_uuid(), 60, 'authenticated', v_now - 600);
  perform set_config('request.path', '/requests', true);
  v_t := 'sessao_inexistente=' || pg_temp.qx_code('select guard.pre_request()');
  perform pg_temp.qx_act(v_d, null, null);
  v_t := v_t || ' sem_session_id=' || pg_temp.qx_code('select guard.pre_request()');
  perform set_config('request.path', '', true);
  reset role;
  v_t := v_t || format(' leituras: sessions=%s profiles=%s account_deletions=%s',
                       pg_temp.qx_reads('auth.sessions'::regclass) - v_s0,
                       pg_temp.qx_reads('public.profiles'::regclass) - v_p0,
                       sign(pg_temp.qx_reads('public.account_deletions'::regclass) - v_a0));
  perform pg_temp.qx_act(v_d, gen_random_uuid(), 60);
  p_d := v_d::text || '/' || gen_random_uuid()::text || '.pdf';
  v_t := v_t || ' upload=' || pg_temp.qx_upload(p_d, v_d);
  reset role;
  v_out := v_out || pg_temp.qx_chk('X10', 'D (conta normal)', 'R1 sem efeito numa conta normal: sessão inexistente ou sem session_id passa no pré-pedido e no Storage; o pré-pedido não lê auth.sessions nem profiles',
    'sessao_inexistente=ok sem_session_id=ok leituras: sessions=0 profiles=0 account_deletions=1 upload=ok', v_t);
  perform pg_temp.qx_rm_objects(v_d);

  -- ---------------------------------------------------------------------------
  -- Apagamento final de C (como a função de servidor: Storage primeiro)
  -- ---------------------------------------------------------------------------
  perform pg_temp.qx_due(d_c);
  perform pg_temp.qx_rm_objects(v_c);
  perform pg_temp.qx_act(null, null, null, 'service_role');
  select outcome into v_t from public.erase_account(d_c);
  if v_t <> 'completed' then
    raise exception 'Preparação: apagamento de C não concluiu (%)', v_t;
  end if;

  -- ---------------------------------------------------------------------------
  -- X01. Depois do apagamento: o token de acesso da sessão que estava em
  --      carência (s_c, ainda válido até expirar) não deve voltar a ter
  --      acesso nem criar dados.
  -- ---------------------------------------------------------------------------
  p_z := v_c::text || '/' || gen_random_uuid()::text || '.pdf';
  perform pg_temp.qx_act(v_c, s_c, 120, 'authenticated', v_now - 60);
  perform set_config('request.path', '/profiles', true);
  v_t := 'api=' || pg_temp.qx_code('select guard.pre_request()');
  perform set_config('request.path', '/rpc/get_my_account_deletion', true);
  v_t := v_t || ' estado=' || pg_temp.qx_code('select guard.pre_request()');
  perform set_config('request.path', '/rpc/cancel_account_deletion', true);
  v_t := v_t || ' cancelar=' || pg_temp.qx_code('select guard.pre_request()');
  perform set_config('request.path', '', true);
  v_t := v_t || ' papel=' || pg_temp.qx_val('select private.my_role()::text')
      || '/' || pg_temp.qx_val('select public.my_role()::text')
      || ' perfil=' || pg_temp.qx_val(format('select count(*) from public.profiles where id = %L', v_c))
      || ' upload=' || pg_temp.qx_upload(p_z, v_c);
  -- outra sessão qualquer (ex.: s_c2, ou uma sessão inexistente): o mesmo código
  perform pg_temp.qx_act(v_c, gen_random_uuid(), 120);
  v_t := v_t || ' outra_sessao=' || pg_temp.qx_code('select guard.pre_request()');
  reset role;
  v_t := v_t || ' obj_depois=' || (select count(*) from storage.objects where split_part(name, '/', 1) = v_c::text);
  v_out := v_out || pg_temp.qx_chk('X01', 'C (token antigo)', 'depois do apagamento o token ainda válido é recusado com account_deleted (também nas RPCs da carência), o perfil apagado não tem papel nem se lê, e não carrega ficheiros (nada novo fica depois da verificação)',
    'api=account_deleted estado=account_deleted cancelar=account_deleted papel=null/null perfil=0 upload=erro outra_sessao=account_deleted obj_depois=0', v_t);

  -- ---------------------------------------------------------------------------
  -- X11. Reforço sem o pré-pedido (se a ligação db_pre_request alguma vez
  --      faltar): RLS e RPCs diretas com o token antigo de C. Formato
  --      visível/total (total = como postgres, para não passar em vazio).
  -- ---------------------------------------------------------------------------
  reset role;
  v_t := format('apag=%%s/%s audit=%%s/%s req_audit=%%s/%s aceit=%%s/%s',
                (select count(*) from public.account_deletions where client_id = v_c),
                (select count(*) from public.consent_audit where client_id = v_c),
                (select count(*) from public.request_audit where client_id = v_c),
                (select count(*) from public.privacy_notice_acceptances where user_id = v_c));
  perform pg_temp.qx_act(v_c, s_c, 120, 'authenticated', v_now - 60);
  v_t := format(v_t,
                pg_temp.qx_val('select count(*) from public.account_deletions'),
                pg_temp.qx_val('select count(*) from public.consent_audit'),
                pg_temp.qx_val('select count(*) from public.request_audit'),
                pg_temp.qx_val('select count(*) from public.privacy_notice_acceptances'));
  v_t := v_t || ' nome=' || pg_temp.qx_val(format(
           'with u as (update public.profiles set full_name = %L where id = %L returning 1) select count(*) from u',
           v_name_c, v_c))
      || ' rpc_estado=' || pg_temp.qx_code('select * from public.get_my_account_deletion()')
      || ' rpc_cancelar=' || pg_temp.qx_code('select * from public.cancel_account_deletion()')
      || ' rpc_pedir=' || pg_temp.qx_code(format(
           'select * from public.request_account_deletion(%L, ''APAGAR'', %L)', gen_random_uuid(), v_cv))
      || ' storage_ler=' || pg_temp.qx_val(format(
           'select count(*) from storage.objects where bucket_id = ''request-files'' and name like %L', v_c::text || '/%'));
  perform pg_temp.qx_act(v_ma);
  v_t := v_t || ' concessao_nova=' || pg_temp.qx_code(format(
           'insert into public.consent_grants (client_id, office_id, status, consent_version, created_by) values (%L, %L, ''pendente'', %L, %L)',
           v_c, v_a, v_ver, v_ma));
  reset role;
  v_t := v_t || ' grants=' || (select count(*) from public.consent_grants where client_id = v_c);
  v_out := v_out || pg_temp.qx_chk('X11', 'C (token antigo), MA', 'reforço sem o pré-pedido: a conta apagada não lê o que se conserva, não muda o nome, não chama as RPCs da carência; o escritório não lhe cria uma concessão nova',
    'apag=0/1 audit=0/3 req_audit=0/2 aceit=0/1 nome=0 rpc_estado=42501 rpc_cancelar=42501 rpc_pedir=42501 storage_ler=0 concessao_nova=23514 grants=0', v_t);
  -- limpar o objeto do X01 antes do varrimento (o varrimento mede o apagamento, não o X01)
  perform pg_temp.qx_rm_objects(v_c);

  -- ---------------------------------------------------------------------------
  -- X06. Varrimento: o email e o nome de C em qualquer coluna de texto ou json
  --      (public, private, auth, storage, net, cron)
  -- ---------------------------------------------------------------------------
  reset role;
  v_tot := 0;
  v_t := '';
  for v_col in
    select n.nspname, c.relname, a.attname
    from pg_attribute a
    join pg_class c on c.oid = a.attrelid
    join pg_namespace n on n.oid = c.relnamespace
    where c.relkind in ('r', 'p')
      and n.nspname in ('public', 'private', 'auth', 'storage', 'net', 'cron')
      and a.attnum > 0 and not a.attisdropped
      and a.atttypid in ('text'::regtype, 'varchar'::regtype, 'jsonb'::regtype, 'json'::regtype, 'bpchar'::regtype)
  loop
    begin
      execute format('select count(*) from %I.%I t where t.%I::text ilike %L or t.%I::text ilike %L',
                     v_col.nspname, v_col.relname, v_col.attname, '%' || v_email_c || '%',
                     v_col.attname, '%' || v_name_c || '%')
        into v_n;
    exception when others then
      v_n := 0;
    end;
    if v_n > 0 then
      v_tot := v_tot + v_n;
      v_t := v_t || format('%s.%s.%s=%s;', v_col.nspname, v_col.relname, v_col.attname, v_n);
    end if;
  end loop;
  v_out := v_out || pg_temp.qx_chk('X06', 'servidor', 'depois do apagamento, o email e o nome do cliente não aparecem em nenhuma coluna de texto/json (public, private, auth, storage, net, cron)',
    '0 ', v_tot || ' ' || v_t);

  -- ---------------------------------------------------------------------------
  -- X07. Pedidos à função de servidor postos na fila do pg_net nesta
  --      transação: só { action: run }, sem dados pessoais
  -- ---------------------------------------------------------------------------
  select count(*), count(*) filter (where convert_from(q.body, 'utf8') ilike '%' || v_tag || '%'
                                     or convert_from(q.body, 'utf8') not like '%"action"%"run"%')
    into v_n, v_tot
  from net.http_request_queue q where q.id > v_q0;
  v_out := v_out || pg_temp.qx_chk('X07', 'servidor', 'chamadas à função (pg_net): só {"action":"run"}, nada pessoal',
    'fila>0 pessoais=0', format('fila>%s pessoais=%s', case when v_n > 0 then 0 else -1 end, v_tot));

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
    message = format(E'QA 007a extra: %s PASS, %s FAIL, %s RISCO (de %s linhas). Erro propositado: ROLLBACK feito, nada ficou gravado.\n%s',
                     v_pass, v_fail, v_risk, cardinality(v_out), array_to_string(v_out, E'\n'));
end
$qa$;
