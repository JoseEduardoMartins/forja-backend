-- Excluir a conta apaga todos os dados do usuário (seção 5 do original, USR-05 e SEG-11).
begin;
\ir support/helpers.psql
select plan(8);
select tests.create_user('a@example.test') as a \gset
select tests.create_user('b@example.test') as b \gset
select tests.populate_user(:'a');
select tests.populate_user(:'b');

-- Linhas do usuário em todas as tabelas, inclusive os exercícios próprios e suas ligações.
create function tests.rows_of(uid uuid) returns int
language plpgsql
as $$
declare
  t text;
  n int;
  total int := 0;
begin
  foreach t in array tests.user_tables() loop
    execute format('select count(*) from public.%I where user_id = $1', t) into n using uid;
    total := total + n;
  end loop;
  select total + count(*) into total from public.exercises where owner_id = uid;
  select total + count(*) into total from public.exercise_muscles m join public.exercises e on e.id = m.exercise_id where e.owner_id = uid;
  return total;
end;
$$;
grant execute on function tests.rows_of(uuid) to authenticated;

create function tests.tables_without_rows(uid uuid) returns text[]
language plpgsql
as $$
declare
  t text;
  found_row boolean;
  missing text[] := '{}';
begin
  foreach t in array tests.user_tables() loop
    execute format('select exists (select 1 from public.%I where user_id = $1)', t) into found_row using uid;
    if not found_row then missing := missing || t; end if;
  end loop;
  return missing;
end;
$$;

select tests.rows_of(:'b') as b_rows \gset
select is(tests.tables_without_rows(:'a'), '{}'::text[], 'USR-05: A tem dados em todas as tabelas antes de excluir');

select tests.as_anon();
select is(tests.sqlstate_of('select public.delete_my_account()'), '42501', 'SEG-11: anônimo não pode excluir conta');

select tests.as_user(:'a');
select lives_ok('select public.delete_my_account()', 'USR-05: A exclui a própria conta');

select tests.as_owner();
select is(tests.rows_of(:'a'), 0, 'USR-05: nenhum dado de A sobra em nenhuma tabela');
select is((select count(*)::int from auth.users where id = :'a'), 0, 'USR-05: a conta de A não existe mais');
select is(tests.rows_of(:'b'), :'b_rows'::int, 'USR-05: os dados de B continuam intactos');
select is((select count(*)::int from auth.users where id = :'b'), 1, 'SEG-11: a conta de B continua');
select is((select count(*)::int from public.exercises where owner_id is null), (private.catalog_release() -> 'counts' ->> 'exercises')::int,
  'USR-05: o catálogo global continua inteiro');

select * from finish();
rollback;
