import assert from 'node:assert/strict';
import { dirname, join } from 'node:path';
import { describe, it } from 'node:test';
import { fileURLToPath } from 'node:url';

import { findSecrets, repositoryFiles, scanRepository } from './secret-scan.mjs';

const root = join(dirname(fileURLToPath(import.meta.url)), '..');

// Montados em tempo de execução para que este arquivo não contenha uma chave.
function fakeJwt(role) {
  const encode = (value) => Buffer.from(JSON.stringify(value)).toString('base64url');
  return `${encode({ alg: 'HS256', typ: 'JWT' })}.${encode({ iss: 'supabase', role, exp: 1 })}.${'a'.repeat(43)}`;
}

describe('chave de serviço', () => {
  it('SEG-07: o detector reconhece um JWT com role service_role', () => {
    assert.equal(findSecrets(`key = '${fakeJwt('service_role')}'`).length, 1);
  });

  it('SEG-07: o detector aceita a chave pública (anon)', () => {
    assert.deepEqual(findSecrets(`anon_key = "${fakeJwt('anon')}"`), []);
  });

  it('SEG-07: o detector reconhece chave secreta no formato novo', () => {
    assert.equal(findSecrets(`${'sb_'}${'secret_'}${'x'.repeat(24)}`).length, 1);
  });

  it('SEG-07: o detector reconhece valor atribuído a variável de serviço', () => {
    assert.equal(findSecrets(`SUPABASE_${'SERVICE_ROLE'}_KEY=${'k'.repeat(32)}`).length, 1);
  });

  it('SEG-07: a varredura inclui a configuração do Supabase', () => {
    const files = repositoryFiles(root);
    assert.ok(files.includes('supabase/config.jsonc'));
    assert.ok(files.includes('package.json'));
  });

  it('SEG-07: nenhum arquivo do repositório contém chave de serviço', () => {
    assert.deepEqual(scanRepository(root), []);
  });
});
