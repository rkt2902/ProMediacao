-- =============================================================================
-- Migração 20261211120000_006c1_quality_limits
-- Objetivo : feature 006c, fase 006c1 (servidor). Pedido público com qualidade
--            e limites: tarefa agendada (fecho das ofertas, expiração,
--            lembretes ao cliente e ao escritório escolhido, lote horário do
--            sino dos escritórios, retenção de 30 dias), contadores sem dados
--            pessoais gravados no momento do evento, durações por oferta,
--            fusível global (publicações e registos por hora), suspensão do
--            escritório pelo admin, "Bloquear" pela ficha do cliente (um só
--            bloqueio por escritório e cliente), filtro de contactos reforçado
--            e as RPCs de leitura da app (Os meus números, painel do admin).
-- Data     : 2026-12-10
-- Estado   : NÃO APLICADA (o lead aplica pela API de gestão depois de mostrar
--            o resumo ao Henrique no gate 3; atualizar esta linha depois).
--            Aplicar DEPOIS de todas as migrações até 20261210120000_006b5.
-- Spec     : docs/features/006-pedido-publico/02-spec-006c.md (stories 1, 2, 5,
--            6.2 e 6.3; RPCs para 3, 4 e 6.1), 02-spec.md (4.4, 5.11, 7.2,
--            7.4, 8, matriz da story 9), gate 1 de 10/12 em docs/decisions.md
--            (D1 B, D2 B, D3 A, D4 A, D5 A, D6 A).
-- Contrato : docs/features/006-pedido-publico/04-plan-006c.md, secção
--            "Contrato 006c1" (RPCs, colunas, quem chama, erros).
-- Testes   : supabase/tests/006c1_isolation_matrix.sql (DO único; termina em
--            erro propositado = ROLLBACK). Regressão: 006a, 006b e 007a (ver
--            "Notas de desenho" sobre a linha da 006a que muda com o D1 B).
--
-- =============================================================================
-- RESUMO PARA O HENRIQUE
-- =============================================================================
--  O que muda ao aplicar (NADA é apagado ao aplicar; a base ao vivo tem 0
--  pedidos públicos a 10/12):
--   * Duas tarefas agendadas novas no pg_cron que já existe (sem pg_net, sem
--     Vault, sem chamar funções de servidor: é tudo SQL dentro da base):
--       - "public-requests-tick", de 15 em 15 minutos: fecha as ofertas
--         passadas 120 h (avisa o cliente no sino uma vez), marca os pedidos
--         que terminaram sem escolha (14 dias), manda no máximo 2 lembretes
--         ao cliente (7 dias e 24 h antes do fim), 1 lembrete ao escritório
--         escolhido no último dia útil para confirmar, e o lote horário do
--         sino dos escritórios ("n novos pedidos públicos", D1 B).
--       - "public-requests-retention", 1 vez por dia (03:17 UTC).
--   * O sino dos escritórios deixa de receber "Novo pedido público: {tipo},
--     {distrito}" na hora da publicação: passa a 1 notificação por hora no
--     máximo, sem a hora do pedido (D1 B).
--   * Fusível global (D5 A): mais de 20 publicações ou mais de 60 registos na
--     última hora (total da plataforma) e a seguinte é recusada; o admin é
--     avisado no sino 1 vez por hora. Os valores ficam numa tabela de
--     configuração (private.public_request_ops_config) e mudam com um UPDATE,
--     sem código nem versão da app.
--   * Contadores por dia, tipo, distrito e escritório (sem cliente, sem
--     pedido), sem prazo (D6 A, [parecer]), e as durações "abrir o resumo até
--     enviar a oferta" por escritório. Sobrevivem ao apagamento de contas e à
--     retenção.
--   * Admin: suspender e reativar a receção de pedidos públicos de um
--     escritório (auditado). Suspenso: não vê, não dá ofertas, não religa; as
--     ofertas por escolher ficam "Já não disponível"; escolhas em curso
--     seguem (D2 B, já era a regra da 006b).
--   * Mediador: "Bloquear cliente" e "Desbloquear" pela ficha (com
--     concessão). Junta-se ao bloqueio feito pelo resumo num só bloqueio por
--     escritório e cliente; a ficha nunca mostra um bloqueio feito pelo resumo.
--     Decisão do lead (10/12, 6.2): o bloqueio pela ficha só vale para os
--     pedidos públicos publicados DEPOIS dele; os já visíveis continuam até
--     fecharem e as ofertas já dadas neles continuam disponíveis (os pedidos
--     diretos, 005a, ficam recusados de imediato).
--   * Avisos no sino aprovados no gate 2 (03-design-006c, decisões 6 e 7),
--     SEPARÁVEIS: os mediadores do escritório quando é suspenso ou reativado
--     (D6), e o cliente quando uma oferta passa a "Já não disponível" por
--     suspensão ou por bloqueio pelo resumo (D7; sem escritório nem motivo;
--     o bloqueio pela ficha não toca ofertas já dadas). Para os tirar:
--     update private.public_request_ops_config
--        set notify_office_suspension = false, notify_client_offer_unavailable = false;
--   * Também do sino do design: o cliente recebe "O seu pedido público
--     terminou sem escolha" ao fim dos 14 dias (1 vez).
--   * Filtro das notas reforçado (D4 A): número por extenso (7 ou mais
--     algarismos ou numerais seguidos) e "gmail", "hotmail", "sapo",
--     "outlook", "icloud" seguidos de ponto, "ponto" ou "com".
--
--  O QUE ESTA MIGRAÇÃO VAI APAGAR, E QUANDO (retenção, story 2.1):
--   * Todos os dias, os pedidos públicos FECHADOS SEM NENHUMA ESCOLHA
--     (cancelados, sem ofertas, terminados sem escolha) 30 dias depois de
--     fecharem: as respostas do formulário, o resumo, as ofertas, as leituras
--     do resumo e as notificações que apontam para o pedido. Definitivo.
--   * Ficam: os contadores e as durações (números), a auditoria já existente
--     (como na 007) e, nos bloqueios feitos pelo resumo, a referência e o tipo
--     para a lista "Bloqueados por pedido público".
--   * Pedidos com escolha (concessão e pedido ao escritório) NUNCA são
--     apagados por esta tarefa (seguem as regras do pedido, 002).
--   * Limpeza técnica: registo das corridas da tarefa com mais de 90 dias e
--     marcas de aviso ao admin com mais de 7 dias (sem dados pessoais).
--   É destrutiva no tempo (apaga dados de clientes com 30 dias de prazo,
--   [parecer]); ao aplicar não apaga nada. Para adiar, aplicar e mudar
--   retention_days na configuração, ou desligar a tarefa com
--   select cron.unschedule('public-requests-retention');
--
-- =============================================================================
-- CONTRATO
-- =============================================================================
--  Completo em docs/features/006-pedido-publico/04-plan-006c.md, "Contrato
--  006c1". Resumo:
--   Mediador: get_office_public_stats(p_period), get_office_public_suspension(),
--             get_client_block(p_client_id),
--             block_client(p_client_id), unblock_client(p_client_id).
--   Admin:    admin_public_request_overview(p_period),
--             admin_public_request_breakdown(p_period),
--             admin_public_request_offices(p_period, p_limit, p_offset,
--               p_only_read_limited),
--             admin_suspend_office_public_requests(p_office_id),
--             admin_reactivate_office_public_requests(p_office_id).
--   Muda:     publish_public_request ganha outcome 'global_limit' (já
--             reservado) e deixa de notificar os mediadores na hora;
--             list_public_request_blocks continua igual para a app (ref e tipo
--             guardados no bloqueio, sobrevivem à retenção).
--   Sino (kinds novos; frases do 03-design-006c, secção 22):
--             pedido_publico_fechado, pedido_publico_sem_ofertas,
--             lembrete_escolha, pedido_publico_terminou,
--             pedido_publico_oferta_indisponivel [D7] (cliente);
--             lembrete_confirmacao, pedidos_publicos_novos,
--             pedidos_publicos_suspensos / pedidos_publicos_reativados [D6]
--             (mediador); limite_global, limite_consultas (admin). O kind
--             'pedido_publico' deixa de ser criado (os antigos continuam).
--
-- =============================================================================
-- NOTAS DE DESENHO (decisões técnicas do supabase-dev)
-- =============================================================================
--  * Estado lido ao vivo a 10/12 (só leitura, MCP): Postgres 17, pg_cron 1.6.4
--    com 1 tarefa (account-deletion-tick), 0 pedidos públicos, 0 ofertas,
--    0 bloqueios, 1 admin; funções e triggers como nas migrações até à 006b5.
--  * Estado do pedido: continua CALCULADO a cada leitura (private.pr_state);
--    um prazo vencido nunca aceita ação mesmo sem a tarefa. A tarefa grava as
--    transições em private.public_request_marks (fecho com o estado
--    resultante, expiração, lembretes), uma linha por pedido e tipo
--    (UNIQUE NULLS NOT DISTINCT): correr duas vezes, ou duas corridas em
--    paralelo (advisory lock), nunca repete notificações nem contadores.
--  * Falha a meio: cada pedido (e o lote horário) corre num bloco próprio
--    (savepoint). Um erro desfaz só esse pedido, fica em
--    private.public_request_task_log (passo e SQLSTATE, sem dados) e no
--    contador 'task_failed', e repete-se na corrida seguinte.
--  * Contadores por triggers AFTER nas tabelas (publicar, cancelar, oferta,
--    escolha, confirmação, recusas por limite) e na conclusão do registo:
--    não mexem nas RPCs grandes da 006a/006b. "Sem ofertas" e "expirado" são
--    gravados pela tarefa com o dia do prazo (não o dia da corrida).
--  * Retenção: só apaga um pedido "sem ofertas"/"expirado" depois de a
--    tarefa ter gravado o seu contador (marca existente), para nunca perder
--    o número. O DELETE passa as guardas "não se apaga" só dentro da
--    transação registada em private.public_request_retention_context (o
--    mesmo padrão da 007a; impossível de escrever pela app).
--  * Bloqueio único por escritório e cliente (índice único da 006b mantido):
--    duas origens na mesma linha (from_resumo, from_ficha), cada uma
--    desfeita só no seu sítio. A ficha só mostra a origem "ficha"; o
--    "Desbloquear" da ficha nunca desfaz um bloqueio do resumo (não revela
--    que era a mesma pessoa). Um bloqueio pelo resumo de um cliente já
--    bloqueado pela ficha liga-se à mesma linha com a resposta de um
--    bloqueio novo (antes dava request_not_found, que revelava a ligação).
--  * Bloqueio pela ficha só para o futuro: private.pr_client_blocked (usada
--    por todos os caminhos dos pedidos públicos da 006b) passa a ver só a
--    origem "resumo"; a origem "ficha" entra em excluded_office_ids no INSERT
--    do pedido (como a P3), por isso desbloquear não volta a mostrar os
--    pedidos publicados durante o bloqueio (outra comparação possível).
--    Os pedidos diretos (client_request_offices, create_client_requests,
--    recriadas da 006b só com esta troca) usam pr_client_blocked_any.
--  * Ao reativar um escritório as ofertas por escolher voltam a estar
--    disponíveis (regra da 006b, inalterada; ver DECISÕES no handoff).
--  * Lote horário (D1 B): janela por hora de relógio [h, h+1), processada a
--    seguir ao fim da hora; marca d'água única (private.public_request_digest_state)
--    avançada na mesma transação das notificações. Conta só pedidos ainda
--    visíveis ao escritório no momento do lote.
--  * Fusível de registos: no claim_register_slot('email'), depois do limite
--    por email (o pedido já passou o Turnstile); conta as tentativas aceites
--    da última hora (cada uma é um link mágico). A resposta da função de
--    servidor continua neutra (sem mudanças em register-client). O evento é
--    'global_limit' com type_code null (registo) ou com o tipo (publicação).
--  * Config numa tabela de 1 linha (não numa função IMMUTABLE como os
--    limites da 006a) para mudar sem migração: UPDATE do lead.
--  * Cobertura da 007a: private.account_erasure_registry() ganha as colunas
--    novas com ids (marcas e ficha_blocked_by); contadores e durações só
--    têm office_id.
--  * Validada a 10/12 num Postgres 16 local descartável (stubs de auth,
--    storage, Vault, pg_cron e pg_net) com todas as migrações por ordem:
--    aplicada duas vezes seguidas (idempotente); matriz 006c1 30 PASS,
--    0 FAIL; regressão 001 a 007a igual à base sem a 006c1. Testes antigos
--    ajustados (só quando a 006c1 está aplicada; sem ela dão o mesmo de
--    antes): 006a U05 e 006a extra K03 (sem aviso imediato, D1 B; o fusível
--    é subido dentro do extra, que publica mais de 20 pedidos), 006b B01
--    (+1 aviso D7 neutro ao bloquear pelo resumo), 006b extra Q08d.
-- =============================================================================

begin;

-- -----------------------------------------------------------------------------
-- 1. Configuração (1 linha; o lead muda com UPDATE, sem migração)
-- -----------------------------------------------------------------------------
create table if not exists private.public_request_ops_config (
  id                           boolean primary key default true check (id),
  fuse_publish_per_hour        integer not null default 20 check (fuse_publish_per_hour between 1 and 100000),
  fuse_register_per_hour       integer not null default 60 check (fuse_register_per_hour between 1 and 100000),
  retention_days               integer not null default 30 check (retention_days between 1 and 3650),
  client_reminder_first_hours  integer not null default 168 check (client_reminder_first_hours between 1 and 336),
  client_reminder_last_hours   integer not null default 24 check (client_reminder_last_hours between 1 and 336),
  above_max_flag_pct           integer not null default 30 check (above_max_flag_pct between 1 and 100),
  above_max_flag_min           integer not null default 10 check (above_max_flag_min between 1 and 100000),
  -- Avisos propostos pelo design (03-design-006c, decisões 6 e 7; a aprovar no
  -- gate 2). Separáveis: false desliga-os sem mudar código.
  notify_office_suspension     boolean not null default true,
  notify_client_offer_unavailable boolean not null default true,
  updated_at                   timestamptz not null default now(),
  check (client_reminder_last_hours < client_reminder_first_hours)
);
comment on table private.public_request_ops_config is
  '006c1: configuração do pedido público (fusível, retenção, lembretes, marca de 30%). 1 linha; mudar com UPDATE.';
insert into private.public_request_ops_config (id) values (true) on conflict (id) do nothing;

-- -----------------------------------------------------------------------------
-- 2. Tabelas novas
-- -----------------------------------------------------------------------------
-- 2.1 Contadores: dia, evento, tipo, distrito, escritório. Sem cliente nem pedido.
create table if not exists public.public_request_counters (
  day         date not null,
  event       text not null check (event in (
                'registered', 'published', 'cancelled', 'no_offers', 'expired',
                'offer', 'chosen', 'confirmed_within', 'confirmed_above',
                'limit_type', 'limit_monthly', 'limit_read', 'limit_global_publish',
                'limit_global_register', 'task_failed')),
  type_code   text,
  district    text,
  office_id   uuid references public.offices (id) on delete restrict,
  n           integer not null default 0 check (n >= 0),
  updated_at  timestamptz not null default now(),
  constraint public_request_counters_key unique nulls not distinct (day, event, type_code, district, office_id)
);
create index if not exists public_request_counters_office_idx
  on public.public_request_counters (office_id, day) where office_id is not null;
