// Step 18 (#214) acceptance — the scenario lab on the reference game: the CLI alone runs the reference scenarios,
// repeatably; every run says what it was (headless, natural, accelerated, fixture-assisted, synthetic) and fixture
// help is never counted as earned (also when it came in through a start checkpoint); a wall deadline and a stall
// watchdog end a run; a regression injected into the game's data fails the completion scenario, its package's
// replay reproduces the failure, and after the fix the same replay no longer does. Normative: SCENARIOS.md.
import { tmp } from '../helpers/tmp.mjs';
import { test, after, afterEach } from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import path from 'node:path';
import { spawnSync } from 'node:child_process';
import { Gateway } from '../../src/gateway/gateway.mjs';
import { buildRegistry } from '../../src/gateway/compose.mjs';
import { STUDIO_ROOT } from '../../src/core/paths.mjs';

const REF = 'gamo-studio-reference-sandbox';
const FIX = { ceiling: ['read', 'capture', 'input', 'control', 'fixture'] }; const AUTH = { ceiling: ['read', 'capture', 'input', 'control', 'authoring'] };
const DATA = path.join(STUDIO_ROOT, 'reference', 'sandbox', 'data', 'content.json'); const ORIGINAL = fs.readFileSync(DATA);
const restore = () => { if (Buffer.compare(fs.readFileSync(DATA), ORIGINAL) !== 0) fs.writeFileSync(DATA, ORIGINAL); };
const home = tmp('gs-s18-'); const g = new Gateway({ registry: buildRegistry(), home });
after(async () => { restore(); await g.close(); });
afterEach(() => restore());
const ok = (e) => { assert.equal(e.ok, true, JSON.stringify(e.error)); return e.result; };
const err = (e, code) => { assert.equal(e.ok, false, 'expected a refusal'); assert.equal(e.error.code, code, JSON.stringify(e.error)); return e.error; };
const CLI = path.join(STUDIO_ROOT, 'bin', 'gstudio'); const env = { ...process.env, GAMO_STUDIO_HOME: home };
const cli = (args) => JSON.parse(spawnSync(process.execPath, [CLI, ...args, '--ndjson', '--no-log'], { encoding: 'utf8', env, timeout: 600000 }).stdout.trim().split('\n').at(-1));
const library = path.join(home, 'scenarios', REF, 'library');
const own = (doc) => { fs.mkdirSync(library, { recursive: true }); fs.writeFileSync(path.join(library, `${doc.id}.json`), JSON.stringify(doc)); return doc.id; };
const ref = (id) => JSON.parse(fs.readFileSync(path.join(STUDIO_ROOT, 'reference', 'adapter', 'scenarios', `${id}.json`), 'utf8'));

test('T-SCN-CLI: the CLI alone lists the library and runs the reference scenarios — completion twice, the same end, tick and state hash; a fixture scenario needs --allow fixture and is labelled fixture-assisted, never earned', () => {
  assert.equal(cli(['daemon.start']).ok, true, 'sessions live in the gateway daemon');
  try {
  const l = cli(['scenario.list', '--project', REF]); assert.equal(l.ok, true, JSON.stringify(l.error));
  assert.deepEqual(l.result.scenarios.map((s) => s.id).sort(), ['automation-stress', 'completion', 'content-valid', 'full-inventory', 'last-item', 'locked-gate', 'movement-collision', 'rare-reward', 'rare-reward-forced', 'save-mid-action']);
  const c = cli(['scenario.run', '--project', REF, '--id', 'completion', '--json', JSON.stringify({ repeat: 2 })]); assert.equal(c.ok, true, JSON.stringify(c.error));
  assert.deepEqual([c.result.pass, c.result.repeatable, c.result.runs[0].end.tick, c.result.runs[0].provenance.label, c.result.runs[0].provenance.earned], [true, true, '338', 'headless-simulation', true]);
  const denied = cli(['scenario.run', '--project', REF, '--id', 'full-inventory']); assert.equal(denied.ok, false); assert.equal(denied.error.code, 'E_PERMISSION', 'a fixture runs only in a fixture session, asked for');
  const f = cli(['scenario.run', '--project', REF, '--id', 'full-inventory', '--allow', 'fixture']); assert.equal(f.ok, true, JSON.stringify(f.error));
  assert.deepEqual([f.result.pass, f.result.runs[0].provenance.label, f.result.runs[0].provenance.earned], [true, 'fixture-assisted', false]);
  const r = cli(['scenario.report', '--project', REF, '--json', JSON.stringify({ scenario: 'completion' })]); assert.equal(r.result.reports.length, 2);
  } finally { spawnSync(process.execPath, [CLI, 'daemon.stop', '--no-log'], { env }); }
});

