import { createHash } from 'node:crypto';

import { buildEnvironmentTemplates } from './environment-templates.ts';
import { equipment } from './equipment.ts';
import { bodyweightLower } from './exercises/bodyweight-lower.ts';
import { bodyweightUpper } from './exercises/bodyweight-upper.ts';
import { coreMobilityCardio } from './exercises/core-mobility-cardio.ts';
import { weightsMachines } from './exercises/weights-machines.ts';
import { families } from './families.ts';
import { catalogId } from './ids.ts';
import { muscleGroups } from './muscles.ts';
import {
  environmentTemplateSchema,
  equipmentSchema,
  exerciseSchema,
  familySchema,
  muscleGroupSchema,
  muscleGroupSlugs,
  type EnvironmentTemplate,
  type Equipment,
  type Exercise,
  type ExerciseInput,
  type Family,
  type MuscleGroup,
} from './schema.ts';

/** Suba a cada mudança de conteúdo do catálogo: o app compara versão e hash da cópia embutida. */
export const CATALOG_VERSION = 1;

export type Catalog = {
  version: number;
  muscleGroups: MuscleGroup[];
  equipment: Equipment[];
  families: Family[];
  exercises: Exercise[];
  environmentTemplates: EnvironmentTemplate[];
};

export class CatalogError extends Error {
  constructor(readonly problems: string[]) {
    super(`Catálogo inválido:\n- ${problems.join('\n- ')}`);
  }
}

function duplicates(values: string[]): string[] {
  const seen = new Set<string>();
  return [...new Set(values.filter((value) => seen.size === seen.add(value).size))];
}

/** Valida cada item com o schema e confere as referências cruzadas. Lança `CatalogError`. */
export function validateCatalog(input: {
  muscleGroups: MuscleGroup[];
  equipment: Equipment[];
  families: Family[];
  exercises: ExerciseInput[];
  environmentTemplates: EnvironmentTemplate[];
  version?: number;
}): Catalog {
  const problems: string[] = [];
  const parse = <T>(
    schema: {
      safeParse: (
        v: unknown,
      ) =>
        | { success: true; data: T }
        | { success: false; error: { issues: { message: string; path: PropertyKey[] }[] } };
    },
    value: unknown,
    label: string,
  ): T | undefined => {
    const result = schema.safeParse(value);
    if (result.success) return result.data;
    for (const issue of result.error.issues) {
      problems.push(`${label}: ${issue.path.join('.') || '(item)'} ${issue.message}`);
    }
    return undefined;
  };

  const muscles = input.muscleGroups.map((m) => parse(muscleGroupSchema, m, `músculo ${m.slug}`));
  const equipmentItems = input.equipment.map((e) =>
    parse(equipmentSchema, e, `equipamento ${e.slug}`),
  );
  const familyItems = input.families.map((f) => parse(familySchema, f, `família ${f.slug}`));
  const exercises = input.exercises.map((e) => parse(exerciseSchema, e, `exercício ${e.slug}`));
  const templates = input.environmentTemplates.map((t) =>
    parse(environmentTemplateSchema, t, `modelo ${t.slug}`),
  );

  const muscleSlugs = input.muscleGroups.map((m) => m.slug);
  const missingMuscles = muscleGroupSlugs.filter((slug) => !muscleSlugs.includes(slug));
  if (missingMuscles.length)
    problems.push(`faltam grupos musculares: ${missingMuscles.join(', ')}`);

  for (const [label, slugs] of [
    ['músculo', muscleSlugs],
    ['equipamento', input.equipment.map((e) => e.slug)],
    ['família', input.families.map((f) => f.slug)],
    ['exercício', input.exercises.map((e) => e.slug)],
    ['modelo', input.environmentTemplates.map((t) => t.slug)],
  ] as const) {
    for (const slug of duplicates([...slugs])) problems.push(`${label} repetido: ${slug}`);
  }
  for (const name of duplicates(input.exercises.map((e) => e.name))) {
    problems.push(`nome de exercício repetido: ${name}`);
  }

  const equipmentBySlug = new Map(input.equipment.map((e) => [e.slug, e]));
  const familySlugs = new Set(input.families.map((f) => f.slug));
  for (const exercise of input.exercises) {
    for (const group of exercise.equipmentOptions) {
      for (const item of group) {
        if (!equipmentBySlug.has(item.equipment)) {
          problems.push(`exercício ${exercise.slug}: equipamento desconhecido ${item.equipment}`);
        }
      }
    }
    if (exercise.family && !familySlugs.has(exercise.family.slug)) {
      problems.push(`exercício ${exercise.slug}: família desconhecida ${exercise.family.slug}`);
    }
  }

  // Níveis de cada família: 1, 2, 3... sem lacunas nem repetição.
  for (const family of input.families) {
    const levels = input.exercises
      .filter((e) => e.family?.slug === family.slug)
      .map((e) => e.family!.level)
      .sort((a, b) => a - b);
    const expected = levels.map((_, index) => index + 1);
    if (levels.join() !== expected.join()) {
      problems.push(
        `família ${family.slug}: níveis ${levels.join(', ') || '(nenhum)'} em vez de 1 a ${levels.length}`,
      );
    }
  }

  for (const template of input.environmentTemplates) {
    for (const item of template.equipment) {
      const known = equipmentBySlug.get(item.equipment);
      if (!known)
        problems.push(`modelo ${template.slug}: equipamento desconhecido ${item.equipment}`);
      else if (known.isImprovised) {
        problems.push(
          `modelo ${template.slug}: objeto improvisado ${item.equipment} não pode vir marcado`,
        );
      }
    }
  }

  if (problems.length) throw new CatalogError(problems);
  return {
    version: input.version ?? CATALOG_VERSION,
    muscleGroups: muscles as MuscleGroup[],
    equipment: equipmentItems as Equipment[],
    families: familyItems as Family[],
    exercises: exercises as Exercise[],
    environmentTemplates: templates as EnvironmentTemplate[],
  };
}

