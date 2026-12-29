-- Envio de alterações (continuação, seções 2.3 e 2.4).
begin;
\ir support/helpers.psql
select plan(42);
select tests.create_user('a@example.test') as a \gset
select tests.create_user('b@example.test') as b \gset
select gen_random_uuid() as plan_id, gen_random_uuid() as m1 \gset
select tests.as_user(:'a');

-- SIN-02: reenviar a mesma alteração não duplica nem reaplica.
select is(tests.push_one(tests.mutation('workout_plans',
  jsonb_build_object('id', :'plan_id', 'name', 'Plano A', 'status', 'archived', 'source', 'manual'), 'upsert', :'m1')),
  'applied', 'SIN-02: o primeiro envio é aplicado');
select is(tests.push_one(tests.mutation('workout_plans',
  jsonb_build_object('id', :'plan_id', 'name', 'Outro nome', 'status', 'archived', 'source', 'manual'), 'upsert', :'m1')),
  'duplicate', 'SIN-02: o mesmo mutation_id volta como já aplicado');
select is((select name from public.workout_plans where id = :'plan_id'), 'Plano A',
  'SIN-02: o reenvio não muda a linha');
select is((select jsonb_agg(r ->> 'status') from jsonb_array_elements(public.sync_push(jsonb_build_array(
  tests.mutation('user_limitations', jsonb_build_object('id', '00000000-0000-4000-8000-00000000c001', 'body_area', 'knee'), 'upsert', '00000000-0000-4000-8000-00000000d001'),
  tests.mutation('user_limitations', jsonb_build_object('id', '00000000-0000-4000-8000-00000000c001', 'body_area', 'knee'), 'upsert', '00000000-0000-4000-8000-00000000d001')
))) r), '["applied", "duplicate"]'::jsonb, 'SIN-02: o mesmo item repetido no lote é aplicado uma vez');

-- SIN-27: o registro do envio e a alteração ficam juntos, ou nenhum dos dois.
select gen_random_uuid() as m2 \gset
select is(tests.push_one(tests.mutation('workout_plans',
  jsonb_build_object('id', gen_random_uuid(), 'name', 'Inválido', 'status', 'paused', 'source', 'manual'), 'upsert', :'m2')),
  'rejected', 'SIN-27: envio inválido é recusado');
select is((select count(*)::int from public.processed_mutations where mutation_id = :'m2'), 0,
  'SIN-27: envio recusado não fica registrado como aplicado');
select is(tests.push_one(tests.mutation('workout_plans',
  jsonb_build_object('id', gen_random_uuid(), 'name', 'Corrigido', 'status', 'archived', 'source', 'manual'), 'upsert', :'m2')),
  'applied', 'SIN-27: o mesmo mutation_id corrigido é aplicado depois');
select is((select count(*)::int from public.processed_mutations where mutation_id in (:'m1', :'m2')), 2,
  'SIN-27: envios aplicados ficam registrados');

-- SIN-04 (servidor): um item recusado não impede os independentes do mesmo lote.
select is((select jsonb_agg(r ->> 'status') from jsonb_array_elements(public.sync_push(jsonb_build_array(
  tests.mutation('training_environments', '{"id": "00000000-0000-4000-8000-00000000e001", "name": "Casa", "type": "home"}'),
  tests.mutation('training_environments', '{"id": "00000000-0000-4000-8000-00000000e002", "name": "Lua", "type": "moon"}'),
  tests.mutation('user_limitations', '{"id": "00000000-0000-4000-8000-00000000c002", "body_area": "wrist"}')
))) r), '["applied", "rejected", "applied"]'::jsonb, 'SIN-04: o item inválido é recusado e os outros são aplicados');
select is((select count(*)::int from public.training_environments where id = '00000000-0000-4000-8000-00000000e001'), 1,
  'SIN-04: o ambiente válido antes do item recusado foi gravado');
select is((select count(*)::int from public.user_limitations where id = '00000000-0000-4000-8000-00000000c002'), 1,
  'SIN-04: o item válido depois do recusado foi gravado');
select is(tests.push_code(tests.mutation('training_environments', '{"id": "00000000-0000-4000-8000-00000000e003", "name": "Lua", "type": "moon"}')),
  '23514', 'SIN-04: o item recusado traz o código do erro de validação');

-- SIN-19: updated_at enviado é ignorado; created_at do aparelho vale na criação.
select tests.push_one(tests.mutation('body_measurements', jsonb_build_object(
  'id', '00000000-0000-4000-8000-00000000f001', 'weight_kg', 72.5, 'measured_at', '2026-12-01T08:00:00Z',
  'created_at', '2026-12-01T08:00:05Z', 'updated_at', '2000-01-01T00:00:00Z')));
select is((select updated_at from public.body_measurements where id = '00000000-0000-4000-8000-00000000f001'), now(),
  'SIN-19: updated_at enviado pela RPC é trocado pelo do servidor');
select is((select created_at from public.body_measurements where id = '00000000-0000-4000-8000-00000000f001'), '2026-12-01T08:00:05Z'::timestamptz,
  'SIN-19: created_at registrado offline chega pela RPC');

