// SEG-09: atualiza o banco local da versão anterior publicada para a atual, com dados.
//   npm run test:upgrade
// 1. As migrações da versão anterior (supabase/upgrade/previous-release) seguem iguais aqui.
// 2. Recria o banco LOCAL só com elas e o seed daquela versão.
// 3. Grava dois usuários com os construtores daquela versão e tira a foto de todas as linhas.
// 4. Aplica as migrações novas e roda supabase/upgrade/check.sql (pgTAP).
// 5. Sempre volta o banco local ao estado atual (db reset), passando ou não.
// Apaga os dados do banco local. Recusa qualquer banco que não seja desta máquina.
import { execFileSync, spawnSync } from 'node:child_process';
import { mkdirSync, mkdtempSync, readFileSync, rmSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { dirname, join, resolve } from 'node:path';

const root = resolve(import.meta.dirname, '..');
const git = (...args) => execFileSync('git', args, { cwd: root, encoding: 'utf8' });
const supabase = (...args) => {
  const run = spawnSync('npx', ['supabase', ...args], { cwd: root, stdio: 'inherit' });
  if (run.status !== 0) throw new Error(`supabase ${args.join(' ')} falhou`);
};

const ref = readFileSync(join(root, 'supabase/upgrade/previous-release'), 'utf8')
  .split('\n')
  .map((line) => line.trim())
  .find((line) => line && !line.startsWith('#'));
if (!ref) throw new Error('supabase/upgrade/previous-release sem commit');

const filesAt = (dir) => git('ls-tree', '-r', '--name-only', ref, dir).split('\n').filter(Boolean);
const contentAt = (path) => git('show', `${ref}:${path}`);

// 1. Migração publicada não muda: quem já tem o banco não a roda de novo.
const published = filesAt('supabase/migrations/');
const changed = published.filter((path) => {
  try {
    return readFileSync(join(root, path), 'utf8') !== contentAt(path);
  } catch {
    return true;
  }
});
if (changed.length > 0) {
  console.error(`Migrações publicadas alteradas ou apagadas: ${changed.join(', ')}`);
  process.exit(1);
}
const previousVersion = published
  .map((path) => path.split('/').pop().split('_')[0])
  .sort()
  .at(-1);

const status = JSON.parse(
  execFileSync('npx', ['supabase', 'status', '-o', 'json'], { cwd: root, encoding: 'utf8' }),
);
const dbUrl = status.DB_URL;
if (!dbUrl || !['127.0.0.1', 'localhost'].includes(new URL(dbUrl).hostname)) {
  console.error('Recusado: o banco não é o Supabase local.');
  process.exit(1);
}
const psql = (file) =>
  spawnSync('psql', [dbUrl, '-X', '-q', '-At', '-v', 'ON_ERROR_STOP=1', '-f', file], {
    encoding: 'utf8',
  });

// O seed e os construtores da versão anterior. O seed precisa ficar dentro de supabase/.
const seedDir = join(root, 'supabase', '.upgrade-seed');
const work = mkdtempSync(join(tmpdir(), 'forja-upgrade-'));
let failed = false;
try {
  rmSync(seedDir, { recursive: true, force: true });
  mkdirSync(seedDir);
  for (const path of filesAt('supabase/seed/')) {
    writeFileSync(join(seedDir, path.split('/').pop()), contentAt(path));
  }
  for (const path of filesAt('supabase/tests/support/')) {
    const target = join(work, 'support', path.slice('supabase/tests/support/'.length));
    mkdirSync(dirname(target), { recursive: true });
    writeFileSync(target, contentAt(path));
  }
  for (const name of ['populate.sql', 'snapshot.sql']) {
    writeFileSync(join(work, name), readFileSync(join(root, 'supabase/upgrade', name)));
  }

  console.warn(`Versão anterior: ${ref.slice(0, 7)}, migrações até ${previousVersion}`);
  supabase('db', 'reset', '--version', previousVersion, '--sql-paths', './.upgrade-seed/*.sql');

  const populate = spawnSync(
    'psql',
    [dbUrl, '-X', '-q', '-1', '-v', 'ON_ERROR_STOP=1', '-f', join(work, 'populate.sql')],
    { encoding: 'utf8' },
  );
  if (populate.status !== 0) throw new Error(`dados da versão anterior: ${populate.stderr}`);

  supabase('migration', 'up', '--local');

  const check = psql(join(root, 'supabase/upgrade/check.sql'));
  process.stdout.write(check.stdout);
  process.stderr.write(check.stderr);
  failed =
    check.status !== 0 ||
    /^not ok/m.test(check.stdout) ||
    /# Looks like/m.test(check.stdout) ||
    !/^1\.\.\d+/m.test(check.stdout);
} catch (error) {
  console.error(error.message);
  failed = true;
} finally {
  rmSync(seedDir, { recursive: true, force: true });
  rmSync(work, { recursive: true, force: true });
  console.warn('Voltando o banco local ao estado atual…');
  supabase('db', 'reset');
}
console.warn(failed ? 'FALHOU a atualização com dados' : 'ok atualização com dados');
process.exit(failed ? 1 : 0);
