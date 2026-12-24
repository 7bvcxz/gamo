// Step 30 (review of #226): what an adapter says of its game by name is there.
// - T-NAMES-REAL: every "file.gd:variable" an adapter leaves out, keeps or calls picture (LEAVE, KEEP, PICTURE) is a variable of a script of that
//   name in the game, or of one it extends. A row that matches nothing leaves nothing out, and its reason reads as if it did (Popcorn's
//   "rules.gd:economy": the subclass's file is the name). - T-USER-DIR: the player's folder a manifest names is the one the game's project gives it.
//   - T-USER-DIR-WRONG: another name fails. - T-CENSUS-HEIRS (m4): a rule that only the base class of its script calls is in the census, at any depth.
// - T-LINE-ORDER: what goes ahead of an advance that waits goes in the order it was sent, and ahead of nothing but advances.
// - T-LOOK-SLOW: a look that is not answered after a good rollback breaks nothing; one that is refused does.
// - T-EFS-PAUSE (m6): the tree's own pause is found whatever brackets are in its argument and in an add-on that ships; a game's set_pause(reason, on)
//   is not one, nor is a test the export leaves out. - T-IMPORT-AGAIN: the second import of a project with its own theme is judged like any other: what
//   fails then fails. - T-LOOK-FAILS: a look that fails after an apply is taken back. - T-COMMANDS-REFUSED: a manifest whose commands the registry refuses fails adapter.conformance. - T-MOVE-KEY: a finger's move is not a press
//   when two recordings are compared.
import { tmp } from '../helpers/tmp.mjs';
import { test } from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import path from 'node:path';
import { STUDIO_ROOT, REPO_ROOT } from '../../src/core/paths.mjs';
import { discover } from '../../src/workspace/discover.mjs';
import { gdFiles, census } from '../../src/workspace/gdscan.mjs';
import { staticConformance, efsOptions, adapterPaths } from '../../src/workspace/conformance.mjs';
import { efsLint } from '../../src/workspace/gdscan.mjs';
import { importProject } from '../../src/runtime/godot.mjs';
import { buildRegistry } from '../../src/gateway/compose.mjs';
import { Gateway } from '../../src/gateway/gateway.mjs';
import { compareRuns } from '../../src/core/replays.mjs';
import { applyCheckpoint, applyTransactional } from '../../src/core/snapshots.mjs';
import { spawnSync } from 'node:child_process';

const adopted = discover(REPO_ROOT).projects.filter((p) => fs.existsSync(path.join(STUDIO_ROOT, 'adapters', p.id, 'adapter.gd')));

test('T-NAMES-REAL: every variable an adapter names is one of the game\'s', () => {
  const bad = [];
  for (const p of adopted) {
    const dir = path.join(REPO_ROOT, p.path); const by = new Map(); for (const f of gdFiles(dir)) { const t = fs.readFileSync(path.join(dir, f), 'utf8'); const row = { file: f, cls: /^class_name\s+(\w+)/m.exec(t)?.[1], base: /^extends\s+"?([^"\s]+)"?/m.exec(t)?.[1], vars: new Set([...t.matchAll(/^(?:@\w+(?:\([^)]*\))?\s+)*(?:static\s+)?var\s+(\w+)/gm)].map((m) => m[1])) }; (by.get(path.basename(f)) ?? by.set(path.basename(f), []).get(path.basename(f))).push(row); }
    const all = [...by.values()].flat(); const has = (row, v, deep = 0) => row && deep < 8 && (row.vars.has(v) || has(all.find((x) => x.cls === row.base || (row.base ?? '').endsWith(`/${path.basename(x.file)}`)), v, deep + 1));
    const text = fs.readFileSync(path.join(STUDIO_ROOT, 'adapters', p.id, 'adapter.gd'), 'utf8'); const lists = Object.fromEntries([...text.matchAll(/^const (\w+) := (?:\w+ \+ )?\[([^\]]*)\]/gm)].map((m) => [m[1], [...m[2].matchAll(/"(\w+)"/g)].map((x) => x[1])]));
    for (const m of text.matchAll(/^\t"([\w.]+\.gd):(\w+)":/gm)) if (!(by.get(m[1]) ?? []).some((r) => has(r, m[2]))) bad.push(`${p.id}: ${m[1]}:${m[2]}`);
    const keep = /^const KEEP := \{\n([\s\S]*?)^\}/m.exec(text)?.[1] ?? ''; for (const m of keep.matchAll(/"([\w.]+\.gd)":\s*((?:\w+ \+ )?(?:\[[^\]]*\]|\w+))/g)) { const names = [...m[2].matchAll(/"(\w+)"/g)].map((x) => x[1]).concat(...[...m[2].matchAll(/\b([A-Z]{3,})\b/g)].map((x) => lists[x[1]] ?? [])); for (const v of names) if (!(by.get(m[1]) ?? []).some((r) => has(r, v))) bad.push(`${p.id}: keep ${m[1]}:${v}`); }
    for (const m of text.matchAll(/^\t"([\w.]+\.gd)": "/gm)) if (!by.has(m[1])) bad.push(`${p.id}: ${m[1]}`);
  }
  assert.deepEqual(bad, []);
});

