import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { describe, it } from 'node:test';
import { fileURLToPath } from 'node:url';

import { buildOutputs } from '../scripts/build-catalog.ts';
import { isAvailable } from './availability.ts';
import { coverageReport, templateEquipment } from './coverage.ts';
import { loadCatalog } from './index.ts';

const root = join(dirname(fileURLToPath(import.meta.url)), '..');
const catalog = loadCatalog();
const report = coverageReport(catalog);
const exercise = (slug: string) => catalog.exercises.find((e) => e.slug === slug)!;
const muscle = (template: string, slug: string) =>
  report.find((t) => t.template === template)!.muscles.find((m) => m.muscle === slug)!;

describe('relatório de cobertura', () => {
  it('CAT-08: os arquivos de generated/ estão atualizados com a fonte', () => {
    for (const [file, content] of Object.entries(buildOutputs())) {
      assert.equal(
        readFileSync(join(root, file), 'utf8'),
        content,
        `${file}: rode npm run catalog:build`,
      );
    }
  });

  it('CAT-08: tem uma linha por modelo e por um dos 11 grupos', () => {
    assert.equal(report.length, 5);
    for (const template of report) assert.equal(template.muscles.length, 11);
  });

  it('CAT-08: só com colchonete, costas e bíceps não têm movimento de puxar', () => {
    assert.equal(muscle('body-and-mat', 'back').hasEssentialPattern, false);
    assert.equal(muscle('body-and-mat', 'biceps').hasEssentialPattern, false);
  });

  it('CAT-08: só com colchonete, todos os 11 grupos têm ao menos uma opção', () => {
    for (const m of report.find((t) => t.template === 'body-and-mat')!.muscles) {
      assert.ok(m.total >= 1, m.muscle);
    }
  });

  it('CAT-08: com elástico, costas e bíceps passam a ter movimento de puxar', () => {
    assert.equal(muscle('home-accessories', 'back').hasEssentialPattern, true);
    assert.equal(muscle('home-accessories', 'biceps').hasEssentialPattern, true);
  });

  it('CAT-08: a academia completa tem mais opções que a parcial, que tem mais que a casa', () => {
    const total = (slug: string) => report.find((t) => t.template === slug)!.availableExercises;
    assert.ok(total('full-gym') > total('partial-gym'));
    assert.ok(total('partial-gym') > total('home-accessories'));
    assert.ok(total('home-accessories') > total('body-and-mat'));
  });
});

describe('disponibilidade usada no relatório (decisão 23)', () => {
  it('AMB-01: halteres sem banco não liberam o supino com halteres', () => {
    assert.equal(isAvailable(exercise('dumbbell-bench-press'), new Map([['dumbbells', 2]])), false);
    assert.equal(
      isAvailable(
        exercise('dumbbell-bench-press'),
        new Map([
          ['dumbbells', 2],
          ['flat-bench', 1],
        ]),
      ),
      true,
    );
  });

  it('AMB-02: fita ou barra baixa liberam a remada invertida', () => {
    assert.equal(isAvailable(exercise('inverted-row'), new Map([['suspension-trainer', 1]])), true);
    assert.equal(isAvailable(exercise('inverted-row'), new Map([['low-bar', 1]])), true);
    assert.equal(isAvailable(exercise('inverted-row'), new Map()), false);
  });

  it('AMB-03: exercício sem requisitos está disponível em ambiente vazio', () => {
    assert.equal(isAvailable(exercise('push-up'), new Map()), true);
  });

  it('AMB-04: precisa de 2 halteres; com 1, indisponível', () => {
    assert.equal(
      isAvailable(exercise('dumbbell-shoulder-press'), new Map([['dumbbells', 1]])),
      false,
    );
    assert.equal(
      isAvailable(exercise('dumbbell-shoulder-press'), new Map([['dumbbells', 2]])),
      true,
    );
  });

  it('AMB-05: falta de colchonete não elimina a prancha', () => {
    assert.equal(exercise('plank').prefersMat, true);
    assert.equal(isAvailable(exercise('plank'), new Map()), true);
  });

  it('AMB-12: nenhum modelo libera exercício que só existe com objeto improvisado', () => {
    const improvised = new Set(catalog.equipment.filter((e) => e.isImprovised).map((e) => e.slug));
    const onlyImprovised = catalog.exercises.filter(
      (e) =>
        e.equipmentOptions.length > 0 &&
        e.equipmentOptions.every((group) => group.some((item) => improvised.has(item.equipment))),
    );
    assert.ok(onlyImprovised.length > 0);
    for (const template of catalog.environmentTemplates) {
      const environment = templateEquipment(catalog, template.slug);
      for (const e of onlyImprovised) {
        assert.equal(isAvailable(e, environment), false, `${template.slug}: ${e.slug}`);
      }
    }
  });
});
