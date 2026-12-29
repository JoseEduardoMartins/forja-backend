-- Recebimento por páginas (continuação, seção 2.3).
--
-- Devolve as linhas de uma tabela em ordem de (updated_at, chave primária), depois do cursor dado.
-- Exclusões chegam como linhas com deleted_at. A RLS decide o que cada usuário vê: os próprios
-- dados, o catálogo global e os próprios exercícios.
--
-- O cursor é { updated_at, key }, copiado de "next" da página anterior. Guarde updated_at como
-- texto: ele tem microssegundos, que um Date do JavaScript perderia. Voltar 5 minutos no cursor a
-- cada ciclo é papel do app; aplicar a mesma linha duas vezes é inofensivo.
create function public.sync_pull(
  table_name text,
  after_updated_at timestamptz default null,
  after_key jsonb default null,
  page_size int default 200
) returns jsonb
language plpgsql
security invoker
set search_path = ''
as $$
declare
  spec private.sync_tables;
  page_limit int := least(greatest(coalesce(page_size, 200), 1), 500);
  order_by text;
  filter text := '';
  page jsonb;
  total int;
  last jsonb;
begin
  if auth.uid() is null then
    raise exception 'é preciso estar autenticado' using errcode = '42501';
  end if;
  select * into spec from private.sync_tables s where s.table_name = sync_pull.table_name;
  if not found then
    raise exception 'tabela não sincronizada: %', sync_pull.table_name using errcode = '22023';
  end if;

  order_by := 'updated_at, ' || (select string_agg(format('%I', k), ', ' order by i) from unnest(spec.key_columns) with ordinality u(k, i));
  if after_updated_at is not null then
    if jsonb_typeof(after_key) is distinct from 'array' or jsonb_array_length(after_key) <> cardinality(spec.key_columns) then
      raise exception 'cursor inválido: a chave precisa ter % valor(es)', cardinality(spec.key_columns) using errcode = '22023';
    end if;
    -- Cada valor da chave volta ao tipo da coluna, para comparar na mesma ordem do índice.
    filter := format('where (%s) > ($1, %s)', order_by, (
      select string_agg(format('($2 ->> %s)::%s', i - 1, format_type(a.atttypid, a.atttypmod)), ', ' order by i)
      from unnest(spec.key_columns) with ordinality u(k, i)
      join pg_catalog.pg_attribute a on a.attrelid = format('public.%I', spec.table_name)::regclass and a.attname = u.k
    ));
  elsif after_key is not null then
    raise exception 'cursor inválido: falta updated_at' using errcode = '22023';
  end if;

  execute format(
    'select coalesce(jsonb_agg(to_jsonb(t) order by %s), ''[]''), count(*) from (select * from public.%I %s order by %s limit $3) t',
    order_by, spec.table_name, filter, order_by
  ) into page, total using after_updated_at, after_key, page_limit + 1;

  if total > page_limit then
    page := page - page_limit;
  end if;
  last := page -> -1;
  return jsonb_build_object(
    'rows', page,
    'has_more', total > page_limit,
    'next', case when last is null then null else jsonb_build_object(
      'updated_at', last -> 'updated_at',
      'key', (select jsonb_agg(last -> k order by i) from unnest(spec.key_columns) with ordinality u(k, i))
    ) end
  );
end;
$$;

revoke all on function public.sync_pull(text, timestamptz, jsonb, int) from public, anon;
grant execute on function public.sync_pull(text, timestamptz, jsonb, int) to authenticated;
