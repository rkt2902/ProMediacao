-- =============================================================================
-- Migração 20261201140000_004a2_reading_fixes
-- Objetivo : correções pequenas à 004a (decisão do lead de 2026-12-01, dúvidas
--            1 e 3 da tarefa 2a, em docs/decisions.md):
--            (1) private.norm_value ignora acentos (extensão unaccent), para o
--                "JOAO" da MRZ não dar conflito com "João" lido na frente;
--            (2) save_document_reading aceita a mesma chave mais de uma vez na
--                leitura de UM ficheiro (frente do CC vs MRZ): um candidato por
--                valor diferente (conflito, como entre ficheiros); valores
--                iguais depois de norm_value contam como um só candidato.
--            Para (2), a unicidade dos candidatos (um por campo e ficheiro)
--            passa a ser um por campo, ficheiro e valor (índices únicos
--            parciais). A regra antiga só fica mais larga: os dados existentes
--            cumprem sempre a nova. Não apaga nem altera dados.
-- Data     : 2026-12-01
-- Estado   : APLICADA a 2026-12-01 pelo lead (depois da 004a); verificada ao vivo.
-- Spec     : docs/features/004-revisao-ficha/02-spec.md (3.8 conflitos, 4.25)
-- Testes   : supabase/tests/004a2_reading_fixes.sql (DO único, termina em erro
--            propositado = ROLLBACK); a matriz 004a continua válida (61/0).
--
-- =============================================================================
-- CONTRATO (para o flutter-dev): só o que muda em relação à 004a
-- =============================================================================
-- save_document_reading(p_request_id uuid, p_file_id uuid, p_reading jsonb)
--   Assinatura, retorno, permissões e erros iguais à 004a. Muda:
--   * "fields" PODE repetir a mesma "key" (antes: invalid_field). Ex.: nome da
--     frente do CC e nome da MRZ, no mesmo ficheiro, cada um com o seu
--     page/box/label/method.
--     - valores diferentes (depois da normalização abaixo) = um candidato por
--       valor; 2+ válidos diferentes = campo em conflito, sem valor (3.8),
--       exatamente como entre ficheiros. A escolha faz-se com
--       choose_form_candidate, como já acontece.
--     - valores iguais (depois da normalização) = UM só candidato: fica a
--       PRIMEIRA ocorrência no array; só é trocada por uma seguinte se a
--       primeira falhar a validação e a seguinte passar. Mandar primeiro o
--       valor preferido (ex.: o da frente, com acentos, antes do da MRZ).
--   * Cada elemento continua a ser validado (chave, valor, página, caixa,
--     método) e o limite continua a ser 200 elementos em "fields", contando as
--     repetições.
--   * field_count (retorno e file_readings) = número de CHAVES distintas lidas.
--     invalid_count = candidatos inválidos guardados (depois de juntar iguais).
--     conflict_count inclui conflitos dentro do próprio ficheiro.
--   * get_form.candidates de um ficheiro vêm pela ordem do array enviado.
-- Normalização usada para decidir "igual"/"diferente" (private.norm_value):
--   sem espaços nas pontas, espaços seguidos = um, minúsculas e SEM ACENTOS
--   ("JOAO" = "João", "CONCEICAO" = "Conceição"). Só compara: o valor guardado
--   e mostrado é sempre o lido, tal como veio.
-- =============================================================================

-- -----------------------------------------------------------------------------
-- 1. Extensão unaccent (no esquema extensions, como o resto do projeto)
-- -----------------------------------------------------------------------------
create extension if not exists unaccent with schema extensions;

-- -----------------------------------------------------------------------------
-- 2. Normalização sem acentos
--    unaccent(text) com 1 argumento depende do search_path para achar o
--    dicionário e é STABLE; aqui usa-se a forma com o dicionário explícito e
--    qualificado (funciona com search_path = ''), num wrapper IMMUTABLE (o
--    padrão recomendado). Nenhum índice nem constraint usa norm_value (nem
--    deve usar: se as regras do unaccent mudassem, um índice ficaria velho).
--    Permissões mantêm-se (create or replace não mexe no ACL: só postgres).
-- -----------------------------------------------------------------------------
create or replace function private.norm_value(p_value text)
returns text
language sql immutable set search_path = ''
as $$
  select lower(regexp_replace(btrim(extensions.unaccent('extensions.unaccent'::regdictionary, p_value)),
                              '[[:space:]]+', ' ', 'g'));
