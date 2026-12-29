import assert from 'node:assert/strict';
import { describe, it } from 'node:test';

import { define } from './exercises/define.ts';
import { CatalogError, exerciseInputs, loadCatalog, validateCatalog } from './index.ts';
import { catalogId, uuidV5 } from './ids.ts';
import { muscleGroupSlugs, type Exercise } from './schema.ts';
import { equipment } from './equipment.ts';
import { families } from './families.ts';
import { muscleGroups } from './muscles.ts';
import { buildEnvironmentTemplates } from './environment-templates.ts';

const catalog = loadCatalog();
const bySlug = new Map(catalog.equipment.map((e) => [e.slug, e]));
const bodyAndFloorOnly = (e: Exercise) => e.equipmentOptions.length === 0;
const usesOnly = (e: Exercise, slug: string) =>
  e.equipmentOptions.some((group) => group.length === 1 && group[0]!.equipment === slug);
const uses = (e: Exercise, predicate: (slug: string) => boolean) =>
  e.equipmentOptions.some((group) => group.some((item) => predicate(item.equipment)));
const isPull = (e: Exercise) =>
  e.movementPattern === 'horizontal_pull' || e.movementPattern === 'vertical_pull';
const hasPrimary = (e: Exercise, muscle: string) =>
  e.muscles.some((m) => m.muscle === muscle && m.role === 'primary');

function baseInput() {
  return {
    muscleGroups,
    equipment,
    families,
    exercises: [...exerciseInputs],
    environmentTemplates: buildEnvironmentTemplates(equipment),
  };
}

function problemsOf(fn: () => unknown): string[] {
  try {
    fn();
  } catch (error) {
    if (error instanceof CatalogError) return error.problems;
    throw error;
  }
  return [];
}

const validExercise = {
  slug: 'teste-exercicio',
  name: 'Exercício de teste',
  instructions: 'Instrução de teste com uma frase completa para passar no tamanho mínimo.',
  pattern: 'core' as const,
  difficulty: 1 as const,
  primary: ['abs' as const],
  controls: 'R' as const,
};

