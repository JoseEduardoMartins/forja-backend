import { isAvailable, type EnvironmentEquipment } from './availability.ts';
import type { Catalog } from './index.ts';
import type { MuscleGroupSlug } from './schema.ts';

const pullPatterns = new Set(['horizontal_pull', 'vertical_pull']);
/** Padrões essenciais por grupo (decisão 15): costas e bíceps precisam de movimentos de puxar. */
const needsPull = new Set<MuscleGroupSlug>(['back', 'biceps']);

export type MuscleCoverage = {
  muscle: MuscleGroupSlug;
  /** Exercícios disponíveis com o grupo como principal, por dificuldade. */
  byDifficulty: { 1: number; 2: number; 3: number };
  total: number;
  /** `null` quando o grupo não tem padrão essencial definido. */
  hasEssentialPattern: boolean | null;
};

export type TemplateCoverage = {
  template: string;
  name: string;
  availableExercises: number;
  muscles: MuscleCoverage[];
};

export function templateEquipment(catalog: Catalog, templateSlug: string): EnvironmentEquipment {
  const template = catalog.environmentTemplates.find((t) => t.slug === templateSlug);
  if (!template) throw new Error(`modelo desconhecido: ${templateSlug}`);
  return new Map(template.equipment.map((item) => [item.equipment, item.quantity]));
}

export function coverageReport(catalog: Catalog): TemplateCoverage[] {
  return catalog.environmentTemplates.map((template) => {
    const environment = templateEquipment(catalog, template.slug);
    const available = catalog.exercises.filter((e) => isAvailable(e, environment));
    return {
      template: template.slug,
      name: template.name,
      availableExercises: available.length,
      muscles: catalog.muscleGroups.map(({ slug }) => {
        const primary = available.filter((e) =>
          e.muscles.some((m) => m.muscle === slug && m.role === 'primary'),
        );
        const byDifficulty = { 1: 0, 2: 0, 3: 0 };
        for (const exercise of primary) byDifficulty[exercise.difficulty] += 1;
        const hasEssentialPattern = needsPull.has(slug)
          ? available.some(
              (e) =>
                pullPatterns.has(e.movementPattern) && e.muscles.some((m) => m.muscle === slug),
            )
          : null;
        return { muscle: slug, byDifficulty, total: primary.length, hasEssentialPattern };
      }),
    };
  });
}

export function coverageMarkdown(catalog: Catalog, report: TemplateCoverage[]): string {
  const muscleName = new Map(catalog.muscleGroups.map((m) => [m.slug, m.name]));
  const lines = [
    '# Relatório de cobertura do catálogo',
    '',
    '<!-- Gerado por `npm run catalog:build`. Não edite à mão. -->',
    '',
    `Catálogo versão ${catalog.version}: ${catalog.exercises.length} exercícios. Para cada modelo de ambiente,`,
    'a quantidade de exercícios disponíveis que têm o grupo como músculo principal, por dificuldade',
    '(1 a 3). "Puxar" indica se costas e bíceps têm algum movimento de puxar disponível.',
    '',
    'Conteúdo pendente de revisão por profissional de educação física.',
  ];
  for (const template of report) {
    lines.push(
      '',
      `## ${template.name} (\`${template.template}\`)`,
      '',
      `${template.availableExercises} exercícios disponíveis.`,
      '',
      '| Grupo | Dif. 1 | Dif. 2 | Dif. 3 | Total | Puxar |',
      '| --- | --: | --: | --: | --: | :-: |',
    );
    for (const m of template.muscles) {
      const pull = m.hasEssentialPattern === null ? '' : m.hasEssentialPattern ? 'sim' : '**não**';
      lines.push(
        `| ${muscleName.get(m.muscle)} | ${m.byDifficulty[1]} | ${m.byDifficulty[2]} | ${m.byDifficulty[3]} | ${m.total} | ${pull} |`,
      );
    }
  }
  return `${lines.join('\n')}\n`;
}
