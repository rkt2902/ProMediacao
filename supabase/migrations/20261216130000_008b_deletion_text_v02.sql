-- =============================================================================
-- Migração 20261216130000_008b_deletion_text_v02
-- Objetivo : feature 008 (decisão do lead, 16/12, B). O texto da página
--            "Apagar a conta" (007a) muda com a 008: a linha "Seguros
--            registados" em "O que é apagado" e a frase "Os avisos de
--            renovação dos seus seguros param." em "Quando > Ao pedir"
--            (03-design.md da 008). A versão do texto das consequências passa
--            de 'v0.1' para 'v0.2'.
-- Data     : 2026-12-16
-- Estado   : NÃO APLICADA (o lead aplica pela API de gestão; atualizar esta
--            linha depois). Aplicar DEPOIS da 20261216120000_008.
-- Testes   : 007a_isolation_matrix.sql (P01 espera 'v0.2'), 007a_qa_extra.sql,
--            006b5_client_email.sql e 008_isolation_matrix.sql (leem a versão
--            do servidor; sem literal).
--
-- =============================================================================
-- RESUMO PARA O HENRIQUE
-- =============================================================================
--  A página "Apagar a conta" passa a dizer que os seguros registados também
--  são apagados, e o servidor passa a exigir que a pessoa confirme este texto
--  novo. Nada é apagado nem alterado nos dados; quem já pediu o apagamento
--  continua igual.
--
-- =============================================================================
-- NOTAS DE DESENHO
-- =============================================================================
--  * Só muda o valor devolvido por private.account_deletion_text_version()
--    (mesma assinatura, IMMUTABLE, search_path vazio). Os privilégios de uma
--    função substituída com create or replace mantêm-se; o revoke da 007a é
--    repetido por segurança.
--  * Pedidos já em carência (gravados com 'v0.1') não partem: a versão só é
--    comparada em request_account_deletion, no momento do pedido
--    (p_consequences_version = versão atual). account_deletions guarda o
--    valor mandado e nenhuma outra função o volta a comparar
--    (get_my_account_deletion, cancel_account_deletion,
--    cancel_account_deletion_by_token, erase_account e a tarefa não o leem;
--    o CHECK da coluna só exige o formato v<n>.<n>; o trigger de guarda só
--    impede mudá-lo).
--  * A app não tem a versão escrita no código: lê consequences_version de
--    get_account_deletion_preview() e manda-a igual. Uma página aberta antes
--    da aplicação e confirmada depois recebe consequences_outdated
--    ("recarregar a página"), o comportamento previsto na 007a.
--  * Validada a 16/12 no Postgres 16 local (stubs), aplicada duas vezes.
-- =============================================================================

begin;

create or replace function private.account_deletion_text_version()
returns text language sql immutable set search_path = ''
as $$ select 'v0.2'::text $$;

revoke all on function private.account_deletion_text_version() from public, anon;

commit;

-- =============================================================================
-- VERIFICAÇÃO AO VIVO (lead, depois de aplicar; só leitura, como postgres)
-- =============================================================================
-- V1 (esperado: v0.2 | 1 | t | f | f):
--   select private.account_deletion_text_version(),
--          (select count(*) from pg_proc where proname = 'account_deletion_text_version'),
--          coalesce('search_path=""' = any (p.proconfig), false),
--          has_function_privilege('anon', p.oid, 'execute'),
--          p.provolatile <> 'i'
--   from pg_proc p where p.oid = 'private.account_deletion_text_version()'::regprocedure;
-- V2 Pedidos em carência continuam com a versão com que foram feitos:
--   select consequences_version, status, count(*) from public.account_deletions group by 1, 2;
-- V3 Matrizes 007a (35/0, P01 com v0.2), 007a extra, 006b5 e 008 (28/0).
-- =============================================================================
