-- Histórico imutável (decisão 6 do original) e exercícios com histórico.
begin;
\ir support/helpers.psql
select plan(13);
select tests.create_user('a@example.test') as a \gset
select tests.make_plan(:'a') as plan \gset
select tests.make_workout(:'a', :'plan') as workout \gset
select tests.make_workout_exercise(:'a', :'workout') as we \gset
select tests.make_session(:'a', :'workout', 'completed') as session \gset
select tests.make_session_exercise(:'a', :'session', 'push-up', :'we') as se \gset
select tests.make_set(:'a', :'se', 11) as set_id \gset

-- EXE-03: editar o treino não altera a sessão.
update public.workouts set name = 'Treino renomeado' where id = :'workout';
update public.workout_exercises set sets = 5, reps_min = 15, reps_max = 20 where id = :'we';
select is((select workout_name_snapshot from public.workout_sessions where id = :'session'), 'Treino A',
  'EXE-03: renomear o treino não muda o nome guardado na sessão');
select is((select prescription_snapshot from public.session_exercises where id = :'se'), tests.reps_snapshot(),
  'EXE-03: mudar séries e faixa do treino não muda a prescrição guardada na sessão');

-- EXE-03: excluir o treino (ou o plano) não apaga a sessão nem as séries.
delete from public.workout_plans where id = :'plan';
select is((select count(*)::int from public.workout_sessions where id = :'session'), 1,
  'EXE-03: excluir o plano não apaga a sessão');
select is((select workout_id from public.workout_sessions where id = :'session'), null,
  'EXE-03: a sessão perde só a ligação com o treino excluído');
select is((select workout_exercise_id from public.session_exercises where id = :'se'), null,
  'EXE-03: o exercício da sessão perde só a ligação com o treino excluído');
select is((select reps from public.session_sets where id = :'set_id'), 11::smallint,
  'EXE-03: as séries registradas continuam');

-- CAT-09: exercício com histórico é desativado, não apagado.
insert into public.exercises (id, owner_id, name, movement_pattern, difficulty, impact, tracks_reps, tracks_time, tracks_load)
values ('00000000-0000-4000-8000-0000000000a1', :'a', 'Meu exercício', 'core', 1, 'low', true, false, false),
       ('00000000-0000-4000-8000-0000000000a2', :'a', 'Sem uso', 'core', 1, 'low', true, false, false);
insert into public.session_exercises (user_id, session_id, exercise_id, exercise_name_snapshot, position, prescription_snapshot)
values (:'a', :'session', '00000000-0000-4000-8000-0000000000a1', 'Meu exercício', 1, tests.reps_snapshot());
select is(tests.sqlstate_of($$delete from public.exercises where id = '00000000-0000-4000-8000-0000000000a1'$$),
  '23503', 'CAT-09: exercício com histórico não pode ser apagado');
select is(tests.sqlstate_of($$update public.exercises set is_active = false where id = '00000000-0000-4000-8000-0000000000a1'$$),
  null, 'CAT-09: exercício com histórico pode ser desativado');
select is(tests.sqlstate_of($$delete from public.exercises where id = '00000000-0000-4000-8000-0000000000a2'$$),
  null, 'CAT-09: exercício sem histórico pode ser apagado');
select is(tests.sqlstate_of(format($$delete from public.exercises where id = %L$$, tests.exercise_id('push-up'))),
  '23503', 'CAT-09: exercício global com histórico não pode ser apagado');

-- PRO-46: uma sugestão por exercício da sessão.
select tests.make_plan(:'a') as plan2 \gset
select tests.make_workout(:'a', :'plan2') as workout2 \gset
select tests.make_workout_exercise(:'a', :'workout2') as we2 \gset
update public.session_exercises set workout_exercise_id = :'we2' where id = :'se';
insert into public.progression_suggestions (user_id, workout_exercise_id, session_exercise_id, action, reason_code, message, algorithm_version)
values (:'a', :'we2', :'se', 'maintain', 'approach_max', 'Mantenha.', '1');
select is(tests.sqlstate_of(format(
  $$insert into public.progression_suggestions (user_id, workout_exercise_id, session_exercise_id, action, reason_code, message, algorithm_version)
    values (%L, %L, %L, 'maintain', 'approach_max', 'Mantenha.', '1')$$, :'a', :'we2', :'se')),
  '23505', 'PRO-46: uma segunda sugestão para o mesmo exercício da sessão é recusada');

-- PRO-41: toda sugestão guarda o texto do motivo.
select tests.make_session_exercise(:'a', :'session', 'push-up', :'we2') as se2 \gset
select is(tests.sqlstate_of(format(
  $$insert into public.progression_suggestions (user_id, workout_exercise_id, session_exercise_id, action, reason_code, algorithm_version)
    values (%L, %L, %L, 'maintain', 'within_range', '1')$$, :'a', :'we2', :'se2')),
  '23502', 'PRO-41: sugestão sem o texto do motivo é recusada');
select is(tests.sqlstate_of(format(
  $$insert into public.progression_suggestions (user_id, workout_exercise_id, session_exercise_id, action, reason_code, message, algorithm_version)
    values (%L, %L, %L, 'maintain', 'within_range', '', '1')$$, :'a', :'we2', :'se2')),
  '23514', 'PRO-41: sugestão com o texto vazio é recusada');

select * from finish();
rollback;
