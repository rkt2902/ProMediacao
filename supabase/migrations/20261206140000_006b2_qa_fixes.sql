-- =============================================================================
-- Migração 20261206140000_006b2_qa_fixes
-- Objetivo : correções de servidor do QA da 006b
--            (docs/features/006-pedido-publico/05-qa-006b.md):
--            BUG-2 (bloquear pelo resumo não pode reidentificar o cliente),
--            R2 (acesso retirado à escolha: o pedido volta a "para escolher"),
--            R3 (feriados nacionais de 2028) e R4/R5 (filtro de contactos da
--            nota: NFKC, "procure-nos" e afins, menos falsos positivos dos
--            9 algarismos).
-- Data     : 2026-12-06
-- Estado   : NÃO APLICADA (o lead aplica pela API de gestão depois de mostrar
--            o resumo ao Henrique; atualizar esta linha depois).
--            Aplicar DEPOIS da 20261206120000_006b_offers. Não depende da
--            20261207120000_007a_account_deletion nem ela desta (não tocam nas
--            mesmas funções); aplicar esta primeiro, pela ordem dos ficheiros.
-- Testes   : supabase/tests/006b_isolation_matrix.sql (esperado 43 PASS,
--            0 FAIL) e supabase/tests/006b_qa_extra.sql (esperado 18 PASS,
--            0 FAIL, 2 RISCO). Os dois terminam em erro propositado = ROLLBACK.
--
-- =============================================================================
-- RESUMO PARA O HENRIQUE
-- =============================================================================
--  * Bloquear um cliente pelo resumo deixa de esconder as ofertas que esse
--    cliente já escolheu (o escritório já o conhece pelo nome; escondê-las
--    revelava quem tinha publicado o pedido bloqueado). O bloqueio continua a
--    esconder os pedidos abertos, os futuros e as ofertas não escolhidas.
--  * Quando a cliente retira o acesso ao escritório que escolheu (mesmo com o
--    prémio já confirmado), o pedido público volta a "para escolher" até ao
--    fim do prazo de escolha: as outras ofertas válidas voltam a poder ser
--    escolhidas e os outros escritórios voltam a ver a sua como "Enviada".
--  * Feriados nacionais de 2028 acrescentados (13). Falta 2029: acrescentar
--    antes do fim de 2028.
--  * Filtro de contactos da nota mais justo: apanha algarismos de largura
--    total, "procure-nos", "siga-nos", "pesquise-nos" e afins; deixa passar
--    valores como "150 / 300 / 500 €" ou "100.000.000 €". Continuam a passar
--    (risco aceite) o número por extenso, o email sem @ e o telefone escrito
--    com pontos ("912.345.678").
--  * NADA DESTRUTIVO: 0 linhas apagadas ou alteradas. 13 linhas novas de
--    feriados; 4 funções existentes recriadas com o mesmo nome, os mesmos
--    parâmetros e as mesmas colunas.
--
-- =============================================================================
-- CONTRATO (o que muda para a app; tudo o resto igual ao da 006b)
-- =============================================================================
--  * Sem RPCs novas, sem colunas novas, sem códigos de erro novos. Nenhuma
--    assinatura muda.
--  * OFFICE_OFFER_ROW (get_my_office_offer, list_my_office_offers) e
--    my_office_offer_ids: uma oferta que já foi escolhida (em vigor ou
--    substituída) continua a aparecer depois de o escritório bloquear esse
--    cliente ('escolhida' ou 'nao_escolhida', como antes do bloqueio). As
--    ofertas não escolhidas a um cliente bloqueado continuam escondidas.
--  * Estado do pedido público (get_my_public_request, list_my_public_requests
--    e o carimbo das ofertas dos outros escritórios):
--      para_escolher passa a cobrir também "há uma escolha em vigor, mas a
--      cliente retirou o acesso a esse escritório (choice_state =
--      'acesso_retirado') e choose_until ainda não passou". Antes ficava
--      'escolhido' ou 'confirmado'. Nesse caso os campos da escolha
--      (chosen_*, confirmed_*, above_max_pct, ...) continuam preenchidos,
--      can_choose = true, choose_block = null e closed_at = null.
--      Passado choose_until fica como antes ('escolhido' ou 'confirmado').
--      Se a cliente voltar a dar acesso a esse escritório pela 001, volta a
--      'escolhido'/'confirmado' (o estado é calculado a cada leitura).
--    Consequências (regras da 006a/006b que já usam para_escolher):
--      - conta como "em curso" para o limite de 2 por tipo (ongoing_count);
--      - cancel_public_request aceita cancelar (antes: request_closed);
--      - a linha "A sua oferta" dos OUTROS escritórios volta a 'enviada'
--        (ou 'expirada' pela validade) em vez de 'nao_escolhida';
--      - o escritório escolhido continua a ver 'escolhida' (request_id null,
--        sem acesso);
--      - os escritórios continuam sem ver o pedido na lista e sem poder
--        dar ou alterar ofertas (para_escolher não está aberto a ofertas).
--    A app (BUG-5) deve mostrar "Retirou o acesso a {escritório}" pelo
--    choice_state = 'acesso_retirado', não pelo status.
--  * Prazo de 3 dias úteis: feriados de 2028 contam (Sexta-feira Santa
--    14/04/2028, Corpo de Deus 15/06/2028, ...). Prazos já dados não mudam.
--  * Nota e "Outra" seguradora (note_has_contact 22023): regra nova
--      - texto normalizado com NFKC (algarismos e letras de largura total,
--        espaço não separável) e traços tipográficos lidos como "-";
--      - telefone = 9 algarismos a começar por 2, 3, 8 ou 9, separados só
--        por espaços e/ou um hífen, não colados a outros algarismos (nem
--        por espaço, ponto ou vírgula) e não seguidos de "€"/"eur"; ou um
--        número internacional ("+" ou "00" e 8+ algarismos);
--      - "-me"/"-nos" depois de procurar, pesquisar, encontrar, seguir,
--        contactar, ligar, telefonar, escrever, mandar, chamar, falar;
--        "google", "linkedin", "tiktok", "youtube";
--      - o resto igual (email, "arroba", URL, domínios, verbos e redes).
--    Passam a ser aceites: "150 / 300 / 500 €", "100.000.000 €",
--    "250 000 000 €", "Falta-me confirmar o capital". A app não valida a
--    nota localmente além do comprimento (o servidor decide).
--
-- =============================================================================
-- VERIFICAÇÃO AO VIVO (QA, depois de o lead aplicar; só leitura)
-- =============================================================================
-- V1 Feriados (esperado: 2026 13, 2027 13, 2028 13):
--   select extract(year from day)::int, count(*) from public.public_holidays group by 1 order by 1;
-- V2 Prazos (esperado: 2028-04-18 2028-06-19 2026-12-10):
--   select private.pr_add_working_days('2028-04-12', 3), private.pr_add_working_days('2028-06-14', 2),
--          private.pr_add_working_days('2026-12-05', 3);
-- V3 Funções recriadas: 1 overload cada, search_path fixo, corpo novo
--   (esperado: 4 linhas, 1, t, t; definer t só em my_office_offer_ids):
--   select n.nspname || '.' || p.proname, count(*) over (partition by p.proname) as overloads,
--          p.prosecdef as definer,
--          coalesce('search_path=""' = any (p.proconfig), false) as path_fixed,
--          case p.proname
--            when 'pr_state' then p.prosrc like '%''acesso_retirado'' and now() < choose_until then ''para_escolher''%'
--            when 'pr_office_offer_rows' then p.prosrc like '%c.id is not null or not private.pr_client_blocked%'
--            when 'my_office_offer_ids' then p.prosrc like '%c.offer_id = o.id%'
--            when 'offer_text_has_contact' then p.prosrc like '%normalize(%NFKC)%'
--          end as body_new
--   from pg_proc p join pg_namespace n on n.oid = p.pronamespace
--   where (n.nspname = 'private' and p.proname in ('pr_state', 'pr_office_offer_rows', 'offer_text_has_contact'))
--      or (n.nspname = 'public' and p.proname = 'my_office_offer_ids')
--   order by 1;
-- V4 Execução (esperado: 0 0, e t para my_office_offer_ids):
--   select count(*) filter (where has_function_privilege('authenticated', p.oid, 'execute')),
--          count(*) filter (where has_function_privilege('anon', p.oid, 'execute'))
--   from pg_proc p join pg_namespace n on n.oid = p.pronamespace
--   where n.nspname = 'private' and p.proname in ('pr_state', 'pr_office_offer_rows', 'offer_text_has_contact');
--   select has_function_privilege('authenticated', 'public.my_office_offer_ids(uuid[])', 'execute'),
--          has_function_privilege('anon', 'public.my_office_offer_ids(uuid[])', 'execute');  -- t, f
-- V5 Filtro (esperado: true,true,true,true,true,false,false,false,false):
--   select string_agg(private.offer_text_has_contact(s)::text, ',' order by n)
--   from unnest(array['９１２３４５６７８', 'procure-nos no Google', 'Ligue 22 345 67 89',
--                     '+351 912 345 678', 'ana@exemplo.pt', 'Franquia de 150 / 300 / 500 €',
--                     'Capital de RC 100.000.000 €', 'Capital de 250 000 000 €',
--                     'Falta-me confirmar o capital']) with ordinality as t(s, n);
-- V6 Nada foi escrito fora dos feriados (esperado: os mesmos números de antes
--   de aplicar; a 06/12: 0 0 0 0):
--   select (select count(*) from public.public_request_offers), (select count(*) from public.public_request_choices),
--          (select count(*) from public.office_client_blocks), (select count(*) from public.public_request_offer_audit);
-- V7 supabase/tests/006b_isolation_matrix.sql: "QA 006b: 43 PASS, 0 FAIL";
--    supabase/tests/006b_qa_extra.sql: "QA 006b extra: 18 PASS, 0 FAIL,
--    2 RISCO" (Q11 para o gate 4; Q08d contornos aceites).
--
-- =============================================================================
-- Notas de desenho
-- =============================================================================
--  * Estado lido ao vivo a 06/12 (só leitura, Postgres 17.12, UTF8): 006b
--    aplicada; 0 ofertas, 0 escolhas, 0 bloqueios; feriados 2026 e 2027 (13
--    cada); os corpos de pr_state, pr_office_offer_rows,
--    offer_text_has_contact, pr_add_working_days, pr_client_blocked,
--    my_office_offer_ids, get_my_office_offer, list_my_office_offers e
--    cancel_public_request são iguais (md5) aos do repositório;
--    normalize(text, NFKC) existe e é imutável.
--  * BUG-2: o filtro do bloqueio em pr_office_offer_rows (e por isso em
--    get_my_office_offer e list_my_office_offers) e em my_office_offer_ids
--    passa a poupar as ofertas com escolha. my_office_offer_ids entra porque
--    era o mesmo oráculo: chamada com o id do pedido da oferta escolhida,
--    deixava de responder depois do bloqueio. O risco já aceite pela 6.4
--    fica: as ofertas NÃO escolhidas a outros pedidos da mesma pessoa
--    desaparecem (liga pedidos anónimos entre si, nunca a um nome).
--  * R2: só o status muda; choice_state, can_choose e choose_block já
--    estavam certos. choose_public_request_offer já aceitava a troca sem a
--    decisão 3 (o acesso anterior não está ativo).
--  * R4/R5: o telefone escrito com pontos deixa de ser apanhado, por decisão
--    do lead (os valores com ponto não podem ser lidos como telefone). Um
--    valor de 9 algarismos com espaços, a começar por 2, 3, 8 ou 9 e sem
--    "€" ("Capital de 250 000 000") continua a ser lido como telefone: tem a
--    mesma forma que "253 000 000". Ver Q08d do script extra.
--  * Idempotente (CREATE OR REPLACE com as mesmas assinaturas, INSERT ... ON
--    CONFLICT DO NOTHING) e numa só transação.
--  * Validação local (06/12, Postgres 16 com stub de auth/storage, 001 a 006b
--    + esta migração aplicada DUAS vezes): matriz 006b 43 PASS, 0 FAIL;
--    006b extra 18 PASS, 0 FAIL, 2 RISCO; regressão 001 66/0 (1 RISCO),
--    001de 15/0, 002 35/0, 002b 13/0, 003 44/0, 003b 11/0, 003c 15/0, 004a
--    61/0, 004a2 17/0, 005a 38/0, 005a extra 12/0, 006a 42/0, 006a extra
--    29/0 (1 RISCO): iguais a antes da 006b2. As queries V1 a V6 dão o
--    esperado.
-- =============================================================================

