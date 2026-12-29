-- Regras do banco que a sincronização usa (continuação, seções 2.3 e 2.4).
begin;
\ir support/helpers.psql
select plan(14);
select tests.create_user('a@example.test') as a \gset
select tests.create_user('b@example.test') as b \gset

-- SIN-19: updated_at é sempre do servidor.
insert into public.workout_plans (user_id, name, status, source, created_at, updated_at)
values (:'a', 'Offline', 'archived', 'manual', '2026-01-01T10:00:00Z', '2000-01-01T00:00:00Z')
returning id as plan \gset
select is((select updated_at from public.workout_plans where id = :'plan'), now(),
  'SIN-19: updated_at enviado na criação é trocado pelo do servidor');
select is((select created_at from public.workout_plans where id = :'plan'), '2026-01-01T10:00:00Z'::timestamptz,
  'SIN-19: created_at registrado offline é mantido');
update public.workout_plans set name = 'Editado', updated_at = '2000-01-01', created_at = '1999-01-01' where id = :'plan';
select is((select updated_at from public.workout_plans where id = :'plan'), now(),
  'SIN-19: updated_at enviado na alteração é trocado pelo do servidor');
select is((select created_at from public.workout_plans where id = :'plan'), '2026-01-01T10:00:00Z'::timestamptz,
  'SIN-19: created_at nunca muda depois da criação');

-- SIN-08: exclusão vence a edição que chega depois.
update public.workout_plans set deleted_at = now() where id = :'plan';
update public.workout_plans set name = 'Editado em outro aparelho', deleted_at = null where id = :'plan';
select is((select name from public.workout_plans where id = :'plan'), 'Editado',
  'SIN-08: edição depois da exclusão não é aplicada');
select isnt((select deleted_at from public.workout_plans where id = :'plan'), null,
  'SIN-08: a linha continua excluída');

-- AMB-17: linha de ligação excluída pode ser marcada de novo.
select tests.make_environment(:'a') as env \gset
insert into public.environment_equipment (environment_id, equipment_id, user_id)
values (:'env', (select id from public.equipment where slug = 'mat'), :'a');
update public.environment_equipment set deleted_at = now() where environment_id = :'env';
update public.environment_equipment set deleted_at = null where environment_id = :'env';
select is((select deleted_at from public.environment_equipment where environment_id = :'env'), null,
  'AMB-17: equipamento desmarcado pode ser marcado de novo');

-- SIN-09: sessão finalizada não volta para em andamento.
select tests.make_session(:'a', null, 'completed') as done \gset
select tests.make_session(:'a', null, 'abandoned') as dropped \gset
update public.workout_sessions set status = 'in_progress', finished_at = null where id in (:'done', :'dropped');
select is((select status from public.workout_sessions where id = :'done'), 'completed',
  'SIN-09: sessão concluída continua concluída');
select isnt((select finished_at from public.workout_sessions where id = :'done'), null,
  'SIN-09: sessão concluída mantém o horário de término');
select is((select status from public.workout_sessions where id = :'dropped'), 'abandoned',
  'SIN-09: sessão abandonada não volta para em andamento');

-- SIN-10: séries de dois aparelhos com o mesmo número são mantidas.
select tests.make_session(:'a') as live \gset
select tests.make_session_exercise(:'a', :'live') as se \gset
select tests.make_set(:'a', :'se', 10);
select tests.make_set(:'a', :'se', 12);
select is((select count(*)::int from public.session_sets where session_exercise_id = :'se' and set_number = 1), 2,
  'SIN-10: as duas séries número 1 são mantidas');

-- EXE-16 (banco): duas sessões em andamento do mesmo usuário são aceitas.
select is(tests.sqlstate_of(format(
  $$insert into public.workout_sessions (user_id, workout_name_snapshot, status, started_at) values (%L, 'Outro aparelho', 'in_progress', now())$$, :'a')),
  null, 'EXE-16: o banco mantém duas sessões em andamento do mesmo usuário');

-- SIN-11 (índice): o banco nunca guarda dois planos ativos do mesmo usuário.
select tests.make_plan(:'a') as active \gset
select is(tests.sqlstate_of(format(
  $$insert into public.workout_plans (user_id, name, status, source) values (%L, 'Outro', 'active', 'manual')$$, :'a')),
  '23505', 'SIN-11: um segundo plano ativo do mesmo usuário é recusado');
select is(tests.sqlstate_of(format(
  $$insert into public.workout_plans (user_id, name, status, source) values (%L, 'Outro', 'active', 'manual')$$, :'b')),
  null, 'SIN-11: o plano ativo de outro usuário não interfere');

select * from finish();
rollback;