test('T-USER-DIR: the player\'s folder in a manifest is the one the game has', () => {
  for (const p of adopted) { const c = staticConformance(p, REPO_ROOT).checks.find((x) => x.id.startsWith('T-ADP-USERDIR')); assert.equal(c.ok, true, `${p.id}: ${JSON.stringify(c.detail)}`); }
});

test('T-USER-DIR-WRONG: a manifest that names another folder fails', () => {
  const p = adopted.find((x) => x.id === 'popcorn-glory'); const repo = tmp('gs-userdir-'); const at = adapterPaths(p, REPO_ROOT); const to = adapterPaths(p, repo);
  fs.mkdirSync(path.join(repo, p.path), { recursive: true }); for (const f of ['project.godot', 'export_presets.cfg']) fs.copyFileSync(path.join(REPO_ROOT, p.path, f), path.join(repo, p.path, f));
  fs.mkdirSync(path.dirname(to.manifest), { recursive: true }); fs.copyFileSync(at.script, to.script); const m = JSON.parse(fs.readFileSync(at.manifest, 'utf8'));
  const says = (dirs) => { fs.writeFileSync(to.manifest, JSON.stringify({ ...m, user_dirs: dirs })); return staticConformance(p, repo).checks.find((x) => x.id.startsWith('T-ADP-USERDIR')).ok; };
  assert.equal(says(m.user_dirs), true); assert.equal(says(['godot/app_userdata/Popcorn']), false, 'a folder that is not there would be found untouched by every check of it');
});

test('T-CENSUS-HEIRS: what only a base class calls is in the census of the script that makes something of it', () => {
  const dir = tmp('gs-heirs-'); const put = (f, t) => fs.writeFileSync(path.join(dir, f), t);
  put('project.godot', 'config_version=5\n'); put('base.gd', 'class_name Rules\nextends Node\nfunc _process(d: float) -> void:\n\t_tick(d)\nfunc _tick(_d: float) -> void:\n\tpass\n');
  put('mid.gd', 'class_name MidRules\nextends Rules\nfunc _tick(d: float) -> void:\n\tsuper(d)\n'); put('factory.gd', 'extends MidRules\nvar belt := 0.0\nfunc _tick(d: float) -> void:\n\tbelt += d\n'); put('other.gd', 'extends Node\nfunc _tick(_d: float) -> void:\n\tpass\n');
  const at = census(dir).map((x) => x.where); for (const w of ['base.gd:_tick', 'mid.gd:_tick', 'factory.gd:_tick']) assert.ok(at.includes(w), `${w} in ${at}`); assert.ok(!at.includes('other.gd:_tick'), 'a stranger\'s function of the same name is not reached');
});

