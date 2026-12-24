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
  ok(await g.invoke('input.send', { session: w.session, action: 'move_down', kind: 'hold', hold_ticks: 600 }));
  ok(await g.invoke('time.resume', { session: w.session }));
  const cap = ok(await g.invoke('capture.frames', { session: w.session, count: 10 }));
  assert.equal(cap.frames.length, 10); assert.equal(cap.consecutive, true); assert.equal(cap.frames[0].width_px, 640);
  assert.ok(new Set(cap.frames.map((f) => f.sha256)).size >= 5, 'the pictures change with the game (review M-7)');
  const st = ok(await g.invoke('time.state', { session: w.session })); t.diagnostic(`Web effective speed at 1x: ${st.effective_speed}x (requestAnimationFrame-paced)`);
  const rec = g.sessions.get(w.session).native.record;
  assert.deepEqual([rec.console_errors, rec.page_errors, rec.external], [[], [], []]);
  assert.equal(rec.pck_sha256, w.qa_build.pck_sha256, 'the page loaded the QA build');
  ok(await g.invoke('session.stop', { session: w.session }));
});

test('T-TOUCH-WEB (Step 34): a Web touch session is the page of a phone, as Chromium emulates one, and the game is told of the touchscreen; a desktop\'s page is what it was', async () => {
  const look = async (o) => { const s = ok(await g.invoke('session.start', { project: REF, runtime: 'web', mode: 'step', include_dirty: true, viewport: '390x844', ...o })).session; const page = g.sessions.get(s).native.page;
    const seen = await page.evaluate(() => ({ fingers: navigator.maxTouchPoints > 0, coarse: matchMedia('(pointer: coarse)').matches, ratio: devicePixelRatio, phone: /Android|iPhone/.test(navigator.userAgent), wide: innerWidth, turns: typeof window.orientation })); const told = ok(await g.invoke('session.probe', { session: s })).touchscreen; ok(await g.invoke('session.stop', { session: s })); return { ...seen, told }; };
  assert.deepEqual(await look({ device: 'touch', device_scale: 2 }), { fingers: true, coarse: true, ratio: 2, phone: true, wide: 390, turns: 'number', told: true }); assert.deepEqual(await look({}), { fingers: false, coarse: false, ratio: 1, phone: false, wide: 390, turns: 'undefined', told: false });
});

test('T-WEB-CACHE: a second Web session of the same source reuses the QA build; a tampered cached file is never served (review M-5)', async () => {
  const a = ok(await g.invoke('session.start', { project: REF, runtime: 'web', mode: 'step', include_dirty: true }));
  ok(await g.invoke('session.stop', { session: a.session }));
  const b = ok(await g.invoke('session.start', { project: REF, runtime: 'web', mode: 'step', include_dirty: true }));
  assert.equal(b.qa_build.cache, 'hit'); assert.equal(b.qa_build.key, a.qa_build.key);
  const dir = g.sessions.get(b.session).build.dir; ok(await g.invoke('session.stop', { session: b.session }));
  fs.appendFileSync(path.join(dir, 'index.html'), '<script>window.__poisoned = true</script>');
  const c = ok(await g.invoke('session.start', { project: REF, runtime: 'web', mode: 'step', include_dirty: true }));
  assert.match(c.qa_build.cache, /^rebuilt/);
  assert.equal(await g.sessions.get(c.session).native.page.evaluate(() => window.__poisoned === true), false, 'the poisoned page was not served');
  ok(await g.invoke('session.stop', { session: c.session }));
});

