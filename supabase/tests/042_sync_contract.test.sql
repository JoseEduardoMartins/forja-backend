-- SIN-29: a lista de tabelas e colunas sincronizadas é a mesma no arquivo do contrato
-- (contracts/sync-tables.ts, usado pelo SQLite do app), na RPC e nas tabelas do Postgres.
begin;
\ir support/helpers.psql
\ir support/sync-tables.generated.psql
select plan(1 + 22 + 1 + 19);

select set_eq(
  'select table_name, position::int, key_columns, columns, push, push_columns, owner_column from private.sync_tables',
  'select table_name, position, key_columns, columns, push, push_columns, owner_column from tests.expected_sync_tables',
  'SIN-29: private.sync_tables é igual a contracts/sync-tables.ts');

select is(
  (select array_agg(a.attname::text order by a.attname) from pg_attribute a
   where a.attrelid = format('public.%I', s.table_name)::regclass and a.attnum > 0 and not a.attisdropped),
  (select array_agg(c order by c) from unnest(s.columns) c),
  format('SIN-29: %s tem exatamente as colunas do contrato', s.table_name))
from private.sync_tables s order by s.position;

select is(
  (select coalesce(array_agg(c.relname::text order by c.relname), '{}') from pg_class c join pg_namespace n on n.oid = c.relnamespace
   where n.nspname = 'public' and c.relkind = 'r' and c.relname not in (select table_name from private.sync_tables)),
  array['processed_mutations'],
  'SIN-29: toda tabela de public está no contrato, salvo o registro de envios');

-- Ida e volta: o que o recebimento devolve, filtrado às colunas de envio, é aceito e não muda a linha.
create function tests.round_trip(t text, uid uuid) returns text
language plpgsql
as $$
declare
  spec private.sync_tables;
  r jsonb;
  before jsonb;
  after jsonb;
  status text;
  problems text[] := '{}';
  key_filter text;
begin
  select * into spec from private.sync_tables where table_name = t;
  select coalesce(jsonb_agg(x), '[]') into before from jsonb_array_elements(public.sync_pull(t, null, null, 500) -> 'rows') x
  where case
    when t = 'exercises' then x ->> 'owner_id' = uid::text
    when t like 'exercise\_%' then (x ->> 'exercise_id')::uuid in (select id from public.exercises where owner_id = uid)
    else true
  end;
  if jsonb_array_length(before) = 0 then
    return 'nenhuma linha para testar';
  end if;
  for r in select value from jsonb_array_elements(before) loop
    status := tests.push_one(tests.mutation(t,
      (select jsonb_object_agg(k, v) from jsonb_each(r) e(k, v) where k = any (spec.push_columns) or k = any (spec.key_columns))));
    if status <> 'applied' then
      problems := problems || format('%s: %s', r, status);
    end if;
  end loop;
  select coalesce(jsonb_agg(x), '[]') into after from jsonb_array_elements(public.sync_pull(t, null, null, 500) -> 'rows') x
  where exists (select 1 from jsonb_array_elements(before) b where b = x);
  if jsonb_array_length(after) <> jsonb_array_length(before) then
    problems := problems || 'linhas mudaram depois do envio'::text;
  end if;
  return nullif(array_to_string(problems, '; '), '');
end;
$$;
grant execute on function tests.round_trip(text, uuid) to authenticated;

select tests.create_user('a@example.test') as a \gset
select tests.populate_user(:'a');
select tests.as_user(:'a');
select is(tests.round_trip(table_name, :'a'), null, format('SIN-29: %s vai e volta pela RPC sem mudar', table_name))
  from private.sync_tables where push order by position;

select * from finish();
rollback;