test('T-SCN-LIBRARY: every reference scenario passes with its label — the same sparkle earned at tick 360 in natural play and only forced at 60 with a fixture; a synthetic check is synthetic; rendered at 1x the run is natural, at 20x accelerated, and the verdict and state are the same', async () => {
  const runs = {};
  for (const id of ['movement-collision', 'last-item', 'full-inventory', 'rare-reward', 'rare-reward-forced', 'save-mid-action', 'locked-gate', 'automation-stress', 'completion', 'content-valid']) {
    const r = ok(await g.invoke('scenario.run', { project: REF, id }, FIX)).runs[0]; runs[id] = r;
    assert.equal(r.pass, true, `${id}: ${JSON.stringify(r.assertions.filter((a) => !a.ok).map((a) => a.detail))} ${JSON.stringify(r.end)}`);
  }
  const labels = Object.fromEntries(Object.entries(runs).map(([k, r]) => [k, [r.provenance.label, r.provenance.earned]]));
  assert.deepEqual(labels, { 'movement-collision': ['headless-simulation', true], 'last-item': ['headless-simulation', true], 'full-inventory': ['fixture-assisted', false], 'rare-reward': ['headless-simulation', true],
    'rare-reward-forced': ['fixture-assisted', false], 'save-mid-action': ['headless-simulation', true], 'locked-gate': ['headless-simulation', true], 'automation-stress': ['headless-simulation', true], completion: ['headless-simulation', true], 'content-valid': ['synthetic-unit', false] });
  const nat = ok(await g.invoke('scenario.run', { project: REF, id: 'movement-collision', runtime: 'native-rendered', mode: 'engine-fixed-step', speed: '1' })).runs[0];
  const acc = ok(await g.invoke('scenario.run', { project: REF, id: 'movement-collision', runtime: 'native-rendered', mode: 'engine-fixed-step', speed: '20' })).runs[0];
  // stepped while rendered: the label comes from the clock as it ran (stepped), never from a declaration
  const stp = ok(await g.invoke('scenario.run', { project: REF, id: 'movement-collision', runtime: 'native-rendered', mode: 'step' })).runs[0];
  assert.deepEqual([nat.provenance.label, acc.provenance.label, stp.provenance.label], ['natural', 'accelerated-natural', 'accelerated-natural']);
  assert.match(stp.provenance.reasons.join(' '), /stepped/); assert.equal(stp.state_hash, runs['movement-collision'].state_hash);
  assert.deepEqual([nat.pass, nat.state_hash], [acc.pass, runs['movement-collision'].state_hash], 'the same game at 1x, at 20x and stepped');
});

test('T-SCN-TAINT: a start checkpoint saved while a fixture control was on makes the run fixture-assisted even with no fixture of its own; a failed precondition stops before anything runs; scenario.load gives the start to step by hand', async () => {
  const sid = ok(await g.invoke('session.start', { project: REF, mode: 'step', include_dirty: true, fixture_env: { GAMO_STUDIO_TEST_HOOKS: '1' } }, FIX)).session;
  ok(await g.invoke('control.seed', { session: sid, rule: 'coins', on: true, value: 2 }, FIX)); ok(await g.invoke('time.advance', { session: sid, ticks: 3 }));
  const s = ok(await g.invoke('snapshot.save', { session: sid, name: 'two-coins', overwrite: true })); ok(await g.invoke('session.stop', { session: sid }));
  const doc = JSON.parse(fs.readFileSync(path.join(home, 'snapshots', REF, 'qa', 'two-coins.snap.json'), 'utf8')); assert.deepEqual(doc.header.fixture_controls, ['coins']);
  const id = own({ ...ref('movement-collision'), id: 'from-two-coins', title: 'Walk into the block from a checkpoint that carried two fixture coins', start: { checkpoint: { name: 'two-coins' } }, preconditions: [{ path: 'coins', op: '==', value: 2 }], inputs: [{ tick: 4, action: 'move_right', kind: 'hold', hold_ticks: 120 }], end: { max_ticks: 130, wall_deadline_ms: 60000, stall_ms: 15000 }, assertions: [{ at: 'end', path: 'coins', op: '==', value: 2 }] });
  const r = ok(await g.invoke('scenario.run', { project: REF, id }, FIX)).runs[0];
  assert.deepEqual([r.pass, r.provenance.label, r.provenance.earned], [true, 'fixture-assisted', false]); assert.match(r.provenance.reasons.join(' '), /start checkpoint carried fixture controls: coins/); void s;
  own({ ...ref('completion'), id: 'wrong-start', title: 'A precondition that does not hold at the start', preconditions: [{ path: 'coins', op: '==', value: 5 }] });
  assert.match(err(await g.invoke('scenario.run', { project: REF, id: 'wrong-start' }), 'E_CHECK_FAILED').message, /precondition/);
  const l = ok(await g.invoke('scenario.load', { project: REF, id: 'locked-gate' }));
  assert.equal(Number(ok(await g.invoke('time.state', { session: l.session })).tick), 0, 'at the start, nothing run');
  ok(await g.invoke('time.advance', { session: l.session, ticks: 300 })); assert.ok(ok(await g.invoke('state.get', { session: l.session, select: 'player.x' })).state.value >= 585, 'its inputs scheduled');
  ok(await g.invoke('session.stop', { session: l.session }));
});

