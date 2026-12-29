-- SEG-05: catálogo global só leitura; exercício próprio só do dono.
begin;
\ir support/helpers.psql
select plan(15);
select tests.create_user('a@example.test') as a \gset
select tests.create_user('b@example.test') as b \gset
select (private.catalog_release() -> 'counts' ->> 'exercises')::int as n_exercises,
  (private.catalog_release() -> 'counts' ->> 'equipment')::int as n_equipment \gset
select tests.as_user(:'a');

select is((select count(*)::int from public.exercises), :'n_exercises'::int,
  'SEG-05: usuário autenticado lê o catálogo global');
select is((select count(*)::int from public.equipment), :'n_equipment'::int,
  'SEG-05: usuário autenticado lê os equipamentos');
select is(tests.rows_affected(format($$update public.exercises set name = 'Trocado' where id = %L$$, tests.exercise_id('push-up'))), 0,
  'SEG-05: usuário não altera exercício global');
select is(tests.rows_affected(format('delete from public.exercises where id = %L', tests.exercise_id('push-up'))), 0,
  'SEG-05: usuário não exclui exercício global');
select is(tests.sqlstate_of(format(
  $$insert into public.exercise_muscles (exercise_id, muscle_group_id, role) values (%L, (select id from public.muscle_groups where slug = 'calves'), 'secondary')$$,
  tests.exercise_id('push-up'))), '42501', 'SEG-05: usuário não acrescenta músculo a exercício global');
select is(tests.sqlstate_of($$insert into public.equipment (id, slug, name, category) values (gen_random_uuid(), 'x', 'X', 'floor')$$),
  '42501', 'SEG-05: usuário não cria equipamento');
select is(tests.sqlstate_of($$update public.muscle_groups set name = 'X'$$), '42501', 'SEG-05: usuário não altera grupo muscular');
select is(tests.sqlstate_of($$insert into public.exercises (name, movement_pattern, difficulty, impact, tracks_reps, tracks_time, tracks_load, slug)
  values ('Global falso', 'core', 1, 'low', true, false, false, 'falso')$$), '42501', 'SEG-05: usuário não cria exercício global');
select is(tests.sqlstate_of(format($$insert into public.exercises (owner_id, name, movement_pattern, difficulty, impact, tracks_reps, tracks_time, tracks_load)
  values (%L, 'Em nome de B', 'core', 1, 'low', true, false, false)$$, :'b')), '42501', 'SEG-05: usuário não cria exercício em nome de outro');

insert into public.exercises (id, owner_id, name, movement_pattern, difficulty, impact, tracks_reps, tracks_time, tracks_load)
values ('00000000-0000-4000-8000-0000000000b1', :'a', 'Meu alongamento', 'mobility', 1, 'low', false, true, false);
select is((select owner_id from public.exercises where id = '00000000-0000-4000-8000-0000000000b1'), :'a'::uuid,
  'SEG-05: usuário cria o próprio exercício');
select is(tests.sqlstate_of($$insert into public.exercise_muscles (exercise_id, muscle_group_id, role)
  values ('00000000-0000-4000-8000-0000000000b1', (select id from public.muscle_groups where slug = 'hamstrings'), 'primary')$$),
  null, 'SEG-05: dono acrescenta músculo ao próprio exercício');
select is(tests.sqlstate_of(format($$update public.exercises set owner_id = %L where id = '00000000-0000-4000-8000-0000000000b1'$$, :'b')),
  '42501', 'SEG-05: dono não passa o exercício para outro usuário');
select is(tests.sqlstate_of($$update public.exercises set owner_id = null where id = '00000000-0000-4000-8000-0000000000b1'$$),
  '42501', 'SEG-05: dono não transforma o próprio exercício em global');

select tests.as_user(:'b');
select is((select count(*)::int from public.exercises where id = '00000000-0000-4000-8000-0000000000b1'), 0,
  'SEG-05: outro usuário não vê o exercício próprio');
select is(tests.rows_affected($$update public.exercises set name = 'Meu agora' where id = '00000000-0000-4000-8000-0000000000b1'$$), 0,
  'SEG-05: outro usuário não altera o exercício próprio');

select * from finish();
rollback;
