-- =============================================================================
-- Migração 20261204130000_006a1b_register
-- Objetivo : feature 006a, tarefa 1b (registo aberto do cliente). Parte de
--            servidor da função `register-client`: texto do aviso de
--            privacidade do registo (rascunho), registo das aceitações
--            (versão + data, lido só pelo próprio cliente), contadores dos
--            limites de registo (5 por hora por IP, 3 links por hora por
--            email, só hashes) e a criação atómica do perfil `cliente` com a
--            aceitação, que nunca toca em mediadores nem admins.
-- Data     : 2026-12-04
-- Estado   : NÃO APLICADA (o lead aplica pela API de gestão depois de mostrar
--            o resumo ao Henrique; atualizar esta linha depois). Aplicar
--            DEPOIS da 20261204120000_006a_public_requests (usa
--            public_request_texts e private.pr_text_version).
-- Spec     : docs/features/006-pedido-publico/02-spec.md stories 1.1 a 1.4 e
--            7.1 (limites de registo); 005 stories 3.7 e 3.8 (Turnstile).
-- Função   : supabase/functions/register-client/ (contrato no index.ts e no
--            README de supabase/functions/).
--
-- =============================================================================
-- CONTRATO
-- =============================================================================
-- Para a app (flutter-dev)
--  * privacy_notice_acceptances: SELECT direto, só as linhas do próprio
--    utilizador (RLS user_id = auth.uid()). Colunas: id, user_id, notice_kind
--    ('aviso_privacidade'), notice_version, source ('registo'), accepted_at.
--    Mais nada: escrever é só pela função de servidor.
--  * O texto do aviso (sem sessão) lê-se pela função `register-client` com
--    { "action": "notice" }. Com sessão também aparece em
--    get_public_request_texts() (kind 'aviso_privacidade').
--
-- Só para a service role (função register-client); EXECUTE revogado a
-- public, anon e authenticated:
--  * claim_register_slot(p_bucket text, p_key_hash text) -> integer
--      p_bucket 'ip' (máx. 5 por hora) ou 'email' (máx. 3 por hora); limites
--      fixos aqui, não são parâmetro. p_key_hash = HMAC-SHA-256 em hex (64)
--      calculado na função (nunca o IP nem o email em claro).
--      0 = permitido e registado; > 0 = segundos até voltar a ser permitido
--      (a tentativa recusada fica registada com refused = true e NÃO conta
--      para a janela). Janela móvel de 1 h. Registos com mais de 1 dia são
--      apagados a cada chamada.
--      Erros: invalid_input 22023 (bucket desconhecido ou hash mal formado).
--  * register_client_account(p_user_id uuid, p_email text, p_full_name text,
--                            p_notice_version text) -> text
--      p_user_id é o utilizador do Auth que a FUNÇÃO acabou de criar ou
--      encontrou pelo email (nunca vem do cliente). Numa só transação:
--      confirma que o utilizador do Auth existe com este email, cria o perfil
--      com papel fixo 'cliente' se não existir (o nome só é usado aqui; um
--      perfil que já existe não muda) e grava a aceitação da versão.
--      -> 'created'    perfil novo de cliente + aceitação
--         'existing'   cliente que já existia + aceitação (nada mais muda)
--         'not_client' o perfil é de mediador ou admin: NADA é escrito
--         'conflict'   o email já pertence a outro perfil: nada é escrito
--      Erros: invalid_input 22023 (nulos, nome inválido, utilizador do Auth
--      inexistente ou com outro email); notice_outdated 23514 (versão
--      diferente da em vigor); notice_unavailable 55000 (nenhum aviso).
--
-- =============================================================================
-- Notas de desenho
-- =============================================================================
--  * Estado lido ao vivo a 04/12 (só leitura): 006a aplicada; em
--    public_request_texts só 'publicacao' e 'termos_escritorio' (2026-12-03);
--    sem triggers em auth.users nem em public.profiles; send_throttle e
--    claim_send_slot (001b) existem e são reutilizados pela função (60 s
--    entre envios ao mesmo email, partilhado com os convites).
--  * O aviso fica em public_request_texts (kind 'aviso_privacidade', já
--    permitido pelo CHECK da 006a), versão '2026-12-03' (a do render),
--    rascunho e a validar pelo jurista. Os textos são imutáveis (trigger da
--    006a): versão nova = linha nova, e a versão em vigor é a mais recente.
--  * Aceitações: tabela própria, só INSERT (triggers de imutabilidade como a
--    auditoria), FK para o texto (kind, version) e para o perfil (restrict:
--    apagar a conta, feature própria P4, decide o destino destas linhas).
--    Uma linha por registo aceite (um cliente existente que volta a pedir o
--    link pelo registo aceita de novo a versão que viu); o limite de 3 por
--    hora por email limita o crescimento.
--  * Limites: hashes HMAC (chave derivada no servidor), nunca o IP nem o
--    email; RLS ativo sem políticas e sem privilégios para a app.
--    pg_advisory_xact_lock por (bucket, hash) para dois pedidos simultâneos
--    não passarem ambos. A 006c pode ler os refused para os contadores do
--    admin e para o fusível global.
--  * register_client_account recebe um id de utilizador porque NÃO é uma RPC
--    da app: só a service role a executa, depois de a função criar ou
--    encontrar o utilizador pelo email. Assim a regra "nunca criar nem
--    alterar mediadores e admins" vive também na base de dados.
--  * Idempotente e não destrutiva: só objetos novos e um INSERT ... ON
--    CONFLICT DO NOTHING. Nenhuma tabela, coluna ou função existente muda.
-- =============================================================================

