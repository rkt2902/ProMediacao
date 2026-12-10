-- =============================================================================
-- Migração 20261207140000_006b4_contact_filter
-- Objetivo : filtro de contactos da nota da oferta e da "Outra" seguradora
--            (private.offer_text_has_contact), riscos R4 (em parte) e R5 do
--            QA da 006b (docs/features/006-pedido-publico/05-qa-006b.md),
--            decisões do lead a 07/12 (fim de docs/decisions.md).
-- Data     : 2026-12-07
-- Estado   : APLICADA a 2026-12-09 pelo lead (API de gestão) e verificada ao vivo.
--            o resumo ao Henrique; atualizar esta linha depois).
--            Aplicar DEPOIS da 20261206140000_006b2_qa_fixes (recria a mesma
--            função). Não depende da 006b3 nem da 007a, nem elas desta.
-- Testes   : supabase/tests/006b_qa_extra.sql (esperado "QA 006b extra:
--            20 PASS, 0 FAIL, 2 RISCO (de 22 linhas)") e
--            supabase/tests/006b_isolation_matrix.sql (43 PASS, 0 FAIL,
--            sem mudança). Os dois terminam em erro propositado = ROLLBACK.
--
-- =============================================================================
-- RESUMO PARA O HENRIQUE
-- =============================================================================
--  * Só muda a regra que recusa contactos na nota da oferta (e no nome de
--    "Outra" seguradora). Nenhuma tabela, nenhum dado, nenhuma RPC da app.
--  * Passa a recusar também:
--      - telefones escritos com pontos: "912.345.678", "22.345.67.89";
--      - telefones com o indicativo sem "+": "351 912 345 678",
--        "351912345678", "+351.912.345.678", "00351.912.345.678";
--      - telefones com carateres invisíveis no meio (espaço de largura zero,
--        hífen invisível), que antes enganavam o filtro.
--  * Passa a aceitar valores redondos que pareciam telefones: "Capital de
--    250 000 000" ou "250.000.000" sem "€" (9 algarismos que acabam em seis
--    zeros não são lidos como telefone).
--  * Continua tudo o que já apanhava: emails, "arroba", links, domínios,
--    redes sociais, "ligue", "procure-nos", "siga-nos", algarismos de largura
--    total, +351/00351 com espaços, fixos com hífen, números 800/808.
--  * Continua a aceitar: "150 / 300 / 500 €", "100.000.000 €", "15%", anos,
--    códigos postais, números de apólice de 10 algarismos.
--  * Fica de fora (risco aceite, moderação por denúncia): número por
--    extenso, "gmail" sem "@", e o caso raro de um telefone acabado em
--    "000 000" (ex.: "213 000 000").
--  * NADA DESTRUTIVO: 0 linhas apagadas ou alteradas. 1 função existente
--    recriada com o mesmo nome, o mesmo parâmetro e as mesmas permissões.
--    Ofertas já gravadas não são revistas (a regra só vale para gravações
--    novas e edições).
--
-- =============================================================================
-- CONTRATO (o que muda para a app)
-- =============================================================================
--  * Sem RPCs novas, sem colunas, sem códigos de erro novos, nenhuma
--    assinatura muda. O erro continua note_has_contact (22023), com
--    detail 'note' | 'insurer_other'.
--  * Regra do telefone nacional (substitui a da 006b2):
--      - 9 algarismos a começar por 2, 3, 8 ou 9; entre cada dois
--        algarismos pode haver espaços e no máximo um "." ou "-";
--      - com ou sem indicativo antes: "351", "+351" ou "00351", com ou sem
--        ")" e separador;
--      - não colado a outros algarismos (nem por espaço, ponto ou vírgula),
--        não seguido de "€"/"eur" e sem os últimos seis algarismos a zero.
--  * Texto normalizado com NFKC (como na 006b2), traços tipográficos lidos
--    como "-", e agora sem os carateres invisíveis U+00AD, U+200B, U+200C,
--    U+200D, U+2060 e U+FEFF.
--  * Tudo o resto igual à 006b2 (email, arroba, URL, domínios, telefone
--    internacional "+"/"00" com 8+ algarismos, verbos e redes,
--    "-me"/"-nos" depois de procurar, pesquisar, seguir, contactar, ...).
--
-- =============================================================================
-- VERIFICAÇÃO AO VIVO (QA, depois de o lead aplicar; só leitura, como postgres)
-- =============================================================================
-- V1 Função: 1 overload, sql imutável, invoker, search_path fixo, corpo novo
--   (esperado: 1 linha: private.offer_text_has_contact(text), 1, i, f, t, t):
--   select p.oid::regprocedure, count(*) over () as overloads, p.provolatile,
--          p.prosecdef as definer,
--          coalesce('search_path=""' = any (p.proconfig), false) as path_fixed,
--          (p.prosrc like '%chr(65279)%' and p.prosrc like '%351%') as body_new
--   from pg_proc p join pg_namespace n on n.oid = p.pronamespace
--   where n.nspname = 'private' and p.proname = 'offer_text_has_contact';
-- V2 Fechada à app (esperado: f f):
--   select has_function_privilege('authenticated', 'private.offer_text_has_contact(text)', 'execute'),
--          has_function_privilege('anon', 'private.offer_text_has_contact(text)', 'execute');
-- V3 Filtro, casos novos (esperado: true,true,true,true,true,true,false,false,false):
--   select string_agg(private.offer_text_has_contact(s)::text, ',' order by n)
--   from unnest(array['912.345.678', '22.345.67.89', '351 912 345 678', '+351.912.345.678',
--                     '9' || chr(8203) || '12345678', '９１２.３４５.６７８',
--                     'Capital de 250 000 000', 'Capital de RC de 250.000.000',
--                     'Capital de RC 100.000.000 €']) with ordinality as t(s, n);
-- V4 Filtro, casos da 006b2 que se mantêm (esperado:
--   true,true,true,true,true,false,false,false,false):
--   select string_agg(private.offer_text_has_contact(s)::text, ',' order by n)
--   from unnest(array['９１２３４５６７８', 'procure-nos no Google', 'Ligue 22 345 67 89',
--                     '+351 912 345 678', 'ana@exemplo.pt', 'Franquia de 150 / 300 / 500 €',
--                     'Capital de RC 100.000.000 €', 'Capital de 250 000 000 €',
--                     'Falta-me confirmar o capital']) with ordinality as t(s, n);
-- V5 Nada foi escrito (esperado: os mesmos números de antes de aplicar):
--   select (select count(*) from public.public_request_offers),
--          (select count(*) from public.public_request_offer_audit);
-- V6 supabase/tests/006b_qa_extra.sql: "QA 006b extra: 20 PASS, 0 FAIL,
--    2 RISCO (de 22 linhas)" (Q11 = R1 aceite; Q08d contornos aceites);
--    supabase/tests/006b_isolation_matrix.sql: "QA 006b: 43 PASS, 0 FAIL".
--
-- =============================================================================
-- Notas de desenho
-- =============================================================================
--  * Estado lido ao vivo a 07/12 (só leitura): a função ao vivo é a da 006b2
--    (sql, imutável, invoker, search_path = '', ACL só postgres; md5 do
--    corpo 0b3b03ebc50e5f38c8f858327922eff2). NFKC e "procure-nos" já
--    estavam na 006b2; esta migração acrescenta o que faltava da decisão de
--    07/12 (pontos como separador e indicativo sem "+") e fecha o contorno
--    dos carateres invisíveis.
--  * Começo por 8 mantido (800/808, linhas de empresa): a decisão de 07/12
--    diz "2, 3 ou 9", mas também "manter tudo o que o filtro já apanha" e a
--    006b2 já recusava "800 200 300" (Q08b). Tirar o 8 é trocar [2389] por
--    [239] na linha do telefone nacional (e no lookahead dos zeros).
--  * O "não seguido de €/eur" da 006b2 fica: sem ele, "250 500 000 €"
--    voltaria a ser recusado. O contorno "912 345 678 €" já existia.
--  * Os seis zeros finais: "Capital de 250 000 000" (sem €) era o falso
--    positivo que sobrava na 006b2 (Q08d) e com os pontos aceites
--    "250.000.000" também o seria. Um telefone real acabado em "000 000" é
--    raro; fica como contorno aceite.
--  * Prova antes de escrever (07/12, ao vivo, só leitura, SELECT sem criar
--    nada): o corpo desta função, aplicado inline a 59 casos (os 31 da
--    Q08a a Q08c da 006b2 e 28 novos, positivos e negativos), deu 59 certos
--    e 0 errados; os casos novos positivos davam false com a regra da 006b2.
--  * Idempotente (CREATE OR REPLACE com a mesma assinatura) e numa só
--    transação.
-- =============================================================================

begin;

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
  from t;
$$;

-- CREATE OR REPLACE mantém os privilégios; repetido por segurança.
revoke execute on function private.offer_text_has_contact(text) from public, anon, authenticated;

commit;
