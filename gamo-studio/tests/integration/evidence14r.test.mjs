// Step 14 (#210) review corrections (architecture/EVIDENCE.md §7, review report in
// ~/Workspace/gamo-studio-artifacts/step14/review): each test fails if its correction is reverted.
//   M1 capture.ticks never says "matches" when nothing was compared;
//   M2 occlusion follows the draw order (a backdrop below the sprites covers nothing);
//   M3 a capture too slow for one request is refused; a wait that runs out cancels it and removes its files;
//   M4 the evidence budget is a hard bound inside a capture, also for capture.frame and across runs;
//   M5 a contact sheet of an incomplete set says so;
//   L1 artifact.get checks the recorded hash when the caller gives none;
//   L3 a failed read between two equal pictures does not hide the repeat;
//   L4 the paired events are those of the captured ticks (unit: tests/unit/evidence14r.test.mjs, a runner that answers exactly).
import { tmp } from '../helpers/tmp.mjs';
import { test, after, afterEach } from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import path from 'node:path';
import { Gateway } from '../../src/gateway/gateway.mjs';
import { buildRegistry } from '../../src/gateway/compose.mjs';
import { evidenceBytes } from '../../src/core/evidence.mjs';

const REF = 'gamo-studio-reference-sandbox';
const FIX = { ceiling: ['read', 'capture', 'input', 'control', 'fixture'] };
const HOOKS = { fixture_env: { GAMO_STUDIO_TEST_HOOKS: '1' } };
const home = tmp('gs-e14r-'); const g = new Gateway({ registry: buildRegistry(), home });
after(async () => { await g.close(); });
const live = new Set();
afterEach(async () => { for (const sid of live) await g.invoke('session.stop', { session: sid }); live.clear(); });
const ok = (e) => { assert.equal(e.ok, true, JSON.stringify(e.error)); return e.result; };
const err = (e, code) => { assert.equal(e.ok, false, 'expected a refusal'); assert.equal(e.error.code, code, JSON.stringify(e.error)); return e.error; };
async function start(extra = {}, opts) { const sid = ok(await g.invoke('session.start', { project: REF, mode: 'step', include_dirty: true, ...extra }, opts)).session; live.add(sid); return sid; }
const runDir = async (sid) => path.join(home, 'runs', ok(await g.invoke('session.get', { session: sid })).run);
const withEnv = async (vars, fn) => { const old = Object.fromEntries(Object.keys(vars).map((k) => [k, process.env[k]])); Object.assign(process.env, vars); try { return await fn(); } finally { for (const [k, v] of Object.entries(old)) if (v === undefined) delete process.env[k]; else process.env[k] = v; } };

test('T-EVD-R-TICKS (M1): drawn ticks a recording has no hash for are not called matches — null with nothing compared; a recording of every tick compares them all', async () => {
  for (const [name, every] of [['sparse', 600], ['dense', 1]]) {
    const r = await start(); ok(await g.invoke('replay.record.start', { session: r, name, every }));
    ok(await g.invoke('input.send', { session: r, action: 'move_right', kind: 'hold', hold_ticks: 60, tick: '1' }));
    ok(await g.invoke('time.advance', { session: r, ticks: 120 })); ok(await g.invoke('replay.record.stop', { session: r }));
  }
  const s = ok(await g.invoke('capture.ticks', { project: REF, name: 'sparse', from_tick: 100, to_tick: 104, include_dirty: true }));
  assert.deepEqual([s.matches_recording, s.compared_ticks, s.uncompared_ticks], [null, 0, 5], 'nothing was compared: not a match');
  const d = ok(await g.invoke('capture.ticks', { project: REF, name: 'dense', from_tick: 100, to_tick: 104, include_dirty: true }));
  assert.deepEqual([d.matches_recording, d.compared_ticks], [true, 5]);
});

test('T-EVD-R-OCCLUSION (M2): the field drawn below the game (a ColorRect strip on layer -1, under the landmark\'s path) covers nothing; the DASH button drawn above still covers the landmark', async () => {
  const sid = await start({ runtime: 'native-rendered', viewport: '640x360' });
  ok(await g.invoke('time.advance', { session: sid, ticks: 190 }));
  const f = ok(await g.invoke('capture.frames', { session: sid, count: 1 })).frames[0];
  assert.deepEqual(f.visuals.find((x) => x.node === 'Beacon').covered_by, ['DashButton'], 'the button above, not the field below');
  for (const v of f.visuals.filter((x) => x.rect && x.node !== 'Beacon')) assert.ok(!v.covered_by.includes('Field'), `${v.node} is not covered by the field below it`);
});