$$;

-- -----------------------------------------------------------------------------
-- 3. Unicidade dos candidatos
--    Antes: um por (campo, origem, ficheiro, item). Agora:
--      cliente   -> um por (campo, item)            (igual ao que havia)
--      documento -> um por (campo, ficheiro, valor) (vários valores do mesmo
--                   ficheiro; md5 para não esbarrar no limite do btree)
--    Os índices novos são criados antes de largar a constraint antiga; nenhum
--    ON CONFLICT usa esta constraint (verificado na 004a).
-- -----------------------------------------------------------------------------
create unique index if not exists form_field_candidates_client_uidx
  on public.form_field_candidates (field_id, source_item_id)
  where origin = 'cliente';
create unique index if not exists form_field_candidates_doc_value_uidx
  on public.form_field_candidates (field_id, source_file_id, md5(value))
  where origin = 'documento';
alter table public.form_field_candidates
  drop constraint if exists form_field_candidates_field_id_origin_source_file_id_source_key;

-- -----------------------------------------------------------------------------
-- 4. save_document_reading: a mesma chave mais de uma vez no mesmo ficheiro
--    (igual à 004a, exceto: sem recusa de chave repetida; junta valores iguais
--    por norm_value; created_at = clock_timestamp() para manter a ordem)
-- -----------------------------------------------------------------------------
create or replace function public.save_document_reading(p_request_id uuid, p_file_id uuid, p_reading jsonb)
returns table (file_id uuid, status text, field_count integer, filled_count integer, conflict_count integer,
               invalid_count integer, coverage_count integer)
language plpgsql volatile security definer set search_path = ''
as $$
#variable_conflict use_column
declare
  v_uid       uuid := auth.uid();
  v_req       public.requests%rowtype;
  v_label     text;
  v_status    text;
  v_doc_type  text;
  v_method    text;
  v_fmethod   text;
  v_elem      jsonb;
  v_key       text;
  v_value     text;
  v_valid     boolean;
  v_page      integer;
  v_box       real[];
  v_rlabel    text;
  v_info      record;
  v_field     uuid;
  v_dup_id    uuid;
  v_dup_valid boolean;
  v_affected  uuid[] := '{}';
  v_keys      text[] := '{}';
  v_idx       integer := 0;
  v_cov       integer := 0;
  v_canon     text;
  v_capital   text;
  v_franchise text;
  v_id        uuid;