test('T-SCN-DEADLINE: a run that outlasts its wall deadline, and one in which no tick runs for its stall bound, end with that reason and fail', async () => {
  own({ ...ref('movement-collision'), id: 'too-long', title: 'A million ticks in one second of wall time', inputs: [], end: { max_ticks: 1000000, wall_deadline_ms: 1000, stall_ms: 60000 }, assertions: [{ at: 'end', path: 'level', op: '==', value: 1 }] });
  const d = ok(await g.invoke('scenario.run', { project: REF, id: 'too-long' })).runs[0]; assert.deepEqual([d.pass, d.end.reason], [false, 'deadline']);
  own({ ...ref('movement-collision'), id: 'stalls', title: 'A clock at a thousandth of real time: no tick for two seconds', session: { mode: 'engine-fixed-step', speed: '1/1000', runtime: 'native-headless' }, inputs: [], end: { max_ticks: 100, wall_deadline_ms: 60000, stall_ms: 2000 }, assertions: [{ at: 'end', path: 'level', op: '==', value: 1 }] });
  const st = ok(await g.invoke('scenario.run', { project: REF, id: 'stalls' })).runs[0]; assert.deepEqual([st.pass, st.end.reason], [false, 'stalled']);
});

test('T-SCN-REGRESSION: a regression injected into the game (the exit costs 4 coins) fails the completion scenario; its package (replay, start, failure checkpoint) reproduces the failure tick for tick; after the fix the scenario passes and the old replay diverges where the exit now opens', async () => {
  try {
    const rev = ok(await g.invoke('content.get', { project: REF })).revision;
    const tx = ok(await g.invoke('content.apply', { project: REF, changes: [{ path: '/levels/0/exit/price_coins', value: 4 }], expected_revision: rev, reason: 'an injected regression' }, AUTH));
    const bad = ok(await g.invoke('scenario.run', { project: REF, id: 'completion' })).runs[0];
    assert.deepEqual([bad.pass, bad.end.reason], [false, 'max_ticks']); assert.ok(bad.assertions.some((a) => !a.ok && a.assertion.event === 'exit'));
    const pkg = path.join(home, bad.package); const man = JSON.parse(fs.readFileSync(path.join(pkg, 'package.json'), 'utf8'));
    // the failure checkpoint is kept, or the reason it could not be taken (here: the player stands in the exit, an area contact a checkpoint refuses)
    assert.ok(man.files.replay && man.files.report && (man.files.failure || man.files.failure_refused), `the package keeps the replay, the report and the failure checkpoint or why not: ${JSON.stringify(man.files)}`);
    // the package alone is the source: the home's own run record is moved away while it reproduces
    const runRec = path.join(home, 'scenarios', REF, 'runs', `${bad.run}.json`); fs.renameSync(runRec, `${runRec}.away`);
    const rep = ok(await g.invoke('scenario.reproduce', { project: REF, run: bad.run }));
    fs.renameSync(`${runRec}.away`, runRec);
    assert.deepEqual([rep.reproduced, rep.equal], [true, true], 'the failure reproduced from the package');
    // the same verdict from a different play is not a reproduction: the player one pixel a second faster, the exit still at 4
    const tx2 = ok(await g.invoke('content.apply', { project: REF, changes: [{ path: '/player/speed_px_s', value: 181 }], expected_revision: tx.new_revision, reason: 'a second change, the verdict unchanged' }, AUTH));
    const other = ok(await g.invoke('scenario.reproduce', { project: REF, run: bad.run }));
    assert.deepEqual(other.assertions.map((a) => a.ok), other.recorded.map((c) => c.ok), 'the same verdict as recorded');
    assert.deepEqual([other.reproduced, other.equal], [false, false], 'a different play with the same verdict is not the failure reproduced');
    assert.ok(Number(other.first_divergence?.tick) <= 3, `it diverges where the player first moves: ${JSON.stringify(other.first_divergence)}`);
    const rv2 = ok(await g.invoke('content.revert', { project: REF, transaction: tx2.transaction, expected_revision: tx2.new_revision }, AUTH));
    ok(await g.invoke('content.revert', { project: REF, transaction: tx.transaction, expected_revision: rv2.new_revision }, AUTH));
    assert.equal(ok(await g.invoke('scenario.run', { project: REF, id: 'completion' })).runs[0].pass, true, 'fixed');
    const after2 = ok(await g.invoke('scenario.reproduce', { project: REF, run: bad.run }));
    assert.equal(after2.reproduced, false, 'the old failure no longer happens'); assert.equal(after2.equal, false);
    assert.ok(Number(after2.first_divergence?.tick) >= 330 && Number(after2.first_divergence?.tick) <= 340, `the replay diverges where the exit opens now: ${JSON.stringify(after2.first_divergence)}`);
  } finally { restore(); }
});
