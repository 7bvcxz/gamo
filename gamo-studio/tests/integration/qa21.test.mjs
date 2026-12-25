// Step 21 (#217) — the quality gate on the reference game through the in-process gateway: discovery and coverage of
// its ten suites; a seeded balance bug fails the applicable gate and passes again once repaired; the five statuses
// kept apart with their own error codes; a report whose artifacts are re-hashed; a rerun beside the first, never over
// it; a comparison; a defect recorded from a failure and moved only as its lifecycle allows; quarantine with an owner
// and an expiry; performance and audio measured from the engine and the mix; the game's own unit script.
// Normative: QA_GATES.md. The game's data and quarantine file are written by two tests and restored after each.
import { tmp } from '../helpers/tmp.mjs';
import { test, after, afterEach } from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import { spawnSync } from 'node:child_process';
import { Gateway } from '../../src/gateway/gateway.mjs';
import { buildRegistry } from '../../src/gateway/compose.mjs';
import { STUDIO_ROOT, REPO_ROOT } from '../../src/core/paths.mjs';

const REF = 'gamo-studio-reference-sandbox';
const DATA = path.join(STUDIO_ROOT, 'reference', 'sandbox', 'data', 'content.json'); const DATA0 = fs.readFileSync(DATA);
const QUAR = path.join(STUDIO_ROOT, 'reference', 'adapter', 'qa', 'quarantine.json'); const QUAR0 = fs.readFileSync(QUAR);
const MAIN = path.join(STUDIO_ROOT, 'reference', 'sandbox', 'scripts', 'main.gd'); const MAIN0 = fs.readFileSync(MAIN);
const PLAYER = path.join(STUDIO_ROOT, 'reference', 'sandbox', 'scripts', 'player.gd'); const PLAYER0 = fs.readFileSync(PLAYER);
const restore = () => { for (const [f, b] of [[DATA, DATA0], [QUAR, QUAR0], [MAIN, MAIN0], [PLAYER, PLAYER0]]) if (Buffer.compare(fs.readFileSync(f), b) !== 0) fs.writeFileSync(f, b); };
const seed = (file, orig, from, to) => { const t = orig.toString(); assert.equal(t.split(from).length, 2, `the seed's anchor is in ${path.basename(file)} once`); fs.writeFileSync(file, t.replace(from, to)); };
const home = tmp('gs-q21-'); const g = new Gateway({ registry: buildRegistry(), home });
after(async () => { restore(); await g.close(); });
afterEach(() => restore());
const ok = (e) => { assert.equal(e.ok, true, JSON.stringify(e.error)?.slice(0, 2000)); return e.result; };
const gateOf = (e) => (e.ok ? e.result : e.error.details);
const qaHome = path.join(home, 'qa', REF);
const ownSuite = (doc) => { fs.mkdirSync(path.join(qaHome, 'suites'), { recursive: true }); fs.writeFileSync(path.join(qaHome, 'suites', `${doc.id}.json`), JSON.stringify(doc)); };
const ownReqs = (ids) => { fs.mkdirSync(qaHome, { recursive: true }); fs.writeFileSync(path.join(qaHome, 'requirements.json'), JSON.stringify({ format: 'gamo-qa-requirements', format_version: 1, requirements: ids.map((id) => ({ id, text: `the probe requirement ${id}` })) })); };
const dropOwn = () => fs.rmSync(path.join(qaHome, 'suites'), { recursive: true, force: true });
const HEAD = spawnSync('git', ['-C', REPO_ROOT, 'rev-parse', 'HEAD'], { encoding: 'utf8' }).stdout.trim();

