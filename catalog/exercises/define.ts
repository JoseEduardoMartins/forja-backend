import type { ExerciseInput, MuscleGroupSlug } from '../schema.ts';

type BodyArea = ExerciseInput['contraindications'][number];
type Controls = 'R' | 'T' | 'RT' | 'RL' | 'TL' | 'RTL';
/** Item de um grupo de opção: slug (quantidade 1) ou [slug, quantidade mínima]. */
type Requirement = string | [string, number];

export type ExerciseDef = {
  slug: string;
  name: string;
  instructions: string;
  pattern: ExerciseInput['movementPattern'];
  difficulty: 1 | 2 | 3;
  primary: MuscleGroupSlug[];
  secondary?: MuscleGroupSlug[];
  controls: Controls;
  loadMode?: ExerciseInput['loadMode'];
  impact?: ExerciseInput['impact'];
  compound?: boolean;
  unilateral?: boolean;
  space?: ExerciseInput['spaceRequired'];
  mat?: boolean;
  family?: [string, number];
  /** Grupos alternativos; dentro de cada grupo, todos os itens são necessários. */
  equipment?: Requirement[][];
  contra?: BodyArea[];
};

/** Converte a forma curta usada nos arquivos do catálogo na forma validada pelo schema. */
export function define(def: ExerciseDef): ExerciseInput {
  return {
    slug: def.slug,
    name: def.name,
    instructions: def.instructions,
    movementPattern: def.pattern,
    difficulty: def.difficulty,
    impact: def.impact ?? 'low',
    isCompound: def.compound ?? false,
    isUnilateral: def.unilateral ?? false,
    tracksReps: def.controls.includes('R'),
    tracksTime: def.controls.includes('T'),
    tracksLoad: def.controls.includes('L'),
    loadMode: def.loadMode ?? 'total',
    spaceRequired: def.space ?? 'small',
    prefersMat: def.mat ?? false,
    family: def.family ? { slug: def.family[0], level: def.family[1] } : null,
    muscles: [
      ...def.primary.map((muscle) => ({ muscle, role: 'primary' as const })),
      ...(def.secondary ?? []).map((muscle) => ({ muscle, role: 'secondary' as const })),
    ],
    equipmentOptions: (def.equipment ?? []).map((group) =>
      group.map((item) =>
        typeof item === 'string'
          ? { equipment: item, minQuantity: 1 }
          : { equipment: item[0], minQuantity: item[1] },
      ),
    ),
    contraindications: def.contra ?? [],
  };
}
