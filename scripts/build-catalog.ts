// Gera, a partir da fonte em catalog/, os arquivos publicados em generated/.
// Uso: npm run catalog:build (ou --check para só conferir se estão atualizados).
import { mkdirSync, readFileSync, writeFileSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';

import { coverageMarkdown, coverageReport } from '../catalog/coverage.ts';
import { loadCatalog, toPublished } from '../catalog/index.ts';
import { createHash } from 'node:crypto';

import { seedSql } from '../catalog/seed-sql.ts';
import { controlCases } from '../contracts/controls-cases.ts';
import { controlCasesPsql, syncTablesPsql } from '../contracts/sql.ts';
import { syncTables } from '../contracts/sync-tables.ts';

const root = join(dirname(fileURLToPath(import.meta.url)), '..');

/** Contrato copiado para o app: o hash é o sha256 do JSON sem o campo hash, como no catalog.json. */
function withHash(body: Record<string, unknown>): string {
  const hash = createHash('sha256').update(JSON.stringify(body)).digest('hex');
  return `${JSON.stringify({ ...body, hash }, null, 2)}\n`;
}

export function buildOutputs(): Record<string, string> {
  const catalog = loadCatalog();
  const report = coverageReport(catalog);
  const published = toPublished(catalog);
  return {
    'generated/catalog.json': `${JSON.stringify(published, null, 2)}\n`,
    'supabase/seed/010_catalog.generated.sql': seedSql(published),
    'generated/controls-cases.json': withHash({ version: 1, cases: controlCases }),
    'supabase/tests/support/controls-cases.generated.psql': controlCasesPsql(controlCases),
    'generated/sync-tables.json': withHash({ version: 1, tables: syncTables }),
    'supabase/tests/support/sync-tables.generated.psql': syncTablesPsql(syncTables),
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