describe('catálogo', () => {
  it('CAT-01: tem pelo menos 120 exercícios', () => {
    assert.ok(catalog.exercises.length >= 120, `só ${catalog.exercises.length}`);
  });

  it('CAT-01: tem pelo menos 40 exercícios só com o corpo e o chão', () => {
    const count = catalog.exercises.filter(bodyAndFloorOnly).length;
    assert.ok(count >= 40, `só ${count}`);
  });

  for (const slug of ['pull-up-bar', 'resistance-band', 'suspension-trainer']) {
    it(`CAT-02: tem exercício de puxar só com ${slug}`, () => {
      assert.ok(catalog.exercises.some((e) => isPull(e) && usesOnly(e, slug)));
    });
  }

  for (const [label, predicate] of [
    ['máquinas', (slug: string) => bySlug.get(slug)?.category === 'machines'],
    ['polias', (slug: string) => bySlug.get(slug)?.category === 'cables'],
    ['barra', (slug: string) => slug === 'barbell'],
    ['halteres', (slug: string) => slug === 'dumbbells'],
    ['kettlebell', (slug: string) => slug === 'kettlebell'],
  ] as const) {
    it(`CAT-02: tem exercícios com ${label}`, () => {
      assert.ok(catalog.exercises.filter((e) => uses(e, predicate)).length >= 2);
    });
  }

  it('CAT-02: inclui os exercícios citados no documento', () => {
    const names = catalog.exercises.map((e) => e.name.toLowerCase());
    for (const term of [
      'supino',
      'prancha',
      'flexão',
      'agachamento',
      'levantamento terra',
      'remada',
      'desenvolvimento',
      'puxada',
      'afundo',
      'panturrilha',
      'bicicleta',
      'caminhada do fazendeiro',
    ]) {
      assert.ok(
        names.some((name) => name.includes(term)),
        `falta um exercício com "${term}"`,
      );
    }
  });

  it('CAT-03: tem pelo menos 8 famílias com 3 ou mais níveis, incluindo as exigidas', () => {
    const levels = new Map<string, number>();
    for (const e of catalog.exercises) {
      if (e.family) levels.set(e.family.slug, (levels.get(e.family.slug) ?? 0) + 1);
    }
    const deep = [...levels].filter(([, count]) => count >= 3).map(([slug]) => slug);
    assert.ok(deep.length >= 8, `só ${deep.length}: ${deep.join(', ')}`);
    for (const required of [
      'push-up',
      'squat',
      'lunge',
      'glute-bridge',
      'plank',
      'row',
      'pull-up',
      'triceps',
    ]) {
      assert.ok(deep.includes(required), `família ${required} sem 3 níveis`);
    }
  });

  it('CAT-03: a família da flexão segue parede → inclinada → joelhos → tradicional → pés elevados', () => {
    const pushUps = catalog.exercises
      .filter((e) => e.family?.slug === 'push-up')
      .sort((a, b) => a.family!.level - b.family!.level)
      .map((e) => e.slug);
    assert.deepEqual(pushUps, [
      'wall-push-up',
      'incline-push-up',
      'knee-push-up',
      'push-up',
      'feet-elevated-push-up',
    ]);
  });

  for (const muscle of ['back', 'lower_back']) {
    it(`CAT-04: tem opções de chão para ${muscle} sem nenhum objeto`, () => {
      const options = catalog.exercises.filter((e) => hasPrimary(e, muscle) && bodyAndFloorOnly(e));
      assert.ok(options.length >= 2, `só ${options.map((e) => e.slug).join(', ')}`);
    });
  }

  it('CAT-05: todo exercício tem músculo principal, dificuldade, impacto e controles válidos', () => {
    for (const e of catalog.exercises) {
      assert.ok(
        e.muscles.some((m) => m.role === 'primary'),
        `${e.slug}: sem músculo principal`,
      );
      assert.ok([1, 2, 3].includes(e.difficulty), e.slug);
      assert.ok(['low', 'medium', 'high'].includes(e.impact), e.slug);
      assert.ok(e.tracksReps || e.tracksTime, `${e.slug}: só carga ou nenhum controle`);
      assert.ok(Array.isArray(e.contraindications), e.slug);
      assert.ok(e.instructions.length >= 40, e.slug);
    }
  });

  it('CAT-05: os exemplos do documento têm os controles padrão da tabela', () => {
    const controls = (slug: string) => {
      const e = catalog.exercises.find((x) => x.slug === slug)!;
      return [e.tracksReps, e.tracksTime, e.tracksLoad];
    };
    assert.deepEqual(controls('barbell-bench-press'), [true, false, true]); // supino
    assert.deepEqual(controls('plank'), [true, true, false]); // prancha
    assert.deepEqual(controls('push-up'), [true, false, false]); // flexão
    assert.deepEqual(controls('stationary-bike'), [false, true, false]); // bicicleta
    assert.deepEqual(controls('farmers-walk'), [false, true, true]); // caminhada do fazendeiro
  });

  it('CAT-05: cobre todos os padrões de movimento e os 11 grupos musculares', () => {
    const patterns = new Set(catalog.exercises.map((e) => e.movementPattern));
    assert.equal(patterns.size, 11);
    const primaries = new Set(
      catalog.exercises.flatMap((e) =>
        e.muscles.filter((m) => m.role === 'primary').map((m) => m.muscle),
      ),
    );
    assert.deepEqual([...primaries].sort(), [...muscleGroupSlugs].sort());
  });

  it('CAT-05: recusa exercício só com carga ou sem controles (CTL-01)', () => {
    for (const controls of ['L', ''] as const) {
      const input = baseInput();
      input.exercises.push({
        ...define({ ...validExercise, controls: 'R' }),
        tracksReps: false,
        tracksTime: false,
        tracksLoad: controls === 'L',
      });
      assert.ok(
        problemsOf(() => validateCatalog(input)).some((p) => p.includes('repetições ou tempo')),
      );
    }
  });

  it('CAT-05: recusa exercício sem músculo principal', () => {
    const input = baseInput();
    input.exercises.push(define({ ...validExercise, primary: [], secondary: ['abs'] }));
    assert.ok(
      problemsOf(() => validateCatalog(input)).some((p) => p.includes('músculo principal')),
    );
  });

  it('CAT-05: recusa equipamento desconhecido e slug repetido', () => {
    const input = baseInput();
    input.exercises.push(define({ ...validExercise, equipment: [['nao-existe']] }));
    input.exercises.push(define({ ...validExercise, name: 'Outro nome' }));
    const problems = problemsOf(() => validateCatalog(input));
    assert.ok(problems.some((p) => p.includes('equipamento desconhecido nao-existe')));
    assert.ok(problems.some((p) => p.includes('exercício repetido: teste-exercicio')));
  });

  it('CAT-10: cada família tem níveis 1, 2, 3... sem lacunas nem repetição', () => {
    for (const family of catalog.families) {
      const levels = catalog.exercises
        .filter((e) => e.family?.slug === family.slug)
        .map((e) => e.family!.level)
        .sort((a, b) => a - b);
      assert.deepEqual(
        levels,
        levels.map((_, i) => i + 1),
        family.slug,
      );
    }
  });

  it('CAT-10: recusa família com lacuna ou nível repetido', () => {
    const gap = baseInput();
    gap.exercises.push(define({ ...validExercise, family: ['plank', 9] }));
    assert.ok(problemsOf(() => validateCatalog(gap)).some((p) => p.includes('família plank')));

    const repeated = baseInput();
    repeated.exercises.push(define({ ...validExercise, family: ['plank', 1] }));
    assert.ok(problemsOf(() => validateCatalog(repeated)).some((p) => p.includes('família plank')));
  });

  it('AMB-12: nenhum modelo de ambiente traz objeto improvisado', () => {
    for (const template of catalog.environmentTemplates) {
      for (const item of template.equipment) {
        assert.equal(
          bySlug.get(item.equipment)!.isImprovised,
          false,
          `${template.slug}: ${item.equipment}`,
        );
      }
    }
    const input = baseInput();
    input.environmentTemplates[0]!.equipment.push({ equipment: 'chair', quantity: 1 });
    assert.ok(
      problemsOf(() => validateCatalog(input)).some((p) => p.includes('improvisado chair')),
    );
  });

  it('AMB-11: há os 5 modelos do documento, e só a academia parcial pede revisão', () => {
    assert.deepEqual(
      catalog.environmentTemplates.map((t) => t.name),
      [
        'Só o corpo',
        'Corpo e colchonete',
        'Casa com alguns acessórios',
        'Academia parcial',
        'Academia completa',
      ],
    );
    assert.deepEqual(
      catalog.environmentTemplates.filter((t) => t.needsReview).map((t) => t.slug),
      ['partial-gym'],
    );
  });
});

describe('IDs do catálogo', () => {
  it('CAT-06: UUID v5 segue a RFC (vetor conhecido)', () => {
    // uuid5(NAMESPACE_DNS, "python.org"), valor de referência da biblioteca padrão do Python.
    assert.equal(
      uuidV5('python.org', '6ba7b810-9dad-11d1-80b4-00c04fd430c8'),
      '886313e1-3b8a-5372-9b90-0c9aee199e5d',
    );
  });

  it('CAT-06: o ID depende só do tipo e do slug', () => {
    assert.equal(catalogId('exercise', 'push-up'), catalogId('exercise', 'push-up'));
    assert.notEqual(catalogId('exercise', 'push-up'), catalogId('equipment', 'push-up'));
    assert.match(
      catalogId('exercise', 'push-up'),
      /^[0-9a-f]{8}-[0-9a-f]{4}-5[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/,
    );
  });
});