test('T-EFS-PAUSE: the tree\'s pause is found whatever its argument, and in everything that ships', () => {
  const repo = tmp('gs-pause-'); const put = (f, t) => { fs.mkdirSync(path.dirname(path.join(repo, 'game', f)), { recursive: true }); fs.writeFileSync(path.join(repo, 'game', f), t); };
  put('project.godot', 'config_version=5\n'); put('export_presets.cfg', '[preset.0]\nname="Web"\nplatform="Web"\nexclude_filter="tests/*"\n'); put('main.gd', 'extends Node\nfunc a() -> void:\n\tget_tree().set_pause(not get_tree().is_paused())\nfunc b() -> void:\n\tget_tree().set_pause(_open("menu, open"))\nfunc c() -> void:\n\tget_tree().paused = _open("x")\nfunc own() -> void:\n\tset_pause("menu", true)\n\tclock.set_pause(_why(1, 2), true)\n');
  put('addons/menu/menu.gd', 'extends Node\nfunc open() -> void:\n\tget_tree().paused = true\n'); put('tests/test_a.gd', 'extends SceneTree\nfunc run() -> void:\n\tpaused = false\n');
  const sites = (preset) => { if (preset) put('export_presets.cfg', preset); return efsLint(path.join(repo, 'game'), efsOptions({ quantum: { value: { num: 1, den: 60 } } }, { path: 'game', physics_ticks_per_second: 60 }, repo)).filter((f) => f.rule === 'the game pauses the tree').map((f) => f.site).sort(); };
  assert.deepEqual(sites(), ['addons/menu/menu.gd:open', 'main.gd:a', 'main.gd:b', 'main.gd:c']); assert.deepEqual(sites('[preset.0]\nname="Web"\nplatform="Web"\nexclude_filter=""\n').includes('tests/test_a.gd:run'), true, 'a folder called tests that ships is the game\'s');
});

test('T-IMPORT-AGAIN: what fails in the second import fails', async () => {
  const dir = tmp('gs-import-'); const copy = path.join(dir, 'copy'); const logs = path.join(dir, 'logs'); fs.mkdirSync(copy); fs.mkdirSync(logs); fs.writeFileSync(path.join(copy, 'project.godot'), 'config_version=5\n[gui]\ntheme/custom_font="res://ui.otf"\n');
  const fake = path.join(dir, 'godot'); fs.writeFileSync(fake, `#!/bin/sh\nif [ -e "${dir}/once" ]; then echo "ERROR: Failed loading resource: res://hero.png."; else touch "${dir}/once"; echo "ERROR: Error loading custom project font 'res://ui.otf'"; fi\n`, { mode: 0o755 }); const was = process.env.GODOT; process.env.GODOT = fake;
  try { const run = { id: 'x', dir, logs, env: path.join(dir, 'env') }; const r = await importProject(run, copy, { heavy: false }); assert.equal(r.step, 'import_again'); assert.equal(r.ok, false, JSON.stringify(r)); assert.match(r.first_error, /hero\.png/); assert.match(r.cold_theme, /ui\.otf/); } finally { if (was === undefined) delete process.env.GODOT; else process.env.GODOT = was; }
});