create index if not exists public_request_counters_day_idx on public.public_request_counters (day, event);
comment on table public.public_request_counters is
  '006c1: contadores do pedido público (sem cliente, sem pedido). Só o servidor escreve; leitura só por RPC. Sem prazo (D6 A, [parecer]).';

-- 2.2 Durações "abrir o resumo até enviar a oferta" (sem ligação ao pedido)
create table if not exists public.public_request_offer_durations (
  id          bigint generated always as identity primary key,
  office_id   uuid not null references public.offices (id) on delete restrict,
  day         date not null,
  type_code   text not null,
  seconds     integer not null check (seconds >= 0)
);
create index if not exists public_request_offer_durations_office_idx
  on public.public_request_offer_durations (office_id, day);
comment on table public.public_request_offer_durations is
  '006c1: duração entre a 1.ª leitura do resumo e o envio da oferta, por escritório. Sem pedido. Mediana calculada ao ler.';

-- 2.3 Marcas da tarefa (transições e avisos já feitos): idempotência
create table if not exists private.public_request_marks (
  id                 bigint generated always as identity primary key,
  public_request_id  uuid not null references public.public_requests (id) on delete cascade,
  kind               text not null check (kind in ('offers_closed', 'expired', 'client_reminder_first',
                                                   'client_reminder_last', 'confirm_reminder')),
  choice_id          uuid references public.public_request_choices (id) on delete cascade,
  result             text check (result is null or result ~ '^[a-z_]{1,30}$'),
  event_at           timestamptz not null,
  recorded_at        timestamptz not null default now(),
  check ((kind = 'confirm_reminder') = (choice_id is not null)),
  constraint public_request_marks_key unique nulls not distinct (public_request_id, kind, choice_id)
);
create index if not exists public_request_marks_choice_idx on private.public_request_marks (choice_id) where choice_id is not null;
comment on table private.public_request_marks is
  '006c1: transições e avisos gravados pela tarefa agendada (1 por pedido e tipo). Apagadas com o pedido.';

-- 2.4 Marca d'água do lote horário do sino (1 linha)
create table if not exists private.public_request_digest_state (
  id              boolean primary key default true check (id),
  digested_until  timestamptz not null,
  updated_at      timestamptz not null default now()
);
insert into private.public_request_digest_state (id, digested_until) values (true, now())
on conflict (id) do nothing;

-- 2.5 Avisos ao admin (1 por tipo e por hora)
create table if not exists private.public_request_alerts (
  kind        text not null check (kind in ('global_publish', 'global_register', 'read_limit')),
  hour        timestamptz not null,
  office_id   uuid references public.offices (id) on delete cascade,   -- só read_limit
  created_at  timestamptz not null default now(),
  constraint public_request_alerts_key unique nulls not distinct (kind, hour, office_id),
  check ((kind = 'read_limit') = (office_id is not null))
);

-- 2.6 Registo das corridas (sem dados pessoais: passo, SQLSTATE, contagens)
create table if not exists private.public_request_task_log (
  id      bigint generated always as identity primary key,
  ran_at  timestamptz not null default now(),
  job     text not null check (job in ('tick', 'retention')),
  step    text not null check (step ~ '^[a-z_]{1,30}$'),
  ok      boolean not null,
  code    text check (code is null or code ~ '^[0-9A-Z]{5}$'),
  counts  jsonb not null default '{}'::jsonb check (jsonb_typeof(counts) = 'object')
);
create index if not exists public_request_task_log_ran_idx on private.public_request_task_log (job, ran_at desc);

-- 2.7 Contexto da retenção (como account_erasure_context da 007a)
create table if not exists private.public_request_retention_context (
  xact  xid8 primary key
);

-- 2.8 RLS e privilégios: nenhuma destas tabelas é lida ou escrita pela app
--     (tudo por funções do servidor). RLS ativo e sem políticas = 0 linhas.
alter table private.public_request_ops_config         enable row level security;
alter table public.public_request_counters             enable row level security;
alter table public.public_request_offer_durations      enable row level security;
alter table private.public_request_marks               enable row level security;
alter table private.public_request_digest_state        enable row level security;
alter table private.public_request_alerts              enable row level security;
alter table private.public_request_task_log            enable row level security;
alter table private.public_request_retention_context   enable row level security;

revoke all on table private.public_request_ops_config, public.public_request_counters,
  public.public_request_offer_durations, private.public_request_marks, private.public_request_digest_state,
  private.public_request_alerts, private.public_request_task_log, private.public_request_retention_context
  from public, anon, authenticated, service_role;
revoke all on sequence public.public_request_offer_durations_id_seq, private.public_request_marks_id_seq,
  private.public_request_task_log_id_seq from public, anon, authenticated, service_role;

-- -----------------------------------------------------------------------------
-- 3. Alterações a tabelas existentes
-- -----------------------------------------------------------------------------
-- 3.1 Auditoria: suspensão (public_request_audit) e bloqueio pela ficha
alter table public.public_request_audit drop constraint if exists public_request_audit_action_check;
alter table public.public_request_audit add constraint public_request_audit_action_check
  check (action in ('published', 'cancelled', 'office_enabled', 'office_updated', 'office_disabled',
                    'office_suspended', 'office_reactivated'));
alter table public.public_request_offer_audit drop constraint if exists public_request_offer_audit_action_check;
alter table public.public_request_offer_audit add constraint public_request_offer_audit_action_check
  check (action in ('offer_created', 'offer_edited', 'offer_chosen', 'premium_confirmed', 'request_refused',
                    'client_blocked', 'client_unblocked', 'client_blocked_profile', 'client_unblocked_profile'));

-- 3.2 Bloqueio: duas origens numa só linha; ref e tipo guardados (retenção)
alter table public.office_client_blocks add column if not exists via_ref text;
alter table public.office_client_blocks add column if not exists via_type_code text;
alter table public.office_client_blocks add column if not exists from_resumo boolean not null default false;
alter table public.office_client_blocks add column if not exists resumo_blocked_at timestamptz;
alter table public.office_client_blocks add column if not exists resumo_unblocked_at timestamptz;
alter table public.office_client_blocks add column if not exists from_ficha boolean not null default false;
alter table public.office_client_blocks add column if not exists ficha_blocked_at timestamptz;
alter table public.office_client_blocks add column if not exists ficha_blocked_by uuid references public.profiles (id) on delete restrict;
comment on column public.office_client_blocks.from_resumo is
  '006c1: origem "resumo" ativa (lista Bloqueados por pedido público). via_ref/via_type_code ficam depois da retenção.';
comment on column public.office_client_blocks.from_ficha is
  '006c1: origem "ficha" ativa (Bloquear na ficha do cliente). O bloqueio vale enquanto unblocked_at é null.';

-- Preenchimento das linhas existentes (0 ao vivo a 10/12), sem a guarda
alter table public.office_client_blocks disable trigger office_client_blocks_guard;
update public.office_client_blocks b
   set via_ref = r.ref, via_type_code = r.type_code,
       from_resumo = (b.unblocked_at is null), resumo_blocked_at = b.blocked_at,
       resumo_unblocked_at = b.unblocked_at
  from public.public_requests r
 where r.id = b.via_public_request_id and b.via_ref is null;
alter table public.office_client_blocks enable trigger office_client_blocks_guard;

alter table public.office_client_blocks drop constraint if exists office_client_blocks_origin_check;
alter table public.office_client_blocks add constraint office_client_blocks_origin_check check (
  (unblocked_at is not null or from_resumo or from_ficha)
  and (unblocked_at is null or not (from_resumo or from_ficha))
  and (not from_resumo or (via_ref is not null and via_type_code is not null and resumo_blocked_at is not null))
  and (not from_ficha or ficha_blocked_at is not null));

-- -----------------------------------------------------------------------------
-- 4. Auxiliares privadas
-- -----------------------------------------------------------------------------
create or replace function private.pr_day(p_at timestamptz)
returns date
language sql stable set search_path = ''
as $$
  select (p_at at time zone 'Europe/Lisbon')::date;
$$;

create or replace function private.pr_count(p_event text, p_day date, p_type text, p_district text,
                                            p_office uuid, p_n integer default 1)
returns void
language sql volatile security definer set search_path = ''
as $$
  insert into public.public_request_counters as c (day, event, type_code, district, office_id, n)
  values (p_day, p_event, p_type, p_district, p_office, p_n)
  on conflict on constraint public_request_counters_key
  do update set n = c.n + excluded.n, updated_at = now();
$$;

-- Período das leituras: '7d' (hoje e os 6 dias antes), '30d', 'all' (null)
create or replace function private.pr_period_since(p_period text)
returns date
language plpgsql stable set search_path = ''
as $$
begin
  if p_period is null or p_period not in ('7d', '30d', 'all') then
    raise exception 'invalid_input' using errcode = '22023', detail = 'period';
  end if;
  return case p_period when '7d' then private.pr_today() - 6
                       when '30d' then private.pr_today() - 29 end;
end;
$$;

-- Aviso ao admin no sino, no máximo 1 por tipo e por hora (por escritório,
-- no limite de consultas)
create or replace function private.pr_alert_admins(p_kind text, p_office uuid, p_notify_kind text,
                                                   p_title text, p_body text)
returns void
language plpgsql volatile security definer set search_path = ''
as $$
declare
  v_n integer;
  v_a uuid;
begin
  insert into private.public_request_alerts (kind, hour, office_id) values (p_kind, date_trunc('hour', now()), p_office)
  on conflict on constraint public_request_alerts_key do nothing;
  get diagnostics v_n = row_count;
  if v_n = 0 then
    return;
  end if;
  for v_a in select p.id from public.profiles p where p.role = 'admin' and p.deleted_at is null order by p.id loop
    perform private.notify(v_a, p_notify_kind, p_title, p_body, null, null);
  end loop;
end;
$$;

-- Data por extenso curta para os avisos do sino ("19 dez 2026", hora de Lisboa)
create or replace function private.pr_date_pt(p_day date)
returns text
language sql immutable set search_path = ''
as $$
  select extract(day from p_day)::integer || ' '
         || (array['jan','fev','mar','abr','mai','jun','jul','ago','set','out','nov','dez'])[extract(month from p_day)::integer]
         || ' ' || extract(year from p_day)::integer;
$$;

-- Falha de um passo da tarefa: registo sem dados e contador
create or replace function private.pr_task_failed(p_job text, p_step text, p_code text)
returns void
language plpgsql volatile security definer set search_path = ''
as $$
begin
  insert into private.public_request_task_log (job, step, ok, code)
  values (p_job, p_step, false, case when p_code ~ '^[0-9A-Z]{5}$' then p_code end);
  perform private.pr_count('task_failed', private.pr_today(), null, null, null);
end;
$$;

-- A transação corrente é a da retenção? (chamada pelas guardas)
create or replace function private.pr_retention_active()
returns boolean
language sql stable security definer set search_path = ''
as $$
  select exists (select 1 from private.public_request_retention_context c
                 where c.xact = pg_catalog.pg_current_xact_id());
$$;

-- Mediadores ativos de um escritório
create or replace function private.pr_office_mediators(p_office uuid)
returns setof uuid
language sql stable security definer set search_path = ''
as $$
  select m.user_id from public.office_members m
  join public.profiles p on p.id = m.user_id and p.role = 'mediador' and p.deleted_at is null
  where m.office_id = p_office
  order by m.user_id;
$$;

-- -----------------------------------------------------------------------------
-- 5. Triggers dos contadores (no momento do evento)
-- -----------------------------------------------------------------------------
create or replace function private.trg_pr_counters_requests()
returns trigger
language plpgsql security definer set search_path = ''
as $$
begin
  if tg_op = 'INSERT' then
    perform private.pr_count('published', private.pr_day(new.published_at), new.type_code, new.district, null);
  elsif old.cancelled_at is null and new.cancelled_at is not null then
    perform private.pr_count('cancelled', private.pr_day(new.cancelled_at), new.type_code, new.district, null);
  end if;
  return null;
end;
$$;

create or replace function private.trg_pr_counters_offers()
returns trigger
language plpgsql security definer set search_path = ''
as $$
declare
  v_type   text;
  v_dist   text;
  v_first  timestamptz;
begin
  select r.type_code, r.district into v_type, v_dist from public.public_requests r where r.id = new.public_request_id;
  perform private.pr_count('offer', private.pr_day(new.created_at), v_type, v_dist, new.office_id);
  select min(v.viewed_at) into v_first from public.public_request_views v
  where v.office_id = new.office_id and v.public_request_id = new.public_request_id;
  if v_first is not null then
    insert into public.public_request_offer_durations (office_id, day, type_code, seconds)
    values (new.office_id, private.pr_day(new.created_at), v_type,
            greatest(0, floor(extract(epoch from (new.created_at - v_first))))::integer);
  end if;
  return null;
end;
$$;

create or replace function private.trg_pr_counters_choices()
returns trigger
language plpgsql security definer set search_path = ''
as $$
declare
  v_type  text;
  v_dist  text;
  v_max   numeric;
begin
  select r.type_code, r.district into v_type, v_dist from public.public_requests r where r.id = new.public_request_id;
  if tg_op = 'INSERT' then
    perform private.pr_count('chosen', private.pr_day(new.chosen_at), v_type, v_dist, new.office_id);
  elsif old.confirmed_at is null and new.confirmed_at is not null then
    select o.premium_max into v_max from public.public_request_offers o where o.id = new.offer_id;
    perform private.pr_count(case when new.confirmed_premium > v_max then 'confirmed_above' else 'confirmed_within' end,
                             private.pr_day(new.confirmed_at), v_type, v_dist, new.office_id);
  end if;
  return null;
end;
$$;

create or replace function private.trg_pr_counters_limits()
returns trigger
language plpgsql security definer set search_path = ''
as $$
declare
  v_day date := private.pr_day(new.created_at);
begin
  case new.kind
    when 'type_limit' then
      perform private.pr_count('limit_type', v_day, new.type_code, null, null);
    when 'monthly_limit' then
      perform private.pr_count('limit_monthly', v_day, new.type_code, null, null);
    when 'read_limit' then
      perform private.pr_count('limit_read', v_day, null, null, new.office_id);
      if new.office_id is not null then
        perform private.pr_alert_admins('read_limit', new.office_id, 'limite_consultas',
          coalesce((select f.name from public.offices f where f.id = new.office_id), 'Um escritório')
            || ' atingiu o limite de consultas ('
            || (select l.max_reads_per_hour from private.public_request_limits() l) || ' por hora)',
          'Não tem efeito nos outros escritórios. Volta sozinho quando a última hora baixar.');
      end if;
    when 'global_limit' then
      if new.type_code is null then
        perform private.pr_count('limit_global_register', v_day, null, null, null);
        perform private.pr_alert_admins('global_register', null, 'limite_global',
          'Registos parados pelo limite global: mais de '
            || (select k.fuse_register_per_hour from private.public_request_ops_config k where k.id) || ' na última hora',
          'Os registos novos são recusados até a contagem da última hora baixar.');
      else
        perform private.pr_count('limit_global_publish', v_day, new.type_code, null, null);
        perform private.pr_alert_admins('global_publish', null, 'limite_global',
          'Publicações paradas pelo limite global: mais de '
            || (select k.fuse_publish_per_hour from private.public_request_ops_config k where k.id) || ' na última hora',
          'As publicações novas são recusadas até a contagem da última hora baixar.');
      end if;
    else
      null;
  end case;
  return null;
