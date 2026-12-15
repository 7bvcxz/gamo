// Path roots and the allowlist check every path argument goes through (ADR-0008, T-03).
import path from 'node:path';
import fs from 'node:fs';
import { fileURLToPath } from 'node:url';

export const STUDIO_ROOT = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..', '..');
export const REPO_ROOT = path.dirname(STUDIO_ROOT);

export class PathError extends Error {
  constructor(message, details) { super(message); this.code = 'E_PATH'; this.details = details; }
}

/**
 * Real path of `p` (resolved against `base`), following symlinks of every existing prefix. A
 * component that is a symlink whose target does not exist (dangling) is refused: re-appending it
 * as a plain name would let a later write follow it out of the root (review F-M3).
 */
export function realResolve(p, base = process.cwd()) {
  const abs = path.resolve(base, p);
  let head = abs; const tail = [];
  while (!fs.existsSync(head)) {
    let isLink = false; try { isLink = fs.lstatSync(head).isSymbolicLink(); } catch {}
    if (isLink) throw new PathError('path goes through a dangling symbolic link', { path: p, link: head });
    tail.unshift(path.basename(head)); const up = path.dirname(head); if (up === head) break; head = up;
  }
  const real = fs.existsSync(head) ? fs.realpathSync(head) : head;
  return path.join(real, ...tail);
}

/** Whether `p` (existing or not, links resolved) lies inside the repository: a Studio home never may (Step 15 delta D9). */
export function insideRepository(p) {
  const r = realResolve(p); const rr = fs.realpathSync(REPO_ROOT);
  return r === rr || r.startsWith(rr + path.sep);
}

/** Resolve `p` and require it to lie inside one of `roots` (after symlink resolution). */
/** A path inside the Studio home as `<studio-home>/…` (answers never carry the machine's home folder; Step 11 review M-4). */
export function homeRelative(p, home) {
  if (typeof p !== 'string' || !home) return p;
  const rel = path.relative(home, p);
  return rel && !rel.startsWith('..') && !path.isAbsolute(rel) ? `<studio-home>/${rel.split(path.sep).join('/')}` : p;
}

export function resolveWithin(p, roots, base = process.cwd()) {
  if (typeof p !== 'string' || p.length === 0 || p.includes('\0')) throw new PathError('path must be a non-empty string', { path: p });
  const target = realResolve(p, base);
  for (const r of roots) {
    const root = realResolve(r);
    const rel = path.relative(root, target);
    const first = rel.split(path.sep)[0];                     // compare segments: "..foo" is a name, ".." is a parent
    if (rel === '' || (first !== '..' && !path.isAbsolute(rel))) return target;
  }
  throw new PathError('path is outside the allowed roots', { path: p, resolved: target, roots });
}
