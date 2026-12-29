import type { Equipment, EnvironmentTemplate } from './schema.ts';

const partialGym = [
  'mat',
  'dumbbells',
  'flat-bench',
  'adjustable-bench',
  'barbell',
  'squat-rack',
  'pull-up-bar',
  'cable-machine',
  'lat-pulldown',
  'seated-row',
  'leg-press',
  'leg-extension',
  'leg-curl',
  'chest-press',
  'treadmill',
  'stationary-bike',
];

/** Pontos de partida do cadastro: só preenchem a lista; o usuário sempre corrige. */
export function buildEnvironmentTemplates(allEquipment: Equipment[]): EnvironmentTemplate[] {
  const one = (slugs: string[]) =>
    slugs.map((equipment) => ({ equipment, quantity: equipment === 'dumbbells' ? 2 : 1 }));
  return [
    {
      slug: 'body-only',
      name: 'Só o corpo',
      description: 'Sem nenhum equipamento: exercícios com o peso do corpo, no chão ou em pé.',
      type: 'other',
      needsReview: false,
      equipment: [],
    },
    {
      slug: 'body-and-mat',
      name: 'Corpo e colchonete',
      description: 'Peso do corpo, com um colchonete para os exercícios deitado ou ajoelhado.',
      type: 'home',
      needsReview: false,
      equipment: one(['mat']),
    },
    {
      slug: 'home-accessories',
      name: 'Casa com alguns acessórios',
      description: 'Colchonete, um par de halteres, elásticos e corda de pular.',
      type: 'home',
      needsReview: false,
      equipment: one(['mat', 'dumbbells', 'resistance-band', 'mini-band', 'jump-rope']),
    },
    {
      slug: 'partial-gym',
      name: 'Academia parcial',
      description:
        'Os aparelhos mais comuns já vêm marcados. Revise a lista: desmarque o que não existe e marque o que faltar.',
      type: 'gym',
      needsReview: true,
      equipment: one(partialGym),
    },
    {
      slug: 'full-gym',
      name: 'Academia completa',
      description: 'Pesos livres, máquinas, polias e cardio.',
      type: 'gym',
      needsReview: false,
      // Tudo, menos objetos improvisados: esses só entram marcados e confirmados pelo usuário.
      equipment: one(allEquipment.filter((item) => !item.isImprovised).map((item) => item.slug)),
    },
  ];
}