test('T-EVD-R-SLOW (M3): a natural capture longer than one request is refused before it starts; a wait that runs out cancels the capture and removes its files, and the session keeps working', async () => {
  const sid = await start({ runtime: 'native-rendered', viewport: '320x180', mode: 'engine-fixed-step' });
  ok(await g.invoke('time.set', { session: sid, speed: '1', draw_hz: 1 })); ok(await g.invoke('time.resume', { session: sid }));
  assert.match(err(await g.invoke('capture.frames', { session: sid, count: 115, natural: true }), 'E_SCHEMA').message, /take 115 s/);
  ok(await g.invoke('time.set', { session: sid, draw_hz: 2 }));
  const e = await withEnv({ GAMO_STUDIO_CAPTURE_WAIT_MS: '400' }, () => g.invoke('capture.frames', { session: sid, count: 8, natural: true }));
  const x = err(e, 'E_TIMEOUT'); assert.equal(x.details.cancelled, true, 'the runner stopped the capture');
  const frames = path.join(await runDir(sid), 'artifacts', 'frames');
  assert.deepEqual(fs.existsSync(frames) ? fs.readdirSync(frames) : [], [], 'no partial set is left as evidence');
  ok(await g.invoke('time.pause', { session: sid }));
  ok(await g.invoke('capture.screenshot', { session: sid }));   // not wedged: "a capture is already running" would refuse it
});

test('T-EVD-R-BUDGET (M4): the budget stops a frame set inside the capture (it says so, and stays within a frame of the bound); capture.frame is refused past it; the Studio home\'s total budget holds across runs', async () => {
  const sid = await start({ runtime: 'native-rendered', viewport: '320x180', mode: 'engine-fixed-step' });
  ok(await g.invoke('time.set', { session: sid, speed: '1' })); ok(await g.invoke('time.resume', { session: sid }));
  const dir = await runDir(sid); const one = ok(await g.invoke('capture.frames', { session: sid, count: 1 }));
  const per = fs.statSync(path.join(dir, one.frames[0].path)).size; const used = evidenceBytes(dir); const budget = used + 4 * per;
  const c = await withEnv({ GAMO_STUDIO_EVIDENCE_MAX_BYTES: String(budget) }, async () => ok(await g.invoke('capture.frames', { session: sid, count: 40 })));
  ok(await g.invoke('time.pause', { session: sid }));
  assert.ok(c.frames.length < 40, `${c.frames.length} frames`); assert.equal(c.analysis.complete, false); assert.match(c.analysis.stopped, /evidence budget/);
  assert.ok(evidenceBytes(dir) <= budget + 2 * per, `${evidenceBytes(dir)} bytes against a budget of ${budget}`);
  await withEnv({ GAMO_STUDIO_EVIDENCE_MAX_BYTES: String(budget) }, async () => { assert.match(err(await g.invoke('capture.frame', { session: sid }), 'E_SESSION').message, /budget/); });
  const other = await start({ runtime: 'native-rendered', viewport: '320x180' });   // a new run: its own budget is empty, the home's is not
  await withEnv({ GAMO_STUDIO_EVIDENCE_TOTAL_MAX_BYTES: String(used) }, async () => { assert.match(err(await g.invoke('capture.screenshot', { session: other }), 'E_SESSION').message, /over all runs/); });
});

