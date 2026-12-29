import type { Exercise } from './schema.ts';

/** Equipamentos de um ambiente: slug → quantidade. Itens improvisados só entram já confirmados. */
export type EnvironmentEquipment = ReadonlyMap<string, number>;

/**
 * Regra simples dos grupos de opção (continuação, seção 3.4), usada pelo relatório de cobertura
 * (decisão 23): sem grupos, só corpo e chão; senão basta um grupo completo, com todos os itens na
 * quantidade mínima. O domínio da Fase 4 deve chegar ao mesmo resultado.
 */
export function isAvailable(exercise: Exercise, environment: EnvironmentEquipment): boolean {
  if (exercise.equipmentOptions.length === 0) return true;
  return exercise.equipmentOptions.some((group) =>
    group.every((item) => (environment.get(item.equipment) ?? 0) >= item.minQuantity),
  );
}
