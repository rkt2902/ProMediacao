-- =============================================================================
-- Migração 20261205120000_006a2_qa_fixes
-- Objetivo : feature 006a, correções de servidor pedidas pelo QA e aprovadas
--            pelo Henrique a 05/12 (docs/decisions.md, linha de 2026-12-05;
--            docs/features/006-pedido-publico/05-qa.md, "Riscos" R1, R3, R4).
--            R1  exclusão P3 FIXADA NA PUBLICAÇÃO (deixa de ser dinâmica);
--            R3  uma concessão PENDENTE no momento da publicação também exclui;
--            R4  o registo aberto deixa de criar o perfil e a aceitação do aviso
--                antes do clique no link: ficam pendentes (só servidor) e são
--                criados no início de sessão seguinte, no próprio Postgres.
--            (R6 é só código da função register-client.)
-- Data     : 2026-12-05
-- Estado   : NÃO APLICADA (o lead aplica no gate 3 pela API de gestão, depois
--            de mostrar este resumo ao Henrique; atualizar esta linha depois).
--            Aplicar DEPOIS da 20261204130000_006a1b_register e publicar a
--            função register-client NOVA logo a seguir (a antiga chama
--            register_client_account, que esta migração remove; hoje o registo
--            está fechado ao vivo, R5, por isso não há janela com efeito).
-- Testes   : supabase/tests/006a_isolation_matrix.sql (P3, P3b, P3c),
--            supabase/tests/006a_qa_extra.sql (K01, K02 passam a PASS; E11 a
--            E15 e G01 a G06 para o registo pendente e o 1.º início de sessão),
--            supabase/tests/006a_register_check.mjs (fluxo e IP /64).
--
-- =============================================================================
-- RESUMO PARA O HENRIQUE
-- =============================================================================
--  * Pedido público: no momento em que o cliente publica, fica gravada a lista
--    dos escritórios que já o conhecem (acesso dado OU convite por responder).
--    Esses nunca veem o pedido. Os outros veem-no até fechar, mesmo que o
--    cliente lhes dê acesso entretanto (o pedido já não "desaparece" e não
--    denuncia quem é o cliente). Quem estava excluído continua excluído.
--  * Registo aberto: o formulário passa a guardar só um "registo pendente"
--    (nome e versão do aviso), invisível para a app. O perfil de cliente e a
--    aceitação do aviso só nascem quando a pessoa entra pelo link do email.
--    Se não entrar em 24 h, o pendente caduca e nada fica criado (fica só o
--    utilizador do Auth sem perfil, que não dá acesso a nada; ver RISCOS).
--  * Nada destrutivo para dados: 0 linhas apagadas ou alteradas, exceto o
--    preenchimento da coluna nova nos pedidos públicos (hoje 0 ao vivo).
--    Remove UMA função (register_client_account, só da service role, usada
--    só pela versão antiga da função register-client).
--
-- =============================================================================
-- CONTRATO
-- =============================================================================
-- Para a app (flutter-dev): NADA MUDA nas RPCs nem nas colunas lidas.
--  * Mediador: get_public_request_summary / list_public_requests /
--    office_public_request_count seguem a regra nova (o contrato da 006a diz
--    "cliente com acesso dado entretanto" em 0 linhas: deixa de acontecer; um
--    escritório só deixa de ver por fecho, cancelamento, adesão, ou por estar
--    excluído desde a publicação).
--  * privacy_notice_acceptances ganha confirmed_at (timestamptz, null nas
--    linhas anteriores a esta migração): quando a pessoa entrou pelo link.
--    accepted_at continua a ser quando aceitou o aviso no formulário.
--  * 1.º início de sessão de quem se registou: o perfil já existe quando a
--    app o lê (é criado na mesma transação do Auth que emite a sessão). A app
--    não precisa de mudar. Sem registo pendente (expirado) a app continua a
--    ver "sem perfil" e termina a sessão, como hoje.
--
-- Só para a service role (função register-client); EXECUTE revogado a
-- public, anon e authenticated:
--  * register_client_pending(p_email text, p_full_name text,
--                            p_notice_version text)
--      -> setof (outcome text, user_id uuid)   (1 linha)
--      Procura o utilizador do Auth e o perfil PELO EMAIL (nunca recebe ids).
--      Grava/atualiza o registo pendente (nome, versão aceite, data do registo,
--      caduca em 24 h). Nunca cria perfis nem aceitações.
--      outcome:
--        'pending'    utilizador do Auth sem perfil: pendente gravado; enviar
--                     o link a user_id
--        'existing'   cliente que já existe: pendente gravado (no próximo
--                     início de sessão só grava a aceitação; o perfil não muda)
--        'no_user'    não há utilizador do Auth com este email: a função cria-o
--                     (createUser, email confirmado) e chama de novo
--        'not_client' email de mediador ou admin: nada escrito
--        'conflict'   o email pertence a um perfil ligado a outro utilizador
--                     do Auth (ou o utilizador do Auth tem perfil com outro
--                     email): nada escrito
--      user_id só em 'pending' e 'existing'.
--      Erros: invalid_input 22023 (nulos, nome 1-200 com < >, email 3-320);
--      notice_outdated 23514 (details = versão em vigor); notice_unavailable
--      55000.
--  * claim_register_slot: sem mudanças.
--  * REMOVIDA: register_client_account(uuid, text, text, text).
--
-- Interno (sem EXECUTE para ninguém da app):
--  * Trigger auth_users_complete_registration (AFTER UPDATE OF
--    last_sign_in_at ON auth.users): quando o Auth regista um início de
--    sessão e há um registo pendente válido (< 24 h) com o email confirmado,
--    consome o pendente e, numa subtransação: cria o perfil 'cliente' (nome
--    do registo, email do Auth) se não existir, e grava a aceitação
--    (accepted_at = data do registo, confirmed_at = agora). Perfil de
--    mediador ou admin: nada. Nunca bloqueia o início de sessão (qualquer erro
--    = WARNING com o SQLSTATE e mais nada).
--
-- =============================================================================
-- Notas de desenho
-- =============================================================================
--  * Estado lido ao vivo a 05/12 (só leitura, Postgres 17.12): 006a e 1b
--    aplicadas; public_requests sem excluded_office_ids, 0 linhas;
--    privacy_notice_acceptances 0 linhas; nenhum trigger em auth.users;
--    nenhum utilizador do Auth sem perfil; postgres com TRIGGER e REFERENCES
--    em auth.users e BYPASSRLS; supabase_auth_admin SEM USAGE em private.
--  * R1/R3: coluna public_requests.excluded_office_ids (uuid[], NOT NULL),
--    preenchida por um trigger BEFORE INSERT a partir de consent_grants
--    (status 'ativa' ou 'pendente') no instante da publicação, seja quem for
--    que insira (a RPC publish_public_request não muda). O valor enviado é
--    sempre substituído. Imutável depois (trigger de guarda da 006a
--    alargado). private.pr_office_sees deixa de olhar para as concessões de
--    agora. Recusada e retirada NÃO excluem (decisão: o cliente afastou-se).
--    Backfill dos pedidos existentes com o estado atual (ativa + pendente).
--    006b: a escolha de uma oferta cria a concessão ativa depois da
--    publicação; o escritório escolhido continua a passar a regra P3 e quem
--    o tira da lista é o estado do pedido (escolhido não é "aberto").
--  * R4: 001 cria perfis só com service role e "sem trigger em auth.users de
--    propósito, porque confiar em raw_user_meta_data deixaria qualquer pessoa
--    autoatribuir o papel admin". Este trigger NÃO lê metadados: lê uma
--    tabela em private escrita só por register_client_pending (service role),
--    e o papel é sempre 'cliente'. Um perfil que já existe nunca muda.
--  * Porque um trigger e não uma RPC chamada pela app no 1.º login: a app
--    lê profiles logo a seguir à sessão e termina a sessão sem perfil; o
--    trigger cria o perfil na transação do Auth, antes de a app ter a sessão,
--    sem mudar a app. GoTrue atualiza last_sign_in_at ao emitir a sessão
--    (link mágico, PKCE, palavra-passe); o trigger corre como o dono
--    (SECURITY DEFINER, search_path vazio), por isso não precisa de dar
--    USAGE em private ao supabase_auth_admin.
--  * Data da aceitação: accepted_at = data do REGISTO (é quando a pessoa viu
--    aquela versão do aviso e a aceitou; a versão gravada é a que viu, mesmo
--    que entretanto haja outra). confirmed_at = 1.º início de sessão (prova
--    de que quem aceitou controla o email). Com as duas, a prova fica
--    completa: o quê (versão), quando (registo) e quem (link).
--  * O utilizador do Auth continua a ser criado no registo (email confirmado):
--    o link mágico do Auth precisa dele, e um utilizador por confirmar
--    receberia o email de "confirmar registo" em vez do link. Sem perfil não
--    tem acesso a nada (todas as RPCs pedem papel; a app termina a sessão).
--  * Validada a 05/12 num Postgres 16 local descartável (cópia da base local
--    da QA com 001 a 1b, corpos das funções iguais ao vivo por md5; stub de
--    auth): esta migração duas vezes sem erro; backfill de um pedido com
--    concessões ativa, pendente e retirada = {ativa, pendente}; o trigger
--    corre com o papel supabase_auth_admin SEM USAGE em private (perfil e
--    aceitação criados); apagar o utilizador do Auth apaga o pendente;
--    006a_isolation_matrix 42/0, 006a_qa_extra 29 PASS / 0 FAIL / 1 RISCO
--    (K03), regressões 001 66/0/1 RISCO, 001de 15, 002 35, 002b 13, 003b 11,
--    003c 15, 004a 61, 004a2 17, 005a 38, 005a extra 12 (0 FAIL); 003 com os
--    mesmos 2 FAIL do stub de storage local antes e depois (AD01, X01).
--    NÃO foi aplicada no projeto Supabase.
--  * Idempotente e numa só transação.
-- =============================================================================

