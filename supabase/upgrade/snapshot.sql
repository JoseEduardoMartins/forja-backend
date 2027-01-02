-- Foto de todas as linhas do esquema public antes de aplicar as migrações novas: tabela, chave
-- primária e a linha inteira em jsonb. Fica no esquema upgrade_check até o fim do teste.
create schema upgrade_check;
create table upgrade_check.snapshot (table_name text not null, pk jsonb not null, row_data jsonb not null);

do $$
declare
  t record;
  pk_columns text[];
begin
  for t in
    select c.relname as name
      from pg_class c join pg_namespace n on n.oid = c.relnamespace
     where n.nspname = 'public' and c.relkind = 'r'
     order by c.relname
  loop
    select array_agg(a.attname::text order by k.ord)
      into pk_columns
      from pg_index i
      cross join lateral unnest(i.indkey) with ordinality as k(attnum, ord)
      join pg_attribute a on a.attrelid = i.indrelid and a.attnum = k.attnum
     where i.indrelid = format('public.%I', t.name)::regclass and i.indisprimary;
    if pk_columns is null then
      raise exception 'tabela sem chave primária: public.%', t.name;
    end if;
    execute format(
      'insert into upgrade_check.snapshot (table_name, pk, row_data)
       select %L, jsonb_build_object(%s), to_jsonb(r) from public.%I r',
      t.name,
      (select string_agg(format('%L, r.%I', c, c), ', ') from unnest(pk_columns) c),
      t.name
    );
  end loop;
end;
$$;
