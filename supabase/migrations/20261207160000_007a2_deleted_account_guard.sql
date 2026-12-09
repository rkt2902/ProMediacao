-- =============================================================================
-- Migração 20261207160000_007a2_deleted_account_guard
-- Objetivo : correção do BUG-1 e do risco R1 do QA da 007a Apagar a conta
--            (docs/features/007-apagar-conta/05-qa.md), decisões do lead a
--            07/12:
--             - BUG-1: uma conta apagada (perfil com deleted_at) deixa de ter
--               papel e de passar no pré-pedido e no Storage (código
--               account_deleted), mesmo com um token de acesso ainda válido;
--             - R1 = B: em carência ou com um cancelamento posterior ao token,
--               o pré-pedido e o Storage exigem que a sessão do token ainda
--               exista em auth.sessions (código session_not_found).
-- Data     : 2026-12-07
-- Estado   : APLICADA a 2026-12-09 pelo lead (API de gestão) e verificada ao vivo.
--            o resumo ao Henrique; atualizar esta linha depois).
--            Aplicar DEPOIS da 20261207120000_007a_account_deletion. Não
--            depende da 006b4, nem ela desta.
-- Testes   : supabase/tests/007a_qa_extra.sql (esperado "QA 007a extra:
--            10 PASS, 0 FAIL, 1 RISCO (de 11 linhas)"; RISCO = X02, BUG-3) e
--            supabase/tests/007a_isolation_matrix.sql (35 PASS, 0 FAIL, sem
--            mudança). Os dois terminam em erro propositado = ROLLBACK.
--            Provados a 07/12 ao vivo, com o corpo desta migração dentro da
--            mesma transação desfeita (nada ficou aplicado).
--
-- =============================================================================
-- RESUMO PARA O HENRIQUE
-- =============================================================================
--  * Fecha a porta que o QA encontrou: depois de uma conta ser apagada, a app
--    que ainda estava aberta nesse telemóvel tinha até 1 hora em que o token
--    antigo continuava a funcionar e conseguia carregar ficheiros novos. Agora
--    qualquer pedido dessa conta é recusado ("conta apagada") e nada novo fica
--    guardado com o id dela.
--  * Sessões terminadas deixam de valer logo, em vez de "até expirar": quando
--    uma conta está em apagamento, ou acabou de cancelar, um telemóvel cuja
--    sessão foi terminada (por exemplo o de um intruso) é recusado em vez de
--    ainda conseguir cancelar o apagamento ou usar a conta durante 1 hora.
--  * As contas normais não mudam nada e não ficam mais lentas: a verificação
--    das sessões só corre para contas em apagamento ou acabadas de cancelar.
--  * Reforço por baixo (se o filtro geral alguma vez falhar): uma conta
--    apagada não tem papel, não lê o seu perfil anonimizado nem os registos
--    conservados, não muda o nome, e um escritório já não consegue pedir uma
--    concessão nova a uma conta apagada.
--  * NADA DESTRUTIVO: 0 tabelas, 0 colunas e 0 linhas apagadas ou alteradas.
--    6 funções existentes recriadas com o mesmo nome, os mesmos parâmetros e
--    as mesmas permissões; 3 funções internas novas (sem acesso para
--    anónimos); 6 regras de leitura/escrita (RLS) existentes apertadas.
--
-- =============================================================================
-- CONTRATO PARA A APP (BUG-2; acrescenta ao item 5 do contrato da 007a)
-- =============================================================================
--  A API de dados (tabelas e RPCs) pode recusar QUALQUER pedido com HTTP 403 e
--  corpo {"code": <código>, "message": <código>, "details": null, "hint": null}
--  (PostgrestException.code == PostgrestException.message == <código>), com
--  um destes três códigos:
--
--   account_deletion_pending  (já existia) conta em carência e sessão viva.
--       Só passam rpc/get_my_account_deletion, rpc/cancel_account_deletion e
--       rpc/request_account_deletion. A app vai para o ecrã da carência.
--
--   account_deleted           (NOVO) a conta foi apagada (o apagamento final
--       já correu) e o token de acesso ainda não expirou. Recusa TUDO,
--       incluindo as 3 RPCs da carência. A app: termina a sessão local
--       (signOut com scope local; o refresh também já não funciona porque o
--       utilizador de Auth não existe), mostra o ecrã 5 "Conta apagada" e NÃO
--       limpa a data guardada neste navegador (BUG-2).
--
--   session_not_found         (NOVO) a sessão deste token foi terminada
--       (noutro aparelho no pedido de apagamento, ou todas pelo link de
--       cancelar) e a conta está em carência, ou cancelou o apagamento depois
--       de este token ter sido emitido. Recusa TUDO, incluindo as 3 RPCs da
--       carência. A app: termina a sessão local e vai para Entrar (sem aviso
--       de erro; o mesmo que quando o refresh falha). Entrar de novo cria uma
--       sessão nova, que passa (e, em carência, leva ao ecrã da carência).
--       Nunca aparece a uma conta sem pedido de apagamento.
--
--  Storage (carregar, ler, apagar objetos): nos mesmos três casos é recusado
--  pela regra RESTRICTIVE (o Storage responde 400/403 "new row violates
--  row-level security policy" ou 0 objetos), sem código próprio; a app
--  descobre o motivo no pedido seguinte à API de dados.
--
--  Ordem: account_deleted > session_not_found > account_deletion_pending.
--  Sem RPCs novas, sem colunas, nenhuma assinatura muda.
--
-- =============================================================================
-- NOTAS DE DESENHO
-- =============================================================================
--  * Estado lido ao vivo a 07/12 (API de gestão, só leitura): a 007a aplicada
--    tal como o ficheiro; guard.pre_request só recusava status 'pendente';
--    private.my_role() lia o papel sem olhar para deleted_at; o perfil
--    anonimizado fica com role 'cliente'.
--  * private.account_guard_state() decide o estado de quem chama: 'ok',
--    'pending', 'deleted' ou 'session_not_found'. Custo para uma conta
--    normal: a MESMA leitura de antes (account_deletions pelo índice
--    account_deletions_client_idx, 0 linhas) e acaba aí; nem o perfil nem
--    auth.sessions são lidos. Isto apoia-se num invariante da 007a: o
--    deleted_at do perfil só é escrito por erase_account (o trigger
--    profiles_integrity recusa-o fora do contexto de apagamento), que exige
--    uma linha em account_deletions. Por reforço, my_role(), is_client() e as
--    regras abaixo olham para o próprio deleted_at.
--  * "Acabada de cancelar" = existe um pedido cancelado com cancelled_at igual
--    ou posterior à emissão do token (claim iat, em segundos; sem iat conta
--    como antigo). Tokens emitidos depois do cancelamento (refresh de uma
--    sessão viva, ou entrada nova) passam sem ler auth.sessions. Como os
--    tokens expiram (1 h, sem mudança), a verificação extingue-se sozinha.
--  * Sessão viva = auth.sessions tem o session_id do JWT, do mesmo utilizador,
--    e not_after (se houver) ainda no futuro. Igual a private.session_auth_at
--    da 007a, que continua a servir só a reautenticação.
--  * Em carência a sessão viva é exigida também para as 3 RPCs permitidas:
--    um token de uma sessão terminada já não cancela o apagamento (R1).
--  * Pré-pedido: como na 007a, um erro inesperado na verificação deixa passar
--    com um aviso no registo (não derruba a API). O Storage, pelo contrário,
--    falha fechado (a regra dá erro). O reforço em RLS cobre o primeiro caso
--    para as contas apagadas.
--  * Reforço em RLS (defesa em profundidade, só PostgREST passa por aqui):
--      - private.my_role() e public.my_role(): nulo para conta apagada. Todas
--        as regras e RPCs comparam com "=" ou "is distinct from" (verificado
--        ao vivo), por isso nulo = sem acesso. Corta também o carregamento
--        (private.client_can_upload exige o papel 'cliente').
--      - private.is_client() e o trigger de concessões: uma conta apagada não
--        é cliente (um escritório não cria concessões novas para ela).
--      - profiles_select_own / profiles_update_own: só perfis não apagados
--        (sem custo: coluna da própria linha).
--      - account_deletions, consent_audit, request_audit e
--        privacy_notice_acceptances (as linhas que sobrevivem ao apagamento):
--        a leitura do próprio exige "não apagado" (uma leitura por chave
--        primária do perfil, uma vez por consulta, só nestas 4 tabelas).
--      - As restantes tabelas do cliente ficam vazias no apagamento e as RPCs
--        que criam linhas para quem chama exigem o papel 'cliente'.
--  * Funções de servidor: as que usam o token do utilizador passam pelo
--    pré-pedido; as que validam o utilizador no Auth (getUser) falham para uma
--    conta apagada (auth.users já não existe). Não alteradas aqui.
-- =============================================================================

begin;

-- -----------------------------------------------------------------------------
-- 1. Papel: uma conta apagada não tem papel
-- -----------------------------------------------------------------------------
create or replace function private.my_role()
returns public.app_role
language sql stable security definer set search_path = ''
as $$
  select p.role from public.profiles p where p.id = auth.uid() and p.deleted_at is null;
$$;

create or replace function public.my_role()
returns public.app_role
language sql stable set search_path = ''
as $$
  select p.role from public.profiles p where p.id = auth.uid() and p.deleted_at is null;
$$;

create or replace function private.is_client(p_user uuid)
returns boolean
language sql stable security definer set search_path = ''
as $$
  select exists (select 1 from public.profiles p
                 where p.id = p_user and p.role = 'cliente' and p.deleted_at is null);
$$;

-- Igual à definição ao vivo, mais "e.deleted_at is null" na primeira verificação
create or replace function public.trg_consent_grants_before_insert()
returns trigger
language plpgsql security definer set search_path = ''
as $$
begin
  if not exists (select 1 from public.profiles p
                 where p.id = new.client_id and p.role = 'cliente' and p.deleted_at is null) then
    raise exception 'A concessão tem de ser de um cliente' using errcode = '23514';
  end if;
  new.created_by := coalesce(new.created_by, auth.uid());
  new.created_at := now();
  new.updated_at := now();
  new.accepted_at := case when new.status = 'ativa' then now() else null end;
  new.declined_at := null;
  new.withdrawn_at := null;
  if new.status not in ('pendente', 'ativa') then
    raise exception 'Uma concessão nasce pendente (mediador) ou ativa (cliente a voltar a aceitar)' using errcode = '23514';
  end if;
  return new;
end;
$$;

-- A conta de quem chama foi apagada? (regras RLS das linhas conservadas)
create or replace function private.my_account_deleted()
returns boolean
language sql stable security definer set search_path = ''
as $$
  select exists (select 1 from public.profiles p
                 where p.id = auth.uid() and p.deleted_at is not null);
$$;

-- -----------------------------------------------------------------------------
-- 2. Estado de acesso de quem chama (pré-pedido e Storage)
-- -----------------------------------------------------------------------------
-- A sessão do JWT ainda existe? (terminar sessões apaga a linha em auth.sessions)
create or replace function private.jwt_session_alive()
returns boolean
language plpgsql stable security definer set search_path = ''
as $$
declare
  v_uid uuid := auth.uid();
  v_sid text := auth.jwt() ->> 'session_id';
begin
  if v_uid is null or v_sid is null
     or v_sid !~ '^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$' then
    return false;
  end if;
  return exists (select 1 from auth.sessions s
                 where s.id = v_sid::uuid and s.user_id = v_uid
                   and (s.not_after is null or s.not_after > now()));
end;
$$;

-- 'ok' | 'pending' | 'deleted' | 'session_not_found'
create or replace function private.account_guard_state()
returns text
language plpgsql stable security definer set search_path = ''
as $$
declare
  v_uid       uuid := auth.uid();
  v_rows      bigint;
  v_pending   boolean;
  v_done      boolean;
  v_cancelled timestamptz;
  v_iat       text;
begin
  if v_uid is null then
    return 'ok';  -- anónimo e service role
  end if;
  -- A mesma leitura de antes (índice por client_id). Conta normal: 0 linhas, acaba aqui.
  select count(*), coalesce(bool_or(d.status = 'pendente'), false),
         coalesce(bool_or(d.status = 'concluido'), false),
         max(d.cancelled_at) filter (where d.status = 'cancelado')
    into v_rows, v_pending, v_done, v_cancelled
  from public.account_deletions d
  where d.client_id = v_uid;
  if v_rows = 0 then
    return 'ok';
  end if;
  if v_done or exists (select 1 from public.profiles p where p.id = v_uid and p.deleted_at is not null) then
    return 'deleted';
  end if;
  if not v_pending then
    if v_cancelled is null then
      return 'ok';
    end if;
    v_iat := auth.jwt() ->> 'iat';
    if v_iat ~ '^[0-9]{1,12}$' and to_timestamp(v_iat::bigint) > v_cancelled then
      return 'ok';  -- token emitido depois do cancelamento
    end if;
  end if;
  -- Em carência, ou token anterior a um cancelamento: só com a sessão viva
  if not private.jwt_session_alive() then
    return 'session_not_found';
  end if;
  return case when v_pending then 'pending' else 'ok' end;
end;
$$;

-- Storage (regra RESTRICTIVE account_deletion_block, sem mudança): bloqueia
-- em carência, conta apagada e sessão terminada
create or replace function private.account_deletion_blocked()
returns boolean
language sql stable security definer set search_path = ''
as $$
  select coalesce(private.account_guard_state() <> 'ok', true);
$$;

-- -----------------------------------------------------------------------------
-- 3. Pré-pedido da API de dados (pgrst.db_pre_request, sem mudança na ligação)
-- -----------------------------------------------------------------------------
create or replace function guard.pre_request()
returns void
language plpgsql volatile security definer set search_path = ''
as $$
declare
  v_state text;
  v_path  text;
  v_code  text;
begin
  begin
    v_state := private.account_guard_state();
  exception when others then
    -- Nunca derrubar a API por causa desta verificação (sem dados no registo)
    raise warning 'account_deletion_pre_request_error %', sqlstate;
    return;
  end;
  if v_state is null or v_state = 'ok' then
    return;
  end if;
  if v_state = 'pending' then
    v_path := regexp_replace(coalesce(current_setting('request.path', true), ''), '^/*(rest/v1/+)?', '');
    if v_path in ('rpc/get_my_account_deletion', 'rpc/cancel_account_deletion', 'rpc/request_account_deletion') then
      return;
    end if;
    v_code := 'account_deletion_pending';
  elsif v_state = 'deleted' then
    v_code := 'account_deleted';
  else
    v_code := 'session_not_found';
  end if;
  raise sqlstate 'PGRST' using
    message = json_build_object('code', v_code, 'message', v_code,
                                'details', null, 'hint', null)::text,
    detail = json_build_object('status', 403, 'headers', json_build_object())::text;
end;
$$;

-- -----------------------------------------------------------------------------
-- 4. RLS: as linhas que sobrevivem ao apagamento deixam de ser do "próprio"
-- -----------------------------------------------------------------------------
alter policy profiles_select_own on public.profiles
  using (id = auth.uid() and deleted_at is null);
alter policy profiles_update_own on public.profiles
  using (id = auth.uid() and deleted_at is null)
  with check (id = auth.uid() and deleted_at is null);
alter policy account_deletions_select_own on public.account_deletions
  using (client_id = (select auth.uid()) and not (select private.my_account_deleted()));
alter policy audit_select_client on public.consent_audit
  using (client_id = auth.uid() and not (select private.my_account_deleted()));
alter policy request_audit_select_client on public.request_audit
  using (client_id = auth.uid() and not (select private.my_account_deleted()));
alter policy privacy_notice_acceptances_select_own on public.privacy_notice_acceptances
  using (user_id = (select auth.uid()) and not (select private.my_account_deleted()));

-- -----------------------------------------------------------------------------
-- 5. Permissões (as recriadas mantêm as suas; as novas sem anon)
-- -----------------------------------------------------------------------------
-- Chamadas por regras RLS que correm como quem lê
revoke all on function private.my_account_deleted() from public, anon;
grant execute on function private.my_account_deleted() to authenticated, service_role;
-- Só chamadas por funções SECURITY DEFINER (correm como o dono)
revoke all on function private.jwt_session_alive() from public, anon, authenticated, service_role;
revoke all on function private.account_guard_state() from public, anon, authenticated, service_role;

notify pgrst, 'reload config';

commit;

-- =============================================================================
-- VERIFICAÇÃO AO VIVO (lead, depois de aplicar; só leitura)
-- =============================================================================
-- 1. Sem overloads; SECURITY DEFINER e search_path vazio; EXECUTE
--   select n.nspname, p.proname, pg_get_function_identity_arguments(p.oid) args, p.prosecdef, p.proconfig,
--          has_function_privilege('anon', p.oid, 'execute') anon,
--          has_function_privilege('authenticated', p.oid, 'execute') auth
--   from pg_proc p join pg_namespace n on n.oid = p.pronamespace
--   where (n.nspname, p.proname) in (('private','my_role'), ('public','my_role'), ('private','is_client'),
--          ('public','trg_consent_grants_before_insert'), ('private','my_account_deleted'),
--          ('private','jwt_session_alive'), ('private','account_guard_state'),
--          ('private','account_deletion_blocked'), ('guard','pre_request'))
--   order by 1, 2;
--     -- 9 linhas, uma por nome; proconfig {search_path=""} em todas; prosecdef true em
--     -- todas exceto public.my_role. anon = true SÓ em guard.pre_request (como antes).
--     -- auth = true em private.my_role, public.my_role, private.is_client,
--     -- private.my_account_deleted, private.account_deletion_blocked, guard.pre_request;
--     -- auth = false em public.trg_consent_grants_before_insert (como antes),
--     -- private.jwt_session_alive e private.account_guard_state.
-- 2. Corpo novo em vigor
--   select pg_get_functiondef('private.my_role'::regproc) ~ 'deleted_at is null';            -- true
--   select pg_get_functiondef('guard.pre_request'::regproc) ~ 'account_deleted';             -- true
--   select pg_get_functiondef('private.account_deletion_blocked'::regproc) ~ 'account_guard_state';  -- true
-- 3. Regras RLS apertadas
--   select tablename, policyname, qual, with_check from pg_policies
--   where schemaname = 'public' and policyname in ('profiles_select_own', 'profiles_update_own',
--     'account_deletions_select_own', 'audit_select_client', 'request_audit_select_client',
--     'privacy_notice_acceptances_select_own') order by 1, 2;
--     -- 6 linhas: profiles com "deleted_at IS NULL"; as outras 4 com "my_account_deleted"
--   select policyname, permissive, qual from pg_policies
--   where schemaname = 'storage' and policyname = 'account_deletion_block';   -- RESTRICTIVE, sem mudança
-- 4. Pré-pedido ainda ligado
--   select rolconfig from pg_roles where rolname = 'authenticator';   -- inclui pgrst.db_pre_request=guard.pre_request
-- 5. Ninguém está apagado e ativo (deve ser 0 sempre)
--   select count(*) from public.profiles p
--   where p.deleted_at is not null and exists (select 1 from auth.users u where u.id = p.id);   -- 0
-- 6. Testes (terminam em erro propositado = ROLLBACK):
--   supabase/tests/007a_isolation_matrix.sql  -> "QA 007a: 35 PASS, 0 FAIL (de 35 linhas)"
--   supabase/tests/007a_qa_extra.sql          -> "QA 007a extra: 10 PASS, 0 FAIL, 1 RISCO (de 11 linhas)"
-- =============================================================================