begin;

-- -----------------------------------------------------------------------------
-- 1. R1/R3: exclusão P3 fixada na publicação
-- -----------------------------------------------------------------------------
alter table public.public_requests add column if not exists excluded_office_ids uuid[];
comment on column public.public_requests.excluded_office_ids is
  '006a2: escritórios com concessão ativa ou pendente do cliente no instante da publicação. Nunca veem o pedido. Fixado no INSERT (trigger), imutável.';

-- Backfill com o estado atual (só linhas ainda sem valor; o trigger de guarda
-- da 006a ainda não inclui esta coluna)
update public.public_requests r
   set excluded_office_ids = coalesce(
         (select array_agg(distinct g.office_id order by g.office_id)
          from public.consent_grants g
          where g.client_id = r.client_id and g.status in ('ativa', 'pendente')),
         '{}')
 where r.excluded_office_ids is null;

alter table public.public_requests alter column excluded_office_ids set not null;

-- Trigger BEFORE INSERT: o servidor calcula sempre a lista (ignora o valor enviado)
create or replace function public.trg_public_requests_exclusions()
returns trigger
language plpgsql set search_path = ''
as $$
begin
  new.excluded_office_ids := coalesce(
    (select array_agg(distinct g.office_id order by g.office_id)
     from public.consent_grants g
     where g.client_id = new.client_id and g.status in ('ativa', 'pendente')),
    '{}');
  return new;
