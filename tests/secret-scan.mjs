// Mesma varredura de `forja-frontend/tests/contract/secret-scan.ts`, em JavaScript puro.
import { execFileSync } from 'node:child_process';
import { existsSync, readdirSync, readFileSync } from 'node:fs';
import { join } from 'node:path';

const JWT = /eyJ[A-Za-z0-9_-]{10,}\.(eyJ[A-Za-z0-9_-]{10,})\.[A-Za-z0-9_-]{10,}/g;
const SUPABASE_SECRET_KEY = /\bsb_secret_[A-Za-z0-9_-]{10,}/g;
const SERVICE_ASSIGNMENT =
  /\b[A-Z0-9_]*(SERVICE_ROLE|SERVICE_KEY|SUPABASE_SECRET)[A-Z0-9_]*\s*[=:]\s*['"]?[A-Za-z0-9._-]{20,}/g;

function jwtRole(payloadSegment) {
  try {
    const payload = JSON.parse(Buffer.from(payloadSegment, 'base64url').toString('utf8'));
    return typeof payload.role === 'string' ? payload.role : undefined;
  } catch {
    return undefined;
  }
}

export function findSecrets(text, file = '<texto>') {
  const findings = [];
  const lineOf = (index) => text.slice(0, index).split('\n').length;
  for (const match of text.matchAll(JWT)) {
    if (jwtRole(match[1] ?? '') === 'service_role') {
      findings.push({ file, line: lineOf(match.index), kind: 'JWT com role service_role' });
    }
  }
  for (const match of text.matchAll(SUPABASE_SECRET_KEY)) {
    findings.push({ file, line: lineOf(match.index), kind: 'chave secreta sb_secret_' });
  }
  for (const match of text.matchAll(SERVICE_ASSIGNMENT)) {
    findings.push({ file, line: lineOf(match.index), kind: `valor atribuído a ${match[1]}` });
  }
  return findings;
}

export function repositoryFiles(root) {
  const listed = execFileSync('git', ['ls-files', '--cached', '--others', '--exclude-standard'], {
    cwd: root,
    encoding: 'utf8',
  })
    .split('\n')
    .filter(Boolean);
  const envFiles = [root, join(root, 'supabase')].flatMap((dir) =>
    readdirSync(dir)
      .filter((name) => name.startsWith('.env'))
      .map((name) => (dir === root ? name : join('supabase', name))),
  );
  return [...new Set([...listed, ...envFiles])].filter((file) => existsSync(join(root, file)));
}

export function scanRepository(root) {
  return repositoryFiles(root).flatMap((file) => {
    const buffer = readFileSync(join(root, file));
    return buffer.subarray(0, 8000).includes(0) ? [] : findSecrets(buffer.toString('utf8'), file);
  });
}