-- SEG-02: user_id enviado é ignorado; tabela ou coluna fora da lista recusa o item.
select tests.push_one(tests.mutation('user_limitations', jsonb_build_object('id', '00000000-0000-4000-8000-00000000c003', 'body_area', 'hip', 'user_id', :'b')));
select is((select user_id from public.user_limitations where id = '00000000-0000-4000-8000-00000000c003'), :'a'::uuid,
  'SEG-02: user_id de outro usuário no envio é trocado por quem chama');
select is(tests.push_code(tests.mutation('auth_users', '{"id": "00000000-0000-4000-8000-000000000001"}')), '42501',
  'SEG-02: tabela fora da lista é recusada');
select is(tests.push_code(tests.mutation('equipment', '{"id": "00000000-0000-4000-8000-000000000001", "slug": "x", "name": "X", "category": "floor"}')),
  '42501', 'SEG-02: tabela só de recebimento é recusada no envio');
select is(tests.push_code(tests.mutation('user_limitations', '{"id": "00000000-0000-4000-8000-00000000c004", "body_area": "neck", "is_admin": true}')),
  '42703', 'SEG-02: coluna fora da lista é recusada');
select is((select count(*)::int from public.user_limitations where id = '00000000-0000-4000-8000-00000000c004'), 0,
  'SEG-02: nada do item com coluna fora da lista é gravado');
select tests.push_one(tests.mutation('exercises', '{"id": "00000000-0000-4000-8000-0000000000e1", "owner_id": null, "name": "Meu", "movement_pattern": "core", "difficulty": 1, "impact": "low", "tracks_reps": true, "tracks_time": false, "tracks_load": false}'));
select is((select owner_id from public.exercises where id = '00000000-0000-4000-8000-0000000000e1'), :'a'::uuid,
  'SEG-02: exercício enviado sem dono vira exercício próprio de quem chama');
select is(tests.push_code(tests.mutation('exercises', '{"id": "00000000-0000-4000-8000-0000000000e2", "slug": "global-falso", "name": "Falso", "movement_pattern": "core", "difficulty": 1, "impact": "low", "tracks_reps": true, "tracks_time": false, "tracks_load": false}')),
  '42703', 'SEG-02: envio não define slug de exercício');

-- SIN-08: exclusão vence a edição que chega depois.
select gen_random_uuid() as w_plan \gset
select tests.push_one(tests.mutation('workout_plans', jsonb_build_object('id', :'w_plan', 'name', 'Antes', 'status', 'archived', 'source', 'manual')));
select is(tests.push_one(tests.mutation('workout_plans', jsonb_build_object('id', :'w_plan'), 'delete')), 'applied',
  'SIN-08: exclusão pela RPC é aplicada');
select is(tests.push_one(tests.mutation('workout_plans', jsonb_build_object('id', :'w_plan', 'name', 'Editado em outro aparelho', 'status', 'archived', 'source', 'manual'))),
  'superseded', 'SIN-08: edição depois da exclusão volta como superada');
select is((select name from public.workout_plans where id = :'w_plan'), 'Antes', 'SIN-08: a edição não é aplicada');
select isnt((select deleted_at from public.workout_plans where id = :'w_plan'), null, 'SIN-08: a linha continua excluída');

-- SIN-09: sessão finalizada não volta para em andamento.
select gen_random_uuid() as s1 \gset
select tests.push_one(tests.mutation('workout_sessions', jsonb_build_object('id', :'s1', 'workout_name_snapshot', 'Treino A',
  'status', 'completed', 'started_at', '2026-12-28T10:00:00Z', 'finished_at', '2026-12-28T11:00:00Z')));
select tests.push_one(tests.mutation('workout_sessions', jsonb_build_object('id', :'s1', 'workout_name_snapshot', 'Treino A',
  'status', 'in_progress', 'started_at', '2026-12-28T10:00:00Z', 'finished_at', null)));
select is((select status from public.workout_sessions where id = :'s1'), 'completed',
  'SIN-09: envio de outro aparelho não reabre a sessão concluída');

-- SIN-10: séries de dois aparelhos com o mesmo número são mantidas.
select gen_random_uuid() as se1 \gset
select tests.push_one(tests.mutation('session_exercises', jsonb_build_object('id', :'se1', 'session_id', :'s1',
  'exercise_id', tests.exercise_id('push-up'), 'exercise_name_snapshot', 'Flexão', 'position', 0, 'prescription_snapshot', tests.reps_snapshot())));
select is((select jsonb_agg(r ->> 'status') from jsonb_array_elements(public.sync_push(jsonb_build_array(
  tests.mutation('session_sets', jsonb_build_object('id', gen_random_uuid(), 'session_exercise_id', :'se1', 'set_number', 1, 'reps', 10)),
  tests.mutation('session_sets', jsonb_build_object('id', gen_random_uuid(), 'session_exercise_id', :'se1', 'set_number', 1, 'reps', 12))
))) r), '["applied", "applied"]'::jsonb, 'SIN-10: as duas séries são aceitas');
select is((select count(*)::int from public.session_sets where session_exercise_id = :'se1'), 2, 'SIN-10: as duas séries são mantidas');