end;
$$;

drop trigger if exists public_requests_counters on public.public_requests;
create trigger public_requests_counters
  after insert or update of cancelled_at on public.public_requests
  for each row execute function private.trg_pr_counters_requests();
drop trigger if exists public_request_offers_counters on public.public_request_offers;
create trigger public_request_offers_counters
  after insert on public.public_request_offers
  for each row execute function private.trg_pr_counters_offers();
drop trigger if exists public_request_choices_counters on public.public_request_choices;
create trigger public_request_choices_counters
  after insert or update of confirmed_at on public.public_request_choices
  for each row execute function private.trg_pr_counters_choices();
drop trigger if exists public_request_limit_events_counters on public.public_request_limit_events;
create trigger public_request_limit_events_counters
  after insert on public.public_request_limit_events
  for each row execute function private.trg_pr_counters_limits();

-- -----------------------------------------------------------------------------
-- 6. Guardas "não se apaga": exceção da retenção
-- -----------------------------------------------------------------------------
create or replace function public.trg_public_requests_guard()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  if tg_op = 'DELETE' then
    if old.client_id = private.account_erasure_client('erase') then  -- 007a
      return old;
    end if;
    if private.pr_retention_active() then  -- 006c1 (retenção de 30 dias)
      return old;
    end if;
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

create or replace function public.trg_public_request_offers_guard()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  if tg_op = 'DELETE' then
    if private.account_erasure_client('erase') is not null then  -- 007a
      return old;
    end if;
    if private.pr_retention_active() then  -- 006c1
      return old;
    end if;
    raise exception 'A oferta não se apaga' using errcode = '42501';
  end if;
  if (new.id, new.public_request_id, new.office_id, new.created_by, new.idempotency_key, new.fingerprint,
      new.created_at)
     is distinct from
     (old.id, old.public_request_id, old.office_id, old.created_by, old.idempotency_key, old.fingerprint,
      old.created_at) then
    raise exception 'A oferta não muda de dono' using errcode = '42501';
  end if;
  if old.edited_at is not null or new.edited_at is null then
    raise exception 'A oferta só se altera uma vez' using errcode = '42501';
  end if;
  return new;
end;
$$;

create or replace function public.trg_office_client_blocks_guard()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  if tg_op = 'DELETE' then
    if old.client_id = private.account_erasure_client('erase') then  -- 007a
      return old;
    end if;
    raise exception 'O bloqueio não se apaga' using errcode = '42501';
  end if;
  if (new.id, new.office_id, new.client_id, new.blocked_by, new.blocked_at)
     is distinct from (old.id, old.office_id, old.client_id, old.blocked_by, old.blocked_at) then
    raise exception 'O bloqueio só se desfaz uma vez' using errcode = '42501';
  end if;
  -- 006c1, retenção: a ligação ao pedido apagado passa a null e mais nada muda
  if old.via_public_request_id is not null and new.via_public_request_id is null then
    if not private.pr_retention_active()
       or (new.via_ref, new.via_type_code, new.from_resumo, new.resumo_blocked_at, new.resumo_unblocked_at,
           new.from_ficha, new.ficha_blocked_at, new.ficha_blocked_by, new.unblocked_at, new.unblocked_by)
          is distinct from
          (old.via_ref, old.via_type_code, old.from_resumo, old.resumo_blocked_at, old.resumo_unblocked_at,
           old.from_ficha, old.ficha_blocked_at, old.ficha_blocked_by, old.unblocked_at, old.unblocked_by) then
      raise exception 'O bloqueio só se desfaz uma vez' using errcode = '42501';
    end if;
    return new;
  end if;
  -- Desfeito: não muda mais
  if old.unblocked_at is not null then
    raise exception 'O bloqueio só se desfaz uma vez' using errcode = '42501';
  end if;
  -- A origem do resumo só muda quando volta a ser ligada (from_resumo false -> true)
  if (new.via_public_request_id, new.via_ref, new.via_type_code, new.resumo_blocked_at)
     is distinct from (old.via_public_request_id, old.via_ref, old.via_type_code, old.resumo_blocked_at)
     and not (not old.from_resumo and new.from_resumo) then
    raise exception 'O bloqueio só se desfaz uma vez' using errcode = '42501';
  end if;
  return new;
end;
$$;

-- -----------------------------------------------------------------------------
-- 7. Filtro de contactos reforçado (D4 A, story 6.3)
-- -----------------------------------------------------------------------------
create or replace function private.offer_text_has_contact(p_text text)
returns boolean
language sql immutable set search_path = ''
as $$
  with t as (
    -- NFKC (largura total, espaço não separável), sem acentos, traços
    -- tipográficos como "-" e sem carateres invisíveis (soft hyphen, espaços
    -- e junções de largura zero, BOM): no translate, os carateres a mais da
    -- origem são apagados.
    select lower(translate(normalize(coalesce(p_text, ''), NFKC),
                           'ÁÀÂÃÄÉÈÊËÍÌÎÏÓÒÔÕÖÚÙÛÜÇáàâãäéèêëíìîïóòôõöúùûüç‐‑‒–—―−'
                             || chr(173) || chr(8203) || chr(8204) || chr(8205) || chr(8288) || chr(65279),
                           'AAAAAEEEEIIIIOOOOOUUUUCaaaaaeeeeiiiiooooouuuuc-------')) as s
  )
  select s ~ '@'
      or s ~ '\((at|arroba)\)|\[(at|arroba)\]|\marroba\M'
      or s ~ 'https?:|www\.'
      or s ~ '\m[a-z0-9-]+\.(pt|com|net|org|eu|io|info|biz|me|app|site|online|co|ly)\M'
      -- Telefone internacional: "+" ou "00" e 8 ou mais algarismos
      or s ~ '\+[[:space:]]*[0-9]([[:space:]]*-?[[:space:]]*[0-9]){7,}'
      or s ~ '\m00[[:space:]-]?[1-9]([[:space:]]*-?[[:space:]]*[0-9]){7,}'
      -- Telefone nacional: [351 | +351 | 00351] e 9 algarismos (2, 3, 8 ou 9
      -- à cabeça); entre algarismos, espaços e no máximo um "." ou "-"; não
      -- colado a outro número; não acaba em seis zeros; não é um valor em €
      or s ~ '(?<![0-9])(?<![0-9][ .,])(((\+|00)[[:space:]]*)?351[)]?[[:space:]]*[.-]?[[:space:]]*)?(?![2389]([[:space:]]*[.-]?[[:space:]]*[0-9]){2}([[:space:]]*[.-]?[[:space:]]*0){6})[2389]([[:space:]]*[.-]?[[:space:]]*[0-9]){8}(?![ .,]?[0-9])(?![[:space:]]*(€|eur))'
      or s ~ '\m(ligue|liguem|telefone|telefonem|telefonar|telemovel|telemoveis|telm|tlm|whatsapp|sms|telegram|messenger|instagram|facebook|linkedin|tiktok|youtube|google|email|mail|contacte|contactem|contactar|visite|site)\M'
      or s ~ '\me-mail\M'
      or s ~ '\m((procur|pesquis|encontr|sig|segu|contact|lig|telefon|escrev|mand|cham)[a-z]*|fale|falem)[[:space:]]*-[[:space:]]*(me|nos)\M'
      or s ~ 'whats[[:space:]]*app'
      or s ~ '\mfale[[:space:]]+(comigo|connosco|conosco)\M'
      -- 006c1: número por extenso, 7 ou mais numerais ou algarismos SOLTOS
      -- seguidos ("nove um dois tres...", "9 1 2 tres 4 5 6"); "150 / 300 / 500"
      -- não conta (cada número tem mais de um algarismo)
      or s ~ '\m(zero|uma?|dois|duas|tres|quatro|cinco|seis|sete|oito|nove|[0-9])\M([[:space:].,;:/-]+(zero|uma?|dois|duas|tres|quatro|cinco|seis|sete|oito|nove|[0-9])\M){6,}'
      -- 006c1: domínio de email sem "@" ("gmail.", "gmail ponto", "hotmail com")
      or s ~ '\m(gmail|hotmail|sapo|outlook|icloud)[[:space:]]*(\.|ponto\M|dot\M|com\M)'
  from t;
$$;
revoke execute on function private.offer_text_has_contact(text) from public, anon, authenticated;

-- -----------------------------------------------------------------------------
-- 8. Publicar: fusível global e fim da notificação imediata (D1 B, D5 A)
-- -----------------------------------------------------------------------------
create or replace function public.publish_public_request(p_idempotency_key uuid, p_type_code text,
                                                         p_answers jsonb, p_consent_version text)
returns table (outcome text, public_request_id uuid, ref text, status text, published_at timestamptz,
               open_until timestamptz, replayed boolean, retry_at timestamptz)
language plpgsql
security definer
set search_path = ''
as $$
#variable_conflict use_column
declare
  v_uid      uuid := auth.uid();
  v_lim      record;
  v_fp       text;
  v_row      public.public_requests;
  v_summary  jsonb;
  v_simpl    jsonb;
  v_use      record;
  v_fuse     integer;
  v_hour_n   integer;
begin
  if v_uid is null or private.my_role() is distinct from 'cliente' then
    raise exception 'not_authorized' using errcode = '42501';
  end if;
  if not exists (select 1 from auth.users u where u.id = v_uid and u.email_confirmed_at is not null) then
    raise exception 'email_not_confirmed' using errcode = '42501';
  end if;
  if p_idempotency_key is null then
    raise exception 'invalid_input' using errcode = '22023', detail = 'idempotency_key';
  end if;

  select * into v_lim from private.public_request_limits();

  -- Publicações do mesmo cliente em fila: limites e chave consistentes
  perform pg_advisory_xact_lock(hashtextextended('public_requests:' || v_uid::text, 0));

  v_fp := md5(coalesce(p_type_code, '') || '|' || coalesce(p_answers::text, ''));

  -- Repetição com a mesma chave: devolve o que já existe, sem efeitos
  select * into v_row from public.public_requests r
  where r.client_id = v_uid and r.idempotency_key = p_idempotency_key;
  if found then
    if v_row.fingerprint <> v_fp then
      raise exception 'idempotency_key_reused' using errcode = '22023';
    end if;
    return query select 'created'::text, v_row.id, v_row.ref, private.pr_status(v_row),
                        v_row.published_at, v_row.open_until, true, null::timestamptz;
    return;
  end if;

  -- Resumo gerado e generalizado no servidor (valida as respostas)
  select jsonb_agg(jsonb_build_object('key', b.field_key, 'ref', b.ref, 'label', b.label,
                                      'value', b.value, 'value_label', b.value_label) order by b.field_position),
         coalesce(jsonb_agg(jsonb_build_object('key', b.field_key, 'original_value', b.original_value,
                                               'original_label', b.original_label) order by b.field_position)
                  filter (where b.simplified), '[]')
    into v_summary, v_simpl
  from private.pr_build(p_type_code, p_answers) b;

  -- Consentimento: a versão em vigor
  if p_consent_version is null or p_consent_version is distinct from private.pr_text_version('publicacao') then
    raise exception 'consent_outdated' using errcode = '23514';
  end if;

  -- Limites (7.1). Recusa = linha com outcome, registada.
  select * into v_use from private.pr_client_usage(v_uid, p_type_code);
  if v_use.count_30d >= v_lim.max_per_30d or v_use.open_count >= v_lim.max_open_per_type then
    insert into public.public_request_limit_events (kind, type_code)
    values (case when v_use.count_30d >= v_lim.max_per_30d then 'monthly_limit' else 'type_limit' end,
            p_type_code);
    outcome := case when v_use.count_30d >= v_lim.max_per_30d then 'monthly_limit' else 'type_limit' end;
    retry_at := greatest(case when v_use.count_30d >= v_lim.max_per_30d then v_use.retry_30d end,
                         case when v_use.open_count >= v_lim.max_open_per_type then v_use.open_retry_at end);
    return next;
    return;
  end if;

  -- 006c1: fusível global (7.2, D5 A). Total da plataforma na última hora.
  perform pg_advisory_xact_lock(hashtextextended('public_requests:fuse', 0));
  select c.fuse_publish_per_hour into v_fuse from private.public_request_ops_config c where c.id;
  select count(*)::integer into v_hour_n from public.public_requests r
  where r.published_at > now() - interval '1 hour';
  if v_hour_n >= coalesce(v_fuse, 20) then
    insert into public.public_request_limit_events (kind, type_code) values ('global_limit', p_type_code);
    outcome := 'global_limit';
    select r.published_at + interval '1 hour' into retry_at
    from public.public_requests r
    where r.published_at > now() - interval '1 hour'
    order by r.published_at, r.id
    offset greatest(v_hour_n - coalesce(v_fuse, 20), 0) limit 1;
    retry_at := coalesce(retry_at, now() + interval '1 hour');
    return next;
    return;
  end if;

  insert into public.public_requests (ref, client_id, type_code, district, answers, summary, simplified,
                                      consent_version, idempotency_key, fingerprint, published_at, open_until)
  values (private.pr_new_ref(), v_uid, p_type_code, p_answers ->> 'district', p_answers, v_summary, v_simpl,
          p_consent_version, p_idempotency_key, v_fp, now(), now() + make_interval(hours => v_lim.open_hours))
  returning * into v_row;

  insert into public.public_request_audit (action, public_request_id, client_id, actor_id)
  values ('published', v_row.id, v_uid, v_uid);

  -- 006c1 (D1 B): os escritórios elegíveis recebem o lote horário da tarefa
  -- agendada ("n novos pedidos públicos"), não uma notificação por pedido.

  return query select 'created'::text, v_row.id, v_row.ref, private.pr_status(v_row),
                      v_row.published_at, v_row.open_until, false, null::timestamptz;
end;
$$;

-- -----------------------------------------------------------------------------
-- 9. Registo: fusível global (claim_register_slot) e contador 'registered'
-- -----------------------------------------------------------------------------
create or replace function public.claim_register_slot(p_bucket text, p_key_hash text)
returns integer
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_max    integer;
  v_count  integer;
  v_oldest timestamptz;
  v_fuse   integer;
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

  -- 006c1: fusível global dos registos (7.2, D5 A): tentativas aceites (cada
  -- uma é um link mágico) de toda a plataforma na última hora
  if p_bucket = 'email' then
    perform pg_advisory_xact_lock(hashtextextended('register_attempts:fuse', 0));
    select c.fuse_register_per_hour into v_fuse from private.public_request_ops_config c where c.id;
    select count(*)::integer, min(a.created_at) into v_count, v_oldest
    from public.register_attempts a
    where a.bucket = 'email' and not a.refused and a.created_at > now() - interval '1 hour';
    if v_count >= coalesce(v_fuse, 60) then
      insert into public.register_attempts (bucket, key_hash, refused) values (p_bucket, p_key_hash, true);
      insert into public.public_request_limit_events (kind, type_code) values ('global_limit', null);
      return greatest(1, ceil(extract(epoch from (v_oldest + interval '1 hour' - now())))::integer);
    end if;
  end if;

  insert into public.register_attempts (bucket, key_hash) values (p_bucket, p_key_hash);
  return 0;
