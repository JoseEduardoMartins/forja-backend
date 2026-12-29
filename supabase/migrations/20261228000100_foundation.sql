-- Base: esquema interno e funções compartilhadas pelas tabelas.
-- Regras de origem: docs/01-prompt-original.md (seção 5) e docs/02-prompt-continuacao.md (seções 2 e 3).

create schema if not exists private;
revoke all on schema private from public, anon, authenticated;

-- updated_at sempre do servidor (SIN-19). created_at enviado pelo aparelho é aceito na criação
-- (registra quando o dado nasceu offline) e nunca muda depois.
create function private.set_timestamps() returns trigger
language plpgsql
set search_path = ''
as $$
begin
  if tg_op = 'INSERT' then
    new.created_at := coalesce(new.created_at, now());
  else
    new.created_at := old.created_at;
  end if;
  new.updated_at := now();
  return new;
end;
$$;

-- Exclusão vence (SIN-08, decisão 20): numa linha com UUID já excluída, nenhuma alteração é
-- aplicada. Linhas de ligação com chave composta não usam esta regra e podem ser reativadas.
create function private.deletion_wins() returns trigger
language plpgsql
set search_path = ''
as $$
begin
  if old.deleted_at is not null then
    return null;
  end if;
  return new;
end;
$$;

-- Liga os gatilhos de datas (e, para linhas com UUID, "exclusão vence") a uma tabela.
create function private.track_changes(target regclass, with_deletion_wins boolean)
returns void
language plpgsql
set search_path = ''
as $$
begin
  if with_deletion_wins then
    execute format(
      'create trigger trg_10_deletion_wins before update on %s for each row execute function private.deletion_wins()',
      target
    );
  end if;
  execute format(
    'create trigger trg_90_set_timestamps before insert or update on %s for each row execute function private.set_timestamps()',
    target
  );
end;
$$;

-- O exercício referenciado precisa ser do catálogo global ou do próprio usuário (SEG-03).
-- A coluna do exercício vem em tg_argv[0]; o dono da linha, em user_id.
create function private.assert_exercise_visible() returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  ref uuid;
  exercise_owner uuid;
begin
  execute format('select ($1).%I', tg_argv[0]) into ref using new;
  if ref is null then
    return new;
  end if;
  select e.owner_id into exercise_owner from public.exercises e where e.id = ref;
  if not found then
    raise exception 'exercício % não existe', ref using errcode = '23503';
  end if;
  if exercise_owner is not null and exercise_owner <> new.user_id then
    raise exception 'exercício de outro usuário' using errcode = '42501';
  end if;
  return new;
end;
$$;

-- Prescrição copiada para a sessão: as mesmas regras de workout_exercises (seção 2 do original).
create function private.is_valid_prescription(p jsonb) returns boolean
language plpgsql
immutable
set search_path = ''
as $$
declare
  reps boolean;
  timed boolean;
  loaded boolean;
  n_sets numeric;
begin
  if p is null or jsonb_typeof(p) <> 'object' then
    return false;
  end if;
  if jsonb_typeof(p -> 'tracks_reps') <> 'boolean'
    or jsonb_typeof(p -> 'tracks_time') <> 'boolean'
    or jsonb_typeof(p -> 'tracks_load') <> 'boolean'
    or jsonb_typeof(p -> 'sets') <> 'number' then
    return false;
  end if;
  reps := (p ->> 'tracks_reps')::boolean;
  timed := (p ->> 'tracks_time')::boolean;
  loaded := (p ->> 'tracks_load')::boolean;
  n_sets := (p ->> 'sets')::numeric;

  if not (reps or timed) then return false; end if;
  if n_sets <> trunc(n_sets) or n_sets < 1 or n_sets > 10 then return false; end if;

  if reps then
    if jsonb_typeof(p -> 'reps_min') <> 'number' or jsonb_typeof(p -> 'reps_max') <> 'number'
      or (p ->> 'reps_min')::numeric < 1
      or (p ->> 'reps_min')::numeric > (p ->> 'reps_max')::numeric then
      return false;
    end if;
  elsif coalesce(jsonb_typeof(p -> 'reps_min'), 'null') <> 'null'
    or coalesce(jsonb_typeof(p -> 'reps_max'), 'null') <> 'null' then
    return false;
  end if;

  if timed then
    if jsonb_typeof(p -> 'duration_min_s') <> 'number' or jsonb_typeof(p -> 'duration_max_s') <> 'number'
      or (p ->> 'duration_min_s')::numeric < 1
      or (p ->> 'duration_min_s')::numeric > (p ->> 'duration_max_s')::numeric then
      return false;
    end if;
  elsif coalesce(jsonb_typeof(p -> 'duration_min_s'), 'null') <> 'null'
    or coalesce(jsonb_typeof(p -> 'duration_max_s'), 'null') <> 'null' then
    return false;
  end if;

  if loaded then
    if coalesce(p ->> 'load_mode', '') not in ('total', 'per_side', 'added', 'assisted') then
      return false;
    end if;
    if coalesce(jsonb_typeof(p -> 'target_load_kg'), 'null') not in ('null', 'number')
      or (jsonb_typeof(p -> 'target_load_kg') = 'number' and (p ->> 'target_load_kg')::numeric < 0) then
      return false;
    end if;
  elsif coalesce(jsonb_typeof(p -> 'load_mode'), 'null') <> 'null'
    or coalesce(jsonb_typeof(p -> 'target_load_kg'), 'null') <> 'null' then
    return false;
  end if;

  if coalesce(jsonb_typeof(p -> 'rest_s'), 'null') not in ('null', 'number')
    or (jsonb_typeof(p -> 'rest_s') = 'number' and (p ->> 'rest_s')::numeric < 0) then
    return false;
  end if;
  return true;
end;
$$;

-- Funções nascem executáveis por todos; aqui só a validação usada em CHECK fica liberada.
revoke all on all functions in schema private from public, anon, authenticated;
grant usage on schema private to authenticated, service_role;
grant execute on function private.is_valid_prescription(jsonb) to authenticated, service_role;
