-- =============================================================================
-- Migração 20261206160000_006b3_request_refused
-- Objetivo : BUG-6 da 006b, opção B (docs/features/006-pedido-publico/
--            05-qa-006b.md; decisão do lead de 06/12 em docs/decisions.md):
--            o get_request (detalhe do pedido; ecrã de resposta da cliente e
--            ecrã 3b do mediador) passa a dizer quando o escritório recusou o
--            pedido, com o estado 'recusado' e a data refused_at. Vale para
--            os pedidos normais da 005a e para os nascidos de uma escolha da
--            006b (a recusa está em public.request_refusals, 006b).
-- Data     : 2026-12-06
-- Estado   : NÃO APLICADA (o lead aplica pela API de gestão depois de mostrar
--            o resumo ao Henrique; atualizar esta linha depois).
--            Aplicar DEPOIS da 20261206140000_006b2_qa_fixes. Independente da
--            20261207120000_007a_account_deletion (não tocam nas mesmas
--            funções); aplicar pela ordem dos ficheiros.
-- Testes   : supabase/tests/006b3_request_refused_check.sql (esperado 10 PASS,
--            0 FAIL) e, sem regressões, supabase/tests/006b_isolation_matrix.sql
--            (43 PASS, 0 FAIL). Os dois terminam em erro propositado = ROLLBACK.
--
-- =============================================================================
-- RESUMO PARA O HENRIQUE
-- =============================================================================
--  * Quando um escritório recusa um pedido, a cliente passa a ver isso logo
--    no ecrã do pedido ("Este escritório não pode aceitar este pedido"), em
--    vez de só perceber quando tenta responder.
--  * Ninguém passa a ver mais do que via: a mesma regra de acesso de antes;
--    a recusa já era visível à cliente e ao escritório noutras listas.
--  * NADA DESTRUTIVO PARA DADOS: 0 linhas apagadas ou alteradas, sem tabelas
--    nem colunas novas. Uma função de leitura (get_request) é recriada com o
--    mesmo nome e os mesmos parâmetros, com 2 colunas novas no fim; por isso
--    é apagada e criada de novo na mesma transação (como a 006b fez com
--    get_my_public_request). As permissões ficam iguais (só utilizadores com
--    sessão).
--
-- =============================================================================
-- CONTRATO (para o flutter-dev; tudo o resto igual ao da 002)
-- =============================================================================
-- get_request(p_request_id uuid)   mesmo nome, mesmo parâmetro, mesmas 20
--   colunas pela mesma ordem, e no fim:
--     status text,               -- o mesmo vocabulário de
--                                -- get_client_request_batch (005a/006b):
--                                -- 'recusado'            o escritório recusou
--                                --                       (vem antes de tudo)
--                                -- 'sem_acesso'          concessão já não
--                                --                       ativa (só a cliente;
--                                --                       = access_withdrawn)
--                                -- 'por_responder'       etapa 1
--                                -- 'documentos_enviados' etapa 2
--                                -- 'em_analise'          etapa 3
--                                -- 'enviado_seguradoras' etapa 4
--     refused_at timestamptz|null  -- só com status 'recusado'
--   Recusado: mostrar "Este escritório não pode aceitar este pedido" e nada
--   para responder (o servidor recusa as respostas com request_locked desde a
--   006b). Recusado e acesso retirado ao mesmo tempo: status = 'recusado'
--   (access_withdrawn continua a dizer a verdade sobre a concessão).
--   Pedidos do mediador (origin 'mediador', 002) nunca são recusados.
--   Quem vê o quê: igual à 002 (cliente titular sempre; mediador só com
--   concessão ativa e pedido do seu escritório); 0 linhas = sem acesso.
--   Erros: nenhum novo.
--
-- =============================================================================
-- VERIFICAÇÃO AO VIVO (QA, depois de o lead aplicar; só leitura)
-- =============================================================================
-- V1 Assinatura e colunas (esperado: 1 linha; args 'p_request_id uuid';
--    o resultado termina em ', status text, refused_at timestamp with time
--    zone)'; definer t; search_path fixo):
--   select pg_get_function_identity_arguments(p.oid) as args,
--          pg_get_function_result(p.oid) as res, p.prosecdef, p.proconfig
--   from pg_proc p join pg_namespace n on n.oid = p.pronamespace
--   where n.nspname = 'public' and p.proname = 'get_request';
-- V2 Permissões (esperado: anon f, authenticated t, public f):
--   select has_function_privilege('anon', 'public.get_request(uuid)', 'execute') as anon,
--          has_function_privilege('authenticated', 'public.get_request(uuid)', 'execute') as auth,
--          exists (select 1 from pg_proc p, aclexplode(p.proacl) a
--                  where p.oid = 'public.get_request(uuid)'::regprocedure and a.grantee = 0) as public;
-- V3 Coerência com as recusas existentes (esperado: 0 linhas; como postgres,
--    sem sessão o get_request devolve 0 linhas, por isso compara-se a regra):
--   select f.request_id from public.request_refusals f
--   join public.requests q on q.id = f.request_id
--   where q.origin <> 'cliente';
-- V4 Testes: supabase/tests/006b3_request_refused_check.sql (10 PASS, 0 FAIL)
--    e supabase/tests/006b_isolation_matrix.sql (43 PASS, 0 FAIL).
-- =============================================================================

begin;

-- Colunas novas no fim => o tipo de retorno muda: apagar e criar de novo na
-- mesma transação (CREATE OR REPLACE não muda o tipo de retorno).
drop function if exists public.get_request(uuid);

-- 8.7 Detalhe de um pedido (mediador com concessão ativa, ou cliente titular)
--     006b3: + status e refused_at no fim
create or replace function public.get_request(p_request_id uuid)
returns table (request_id uuid, client_id uuid, client_name text, office_id uuid, office_name text,
               type_code text, type_name text, type_note text, origin text, stage smallint,
               allow_policy_conditions boolean, message text, author_name text, created_at timestamptz,
               documents_sent_at timestamptz, review_started_at timestamptz, sent_to_insurers_at timestamptz,
               access_withdrawn boolean, access_withdrawn_at timestamptz, items jsonb,
               status text, refused_at timestamptz)
language sql stable security definer set search_path = ''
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
         x.refused_at
  from (
    select q.id, q.client_id, c.full_name as client_name, r.office_id, o.name as office_name,
           q.insurance_type_code, q.type_name, q.type_note, q.origin, q.stage,
           q.allow_policy_conditions, q.message, a.full_name as author_name, q.created_at,
           q.documents_sent_at, q.review_started_at, q.sent_to_insurers_at,
           not private.has_active_grant(q.client_id, r.office_id) as withdrawn,
           f.refused_at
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
  'Detalhe de um pedido (cliente titular ou mediador com concessão ativa). 006b3: status (recusado | sem_acesso | por_responder | documentos_enviados | em_analise | enviado_seguradoras) e refused_at no fim.';

revoke execute on function public.get_request(uuid) from public, anon;
grant execute on function public.get_request(uuid) to authenticated;

commit;

notify pgrst, 'reload schema';
