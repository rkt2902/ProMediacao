-- =============================================================================
-- Migração 20261210120000_006b5_request_client_email
-- Objetivo : ponto A3 do polimento da 006b
--            (docs/features/006-pedido-publico/polimento-006b.md; decisão do
--            lead de 08/12 em docs/decisions.md: adiado para uma migração
--            pequena). A cabeça do pedido do mediador (ecrã 16 do 03-design da
--            006 e render mediador-pedido-*) mostra o email do cliente por
--            baixo do nome. O get_request passa a devolver client_email, no
--            fim, só ao mediador do escritório com concessão ATIVA do cliente.
-- Data     : 2026-12-10
-- Estado   : APLICADA a 2026-12-10 pelo lead (API de gestão) e verificada ao vivo.
--            o resumo ao Henrique; atualizar esta linha depois).
--            Aplicar DEPOIS da 20261209120000_007a3_withdrawal_notice (todas
--            as anteriores aplicadas).
-- Testes   : supabase/tests/006b5_client_email.sql (novo; esperado
--            "QA 006b5: 12 PASS, 0 FAIL (de 12 linhas)") e, sem regressões, as
--            matrizes que usam o get_request: 002, 003, 004a, 005a, 006b,
--            006b extra, 006b3 e 007a (+ 007a extra), com os mesmos totais de
--            antes. O S01 da 006b3 passa a aceitar colunas depois de
--            refused_at (antes exigia que refused_at fosse a última). Todos
--            terminam em erro propositado = ROLLBACK. Provados a 10/12 ao
--            vivo, cada um com o corpo desta migração dentro da mesma
--            transação desfeita (nada ficou aplicado).
--
-- =============================================================================
-- RESUMO PARA O HENRIQUE
-- =============================================================================
--  * No ecrã de um pedido, o mediador passa a ver o email do cliente por
--    baixo do nome ("De Joana Rebelo Antunes" / "joana@..."), como no desenho
--    aprovado. Interessa sobretudo nos pedidos que nascem de uma escolha de
--    oferta, em que o escritório ainda não conhece o cliente.
--  * Ninguém passa a ver mais do que já via: o escritório com acesso ATIVO do
--    cliente já vê este email na lista de clientes e no perfil do cliente.
--    Sem acesso ativo (pendente, recusado, retirado), outro escritório,
--    administrador, visitante sem sessão ou conta apagada: o email não vem.
--  * O próprio cliente não recebe o email nesta coluna (já o conhece; a app
--    do cliente não o usa).
--  * NADA DESTRUTIVO PARA DADOS: 0 tabelas, 0 colunas e 0 linhas apagadas ou
--    alteradas. Uma função de leitura (get_request) é recriada com o mesmo
--    nome e o mesmo parâmetro e 1 coluna nova no fim; por isso é apagada e
--    criada de novo na mesma transação (como a 006b3 já fez). As permissões
--    ficam iguais às de hoje (só utilizadores com sessão; nada para
--    anónimos). A app atual continua a funcionar sem mudança (lê as colunas
--    por nome e ignora a nova).
--
-- =============================================================================
-- CONTRATO PARA A APP (flutter-dev; tudo o resto igual ao da 006b3)
-- =============================================================================
-- get_request(p_request_id uuid)   mesmo nome, mesmo parâmetro, as mesmas 22
--   colunas pela mesma ordem (request_id ... items, status, refused_at), e no
--   fim:
--     client_email text|null
--       - texto: quem chama é mediador do escritório do pedido E esse
--         escritório tem a concessão do cliente em estado 'ativa' E a conta
--         do cliente não está apagada. É profiles.email, o mesmo valor que
--         list_office_clients devolve em "email".
--       - null: em todos os outros casos, incluindo o próprio cliente
--         titular (decisão desta migração: a coluna é só para o mediador).
--   Na prática, um mediador só recebe linhas com concessão ativa
--   (private.mediator_sees_request, sem mudança), por isso no ecrã do
--   mediador client_email vem sempre preenchido; tratar null na mesma (não
--   mostrar a linha do email).
--   RequestDetail.fromRow: ler row['client_email'] como String? (campo novo
--   opcional, ex.: clientEmail). Quem vê o quê, 0 linhas = sem acesso, e
--   erros: tudo igual. Nenhuma RPC nova.
--
-- =============================================================================
-- VERIFICAÇÃO AO VIVO (QA, depois de o lead aplicar; só leitura)
-- =============================================================================
-- V1 Assinatura (esperado: 1 linha; args 'p_request_id uuid'; res termina em
--    ', status text, refused_at timestamp with time zone, client_email text)';
--    prosecdef t; proconfig {search_path=""}):
--   select pg_get_function_identity_arguments(p.oid) as args,
--          pg_get_function_result(p.oid) as res, p.prosecdef, p.proconfig
--   from pg_proc p join pg_namespace n on n.oid = p.pronamespace
--   where n.nspname = 'public' and p.proname = 'get_request';
-- V2 Permissões (esperado: anon f, authenticated t, service_role t,
--    public f; proacl igual ao de antes:
--    {postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}):
--   select has_function_privilege('anon', 'public.get_request(uuid)', 'execute') as anon,
--          has_function_privilege('authenticated', 'public.get_request(uuid)', 'execute') as auth,
--          has_function_privilege('service_role', 'public.get_request(uuid)', 'execute') as srv,
--          exists (select 1 from pg_proc p, aclexplode(p.proacl) a
--                  where p.oid = 'public.get_request(uuid)'::regprocedure and a.grantee = 0) as public,
--          (select proacl::text from pg_proc where oid = 'public.get_request(uuid)'::regprocedure) as acl;
-- V3 Regra no corpo (esperado: t, t):
--   select p.prosrc like '%private.mediator_sees_client(x.client_id)%' as regra,
--          p.prosrc like '%x.client_deleted_at is null%' as apagada
--   from pg_proc p where p.oid = 'public.get_request(uuid)'::regprocedure;
-- V4 Sem sessão (como postgres) o get_request não devolve nada
--    (esperado: 0):
--   select count(*) from public.get_request(
--     (select id from public.requests order by created_at desc limit 1));
-- V5 Testes: supabase/tests/006b5_client_email.sql (12 PASS, 0 FAIL) e as
--    matrizes 002, 005a, 006b, 006b3 e 007a com os totais de sempre.
--
-- =============================================================================
-- NOTAS DE DESENHO
-- =============================================================================
--  * Estado lido ao vivo a 10/12 (API de gestão, só leitura): get_request(uuid)
--    é a versão da 006b3 (22 colunas, SQL, STABLE SECURITY DEFINER,
--    search_path ''), proacl {postgres, authenticated, service_role}, sem
--    overloads e sem dependências (nenhuma vista nem função a chama).
--  * A regra do email é a que o live já usa para dar o perfil (e o email) do
--    cliente a um mediador: a política profiles_select_mediator_active =
--    private.mediator_sees_client(id) = my_role() = 'mediador' e concessão
--    'ativa' do cliente no escritório de quem chama. Aqui exige-se ainda que
--    o escritório da linha seja o de quem chama (x.office_id =
--    my_office_id(); para um mediador é sempre, pela lateral de antes).
--    list_office_clients também dá o email com concessão 'pendente' ou
--    'recusada' (foi o mediador que o escreveu no convite); aqui não, por
--    decisão do lead: só 'ativa' (e o mediador nem vê o pedido sem ela).
--  * Conta apagada (007a/007a2): profiles.deleted_at não nulo => null, mesmo
--    que alguma concessão ficasse 'ativa' (reforço; no apagamento todas
--    passam a 'retirada' e os pedidos desaparecem). my_role() já é nulo para
--    um mediador apagado.
--  * Corpo igual ao da 006b3, só com c.email e c.deleted_at no subselect e a
--    coluna nova no fim. Permissões repostas tal como estão ao vivo.
-- =============================================================================

