-- Catálogo: grupos musculares, equipamentos, famílias, exercícios (globais e próprios) e ligações.
-- Os itens globais vêm do seed gerado de catalog/ (decisão 22); os IDs são UUID v5 do slug.

create table public.muscle_groups (
  id uuid primary key,
  slug text not null unique check (slug ~ '^[a-z_]+$'),
  name text not null check (length(name) between 1 and 60),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  deleted_at timestamptz
);

create table public.equipment (
  id uuid primary key,
  slug text not null unique check (slug ~ '^[a-z0-9]+(-[a-z0-9]+)*$'),
  name text not null check (length(name) between 1 and 80),
  category text not null check (
    category in ('floor', 'free_weights', 'benches_racks', 'bars', 'bands_suspension', 'machines', 'cables', 'cardio', 'household')
  ),
  is_improvised boolean not null default false,
  default_load_step_kg numeric(6, 2) check (default_load_step_kg > 0),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  deleted_at timestamptz
);

create table public.exercise_families (
  id uuid primary key,
  slug text not null unique check (slug ~ '^[a-z0-9]+(-[a-z0-9]+)*$'),
  name text not null check (length(name) between 1 and 80),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  deleted_at timestamptz
);

create table public.exercises (
  id uuid primary key default gen_random_uuid(),
  -- null = catálogo global; senão, exercício próprio do usuário.
  owner_id uuid references auth.users (id) on delete cascade,
  slug text check (slug ~ '^[a-z0-9]+(-[a-z0-9]+)*$'),
  name text not null check (length(name) between 1 and 100),
  instructions text not null default '' check (length(instructions) <= 2000),
  movement_pattern text not null check (
    movement_pattern in ('squat', 'hinge', 'lunge', 'horizontal_push', 'vertical_push', 'horizontal_pull', 'vertical_pull', 'isolation', 'core', 'cardio', 'mobility')
  ),
  difficulty smallint not null check (difficulty between 1 and 3),
  impact text not null check (impact in ('low', 'medium', 'high')),
  is_compound boolean not null default false,
  is_unilateral boolean not null default false,
  tracks_reps boolean not null,
  tracks_time boolean not null,
  tracks_load boolean not null,
  -- Significado da carga quando ela é registrada, no catálogo ou ligada no treino.
  load_mode text not null default 'total' check (load_mode in ('total', 'per_side', 'added', 'assisted')),
  space_required text not null default 'small' check (space_required in ('small', 'normal')),
  prefers_mat boolean not null default false,
  family_id uuid references public.exercise_families (id),
  family_level smallint check (family_level >= 1),
  is_active boolean not null default true,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  deleted_at timestamptz,
  constraint exercises_reps_or_time check (tracks_reps or tracks_time),
  constraint exercises_family_level check ((family_id is null) = (family_level is null)),
  constraint exercises_global_has_slug check (owner_id is not null or slug is not null)
);
create unique index exercises_global_slug on public.exercises (slug) where owner_id is null;
create unique index exercises_global_family_level on public.exercises (family_id, family_level)
  where owner_id is null and family_id is not null;
create index exercises_owner on public.exercises (owner_id, updated_at) where owner_id is not null;
create index exercises_updated on public.exercises (updated_at, id);
create index exercises_family on public.exercises (family_id);

create table public.exercise_muscles (
  exercise_id uuid not null references public.exercises (id) on delete cascade,
  muscle_group_id uuid not null references public.muscle_groups (id),
  role text not null check (role in ('primary', 'secondary')),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  deleted_at timestamptz,
  primary key (exercise_id, muscle_group_id)
);
create index exercise_muscles_muscle on public.exercise_muscles (muscle_group_id);

-- Itens com o mesmo option_group são necessários juntos; grupos diferentes são alternativas.
create table public.exercise_equipment (
  exercise_id uuid not null references public.exercises (id) on delete cascade,
  option_group smallint not null check (option_group between 1 and 20),
  equipment_id uuid not null references public.equipment (id),
  min_quantity smallint not null default 1 check (min_quantity between 1 and 10),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  deleted_at timestamptz,
  primary key (exercise_id, option_group, equipment_id)
);
create index exercise_equipment_equipment on public.exercise_equipment (equipment_id);

create table public.exercise_contraindications (
  exercise_id uuid not null references public.exercises (id) on delete cascade,
  body_area text not null check (
    body_area in ('shoulder', 'elbow', 'wrist', 'neck', 'lower_back', 'hip', 'knee', 'ankle')
  ),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  deleted_at timestamptz,
  primary key (exercise_id, body_area)
);

create index muscle_groups_updated on public.muscle_groups (updated_at, id);
create index equipment_updated on public.equipment (updated_at, id);
create index exercise_families_updated on public.exercise_families (updated_at, id);
create index exercise_muscles_updated on public.exercise_muscles (updated_at);
create index exercise_equipment_updated on public.exercise_equipment (updated_at);
create index exercise_contraindications_updated on public.exercise_contraindications (updated_at);

select private.track_changes('public.muscle_groups', false);
select private.track_changes('public.equipment', false);
select private.track_changes('public.exercise_families', false);
select private.track_changes('public.exercises', false);
select private.track_changes('public.exercise_muscles', false);
select private.track_changes('public.exercise_equipment', false);
select private.track_changes('public.exercise_contraindications', false);
