// Step 07b (and the Step 05 Web execution point): the reference slice as a Web QA build in Studio's
// pinned Chromium, through the same gateway and commands as natively.
import { tmp } from '../helpers/tmp.mjs';
import { test, after } from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs'; import path from 'node:path';
import { Gateway } from '../../src/gateway/gateway.mjs';
import { buildRegistry } from '../../src/gateway/compose.mjs';
import { createRun } from '../../src/workspace/home.mjs';
import { makeSessionCopy } from '../../src/workspace/sessioncopy.mjs';
import { importProject, exportWeb } from '../../src/runtime/godot.mjs';
import { packDiff } from '../../src/runtime/pck.mjs';
import { makeQaProject } from '../../src/runtime/webqa.mjs';
import { RUNNER } from '../../src/runtime/native.mjs';
import { REPO_ROOT, STUDIO_ROOT } from '../../src/core/paths.mjs';

const REF = 'gamo-studio-reference-sandbox';
const home = tmp('gs-web-'); const g = new Gateway({ registry: buildRegistry(), home });
after(async () => { await g.close(); });
const ok = (e) => { assert.equal(e.ok, true, JSON.stringify(e.error)); return e.result; };

test('Web slice (07b): one game scene, legal input, the same state as natively, 10 consecutive frames, p95 round trip <= 80 ms, a clean page', async (t) => {
  const w = ok(await g.invoke('session.start', { project: REF, runtime: 'web', mode: 'step', include_dirty: true, viewport: '640x360' }));
  const p = ok(await g.invoke('session.probe', { session: w.session }));
  assert.deepEqual([p.display_server, p.game_scenes, p.web], ['web', 1, true], 'the runner adopted the scene the engine created (no second instance)');
  const c0 = ok(await g.invoke('time.state', { session: w.session })); assert.deepEqual([c0.attach_count, c0.game_clock], [1, '0']);
  const ping = ok(await g.invoke('session.ping', { session: w.session, count: 100 })); t.diagnostic(`Web round trip p50 ${ping.p50_ms} ms, p95 ${ping.p95_ms} ms`);
  assert.ok(ping.p95_ms <= 80, `p95 ${ping.p95_ms}`);
  ok(await g.invoke('input.send', { session: w.session, action: 'move_right', kind: 'hold', hold_ticks: 60 }));
  const a = ok(await g.invoke('time.advance', { session: w.session, ticks: 120 }));
  assert.deepEqual([a.tick, a.game_clock, a.clock_mismatches], ['120', '120', 0]);
  const webHash = ok(await g.invoke('state.hash', { session: w.session })).sha256;
  assert.equal(ok(await g.invoke('state.get', { session: w.session, select: 'player.x' })).state.value, 240);
  // the same inputs natively give the same state hash at the same tick
  const n = ok(await g.invoke('session.start', { project: REF, mode: 'step', include_dirty: true }));
  ok(await g.invoke('input.send', { session: n.session, action: 'move_right', kind: 'hold', hold_ticks: 60 }));
  ok(await g.invoke('time.advance', { session: n.session, ticks: 120 }));
  assert.equal(ok(await g.invoke('state.hash', { session: n.session })).sha256, webHash, 'native and Web agree at tick 120');
  ok(await g.invoke('session.stop', { session: n.session }));
  ok(await g.invoke('time.set', { session: w.session, mode: 'engine-fixed-step', speed: '1' }));
  const cap = ok(await g.invoke('capture.frames', { session: w.session, count: 10 }));
  assert.equal(cap.frames.length, 10); assert.equal(cap.consecutive, true); assert.equal(cap.frames[0].width_px, 640);
  const st = ok(await g.invoke('time.state', { session: w.session })); t.diagnostic(`Web effective speed at 1x: ${st.effective_speed}x (requestAnimationFrame-paced)`);
  const rec = g.sessions.get(w.session).native.record;
  assert.deepEqual([rec.console_errors, rec.page_errors, rec.external], [[], [], []]);
  assert.equal(rec.pck_sha256, w.qa_build.pck_sha256, 'the page loaded the QA build');
  ok(await g.invoke('session.stop', { session: w.session }));
});