begin;

-- -----------------------------------------------------------------------------
-- 1. Aviso de privacidade do registo (rascunho)
-- -----------------------------------------------------------------------------
insert into public.public_request_texts (kind, version, content, is_draft, needs_legal_review) values
  ('aviso_privacidade', '2026-12-03',
   'RASCUNHO, A VALIDAR PELO JURISTA. Quem trata os dados: a ProMediacao, responsável pela plataforma ProDossier. O que guardamos ao criar a conta: o seu nome, o seu email, e a data e a versão deste aviso que aceitou. Para que servem: dar-lhe acesso à sua conta com um link enviado para o seu email e, se publicar um pedido público, mostrar aos escritórios de mediação aderentes um resumo sem o seu nome, contactos, morada, matrícula nem documentos. Os seus dados só chegam a um escritório se lhe der acesso, e só a esse. Para proteger a plataforma contra contas criadas por programas, usamos a verificação Cloudflare Turnstile e guardamos durante um dia, no máximo, um código derivado do seu endereço IP e do seu email, que não permite lê-los, só para limitar tentativas. Pode pedir o acesso, a correção ou o apagamento dos seus dados. Este texto não é final.',
   true, true)
on conflict (kind, version) do nothing;

-- -----------------------------------------------------------------------------
-- 2. Aceitações do aviso de privacidade
-- -----------------------------------------------------------------------------
create table if not exists public.privacy_notice_acceptances (
  id              bigint generated always as identity primary key,
  user_id         uuid not null references public.profiles (id) on delete restrict,
  notice_kind     text not null default 'aviso_privacidade' check (notice_kind = 'aviso_privacidade'),
  notice_version  text not null,
  source          text not null default 'registo' check (source in ('registo')),
  accepted_at     timestamptz not null default now(),
  foreign key (notice_kind, notice_version)
    references public.public_request_texts (kind, version) on delete restrict
);
create index if not exists privacy_notice_acceptances_user_idx
  on public.privacy_notice_acceptances (user_id, accepted_at desc);
comment on table public.privacy_notice_acceptances is
  '006a 1b: aceitação versionada do aviso de privacidade no registo. Só INSERT, só pela função register-client; o cliente lê as suas.';

drop trigger if exists privacy_notice_acceptances_no_update_delete on public.privacy_notice_acceptances;
create trigger privacy_notice_acceptances_no_update_delete
  before update or delete on public.privacy_notice_acceptances
  for each row execute function public.trg_consent_audit_immutable();
drop trigger if exists privacy_notice_acceptances_no_truncate on public.privacy_notice_acceptances;
create trigger privacy_notice_acceptances_no_truncate
  before truncate on public.privacy_notice_acceptances
  for each statement execute function public.trg_consent_audit_immutable();

-- -----------------------------------------------------------------------------
-- 3. Contadores dos limites de registo (só hashes)
-- -----------------------------------------------------------------------------
create table if not exists public.register_attempts (
  id          bigint generated always as identity primary key,
  bucket      text not null check (bucket in ('ip', 'email')),
  key_hash    text not null check (key_hash ~ '^[0-9a-f]{64}$'),
  refused     boolean not null default false,
  created_at  timestamptz not null default now()
);
create index if not exists register_attempts_key_idx
  on public.register_attempts (bucket, key_hash, created_at);
create index if not exists register_attempts_created_idx
  on public.register_attempts (created_at);
comment on table public.register_attempts is
  '006a 1b: tentativas de registo por IP e por email (HMAC, nunca em claro), janela de 1 h, apagadas ao fim de 1 dia. Só a service role.';

-- -----------------------------------------------------------------------------
-- 4. RLS e privilégios (o ACL por defeito dá ALL a anon e authenticated)
-- -----------------------------------------------------------------------------
alter table public.privacy_notice_acceptances enable row level security;
alter table public.register_attempts          enable row level security;