test('T-QA-DISCOVER: the reference declares ten suites, one per kind, and covers every requirement; a change selects checks with why; a local suite citing an unknown requirement is a problem, and a gate with problems does not run', async () => {
  const d = ok(await g.invoke('qa.discover', { project: REF }));
  assert.deepEqual(d.problems, []);
  assert.deepEqual(Object.entries(d.kinds).filter(([, v]) => v.length !== 1).map(([k]) => k), [], `every kind has exactly one suite: ${JSON.stringify(d.kinds)}`);
  assert.equal(d.coverage.uncovered.length, 0); assert.ok(d.coverage.total >= 14);
  assert.match(d.quarantine_revision, /^[0-9a-f]{64}$/);
  const sel = ok(await g.invoke('qa.discover', { project: REF, change: { paths: ['scripts/player.gd'], kinds: ['code'], risk: 'medium' } })).selection;
  const by = Object.fromEntries(sel.map((s) => [s.key, s]));
  assert.equal(by['functional/dash-cooldown'].selected, true); assert.equal(by['functional/movement'].selected, true); assert.match(by['functional/movement'].why, /touches scripts\/player\.gd/);
  assert.equal(by['release/web-export'].selected, false, 'a gameplay script does not select the export');
  ownReqs(['REQ-PROBE']); ownSuite({ format: 'gamo-qa-suite', format_version: 1, id: 'probe', kind: 'regression', title: 'a local suite', checks: [{ id: 'x', type: 'content', title: 'cites nothing known', requirements: ['REQ-NOWHERE'], always: true, with: {} }] });
  const bad = ok(await g.invoke('qa.discover', { project: REF }));
  assert.ok(bad.problems.some((p) => p.code === 'unknown_requirement' && /REQ-NOWHERE/.test(p.detail)));
  assert.equal((await g.invoke('qa.run', { project: REF, suites: ['unit'] })).error.code, 'E_SCHEMA', 'a gate with a problem does not run');
  dropOwn();
});

// a scenario and a save check of this test's own
const probeScenario = (id, inputs) => { const lib = path.join(home, 'scenarios', REF, 'library'); fs.mkdirSync(lib, { recursive: true }); fs.writeFileSync(path.join(lib, `${id}.json`), JSON.stringify({ format: 'gamo-scenario', format_version: 1, id, title: 'inputs of every kind, for this test', tags: ['probe'], kind: 'play', start: { fresh: true }, session: { mode: 'step', runtime: 'native-headless' }, preconditions: [], fixtures: [], artifacts: { replay: 'on_failure', checkpoint_on_failure: false, screenshot_on_failure: false }, inputs, end: { max_ticks: 90, wall_deadline_ms: 60000, stall_ms: 15000 }, assertions: [{ at: 'end', path: 'tick', op: '>=', value: 0 }] })); };
const probeCheck = async (w) => { ownReqs(['REQ-PROBE']); ownSuite({ format: 'gamo-qa-suite', format_version: 1, id: 'probe', kind: 'save', title: 'a local suite', checks: [{ id: 'held', type: 'save', title: 'a checkpoint in a play with a hold', requirements: ['REQ-PROBE'], always: true, with: w }] }); const r = gateOf(await g.invoke('qa.run', { project: REF, checks: ['probe/held'] })); dropOwn(); return r.results.find((y) => y.key === 'probe/held'); };

test('T-QA-INPUTS: a gate\'s check plays a scenario\'s inputs as they are written: a held key is held, a drawn finger is drawn, an action and a gesture of one tick keep their order; and a check whose inputs are refused leaves no session behind', async () => {
  probeScenario('every-kind', [{ tick: 10, gesture: { device: 'key', key: 'Right' }, kind: 'hold', hold_ticks: 60 }, { tick: 20, gesture: { device: 'mouse', x: 200, y: 200, to: { x: 260, y: 220 } }, kind: 'drag', hold_ticks: 8 }, { tick: 30, gesture: { device: 'key', key: 'F9' }, kind: 'tap' }, { tick: 30, action: 'dash', kind: 'tap' }, { tick: 40, action: 'move_down', kind: 'hold', hold_ticks: 12 }]);
  const x = await probeCheck({ scenario: 'every-kind', checkpoints: [1, 90], until: 100 }); assert.equal(x.status, 'passed', x.reason);
  // the same play sent by hand, one input after the other
  const s = ok(await g.invoke('session.start', { project: REF, runtime: 'native-headless', mode: 'step', include_dirty: true })).session; const send = async (id, i) => ok(await g.invoke(id, { session: s, ...i }));
  await send('input.gesture', { device: 'key', key: 'Right', kind: 'hold', hold_ticks: 60, tick: '10' }); await send('input.gesture', { device: 'mouse', x: 200, y: 200, to: { x: 260, y: 220 }, kind: 'drag', hold_ticks: 8, tick: '20' });
  await send('input.gesture', { device: 'key', key: 'F9', kind: 'tap', tick: '30' }); await send('input.send', { action: 'dash', kind: 'tap', tick: '30' }); await send('input.send', { action: 'move_down', kind: 'hold', hold_ticks: 12, tick: '40' });
  ok(await g.invoke('time.advance', { session: s, ticks: 1 })); ok(await g.invoke('snapshot.save', { session: s, name: 'by-hand', namespace: 'qa-gate' })); ok(await g.invoke('time.advance', { session: s, ticks: 89 })); const want = ok(await g.invoke('state.hash', { session: s })).sha256; ok(await g.invoke('session.stop', { session: s }));
  // a checkpoint at tick 1 holds every input that is still to come: in kind, in place and in order
  const taken = ok(await g.invoke('snapshot.list', { project: REF, namespace: 'qa-gate' })).snapshots.map((y) => y.name).filter((n) => /-held-1$/.test(n)); assert.equal(taken.length, 1, taken.join());
  const d = ok(await g.invoke('snapshot.diff', { project: REF, namespace: 'qa-gate', a: 'by-hand', b: taken[0] })); assert.deepEqual(d.changes, [], 'what the gate sent is what was written'); assert.equal(x.evidence.checkpoints[1].checkpoint_hash, want, 'and it was played');
  const live = async () => ok(await g.invoke('session.list', {})).sessions.filter((y) => !['stopped', 'dead', 'failed', 'crashed'].includes(y.state)).length; const before = await live();
  probeScenario('refused', [{ tick: 5, gesture: { device: 'key', key: 'NoSuchKey' }, kind: 'hold', hold_ticks: 5 }]); const no = await probeCheck({ scenario: 'refused', checkpoints: [30], until: 40 }); assert.notEqual(no.status, 'passed'); assert.match(no.reason, /NoSuchKey/); assert.equal(await live(), before, 'its session is stopped');
});