end;
$$;
drop trigger if exists public_requests_exclusions on public.public_requests;
create trigger public_requests_exclusions
  before insert on public.public_requests
  for each row execute function public.trg_public_requests_exclusions();

-- Guarda da 006a + excluded_office_ids na lista de imutáveis
create or replace function public.trg_public_requests_guard()
returns trigger
language plpgsql set search_path = ''
as $$
begin
  if tg_op = 'DELETE' then
    raise exception 'O pedido público não se apaga' using errcode = '42501';
  end if;
  if (new.id, new.ref, new.client_id, new.type_code, new.district, new.answers, new.summary,
      new.simplified, new.consent_version, new.idempotency_key, new.fingerprint,
      new.published_at, new.open_until, new.excluded_office_ids)
     is distinct from
     (old.id, old.ref, old.client_id, old.type_code, old.district, old.answers, old.summary,
      old.simplified, old.consent_version, old.idempotency_key, old.fingerprint,
      old.published_at, old.open_until, old.excluded_office_ids) then
    raise exception 'O pedido público publicado não muda' using errcode = '42501';
  end if;
  if old.cancelled_at is not null and new.cancelled_at is distinct from old.cancelled_at then
    raise exception 'O cancelamento não se altera' using errcode = '42501';
  end if;
  return new;
