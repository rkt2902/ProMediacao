-- =============================================================================
-- Migração 20261209120000_007a3_withdrawal_notice
-- Objetivo : correção do BUG-3 do QA da 007a Apagar a conta
--            (docs/features/007-apagar-conta/05-qa.md), opção A decidida pelo
--            Henrique a 09/12 (docs/decisions.md): a retirada normal do acesso
--            (001, concessão 'ativa' -> 'retirada') passa a gerar ao escritório
--            o MESMO aviso neutro que o apagamento da conta já gera ("Um
--            cliente retirou o acesso", sem nome), para que o escritório não
--            distinga um apagamento de uma retirada.
-- Data     : 2026-12-09
-- Estado   : APLICADA a 2026-12-09 pelo lead (API de gestão) e verificada ao vivo.
--            o resumo ao Henrique; atualizar esta linha depois).
--            Aplicar DEPOIS da 20261207120000_007a_account_deletion e da
--            20261207160000_007a2_deleted_account_guard (ambas aplicadas).
-- Testes   : supabase/tests/007a_qa_extra.sql (esperado "QA 007a extra:
--            11 PASS, 0 FAIL, 0 RISCO (de 11 linhas)"; X02 passa de RISCO a
--            PASS) e supabase/tests/007a_isolation_matrix.sql (35 PASS, sem
--            mudança). supabase/tests/002_isolation_matrix.sql: o M06 passa a
--            contar à parte o aviso neutro que MA recebe na retirada de C4
--            (aviso=1); total igual, 35 PASS. Regressão 001 (66/0/1 RISCO),
--            001de 15, 002b 13, 003 44, 003b 11, 003c 15, 004a 61, 004a2 17,
--            005a 38, 005a extra 12, 006a 42, 006a extra 29/0/1, 006b 43,
--            006b extra 20/0/2, 006b3 10: os mesmos totais de antes. Todos
--            terminam em erro propositado = ROLLBACK. Provados a 09/12 ao
--            vivo, cada um com o corpo desta migração dentro da mesma
--            transação desfeita (nada ficou aplicado).
--
-- =============================================================================
-- RESUMO PARA O HENRIQUE
-- =============================================================================
--  * Quando um cliente retira o acesso a um escritório (no ecrã de acessos da
--    001, ou ao escolher outra oferta de um pedido público e pedir para
--    retirar o acesso ao escritório anterior), cada pessoa desse escritório
--    recebe no sino o aviso "Um cliente retirou o acesso". É o mesmo aviso,
--    com o mesmo texto e sem nome, que o escritório já recebe quando um
--    cliente apaga a conta. Assim o escritório deixa de conseguir saber se o
--    cliente apagou a conta ou só retirou o acesso.
--  * O aviso não diz quem foi: sem nome, sem email, sem ligação a nenhum
--    cliente ou pedido. O escritório só vê o que já via (o cliente deixa de
--    aparecer na lista).
--  * No apagamento da conta nada muda: continua a sair um aviso por
--    escritório, como hoje (sem repetição).
--  * A app do mediador já mostra este aviso no sino (é o mesmo que o
--    apagamento já gera); não precisa de mudança.
--  * NADA DESTRUTIVO: 0 tabelas, 0 colunas e 0 linhas apagadas ou alteradas.
--    1 função interna nova (sem acesso para ninguém de fora, nem anónimos) e
--    1 regra automática nova na tabela das concessões. Nenhuma função
--    existente muda.
--
-- =============================================================================
-- NOTAS DE DESENHO
-- =============================================================================
--  * Estado lido ao vivo a 09/12 (API de gestão, só leitura): o aviso
--    'acesso_retirado' só é criado em public.request_account_deletion (um por
--    membro de cada escritório com concessão 'ativa'; os escritórios com
--    concessão 'pendente' não são avisados). Nenhum trigger em
--    public.consent_grants cria notificações. As transições de estado são
--    validadas por public.trg_consent_grants_before_update: fora do
--    apagamento só existem 'pendente' -> 'ativa'/'recusada' e
--    'ativa' -> 'retirada'; 'pendente' -> 'retirada' só no início do
--    apagamento (contexto private.account_erasure_client('start')).
--    'ativa' -> 'retirada' acontece no UPDATE direto do cliente (001, RLS
--    grants_update_client), em choose_public_request_offer com
--    previous_access = 'retirar' (006b) e em request_account_deletion (007a).
--  * Trigger novo AFTER UPDATE OF status, por linha, só quando
--    old.status = 'ativa' e new.status = 'retirada'. Só 'ativa': uma
--    concessão pendente nunca deu acesso, e o apagamento também não avisa os
--    escritórios com concessão pendente (mesmo conjunto nos dois casos).
--  * Sem duplicar no apagamento: dentro de request_account_deletion o
--    contexto de apagamento ('start') do cliente está aberto quando as
--    concessões passam a 'retirada'; o trigger vê-o e não faz nada, e o aviso
--    continua a sair do ciclo da 007a (um por escritório, como hoje). Como só
--    pode haver uma concessão aberta por cliente e escritório
--    (consent_grants_one_open_uidx), o resultado é igual nos dois caminhos:
--    1 aviso por membro do escritório.
--  * Forma igual à da 007a: private.notify(membro, 'acesso_retirado',
--    'Um cliente retirou o acesso', null, null, null): sem corpo, sem
--    object_type, sem object_id. Destinatários: public.office_members do
--    escritório da concessão (os mesmos que a 007a usa).
--  * Função SECURITY DEFINER (os mediadores e clientes não escrevem em
--    public.notifications), search_path vazio, nomes qualificados, EXECUTE
--    revogado a todos (um trigger dispara sem EXECUTE).
--  * App: a notificação sem objeto já é tratada pelo sino do mediador (lista
--    genérica; abrir só a marca como lida). Sem mudanças em lib/.
-- =============================================================================

