-- Envio de alterações do aparelho (continuação, seção 2.3; regras de conflito, seção 2.4).

-- Lista fixa de tabelas e colunas sincronizadas. Fonte: contracts/sync-tables.ts; um teste pgTAP
-- confere que esta tabela e o arquivo continuam iguais.
create table private.sync_tables (
  table_name text primary key,
  position smallint not null unique,
  key_columns text[] not null,
  columns text[] not null,
  push boolean not null,
  push_columns text[] not null,
  owner_column text check (owner_column in ('user_id', 'owner_id'))
);
insert into private.sync_tables values
  ('muscle_groups', 1, array['id']::text[], array['id', 'slug', 'name', 'created_at', 'updated_at', 'deleted_at']::text[], false, array[]::text[], null),
  ('equipment', 2, array['id']::text[], array['id', 'slug', 'name', 'category', 'is_improvised', 'default_load_step_kg', 'created_at', 'updated_at', 'deleted_at']::text[], false, array[]::text[], null),
  ('exercise_families', 3, array['id']::text[], array['id', 'slug', 'name', 'created_at', 'updated_at', 'deleted_at']::text[], false, array[]::text[], null),
  ('exercises', 4, array['id']::text[], array['id', 'owner_id', 'slug', 'name', 'instructions', 'movement_pattern', 'difficulty', 'impact', 'is_compound', 'is_unilateral', 'tracks_reps', 'tracks_time', 'tracks_load', 'load_mode', 'space_required', 'prefers_mat', 'family_id', 'family_level', 'is_active', 'created_at', 'updated_at', 'deleted_at']::text[], true, array['id', 'name', 'instructions', 'movement_pattern', 'difficulty', 'impact', 'is_compound', 'is_unilateral', 'tracks_reps', 'tracks_time', 'tracks_load', 'load_mode', 'space_required', 'prefers_mat', 'is_active', 'created_at', 'deleted_at']::text[], 'owner_id'),
  ('exercise_muscles', 5, array['exercise_id', 'muscle_group_id']::text[], array['exercise_id', 'muscle_group_id', 'role', 'created_at', 'updated_at', 'deleted_at']::text[], true, array['exercise_id', 'muscle_group_id', 'role', 'created_at', 'deleted_at']::text[], null),
  ('exercise_equipment', 6, array['exercise_id', 'option_group', 'equipment_id']::text[], array['exercise_id', 'option_group', 'equipment_id', 'min_quantity', 'created_at', 'updated_at', 'deleted_at']::text[], true, array['exercise_id', 'option_group', 'equipment_id', 'min_quantity', 'created_at', 'deleted_at']::text[], null),
  ('exercise_contraindications', 7, array['exercise_id', 'body_area']::text[], array['exercise_id', 'body_area', 'created_at', 'updated_at', 'deleted_at']::text[], true, array['exercise_id', 'body_area', 'created_at', 'deleted_at']::text[], null),
  ('profiles', 8, array['user_id']::text[], array['user_id', 'name', 'birth_date', 'height_cm', 'sex', 'experience_level', 'onboarding_completed_at', 'created_at', 'updated_at', 'deleted_at']::text[], true, array['name', 'birth_date', 'height_cm', 'sex', 'experience_level', 'onboarding_completed_at', 'created_at', 'deleted_at']::text[], 'user_id'),
  ('body_measurements', 9, array['id']::text[], array['id', 'user_id', 'weight_kg', 'measured_at', 'created_at', 'updated_at', 'deleted_at']::text[], true, array['id', 'weight_kg', 'measured_at', 'created_at', 'deleted_at']::text[], 'user_id'),
  ('training_preferences', 10, array['user_id']::text[], array['user_id', 'goal', 'days_per_week', 'session_minutes', 'training_style', 'priority_muscle_ids', 'created_at', 'updated_at', 'deleted_at']::text[], true, array['goal', 'days_per_week', 'session_minutes', 'training_style', 'priority_muscle_ids', 'created_at', 'deleted_at']::text[], 'user_id'),
  ('health_screenings', 11, array['id']::text[], array['id', 'user_id', 'answers', 'needs_clearance', 'clearance_confirmed_at', 'consent_version', 'consented_at', 'created_at', 'updated_at', 'deleted_at']::text[], true, array['id', 'answers', 'needs_clearance', 'clearance_confirmed_at', 'consent_version', 'consented_at', 'created_at', 'deleted_at']::text[], 'user_id'),
  ('user_limitations', 12, array['id']::text[], array['id', 'user_id', 'body_area', 'notes', 'created_at', 'updated_at', 'deleted_at']::text[], true, array['id', 'body_area', 'notes', 'created_at', 'deleted_at']::text[], 'user_id'),
  ('user_exercise_preferences', 13, array['user_id', 'exercise_id']::text[], array['user_id', 'exercise_id', 'preference', 'created_at', 'updated_at', 'deleted_at']::text[], true, array['exercise_id', 'preference', 'created_at', 'deleted_at']::text[], 'user_id'),
  ('training_environments', 14, array['id']::text[], array['id', 'user_id', 'name', 'type', 'space', 'allows_impact', 'is_default', 'created_at', 'updated_at', 'deleted_at']::text[], true, array['id', 'name', 'type', 'space', 'allows_impact', 'is_default', 'created_at', 'deleted_at']::text[], 'user_id'),
  ('environment_equipment', 15, array['environment_id', 'equipment_id']::text[], array['environment_id', 'equipment_id', 'user_id', 'quantity', 'available_loads_kg', 'load_step_kg', 'max_load_kg', 'safety_confirmed_at', 'created_at', 'updated_at', 'deleted_at']::text[], true, array['environment_id', 'equipment_id', 'quantity', 'available_loads_kg', 'load_step_kg', 'max_load_kg', 'safety_confirmed_at', 'created_at', 'deleted_at']::text[], 'user_id'),
  ('workout_plans', 16, array['id']::text[], array['id', 'user_id', 'name', 'status', 'source', 'seed', 'generator_version', 'generation_input', 'created_at', 'updated_at', 'deleted_at']::text[], true, array['id', 'name', 'status', 'source', 'seed', 'generator_version', 'generation_input', 'created_at', 'deleted_at']::text[], 'user_id'),
  ('workouts', 17, array['id']::text[], array['id', 'user_id', 'plan_id', 'name', 'position', 'estimated_minutes', 'environment_id', 'created_at', 'updated_at', 'deleted_at']::text[], true, array['id', 'plan_id', 'name', 'position', 'estimated_minutes', 'environment_id', 'created_at', 'deleted_at']::text[], 'user_id'),
  ('workout_exercises', 18, array['id']::text[], array['id', 'user_id', 'workout_id', 'exercise_id', 'position', 'sets', 'tracks_reps', 'tracks_time', 'tracks_load', 'load_mode', 'reps_min', 'reps_max', 'duration_min_s', 'duration_max_s', 'target_load_kg', 'rest_s', 'notes', 'is_locked', 'created_at', 'updated_at', 'deleted_at']::text[], true, array['id', 'workout_id', 'exercise_id', 'position', 'sets', 'tracks_reps', 'tracks_time', 'tracks_load', 'load_mode', 'reps_min', 'reps_max', 'duration_min_s', 'duration_max_s', 'target_load_kg', 'rest_s', 'notes', 'is_locked', 'created_at', 'deleted_at']::text[], 'user_id'),
  ('workout_sessions', 19, array['id']::text[], array['id', 'user_id', 'workout_id', 'environment_id', 'environment_snapshot', 'workout_name_snapshot', 'status', 'started_at', 'finished_at', 'notes', 'created_at', 'updated_at', 'deleted_at']::text[], true, array['id', 'workout_id', 'environment_id', 'environment_snapshot', 'workout_name_snapshot', 'status', 'started_at', 'finished_at', 'notes', 'created_at', 'deleted_at']::text[], 'user_id'),
  ('session_exercises', 20, array['id']::text[], array['id', 'user_id', 'session_id', 'exercise_id', 'workout_exercise_id', 'exercise_name_snapshot', 'position', 'prescription_snapshot', 'effort', 'had_pain', 'created_at', 'updated_at', 'deleted_at']::text[], true, array['id', 'session_id', 'exercise_id', 'workout_exercise_id', 'exercise_name_snapshot', 'position', 'prescription_snapshot', 'effort', 'had_pain', 'created_at', 'deleted_at']::text[], 'user_id'),
  ('session_sets', 21, array['id']::text[], array['id', 'user_id', 'session_exercise_id', 'set_number', 'is_warmup', 'reps', 'duration_s', 'load_kg', 'completed_at', 'created_at', 'updated_at', 'deleted_at']::text[], true, array['id', 'session_exercise_id', 'set_number', 'is_warmup', 'reps', 'duration_s', 'load_kg', 'completed_at', 'created_at', 'deleted_at']::text[], 'user_id'),
  ('progression_suggestions', 22, array['id']::text[], array['id', 'user_id', 'workout_exercise_id', 'session_exercise_id', 'action', 'variable', 'current_value', 'suggested_value', 'suggested_exercise_id', 'reason_code', 'status', 'algorithm_version', 'created_at', 'updated_at', 'deleted_at']::text[], true, array['id', 'workout_exercise_id', 'session_exercise_id', 'action', 'variable', 'current_value', 'suggested_value', 'suggested_exercise_id', 'reason_code', 'status', 'algorithm_version', 'created_at', 'deleted_at']::text[], 'user_id');
