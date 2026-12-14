// Project discovery (Step 03). Finds every project.godot in the checkout and classifies it by the
// same rules the repository's own tooling uses, so Studio's view cannot drift from deploy:
//   game          depth 1                       (deploy-web.sh:22-24, kept-dirs.mjs `games`)
//   nested        depth 2 under a game          (kept-dirs.mjs `nested`, e.g. momonium/experiments)
//   studio        under gamo-studio/ at directory depth >=3 (gamo-studio/<group>/<name>); never a game
//   unexpected    anything else (deeper inside a game, or gamo-studio at depth <=2) -> reported (I4)
// The walk has no depth limit; it skips .git, node_modules, .godot, hidden folders and the
// repository's root docs/ (the published site and game exports, never sources) — review F-L10.
// Symbolic links are not followed; a symlinked top-level folder is reported by invariant I3,
// because deploy-web.sh's glob does follow it (F-L5).
// Adoption is explicit opt-in: a game is "adopted" only when gamo-studio/adapters/<id>/studio.json exists.
// Per project the inventory carries the facts ADAPTER_CONTRACT §7 asks of it: real user folder(s),
// deploy command, the environment knobs and Engine meta keys its scripts read (static scan).
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import { readProject } from './godotproject.mjs';
import { hashOf } from '../core/canonical.mjs';

const SKIP = new Set(['.git', 'node_modules', '.godot']);

function walk(root, rel = '', found = []) {
  let entries; try { entries = fs.readdirSync(path.join(root, rel), { withFileTypes: true }); } catch { return found; }
  if (rel && entries.some((e) => e.isFile() && e.name === 'project.godot')) found.push(rel);
  for (const e of entries) {
    if (!e.isDirectory() || SKIP.has(e.name) || e.name.startsWith('.')) continue;
    if (!rel && e.name === 'docs') continue;
    walk(root, rel ? `${rel}/${e.name}` : e.name, found);
  }
  return found;
}

export function classify(rel, gameSet) {
  const parts = rel.split('/');
  if (parts[0] === 'gamo-studio') return parts.length >= 3 ? 'studio' : 'unexpected';   // dir depth 3: gamo-studio/<group>/<name>
  if (parts.length === 1) return 'game';
  if (parts.length === 2 && gameSet.has(parts[0])) return 'nested';
  return 'unexpected';
}

/** Environment variables and Engine meta keys a project's scripts read (static, sorted). */
function scanScripts(dir) {
  const env = new Set(); const meta = new Set();
  const visit = (d) => {
    let es; try { es = fs.readdirSync(d, { withFileTypes: true }); } catch { return; }
    for (const e of es) {
      const p = path.join(d, e.name);
      if (e.isDirectory()) { if (!e.name.startsWith('.') && e.name !== 'node_modules' && !fs.existsSync(path.join(p, 'project.godot'))) visit(p); continue; }
      if (!e.isFile() || !e.name.endsWith('.gd')) continue;
      const src = fs.readFileSync(p, 'utf8');
      for (const m of src.matchAll(/(?:get_environment|has_environment)\(\s*"([A-Za-z_][A-Za-z0-9_]*)"/g)) env.add(m[1]);
      for (const m of src.matchAll(/Engine\.(?:set_meta|get_meta|has_meta|remove_meta)\(\s*"([^"]+)"/g)) meta.add(m[1]);
    }
  };
  visit(dir);
  return { env_knobs: [...env].sort(), engine_meta_keys: [...meta].sort() };
}

/** Real user folders of a project, as `~`-relative paths so the inventory does not depend on the machine. */
export function userDirsOf(info) {
  return info.custom_user_dir ? [`~/.local/share/${info.custom_user_dir}`] : [`~/.local/share/godot/app_userdata/${info.name}`];
}

function deployCommand(root, rel, kind) {
  if (kind === 'game') return `./deploy-web.sh ${rel}`;
  if (kind === 'nested' && fs.existsSync(path.join(root, rel, 'tools', 'deploy.sh'))) return `${rel}/tools/deploy.sh`;
  return null;
}

export function discover(repoRoot) {
  const rels = walk(repoRoot).sort();
  const gameSet = new Set(rels.filter((r) => !r.includes('/') && r !== 'gamo-studio'));
  const projects = rels.map((rel) => {
    const kind = classify(rel, gameSet);
    const id = rel.replace(/\//g, '-');
    const info = readProject(path.join(repoRoot, rel));
    const adapter = path.join(repoRoot, 'gamo-studio', 'adapters', id, 'studio.json');
    return { id, path: rel, kind, ...info, user_dirs: userDirsOf(info), deploy: deployCommand(repoRoot, rel, kind), ...scanScripts(path.join(repoRoot, rel)),
      adopted: kind !== 'studio' && fs.existsSync(adapter), deployed: fs.existsSync(path.join(repoRoot, 'docs', id, 'version.json')) };
  });
  const inventory = { schema: 'gamo-studio.inventory/2', projects };
  return { ...inventory, inventory_sha256: hashOf(inventory) };
}

/** `~/…` → absolute, against an environment (XDG_DATA_HOME honoured). */
export function expandUserDir(p, env = process.env) {
  const data = env.XDG_DATA_HOME || path.join(os.homedir(), '.local', 'share');
  return p.startsWith('~/.local/share/') ? path.join(data, p.slice('~/.local/share/'.length)) : p.replace(/^~/, os.homedir());
}
