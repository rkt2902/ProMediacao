-- =============================================================================
-- Migração 20261130130000_003c_replace_file
-- Objetivo : feature 003, correção dos bugs 1 e 5 do 05-qa.md.
--            (1) RPC atómica public.replace_request_file: "Substituir" um
--                ficheiro de um item por um objeto novo já carregado, numa só
--                transação (o item cheio, com 5, deixa de falhar).
--            (2) public.delete_my_file: a auditoria 'file_removed' só é criada
--                para pedidos onde o ficheiro seguiu (sent_at não nulo).
-- Data     : 2026-11-30
-- Estado   : NÃO APLICADA (o lead aplica pela API de gestão depois de mostrar o
--            resumo ao Henrique; atualizar esta linha depois de aplicar).
--            Aplicar DEPOIS da 003 e da 003b (ambas aplicadas a 30/11).
-- Spec     : docs/features/003-responde-pedido/02-spec.md (2.11, 4.3)
-- Testes   : supabase/tests/003c_replace_matrix.sql (DO único, termina em erro
--            propositado = ROLLBACK)
--
-- Validada a 30/11 num Postgres 16 local descartável (stub de auth e storage
-- igual ao live: auth.uid, protect_delete, colunas de storage.objects): 001 a
-- 003b + esta, esta duas vezes sem erro; 003c_replace_matrix 15 PASS / 0 FAIL
-- (com o delete_my_file antigo, A01 falha: confirma o bug 5); 001 66 PASS /
-- 1 RISCO, 001de 15, 002 35, 002b 13, 003 44, 003b 11 PASS. NÃO aplicada no
-- projeto. Estado ao vivo lido a 30/11 (só leitura): delete_my_file igual ao
-- ficheiro da 003, replace_request_file não existe.
--
-- Nada destrutivo: cria uma função nova e substitui o corpo de delete_my_file
-- (mesma assinatura, mesmo retorno). Não mexe em tabelas, dados nem políticas.
-- Idempotente e numa só transação.
--
-- =============================================================================
-- CONTRATO (acrescenta ao da 003)
-- =============================================================================
-- replace_request_file(p_link_id uuid, p_object_name text, p_original_name text)
--   "Substituir" na etapa 1. A app carrega primeiro o objeto novo (igual a
--   attach_new_file: "<uid>/<uuid>.<pdf|jpg|png>", upsert false) e depois
--   chama esta RPC com a ligação antiga. Numa só transação:
--     valida dono, etapa 1, concessão ativa, destino (item Documento ou
--     condições), objeto (tipo e tamanho dos metadados do Storage), quota do
--     cliente (200 MiB, já sem o ficheiro antigo se ele deixar de estar ligado
--     a mais nada), desliga o antigo, liga o novo (5 por destino e 50 MiB por
--     pedido contados já sem o antigo) e, se o antigo não estiver ligado a mais
--     nada, passa-o a lápide e devolve o caminho para a app apagar o objeto.
--   Qualquer erro = nada muda: o antigo continua ligado e o objeto novo fica
--   por registar (a app apaga-o com storage.remove([path]), como no
--   attach_new_file; se não conseguir, my_pending_file_deletions apanha-o
--   depois de 1 hora).
--   A ligação nova é uma linha nova (link_id novo, added_at = agora): no item
--   aparece no fim da lista, não no lugar do antigo. from_archive = false.
--   Sem auditoria (como remove_request_file/attach_new_file: só há auditoria
--   no envio e no apagar do dossiê; na etapa 1 o mediador não vê nada).
--   -> (link_id uuid, file_id uuid, original_name text, mime_type text,
--       size_bytes bigint, added_at timestamptz, from_archive boolean,
--       slot_file_count integer, request_bytes bigint, client_bytes bigint,
--       replaced_link_id uuid, old_file_deleted boolean,
--       delete_object_path text|null)
--     As 10 primeiras colunas = attach_new_file (ligação nova).
--     replaced_link_id = p_link_id. delete_object_path = caminho do objeto
--     antigo a apagar (null se o antigo continua usado noutro item/pedido).
--   Erros: link_not_found P0002 (a ligação não existe, não é de um pedido do
--            próprio, quem chama não é cliente, ou já foi substituída: repetir
--            depois de um sucesso dá este erro; recarregar com
--            get_request_responses mostra o ficheiro novo. A app NÃO apaga o
--            objeto novo neste caso: se está registado a Storage recusa) ·
--          request_locked P0001 · access_withdrawn 42501 ·
--          policy_conditions_not_allowed 22023 ·
--          file_not_found P0002 (objeto novo inexistente, de outro, caminho
--            inválido, ou já apagado do arquivo) ·
--          invalid_file_type 22023 · file_too_large 22023 (details '10485760') ·
--          (too_many_files não acontece: o antigo sai antes de contar) ·
--          request_quota_exceeded P0001 (details '52428800') ·
--          client_quota_exceeded P0001 (details '209715200')
--
-- delete_my_file(p_file_id uuid)   (mudança de comportamento, bug 5)
--   A auditoria 'file_removed' só é criada por pedido enviado em que o
--   ficheiro SEGUIU (ligação com sent_at). Ficheiros de itens cobertos pelas
--   condições particulares (não seguiram) não geram auditoria.
--   sent_request_count passa a contar só esses pedidos (onde o mediador via o
--   ficheiro). Retorno e erros sem mudanças. As ligações de pedidos enviados
--   continuam todas marcadas com removed_at (as não enviadas o mediador nunca
--   as vê; o cliente deixa de as ver como ficheiro vivo).
-- =============================================================================