revoke all on private.sync_tables from public, anon, authenticated;
grant select on private.sync_tables to authenticated;

-- Envios já aplicados: reenviar a mesma alteração não a aplica de novo (SIN-02, SIN-03).
create table public.processed_mutations (
  user_id uuid not null references auth.users (id) on delete cascade,
  mutation_id uuid not null,
  table_name text not null,
  processed_at timestamptz not null default now(),
  primary key (user_id, mutation_id)
);
alter table public.processed_mutations enable row level security;
revoke all on public.processed_mutations from anon, authenticated;
grant select, insert on public.processed_mutations to authenticated;
create policy processed_mutations_own on public.processed_mutations for all to authenticated
  using (user_id = (select auth.uid())) with check (user_id = (select auth.uid()));

-- Aplica um lote de alterações, em ordem, e devolve o resultado de cada uma.
--
-- Entrada: [{ mutation_id, table_name, operation: 'upsert' | 'delete', payload }].
-- Resultado por item: applied, duplicate (já aplicado antes), superseded (a linha foi excluída e a
-- exclusão vence), rejected (erro de validação: o app marca como bloqueado) ou retry (falha
-- passageira do banco: o app tenta de novo). Um item recusado não impede os seguintes.
--
-- Roda como quem chama (security invoker): a RLS vale para tudo. user_id, updated_at e o dono do
-- exercício enviados são ignorados; coluna fora da lista recusa o item.
create function public.sync_push(mutations jsonb) returns jsonb
language plpgsql
security invoker
set search_path = ''
as $$
declare
  me uuid := auth.uid();
  m jsonb;
  spec private.sync_tables;
  payload jsonb;
  op text;
  mid uuid;
  item_status text;
  item_code text;
  item_message text;
  bad text[];
  cols text[];
  updates text;
  affected int;
  results jsonb := '[]';
