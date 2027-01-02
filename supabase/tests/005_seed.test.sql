-- CAT-07: o seed do catálogo é idempotente. Regras: seção 10 do original, decisão 22.
-- As contagens são só do catálogo global: exercícios próprios de um usuário (de outros testes no
-- mesmo banco) não são do seed.
begin;
\ir support/helpers.psql
select plan(12);

select is((select count(*)::int from public.muscle_groups), (private.catalog_release() -> 'counts' ->> 'muscle_groups')::int,
  'CAT-07: seed carregou todos os grupos musculares');
select is((select count(*)::int from public.equipment), (private.catalog_release() -> 'counts' ->> 'equipment')::int,
  'CAT-07: seed carregou todos os equipamentos');
select is((select count(*)::int from public.exercises where owner_id is null), (private.catalog_release() -> 'counts' ->> 'exercises')::int,
  'CAT-07: seed carregou todos os exercícios globais');
select is((select count(*)::int from public.exercise_equipment l join public.exercises e on e.id = l.exercise_id where e.owner_id is null),
  (private.catalog_release() -> 'counts' ->> 'exercise_equipment')::int,
  'CAT-07: seed carregou todos os requisitos de equipamento');
select is((select count(*)::int from public.exercise_muscles l join public.exercises e on e.id = l.exercise_id where e.owner_id is null),
  (private.catalog_release() -> 'counts' ->> 'exercise_muscles')::int,
  'CAT-07: seed carregou todos os músculos dos exercícios');

-- Dentro da transação now() é fixo: qualquer linha reescrita pelo seed teria updated_at = now().
select private.apply_catalog();
select is(
  (select count(*)::int from (
    select updated_at from public.muscle_groups union all select updated_at from public.equipment
    union all select updated_at from public.exercise_families union all select updated_at from public.exercises
    union all select updated_at from public.exercise_muscles union all select updated_at from public.exercise_equipment
    union all select updated_at from public.exercise_contraindications
  ) t where updated_at = now()),
  0,
  'CAT-07: rodar o seed de novo não reescreve nenhuma linha');
select is((select count(*)::int from public.exercises where owner_id is null), (private.catalog_release() -> 'counts' ->> 'exercises')::int,
  'CAT-07: rodar o seed de novo não duplica exercícios');

-- Linha alterada à mão volta ao valor da fonte, e só ela é reescrita.
update public.exercises set name = 'Nome trocado' where id = tests.exercise_id('push-up');
select private.apply_catalog();
select is((select name from public.exercises where id = tests.exercise_id('push-up')), 'Flexão',
  'CAT-07: o seed restaura o valor da fonte');
select is((select count(*)::int from public.exercises where updated_at = now()), 1,
  'CAT-07: o seed reescreve só a linha que mudou');

-- Ligação excluída que continua na fonte é reativada.
update public.exercise_muscles set deleted_at = now()
where exercise_id = tests.exercise_id('push-up') and role = 'primary';
select private.apply_catalog();
select is((select count(*)::int from public.exercise_muscles where exercise_id = tests.exercise_id('push-up') and deleted_at is not null), 0,
  'CAT-07: o seed reativa a ligação que ainda está na fonte');

-- Exercício global fora da fonte é desativado, não apagado (CAT-09).
insert into public.exercises (id, slug, name, movement_pattern, difficulty, impact, tracks_reps, tracks_time, tracks_load)
values ('00000000-0000-4000-8000-000000000001', 'antigo', 'Exercício antigo', 'core', 1, 'low', true, false, false);
select private.apply_catalog();
select is((select is_active from public.exercises where slug = 'antigo'), false,
  'CAT-07: exercício global que saiu da fonte é desativado');
select is((select count(*)::int from public.exercises where slug = 'antigo'), 1,
  'CAT-09: exercício global que saiu da fonte não é apagado');

select * from finish();
rollback;