begin;

-- -----------------------------------------------------------------------------
-- 1. R3: feriados nacionais de 2028 (Páscoa a 16/04/2028)
-- -----------------------------------------------------------------------------
insert into public.public_holidays (day, name) values
  ('2028-01-01', 'Ano Novo'), ('2028-04-14', 'Sexta-feira Santa'), ('2028-04-16', 'Páscoa'),
  ('2028-04-25', 'Dia da Liberdade'), ('2028-05-01', 'Dia do Trabalhador'), ('2028-06-15', 'Corpo de Deus'),
  ('2028-06-10', 'Dia de Portugal'), ('2028-08-15', 'Assunção de Nossa Senhora'),
  ('2028-10-05', 'Implantação da República'), ('2028-11-01', 'Dia de Todos os Santos'),
  ('2028-12-01', 'Restauração da Independência'), ('2028-12-08', 'Imaculada Conceição'),
  ('2028-12-25', 'Natal')
on conflict (day) do nothing;

-- -----------------------------------------------------------------------------
-- 2. R4/R5: filtro de contactos (nota e "Outra" seguradora)
-- -----------------------------------------------------------------------------
create or replace function private.offer_text_has_contact(p_text text)
returns boolean
language sql immutable set search_path = ''
as $$
  with t as (
    select lower(translate(normalize(coalesce(p_text, ''), NFKC),
                           'ÁÀÂÃÄÉÈÊËÍÌÎÏÓÒÔÕÖÚÙÛÜÇáàâãäéèêëíìîïóòôõöúùûüç‐‑‒–—―−',
                           'AAAAAEEEEIIIIOOOOOUUUUCaaaaaeeeeiiiiooooouuuuc-------')) as s
  )
  select s ~ '@'
      or s ~ '\((at|arroba)\)|\[(at|arroba)\]|\marroba\M'
      or s ~ 'https?:|www\.'
      or s ~ '\m[a-z0-9-]+\.(pt|com|net|org|eu|io|info|biz|me|app|site|online|co|ly)\M'
      -- Telefone internacional: "+" ou "00" e 8 ou mais algarismos
      or s ~ '\+[[:space:]]*[0-9]([[:space:]]*-?[[:space:]]*[0-9]){7,}'
      or s ~ '\m00[[:space:]-]?[1-9]([[:space:]]*-?[[:space:]]*[0-9]){7,}'
      -- Telefone nacional: 9 algarismos (2, 3, 8 ou 9 à cabeça) separados só
      -- por espaços e hífen; não colado a outro número; não é um valor em €
      or s ~ '(?<![0-9])(?<![0-9][ .,])[2389]([[:space:]]*-?[[:space:]]*[0-9]){8}(?![ .,]?[0-9])(?![[:space:]]*(€|eur))'
      or s ~ '\m(ligue|liguem|telefone|telefonem|telefonar|telemovel|telemoveis|telm|tlm|whatsapp|sms|telegram|messenger|instagram|facebook|linkedin|tiktok|youtube|google|email|mail|contacte|contactem|contactar|visite|site)\M'
      or s ~ '\me-mail\M'
      or s ~ '\m((procur|pesquis|encontr|sig|segu|contact|lig|telefon|escrev|mand|cham)[a-z]*|fale|falem)[[:space:]]*-[[:space:]]*(me|nos)\M'
      or s ~ 'whats[[:space:]]*app'
      or s ~ '\mfale[[:space:]]+(comigo|connosco|conosco)\M'
  from t;
