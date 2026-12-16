// What deploy-web.sh writes besides the pack (re-review N3): the game page (the export's index.html, renamed
// game-<hash>.html and edited by five sed substitutions), the runner (runner-v2.html: the game page with the root
// rules' loader inserted), the loader (index.html, from web-index-loader.html) and version.json (from web-version.json).
// release.check-deployed rebuilds each of them from the VERIFIED build with deploy-web.sh's own sed commands — read
// from the repository's deploy-web.sh, run by bash on copies in a temporary folder, never on docs/ — and compares them
// with what is deployed, byte for byte. A deploy-web.sh whose edits cannot be found exactly once is a failed check,
// never a skipped one.
import fs from 'node:fs';
import path from 'node:path';
import crypto from 'node:crypto';
import { spawnSync } from 'node:child_process';

const sha = (b) => crypto.createHash('sha256').update(b).digest('hex');
/** The sed command of deploy-web.sh whose last line is `last` (the file it edits): from its `sed -i \` line. */
function sedOf(script, last) {
  const lines = script.split('\n'); const ends = lines.map((l, i) => (l.trim() === last ? i : -1)).filter((i) => i >= 0);
  if (ends.length !== 1) return { error: `deploy-web.sh has ${ends.length} sed commands ending with ${last}, not one` };
  let s = ends[0]; while (s >= 0 && lines[s].trim() !== 'sed -i \\') s--;
  return s < 0 ? { error: `deploy-web.sh: no "sed -i \\" before ${last}` } : { cmd: lines.slice(s, ends[0] + 1).join('\n') };
}
function runSed(cmd, env, tmp) {
  const r = spawnSync('bash', ['-c', `set -euo pipefail\n${cmd}`], { cwd: tmp, encoding: 'utf8', timeout: 30000, env: { PATH: process.env.PATH, LC_ALL: 'C', ...env } });
  return r.status === 0 ? null : `deploy-web.sh's edit failed: ${(r.stderr || r.error?.message || `exit ${r.status}`).trim().split('\n')[0]}`;
}

/**
 * The files deploy-web.sh would write for `game` from the build's web folder, given the deployed pack (its name and
 * size): {files: {name: Buffer}, engine: {base, parts: {part: Buffer}}} or {error}.
 */
export function expectedDeploy({ repo, game, web, packName, packSize, tmp }) {
  const script = path.join(repo, 'deploy-web.sh'); if (!fs.existsSync(script)) return { error: 'no deploy-web.sh in the repository' };
  const sh = fs.readFileSync(script, 'utf8');
  const page = sedOf(sh, '"$OUT/$name/$page_name"'); const runner = sedOf(sh, '"$OUT/$name/$RUNNER_PAGE"'); const loader = sedOf(sh, '"$target"');
  const bad = [page, runner, loader].find((x) => x.error); if (bad) return { error: bad.error };
  const runnerPage = /^RUNNER_PAGE="([^"]+)"$/m.exec(sh)?.[1]; if (!runnerPage) return { error: 'deploy-web.sh names no RUNNER_PAGE' };
  for (const f of ['web-index-loader.html', 'web-version.json']) if (!fs.existsSync(path.join(repo, f))) return { error: `no ${f} in the repository` };
  const wasm = path.join(web, 'index.wasm'); if (!fs.existsSync(wasm)) return { error: 'the build has no index.wasm' };
  const engineBase = `engine-${sha(fs.readFileSync(wasm)).slice(0, 12)}`; const engineUrl = `../engine/${engineBase}`; const pageName = packName.replace(/\.pck$/, '.html');
  const out = path.join(tmp, 'docs'); const dir = path.join(out, game); fs.mkdirSync(dir, { recursive: true });
  const env = { OUT: out, name: game, page_name: pageName, pack_name: packName, engine_url: engineUrl, RUNNER_PAGE: runnerPage, pack_size: String(packSize) };
  // the game page: the build's index.html with deploy-web.sh's five substitutions; the pack's size in fileSizes is the
  // deployed pack's (the same export wrote both there)
  fs.copyFileSync(path.join(web, 'index.html'), path.join(dir, pageName));
  const e1 = runSed(page.cmd, env, tmp); if (e1) return { error: e1 };
  const p = fs.readFileSync(path.join(dir, pageName), 'utf8'); const sized = p.replace(new RegExp(`("${packName.replace(/\./g, '\\.')}":)\\d+`), `$1${packSize}`);
  fs.writeFileSync(path.join(dir, pageName), sized);
  fs.copyFileSync(path.join(dir, pageName), path.join(dir, runnerPage));
  const e2 = runSed(runner.cmd, env, tmp); if (e2) return { error: e2 };
  const files = { [pageName]: fs.readFileSync(path.join(dir, pageName)), [runnerPage]: fs.readFileSync(path.join(dir, runnerPage)) };
  for (const [from, to] of [['web-index-loader.html', 'index.html'], ['web-version.json', 'version.json']]) {
    const t = path.join(dir, to); fs.copyFileSync(path.join(repo, from), t);
    const e3 = runSed(loader.cmd, { ...env, target: t }, tmp); if (e3) return { error: e3 }; files[to] = fs.readFileSync(t);
  }
  // what else the export wrote and deploy-web.sh leaves in place (icons), and the engine it moves to docs/engine/
  for (const f of fs.readdirSync(web)) if (!/^index\.(?:html|js|wasm|pck|audio\.worklet\.js|audio\.position\.worklet\.js)$/.test(f) && fs.statSync(path.join(web, f)).isFile()) files[f] = fs.readFileSync(path.join(web, f));
  const parts = {}; for (const part of ['js', 'wasm', 'audio.worklet.js', 'audio.position.worklet.js']) { const f = path.join(web, `index.${part}`); if (fs.existsSync(f)) parts[part] = fs.readFileSync(f); }
  return { files, engine: { base: engineBase, parts }, page: pageName, runner: runnerPage };
}
/** The first line where two texts differ (1-based) with both lines, for a detail a person can act on. */
export function firstDifference(a, b) {
  const x = String(a).split('\n'); const y = String(b).split('\n');
  for (let i = 0; i < Math.max(x.length, y.length); i++) if (x[i] !== y[i]) return { line: i + 1, expected: (x[i] ?? '(none)').slice(0, 300), deployed: (y[i] ?? '(none)').slice(0, 300) };
  return null;
}