end;
$$;

-- Regra única (lista, resumo, contagem e notificação): igual à 006a, exceto P3
create or replace function private.pr_office_sees(p_office uuid, p public.public_requests)
returns boolean
language sql stable set search_path = ''
as $$
  select p_office is not null
     and private.pr_is_open(private.pr_status(p))
     and exists (
       select 1 from public.public_request_office_settings s
       where s.office_id = p_office
         and s.enabled
         and s.suspended_at is null
         and p.type_code = any (s.type_codes)
         and p.district = any (s.districts)
     )
     -- P3 (006a2): excluídos na publicação (concessão ativa ou pendente nesse
     -- instante). Fixo: quem ganha acesso depois continua a ver até fechar.
     and not (p_office = any (p.excluded_office_ids));
     -- 006b: bloqueio. Aqui entra "and not exists (bloqueio do cliente por p_office)".
$$;

revoke execute on function public.trg_public_requests_exclusions() from public, anon, authenticated;
revoke execute on function private.pr_office_sees(uuid, public.public_requests) from public, anon, authenticated;

-- -----------------------------------------------------------------------------
-- 2. R4: registo pendente até ao início de sessão pelo link
-- -----------------------------------------------------------------------------
alter table public.privacy_notice_acceptances add column if not exists confirmed_at timestamptz;
comment on column public.privacy_notice_acceptances.confirmed_at is
  '006a2: início de sessão pelo link que confirmou quem aceitou (null = linha anterior à 006a2). accepted_at = quando aceitou no formulário.';

create table if not exists private.pending_registrations (
  user_id         uuid primary key references auth.users (id) on delete cascade,
  full_name       text not null check (char_length(full_name) between 1 and 200
                                       and full_name = btrim(full_name) and full_name !~ '[<>]'),
  notice_kind     text not null default 'aviso_privacidade' check (notice_kind = 'aviso_privacidade'),
  notice_version  text not null,
  registered_at   timestamptz not null default now(),
  expires_at      timestamptz not null,
  foreign key (notice_kind, notice_version)
    references public.public_request_texts (kind, version) on delete restrict,
  check (expires_at > registered_at)
);
create index if not exists pending_registrations_expires_idx on private.pending_registrations (expires_at);
comment on table private.pending_registrations is
  '006a2: registo aberto à espera do início de sessão pelo link (nome e versão do aviso aceite). Só register_client_pending escreve; o trigger em auth.users consome. Caduca em 24 h.';

alter table private.pending_registrations enable row level security;
revoke all on private.pending_registrations from public, anon, authenticated, service_role;
-- RLS sem políticas: só o dono (funções SECURITY DEFINER) lê e escreve.

-- 2.1 Registo pendente (só service role)
create or replace function public.register_client_pending(p_email text, p_full_name text, p_notice_version text)
returns table (outcome text, user_id uuid)
language plpgsql volatile security definer set search_path = ''
as $$
#variable_conflict use_column
declare
  v_email     text := lower(btrim(p_email));
  v_name      text := btrim(p_full_name);
  v_current   text;
  v_auth      uuid;
  v_prof      public.profiles;
  v_prof_auth public.profiles;