end;
$$;

create or replace function private.trg_auth_complete_registration()
returns trigger
language plpgsql
security definer
set search_path = ''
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
      -- 006c1: registo aberto concluído (conta nova), sem dados
      perform private.pr_count('registered', private.pr_today(), null, null, null);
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

-- -----------------------------------------------------------------------------
-- 10. Bloqueio: resumo (006b, adaptado) e ficha (novo)
-- -----------------------------------------------------------------------------
create or replace function public.block_public_request_client(p_public_request_id uuid)
returns table (block_id uuid, ref text, type_code text, type_name text, blocked_at timestamptz, replayed boolean)
language plpgsql
security definer
set search_path = ''
as $$
#variable_conflict use_column
declare
  v_uid     uuid := auth.uid();
  v_office  uuid;
  v_pr      public.public_requests;
  v_b       public.office_client_blocks;
  v_has     boolean;
  v_ok      boolean;
  v_unav    uuid[];
begin
  if v_uid is null or private.my_role() is distinct from 'mediador' then
    raise exception 'not_authorized' using errcode = '42501';
  end if;
  v_office := private.my_office_id();
  if v_office is null then
    raise exception 'not_authorized' using errcode = '42501';
  end if;
  select * into v_pr from public.public_requests r where r.id = p_public_request_id;
  if not found then
    raise exception 'request_not_found' using errcode = 'P0002';
  end if;

  perform pg_advisory_xact_lock(hashtextextended('office_block:' || v_office::text || ':' || v_pr.client_id::text, 0));

  select * into v_b from public.office_client_blocks b
  where b.office_id = v_office and b.client_id = v_pr.client_id and b.unblocked_at is null;
  v_has := found;

  -- Repetição: só pelo mesmo pedido onde foi feito (não confirma outros
  -- pedidos da mesma pessoa)
  if v_has and v_b.from_resumo then
    if v_b.via_public_request_id is distinct from v_pr.id then
      raise exception 'request_not_found' using errcode = 'P0002';
    end if;
    return query select v_b.id, v_b.via_ref, v_b.via_type_code, t.name, v_b.resumo_blocked_at, true
                 from public.insurance_types t where t.code = v_b.via_type_code;
    return;
  end if;

  -- Elegível: vê o pedido (aqui não há bloqueio pelo resumo; o da ficha só
  -- exclui os pedidos publicados depois dele) ou tem uma oferta por escolher nele
  v_ok := private.pr_office_sees(v_office, v_pr)
          or exists (select 1 from public.public_request_offers o
                     where o.public_request_id = v_pr.id and o.office_id = v_office
                       and v_pr.cancelled_at is null
                       and not exists (select 1 from public.public_request_choices c
                                       where c.offer_id = o.id and c.superseded_at is null));
  if not v_ok then
    raise exception 'request_not_found' using errcode = 'P0002';
  end if;

  -- D7: pedidos desta pessoa com uma oferta por escolher deste escritório
  -- (passam a "Já não disponível"); se o escritório está suspenso já estavam
  if not exists (select 1 from public.public_request_office_settings s
                 where s.office_id = v_office and s.suspended_at is not null) then
    select array_agg(distinct q.public_request_id) into v_unav
    from private.pr_office_pending_offers(v_office) q where q.client_id = v_pr.client_id;
  end if;

  if v_has then
    -- 006c1: já bloqueado pela ficha: liga a origem do resumo à mesma linha
    -- (resposta igual à de um bloqueio novo; não revela a ligação)
    update public.office_client_blocks b
       set from_resumo = true, via_public_request_id = v_pr.id, via_ref = v_pr.ref,
           via_type_code = v_pr.type_code, resumo_blocked_at = now(), resumo_unblocked_at = null
     where b.id = v_b.id
    returning * into v_b;
  else
    insert into public.office_client_blocks (office_id, client_id, via_public_request_id, blocked_by,
                                             via_ref, via_type_code, from_resumo, resumo_blocked_at)
    values (v_office, v_pr.client_id, v_pr.id, v_uid, v_pr.ref, v_pr.type_code, true, now())
    returning * into v_b;
  end if;

  insert into public.public_request_offer_audit (action, public_request_id, client_id, office_id, actor_id)
  values ('client_blocked', v_pr.id, v_pr.client_id, v_office, v_uid);
  perform private.pr_notify_offer_unavailable(v_unav);

  return query select v_b.id, v_b.via_ref, v_b.via_type_code, t.name, v_b.resumo_blocked_at, false
               from public.insurance_types t where t.code = v_b.via_type_code;
end;
$$;

create or replace function public.unblock_public_request_client(p_block_id uuid)
returns table (block_id uuid, unblocked_at timestamptz, replayed boolean)
language plpgsql
security definer
set search_path = ''
as $$
#variable_conflict use_column
declare
  v_uid     uuid := auth.uid();
  v_office  uuid;
  v_b       public.office_client_blocks;
begin
  if v_uid is null or private.my_role() is distinct from 'mediador' then
    raise exception 'not_authorized' using errcode = '42501';
  end if;
  v_office := private.my_office_id();
  if v_office is null then
    raise exception 'not_authorized' using errcode = '42501';
  end if;
  select * into v_b from public.office_client_blocks b
  where b.id = p_block_id and b.office_id = v_office and b.via_ref is not null
  for update;
  if not found then
    raise exception 'block_not_found' using errcode = 'P0002';
  end if;
  if not v_b.from_resumo then
    return query select v_b.id, coalesce(v_b.resumo_unblocked_at, v_b.unblocked_at), true;
    return;
  end if;
  -- Só a origem do resumo; um bloqueio pela ficha da mesma pessoa continua
  update public.office_client_blocks b
     set from_resumo = false, resumo_unblocked_at = now(),
         unblocked_at = case when b.from_ficha then null else now() end,
         unblocked_by = case when b.from_ficha then null else v_uid end
   where b.id = v_b.id
  returning * into v_b;
  insert into public.public_request_offer_audit (action, public_request_id, client_id, office_id, actor_id)
  values ('client_unblocked', v_b.via_public_request_id, v_b.client_id, v_office, v_uid);
  return query select v_b.id, v_b.resumo_unblocked_at, false;
end;
$$;

create or replace function public.list_public_request_blocks()
returns table (block_id uuid, ref text, type_code text, type_name text, blocked_at timestamptz)
language sql
stable
security definer
set search_path = ''
as $$
  select b.id, b.via_ref, b.via_type_code, t.name, b.resumo_blocked_at
  from public.office_client_blocks b
  join public.insurance_types t on t.code = b.via_type_code
  where private.my_role() = 'mediador'
    and b.office_id = private.my_office_id()
    and b.unblocked_at is null
    and b.from_resumo
  order by b.resumo_blocked_at desc, b.id;
$$;

-- 10.0 Decisão do lead (10/12, 6.2): o bloqueio pela ficha só vale para os
--      pedidos públicos publicados DEPOIS dele (os já visíveis continuam até
--      fecharem, e as ofertas já dadas neles continuam disponíveis). Senão o
--      escritório comparava a lista antes e depois e ligava a pessoa ao resumo.
--      * private.pr_client_blocked passa a ser só a origem "resumo" (é a que
--        todos os caminhos dos pedidos públicos da 006b usam: lista, resumo,
--        ofertas, "As minhas ofertas", Já não disponível);
--      * a origem "ficha" entra na exclusão fixada na publicação
--        (excluded_office_ids, como a P3), por isso só toca pedidos novos e
--        não volta a mostrá-los ao desbloquear;
--      * os pedidos diretos (005a) usam private.pr_client_blocked_any (as
--        duas origens), como antes.
create or replace function private.pr_client_blocked(p_office uuid, p_client uuid)
returns boolean
language sql stable set search_path = ''
as $$
  select exists (select 1 from public.office_client_blocks b
                 where b.office_id = p_office and b.client_id = p_client
                   and b.unblocked_at is null and b.from_resumo);
$$;

create or replace function private.pr_client_blocked_any(p_office uuid, p_client uuid)
returns boolean
language sql stable set search_path = ''
as $$
  select exists (select 1 from public.office_client_blocks b
                 where b.office_id = p_office and b.client_id = p_client and b.unblocked_at is null);
$$;

create or replace function public.trg_public_requests_exclusions()
returns trigger
language plpgsql set search_path = ''
as $$
begin
  -- 006a2 (P3): concessão ativa ou pendente; 006c1: bloqueio ativo pela ficha
  new.excluded_office_ids := coalesce(
    (select array_agg(distinct x.office_id order by x.office_id)
     from (select g.office_id from public.consent_grants g
           where g.client_id = new.client_id and g.status in ('ativa', 'pendente')
           union all
           select b.office_id from public.office_client_blocks b
           where b.client_id = new.client_id and b.unblocked_at is null and b.from_ficha) x),
    '{}');
  return new;
end;
$$;
comment on column public.public_requests.excluded_office_ids is
  '006a2: escritórios com concessão ativa ou pendente do cliente no instante da publicação; 006c1: e os que o bloquearam pela ficha. Nunca veem o pedido. Fixado no INSERT (trigger), imutável.';

-- Pedidos diretos (005a, versão da 006b): as duas origens do bloqueio
create or replace function public.client_request_offices()
returns table (office_id uuid, office_name text, access text, selectable boolean,
               unavailable_reason text, grant_id uuid, access_since timestamptz,
               requested_at timestamptz, withdrawn_at timestamptz,
               open_type_codes text[], previous_type_names text[])
language sql stable security definer set search_path = ''
as $$
  with me as (
    select auth.uid() as uid where private.my_role() = 'cliente'
  ),
  -- Por escritório: a concessão aberta (pendente/ativa) se houver; senão a última fechada
  g as (
    select distinct on (cg.office_id)
           cg.office_id, cg.id, cg.status, cg.created_at, cg.accepted_at, cg.withdrawn_at
    from public.consent_grants cg
    join me on cg.client_id = me.uid
    order by cg.office_id, (cg.status in ('pendente', 'ativa')) desc, cg.created_at desc, cg.id
  )
  select g.office_id, o.name, g.status::text,
         g.status = 'ativa' and not private.pr_client_blocked_any(g.office_id, (select uid from me)),
         case
           when g.status = 'ativa' and private.pr_client_blocked_any(g.office_id, (select uid from me)) then 'not_accepting'
           when g.status = 'ativa' then null
           else g.status::text
         end,
         g.id,
         case when g.status = 'ativa' then g.accepted_at end,
         case when g.status = 'pendente' then g.created_at end,
         case when g.status = 'retirada' then g.withdrawn_at end,
         case when g.status = 'ativa' then
           coalesce((select array_agg(distinct q.insurance_type_code order by q.insurance_type_code)
                     from public.requests q
                     join public.request_recipients r on r.request_id = q.id and r.office_id = g.office_id
                     where q.client_id = (select uid from me) and q.stage between 1 and 3), '{}')
         else '{}'::text[] end,
         case when g.status = 'retirada' then
           coalesce((select array_agg(distinct q.type_name order by q.type_name)
                     from public.requests q
                     join public.request_recipients r on r.request_id = q.id and r.office_id = g.office_id
                     where q.client_id = (select uid from me)), '{}')
         else '{}'::text[] end
  from g
  join public.offices o on o.id = g.office_id
  where g.status in ('ativa', 'pendente', 'retirada')
  order by (g.status = 'ativa') desc, o.name, g.office_id;
$$;


create or replace function public.create_client_requests(
  p_idempotency_key uuid,
  p_office_ids uuid[],
  p_type_codes text[],
  p_note text default null
)
returns table (outcome text, batch_id uuid, request_id uuid, office_id uuid, office_name text,
               type_code text, type_name text, created_at timestamptz, replayed boolean,
               retry_at timestamptz)
language plpgsql volatile security definer set search_path = ''
as $$
#variable_conflict use_column
declare
  v_uid         uuid := auth.uid();
  v_lim         record;
  v_note        text;
  v_fp          text;
  v_batch       uuid;
  v_batch_fp    text;
  v_office      uuid;
  v_office_bat  uuid;
  v_code        text;
  v_sends       integer;
  v_retry       timestamptz;
  v_open        integer;
  v_offices     uuid[];
  v_types       text[];
  v_bad         text;