begin
  if me is null then
    raise exception 'é preciso estar autenticado' using errcode = '42501';
  end if;
  if jsonb_typeof(mutations) is distinct from 'array' then
    raise exception 'o lote precisa ser uma lista' using errcode = '22023';
  end if;
  if jsonb_array_length(mutations) > 500 then
    raise exception 'lote com mais de 500 itens' using errcode = '22023';
  end if;

  for m in select value from jsonb_array_elements(mutations) loop
    item_status := null;
    item_code := null;
    item_message := null;
    begin
      mid := (m ->> 'mutation_id')::uuid;
      if mid is null then
        raise exception 'mutation_id ausente' using errcode = '22023';
      end if;
      select * into spec from private.sync_tables s where s.table_name = m ->> 'table_name' and s.push;
      if not found then
        raise exception 'tabela não sincronizável: %', m ->> 'table_name' using errcode = '42501';
      end if;
      op := m ->> 'operation';
      if op is null or op not in ('upsert', 'delete') then
        raise exception 'operação inválida' using errcode = '22023';
      end if;
      payload := m -> 'payload';
      if jsonb_typeof(payload) is distinct from 'object' then
        raise exception 'payload precisa ser um objeto' using errcode = '22023';
      end if;

      -- Definidos pelo servidor: o valor enviado não tem efeito.
      payload := payload - array['user_id', 'updated_at', coalesce(spec.owner_column, 'user_id')];
      select array_agg(k order by k) into bad
      from jsonb_object_keys(payload) k where k <> all (spec.push_columns);
      if bad is not null then
        raise exception 'coluna não permitida em %: %', spec.table_name, array_to_string(bad, ', ')
          using errcode = '42703';
      end if;
      if spec.owner_column is not null then
        payload := payload || jsonb_build_object(spec.owner_column, me);
      end if;
      select array_agg(k) into bad from unnest(spec.key_columns) k where not payload ? k;
      if bad is not null then
        raise exception 'chave ausente: %', array_to_string(bad, ', ') using errcode = '22023';
      end if;

      -- Registro do envio e alteração na mesma transação (SIN-27).
      insert into public.processed_mutations (user_id, mutation_id, table_name)
      values (me, mid, spec.table_name)
      on conflict do nothing;
      if not found then
        item_status := 'duplicate';
      else
        begin
          if op = 'delete' then
            execute format(
              'update public.%I t set deleted_at = coalesce(t.deleted_at, now()) where (%s) = (select %s from jsonb_populate_record(null::public.%I, $1))',
              spec.table_name,
              (select string_agg(format('t.%I', k), ', ') from unnest(spec.key_columns) k),
              (select string_agg(format('%I', k), ', ') from unnest(spec.key_columns) k),
              spec.table_name
            ) using payload;
          else
            -- Ativar um plano arquiva os outros, e definir um ambiente padrão desmarca o anterior,
            -- na mesma transação (SIN-11, SIN-26, AMB-08). O último recebido vence.
            if spec.table_name = 'workout_plans' and payload ->> 'status' = 'active' and payload ->> 'deleted_at' is null then
              update public.workout_plans set status = 'archived'
              where user_id = me and status = 'active' and deleted_at is null and id <> (payload ->> 'id')::uuid;
            elsif spec.table_name = 'training_environments' and (payload ->> 'is_default')::boolean
              and payload ->> 'deleted_at' is null then
              update public.training_environments set is_default = false
              where user_id = me and is_default and deleted_at is null and id <> (payload ->> 'id')::uuid;
            end if;

            cols := array(select jsonb_object_keys(payload));
            select string_agg(format('%I = excluded.%I', c, c), ', ') into updates
            from unnest(cols) c where c <> all (spec.key_columns);
            execute format(
              'insert into public.%I as t (%s) select %s from jsonb_populate_record(null::public.%I, $1) on conflict (%s) do %s',
              spec.table_name,
              (select string_agg(format('%I', c), ', ') from unnest(cols) c),
              (select string_agg(format('%I', c), ', ') from unnest(cols) c),
              spec.table_name,
              (select string_agg(format('%I', k), ', ') from unnest(spec.key_columns) k),
              coalesce('update set ' || updates, 'nothing')
            ) using payload;
            get diagnostics affected = row_count;
            -- Nenhuma linha gravada com colunas para atualizar: a linha foi excluída e a exclusão vence.
            if affected = 0 and updates is not null then
              raise exception using errcode = 'FSUPR';
            end if;
          end if;
          item_status := 'applied';
        exception when sqlstate 'FSUPR' then
          item_status := 'superseded';
        end;
      end if;
    exception when others then
      item_code := sqlstate;
      item_message := sqlerrm;
      item_status := case
        when left(sqlstate, 2) in ('08', '40', '53', '55', '57', '58') then 'retry'
        else 'rejected'
      end;
    end;
    results := results || jsonb_strip_nulls(jsonb_build_object(
      'mutation_id', m ->> 'mutation_id', 'status', item_status, 'code', item_code, 'message', item_message
    ));
  end loop;
  return results;
end;
$$;

revoke all on function public.sync_push(jsonb) from public, anon;
grant execute on function public.sync_push(jsonb) to authenticated;