export const exerciseInputs: ExerciseInput[] = [
  ...bodyweightUpper,
  ...bodyweightLower,
  ...coreMobilityCardio,
  ...weightsMachines,
];

export function loadCatalog(): Catalog {
  return validateCatalog({
    muscleGroups,
    equipment,
    families,
    exercises: exerciseInputs,
    environmentTemplates: buildEnvironmentTemplates(equipment),
  });
}

/** Forma publicada para o app e para o seed: com IDs e em ordem estável. */
export function toPublished(catalog: Catalog) {
  const muscleId = (slug: string) => catalogId('muscle_group', slug);
  const equipmentId = (slug: string) => catalogId('equipment', slug);
  const body = {
    version: catalog.version,
    muscleGroups: catalog.muscleGroups.map((m) => ({ id: muscleId(m.slug), ...m })),
    equipment: catalog.equipment.map((e) => ({ id: equipmentId(e.slug), ...e })),
    families: catalog.families.map((f) => ({ id: catalogId('exercise_family', f.slug), ...f })),
    exercises: catalog.exercises.map(({ family, muscles, equipmentOptions, ...exercise }) => ({
      id: catalogId('exercise', exercise.slug),
      ...exercise,
      familyId: family ? catalogId('exercise_family', family.slug) : null,
      familyLevel: family?.level ?? null,
      muscles: muscles.map((m) => ({ muscleGroupId: muscleId(m.muscle), role: m.role })),
      equipmentOptions: equipmentOptions.map((group, index) =>
        group.map((item) => ({
          optionGroup: index + 1,
          equipmentId: equipmentId(item.equipment),
          minQuantity: item.minQuantity,
        })),
      ),
    })),
    environmentTemplates: catalog.environmentTemplates.map((t) => ({
      ...t,
      equipment: t.equipment.map((item) => ({
        equipmentId: equipmentId(item.equipment),
        quantity: item.quantity,
      })),
    })),
  };
  const hash = createHash('sha256').update(JSON.stringify(body)).digest('hex');
  return { ...body, hash };
}

export type PublishedCatalog = ReturnType<typeof toPublished>;