begin
  v_req := private.lock_mediator_request(p_request_id);
  if v_req.stage not in (2, 3) then
    raise exception 'wrong_stage' using errcode = 'P0001', detail = v_req.stage::text;
  end if;
  select i.label into v_label
  from public.request_files l left join public.request_items i on i.id = l.request_item_id
  where l.request_id = p_request_id and l.file_id = p_file_id and l.sent_at is not null
    and l.removed_at is null and l.superseded_at is null
  limit 1;
  if not found or not exists (select 1 from public.client_files f where f.id = p_file_id and f.deleted_at is null) then
    raise exception 'file_not_found' using errcode = 'P0002';
  end if;

  if p_reading is null or jsonb_typeof(p_reading) <> 'object'
     or jsonb_typeof(p_reading -> 'status') is distinct from 'string' then
    raise exception 'invalid_input' using errcode = '22023';
  end if;
  v_status := p_reading ->> 'status';
  v_doc_type := p_reading ->> 'doc_type';
  v_method := p_reading ->> 'method';
  if v_status not in ('lido', 'falhou', 'ilegivel', 'saude', 'sem_leitura')
     or (v_doc_type is not null and v_doc_type !~ '^[a-z][a-z0-9_]{1,49}$')
     or (v_method is not null and v_method not in ('pdf_text', 'ocr_mrz', 'ocr_photo'))
     or (v_status = 'lido' and v_method is null)
     or (p_reading ? 'fields' and jsonb_typeof(p_reading -> 'fields') not in ('array', 'null'))
     or (p_reading ? 'coverages' and jsonb_typeof(p_reading -> 'coverages') not in ('array', 'null'))
     or coalesce(jsonb_array_length(case when jsonb_typeof(p_reading -> 'fields') = 'array' then p_reading -> 'fields' end), 0) > 200
     or coalesce(jsonb_array_length(case when jsonb_typeof(p_reading -> 'coverages') = 'array' then p_reading -> 'coverages' end), 0) > 100
     or (v_status <> 'lido' and (coalesce(jsonb_array_length(case when jsonb_typeof(p_reading -> 'fields') = 'array' then p_reading -> 'fields' end), 0) > 0
                                 or coalesce(jsonb_array_length(case when jsonb_typeof(p_reading -> 'coverages') = 'array' then p_reading -> 'coverages' end), 0) > 0)) then
    raise exception 'invalid_input' using errcode = '22023';
  end if;
  -- 4.23: documentos de saúde nunca são lidos
  if v_status = 'lido' and v_label ~* '(exame|relat[óo]rio[s]? m[ée]dico|question[áa]rio cl[íi]nico|sa[úu]de|patologia)' then
    raise exception 'health_document' using errcode = '22023';
  end if;

  -- "Ler de novo": sai o que este ficheiro tinha dado
  select coalesce(array_agg(distinct x.field_id), '{}') into v_affected
  from public.form_field_candidates x where x.request_id = p_request_id and x.source_file_id = p_file_id;
  delete from public.form_field_candidates x where x.request_id = p_request_id and x.source_file_id = p_file_id;
  delete from public.form_coverages c
  where c.request_id = p_request_id and c.source_file_id = p_file_id and c.origin = 'documento' and c.status = 'a_confirmar';

  for v_elem in select e from jsonb_array_elements(coalesce(case when jsonb_typeof(p_reading -> 'fields') = 'array'
                                                               then p_reading -> 'fields' end, '[]'::jsonb)) as e loop
    v_idx := v_idx + 1;
    if jsonb_typeof(v_elem) <> 'object' or jsonb_typeof(v_elem -> 'key') is distinct from 'string'
       or jsonb_typeof(v_elem -> 'value') is distinct from 'string'
       or jsonb_typeof(v_elem -> 'page') is distinct from 'number' then
      raise exception 'invalid_field' using errcode = '22023', detail = v_idx::text;
    end if;
    v_key := v_elem ->> 'key';
    select * into v_info from private.form_key_info(p_request_id, v_key);
    if not v_info.ok or v_info.mediator_only or v_info.item_position is not null then
      raise exception 'invalid_field' using errcode = '22023', detail = left(v_key, 80);
    end if;
    v_value := btrim(v_elem ->> 'value');
    v_fmethod := coalesce(v_elem ->> 'method', v_method);
    v_rlabel := nullif(btrim(coalesce(v_elem ->> 'label', '')), '');
    if v_value = '' or char_length(v_value) > 500 or v_value ~ '[[:cntrl:]]'
       or (v_elem -> 'page')::text !~ '^[0-9]{1,3}$' or (v_elem ->> 'page')::integer not between 1 and 999
       or v_fmethod not in ('pdf_text', 'ocr_mrz', 'ocr_photo')
       or (v_rlabel is not null and (char_length(v_rlabel) > 100 or v_rlabel ~ '[[:cntrl:]]')) then
      raise exception 'invalid_field' using errcode = '22023', detail = v_key;
    end if;
    v_page := (v_elem ->> 'page')::integer;
    begin
      v_box := private.parse_box(v_elem -> 'box');
    exception when others then
      raise exception 'invalid_field' using errcode = '22023', detail = v_key;
    end;
    if not v_key = any (v_keys) then
      v_keys := v_keys || v_key;
    end if;
    v_valid := coalesce(private.value_is_valid(v_info.validator, v_value), false);
    v_field := private.form_field_row(p_request_id, v_key);

    -- mesma chave e valor igual (norm_value) já vindo deste ficheiro = um só candidato
    v_dup_id := null;
    select x.id, x.is_valid into v_dup_id, v_dup_valid
    from public.form_field_candidates x
    where x.field_id = v_field and x.origin = 'documento' and x.source_file_id = p_file_id
      and private.norm_value(x.value) = private.norm_value(v_value)
    limit 1;
    if v_dup_id is not null then
      if not v_dup_valid and v_valid then
        update public.form_field_candidates x
           set value = v_value, is_valid = true, source_method = v_fmethod, source_page = v_page,
               box_x = v_box[1], box_y = v_box[2], box_w = v_box[3], box_h = v_box[4], source_label = v_rlabel
         where x.id = v_dup_id;
      end if;
    else
      insert into public.form_field_candidates (field_id, request_id, value, is_valid, origin, source_method,
                                                source_doc_type, source_file_id, source_page,
                                                box_x, box_y, box_w, box_h, source_label, created_at)
      values (v_field, p_request_id, v_value, v_valid,
              'documento', v_fmethod, v_doc_type, p_file_id, v_page,
              v_box[1], v_box[2], v_box[3], v_box[4], v_rlabel, clock_timestamp());
    end if;
    v_affected := v_affected || v_field;
  end loop;

  v_idx := 0;
  for v_elem in select e from jsonb_array_elements(coalesce(case when jsonb_typeof(p_reading -> 'coverages') = 'array'
                                                               then p_reading -> 'coverages' end, '[]'::jsonb)) as e loop
    v_idx := v_idx + 1;
    if jsonb_typeof(v_elem) <> 'object' or jsonb_typeof(v_elem -> 'page') is distinct from 'number' then
      raise exception 'invalid_input' using errcode = '22023', detail = 'coverage ' || v_idx;
    end if;
    v_canon := v_elem ->> 'canonical_key';
    v_rlabel := nullif(btrim(coalesce(v_elem ->> 'read_label', '')), '');
    v_capital := nullif(btrim(coalesce(v_elem ->> 'capital', '')), '');
    v_franchise := nullif(btrim(coalesce(v_elem ->> 'franchise', '')), '');
    if (v_canon is not null and v_canon !~ '^[a-z][a-z0-9_]{1,59}$')
       or (v_canon is null and v_rlabel is null)
       or (v_rlabel is not null and (char_length(v_rlabel) > 200 or v_rlabel ~ '[[:cntrl:]]'))
       or (v_capital is not null and v_capital !~ '^[0-9]{1,12}(,[0-9]{2})?$')
       or (v_franchise is not null and (char_length(v_franchise) > 60 or v_franchise ~ '[[:cntrl:]]'))
       or (v_elem -> 'page')::text !~ '^[0-9]{1,3}$' or (v_elem ->> 'page')::integer not between 1 and 999 then
      raise exception 'invalid_input' using errcode = '22023', detail = 'coverage ' || v_idx;
    end if;
    begin
      v_box := private.parse_box(v_elem -> 'box');
    exception when others then
      raise exception 'invalid_input' using errcode = '22023', detail = 'coverage ' || v_idx;
    end;
    insert into public.form_coverages (request_id, canonical_key, read_label, capital, franchise, origin,
                                       source_method, source_file_id, source_page, box_x, box_y, box_w, box_h)
    values (p_request_id, v_canon, v_rlabel, v_capital, v_franchise, 'documento', v_method, p_file_id,
            (v_elem ->> 'page')::integer, v_box[1], v_box[2], v_box[3], v_box[4]);
    v_cov := v_cov + 1;
  end loop;

  insert into public.file_readings as r (request_id, file_id, status, doc_type, method, field_count, read_by, read_at)
  values (p_request_id, p_file_id, v_status, v_doc_type, v_method, cardinality(v_keys), v_uid, now())
  on conflict (request_id, file_id) do update
    set status = excluded.status, doc_type = excluded.doc_type, method = excluded.method,
        field_count = excluded.field_count, read_by = excluded.read_by, read_at = excluded.read_at;

  foreach v_id in array (select coalesce(array_agg(distinct a), '{}') from unnest(v_affected) as a) loop
    perform private.resolve_form_field(v_id);
  end loop;

  return query
    select p_file_id, v_status, cardinality(v_keys),
           (select count(*)::integer from public.form_fields f
             where f.request_id = p_request_id and f.source_file_id = p_file_id),
           (select count(*)::integer from public.form_fields f
             where f.request_id = p_request_id and f.in_conflict and f.field_key = any (v_keys)),
           (select count(*)::integer from public.form_field_candidates x
             where x.request_id = p_request_id and x.source_file_id = p_file_id and not x.is_valid),
           v_cov;
end;
$$;

-- -----------------------------------------------------------------------------
-- 5. Permissões (iguais à 004a; repetidas por segurança, idempotentes)
-- -----------------------------------------------------------------------------
revoke execute on function private.norm_value(text) from public, anon, authenticated;
revoke execute on function public.save_document_reading(uuid, uuid, jsonb) from public, anon;
grant execute on function public.save_document_reading(uuid, uuid, jsonb) to authenticated;
