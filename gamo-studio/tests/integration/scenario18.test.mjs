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
import crypto from 'node:crypto';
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
  assert.deepEqual(l.result.scenarios.map((s) => s.id).sort(), ['automation-stress', 'completion', 'content-valid', 'dash-cooldown-exact', 'equivalence-route', 'full-inventory', 'last-item', 'locked-gate', 'movement-collision', 'rare-reward', 'rare-reward-forced', 'save-mid-action']);
  const c = cli(['scenario.run', '--project', REF, '--id', 'completion', '--json', JSON.stringify({ repeat: 2 })]); assert.equal(c.ok, true, JSON.stringify(c.error));
  assert.deepEqual([c.result.pass, c.result.repeatable, c.result.runs[0].end.tick, c.result.runs[0].provenance.label, c.result.runs[0].provenance.earned], [true, true, '338', 'headless-simulation', true]);
  const denied = cli(['scenario.run', '--project', REF, '--id', 'full-inventory']); assert.equal(denied.ok, false); assert.equal(denied.error.code, 'E_PERMISSION', 'a fixture runs only in a fixture session, asked for');
  const f = cli(['scenario.run', '--project', REF, '--id', 'full-inventory', '--allow', 'fixture']); assert.equal(f.ok, true, JSON.stringify(f.error));
  assert.deepEqual([f.result.pass, f.result.runs[0].provenance.label, f.result.runs[0].provenance.earned], [true, 'fixture-assisted', false]);
  const r = cli(['scenario.report', '--project', REF, '--json', JSON.stringify({ scenario: 'completion' })]); assert.equal(r.result.reports.length, 2);
  } finally { spawnSync(process.execPath, [CLI, 'daemon.stop', '--no-log'], { env }); }
});

