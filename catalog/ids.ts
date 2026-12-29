import { createHash } from 'node:crypto';

/**
 * Namespace fixo do Forja para UUID v5. Nunca mude: os IDs do catálogo dependem dele, e o app e o
 * servidor precisam gerar os mesmos IDs a partir do slug.
 */
export const FORJA_NAMESPACE = '6f1b6c1e-6d2a-4c7e-9a43-3d8f2b7c5e10';

function uuidToBytes(uuid: string): Buffer {
  const hex = uuid.replace(/-/g, '');
  if (!/^[0-9a-f]{32}$/i.test(hex)) throw new Error(`UUID inválido: ${uuid}`);
  return Buffer.from(hex, 'hex');
}

function bytesToUuid(bytes: Buffer): string {
  const hex = bytes.toString('hex');
  return `${hex.slice(0, 8)}-${hex.slice(8, 12)}-${hex.slice(12, 16)}-${hex.slice(16, 20)}-${hex.slice(20, 32)}`;
}

/** UUID v5 (RFC 9562): SHA-1 do namespace + nome, com versão e variante ajustadas. */
export function uuidV5(name: string, namespace: string = FORJA_NAMESPACE): string {
  const hash = createHash('sha1')
    .update(uuidToBytes(namespace))
    .update(Buffer.from(name, 'utf8'))
    .digest();
  const bytes = Buffer.from(hash.subarray(0, 16));
  bytes[6] = (bytes[6]! & 0x0f) | 0x50;
  bytes[8] = (bytes[8]! & 0x3f) | 0x80;
  return bytesToUuid(bytes);
}

export type CatalogKind = 'muscle_group' | 'equipment' | 'exercise_family' | 'exercise';

/** ID de um item do catálogo: depende só do tipo e do slug. */
export function catalogId(kind: CatalogKind, slug: string): string {
  return uuidV5(`${kind}:${slug}`);
}