test('T-QA-MOMENT: a save check that names a moment is failed where the state has another, in its words; a moment without a checkpoint is a problem of the suite', async () => {
  probeScenario('stands', [{ tick: 10, gesture: { device: 'key', key: 'Right' }, kind: 'hold', hold_ticks: 60 }]); const at = (path_, op, value) => ({ scenario: 'stands', checkpoints: [90], until: 100, moments: [{ at: 90, path: path_, op, value }] });
  const yes = await probeCheck(at('level', '==', 1)); assert.equal(yes.status, 'passed', yes.reason); assert.deepEqual(yes.evidence.checkpoints[0].moments, [{ ok: true, path: 'level', op: '==', value: 1, got: 1 }]);
  const no = await probeCheck(at('level', '==', 7)); assert.equal(no.status, 'failed'); assert.match(no.reason, /checkpoint at 90: not the moment it names: level is 1, not == 7$/); const none = await probeCheck(at('levle', '!=', 7)); assert.equal(none.status, 'failed', 'a path that is not there names no moment'); assert.match(none.reason, /levle is null/);
  ownReqs(['REQ-PROBE']); ownSuite({ format: 'gamo-qa-suite', format_version: 1, id: 'probe', kind: 'save', title: 'a local suite', checks: [{ id: 'held', type: 'save', title: 'a moment at no checkpoint', requirements: ['REQ-PROBE'], always: true, with: { ...at('level', '==', 1), checkpoints: [80] } }] }); const d = ok(await g.invoke('qa.discover', { project: REF })); dropOwn(); assert.ok(d.problems.some((p) => p.code === 'moment_without_checkpoint' && /at 90/.test(p.detail)), JSON.stringify(d.problems));
});

test('T-QA-SEEDED-BALANCE: a seeded resource-balance bug (level 1 costs more coins than it has) fails the regression and functional gates with its evidence; the repaired data passes the same checks again', async () => {
  const checks = ['regression/economy', 'functional/completion'];
  const doc = JSON.parse(DATA0); doc.levels[0].exit.price_coins = 4; fs.writeFileSync(DATA, `${JSON.stringify(doc, null, 2)}\n`);
  const bad = await g.invoke('qa.run', { project: REF, checks, label: 'seeded balance bug' });
  assert.equal(bad.error?.code, 'E_CHECK_FAILED'); const r = gateOf(bad);
  assert.deepEqual(r.results.filter((x) => x.selected).map((x) => [x.key, x.status]).sort(), [['functional/completion', 'failed'], ['regression/economy', 'failed']]);
  const eco = r.results.find((x) => x.key === 'regression/economy'); assert.match(eco.reason, /exit-1-payable: 4 <= 3 is false/);
  const comp = r.results.find((x) => x.key === 'functional/completion'); assert.ok(comp.evidence.package, 'the failed scenario left a replay package');
  // expected and actual are the assertion and what the run got (review F2), and the package travels with the run
  assert.ok(comp.evidence.expected.some((a) => a?.event === 'exit' && a.count === 1), JSON.stringify(comp.evidence.expected));
  assert.ok(comp.evidence.actual.some((a) => a?.got === 0 && /exit/.test(a.detail)), JSON.stringify(comp.evidence.actual));
  assert.ok(comp.artifacts.some((a) => a.kind === 'scenario-package') && comp.artifacts.length > 1);
  assert.equal(r.requirements.find((q) => q.id === 'REQ-ECONOMY').status, 'failed');
  restore();
  const good = ok(await g.invoke('qa.run', { project: REF, checks, label: 'repaired' }));
  assert.equal(good.gate.status, 'passed');
  const cmp = ok(await g.invoke('qa.compare', { project: REF, run: good.run, against: r.run })); assert.deepEqual(cmp.fixed.sort(), checks.slice().sort());
});

