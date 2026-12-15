-- =============================================================================
-- Migração 20261215120000_006d_close_stale_chosen
-- Objetivo : feature 006, tarefa 006d (pequena, sem pipeline).
--            R4 (05-qa-006c.md; gate 4 de 11/12 em docs/decisions.md: "fechar
--            ao fim de N dias"): um pedido público escolhido cujo acesso ao
--            escritório escolhido foi retirado e cujo prazo de escolha já
--            acabou ficava "escolhido" para sempre (sem lembretes, sem contar
--            como expirado, sem retenção). A tarefa public-requests-tick passa a
--            fechá-lo N dias depois (configuração, 30 por defeito).
--            P13 (polimento-006c.md): frase do aviso do fusível ao admin
--            ("…: 20 na última hora", sem "mais de").
-- Data     : 2026-12-15
-- Estado   : APLICADA a 2026-12-15 pelo lead (escrita pelo supabase-dev; pela API
--            de gestão depois de mostrar o resumo ao Henrique).
--            Aplicar DEPOIS de 20261211120000_006c1_quality_limits.
-- Testes   : supabase/tests/006d_qa.sql (DO único; termina em erro
--            propositado = ROLLBACK). Regressão: igual a antes, exceto F01 e
--            G01 da 006c1_isolation_matrix, que procuram a frase antiga do
--            fusível ("mais de …"): passam a FAIL até o qa acertar as linhas
--            533 e 560 desse ficheiro para a frase nova (mudança esperada).
--
-- =============================================================================
-- RESUMO PARA O HENRIQUE
-- =============================================================================
--  * Configuração nova: chosen_no_access_close_days = 30 (muda com UPDATE em
--    private.public_request_ops_config, sem migração).
--  * A tarefa de 15 em 15 minutos fecha o pedido público quando: há uma
--    escolha por confirmar, o cliente retirou o acesso ao escritório escolhido
--    e já passaram 30 dias depois do MAIS TARDE entre o fim do prazo de
--    escolha (14 dias) e a retirada do acesso. Se o cliente voltar a dar
--    acesso antes disso, não fecha.
--  * Fechar = a escolha deixa de estar em vigor (como numa troca) e o pedido
--    passa a "expirado" (terminou sem escolha). Conta como expirado nos
--    números do admin (no dia do fecho). Sem avisos a ninguém.
--  * O pedido ao escritório que nasceu da escolha (002) NÃO é tocado: fica com
--    as regras dele.
--  * DESTRUTIVA NO TEMPO (precisa do OK explícito do Henrique): 30 dias depois
--    do fecho (retention_days), a retenção diária passa a apagar também estes
--    pedidos: respostas, resumo, ofertas, leituras, notificações do pedido
--    público e as linhas da escolha. Ao aplicar não apaga nada (0 pedidos
--    públicos ao vivo a 15/12). Para não apagar: não aplicar a secção 4
--    (retenção) e a secção 3 (guarda) ou pedir a variante sem retenção.
--  * Fusível: avisos NOVOS ao admin dizem "Publicações paradas pelo limite
--    global: 20 na última hora" e "Registos parados pelo limite global: 60 na
--    última hora" (o número vem da configuração). Os já gravados ficam.
--
-- =============================================================================
-- NOTAS DE DESENHO (supabase-dev)
-- =============================================================================
--  * Lido ao vivo a 15/12 (só leitura, API de gestão): pg_get_functiondef das
--    4 funções recriadas (iguais à 006c1), todas com search_path '' e dono
--    postgres; ACL private.* = só postgres; trg_public_request_choices_guard
--    = postgres e service_role (CREATE OR REPLACE mantém dono e ACL).
--    Configuração ao vivo: fusível 20 publicações e 60 registos por hora,
--    retenção 30 dias. 0 pedidos públicos, 0 escolhas, 0 marcas. 3 tarefas
--    pg_cron (account-deletion-tick, public-requests-tick, -retention).
--  * Estado final "expirado" sem mudar private.pr_state: a escolha passa a ter
--    superseded_at (o único conceito de "escolha em vigor" usado em todas as
--    RPCs, guardas e na tarefa). Sem escolha em vigor, offers > 0 e prazo
--    acabado, pr_state já devolve "expirado", can_choose = false e
--    choose_block = 'closed'; a oferta escolhida passa a "nao_escolhida" para o
--    escritório. A app não precisa de mudar.
--  * Marca nova 'choice_closed' em private.public_request_marks (1 por pedido,
--    choice_id null, event_at = prazo do fecho): torna o passo idempotente e
--    dá à retenção o início dos 30 dias (o closed_at de pr_client_state para
--    "expirado" é o fim da escolha, que aqui é mais antigo).
--  * Contador: 'expired' no dia do prazo do fecho (como a expiração normal usa
--    o dia do prazo, não o da corrida). O 'chosen' já contado fica.
--  * Momento da retirada: max(withdrawn_at) das concessões 'retirada' entre o
--    cliente e o escritório; sem nenhuma, conta do fim da escolha.
--  * Retenção: só pedidos com a marca há mais de retention_days e sem escolha
--    em vigor. Apaga as escolhas da mais recente para a mais antiga
--    (previous_choice_id é RESTRICT); a guarda das escolhas passa a aceitar o
--    DELETE só de escolhas fora de vigor e só dentro da transação registada da
--    retenção (o mesmo padrão da 006c1 para pedidos e ofertas).
--  * Idempotente: ADD COLUMN IF NOT EXISTS, DROP/ADD da restrição de kinds,
--    CREATE OR REPLACE com as mesmas assinaturas. Nada é apagado ao aplicar.
-- =============================================================================

begin;

-- -----------------------------------------------------------------------------
-- 1. Configuração: dias até fechar (R4)
-- -----------------------------------------------------------------------------
alter table private.public_request_ops_config
  add column if not exists chosen_no_access_close_days integer not null default 30
    check (chosen_no_access_close_days between 1 and 3650);
comment on column private.public_request_ops_config.chosen_no_access_close_days is
  '006d (R4): dias depois do fim da escolha e da retirada do acesso (o mais tarde) até a tarefa fechar o pedido como expirado.';

-- -----------------------------------------------------------------------------
-- 2. Marca nova 'choice_closed' (alarga a lista; não apaga linhas)
-- -----------------------------------------------------------------------------
alter table private.public_request_marks drop constraint if exists public_request_marks_kind_check;
alter table private.public_request_marks add constraint public_request_marks_kind_check
  check (kind in ('offers_closed', 'expired', 'client_reminder_first', 'client_reminder_last',
                  'confirm_reminder', 'choice_closed'));

-- -----------------------------------------------------------------------------
-- 3. Guarda das escolhas: a retenção pode apagar escolhas fora de vigor
-- -----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.trg_public_request_choices_guard()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
begin
  if tg_op = 'DELETE' then
    if old.client_id = private.account_erasure_client('erase') then  -- 007a
      return old;
    end if;
    -- 006d: retenção de uma escolha já fora de vigor (pedido fechado pela tarefa)
    if old.superseded_at is not null then
      if private.pr_retention_active() then
        return old;
      end if;
    end if;
    raise exception 'A escolha não se apaga' using errcode = '42501';
  end if;
  if (new.id, new.public_request_id, new.offer_id, new.office_id, new.client_id, new.request_id, new.batch_id,
      new.grant_id, new.consent_version, new.idempotency_key, new.fingerprint, new.reaccess,
      new.previous_choice_id, new.previous_access, new.chosen_at, new.confirm_until)
     is distinct from
     (old.id, old.public_request_id, old.offer_id, old.office_id, old.client_id, old.request_id, old.batch_id,
      old.grant_id, old.consent_version, old.idempotency_key, old.fingerprint, old.reaccess,
      old.previous_choice_id, old.previous_access, old.chosen_at, old.confirm_until) then
    raise exception 'A escolha não muda' using errcode = '42501';
  end if;
  if old.superseded_at is not null and new.superseded_at is distinct from old.superseded_at then
    raise exception 'A troca não se altera' using errcode = '42501';
  end if;
  if old.confirmed_at is not null
     and (new.confirmed_premium, new.confirm_reason, new.confirmed_at, new.confirmed_by)
         is distinct from (old.confirmed_premium, old.confirm_reason, old.confirmed_at, old.confirmed_by) then
    raise exception 'O prémio confirmado não se altera' using errcode = '42501';
  end if;
  return new;
end;
$function$;

-- -----------------------------------------------------------------------------
-- 4. Retenção: inclui os pedidos fechados pela tarefa (006d)
-- -----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION private.public_requests_retention()
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_cfg    private.public_request_ops_config;
  v_p      public.public_requests;
  v_s      record;
  v_cut    timestamptz;
  v_del    integer := 0;
  v_fail   integer := 0;
  v_res    jsonb;
  v_chosen boolean;   -- 006d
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
      and (not exists (select 1 from public.public_request_choices c where c.public_request_id = p.id)
           -- 006d (R4): escolha fechada pela tarefa há mais de retention_days
           or (exists (select 1 from private.public_request_marks k
                       where k.public_request_id = p.id and k.kind = 'choice_closed' and k.event_at <= v_cut)
               and not exists (select 1 from public.public_request_choices c
                               where c.public_request_id = p.id and c.superseded_at is null)))
    order by p.published_at, p.id
  loop
    begin
      select * into v_s from private.pr_client_state(v_p);
      v_chosen := exists (select 1 from public.public_request_choices c where c.public_request_id = v_p.id);
      -- 006d: com escolha, só a fechada pela tarefa (o prazo vem da marca, no filtro acima)
      continue when v_chosen and v_s.status is distinct from 'expirado';
      continue when v_s.status not in ('cancelado', 'sem_ofertas', 'expirado') or v_s.closed_at > v_cut;
      -- O contador do fecho tem de estar gravado antes (story 2.3)
      continue when v_s.status = 'sem_ofertas'
        and not exists (select 1 from private.public_request_marks k
                        where k.public_request_id = v_p.id and k.kind = 'offers_closed');
      continue when v_s.status = 'expirado' and not v_chosen
        and not exists (select 1 from private.public_request_marks k
                        where k.public_request_id = v_p.id and k.kind = 'expired');
      delete from public.notifications n where n.object_type = 'public_request' and n.object_id = v_p.id;
      update public.office_client_blocks b set via_public_request_id = null where b.via_public_request_id = v_p.id;
      delete from public.public_request_views v where v.public_request_id = v_p.id;
      -- 006d: escolhas já fora de vigor (a mais recente primeiro, pela ligação
      -- previous_choice_id); o pedido ao escritório (002) fica, com as suas regras
      if v_chosen then
        loop
          delete from public.public_request_choices c
          where c.public_request_id = v_p.id and c.superseded_at is not null
            and not exists (select 1 from public.public_request_choices d where d.previous_choice_id = c.id);
          exit when not found;
        end loop;
      end if;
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
$function$;

-- -----------------------------------------------------------------------------
-- 5. Tarefa: passo 4b fecha as escolhas paradas sem acesso (R4)
-- -----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION private.public_requests_tick()
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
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
  v_stale  integer := 0;   -- 006d
  v_at     timestamptz;    -- 006d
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

  -- 4b. 006d (R4): escolha com o acesso retirado e o prazo de escolha acabado.
  --     Sem nada a fazer pelo cliente nem pelo escritório, ficava "escolhido"
  --     para sempre. N dias (configuração) depois do mais tarde entre o fim da
  --     escolha e a retirada do acesso, a escolha deixa de estar em vigor
  --     (superseded_at, como numa troca) e o pedido passa a "expirado": conta
  --     como expirado (dia do prazo do fecho) e entra na retenção 30 dias
  --     depois do fecho. Sem avisos (foi o cliente que retirou o acesso; o
  --     escritório já não tem acesso).
  for v_c in
    select c.id, c.public_request_id, c.client_id, c.office_id
    from public.public_request_choices c
    join public.public_requests r on r.id = c.public_request_id
    where c.superseded_at is null and c.confirmed_at is null
      and r.cancelled_at is null
      and not private.has_active_grant(c.client_id, c.office_id)
      and not exists (select 1 from private.public_request_marks k
                      where k.public_request_id = c.public_request_id and k.kind = 'choice_closed')
    order by c.chosen_at, c.id
  loop
    begin
      select * into v_p from public.public_requests p where p.id = v_c.public_request_id;
      select * into v_s from private.pr_state(v_p);
      continue when v_s.status is distinct from 'escolhido'
                 or v_s.choice_state is distinct from 'acesso_retirado'
                 or v_s.choice_id is distinct from v_c.id;
      select max(g.withdrawn_at) into v_at from public.consent_grants g
      where g.client_id = v_c.client_id and g.office_id = v_c.office_id and g.status = 'retirada';
      v_at := greatest(v_s.choose_until, coalesce(v_at, v_s.choose_until))
              + make_interval(days => v_cfg.chosen_no_access_close_days);
      continue when now() < v_at;
      insert into private.public_request_marks (public_request_id, kind, result, event_at)
      values (v_c.public_request_id, 'choice_closed', 'expirado', v_at)
      on conflict on constraint public_request_marks_key do nothing;
      get diagnostics v_n = row_count;
      continue when v_n = 0;
      update public.public_request_choices c set superseded_at = v_at
       where c.id = v_c.id and c.superseded_at is null;
      perform private.pr_count('expired', private.pr_day(v_at), v_p.type_code, v_p.district, null);
      v_stale := v_stale + 1;
    exception when others then
      v_fail := v_fail + 1;
      perform private.pr_task_failed('tick', 'close_chosen', sqlstate);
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
                              'confirm_reminders', v_conf, 'closed_chosen', v_stale, 'digests', v_dig,
                              'failures', v_fail);
  insert into private.public_request_task_log (job, step, ok, counts) values ('tick', 'run', v_fail = 0, v_res);
  return v_res;