$$;

-- -----------------------------------------------------------------------------
-- 3. R2: escolha com o acesso retirado volta a "para escolher"
--    (igual à 006b; só muda o status do ramo "há uma escolha em vigor")
-- -----------------------------------------------------------------------------
create or replace function private.pr_state(p public.public_requests)
returns table (status text, offers_count integer, offers_until timestamptz, choose_until timestamptz,
               choice_id uuid, choice_state text, can_choose boolean, choose_block text)
language plpgsql stable set search_path = ''
as $$
#variable_conflict use_column
declare
  v_max    integer;
  v_days   integer;
  v_full   timestamptz;
  v_first  timestamptz;
  v_cur    public.public_request_choices;
  v_has    boolean;
begin
  select l.max_offers into v_max from private.public_request_limits() l;
  select l.choose_days into v_days from private.offer_limits() l;

  select count(*)::integer into offers_count
  from public.public_request_offers o where o.public_request_id = p.id;
  if offers_count >= v_max then
    select o.created_at into v_full from public.public_request_offers o
    where o.public_request_id = p.id
    order by o.created_at, o.id offset v_max - 1 limit 1;
  end if;
  select min(c.chosen_at) into v_first from public.public_request_choices c where c.public_request_id = p.id;

  offers_until := least(p.open_until, v_full, v_first);
  choose_until := offers_until + make_interval(days => v_days);

  select * into v_cur from public.public_request_choices c
  where c.public_request_id = p.id and c.superseded_at is null;
  v_has := found;

  if p.cancelled_at is not null then
    status := 'cancelado';
    can_choose := false;
    choose_block := 'closed';
  elsif v_has then
    choice_id := v_cur.id;
    choice_state := case
      when not private.has_active_grant(p.client_id, v_cur.office_id) then 'acesso_retirado'
      when v_cur.confirmed_at is not null then 'confirmado'
      when exists (select 1 from public.request_refusals f where f.request_id = v_cur.request_id) then 'recusado'
      when private.pr_today() > v_cur.confirm_until then 'prazo_passado'
      else 'a_confirmar'
    end;
    -- 006b2 (R2): acesso retirado dentro do prazo de escolha = volta a escolher
    status := case
      when choice_state = 'acesso_retirado' and now() < choose_until then 'para_escolher'
      when v_cur.confirmed_at is not null then 'confirmado'
      else 'escolhido'
    end;
    can_choose := now() < choose_until and choice_state in ('acesso_retirado', 'recusado', 'prazo_passado');
    choose_block := case
      when can_choose then null
      when now() >= choose_until then 'closed'
      when choice_state = 'confirmado' then 'choice_confirmed'
      else 'choice_pending'
    end;
  elsif now() < offers_until then
    status := case when offers_count = 0 then 'a_espera' else 'com_ofertas' end;
    can_choose := offers_count > 0;
    choose_block := case when offers_count = 0 then 'no_offers' end;
  elsif offers_count = 0 then
    status := 'sem_ofertas';
    can_choose := false;
    choose_block := 'closed';
  elsif now() < choose_until then
    status := 'para_escolher';
    can_choose := true;
  else
    status := 'expirado';
    can_choose := false;
    choose_block := 'closed';
  end if;
  return next;
