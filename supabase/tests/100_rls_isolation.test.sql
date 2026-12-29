-- Isolamento por RLS entre dois usuários (decisão 8 e seção 5 do original).
begin;
\ir support/helpers.psql
select plan(15 * 5 + 12 + 22);
select tests.create_user('a@example.test') as a \gset
select tests.create_user('b@example.test') as b \gset
select tests.populate_user(:'a');
select tests.populate_user(:'b');
select id as a_exercise from public.exercises where owner_id = :'a' \gset

-- Comando que copia uma linha de A (com id novo, se houver), preparado pelo dono do banco.
create function tests.copy_sql(t text, uid uuid, key_column text default 'user_id') returns text
language plpgsql
as $$
declare
  j jsonb;
begin
  execute format('select to_jsonb(x) from public.%I x where %I = $1 limit 1', t, key_column) into j using uid;
  if j ? 'id' then
    j := j || jsonb_build_object('id', gen_random_uuid());
  end if;
  return format('insert into public.%I select * from jsonb_populate_record(null::public.%I, %L)', t, t, j);
end;
$$;
create table tests.copies as
  select t, tests.copy_sql(t, :'a') as command from unnest(tests.user_tables()) t;
insert into tests.copies
  select t, format('insert into public.%I select * from jsonb_populate_record(null::public.%I, %L)', t, t,
    (select to_jsonb(x) from public.exercise_muscles x where exercise_id = :'a_exercise' limit 1)) from (values ('exercise_muscles')) v(t)
  union all
  select t, format('insert into public.%I select * from jsonb_populate_record(null::public.%I, %L)', t, t,
    (select to_jsonb(x) || '{"option_group": 2}' from public.exercise_equipment x where exercise_id = :'a_exercise' limit 1)) from (values ('exercise_equipment')) v(t)
  union all
  select t, format('insert into public.%I select * from jsonb_populate_record(null::public.%I, %L)', t, t,
    (select to_jsonb(x) || '{"body_area": "knee"}' from public.exercise_contraindications x where exercise_id = :'a_exercise' limit 1)) from (values ('exercise_contraindications')) v(t);
grant select on tests.copies to authenticated;

select tests.as_user(:'b');

-- SEG-01: em cada tabela do usuário, B não lê, cria, altera nem exclui dados de A.
select is(tests.rows_affected(format('select 1 from public.%I where user_id = %L', t, :'a')), 0,
  format('SEG-01: B não lê %s de A', t)) from unnest(tests.user_tables()) t;
select is(tests.rows_affected(format('update public.%I set user_id = user_id where user_id = %L', t, :'a')), 0,
  format('SEG-01: B não altera %s de A', t)) from unnest(tests.user_tables()) t;
select is(tests.rows_affected(format('delete from public.%I where user_id = %L', t, :'a')), 0,
  format('SEG-01: B não exclui %s de A', t)) from unnest(tests.user_tables()) t;
select is(tests.sqlstate_of(c.command), '42501', format('SEG-01: B não cria %s em nome de A', c.t))
  from tests.copies c where c.t = any (tests.user_tables());
select is(tests.sqlstate_of(format('update public.%I set user_id = %L where user_id = %L', t, :'a', :'b')), '42501',
  format('SEG-01: B não passa %s para A', t)) from unnest(tests.user_tables()) t;

-- SEG-01: exercício próprio de A e suas ligações.
select is(tests.rows_affected(format('select 1 from public.exercises where id = %L', :'a_exercise')), 0,
  'SEG-01: B não lê o exercício próprio de A');
select is(tests.rows_affected(format($$update public.exercises set name = 'Tomado' where id = %L$$, :'a_exercise')), 0,
  'SEG-01: B não altera o exercício próprio de A');
select is(tests.rows_affected(format('delete from public.exercises where id = %L', :'a_exercise')), 0,
  'SEG-01: B não exclui o exercício próprio de A');
select is(tests.rows_affected(format('select 1 from public.%I where exercise_id = %L', t, :'a_exercise')), 0,
  format('SEG-01: B não lê %s do exercício de A', t))
  from unnest(array['exercise_muscles', 'exercise_equipment', 'exercise_contraindications']) t;
select is(tests.rows_affected(format('delete from public.%I where exercise_id = %L', t, :'a_exercise')), 0,
  format('SEG-01: B não exclui %s do exercício de A', t))
  from unnest(array['exercise_muscles', 'exercise_equipment', 'exercise_contraindications']) t;
select is(tests.sqlstate_of(c.command), '42501', format('SEG-01: B não cria %s no exercício de A', c.t))
  from tests.copies c where c.t like 'exercise\_%';

-- SEG-04: anônimo não acessa nenhuma tabela.
select tests.as_anon();
select is(tests.sqlstate_of(format('select 1 from public.%I limit 1', t)), '42501', format('SEG-04: anônimo não lê %s', t))
  from unnest(tests.user_tables() || array[
    'exercises', 'exercise_muscles', 'exercise_equipment', 'exercise_contraindications',
    'muscle_groups', 'equipment', 'exercise_families'
  ]) t;

select * from finish();
rollback;