begin;

-- -----------------------------------------------------------------------------
-- 1. Substituir um ficheiro (bug 1)
-- -----------------------------------------------------------------------------
create or replace function public.replace_request_file(
  p_link_id uuid, p_object_name text, p_original_name text)
returns table (link_id uuid, file_id uuid, original_name text, mime_type text, size_bytes bigint,
               added_at timestamptz, from_archive boolean, slot_file_count integer,
               request_bytes bigint, client_bytes bigint,
               replaced_link_id uuid, old_file_deleted boolean, delete_object_path text)
language plpgsql volatile security definer set search_path = ''
as $$
#variable_conflict use_column
declare
  v_uid       uuid := auth.uid();
  v_request   uuid;
  v_item      uuid;
  v_old_file  uuid;
  v_old_size  bigint;
  v_old_only  boolean;
  v_doc_key   text;
  v_file      public.client_files%rowtype;
  v_meta      jsonb;
  v_owner     text;
  v_ext       text;
  v_mime      text;
  v_size      bigint;
  v_used      bigint;
  v_name      text;
  v_link      uuid;
  v_path      text;
begin
  if v_uid is null or private.my_role() is distinct from 'cliente' then
    raise exception 'link_not_found' using errcode = 'P0002';
  end if;
  -- Ordem dos locks igual às outras RPCs de ficheiros: arquivo, depois pedido
  perform pg_advisory_xact_lock(hashtextextended('client_files:' || v_uid::text, 0));

  select l.request_id, l.request_item_id, l.file_id into v_request, v_item, v_old_file
  from public.request_files l
  join public.requests q on q.id = l.request_id
  where l.id = p_link_id and q.client_id = v_uid;
  if not found then
    raise exception 'link_not_found' using errcode = 'P0002';
  end if;
  perform private.lock_editable_request(v_request);
  -- relê com o pedido bloqueado (outra chamada pode ter acabado de a substituir)
  if not exists (select 1 from public.request_files l where l.id = p_link_id) then
    raise exception 'link_not_found' using errcode = 'P0002';
  end if;
  v_doc_key := private.check_file_slot(v_request, v_item);

  if p_object_name is null
     or p_object_name !~ ('^' || v_uid::text
                          || '/[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}\.(pdf|jpg|png)$') then
    raise exception 'file_not_found' using errcode = 'P0002';
  end if;

  -- O antigo fica livre (lápide) se esta for a sua única ligação
  select f.size_bytes into v_old_size from public.client_files f where f.id = v_old_file;
  v_old_only := not exists (select 1 from public.request_files l
                            where l.file_id = v_old_file and l.id <> p_link_id);

  select * into v_file from public.client_files f where f.storage_path = p_object_name;
  if found then
    -- Objeto já registado (ex.: carregado e ligado noutro sítio): só liga
    if v_file.client_id <> v_uid or v_file.deleted_at is not null then
      raise exception 'file_not_found' using errcode = 'P0002';
    end if;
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

    -- Quota do cliente contando a troca
    select coalesce(sum(f.size_bytes), 0) into v_used
    from public.client_files f where f.client_id = v_uid and f.deleted_at is null;
    if v_old_only then
      v_used := v_used - coalesce(v_old_size, 0);
    end if;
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
  end if;

  if v_file.id = v_old_file then
    -- "Substituir" pelo mesmo ficheiro: nada a fazer
    v_link := p_link_id;
  else
    -- Desliga o antigo ANTES de ligar o novo: os 5 por destino e os 50 MiB do
    -- pedido contam já sem ele. Um erro a seguir desfaz tudo (mesma transação).
    delete from public.request_files l where l.id = p_link_id;
    v_link := private.link_file(v_request, v_item, v_file.id, false);

    if v_old_only then
      update public.client_files f
         set deleted_at = now(), deleted_reason = 'removido', original_name = null
       where f.id = v_old_file and f.deleted_at is null
      returning f.storage_path into v_path;
    end if;
  end if;

  return query
    select l.id, f.id, f.original_name, f.mime_type, f.size_bytes, l.created_at, l.from_archive,
           (select count(*)::integer from public.request_files x
            where x.request_id = l.request_id and x.request_item_id is not distinct from l.request_item_id),
           private.request_live_bytes(l.request_id),
           (select coalesce(sum(y.size_bytes), 0)::bigint from public.client_files y
            where y.client_id = v_uid and y.deleted_at is null),
           p_link_id, v_path is not null, v_path
    from public.request_files l
    join public.client_files f on f.id = l.file_id
    where l.id = v_link;
