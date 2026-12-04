-- =============================================================================
-- Migração 20261204120000_006a_public_requests
-- Objetivo : feature 006a Pedido público (esquema). Catálogo do pedido público
--            (tipo público sim/não, campos A1-A11 e M1-M11, listas fechadas,
--            modelos comuns, distritos de baixa densidade, regras de
--            generalização), textos versionados (consentimento da publicação
--            e termos dos escritórios), pedido público com as respostas (só o
--            titular) e o RESUMO GERADO E GENERALIZADO NO SERVIDOR (imutável),
--            pré-visualização sem gravar, publicar e cancelar idempotentes,
--            estados e prazos contados no servidor, adesão do escritório,
--            leitura do resumo pelos mediadores elegíveis só por função (sem
--            client_id, sem datas exatas, referência aleatória, limite por
--            hora), exclusão de escritórios com concessão ativa (P3), limites
--            de publicação, notificação sem dados pessoais, auditoria.
-- Data     : 2026-12-04
-- Estado   : NÃO APLICADA (o lead aplica pela API de gestão depois de mostrar
--            o resumo ao Henrique no gate 3; atualizar esta linha depois).
--            Aplicar DEPOIS da 001 a 001e, 002, 003, 003b, 003c, 004a, 004a2
--            e 005a.
-- Spec     : docs/features/006-pedido-publico/02-spec.md (stories 1 a 5 e 7.1
--            da linha 006a; "Resumo por tipo"; matriz da story 9 aplicável)
-- Design   : docs/features/006-pedido-publico/03-design.md (ecrãs 3, 4, 5, 6,
--            7 e 8)
-- Testes   : supabase/tests/006a_isolation_matrix.sql (DO único, termina em
--            erro propositado = ROLLBACK)
--
-- =============================================================================
-- CONTRATO (para o flutter-dev)
-- =============================================================================
-- Regras gerais (iguais à 002/005a)
--  * Sessão obrigatória (authenticated); anon sem EXECUTE e sem tabelas.
--  * Identidade SEMPRE de auth.uid(). Nenhuma RPC recebe o id do cliente nem o
--    escritório do mediador.
--  * Erros: a app decide pelo `message` do PostgrestException (código estável
--    em inglês, abaixo); `code` = SQLSTATE; `details` = contexto quando
--    indicado. Nunca mostrar `message` ao utilizador.
--  * Leituras sem acesso = 0 linhas (não revela existência). O admin recebe
--    0 linhas em todas as RPCs desta migração.
--  * As tabelas do pedido público, da adesão, das leituras, dos limites e da
--    auditoria NÃO têm privilégios para a app: tudo passa pelas RPCs. Só o
--    catálogo (public_request_fields, public_request_options) e os textos
--    (public_request_texts) são legíveis por SELECT direto (sem dados
--    pessoais).
--  * Chamar as RPCs que escrevem (publicar, cancelar, adesão) E AS DO
--    MEDIADOR QUE LEEM RESUMOS (registam a leitura para o limite por hora)
--    pelo `rpc()` normal do supabase_flutter (POST). Nunca com `get: true`.
--
-- ---- Estados do pedido público (calculados no servidor a cada leitura) ----
--   'a_espera'     publicado, antes de open_until ("À espera de ofertas,
--                  até {open_until}")
--   'sem_ofertas'  open_until passou sem ofertas ("Terminou sem ofertas a
--                  {closed_at}")
--   'cancelado'    o cliente cancelou ("Cancelado por si a {cancelled_at}")
--   (reservados 006b: 'com_ofertas', 'para_escolher', 'escolhido',
--    'confirmado', 'expirado'; a app deve tratar um estado desconhecido como
--    fechado, sem ações)
--   Um prazo vencido nunca aceita uma ação, mesmo sem tarefa agendada.
--   "Em curso" (conta para o limite por tipo) = a_espera (+ com_ofertas,
--   para_escolher, escolhido na 006b).
--
-- ---- Limites (uma só configuração: private.public_request_limits) --------
--   2 pedidos públicos em curso por tipo; 5 publicações por 30 dias (janela
--   móvel, os cancelados contam); pedido aberto 5 dias (120 h); 300 resumos
--   DIFERENTES por escritório por hora (janela móvel; reler um resumo já lido
--   na última hora não conta); máx. 3 ofertas (006b); lista até 50 por página.
--
-- ---- Catálogo ---------------------------------------------------------------
-- get_public_request_catalog()
--   -> setof (type_code text, type_name text, sort_order int, fields jsonb)
--   Só tipos com insurance_types.public_request = true (v1: automovel,
--   multirriscos_habitacao). fields = [{key, ref ('A1'..), position, label,
--     required boolean, default_value text|null,
--     only_if: {field, value} | null,   -- o campo só existe quando outro campo
--                                       -- tem este valor (M7 só "proprietario")
--     options: [{value, label, group|null}]}]  -- só as escolhíveis, por ordem;
--                                              -- group = marca (lista de
--                                              -- veículos) para procurar
--   Ordem de fields = ordem do resumo (A1..A11, M1..M11). A ordem do
--   formulário é da app (design ecrã 3). Qualquer autenticado.
--
-- public_request_districts()
--   -> setof (code text, name text, sort_order int)   -- 18 distritos + 2 R.A.
--   Para a adesão (distrito do escritório e distritos escolhidos).
--
-- get_public_request_texts()
--   -> setof (kind text, version text, content text, is_draft boolean,
--             needs_legal_review boolean)
--   A versão em vigor de cada texto: 'publicacao' (consentimento da
--   publicação) e 'termos_escritorio' (termos dos escritórios). Mostrar
--   "Versão do texto: {version}" (+ " · rascunho" se is_draft).
--
-- ---- Cliente ----------------------------------------------------------------
-- answers (jsonb) = objeto {field_key: value}, value = string, um código de
--   options do campo. Campos opcionais podem faltar (A11 entra como
--   "Não indicado"). Um campo com only_if cuja condição é falsa NÃO pode vir.
--   Nunca há texto livre: qualquer outro valor é recusado.
--
-- preview_public_request(p_type_code text, p_answers jsonb)
--   "Ver como os escritórios o veem". Gera o resumo no servidor SEM GRAVAR.
--   -> setof (field_position int, field_key text, ref text, label text,
--             value text, value_label text,       -- o que é publicado
--             simplified boolean,                 -- true = generalizado
--             original_value text|null, original_label text|null)
--             -- "Simplificámos isto para não ser reconhecido. Escolheu
--             --  {original_label}." quando simplified
--   Ordem = ordem do resumo. A publicação gera exatamente o mesmo resumo a
--   partir das mesmas respostas (mesma função).
--   Erros:
--     not_authorized   42501  quem chama não é cliente
--     invalid_type     22023  tipo inexistente, inativo ou não público
--                             (details = type_code)
--     missing_answers  22023  details = field_keys em falta, por ordem,
--                             separados por vírgula ("plate_year,fuel")
--     invalid_answer   22023  details = field_key (valor que não é da lista,
--                             não é string, campo desconhecido, campo com
--                             only_if falso) ou 'answers' (não é objeto ou
--                             grande demais)
--
-- publish_public_request(p_idempotency_key uuid, p_type_code text,
--                        p_answers jsonb, p_consent_version text)
--   p_idempotency_key: gerada UMA vez ao abrir a pré-visualização e reenviada
--     igual em "Tentar de novo" e no duplo toque. Mesma chave + mesmo conteúdo
--     (tipo e respostas) = as MESMAS linhas com replayed = true, sem criar nem
--     notificar de novo. Respostas alteradas = chave nova.
--   p_consent_version: a versão de 'publicacao' em vigor que o cliente viu.
--   Revalida no servidor: papel, email confirmado, respostas (as mesmas
--   regras da pré-visualização), versão do texto e limites.
--   Cria o pedido (estado a_espera, open_until = agora + 5 dias), regista o
--   consentimento (versão + published_at), auditoria 'published' e 1
--   notificação por mediador de cada escritório elegível.
--   -> setof (outcome text, public_request_id uuid, ref text, status text,
--             published_at timestamptz, open_until timestamptz,
--             replayed boolean, retry_at timestamptz)
--     outcome = 'created': 1 linha; retry_at null. "Pedido publicado" só aqui.
--     outcome = 'type_limit' (já tem 2 em curso deste tipo) |
--               'monthly_limit' (5 publicações em 30 dias): RECUSA POR LIMITE,
--       não é erro (fica registada): 1 linha com as outras colunas a null,
--       exceto retry_at = quando volta a poder publicar (type_limit: estimativa,
--       o fecho mais próximo dos pedidos em curso). Nada criado.
--       Copy: "Atingiu o limite de pedidos públicos. Pode voltar a publicar a
--       {retry_at}."
--     (reservado 006c: 'global_limit', "De momento não é possível publicar.")
--   Erros: os da pré-visualização e
--     email_not_confirmed     42501
--     invalid_input           22023  chave em falta (details 'idempotency_key')
--     consent_outdated        23514  versão diferente da em vigor (a app volta
--                                    a ler get_public_request_texts e mostra o
--                                    texto novo)
--     idempotency_key_reused  22023  mesma chave com conteúdo diferente
--
-- cancel_public_request(p_public_request_id uuid)
--   Idempotente: cancelar um pedido já cancelado devolve a mesma linha com
--   replayed = true.
--   -> setof (public_request_id uuid, status text, cancelled_at timestamptz,
--             replayed boolean)   (1 linha)
--   Erros: not_authorized 42501; not_found P0002 (não existe ou não é seu, sem
--   distinguir); request_closed 55000 (já não está à espera: p.ex. sem_ofertas
--   porque o prazo passou).
--
-- list_my_public_requests(p_limit int default 25, p_offset int default 0)
--   Secção "Pedidos públicos" de "Os meus pedidos", mais recentes primeiro.
--   -> setof (public_request_id uuid, ref text, type_code text, type_name text,
--             district text, district_label text, status text,
--             published_at timestamptz, open_until timestamptz,
--             cancelled_at timestamptz|null,
--             closed_at timestamptz|null,  -- sem_ofertas: open_until;
--                                          -- cancelado: cancelled_at
--             offers_count int, offers_max int,
--             total_count bigint, ongoing_count bigint)
--
-- get_my_public_request(p_public_request_id uuid)
--   Ecrã "Pedido público" do cliente. 0 linhas = "Pedido não encontrado".
--   -> setof (public_request_id, ref, type_code, type_name, district,
--             district_label, status, published_at, open_until, cancelled_at,
--             closed_at, offers_count, offers_max (como na lista),
--             consent_version text,
--             summary jsonb)  -- [{key, ref, label, value, value_label,
--                             --   simplified boolean, original_label|null}]
--                             -- a folha publicada + as marcas só do cliente
--
-- public_request_quota()   (limites "antes" na app; o servidor revalida)
--   -> setof (type_code text, type_name text, max_open_per_type int,
--             open_count int, max_per_30d int, count_30d int,
--             retry_at timestamptz|null, can_publish boolean,
--             email_confirmed boolean)   -- 1 linha por tipo público
--
-- ---- Mediador: adesão do escritório (vale para todo o escritório) ----------
-- get_office_public_settings()
--   -> setof (office_id uuid, enabled boolean, suspended boolean,
--             office_district text|null, office_district_label text|null,
--             asf_number text|null,          -- 9 dígitos, sem espaços
--             type_codes text[], districts text[],
--             terms_version text|null,       -- a aceite
--             terms_current_version text,    -- a em vigor
--             terms_outdated boolean,        -- tem de aceitar de novo
--             enabled_at timestamptz|null, updated_at timestamptz|null)
--   1 linha para um mediador com escritório (sem adesão: enabled = false e o
--   resto vazio); 0 linhas para outros papéis.
--
-- save_office_public_settings(p_office_district text, p_asf_number text,
--                             p_type_codes text[], p_districts text[],
--                             p_terms_version text default null)
--   Liga ou altera (o mesmo botão "Ligar e aceitar os termos" / "Guardar
--   alterações"). Idempotente: os mesmos valores não mudam nada.
--   p_asf_number: 9 dígitos; espaços ignorados ("407 285 113").
--   p_terms_version: obrigatória (= em vigor) ao ligar e quando terms_outdated;
--   ao alterar com os termos em dia pode ir null.
--   -> a mesma linha de get_office_public_settings.
--   Erros: not_authorized 42501 (não é mediador com escritório);
--     office_suspended 42501 ("A receção de pedidos públicos está suspensa.
--     Fale com a ProMediacao.");
--     invalid_input 22023 details 'office_district' | 'types' | 'districts';
--     invalid_asf_number 22023; terms_outdated 23514.
--
-- disable_office_public_requests()
--   "Deixar de receber". Efeito imediato; idempotente; guarda tipos e
--   distritos para voltar a ligar. -> a mesma linha. Erros: not_authorized.
--
-- ---- Mediador: pedidos públicos -------------------------------------------
-- Elegível = mediador de um escritório com adesão ligada, não suspenso, com o
-- tipo e o distrito do pedido, SEM concessão ativa do cliente (P3), com o
-- pedido aberto (a_espera; 006b: com_ofertas e sem bloqueio). Tudo avaliado em
-- cada chamada. As funções NUNCA devolvem client_id, nome, email, datas exatas,
-- respostas originais nem as marcas de simplificação.
--
-- office_public_request_count() -> bigint
--   "Pedidos públicos · {n} abertos nos seus tipos e distritos". Não conta
--   para o limite de leitura. Outros papéis: 0.
--
-- list_public_requests(p_type_code text default null, p_district text default null,
--                      p_limit int default 25, p_offset int default 0)
--   Lista (filtros Tipo e Distrito; null = todos), do mais recente.
--   -> setof (outcome text,               -- 'ok' | 'read_limit'
--             public_request_id uuid,     -- abrir com get_public_request_summary
--             ref text,                   -- "Ref. 7KQ-4M2" (aleatória)
--             type_code text, type_name text, district text, district_label text,
--             summary jsonb,              -- [{key, ref, label, value, value_label}]
--             published_days_ago int,     -- dias de calendário (Lisboa): 0 = "Hoje"
--             offers_count int, offers_max int,   -- "Ofertas: n de 3"
--             offers_until date,          -- "Ofertas até {data}" (só a data)
--             total_count bigint,         -- "A mostrar 6 de 23"
--             retry_at timestamptz)       -- só em read_limit
--   Cada resumo devolvido conta para o limite por hora do escritório (é o
--   resumo inteiro). outcome = 'read_limit': 1 linha com tudo a null exceto
--   retry_at ("Atingiu o limite de consultas. Tente daqui a pouco."); fica
--   registado. Sem linhas = "Sem pedidos públicos nos seus tipos e distritos".
--
-- get_public_request_summary(p_public_request_id uuid)
--   Resumo do mediador: as mesmas colunas da lista exceto total_count.
--   0 linhas = "Este pedido já não está disponível" (fechado, cancelado, fora
--   da adesão, cliente com acesso dado entretanto: não distingue).
--   Só leitura na 006a (sem "Dar oferta").
--
-- Sino: kind 'pedido_publico', title "Novo pedido público: {tipo}, {distrito}",
--   body null, object_type 'public_request', object_id = public_request_id
--   (abrir com get_public_request_summary). Criada na publicação para cada
--   mediador dos escritórios elegíveis nesse momento.
--
-- ---- Admin ------------------------------------------------------------------
-- Sem RPC nesta fase; 0 linhas em todas. Agregados, suspensão e lista de
-- aderentes na 006c (public_request_limit_events, public_request_audit e
-- public_request_office_settings.suspended_at já existem para isso).
--
-- =============================================================================
-- Notas de desenho
-- =============================================================================
--  * Estado real lido ao vivo a 04/12 (só leitura): 005a aplicada; 0
--    escritórios, 0 pedidos, 1 perfil; proposals vazia (5 colunas, RLS sem
--    políticas); consent_texts só 'v0-rascunho'; sem pg_cron; offices com
--    UPDATE do admin em todas as colunas e SELECT para clientes com concessão.
--  * Validada a 04/12 num Postgres 16 local descartável (stub de auth, ACL por
--    defeito como o projeto): 001 a 005a + esta, esta duas vezes sem erro;
--    006a_isolation_matrix 42 PASS / 0 FAIL (7 FAIL com P3 desligado e a
--    tabela aberta de propósito; 7 FAIL com a generalização desligada e o
--    client_id no resumo do mediador: a matriz deteta as fugas); regressões
--    001 66/0/1 RISCO, 001de 15, 002 35, 002b 13, 003 44, 003b 11, 003c 15,
--    004a 61, 004a2 17, 005a 38, 005a extra 12 (0 FAIL, iguais a antes);
--    duplo toque real em 2 sessões simultâneas com a mesma chave: 1 pedido,
--    a 2.ª devolve replayed = true com a mesma referência.
--    NÃO foi aplicada nem testada no projeto Supabase.
--  * Idempotente e numa só transação. Nada destrutivo: tabelas e funções novas
--    e UMA coluna nova (insurance_types.public_request, default false; o
--    valor true dos 2 tipos v1 só é escrito quando a coluna é criada, para não
--    desfazer edições ao voltar a correr). Nenhuma função existente muda.
--  * O consentimento da publicação NÃO usa consent_texts: current_consent_version()
--    devolve o texto mais recente dessa tabela e passaria a devolver o da
--    publicação, partindo a concessão da 001. Por isso public_request_texts
--    (kind, version). 1b: a aceitação do aviso de privacidade do registo usa
--    kind 'aviso_privacidade' (já permitido no CHECK, sem texto semeado).
--  * A adesão vive em public_request_office_settings (1:1 com offices) e não
--    em colunas de offices: offices dá UPDATE de todas as colunas ao admin e
--    SELECT aos clientes com concessão; aqui a escrita é só por RPC e a
--    leitura só pelos mediadores do escritório.
--  * Resumo = generalização por DADOS, numa só configuração
--    (public_request_options): generalize_to (sempre; modelos fora da lista
--    de comuns -> segmento) e low_density_to (só quando o distrito do pedido
--    tem low_density: modelo -> segmento, moradia isolada -> moradia). Os
--    extremos das faixas já fecham em "X ou mais"/"antes de" nas próprias
--    listas; uma faixa mais fina acrescentada depois generaliza-se com
--    generalize_to. Os rótulos são copiados para o resumo na publicação: mudar
--    o catálogo depois não muda resumos publicados.
--  * public_requests guarda: answers (só códigos, só o titular), summary (o
--    que os mediadores veem), simplified (as marcas, só o titular). Trigger:
--    tudo imutável exceto cancelled_at (null -> data, uma vez); sem DELETE.
--    (006c: a retenção substitui este trigger para apagar respostas e resumo.)
--  * Referência: 6 caracteres de um alfabeto de 32 sem 0/O/1/I, a partir de
--    gen_random_uuid() (bytes aleatórios), "XXX-XXX", única, sem ordem.
--    Não há identificador comum entre pedidos do mesmo cliente nas saídas do
--    mediador; o id do pedido é um uuid v4 aleatório.
--  * Leituras do mediador: public_request_views (escritório, pedido, hora),
--    sem mediador nem cliente; 1 linha por pedido e escritório por janela de
--    1 h (pg_advisory_xact_lock por escritório). Sem FK de propósito (é um
--    registo, sobrevive à retenção). Serve também a métrica da 006c.
--  * Datas para o mediador: só dias de calendário em Europe/Lisbon e a data
--    (sem hora) do fim das ofertas.
--  * Escrita só por RPC SECURITY DEFINER com search_path vazio. Auxiliares em
--    private sem EXECUTE para public/anon/authenticated (nenhuma política as
--    usa).
--  * ENCAIXE DA 006b (não implementado):
--    - Ofertas: TABELA NOVA public_request_offers (public_request_id, office_id,
--      created_by, insurer, premium_min/max, coverages, deductible,
--      valid_until, note, edited_at, request_id null), 1 por escritório e
--      pedido (unique), NÃO a proposals: proposals.request_id é NOT NULL para
--      um pedido normal que só existe depois da escolha; proposals fica para
--      propostas formais nos pedidos normais. A 006b substitui
--      private.pr_offers_count (hoje devolve 0) e private.pr_status (estados
--      com_ofertas, para_escolher, escolhido, confirmado, expirado; colunas
--      novas em public_requests, p.ex. chosen_offer_id, choose_until) e
--      estende o trigger de imutabilidade a essas colunas.
--    - Escolha: uma RPC atómica do cliente (oferta + versão do consentimento
--      da 001): FOR UPDATE no pedido público, valida estado e oferta, cria ou
--      ativa a concessão (consent_grants, status 'ativa', created_by =
--      cliente; pendente existente passa a ativa), cria UM envio
--      (client_request_batches, chave = a da escolha) e chama
--      private.add_client_request(envio, gen_random_uuid(), cliente,
--      escritório, tipo, null, 'oferta') da 005a, depois de alargar o CHECK
--      client_request_batch_items.added_via para ('pedido', 'oferta').
--      Com a concessão ativa o escritório escolhido deixa de ver o resumo pela
--      regra P3 e passa a ver o pedido normal.
--    - Bloqueio: tabela office_client_blocks (office_id, client_id,
--      via_public_request_id, created_by, created_at); entra em
--      private.pr_office_sees no ponto marcado "006b: bloqueio" e no ponto
--      "005b: bloqueio" de create_client_requests (005a).
-- =============================================================================

begin;

-- -----------------------------------------------------------------------------
-- 1. Catálogo do pedido público
-- -----------------------------------------------------------------------------

-- 1.1 Tipo público sim/não (só na criação da coluna marca os 2 tipos da v1)
do $$
begin
  if not exists (select 1 from information_schema.columns
                 where table_schema = 'public' and table_name = 'insurance_types'
                   and column_name = 'public_request') then
    alter table public.insurance_types
      add column public_request boolean not null default false;
    update public.insurance_types set public_request = true
     where code in ('automovel', 'multirriscos_habitacao');
  end if;
end
$$;
comment on column public.insurance_types.public_request is
  '006: o tipo pode ser pedido em pedido público (precisa de campos em public_request_fields).';

-- 1.2 Listas fechadas (valores, rótulos e regras de generalização)
create table if not exists public.public_request_options (
  list_code       text not null check (list_code ~ '^[a-z][a-z0-9_]{1,49}$'),
  value           text not null check (value ~ '^[a-z0-9][a-z0-9_]{0,59}$'),
  label           text not null check (char_length(label) between 1 and 100 and label = btrim(label) and label !~ '[<>]'),
  position        smallint not null check (position between 1 and 999),
  group_label     text check (group_label is null or (char_length(group_label) between 1 and 60 and group_label !~ '[<>]')),
  selectable      boolean not null default true,   -- false = só existe como resultado de generalização
  generalize_to   text,   -- valor da mesma lista que entra no resumo, sempre
  low_density_to  text,   -- idem, só quando o distrito do pedido é de baixa densidade
  low_density     boolean not null default false,  -- só faz sentido na lista 'district'
  active          boolean not null default true,
  primary key (list_code, value),
  foreign key (list_code, generalize_to) references public.public_request_options (list_code, value),
  foreign key (list_code, low_density_to) references public.public_request_options (list_code, value),
  check (generalize_to is distinct from value and low_density_to is distinct from value)
);
comment on table public.public_request_options is
  '006: listas fechadas do pedido público e regras de generalização (conteúdo, sem dados pessoais). Editável em dados.';

-- 1.3 Campos por tipo (a ordem é a do resumo)
create table if not exists public.public_request_fields (
  type_code      text not null references public.insurance_types (code) on delete restrict,
  field_key      text not null check (field_key ~ '^[a-z][a-z0-9_]{1,49}$'),
  ref            text not null check (ref ~ '^[A-Z][0-9]{1,2}$'),
  position       smallint not null check (position between 1 and 50),
  label          text not null check (char_length(label) between 1 and 100 and label = btrim(label) and label !~ '[<>]'),
  list_code      text not null check (list_code ~ '^[a-z][a-z0-9_]{1,49}$'),
  required       boolean not null default true,
  default_value  text,     -- valor quando um campo opcional falta
  only_if_field  text,     -- o campo só existe quando only_if_field = only_if_value
  only_if_value  text,
  active         boolean not null default true,
  primary key (type_code, field_key),
  unique (type_code, position),
  unique (type_code, ref),
  check ((only_if_field is null) = (only_if_value is null)),
  check (not (required and default_value is not null))
);
comment on table public.public_request_fields is
  '006: campos do formulário e do resumo do pedido público por tipo (lista fechada A1-A11, M1-M11). O campo district é o distrito do risco.';

-- 1.4 Conteúdo (ON CONFLICT DO NOTHING: voltar a correr não desfaz edições)
--     RASCUNHO de conteúdo: lista de modelos comuns e distritos de baixa
--     densidade a confirmar pelo Henrique (spec, "Conteúdo por fazer").

-- Distritos (A1, M1)
insert into public.public_request_options (list_code, value, label, position, low_density) values
  ('district', 'aveiro',           'Aveiro',            1, false),
  ('district', 'beja',             'Beja',              2, true),
  ('district', 'braga',            'Braga',             3, false),
  ('district', 'braganca',         'Bragança',          4, true),
  ('district', 'castelo_branco',   'Castelo Branco',    5, true),
  ('district', 'coimbra',          'Coimbra',           6, false),
  ('district', 'evora',            'Évora',             7, true),
  ('district', 'faro',             'Faro',              8, false),
  ('district', 'guarda',           'Guarda',            9, true),
  ('district', 'leiria',           'Leiria',           10, false),
  ('district', 'lisboa',           'Lisboa',           11, false),
  ('district', 'portalegre',       'Portalegre',       12, true),
  ('district', 'porto',            'Porto',            13, false),
  ('district', 'santarem',         'Santarém',         14, false),
  ('district', 'setubal',          'Setúbal',          15, false),
  ('district', 'viana_do_castelo', 'Viana do Castelo', 16, false),
  ('district', 'vila_real',        'Vila Real',        17, false),
  ('district', 'viseu',            'Viseu',            18, false),
  ('district', 'acores',           'Região Autónoma dos Açores',  19, false),
  ('district', 'madeira',          'Região Autónoma da Madeira',  20, false)
on conflict (list_code, value) do nothing;

-- Idade do tomador (A2, M11)
insert into public.public_request_options (list_code, value, label, position) values
  ('age_band', '18_24',    '18 a 24 anos',    1),
  ('age_band', '25_29',    '25 a 29 anos',    2),
  ('age_band', '30_39',    '30 a 39 anos',    3),
  ('age_band', '40_49',    '40 a 49 anos',    4),
  ('age_band', '50_59',    '50 a 59 anos',    5),
  ('age_band', '60_69',    '60 a 69 anos',    6),
  ('age_band', '70_mais',  '70 ou mais anos', 7)
on conflict (list_code, value) do nothing;

-- Anos de carta (A3)
insert into public.public_request_options (list_code, value, label, position) values
  ('licence_years', 'menos_2',  'Menos de 2 anos', 1),
  ('licence_years', '2_4',      '2 a 4 anos',      2),
  ('licence_years', '5_9',      '5 a 9 anos',      3),
  ('licence_years', '10_mais',  '10 ou mais anos', 4)
on conflict (list_code, value) do nothing;

-- Veículo (A4): segmentos + modelos. Modelos comuns: low_density_to = segmento.
-- Modelos fora da lista de comuns: generalize_to = segmento (sempre).
insert into public.public_request_options (list_code, value, label, position, group_label, generalize_to, low_density_to) values
  ('vehicle', 'citadino',          'Citadino',           1, null, null, null),
  ('vehicle', 'familiar',          'Familiar',           2, null, null, null),
  ('vehicle', 'suv',               'SUV',                3, null, null, null),
  ('vehicle', 'comercial_ligeiro', 'Comercial ligeiro',  4, null, null, null),
  ('vehicle', 'bmw_serie_1',            'BMW Série 1',             101, 'BMW',           null, 'familiar'),
  ('vehicle', 'citroen_berlingo',       'Citroën Berlingo',        102, 'Citroën',       null, 'comercial_ligeiro'),
  ('vehicle', 'citroen_c3',             'Citroën C3',              103, 'Citroën',       null, 'citadino'),
  ('vehicle', 'citroen_c4',             'Citroën C4',              104, 'Citroën',       null, 'familiar'),
  ('vehicle', 'dacia_duster',           'Dacia Duster',            105, 'Dacia',         null, 'suv'),
  ('vehicle', 'dacia_sandero',          'Dacia Sandero',           106, 'Dacia',         null, 'citadino'),
  ('vehicle', 'fiat_500',               'Fiat 500',                107, 'Fiat',          null, 'citadino'),
  ('vehicle', 'fiat_panda',             'Fiat Panda',              108, 'Fiat',          null, 'citadino'),
  ('vehicle', 'hyundai_tucson',         'Hyundai Tucson',          109, 'Hyundai',       null, 'suv'),
  ('vehicle', 'kia_sportage',           'Kia Sportage',            110, 'Kia',           null, 'suv'),
  ('vehicle', 'mercedes_classe_a',      'Mercedes-Benz Classe A',  111, 'Mercedes-Benz', null, 'familiar'),
  ('vehicle', 'nissan_qashqai',         'Nissan Qashqai',          112, 'Nissan',        null, 'suv'),
  ('vehicle', 'opel_corsa',             'Opel Corsa',              113, 'Opel',          null, 'citadino'),
  ('vehicle', 'peugeot_208',            'Peugeot 208',             114, 'Peugeot',       null, 'citadino'),
  ('vehicle', 'peugeot_2008',           'Peugeot 2008',            115, 'Peugeot',       null, 'suv'),
  ('vehicle', 'peugeot_308',            'Peugeot 308',             116, 'Peugeot',       null, 'familiar'),
  ('vehicle', 'peugeot_3008',           'Peugeot 3008',            117, 'Peugeot',       null, 'suv'),
  ('vehicle', 'peugeot_partner',        'Peugeot Partner',         118, 'Peugeot',       null, 'comercial_ligeiro'),
  ('vehicle', 'renault_captur',         'Renault Captur',          119, 'Renault',       null, 'suv'),
  ('vehicle', 'renault_clio',           'Renault Clio',            120, 'Renault',       null, 'citadino'),
  ('vehicle', 'renault_kangoo',         'Renault Kangoo',          121, 'Renault',       null, 'comercial_ligeiro'),
  ('vehicle', 'renault_megane',         'Renault Mégane',          122, 'Renault',       null, 'familiar'),
  ('vehicle', 'seat_arona',             'Seat Arona',              123, 'Seat',          null, 'suv'),
  ('vehicle', 'seat_ibiza',             'Seat Ibiza',              124, 'Seat',          null, 'citadino'),
  ('vehicle', 'seat_leon',              'Seat Leon',               125, 'Seat',          null, 'familiar'),
  ('vehicle', 'tesla_model_3',          'Tesla Model 3',           126, 'Tesla',         null, 'familiar'),
  ('vehicle', 'toyota_chr',             'Toyota C-HR',             127, 'Toyota',        null, 'suv'),
  ('vehicle', 'toyota_corolla',         'Toyota Corolla',          128, 'Toyota',        null, 'familiar'),
  ('vehicle', 'toyota_yaris',           'Toyota Yaris',            129, 'Toyota',        null, 'citadino'),
  ('vehicle', 'vw_golf',                'Volkswagen Golf',         130, 'Volkswagen',    null, 'familiar'),
  ('vehicle', 'vw_polo',                'Volkswagen Polo',         131, 'Volkswagen',    null, 'citadino'),
  ('vehicle', 'vw_troc',                'Volkswagen T-Roc',        132, 'Volkswagen',    null, 'suv'),
  -- fora da lista de comuns (exemplos; a lista completa é conteúdo)
  ('vehicle', 'mitsubishi_eclipse_cross', 'Mitsubishi Eclipse Cross', 201, 'Mitsubishi', 'suv',      null),
  ('vehicle', 'mitsubishi_space_star',    'Mitsubishi Space Star',    202, 'Mitsubishi', 'citadino', null),
  ('vehicle', 'alfa_romeo_giulia',        'Alfa Romeo Giulia',        203, 'Alfa Romeo', 'familiar', null)
on conflict (list_code, value) do nothing;

-- Ano da matrícula (A5): faixas de 2 anos; acrescentar 2027_2028 em 2027
insert into public.public_request_options (list_code, value, label, position)
select 'plate_year', y || '_' || (y + 1), y || ' a ' || (y + 1), (y - 2005) / 2 + 2
from generate_series(2005, 2025, 2) y
union all
select 'plate_year', 'antes_2005', 'Antes de 2005', 1
on conflict (list_code, value) do nothing;

insert into public.public_request_options (list_code, value, label, position) values
  -- Combustível (A6)
  ('fuel', 'gasolina', 'Gasolina', 1), ('fuel', 'gasoleo', 'Gasóleo', 2),
  ('fuel', 'hibrido', 'Híbrido', 3),   ('fuel', 'eletrico', 'Elétrico', 4),
  -- Uso (A7)
  ('vehicle_use', 'particular', 'Particular', 1), ('vehicle_use', 'profissional', 'Profissional', 2),
  -- Sim/não (A8, M10)
  ('yes_no', 'sim', 'Sim', 1), ('yes_no', 'nao', 'Não', 2),
  -- Sinistros nos últimos 3 anos (A9)
  ('claims', 'nenhum', 'Nenhum', 1), ('claims', 'um', '1', 2), ('claims', 'dois_mais', '2 ou mais', 3),
  -- Cobertura pretendida (A10)
  ('auto_cover', 'rc', 'Responsabilidade civil', 1),
  ('auto_cover', 'danos_proprios', 'Com danos próprios (com franquia)', 2),
  ('auto_cover', 'todos_riscos', 'Todos os riscos', 3),
  -- Mês de renovação (A11, opcional)
  ('renewal_month', 'jan', 'Janeiro', 1),  ('renewal_month', 'fev', 'Fevereiro', 2),
  ('renewal_month', 'mar', 'Março', 3),    ('renewal_month', 'abr', 'Abril', 4),
  ('renewal_month', 'mai', 'Maio', 5),     ('renewal_month', 'jun', 'Junho', 6),
  ('renewal_month', 'jul', 'Julho', 7),    ('renewal_month', 'ago', 'Agosto', 8),
  ('renewal_month', 'set', 'Setembro', 9), ('renewal_month', 'out', 'Outubro', 10),
  ('renewal_month', 'nov', 'Novembro', 11), ('renewal_month', 'dez', 'Dezembro', 12),
  ('renewal_month', 'nao_indicado', 'Não indicado', 13),
  -- Zona (M2)
  ('zone', 'urbana', 'Urbana', 1), ('zone', 'rural', 'Rural', 2),
  -- Regime (M6)
  ('tenure', 'proprietario', 'Proprietário', 1), ('tenure', 'arrendatario', 'Arrendatário', 2),
  -- Obras de canalização ou eletricidade (M9)
  ('works', 'ultimos_30', 'Nos últimos 30 anos', 1), ('works', 'mais_30', 'Há mais de 30 anos', 2),
  ('works', 'nao_sabe', 'Não sabe', 3)
on conflict (list_code, value) do nothing;

-- Tipo de imóvel (M3): 'moradia' só como resultado (baixa densidade)
insert into public.public_request_options (list_code, value, label, position, selectable, low_density_to) values
  ('property_type', 'moradia',            'Moradia',                       9, false, null),
  ('property_type', 'apartamento',        'Apartamento',                   1, true,  null),
  ('property_type', 'moradia_isolada',    'Moradia isolada',               2, true,  'moradia'),
  ('property_type', 'moradia_geminada',   'Moradia geminada ou em banda',  3, true,  null)
on conflict (list_code, value) do nothing;

-- Área (M4): faixas de 25 m² até 300
insert into public.public_request_options (list_code, value, label, position)
select 'area', a || '_' || (a + 25), a || ' a ' || (a + 25) || ' m²', a / 25 + 1
from generate_series(25, 275, 25) a
union all select 'area', 'ate_25', 'Até 25 m²', 1
union all select 'area', 'mais_300', 'Mais de 300 m²', 13
on conflict (list_code, value) do nothing;

-- Ano de construção (M5): por década
insert into public.public_request_options (list_code, value, label, position)
select 'build_decade', d || '_' || (d + 9), d || ' a ' || (d + 9), (d - 1950) / 10 + 2
from generate_series(1950, 2020, 10) d
union all select 'build_decade', 'antes_1950', 'Antes de 1950', 1
on conflict (list_code, value) do nothing;

-- Capital do edifício (M7): faixas de 25.000 € até 500.000 €
insert into public.public_request_options (list_code, value, label, position)
select 'building_capital', c || '_' || (c + 25000),
       (c / 1000) || '.000 a ' || ((c + 25000) / 1000) || '.000 €', c / 25000 + 1
from generate_series(25000, 475000, 25000) c
union all select 'building_capital', 'ate_25000', 'Até 25.000 €', 1
union all select 'building_capital', 'mais_500000', 'Mais de 500.000 €', 21
on conflict (list_code, value) do nothing;

-- Capital do recheio (M8): faixas de 5.000 € até 100.000 €
insert into public.public_request_options (list_code, value, label, position)
select 'contents_capital', c || '_' || (c + 5000),
       (c / 1000) || '.000 a ' || ((c + 5000) / 1000) || '.000 €', c / 5000 + 1
from generate_series(5000, 95000, 5000) c
union all select 'contents_capital', 'ate_5000', 'Até 5.000 €', 1
union all select 'contents_capital', 'mais_100000', 'Mais de 100.000 €', 21
on conflict (list_code, value) do nothing;

-- Campos (spec "Resumo por tipo (lista fechada)")
insert into public.public_request_fields (type_code, field_key, ref, position, label, list_code, required, default_value, only_if_field, only_if_value) values
  ('automovel', 'district',        'A1',   1, 'Distrito',                         'district',      true,  null, null, null),
  ('automovel', 'age',             'A2',   2, 'Idade do tomador',                 'age_band',      true,  null, null, null),
  ('automovel', 'licence_years',   'A3',   3, 'Anos de carta',                    'licence_years', true,  null, null, null),
  ('automovel', 'vehicle',         'A4',   4, 'Veículo',                          'vehicle',       true,  null, null, null),
  ('automovel', 'plate_year',      'A5',   5, 'Ano da matrícula',                 'plate_year',    true,  null, null, null),
  ('automovel', 'fuel',            'A6',   6, 'Combustível',                      'fuel',          true,  null, null, null),
  ('automovel', 'use',             'A7',   7, 'Uso',                              'vehicle_use',   true,  null, null, null),
  ('automovel', 'garage',          'A8',   8, 'Garagem',                          'yes_no',        true,  null, null, null),
  ('automovel', 'claims',          'A9',   9, 'Sinistros nos últimos 3 anos',     'claims',        true,  null, null, null),
  ('automovel', 'cover',           'A10', 10, 'Cobertura pretendida',             'auto_cover',    true,  null, null, null),
  ('automovel', 'renewal_month',   'A11', 11, 'Mês de renovação',                 'renewal_month', false, 'nao_indicado', null, null),
  ('multirriscos_habitacao', 'district',         'M1',   1, 'Distrito',                              'district',         true, null, null, null),
  ('multirriscos_habitacao', 'zone',             'M2',   2, 'Zona',                                  'zone',             true, null, null, null),
  ('multirriscos_habitacao', 'property_type',    'M3',   3, 'Tipo de imóvel',                        'property_type',    true, null, null, null),
  ('multirriscos_habitacao', 'area',             'M4',   4, 'Área',                                  'area',             true, null, null, null),
  ('multirriscos_habitacao', 'build_year',       'M5',   5, 'Ano de construção',                     'build_decade',     true, null, null, null),
  ('multirriscos_habitacao', 'tenure',           'M6',   6, 'Regime',                                'tenure',           true, null, null, null),
  ('multirriscos_habitacao', 'building_capital', 'M7',   7, 'Capital do edifício',                   'building_capital', true, null, 'tenure', 'proprietario'),
  ('multirriscos_habitacao', 'contents_capital', 'M8',   8, 'Capital do recheio',                    'contents_capital', true, null, null, null),
  ('multirriscos_habitacao', 'works',            'M9',   9, 'Obras de canalização ou eletricidade',  'works',            true, null, null, null),
  ('multirriscos_habitacao', 'alarm',            'M10', 10, 'Alarme ou segurança',                   'yes_no',           true, null, null, null),
  ('multirriscos_habitacao', 'age',              'M11', 11, 'Idade do tomador',                      'age_band',         true, null, null, null)
on conflict (type_code, field_key) do nothing;

-- -----------------------------------------------------------------------------
-- 2. Textos versionados (consentimento da publicação, termos dos escritórios;
--    1b: aviso de privacidade do registo)
-- -----------------------------------------------------------------------------
create table if not exists public.public_request_texts (
  kind                text not null check (kind in ('publicacao', 'termos_escritorio', 'aviso_privacidade')),
  version             text not null check (char_length(version) between 1 and 50),
  content             text not null check (char_length(content) between 1 and 20000),
  is_draft            boolean not null default true,
  needs_legal_review  boolean not null default true,
  created_at          timestamptz not null default now(),
  primary key (kind, version)
);
comment on table public.public_request_texts is
  '006: textos versionados do pedido público. A versão em vigor de cada kind é a mais recente (created_at).';

insert into public.public_request_texts (kind, version, content, is_draft, needs_legal_review) values
  ('publicacao', '2026-12-03',
   'RASCUNHO, A VALIDAR PELO JURISTA. Ao publicar, autoriza que este resumo seja mostrado aos escritórios de mediação aderentes que recebem pedidos deste tipo de seguro no distrito indicado, até o pedido fechar. O resumo não inclui o seu nome, contactos, morada, matrícula nem documentos, e não é mostrado aos escritórios que já têm acesso aos seus dados. Pode cancelar o pedido quando quiser: os escritórios deixam de o ver de imediato. Os seus dados só são partilhados com um escritório se escolher a oferta dele, e só com esse. Este texto não é final.',
   true, true),
  ('termos_escritorio', '2026-12-03',
   'RASCUNHO, A VALIDAR PELO JURISTA. Ao receber pedidos públicos, o escritório compromete-se a: não pôr contactos nas ofertas nem pedir contactos ao cliente antes de ele escolher; não tentar identificar o cliente a partir do resumo; não copiar nem recolher resumos de forma automática; dar ofertas honestas, que possa confirmar com os dados completos. A ProMediacao pode suspender a receção de pedidos públicos de um escritório que não cumpra estes termos. Este texto não é final.',
   true, true)
on conflict (kind, version) do nothing;

-- -----------------------------------------------------------------------------
-- 3. Adesão do escritório
-- -----------------------------------------------------------------------------
create table if not exists public.public_request_office_settings (
  office_id          uuid primary key references public.offices (id) on delete restrict,
  enabled            boolean not null default false,
  office_district    text not null check (office_district ~ '^[a-z][a-z_]{1,49}$'),
  asf_number         text not null check (asf_number ~ '^[0-9]{9}$'),
  type_codes         text[] not null check (cardinality(type_codes) between 1 and 20),
  districts          text[] not null check (cardinality(districts) between 1 and 20),
  terms_version      text not null,
  terms_accepted_at  timestamptz not null,
  terms_accepted_by  uuid references public.profiles (id) on delete set null,
  enabled_at         timestamptz,
  suspended_at       timestamptz,   -- 006c (admin); suspenso = não vê nem pode religar
  created_at         timestamptz not null default now(),
  updated_at         timestamptz not null default now(),
  updated_by         uuid references public.profiles (id) on delete set null
);
comment on table public.public_request_office_settings is
  '006: adesão do escritório aos pedidos públicos (vale para todo o escritório). Escrita e leitura só por RPC.';

-- -----------------------------------------------------------------------------
-- 4. Pedido público
-- -----------------------------------------------------------------------------
create table if not exists public.public_requests (
  id               uuid primary key default gen_random_uuid(),
  ref              text not null unique check (ref ~ '^[2-9A-HJ-NP-Z]{3}-[2-9A-HJ-NP-Z]{3}$'),
  client_id        uuid not null references public.profiles (id) on delete restrict,
  type_code        text not null references public.insurance_types (code) on delete restrict,
  district         text not null check (district ~ '^[a-z][a-z_]{1,49}$'),
  answers          jsonb not null check (jsonb_typeof(answers) = 'object'),     -- só o titular
  summary          jsonb not null check (jsonb_typeof(summary) = 'array'),      -- o que os mediadores veem
  simplified       jsonb not null default '[]' check (jsonb_typeof(simplified) = 'array'),  -- marcas, só o titular
  consent_version  text not null,   -- public_request_texts kind 'publicacao'
  idempotency_key  uuid not null,
  fingerprint      text not null check (fingerprint ~ '^[0-9a-f]{32}$'),
  published_at     timestamptz not null default now(),
  open_until       timestamptz not null,
  cancelled_at     timestamptz,
  unique (client_id, idempotency_key),
  check (open_until > published_at),
  check (cancelled_at is null or cancelled_at >= published_at)
);
create index if not exists public_requests_client_published_idx
  on public.public_requests (client_id, published_at desc);
create index if not exists public_requests_open_idx
  on public.public_requests (type_code, district, published_at desc) where cancelled_at is null;
comment on table public.public_requests is
  '006: pedido público. Respostas e marcas só para o titular; o resumo só por função aos mediadores elegíveis. Imutável exceto cancelled_at.';

-- Leituras de resumos pelos escritórios (limite por hora; métrica 006c)
create table if not exists public.public_request_views (
  id                 bigint generated always as identity primary key,
  office_id          uuid not null,
  public_request_id  uuid not null,
  viewed_at          timestamptz not null default now()
);
create index if not exists public_request_views_office_idx
  on public.public_request_views (office_id, viewed_at desc);

-- Recusas por limite: sem cliente, sem pedido
create table if not exists public.public_request_limit_events (
  id          bigint generated always as identity primary key,
  kind        text not null check (kind in ('type_limit', 'monthly_limit', 'read_limit', 'global_limit')),
  type_code   text,   -- limites de publicação
  office_id   uuid,   -- limite de leitura
  created_at  timestamptz not null default now()
);
create index if not exists public_request_limit_events_created_idx
  on public.public_request_limit_events (created_at);

-- Auditoria (só INSERT; sem conteúdo do resumo)
create table if not exists public.public_request_audit (
  id                 bigint generated always as identity primary key,
  action             text not null check (action in ('published', 'cancelled',
                                                     'office_enabled', 'office_updated', 'office_disabled')),
  public_request_id  uuid,
  client_id          uuid,
  office_id          uuid,
  actor_id           uuid,
  created_at         timestamptz not null default now()
);
create index if not exists public_request_audit_request_idx on public.public_request_audit (public_request_id);
create index if not exists public_request_audit_office_idx on public.public_request_audit (office_id);

-- -----------------------------------------------------------------------------
-- 5. Triggers
-- -----------------------------------------------------------------------------

-- 5.1 Pedido público: imutável exceto cancelled_at (null -> data, uma vez); sem DELETE
create or replace function public.trg_public_requests_guard()
returns trigger
language plpgsql set search_path = ''
as $$
begin
  if tg_op = 'DELETE' then
    raise exception 'O pedido público não se apaga' using errcode = '42501';
  end if;
  if (new.id, new.ref, new.client_id, new.type_code, new.district, new.answers, new.summary,
      new.simplified, new.consent_version, new.idempotency_key, new.fingerprint,
      new.published_at, new.open_until)
     is distinct from
     (old.id, old.ref, old.client_id, old.type_code, old.district, old.answers, old.summary,
      old.simplified, old.consent_version, old.idempotency_key, old.fingerprint,
      old.published_at, old.open_until) then
    raise exception 'O pedido público publicado não muda' using errcode = '42501';
  end if;
  if old.cancelled_at is not null and new.cancelled_at is distinct from old.cancelled_at then
    raise exception 'O cancelamento não se altera' using errcode = '42501';
  end if;
  return new;
end;
$$;
drop trigger if exists public_requests_guard on public.public_requests;
create trigger public_requests_guard
  before update or delete on public.public_requests
  for each row execute function public.trg_public_requests_guard();
drop trigger if exists public_requests_no_truncate on public.public_requests;
create trigger public_requests_no_truncate
  before truncate on public.public_requests
  for each statement execute function public.trg_consent_audit_immutable();

-- 5.2 Registos só INSERT (auditoria, limites, leituras)
drop trigger if exists public_request_audit_no_update_delete on public.public_request_audit;
create trigger public_request_audit_no_update_delete
  before update or delete on public.public_request_audit
  for each row execute function public.trg_consent_audit_immutable();
drop trigger if exists public_request_audit_no_truncate on public.public_request_audit;
create trigger public_request_audit_no_truncate
  before truncate on public.public_request_audit
  for each statement execute function public.trg_consent_audit_immutable();

drop trigger if exists public_request_limit_events_no_update_delete on public.public_request_limit_events;
create trigger public_request_limit_events_no_update_delete
  before update or delete on public.public_request_limit_events
  for each row execute function public.trg_consent_audit_immutable();
drop trigger if exists public_request_limit_events_no_truncate on public.public_request_limit_events;
create trigger public_request_limit_events_no_truncate
  before truncate on public.public_request_limit_events
  for each statement execute function public.trg_consent_audit_immutable();

drop trigger if exists public_request_views_no_update on public.public_request_views;
create trigger public_request_views_no_update
  before update on public.public_request_views
  for each row execute function public.trg_consent_audit_immutable();

-- 5.3 Textos: não se alteram nem se apagam (versão nova = linha nova)
drop trigger if exists public_request_texts_immutable on public.public_request_texts;
create trigger public_request_texts_immutable
  before update or delete on public.public_request_texts
  for each row execute function public.trg_consent_audit_immutable();

-- -----------------------------------------------------------------------------
-- 6. RLS e privilégios (o ACL por defeito dá ALL a anon: tudo revogado)
-- -----------------------------------------------------------------------------
alter table public.public_request_options          enable row level security;
alter table public.public_request_fields           enable row level security;
alter table public.public_request_texts            enable row level security;
alter table public.public_request_office_settings  enable row level security;
alter table public.public_requests                 enable row level security;
alter table public.public_request_views            enable row level security;
alter table public.public_request_limit_events     enable row level security;
alter table public.public_request_audit            enable row level security;

revoke all on public.public_request_options, public.public_request_fields, public.public_request_texts,
              public.public_request_office_settings, public.public_requests, public.public_request_views,
              public.public_request_limit_events, public.public_request_audit
  from public, anon, authenticated;

-- Conteúdo sem dados pessoais: leitura para qualquer autenticado
grant select on public.public_request_options to authenticated;
grant select on public.public_request_fields  to authenticated;
grant select on public.public_request_texts   to authenticated;
-- public_requests, office_settings, views, limit_events, audit: nada (só RPC)

do $$
declare
  t text;
  v_seq text;
begin
  foreach t in array array['public.public_request_views', 'public.public_request_limit_events',
                           'public.public_request_audit'] loop
    v_seq := pg_get_serial_sequence(t, 'id');
    if v_seq is not null then
      execute format('revoke all on sequence %s from public, anon, authenticated', v_seq);
    end if;
  end loop;
end;
$$;

drop policy if exists public_request_options_select on public.public_request_options;
create policy public_request_options_select on public.public_request_options
  for select to authenticated using (true);
drop policy if exists public_request_fields_select on public.public_request_fields;
create policy public_request_fields_select on public.public_request_fields
  for select to authenticated using (true);
drop policy if exists public_request_texts_select on public.public_request_texts;
create policy public_request_texts_select on public.public_request_texts
  for select to authenticated using (true);
-- Restantes tabelas: RLS ativo sem políticas (0 linhas / recusado para todos).

-- -----------------------------------------------------------------------------
-- 7. Auxiliares em private (só dentro de funções SECURITY DEFINER)
-- -----------------------------------------------------------------------------

-- 7.1 Limites (uma só configuração, story 7)
create or replace function private.public_request_limits()
returns table (max_open_per_type integer, max_per_30d integer, max_reads_per_hour integer,
               open_hours integer, max_offers integer, page_max integer)
language sql immutable set search_path = ''
as $$
  select 2, 5, 300, 120, 3, 50;
$$;

-- 7.2 Versão em vigor de um texto
create or replace function private.pr_text_version(p_kind text)
returns text
language sql stable set search_path = ''
as $$
  select t.version from public.public_request_texts t
  where t.kind = p_kind order by t.created_at desc, t.version desc limit 1;
$$;

-- 7.3 Ofertas de um pedido (006b substitui; na 006a não há ofertas)
create or replace function private.pr_offers_count(p_public_request uuid)
returns integer
language sql stable set search_path = ''
as $$
  select 0;
$$;

-- 7.4 Estado (calculado agora; 006b acrescenta os estados das ofertas)
create or replace function private.pr_status(p public.public_requests)
returns text
language sql stable set search_path = ''
as $$
  select case
           when p.cancelled_at is not null then 'cancelado'
           when now() < p.open_until then 'a_espera'
           else 'sem_ofertas'
         end;
$$;

-- "Em curso" (conta para o limite por tipo)
create or replace function private.pr_is_ongoing(p_status text)
returns boolean
language sql immutable set search_path = ''
as $$
  select p_status in ('a_espera', 'com_ofertas', 'para_escolher', 'escolhido');
$$;

-- Aberto a escritórios (visível e, na 006b, aceita ofertas)
create or replace function private.pr_is_open(p_status text)
returns boolean
language sql immutable set search_path = ''
as $$
  select p_status in ('a_espera', 'com_ofertas');
$$;

-- 7.5 O escritório vê este pedido público? (regra única: lista, resumo,
--     contagem e notificação)
create or replace function private.pr_office_sees(p_office uuid, p public.public_requests)
returns boolean
language sql stable set search_path = ''
as $$
  select p_office is not null
     and private.pr_is_open(private.pr_status(p))
     and exists (
       select 1 from public.public_request_office_settings s
       where s.office_id = p_office
         and s.enabled
         and s.suspended_at is null
         and p.type_code = any (s.type_codes)
         and p.district = any (s.districts)
     )
     -- P3: um escritório com concessão ativa do cliente não vê os pedidos públicos dele
     and not private.has_active_grant(p.client_id, p_office);
     -- 006b: bloqueio. Aqui entra "and not exists (bloqueio do cliente por p_office)".
$$;

-- 7.6 Gera o resumo a partir das respostas (validação + generalização).
--     Usada pela pré-visualização e pela publicação: o mesmo resultado.
create or replace function private.pr_build(p_type_code text, p_answers jsonb)
returns table (field_position integer, field_key text, ref text, label text, value text, value_label text,
               simplified boolean, original_value text, original_label text)
language plpgsql stable set search_path = ''
as $$
#variable_conflict use_column
declare
  v_bad      text;
  v_missing  text;
  v_low      boolean;
begin
  if not exists (select 1 from public.insurance_types t
                 where t.code = p_type_code and t.active and t.public_request)
     or not exists (select 1 from public.public_request_fields f
                    where f.type_code = p_type_code and f.active and f.field_key = 'district') then
    raise exception 'invalid_type' using errcode = '22023', detail = left(coalesce(p_type_code, ''), 50);
  end if;
  if p_answers is null or jsonb_typeof(p_answers) <> 'object' or pg_column_size(p_answers) > 4096 then
    raise exception 'invalid_answer' using errcode = '22023', detail = 'answers';
  end if;

  -- Campos desconhecidos
  select k into v_bad from jsonb_object_keys(p_answers) k
  where not exists (select 1 from public.public_request_fields f
                    where f.type_code = p_type_code and f.active and f.field_key = k)
  order by k limit 1;
  if v_bad is not null then
    raise exception 'invalid_answer' using errcode = '22023', detail = left(v_bad, 50);
  end if;

  -- Valores: string, opção escolhível e ativa da lista do campo; campo
  -- condicional só quando a condição é verdadeira
  select f.field_key into v_bad
  from public.public_request_fields f
  where f.type_code = p_type_code and f.active and p_answers ? f.field_key
    and (jsonb_typeof(p_answers -> f.field_key) <> 'string'
         or not exists (select 1 from public.public_request_options o
                        where o.list_code = f.list_code and o.value = p_answers ->> f.field_key
                          and o.selectable and o.active)
         or (f.only_if_field is not null
             and (p_answers ->> f.only_if_field) is distinct from f.only_if_value))
  order by f.position limit 1;
  if v_bad is not null then
    raise exception 'invalid_answer' using errcode = '22023', detail = v_bad;
  end if;

  -- Obrigatórios em falta
  select string_agg(f.field_key, ',' order by f.position) into v_missing
  from public.public_request_fields f
  where f.type_code = p_type_code and f.active and f.required and not (p_answers ? f.field_key)
    and (f.only_if_field is null or (p_answers ->> f.only_if_field) = f.only_if_value);
  if v_missing is not null then
    raise exception 'missing_answers' using errcode = '22023', detail = v_missing;
  end if;

  select o.low_density into v_low from public.public_request_options o
  where o.list_code = 'district' and o.value = p_answers ->> 'district';

  return query
    with a as (
      select f.position::integer as pos, f.field_key as fk, f.ref as fref, f.label as flabel, f.list_code,
             coalesce(p_answers ->> f.field_key, f.default_value) as orig
      from public.public_request_fields f
      where f.type_code = p_type_code and f.active
        and (f.only_if_field is null or (p_answers ->> f.only_if_field) = f.only_if_value)
    ),
    g1 as (
      select a.*, o1.label as orig_label, coalesce(o1.generalize_to, a.orig) as v1
      from a join public.public_request_options o1 on o1.list_code = a.list_code and o1.value = a.orig
      where a.orig is not null
    ),
    g2 as (
      select g1.*, coalesce(case when coalesce(v_low, false) then o2.low_density_to end, g1.v1) as v2
      from g1 join public.public_request_options o2 on o2.list_code = g1.list_code and o2.value = g1.v1
    )
    select g2.pos, g2.fk, g2.fref, g2.flabel, g2.v2, o3.label,
           g2.v2 <> g2.orig,
           case when g2.v2 <> g2.orig then g2.orig end,
           case when g2.v2 <> g2.orig then g2.orig_label end
    from g2 join public.public_request_options o3 on o3.list_code = g2.list_code and o3.value = g2.v2
    order by g2.pos;
end;
$$;

-- 7.7 Referência aleatória "XXX-XXX" (alfabeto de 32 sem 0/O/1/I)
create or replace function private.pr_new_ref()
returns text
language plpgsql volatile set search_path = ''
as $$
declare
  c_abc constant text := '23456789ABCDEFGHJKLMNPQRSTUVWXYZ';
  v_b   bytea;
  v_r   text;
  i     integer;
begin
  loop
    v_b := uuid_send(gen_random_uuid());
    v_r := '';
    for i in 0 .. 5 loop
      v_r := v_r || substr(c_abc, (get_byte(v_b, i) % 32) + 1, 1);
      if i = 2 then v_r := v_r || '-'; end if;
    end loop;
    exit when not exists (select 1 from public.public_requests p where p.ref = v_r);
  end loop;
  return v_r;
end;
$$;

-- 7.8 Limite de leitura: regista os resumos novos na janela de 1 h do
--     escritório; devolve null se couberem, ou quando volta a haver vaga
--     (e regista a recusa).
create or replace function private.pr_take_reads(p_office uuid, p_ids uuid[])
returns timestamptz
language plpgsql volatile set search_path = ''
as $$
declare
  v_lim    integer;
  v_new    uuid[];
  v_used   integer;
  v_k      integer;
  v_retry  timestamptz;
begin
  select l.max_reads_per_hour into v_lim from private.public_request_limits() l;
  perform pg_advisory_xact_lock(hashtextextended('public_request_reads:' || p_office::text, 0));

  select coalesce(array_agg(distinct x), '{}') into v_new
  from unnest(coalesce(p_ids, '{}')) x
  where not exists (select 1 from public.public_request_views v
                    where v.office_id = p_office and v.public_request_id = x
                      and v.viewed_at > now() - interval '1 hour');
  if cardinality(v_new) = 0 then
    return null;
  end if;

  select count(*) into v_used from public.public_request_views v
  where v.office_id = p_office and v.viewed_at > now() - interval '1 hour';

  if v_used + cardinality(v_new) > v_lim then
    v_k := v_used + cardinality(v_new) - v_lim;
    select v.viewed_at + interval '1 hour' into v_retry
    from public.public_request_views v
    where v.office_id = p_office and v.viewed_at > now() - interval '1 hour'
    order by v.viewed_at, v.id
    offset greatest(v_k - 1, 0) limit 1;
    insert into public.public_request_limit_events (kind, office_id) values ('read_limit', p_office);
    return coalesce(v_retry, now() + interval '1 hour');
  end if;

  insert into public.public_request_views (office_id, public_request_id)
  select p_office, x from unnest(v_new) x;
  return null;
end;
$$;

-- 7.9 Uso do cliente: em curso por tipo e publicações em 30 dias
create or replace function private.pr_client_usage(p_client uuid, p_type_code text)
returns table (open_count integer, open_retry_at timestamptz, count_30d integer, retry_30d timestamptz)
language sql stable set search_path = ''
as $$
  with lim as (select * from private.public_request_limits()),
  o as (
    select r.open_until from public.public_requests r
    where r.client_id = p_client and r.type_code = p_type_code
      and private.pr_is_ongoing(private.pr_status(r))
  ),
  m as (
    select r.published_at from public.public_requests r
    where r.client_id = p_client and r.published_at > now() - interval '30 days'
  )
  select (select count(*)::integer from o),
         (select min(o.open_until) from o where o.open_until > now()),
         (select count(*)::integer from m),
         case when (select count(*) from m) >= (select max_per_30d from lim) then
           (select m.published_at from m order by m.published_at
            offset greatest((select count(*) from m) - (select max_per_30d from lim), 0) limit 1)
           + interval '30 days'
         end;
$$;

-- 7.10 Linha da adesão para o mediador
create or replace function private.pr_settings_row(p_office uuid)
returns table (office_id uuid, enabled boolean, suspended boolean, office_district text,
               office_district_label text, asf_number text, type_codes text[], districts text[],
               terms_version text, terms_current_version text, terms_outdated boolean,
               enabled_at timestamptz, updated_at timestamptz)
language sql stable set search_path = ''
as $$
  select p_office, coalesce(s.enabled, false), s.suspended_at is not null, s.office_district,
         (select o.label from public.public_request_options o
          where o.list_code = 'district' and o.value = s.office_district),
         s.asf_number, coalesce(s.type_codes, '{}'), coalesce(s.districts, '{}'),
         s.terms_version, private.pr_text_version('termos_escritorio'),
         s.terms_version is distinct from private.pr_text_version('termos_escritorio'),
         s.enabled_at, s.updated_at
  from (select p_office as id) x
  left join public.public_request_office_settings s on s.office_id = x.id;
$$;

-- 7.11 Linhas do mediador (lista e resumo): nunca client_id nem datas exatas
create or replace function private.pr_mediator_rows(p_ids uuid[])
returns table (public_request_id uuid, ref text, type_code text, type_name text, district text,
               district_label text, summary jsonb, published_days_ago integer, offers_count integer,
               offers_max integer, offers_until date, sort_key timestamptz)
language sql stable set search_path = ''
as $$
  select r.id, r.ref, r.type_code, t.name, r.district, d.label, r.summary,
         ((now() at time zone 'Europe/Lisbon')::date - (r.published_at at time zone 'Europe/Lisbon')::date)::integer,
         private.pr_offers_count(r.id),
         (select l.max_offers from private.public_request_limits() l),
         (r.open_until at time zone 'Europe/Lisbon')::date,
         r.published_at
  from public.public_requests r
  join public.insurance_types t on t.code = r.type_code
  left join public.public_request_options d on d.list_code = 'district' and d.value = r.district
  where r.id = any (coalesce(p_ids, '{}'));
$$;

revoke execute on function
  private.public_request_limits(), private.pr_text_version(text), private.pr_offers_count(uuid),
  private.pr_status(public.public_requests), private.pr_is_ongoing(text), private.pr_is_open(text),
  private.pr_office_sees(uuid, public.public_requests), private.pr_build(text, jsonb),
  private.pr_new_ref(), private.pr_take_reads(uuid, uuid[]), private.pr_client_usage(uuid, text),
  private.pr_settings_row(uuid), private.pr_mediator_rows(uuid[])
  from public, anon, authenticated;

-- -----------------------------------------------------------------------------
-- 8. RPCs (identidade sempre por auth.uid())
-- -----------------------------------------------------------------------------

-- 8.1 Catálogo
create or replace function public.get_public_request_catalog()
returns table (type_code text, type_name text, sort_order integer, fields jsonb)
language sql stable security definer set search_path = ''
as $$
  select t.code, t.name, t.sort_order::integer,
         (select coalesce(jsonb_agg(jsonb_build_object(
                    'key', f.field_key, 'ref', f.ref, 'position', f.position, 'label', f.label,
                    'required', f.required, 'default_value', f.default_value,
                    'only_if', case when f.only_if_field is not null then
                                 jsonb_build_object('field', f.only_if_field, 'value', f.only_if_value) end,
                    'options', (select coalesce(jsonb_agg(jsonb_build_object(
                                          'value', o.value, 'label', o.label, 'group', o.group_label)
                                        order by o.position, o.value), '[]')
                                from public.public_request_options o
                                where o.list_code = f.list_code and o.selectable and o.active))
                  order by f.position), '[]')
          from public.public_request_fields f
          where f.type_code = t.code and f.active)
  from public.insurance_types t
  where auth.uid() is not null and t.active and t.public_request
    and exists (select 1 from public.public_request_fields f where f.type_code = t.code and f.active)
  order by t.sort_order;
$$;

create or replace function public.public_request_districts()
returns table (code text, name text, sort_order integer)
language sql stable security definer set search_path = ''
as $$
  select o.value, o.label, o.position::integer
  from public.public_request_options o
  where auth.uid() is not null and o.list_code = 'district' and o.active
  order by o.position;
$$;

create or replace function public.get_public_request_texts()
returns table (kind text, version text, content text, is_draft boolean, needs_legal_review boolean)
language sql stable security definer set search_path = ''
as $$
  select distinct on (t.kind) t.kind, t.version, t.content, t.is_draft, t.needs_legal_review
  from public.public_request_texts t
  where auth.uid() is not null
  order by t.kind, t.created_at desc, t.version desc;
$$;

-- 8.2 Cliente: pré-visualização (não grava)
create or replace function public.preview_public_request(p_type_code text, p_answers jsonb)
returns table (field_position integer, field_key text, ref text, label text, value text, value_label text,
               simplified boolean, original_value text, original_label text)
language plpgsql stable security definer set search_path = ''
as $$
begin
  if auth.uid() is null or private.my_role() is distinct from 'cliente' then
    raise exception 'not_authorized' using errcode = '42501';
  end if;
  return query select * from private.pr_build(p_type_code, p_answers);
end;
$$;

-- 8.3 Cliente: publicar (atómico e idempotente)
create or replace function public.publish_public_request(
  p_idempotency_key uuid,
  p_type_code text,
  p_answers jsonb,
  p_consent_version text
)
returns table (outcome text, public_request_id uuid, ref text, status text, published_at timestamptz,
               open_until timestamptz, replayed boolean, retry_at timestamptz)
language plpgsql volatile security definer set search_path = ''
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
  v_title    text;
  v_m        uuid;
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

  insert into public.public_requests (ref, client_id, type_code, district, answers, summary, simplified,
                                      consent_version, idempotency_key, fingerprint, published_at, open_until)
  values (private.pr_new_ref(), v_uid, p_type_code, p_answers ->> 'district', p_answers, v_summary, v_simpl,
          p_consent_version, p_idempotency_key, v_fp, now(), now() + make_interval(hours => v_lim.open_hours))
  returning * into v_row;

  insert into public.public_request_audit (action, public_request_id, client_id, actor_id)
  values ('published', v_row.id, v_uid, v_uid);

  -- 1 notificação por mediador de cada escritório elegível: só tipo e distrito
  select 'Novo pedido público: ' || t.name || ', ' || d.label into v_title
  from public.insurance_types t, public.public_request_options d
  where t.code = v_row.type_code and d.list_code = 'district' and d.value = v_row.district;
  for v_m in
    select m.user_id from public.office_members m
    join public.profiles p on p.id = m.user_id and p.role = 'mediador'
    where private.pr_office_sees(m.office_id, v_row)
    order by m.user_id
  loop
    perform private.notify(v_m, 'pedido_publico', v_title, null, 'public_request', v_row.id);
  end loop;

  return query select 'created'::text, v_row.id, v_row.ref, private.pr_status(v_row),
                      v_row.published_at, v_row.open_until, false, null::timestamptz;
end;
$$;

-- 8.4 Cliente: cancelar (idempotente)
create or replace function public.cancel_public_request(p_public_request_id uuid)
returns table (public_request_id uuid, status text, cancelled_at timestamptz, replayed boolean)
language plpgsql volatile security definer set search_path = ''
as $$
#variable_conflict use_column
declare
  v_uid  uuid := auth.uid();
  v_row  public.public_requests;
begin
  if v_uid is null or private.my_role() is distinct from 'cliente' then
    raise exception 'not_authorized' using errcode = '42501';
  end if;
  select * into v_row from public.public_requests r
  where r.id = p_public_request_id and r.client_id = v_uid
  for update;
  if not found then
    raise exception 'not_found' using errcode = 'P0002';
  end if;
  if v_row.cancelled_at is not null then
    return query select v_row.id, 'cancelado'::text, v_row.cancelled_at, true;
    return;
  end if;
  -- 006b: pode cancelar enquanto não houver escolha (com_ofertas, para_escolher)
  if private.pr_status(v_row) not in ('a_espera', 'com_ofertas', 'para_escolher') then
    raise exception 'request_closed' using errcode = '55000';
  end if;
  update public.public_requests r set cancelled_at = now()
  where r.id = v_row.id
  returning * into v_row;
  insert into public.public_request_audit (action, public_request_id, client_id, actor_id)
  values ('cancelled', v_row.id, v_uid, v_uid);
  return query select v_row.id, private.pr_status(v_row), v_row.cancelled_at, false;
end;
$$;

-- 8.5 Cliente: os seus pedidos públicos
create or replace function public.list_my_public_requests(p_limit integer default 25, p_offset integer default 0)
returns table (public_request_id uuid, ref text, type_code text, type_name text, district text,
               district_label text, status text, published_at timestamptz, open_until timestamptz,
               cancelled_at timestamptz, closed_at timestamptz, offers_count integer, offers_max integer,
               total_count bigint, ongoing_count bigint)
language sql stable security definer set search_path = ''
as $$
  with x as (
    select r.*, private.pr_status(r) as st
    from public.public_requests r
    where r.client_id = auth.uid() and private.my_role() = 'cliente'
  )
  select x.id, x.ref, x.type_code, t.name, x.district, d.label, x.st, x.published_at, x.open_until,
         x.cancelled_at,
         case x.st when 'cancelado' then x.cancelled_at when 'sem_ofertas' then x.open_until end,
         private.pr_offers_count(x.id), (select l.max_offers from private.public_request_limits() l),
         count(*) over (), count(*) filter (where private.pr_is_ongoing(x.st)) over ()
  from x
  join public.insurance_types t on t.code = x.type_code
  left join public.public_request_options d on d.list_code = 'district' and d.value = x.district
  order by x.published_at desc, x.id
  limit least(greatest(coalesce(p_limit, 25), 1), 200)
  offset greatest(coalesce(p_offset, 0), 0);
$$;

create or replace function public.get_my_public_request(p_public_request_id uuid)
returns table (public_request_id uuid, ref text, type_code text, type_name text, district text,
               district_label text, status text, published_at timestamptz, open_until timestamptz,
               cancelled_at timestamptz, closed_at timestamptz, offers_count integer, offers_max integer,
               consent_version text, summary jsonb)
language sql stable security definer set search_path = ''
as $$
  with x as (
    select r.*, private.pr_status(r) as st
    from public.public_requests r
    where r.id = p_public_request_id and r.client_id = auth.uid() and private.my_role() = 'cliente'
  )
  select x.id, x.ref, x.type_code, t.name, x.district, d.label, x.st, x.published_at, x.open_until,
         x.cancelled_at,
         case x.st when 'cancelado' then x.cancelled_at when 'sem_ofertas' then x.open_until end,
         private.pr_offers_count(x.id), (select l.max_offers from private.public_request_limits() l),
         x.consent_version,
         (select coalesce(jsonb_agg(e.e || jsonb_build_object(
                    'simplified', s.e is not null,
                    'original_label', s.e ->> 'original_label') order by e.ord), '[]')
          from jsonb_array_elements(x.summary) with ordinality as e(e, ord)
          left join lateral (select se as e from jsonb_array_elements(x.simplified) se
                             where se ->> 'key' = e.e ->> 'key' limit 1) s on true)
  from x
  join public.insurance_types t on t.code = x.type_code
  left join public.public_request_options d on d.list_code = 'district' and d.value = x.district;
$$;

-- 8.6 Cliente: limites e uso (a app avisa antes; o servidor revalida)
create or replace function public.public_request_quota()
returns table (type_code text, type_name text, max_open_per_type integer, open_count integer,
               max_per_30d integer, count_30d integer, retry_at timestamptz, can_publish boolean,
               email_confirmed boolean)
language sql stable security definer set search_path = ''
as $$
  select t.code, t.name, l.max_open_per_type, u.open_count, l.max_per_30d, u.count_30d,
         case when u.count_30d >= l.max_per_30d or u.open_count >= l.max_open_per_type then
           greatest(case when u.count_30d >= l.max_per_30d then u.retry_30d end,
                    case when u.open_count >= l.max_open_per_type then u.open_retry_at end)
         end,
         u.count_30d < l.max_per_30d and u.open_count < l.max_open_per_type and ec.ok,
         ec.ok
  from public.insurance_types t
  cross join private.public_request_limits() l
  cross join lateral private.pr_client_usage(auth.uid(), t.code) u
  cross join (select exists (select 1 from auth.users au
                             where au.id = auth.uid() and au.email_confirmed_at is not null) as ok) ec
  where auth.uid() is not null and private.my_role() = 'cliente'
    and t.active and t.public_request
  order by t.sort_order;
$$;

-- 8.7 Mediador: adesão
create or replace function public.get_office_public_settings()
returns table (office_id uuid, enabled boolean, suspended boolean, office_district text,
               office_district_label text, asf_number text, type_codes text[], districts text[],
               terms_version text, terms_current_version text, terms_outdated boolean,
               enabled_at timestamptz, updated_at timestamptz)
language sql stable security definer set search_path = ''
as $$
  select s.* from private.pr_settings_row(private.my_office_id()) s
  where private.my_role() = 'mediador' and private.my_office_id() is not null;
$$;

create or replace function public.save_office_public_settings(
  p_office_district text,
  p_asf_number text,
  p_type_codes text[],
  p_districts text[],
  p_terms_version text default null
)
returns table (office_id uuid, enabled boolean, suspended boolean, office_district text,
               office_district_label text, asf_number text, type_codes text[], districts text[],
               terms_version text, terms_current_version text, terms_outdated boolean,
               enabled_at timestamptz, updated_at timestamptz)
language plpgsql volatile security definer set search_path = ''
as $$
#variable_conflict use_column
declare
  v_uid     uuid := auth.uid();
  v_office  uuid;
  v_old     public.public_request_office_settings;
  v_has     boolean;
  v_asf     text;
  v_types   text[];
  v_dists   text[];
  v_terms   text := private.pr_text_version('termos_escritorio');
  v_accept  boolean;
begin
  if v_uid is null or private.my_role() is distinct from 'mediador' then
    raise exception 'not_authorized' using errcode = '42501';
  end if;
  v_office := private.my_office_id();
  if v_office is null then
    raise exception 'not_authorized' using errcode = '42501';
  end if;

  select * into v_old from public.public_request_office_settings s where s.office_id = v_office for update;
  v_has := found;
  if v_has and v_old.suspended_at is not null then
    raise exception 'office_suspended' using errcode = '42501';
  end if;

  if not exists (select 1 from public.public_request_options o
                 where o.list_code = 'district' and o.value = p_office_district and o.active) then
    raise exception 'invalid_input' using errcode = '22023', detail = 'office_district';
  end if;
  v_asf := regexp_replace(coalesce(p_asf_number, ''), '\s', '', 'g');
  if v_asf !~ '^[0-9]{9}$' then
    raise exception 'invalid_asf_number' using errcode = '22023';
  end if;
  if p_type_codes is null or cardinality(p_type_codes) < 1
     or array_position(p_type_codes, null) is not null
     or (select count(distinct x) from unnest(p_type_codes) x) <> cardinality(p_type_codes)
     or exists (select 1 from unnest(p_type_codes) x
                where not exists (select 1 from public.insurance_types t
                                  where t.code = x and t.active and t.public_request)) then
    raise exception 'invalid_input' using errcode = '22023', detail = 'types';
  end if;
  if p_districts is null or cardinality(p_districts) < 1 or cardinality(p_districts) > 20
     or array_position(p_districts, null) is not null
     or (select count(distinct x) from unnest(p_districts) x) <> cardinality(p_districts)
     or exists (select 1 from unnest(p_districts) x
                where not exists (select 1 from public.public_request_options o
                                  where o.list_code = 'district' and o.value = x and o.active)) then
    raise exception 'invalid_input' using errcode = '22023', detail = 'districts';
  end if;

  -- Termos: aceitar a versão em vigor ao ligar e quando a aceite já não é a em vigor
  if p_terms_version is not null and p_terms_version is distinct from v_terms then
    raise exception 'terms_outdated' using errcode = '23514';
  end if;
  v_accept := p_terms_version is not null;
  if (not v_has or not v_old.enabled or v_old.terms_version is distinct from v_terms) and not v_accept then
    raise exception 'terms_outdated' using errcode = '23514';
  end if;

  select array_agg(t.code order by t.sort_order) into v_types
  from public.insurance_types t where t.code = any (p_type_codes);
  select array_agg(o.value order by o.position) into v_dists
  from public.public_request_options o where o.list_code = 'district' and o.value = any (p_districts);

  if not v_has then
    insert into public.public_request_office_settings
      (office_id, enabled, office_district, asf_number, type_codes, districts, terms_version,
       terms_accepted_at, terms_accepted_by, enabled_at, updated_at, updated_by)
    values (v_office, true, p_office_district, v_asf, v_types, v_dists, v_terms,
            now(), v_uid, now(), now(), v_uid);
    insert into public.public_request_audit (action, office_id, actor_id) values ('office_enabled', v_office, v_uid);
  elsif not v_old.enabled
        or (v_old.office_district, v_old.asf_number, v_old.type_codes, v_old.districts, v_old.terms_version)
           is distinct from (p_office_district, v_asf, v_types, v_dists, v_terms) then
    update public.public_request_office_settings s
       set enabled = true,
           office_district = p_office_district,
           asf_number = v_asf,
           type_codes = v_types,
           districts = v_dists,
           terms_version = case when v_accept then v_terms else s.terms_version end,
           terms_accepted_at = case when v_accept then now() else s.terms_accepted_at end,
           terms_accepted_by = case when v_accept then v_uid else s.terms_accepted_by end,
           enabled_at = case when s.enabled then s.enabled_at else now() end,
           updated_at = now(),
           updated_by = v_uid
     where s.office_id = v_office;
    insert into public.public_request_audit (action, office_id, actor_id)
    values (case when v_old.enabled then 'office_updated' else 'office_enabled' end, v_office, v_uid);
  end if;

  return query select * from private.pr_settings_row(v_office);
end;
$$;

create or replace function public.disable_office_public_requests()
returns table (office_id uuid, enabled boolean, suspended boolean, office_district text,
               office_district_label text, asf_number text, type_codes text[], districts text[],
               terms_version text, terms_current_version text, terms_outdated boolean,
               enabled_at timestamptz, updated_at timestamptz)
language plpgsql volatile security definer set search_path = ''
as $$
#variable_conflict use_column
declare
  v_uid     uuid := auth.uid();
  v_office  uuid;
begin
  if v_uid is null or private.my_role() is distinct from 'mediador' then
    raise exception 'not_authorized' using errcode = '42501';
  end if;
  v_office := private.my_office_id();
  if v_office is null then
    raise exception 'not_authorized' using errcode = '42501';
  end if;
  update public.public_request_office_settings s
     set enabled = false, enabled_at = null, updated_at = now(), updated_by = v_uid
   where s.office_id = v_office and s.enabled;
  if found then
    insert into public.public_request_audit (action, office_id, actor_id) values ('office_disabled', v_office, v_uid);
  end if;
  return query select * from private.pr_settings_row(v_office);
end;
$$;

-- 8.8 Mediador: contagem, lista e resumo
create or replace function public.office_public_request_count()
returns bigint
language sql stable security definer set search_path = ''
as $$
  select count(*) from public.public_requests r
  where private.my_role() = 'mediador'
    and r.cancelled_at is null
    and private.pr_office_sees(private.my_office_id(), r);
$$;

create or replace function public.list_public_requests(
  p_type_code text default null,
  p_district text default null,
  p_limit integer default 25,
  p_offset integer default 0
)
returns table (outcome text, public_request_id uuid, ref text, type_code text, type_name text,
               district text, district_label text, summary jsonb, published_days_ago integer,
               offers_count integer, offers_max integer, offers_until date, total_count bigint,
               retry_at timestamptz)
language plpgsql volatile security definer set search_path = ''
as $$
#variable_conflict use_column
declare
  v_office  uuid;
  v_ids     uuid[];
  v_total   bigint;
  v_retry   timestamptz;
  v_page    integer;
begin
  if auth.uid() is null or private.my_role() is distinct from 'mediador' then
    return;
  end if;
  v_office := private.my_office_id();
  if v_office is null then
    return;
  end if;
  select l.page_max into v_page from private.public_request_limits() l;

  select array_agg(x.id order by x.published_at desc, x.id), max(x.total)
    into v_ids, v_total
  from (
    select r.id, r.published_at, count(*) over () as total
    from public.public_requests r
    where r.cancelled_at is null
      and (p_type_code is null or r.type_code = p_type_code)
      and (p_district is null or r.district = p_district)
      and private.pr_office_sees(v_office, r)
    order by r.published_at desc, r.id
    limit least(greatest(coalesce(p_limit, 25), 1), v_page)
    offset greatest(coalesce(p_offset, 0), 0)
  ) x;
  if v_ids is null then
    return;
  end if;

  v_retry := private.pr_take_reads(v_office, v_ids);
  if v_retry is not null then
    outcome := 'read_limit';
    retry_at := v_retry;
    return next;
    return;
  end if;

  return query
    select 'ok'::text, m.public_request_id, m.ref, m.type_code, m.type_name, m.district, m.district_label,
           m.summary, m.published_days_ago, m.offers_count, m.offers_max, m.offers_until, v_total,
           null::timestamptz
    from private.pr_mediator_rows(v_ids) m
    order by m.sort_key desc, m.public_request_id;
end;
$$;

create or replace function public.get_public_request_summary(p_public_request_id uuid)
returns table (outcome text, public_request_id uuid, ref text, type_code text, type_name text,
               district text, district_label text, summary jsonb, published_days_ago integer,
               offers_count integer, offers_max integer, offers_until date, retry_at timestamptz)
language plpgsql volatile security definer set search_path = ''
as $$
#variable_conflict use_column
declare
  v_office  uuid;
  v_retry   timestamptz;
begin
  if auth.uid() is null or private.my_role() is distinct from 'mediador' then
    return;
  end if;
  v_office := private.my_office_id();
  if v_office is null
     or not exists (select 1 from public.public_requests r
                    where r.id = p_public_request_id and private.pr_office_sees(v_office, r)) then
    return;
  end if;

  v_retry := private.pr_take_reads(v_office, array[p_public_request_id]);
  if v_retry is not null then
    outcome := 'read_limit';
    retry_at := v_retry;
    return next;
    return;
  end if;

  return query
    select 'ok'::text, m.public_request_id, m.ref, m.type_code, m.type_name, m.district, m.district_label,
           m.summary, m.published_days_ago, m.offers_count, m.offers_max, m.offers_until, null::timestamptz
    from private.pr_mediator_rows(array[p_public_request_id]) m;
end;
$$;

-- -----------------------------------------------------------------------------
-- 9. Execução: nada para public/anon; authenticated nas RPCs
-- -----------------------------------------------------------------------------
revoke execute on function
  public.get_public_request_catalog(),
  public.public_request_districts(),
  public.get_public_request_texts(),
  public.preview_public_request(text, jsonb),
  public.publish_public_request(uuid, text, jsonb, text),
  public.cancel_public_request(uuid),
  public.list_my_public_requests(integer, integer),
  public.get_my_public_request(uuid),
  public.public_request_quota(),
  public.get_office_public_settings(),
  public.save_office_public_settings(text, text, text[], text[], text),
  public.disable_office_public_requests(),
  public.office_public_request_count(),
  public.list_public_requests(text, text, integer, integer),
  public.get_public_request_summary(uuid)
  from public, anon;
grant execute on function
  public.get_public_request_catalog(),
  public.public_request_districts(),
  public.get_public_request_texts(),
  public.preview_public_request(text, jsonb),
  public.publish_public_request(uuid, text, jsonb, text),
  public.cancel_public_request(uuid),
  public.list_my_public_requests(integer, integer),
  public.get_my_public_request(uuid),
  public.public_request_quota(),
  public.get_office_public_settings(),
  public.save_office_public_settings(text, text, text[], text[], text),
  public.disable_office_public_requests(),
  public.office_public_request_count(),
  public.list_public_requests(text, text, integer, integer),
  public.get_public_request_summary(uuid)
  to authenticated;

revoke execute on function public.trg_public_requests_guard() from public, anon, authenticated;

commit;