end;
$function$;

-- -----------------------------------------------------------------------------
-- 6. P13: frase do aviso do fusível (só avisos novos)
-- -----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION private.trg_pr_counters_limits()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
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
          'Registos parados pelo limite global: '
            || (select k.fuse_register_per_hour from private.public_request_ops_config k where k.id) || ' na última hora',
          'Os registos novos são recusados até a contagem da última hora baixar.');
      else
        perform private.pr_count('limit_global_publish', v_day, new.type_code, null, null);
        perform private.pr_alert_admins('global_publish', null, 'limite_global',
          'Publicações paradas pelo limite global: '
            || (select k.fuse_publish_per_hour from private.public_request_ops_config k where k.id) || ' na última hora',
          'As publicações novas são recusadas até a contagem da última hora baixar.');
      end if;
    else
      null;
  end case;
  return null;
end;
$function$;

-- -----------------------------------------------------------------------------
-- 7. Privilégios (iguais aos de antes; CREATE OR REPLACE já os mantém)
-- -----------------------------------------------------------------------------
revoke all on function private.trg_pr_counters_limits() from public, anon, authenticated, service_role;
revoke all on function private.public_requests_tick() from public, anon, authenticated, service_role;
revoke all on function private.public_requests_retention() from public, anon, authenticated, service_role;

