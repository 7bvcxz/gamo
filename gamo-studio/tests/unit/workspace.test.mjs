// Discovery and isolation, on synthetic trees (so the tests also run where the real games are absent).
import { tmp } from '../helpers/tmp.mjs';
import { test } from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs'; import os from 'node:os'; import path from 'node:path';
import { discover, classify } from '../../src/workspace/discover.mjs';
import { checkInvariants } from '../../src/workspace/invariants.mjs';
import { createRun, listRuns, cleanRuns, changedSince, provisionTemplates, attributeChanges } from '../../src/workspace/home.mjs';
import { gameEnv } from '../../src/core/proc.mjs';
import crypto from 'node:crypto';

function tree(spec) {
  const root = tmp('gs-tree-');
  for (const [rel, name] of Object.entries(spec)) {
    fs.mkdirSync(path.join(root, rel), { recursive: true });
    fs.writeFileSync(path.join(root, rel, 'project.godot'), `[application]\nconfig/name="${name}"\n`);
  }
  // a copy of the repository's real keep-list rule, so invariant I2 can run on the synthetic tree
  fs.mkdirSync(path.join(root, 'web', 'scripts'), { recursive: true });
  fs.copyFileSync(path.resolve(import.meta.dirname, '../../../web/scripts/kept-dirs.mjs'), path.join(root, 'web', 'scripts', 'kept-dirs.mjs'));
  fs.copyFileSync(path.resolve(import.meta.dirname, '../../../deploy-web.sh'), path.join(root, 'deploy-web.sh'));   // for I3b
  return root;
}

test('classify follows the deploy and site-build rules', () => {
  const games = new Set(['alpha']);
  assert.equal(classify('alpha', games), 'game');
  assert.equal(classify('alpha/lab', games), 'nested');
  assert.equal(classify('alpha/deep/er', games), 'unexpected');
  assert.equal(classify('gamo-studio/reference/sandbox', games), 'studio');
  assert.equal(classify('gamo-studio/fixtures', games), 'unexpected');
});

test('inventory is deterministic and invariants pass on a well-formed tree', async () => {
  const root = tree({ alpha: 'Alpha', 'alpha/lab': 'Alpha Lab', beta: 'Beta', 'gamo-studio/reference/sandbox': 'GAMO Studio Sandbox' });
  const a = discover(root); const b = discover(root);
  assert.equal(a.inventory_sha256, b.inventory_sha256);
  assert.deepEqual(a.projects.map((p) => [p.path, p.kind]), [['alpha', 'game'], ['alpha/lab', 'nested'], ['beta', 'game'], ['gamo-studio/reference/sandbox', 'studio']]);
  const inv = await checkInvariants(root, a);
  assert.ok(inv.every((c) => c.ok), JSON.stringify(inv.filter((c) => !c.ok)));
});

test('NEGATIVE: a gamo-studio/project.godot is caught by the invariants (Studio would become a game)', async () => {
  const root = tree({ alpha: 'Alpha', 'gamo-studio': 'GAMO Studio Oops' });
  const bad = (await checkInvariants(root, discover(root))).filter((c) => !c.ok).map((c) => c.id);
  assert.ok(bad.some((id) => id.startsWith('I1')), bad.join(','));
});

test('NEGATIVE: duplicate config/name and a misnamed Studio project are caught', async () => {
  const root = tree({ alpha: 'Same', beta: 'Same', 'gamo-studio/fixtures/x': 'Not Prefixed' });
  const bad = (await checkInvariants(root, discover(root))).filter((c) => !c.ok).map((c) => c.id);
  assert.ok(bad.some((id) => id.startsWith('I19 ')), bad.join(','));
  assert.ok(bad.some((id) => id.startsWith('S1')), bad.join(','));
});

