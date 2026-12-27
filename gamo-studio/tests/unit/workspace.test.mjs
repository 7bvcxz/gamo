// Discovery and isolation, on synthetic trees (so the tests also run where the real games are absent).
import { tmp } from '../helpers/tmp.mjs';
import { test } from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs'; import os from 'node:os'; import path from 'node:path';
import { discover, classify } from '../../src/workspace/discover.mjs';
import { checkInvariants } from '../../src/workspace/invariants.mjs';
import { createRun, listRuns, cleanRuns, changedSince, provisionTemplates, attributeChanges, watchRealDirs, watchChanges, verifyRunTemplates, finishRun } from '../../src/workspace/home.mjs';
import { spawnSync } from 'node:child_process';

// make a run look as if its owner process has exited (a dead pid with a start time)
function orphan(run) { const m = JSON.parse(fs.readFileSync(path.join(run.dir, 'manifest.json'), 'utf8')); m.owner = { pid: spawnSync('true').pid, start: '1' }; fs.writeFileSync(path.join(run.dir, 'manifest.json'), JSON.stringify(m)); return run; }
import { gameEnv } from '../../src/core/proc.mjs';
import crypto from 'node:crypto';

function tree(spec) {
  const root = tmp('gs-tree-');
  for (const [rel, name] of Object.entries(spec)) {
    fs.mkdirSync(path.join(root, rel), { recursive: true });
    fs.writeFileSync(path.join(root, rel, 'project.godot'), `[application]\nconfig/name="${name}"\n`);
  }
  // a copy of the repository's real rule of the published folders, so invariant I2 can run on the synthetic tree
  fs.mkdirSync(path.join(root, 'tools', 'pages'), { recursive: true });
  fs.copyFileSync(path.resolve(import.meta.dirname, '../../../tools/pages/kept-dirs.mjs'), path.join(root, 'tools', 'pages', 'kept-dirs.mjs'));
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
  const bad = (await checkInvariants(root, discover(root))).filter((c) => !c.ok).map((c) => c.id.split(' ')[0]);
  for (const id of ['I1', 'I2', 'I3', 'I4']) assert.ok(bad.includes(id), `${id} in ${bad.join(',')}`);   // the deploy and the list of published folders would both take it for a game
});

test('NEGATIVE (F-H3): I2 fails when the list of published folders drifts from discovery', async () => {
  const root = tree({ alpha: 'Alpha', 'alpha/lab': 'Alpha Lab' });
  const kd = path.join(root, 'tools', 'pages', 'kept-dirs.mjs');
  fs.writeFileSync(kd, fs.readFileSync(kd, 'utf8').replace('return new Set([...games, ...nested, \'engine\']);', 'return new Set([...games, \'engine\']);'));
  const bad = (await checkInvariants(root, discover(root))).filter((c) => !c.ok).map((c) => c.id);
  assert.deepEqual(bad.filter((id) => /^I[23]/.test(id)).map((id) => id.split(' ')[0]), ['I2']);
});

test('NEGATIVE (F-H3, F-L5): I3 fails when deploy-web.sh\'s loop sees a game Studio does not (a symlinked folder)', async () => {
  const root = tree({ alpha: 'Alpha' }); const elsewhere = tmp('gs-elsewhere-');
  fs.writeFileSync(path.join(elsewhere, 'project.godot'), '[application]\nconfig/name="Beta"\n');
  fs.symlinkSync(elsewhere, path.join(root, 'beta'));
  const res = await checkInvariants(root, discover(root));
  const i3 = res.find((c) => c.id.startsWith('I3 '));
  assert.equal(i3.ok, false); assert.deepEqual(i3.detail.deployLoop, ['alpha', 'beta']); assert.deepEqual(i3.detail.games, ['alpha']);
});

test('NEGATIVE (F-H3): I19b fails on a shared custom user dir; I5 fails on a duplicated project id (F-L10)', async () => {
  const root = tree({ alpha: 'Alpha', beta: 'Beta', 'alpha/lab': 'Alpha Lab', 'alpha-lab': 'Alpha Lab Top' });
  for (const g of ['alpha', 'beta']) fs.writeFileSync(path.join(root, g, 'project.godot'), `[application]\nconfig/name="${g}"\nconfig/use_custom_user_dir=true\nconfig/custom_user_dir_name="shared"\n`);
  const bad = (await checkInvariants(root, discover(root))).filter((c) => !c.ok).map((c) => c.id.split(' ')[0]);
  assert.ok(bad.includes('I19b'), bad.join(',')); assert.ok(bad.includes('I5'), bad.join(','));
});

