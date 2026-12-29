-- Ambientes de treino (continuação, seção 3).
begin;
\ir support/helpers.psql
select plan(11);
select tests.create_user('a@example.test') as a \gset
select tests.create_user('b@example.test') as b \gset
select tests.make_environment(:'a', 'Casa') as home \gset
select id as chair from public.equipment where slug = 'chair' \gset
select id as mat from public.equipment where slug = 'mat' \gset

-- AMB-06: objeto improvisado só entra marcado e confirmado como seguro.
select is(tests.sqlstate_of(format(
  'insert into public.environment_equipment (environment_id, equipment_id, user_id) values (%L, %L, %L)', :'home', :'chair', :'a')),
  '23514', 'AMB-06: cadeira sem confirmação de segurança é recusada');
select is(tests.sqlstate_of(format(
  'insert into public.environment_equipment (environment_id, equipment_id, user_id) values (%L, %L, %L)', :'home', :'mat', :'a')),
  null, 'AMB-06: item comum não precisa de confirmação');
insert into public.environment_equipment (environment_id, equipment_id, user_id, safety_confirmed_at)
values (:'home', :'chair', :'a', now());
select is((select count(*)::int from public.environment_equipment where equipment_id = :'chair'), 1,
  'AMB-06: cadeira confirmada como segura é gravada');
select is(tests.sqlstate_of(format(
  'update public.environment_equipment set safety_confirmed_at = null where environment_id = %L and equipment_id = %L', :'home', :'chair')),
  '23514', 'AMB-06: tirar a confirmação de um item marcado é recusado');
select is(tests.sqlstate_of(format(
  'update public.environment_equipment set safety_confirmed_at = null, deleted_at = now() where environment_id = %L and equipment_id = %L', :'home', :'chair')),
  null, 'AMB-06: desmarcar o item improvisado continua possível');

-- AMB-08 (índice): um ambiente padrão por usuário no banco.
select tests.make_environment(:'a', 'Academia', true) as gym \gset
select is(tests.sqlstate_of(format(
  $$insert into public.training_environments (user_id, name, type, is_default) values (%L, 'Praça', 'outdoor', true)$$, :'a')),
  '23505', 'AMB-08: o banco recusa um segundo ambiente padrão do mesmo usuário');
select is(tests.sqlstate_of(format(
  $$insert into public.training_environments (user_id, name, type, is_default) values (%L, 'Casa', 'home', true)$$, :'b')),
  null, 'AMB-08: outro usuário tem o próprio ambiente padrão');
update public.training_environments set deleted_at = now() where id = :'gym';
select is(tests.sqlstate_of(format(
  $$insert into public.training_environments (user_id, name, type, is_default) values (%L, 'Praça', 'outdoor', true)$$, :'a')),
  null, 'AMB-08: ambiente padrão excluído não impede um novo padrão');

-- AMB-09: excluir o ambiente preserva o treino e o histórico.
select tests.make_environment(:'a', 'Condomínio') as condo \gset
select tests.make_plan(:'a') as plan \gset
select tests.make_workout(:'a', :'plan', :'condo') as workout \gset
select tests.make_session(:'a', :'workout', 'completed') as session \gset
update public.workout_sessions set environment_id = :'condo', environment_snapshot = '{"name": "Condomínio"}' where id = :'session';
delete from public.training_environments where id = :'condo';
select is((select environment_id from public.workouts where id = :'workout'), null,
  'AMB-09: o treino continua e passa a pedir um novo ambiente');
select is((select environment_snapshot ->> 'name' from public.workout_sessions where id = :'session'), 'Condomínio',
  'AMB-09: a sessão continua com a cópia do ambiente');
select is((select count(*)::int from public.workout_sessions where id = :'session' and workout_id = :'workout'), 1,
  'AMB-09: a sessão continua ligada ao treino');

select * from finish();
rollback;