test('runs are isolated directories with private data homes; cleanup removes only run dirs', () => {
  const home = tmp('gs-home-');
  const r1 = createRun({ home, kind: 'test', templates: false }); const r2 = createRun({ home, kind: 'test', templates: false });
  assert.notEqual(r1.id, r2.id); assert.notEqual(r1.env.data, r2.env.data);
  for (const d of [r1.env.data, r1.env.config, r1.env.cache, r1.logs, r1.artifacts]) assert.ok(fs.statSync(d).isDirectory());
  const env = gameEnv(r1);
  assert.equal(env.XDG_DATA_HOME, r1.env.data); assert.equal(env.HOME, r1.env.home, 'private HOME (T-ISO-HOME at the env level)');
  for (const k of Object.keys(env)) assert.ok(!/TOKEN|SECRET|KEY|PASSWORD|^GH_|^GITHUB_/.test(k), `credential-like variable ${k} reached the child env`);
  assert.equal(process.env.XDG_DATA_HOME === r1.env.data, false, 'Studio must not mutate its own environment');
  fs.writeFileSync(path.join(home, 'unrelated.txt'), 'keep me');
  assert.equal(listRuns(home).length, 2);
  const res = cleanRuns({ home, keepLast: 1 });
  assert.deepEqual(res.removed, [r1.id]);
  assert.ok(fs.existsSync(path.join(home, 'unrelated.txt')));
  assert.equal(listRuns(home).length, 1);
});

test('changedSince sees a modified file and a deleted file (through its directory)', async () => {
  const d = tmp('gs-real-');
  fs.mkdirSync(path.join(d, 'app')); fs.writeFileSync(path.join(d, 'app', 'save.cfg'), 'x'); fs.writeFileSync(path.join(d, 'app', 'other.cfg'), 'y');
  const old = new Date('2020-01-01'); for (const p of [d, path.join(d, 'app'), path.join(d, 'app', 'save.cfg'), path.join(d, 'app', 'other.cfg')]) fs.utimesSync(p, old, old);
  const since = Date.now() - 1;
  assert.deepEqual(changedSince([d], since), []);
  fs.unlinkSync(path.join(d, 'app', 'save.cfg'));
  assert.deepEqual(changedSince([d], since), [path.join(d, 'app')]);
  fs.appendFileSync(path.join(d, 'app', 'other.cfg'), 'z');
  assert.ok(changedSince([d], since).includes(path.join(d, 'app', 'other.cfg')));
});

test('cleanRuns enforces a size budget oldest-first', () => {
  const home = tmp('gs-home-');
  const runs = [0, 1, 2].map(() => createRun({ home, kind: 'test', templates: false }));
  for (const r of runs) fs.writeFileSync(path.join(r.artifacts, 'blob'), Buffer.alloc(100000));
  const res = cleanRuns({ home, maxBytes: 250000 });
  assert.deepEqual(res.removed, [runs[0].id]);
  assert.deepEqual(listRuns(home).map((r) => r.id), [runs[1].id, runs[2].id]);
});

test('T-ISO-TPL: export templates are a read-only copy; nothing can be written through a run\'s home', () => {
  const home = tmp('gs-home-');
  const src = tmp('gs-tpl-'); const dir = path.join(src, '4.7.stable'); fs.mkdirSync(dir);
  for (const f of ['web_nothreads_debug.zip', 'web_nothreads_release.zip']) fs.writeFileSync(path.join(dir, f), f);
  const h = (s) => crypto.createHash('sha256').update(s).digest('hex');
  const engine = { templates_dir: dir, templates: { 'web_nothreads_debug.zip': h('web_nothreads_debug.zip'), 'web_nothreads_release.zip': h('web_nothreads_release.zip') } };
  const tpl = provisionTemplates(home, { engine });
  assert.ok(fs.existsSync(path.join(tpl.dir, 'web_nothreads_release.zip')));
  assert.deepEqual([tpl.verified.length, tpl.repaired, tpl.missing], [2, [], []]);
  assert.throws(() => fs.writeFileSync(path.join(tpl.dir, 'web_nothreads_release.zip'), 'overwrite'), (e) => e.code === 'EACCES');
  assert.throws(() => fs.writeFileSync(path.join(tpl.dir, 'new.zip'), 'x'), (e) => e.code === 'EACCES');
  assert.equal(fs.readFileSync(path.join(dir, 'web_nothreads_release.zip'), 'utf8'), 'web_nothreads_release.zip', 'the machine\'s own templates are untouched');
  // a same-user process can chmod and write: the next provisioning detects it by hash and repairs it
  fs.chmodSync(path.join(tpl.dir, 'web_nothreads_release.zip'), 0o644); fs.writeFileSync(path.join(tpl.dir, 'web_nothreads_release.zip'), 'tampered');
  const again = provisionTemplates(home, { engine });
  assert.deepEqual(again.repaired, ['web_nothreads_release.zip']);
  assert.equal(fs.readFileSync(path.join(tpl.dir, 'web_nothreads_release.zip'), 'utf8'), 'web_nothreads_release.zip');
  assert.equal(fs.statSync(path.join(tpl.dir, 'web_nothreads_release.zip')).mode & 0o777, 0o444);
  // through a run: the run's private data home links to the verified copy and records the verification
  const run = createRun({ home, kind: 'test', templates: false });
  assert.equal(run.manifest.templates, null);
});

