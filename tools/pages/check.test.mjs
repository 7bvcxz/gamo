// node --test tools/pages/check.test.mjs
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { createHash } from 'node:crypto';
import { execFileSync, spawnSync } from 'node:child_process';
import { mkdirSync, mkdtempSync, rmSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';
import { keptDirs } from './kept-dirs.mjs';

const CHECK = join(dirname(fileURLToPath(import.meta.url)), 'check.mjs');
const short = (s) => createHash('sha256').update(s).digest('hex').slice(0, 12);

/** Two games and a side project, published the way deploy-web.sh does it. */
function repo(t) {
  const root = mkdtempSync(join(tmpdir(), 'pages-')); t.after(() => rmSync(root, { recursive: true, force: true }));
  const put = (path, body) => { mkdirSync(dirname(join(root, path)), { recursive: true }); writeFileSync(join(root, path), body); };
  const drop = (path) => rmSync(join(root, path));
  const engine = `engine-${short('wasm')}`;
  for (const part of ['js', 'audio.worklet.js', 'audio.position.worklet.js']) put(`docs/engine/${engine}.${part}`, part);
  put(`docs/engine/${engine}.wasm`, 'wasm');
  const publish = (game, body) => {
    const pack = `game-${short(body)}.pck`;
    put(`docs/${game}/${pack}`, body); put(`docs/${game}/index.icon.png`, 'icon');
    put(`docs/${game}/runner-v2.html`, `<link href="index.icon.png"><script src="../engine/${engine}.js"></script><script>const c={"executable":"../engine/${engine}"}</script>`);
    put(`docs/${game}/index.html`, `<script>go("runner-v2.html","${pack}")</script>`);
    put(`docs/${game}/version.json`, JSON.stringify({ page: 'runner-v2.html', pack, packSize: body.length, version: '1.0.0' }));
    return pack;
  };
  put('alpha/project.godot', ''); put('alpha/lab/project.godot', ''); put('beta/project.godot', ''); put('notes/readme.md', '');
  const packs = Object.fromEntries(['alpha', 'alpha-lab', 'beta'].map((g) => [g, publish(g, `pack of ${g}`)]));
  const git = (...a) => execFileSync('git', ['-C', root, '-c', 'user.name=t', '-c', 'user.email=t@t', ...a], { stdio: 'pipe' });
  git('init', '-q'); git('add', '.'); git('commit', '-qm', 'one');
  const run = (...a) => { const r = spawnSync('node', [CHECK, '--root', root, ...a], { encoding: 'utf8' }); return { code: r.status, out: r.stdout + r.stderr }; };
  return { root, put, drop, publish, packs, engine, run };
}

test('games are found in the repository, side projects included', (t) => {
  assert.deepEqual([...keptDirs(repo(t).root)].sort(), ['alpha', 'alpha-lab', 'beta', 'engine']);
});

test('a whole tree passes, and says what is published', (t) => {
  const { run, packs } = repo(t), r = run('--json');
  assert.equal(r.code, 0, r.out);
  assert.deepEqual(JSON.parse(r.out).games.map((g) => [g.game, g.pack, g.whole]), Object.entries(packs).map(([g, p]) => [g, p, true]));
});

for (const [name, break_, says] of [
  ['a missing pack', (r) => r.drop(`docs/beta/${r.packs.beta}`), /beta: game-\w+\.pck is missing/],
  ['a pack cut short', (r) => r.put(`docs/beta/${r.packs.beta}`, 'pack of'), /beta: game-\w+\.pck is 7 bytes/],
  ['a pack with other contents', (r) => r.put(`docs/beta/${r.packs.beta}`, 'pack of beto'), /does not hold what its name says/],
  ['a missing runner', (r) => r.drop('docs/beta/runner-v2.html'), /beta: runner-v2\.html is missing/],
  ['a missing entry page', (r) => r.drop('docs/beta/index.html'), /beta: index\.html is missing/],
  ['an entry page left on the build before', (r) => r.put('docs/beta/index.html', '<script>go("game-000000000000.pck")</script>'), /players keep getting an older build/],
  ['a missing engine part', (r) => r.drop(`docs/engine/${r.engine}.wasm`), /alpha: runner-v2\.html: the engine files .*\.wasm are missing/],
  ['a missing picture', (r) => r.drop('docs/beta/index.icon.png'), /beta: runner-v2\.html names index\.icon\.png/],
  ['no version.json', (r) => r.drop('docs/beta/version.json'), /beta: version\.json is missing/],
  ['a published game without a source', (r) => r.drop('beta/project.godot'), /beta: published, but the repository has no such game/],
]) test(`refuses ${name}`, (t) => { const r = repo(t); break_(r); const out = r.run(); assert.equal(out.code, 1, out.out); assert.match(out.out, says); });

test('a deploy may change its own game and add an engine, nothing else', (t) => {
  const r = repo(t);
  r.publish('beta', 'the next pack of beta'); r.put('docs/engine/engine-new.js', 'x');
  assert.equal(r.run('beta').code, 0, r.run('beta').out);
  assert.match(r.run('alpha').out, /docs\/beta\/index\.html: changed, but only alpha was meant to change/);
  rmSync(join(r.root, 'docs/alpha'), { recursive: true });
  const lost = r.run('beta'); assert.equal(lost.code, 1); assert.match(lost.out, /docs\/alpha\/index\.html: removed, but only beta was meant to change/);
});