test('the inventory carries the §7 facts: real user folders, deploy command, env knobs, Engine meta keys (F-M2)', () => {
  const root = tree({ alpha: 'Alpha', 'alpha/lab': 'Alpha Lab' });
  fs.writeFileSync(path.join(root, 'alpha', 'project.godot'), '[application]\nconfig/name="Alpha"\nconfig/use_custom_user_dir=true\nconfig/custom_user_dir_name="alpha-game"\n');
  fs.mkdirSync(path.join(root, 'alpha', 'scripts')); fs.writeFileSync(path.join(root, 'alpha', 'scripts', 'main.gd'), 'var a = OS.get_environment("ALPHA_FIXTURE")\nif OS.has_environment("ALPHA_NO_SAVE"): pass\nEngine.set_meta("alpha_handoff", 1)\n');
  fs.mkdirSync(path.join(root, 'alpha', 'lab', 'tools'), { recursive: true }); fs.writeFileSync(path.join(root, 'alpha', 'lab', 'tools', 'deploy.sh'), '#!/bin/sh\n');
  fs.writeFileSync(path.join(root, 'alpha', 'lab', 'lab.gd'), 'var b = OS.get_environment("LAB_ONLY")\n');
  const by = Object.fromEntries(discover(root).projects.map((p) => [p.id, p]));
  assert.deepEqual([by.alpha.user_dirs, by.alpha.deploy, by.alpha.env_knobs, by.alpha.engine_meta_keys], [['~/.local/share/alpha-game'], './deploy-web.sh alpha', ['ALPHA_FIXTURE', 'ALPHA_NO_SAVE'], ['alpha_handoff']]);
  assert.deepEqual([by['alpha-lab'].user_dirs, by['alpha-lab'].deploy, by['alpha-lab'].env_knobs], [['~/.local/share/godot/app_userdata/Alpha Lab'], 'alpha/lab/tools/deploy.sh', ['LAB_ONLY']]);
});

test('discovery walks without a depth limit and skips only the ROOT docs/ (F-L10)', () => {
  const root = tree({ alpha: 'Alpha', 'alpha/a/b/c/d': 'Deep', 'alpha/docs/x': 'In A Docs Folder', 'docs/site': 'Published' });
  const kinds = Object.fromEntries(discover(root).projects.map((p) => [p.path, p.kind]));
  assert.deepEqual(kinds, { alpha: 'game', 'alpha/a/b/c/d': 'unexpected', 'alpha/docs/x': 'unexpected' });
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
  assert.deepEqual(cleanRuns({ home, keepLast: 0, dryRun: true }).skipped_live, [r1.id, r2.id], 'runs of a live owner are never removed (F-M5)');
  orphan(r1); orphan(r2);
  const res = cleanRuns({ home, keepLast: 1 });
  assert.deepEqual(res.removed, [r1.id]);
  assert.ok(fs.existsSync(path.join(home, 'unrelated.txt')));
  assert.equal(listRuns(home).length, 1);
});

test('NEGATIVE (F-H2): deleting a whole watched root is reported, not read as "no change"', () => {
  const d = tmp('gs-real-'); const corn = path.join(d, 'quadrillion-corn'); fs.mkdirSync(corn); fs.writeFileSync(path.join(corn, 'save.json'), '{}');
  const other = path.join(d, 'absent-before');
  const old = new Date('2020-01-01'); for (const q of [corn, path.join(corn, 'save.json')]) fs.utimesSync(q, old, old);
  const w = watchRealDirs([corn, other]);
  assert.deepEqual(watchChanges(w), []);
  fs.rmSync(corn, { recursive: true });
  assert.deepEqual(watchChanges(w), [corn]);
  assert.deepEqual(changedSince([corn], w.since), [], 'the old call without the watch could not see it — this is what the watch adds');
  fs.mkdirSync(other); assert.ok(watchChanges(w).includes(other), 'a root created during the session is reported');
});

