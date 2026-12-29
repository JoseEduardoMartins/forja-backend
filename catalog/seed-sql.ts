import type { PublishedCatalog } from './index.ts';

type Value = string | number | boolean | null;

function literal(value: Value): string {
  if (value === null) return 'null';
  if (typeof value === 'boolean') return value ? 'true' : 'false';
  if (typeof value === 'number') {
    if (!Number.isFinite(value)) throw new Error(`número inválido: ${value}`);
    return String(value);
  }
  return `'${value.replace(/'/g, "''")}'`;
}

/**
 * Upsert idempotente: só reescreve a linha quando algum valor mudou (CAT-07), e reativa um item
 * que tinha sido excluído e voltou à fonte.
 */
function upsert(table: string, key: string[], columns: string[], rows: Value[][]): string {
  if (rows.length === 0) return '';
  const updatable = columns.filter((c) => !key.includes(c));
  const values = rows.map((row) => `    (${row.map(literal).join(', ')})`).join(',\n');
  const set = [...updatable.map((c) => `${c} = excluded.${c}`), 'deleted_at = null'].join(', ');
  const current = [...updatable, 'deleted_at'].map((c) => `t.${c}`).join(', ');
  const incoming = [...updatable.map((c) => `excluded.${c}`), 'null::timestamptz'].join(', ');
  return [
    `  insert into public.${table} as t (${columns.join(', ')}) values`,
    values,
    `  on conflict (${key.join(', ')}) do update set ${set}`,
    `  where (${current}) is distinct from (${incoming});`,
  ].join('\n');
}

/** Marca como excluídas as linhas globais que saíram da fonte. */
function softDeleteMissing(table: string, where: string, key: string[], rows: Value[][]): string {
  const tuples = rows.map((row) => `(${row.map(literal).join(', ')})`).join(', ');
  const keep = rows.length ? `and (${key.join(', ')}) not in (${tuples})` : '';
  return `  update public.${table} set deleted_at = now() where deleted_at is null and ${where} ${keep};`;
}

export function seedSql(catalog: PublishedCatalog): string {
  const exerciseIds = catalog.exercises.map((e) => e.id);
  const globalExercise = `exercise_id in (select id from public.exercises where owner_id is null)`;

  const muscles = catalog.muscleGroups.map((m) => [m.id, m.slug, m.name]);
  const equipment = catalog.equipment.map((e) => [
    e.id,
    e.slug,
    e.name,
    e.category,
    e.isImprovised,
    e.defaultLoadStepKg,
  ]);
  const families = catalog.families.map((f) => [f.id, f.slug, f.name]);
  const exercises = catalog.exercises.map((e) => [
    e.id,
    null,
    e.slug,
    e.name,
    e.instructions,
    e.movementPattern,
    e.difficulty,
    e.impact,
    e.isCompound,
    e.isUnilateral,
    e.tracksReps,
    e.tracksTime,
    e.tracksLoad,
    e.loadMode,
    e.spaceRequired,
    e.prefersMat,
    e.familyId,
    e.familyLevel,
    true,
  ]);
  const exerciseMuscles = catalog.exercises.flatMap((e) =>
    e.muscles.map((m) => [e.id, m.muscleGroupId, m.role]),
  );
  const exerciseEquipment = catalog.exercises.flatMap((e) =>
    e.equipmentOptions
      .flat()
      .map((item) => [e.id, item.optionGroup, item.equipmentId, item.minQuantity]),
  );
  const contraindications = catalog.exercises.flatMap((e) =>
    e.contraindications.map((area) => [e.id, area]),
  );

  const counts = {
    muscle_groups: muscles.length,
    equipment: equipment.length,
    exercise_families: families.length,
    exercises: exercises.length,
    exercise_muscles: exerciseMuscles.length,
    exercise_equipment: exerciseEquipment.length,
    exercise_contraindications: contraindications.length,
  };

  return `-- Gerado por \`npm run catalog:build\` a partir de catalog/. Não edite à mão.
-- Catálogo versão ${catalog.version}, hash ${catalog.hash}.
-- Idempotente: rodar de novo não altera nenhuma linha (CAT-07).

create or replace function private.apply_catalog() returns void
language plpgsql
set search_path = ''
as $catalog$
begin
${upsert('muscle_groups', ['id'], ['id', 'slug', 'name'], muscles)}
${softDeleteMissing(
  'muscle_groups',
  'true',
  ['id'],
  muscles.map((r) => [r[0]!]),
)}

${upsert('equipment', ['id'], ['id', 'slug', 'name', 'category', 'is_improvised', 'default_load_step_kg'], equipment)}
${softDeleteMissing(
  'equipment',
  'true',
  ['id'],
  equipment.map((r) => [r[0]!]),
)}

${upsert('exercise_families', ['id'], ['id', 'slug', 'name'], families)}
${softDeleteMissing(
  'exercise_families',
  'true',
  ['id'],
  families.map((r) => [r[0]!]),
)}

${upsert(
  'exercises',
  ['id'],
  [
    'id',
    'owner_id',
    'slug',
    'name',
    'instructions',
    'movement_pattern',
    'difficulty',
    'impact',
    'is_compound',
    'is_unilateral',
    'tracks_reps',
    'tracks_time',
    'tracks_load',
    'load_mode',
    'space_required',
    'prefers_mat',
    'family_id',
    'family_level',
    'is_active',
  ],
  exercises,
)}
  -- Exercício global que saiu da fonte é desativado, não apagado: pode ter histórico (CAT-09).
  update public.exercises set is_active = false
  where owner_id is null and is_active and id <> all (array[${exerciseIds.map(literal).join(', ')}]::uuid[]);

${upsert('exercise_muscles', ['exercise_id', 'muscle_group_id'], ['exercise_id', 'muscle_group_id', 'role'], exerciseMuscles)}
${softDeleteMissing(
  'exercise_muscles',
  globalExercise,
  ['exercise_id', 'muscle_group_id'],
  exerciseMuscles.map((r) => [r[0]!, r[1]!]),
)}

${upsert('exercise_equipment', ['exercise_id', 'option_group', 'equipment_id'], ['exercise_id', 'option_group', 'equipment_id', 'min_quantity'], exerciseEquipment)}
${softDeleteMissing(
  'exercise_equipment',
  globalExercise,
  ['exercise_id', 'option_group', 'equipment_id'],
  exerciseEquipment.map((r) => [r[0]!, r[1]!, r[2]!]),
)}

${upsert('exercise_contraindications', ['exercise_id', 'body_area'], ['exercise_id', 'body_area'], contraindications)}
${softDeleteMissing('exercise_contraindications', globalExercise, ['exercise_id', 'body_area'], contraindications)}
end;
$catalog$;

-- Versão, hash e quantidades esperadas, para os testes conferirem o que foi carregado.
create or replace function private.catalog_release() returns jsonb
language sql
immutable
set search_path = ''
as $release$
  select ${literal(JSON.stringify({ version: catalog.version, hash: catalog.hash, counts }))}::jsonb
$release$;

revoke all on function private.apply_catalog() from public, anon, authenticated;
revoke all on function private.catalog_release() from public, anon, authenticated;

select private.apply_catalog();
`;
}