test('T-COMMANDS-REFUSED: commands the registry would refuse fail the conformance', async () => {
  const repo = tmp('gs-refused-'); const put = (f, t) => { fs.mkdirSync(path.dirname(path.join(repo, f)), { recursive: true }); fs.writeFileSync(path.join(repo, f), t); }; const L = path.join(STUDIO_ROOT, 'tests', 'fixtures', 'late'); for (const f of ['main.gd', 'main.tscn', 'project.godot']) put(`late/${f}`, fs.readFileSync(path.join(L, 'game', f)));
  put('gamo-studio/adapters/late/adapter.gd', fs.readFileSync(path.join(L, 'adapter', 'adapter.gd'))); const m = { ...JSON.parse(fs.readFileSync(path.join(L, 'adapter', 'studio.json'), 'utf8')), game: 'late' }; const look = async (commands) => { put('gamo-studio/adapters/late/studio.json', JSON.stringify({ ...m, commands })); const e = await buildRegistry().invoke('adapter.conformance', { project: 'late' }, { repo }); assert.equal(e.ok, true, JSON.stringify(e.error)); return { ok: e.result.ok, check: e.result.checks.find((c) => c.id.startsWith('T-ADP-COMMANDS')), others: e.result.checks.filter((c) => !c.ok && !/T-ADP-COMMANDS/.test(c.id)).map((c) => c.id.split(' ')[0]) }; };
  spawnSync('git', ['-C', repo, 'init', '-q']); const good = await look([]); assert.deepEqual([good.check.ok, good.ok], [true, true], JSON.stringify(good.others)); const bad = await look([{ id: 'hop', level: 'action', side_effect: 'input', summary: 'Hop as far as asked', input: { properties: { far: { type: 'integer' } } }, examples: [{ input: { far: 3 } }] }]); assert.equal(bad.check.ok, false); assert.match(JSON.stringify(bad.check.detail), /unit/i); assert.equal(bad.ok, false, 'and the whole answer says so');
});

test('T-LOOK-FAILS: a checkpoint that was applied and then cannot be looked at is a failure to take back, not a refusal before anything changed', async () => {
  const refused = Object.assign(new Error('snapshot refused: a finger is down'), { code: 'E_UNSUPPORTED' }); const sent = []; const send = async (c) => { sent.push(c); if (c === 'snapshot.take') throw refused; return { state_hash: 'h', tick: '9' }; };
  const r = await applyCheckpoint(send, { persistence: {} }, tmp('gs-look-'), { game: {}, runner: {} }, 'h'); assert.deepEqual(sent, ['snapshot.apply', 'snapshot.take']); assert.equal(r.failure?.code, 'E_CHECK_FAILED'); assert.match(r.failure.message, /cannot be looked at: .*a finger is down/);
});