test('T-QA-SEEDED: timing bugs (the cooldown counted per frame; the dash on the wall clock), a save bug (the level hand-off drops hits) and a sprite-anchor bug (the beacon drawn 3 px off its anchor) each fail the check that covers them; restored, each passes', async () => {
  const one = async (check) => { const e = await g.invoke('qa.run', { project: REF, checks: [check] }); return gateOf(e).results.find((x) => x.key === check); };
  // timing, dynamic: the cooldown also counts down once per drawn frame (frame-rate dependent, no wall-clock read)
  seed(PLAYER, PLAYER0, 'func _draw() -> void:\n', 'func _process(_delta: float) -> void:\n\tif cooldown > 0:\n\t\tcooldown -= 1\n\nfunc _draw() -> void:\n');
  const t = await one('functional/dash-cooldown'); assert.equal(t.status, 'failed', t.reason); assert.ok(t.evidence.package, 'a replay package');
  const tr0 = await one('unit/time-rules'); assert.equal(tr0.status, 'failed', `the new frame-loop site is not in the inventory: ${tr0.reason}`);
  restore(); assert.equal((await one('functional/dash-cooldown')).status, 'passed');
  seed(MAIN, MAIN0, '\t\thits = int(hand["hits"])\n', '');
  const s = await one('save/level-carry'); assert.equal(s.status, 'failed', s.reason); assert.match(s.reason, /hits 1 → 0/);
  restore(); assert.equal((await one('save/level-carry')).status, 'passed');
  seed(MAIN, MAIN0, '\t\tbeacon.offset = -Vector2(ax, beacon_anchor.y)\n', '\t\tbeacon.offset = -Vector2(ax, beacon_anchor.y - 3.0)\n');
  const v = await one('visual/landmark-observed'); assert.equal(v.status, 'failed', v.reason); assert.equal(v.evidence.placement_ok, false); assert.ok(v.evidence.actual.every((f) => f.residual >= 2.9));
  restore(); assert.equal((await one('visual/landmark-observed')).status, 'passed');
  // the static rules: the wall-clock dash fails the conformance check (and the sessions it would need are refused as ineligible)
  seed(PLAYER, PLAYER0, '\t\tif Input.is_action_just_pressed("dash") and cooldown == 0:\n', '\t\tif Input.is_action_just_pressed("dash") and Time.get_ticks_msec() > 0 and cooldown == 0:\n');
  const tr = await one('unit/time-rules'); assert.equal(tr.status, 'failed', tr.reason); assert.match(tr.reason, /eligible for engine-fixed-step/);
  restore(); assert.equal((await one('unit/time-rules')).status, 'passed');
  // audio: the dash sound 150 ms late (a timer in process time): its onset is outside its window
  seed(MAIN, MAIN0, '\tsfx_played += 1\n\tsfx.play()\n', '\tsfx_played += 1\n\tif sound == "dash":\n\t\tget_tree().create_timer(0.15, false).timeout.connect(sfx.play)\n\telse:\n\t\tsfx.play()\n');
  const au = await one('audio/sfx'); assert.equal(au.status, 'failed', au.reason); assert.match(au.reason, /onset_window/);
  restore();
});

