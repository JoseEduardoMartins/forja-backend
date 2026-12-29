import { z } from 'zod';

export const slug = z
  .string()
  .regex(/^[a-z0-9]+(?:-[a-z0-9]+)*$/, 'slug em minúsculas, números e hífens');

export const bodyAreas = [
  'shoulder',
  'elbow',
  'wrist',
  'neck',
  'lower_back',
  'hip',
  'knee',
  'ankle',
] as const;
export const movementPatterns = [
  'squat',
  'hinge',
  'lunge',
  'horizontal_push',
  'vertical_push',
  'horizontal_pull',
  'vertical_pull',
  'isolation',
  'core',
  'cardio',
  'mobility',
] as const;
export const impacts = ['low', 'medium', 'high'] as const;
export const loadModes = ['total', 'per_side', 'added', 'assisted'] as const;
export const spaces = ['small', 'normal'] as const;
export const environmentTypes = ['gym', 'home', 'condo', 'outdoor', 'other'] as const;
export const muscleRoles = ['primary', 'secondary'] as const;
export const equipmentCategories = [
  'floor',
  'free_weights',
  'benches_racks',
  'bars',
  'bands_suspension',
  'machines',
  'cables',
  'cardio',
  'household',
] as const;

/** Os 11 grupos avaliados na cobertura semanal (continuação, seção 4.1). */
export const muscleGroupSlugs = [
  'chest',
  'back',
  'shoulders',
  'biceps',
  'triceps',
  'abs',
  'lower_back',
  'glutes',
  'quads',
  'hamstrings',
  'calves',
] as const;
export type MuscleGroupSlug = (typeof muscleGroupSlugs)[number];

export const muscleGroupSchema = z.strictObject({
  slug: z.enum(muscleGroupSlugs),
  name: z.string().min(1),
});

export const equipmentSchema = z.strictObject({
  slug,
  name: z.string().min(1),
  category: z.enum(equipmentCategories),
  isImprovised: z.boolean(),
  /** Menor aumento de carga típico, em kg; `null` quando o item não tem carga. */
  defaultLoadStepKg: z.number().positive().nullable(),
});

export const familySchema = z.strictObject({
  slug,
  name: z.string().min(1),
});

const equipmentRequirement = z.strictObject({
  equipment: slug,
  minQuantity: z.number().int().min(1).max(10),
});

export const exerciseSchema = z
  .strictObject({
    slug,
    name: z.string().min(1),
    instructions: z.string().min(40, 'instruções com pelo menos uma frase completa'),
    movementPattern: z.enum(movementPatterns),
    difficulty: z.union([z.literal(1), z.literal(2), z.literal(3)]),
    impact: z.enum(impacts),
    isCompound: z.boolean(),
    isUnilateral: z.boolean(),
    tracksReps: z.boolean(),
    tracksTime: z.boolean(),
    tracksLoad: z.boolean(),
    /** Significado da carga quando ela é registrada (no catálogo ou ligada pelo usuário no treino). */
    loadMode: z.enum(loadModes),
    spaceRequired: z.enum(spaces),
    prefersMat: z.boolean(),
    family: z.strictObject({ slug, level: z.number().int().min(1) }).nullable(),
    muscles: z
      .array(z.strictObject({ muscle: z.enum(muscleGroupSlugs), role: z.enum(muscleRoles) }))
      .min(1),
    /**
     * Grupos de opção (continuação, seção 3.4): itens do mesmo grupo são necessários juntos; grupos
     * diferentes são alternativas. Lista vazia: só corpo e chão.
     */
    equipmentOptions: z.array(z.array(equipmentRequirement).min(1)),
    contraindications: z.array(z.enum(bodyAreas)),
  })
  .superRefine((exercise, ctx) => {
    if (!exercise.tracksReps && !exercise.tracksTime) {
      ctx.addIssue({ code: 'custom', message: 'repetições ou tempo deve estar ligado' });
    }
    if (!exercise.muscles.some((m) => m.role === 'primary')) {
      ctx.addIssue({ code: 'custom', message: 'precisa de pelo menos um músculo principal' });
    }
    const muscles = exercise.muscles.map((m) => m.muscle);
    if (new Set(muscles).size !== muscles.length) {
      ctx.addIssue({ code: 'custom', message: 'músculo repetido' });
    }
    if (new Set(exercise.contraindications).size !== exercise.contraindications.length) {
      ctx.addIssue({ code: 'custom', message: 'contraindicação repetida' });
    }
    exercise.equipmentOptions.forEach((group, index) => {
      const items = group.map((item) => item.equipment);
      if (new Set(items).size !== items.length) {
        ctx.addIssue({ code: 'custom', message: `item repetido no grupo de opção ${index + 1}` });
      }
    });
  });

export const environmentTemplateSchema = z.strictObject({
  slug,
  name: z.string().min(1),
  description: z.string().min(1),
  type: z.enum(environmentTypes),
  /** Na academia parcial, os itens vêm marcados, mas o app pede revisão. */
  needsReview: z.boolean(),
  equipment: z.array(z.strictObject({ equipment: slug, quantity: z.number().int().min(1) })),
});

export type MuscleGroup = z.infer<typeof muscleGroupSchema>;
export type Equipment = z.infer<typeof equipmentSchema>;
export type Family = z.infer<typeof familySchema>;
export type Exercise = z.infer<typeof exerciseSchema>;
export type ExerciseInput = z.input<typeof exerciseSchema>;
export type EnvironmentTemplate = z.infer<typeof environmentTemplateSchema>;
