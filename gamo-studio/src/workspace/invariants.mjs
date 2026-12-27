// Discovery invariants (AUDIT F12, infrastructure appendix B11 I1-I4, I19). Each returns
// {id, ok, detail}. The repository's own discovery is consulted, not re-modelled: keptDirs of
// tools/pages/ is imported, and deploy-web.sh's loop is executed by bash with ROOT pointing at the
// checkout (so a symlinked folder, which the bash glob follows, cannot hide — review F-L5).
import fs from 'node:fs';
import path from 'node:path';
import { pathToFileURL } from 'node:url';
import { spawnSync } from 'node:child_process';

export const DEPLOY_LOOP = ['for proj in "$ROOT"/*/; do', '[ -f "${proj}project.godot" ] || continue'];

/** The game list deploy-web.sh's own loop produces, run by bash (no other line of the script runs). */
export function deployLoopGames(repoRoot) {
  const script = `${DEPLOY_LOOP[0]}\n  ${DEPLOY_LOOP[1]}\n  basename "$proj"\ndone\n`;
  const r = spawnSync('bash', ['-c', script], { env: { ROOT: repoRoot, PATH: process.env.PATH }, encoding: 'utf8' });
  return r.status === 0 ? r.stdout.split('\n').filter(Boolean).sort() : null;
}

export async function checkInvariants(repoRoot, inv) {
  const out = [];
  const add = (id, ok, detail) => out.push({ id, ok, detail });
  const games = inv.projects.filter((p) => p.kind === 'game').map((p) => p.path);
  const nested = inv.projects.filter((p) => p.kind === 'nested').map((p) => p.id);

  add('I1 no gamo-studio/project.godot', !fs.existsSync(path.join(repoRoot, 'gamo-studio', 'project.godot')), null);

  const deployLoop = deployLoopGames(repoRoot);
  add('I3 deploy-web.sh loop (run by bash) equals discovered games', deployLoop !== null && JSON.stringify(deployLoop) === JSON.stringify(games), { deployLoop, games });
  // I3 runs the two lines of the loop; if deploy-web.sh rewrites them, the check must be revisited
  const deployFile = path.join(repoRoot, 'deploy-web.sh');
  const deployText = fs.existsSync(deployFile) ? fs.readFileSync(deployFile, 'utf8') : '';
  add('I3b deploy-web.sh still discovers games with the loop Studio runs', DEPLOY_LOOP.every((l) => deployText.includes(l)), { file: deployFile, required: DEPLOY_LOOP });

  const keptFile = path.join(repoRoot, 'tools', 'pages', 'kept-dirs.mjs');
  if (fs.existsSync(keptFile)) {
    const { keptDirs } = await import(pathToFileURL(keptFile).href + `?t=${fs.statSync(keptFile).mtimeMs}`);
    const kept = [...keptDirs(repoRoot)].sort();
    const expected = [...games, ...nested, 'engine'].sort();
    add('I2 published folders (tools/pages) equal games + nested + engine', JSON.stringify(kept) === JSON.stringify(expected), { kept, expected });
  } else add('I2 published folders (tools/pages) equal games + nested + engine', false, { missing: keptFile });

  const unexpected = inv.projects.filter((p) => p.kind === 'unexpected').map((p) => p.path);
  add('I4 no project.godot at an unexpected depth', unexpected.length === 0, { unexpected });

  const ids = inv.projects.map((p) => p.id);
  add('I5 project ids are unique', new Set(ids).size === ids.length, { duplicates: ids.filter((x, i) => ids.indexOf(x) !== i) });

  const names = inv.projects.map((p) => p.name);
  const dupNames = names.filter((n, i) => names.indexOf(n) !== i);
  add('I19 every project has a distinct config/name (distinct user:// folder)', dupNames.length === 0, { duplicates: dupNames });
  const customs = inv.projects.map((p) => p.custom_user_dir).filter(Boolean);
  add('I19b custom user dirs are distinct', new Set(customs).size === customs.length, { customs });

  const badStudio = inv.projects.filter((p) => p.kind === 'studio' && !(p.name ?? '').startsWith('GAMO Studio ')).map((p) => p.path);
  add('S1 Studio-owned projects are named "GAMO Studio …" (never a game\'s user folder)', badStudio.length === 0, { badStudio });
  return out;
}