test('T-QA-STATUSES: passed, failed, blocked, unsupported and not-run counted apart, each gate status with its own error; optional and unselected checks never decide; a report re-hashed; a rerun beside the first; defects move only as their lifecycle allows', async () => {
  ownReqs(['REQ-PROBE']);
  const c = (id, extra) => ({ id, title: `probe ${id}`, requirements: ['REQ-PROBE'], always: true, ...extra });
  ownSuite({ format: 'gamo-qa-suite', format_version: 1, id: 'probe', kind: 'regression', title: 'statuses on purpose', checks: [
    c('holds', { type: 'content', with: { validate: false, invariants: [{ id: 'one', left: { value: 1 }, op: '==', right: { value: 1 } }] } }),
    c('breaks', { type: 'content', with: { validate: false, invariants: [{ id: 'cooldown-15', left: { get: 'player.dash_cooldown_ticks' }, op: '==', right: { value: 15 } }] } }),
    c('writes', { type: 'command', with: { command: 'content.apply', input: {} } }),
    c('headless-pixels', { type: 'animation', with: { clip: 'probe-beacon', check: 'observe', node: 'Beacon', ticks: 5, define: { kind: 'idle', facing: 'right', facing_source: 'a symmetric landmark', atlas: 'gamo-studio/reference/sandbox/assets/beacon.png', frames: [{ rect: [0, 0, 12, 12], anchor: [6, 6], duration_ticks: 15 }, { rect: [12, 0, 12, 12], anchor: [6, 6], duration_ticks: 15 }], spec: { anchor_tolerance: 0, bob: 0, height_tolerance: 1 } } } }),
    c('optional', { type: 'content', required: false, with: { validate: false, invariants: [{ id: 'never', left: { value: 1 }, op: '==', right: { value: 2 } }] } }),
    { id: 'elsewhere', type: 'content', title: 'selected only by a path no change here touches', requirements: ['REQ-PROBE'], paths: ['nowhere/**'], with: { validate: true } },
  ] });
  const change = { paths: ['data/content.json'], kinds: ['data'], risk: 'low' };
  const first = await g.invoke('qa.run', { project: REF, suites: ['probe'], change });
  assert.equal(first.error.code, 'E_CHECK_FAILED'); const r = gateOf(first);
  assert.deepEqual(r.gate.counts, { passed: 1, failed: 2, blocked: 1, 'not-run': 0, unsupported: 1 }); assert.equal(r.gate.not_selected, 1);
  const st = Object.fromEntries(r.results.map((x) => [x.check, x.status]));
  assert.deepEqual(st, { holds: 'passed', breaks: 'failed', writes: 'blocked', 'headless-pixels': 'unsupported', optional: 'failed', elsewhere: 'not-run' });
  assert.match(r.results.find((x) => x.check === 'writes').reason, /may only run read commands/, 'refused before it runs, not by the command');
  assert.ok(!r.gate.why.some((w) => /optional/.test(w)), 'an optional failure does not decide');
  // each gate status has its own error: blocked, unsupported, and a pass
  assert.equal((await g.invoke('qa.run', { project: REF, checks: ['probe/holds', 'probe/writes'] })).error.code, 'E_RUNTIME');
  assert.equal((await g.invoke('qa.run', { project: REF, checks: ['probe/holds', 'probe/headless-pixels'] })).error.code, 'E_UNSUPPORTED');
  assert.equal(ok(await g.invoke('qa.run', { project: REF, checks: ['probe/holds', 'probe/optional'] })).gate.status, 'passed');
  // the report and its artifacts, re-hashed; a changed artifact is named
  const rep = ok(await g.invoke('qa.report', { project: REF, run: r.run, verify: true })); assert.equal(rep.verified.ok, true); assert.ok(rep.verified.artifacts >= 3);
  const art = rep.report.results.find((x) => x.check === 'breaks').artifacts[0]; const f = path.join(qaHome, 'runs', r.run, art.path); fs.chmodSync(f, 0o644); fs.appendFileSync(f, ' ');
  assert.deepEqual(ok(await g.invoke('qa.report', { project: REF, run: r.run, verify: true })).verified.problems.map((p) => p.problem), ['changed']);
  fs.unlinkSync(f); assert.deepEqual(ok(await g.invoke('qa.report', { project: REF, run: r.run, verify: true })).verified.problems.map((p) => p.problem), ['missing']);
  // the report itself is sealed (review F3): a copy, an edit, or one the journal never saw is refused wherever it is read
  const runs = path.join(qaHome, 'runs'); const forged = 'qa-20000101t000001-abcdef'; fs.mkdirSync(path.join(runs, forged));
  const body = JSON.parse(fs.readFileSync(path.join(runs, r.run, 'report.json'), 'utf8')); fs.writeFileSync(path.join(runs, forged, 'report.json'), JSON.stringify({ ...body, run: forged }));
  assert.equal((await g.invoke('qa.report', { project: REF, run: forged })).error.code, 'E_CHECK_FAILED', 'a report qa.run did not seal');
  const own = path.join(runs, r.run, 'report.json'); const orig = fs.readFileSync(own); fs.chmodSync(own, 0o644);
  fs.writeFileSync(own, JSON.stringify({ ...JSON.parse(orig), gate: { ...JSON.parse(orig).gate, status: 'passed' } }));
  assert.equal((await g.invoke('qa.report', { project: REF, run: r.run })).error.code, 'E_CHECK_FAILED', 'an edited report'); fs.writeFileSync(own, orig);
  assert.equal(ok(await g.invoke('qa.report', { project: REF, run: r.run })).report.run, r.run, 'restored, it reads again');
  // a rerun runs what did not pass, as a new run that names the first; the first keeps its verdict
  const again = gateOf(await g.invoke('qa.run', { project: REF, suites: ['probe'], change, rerun_of: r.run }));
  assert.equal(again.rerun_of, r.run); assert.deepEqual(again.results.filter((x) => x.selected).map((x) => x.check).sort(), ['breaks', 'headless-pixels', 'optional', 'writes']);
  assert.equal(ok(await g.invoke('qa.report', { project: REF, run: r.run })).report.gate.status, 'failed', 'the first run is not overwritten');
  // a defect from the failure: the build, run and evidence come from the run
  const who = { kind: 'agent', id: 'qa-21' }; const builder = { kind: 'agent', id: 'builder-21' };
  assert.equal((await g.invoke('qa.defect.create', { project: REF, run: r.run, check: 'probe/writes', title: 'a blocked check', severity: 'major', by: who })).error.code, 'E_SCHEMA', 'a blocked check is not a product defect');
  const d = ok(await g.invoke('qa.defect.create', { project: REF, run: r.run, check: 'probe/breaks', title: 'the cooldown is not 15', severity: 'minor', by: who })).defect;
  assert.equal(d.found.build.commit, HEAD); assert.equal(d.found.run, r.run); assert.match(d.found.reason, /cooldown-15/); assert.ok(d.expected.length && d.actual.length);
  assert.equal((await g.invoke('qa.defect.update', { project: REF, defect: d.id, status: 'fixed', by: builder, fix_commit: HEAD.slice(0, 8) })).error.code, 'E_SCHEMA', 'no root cause');
  ok(await g.invoke('qa.defect.update', { project: REF, defect: d.id, status: 'fixed', by: builder, root_cause: 'the probe asks for a value the data never had', fix_commit: HEAD.slice(0, 8) }));
  const same = await g.invoke('qa.defect.update', { project: REF, defect: d.id, status: 'verified', by: who, regression: { check: 'probe/breaks', failing_run: r.run, passing_run: r.run } });
  assert.equal(same.error.code, 'E_SCHEMA'); assert.ok(same.error.details.problems.some((p) => p.code === 'regression_not_passing'));
  assert.equal((await g.invoke('qa.defect.update', { project: REF, defect: d.id, status: 'verified', by: builder, regression: { check: 'probe/breaks', failing_run: r.run, passing_run: r.run } })).error.code, 'E_PERMISSION', 'the fixer does not verify');
  assert.deepEqual(ok(await g.invoke('qa.defect.list', { project: REF, open: true })).defects.map((x) => [x.id, x.status]), [[d.id, 'fixed']]);
  dropOwn();
});