begin
  if v_email is null or v_name is null or p_notice_version is null
     or char_length(v_name) not between 1 and 200 or v_name ~ '[<>]'
     or char_length(v_email) not between 3 and 320 then
    raise exception 'invalid_input' using errcode = '22023';
  end if;

  v_current := private.pr_text_version('aviso_privacidade');
  if v_current is null then
    raise exception 'notice_unavailable' using errcode = '55000';
  end if;
  if p_notice_version is distinct from v_current then
    raise exception 'notice_outdated' using errcode = '23514', detail = v_current;
  end if;

  -- Pedidos simultâneos para o mesmo email em fila
  perform pg_advisory_xact_lock(hashtextextended('register_client:' || v_email, 0));

  -- Limpeza oportunista dos pendentes caducados
  delete from private.pending_registrations pr where pr.expires_at < now();

  select u.id into v_auth from auth.users u
  where lower(u.email) = v_email and u.deleted_at is null
  order by u.created_at, u.id
  limit 1;

  select * into v_prof from public.profiles p where lower(p.email) = v_email;
  if found then
    if v_prof.role <> 'cliente' then
      return query select 'not_client'::text, null::uuid;
      return;
    end if;
    if v_auth is distinct from v_prof.id then
      return query select 'conflict'::text, null::uuid;
      return;
    end if;
  elsif v_auth is null then
    return query select 'no_user'::text, null::uuid;
    return;
  else
    select * into v_prof_auth from public.profiles p where p.id = v_auth;
    if found then
      return query select case when v_prof_auth.role <> 'cliente' then 'not_client' else 'conflict' end, null::uuid;
      return;
    end if;
  end if;

  insert into private.pending_registrations as pr (user_id, full_name, notice_version, registered_at, expires_at)
  values (v_auth, v_name, v_current, now(), now() + interval '24 hours')
  on conflict on constraint pending_registrations_pkey do update
    set full_name = excluded.full_name,
        notice_version = excluded.notice_version,
        registered_at = excluded.registered_at,
        expires_at = excluded.expires_at;

  return query select case when v_prof.id is not null then 'existing' else 'pending' end, v_auth;
end;
$$;

revoke execute on function public.register_client_pending(text, text, text) from public, anon, authenticated;
grant execute on function public.register_client_pending(text, text, text) to service_role;

-- 2.2 A função antiga (criava perfil e aceitação antes do clique) sai
drop function if exists public.register_client_account(uuid, text, text, text);

-- 2.3 Início de sessão: consome o pendente, cria o perfil cliente e a aceitação
create or replace function private.trg_auth_complete_registration()
returns trigger
language plpgsql security definer set search_path = ''
as $$
declare
  v_p     private.pending_registrations;
  v_role  public.app_role;
begin
  begin
    if new.email_confirmed_at is null or new.email is null then
      return null;
    end if;
    delete from private.pending_registrations pr where pr.user_id = new.id returning * into v_p;
    if v_p.user_id is null or v_p.expires_at < now() then
      return null;
    end if;

    select p.role into v_role from public.profiles p where p.id = new.id for update;
    if v_role is null then
      insert into public.profiles (id, role, full_name, email)
      values (new.id, 'cliente', v_p.full_name, lower(new.email));
    elsif v_role <> 'cliente' then
      return null;   -- mediador ou admin: nada
    end if;

    insert into public.privacy_notice_acceptances (user_id, notice_kind, notice_version, source, accepted_at, confirmed_at)
    values (new.id, v_p.notice_kind, v_p.notice_version, 'registo', v_p.registered_at, now());
  exception when others then
    -- Nunca bloquear o início de sessão. Sem dados pessoais no registo.
    raise warning 'complete_registration_failed %', sqlstate;
  end;
  return null;
end;
$$;
revoke execute on function private.trg_auth_complete_registration() from public, anon, authenticated;

drop trigger if exists auth_users_complete_registration on auth.users;
create trigger auth_users_complete_registration
  after update of last_sign_in_at on auth.users
  for each row
  when (new.last_sign_in_at is not null and new.last_sign_in_at is distinct from old.last_sign_in_at)
  execute function private.trg_auth_complete_registration();

commit;
