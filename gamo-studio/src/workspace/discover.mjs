// Project discovery (Step 03). Finds every project.godot in the checkout and classifies it by the
// same rules the repository's own tooling uses, so Studio's view cannot drift from deploy:
//   game          depth 1                       (deploy-web.sh:22-24, kept-dirs.mjs `games`)
//   nested        depth 2 under a game          (kept-dirs.mjs `nested`, e.g. momonium/experiments)
//   studio        under gamo-studio/ at directory depth >=3 (gamo-studio/<group>/<name>); never a game
//   unexpected    anything else (deeper inside a game, or gamo-studio at depth <=2) -> reported
// Adoption is explicit opt-in: a game is "adopted" only when gamo-studio/adapters/<id>/studio.json exists.
import fs from 'node:fs';
import path from 'node:path';
import { readProject } from './godotproject.mjs';
import { hashOf } from '../core/canonical.mjs';

const SKIP = new Set(['.git', 'node_modules', '.godot', 'docs']);

function walk(root, rel = '', depth = 0, found = []) {
  if (depth > 4) return found;
  let entries; try { entries = fs.readdirSync(path.join(root, rel), { withFileTypes: true }); } catch { return found; }
  if (rel && entries.some((e) => e.isFile() && e.name === 'project.godot')) found.push(rel);
  for (const e of entries) if (e.isDirectory() && !SKIP.has(e.name) && !e.name.startsWith('.')) walk(root, rel ? `${rel}/${e.name}` : e.name, depth + 1, found);
  return found;
}

export function classify(rel, gameSet) {
  const parts = rel.split('/');
  if (parts[0] === 'gamo-studio') return parts.length >= 3 ? 'studio' : 'unexpected';   // dir depth 3: gamo-studio/<group>/<name>
  if (parts.length === 1) return 'game';
  if (parts.length === 2 && gameSet.has(parts[0])) return 'nested';
  return 'unexpected';
}

export function discover(repoRoot) {
  const rels = walk(repoRoot).sort();
  const gameSet = new Set(rels.filter((r) => !r.includes('/') && r !== 'gamo-studio'));
  const projects = rels.map((rel) => {
    const kind = classify(rel, gameSet);
    const id = rel.replace(/\//g, '-');
    const info = readProject(path.join(repoRoot, rel));
    const adapter = path.join(repoRoot, 'gamo-studio', 'adapters', id, 'studio.json');
    return { id, path: rel, kind, ...info, adopted: kind !== 'studio' && fs.existsSync(adapter), deployed: fs.existsSync(path.join(repoRoot, 'docs', id, 'version.json')) };
  });
  const inventory = { schema: 'gamo-studio.inventory/1', projects };
  return { ...inventory, inventory_sha256: hashOf(inventory) };
}
