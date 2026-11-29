-- =============================================================================
-- Migração 20261129120000_003_responses
-- Objetivo : feature 003 O cliente responde ao pedido. Arquivo de ficheiros do
--            cliente (client_files), ligação ficheiro-item por referência
--            (request_files), respostas a itens Dado (request_item_answers),
--            envio do pedido (request_submissions, etapa 1 -> 2), bucket
--            privado `request-files` com políticas em storage.objects alinhadas
--            com a concessão ativa, notificação ao mediador (sino), limites de
--            tipo/tamanho/contagem/quota validados no servidor, auditoria de
--            envio e de apagar documento, sugestões do arquivo, métrica de
--            armazenamento para o admin.
-- Data     : 2026-11-29
-- Estado   : NÃO APLICADA (o lead aplica pela API de gestão depois de mostrar o
--            resumo ao Henrique; atualizar esta linha depois de aplicar).
--            Aplicar DEPOIS da 001, 001b a 001e e 002.
-- Spec     : docs/features/003-responde-pedido/02-spec.md (US 1 a 7)
-- Design   : docs/features/003-responde-pedido/03-design.md (estados)
-- Testes   : supabase/tests/003_isolation_matrix.sql (DO único, termina em erro
--            propositado = ROLLBACK)
--
-- =============================================================================
-- CONTRATO (para o flutter-dev)
-- =============================================================================
-- Regras gerais (iguais à 002)
--  * Sessão obrigatória (authenticated); anon sem EXECUTE.
--  * Identidade SEMPRE de auth.uid(). Nenhuma RPC recebe o id do utilizador.
--  * Erros: a app decide pelo `message` do PostgrestException (código estável
--    em inglês, lista abaixo); `details` traz contexto quando indicado. Nunca
--    mostrar `message` ao utilizador.
--  * Leituras sem acesso = 0 linhas (não revela existência).
--
-- ---- Storage ----------------------------------------------------------------
-- Bucket `request-files`: PRIVADO (sem URL pública), máx. 10 MiB por objeto
-- (10485760 bytes), tipos application/pdf, image/jpeg, image/png. A Storage API
-- recusa o resto antes de gravar.
-- Caminho do objeto: "<auth.uid()>/<uuid v4 gerado pela app>.<pdf|jpg|png>"
-- (minúsculas; só identificadores, NUNCA o nome do ficheiro). O nome original
-- vai só para a base de dados (attach_new_file).
-- Fluxo de carregar (2.10):
--   1. app comprime (imagens) e faz storage.from('request-files')
--      .uploadBinary(path, bytes, FileOptions(contentType: ..., upsert: false))
--      (upsert TEM de ser false: não há política de UPDATE, substituir = novo
--      objeto).
--   2. app chama attach_new_file(...). Só a resposta desta RPC dá "Carregado".
--   3. se o passo 2 falhar com um erro de limite, a app apaga o objeto
--      (storage.remove([path])); o objeto não registado é apagável pelo dono.
-- Ler (cliente: os seus; mediador: só ficheiros enviados ao seu escritório com
-- concessão ativa): storage.from('request-files').createSignedUrl(path, 60).
-- A duração de 60 s é passada pela app (ver DECISÕES no 04-plan.md).
-- Apagar objeto: storage.remove([path]) só depois de remove_request_file /
-- delete_my_file devolverem o path (ficheiro registado e vivo não é apagável
-- diretamente). my_pending_file_deletions() lista o que ficou por apagar.
-- Limites (também devolvidos por my_storage_usage):
--   10 MiB por ficheiro; 5 ficheiros por item (e 5 nas condições
--   particulares); 50 MiB por pedido (52428800, soma dos ficheiros distintos
--   ligados ao pedido); 200 MiB por cliente (209715200, soma do arquivo vivo);
--   máx. 10 objetos carregados e ainda não registados por cliente.
--
-- ---- Estados (strings estáveis) --------------------------------------------
-- state de um item: 'por_responder' | 'respondido' | 'coberto' (Documento
--   coberto pelas condições particulares) | 'removido_pelo_cliente' (pedido
--   enviado cujo(s) ficheiro(s) o cliente apagou do arquivo).
-- row_kind: 'item' | 'condicoes' (linha das condições particulares, sem
--   request_item_id, só quando o pedido as permite).
--
-- ---- Cliente: responder (só etapa 1, só com concessão ativa) ---------------
-- save_item_answer(p_request_item_id uuid, p_text text)
--   Item Dado. Texto livre, máx. 1000 caracteres (char_length). Só espaços ou
--   vazio = apaga a resposta (volta a 'por_responder'). Guarda o texto tal
--   como vem (sem aparar), para o campo não "saltar" ao gravar.
--   -> (request_item_id uuid, answered boolean, updated_at timestamptz|null)
--   Erros: request_not_found P0002 (não é seu / não existe / quem chama não é
--          cliente) · request_locked P0001 (etapa >= 2: já enviado) ·
--          access_withdrawn 42501 (escritório sem concessão ativa) ·
--          item_not_found P0002 · wrong_item_kind 22023 (não é Dado) ·
--          text_too_long 22001 (details = '1000')
--
-- attach_new_file(p_request_id uuid, p_request_item_id uuid,
--                 p_object_name text, p_original_name text)
--   Regista o objeto já carregado no arquivo e liga-o ao item.
--   p_request_item_id null = ficheiro das condições particulares do pedido.
--   O tipo e o tamanho vêm dos metadados do Storage (não da app). Nome
--   original: limpo de caracteres de controlo e / \, máx. 255; vazio passa a
--   "documento.<ext>". Repetir a chamada com o mesmo objeto devolve a mesma
--   ligação (sem duplicados, 2.10).
--   -> (link_id uuid, file_id uuid, original_name text, mime_type text,
--       size_bytes bigint, added_at timestamptz, from_archive boolean,
--       slot_file_count integer, request_bytes bigint, client_bytes bigint)
--   Erros: os de save_item_answer (exceto text_too_long/wrong_item_kind que
--          aqui é "não é Documento") e:
--          policy_conditions_not_allowed 22023 (null sem condições ativas) ·
--          file_not_found P0002 (objeto inexistente, de outro, caminho
--            inválido, upload por terminar, ou já apagado) ·
--          invalid_file_type 22023 (tipo do Storage não é PDF/JPEG/PNG ou não
--            bate com a extensão) ·
--          file_too_large 22023 (details = '10485760') ·
--          too_many_files P0001 (details = '5') ·
--          request_quota_exceeded P0001 (details = '52428800') ·
--          client_quota_exceeded P0001 (details = '209715200')
--
-- attach_archive_file(p_request_id uuid, p_request_item_id uuid, p_file_id uuid)
--   "Usar este documento" (4.1): liga um ficheiro do arquivo sem copiar
--   (0 bytes novos). Mesmo retorno e erros de attach_new_file (sem os de tipo
--   e tamanho; conta para os 50 MiB do pedido).
--
-- remove_request_file(p_link_id uuid)
--   "Remover" na etapa 1 (sem diálogo). Desliga o ficheiro do item; se já não
--   estiver ligado a mais nada, apaga-o do arquivo e devolve o caminho para a
--   app apagar o objeto (2.11).
--   -> (link_id uuid, file_deleted boolean, delete_object_path text|null)
--   Erros: link_not_found P0002 · request_locked · access_withdrawn
--
-- delete_my_file(p_file_id uuid)
--   "Apagar do dossiê" (4.3), em qualquer etapa e mesmo com acesso retirado
--   (RGPD). Pedidos na etapa 1: a ligação sai. Pedidos enviados: a ligação
--   fica marcada (removed_at) e o mediador vê "Removido pelo cliente";
--   auditoria 'file_removed' por pedido enviado. O nome original é apagado.
--   -> (file_id uuid, delete_object_path text, sent_request_count integer,
--       draft_request_count integer)
--   Erros: file_not_found P0002
--
-- get_file_usage(p_file_id uuid)   ("Está usado em", no diálogo de apagar)
--   -> setof (request_id uuid, type_name text, office_name text, stage smallint,
--             documents_sent_at timestamptz|null)
--
-- list_archive_suggestions(p_request_id uuid)   (4.1)
--   Para cada item Documento DE CATÁLOGO ainda sem ficheiros (pedido na etapa
--   1), o documento mais recente do arquivo do mesmo género (doc_key: CC,
--   carta de condução, DUA, caderneta predial, livro do animal, dados da
--   empresa, apólice em vigor). Itens livres e documentos de saúde: nunca.
--   -> setof (request_item_id uuid, file_id uuid, original_name text,
--             mime_type text, size_bytes bigint, uploaded_at timestamptz,
--             source_item_label text|null, source_type_name text|null,
--             source_sent_at timestamptz|null)
--
-- submit_request(p_request_id uuid)   ("Enviar ao escritório", 5.2 a 5.5)
--   Revalida tudo e passa a etapa 2 atomicamente (lock do pedido: duplo
--   clique não envia duas vezes). Itens Documento cobertos pelas condições
--   particulares não seguem (os ficheiros ficam no arquivo). Cria 1
--   notificação por mediador do escritório, auditoria 'submitted' e a métrica.
--   -> (request_id uuid, stage smallint, documents_sent_at timestamptz,
--       file_count integer, byte_count bigint, notified_count integer)
--   Erros: request_not_found · access_withdrawn (copy "O pedido não foi
--          enviado: o escritório ... já não tem acesso") ·
--          already_submitted P0001 (details = documents_sent_at ISO 8601; a
--            app mostra "Este pedido já foi enviado a ...") ·
--          incomplete P0001 (details = ids dos itens em falta, por ordem,
--            separados por vírgula) ·
--          file_missing P0001 (details = ids dos itens, ou 'condicoes', cujo
--            objeto já não existe no Storage)
--
-- ---- Cliente e mediador: ler ----------------------------------------------
-- get_request_responses(p_request_id uuid)
--   Cliente: sempre o seu pedido, com rascunhos. Mediador: SÓ etapa >= 2 e
--   concessão ativa (etapa 1 = 0 linhas; usar get_requests_progress).
--   -> setof (row_kind text, request_item_id uuid|null, position smallint,
--             kind text, label text|null, state text, text_value text|null,
--             text_updated_at timestamptz|null, files jsonb)
--   files = [{link_id, file_id, name, mime_type, size_bytes, added_at,
--             from_archive, storage_path, sent, removed_at}] por added_at.
--     Mediador: só os ficheiros enviados. Removido pelo cliente: name,
--     mime_type, size_bytes e storage_path a null, removed_at preenchido.
--     Cliente: inclui ficheiros de itens cobertos (sent=false; a app esconde).
--
-- get_requests_progress(p_request_ids uuid[])   (máx. 200 ids)
--   "n de N", barras, "Os meus pedidos", "Ainda não enviado" do mediador.
--   -> setof (request_id uuid, stage smallint, documents_sent_at timestamptz|null,
--             item_count integer, required_count integer,
--             answered_count integer, covered boolean,
--             file_count integer|null, byte_count bigint|null)
--   required_count exclui os Documentos cobertos (1.2). Mediador na etapa 1:
--   file_count e byte_count a null (só o progresso, 6.5).
--
-- my_storage_usage()
--   -> (used_bytes bigint, file_count integer, client_limit_bytes bigint,
--       request_limit_bytes bigint, file_limit_bytes bigint,
--       files_per_item integer)
--
-- my_pending_file_deletions()
--   Objetos do próprio que devem ser apagados (ficheiros apagados/removidos
--   cujo objeto ficou, e uploads não registados há mais de 1 hora). A app
--   chama storage.remove(paths) ao abrir o pedido, sem uploads em curso.
--   -> setof (storage_path text)
--
-- ---- Mediador ---------------------------------------------------------------
-- Sino: list_my_notifications / my_unread_notification_count /
-- set_notification_read da 002, sem mudanças. Nova kind 'pedido_enviado',
-- title "{cliente} enviou o pedido de {tipo}", body null,
-- object_type 'request', object_id = pedido (abrir com get_request).
-- Etiqueta "Documentos enviados" (6.2): office_requests_summary.max_open_stage
-- = 2 (002, sem mudanças).
--
-- ---- Admin ------------------------------------------------------------------
-- admin_storage_counts()   (só agregados, sem dados pessoais)
--   -> (file_count bigint, byte_count bigint, submitted_count bigint,
--       submitted_file_count bigint, submitted_byte_count bigint)
--   Outros papéis: 0 linhas. O admin não lê objetos nem respostas.
--
-- =============================================================================
-- Notas de desenho
-- =============================================================================
--  * Validada a 29/11 num Postgres 16 local descartável (stub de auth e de
--    storage com protect_delete, ACL por defeito igual ao do projeto): 001 a
--    002 + esta aplicadas, esta duas vezes sem erro; 003_isolation_matrix
--    44 PASS / 0 FAIL; 001 66 PASS / 1 RISCO (o de sempre), 001de 15, 002 35,
--    002b 13 PASS. NÃO foi aplicada nem testada no projeto Supabase.
--  * Estado real lido ao vivo a 29/11 (só leitura): 002 aplicada, nenhum
--    bucket, nenhuma política em storage. storage.objects tem o trigger
--    protect_delete: apagar linhas por SQL é recusado; o objeto só se apaga
--    pela Storage API. Por isso as RPCs marcam na base de dados e devolvem o
--    caminho; quem apaga o objeto é a app (política de DELETE só para objetos
--    não registados ou já apagados no arquivo).
--  * storage.objects pertence a supabase_storage_admin. Criar políticas como
--    postgres é o caminho documentado do Supabase; se o projeto o recusar
--    ("must be owner"), a migração inteira falha (BEGIN/COMMIT) e nada muda.
--  * Idempotente e numa só transação. Nada destrutivo: acrescenta a coluna
--    doc_key ao catálogo (preenchida só onde está null) e alarga o CHECK de
--    request_audit.action ('created' + 'submitted', 'file_removed').
--  * Escrita só por RPC SECURITY DEFINER; as tabelas novas só dão SELECT a
--    authenticated, com RLS. Triggers garantem as regras também para o
--    service role: respostas e ligações só mudam na etapa 1; ligações
--    enviadas não se apagam; envios e auditoria imutáveis.
--  * Visibilidade do mediador = destino é o seu escritório E concessão ATIVA
--    E pedido enviado (etapa >= 2) E ligação marcada como enviada (sent_at).
--    Avaliada em cada consulta, como na 002. Rascunhos nunca.
--  * Reutilizar do arquivo = nova linha em request_files para o mesmo
--    client_files (0 bytes novos no Storage, 4.4).
--  * Cobertura pelas condições particulares: na etapa 1 calcula-se ao vivo
--    (há ficheiro na linha 'condicoes'); no envio fica congelada em
--    request_submissions.used_policy_conditions.
--  * Ficheiro apagado = linha "lápide" (deleted_at, sem nome original); fica
--    para a ligação "Removido pelo cliente" e para a métrica.
--  * O tipo real do ficheiro (bytes mágicos) não é verificado: conta o
--    content-type do upload, limitado pelo bucket (fora de âmbito: antivírus).
-- =============================================================================

begin;

-- -----------------------------------------------------------------------------
-- 1. Catálogo: género do documento para as sugestões do arquivo (4.1)
-- -----------------------------------------------------------------------------
alter table public.insurance_type_items add column if not exists doc_key text;
do $$
begin
  if not exists (select 1 from pg_constraint
                 where conrelid = 'public.insurance_type_items'::regclass
                   and conname = 'insurance_type_items_doc_key_check') then
    alter table public.insurance_type_items
      add constraint insurance_type_items_doc_key_check
      check (doc_key is null or (kind = 'D' and doc_key ~ '^[a-z][a-z0-9_]{1,49}$'));
  end if;
end;
$$;
comment on column public.insurance_type_items.doc_key is
  'Género do documento (003): itens com o mesmo doc_key sugerem o mesmo ficheiro do arquivo. null = sem sugestão (ex.: documentos de saúde, plantas, orçamentos).';

update public.insurance_type_items set doc_key = case label
    when 'Cartão de Cidadão (NIF, nome completo, data de nascimento)' then 'cartao_cidadao'
    when 'Dados do tomador (Cartão de Cidadão)' then 'cartao_cidadao'
    when 'Dados do tomador (CC para trabalhadores independentes)' then 'cartao_cidadao'
    when 'Dados do tomador (CC para particulares)' then 'cartao_cidadao'
    when 'Carta de condução' then 'carta_conducao'
    when 'Documento Único Automóvel (DUA / livrete)' then 'dua'
    when 'Caderneta predial do imóvel' then 'caderneta_predial'
    when 'Dados do tomador (empresa)' then 'tomador_empresa'
    when 'Apólice em vigor' then 'apolice_em_vigor'
    when 'Livro do animal e micro-chip' then 'livro_animal'
  end
where kind = 'D' and doc_key is null
  and label in ('Cartão de Cidadão (NIF, nome completo, data de nascimento)',
                'Dados do tomador (Cartão de Cidadão)',
                'Dados do tomador (CC para trabalhadores independentes)',
                'Dados do tomador (CC para particulares)',
                'Carta de condução', 'Documento Único Automóvel (DUA / livrete)',
                'Caderneta predial do imóvel', 'Dados do tomador (empresa)',
                'Apólice em vigor', 'Livro do animal e micro-chip');

-- -----------------------------------------------------------------------------
-- 2. Tabelas
-- -----------------------------------------------------------------------------

-- Arquivo (dossiê) do cliente: um registo por objeto no Storage
create table if not exists public.client_files (
  id              uuid primary key,  -- = uuid do nome do objeto
  client_id       uuid not null references public.profiles (id) on delete restrict,
  storage_path    text not null unique
                  check (storage_path ~ '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}/[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}\.(pdf|jpg|png)$'),
  original_name   text check (original_name is null or (char_length(original_name) between 1 and 255
                                                       and original_name !~ '[[:cntrl:]/\\]')),
  mime_type       text not null check (mime_type in ('application/pdf', 'image/jpeg', 'image/png')),
  size_bytes      bigint not null check (size_bytes between 1 and 10485760),
  doc_key         text check (doc_key is null or doc_key ~ '^[a-z][a-z0-9_]{1,49}$'),
  created_at      timestamptz not null default now(),
  deleted_at      timestamptz,
  deleted_reason  text check (deleted_reason is null or deleted_reason in ('removido', 'apagado_arquivo')),
  check ((deleted_at is null) = (deleted_reason is null)),
  check (deleted_at is not null or original_name is not null),  -- vivo tem nome
  check (deleted_at is null or original_name is null)            -- lápide sem nome (RGPD)
);
create index if not exists client_files_client_idx on public.client_files (client_id, created_at desc);
create index if not exists client_files_doc_key_idx on public.client_files (client_id, doc_key) where deleted_at is null;
comment on table public.client_files is
  'Arquivo do cliente (003). Caminho no Storage só com identificadores; o nome original só aqui. Apagado = lápide sem nome.';

-- Ligação ficheiro -> item do pedido (ou condições particulares), por referência
create table if not exists public.request_files (
  id               uuid primary key default gen_random_uuid(),
  request_id       uuid not null references public.requests (id) on delete restrict,
  request_item_id  uuid references public.request_items (id) on delete restrict,
  target           text not null check (target in ('item', 'condicoes')),
  file_id          uuid not null references public.client_files (id) on delete restrict,
  from_archive     boolean not null default false,
  created_at       timestamptz not null default now(),
  sent_at          timestamptz,  -- marcado no envio: segue para o escritório
  removed_at       timestamptz,  -- ficheiro apagado do arquivo depois de enviado
  check ((target = 'item') = (request_item_id is not null)),
  unique nulls not distinct (request_id, request_item_id, file_id)
);
create index if not exists request_files_request_idx on public.request_files (request_id);
create index if not exists request_files_item_idx on public.request_files (request_item_id);
create index if not exists request_files_file_idx on public.request_files (file_id);

-- Resposta a um item Dado (texto livre). Sem linha = por responder.
create table if not exists public.request_item_answers (
  request_item_id  uuid primary key references public.request_items (id) on delete restrict,
  request_id       uuid not null references public.requests (id) on delete restrict,
  text_value       text not null check (char_length(text_value) between 1 and 1000 and btrim(text_value) <> ''),
  created_at       timestamptz not null default now(),
  updated_at       timestamptz not null default now()
);
create index if not exists request_item_answers_request_idx on public.request_item_answers (request_id);

-- Envio do pedido (1 por pedido): métrica sem conteúdo (5.5) e cobertura congelada
create table if not exists public.request_submissions (
  request_id              uuid primary key references public.requests (id) on delete restrict,
  office_id               uuid not null references public.offices (id) on delete restrict,
  submitted_by            uuid,
  submitted_at            timestamptz not null default now(),
  used_policy_conditions  boolean not null,
  document_count          integer not null check (document_count >= 0),
  data_count              integer not null check (data_count >= 0),
  file_count              integer not null check (file_count >= 0),
  byte_count              bigint not null check (byte_count >= 0)
);

-- Auditoria: novas ações (alargar o CHECK da 002; não destrutivo)
alter table public.request_audit drop constraint if exists request_audit_action_check;
alter table public.request_audit add constraint request_audit_action_check
  check (action in ('created', 'submitted', 'file_removed'));

-- -----------------------------------------------------------------------------
-- 3. Bucket privado (UE: o projeto está em eu-west-1)
-- -----------------------------------------------------------------------------
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('request-files', 'request-files', false, 10485760,
        array['application/pdf', 'image/jpeg', 'image/png'])
on conflict (id) do update
  set public = false,
      file_size_limit = excluded.file_size_limit,
      allowed_mime_types = excluded.allowed_mime_types;

-- -----------------------------------------------------------------------------
-- 4. Auxiliares em private
-- -----------------------------------------------------------------------------

-- 4.1 Usadas pelas políticas (stable, EXECUTE para authenticated)

-- Pedido enviado e visível ao mediador autenticado
create or replace function private.mediator_sees_submitted_request(p_request uuid)
returns boolean
language sql stable security definer set search_path = ''
as $$
  select exists (select 1 from public.requests q where q.id = p_request and q.stage >= 2)
     and private.mediator_sees_request(p_request);
$$;

-- Ficheiro (metadados) visível ao mediador: ligado e enviado a um pedido visível
create or replace function private.mediator_sees_file(p_file uuid)
returns boolean
language sql stable security definer set search_path = ''
as $$
  select private.my_role() = 'mediador'
     and exists (
       select 1
       from public.client_files f
       join public.request_files l on l.file_id = f.id
       where f.id = p_file
         and f.deleted_at is null
         and l.sent_at is not null
         and l.removed_at is null
         and private.mediator_sees_submitted_request(l.request_id)
     );
$$;

-- Objeto do Storage visível ao mediador (mesma regra, pelo caminho)
create or replace function private.mediator_sees_object(p_name text)
returns boolean
language sql stable security definer set search_path = ''
as $$
  select private.my_role() = 'mediador'
     and exists (
       select 1
       from public.client_files f
       join public.request_files l on l.file_id = f.id
       where f.storage_path = p_name
         and f.deleted_at is null
         and l.sent_at is not null
         and l.removed_at is null
         and private.mediator_sees_submitted_request(l.request_id)
     );
$$;

-- O cliente autenticado pode carregar este objeto? (caminho só com ids, na
-- sua pasta, abaixo da quota, e no máx. 10 objetos ainda não registados)
create or replace function private.client_can_upload(p_name text)
returns boolean
language sql stable security definer set search_path = ''
as $$
  select auth.uid() is not null
     and private.my_role() = 'cliente'
     and p_name ~ ('^' || auth.uid()::text
                   || '/[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}\.(pdf|jpg|png)$')
     and not exists (select 1 from public.client_files f where f.storage_path = p_name)
     and (select coalesce(sum(case when o.metadata ->> 'size' ~ '^[0-9]{1,15}$'
                                   then (o.metadata ->> 'size')::bigint else 0 end), 0)
          from storage.objects o
          where o.bucket_id = 'request-files' and not o.is_delete_marker
            and o.name like auth.uid()::text || '/%') < 209715200
     and (select count(*)
          from storage.objects o
          where o.bucket_id = 'request-files' and not o.is_delete_marker
            and o.name like auth.uid()::text || '/%'
            and not exists (select 1 from public.client_files f
                            where f.storage_path = o.name and f.deleted_at is null)) < 10;
$$;

-- O cliente autenticado pode apagar este objeto? (na sua pasta e NÃO é um
-- ficheiro vivo do arquivo: o vivo apaga-se por remove_request_file/delete_my_file)
create or replace function private.client_can_delete_object(p_name text)
returns boolean
language sql stable security definer set search_path = ''
as $$
  select auth.uid() is not null
     and split_part(p_name, '/', 1) = auth.uid()::text
     and not exists (select 1 from public.client_files f
                     where f.storage_path = p_name and f.deleted_at is null);
$$;

-- 4.2 Usadas só dentro das RPCs (volatile; sem EXECUTE para a app)

-- Bloqueia o pedido para edição pelo cliente titular; devolve o escritório.
create or replace function private.lock_editable_request(p_request uuid)
returns uuid
language plpgsql volatile security definer set search_path = ''
as $$
declare
  v_client uuid;
  v_stage  smallint;
  v_office uuid;
begin
  if auth.uid() is null or private.my_role() is distinct from 'cliente' then
    raise exception 'request_not_found' using errcode = 'P0002';
  end if;
  select q.client_id, q.stage into v_client, v_stage
  from public.requests q where q.id = p_request
  for update;
  if not found or v_client <> auth.uid() then
    raise exception 'request_not_found' using errcode = 'P0002';
  end if;
  if v_stage <> 1 then
    raise exception 'request_locked' using errcode = 'P0001';
  end if;
  select r.office_id into v_office
  from public.request_recipients r where r.request_id = p_request
  order by r.created_at, r.office_id limit 1;
  -- FOR SHARE: uma retirada em simultâneo espera pelo fim desta transação
  perform 1 from public.consent_grants g
  where g.client_id = v_client and g.office_id = v_office and g.status = 'ativa'
  for share;
  if not found then
    raise exception 'access_withdrawn' using errcode = '42501';
  end if;
  return v_office;
end;
$$;

-- Valida o destino (item Documento do pedido, ou condições); devolve doc_key
create or replace function private.check_file_slot(p_request uuid, p_item uuid)
returns text
language plpgsql stable security definer set search_path = ''
as $$
declare
  v_kind    text;
  v_source  text;
  v_doc_key text;
begin
  if p_item is null then
    if not exists (select 1 from public.requests q where q.id = p_request and q.allow_policy_conditions) then
      raise exception 'policy_conditions_not_allowed' using errcode = '22023';
    end if;
    return null;
  end if;
  select i.kind, i.source, ci.doc_key into v_kind, v_source, v_doc_key
  from public.request_items i
  left join public.insurance_type_items ci on ci.id = i.catalog_item_id
  where i.id = p_item and i.request_id = p_request;
  if not found then
    raise exception 'item_not_found' using errcode = 'P0002';
  end if;
  if v_kind <> 'D' then
    raise exception 'wrong_item_kind' using errcode = '22023';
  end if;
  return case when v_source = 'catalogo' then v_doc_key end;
end;
$$;

-- Liga um ficheiro a um destino (idempotente) com os limites de 5 por destino
-- e 50 MiB por pedido
create or replace function private.link_file(p_request uuid, p_item uuid, p_file uuid, p_from_archive boolean)
returns uuid
language plpgsql volatile security definer set search_path = ''
as $$
declare
  v_link  uuid;
  v_n     integer;
  v_bytes bigint;
begin
  select l.id into v_link from public.request_files l
  where l.request_id = p_request and l.request_item_id is not distinct from p_item and l.file_id = p_file;
  if found then
    return v_link;
  end if;

  select count(*) into v_n from public.request_files l
  where l.request_id = p_request and l.request_item_id is not distinct from p_item;
  if v_n >= 5 then
    raise exception 'too_many_files' using errcode = 'P0001', detail = '5';
  end if;

  select coalesce(sum(f.size_bytes), 0) into v_bytes
  from public.client_files f
  where f.deleted_at is null
    and (f.id = p_file
         or f.id in (select l.file_id from public.request_files l where l.request_id = p_request));
  if v_bytes > 52428800 then
    raise exception 'request_quota_exceeded' using errcode = 'P0001', detail = '52428800';
  end if;

  insert into public.request_files (request_id, request_item_id, target, file_id, from_archive)
  values (p_request, p_item, case when p_item is null then 'condicoes' else 'item' end, p_file, p_from_archive)
  returning id into v_link;
  return v_link;
end;
$$;

-- Bytes distintos ligados a um pedido (vivos)
create or replace function private.request_live_bytes(p_request uuid)
returns bigint
language sql stable security definer set search_path = ''
as $$
  select coalesce(sum(f.size_bytes), 0)::bigint
  from public.client_files f
  where f.deleted_at is null
    and f.id in (select l.file_id from public.request_files l where l.request_id = p_request);
$$;

revoke execute on all functions in schema private from public, anon;
grant execute on function
  private.mediator_sees_submitted_request(uuid), private.mediator_sees_file(uuid),
  private.mediator_sees_object(text), private.client_can_upload(text),
  private.client_can_delete_object(text)
  to authenticated;
revoke execute on function
  private.lock_editable_request(uuid), private.check_file_slot(uuid, uuid),
  private.link_file(uuid, uuid, uuid, boolean), private.request_live_bytes(uuid)
  from authenticated;

-- -----------------------------------------------------------------------------
-- 5. Triggers (as regras valem também para o service role)
-- -----------------------------------------------------------------------------

-- 5.1 Arquivo: só se pode passar a lápide (uma vez), apagando o nome
create or replace function public.trg_client_files_before_update()
returns trigger
language plpgsql set search_path = ''
as $$
begin
  if new.id <> old.id or new.client_id <> old.client_id or new.storage_path <> old.storage_path
     or new.mime_type <> old.mime_type or new.size_bytes <> old.size_bytes
     or new.doc_key is distinct from old.doc_key or new.created_at <> old.created_at then
    raise exception 'Campos do ficheiro não alteráveis' using errcode = '42501';
  end if;
  if old.deleted_at is not null then
    raise exception 'Um ficheiro apagado não volta' using errcode = '42501';
  end if;
  if new.original_name is distinct from old.original_name and new.deleted_at is null then
    raise exception 'O nome do ficheiro não se altera' using errcode = '42501';
  end if;
  return new;
end;
$$;
drop trigger if exists client_files_before_update on public.client_files;
create trigger client_files_before_update
  before update on public.client_files
  for each row execute function public.trg_client_files_before_update();

-- 5.2 Ligações: criar e apagar só com o pedido na etapa 1; depois só se
--     carimbam sent_at (envio) e removed_at (apagado do arquivo), uma vez.
create or replace function public.trg_request_files_guard()
returns trigger
language plpgsql set search_path = ''
as $$
declare
  v_stage smallint;
begin
  if tg_op = 'INSERT' then
    select q.stage into v_stage from public.requests q where q.id = new.request_id;
    if v_stage is distinct from 1 then
      raise exception 'O pedido já foi enviado' using errcode = '42501';
    end if;
    if new.request_item_id is not null and not exists (
         select 1 from public.request_items i
         where i.id = new.request_item_id and i.request_id = new.request_id and i.kind = 'D') then
      raise exception 'Item inválido para ficheiros' using errcode = '42501';
    end if;
    if not exists (select 1 from public.client_files f join public.requests q on q.client_id = f.client_id
                   where f.id = new.file_id and q.id = new.request_id and f.deleted_at is null) then
      raise exception 'O ficheiro não é do titular do pedido' using errcode = '42501';
    end if;
    new.created_at := now();
    new.sent_at := null;
    new.removed_at := null;
    return new;
  elsif tg_op = 'UPDATE' then
    if new.id <> old.id or new.request_id <> old.request_id
       or new.request_item_id is distinct from old.request_item_id or new.target <> old.target
       or new.file_id <> old.file_id or new.from_archive <> old.from_archive
       or new.created_at <> old.created_at
       or (old.sent_at is not null and new.sent_at is distinct from old.sent_at)
       or (old.removed_at is not null and new.removed_at is distinct from old.removed_at)
       or (new.removed_at is null and old.removed_at is not null) then
      raise exception 'Ligação de ficheiro não alterável' using errcode = '42501';
    end if;
    return new;
  else
    select q.stage into v_stage from public.requests q where q.id = old.request_id;
    if v_stage is distinct from 1 then
      raise exception 'Ficheiros de um pedido enviado não se desligam' using errcode = '42501';
    end if;
    return old;
  end if;
end;
$$;
drop trigger if exists request_files_guard on public.request_files;
create trigger request_files_guard
  before insert or update or delete on public.request_files
  for each row execute function public.trg_request_files_guard();

-- 5.3 Respostas: só na etapa 1 e só em itens Dado do próprio pedido
create or replace function public.trg_request_item_answers_guard()
returns trigger
language plpgsql set search_path = ''
as $$
declare
  v_stage smallint;
begin
  select q.stage into v_stage from public.requests q
  where q.id = case when tg_op = 'DELETE' then old.request_id else new.request_id end;
  if v_stage is distinct from 1 then
    raise exception 'As respostas de um pedido enviado não se alteram' using errcode = '42501';
  end if;
  if tg_op = 'DELETE' then
    return old;
  end if;
  if tg_op = 'UPDATE' and (new.request_item_id <> old.request_item_id or new.request_id <> old.request_id
                           or new.created_at <> old.created_at) then
    raise exception 'Resposta não alterável' using errcode = '42501';
  end if;
  if not exists (select 1 from public.request_items i
                 where i.id = new.request_item_id and i.request_id = new.request_id and i.kind = 'I') then
    raise exception 'Item inválido para resposta' using errcode = '42501';
  end if;
  if tg_op = 'INSERT' then
    new.created_at := now();
  end if;
  new.updated_at := now();
  return new;
end;
$$;
drop trigger if exists request_item_answers_guard on public.request_item_answers;
create trigger request_item_answers_guard
  before insert or update or delete on public.request_item_answers
  for each row execute function public.trg_request_item_answers_guard();

-- 5.4 Envios: imutáveis (reutiliza as funções da 002)
drop trigger if exists request_submissions_immutable on public.request_submissions;
create trigger request_submissions_immutable
  before update on public.request_submissions
  for each row execute function public.trg_request_children_immutable();
drop trigger if exists request_submissions_no_delete on public.request_submissions;
create trigger request_submissions_no_delete
  before delete on public.request_submissions
  for each row execute function public.trg_requests_no_delete();

-- -----------------------------------------------------------------------------
-- 6. RLS e privilégios
-- -----------------------------------------------------------------------------
alter table public.client_files         enable row level security;
alter table public.request_files        enable row level security;
alter table public.request_item_answers enable row level security;
alter table public.request_submissions  enable row level security;

revoke all on public.client_files, public.request_files, public.request_item_answers,
              public.request_submissions
  from public, anon, authenticated;
grant select on public.client_files, public.request_files, public.request_item_answers,
                public.request_submissions
  to authenticated;

-- Arquivo: o cliente o seu; o mediador só ficheiros enviados ao seu escritório
drop policy if exists client_files_select_client on public.client_files;
create policy client_files_select_client on public.client_files
  for select to authenticated using (client_id = auth.uid());
drop policy if exists client_files_select_mediator on public.client_files;
create policy client_files_select_mediator on public.client_files
  for select to authenticated using (private.mediator_sees_file(id));

-- Ligações: o cliente as dos seus pedidos; o mediador só as enviadas
drop policy if exists request_files_select_client on public.request_files;
create policy request_files_select_client on public.request_files
  for select to authenticated using (private.client_owns_request(request_id));
drop policy if exists request_files_select_mediator on public.request_files;
create policy request_files_select_mediator on public.request_files
  for select to authenticated using (sent_at is not null and private.mediator_sees_submitted_request(request_id));

-- Respostas: rascunho invisível ao mediador
drop policy if exists request_item_answers_select_client on public.request_item_answers;
create policy request_item_answers_select_client on public.request_item_answers
  for select to authenticated using (private.client_owns_request(request_id));
drop policy if exists request_item_answers_select_mediator on public.request_item_answers;
create policy request_item_answers_select_mediator on public.request_item_answers
  for select to authenticated using (private.mediator_sees_submitted_request(request_id));

-- Envios
drop policy if exists request_submissions_select_client on public.request_submissions;
create policy request_submissions_select_client on public.request_submissions
  for select to authenticated using (private.client_owns_request(request_id));
drop policy if exists request_submissions_select_mediator on public.request_submissions;
create policy request_submissions_select_mediator on public.request_submissions
  for select to authenticated using (private.mediator_sees_request(request_id));

-- -----------------------------------------------------------------------------
-- 7. Políticas em storage.objects (só o bucket request-files; anon e admin:
--    nenhuma = 0 linhas / recusado). Sem política de UPDATE: não se
--    substitui nem move um objeto.
-- -----------------------------------------------------------------------------
drop policy if exists request_files_obj_insert_client on storage.objects;
create policy request_files_obj_insert_client on storage.objects
  for insert to authenticated
  with check (bucket_id = 'request-files' and private.client_can_upload(name));

drop policy if exists request_files_obj_select_client on storage.objects;
create policy request_files_obj_select_client on storage.objects
  for select to authenticated
  using (bucket_id = 'request-files' and auth.uid() is not null
         and split_part(name, '/', 1) = auth.uid()::text);

drop policy if exists request_files_obj_select_mediator on storage.objects;
create policy request_files_obj_select_mediator on storage.objects
  for select to authenticated
  using (bucket_id = 'request-files' and private.mediator_sees_object(name));

drop policy if exists request_files_obj_delete_client on storage.objects;
create policy request_files_obj_delete_client on storage.objects
  for delete to authenticated
  using (bucket_id = 'request-files' and private.client_can_delete_object(name));

-- -----------------------------------------------------------------------------
-- 8. RPCs
-- -----------------------------------------------------------------------------

-- 8.1 Guardar resposta a um item Dado (rascunho automático, 3.2)
create or replace function public.save_item_answer(p_request_item_id uuid, p_text text)
returns table (request_item_id uuid, answered boolean, updated_at timestamptz)
language plpgsql volatile security definer set search_path = ''
as $$
#variable_conflict use_column
declare
  v_request uuid;
  v_kind    text;
  v_updated timestamptz;
begin
  select i.request_id, i.kind into v_request, v_kind
  from public.request_items i
  join public.requests q on q.id = i.request_id
  where i.id = p_request_item_id and q.client_id = auth.uid();
  if not found then
    raise exception 'request_not_found' using errcode = 'P0002';
  end if;
  perform private.lock_editable_request(v_request);
  if v_kind <> 'I' then
    raise exception 'wrong_item_kind' using errcode = '22023';
  end if;
  if char_length(coalesce(p_text, '')) > 1000 then
    raise exception 'text_too_long' using errcode = '22001', detail = '1000';
  end if;

  if btrim(coalesce(p_text, ''), E' \t\r\n') = '' then
    delete from public.request_item_answers a where a.request_item_id = p_request_item_id;
    request_item_id := p_request_item_id;
    answered := false;
    updated_at := null;
    return next;
    return;
  end if;

  insert into public.request_item_answers as a (request_item_id, request_id, text_value)
  values (p_request_item_id, v_request, p_text)
  on conflict on constraint request_item_answers_pkey
  do update set text_value = excluded.text_value
  returning a.updated_at into v_updated;

  request_item_id := p_request_item_id;
  answered := true;
  updated_at := v_updated;
  return next;
end;
$$;

-- 8.2 Registar um objeto carregado e ligá-lo ao item (ou às condições)
create or replace function public.attach_new_file(
  p_request_id uuid, p_request_item_id uuid, p_object_name text, p_original_name text)
returns table (link_id uuid, file_id uuid, original_name text, mime_type text, size_bytes bigint,
               added_at timestamptz, from_archive boolean, slot_file_count integer,
               request_bytes bigint, client_bytes bigint)
language plpgsql volatile security definer set search_path = ''
as $$
#variable_conflict use_column
declare
  v_uid     uuid := auth.uid();
  v_doc_key text;
  v_file    public.client_files%rowtype;
  v_meta    jsonb;
  v_owner   text;
  v_ext     text;
  v_mime    text;
  v_size    bigint;
  v_used    bigint;
  v_name    text;
  v_link    uuid;
begin
  -- Ordem dos locks em todas as RPCs de ficheiros: 1.º o do arquivo do
  -- cliente (quota consistente), 2.º as linhas dos pedidos (sem deadlocks)
  perform pg_advisory_xact_lock(hashtextextended('client_files:' || coalesce(v_uid::text, ''), 0));
  perform private.lock_editable_request(p_request_id);
  v_doc_key := private.check_file_slot(p_request_id, p_request_item_id);

  if p_object_name is null
     or p_object_name !~ ('^' || v_uid::text
                          || '/[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}\.(pdf|jpg|png)$') then
    raise exception 'file_not_found' using errcode = 'P0002';
  end if;

  select * into v_file from public.client_files f where f.storage_path = p_object_name;
  if found then
    -- Repetição (ex.: "Tentar novamente" depois de a resposta se perder)
    if v_file.client_id <> v_uid or v_file.deleted_at is not null then
      raise exception 'file_not_found' using errcode = 'P0002';
    end if;
    v_link := private.link_file(p_request_id, p_request_item_id, v_file.id, false);
  else
    select o.metadata, coalesce(o.owner_id, o.owner::text) into v_meta, v_owner
    from storage.objects o
    where o.bucket_id = 'request-files' and o.name = p_object_name and not o.is_delete_marker
    order by o.created_at desc limit 1;
    if not found or v_meta is null or v_owner is distinct from v_uid::text then
      raise exception 'file_not_found' using errcode = 'P0002';
    end if;

    v_ext := substring(p_object_name from '\.([a-z]+)$');
    v_mime := lower(v_meta ->> 'mimetype');
    if v_mime is distinct from (case v_ext when 'pdf' then 'application/pdf'
                                           when 'jpg' then 'image/jpeg'
                                           when 'png' then 'image/png' end) then
      raise exception 'invalid_file_type' using errcode = '22023';
    end if;
    if coalesce(v_meta ->> 'size', '') !~ '^[0-9]{1,15}$' then
      raise exception 'file_not_found' using errcode = 'P0002';
    end if;
    v_size := (v_meta ->> 'size')::bigint;
    if v_size < 1 then
      raise exception 'file_not_found' using errcode = 'P0002';
    end if;
    if v_size > 10485760 then
      raise exception 'file_too_large' using errcode = '22023', detail = '10485760';
    end if;

    select coalesce(sum(f.size_bytes), 0) into v_used
    from public.client_files f where f.client_id = v_uid and f.deleted_at is null;
    if v_used + v_size > 209715200 then
      raise exception 'client_quota_exceeded' using errcode = 'P0001', detail = '209715200';
    end if;

    v_name := btrim(regexp_replace(coalesce(p_original_name, ''), '[[:cntrl:]/\\]', '', 'g'));
    v_name := left(v_name, 255);
    if v_name = '' then
      v_name := 'documento.' || v_ext;
    end if;

    insert into public.client_files (id, client_id, storage_path, original_name, mime_type, size_bytes, doc_key)
    values (substring(p_object_name from '/([0-9a-f-]{36})\.')::uuid, v_uid, p_object_name, v_name,
            v_mime, v_size, v_doc_key)
    returning * into v_file;

    v_link := private.link_file(p_request_id, p_request_item_id, v_file.id, false);
  end if;

  return query
    select l.id, f.id, f.original_name, f.mime_type, f.size_bytes, l.created_at, l.from_archive,
           (select count(*)::integer from public.request_files x
            where x.request_id = l.request_id and x.request_item_id is not distinct from l.request_item_id),
           private.request_live_bytes(l.request_id),
           (select coalesce(sum(y.size_bytes), 0)::bigint from public.client_files y
            where y.client_id = v_uid and y.deleted_at is null)
    from public.request_files l
    join public.client_files f on f.id = l.file_id
    where l.id = v_link;
end;
$$;

-- 8.3 Usar um documento do arquivo (0 bytes novos)
create or replace function public.attach_archive_file(p_request_id uuid, p_request_item_id uuid, p_file_id uuid)
returns table (link_id uuid, file_id uuid, original_name text, mime_type text, size_bytes bigint,
               added_at timestamptz, from_archive boolean, slot_file_count integer,
               request_bytes bigint, client_bytes bigint)
language plpgsql volatile security definer set search_path = ''
as $$
#variable_conflict use_column
declare
  v_uid  uuid := auth.uid();
  v_link uuid;
begin
  perform pg_advisory_xact_lock(hashtextextended('client_files:' || coalesce(v_uid::text, ''), 0));
  perform private.lock_editable_request(p_request_id);
  perform private.check_file_slot(p_request_id, p_request_item_id);
  if not exists (select 1 from public.client_files f
                 where f.id = p_file_id and f.client_id = v_uid and f.deleted_at is null) then
    raise exception 'file_not_found' using errcode = 'P0002';
  end if;
  v_link := private.link_file(p_request_id, p_request_item_id, p_file_id, true);

  return query
    select l.id, f.id, f.original_name, f.mime_type, f.size_bytes, l.created_at, l.from_archive,
           (select count(*)::integer from public.request_files x
            where x.request_id = l.request_id and x.request_item_id is not distinct from l.request_item_id),
           private.request_live_bytes(l.request_id),
           (select coalesce(sum(y.size_bytes), 0)::bigint from public.client_files y
            where y.client_id = v_uid and y.deleted_at is null)
    from public.request_files l
    join public.client_files f on f.id = l.file_id
    where l.id = v_link;
end;
$$;

-- 8.4 Remover um ficheiro de um item (etapa 1)
create or replace function public.remove_request_file(p_link_id uuid)
returns table (link_id uuid, file_deleted boolean, delete_object_path text)
language plpgsql volatile security definer set search_path = ''
as $$
#variable_conflict use_column
declare
  v_request uuid;
  v_file    uuid;
  v_path    text;
begin
  perform pg_advisory_xact_lock(hashtextextended('client_files:' || coalesce(auth.uid()::text, ''), 0));
  select l.request_id, l.file_id into v_request, v_file
  from public.request_files l
  join public.requests q on q.id = l.request_id
  where l.id = p_link_id and q.client_id = auth.uid();
  if not found then
    raise exception 'link_not_found' using errcode = 'P0002';
  end if;
  perform private.lock_editable_request(v_request);

  delete from public.request_files l where l.id = p_link_id;

  if not exists (select 1 from public.request_files l where l.file_id = v_file) then
    update public.client_files f
       set deleted_at = now(), deleted_reason = 'removido', original_name = null
     where f.id = v_file and f.deleted_at is null
    returning f.storage_path into v_path;
  end if;

  link_id := p_link_id;
  file_deleted := v_path is not null;
  delete_object_path := v_path;
  return next;
end;
$$;

-- 8.5 Apagar do arquivo (qualquer etapa; RGPD)
create or replace function public.delete_my_file(p_file_id uuid)
returns table (file_id uuid, delete_object_path text, sent_request_count integer, draft_request_count integer)
language plpgsql volatile security definer set search_path = ''
as $$
#variable_conflict use_column
declare
  v_uid   uuid := auth.uid();
  v_path  text;
  v_sent  integer;
  v_draft integer;
begin
  if v_uid is null or private.my_role() is distinct from 'cliente' then
    raise exception 'file_not_found' using errcode = 'P0002';
  end if;
  perform pg_advisory_xact_lock(hashtextextended('client_files:' || v_uid::text, 0));
  select f.storage_path into v_path from public.client_files f
  where f.id = p_file_id and f.client_id = v_uid and f.deleted_at is null
  for update;
  if not found then
    raise exception 'file_not_found' using errcode = 'P0002';
  end if;

  -- Bloqueia os pedidos envolvidos por ordem (sem deadlocks com o envio)
  perform 1 from public.requests q
  where q.id in (select l.request_id from public.request_files l where l.file_id = p_file_id)
  order by q.id
  for update;

  with d as (
    delete from public.request_files l
    using public.requests q
    where l.file_id = p_file_id and q.id = l.request_id and q.stage = 1
    returning l.request_id
  )
  select count(distinct d.request_id) into v_draft from d;

  update public.request_files l
     set removed_at = now()
    from public.requests q
   where l.file_id = p_file_id and q.id = l.request_id and q.stage >= 2 and l.removed_at is null;

  insert into public.request_audit (request_id, client_id, office_id, insurance_type_code, action, actor_id)
  select distinct q.id, q.client_id, rr.office_id, q.insurance_type_code, 'file_removed', v_uid
  from public.request_files l
  join public.requests q on q.id = l.request_id
  join public.request_recipients rr on rr.request_id = q.id
  where l.file_id = p_file_id and q.stage >= 2;
  -- as ligações que restam são todas de pedidos enviados
  select count(distinct l.request_id) into v_sent
  from public.request_files l where l.file_id = p_file_id;

  update public.client_files f
     set deleted_at = now(), deleted_reason = 'apagado_arquivo', original_name = null
   where f.id = p_file_id;

  file_id := p_file_id;
  delete_object_path := v_path;
  sent_request_count := v_sent;
  draft_request_count := v_draft;
  return next;
end;
$$;

-- 8.6 Onde está usado um ficheiro (diálogo de apagar)
create or replace function public.get_file_usage(p_file_id uuid)
returns table (request_id uuid, type_name text, office_name text, stage smallint, documents_sent_at timestamptz)
language sql stable security definer set search_path = ''
as $$
  select distinct on (q.id) q.id, q.type_name, o.name, q.stage, q.documents_sent_at
  from public.client_files f
  join public.request_files l on l.file_id = f.id
  join public.requests q on q.id = l.request_id
  join public.request_recipients rr on rr.request_id = q.id
  join public.offices o on o.id = rr.office_id
  where f.id = p_file_id and f.client_id = auth.uid() and f.deleted_at is null
  order by q.id, rr.created_at;
$$;

-- 8.7 Sugestões do arquivo (4.1)
create or replace function public.list_archive_suggestions(p_request_id uuid)
returns table (request_item_id uuid, file_id uuid, original_name text, mime_type text, size_bytes bigint,
               uploaded_at timestamptz, source_item_label text, source_type_name text,
               source_sent_at timestamptz)
language sql stable security definer set search_path = ''
as $$
  select i.id, f.id, f.original_name, f.mime_type, f.size_bytes, f.created_at,
         src.label, src.type_name, src.sent_at
  from public.requests q
  join public.request_items i on i.request_id = q.id and i.kind = 'D' and i.source = 'catalogo'
  join public.insurance_type_items ci on ci.id = i.catalog_item_id and ci.doc_key is not null
  cross join lateral (
    select cf.* from public.client_files cf
    where cf.client_id = q.client_id and cf.deleted_at is null and cf.doc_key = ci.doc_key
      and not exists (select 1 from public.request_files x where x.request_id = q.id and x.file_id = cf.id)
    order by cf.created_at desc, cf.id
    limit 1
  ) f
  left join lateral (
    select ri.label, rq.type_name, l.sent_at
    from public.request_files l
    join public.request_items ri on ri.id = l.request_item_id
    join public.requests rq on rq.id = l.request_id
    where l.file_id = f.id
    order by l.sent_at desc nulls last, l.created_at desc
    limit 1
  ) src on true
  where q.id = p_request_id
    and q.client_id = auth.uid()
    and q.stage = 1
    and not exists (select 1 from public.request_files y where y.request_item_id = i.id)
  order by i.position;
$$;

-- 8.8 Enviar ao escritório (etapa 1 -> 2)
create or replace function public.submit_request(p_request_id uuid)
returns table (request_id uuid, stage smallint, documents_sent_at timestamptz,
               file_count integer, byte_count bigint, notified_count integer)
language plpgsql volatile security definer set search_path = ''
as $$
#variable_conflict use_column
declare
  v_uid      uuid := auth.uid();
  v_req      public.requests%rowtype;
  v_office   uuid;
  v_client   text;
  v_covered  boolean;
  v_missing  text;
  v_files    integer;
  v_bytes    bigint;
  v_docs     integer;
  v_data     integer;
  v_notified integer := 0;
  v_m        uuid;
  v_sent_at  timestamptz;
begin
  if v_uid is null or private.my_role() is distinct from 'cliente' then
    raise exception 'request_not_found' using errcode = 'P0002';
  end if;
  perform pg_advisory_xact_lock(hashtextextended('client_files:' || v_uid::text, 0));
  select * into v_req from public.requests q where q.id = p_request_id for update;
  if not found or v_req.client_id <> v_uid then
    raise exception 'request_not_found' using errcode = 'P0002';
  end if;
  if v_req.stage >= 2 then
    raise exception 'already_submitted' using errcode = 'P0001',
      detail = coalesce(to_char(v_req.documents_sent_at at time zone 'UTC', 'YYYY-MM-DD"T"HH24:MI:SS"Z"'), '');
  end if;

  select r.office_id into v_office from public.request_recipients r
  where r.request_id = p_request_id order by r.created_at, r.office_id limit 1;
  perform 1 from public.consent_grants g
  where g.client_id = v_uid and g.office_id = v_office and g.status = 'ativa'
  for share;
  if not found then
    raise exception 'access_withdrawn' using errcode = '42501';
  end if;

  v_covered := v_req.allow_policy_conditions
               and exists (select 1 from public.request_files l
                           where l.request_id = p_request_id and l.target = 'condicoes');

  -- Todos os itens respondidos ou cobertos (5.2)
  select string_agg(i.id::text, ',' order by i.position) into v_missing
  from public.request_items i
  where i.request_id = p_request_id
    and ((i.kind = 'I' and not exists (select 1 from public.request_item_answers a where a.request_item_id = i.id))
      or (i.kind = 'D' and not v_covered
          and not exists (select 1 from public.request_files l where l.request_item_id = i.id)));
  if v_missing is not null then
    raise exception 'incomplete' using errcode = 'P0001', detail = v_missing;
  end if;

  -- Os ficheiros que seguem existem no Storage
  select string_agg(distinct coalesce(l.request_item_id::text, 'condicoes'), ',') into v_missing
  from public.request_files l
  join public.client_files f on f.id = l.file_id
  where l.request_id = p_request_id
    and (l.target = 'condicoes' or not v_covered)
    and not exists (select 1 from storage.objects o
                    where o.bucket_id = 'request-files' and o.name = f.storage_path
                      and not o.is_delete_marker);
  if v_missing is not null then
    raise exception 'file_missing' using errcode = 'P0001', detail = v_missing;
  end if;

  -- Marca o que segue; itens cobertos ficam no arquivo e não seguem
  update public.request_files l set sent_at = now()
  where l.request_id = p_request_id and (l.target = 'condicoes' or not v_covered);

  select count(*)::integer, coalesce(sum(f.size_bytes), 0)::bigint into v_files, v_bytes
  from public.client_files f
  where f.id in (select l.file_id from public.request_files l
                 where l.request_id = p_request_id and l.sent_at is not null);
  select count(*) filter (where i.kind = 'D')::integer, count(*) filter (where i.kind = 'I')::integer
    into v_docs, v_data
  from public.request_items i where i.request_id = p_request_id;

  update public.requests q set stage = 2 where q.id = p_request_id
  returning q.documents_sent_at into v_sent_at;

  insert into public.request_submissions (request_id, office_id, submitted_by, used_policy_conditions,
                                          document_count, data_count, file_count, byte_count)
  values (p_request_id, v_office, v_uid, v_covered, v_docs, v_data, v_files, v_bytes);

  insert into public.request_audit (request_id, client_id, office_id, insurance_type_code, action, actor_id)
  values (p_request_id, v_uid, v_office, v_req.insurance_type_code, 'submitted', v_uid);

  -- 1 notificação por mediador do escritório (sem dados de saúde: só nome e tipo)
  select p.full_name into v_client from public.profiles p where p.id = v_uid;
  for v_m in
    select m.user_id from public.office_members m
    join public.profiles p on p.id = m.user_id and p.role = 'mediador'
    where m.office_id = v_office
    order by m.user_id
  loop
    perform private.notify(v_m, 'pedido_enviado', v_client || ' enviou o pedido de ' || v_req.type_name,
                           null, 'request', p_request_id);
    v_notified := v_notified + 1;
  end loop;

  request_id := p_request_id;
  stage := 2;
  documents_sent_at := v_sent_at;
  file_count := v_files;
  byte_count := v_bytes;
  notified_count := v_notified;
  return next;
end;
$$;

-- 8.9 Respostas item a item (cliente: o seu; mediador: etapa >= 2)
create or replace function public.get_request_responses(p_request_id uuid)
returns table (row_kind text, request_item_id uuid, "position" smallint, kind text, label text,
               state text, text_value text, text_updated_at timestamptz, files jsonb)
language sql stable security definer set search_path = ''
as $$
  with ctx as (
    select q.id, q.stage, q.allow_policy_conditions, (q.client_id = auth.uid()) as is_client,
           case when q.stage >= 2 then coalesce(s.used_policy_conditions, false)
                else q.allow_policy_conditions
                     and exists (select 1 from public.request_files l
                                 where l.request_id = q.id and l.target = 'condicoes')
           end as covered
    from public.requests q
    left join public.request_submissions s on s.request_id = q.id
    where q.id = p_request_id
      and (q.client_id = auth.uid() or private.mediator_sees_submitted_request(q.id))
  ),
  links as (
    select l.id, l.request_item_id, l.target, l.created_at, l.from_archive, l.sent_at, l.removed_at,
           f.id as file_id, f.original_name, f.mime_type, f.size_bytes, f.storage_path
    from ctx
    join public.request_files l on l.request_id = ctx.id
    join public.client_files f on f.id = l.file_id
    where ctx.is_client or l.sent_at is not null
  ),
  slots as (
    select 'condicoes'::text as row_kind, null::uuid as item_id, 0::smallint as pos, 'D'::text as kind,
           null::text as label
    from ctx where ctx.allow_policy_conditions
    union all
    select 'item', i.id, i.position, i.kind, i.label
    from ctx join public.request_items i on i.request_id = ctx.id
  )
  select sl.row_kind, sl.item_id, sl.pos, sl.kind, sl.label,
         case
           when sl.kind = 'I' then case when a.request_item_id is not null then 'respondido' else 'por_responder' end
           when sl.row_kind = 'item' and ctx.covered then 'coberto'
           when exists (select 1 from links k where k.request_item_id is not distinct from sl.item_id
                          and k.target = sl.row_kind and k.removed_at is null) then 'respondido'
           when exists (select 1 from links k where k.request_item_id is not distinct from sl.item_id
                          and k.target = sl.row_kind) then 'removido_pelo_cliente'
           else 'por_responder'
         end,
         a.text_value, a.updated_at,
         coalesce((select jsonb_agg(jsonb_build_object(
                     'link_id', k.id, 'file_id', k.file_id,
                     'name', case when k.removed_at is null then k.original_name end,
                     'mime_type', case when k.removed_at is null then k.mime_type end,
                     'size_bytes', case when k.removed_at is null then k.size_bytes end,
                     'added_at', k.created_at, 'from_archive', k.from_archive,
                     'storage_path', case when k.removed_at is null then k.storage_path end,
                     'sent', k.sent_at is not null, 'removed_at', k.removed_at)
                     order by k.created_at, k.id)
                   from links k
                   where k.request_item_id is not distinct from sl.item_id and k.target = sl.row_kind),
                  '[]'::jsonb)
  from ctx
  cross join slots sl
  left join public.request_item_answers a on a.request_item_id = sl.item_id and sl.kind = 'I'
  order by sl.pos;
$$;

-- 8.10 Progresso de vários pedidos (cliente: os seus; mediador: os visíveis)
create or replace function public.get_requests_progress(p_request_ids uuid[])
returns table (request_id uuid, stage smallint, documents_sent_at timestamptz, item_count integer,
               required_count integer, answered_count integer, covered boolean,
               file_count integer, byte_count bigint)
language sql stable security definer set search_path = ''
as $$
  select q.id, q.stage, q.documents_sent_at,
         c.items, (c.data + case when cv.covered then 0 else c.docs end)::integer,
         (c.data_answered + case when cv.covered then 0 else c.docs_answered end)::integer,
         cv.covered,
         case when q.client_id = auth.uid() or q.stage >= 2 then fc.n end,
         case when q.client_id = auth.uid() or q.stage >= 2 then fc.bytes end
  from public.requests q
  left join public.request_submissions s on s.request_id = q.id
  cross join lateral (
    select case when q.stage >= 2 then coalesce(s.used_policy_conditions, false)
                else q.allow_policy_conditions
                     and exists (select 1 from public.request_files l
                                 where l.request_id = q.id and l.target = 'condicoes')
           end as covered
  ) cv
  cross join lateral (
    select count(*)::integer as items,
           count(*) filter (where i.kind = 'D')::integer as docs,
           count(*) filter (where i.kind = 'I')::integer as data,
           count(*) filter (where i.kind = 'I' and exists (
             select 1 from public.request_item_answers a where a.request_item_id = i.id))::integer as data_answered,
           count(*) filter (where i.kind = 'D' and exists (
             select 1 from public.request_files l
             where l.request_item_id = i.id and l.removed_at is null
               and (q.stage = 1 or l.sent_at is not null)))::integer as docs_answered
    from public.request_items i where i.request_id = q.id
  ) c
  cross join lateral (
    select count(*)::integer as n, coalesce(sum(f.size_bytes), 0)::bigint as bytes
    from public.client_files f
    where f.deleted_at is null
      and f.id in (select l.file_id from public.request_files l
                   where l.request_id = q.id and l.removed_at is null
                     and case when q.stage >= 2 then l.sent_at is not null
                              else (l.target = 'condicoes' or not cv.covered) end)
  ) fc
  where cardinality(p_request_ids) <= 200
    and q.id = any (p_request_ids)
    and (q.client_id = auth.uid() or private.mediator_sees_request(q.id));
$$;

-- 8.11 Uso do armazenamento do cliente e limites
create or replace function public.my_storage_usage()
returns table (used_bytes bigint, file_count integer, client_limit_bytes bigint, request_limit_bytes bigint,
               file_limit_bytes bigint, files_per_item integer)
language sql stable security definer set search_path = ''
as $$
  select coalesce(sum(f.size_bytes), 0)::bigint, count(f.id)::integer,
         209715200::bigint, 52428800::bigint, 10485760::bigint, 5
  from public.client_files f
  where f.client_id = auth.uid() and f.deleted_at is null and auth.uid() is not null;
$$;

-- 8.12 Objetos do próprio por apagar (lápides e uploads órfãos com > 1 hora)
create or replace function public.my_pending_file_deletions()
returns table (storage_path text)
language sql stable security definer set search_path = ''
as $$
  select o.name
  from storage.objects o
  left join public.client_files f on f.storage_path = o.name
  where auth.uid() is not null
    and o.bucket_id = 'request-files' and not o.is_delete_marker
    and o.name like auth.uid()::text || '/%'
    and ((f.id is not null and f.deleted_at is not null)
         or (f.id is null and o.created_at < now() - interval '1 hour'))
  order by o.name
  limit 200;
$$;

-- 8.13 Admin: só agregados
create or replace function public.admin_storage_counts()
returns table (file_count bigint, byte_count bigint, submitted_count bigint,
               submitted_file_count bigint, submitted_byte_count bigint)
language sql stable security definer set search_path = ''
as $$
  select (select count(*) from public.client_files where deleted_at is null),
         (select coalesce(sum(size_bytes), 0)::bigint from public.client_files where deleted_at is null),
         (select count(*) from public.request_submissions),
         (select coalesce(sum(s.file_count), 0)::bigint from public.request_submissions s),
         (select coalesce(sum(s.byte_count), 0)::bigint from public.request_submissions s)
  where private.my_role() = 'admin';
$$;

-- -----------------------------------------------------------------------------
-- 9. Execução: nada para public/anon; authenticated nas RPCs
-- -----------------------------------------------------------------------------
revoke execute on function
  public.save_item_answer(uuid, text),
  public.attach_new_file(uuid, uuid, text, text),
  public.attach_archive_file(uuid, uuid, uuid),
  public.remove_request_file(uuid),
  public.delete_my_file(uuid),
  public.get_file_usage(uuid),
  public.list_archive_suggestions(uuid),
  public.submit_request(uuid),
  public.get_request_responses(uuid),
  public.get_requests_progress(uuid[]),
  public.my_storage_usage(),
  public.my_pending_file_deletions(),
  public.admin_storage_counts()
  from public, anon;

grant execute on function
  public.save_item_answer(uuid, text),
  public.attach_new_file(uuid, uuid, text, text),
  public.attach_archive_file(uuid, uuid, uuid),
  public.remove_request_file(uuid),
  public.delete_my_file(uuid),
  public.get_file_usage(uuid),
  public.list_archive_suggestions(uuid),
  public.submit_request(uuid),
  public.get_request_responses(uuid),
  public.get_requests_progress(uuid[]),
  public.my_storage_usage(),
  public.my_pending_file_deletions(),
  public.admin_storage_counts()
  to authenticated;

revoke execute on function
  public.trg_client_files_before_update(), public.trg_request_files_guard(),
  public.trg_request_item_answers_guard()
  from public, anon, authenticated;

commit;
