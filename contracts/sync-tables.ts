/**
 * Tabelas sincronizadas entre o SQLite do aparelho e o Postgres (continuação, seção 2.3).
 *
 * Lista fixa: só estas tabelas e colunas passam pela RPC. A migração do banco guarda a mesma lista
 * em private.sync_tables, e um teste pgTAP confere que as duas são iguais e que cada tabela tem
 * exatamente estas colunas. O app usa o arquivo gerado para montar o SQLite (parte 2d).
 *
 * - `position`: ordem de dependência, usada no envio e no recebimento.
 * - `key`: chave primária, na ordem do cursor.
 * - `columns`: todas as colunas, como o recebimento as devolve.
 * - `push`: se o aparelho pode enviar alterações; o catálogo de referência só é recebido.
 * - `pushColumns`: colunas que o envio grava. `user_id`, `updated_at` e o dono do exercício são
 *   definidos pelo servidor; enviá-los não tem efeito. Qualquer outra coluna faz o item ser recusado.
 * - `owner`: coluna preenchida com auth.uid() no envio.
 */
export interface SyncTable {
  name: string;
  position: number;
  key: string[];
  columns: string[];
  push: boolean;
  pushColumns: string[];
  owner: 'user_id' | 'owner_id' | null;
}

const SERVER_SET = ['user_id', 'updated_at'];

function table(
  name: string,
  key: string[],
  columns: string[],
  options: { push?: boolean; owner?: 'user_id' | 'owner_id' | null; notPushed?: string[] } = {},
): Omit<SyncTable, 'position'> {
  const push = options.push ?? true;
  const owner = options.owner === undefined ? 'user_id' : options.owner;
  const blocked = new Set([...SERVER_SET, ...(owner ? [owner] : []), ...(options.notPushed ?? [])]);
  return {
    name,
    key,
    columns,
    push,
    pushColumns: push ? columns.filter((c) => !blocked.has(c)) : [],
    owner: push ? owner : null,
  };
}

const ts = ['created_at', 'updated_at', 'deleted_at'];

export const syncTables: SyncTable[] = [
  table('muscle_groups', ['id'], ['id', 'slug', 'name', ...ts], { push: false }),
  table(
    'equipment',
    ['id'],
    ['id', 'slug', 'name', 'category', 'is_improvised', 'default_load_step_kg', ...ts],
    {
      push: false,
    },
  ),
  table('exercise_families', ['id'], ['id', 'slug', 'name', ...ts], { push: false }),
  // Exercícios globais chegam pelo recebimento; o envio só cria e altera os próprios.
  table(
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
      ...ts,
    ],
    { owner: 'owner_id', notPushed: ['slug', 'family_id', 'family_level'] },
  ),
  table(
    'exercise_muscles',
    ['exercise_id', 'muscle_group_id'],
    ['exercise_id', 'muscle_group_id', 'role', ...ts],
    {
      owner: null,
    },
  ),
  table(
    'exercise_equipment',
    ['exercise_id', 'option_group', 'equipment_id'],
    ['exercise_id', 'option_group', 'equipment_id', 'min_quantity', ...ts],
    { owner: null },
  ),
  table(
    'exercise_contraindications',
    ['exercise_id', 'body_area'],
    ['exercise_id', 'body_area', ...ts],
    {
      owner: null,
    },
  ),
  table(
    'profiles',
    ['user_id'],
    [
      'user_id',
      'name',
      'birth_date',
      'height_cm',
      'sex',
      'experience_level',
      'onboarding_completed_at',
      ...ts,
    ],
  ),
  table('body_measurements', ['id'], ['id', 'user_id', 'weight_kg', 'measured_at', ...ts]),
  table(
    'training_preferences',
    ['user_id'],
    [
      'user_id',
      'goal',
      'days_per_week',
      'session_minutes',
      'training_style',
      'priority_muscle_ids',
      ...ts,
    ],
  ),
  table(
    'health_screenings',
    ['id'],
    [
      'id',
      'user_id',
      'answers',
      'needs_clearance',
      'clearance_confirmed_at',
      'consent_version',
      'consented_at',
      ...ts,
    ],
  ),
  table('user_limitations', ['id'], ['id', 'user_id', 'body_area', 'notes', ...ts]),
  table(
    'user_exercise_preferences',
    ['user_id', 'exercise_id'],
    ['user_id', 'exercise_id', 'preference', ...ts],
  ),
  table(
    'training_environments',
    ['id'],
    ['id', 'user_id', 'name', 'type', 'space', 'allows_impact', 'is_default', ...ts],
  ),
  table(
    'environment_equipment',
    ['environment_id', 'equipment_id'],
    [
      'environment_id',
      'equipment_id',
      'user_id',
      'quantity',
      'available_loads_kg',
      'load_step_kg',
      'max_load_kg',
      'safety_confirmed_at',
      ...ts,
    ],
  ),
  table(
    'workout_plans',
    ['id'],
    [
      'id',
      'user_id',
      'name',
      'status',
      'source',
      'seed',
      'generator_version',
      'generation_input',
      ...ts,
    ],
  ),
  table(
    'workouts',
    ['id'],
    ['id', 'user_id', 'plan_id', 'name', 'position', 'estimated_minutes', 'environment_id', ...ts],
  ),
  table(
    'workout_exercises',
    ['id'],
    [
      'id',
      'user_id',
      'workout_id',
      'exercise_id',
      'position',
      'sets',
      'tracks_reps',
      'tracks_time',
      'tracks_load',
      'load_mode',
      'reps_min',
      'reps_max',
      'duration_min_s',
      'duration_max_s',
      'target_load_kg',
      'rest_s',
      'notes',
      'is_locked',
      ...ts,
    ],
  ),
  table(
    'workout_sessions',
    ['id'],
    [
      'id',
      'user_id',
      'workout_id',
      'environment_id',
      'environment_snapshot',
      'workout_name_snapshot',
      'status',
      'started_at',
      'finished_at',
      'notes',
      ...ts,
    ],
  ),
  table(
    'session_exercises',
    ['id'],
    [
      'id',
      'user_id',
      'session_id',
      'exercise_id',
      'workout_exercise_id',
      'exercise_name_snapshot',
      'position',
      'prescription_snapshot',
      'effort',
      'had_pain',
      ...ts,
    ],
  ),
  table(
    'session_sets',
    ['id'],
    [
      'id',
      'user_id',
      'session_exercise_id',
      'set_number',
      'is_warmup',
      'reps',
      'duration_s',
      'load_kg',
      'completed_at',
      ...ts,
    ],
  ),
  table(
    'progression_suggestions',
    ['id'],
    [
      'id',
      'user_id',
      'workout_exercise_id',
      'session_exercise_id',
      'action',
      'variable',
      'current_value',
      'suggested_value',
      'suggested_exercise_id',
      'reason_code',
      'message',
      'status',
      'algorithm_version',
      ...ts,
    ],
  ),
].map((t, i) => ({ ...t, position: i + 1 }));