test('T-LOOK-SLOW: after a rollback that came back whole, a look that is not answered in time says so and breaks nothing; one that is refused breaks the session', async () => {
  const go = async (code) => {
    let looks = 0; let applies = 0; let broken = null; const send = async (c) => { if (c === 'snapshot.take') { if (looks++ === 0) return { state_hash: 'h', tick: '9', game: {}, runner: {} }; throw Object.assign(new Error('no'), { code }); } if (applies++ === 0) throw Object.assign(new Error('bad checkpoint'), { code: 'E_CHECK_FAILED' }); return { state_hash: 'h', tick: '9' }; };
    const port = { manifest: () => ({ persistence: {} }), runDir: () => tmp('gs-slow-'), exclusive: (_sid, fn) => fn(send), breakSession: (_sid, why) => { broken = why; } }; const e = await applyTransactional(port, 's', { header: { state_hash: 'x' }, body: { game: {}, runner: {} } }, true, {}).then(() => null, (x) => x); assert.equal(looks, 2); return [e.details.rolled_back, broken, e.message];
  };
  const slow = await go('E_TIMEOUT'); assert.deepEqual(slow.slice(0, 2), [true, null]); assert.match(slow[2], /rolled back to tick 9 \(not looked at once more/); const refused = await go('E_UNSUPPORTED'); assert.equal(refused[0], false); assert.match(refused[1], /cannot be looked at/);
});

test('T-MOVE-KEY: a finger that moves is another input than a finger that goes down', () => {
  const run = (moved) => ({ inputs: [{ tick: 5, kind: 'touch', pressed: true, index: 0, x: 10, y: 20, ...(moved ? { moved: true } : {}) }], events: [], ticks: [{ tick: 5, hash: 'a' }], end_tick: 5 }); const r = compareRuns(run(false), run(true)); assert.equal(r.equal, false, JSON.stringify(r)); assert.equal(compareRuns(run(true), run(true)).equal, true);
});

test('T-LINE-ORDER: what goes ahead of an advance that waits goes in the order it was sent, and ahead of nothing but advances', async () => {
  const sleep = (ms) => new Promise((ok) => setTimeout(ok, ms)); const sid = 'session-20261223T000000000Z-abcdef'; const gw = new Gateway({ registry: buildRegistry(), home: tmp('gs-line-') });
  const play = async (send) => {
    const done = []; let held = []; let deaf = 0; let ends; const native = { state: 'ready', request: async (cmd, args) => { if (cmd === 'clock.state') { if (deaf-- > 0) throw new Error('reattaching'); return { held: { reasons: held } }; } if (cmd === 'clock.advance') await new Promise((ok) => { ends = ok; }); done.push(args.is); return {}; } };
    gw.sessions.set(sid, { id: sid, chain: Promise.resolve(), queueLength: 0, revision: 0n, state: 'ready', native }); const all = []; const later = { hold: (why = 'paused') => { held = [why]; }, deaf: (n) => { deaf = n; }, end: () => ends() }; await send((cmd, is) => all.push(gw.request(sid, cmd, { is }, { mutation: true })), later, (is) => all.push(gw.exclusive(sid, async () => { done.push(is); }))); await Promise.all(all); assert.equal(gw.sessions.get(sid).queueLength, 0); return done;
  };
  // the second looks 5 ms after the hold begins, the first 130 ms after it: the first is still the first
  assert.deepEqual(await play(async (m, on) => { m('clock.advance', 'advance'); m('input.send', 'press'); await sleep(100); m('input.send', 'release'); await sleep(55); on.hold(); await sleep(1500); on.end(); }), ['press', 'release', 'advance']);
  assert.deepEqual(await play(async (m, on, load) => { m('clock.advance', 'advance'); load('load'); m('env.send', 'focus'); on.hold(); await sleep(900); on.end(); }), ['advance', 'load', 'focus']);
  assert.deepEqual(await play(async (m, on) => { m('clock.advance', 'advance'); m('input.send', 'press'); await sleep(900); on.end(); }), ['advance', 'press']);
  // no answer once (a scene changes): asked again; and the frames of an environment input end by themselves, so nothing goes ahead for them
  assert.deepEqual(await play(async (m, on) => { on.deaf(1); m('clock.advance', 'advance'); m('env.send', 'focus'); on.hold(); await sleep(1500); on.end(); }), ['focus', 'advance']);
  assert.deepEqual(await play(async (m, on) => { m('clock.advance', 'advance'); m('input.send', 'press'); on.hold('environment'); await sleep(900); on.end(); }), ['advance', 'press']);
});

test('T-TS-WHOLE: what a checkpoint holds beside the scene belongs to a dimension of the game\'s matrix', () => {
  for (const id of fs.readdirSync(path.join(STUDIO_ROOT, 'adapters'))) {
    const dir = path.join(STUDIO_ROOT, 'adapters', id, 'timescale'); if (!fs.existsSync(dir)) continue; const suite = JSON.parse(fs.readFileSync(path.join(dir, fs.readdirSync(dir)[0]), 'utf8')); const declared = Object.values(suite.dimensions).flatMap((d) => d.whole ?? []);
    const code = fs.readFileSync(path.join(STUDIO_ROOT, 'adapters', id, 'adapter.gd'), 'utf8'); const body = /^func snapshot\([\s\S]*?(?=^func )/m.exec(code)?.[0] ?? ''; const keys = [...new Set([...body.matchAll(/^\tout\["(\w+)"\] =|^\t+out\["(\w+)"\] =/gm)].map((m) => m[1] ?? m[2]))].filter((k) => !['wall', 'picture'].includes(k));      // compared by nothing (timescale.mjs)
    for (const k of keys) assert.ok(declared.some((w) => w === `game.${k}` || w.startsWith(`game.${k}.`)), `${id}: game.${k} belongs to no dimension of ${suite.id}`);
  }
});