test('H-4: stopping a Web session while it starts (at once, at 300 ms, at 700 ms, while its page loads, while it waits for the hello) answers promptly, leaves no browser, releases the heavy slot, and nothing fails later', async () => {
  const gw = new Gateway({ registry: buildRegistry(), home: tmp('gs-webstop-'), webHelloTimeoutMs: 12000 });   // well above the stop bound below, so waiting for the hello timer is caught
  const unhandled = []; const onRej = (e) => unhandled.push(String(e)); process.on('unhandledRejection', onRej);
  try {
    for (const delay of [0, 300, 700, 'page', 'hello']) {
      const starting = gw.invoke('session.start', { project: REF, runtime: 'web', mode: 'step', include_dirty: true });
      let sid = null; const t0 = Date.now();
      while (!sid && Date.now() - t0 < 5000) { sid = [...gw.sessions.values()].find((x) => x.state === 'starting')?.id; if (!sid) await new Promise((r) => setTimeout(r, 5)); }
      assert.ok(sid, 'the session appeared');
      if (delay === 'page') {   // the page is loading: the start waits for the runner's hello
        const t1 = Date.now(); while (!gw.sessions.get(sid).native?.page && Date.now() - t1 < 20000) await new Promise((r) => setTimeout(r, 2));
        assert.ok(gw.sessions.get(sid).native?.page, 'the page was opened');
      } else if (delay === 'hello') {   // the page has loaded: the start is waiting for the hello itself
        const t1 = Date.now(); while (gw.sessions.get(sid).native?.phase !== 'hello' && Date.now() - t1 < 30000) await new Promise((r) => setTimeout(r, 1));
        assert.equal(gw.sessions.get(sid).native?.phase, 'hello', 'reached the hello wait');
      } else await new Promise((r) => setTimeout(r, delay));
      const ts = Date.now(); const stopped = await gw.invoke('session.stop', { session: sid }); const stopMs = Date.now() - ts;
      const st = await starting;
      assert.ok(stopped.ok || stopped.error.code !== 'E_TIMEOUT', `stop timed out: ${JSON.stringify(stopped.error)}`);
      assert.ok(stopMs < 6000, `stop took ${stopMs} ms (the start waited for its hello timer?)`);
      assert.ok(!st.ok && ['E_CANCELLED', 'E_SESSION'].includes(st.error.code) || st.ok, JSON.stringify(st.error));
      const w = gw.sessions.get(sid).native; assert.ok(!w?.browser || !w.browser.isConnected(), `${delay} ms: a browser is still connected`);
    }
    // a cold QA build: the stop lands while the Web export runs and must not wait for it (Step 07 delta
    // N-2: the export ignored the stop; 13 s on a loaded host). First measure a whole cold export here.
    const coldStart = async (onStage) => { const gwc = new Gateway({ registry: buildRegistry(), home: tmp('gs-webstop-cold-'), webHelloTimeoutMs: 12000 }); return { gwc, starting: gwc.invoke('session.start', { project: REF, runtime: 'web', mode: 'step', include_dirty: true }, { progress: (stage) => onStage(stage, Date.now()) }) }; };
    const marks = {}; const a = await coldStart((stage, at) => { marks[stage] = at; });
    const full = await a.starting; if (full.ok) await a.gwc.invoke('session.stop', { session: full.result.session }); await a.gwc.close();
    const exportMs = marks['qa-exported'] - marks['qa-export']; assert.ok(exportMs > 800, `a cold export took ${exportMs} ms: too short to tell a killed export from a finished one`);
    let inExport = 0; const b = await coldStart((stage, at) => { if (stage === 'qa-export') inExport = at; });
    try {
      const t1 = Date.now(); while (!inExport && Date.now() - t1 < 60000) await new Promise((r) => setTimeout(r, 5));
      assert.ok(inExport, 'the cold QA export started');
      await new Promise((r) => setTimeout(r, 150));
      const sid = [...b.gwc.sessions.values()].find((x) => x.state === 'starting')?.id; assert.ok(sid);
      const ts = Date.now(); const stopped = await b.gwc.invoke('session.stop', { session: sid }); const stopMs = Date.now() - ts;
      const st = await b.starting;
      assert.ok(stopMs < 0.6 * (exportMs - 150), `a stop 150 ms into a ${exportMs} ms export took ${stopMs} ms: it waited for the export`);
      assert.ok(!st.ok, 'the start did not complete'); assert.ok(stopped.ok || stopped.error.code !== 'E_TIMEOUT');
    } finally { await b.gwc.close(); }
    await new Promise((r) => setTimeout(r, 13000));   // past the (shortened) hello timer
    assert.deepEqual(unhandled, [], 'a late failure became an unhandled rejection');
    const { withHeavySlot } = await import('../../src/workspace/lease.mjs');
    assert.equal(await withHeavySlot('probe', async () => 'free', { waitMs: 3000 }), 'free', 'the heavy slot was released');
  } finally { process.off('unhandledRejection', onRej); await gw.close(); }
});