revoke all on public.privacy_notice_acceptances, public.register_attempts
  from public, anon, authenticated;
grant select on public.privacy_notice_acceptances to authenticated;

do $$
declare
  t text;
  v_seq text;
begin
  foreach t in array array['public.privacy_notice_acceptances', 'public.register_attempts'] loop
    v_seq := pg_get_serial_sequence(t, 'id');
    if v_seq is not null then
      execute format('revoke all on sequence %s from public, anon, authenticated', v_seq);
    end if;
  end loop;
end;
$$;

drop policy if exists privacy_notice_acceptances_select_own on public.privacy_notice_acceptances;
create policy privacy_notice_acceptances_select_own on public.privacy_notice_acceptances
  for select to authenticated using (user_id = (select auth.uid()));
-- register_attempts: RLS ativo sem políticas (0 linhas / recusado para a app).

-- -----------------------------------------------------------------------------
-- 5. Funções só da service role
-- -----------------------------------------------------------------------------

-- 5.1 Limites: 0 = permitido (e registado); > 0 = segundos até poder de novo
create or replace function public.claim_register_slot(p_bucket text, p_key_hash text)
returns integer
language plpgsql security definer set search_path = ''
as $$
declare
  v_max    integer;
  v_count  integer;
  v_oldest timestamptz;
begin
  v_max := case p_bucket when 'ip' then 5 when 'email' then 3 end;
  if v_max is null or p_key_hash is null or p_key_hash !~ '^[0-9a-f]{64}$' then
    raise exception 'invalid_input' using errcode = '22023';
  end if;

  perform pg_advisory_xact_lock(hashtextextended('register_attempts:' || p_bucket || ':' || p_key_hash, 0));

  -- limpeza oportunista: mais de 1 dia já não limita nada (e é o prazo do aviso)
  delete from public.register_attempts where created_at < now() - interval '1 day';

  select count(*)::integer, min(a.created_at) into v_count, v_oldest
  from public.register_attempts a
  where a.bucket = p_bucket and a.key_hash = p_key_hash and not a.refused
    and a.created_at > now() - interval '1 hour';

  if v_count >= v_max then
    insert into public.register_attempts (bucket, key_hash, refused) values (p_bucket, p_key_hash, true);
    return greatest(1, ceil(extract(epoch from (v_oldest + interval '1 hour' - now())))::integer);
  end if;

  insert into public.register_attempts (bucket, key_hash) values (p_bucket, p_key_hash);
  return 0;
end;
$$;

-- 5.2 Perfil de cliente + aceitação, numa só transação; nunca toca noutros papéis
create or replace function public.register_client_account(p_user_id uuid, p_email text, p_full_name text,
                                                          p_notice_version text)
returns text
language plpgsql security definer set search_path = ''
as $$
declare
  v_email   text := lower(btrim(p_email));
  v_name    text := btrim(p_full_name);
  v_current text;
  v_role    public.app_role;
  v_outcome text;
begin
  if p_user_id is null or v_email is null or v_name is null or p_notice_version is null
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

  -- O utilizador do Auth tem de existir com ESTE email (a função criou-o ou
  -- encontrou-o pelo email; nunca um id vindo do cliente).
  if not exists (select 1 from auth.users u where u.id = p_user_id and lower(u.email) = v_email) then
    raise exception 'invalid_input' using errcode = '22023';
  end if;

  select p.role into v_role from public.profiles p where p.id = p_user_id for update;

  if v_role is not null and v_role <> 'cliente' then
    return 'not_client';   -- mediador ou admin: nada é escrito
  end if;

  if v_role is null then
    if exists (select 1 from public.profiles p where lower(p.email) = v_email) then
      return 'conflict';   -- o email já é de outro perfil: nada é escrito
    end if;
    begin
      insert into public.profiles (id, role, full_name, email)
      values (p_user_id, 'cliente', v_name, v_email);
    exception when unique_violation then
      return 'conflict';
    end;
    v_outcome := 'created';
  else
    v_outcome := 'existing';  -- cliente existente: o perfil não muda
  end if;

  insert into public.privacy_notice_acceptances (user_id, notice_version, source)
  values (p_user_id, v_current, 'registo');

  return v_outcome;
end;
$$;

revoke execute on function public.claim_register_slot(text, text) from public, anon, authenticated;
revoke execute on function public.register_client_account(uuid, text, text, text) from public, anon, authenticated;
grant execute on function public.claim_register_slot(text, text) to service_role;
grant execute on function public.register_client_account(uuid, text, text, text) to service_role;

commit;
