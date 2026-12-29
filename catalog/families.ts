import type { Family } from './schema.ts';

/** Famílias de variações, da mais fácil para a mais difícil (o nível fica no exercício). */
export const families: Family[] = [
  { slug: 'push-up', name: 'Flexão' },
  { slug: 'pike-push-up', name: 'Flexão pike e parada de mãos' },
  { slug: 'squat', name: 'Agachamento' },
  { slug: 'lunge', name: 'Afundo' },
  { slug: 'glute-bridge', name: 'Ponte de glúteo' },
  { slug: 'plank', name: 'Prancha' },
  { slug: 'row', name: 'Remada' },
  { slug: 'pull-up', name: 'Barra fixa' },
  { slug: 'triceps', name: 'Tríceps' },
  { slug: 'calf-raise', name: 'Panturrilha' },
  { slug: 'back-extension', name: 'Extensão lombar no chão' },
];