test('T-QA-QUARANTINE: a quarantine needs the revision read, an owner, a reason and an expiry within 30 days; a quarantined failure is reported and does not decide the gate; cleared, it decides again', async () => {
  ownReqs(['REQ-PROBE']);
  ownSuite({ format: 'gamo-qa-suite', format_version: 1, id: 'probe', kind: 'regression', title: 'a flaky stand-in', checks: [
    { id: 'flaky', type: 'content', title: 'fails on purpose', requirements: ['REQ-PROBE'], always: true, with: { validate: false, invariants: [{ id: 'never', left: { value: 1 }, op: '==', right: { value: 2 } }] } },
    { id: 'fine', type: 'content', title: 'passes', requirements: ['REQ-PROBE'], always: true, with: { validate: false, invariants: [{ id: 'yes', left: { value: 1 }, op: '==', right: { value: 1 } }] } }] });
  const AUTHOR = { ceiling: ['read', 'capture', 'input', 'control', 'authoring'] };
  const rev = ok(await g.invoke('qa.discover', { project: REF })).quarantine_revision;
  const soon = new Date(Date.now() + 7 * 86400000).toISOString().slice(0, 10); const far = new Date(Date.now() + 60 * 86400000).toISOString().slice(0, 10);
  const q = (extra) => g.invoke('qa.quarantine.set', { project: REF, check: 'probe/flaky', owner: 'technical-director', reason: 'stands in for a check that fails under load', expires: soon, expected_revision: rev, ...extra }, AUTHOR);
  assert.equal((await q({ expected_revision: 'a'.repeat(64) })).error.code, 'E_REVISION');
  assert.equal((await q({ expires: far })).error.code, 'E_SCHEMA');
  assert.equal((await g.invoke('qa.quarantine.set', { project: REF, check: 'probe/flaky', owner: 'td', reason: 'x', expires: soon, expected_revision: rev }, AUTHOR)).error.code, 'E_SCHEMA', 'a reason of ten characters or more');
  assert.equal(ok(await g.invoke('qa.quarantine.set', { project: REF, check: 'probe/flaky', owner: 'technical-director', reason: 'stands in for a check that fails under load', expires: soon, expected_revision: rev }, { ...AUTHOR, dryRun: true })).dry_run, true);
  assert.equal(fs.readFileSync(QUAR, 'utf8'), QUAR0.toString(), 'a dry run writes nothing');
  ok(await q({}));
  const r = ok(await g.invoke('qa.run', { project: REF, suites: ['probe'] }));
  assert.equal(r.gate.status, 'passed'); assert.deepEqual(r.gate.quarantined.map((x) => x.key), ['probe/flaky']); assert.equal(r.results.find((x) => x.check === 'flaky').status, 'failed', 'still run and reported as it was');
  const rev2 = ok(await g.invoke('qa.discover', { project: REF })).quarantine_revision;
  ok(await g.invoke('qa.quarantine.clear', { project: REF, check: 'probe/flaky', expected_revision: rev2 }, AUTHOR));
  assert.equal((await g.invoke('qa.run', { project: REF, suites: ['probe'] })).error.code, 'E_CHECK_FAILED', 'cleared, it decides again');
  dropOwn();
});

