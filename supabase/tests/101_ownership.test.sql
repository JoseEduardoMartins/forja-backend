-- SEG-03: registro filho não aponta para dado de outro usuário (chaves compostas e gatilho de exercício).
begin;
\ir support/helpers.psql
select plan(13);
select tests.create_user('a@example.test') as a \gset
select tests.create_user('b@example.test') as b \gset
select tests.populate_user(:'a');
select id as a_env from public.training_environments where user_id = :'a' \gset
select id as a_plan from public.workout_plans where user_id = :'a' \gset
select id as a_workout from public.workouts where user_id = :'a' \gset
select id as a_we from public.workout_exercises where user_id = :'a' \gset
select id as a_session from public.workout_sessions where user_id = :'a' \gset
select id as a_se from public.session_exercises where user_id = :'a' \gset
select id as a_exercise from public.exercises where owner_id = :'a' \gset

-- Dados de B preparados antes, para que cada tentativa troque uma só referência.
select tests.make_environment(:'b') as b_env \gset
select tests.make_plan(:'b') as b_plan \gset
select tests.make_workout(:'b', :'b_plan') as b_workout \gset
select tests.make_workout_exercise(:'b', :'b_workout') as b_we \gset
select tests.make_session(:'b') as b_session \gset
select tests.make_session_exercise(:'b', :'b_session') as b_se \gset
select tests.as_user(:'b');

select is(tests.sqlstate_of(format($$insert into public.workouts (user_id, plan_id, name, position) values (%L, %L, 'X', 1)$$, :'b', :'a_plan')),
  '23503', 'SEG-03: treino de B não entra no plano de A');
select is(tests.sqlstate_of(format('update public.workouts set environment_id = %L where id = %L', :'a_env', :'b_workout')),
  '23503', 'SEG-03: treino de B não usa o ambiente de A');
select is(tests.sqlstate_of(format('select tests.make_workout_exercise(%L, %L)', :'b', :'a_workout')),
  '23503', 'SEG-03: exercício de B não entra no treino de A');
select is(tests.sqlstate_of(format(
  'insert into public.environment_equipment (environment_id, equipment_id, user_id) values (%L, (select id from public.equipment where slug = %L), %L)',
  :'a_env', 'mat', :'b')), '23503', 'SEG-03: B não marca equipamento no ambiente de A');
select is(tests.sqlstate_of(format('update public.workout_sessions set workout_id = %L where id = %L', :'a_workout', :'b_session')),
  '23503', 'SEG-03: sessão de B não aponta para o treino de A');
select is(tests.sqlstate_of(format('select tests.make_session_exercise(%L, %L)', :'b', :'a_session')),
  '23503', 'SEG-03: exercício de B não entra na sessão de A');
select is(tests.sqlstate_of(format('update public.session_exercises set workout_exercise_id = %L where id = %L', :'a_we', :'b_se')),
  '23503', 'SEG-03: exercício da sessão de B não aponta para o treino de A');
select is(tests.sqlstate_of(format('select tests.make_set(%L, %L)', :'b', :'a_se')),
  '23503', 'SEG-03: série de B não entra na sessão de A');
select is(tests.sqlstate_of(format(
  $$insert into public.progression_suggestions (user_id, workout_exercise_id, session_exercise_id, action, reason_code, message, algorithm_version)
    values (%L, %L, %L, 'maintain', 'x', 'Mantenha.', '1')$$, :'b', :'a_we', :'b_se')),
  '23503', 'SEG-03: sugestão de B não aponta para o treino de A');

-- Exercício próprio de A não pode ser usado por B.
select is(tests.sqlstate_of(format('update public.workout_exercises set exercise_id = %L where id = %L', :'a_exercise', :'b_we')),
  '42501', 'SEG-03: treino de B não usa o exercício próprio de A');
select is(tests.sqlstate_of(format('update public.session_exercises set exercise_id = %L where id = %L', :'a_exercise', :'b_se')),
  '42501', 'SEG-03: sessão de B não usa o exercício próprio de A');
select is(tests.sqlstate_of(format(
  $$insert into public.user_exercise_preferences (user_id, exercise_id, preference) values (%L, %L, 'favorite')$$, :'b', :'a_exercise')),
  '42501', 'SEG-03: B não favorita o exercício próprio de A');
select is(tests.sqlstate_of(format(
  $$insert into public.progression_suggestions (user_id, workout_exercise_id, session_exercise_id, action, suggested_exercise_id, reason_code, message, algorithm_version)
    values (%L, %L, %L, 'harder_variation', %L, 'x', 'Tente.', '1')$$, :'b', :'b_we', :'b_se', :'a_exercise')),
  '42501', 'SEG-03: sugestão de B não indica o exercício próprio de A');

select * from finish();
rollback;