test('T-WEB-CACHE: a second Web session of the same source reuses the QA build', async () => {
  const a = ok(await g.invoke('session.start', { project: REF, runtime: 'web', mode: 'step', include_dirty: true }));
  ok(await g.invoke('session.stop', { session: a.session }));
  const b = ok(await g.invoke('session.start', { project: REF, runtime: 'web', mode: 'step', include_dirty: true }));
  assert.equal(b.qa_build.cache, 'hit'); assert.equal(b.qa_build.key, a.qa_build.key);
  ok(await g.invoke('session.stop', { session: b.session }));
});

test('T-WEB-PACKDIFF: the QA pack differs from a release export of the same session copy only by Studio\'s own entries; a changed game file is caught', async () => {
  const w = ok(await g.invoke('session.start', { project: REF, runtime: 'web', mode: 'step', include_dirty: true }));
  const qaPck = g.sessions.get(w.session).build.pck; ok(await g.invoke('session.stop', { session: w.session }));
  const run = createRun({ home, kind: 'test' }); const copy = path.join(run.dir, 'rel');
  makeSessionCopy({ repo: REPO_ROOT, gamePath: 'gamo-studio/reference/sandbox', dest: copy, includeDirty: true });
  assert.ok((await importProject(run, copy)).ok); const rel = await exportWeb(run, copy, path.join(run.dir, 'relweb')); assert.ok(rel.ok);
  const d = packDiff(qaPck, rel.pck);
  assert.equal(d.ok, true, JSON.stringify(d.problems)); assert.ok(d.allowed.includes('project.binary: run/main_loop_type')); assert.ok(d.allowed.includes('class cache: + GamoStudioRunner'));
  // control: a QA project whose game file was changed must fail the comparison
  const qa2 = path.join(run.dir, 'qa2'); makeQaProject(copy, qa2, { runnerFile: RUNNER, adapterFile: path.join(STUDIO_ROOT, 'reference', 'adapter', 'adapter.gd') });
  const pg = path.join(qa2, 'scripts', 'player.gd'); fs.writeFileSync(pg, fs.readFileSync(pg, 'utf8').replace('const SPEED := 180.0', 'const SPEED := 181.0'));   // a code change (comments do not survive the binary token export)
  assert.ok((await importProject(run, qa2)).ok); const bad = await exportWeb(run, qa2, path.join(run.dir, 'qa2web')); assert.ok(bad.ok);
  const d2 = packDiff(bad.pck, rel.pck); assert.equal(d2.ok, false); assert.ok(d2.problems.some((p) => p.includes('scripts/player.gd')), JSON.stringify(d2.problems));
});

test('Step 05 Web execution point: the page callback only enqueues — nothing is answered inside the JavaScript call; the runner answers from its own frame', async () => {
  const w = ok(await g.invoke('session.start', { project: REF, runtime: 'web', mode: 'step', include_dirty: true }));
  const page = g.sessions.get(w.session).native.page;
  const r = await page.evaluate(() => {
    let emitted = 0; const orig = window.__gamoStudioBridge.emit; window.__gamoStudioBridge.emit = (l) => { emitted++; return orig(l); };
    const ret = window.__gamoStudioRunner.post(JSON.stringify({ type: 'req', id: 'probe-direct', cmd: 'ping', args: {} }));
    const sync = emitted; window.__gamoStudioBridge.emit = orig;
    return { ret: ret === undefined ? 'undefined' : String(ret), emittedDuringPost: sync };
  });
  assert.ok(['undefined', 'null'].includes(r.ret), r.ret); assert.equal(r.emittedDuringPost, 0, 'nothing was answered inside the JavaScript call');
  ok(await g.invoke('session.ping', { session: w.session, count: 3 }));
  ok(await g.invoke('session.stop', { session: w.session }));
});