test('real-dir changes are attributed to the game whose user folder they are in', () => {
  const data = '/x/share';
  const projects = [{ id: 'corn', name: 'Quadrillion Corn', custom_user_dir: 'quadrillion-corn' }, { id: 'moto', name: 'Motorio', custom_user_dir: null }];
  assert.deepEqual(attributeChanges(['/x/share/quadrillion-corn/save.json', '/x/share/godot/app_userdata/Motorio/logs/a.log', '/x/share/godot/app_userdata/Other/x', '/x/share/quadrillion-corn'], projects, { XDG_DATA_HOME: data }).map((c) => c.project), ['corn', 'moto', null, 'corn']);
});

test('NEGATIVE: I3b fails when deploy-web.sh stops using the discovery loop Studio models', async () => {
  const root = tree({ alpha: 'Alpha' });
  fs.writeFileSync(path.join(root, 'deploy-web.sh'), fs.readFileSync(path.join(root, 'deploy-web.sh'), 'utf8').replace('for proj in "$ROOT"/*/; do', 'for proj in $(cat games.txt); do'));
  const bad = (await checkInvariants(root, discover(root))).filter((c) => !c.ok).map((c) => c.id);
  assert.ok(bad.some((id) => id.startsWith('I3b')), bad.join(','));
});

test('adoption is explicit opt-in: only a game with gamo-studio/adapters/<id>/studio.json is adopted; Studio projects never are', () => {
  const root = tree({ alpha: 'Alpha', beta: 'Beta', 'alpha/lab': 'Alpha Lab', 'gamo-studio/reference/sandbox': 'GAMO Studio Sandbox' });
  for (const id of ['alpha', 'alpha-lab', 'gamo-studio-reference-sandbox']) { fs.mkdirSync(path.join(root, 'gamo-studio', 'adapters', id), { recursive: true }); fs.writeFileSync(path.join(root, 'gamo-studio', 'adapters', id, 'studio.json'), '{}'); }
  const by = Object.fromEntries(discover(root).projects.map((p) => [p.id, p.adopted]));
  assert.deepEqual(by, { alpha: true, 'alpha-lab': true, beta: false, 'gamo-studio-reference-sandbox': false });
});

test('NEGATIVE: a project.godot deeper inside a game is reported as unexpected (I4)', async () => {
  const root = tree({ alpha: 'Alpha', 'alpha/tests/fixture': 'Alpha Fixture' });
  const inv = discover(root);
  assert.equal(inv.projects.find((p) => p.path === 'alpha/tests/fixture').kind, 'unexpected');
  assert.ok((await checkInvariants(root, inv)).some((c) => c.id.startsWith('I4') && !c.ok));
});

test('the inventory hash depends only on the tree: equal for two copies at different paths, different after a rename', () => {
  const spec = { alpha: 'Alpha', beta: 'Beta' };
  const a = discover(tree(spec)); const b = discover(tree(spec));
  assert.equal(a.inventory_sha256, b.inventory_sha256);
  const c = tree(spec); fs.writeFileSync(path.join(c, 'beta', 'project.godot'), '[application]\nconfig/name="Beta 2"\n');
  assert.notEqual(discover(c).inventory_sha256, a.inventory_sha256);
});
