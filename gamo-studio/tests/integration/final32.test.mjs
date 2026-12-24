// Step 32 (#228): what the final audit found (~/Workspace/gamo-studio-review/step32/AUDIT.md), the parts that need the engine. Each fails on the code it found.
// - T-KNOB-SESSION (H1): no fixture session is started with another home, another program or a name that the game does not read; its own knob reaches it.
// - T-DRIFT-LIVE (H2, H3): an adapter that was changed after conformance is told in the session, the verdict, a scenario's run and a matrix; conformed again it is not.
// - T-WIRE-UTF8-RUNNER (M3): a character that lies across two reads of the runner's socket is one character.
// - T-FRAME-PLACES (M5): a frame says how the world's and the canvas' places lie on it, and the list says which of the two each kind's places are.
import { test, after } from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import path from 'node:path';
import { execFileSync } from 'node:child_process';
import { tmp } from '../helpers/tmp.mjs';
import { Gateway } from '../../src/gateway/gateway.mjs';
import { buildRegistry } from '../../src/gateway/compose.mjs';
import { STUDIO_ROOT } from '../../src/core/paths.mjs';

const REF = 'gamo-studio-reference-sandbox'; const gws = []; after(async () => { for (const g of gws) await g.close(); });
const gateway = (o = {}) => { const g = new Gateway({ registry: buildRegistry(), home: tmp('gs-final32-'), ...o }); gws.push(g); return g; };
const ok = (e) => { assert.equal(e.ok, true, JSON.stringify(e.error ?? '').slice(0, 1500)); return e.result; }; const ALL = { ceiling: ['read', 'capture', 'input', 'control', 'fixture', 'authoring'] };

test('T-KNOB-SESSION: a fixture session has the game\'s own knobs and no other home, program or library', async () => {
  const g = gateway(); const bait = tmp('gs-bait-'); const start = (fixture_env, project = REF) => g.invoke('session.start', { project, fixture_env }, ALL);
  for (const env of [{ XDG_DATA_HOME: bait }, { HOME: bait }, { PATH: bait }, { LD_PRELOAD: '/x.so' }, { GAMO_STUDIO_ADAPTER: '/x.gd' }, { GAMO_STUDIO_TEST_HOOKS: '1', XDG_CONFIG_HOME: bait }]) { const e = await start(env); assert.equal(e.error?.code, 'E_PERMISSION', JSON.stringify([env, e.error ?? e.result])); assert.match(e.error.message, /only what the game itself reads/); }
  const no = await start({ QC_FIXTURE: '1' }); assert.equal(no.error?.code, 'E_UNSUPPORTED'); assert.match(no.error.message, /reads no QC_FIXTURE/); assert.deepEqual(fs.readdirSync(bait), [], 'nothing was written where the knob led'); assert.deepEqual(ok(await g.invoke('session.list', {})).sessions.filter((x) => ['starting', 'ready'].includes(x.state) || x.pid), []);
  const s = ok(await start({ QC_NO_SAVE: '1' }, 'quadrillion-corn')); const env = Object.fromEntries(fs.readFileSync(`/proc/${s.pid}/environ`, 'utf8').split('\0').filter(Boolean).map((l) => [l.slice(0, l.indexOf('=')), l.slice(l.indexOf('=') + 1)]));
  assert.equal(env.QC_NO_SAVE, '1'); for (const k of ['HOME', 'XDG_DATA_HOME', 'XDG_CONFIG_HOME', 'XDG_CACHE_HOME']) assert.ok(env[k].startsWith(path.join(g.home, 'runs', s.session)), `${k}: ${env[k]}`); ok(await g.invoke('session.stop', { session: s.session }));
});

