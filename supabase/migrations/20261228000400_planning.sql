-- Planejamento: planos, treinos (dias) e exercícios prescritos.

create table public.workout_plans (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users (id) on delete cascade,
  name text not null check (length(name) between 1 and 100),
  status text not null check (status in ('active', 'archived')),
  source text not null check (source in ('generated', 'manual')),
  seed text check (length(seed) <= 100),
  generator_version text check (length(generator_version) <= 40),
  generation_input jsonb check (generation_input is null or jsonb_typeof(generation_input) = 'object'),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  deleted_at timestamptz,
  unique (id, user_id),
  -- Plano gerado guarda semente, versão e entrada para ser reproduzível (decisão 3 do original).
  constraint workout_plans_generated_is_reproducible check (
    source <> 'generated' or (seed is not null and generator_version is not null and generation_input is not null)
  )
);
-- Um plano ativo por usuário (decisão 24); a RPC arquiva o anterior na mesma transação.
create unique index workout_plans_one_active on public.workout_plans (user_id)
  where status = 'active' and deleted_at is null;

create table public.workouts (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users (id) on delete cascade,
  plan_id uuid not null,
  name text not null check (length(name) between 1 and 100),
  position smallint not null check (position between 0 and 20),
  estimated_minutes smallint check (estimated_minutes between 1 and 600),
  environment_id uuid,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  deleted_at timestamptz,
  unique (id, user_id),
  foreign key (plan_id, user_id) references public.workout_plans (id, user_id) on delete cascade,
  -- Excluir o ambiente não apaga o treino: ele passa a pedir um novo ambiente (AMB-09).
  foreign key (environment_id, user_id) references public.training_environments (id, user_id)
    on delete set null (environment_id)
);
create index workouts_plan on public.workouts (plan_id, user_id);
create index workouts_environment on public.workouts (environment_id, user_id);

create table public.workout_exercises (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users (id) on delete cascade,
  workout_id uuid not null,
  exercise_id uuid not null references public.exercises (id),
  position smallint not null check (position between 0 and 100),
  sets smallint not null check (sets between 1 and 10),
  tracks_reps boolean not null,
  tracks_time boolean not null,
  tracks_load boolean not null,
  load_mode text check (load_mode in ('total', 'per_side', 'added', 'assisted')),
  reps_min smallint,
  reps_max smallint,
  duration_min_s integer,
  duration_max_s integer,
  target_load_kg numeric(6, 2),
  rest_s smallint not null default 60 check (rest_s between 0 and 1800),
  notes text check (length(notes) <= 1000),
  is_locked boolean not null default false,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  deleted_at timestamptz,
  unique (id, user_id),
  foreign key (workout_id, user_id) references public.workouts (id, user_id) on delete cascade,
  -- Seção 2 do original: repetições ou tempo; controle desligado é NULL, nunca 0.
  constraint workout_exercises_reps_or_time check (tracks_reps or tracks_time),
  constraint workout_exercises_reps_range check (
    case when tracks_reps
      then reps_min is not null and reps_max is not null and reps_min >= 1 and reps_min <= reps_max and reps_max <= 100
      else reps_min is null and reps_max is null
    end
  ),
  constraint workout_exercises_duration_range check (
    case when tracks_time
      then duration_min_s is not null and duration_max_s is not null and duration_min_s >= 1
        and duration_min_s <= duration_max_s and duration_max_s <= 14400
      else duration_min_s is null and duration_max_s is null
    end
  ),
  -- Carga ligada exige o significado (load_mode); a meta pode ficar vazia.
  constraint workout_exercises_load check (
    case when tracks_load
      then load_mode is not null and (target_load_kg is null or target_load_kg between 0 and 1000)
      else load_mode is null and target_load_kg is null
    end
  )
);
create index workout_exercises_workout on public.workout_exercises (workout_id, user_id);
create index workout_exercises_exercise on public.workout_exercises (exercise_id);

create trigger trg_20_exercise_visible before insert or update of exercise_id, user_id
  on public.workout_exercises
  for each row execute function private.assert_exercise_visible('exercise_id');

do $$
declare
  t text;
begin
  foreach t in array array['workout_plans', 'workouts', 'workout_exercises'] loop
    perform private.track_changes(format('public.%I', t)::regclass, true);
    execute format('create index %I on public.%I (user_id, updated_at)', t || '_user_updated', t);
  end loop;
end;
$$;