end;
$$;

-- -----------------------------------------------------------------------------
-- 4. BUG-2: o bloqueio não esconde as ofertas já escolhidas
-- -----------------------------------------------------------------------------
-- Linhas de oferta do escritório (OFFICE_OFFER_ROW). Nunca client_id.
-- Ofertas NÃO escolhidas a clientes que o escritório bloqueou ficam de fora;
-- as escolhidas (em vigor ou substituídas) ficam: a relação já é nominal e
-- escondê-las revelava quem publicou o pedido bloqueado.
create or replace function private.pr_office_offer_rows(p_office uuid, p_ids uuid[])
returns table (offer_id uuid, public_request_id uuid, ref text, type_code text, type_name text, district text,
               district_label text, office_name text, office_district text, office_district_label text,
               asf_number text, insurer text, insurer_label text, insurer_other text, premium_min numeric,
               premium_max numeric, monthly_min integer, monthly_max integer, coverages jsonb, deductible text,
               deductible_label text, valid_days integer, valid_until date, note text, created_at timestamptz,
               edited_at timestamptz, can_edit boolean, status text, status_at timestamptz, request_id uuid)
language sql stable set search_path = ''
as $$
  select o.id, r.id, r.ref, r.type_code, t.name, r.district, private.pr_option_label('district', r.district),
         f.name, o.office_district, private.pr_option_label('district', o.office_district), o.asf_number,
         o.insurer, coalesce(o.insurer_other, private.pr_option_label('offer_insurer', o.insurer)), o.insurer_other,
         o.premium_min, o.premium_max, round(o.premium_min / 12)::integer, round(o.premium_max / 12)::integer,
         private.offer_coverages_json(r.type_code, o.coverages), o.deductible,
         private.pr_option_label('offer_deductible_' || r.type_code, o.deductible),
         o.valid_days::integer, o.valid_until, o.note, o.created_at, o.edited_at,
         o.edited_at is null and private.pr_office_sees(p_office, r),
         x.st, x.st_at,
         case when x.st = 'escolhida' and private.has_active_grant(r.client_id, o.office_id) then c.request_id end
  from public.public_request_offers o
  join public.public_requests r on r.id = o.public_request_id
  join public.insurance_types t on t.code = r.type_code
  join public.offices f on f.id = o.office_id
  left join public.public_request_choices c on c.offer_id = o.id
  cross join lateral private.pr_state(r) s
  left join public.public_request_choices cur on cur.id = s.choice_id
  cross join lateral (
    select case
             when r.cancelled_at is not null then 'cancelado'
             when c.id is not null and c.superseded_at is null then 'escolhida'
             when c.id is not null then 'nao_escolhida'
             when s.status in ('confirmado', 'expirado')
                  or (s.status = 'escolhido' and now() >= s.choose_until) then 'nao_escolhida'
             when private.pr_today() > o.valid_until then 'expirada'
             else 'enviada'
           end as st,
           case
             when r.cancelled_at is not null then r.cancelled_at
             when c.id is not null and c.superseded_at is null then c.chosen_at
             when c.id is not null then c.superseded_at
             when s.status = 'confirmado' then cur.confirmed_at
             when s.status in ('expirado', 'escolhido') and now() >= s.choose_until then s.choose_until
             when private.pr_today() > o.valid_until then (o.valid_until::timestamp at time zone 'Europe/Lisbon')
             else o.created_at
           end as st_at
  ) x
  where o.office_id = p_office
    and o.id = any (coalesce(p_ids, '{}'))
    -- 006b2 (BUG-2): a oferta escolhida fica, mesmo depois do bloqueio
    and (c.id is not null or not private.pr_client_blocked(p_office, r.client_id));
