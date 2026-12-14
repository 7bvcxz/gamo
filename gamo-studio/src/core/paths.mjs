// Path roots and the allowlist check every path argument goes through (ADR-0008, T-03).
import path from 'node:path';
import fs from 'node:fs';
import { fileURLToPath } from 'node:url';

export const STUDIO_ROOT = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..', '..');
export const REPO_ROOT = path.dirname(STUDIO_ROOT);

export class PathError extends Error {
  constructor(message, details) { super(message); this.code = 'E_PATH'; this.details = details; }
}

/** Real path of `p` (resolved against `base`), following symlinks of every existing prefix. */
export function realResolve(p, base = process.cwd()) {
  let abs = path.resolve(base, p);
  // Resolve the longest existing prefix, then re-append the missing tail (it cannot be a link).
  let head = abs; const tail = [];
  while (!fs.existsSync(head)) { tail.unshift(path.basename(head)); const up = path.dirname(head); if (up === head) break; head = up; }
  const real = fs.existsSync(head) ? fs.realpathSync(head) : head;
  return path.join(real, ...tail);
}

/** Resolve `p` and require it to lie inside one of `roots` (after symlink resolution). */
export function resolveWithin(p, roots, base = process.cwd()) {
  if (typeof p !== 'string' || p.length === 0 || p.includes('\0')) throw new PathError('path must be a non-empty string', { path: p });
  const target = realResolve(p, base);
  for (const r of roots) {
    const root = realResolve(r);
    const rel = path.relative(root, target);
    if (rel === '' || (!rel.startsWith('..') && !path.isAbsolute(rel))) return target;
  }
  throw new PathError('path is outside the allowed roots', { path: p, resolved: target, roots });
}