test('changedSince sees a modified file and a deleted file (through its directory)', async () => {
  const d = tmp('gs-real-');
  fs.mkdirSync(path.join(d, 'app')); fs.writeFileSync(path.join(d, 'app', 'save.cfg'), 'x'); fs.writeFileSync(path.join(d, 'app', 'other.cfg'), 'y');
  const old = new Date('2020-01-01'); for (const p of [d, path.join(d, 'app'), path.join(d, 'app', 'save.cfg'), path.join(d, 'app', 'other.cfg')]) fs.utimesSync(p, old, old);
  const since = Date.now() - 100;   // coarse kernel timestamps (WATCH_MARGIN_MS)
  assert.deepEqual(changedSince([d], since), []);
  fs.unlinkSync(path.join(d, 'app', 'save.cfg'));
  assert.deepEqual(changedSince([d], since), [path.join(d, 'app')]);
  fs.appendFileSync(path.join(d, 'app', 'other.cfg'), 'z');
  assert.ok(changedSince([d], since).includes(path.join(d, 'app', 'other.cfg')));
});

test('cleanRuns enforces a size budget oldest-first', () => {
  const home = tmp('gs-home-');
  const runs = [0, 1, 2].map(() => orphan(createRun({ home, kind: 'test', templates: false })));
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
});

test('T-ISO-TPL through a run\'s own link (F-B1): no rename, unlink, create or overwrite; a chmod attack is caught before the export', () => {
  const home = tmp('gs-home-');
  const src = tmp('gs-tpl-'); const dir = path.join(src, '4.7.stable'); fs.mkdirSync(dir);
  for (const f of ['web_nothreads_debug.zip', 'web_nothreads_release.zip']) fs.writeFileSync(path.join(dir, f), f);
  const h = (s) => crypto.createHash('sha256').update(s).digest('hex');
  const engine = { templates_dir: dir, templates: { 'web_nothreads_debug.zip': h('web_nothreads_debug.zip'), 'web_nothreads_release.zip': h('web_nothreads_release.zip') } };
  const tpl = provisionTemplates(home, { engine });
  // a run as createRun makes it: private data home with a link to the Studio copy
  const run = createRun({ home, kind: 'test', templates: false });
  fs.mkdirSync(path.join(run.env.data, 'godot'), { recursive: true }); fs.symlinkSync(tpl.root, path.join(run.env.data, 'godot', 'export_templates'));
  const via = path.join(run.env.data, 'godot', 'export_templates');
  const denied = (fn) => assert.throws(fn, (e) => e.code === 'EACCES' || e.code === 'EPERM', fn.toString());
  denied(() => fs.renameSync(path.join(via, '4.7.stable'), path.join(via, 'moved')));
  denied(() => fs.mkdirSync(path.join(via, '4.8.stable')));
  denied(() => fs.unlinkSync(path.join(via, '4.7.stable', 'web_nothreads_release.zip')));
  denied(() => fs.writeFileSync(path.join(via, '4.7.stable', 'web_nothreads_release.zip'), 'TAMPERED'));
  denied(() => fs.writeFileSync(path.join(via, '4.7.stable', 'new.zip'), 'x'));
  assert.deepEqual(verifyRunTemplates(run, { engine }), { ok: true, dir: path.join(via, '4.7.stable') });
  // a same-user process that chmods first: the check before every export refuses the run's templates
  fs.chmodSync(path.join(tpl.dir, 'web_nothreads_release.zip'), 0o644); fs.writeFileSync(path.join(via, '4.7.stable', 'web_nothreads_release.zip'), 'TAMPERED');
  const v = verifyRunTemplates(run, { engine }); assert.equal(v.ok, false); assert.deepEqual(v.files, ['web_nothreads_release.zip']);
  assert.deepEqual(provisionTemplates(home, { engine }).repaired, ['web_nothreads_release.zip']);
  assert.equal(verifyRunTemplates(run, { engine }).ok, true);
  assert.equal(fs.statSync(tpl.root).mode & 0o777, 0o555, 'the linked folder is read-only again');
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

test('Step 03 delta N-3: a run its (still living) owner marked finished can be cleaned', () => {
  const home = tmp('gs-home-');
  const a = createRun({ home, kind: 'test', templates: false }); const b = createRun({ home, kind: 'test', templates: false });
  finishRun(a.dir);
  const res = cleanRuns({ home, keepLast: 0 });
  assert.deepEqual([res.removed, res.skipped_live], [[a.id], [b.id]]);
});