begin
  -- Quem chama: cliente com email confirmado
  if v_uid is null or private.my_role() is distinct from 'cliente' then
    raise exception 'not_authorized' using errcode = '42501';
  end if;
  if not exists (select 1 from auth.users u where u.id = v_uid and u.email_confirmed_at is not null) then
    raise exception 'email_not_confirmed' using errcode = '42501';
  end if;
  if p_idempotency_key is null then
    raise exception 'invalid_input' using errcode = '22023', detail = 'idempotency_key';
  end if;

  select * into v_lim from private.client_request_limits();

  -- Envios do mesmo cliente em fila: limites e chave consistentes
  perform pg_advisory_xact_lock(hashtextextended('client_requests:' || v_uid::text, 0));

  -- Conteúdo normalizado (a ordem não conta) e impressão digital
  v_note := nullif(btrim(coalesce(p_note, '')), '');
  v_fp := md5(coalesce((select string_agg(x::text, ',' order by x::text) from unnest(p_office_ids) x), '')
              || '|' || coalesce((select string_agg(t, ',' order by t) from unnest(p_type_codes) t), '')
              || '|' || coalesce(v_note, ''));

  -- Repetição com a mesma chave: devolve o que já foi criado, sem efeitos
  select b.id, b.fingerprint into v_batch, v_batch_fp
  from public.client_request_batches b
  where b.client_id = v_uid and b.idempotency_key = p_idempotency_key;
  if found then
    if v_batch_fp <> v_fp then
      raise exception 'idempotency_key_reused' using errcode = '22023';
    end if;
    return query
      select 'created'::text, bi.batch_id, q.id, r.office_id, o.name, q.insurance_type_code, q.type_name,
             q.created_at, true, null::timestamptz
      from public.client_request_batch_items bi
      join public.requests q on q.id = bi.request_id
      join public.request_recipients r on r.request_id = q.id
      join public.offices o on o.id = r.office_id
      join public.insurance_types t on t.code = q.insurance_type_code
      where bi.batch_id = v_batch and bi.added_via = 'pedido'
      order by o.name, r.office_id, t.sort_order;
    return;
  end if;

  -- Forma: escritórios
  if p_office_ids is null or cardinality(p_office_ids) < 1 or cardinality(p_office_ids) > v_lim.max_offices
     or array_position(p_office_ids, null) is not null
     or (select count(distinct x) from unnest(p_office_ids) x) <> cardinality(p_office_ids) then
    raise exception 'invalid_input' using errcode = '22023', detail = 'offices';
  end if;
  -- Forma: tipos (do catálogo, ativos, sem repetir)
  if p_type_codes is null or cardinality(p_type_codes) < 1 or cardinality(p_type_codes) > v_lim.max_types
     or array_position(p_type_codes, null) is not null
     or (select count(distinct t) from unnest(p_type_codes) t) <> cardinality(p_type_codes) then
    raise exception 'invalid_input' using errcode = '22023', detail = 'types';
  end if;
  select t into v_bad from unnest(p_type_codes) t
  where not exists (select 1 from public.insurance_types it where it.code = t and it.active)
  limit 1;
  if v_bad is not null then
    raise exception 'invalid_input' using errcode = '22023', detail = left(v_bad, 50);
  end if;
  -- Nota
  if v_note is not null and char_length(v_note) > v_lim.note_max then
    raise exception 'note_too_long' using errcode = '22001', detail = v_lim.note_max::text;
  end if;

  -- Ordem estável: escritório por nome, tipo pela ordem do catálogo
  select array_agg(o.id order by o.name, o.id) into v_offices
  from public.offices o where o.id = any (p_office_ids);
  if cardinality(coalesce(v_offices, '{}')) <> cardinality(p_office_ids) then
    -- id de escritório que não existe: a mesma resposta de "sem concessão"
    select x into v_office from unnest(p_office_ids) x
    where not exists (select 1 from public.offices o where o.id = x) limit 1;
    raise exception 'office_not_available' using errcode = '42501', detail = v_office::text;
  end if;
  select array_agg(it.code order by it.sort_order) into v_types
  from public.insurance_types it where it.code = any (p_type_codes);

  -- Concessão ATIVA em cada escritório, agora (FOR SHARE: uma retirada em
  -- simultâneo espera). Um escritório sem concessão = nada é criado.
  foreach v_office in array v_offices loop
    perform 1 from public.consent_grants g
    where g.client_id = v_uid and g.office_id = v_office and g.status = 'ativa'
    for share;
    if not found then
      raise exception 'office_not_available' using errcode = '42501', detail = v_office::text;
    end if;
    -- 006b: o escritório bloqueou a cliente -> nada é criado
    if private.pr_client_blocked_any(v_office, v_uid) then
      raise exception 'office_not_accepting' using errcode = '42501', detail = v_office::text;
    end if;
  end loop;

  -- Limites do cliente (6.1). Recusa = linha com outcome, registada.
  select w.sends, w.retry_at into v_sends, v_retry from private.client_send_window(v_uid) w;
  if v_sends >= v_lim.max_sends_24h then
    insert into public.client_request_limit_events (kind) values ('daily_limit');
    outcome := 'daily_limit';
    retry_at := v_retry;
    return next;
    return;
  end if;
  v_open := private.client_open_request_count(v_uid);
  if v_open + cardinality(v_offices) * cardinality(v_types) > v_lim.max_open then
    insert into public.client_request_limit_events (kind) values ('open_limit');
    outcome := 'open_limit';
    return next;
    return;
  end if;

  -- Criação (tudo ou nada: qualquer erro desfaz a transação inteira)
  insert into public.client_request_batches (client_id, idempotency_key, fingerprint, note)
  values (v_uid, p_idempotency_key, v_fp, v_note)
  returning id into v_batch;

  foreach v_office in array v_offices loop
    v_office_bat := gen_random_uuid();  -- requests.batch_id: lote deste escritório
    foreach v_code in array v_types loop
      perform private.add_client_request(v_batch, v_office_bat, v_uid, v_office, v_code, v_note, 'pedido');
    end loop;
  end loop;

  return query
    select 'created'::text, bi.batch_id, q.id, r.office_id, o.name, q.insurance_type_code, q.type_name,
           q.created_at, false, null::timestamptz
    from public.client_request_batch_items bi
    join public.requests q on q.id = bi.request_id
    join public.request_recipients r on r.request_id = q.id
    join public.offices o on o.id = r.office_id
    join public.insurance_types t on t.code = q.insurance_type_code
    where bi.batch_id = v_batch
    order by o.name, r.office_id, t.sort_order;
end;
$$;

-- 10.1 Ficha: estado do bloqueio (só a origem "ficha")
create or replace function public.get_client_block(p_client_id uuid)
returns table (client_id uuid, blocked boolean, blocked_at timestamptz)
language plpgsql
stable
security definer
set search_path = ''
as $$
#variable_conflict use_column
declare
  v_office uuid;
begin
  if auth.uid() is null or private.my_role() is distinct from 'mediador' then
    return;
  end if;
  v_office := private.my_office_id();
  if v_office is null or p_client_id is null
     or not exists (select 1 from public.consent_grants g where g.client_id = p_client_id and g.office_id = v_office) then
    return;
  end if;
  return query
  select p_client_id, coalesce(b.from_ficha, false), case when b.from_ficha then b.ficha_blocked_at end
  from (select 1) one
  left join public.office_client_blocks b
    on b.office_id = v_office and b.client_id = p_client_id and b.unblocked_at is null;
end;
$$;

-- 10.2 Ficha: Bloquear (com concessão ativa)
create or replace function public.block_client(p_client_id uuid)
returns table (client_id uuid, blocked boolean, blocked_at timestamptz, replayed boolean)
language plpgsql
security definer
set search_path = ''
as $$
#variable_conflict use_column
declare
  v_uid     uuid := auth.uid();
  v_office  uuid;
  v_b       public.office_client_blocks;
begin
  if v_uid is null or private.my_role() is distinct from 'mediador' then
    raise exception 'not_authorized' using errcode = '42501';
  end if;
  v_office := private.my_office_id();
  if v_office is null then
    raise exception 'not_authorized' using errcode = '42501';
  end if;
  if p_client_id is null or not private.has_active_grant(p_client_id, v_office) then
    raise exception 'client_not_found' using errcode = 'P0002';
  end if;

  perform pg_advisory_xact_lock(hashtextextended('office_block:' || v_office::text || ':' || p_client_id::text, 0));

  select * into v_b from public.office_client_blocks b
  where b.office_id = v_office and b.client_id = p_client_id and b.unblocked_at is null
  for update;
  if found then
    if v_b.from_ficha then
      return query select p_client_id, true, v_b.ficha_blocked_at, true;
      return;
    end if;
    -- Já bloqueado pelo resumo: a mesma linha ganha a origem da ficha
    update public.office_client_blocks b
       set from_ficha = true, ficha_blocked_at = now(), ficha_blocked_by = v_uid
     where b.id = v_b.id
    returning * into v_b;
  else
    insert into public.office_client_blocks (office_id, client_id, blocked_by, from_ficha, ficha_blocked_at,
                                             ficha_blocked_by)
    values (v_office, p_client_id, v_uid, true, now(), v_uid)
    returning * into v_b;
  end if;

  insert into public.public_request_offer_audit (action, client_id, office_id, actor_id)
  values ('client_blocked_profile', p_client_id, v_office, v_uid);

  return query select p_client_id, true, v_b.ficha_blocked_at, false;
end;
$$;

-- 10.3 Ficha: Desbloquear (só a origem "ficha"; com qualquer concessão, também retirada)
create or replace function public.unblock_client(p_client_id uuid)
returns table (client_id uuid, blocked boolean, unblocked_at timestamptz, replayed boolean)
language plpgsql
security definer
set search_path = ''
as $$
#variable_conflict use_column
declare
  v_uid     uuid := auth.uid();
  v_office  uuid;
  v_b       public.office_client_blocks;
  v_now     timestamptz := now();
begin
  if v_uid is null or private.my_role() is distinct from 'mediador' then
    raise exception 'not_authorized' using errcode = '42501';
  end if;
  v_office := private.my_office_id();
  if v_office is null then
    raise exception 'not_authorized' using errcode = '42501';
  end if;
  if p_client_id is null
     or not exists (select 1 from public.consent_grants g where g.client_id = p_client_id and g.office_id = v_office) then
    raise exception 'client_not_found' using errcode = 'P0002';
  end if;

  perform pg_advisory_xact_lock(hashtextextended('office_block:' || v_office::text || ':' || p_client_id::text, 0));

  select * into v_b from public.office_client_blocks b
  where b.office_id = v_office and b.client_id = p_client_id and b.unblocked_at is null and b.from_ficha
  for update;
  if not found then
    -- Sem bloqueio pela ficha (também quando só há um do resumo): já está
    return query select p_client_id, false, null::timestamptz, true;
    return;
  end if;

  update public.office_client_blocks b
     set from_ficha = false,
         unblocked_at = case when b.from_resumo then null else v_now end,
         unblocked_by = case when b.from_resumo then null else v_uid end
   where b.id = v_b.id;

  insert into public.public_request_offer_audit (action, client_id, office_id, actor_id)
  values ('client_unblocked_profile', p_client_id, v_office, v_uid);

  return query select p_client_id, false, v_now, false;
end;
$$;

-- -----------------------------------------------------------------------------
-- 11. Admin: suspender e reativar a receção (8.2, 4.2; D2 B)
-- -----------------------------------------------------------------------------
-- Aviso D7 (gate 2, decisão 7 A): o cliente de cada pedido indicado recebe 1
-- aviso "Uma oferta deixou de estar disponível: {tipo}", sem escritório nem
-- motivo (suspensão ou bloqueio). Separável pela configuração.
create or replace function private.pr_notify_offer_unavailable(p_public_request_ids uuid[])
returns integer
language plpgsql volatile security definer set search_path = ''
as $$
declare
  v_r record;
  v_n integer := 0;
begin
  if not coalesce((select k.notify_client_offer_unavailable from private.public_request_ops_config k where k.id), false) then
    return 0;
  end if;
  for v_r in
    select r.id, r.client_id, t.name as type_name
    from public.public_requests r
    join public.insurance_types t on t.code = r.type_code
    where r.id = any (coalesce(p_public_request_ids, '{}'))
    order by r.id
  loop
    perform private.notify(v_r.client_id, 'pedido_publico_oferta_indisponivel',
      'Uma oferta deixou de estar disponível: ' || v_r.type_name,
      'Abra o pedido para ver as ofertas que pode escolher.', 'public_request', v_r.id);
    v_n := v_n + 1;
  end loop;
  return v_n;
end;
$$;

-- Ofertas "por escolher" de um escritório: as que passam a "Já não disponível"
-- ao suspender (pedido ainda a receber escolha, oferta sem escolha, dentro da
-- validade, sem bloqueio pelo resumo). Só para o admin e para a suspensão.
create or replace function private.pr_office_pending_offers(p_office uuid)
returns table (offer_id uuid, public_request_id uuid, client_id uuid, type_code text)
language sql stable security definer set search_path = ''
as $$
  select o.id, r.id, r.client_id, r.type_code
  from public.public_request_offers o
  join public.public_requests r on r.id = o.public_request_id
  cross join lateral private.pr_state(r) st
  where o.office_id = p_office
    and r.cancelled_at is null
    and st.status in ('com_ofertas', 'para_escolher')
    and o.valid_until >= private.pr_today()
    and not exists (select 1 from public.public_request_choices c where c.offer_id = o.id)
    and not private.pr_client_blocked(p_office, r.client_id)
  order by r.id, o.id;
$$;

drop function if exists public.admin_suspend_office_public_requests(uuid);
drop function if exists public.admin_reactivate_office_public_requests(uuid);
drop function if exists private.pr_admin_suspension(uuid, boolean);

create function private.pr_admin_suspension(p_office_id uuid, p_suspend boolean)
returns table (office_id uuid, suspended boolean, suspended_at timestamptz, pending_offers integer, replayed boolean)
language plpgsql
security definer
set search_path = ''
as $$
#variable_conflict use_column
declare
  v_uid  uuid := auth.uid();
  v_s    public.public_request_office_settings;
  v_cfg  private.public_request_ops_config;
  v_n    integer;
  v_m    uuid;
begin
  if v_uid is null or private.my_role() is distinct from 'admin' then
    raise exception 'not_authorized' using errcode = '42501';
  end if;
  select * into v_s from public.public_request_office_settings s where s.office_id = p_office_id for update;
  if not found then
    raise exception 'office_not_found' using errcode = 'P0002';
  end if;
  select count(*)::integer into v_n from private.pr_office_pending_offers(v_s.office_id);
  if (v_s.suspended_at is not null) = p_suspend then
    return query select v_s.office_id, v_s.suspended_at is not null, v_s.suspended_at, v_n, true;
    return;
  end if;
  update public.public_request_office_settings s
     set suspended_at = case when p_suspend then now() end
   where s.office_id = v_s.office_id
  returning * into v_s;
  insert into public.public_request_audit (action, office_id, actor_id)
  values (case when p_suspend then 'office_suspended' else 'office_reactivated' end, v_s.office_id, v_uid);

  select * into v_cfg from private.public_request_ops_config k where k.id;
  -- Aviso D6 (design, decisão 6; separável pela configuração): os mediadores
  -- do escritório
  if coalesce(v_cfg.notify_office_suspension, false) then
    for v_m in select x from private.pr_office_mediators(v_s.office_id) x loop
      if p_suspend then
        perform private.notify(v_m, 'pedidos_publicos_suspensos',
          'A receção de pedidos públicos foi suspensa pela administração',
          'O escritório não vê pedidos novos nem pode dar ofertas. As escolhas em curso seguem: pode confirmar o prémio.',
          null, null);
      else
        perform private.notify(v_m, 'pedidos_publicos_reativados',
          'A receção de pedidos públicos foi reativada pela administração',
          'O escritório volta a ver os pedidos públicos dos tipos e distritos escolhidos e a poder dar ofertas.',
          null, null);
      end if;
    end loop;
  end if;
  -- Aviso D7 (gate 2, decisão 7 A): o cliente de cada pedido com uma oferta
  -- por escolher deste escritório, 1 por pedido. Só na suspensão.
  if p_suspend then
    perform private.pr_notify_offer_unavailable(
      (select array_agg(distinct q.public_request_id) from private.pr_office_pending_offers(v_s.office_id) q));
  end if;

  return query select v_s.office_id, v_s.suspended_at is not null, v_s.suspended_at, v_n, false;
end;
$$;

create function public.admin_suspend_office_public_requests(p_office_id uuid)
returns table (office_id uuid, suspended boolean, suspended_at timestamptz, pending_offers integer, replayed boolean)
language sql
volatile
security definer
set search_path = ''
as $$
  select * from private.pr_admin_suspension(p_office_id, true);
$$;

create function public.admin_reactivate_office_public_requests(p_office_id uuid)
returns table (office_id uuid, suspended boolean, suspended_at timestamptz, pending_offers integer, replayed boolean)
language sql
volatile
security definer
set search_path = ''
as $$
  select * from private.pr_admin_suspension(p_office_id, false);
$$;

-- Mediador: desde quando o seu escritório está suspenso (aviso da página;
-- get_office_public_settings da 006a só tem o booleano). 0 linhas sem escritório.
create or replace function public.get_office_public_suspension()
returns table (suspended boolean, suspended_at timestamptz)
language sql
stable
security definer
set search_path = ''
as $$
  select s.suspended_at is not null, s.suspended_at
  from public.public_request_office_settings s
  where private.my_role() = 'mediador'
    and s.office_id = private.my_office_id();