-- SIN-11 e SIN-26: o último plano ativo recebido fica ativo; o anterior é arquivado.
select gen_random_uuid() as p1, gen_random_uuid() as p2 \gset
select tests.push_one(tests.mutation('workout_plans', jsonb_build_object('id', :'p1', 'name', 'Celular', 'status', 'active', 'source', 'manual')));
select is(tests.push_one(tests.mutation('workout_plans', jsonb_build_object('id', :'p2', 'name', 'Tablet', 'status', 'active', 'source', 'manual'))),
  'applied', 'SIN-11: o segundo plano ativo é aceito');
select is((select status from public.workout_plans where id = :'p2'), 'active', 'SIN-11: o último recebido fica ativo');
select is((select status from public.workout_plans where id = :'p1'), 'archived', 'SIN-11: o anterior é arquivado');
select is((select deleted_at from public.workout_plans where id = :'p1'), null, 'SIN-11: o anterior não é apagado');
select tests.push_one(tests.mutation('workout_plans', jsonb_build_object('id', :'p1', 'name', 'Celular', 'status', 'active', 'source', 'manual')));
select is((select array_agg(status order by name) from public.workout_plans where id in (:'p1', :'p2')), array['active', 'archived'],
  'SIN-11: ativar de novo o primeiro arquiva o segundo');
select is(tests.push_one(tests.mutation('workout_plans', jsonb_build_object('id', gen_random_uuid(), 'name', 'Quebrado', 'status', 'active', 'source', 'robot'))),
  'rejected', 'SIN-26: ativar um plano inválido é recusado');
select is((select status from public.workout_plans where id = :'p1'), 'active',
  'SIN-26: o arquivamento do plano anterior é desfeito junto com a recusa');

-- AMB-08: definir um ambiente padrão desmarca o anterior na mesma transação.
select tests.push_one(tests.mutation('training_environments', '{"id": "00000000-0000-4000-8000-00000000e011", "name": "Casa", "type": "home", "is_default": true}'));
select tests.push_one(tests.mutation('training_environments', '{"id": "00000000-0000-4000-8000-00000000e012", "name": "Academia", "type": "gym", "is_default": true}'));
select is((select array_agg(is_default order by name) from public.training_environments where id in ('00000000-0000-4000-8000-00000000e011', '00000000-0000-4000-8000-00000000e012')),
  array[true, false], 'AMB-08: o novo padrão desmarca o anterior');
select tests.push_one(tests.mutation('training_environments', '{"id": "00000000-0000-4000-8000-00000000e013", "name": "", "type": "gym", "is_default": true}'));
select is((select is_default from public.training_environments where id = '00000000-0000-4000-8000-00000000e012'), true,
  'AMB-08: padrão inválido não desmarca o atual');

-- AMB-17: equipamento desmarcado pela RPC pode ser marcado de novo.
select tests.push_one(tests.mutation('environment_equipment', jsonb_build_object('environment_id', '00000000-0000-4000-8000-00000000e011',
  'equipment_id', (select id from public.equipment where slug = 'dumbbells'), 'quantity', 2, 'available_loads_kg', array[4, 6, 8])));
select tests.push_one(tests.mutation('environment_equipment', jsonb_build_object('environment_id', '00000000-0000-4000-8000-00000000e011',
  'equipment_id', (select id from public.equipment where slug = 'dumbbells')), 'delete'));
select is(tests.push_one(tests.mutation('environment_equipment', jsonb_build_object('environment_id', '00000000-0000-4000-8000-00000000e011',
  'equipment_id', (select id from public.equipment where slug = 'dumbbells'), 'quantity', 2, 'deleted_at', null))),
  'applied', 'AMB-17: marcar de novo é aplicado');
select is((select deleted_at from public.environment_equipment where environment_id = '00000000-0000-4000-8000-00000000e011'), null,
  'AMB-17: o equipamento volta a valer');

-- SEG-12: B não altera nem exclui dados de A pela RPC.
select tests.as_user(:'b');
select is(tests.push_code(tests.mutation('workout_plans', jsonb_build_object('id', :'p1', 'name', 'Tomado', 'status', 'archived', 'source', 'manual'))),
  '42501', 'SEG-12: B não sobrescreve o plano de A');
select tests.push_one(tests.mutation('workout_plans', jsonb_build_object('id', :'p1'), 'delete'));
select is(tests.push_code(tests.mutation('environment_equipment', jsonb_build_object('environment_id', '00000000-0000-4000-8000-00000000e011',
  'equipment_id', (select id from public.equipment where slug = 'mat')))), '23503', 'SEG-12: B não marca equipamento no ambiente de A');
select tests.as_owner();
select is((select name || '/' || status || '/' || coalesce(deleted_at::text, 'ativo') from public.workout_plans where id = :'p1'), 'Celular/active/ativo',
  'SEG-12: o plano de A continua igual depois das tentativas de B');

select * from finish();
rollback;
