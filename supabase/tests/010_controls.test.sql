-- Controles opcionais no banco (seção 2 do original). CTL-08: mesma tabela de casos do app.
begin;
\ir support/helpers.psql
\ir support/controls-cases.generated.psql

-- Tenta gravar a prescrição; devolve null se aceitou ou o SQLSTATE do erro.
create function tests.try_workout_exercise(workout uuid, uid uuid, data jsonb) returns text
language plpgsql
as $$
begin
  perform tests.make_workout_exercise(uid, workout, 'push-up', data);
  return null;
exception when others then
  return sqlstate;
end;
$$;

create function tests.try_snapshot(session uuid, uid uuid, data jsonb) returns text
language plpgsql
as $$
begin
  perform tests.make_session_exercise(uid, session, 'push-up', null, data);
  return null;
exception when others then
  return sqlstate;
end;
$$;

create function tests.try_set(uid uuid, se uuid, reps int, duration int, load numeric) returns text
language plpgsql
as $$
begin
  perform tests.make_set(uid, se, reps, duration, load);
  return null;
exception when others then
  return sqlstate;
end;
$$;

select plan((select count(*)::int * 2 from tests.control_cases) + 14);

select tests.create_user('a@example.test') as a \gset
select tests.make_plan(:'a') as plan \gset
select tests.make_workout(:'a', :'plan') as workout \gset
select tests.make_session(:'a') as session \gset

-- CTL-08 (Postgres): workout_exercises e a cópia na sessão aceitam e recusam os mesmos casos.
select is(
  tests.try_workout_exercise(:'workout', :'a', row_data),
  case when valid then null else '23514' end,
  format('%s (treino): %s', rule, description)
) from tests.control_cases order by n;

select is(
  tests.try_snapshot(:'session', :'a', row_data),
  case when valid then null else '23514' end,
  format('%s (cópia na sessão): %s', rule, description)
) from tests.control_cases order by n;

-- CTL-01 também no catálogo: exercício próprio só com carga é recusado.
select throws_ok(
  format($$insert into public.exercises (owner_id, name, movement_pattern, difficulty, impact, tracks_reps, tracks_time, tracks_load)
    values (%L, 'Só carga', 'isolation', 1, 'low', false, false, true)$$, :'a'),
  '23514', null, 'CTL-01: exercício só com carga é recusado no catálogo');

-- CTL-11: a série só aceita valores dos controles ligados na cópia da prescrição.
select tests.make_session_exercise(:'a', :'session') as se_reps \gset
select tests.make_session_exercise(:'a', :'session', 'plank', null,
  tests.reps_snapshot() || '{"reps_min": 3, "reps_max": 5, "tracks_time": true, "duration_min_s": 10, "duration_max_s": 20}') as se_plank \gset
select tests.make_session_exercise(:'a', :'session', 'barbell-bench-press', null,
  tests.reps_snapshot() || '{"tracks_load": true, "load_mode": "total", "target_load_kg": 40}') as se_bench \gset

select is(tests.try_set(:'a', :'se_reps', 10, null, null), null, 'CTL-11: flexão aceita repetições');
select is(tests.try_set(:'a', :'se_reps', 10, null, 20), '23514', 'CTL-11: flexão recusa carga');
select is(tests.try_set(:'a', :'se_reps', 10, 30, null), '23514', 'CTL-11: flexão recusa tempo');
select is(tests.try_set(:'a', :'se_plank', 4, 20, null), null, 'CTL-11: prancha aceita repetições e tempo');
select is(tests.try_set(:'a', :'se_plank', 4, 20, 0), '23514', 'CTL-11: prancha recusa carga, mesmo 0 kg');
select is(tests.try_set(:'a', :'se_bench', 8, null, 40), null, 'CTL-11: supino aceita repetições e carga');
select is(tests.try_set(:'a', :'se_bench', 8, 45, 40), '23514', 'CTL-11: supino recusa tempo');
select is(tests.try_set(:'a', :'se_bench', null, null, 40), null, 'CTL-11: série pode ficar sem um valor ligado ainda não preenchido');

-- CTL-02: controle desligado fica NULL na série gravada.
select tests.make_set(:'a', :'se_plank', 4, 20, null) as plank_set \gset
select is((select load_kg from public.session_sets where id = :'plank_set'), null,
  'CTL-02: prancha sem carga grava load_kg NULL, não 0');

-- CTL-09: valores registrados nunca negativos.
select is(tests.try_set(:'a', :'se_bench', -1, null, 40), '23514', 'CTL-09: repetições negativas recusadas na série');
select is(tests.try_set(:'a', :'se_bench', 8, null, -5), '23514', 'CTL-09: carga negativa recusada na série');
select is(tests.try_set(:'a', :'se_plank', 4, -20, null), '23514', 'CTL-09: tempo negativo recusado na série');

-- CTL-12: a cópia da prescrição recusa load_mode desconhecido mesmo com tudo mais certo.
select is(
  tests.try_snapshot(:'session', :'a', tests.reps_snapshot() || '{"tracks_load": true, "load_mode": "lbs"}'),
  '23514', 'CTL-12: cópia na sessão recusa load_mode desconhecido');

select * from finish();
rollback;
