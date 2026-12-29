-- Dados do usuário: perfil, medidas, preferências, saúde, limitações e ambientes.
-- Toda tabela tem user_id, created_at, updated_at e deleted_at; excluir a conta apaga tudo.

create table public.profiles (
  user_id uuid primary key references auth.users (id) on delete cascade,
  name text check (length(name) between 1 and 100),
  birth_date date,
  height_cm numeric(5, 1) check (height_cm between 50 and 260),
  sex text check (sex in ('female', 'male', 'other')),
  experience_level text check (experience_level in ('beginner', 'intermediate', 'advanced')),
  onboarding_completed_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  deleted_at timestamptz,
  constraint profiles_complete_onboarding check (
    onboarding_completed_at is null
    or (name is not null and birth_date is not null and height_cm is not null and experience_level is not null)
  )
);

create table public.body_measurements (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users (id) on delete cascade,
  weight_kg numeric(5, 2) not null check (weight_kg > 0 and weight_kg < 500),
  measured_at timestamptz not null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  deleted_at timestamptz
);
create index body_measurements_user_measured on public.body_measurements (user_id, measured_at desc);

create table public.training_preferences (
  user_id uuid primary key references auth.users (id) on delete cascade,
  goal text not null check (goal in ('strength', 'hypertrophy', 'endurance', 'weight_loss', 'general_health')),
  days_per_week smallint not null check (days_per_week between 1 and 6),
  session_minutes smallint not null check (session_minutes between 20 and 120),
  training_style text not null default 'balanced' check (training_style in ('balanced', 'weights', 'calisthenics')),
  priority_muscle_ids uuid[] not null default '{}' check (cardinality(priority_muscle_ids) <= 11),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  deleted_at timestamptz
);

-- Dados de saúde: só com consentimento específico e versionado (USR-03, seção 9 do original).
create table public.health_screenings (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users (id) on delete cascade,
  answers jsonb not null check (jsonb_typeof(answers) = 'object'),
  needs_clearance boolean not null,
  clearance_confirmed_at timestamptz,
  consent_version text not null check (length(btrim(consent_version)) between 1 and 40),
  consented_at timestamptz not null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  deleted_at timestamptz,
  constraint health_screenings_clearance check (clearance_confirmed_at is null or needs_clearance)
);
create index health_screenings_user on public.health_screenings (user_id, created_at desc);

create table public.user_limitations (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users (id) on delete cascade,
  body_area text not null check (
    body_area in ('shoulder', 'elbow', 'wrist', 'neck', 'lower_back', 'hip', 'knee', 'ankle')
  ),
  notes text check (length(notes) <= 500),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  deleted_at timestamptz
);
create index user_limitations_user on public.user_limitations (user_id);

create table public.user_exercise_preferences (
  user_id uuid not null references auth.users (id) on delete cascade,
  exercise_id uuid not null references public.exercises (id) on delete cascade,
  preference text not null check (preference in ('favorite', 'blocked')),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  deleted_at timestamptz,
  primary key (user_id, exercise_id)
);
create index user_exercise_preferences_exercise on public.user_exercise_preferences (exercise_id);

-- Ambientes de treino (continuação, seção 3.3).
create table public.training_environments (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users (id) on delete cascade,
  name text not null check (length(name) between 1 and 60),
  type text not null check (type in ('gym', 'home', 'condo', 'outdoor', 'other')),
  space text not null default 'normal' check (space in ('small', 'normal')),
  allows_impact boolean not null default true,
  is_default boolean not null default false,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  deleted_at timestamptz,
  unique (id, user_id)
);
-- Um ambiente padrão por usuário (decisão 24); a RPC desmarca o anterior na mesma transação.
create unique index training_environments_one_default on public.training_environments (user_id)
  where is_default and deleted_at is null;

create table public.environment_equipment (
  environment_id uuid not null,
  equipment_id uuid not null references public.equipment (id),
  user_id uuid not null references auth.users (id) on delete cascade,
  quantity smallint not null default 1 check (quantity between 1 and 50),
  available_loads_kg numeric(6, 2)[] check (
    available_loads_kg is null
    or (cardinality(available_loads_kg) between 1 and 100 and 0 < all (available_loads_kg))
  ),
  load_step_kg numeric(6, 2) check (load_step_kg > 0),
  max_load_kg numeric(6, 2) check (max_load_kg > 0),
  safety_confirmed_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  deleted_at timestamptz,
  primary key (environment_id, equipment_id),
  foreign key (environment_id, user_id) references public.training_environments (id, user_id) on delete cascade,
  constraint environment_equipment_loads_within_max check (
    max_load_kg is null or available_loads_kg is null or max_load_kg >= all (available_loads_kg)
  )
);
create index environment_equipment_equipment on public.environment_equipment (equipment_id);
create index environment_equipment_env_user on public.environment_equipment (environment_id, user_id);

-- Objeto improvisado só entra marcado e confirmado como seguro (AMB-06).
create function private.require_safety_for_improvised() returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  if new.safety_confirmed_at is null and new.deleted_at is null
    and exists (select 1 from public.equipment e where e.id = new.equipment_id and e.is_improvised) then
    raise exception 'objeto improvisado precisa de confirmação de segurança' using errcode = '23514';
  end if;
  return new;
end;
$$;
revoke all on function private.require_safety_for_improvised() from public;
create trigger trg_20_improvised_safety before insert or update on public.environment_equipment
  for each row execute function private.require_safety_for_improvised();

create trigger trg_20_exercise_visible before insert or update of exercise_id, user_id
  on public.user_exercise_preferences
  for each row execute function private.assert_exercise_visible('exercise_id');

do $$
declare
  t text;
begin
  foreach t in array array['body_measurements', 'health_screenings', 'user_limitations', 'training_environments'] loop
    perform private.track_changes(format('public.%I', t)::regclass, true);
    execute format('create index %I on public.%I (user_id, updated_at)', t || '_user_updated', t);
  end loop;
  foreach t in array array['profiles', 'training_preferences', 'user_exercise_preferences', 'environment_equipment'] loop
    perform private.track_changes(format('public.%I', t)::regclass, false);
    execute format('create index %I on public.%I (user_id, updated_at)', t || '_user_updated', t);
  end loop;
end;
$$;