$$;

-- -----------------------------------------------------------------------------
-- 12. Leituras: Os meus números (mediador) e painel (admin)
-- -----------------------------------------------------------------------------
create or replace function public.get_office_public_stats(p_period text default '30d')
returns table (period text, since date, until date, offers integer, chosen integer, confirmed integer,
               confirmed_above integer, median_offer_seconds integer, timed_offers integer, offers_all integer)
language plpgsql
stable
security definer
set search_path = ''
as $$
#variable_conflict use_column
declare
  v_office uuid;
  v_since  date;
begin
  if auth.uid() is null or private.my_role() is distinct from 'mediador' then
    return;
  end if;
  v_office := private.my_office_id();
  if v_office is null then
    return;
  end if;
  v_since := private.pr_period_since(p_period);
  return query
  select p_period, v_since, private.pr_today(),
         coalesce(sum(c.n) filter (where c.event = 'offer' and (v_since is null or c.day >= v_since)), 0)::integer,
         coalesce(sum(c.n) filter (where c.event = 'chosen' and (v_since is null or c.day >= v_since)), 0)::integer,
         coalesce(sum(c.n) filter (where c.event in ('confirmed_within', 'confirmed_above')
                                     and (v_since is null or c.day >= v_since)), 0)::integer,
         coalesce(sum(c.n) filter (where c.event = 'confirmed_above' and (v_since is null or c.day >= v_since)), 0)::integer,
         (select round(percentile_cont(0.5) within group (order by d.seconds))::integer
            from public.public_request_offer_durations d
           where d.office_id = v_office and (v_since is null or d.day >= v_since)),
         (select count(*)::integer from public.public_request_offer_durations d
           where d.office_id = v_office and (v_since is null or d.day >= v_since)),
         -- Desde o início: 0 = "nunca deu ofertas" (frase em vez dos zeros, gate 2 D2 A)
         coalesce(sum(c.n) filter (where c.event = 'offer'), 0)::integer
  from public.public_request_counters c
  where c.office_id = v_office;
end;
$$;

-- Escritórios com a marca de 30% (8.3): confirmações de sempre
create or replace function private.pr_office_confirm_totals()
returns table (office_id uuid, confirmed_all integer, confirmed_above_all integer, flagged boolean)
language sql
stable
security definer
set search_path = ''
as $$
  with t as (
    select c.office_id,
           coalesce(sum(c.n) filter (where c.event in ('confirmed_within', 'confirmed_above')), 0)::integer as tot,
           coalesce(sum(c.n) filter (where c.event = 'confirmed_above'), 0)::integer as above
    from public.public_request_counters c
    where c.office_id is not null and c.event in ('confirmed_within', 'confirmed_above')
    group by c.office_id
  )
  select t.office_id, t.tot, t.above,
         t.tot >= cfg.above_max_flag_min and t.above * 100 > cfg.above_max_flag_pct * t.tot
  from t cross join private.public_request_ops_config cfg
  where cfg.id;
$$;

create or replace function public.admin_public_request_overview(p_period text default '30d')
returns table (period text, since date, registered integer, published integer, offers integer, chosen integer,
               confirmed_within integer, confirmed_above integer, no_offers integer, cancelled integer,
               expired integer, limit_type integer, limit_monthly integer, limit_read integer,
               limit_global_publish integer, limit_global_register integer, task_failures integer,
               median_offer_seconds integer, offices_adhering integer, offices_enabled integer,
               offices_suspended integer, offices_flagged integer, publish_last_hour integer,
               publish_fuse_limit integer, register_last_hour integer, register_fuse_limit integer,
               last_tick_at timestamptz, last_retention_at timestamptz,
               publish_stopped_since timestamptz, publish_refused_last_hour integer,
               register_stopped_since timestamptz, register_refused_last_hour integer,
               task_failures_24h integer, offices_read_limited integer)
language plpgsql
stable
security definer
set search_path = ''
as $$
#variable_conflict use_column
declare
  v_since date;
begin
  if auth.uid() is null or private.my_role() is distinct from 'admin' then
    return;
  end if;
  v_since := private.pr_period_since(p_period);
  return query
  with c as (
    select x.event, sum(x.n)::integer as n
    from public.public_request_counters x
    where v_since is null or x.day >= v_since
    group by x.event
  ),
  cfg as (select * from private.public_request_ops_config k where k.id),
  hp as (select count(*)::integer as n from public.public_requests r where r.published_at > now() - interval '1 hour'),
  hr as (select count(*)::integer as n from public.register_attempts a
         where a.bucket = 'email' and not a.refused and a.created_at > now() - interval '1 hour'),
  gp as (select min(e.created_at) as first_at, count(*)::integer as n from public.public_request_limit_events e
         where e.kind = 'global_limit' and e.type_code is not null and e.created_at > now() - interval '1 hour'),
  gr as (select min(e.created_at) as first_at, count(*)::integer as n from public.public_request_limit_events e
         where e.kind = 'global_limit' and e.type_code is null and e.created_at > now() - interval '1 hour')
  select p_period, v_since,
         coalesce((select n from c where c.event = 'registered'), 0),
         coalesce((select n from c where c.event = 'published'), 0),
         coalesce((select n from c where c.event = 'offer'), 0),
         coalesce((select n from c where c.event = 'chosen'), 0),
         coalesce((select n from c where c.event = 'confirmed_within'), 0),
         coalesce((select n from c where c.event = 'confirmed_above'), 0),
         coalesce((select n from c where c.event = 'no_offers'), 0),
         coalesce((select n from c where c.event = 'cancelled'), 0),
         coalesce((select n from c where c.event = 'expired'), 0),
         coalesce((select n from c where c.event = 'limit_type'), 0),
         coalesce((select n from c where c.event = 'limit_monthly'), 0),
         coalesce((select n from c where c.event = 'limit_read'), 0),
         coalesce((select n from c where c.event = 'limit_global_publish'), 0),
         coalesce((select n from c where c.event = 'limit_global_register'), 0),
         coalesce((select n from c where c.event = 'task_failed'), 0),
         (select round(percentile_cont(0.5) within group (order by d.seconds))::integer
            from public.public_request_offer_durations d where v_since is null or d.day >= v_since),
         (select count(*)::integer from public.public_request_office_settings s),
         (select count(*)::integer from public.public_request_office_settings s
           where s.enabled and s.suspended_at is null),
         (select count(*)::integer from public.public_request_office_settings s where s.suspended_at is not null),
         (select count(*)::integer from private.pr_office_confirm_totals() f where f.flagged),
         (select hp.n from hp),
         (select cfg.fuse_publish_per_hour from cfg),
         (select hr.n from hr),
         (select cfg.fuse_register_per_hour from cfg),
         (select max(l.ran_at) from private.public_request_task_log l where l.job = 'tick' and l.ok),
         (select max(l.ran_at) from private.public_request_task_log l where l.job = 'retention' and l.ok),
         -- Parado: a última hora chegou ao limite; "desde" = 1.ª recusa nessa hora
         (select gp.first_at from gp, hp, cfg where hp.n >= cfg.fuse_publish_per_hour),
         (select gp.n from gp),
         (select gr.first_at from gr, hr, cfg where hr.n >= cfg.fuse_register_per_hour),
         (select gr.n from gr),
         (select count(*)::integer from private.public_request_task_log l
           where not l.ok and l.step <> 'run' and l.ran_at > now() - interval '24 hours'),
         (select count(distinct x.office_id)::integer from public.public_request_counters x
           where x.event = 'limit_read' and x.office_id is not null and (v_since is null or x.day >= v_since));
end;
$$;

create or replace function public.admin_public_request_breakdown(p_period text default '30d')
returns table (type_code text, type_name text, district text, district_label text, published integer,
               offers integer, chosen integer, confirmed_within integer, confirmed_above integer,
               no_offers integer, cancelled integer, expired integer)
language plpgsql
stable
security definer
set search_path = ''
as $$
#variable_conflict use_column
declare
  v_since date;
begin
  if auth.uid() is null or private.my_role() is distinct from 'admin' then
    return;
  end if;
  v_since := private.pr_period_since(p_period);
  return query
  select c.type_code, t.name, c.district, private.pr_option_label('district', c.district),
         coalesce(sum(c.n) filter (where c.event = 'published'), 0)::integer,
         coalesce(sum(c.n) filter (where c.event = 'offer'), 0)::integer,
         coalesce(sum(c.n) filter (where c.event = 'chosen'), 0)::integer,
         coalesce(sum(c.n) filter (where c.event = 'confirmed_within'), 0)::integer,
         coalesce(sum(c.n) filter (where c.event = 'confirmed_above'), 0)::integer,
         coalesce(sum(c.n) filter (where c.event = 'no_offers'), 0)::integer,
         coalesce(sum(c.n) filter (where c.event = 'cancelled'), 0)::integer,
         coalesce(sum(c.n) filter (where c.event = 'expired'), 0)::integer
  from public.public_request_counters c
  left join public.insurance_types t on t.code = c.type_code
  where c.type_code is not null and c.district is not null
    and c.event in ('published', 'offer', 'chosen', 'confirmed_within', 'confirmed_above', 'no_offers',
                    'cancelled', 'expired')
    and (v_since is null or c.day >= v_since)
  group by c.type_code, t.name, c.district
  order by t.name, private.pr_option_label('district', c.district), c.type_code, c.district;
end;
$$;

create or replace function public.admin_public_request_offices(p_period text default '30d',
                                                               p_limit integer default 25,
                                                               p_offset integer default 0,
                                                               p_only_read_limited boolean default false)
returns table (office_id uuid, office_name text, office_district text, office_district_label text,
               asf_number text, type_codes text[], districts text[], enabled boolean, suspended boolean,
               suspended_at timestamptz, state_since timestamptz, offers integer, chosen integer,
               confirmed_within integer, confirmed_above integer, median_offer_seconds integer,
               read_limited integer, read_limited_last_at timestamptz, pending_offers integer,
               confirmed_all integer, confirmed_above_all integer, above_max_pct_all integer,
               flagged boolean, total_count bigint)
language plpgsql
stable
security definer
set search_path = ''
as $$
#variable_conflict use_column
declare
  v_since date;
begin
  if auth.uid() is null or private.my_role() is distinct from 'admin' then
    return;
  end if;
  v_since := private.pr_period_since(p_period);
  return query
  with c as (
    select x.office_id,
           coalesce(sum(x.n) filter (where x.event = 'offer'), 0)::integer as offers,
           coalesce(sum(x.n) filter (where x.event = 'chosen'), 0)::integer as chosen,
           coalesce(sum(x.n) filter (where x.event = 'confirmed_within'), 0)::integer as cw,
           coalesce(sum(x.n) filter (where x.event = 'confirmed_above'), 0)::integer as ca,
           coalesce(sum(x.n) filter (where x.event = 'limit_read'), 0)::integer as rl
    from public.public_request_counters x
    where x.office_id is not null and (v_since is null or x.day >= v_since)
    group by x.office_id
  ),
  d as (
    select y.office_id, round(percentile_cont(0.5) within group (order by y.seconds))::integer as med
    from public.public_request_offer_durations y
    where v_since is null or y.day >= v_since
    group by y.office_id
  )
  select s.office_id, f.name, s.office_district, private.pr_option_label('district', s.office_district),
         s.asf_number, s.type_codes, s.districts, s.enabled, s.suspended_at is not null, s.suspended_at,
         case when s.suspended_at is not null then s.suspended_at
              when s.enabled then s.enabled_at
              else coalesce((select max(a.created_at) from public.public_request_audit a
                             where a.office_id = s.office_id and a.action = 'office_disabled'), s.updated_at)
         end,
         coalesce(c.offers, 0), coalesce(c.chosen, 0), coalesce(c.cw, 0), coalesce(c.ca, 0), d.med,
         coalesce(c.rl, 0),
         (select max(e.created_at) from public.public_request_limit_events e
           where e.kind = 'read_limit' and e.office_id = s.office_id
             and (v_since is null or e.created_at >= (v_since::timestamp at time zone 'Europe/Lisbon'))),
         (select count(*)::integer from private.pr_office_pending_offers(s.office_id)),
         coalesce(k.confirmed_all, 0), coalesce(k.confirmed_above_all, 0),
         case when coalesce(k.confirmed_all, 0) > 0
              then round(k.confirmed_above_all * 100.0 / k.confirmed_all)::integer end,
         coalesce(k.flagged, false),
         count(*) over ()
  from public.public_request_office_settings s
  join public.offices f on f.id = s.office_id
  left join c on c.office_id = s.office_id
  left join d on d.office_id = s.office_id
  left join private.pr_office_confirm_totals() k on k.office_id = s.office_id
  where not coalesce(p_only_read_limited, false) or coalesce(c.rl, 0) > 0
  order by f.name, s.office_id
  limit least(greatest(coalesce(p_limit, 25), 1), 100)
  offset greatest(coalesce(p_offset, 0), 0);
end;
$$;

-- -----------------------------------------------------------------------------
-- 13. Tarefa agendada (15 em 15 min): fecho, expiração, lembretes, lote
-- -----------------------------------------------------------------------------
create or replace function private.public_requests_tick()
returns jsonb
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_cfg    private.public_request_ops_config;
  v_p      public.public_requests;
  v_s      record;
  v_c      record;
  v_type   text;
  v_n      integer;
  v_m      uuid;
  v_o      uuid;
  v_w      timestamptz;
  v_until  timestamptz;
  v_closed integer := 0;
  v_exp    integer := 0;
  v_rem    integer := 0;
  v_conf   integer := 0;
  v_dig    integer := 0;
  v_fail   integer := 0;
  v_res    jsonb;
