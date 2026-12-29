// Gera, a partir da fonte em catalog/, os arquivos publicados em generated/.
// Uso: npm run catalog:build (ou --check para só conferir se estão atualizados).
import { mkdirSync, readFileSync, writeFileSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';

import { coverageMarkdown, coverageReport } from '../catalog/coverage.ts';
import { loadCatalog, toPublished } from '../catalog/index.ts';

const root = join(dirname(fileURLToPath(import.meta.url)), '..');

export function buildOutputs(): Record<string, string> {
  const catalog = loadCatalog();
  const report = coverageReport(catalog);
  return {
    'generated/catalog.json': `${JSON.stringify(toPublished(catalog), null, 2)}\n`,
    'generated/coverage.json': `${JSON.stringify({ version: catalog.version, templates: report }, null, 2)}\n`,
    'generated/coverage-report.md': coverageMarkdown(catalog, report),
  };
}

function main() {
  const check = process.argv.includes('--check');
  const stale: string[] = [];
  for (const [file, content] of Object.entries(buildOutputs())) {
    const path = join(root, file);
    let current: string | undefined;
    try {
      current = readFileSync(path, 'utf8');
    } catch {
      current = undefined;
    }
    if (current === content) continue;
    if (check) stale.push(file);
    else {
      mkdirSync(dirname(path), { recursive: true });
      writeFileSync(path, content);
      console.log(`atualizado: ${file}`);
    }
  }
  if (stale.length) {
    console.error(`Desatualizados (rode npm run catalog:build): ${stale.join(', ')}`);
    process.exit(1);
  }
}

if (process.argv[1] && fileURLToPath(import.meta.url) === process.argv[1]) main();
