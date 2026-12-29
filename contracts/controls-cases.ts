/**
 * Tabela única de casos dos controles (CTL-08, decisão 26).
 *
 * Cada caso é uma prescrição de exercício no treino. O valor esperado vem dos documentos
 * (seção 2 do original e regras CTL da matriz), nunca do comportamento atual do código.
 * O mesmo arquivo gerado roda contra o Postgres (backend) e o SQLite (app); na Fase 4,
 * também contra o schema Zod do domínio.
 */

export type LoadMode = 'total' | 'per_side' | 'added' | 'assisted';

export interface PrescriptionRow {
  sets: number;
  tracks_reps: boolean;
  tracks_time: boolean;
  tracks_load: boolean;
  load_mode: LoadMode | string | null;
  reps_min: number | null;
  reps_max: number | null;
  duration_min_s: number | null;
  duration_max_s: number | null;
  target_load_kg: number | null;
  rest_s: number;
}

export interface ControlCase {
  /** Regra da matriz que o caso verifica. */
  rule: string;
  description: string;
  valid: boolean;
  row: PrescriptionRow;
}

const off = {
  tracks_reps: false,
  tracks_time: false,
  tracks_load: false,
  load_mode: null,
  reps_min: null,
  reps_max: null,
  duration_min_s: null,
  duration_max_s: null,
  target_load_kg: null,
} as const;

const reps = (min: number | null, max: number | null) => ({
  tracks_reps: true,
  reps_min: min,
  reps_max: max,
});
const time = (min: number | null, max: number | null) => ({
  tracks_time: true,
  duration_min_s: min,
  duration_max_s: max,
});
const load = (mode: string | null, kg: number | null) => ({
  tracks_load: true,
  load_mode: mode,
  target_load_kg: kg,
});

function row(...parts: Partial<PrescriptionRow>[]): PrescriptionRow {
  return Object.assign({ sets: 3, rest_s: 60 }, off, ...parts) as PrescriptionRow;
}

const ok = (rule: string, description: string, r: PrescriptionRow): ControlCase => ({
  rule,
  description,
  valid: true,
  row: r,
});
const no = (rule: string, description: string, r: PrescriptionRow): ControlCase => ({
  rule,
  description,
  valid: false,
  row: r,
});

export const controlCases: ControlCase[] = [
  // CTL-01: repetições ou tempo; as 6 combinações com um deles são aceitas.
  ok('CTL-01', 'só repetições (flexão 3 × 10–15)', row(reps(10, 15))),
  ok('CTL-01', 'só tempo (bicicleta 1 × 15 min)', row({ sets: 1 }, time(900, 900))),
  ok('CTL-01', 'repetições + tempo (prancha 3 × 4 de 20 s)', row(reps(4, 4), time(20, 20))),
  ok('CTL-01', 'repetições + carga (supino 3 × 8–12, 40 kg)', row(reps(8, 12), load('total', 40))),
  ok(
    'CTL-01',
    'tempo + carga (caminhada do fazendeiro 3 × 40 s, 20 kg)',
    row(time(40, 40), load('per_side', 20)),
  ),
  ok('CTL-01', 'repetições + tempo + carga', row(reps(8, 12), time(2, 3), load('total', 20))),
  no('CTL-01', 'só carga é recusado', row(load('total', 40))),
  no('CTL-01', 'nenhum controle é recusado', row()),

  // CTL-02: controle desligado é NULL, nunca 0.
  no('CTL-02', 'carga desligada com 0 kg é recusada', row(reps(8, 12), { target_load_kg: 0 })),
  no(
    'CTL-02',
    'tempo desligado com 0 s é recusado',
    row(reps(8, 12), { duration_min_s: 0, duration_max_s: 0 }),
  ),
  no(
    'CTL-02',
    'repetições desligadas com 0 são recusadas',
    row(time(30, 45), { reps_min: 0, reps_max: 0 }),
  ),

  // CTL-05: mínimo não supera máximo.
  ok('CTL-05', 'faixa 8–12 aceita', row(reps(8, 12))),
  ok('CTL-05', 'faixa 10–10 aceita', row(reps(10, 10))),
  no('CTL-05', 'faixa 12–8 recusada', row(reps(12, 8))),
  ok('CTL-05', 'tempo 30–30 s aceito', row(time(30, 30))),
  no('CTL-05', 'tempo 60–30 s recusado', row(time(60, 30))),

  // CTL-06: séries de 1 a 10.
  no('CTL-06', '0 séries recusado', row({ sets: 0 }, reps(8, 12))),
  ok('CTL-06', '1 série aceita', row({ sets: 1 }, reps(8, 12))),
  ok('CTL-06', '10 séries aceitas', row({ sets: 10 }, reps(8, 12))),
  no('CTL-06', '11 séries recusado', row({ sets: 11 }, reps(8, 12))),

  // CTL-09: valores nunca negativos.
  no('CTL-09', 'repetições negativas recusadas', row(reps(-1, 12))),
  no('CTL-09', 'tempo negativo recusado', row(time(-10, 30))),
  no('CTL-09', 'carga negativa recusada', row(reps(8, 12), load('total', -2.5))),
  no('CTL-09', 'descanso negativo recusado', row({ rest_s: -1 }, reps(8, 12))),

  // CTL-10: faixa obrigatória com o controle ligado; meta de carga pode ficar vazia.
  no('CTL-10', 'repetições ligadas sem faixa recusadas', row(reps(null, null))),
  no('CTL-10', 'repetições ligadas só com o mínimo recusadas', row(reps(8, null))),
  no('CTL-10', 'tempo ligado sem faixa recusado', row(time(null, null))),
  ok('CTL-10', 'carga ligada sem meta aceita', row(reps(8, 12), load('total', null))),

  // CTL-12: load_mode só aceita os 4 significados e acompanha o controle de carga.
  ok('CTL-12', 'load_mode total', row(reps(8, 12), load('total', 40))),
  ok('CTL-12', 'load_mode per_side', row(reps(8, 12), load('per_side', 12))),
  ok('CTL-12', 'load_mode added', row(reps(5, 8), load('added', 10))),
  ok('CTL-12', 'load_mode assisted', row(reps(5, 8), load('assisted', 30))),
  no('CTL-12', 'load_mode desconhecido recusado', row(reps(8, 12), load('kg', 40))),
  no('CTL-12', 'carga ligada sem load_mode recusada', row(reps(8, 12), load(null, 40))),
  no('CTL-12', 'carga desligada com load_mode recusada', row(reps(8, 12), { load_mode: 'total' })),
];