begin;

-- -----------------------------------------------------------------------------
-- 1. Aviso neutro ao escritório quando uma concessão ativa é retirada
-- -----------------------------------------------------------------------------
create or replace function private.trg_consent_grants_withdrawn_notice()
returns trigger
language plpgsql security definer set search_path = ''
as $$
declare
  v_m uuid;
begin
  -- Início do apagamento da conta (007a): o aviso sai de
  -- request_account_deletion, um por escritório. Aqui não se repete.
  if coalesce(new.client_id = private.account_erasure_client('start'), false) then
    return null;
  end if;
  -- Mesmo aviso, texto e forma que a 007a (D6 A): sem nome, sem objeto
  for v_m in select m.user_id from public.office_members m where m.office_id = new.office_id loop
    perform private.notify(v_m, 'acesso_retirado', 'Um cliente retirou o acesso', null, null, null);
  end loop;
  return null;
end;
$$;

revoke all on function private.trg_consent_grants_withdrawn_notice() from public, anon, authenticated, service_role;

drop trigger if exists consent_grants_withdrawn_notice on public.consent_grants;
create trigger consent_grants_withdrawn_notice
  after update of status on public.consent_grants
  for each row
  when (old.status = 'ativa' and new.status = 'retirada')
  execute function private.trg_consent_grants_withdrawn_notice();

commit;

-- =============================================================================
-- VERIFICAÇÃO AO VIVO (lead, depois de aplicar; só leitura)
-- =============================================================================
-- 1. Função nova: 1 overload, SECURITY DEFINER, search_path vazio, sem EXECUTE
--   select n.nspname, p.proname, pg_get_function_identity_arguments(p.oid) args, p.prosecdef, p.proconfig,
--          has_function_privilege('anon', p.oid, 'execute') anon,
--          has_function_privilege('authenticated', p.oid, 'execute') auth,
--          has_function_privilege('service_role', p.oid, 'execute') srv
--   from pg_proc p join pg_namespace n on n.oid = p.pronamespace
--   where n.nspname = 'private' and p.proname = 'trg_consent_grants_withdrawn_notice';
--     -- 1 linha: args vazio, prosecdef true, proconfig {search_path=""},
--     -- anon false, auth false, srv false
-- 2. Trigger ligado, só na transição 'ativa' -> 'retirada'
--   select tgname, tgenabled, pg_get_triggerdef(oid) from pg_trigger
--   where tgrelid = 'public.consent_grants'::regclass and tgname = 'consent_grants_withdrawn_notice';
--     -- 1 linha, tgenabled 'O', "AFTER UPDATE OF status ... WHEN ((old.status = 'ativa'::grant_status)
--     -- AND (new.status = 'retirada'::grant_status)) EXECUTE FUNCTION private.trg_consent_grants_withdrawn_notice()"
-- 3. Corpo em vigor (salta o contexto do apagamento; mesmo texto da 007a)
--   select pg_get_functiondef('private.trg_consent_grants_withdrawn_notice'::regproc)
--          ~ 'account_erasure_client\(''start''\)' and
--          pg_get_functiondef('private.trg_consent_grants_withdrawn_notice'::regproc)
--          ~ '''acesso_retirado'', ''Um cliente retirou o acesso'', null, null, null';      -- true
-- 4. Nada mais mudou: request_account_deletion continua a avisar (o ciclo da 007a)
--   select pg_get_functiondef('public.request_account_deletion(uuid,text,text)'::regprocedure)
--          ~ 'Um cliente retirou o acesso';                                              -- true
-- 5. Testes (terminam em erro propositado = ROLLBACK):
--   supabase/tests/007a_qa_extra.sql          -> "QA 007a extra: 11 PASS, 0 FAIL, 0 RISCO (de 11 linhas)"
--   supabase/tests/007a_isolation_matrix.sql  -> "QA 007a: 35 PASS, 0 FAIL (de 35 linhas)"
--   supabase/tests/002_isolation_matrix.sql  -> "QA 002: 35 PASS, 0 FAIL (de 35 linhas)" (M06 com aviso=1)
--   001, 001de, 002b, 003, 003b, 003c, 004a, 004a2, 005a, 005a extra, 006a, 006a extra,
--   006b, 006b extra, 006b3: os mesmos totais de antes (ver "Testes" no cabeçalho)
-- =============================================================================