begin
  if not pg_try_advisory_xact_lock(hashtextextended('public_requests_tick', 0)) then
    return jsonb_build_object('skipped', true);
  end if;
  select * into v_cfg from private.public_request_ops_config k where k.id;

  -- 1. Fecho das ofertas (120 h, 3.ª oferta ou 1.ª escolha): marca e aviso (1.1)
  for v_p in
    select p.* from public.public_requests p
    where p.cancelled_at is null
      and not exists (select 1 from private.public_request_marks k
                      where k.public_request_id = p.id and k.kind = 'offers_closed')
    order by p.published_at, p.id
  loop
    begin
      select * into v_s from private.pr_state(v_p);
      continue when v_s.status in ('a_espera', 'com_ofertas', 'cancelado');
      insert into private.public_request_marks (public_request_id, kind, result, event_at)
      values (v_p.id, 'offers_closed', v_s.status, v_s.offers_until)
      on conflict on constraint public_request_marks_key do nothing;
      get diagnostics v_n = row_count;
      continue when v_n = 0;
      v_closed := v_closed + 1;
      select t.name into v_type from public.insurance_types t where t.code = v_p.type_code;
      if v_s.status = 'sem_ofertas' then
        perform private.pr_count('no_offers', private.pr_day(v_p.open_until), v_p.type_code, v_p.district, null);
        perform private.notify(v_p.client_id, 'pedido_publico_sem_ofertas',
                               'O seu pedido público terminou sem ofertas: ' || v_type,
                               'Pode fazer um novo pedido público.', 'public_request', v_p.id);
      elsif v_s.status = 'para_escolher'
            and not exists (select 1 from public.public_request_choices c where c.public_request_id = v_p.id) then
        perform private.notify(v_p.client_id, 'pedido_publico_fechado',
                               'Pedido público fechado, com ' || v_s.offers_count
                                 || case when v_s.offers_count = 1 then ' oferta: ' else ' ofertas: ' end || v_type,
                               'Escolha uma oferta até '
                                 || private.pr_date_pt((v_s.choose_until at time zone 'Europe/Lisbon')::date) || '.',
                               'public_request', v_p.id);
      end if;
    exception when others then
      v_fail := v_fail + 1;
      perform private.pr_task_failed('tick', 'close', sqlstate);
    end;
  end loop;

  -- 2. 14 dias sem escolha: expirado (1.4)
  for v_p in
    select p.* from public.public_requests p
    where p.cancelled_at is null
      and exists (select 1 from private.public_request_marks k
                  where k.public_request_id = p.id and k.kind = 'offers_closed'
                    and k.result in ('para_escolher', 'expirado'))
      and not exists (select 1 from private.public_request_marks k
                      where k.public_request_id = p.id and k.kind = 'expired')
      and not exists (select 1 from public.public_request_choices c where c.public_request_id = p.id)
    order by p.published_at, p.id
  loop
    begin
      select * into v_s from private.pr_state(v_p);
      continue when v_s.status <> 'expirado';
      insert into private.public_request_marks (public_request_id, kind, result, event_at)
      values (v_p.id, 'expired', 'expirado', v_s.choose_until)
      on conflict on constraint public_request_marks_key do nothing;
      get diagnostics v_n = row_count;
      continue when v_n = 0;
      v_exp := v_exp + 1;
      perform private.pr_count('expired', private.pr_day(v_s.choose_until), v_p.type_code, v_p.district, null);
      -- Aviso ao cliente (design 03-design-006c, sino), 1 vez
      if v_s.offers_count > 0 then
        select t.name into v_type from public.insurance_types t where t.code = v_p.type_code;
        perform private.notify(v_p.client_id, 'pedido_publico_terminou',
                               'O seu pedido público terminou sem escolha: ' || v_type,
                               'Pode fazer um novo pedido público.', 'public_request', v_p.id);
      end if;
    exception when others then
      v_fail := v_fail + 1;
      perform private.pr_task_failed('tick', 'expire', sqlstate);
    end;
  end loop;

  -- 3. Lembretes ao cliente: 7 dias e 24 h antes do fim, no máximo 2 (1.2)
  for v_p in
    select p.* from public.public_requests p
    where p.cancelled_at is null
      and exists (select 1 from private.public_request_marks k
                  where k.public_request_id = p.id and k.kind = 'offers_closed' and k.result = 'para_escolher')
      and not exists (select 1 from private.public_request_marks k
                      where k.public_request_id = p.id and k.kind in ('client_reminder_last', 'expired'))
      and not exists (select 1 from public.public_request_choices c where c.public_request_id = p.id)
    order by p.published_at, p.id
  loop
    begin
      select * into v_s from private.pr_state(v_p);
      continue when v_s.status <> 'para_escolher' or v_s.offers_count = 0;
      select t.name into v_type from public.insurance_types t where t.code = v_p.type_code;
      if now() >= v_s.choose_until - make_interval(hours => v_cfg.client_reminder_last_hours) then
        insert into private.public_request_marks (public_request_id, kind, result, event_at)
        values (v_p.id, 'client_reminder_first', 'skipped', now())
        on conflict on constraint public_request_marks_key do nothing;
        insert into private.public_request_marks (public_request_id, kind, result, event_at)
        values (v_p.id, 'client_reminder_last', 'sent', now())
        on conflict on constraint public_request_marks_key do nothing;
        get diagnostics v_n = row_count;
        if v_n > 0 then
          v_rem := v_rem + 1;
          perform private.notify(v_p.client_id, 'lembrete_escolha',
                                 'Último dia para escolher uma oferta: ' || v_type,
                                 'O prazo termina a '
                                   || private.pr_date_pt((v_s.choose_until at time zone 'Europe/Lisbon')::date)
                                   || ', às ' || to_char(v_s.choose_until at time zone 'Europe/Lisbon', 'HH24:MI') || '.',
                                 'public_request', v_p.id);
        end if;
      elsif now() >= v_s.choose_until - make_interval(hours => v_cfg.client_reminder_first_hours) then
        insert into private.public_request_marks (public_request_id, kind, result, event_at)
        values (v_p.id, 'client_reminder_first', 'sent', now())
        on conflict on constraint public_request_marks_key do nothing;
        get diagnostics v_n = row_count;
        if v_n > 0 then
          v_rem := v_rem + 1;
          perform private.notify(v_p.client_id, 'lembrete_escolha',
                                 'Escolha uma oferta até '
                                   || private.pr_date_pt((v_s.choose_until at time zone 'Europe/Lisbon')::date)
                                   || ': ' || v_type,
                                 null, 'public_request', v_p.id);
        end if;
      end if;
    exception when others then
      v_fail := v_fail + 1;
      perform private.pr_task_failed('tick', 'client_reminders', sqlstate);
    end;
  end loop;

  -- 4. Escolha por confirmar: 1 lembrete ao escritório no último dia útil (1.3)
  for v_c in
    select c.id, c.public_request_id, c.request_id, c.office_id, c.confirm_until, r.type_code, r.district
    from public.public_request_choices c
    join public.public_requests r on r.id = c.public_request_id
    where c.superseded_at is null and c.confirmed_at is null
      and c.confirm_until = private.pr_today()
      and r.cancelled_at is null
      and not exists (select 1 from public.request_refusals f where f.request_id = c.request_id)
      and private.has_active_grant(c.client_id, c.office_id)
      and not exists (select 1 from private.public_request_marks k
                      where k.choice_id = c.id and k.kind = 'confirm_reminder')
    order by c.chosen_at, c.id
  loop
    begin
      insert into private.public_request_marks (public_request_id, kind, choice_id, result, event_at)
      values (v_c.public_request_id, 'confirm_reminder', v_c.id, 'sent', now())
      on conflict on constraint public_request_marks_key do nothing;
      get diagnostics v_n = row_count;
      continue when v_n = 0;
      v_conf := v_conf + 1;
      select t.name into v_type from public.insurance_types t where t.code = v_c.type_code;
      for v_m in select x from private.pr_office_mediators(v_c.office_id) x loop
        perform private.notify(v_m, 'lembrete_confirmacao',
                               'Pedido por confirmar até ' || private.pr_date_pt(v_c.confirm_until) || ': '
                                 || v_type || ', '
                                 || coalesce(private.pr_option_label('district', v_c.district), v_c.district),
                               null, 'request', v_c.request_id);
      end loop;
    exception when others then
      v_fail := v_fail + 1;
      perform private.pr_task_failed('tick', 'confirm_reminders', sqlstate);
    end;
  end loop;

  -- 5. Lote horário do sino dos escritórios (D1 B; 1.6): horas completas
  begin
    select d.digested_until into v_w from private.public_request_digest_state d where d.id for update;
    v_until := date_trunc('hour', now());
    if v_w is not null and v_until > v_w then
      for v_o in
        select s.office_id from public.public_request_office_settings s
        where s.enabled and s.suspended_at is null
        order by s.office_id
      loop
        select count(*)::integer into v_n from public.public_requests p
        where p.published_at >= v_w and p.published_at < v_until
          and private.pr_office_sees(v_o, p);
        continue when v_n = 0;
        v_dig := v_dig + 1;
        for v_m in select x from private.pr_office_mediators(v_o) x loop
          perform private.notify(v_m, 'pedidos_publicos_novos',
                                 case when v_n = 1 then '1 novo pedido público nos seus tipos e distritos'
                                      else v_n || ' novos pedidos públicos nos seus tipos e distritos' end,
                                 null, null, null);
        end loop;
      end loop;
      update private.public_request_digest_state d set digested_until = v_until, updated_at = now() where d.id;
    end if;
  exception when others then
    v_fail := v_fail + 1;
    perform private.pr_task_failed('tick', 'digest', sqlstate);
  end;

  v_res := jsonb_build_object('closed', v_closed, 'expired', v_exp, 'client_reminders', v_rem,
                              'confirm_reminders', v_conf, 'digests', v_dig, 'failures', v_fail);
  insert into private.public_request_task_log (job, step, ok, counts) values ('tick', 'run', v_fail = 0, v_res);
  return v_res;
end;
$$;

-- -----------------------------------------------------------------------------
-- 14. Retenção (diária): pedidos fechados sem escolha há 30 dias (2.1)
-- -----------------------------------------------------------------------------
create or replace function private.public_requests_retention()
returns jsonb
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_cfg    private.public_request_ops_config;
  v_p      public.public_requests;
  v_s      record;
  v_cut    timestamptz;
  v_del    integer := 0;
  v_fail   integer := 0;
  v_res    jsonb;
begin
  if not pg_try_advisory_xact_lock(hashtextextended('public_requests_retention', 0)) then
    return jsonb_build_object('skipped', true);
  end if;
  select * into v_cfg from private.public_request_ops_config k where k.id;
  v_cut := now() - make_interval(days => v_cfg.retention_days);

  insert into private.public_request_retention_context (xact) values (pg_catalog.pg_current_xact_id())
  on conflict (xact) do nothing;

  for v_p in
    select p.* from public.public_requests p
    where p.published_at < v_cut
      and not exists (select 1 from public.public_request_choices c where c.public_request_id = p.id)
    order by p.published_at, p.id
  loop
    begin
      select * into v_s from private.pr_client_state(v_p);
      continue when v_s.status not in ('cancelado', 'sem_ofertas', 'expirado') or v_s.closed_at > v_cut;
      -- O contador do fecho tem de estar gravado antes (story 2.3)
      continue when v_s.status = 'sem_ofertas'
        and not exists (select 1 from private.public_request_marks k
                        where k.public_request_id = v_p.id and k.kind = 'offers_closed');
      continue when v_s.status = 'expirado'
        and not exists (select 1 from private.public_request_marks k
                        where k.public_request_id = v_p.id and k.kind = 'expired');
      delete from public.notifications n where n.object_type = 'public_request' and n.object_id = v_p.id;
      update public.office_client_blocks b set via_public_request_id = null where b.via_public_request_id = v_p.id;
      delete from public.public_request_views v where v.public_request_id = v_p.id;
      delete from public.public_request_offers o where o.public_request_id = v_p.id;
      delete from public.public_requests r where r.id = v_p.id;   -- marcas em cascata
      v_del := v_del + 1;
    exception when others then
      v_fail := v_fail + 1;
      perform private.pr_task_failed('retention', 'delete', sqlstate);
    end;
  end loop;

  delete from private.public_request_retention_context c where c.xact = pg_catalog.pg_current_xact_id();

  -- Limpeza técnica (sem dados pessoais)
  delete from private.public_request_task_log l where l.ran_at < now() - interval '90 days';
  delete from private.public_request_alerts a where a.hour < now() - interval '7 days';

  v_res := jsonb_build_object('deleted', v_del, 'failures', v_fail);
  insert into private.public_request_task_log (job, step, ok, counts) values ('retention', 'run', v_fail = 0, v_res);
  return v_res;
end;
$$;

select cron.schedule('public-requests-tick', '*/15 * * * *', 'select private.public_requests_tick()');
select cron.schedule('public-requests-retention', '17 3 * * *', 'select private.public_requests_retention()');

