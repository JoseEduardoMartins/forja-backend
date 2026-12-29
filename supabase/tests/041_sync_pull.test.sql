-- Recebimento por páginas (continuação, seção 2.3).
begin;
\ir support/helpers.psql
select plan(22 + 13);
select tests.create_user('a@example.test') as a \gset
select tests.create_user('b@example.test') as b \gset
select tests.populate_user(:'a');
select tests.populate_user(:'b');
select id as a_exercise from public.exercises where owner_id = :'a' \gset
select id as b_exercise from public.exercises where owner_id = :'b' \gset

-- Percorre a tabela inteira pelo cursor e conta as chaves vistas.
create function tests.walk(t text, page int) returns jsonb
language plpgsql
as $$
declare
  res jsonb;
  after_ts timestamptz;
  after_key jsonb;
  keys text[];
  seen jsonb := '[]';
  calls int := 0;
begin
  select key_columns into keys from private.sync_tables where table_name = t;
  loop
    res := public.sync_pull(t, after_ts, after_key, page);
    seen := seen || coalesce((
      select jsonb_agg((select jsonb_agg(r -> k order by i) from unnest(keys) with ordinality u(k, i)))
      from jsonb_array_elements(res -> 'rows') r), '[]');
    exit when not (res ->> 'has_more')::boolean;
    after_ts := (res -> 'next' ->> 'updated_at')::timestamptz;
    after_key := res -> 'next' -> 'key';
    calls := calls + 1;
    if calls > 1000 then raise exception 'cursor não avança em %', t; end if;
  end loop;
  return jsonb_build_object(
    'total', jsonb_array_length(seen),
    'distinct', (select count(distinct x) from jsonb_array_elements(seen) x)
  );
end;
$$;
grant execute on function tests.walk(text, int) to authenticated;

create function tests.visible_rows(t text) returns int
language plpgsql
as $$
declare n int;
begin
  execute format('select count(*) from public.%I', t) into n;
  return n;
end;
$$;
grant execute on function tests.visible_rows(text) to authenticated;

-- Dentro da transação todas as linhas têm o mesmo updated_at: o desempate pela chave é o que conta.
select tests.as_user(:'a');
select is(tests.walk(table_name, 2), jsonb_build_object('total', tests.visible_rows(table_name), 'distinct', tests.visible_rows(table_name)),
  format('SIN-06: %s em páginas de 2 traz cada linha uma vez, com o mesmo updated_at', table_name))
  from private.sync_tables order by position;

-- SIN-05 (servidor): a ordem segue updated_at, e retomar do cursor traz só o que falta.
select tests.as_owner();
set local session_replication_role = replica;
insert into public.user_limitations (id, user_id, body_area, updated_at) values
  ('00000000-0000-4000-8000-0000000000f3', :'a', 'ankle', '2026-12-28T10:00:03Z'),
  ('00000000-0000-4000-8000-0000000000f1', :'a', 'elbow', '2026-12-28T10:00:01Z'),
  ('00000000-0000-4000-8000-0000000000f2', :'a', 'wrist', '2026-12-28T10:00:02Z');
set local session_replication_role = origin;
select tests.as_user(:'a');
select is(public.sync_pull('user_limitations', null, null, 1) -> 'rows' -> 0 ->> 'id', '00000000-0000-4000-8000-0000000000f1',
  'SIN-05: a primeira página traz a alteração mais antiga');
select is((select jsonb_agg(r ->> 'id') from jsonb_array_elements(
  public.sync_pull('user_limitations', '2026-12-28T10:00:01Z', '["00000000-0000-4000-8000-0000000000f1"]', 2) -> 'rows') r),
  '["00000000-0000-4000-8000-0000000000f2", "00000000-0000-4000-8000-0000000000f3"]'::jsonb,
  'SIN-05: retomar do cursor traz as seguintes, em ordem');
select is(public.sync_pull('user_limitations', '2026-12-28T10:00:01Z', '["00000000-0000-4000-8000-0000000000f1"]', 1) -> 'next',
  '{"updated_at": "2026-12-28T10:00:02+00:00", "key": ["00000000-0000-4000-8000-0000000000f2"]}'::jsonb,
  'SIN-05: next aponta para a última linha da página');
select is((public.sync_pull('user_limitations', '2026-12-28T10:00:01Z', '["00000000-0000-4000-8000-0000000000f1"]', 1) ->> 'has_more')::boolean, true,
  'SIN-05: has_more avisa que há outra página');

-- SIN-08: a exclusão chega no recebimento como deleted_at.
select tests.as_owner();
update public.user_limitations set deleted_at = now() where id = '00000000-0000-4000-8000-0000000000f2';
select tests.as_user(:'a');
select isnt((select r ->> 'deleted_at' from jsonb_array_elements(public.sync_pull('user_limitations', null, null, 500) -> 'rows') r
  where r ->> 'id' = '00000000-0000-4000-8000-0000000000f2'), null, 'SIN-08: a linha excluída chega com deleted_at');
select is((select count(*)::int from jsonb_array_elements(public.sync_pull('user_limitations', '2026-12-28T10:00:03Z', '["00000000-0000-4000-8000-0000000000f3"]', 500) -> 'rows') r
  where r ->> 'id' = '00000000-0000-4000-8000-0000000000f2'), 1, 'SIN-08: a exclusão volta depois do cursor, como alteração nova');

-- SEG-12: B não lê dados de A pelo recebimento.
select tests.as_user(:'b');
select is((select count(*)::int from jsonb_array_elements(public.sync_pull('workout_plans', null, null, 500) -> 'rows') r
  where (r ->> 'user_id')::uuid <> :'b'::uuid), 0, 'SEG-12: B recebe só os próprios planos');
select is((select count(*)::int from jsonb_array_elements(public.sync_pull('health_screenings', null, null, 500) -> 'rows') r
  where (r ->> 'user_id')::uuid <> :'b'::uuid), 0, 'SEG-12: B não recebe a triagem de saúde de A');
select is((select count(*)::int from jsonb_array_elements(public.sync_pull('exercises', null, null, 500) -> 'rows') r
  where r ->> 'id' = :'a_exercise'), 0, 'SEG-12: B não recebe o exercício próprio de A');
select is((select count(*)::int from jsonb_array_elements(public.sync_pull('exercises', null, null, 500) -> 'rows') r
  where r ->> 'owner_id' is null or r ->> 'id' = :'b_exercise'), tests.visible_rows('exercises'),
  'SEG-12: B recebe o catálogo global e o próprio exercício');

-- Entradas inválidas e limites de página.
select is(tests.sqlstate_of($$select public.sync_pull('processed_mutations')$$), '22023', 'SEG-12: tabela fora da lista é recusada');
select is(tests.sqlstate_of($$select public.sync_pull('workout_plans', now(), null)$$), '22023', 'SIN-05: cursor sem chave é recusado');
select is(jsonb_array_length(public.sync_pull('exercises', null, null, 0) -> 'rows'), 1, 'SIN-05: página de tamanho 0 vira 1');

select * from finish();
rollback;