commit;

-- =============================================================================
-- VERIFICAÇÃO AO VIVO (lead, depois de aplicar; só leitura, como postgres)
-- =============================================================================
-- W1 Configuração (esperado 30 | 30 | 20 | 60):
--   select chosen_no_access_close_days, retention_days, fuse_publish_per_hour, fuse_register_per_hour
--   from private.public_request_ops_config;
-- W2 Restrição das marcas (esperado: contém 'choice_closed'):
--   select pg_get_constraintdef(oid) from pg_constraint
--   where conrelid = 'private.public_request_marks'::regclass and conname = 'public_request_marks_kind_check';
-- W3 Funções recriadas: 1 assinatura, search_path vazio, definer como antes,
--    ACL igual (esperado 4 linhas:
--      trg_public_request_choices_guard | f | {search_path=""} | {postgres=X/postgres,service_role=X/postgres}
--      public_requests_retention / public_requests_tick / trg_pr_counters_limits | t | {search_path=""} | {postgres=X/postgres}):
--   select p.oid::regprocedure, p.prosecdef, p.proconfig, p.proacl
--   from pg_proc p join pg_namespace n on n.oid = p.pronamespace
--   where (n.nspname, p.proname) in (('public', 'trg_public_request_choices_guard'),
--     ('private', 'public_requests_tick'), ('private', 'public_requests_retention'),
--     ('private', 'trg_pr_counters_limits'))
--   order by 1;
-- W4 Corpos novos (esperado t | t | t | f):
--   select position('choice_closed' in pg_get_functiondef('private.public_requests_tick()'::regprocedure)) > 0,
--          position('choice_closed' in pg_get_functiondef('private.public_requests_retention()'::regprocedure)) > 0,
--          position('pr_retention_active' in pg_get_functiondef('public.trg_public_request_choices_guard()'::regprocedure)) > 0,
--          position('mais de' in pg_get_functiondef('private.trg_pr_counters_limits()'::regprocedure)) > 0;
-- W5 Primeira corrida depois de aplicar (15 min; esperado ok = true e a chave
--    closed_chosen em counts):
--   select job, step, ok, code, counts, ran_at from private.public_request_task_log
--   order by ran_at desc limit 3;
-- W6 Testes: supabase/tests/006d_qa.sql (esperado "QA 006d: 9 PASS, 0 FAIL").
--    Regressão (validada a 15/12 num Postgres 16 local descartável com todas as
--    migrações por ordem e a 006d aplicada duas vezes): 006a 42/0, 006b 43/0,
--    006b extra 20/0/2, 006c extra 14/0/1, 007a 35/0 iguais a antes; 006c1
--    30/0 passa a 28/2 (F01, G01: frase antiga do fusível no teste).
-- =============================================================================
