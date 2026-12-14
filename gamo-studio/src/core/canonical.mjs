// Canonical JSON (ADR-0006): sorted keys, no whitespace, integers outside the safe range only as
// strings, non-finite numbers refused. SHA-256 over the UTF-8 bytes.
import crypto from 'node:crypto';

export function canonicalJSON(value) {
  if (value === null || typeof value === 'boolean' || typeof value === 'string') return JSON.stringify(value);
  if (typeof value === 'number') {
    if (!Number.isFinite(value)) throw new TypeError(`non-finite number in canonical JSON: ${value}`);
    if (Number.isInteger(value) && !Number.isSafeInteger(value)) throw new TypeError(`integer ${value} exceeds 2^53; send it as a decimal string`);
    return JSON.stringify(value);
  }
  if (typeof value === 'bigint') return JSON.stringify(value.toString());
  if (Array.isArray(value)) return '[' + value.map(canonicalJSON).join(',') + ']';
  if (typeof value === 'object') {
    const keys = Object.keys(value).filter((k) => value[k] !== undefined).sort();
    return '{' + keys.map((k) => JSON.stringify(k) + ':' + canonicalJSON(value[k])).join(',') + '}';
  }
  throw new TypeError(`cannot encode ${typeof value} in canonical JSON`);
}

export const sha256 = (data) => crypto.createHash('sha256').update(data).digest('hex');
export const hashOf = (value) => sha256(canonicalJSON(value));