// Step 29: the check gave a script 120 frames, and Godot ends a script at its frame limit with exit 0, so what it would have found later passed.
test('T-QA-SCRIPT-END: a test script is judged when it ends itself: one that fails in its 300th frame fails, one that never ends is blocked by its timeout, never passed; one that dies of a script error has failed, soon and by name', async () => {
  ownReqs(['REQ-PROBE']); const dir = path.join(REPO_ROOT, 'gamo-studio', 'reference', 'sandbox', 'tests'); const files = { zz_late_fail: '\tfor i in 300:\n\t\tawait process_frame\n\tprint("FAIL found in frame 300")\n\tquit(1)\n', zz_never_ends: '\tpass\n', zz_dies: '\tvar nobody: Node = null\n\tnobody.get_child_count()\n\tquit(0)\n' };
  try {
    for (const [n, body] of Object.entries(files)) fs.writeFileSync(path.join(dir, `${n}.gd`), `extends SceneTree\nfunc _initialize() -> void:\n\tcall_deferred("_run")\nfunc _run() -> void:\n${body}`);
    ownSuite({ format: 'gamo-qa-suite', format_version: 1, id: 'ends', kind: 'unit', title: 'how a script ends', checks: Object.keys(files).map((n) => ({ id: n.replaceAll('_', '-'), type: 'godot-script', title: `the script ${n}`, requirements: ['REQ-PROBE'], always: true, timeout_s: n === 'zz_never_ends' ? 25 : 300, with: { script: `res://tests/${n}.gd` } })) });
    const by = Object.fromEntries(gateOf(await g.invoke('qa.run', { project: REF, suites: ['ends'] })).results.map((x) => [x.check, x]));
    assert.equal(by['zz-late-fail'].status, 'failed', JSON.stringify(by['zz-late-fail'].evidence)); assert.match(by['zz-late-fail'].reason, /exit 1/);
    assert.equal(by['zz-never-ends'].status, 'blocked', by['zz-never-ends'].reason); assert.match(by['zz-never-ends'].reason, /timeout/);
    const dead = by['zz-dies']; assert.equal(dead.status, 'failed', dead.reason); assert.match(dead.reason, /did not end itself.*SCRIPT ERROR/s); assert.ok(dead.evidence.wall_ms < 120000, `ended after ${dead.evidence.wall_ms} ms of its 300 s`);
  } finally { for (const n of Object.keys(files)) for (const x of ['.gd', '.gd.uid']) fs.rmSync(path.join(dir, n + x), { force: true }); dropOwn(); }
});