$$;

-- "1 de 3 · inclui a sua": a mesma regra (senão era o mesmo oráculo)
create or replace function public.my_office_offer_ids(p_public_request_ids uuid[])
returns table (public_request_id uuid, offer_id uuid)
language plpgsql stable security definer set search_path = ''
as $$
#variable_conflict use_column
begin
  if cardinality(p_public_request_ids) > 200 then
    raise exception 'invalid_input' using errcode = '22023', detail = 'ids';
  end if;
  return query
    select o.public_request_id, o.id
    from public.public_request_offers o
    join public.public_requests r on r.id = o.public_request_id
    where private.my_role() = 'mediador'
      and o.office_id = private.my_office_id()
      and o.public_request_id = any (coalesce(p_public_request_ids, '{}'))
      and (not private.pr_client_blocked(o.office_id, r.client_id)
           or exists (select 1 from public.public_request_choices c where c.offer_id = o.id))
    order by o.public_request_id;
end;
$$;

-- -----------------------------------------------------------------------------
-- 5. Execução (CREATE OR REPLACE mantém os privilégios; repetido por segurança)
-- -----------------------------------------------------------------------------
revoke execute on function
  private.offer_text_has_contact(text), private.pr_state(public.public_requests),
  private.pr_office_offer_rows(uuid, uuid[])
  from public, anon, authenticated;
revoke execute on function public.my_office_offer_ids(uuid[]) from public, anon;
grant execute on function public.my_office_offer_ids(uuid[]) to authenticated;

commit;