-- -----------------------------------------------------------------------------
-- 15. Cobertura da 007a: colunas novas com ids
-- -----------------------------------------------------------------------------
create or replace function private.account_erasure_registry()
returns table (table_name text, column_name text, treatment text, key text)
language sql immutable set search_path = ''
as $$
  values
    ('private.pending_registrations',        'user_id',               'apagado',     'client'),
    ('private.account_erasure_context',      'client_id',             'fora',        null),  -- transitório
    ('public.account_deletions',             'client_id',             'conservado',  null),
    ('public.account_deletion_audit',        'subject_id',            'conservado',  null),
    ('public.account_deletion_audit',        'deletion_id',           'conservado',  null),
    ('public.profiles',                      'id',                    'anonimizado', null),
    ('public.client_files',                  'client_id',             'apagado',     'client'),
    ('public.client_office_notes',           'client_id',             'apagado',     'client'),
    ('public.client_office_notes',           'author_id',             'fora',        'client'),
    ('public.client_request_batches',        'client_id',             'apagado',     'client'),
    ('public.client_request_batch_items',    'batch_id',              'apagado',     'batch'),
    ('public.client_request_batch_items',    'request_id',            'apagado',     'request'),
    ('public.consent_grants',                'client_id',             'apagado',     'client'),
    ('public.consent_grants',                'created_by',            'apagado',     'client'),
    ('public.consent_audit',                 'client_id',             'conservado',  null),
    ('public.consent_audit',                 'actor_id',              'conservado',  null),
    ('public.consent_audit',                 'grant_id',              'conservado',  null),
    ('public.privacy_notice_acceptances',    'user_id',               'conservado',  null),
    ('public.office_members',                'user_id',               'fora',        'client'),
    ('public.notifications',                 'recipient_id',          'apagado',     'client'),
    ('public.notifications',                 'object_id',             'apagado',     'object'),
    ('public.requests',                      'client_id',             'apagado',     'client'),
    ('public.requests',                      'author_id',             'apagado',     'client'),
    ('public.requests',                      'batch_id',              'apagado',     null),
    ('public.request_items',                 'request_id',            'apagado',     'request'),
    ('public.request_recipients',            'request_id',            'apagado',     'request'),
    ('public.proposals',                     'request_id',            'apagado',     'request'),
    ('public.proposals',                     'created_by',            'fora',        'client'),
    ('public.request_audit',                 'request_id',            'conservado',  null),
    ('public.request_audit',                 'client_id',             'conservado',  null),
    ('public.request_audit',                 'actor_id',              'conservado',  null),
    ('public.request_files',                 'request_id',            'apagado',     'request'),
    ('public.request_files',                 'request_item_id',       'apagado',     'item'),
    ('public.request_files',                 'file_id',               'apagado',     'file'),
    ('public.request_item_answers',          'request_id',            'apagado',     'request'),
    ('public.request_item_answers',          'request_item_id',       'apagado',     'item'),
    ('public.request_submissions',           'request_id',            'apagado',     'request'),
    ('public.request_submissions',           'submitted_by',          'apagado',     'client'),
    ('public.request_item_reviews',          'request_id',            'apagado',     'request'),
    ('public.request_item_reviews',          'request_item_id',       'apagado',     'item'),
    ('public.request_item_reviews',          'decided_by',            'fora',        'client'),
    ('public.request_item_review_events',    'request_id',            'apagado',     'request'),
    ('public.request_item_review_events',    'request_item_id',       'apagado',     'item'),
    ('public.request_item_review_events',    'actor_id',              'apagado',     null),
    ('public.request_item_answer_drafts',    'request_id',            'apagado',     'request'),
    ('public.request_item_answer_drafts',    'request_item_id',       'apagado',     'item'),
    ('public.upload_check_counts',           'request_id',            'apagado',     'request'),
    ('public.form_fields',                   'request_id',            'apagado',     'request'),
    ('public.form_fields',                   'source_file_id',        'apagado',     'file'),
    ('public.form_fields',                   'source_item_id',        'apagado',     'item'),
    ('public.form_fields',                   'confirmed_by',          'fora',        'client'),
    ('public.form_fields',                   'updated_by',            'fora',        'client'),
    ('public.form_field_candidates',         'request_id',            'apagado',     'request'),
    ('public.form_field_candidates',         'field_id',              'apagado',     'field'),
    ('public.form_field_candidates',         'source_file_id',        'apagado',     'file'),
    ('public.form_field_candidates',         'source_item_id',        'apagado',     'item'),
    ('public.form_coverages',                'request_id',            'apagado',     'request'),
    ('public.form_coverages',                'source_file_id',        'apagado',     'file'),
    ('public.form_coverages',                'confirmed_by',          'fora',        'client'),
    ('public.file_readings',                 'request_id',            'apagado',     'request'),
    ('public.file_readings',                 'file_id',               'apagado',     'file'),
    ('public.file_readings',                 'read_by',               'fora',        'client'),
    ('public.form_exports',                  'request_id',            'apagado',     'request'),
    ('public.form_exports',                  'exported_by',           'fora',        'client'),
    ('public.insurer_rules',                 'created_by',            'fora',        'client'),
    ('public.request_refusals',              'request_id',            'apagado',     'request'),
    ('public.request_refusals',              'refused_by',            'fora',        'client'),
    ('public.public_requests',               'client_id',             'apagado',     'client'),
    ('public.public_request_views',          'public_request_id',     'apagado',     'public_request'),
    ('public.public_request_audit',          'public_request_id',     'conservado',  null),
    ('public.public_request_audit',          'client_id',             'conservado',  null),
    ('public.public_request_audit',          'actor_id',              'conservado',  null),
    ('public.public_request_office_settings','terms_accepted_by',     'fora',        'client'),
    ('public.public_request_office_settings','updated_by',            'fora',        'client'),
    ('public.public_request_offers',         'public_request_id',     'apagado',     'public_request'),
    ('public.public_request_offers',         'created_by',            'fora',        'client'),
    ('public.public_request_offers',         'edited_by',             'fora',        'client'),
    ('public.public_request_choices',        'client_id',             'apagado',     'client'),
    ('public.public_request_choices',        'public_request_id',     'apagado',     'public_request'),
    ('public.public_request_choices',        'offer_id',              'apagado',     'offer'),
    ('public.public_request_choices',        'request_id',            'apagado',     'request'),
    ('public.public_request_choices',        'batch_id',              'apagado',     'batch'),
    ('public.public_request_choices',        'grant_id',              'apagado',     'grant'),
    ('public.public_request_choices',        'previous_choice_id',    'apagado',     'choice'),
    ('public.public_request_choices',        'confirmed_by',          'fora',        'client'),
    ('public.public_request_offer_audit',    'public_request_id',     'conservado',  null),
    ('public.public_request_offer_audit',    'offer_id',              'conservado',  null),
    ('public.public_request_offer_audit',    'request_id',            'conservado',  null),
    ('public.public_request_offer_audit',    'client_id',             'conservado',  null),
    ('public.public_request_offer_audit',    'actor_id',              'conservado',  null),
    ('public.office_client_blocks',          'client_id',             'apagado',     'client'),
    ('public.office_client_blocks',          'via_public_request_id', 'apagado',     'public_request'),
    ('public.office_client_blocks',          'blocked_by',            'fora',        'client'),
    ('public.office_client_blocks',          'unblocked_by',          'fora',        'client'),
    -- 006c1
    ('public.office_client_blocks',          'ficha_blocked_by',      'fora',        'client'),
    ('private.public_request_marks',         'public_request_id',     'apagado',     'public_request'),
    ('private.public_request_marks',         'choice_id',             'apagado',     'choice')
$$;

-- -----------------------------------------------------------------------------
-- 16. Privilégios (sem EXECUTE para anon em nada desta migração)
-- -----------------------------------------------------------------------------
revoke all on function private.pr_day(timestamptz) from public, anon, authenticated, service_role;
revoke all on function private.pr_count(text, date, text, text, uuid, integer) from public, anon, authenticated, service_role;
revoke all on function private.pr_period_since(text) from public, anon, authenticated, service_role;
revoke all on function private.pr_alert_admins(text, uuid, text, text, text) from public, anon, authenticated, service_role;
revoke all on function private.pr_date_pt(date) from public, anon, authenticated, service_role;
revoke all on function private.pr_client_blocked(uuid, uuid) from public, anon, authenticated, service_role;
revoke all on function private.pr_client_blocked_any(uuid, uuid) from public, anon, authenticated, service_role;
revoke all on function public.trg_public_requests_exclusions() from public, anon, authenticated, service_role;
revoke all on function private.pr_task_failed(text, text, text) from public, anon, authenticated, service_role;
revoke all on function private.pr_office_mediators(uuid) from public, anon, authenticated, service_role;
revoke all on function private.pr_office_confirm_totals() from public, anon, authenticated, service_role;
revoke all on function private.pr_admin_suspension(uuid, boolean) from public, anon, authenticated, service_role;
revoke all on function private.pr_office_pending_offers(uuid) from public, anon, authenticated, service_role;
revoke all on function private.pr_notify_offer_unavailable(uuid[]) from public, anon, authenticated, service_role;
revoke all on function private.trg_pr_counters_requests() from public, anon, authenticated, service_role;
revoke all on function private.trg_pr_counters_offers() from public, anon, authenticated, service_role;
revoke all on function private.trg_pr_counters_choices() from public, anon, authenticated, service_role;
revoke all on function private.trg_pr_counters_limits() from public, anon, authenticated, service_role;
revoke all on function private.public_requests_tick() from public, anon, authenticated, service_role;
revoke all on function private.public_requests_retention() from public, anon, authenticated, service_role;
revoke all on function private.account_erasure_registry() from public, anon, authenticated, service_role;
revoke all on function private.trg_auth_complete_registration() from public, anon, authenticated;
-- Chamada só pelas guardas em caminhos de DELETE/UPDATE que a app não tem
-- (as tabelas não têm privilégios para a app; as funções SECURITY DEFINER
-- correm como o dono): fechada a todos os papéis da app.
revoke all on function private.pr_retention_active() from public, anon, authenticated, service_role;

revoke all on function public.claim_register_slot(text, text) from public, anon, authenticated;
grant execute on function public.claim_register_slot(text, text) to service_role;

revoke all on function public.publish_public_request(uuid, text, jsonb, text) from public, anon;
revoke all on function public.block_public_request_client(uuid) from public, anon;
revoke all on function public.unblock_public_request_client(uuid) from public, anon;
revoke all on function public.list_public_request_blocks() from public, anon;
revoke all on function public.get_client_block(uuid) from public, anon;
revoke all on function public.block_client(uuid) from public, anon;
revoke all on function public.unblock_client(uuid) from public, anon;
revoke all on function public.admin_suspend_office_public_requests(uuid) from public, anon;
revoke all on function public.admin_reactivate_office_public_requests(uuid) from public, anon;
revoke all on function public.get_office_public_stats(text) from public, anon;
revoke all on function public.get_office_public_suspension() from public, anon;
revoke all on function public.admin_public_request_overview(text) from public, anon;
revoke all on function public.admin_public_request_breakdown(text) from public, anon;
revoke all on function public.admin_public_request_offices(text, integer, integer, boolean) from public, anon;
grant execute on function public.publish_public_request(uuid, text, jsonb, text) to authenticated;
grant execute on function public.block_public_request_client(uuid) to authenticated;
grant execute on function public.unblock_public_request_client(uuid) to authenticated;
grant execute on function public.list_public_request_blocks() to authenticated;
grant execute on function public.get_client_block(uuid) to authenticated;
grant execute on function public.block_client(uuid) to authenticated;
grant execute on function public.unblock_client(uuid) to authenticated;
grant execute on function public.admin_suspend_office_public_requests(uuid) to authenticated;
grant execute on function public.admin_reactivate_office_public_requests(uuid) to authenticated;
grant execute on function public.get_office_public_stats(text) to authenticated;
grant execute on function public.get_office_public_suspension() to authenticated;
grant execute on function public.admin_public_request_overview(text) to authenticated;
grant execute on function public.admin_public_request_breakdown(text) to authenticated;
grant execute on function public.admin_public_request_offices(text, integer, integer, boolean) to authenticated;

commit;

-- =============================================================================
-- VERIFICAÇÃO AO VIVO (lead, depois de aplicar; só leitura, como postgres)
-- =============================================================================
-- V1 Tarefas agendadas (esperado 3 linhas, active = true):
--   select jobname, schedule, command, active from cron.job order by jobname;
--     -- account-deletion-tick       */5 * * * *   select private.account_deletion_tick()
--     -- public-requests-retention   17 3 * * *    select private.public_requests_retention()
--     -- public-requests-tick        */15 * * * *  select private.public_requests_tick()
-- V2 Tabelas novas com RLS e sem privilégios para a app (esperado 8 x true e
--    0 linhas no segundo select):
--   select c.oid::regclass, c.relrowsecurity from pg_class c
--   where c.oid in ('private.public_request_ops_config'::regclass, 'public.public_request_counters'::regclass,
--                   'public.public_request_offer_durations'::regclass, 'private.public_request_marks'::regclass,
--                   'private.public_request_digest_state'::regclass, 'private.public_request_alerts'::regclass,
--                   'private.public_request_task_log'::regclass, 'private.public_request_retention_context'::regclass);
--   select table_schema, table_name, grantee, privilege_type from information_schema.role_table_grants
--   where table_name in ('public_request_ops_config', 'public_request_counters', 'public_request_offer_durations',
--                        'public_request_marks', 'public_request_digest_state', 'public_request_alerts',
--                        'public_request_task_log', 'public_request_retention_context')
--     and grantee in ('anon', 'authenticated', 'service_role');
-- V3 Configuração (esperado 1 linha: 20, 60, 30, 168, 24, 30, 10, t, t):
--   select fuse_publish_per_hour, fuse_register_per_hour, retention_days, client_reminder_first_hours,
--          client_reminder_last_hours, above_max_flag_pct, above_max_flag_min,
--          notify_office_suspension, notify_client_offer_unavailable from private.public_request_ops_config;
-- V4 RPCs novas: SECURITY DEFINER, search_path vazio, 1 overload, anon sem
--    EXECUTE, authenticated com EXECUTE (esperado 10 linhas, t | {search_path=""} | f | t):
--   select p.oid::regprocedure, p.prosecdef, p.proconfig,
--          has_function_privilege('anon', p.oid, 'execute') anon,
--          has_function_privilege('authenticated', p.oid, 'execute') auth
--   from pg_proc p join pg_namespace n on n.oid = p.pronamespace
--   where n.nspname = 'public' and p.proname in ('get_office_public_stats', 'get_office_public_suspension',
--     'get_client_block', 'block_client',
--     'unblock_client', 'admin_suspend_office_public_requests', 'admin_reactivate_office_public_requests',
--     'admin_public_request_overview', 'admin_public_request_breakdown', 'admin_public_request_offices')
--   order by 1;
-- V5 Funções privadas fechadas (esperado 0 linhas):
--   select p.oid::regprocedure from pg_proc p join pg_namespace n on n.oid = p.pronamespace
--   where n.nspname = 'private'
--     and (p.proname like 'pr\_%' or p.proname like 'trg\_pr\_%' or p.proname like 'public\_requests\_%')
--     and (has_function_privilege('anon', p.oid, 'execute') or has_function_privilege('authenticated', p.oid, 'execute'))
--     and p.proname in ('pr_day', 'pr_count', 'pr_period_since', 'pr_alert_admins', 'pr_task_failed', 'pr_retention_active',
--                       'pr_office_mediators', 'pr_office_confirm_totals', 'pr_admin_suspension', 'pr_date_pt',
--                       'pr_office_pending_offers', 'pr_client_blocked', 'pr_client_blocked_any',
--                       'pr_notify_offer_unavailable',
--                       'trg_pr_counters_requests', 'trg_pr_counters_offers', 'trg_pr_counters_choices',
--                       'trg_pr_counters_limits', 'public_requests_tick', 'public_requests_retention');
-- V6 Triggers dos contadores (esperado 4 linhas):
--   select tgrelid::regclass, tgname from pg_trigger where tgname in ('public_requests_counters',
--     'public_request_offers_counters', 'public_request_choices_counters', 'public_request_limit_events_counters');
-- V7 Bloqueio: colunas novas e restrição (esperado 8 colunas e 1 restrição):
--   select column_name from information_schema.columns where table_schema = 'public'
--     and table_name = 'office_client_blocks' and column_name in ('via_ref', 'via_type_code', 'from_resumo',
--     'resumo_blocked_at', 'resumo_unblocked_at', 'from_ficha', 'ficha_blocked_at', 'ficha_blocked_by');
--   select conname from pg_constraint where conname = 'office_client_blocks_origin_check';
-- V7b Bloqueio pela ficha só para o futuro (esperado: a função da exclusão
--    lê office_client_blocks; pr_client_blocked só a origem "resumo"):
--   select position('office_client_blocks' in prosrc) > 0 from pg_proc
--   where oid = 'public.trg_public_requests_exclusions()'::regprocedure;
--   select position('from_resumo' in prosrc) > 0 from pg_proc
--   where oid = 'private.pr_client_blocked(uuid, uuid)'::regprocedure;
-- V8 Cobertura da 007a (esperado 0 linhas):
--   select * from private.account_erasure_uncovered();
-- V9 Filtro (esperado: t,t,t,t,t,t,f,f,f,f,f,f):
--   select string_agg(private.offer_text_has_contact(s)::text, ',' order by n)
--   from unnest(array['nove um dois tres quatro cinco seis', 'nove-um-dois-três-quatro-cinco-seis sete',
--                     '9 1 2 três 4 5 6', 'joao gmail.com', 'ana hotmail ponto com', 'maria sapo pt arroba',
--                     'Franquia de 150 / 300 / 500 €', 'Capital de 50.000 a 100.000 €', 'Ano 2019, 2 condutores',
--                     'Um dois três: coberturas base', 'Lisboa, Porto e Braga', 'Desconto de 10% no 2.º ano'])
--   with ordinality as t(s, n);
-- V10 Primeira corrida da tarefa (depois de 15 min; esperado ok = true):
--   select job, step, ok, code, counts, ran_at from private.public_request_task_log order by ran_at desc limit 5;
--   select jobid, status, return_message, start_time from cron.job_run_details
--   where jobid in (select jobid from cron.job where jobname like 'public-requests-%')
--   order by start_time desc limit 5;
-- V11 Matriz: supabase/tests/006c1_isolation_matrix.sql (termina em erro
--    "QA 006c1: N PASS, 0 FAIL"); regressão 006a, 006a extra, 006b, 006b
--    extra, 006b3, 006b5, 007a e 007a extra com os mesmos números de antes
--    (006a: a linha da notificação imediata foi ajustada ao D1 B).
-- =============================================================================
