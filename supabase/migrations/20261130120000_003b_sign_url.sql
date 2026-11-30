-- =============================================================================
-- Migração 20261130120000_003b_sign_url
-- Objetivo : feature 003, tarefa 1b (decisão D1 = B, aprovada a 29/11). O
--            servidor fixa os 60 s da URL assinada: o mediador deixa de ler
--            objetos do bucket `request-files` diretamente (sai a política de
--            SELECT do mediador em storage.objects) e passa a obter a URL só
--            pela função de servidor `sign-file-url`, que valida o acesso com
--            a sessão (RPC file_for_signed_url, abaixo) e assina com service
--            role sempre por 60 s.
-- Data     : 2026-11-30
-- Estado   : NÃO APLICADA (o lead aplica pela API de gestão depois de mostrar o
--            resumo ao Henrique; atualizar esta linha depois de aplicar).
--            Aplicar DEPOIS da 003 (20261129120000_003_responses), já aplicada.
-- Spec     : docs/features/003-responde-pedido/02-spec.md (6.3, 6.4, decisão 5)
-- Testes   : supabase/tests/003b_sign_url_matrix.sql (DO único, termina em erro
--            propositado = ROLLBACK)
--
-- O que muda
--  1. DROP da política storage.objects `request_files_obj_select_mediator`.
--     Não apaga dados: retira uma permissão. Depois disto, a Storage API recusa
--     ao mediador createSignedUrl/download (não há SELECT que passe a RLS), por
--     isso nenhum mediador consegue pedir uma URL de dias.
--     Ficam as do cliente titular (SELECT dos seus objetos, INSERT, DELETE): o
--     cliente lê só os seus ficheiros e a spec (tabela de permissões) não o
--     limita; a decisão 5 (60 s) protege o caso da retirada, que só afeta o
--     mediador.
--  2. public.file_for_signed_url(p_file_id uuid): diz à função de servidor se
--     QUEM CHAMA (auth.uid(), nunca um id vindo do cliente) pode abrir o
--     ficheiro, e devolve o caminho e o nome só nesse caso. SECURITY INVOKER:
--     corre com a sessão e a RLS de client_files aplica-se por cima.
--       Cliente : ficheiro do seu arquivo, não apagado.
--       Mediador: private.mediator_sees_file (003): ligado e enviado a um
--                 pedido do seu escritório, etapa >= 2, concessão ATIVA, não
--                 removido nem apagado. Avaliado em cada chamada: depois da
--                 retirada devolve 0 linhas de imediato.
--       Admin, anónimo, outros: 0 linhas (anon sem EXECUTE).
--     -> setof (storage_path text, original_name text, mime_type text)
--     0 linhas = sem acesso ou não existe (não distingue).
--     A app NÃO chama esta RPC: usa a função `sign-file-url`. O caminho só sai
--     do servidor dentro da URL assinada do próprio ficheiro.
--  3. private.mediator_sees_object fica (deixa de ser usada por políticas;
--     inofensiva, devolve só boolean). Não se apaga para não mexer na 003.
--
-- Idempotente e numa só transação.
-- =============================================================================

begin;

-- 1. O mediador deixa de ler objetos diretamente
drop policy if exists request_files_obj_select_mediator on storage.objects;

-- 2. Autorização para a URL assinada (usada pela função sign-file-url)
create or replace function public.file_for_signed_url(p_file_id uuid)
returns table (storage_path text, original_name text, mime_type text)
language sql
stable
security invoker
set search_path = ''
as $$
  select f.storage_path, f.original_name, f.mime_type
  from public.client_files f
  where f.id = p_file_id
    and f.deleted_at is null
    and auth.uid() is not null
    and (
      (f.client_id = auth.uid() and private.my_role() = 'cliente')
      or private.mediator_sees_file(f.id)
    );
$$;

comment on function public.file_for_signed_url(uuid) is
  '003b: autorização da função sign-file-url (cliente titular ou mediador com concessão ativa e pedido enviado). 0 linhas = sem acesso.';

revoke execute on function public.file_for_signed_url(uuid) from public, anon;
grant execute on function public.file_for_signed_url(uuid) to authenticated;

commit;