begin;

-- Coluna nova no fim => o tipo de retorno muda: apagar e criar de novo na
-- mesma transação (CREATE OR REPLACE não muda o tipo de retorno; a lista de
-- parâmetros é a mesma, por isso não fica nenhum overload).
drop function if exists public.get_request(uuid);

create function public.get_request(p_request_id uuid)
returns table (
  request_id uuid,
  client_id uuid,
  client_name text,
  office_id uuid,
  office_name text,
  type_code text,
  type_name text,
  type_note text,
  origin text,
  stage smallint,
  allow_policy_conditions boolean,
  message text,
  author_name text,
  created_at timestamptz,
  documents_sent_at timestamptz,
  review_started_at timestamptz,
  sent_to_insurers_at timestamptz,
  access_withdrawn boolean,
  access_withdrawn_at timestamptz,
  items jsonb,
  status text,
  refused_at timestamptz,
  client_email text
)
language sql
stable
security definer
set search_path = ''
as $$
  select x.id, x.client_id, x.client_name, x.office_id, x.office_name,
         x.insurance_type_code, x.type_name, x.type_note, x.origin, x.stage,
         x.allow_policy_conditions, x.message, x.author_name, x.created_at,
         x.documents_sent_at, x.review_started_at, x.sent_to_insurers_at,
         x.withdrawn,
         case when x.withdrawn then
           (select max(g.withdrawn_at) from public.consent_grants g
            where g.client_id = x.client_id and g.office_id = x.office_id)
         end,
         coalesce((select jsonb_agg(jsonb_build_object('id', i.id, 'position', i.position, 'kind', i.kind,
                                                       'label', i.label, 'source', i.source)
                                    order by i.position)
                   from public.request_items i where i.request_id = x.id), '[]'::jsonb),
         case
           when x.refused_at is not null then 'recusado'
           when x.withdrawn then 'sem_acesso'
           when x.stage = 1 then 'por_responder'
           when x.stage = 2 then 'documentos_enviados'
           when x.stage = 3 then 'em_analise'
           else 'enviado_seguradoras'
         end,
         x.refused_at,
         -- 006b5: só o mediador do escritório da linha com concessão ativa
         -- do cliente (a regra de profiles_select_mediator_active), e nunca
         -- de uma conta apagada. O próprio cliente, admin e outros: null.
         case
           when x.client_deleted_at is null
            and x.office_id = private.my_office_id()
            and private.mediator_sees_client(x.client_id)
           then x.client_email
         end
  from (
    select q.id, q.client_id, c.full_name as client_name, r.office_id, o.name as office_name,
           q.insurance_type_code, q.type_name, q.type_note, q.origin, q.stage,
           q.allow_policy_conditions, q.message, a.full_name as author_name, q.created_at,
           q.documents_sent_at, q.review_started_at, q.sent_to_insurers_at,
           not private.has_active_grant(q.client_id, r.office_id) as withdrawn,
           f.refused_at,
           c.email as client_email,
           c.deleted_at as client_deleted_at
    from public.requests q
    cross join lateral (
      select rr.office_id from public.request_recipients rr
      where rr.request_id = q.id
        and (q.client_id = auth.uid() or rr.office_id = private.my_office_id())
      order by rr.created_at, rr.office_id
      limit 1
    ) r
    join public.offices o on o.id = r.office_id
    join public.profiles c on c.id = q.client_id
    left join public.profiles a on a.id = q.author_id
    left join public.request_refusals f on f.request_id = q.id
    where q.id = p_request_id
      and (q.client_id = auth.uid() or private.mediator_sees_request(q.id))
  ) x;
$$;

comment on function public.get_request(uuid) is
  'Detalhe de um pedido (cliente titular ou mediador com concessão ativa). 006b3: status (recusado | sem_acesso | por_responder | documentos_enviados | em_analise | enviado_seguradoras) e refused_at no fim. 006b5: client_email no fim, só para o mediador do escritório com concessão ativa (conta não apagada); null para todos os outros, incluindo o próprio cliente.';

-- Permissões exatamente como ao vivo antes desta migração:
-- {postgres=X/postgres, authenticated=X/postgres, service_role=X/postgres}.
revoke all on function public.get_request(uuid) from public, anon;
grant execute on function public.get_request(uuid) to authenticated, service_role;

commit;

notify pgrst, 'reload schema';