end;
$$;

comment on function public.replace_request_file(uuid, text, text) is
  '003c: substitui o ficheiro de uma ligação (etapa 1) por um objeto novo já carregado, atomicamente. Devolve a ligação nova e o caminho do objeto antigo a apagar.';

-- -----------------------------------------------------------------------------
-- 2. Apagar do arquivo: auditoria só onde o ficheiro seguiu (bug 5)
-- -----------------------------------------------------------------------------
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

  -- Só pedidos onde o ficheiro seguiu para o escritório (itens cobertos pelas
  -- condições particulares não seguem: sent_at nulo, sem auditoria)
  insert into public.request_audit (request_id, client_id, office_id, insurance_type_code, action, actor_id)
  select distinct q.id, q.client_id, rr.office_id, q.insurance_type_code, 'file_removed', v_uid
  from public.request_files l
  join public.requests q on q.id = l.request_id
  join public.request_recipients rr on rr.request_id = q.id
  where l.file_id = p_file_id and q.stage >= 2 and l.sent_at is not null;

  select count(distinct l.request_id) into v_sent
  from public.request_files l where l.file_id = p_file_id and l.sent_at is not null;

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

-- -----------------------------------------------------------------------------
-- 3. Execução: nada para public/anon; authenticated nas RPCs
-- -----------------------------------------------------------------------------
revoke execute on function public.replace_request_file(uuid, text, text), public.delete_my_file(uuid)
  from public, anon;
grant execute on function public.replace_request_file(uuid, text, text), public.delete_my_file(uuid)
  to authenticated;

commit;
