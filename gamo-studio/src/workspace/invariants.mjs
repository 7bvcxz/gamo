// Discovery invariants (AUDIT F12, infrastructure appendix B11 I1-I4, I19). Each returns
// {id, ok, detail}. The repository's own discovery code is imported read-only, so this test
// breaks if either side drifts.
import fs from 'node:fs';
import path from 'node:path';
import { pathToFileURL } from 'node:url';

export async function checkInvariants(repoRoot, inv) {
  const out = [];
  const add = (id, ok, detail) => out.push({ id, ok, detail });
  const games = inv.projects.filter((p) => p.kind === 'game').map((p) => p.path);
  const nested = inv.projects.filter((p) => p.kind === 'nested').map((p) => p.id);

  add('I1 no gamo-studio/project.godot', !fs.existsSync(path.join(repoRoot, 'gamo-studio', 'project.godot')), null);
  add('I1b gamo-studio is not discovered as a game', !games.includes('gamo-studio'), { games });

  // deploy-web.sh: `for proj in "$ROOT"/*/; ... [ -f "${proj}project.godot" ]`
  const deployLoop = fs.readdirSync(repoRoot, { withFileTypes: true })
    .filter((e) => e.isDirectory() && fs.existsSync(path.join(repoRoot, e.name, 'project.godot'))).map((e) => e.name).sort();
  add('I3 deploy-web.sh loop equals discovered games', JSON.stringify(deployLoop) === JSON.stringify(games), { deployLoop, games });
  // I3 models deploy-web.sh's loop; if that loop is rewritten, the model must be re-checked, so the
  // two lines it models are required verbatim.
  const deployFile = path.join(repoRoot, 'deploy-web.sh');
  const deployText = fs.existsSync(deployFile) ? fs.readFileSync(deployFile, 'utf8') : '';
  const loopLines = ['for proj in "$ROOT"/*/; do', '[ -f "${proj}project.godot" ] || continue'];
  add('I3b deploy-web.sh still discovers games with the loop Studio models', loopLines.every((l) => deployText.includes(l)), { file: deployFile, required: loopLines });

  const keptFile = path.join(repoRoot, 'web', 'scripts', 'kept-dirs.mjs');
  if (fs.existsSync(keptFile)) {
    const { keptDirs } = await import(pathToFileURL(keptFile).href);
    const kept = [...keptDirs(repoRoot)].sort();
    const expected = [...games, ...nested, 'engine'].sort();
    add('I2 site build keep-list equals games + nested + engine', JSON.stringify(kept) === JSON.stringify(expected), { kept, expected });
  } else add('I2 site build keep-list equals games + nested + engine', false, { missing: keptFile });

  const unexpected = inv.projects.filter((p) => p.kind === 'unexpected').map((p) => p.path);
  add('I4 no project.godot at an unexpected depth', unexpected.length === 0, { unexpected });

  const names = inv.projects.map((p) => p.name);
  const dupNames = names.filter((n, i) => names.indexOf(n) !== i);
  add('I19 every project has a distinct config/name (distinct user:// folder)', dupNames.length === 0, { duplicates: dupNames });
  const customs = inv.projects.map((p) => p.custom_user_dir).filter(Boolean);
  add('I19b custom user dirs are distinct', new Set(customs).size === customs.length, { customs });

  const badStudio = inv.projects.filter((p) => p.kind === 'studio' && !(p.name ?? '').startsWith('GAMO Studio ')).map((p) => p.path);
  add('S1 Studio-owned projects are named "GAMO Studio …" (never a game\'s user folder)', badStudio.length === 0, { badStudio });
  return out;
}