test('T-DRIFT-LIVE: an adapter changed after conformance is said by the session, the verdict, a scenario and a matrix', async () => {
  const repo = tmp('gs-final32-repo-'); fs.mkdirSync(path.join(repo, 'gamo-studio')); fs.cpSync(path.join(STUDIO_ROOT, 'reference'), path.join(repo, 'gamo-studio', 'reference'), { recursive: true });
  const git = (...a) => execFileSync('git', ['-C', repo, '-c', 'user.name=t', '-c', 'user.email=t@invalid', ...a], { encoding: 'utf8' }); git('init', '-q'); git('add', '-A'); git('commit', '-qm', 'reference'); const g = gateway({ repo });
  const conform = async () => { const r = ok(await g.invoke('adapter.conformance', { project: REF })); assert.equal(ok(await g.invoke('adapter.conform', { project: REF, expected_revision: r.manifest_sha256, include_dirty: true }, ALL)).recorded, true); };
  const look = async () => { const s = ok(await g.invoke('session.start', { project: REF, mode: 'step', include_dirty: true })); ok(await g.invoke('time.advance', { session: s.session, ticks: 5 })); const ve = await g.invoke('session.verdict', { session: s.session }); const v = ok(ve); assert.equal(/conformance: stale/.test((ve.warnings ?? []).join()), s.conformance === 'stale', 'a command that says nothing of it by itself carries the word too'); const w = (await g.invoke('time.state', { session: s.session })).warnings ?? []; ok(await g.invoke('session.stop', { session: s.session })); return [s.conformance, s.drift ?? [], v.verdict, v.reasons.join(), w.join()]; };
  // a checkpoint and a recording of this adapter, for later: made before anything was recorded in the manifest, so that conforming changes the file
  { const s = ok(await g.invoke('session.start', { project: REF, mode: 'step' , include_dirty: true })).session; ok(await g.invoke('replay.record.start', { session: s, name: 'kept' })); ok(await g.invoke('time.advance', { session: s, ticks: 20 })); ok(await g.invoke('snapshot.save', { session: s, name: 'kept' })); ok(await g.invoke('replay.record.stop', { session: s })); ok(await g.invoke('session.stop', { session: s })); }
  await conform(); assert.deepEqual(await look(), ['verified', [], 'PASS', '', '']);
  const back = async (o = {}) => { const e = await g.invoke('snapshot.restore', { project: REF, name: 'kept', include_dirty: true, ...o }); if (e.ok) ok(await g.invoke('session.stop', { session: e.result.session })); return e; };
  // conforming is no other build (recheck N4)
  const again = await back(); assert.deepEqual([ok(again).exact, again.warnings ?? []], [true, []]); assert.equal(ok(await g.invoke('replay.play', { project: REF, name: 'kept' })).equal, true);
  const A = path.join(repo, 'gamo-studio', 'reference', 'adapter', 'adapter.gd'); fs.appendFileSync(A, '\n# an adapter that nobody saw\n'); const [c, d, v, why, w] = await look(); assert.deepEqual([c, d, v], ['stale', ['adapter'], 'NOT-MEASURED']); assert.match(why, /another adapter \(its script or its manifest has changed since\)/); assert.match(w, /conformance: stale/);
  const id = ok(await g.invoke('scenario.list', { project: REF })).scenarios.find((x) => x.valid && x.kind !== 'synthetic').id; const sc = await g.invoke('scenario.run', { project: REF, id }, ALL); assert.equal(ok(sc).runs[0].identity.conformance, 'stale'); assert.deepEqual(sc.result.runs[0].identity.drift, ['adapter']); assert.match((sc.warnings ?? []).join(), /conformance: stale/);
  // what stands on no session that the caller names says it too, and a checkpoint goes into no other adapter unasked (recheck N2)
  const no = await back(); assert.equal(no.error?.code, 'E_VERSION'); assert.match(no.error.message, /adapter_script_sha256/); const forced = await back({ allow_build_mismatch: true }); assert.equal(ok(forced).exact, false); assert.match((forced.warnings ?? []).join(), /conformance: stale/);
  const rp = await g.invoke('replay.play', { project: REF, name: 'kept' }); assert.match((rp.warnings ?? []).join(), /conformance: stale/); assert.equal(rp.ok && rp.result.equal, false);
  const mx = await g.invoke('timescale.run', { project: REF, suite: 'reference-matrix', cells: ['h-max'], faults: false }, ALL); const rep = mx.result ?? mx.error?.details; assert.equal(rep.identity.conformance, 'stale', JSON.stringify(mx).slice(0, 600)); assert.equal(rep.release_eligible, false); assert.match((mx.warnings ?? []).join(), /conformance: stale/);
  await conform(); assert.deepEqual((await look()).slice(0, 3), ['verified', [], 'PASS']);
});

test('T-WIRE-UTF8-RUNNER: a request whose character is cut between two reads arrives as it was sent', async () => {
  const g = gateway(); const s = ok(await g.invoke('session.start', { project: REF, mode: 'step' })); const n = g.sessions.get(s.session).native; const sock = n.sock; const write = sock.write.bind(sock); sock.setNoDelay(true);
  for (let k = 1; k <= 2; k++) {
    sock.write = (b, ...r) => { const all = Buffer.from(b); const at = all.indexOf(Buffer.from('한')); if (at < 0) return write(b, ...r); write(all.subarray(0, at + k)); setTimeout(() => write(all.subarray(at + k), ...r), 120); return true; };
    const r = await n.request('state.get', { selects: ['한글'] }, { timeoutMs: 20000 }); assert.deepEqual(Object.keys(r.states), ['한글'], `cut after ${k} of 3 bytes`);
  }
  sock.write = write; ok(await g.invoke('session.stop', { session: s.session }));
});

test('T-FRAME-PLACES: the frame\'s transforms put a finger\'s place and an entity\'s place on the picture', async () => {
  const g = gateway(); const s = ok(await g.invoke('session.start', { project: 'bubble-wrap-empire', mode: 'step', runtime: 'native-rendered', viewport: '360x640' })); ok(await g.invoke('time.advance', { session: s.session, ticks: 10 }));
  const f = ok(await g.invoke('capture.frame', { session: s.session })); const l = ok(await g.invoke('entity.list', { session: s.session })); assert.equal(l.spaces.ui, 'screen'); assert.ok(l.items.length > 2); const t = f.to_image.screen;
  for (const e of l.items) { const x = t[0] * e.x + t[2] * e.y + t[4]; const y = t[1] * e.x + t[3] * e.y + t[5]; assert.ok(x >= 0 && y >= 0 && x <= f.width_px && y <= f.height_px, `${e.id} at ${[e.x, e.y]} is ${[x, y]} of ${[f.width_px, f.height_px]}`); }
  assert.ok(t[0] > 0.3 && t[0] < 0.9, `a canvas of 720 by 1280 in a window of half the size: ${t}`); ok(await g.invoke('session.stop', { session: s.session }));
});