test('T-EVD-R-SHEET-GET-REPEATS (M5, L1, L3): a sheet of a set with a gap and a failed read says it is incomplete; artifact.get refuses a tampered frame against its manifest when no hash is given; a failed read between two equal pictures still shows the repeat', async () => {
  const sid = await start({ runtime: 'native-rendered', viewport: '320x180', mode: 'engine-fixed-step', ...HOOKS }, FIX);
  ok(await g.invoke('time.set', { session: sid, speed: '1' })); ok(await g.invoke('time.resume', { session: sid }));
  ok(await g.invoke('capture.fault', { session: sid, skip_frames: [2], fail_frames: [5] }, FIX));
  const c = ok(await g.invoke('capture.frames', { session: sid, count: 8 })); ok(await g.invoke('time.pause', { session: sid }));
  const run = ok(await g.invoke('session.get', { session: sid })).run;
  const s = ok(await g.invoke('capture.contact_sheet', { run, dir: c.dir }));
  assert.deepEqual([s.complete, s.gaps.length, s.failed.length], [false, 1, 1]);
  const dir = await runDir(sid); const f0 = c.frames.find((f) => !f.failed);
  assert.equal(ok(await g.invoke('artifact.get', { run, path: f0.path })).verified_by, 'manifest');
  const file = path.join(dir, f0.path); fs.chmodSync(file, 0o644); const b = fs.readFileSync(file); b[b.length - 20] ^= 0xff; fs.writeFileSync(file, b);
  assert.match(err(await g.invoke('artifact.get', { run, path: f0.path }), 'E_CHECK_FAILED').message, /changed after it was captured/);
  // paused: every picture is the same; the failed read in the middle does not hide that frame 3 repeats frame 1
  ok(await g.invoke('capture.fault', { session: sid, fail_frames: [1] }, FIX));
  const p = ok(await g.invoke('capture.frames', { session: sid, count: 3 }));
  assert.equal(p.analysis.failed.length, 1); assert.deepEqual(p.analysis.repeated_images.map((r) => r.same_as_frame), [p.frames[0].frame]);
});

test('T-EVD-R-RUNNER (delta N4, L9, L5): a cancel naming another capture leaves the running one alone; a scene larger than the visuals walk says the walk was cut; a set answered through its file is verified and the file removed', async () => {
  const sleep = (ms) => new Promise((r) => setTimeout(r, ms));
  const sid = await start({ runtime: 'native-rendered', viewport: '320x180', mode: 'engine-fixed-step', ...HOOKS }, FIX);
  ok(await g.invoke('time.set', { session: sid, speed: '1' })); ok(await g.invoke('time.resume', { session: sid }));
  // N4: while a natural capture of 300 frames runs, a late cancel naming another capture's token (sent until it meets
  // the running capture) stops nothing
  let settled = false; const cap = g.invoke('capture.frames', { session: sid, count: 300, natural: true }).finally(() => { settled = true; });
  let c = null; for (let k = 0; k < 100 && !settled; k++) { c = await g.port().request(sid, 'capture.cancel', { token: 'not-this-capture' }); if (c.another_capture_running) break; await sleep(30); }
  assert.deepEqual([c?.cancelled, c?.another_capture_running], [false, true], `a cancel met the running capture: ${JSON.stringify(c)}`);
  const done = ok(await cap); assert.equal(done.frames.length, 300, 'the running capture was not stopped');
  // L9: 2100 planted nodes, more than the 2048-node walk: the frame's visuals say the walk was cut
  ok(await g.invoke('capture.fault', { session: sid, plant_nodes: 2100 }, FIX));
  const big = ok(await g.invoke('capture.frames', { session: sid, count: 1 }));
  const cut = (big.frames[0].visuals ?? []).find((v) => v.kind === 'truncated');
  assert.ok(cut && cut.walk_cut === true && cut.nodes_walked === 2048, `the visuals say the walk stopped: ${JSON.stringify(cut)}`);
  // L5: the answer through its file (as a set too large for one line): every frame verified by hash, the file gone
  ok(await g.invoke('capture.fault', { session: sid, answer_file: true }, FIX));
  const viaFile = ok(await g.invoke('capture.frames', { session: sid, count: 5 }));
  assert.equal(viaFile.frames.length, 5); assert.ok(viaFile.frames.every((f) => /^[0-9a-f]{64}$/.test(f.sha256)));
  const setDir = path.join(await runDir(sid), 'artifacts', viaFile.dir);
  assert.equal(fs.existsSync(path.join(setDir, 'frames.runner.json')), false, 'the runner\'s list is read and removed');
  const man = JSON.parse(fs.readFileSync(path.join(setDir, 'manifest.json'), 'utf8'));
  assert.deepEqual([man.frames.length, man.transport], [5, 'file'], 'the list came through its file');
  assert.equal(JSON.parse(fs.readFileSync(path.join(await runDir(sid), 'artifacts', done.dir, 'manifest.json'), 'utf8')).transport, 'line', 'and an ordinary set through the line');
  ok(await g.invoke('time.pause', { session: sid }));
});
