-- Execução: sessões, exercícios da sessão, séries e sugestões de progressão.
-- A sessão copia nome, controles e metas ao iniciar: editar o treino nunca altera o passado.

create table public.workout_sessions (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users (id) on delete cascade,
  workout_id uuid,
  environment_id uuid,
  environment_snapshot jsonb check (environment_snapshot is null or jsonb_typeof(environment_snapshot) = 'object'),
  workout_name_snapshot text not null check (length(workout_name_snapshot) between 1 and 100),
  status text not null check (status in ('in_progress', 'completed', 'abandoned')),
  started_at timestamptz not null,
  finished_at timestamptz,
  notes text check (length(notes) <= 2000),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  deleted_at timestamptz,
  unique (id, user_id),
  -- Excluir o treino ou o ambiente não apaga sessões.
  foreign key (workout_id, user_id) references public.workouts (id, user_id) on delete set null (workout_id),
  foreign key (environment_id, user_id) references public.training_environments (id, user_id)
    on delete set null (environment_id),
  constraint workout_sessions_finished check (
    case status
      when 'in_progress' then finished_at is null
      when 'completed' then finished_at is not null
      else true
    end
  ),
  constraint workout_sessions_order check (finished_at is null or finished_at >= started_at)
);
-- Sem índice de "uma sessão em andamento": a regra vale no aparelho (continuação, seção 2.4).
create index workout_sessions_user_started on public.workout_sessions (user_id, started_at desc);
create index workout_sessions_workout on public.workout_sessions (workout_id, user_id);
create index workout_sessions_environment on public.workout_sessions (environment_id, user_id);

-- Sessão finalizada nunca volta para "em andamento" (SIN-09): o status final é mantido.
create function private.keep_finished_session() returns trigger
language plpgsql
set search_path = ''
as $$
begin
  if old.status <> 'in_progress' and new.status = 'in_progress' then
    new.status := old.status;
    new.finished_at := old.finished_at;
  end if;
  return new;
end;
$$;
revoke all on function private.keep_finished_session() from public;
create trigger trg_20_keep_finished before update on public.workout_sessions
  for each row execute function private.keep_finished_session();

create table public.session_exercises (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users (id) on delete cascade,
  session_id uuid not null,
  -- Sem cascata: exercício com histórico é desativado, não apagado (CAT-09).
  exercise_id uuid not null references public.exercises (id),
  workout_exercise_id uuid,
  exercise_name_snapshot text not null check (length(exercise_name_snapshot) between 1 and 100),
  position smallint not null check (position between 0 and 100),
  prescription_snapshot jsonb not null check (private.is_valid_prescription(prescription_snapshot)),
  effort text check (effort in ('easy', 'right', 'hard')),
  had_pain boolean not null default false,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  deleted_at timestamptz,
  unique (id, user_id),
  foreign key (session_id, user_id) references public.workout_sessions (id, user_id) on delete cascade,
  foreign key (workout_exercise_id, user_id) references public.workout_exercises (id, user_id)
    on delete set null (workout_exercise_id)
);
create index session_exercises_session on public.session_exercises (session_id, user_id);
create index session_exercises_exercise on public.session_exercises (exercise_id);
create index session_exercises_workout_exercise on public.session_exercises (workout_exercise_id, user_id);

create trigger trg_20_exercise_visible before insert or update of exercise_id, user_id
  on public.session_exercises
  for each row execute function private.assert_exercise_visible('exercise_id');

create table public.session_sets (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users (id) on delete cascade,
  session_exercise_id uuid not null,
  set_number smallint not null check (set_number between 1 and 50),
  is_warmup boolean not null default false,
  reps smallint check (reps between 0 and 1000),
  duration_s integer check (duration_s between 0 and 86400),
  load_kg numeric(6, 2) check (load_kg between 0 and 1000),
  completed_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  deleted_at timestamptz,
  -- Sem unicidade de set_number: séries de dois aparelhos são mantidas (SIN-10).
  foreign key (session_exercise_id, user_id) references public.session_exercises (id, user_id) on delete cascade
);
create index session_sets_session_exercise on public.session_sets (session_exercise_id, user_id);

-- Valor preenchido de um controle desligado na prescrição da sessão é recusado (CTL-11).
create function private.validate_session_set() returns trigger
language plpgsql
set search_path = ''
as $$
declare
  snapshot jsonb;
begin
  select se.prescription_snapshot into snapshot
  from public.session_exercises se
  where se.id = new.session_exercise_id and se.user_id = new.user_id;
  if snapshot is null then
    return new; -- a chave estrangeira recusa a linha
  end if;
  if new.reps is not null and not (snapshot ->> 'tracks_reps')::boolean then
    raise exception 'repetições não são registradas neste exercício' using errcode = '23514';
  end if;
  if new.duration_s is not null and not (snapshot ->> 'tracks_time')::boolean then
    raise exception 'tempo não é registrado neste exercício' using errcode = '23514';
  end if;
  if new.load_kg is not null and not (snapshot ->> 'tracks_load')::boolean then
    raise exception 'carga não é registrada neste exercício' using errcode = '23514';
  end if;
  return new;
end;
$$;
revoke all on function private.validate_session_set() from public;
create trigger trg_20_validate_set before insert or update on public.session_sets
  for each row execute function private.validate_session_set();

create table public.progression_suggestions (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users (id) on delete cascade,
  workout_exercise_id uuid not null,
  -- Uma sugestão por exercício da sessão (PRO-46).
  session_exercise_id uuid not null unique,
  action text not null check (
    action in ('increase', 'maintain', 'decrease', 'swap', 'harder_variation', 'easier_variation')
  ),
  variable text check (variable in ('load', 'reps', 'time')),
  current_value numeric(8, 2) check (current_value >= 0),
  suggested_value numeric(8, 2) check (suggested_value >= 0),
  suggested_exercise_id uuid references public.exercises (id),
  reason_code text not null check (length(reason_code) between 1 and 60),
  status text not null default 'pending' check (status in ('pending', 'accepted', 'dismissed')),
  algorithm_version text not null check (length(algorithm_version) between 1 and 40),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  deleted_at timestamptz,
  foreign key (workout_exercise_id, user_id) references public.workout_exercises (id, user_id) on delete cascade,
  foreign key (session_exercise_id, user_id) references public.session_exercises (id, user_id) on delete cascade,
  constraint progression_suggestions_variation check (
    case
      when action in ('harder_variation', 'easier_variation') then suggested_exercise_id is not null
      when action in ('increase', 'decrease', 'maintain') then suggested_exercise_id is null
      else true
    end
  ),
  constraint progression_suggestions_change check (
    action not in ('increase', 'decrease') or (variable is not null and suggested_value is not null)
  )
);
create index progression_suggestions_workout_exercise on public.progression_suggestions (workout_exercise_id, user_id);
create index progression_suggestions_suggested on public.progression_suggestions (suggested_exercise_id);

create trigger trg_20_suggested_exercise_visible before insert or update of suggested_exercise_id, user_id
  on public.progression_suggestions
  for each row execute function private.assert_exercise_visible('suggested_exercise_id');

do $$
declare
  t text;
begin
  foreach t in array array['workout_sessions', 'session_exercises', 'session_sets', 'progression_suggestions'] loop
    perform private.track_changes(format('public.%I', t)::regclass, true);
    execute format('create index %I on public.%I (user_id, updated_at)', t || '_user_updated', t);
  end loop;
end;
$$;