test('M-4, M-9: the page cannot take the token, replace the runner\'s entry point or answer for it; one live Web browser per host', async () => {
  const w = ok(await g.invoke('session.start', { project: REF, runtime: 'web', mode: 'step', include_dirty: true }));
  const page = g.sessions.get(w.session).native.page;
  const r = await page.evaluate(() => {
    const out = { token_in_cfg: 'token' in (window.__gamoStudio || {}), take: window.__gamoStudioTakeToken(), emit_global: typeof window.__gamoStudioEmitNode };
    try { window.__gamoStudioRunner.post = () => {}; } catch { /* frozen: strict mode would throw */ }
    out.post_replaced = window.__gamoStudioRunner.post.toString().includes('{}');
    try { window.__gamoStudioRunner = { post: () => {} }; } catch {}
    out.holder_replaced = !('post' in window.__gamoStudioRunner) || window.__gamoStudioRunner.post.toString().includes('{}');
    // a forged answer to a guessed request id
    for (let i = 1; i < 50; i++) window.__gamoStudioBridge.emit(JSON.stringify({ type: 'res', id: String(i), ok: true, result: { sha256: '0'.repeat(64), tick: '0', game_clock: '0' } }));
    return out;
  });
  assert.deepEqual(r, { token_in_cfg: false, take: null, emit_global: 'undefined', post_replaced: false, holder_replaced: false });
  const h = ok(await g.invoke('state.hash', { session: w.session })); assert.notEqual(h.sha256, '0'.repeat(64), 'a forged answer was accepted');
  // one live Web browser per host: a second Web session (another gateway, another home) is refused while
  // this one lives; heavy jobs of other sessions (imports) are not blocked by it
  const other = new Gateway({ registry: buildRegistry(), home: tmp('gs-web-other-') });
  try {
    const second = await other.invoke('session.start', { project: REF, runtime: 'web', mode: 'step', include_dirty: true });
    assert.equal(second.error?.code, 'E_SESSION'); assert.match(second.error.message, /one browser at a time/);
    const { withHeavySlot } = await import('../../src/workspace/lease.mjs');
    assert.equal(await withHeavySlot('probe', async () => 'free', { waitMs: 3000 }), 'free', 'the heavy slot is free while the Web session lives');
    ok(await g.invoke('session.stop', { session: w.session }));
    const third = ok(await other.invoke('session.start', { project: REF, runtime: 'web', mode: 'step', include_dirty: true }));
    ok(await other.invoke('session.stop', { session: third.session }));
  } finally { await other.close(); }
});

test('M-8: unsupported features and headless/Web differences answer explicitly — headless capture.frames, Web capture.frame, an exact mode the reference does not offer, Web 20x reported as measured, a late attach on the Web', async (t) => {
  const n = ok(await g.invoke('session.start', { project: REF, mode: 'step', include_dirty: true }));
  assert.equal((await g.invoke('capture.frames', { session: n.session, count: 2 })).error.code, 'E_UNSUPPORTED', 'headless has no renderer');
  assert.equal((await g.invoke('time.set', { session: n.session, mode: 'exact' })).error.code, 'E_SCHEMA', 'exact mode is not offered for the reference (engine physics)');
  ok(await g.invoke('session.stop', { session: n.session }));
  const w = ok(await g.invoke('session.start', { project: REF, runtime: 'web', mode: 'step', include_dirty: true }));
  assert.equal((await g.invoke('capture.frame', { session: w.session })).error.code, 'E_UNSUPPORTED', 'the Web cannot write a host file');
  ok(await g.invoke('time.set', { session: w.session, mode: 'engine-fixed-step', speed: '20' }));
  const a = ok(await g.invoke('time.advance', { session: w.session, ticks: 120 }));
  t.diagnostic(`Web at 20x: effective ${a.request.effective_speed}x (requestAnimationFrame-bound, reported, never claimed)`);
  assert.equal(a.executed_in_request, '120'); assert.ok(a.request.effective_speed < 20, 'the Web cannot run 20x on this host (documented gap)');
  ok(await g.invoke('session.stop', { session: w.session }));
  const late = ok(await g.invoke('session.start', { project: REF, runtime: 'web', mode: 'realtime', include_dirty: true, fixture_env: { GAMO_STUDIO_TEST_ATTACH_FRAME: '5' } }, { ceiling: ['read', 'capture', 'input', 'control', 'fixture'] }));
  await new Promise((r) => setTimeout(r, 500));
  const refused = await g.invoke('time.state', { session: late.session });
  assert.equal(refused.error?.code, 'E_SESSION', 'the Web late-attach knob is honoured, not ignored'); assert.match(refused.error.message, /clock_moved_before_attach/);
  ok(await g.invoke('session.stop', { session: late.session }));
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
  // a code change (comments do not survive the binary token export); the edit must really happen: a replace that matches
  // nothing changes nothing, and the control then passes for the wrong reason (Step 17 turned this constant into data)
  const pg = path.join(qa2, 'scripts', 'player.gd'); const src = fs.readFileSync(pg, 'utf8'); const changed = src.replace('var speed := 180.0', 'var speed := 181.0');
  assert.notEqual(changed, src, 'the control edit applies'); fs.writeFileSync(pg, changed);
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
