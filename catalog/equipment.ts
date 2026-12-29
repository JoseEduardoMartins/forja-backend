import type { Equipment } from './schema.ts';

type Item = Omit<Equipment, 'isImprovised'> & { isImprovised?: boolean };

const items: Item[] = [
  // Chão e acessórios
  { slug: 'mat', name: 'Colchonete', category: 'floor', defaultLoadStepKg: null },
  { slug: 'ab-wheel', name: 'Roda abdominal', category: 'floor', defaultLoadStepKg: null },
  { slug: 'jump-rope', name: 'Corda de pular', category: 'floor', defaultLoadStepKg: null },
  { slug: 'step-platform', name: 'Step', category: 'floor', defaultLoadStepKg: null },

  // Pesos livres
  { slug: 'dumbbells', name: 'Halteres', category: 'free_weights', defaultLoadStepKg: 2 },
  { slug: 'kettlebell', name: 'Kettlebell', category: 'free_weights', defaultLoadStepKg: 4 },
  { slug: 'barbell', name: 'Barra com anilhas', category: 'free_weights', defaultLoadStepKg: 2.5 },
  { slug: 'ez-bar', name: 'Barra W', category: 'free_weights', defaultLoadStepKg: 2.5 },

  // Bancos e suportes
  { slug: 'flat-bench', name: 'Banco reto', category: 'benches_racks', defaultLoadStepKg: null },
  {
    slug: 'adjustable-bench',
    name: 'Banco inclinável',
    category: 'benches_racks',
    defaultLoadStepKg: null,
  },
  {
    slug: 'squat-rack',
    name: 'Suporte de agachamento (gaiola)',
    category: 'benches_racks',
    defaultLoadStepKg: null,
  },
  {
    slug: 'roman-chair',
    name: 'Banco romano (extensão lombar)',
    category: 'benches_racks',
    defaultLoadStepKg: null,
  },

  // Barras
  { slug: 'pull-up-bar', name: 'Barra fixa', category: 'bars', defaultLoadStepKg: null },
  { slug: 'low-bar', name: 'Barra fixa baixa', category: 'bars', defaultLoadStepKg: null },
  { slug: 'dip-bars', name: 'Paralelas', category: 'bars', defaultLoadStepKg: null },

  // Elásticos e fita
  {
    slug: 'resistance-band',
    name: 'Elástico com alças',
    category: 'bands_suspension',
    defaultLoadStepKg: null,
  },
  { slug: 'mini-band', name: 'Miniband', category: 'bands_suspension', defaultLoadStepKg: null },
  {
    slug: 'suspension-trainer',
    name: 'Fita de suspensão',
    category: 'bands_suspension',
    defaultLoadStepKg: null,
  },

  // Máquinas
  { slug: 'leg-press', name: 'Leg press', category: 'machines', defaultLoadStepKg: 10 },
  { slug: 'leg-extension', name: 'Cadeira extensora', category: 'machines', defaultLoadStepKg: 5 },
  { slug: 'leg-curl', name: 'Mesa flexora', category: 'machines', defaultLoadStepKg: 5 },
  { slug: 'hip-abductor', name: 'Cadeira abdutora', category: 'machines', defaultLoadStepKg: 5 },
  {
    slug: 'calf-machine',
    name: 'Máquina de panturrilha',
    category: 'machines',
    defaultLoadStepKg: 5,
  },
  { slug: 'chest-press', name: 'Supino na máquina', category: 'machines', defaultLoadStepKg: 5 },
  { slug: 'pec-deck', name: 'Voador (peck deck)', category: 'machines', defaultLoadStepKg: 5 },
  {
    slug: 'shoulder-press',
    name: 'Desenvolvimento na máquina',
    category: 'machines',
    defaultLoadStepKg: 5,
  },
  { slug: 'lat-pulldown', name: 'Puxador alto', category: 'machines', defaultLoadStepKg: 5 },
  {
    slug: 'seated-row',
    name: 'Remada sentada (máquina)',
    category: 'machines',
    defaultLoadStepKg: 5,
  },
  {
    slug: 'assisted-pull-up',
    name: 'Barra assistida (gravitron)',
    category: 'machines',
    defaultLoadStepKg: 5,
  },
  { slug: 'smith-machine', name: 'Smith', category: 'machines', defaultLoadStepKg: 2.5 },

  // Polias
  {
    slug: 'cable-machine',
    name: 'Polia (estação de cabos)',
    category: 'cables',
    defaultLoadStepKg: 2.5,
  },

  // Cardio
  { slug: 'treadmill', name: 'Esteira', category: 'cardio', defaultLoadStepKg: null },
  {
    slug: 'stationary-bike',
    name: 'Bicicleta ergométrica',
    category: 'cardio',
    defaultLoadStepKg: null,
  },
  { slug: 'rowing-machine', name: 'Remo ergométrico', category: 'cardio', defaultLoadStepKg: null },
  { slug: 'elliptical', name: 'Elíptico', category: 'cardio', defaultLoadStepKg: null },

  // Objetos da casa: nunca presumidos; só contam marcados e confirmados como seguros.
  {
    slug: 'chair',
    name: 'Cadeira firme',
    category: 'household',
    isImprovised: true,
    defaultLoadStepKg: null,
  },
  {
    slug: 'sturdy-table',
    name: 'Mesa firme',
    category: 'household',
    isImprovised: true,
    defaultLoadStepKg: null,
  },
  {
    slug: 'stairs',
    name: 'Degrau ou escada',
    category: 'household',
    isImprovised: true,
    defaultLoadStepKg: null,
  },
  {
    slug: 'towel',
    name: 'Toalha',
    category: 'household',
    isImprovised: true,
    defaultLoadStepKg: null,
  },
  {
    slug: 'backpack',
    name: 'Mochila com peso',
    category: 'household',
    isImprovised: true,
    defaultLoadStepKg: null,
  },
];

export const equipment: Equipment[] = items.map(({ isImprovised = false, ...item }) => ({
  ...item,
  isImprovised,
}));
