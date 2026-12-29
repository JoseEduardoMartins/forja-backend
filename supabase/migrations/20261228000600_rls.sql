-- Row Level Security em todas as tabelas (decisão 8 do original, SEG-01 a SEG-06).
-- O app usa só a chave pública; anon não acessa nada daqui.

-- Catálogo de referência: leitura para usuários autenticados, sem escrita pela API.
do $$
declare
  t text;
begin
  foreach t in array array['muscle_groups', 'equipment', 'exercise_families'] loop
    execute format('alter table public.%I enable row level security', t);
    execute format('revoke all on public.%I from anon, authenticated', t);
    execute format('grant select on public.%I to authenticated', t);
    execute format(
      'create policy %I on public.%I for select to authenticated using (true)',
      t || '_read', t
    );
  end loop;
end;
$$;

-- Exercícios: globais e próprios visíveis; escrita só nos próprios (SEG-05).
alter table public.exercises enable row level security;
revoke all on public.exercises from anon, authenticated;
grant select, insert, update, delete on public.exercises to authenticated;
create policy exercises_read on public.exercises for select to authenticated
  using (owner_id is null or owner_id = (select auth.uid()));
create policy exercises_insert on public.exercises for insert to authenticated
  with check (owner_id = (select auth.uid()));
create policy exercises_update on public.exercises for update to authenticated
  using (owner_id = (select auth.uid()))
  with check (owner_id = (select auth.uid()));
create policy exercises_delete on public.exercises for delete to authenticated
  using (owner_id = (select auth.uid()));

-- Ligações do exercício seguem o dono do exercício.
do $$
declare
  t text;
begin
  foreach t in array array['exercise_muscles', 'exercise_equipment', 'exercise_contraindications'] loop
    execute format('alter table public.%I enable row level security', t);
    execute format('revoke all on public.%I from anon, authenticated', t);
    execute format('grant select, insert, update, delete on public.%I to authenticated', t);
    execute format(
      $p$create policy %I on public.%I for select to authenticated using (
        exists (select 1 from public.exercises e where e.id = exercise_id
          and (e.owner_id is null or e.owner_id = (select auth.uid()))))$p$,
      t || '_read', t
    );
    execute format(
      $p$create policy %I on public.%I for all to authenticated using (
        exists (select 1 from public.exercises e where e.id = exercise_id and e.owner_id = (select auth.uid()))
      ) with check (
        exists (select 1 from public.exercises e where e.id = exercise_id and e.owner_id = (select auth.uid()))
      )$p$,
      t || '_write_own', t
    );
  end loop;
end;
$$;

-- Dados do usuário: leitura e escrita só quando user_id = auth.uid().
do $$
declare
  t text;
begin
  foreach t in array array[
    'profiles', 'body_measurements', 'training_preferences', 'health_screenings', 'user_limitations',
    'user_exercise_preferences', 'training_environments', 'environment_equipment',
    'workout_plans', 'workouts', 'workout_exercises',
    'workout_sessions', 'session_exercises', 'session_sets', 'progression_suggestions'
  ] loop
    execute format('alter table public.%I enable row level security', t);
    execute format('revoke all on public.%I from anon, authenticated', t);
    execute format('grant select, insert, update, delete on public.%I to authenticated', t);
    execute format(
      'create policy %I on public.%I for all to authenticated using (user_id = (select auth.uid())) with check (user_id = (select auth.uid()))',
      t || '_own', t
    );
  end loop;
end;
$$;