test('T-QA-PERF-AUDIO-SCRIPT: frame times, CPU, memory, nodes and draw calls from the rendered engine; a load above the bound blocks instead of judging; a baseline compared on the same host; the mix\'s sounds at their ticks; the game\'s own unit script, and a missing one failing', async () => {
  ownReqs(['REQ-PROBE']);
  const perf = (id, extra = {}) => ({ id, type: 'perf', title: `perf ${id}`, requirements: ['REQ-PROBE'], always: true, timeout_s: 600,
    with: { scenario: 'equivalence-route', ticks: 120, warmup_ticks: 20, soak_ticks: 300, runtime: 'native-rendered', viewport: '640x360', budgets: { frame_ms_p95: 200, rss_mb_max: 4096, nodes_max: 1000, soak_node_growth_max: 50 }, ...extra } });
  ownSuite({ format: 'gamo-qa-suite', format_version: 1, id: 'measure', kind: 'performance', title: 'short measurements', checks: [
    perf('frames'), perf('crowded', { load_bound: 0.5 }),
    { id: 'sounds', type: 'audio', title: 'coins and dashes across the level change (its banner holds the clock: only the measured clock finds the later sounds)', requirements: ['REQ-PROBE'], always: true, timeout_s: 300, with: { scenario: 'equivalence-route', ticks: 620, sounds: { coin: { trigger: 'coin', hz: 880, seconds: 0.06 }, dash: { trigger: 'dash', hz: 880, seconds: 0.06 } }, max_polyphony: 4, onset_tolerance_ms: 130, max_latency_ms: 130 } },
    { id: 'unit', type: 'godot-script', title: 'the game\'s unit test', requirements: ['REQ-PROBE'], always: true, timeout_s: 600, with: { script: 'res://tests/unit_rules.gd' } },
    { id: 'no-script', type: 'godot-script', title: 'a script that does not exist', requirements: ['REQ-PROBE'], always: true, timeout_s: 600, with: { script: 'res://tests/nowhere.gd' } }] });
  const e = await g.invoke('qa.run', { project: REF, suites: ['measure'] }); const r = gateOf(e);
  const by = Object.fromEntries(r.results.map((x) => [x.check, x]));
  assert.equal(by.frames.status, 'passed', by.frames.reason); const m = by.frames.metrics;
  for (const k of ['frame_ms_p50', 'frame_ms_p95', 'frame_ms_p99', 'fps_p50', 'cpu_cores', 'rss_mb_peak', 'nodes_max', 'startup_ms']) assert.ok(Number.isFinite(m[k]), `${k}: ${m[k]}`);
  assert.ok(m.frames >= 100, `${m.frames} frames`); assert.ok(m.draw_calls_p95 > 0, 'a rendered run counts draw calls'); assert.ok(m.soak && Number.isFinite(m.soak.node_growth));
  assert.equal(by.crowded.status, os.loadavg()[0] > 0.5 ? 'blocked' : 'passed', by.crowded.reason);
  assert.equal(by.sounds.status, 'passed', by.sounds.reason); assert.ok(by.sounds.evidence.checks.every((x) => x.ok)); assert.equal(by.sounds.evidence.subjective.status, 'not-run');
  assert.ok(by.sounds.artifacts.some((a) => a.kind === 'audio' && /\.wav$/.test(a.path)));
  assert.equal(by.unit.status, 'passed', by.unit.reason); assert.equal(by['no-script'].status, 'failed');
  // the baseline: set from this run, compared on the same host
  ok(await g.invoke('qa.baseline.set', { project: REF, run: r.run, checks: ['measure/frames'] }));
  const cmp = ok(await g.invoke('qa.compare', { project: REF, run: r.run, against: 'baseline' }));
  assert.equal(cmp.perf[0].comparable, true); assert.deepEqual(cmp.perf[0].regressions, [], 'a run is no regression of itself');
  dropOwn();
});