test('T-SCN-LIBRARY: every reference scenario passes with its label — the same sparkle earned at tick 360 in legal (headless) play and only forced at 60 with a fixture; a synthetic check is synthetic; rendered at 1x the run is natural, at 20x accelerated, and the verdict and state are the same', async () => {
  const runs = {};
  for (const id of ['movement-collision', 'last-item', 'full-inventory', 'rare-reward', 'rare-reward-forced', 'save-mid-action', 'locked-gate', 'automation-stress', 'completion', 'content-valid', 'dash-cooldown-exact']) {
    const r = ok(await g.invoke('scenario.run', { project: REF, id }, FIX)).runs[0]; runs[id] = r;
    assert.equal(r.pass, true, `${id}: ${JSON.stringify(r.assertions.filter((a) => !a.ok).map((a) => a.detail))} ${JSON.stringify(r.end)}`);
  }
  const labels = Object.fromEntries(Object.entries(runs).map(([k, r]) => [k, [r.provenance.label, r.provenance.earned]]));
  assert.deepEqual(labels, { 'movement-collision': ['headless-simulation', true], 'last-item': ['headless-simulation', true], 'full-inventory': ['fixture-assisted', false], 'rare-reward': ['headless-simulation', true],
    'rare-reward-forced': ['fixture-assisted', false], 'save-mid-action': ['headless-simulation', true], 'locked-gate': ['headless-simulation', true], 'automation-stress': ['headless-simulation', true], completion: ['headless-simulation', true], 'content-valid': ['synthetic-unit', false], 'dash-cooldown-exact': ['headless-simulation', true] });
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
  const doc = JSON.parse(fs.readFileSync(path.join(home, 'snapshots', REF, 'qa', 'two-coins.snap.json'), 'utf8')); assert.deepEqual(doc.header.fixture_controls, ['coins', 'fixture-session'], 'the control and the fixture session');
  const id = own({ ...ref('movement-collision'), id: 'from-two-coins', title: 'Walk into the block from a checkpoint that carried two fixture coins', start: { checkpoint: { name: 'two-coins' } }, preconditions: [{ path: 'coins', op: '==', value: 2 }], inputs: [{ tick: 4, action: 'move_right', kind: 'hold', hold_ticks: 120 }], end: { max_ticks: 130, wall_deadline_ms: 60000, stall_ms: 15000 }, assertions: [{ at: 'end', path: 'coins', op: '==', value: 2 }] });
  assert.equal(err(await g.invoke('scenario.run', { project: REF, id }), 'E_PERMISSION').details?.fixture_controls?.[0], 'coins', 'an ordinary caller cannot start from fixture help (review F1)');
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

const HOOKS = { fixture_env: { GAMO_STUDIO_TEST_HOOKS: '1' } };
const fixtureSession = async () => ok(await g.invoke('session.start', { project: REF, mode: 'step', include_dirty: true, ...HOOKS }, FIX)).session;
const header = (name, ns = 'qa') => JSON.parse(fs.readFileSync(path.join(home, 'snapshots', REF, ns, `${name}.snap.json`), 'utf8')).header;

test('T-SCN-LAUNDER (review F1, F5): fixture help is never laundered into earned play — a control turned off before the save (coins, rng_seed), a tainted checkpoint restored and saved again, a replay recorded from it: each stays fixture-assisted; an ordinary caller is refused; an ordinary session takes no fixture control', async () => {
  // F5: an ordinary session refuses every fixture control
  const plain = ok(await g.invoke('session.start', { project: REF, mode: 'step', include_dirty: true })).session;
  assert.match(err(await g.invoke('control.seed', { session: plain, rule: 'coins', on: true, value: 7 }, FIX), 'E_PERMISSION').message, /fixture session/);
  assert.equal(ok(await g.invoke('state.get', { session: plain, select: 'coins' })).state.value, 0); ok(await g.invoke('session.stop', { session: plain }));
  // routes 1 and 2: the control turned off before the save
  for (const [rule, value] of [['coins', 9], ['rng_seed', 3]]) {
    const sid = await fixtureSession();
    ok(await g.invoke('control.seed', { session: sid, rule, on: true, value }, FIX)); ok(await g.invoke('control.seed', { session: sid, rule, on: false }, FIX));
    ok(await g.invoke('time.advance', { session: sid, ticks: 2 })); ok(await g.invoke('snapshot.save', { session: sid, name: `off-${rule}`, overwrite: true })); ok(await g.invoke('session.stop', { session: sid }));
    assert.ok(header(`off-${rule}`).fixture_controls.includes(rule), `${rule}: the checkpoint carries the help that was turned off`);
    const id = own({ ...ref('locked-gate'), id: `from-off-${rule}`, title: `from a checkpoint made with ${rule} turned off`, start: { checkpoint: { name: `off-${rule}` } }, preconditions: [], inputs: [{ tick: 3, action: 'move_up', kind: 'hold', hold_ticks: 5 }], end: { max_ticks: 20, wall_deadline_ms: 60000, stall_ms: 15000 }, assertions: [{ at: 'end', path: 'level', op: '==', value: 1 }] });
    err(await g.invoke('scenario.run', { project: REF, id }), 'E_PERMISSION');
    const r = ok(await g.invoke('scenario.run', { project: REF, id }, FIX)).runs[0];
    assert.deepEqual([r.provenance.label, r.provenance.earned], ['fixture-assisted', false], `${rule}: never earned`);
    const ins = ok(await g.invoke('scenario.inspect', { project: REF, id })).provenance;
    assert.deepEqual([ins.label, ins.earned], ['fixture-assisted', false], `${rule}: inspect predicts it too (review F11)`);
  }
  // route 3: an ordinary caller cannot restore it; with the permission the session is tainted and a new save carries it
  err(await g.invoke('snapshot.restore', { project: REF, name: 'off-coins', include_dirty: true }), 'E_PERMISSION');
  const rs = ok(await g.invoke('snapshot.restore', { project: REF, name: 'off-coins', include_dirty: true }, FIX)).session;
  assert.ok(ok(await g.invoke('session.get', { session: rs })).taint.includes('coins'), 'the restored session carries the taint');
  ok(await g.invoke('snapshot.save', { session: rs, name: 'resaved', overwrite: true })); assert.ok(header('resaved').fixture_controls.includes('coins'), 'saved again: still tainted');
  // route 4: a replay recorded there is a fixture replay; an ordinary caller cannot play it
  const rst = ok(await g.invoke('replay.record.start', { session: rs, name: 'from-tainted' })); ok(await g.invoke('time.advance', { session: rs, ticks: 5 }));
  const rec = ok(await g.invoke('replay.record.stop', { session: rs })); ok(await g.invoke('session.stop', { session: rs }));
  assert.equal(rec.type, 'fixture');
  err(await g.invoke('replay.play', { project: REF, name: 'from-tainted', include_dirty: true }), 'E_PERMISSION');
  // route 5 (delta N1): the replay's own start checkpoint carries the taint: an ordinary caller cannot restore it and save it clean
  assert.ok(rst.start?.snapshot, 'the recording began after tick 0, so it wrote a start checkpoint');
  assert.ok((header(rst.start.snapshot, 'replay').fixture_controls ?? []).includes('coins'), 'the start checkpoint carries the taint');
  err(await g.invoke('snapshot.restore', { project: REF, namespace: 'replay', name: rst.start.snapshot, include_dirty: true }), 'E_PERMISSION');
  const rs2 = ok(await g.invoke('snapshot.restore', { project: REF, namespace: 'replay', name: rst.start.snapshot, include_dirty: true }, FIX)).session;
  assert.ok(ok(await g.invoke('session.get', { session: rs2 })).taint.includes('coins'), 'restored with the permission, the session carries it');
  ok(await g.invoke('session.stop', { session: rs2 }));
});

test('T-SCN-HANG (review F3): a game frozen during a run is caught by the stall watchdog within its bound (not at the deadline); a deadline during a freeze ends the run; either way the report and a package are written and the session is gone', async () => {
  const freezing = (id, end) => own({ ...ref('movement-collision'), id, title: `a run frozen by the runner (${id})`, session: { mode: 'engine-fixed-step', speed: '1', runtime: 'native-headless' },
    fixtures: [{ rule: 'coins', on: true, value: 1 }], preconditions: [], inputs: [], end, assertions: [{ at: 'end', path: 'level', op: '==', value: 1 }], artifacts: { replay: 'on_failure', checkpoint_on_failure: true, screenshot_on_failure: false } });
  // `within` counts from the session being ready: the run, the stopped advance's grace and the frozen session's stop — well
  // inside the 60 s deadline for the stall, and its 8 s deadline plus the same for the deadline
  for (const [id, end, reason, within] of [['frozen-stall', { max_ticks: 3600, wall_deadline_ms: 60000, stall_ms: 2000 }, 'stalled', 30000], ['frozen-deadline', { max_ticks: 3600, wall_deadline_ms: 8000, stall_ms: 60000 }, 'deadline', 30000]]) {
    freezing(id, end); const before = new Set(g.port().list().map((x) => x.session)); const t0 = Date.now();
    const running = g.invoke('scenario.run', { project: REF, id }, FIX);
    // a fixture session starts an isolated QA copy: on a loaded machine that takes more than 10 s (regress_4b78f479), so wait
    // up to 60 s, and if the run answers first, fail with its answer rather than a bare "did not appear"
    let settled = null; running.then((x) => { settled = x; }, (e) => { settled = { error: String(e) }; });
    let sid = null; for (let k = 0; k < 600 && !sid && !settled; k++) { await new Promise((r) => setTimeout(r, 100)); sid = g.port().list().find((x) => !before.has(x.session) && x.state === 'ready')?.session ?? null; }
    assert.ok(sid, `the run's session appeared (${Date.now() - t0} ms; the run answered first: ${JSON.stringify(settled)?.slice(0, 400)})`);
    console.log(`ℹ ${id}: the run's session was ready after ${Date.now() - t0} ms`); const appeared = Date.now() - t0; await new Promise((r) => setTimeout(r, 800));
    g.port().request(sid, 'block', { ms: 25000 }, { timeoutMs: 30000 }).catch(() => {});   // the game freezes
    const r = ok(await running).runs[0]; const took = Date.now() - t0 - appeared;   // from the session ready: its start is not the watchdog's
    assert.deepEqual([r.pass, r.end.reason], [false, reason], JSON.stringify(r.end)); assert.ok(took < within, `${id}: ended after ${took} ms`);
    console.log(`ℹ ${id}: ${reason} after ${r.end.wall_ms} ms of the run, ${took} ms in all`);
    assert.equal(r.end.runtime_unresponsive, true, 'the runtime did not answer afterwards, and it says so');
    assert.ok(fs.existsSync(path.join(home, 'scenarios', REF, 'runs', `${r.run}.json`)), 'its report'); const man = JSON.parse(fs.readFileSync(path.join(home, r.package, 'package.json'), 'utf8'));
    assert.ok(man.files.report && man.files.scenario && man.files.replay_missing, `its package, which says why it holds no replay: ${JSON.stringify(man.files)}`);
    assert.ok(!g.port().list().some((x) => x.session === sid && x.state === 'ready'), 'the frozen session is stopped');
  }
});

test('T-SCN-PACKAGE (review F4): a package is its own source — a changed scenario, a manifest edited with its hashes, and a different replay of the same name in the home are refused; without a daemon nothing is put into the home', async () => {
  try {
    const rev = ok(await g.invoke('content.get', { project: REF })).revision;
    ok(await g.invoke('content.apply', { project: REF, changes: [{ path: '/levels/0/exit/price_coins', value: 4 }], expected_revision: rev, reason: 'a regression for the package test' }, AUTH));
    const bad = ok(await g.invoke('scenario.run', { project: REF, id: 'completion' })).runs[0]; restore();
    const pkg = path.join(home, bad.package); const mf = path.join(pkg, 'package.json'); const man = JSON.parse(fs.readFileSync(mf, 'utf8'));
    const back = { sc: fs.readFileSync(path.join(pkg, 'scenario.json')), rep: fs.readFileSync(path.join(pkg, 'report.json')), mf: fs.readFileSync(mf) };
    // the scenario changed
    fs.writeFileSync(path.join(pkg, 'scenario.json'), back.sc.toString().replace('"value": 2', '"value": 1')); assert.match(err(await g.invoke('scenario.reproduce', { project: REF, run: bad.run }), 'E_CHECK_FAILED').message, /scenario changed/);
    fs.writeFileSync(path.join(pkg, 'scenario.json'), back.sc);
    // the report and its hash edited together: the manifest's own checksum catches it
    const r2 = back.rep.toString().replace('"pass": false', '"pass": true'); fs.writeFileSync(path.join(pkg, 'report.json'), r2);
    const m2 = { ...man, files: { ...man.files, report: { ...man.files.report, sha256: crypto.createHash('sha256').update(r2).digest('hex') } } }; fs.writeFileSync(mf, JSON.stringify(m2));
    assert.match(err(await g.invoke('scenario.reproduce', { project: REF, run: bad.run }), 'E_CHECK_FAILED').message, /checksum/);
    fs.writeFileSync(path.join(pkg, 'report.json'), back.rep); fs.writeFileSync(mf, back.mf);
    // a different replay of that name in the home: the package's own copy must be what plays
    const rp = path.join(home, 'replays', REF, `${man.replay_name}.replay.json`); const storeBack = fs.existsSync(rp) ? fs.readFileSync(rp) : null;
    fs.mkdirSync(path.dirname(rp), { recursive: true }); fs.writeFileSync(rp, '{"not":"the package\'s"}');
    assert.match(err(await g.invoke('scenario.reproduce', { project: REF, run: bad.run }), 'E_CHECK_FAILED').message, /different/);
    if (storeBack) fs.writeFileSync(rp, storeBack); else fs.unlinkSync(rp);
    // no daemon (a registry with no sessions): refused, and nothing written into that home's stores
    const h2 = tmp('gs-s18-nodaemon-'); fs.mkdirSync(path.join(h2, 'scenarios', REF, 'packages'), { recursive: true }); fs.cpSync(pkg, path.join(h2, 'scenarios', REF, 'packages', bad.run), { recursive: true });
    err(await buildRegistry().invoke('scenario.reproduce', { project: REF, run: bad.run }, { home: h2 }), 'E_SESSION');
    assert.equal(fs.existsSync(path.join(h2, 'replays')), false, 'nothing put into the home');
    // and intact, it reproduces
    assert.equal(ok(await g.invoke('scenario.reproduce', { project: REF, run: bad.run })).reproduced, false, 'fixed data: the old failure no longer reproduces (the play itself works)');
  } finally { restore(); }
});

test('T-SCN-FILES (review F10, F14): files.read refuses another root and a `..` path; a save that exists but is not JSON is said to be so; a synthetic scenario that names a write command is refused', async () => {
  const sid = ok(await g.invoke('session.start', { project: REF, mode: 'step', include_dirty: true })).session;
  const port = g.port(); const root = port.runDir(sid);
  await assert.rejects(port.request(sid, 'files.read', { paths: ['user://autosave.json'], allowed_root: '/tmp/elsewhere' }), (e) => e.code === 'E_PATH');
  // the runner refuses a `..` path itself, behind the format's own refusal (delta L-D3, SM-H: a read of nothing passed too)
  await assert.rejects(port.request(sid, 'files.read', { paths: ['user://../escape.json'], allowed_root: root }), (e) => e.code === 'E_PATH');
  ok(await g.invoke('session.stop', { session: sid }));
  const id = own({ ...ref('movement-collision'), id: 'prefs-not-json', title: 'the menu writes its settings file (a ConfigFile, not JSON)', preconditions: [], inputs: [{ tick: 2, action: 'menu', kind: 'tap' }], end: { max_ticks: 10, wall_deadline_ms: 60000, stall_ms: 15000 }, assertions: [{ file: 'user://prefs.cfg', path: '/ui', op: '==', value: 1 }] });
  const r = ok(await g.invoke('scenario.run', { project: REF, id })).runs[0];
  assert.match(r.assertions[0].detail, /exists but is not JSON \(\d+ bytes\)/, r.assertions[0].detail);
  own({ format: 'gamo-scenario', format_version: 1, id: 'writes', title: 'a synthetic check that names a write command', kind: 'synthetic', tags: [], synthetic: { command: 'content.apply', input: { project: REF, changes: [], expected_revision: '0'.repeat(64) }, assert: [{ path: '/applied', op: '==', value: true }] } });
  assert.match(err(await g.invoke('scenario.run', { project: REF, id: 'writes' }), 'E_PERMISSION').message, /read commands only/);
});

test('T-SCN-LONG-REPORT-VALIDATE (review F7, F12, F9): a run longer than one advance goes on in bounded advances and carries its predicate across them; a cancelled run ends as cancelled; the report gives the newest of each scenario; an input before a checkpoint start is refused by validate and by run with its own code', async () => {
  own({ ...ref('movement-collision'), id: 'long-until', title: 'until tick 45000 in a run of 50000 ticks (three advances)', preconditions: [], inputs: [], end: { until: { path: 'tick', op: '>=', value: 45000 }, max_ticks: 50000, wall_deadline_ms: 300000, stall_ms: 30000 }, assertions: [{ at: 'end', path: 'level', op: '==', value: 1 }] });
  const l = ok(await g.invoke('scenario.run', { project: REF, id: 'long-until' })).runs[0];
  assert.deepEqual([l.pass, l.end.reason, l.end.tick], [true, 'until', '45000'], JSON.stringify(l.end));
  own({ ...ref('movement-collision'), id: 'very-long', title: 'a million ticks, cancelled', preconditions: [], inputs: [], end: { max_ticks: 1000000, wall_deadline_ms: 3600000, stall_ms: 60000 }, assertions: [{ at: 'end', path: 'level', op: '==', value: 1 }] });
  const ac = new AbortController(); const vr = g.invoke('scenario.run', { project: REF, id: 'very-long' }, { signal: ac.signal }); setTimeout(() => ac.abort(), 3000);
  const v = await vr; assert.ok(v.ok ? v.result.runs[0].end.reason === 'cancelled' : v.error.code === 'E_CANCELLED', JSON.stringify(v.ok ? v.result.runs[0].end : v.error));
  // the newest of each scenario: one report per scenario, newest first
  ok(await g.invoke('scenario.run', { project: REF, id: 'locked-gate' })); ok(await g.invoke('scenario.run', { project: REF, id: 'locked-gate' }));
  const rep = ok(await g.invoke('scenario.report', { project: REF })).reports;
  assert.equal(new Set(rep.map((x) => x.scenario)).size, rep.length, 'one per scenario');
  const gates = ok(await g.invoke('scenario.report', { project: REF, scenario: 'locked-gate' })).reports;
  assert.ok(gates.length >= 2 && gates[0].finished_at >= gates[1].finished_at, 'a scenario\'s newest first');
  // an input before the start's tick
  const sid = ok(await g.invoke('session.start', { project: REF, mode: 'step', include_dirty: true })).session; ok(await g.invoke('time.advance', { session: sid, ticks: 20 }));
  ok(await g.invoke('snapshot.save', { session: sid, name: 'at-20', overwrite: true })); ok(await g.invoke('session.stop', { session: sid }));
  const id = own({ ...ref('movement-collision'), id: 'past-input', title: 'an input before the checkpoint start', start: { checkpoint: { name: 'at-20' } }, preconditions: [], inputs: [{ tick: 5, action: 'move_right', kind: 'tap' }], end: { max_ticks: 30, wall_deadline_ms: 60000, stall_ms: 15000 } });
  assert.ok(ok(await g.invoke('scenario.validate', { project: REF, id })).problems.some((p) => p.code === 'input_before_start'));
  // run refuses it the same way, before any session starts (delta L-D1: the library now counts from the start too)
  const pr = await g.invoke('scenario.run', { project: REF, id }); assert.equal(pr.error?.code, 'E_SCHEMA', JSON.stringify(pr.error));
  assert.match(pr.error.message, /not after the start at tick 20/);
  // an input inside the run, counted from the start, is accepted by validate and run (delta L-D1: refused as after the end)
  const inside = own({ ...ref('movement-collision'), id: 'late-input-inside', title: 'an input inside a checkpoint-start run', start: { checkpoint: { name: 'at-20' } }, preconditions: [], inputs: [{ tick: 45, action: 'move_right', kind: 'tap' }], end: { max_ticks: 30, wall_deadline_ms: 60000, stall_ms: 15000 }, assertions: [{ at: 'end', path: 'level', op: '==', value: 1 }] });
  assert.deepEqual(ok(await g.invoke('scenario.validate', { project: REF, id: inside })).problems, []);
  const ir = ok(await g.invoke('scenario.run', { project: REF, id: inside })).runs[0];
  assert.deepEqual([ir.pass, ir.end.reason, ir.end.tick], [true, 'max_ticks', '50'], JSON.stringify(ir.end));
});

test('T-SCN-DELTA-LOWS (Step 18 delta L-D3: SM-R, SM-B): a rendered-clock run longer than one advance is many advances (chunk shortened by its test hook); a scenario whose fixtures are all off still runs in a fixture session and is labelled fixture-assisted, predicted so too', async () => {
  process.env.GAMO_STUDIO_TEST_CHUNK_S = '1';
  try {
    const id = own({ ...ref('movement-collision'), id: 'chunked', title: 'about 2.5 s at 1x in advances of 1 s', session: { mode: 'engine-fixed-step', speed: '1', runtime: 'native-headless' }, preconditions: [], inputs: [], end: { until: { path: 'tick', op: '>=', value: 140 }, max_ticks: 150, wall_deadline_ms: 60000, stall_ms: 15000 }, assertions: [{ at: 'end', path: 'level', op: '==', value: 1 }] });
    const r = ok(await g.invoke('scenario.run', { project: REF, id })).runs[0];
    assert.deepEqual([r.pass, r.end.reason, r.end.tick], [true, 'until', '140'], JSON.stringify(r.end));
    assert.ok(r.end.advances >= 3, `advances of 60 ticks: ${r.end.advances}`);
  } finally { delete process.env.GAMO_STUDIO_TEST_CHUNK_S; }
  const off = own({ ...ref('movement-collision'), id: 'fixtures-off', title: 'a fixture turned off: still a fixture session', fixtures: [{ rule: 'coins', on: false }] });
  assert.equal(ok(await g.invoke('scenario.inspect', { project: REF, id: off })).provenance.label, 'fixture-assisted', 'predicted');
  const o = ok(await g.invoke('scenario.run', { project: REF, id: off }, FIX)).runs[0];
  assert.deepEqual([o.provenance.label, o.provenance.earned], ['fixture-assisted', false], JSON.stringify(o.provenance));
});

test('T-SCN-EARLY (the reviews of Step 28 round 5\'s answers): an event that happens between two ticks is asserted at the tick it ran at or at the one the game stamped on it, which is what events.since shows; no other', async () => {
  const at = (id, tick) => own({ ...ref('completion'), id, title: `the first coin at tick ${tick}`, assertions: [{ event: 'coin', tick, count: 1 }] }); const got = [];
  for (const tick of [68, 69, 70, 71]) got.push(ok(await g.invoke('scenario.run', { project: REF, id: at(`coin-at-${tick}`, tick) })).runs[0].pass); assert.deepEqual(got, [false, true, true, false]);
});
