// Step 12 (#208) acceptance — QA checkpoints on real Godot sessions of the reference: exact continuation
// (in a new isolated session and in place), refusal of corrupt, truncated and mismatched files, backup
// recovery, transactional rollback, the player's files untouched. Normative: architecture/SNAPSHOTS.md.
import { tmp } from '../helpers/tmp.mjs';
import { test, after, afterEach } from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import path from 'node:path';
import { Gateway } from '../../src/gateway/gateway.mjs';
import { buildRegistry } from '../../src/gateway/compose.mjs';
import { makeDocument, writeSnapshot, snapshotPath } from '../../src/core/snapshots.mjs';
import { hashOf } from '../../src/core/canonical.mjs';

const REF = 'gamo-studio-reference-sandbox';
const FIX = { ceiling: ['read', 'capture', 'input', 'control', 'fixture'] };
const HOOKS = { fixture_env: { GAMO_STUDIO_TEST_HOOKS: '1' } };
const LEVEL1 = [['move_right', 47], ['move_up', 27], ['move_down', 54], ['move_right', 80], ['move_up', 54], ['move_down', 27], ['move_right', 54]];
const home = tmp('gs-s12-'); const g = new Gateway({ registry: buildRegistry(), home });
after(async () => { await g.close(); });
const live = new Set();   // every session a test started is stopped after it, even when the test failed
afterEach(async () => { for (const sid of live) await g.invoke('session.stop', { session: sid }); live.clear(); });
const ok = (e) => { assert.equal(e.ok, true, JSON.stringify(e.error)); return e.result; };
const err = (e, code) => { assert.equal(e.ok, false, 'expected a refusal'); assert.equal(e.error.code, code, JSON.stringify(e.error)); return e.error; };
const sleep = (ms) => new Promise((r) => setTimeout(r, ms));
async function start(extra = {}, opts) { const r = ok(await g.invoke('session.start', { project: REF, mode: 'step', include_dirty: true, ...extra }, opts)); live.add(r.session); return r; }
const stop = (sid) => { live.delete(sid); return g.invoke('session.stop', { session: sid }).then(ok); };
const restored = (r) => { live.add(r.session); return r; };
const T = async (sid) => ok(await g.invoke('time.state', { session: sid }));
const hash = async (sid) => ok(await g.invoke('state.hash', { session: sid })).sha256;
/** The level-1 route with shots at 140 and 160 (bullets in flight around 165), dashes at 250 and 300 that keep
 * the route (a dash is under way at 252) and two diagonal stretches; the exit opens at 327 and level 2 follows. */
async function scenario(sid) {
  let t = 1; for (const [a, n] of LEVEL1) { ok(await g.invoke('input.send', { session: sid, action: a, kind: 'hold', hold_ticks: n, tick: String(t) })); t += n; }
  for (const tk of [250, 300]) ok(await g.invoke('input.send', { session: sid, action: 'dash', kind: 'tap', tick: String(tk) }));
  // three diagonal ticks up at the start and down at 130 keep the route but make positions irrational (sqrt 2):
  // a checkpoint must carry floats bit-exactly (a lossy number format is refused by the bit fingerprint)
  ok(await g.invoke('input.send', { session: sid, action: 'move_up', kind: 'hold', hold_ticks: 3, tick: '1' }));
  ok(await g.invoke('input.send', { session: sid, action: 'move_down', kind: 'hold', hold_ticks: 3, tick: '130' }));
  for (const tk of [140, 160]) ok(await g.invoke('input.send', { session: sid, action: 'fire', kind: 'tap', tick: String(tk) }));
}
const rows = async (sid) => ok(await g.invoke('trace.get', { session: sid })).rows.map((r) => [r.tick, r.sha256]);
const file = (name) => snapshotPath(home, REF, 'qa', name);

test('T-SNAP-EXACT: a checkpoint taken while running at 20x (inputs queued across the tick) restored into a new isolated session continues tick for tick — 250 state hashes, the level change and the presentation', async (t) => {
  const a = (await start({ mode: 'engine-fixed-step' })).session; await scenario(a);
  ok(await g.invoke('trace.start', { session: a, every: 1 }));
  ok(await g.invoke('time.set', { session: a, speed: '20' })); ok(await g.invoke('time.resume', { session: a }));
  await sleep(120);
  let s = null;   // taken at a tick boundary while the clock runs; a tick with a pending area signal is refused, then the next try
  for (let i = 0; i < 20 && !s; i++) { const e = await g.invoke('snapshot.save', { session: a, name: 'running', overwrite: true }); if (e.ok) s = e.result; else { assert.match(e.error.message, /touches/); await sleep(20); } }
  assert.ok(s, 'a checkpoint was taken while running');
  const until = Number(s.tick) + 250;
  ok(await g.invoke('time.advance', { session: a, until: { path: 'tick', op: '>=', value: until }, max_ticks: 100000 }));
  ok(await g.invoke('time.pause', { session: a }));
  const ra = (await rows(a)).filter(([tk]) => Number(tk) > Number(s.tick) && Number(tk) <= until);
  const pa = ok(await g.invoke('state.get', { session: a, select: 'presentation' })).state.value;
  const r = restored(ok(await g.invoke('snapshot.restore', { project: REF, name: 'running', include_dirty: true, mode: 'engine-fixed-step' })));
  assert.deepEqual([r.tick, r.state_hash, r.exact], [s.tick, s.state_hash, true]);
  const b = r.session; ok(await g.invoke('trace.start', { session: b, every: 1 }));
  ok(await g.invoke('time.set', { session: b, speed: '20' })); ok(await g.invoke('time.advance', { session: b, until: { path: 'tick', op: '>=', value: until }, max_ticks: 100000 }));
  const rb = await rows(b); const pb = ok(await g.invoke('state.get', { session: b, select: 'presentation' })).state.value;
  const levels = ok(await g.invoke('state.get', { session: b, select: 'level' })).state.value;
  t.diagnostic(`checkpoint at ${s.tick}; compared ${ra.length} ticks; level at the end ${levels}`);
  assert.equal(ra.length, 250); assert.deepEqual(rb, ra, 'the same state hash at every tick after the checkpoint');
  assert.equal(levels, 2, 'the continuation crossed the level change');
  assert.deepEqual(pb, pa, 'coin spin, notice, pulse and its uniform are where they would be');
  assert.deepEqual((await T(b)).presentation.reasons, ['restored_particles'], 'particles restart (no engine API sets a past particle state) and say so');
  await stop(a); await stop(b);
});

test('T-SNAP-LEVEL: a checkpoint requested while the level-2 banner holds the game is refused with the reason; a level-2 checkpoint restores through the game\'s own hand-off (the level is a scene) and continues exactly', async () => {
  const a = (await start()).session; await scenario(a);
  ok(await g.invoke('time.advance', { session: a, ticks: 300 }));
  const adv = g.invoke('time.advance', { session: a, ticks: 120 });   // crosses the exit; the banner holds the game for 750 ms of wall time
  let held = null; const t0 = Date.now();
  while (Date.now() - t0 < 20000) { const st = await T(a); if ((st.held?.reasons ?? []).includes('banner')) { held = st; break; } await sleep(15); }
  assert.ok(held, 'the banner hold was observed');
  assert.match(err(await g.invoke('snapshot.save', { session: a, name: 'in-banner' }), 'E_UNSUPPORTED').message, /held: banner/);
  ok(await adv);
  assert.equal(ok(await g.invoke('state.get', { session: a, select: 'level' })).state.value, 2);
  const s = ok(await g.invoke('snapshot.save', { session: a, name: 'level2', overwrite: true }));
  ok(await g.invoke('trace.start', { session: a, every: 1 })); ok(await g.invoke('time.advance', { session: a, ticks: 120 }));
  const ra = await rows(a);
  const r = restored(ok(await g.invoke('snapshot.restore', { project: REF, name: 'level2', include_dirty: true })));
  assert.deepEqual([r.tick, r.state_hash], [s.tick, s.state_hash]);
  ok(await g.invoke('trace.start', { session: r.session, every: 1 })); ok(await g.invoke('time.advance', { session: r.session, ticks: 120 }));
  assert.deepEqual(await rows(r.session), ra);
  const v = await T(r.session); assert.deepEqual([v.hidden_ticks, v.reattach_jumps, v.attach_count], [0, 0, 2], 'the hand-off re-attached without a clock jump');
  await stop(a); await stop(r.session);
});

test('T-SNAP-INPLACE: snapshot.load rewinds a paused session to a checkpoint taken with bullets in flight and the run continues as it did from there; a dash under way restores too; a running clock is refused', async () => {
  const a = (await start()).session; await scenario(a);
  ok(await g.invoke('time.advance', { session: a, ticks: 158 })); assert.ok(Number(ok(await g.invoke('entity.list', { session: a, kind: 'bullet' })).total) >= 1, 'a bullet in flight');
  const s = ok(await g.invoke('snapshot.save', { session: a, name: 'rewind' }));
  ok(await g.invoke('trace.start', { session: a, every: 1 })); ok(await g.invoke('time.advance', { session: a, ticks: 200 })); const first = await rows(a);
  const l = ok(await g.invoke('snapshot.load', { session: a, name: 'rewind' }));
  assert.deepEqual([l.tick, l.state_hash, l.exact], [s.tick, s.state_hash, true]); assert.equal(await hash(a), s.state_hash);
  ok(await g.invoke('trace.start', { session: a, every: 1 })); ok(await g.invoke('time.advance', { session: a, ticks: 200 }));
  assert.deepEqual(await rows(a), first, 'the same 200 ticks again');
  ok(await g.invoke('snapshot.load', { session: a, name: 'rewind' })); ok(await g.invoke('time.advance', { session: a, ticks: 93 }));   // tick 251: a dash under way (252 touches Coin2: refused)
  assert.ok(ok(await g.invoke('state.get', { session: a, select: 'player.dash_left' })).state.value > 0);
  const d = ok(await g.invoke('snapshot.save', { session: a, name: 'dashing' })); ok(await g.invoke('time.advance', { session: a, ticks: 30 })); const h30 = await hash(a);
  ok(await g.invoke('snapshot.load', { session: a, name: 'dashing' })); assert.equal(await hash(a), d.state_hash); ok(await g.invoke('time.advance', { session: a, ticks: 30 })); assert.equal(await hash(a), h30);
  ok(await g.invoke('time.set', { session: a, mode: 'engine-fixed-step', speed: '1' })); ok(await g.invoke('time.resume', { session: a }));
  err(await g.invoke('snapshot.load', { session: a, name: 'rewind' }), 'E_SESSION');
  ok(await g.invoke('time.pause', { session: a }));
  await stop(a);
});

test('T-SNAP-ROLLBACK: a restore that fails halfway, or reaches another state than the checkpoint, is rolled back — the session is exactly as it was', async () => {
  const a = (await start({}, FIX)).session; await scenario(a);
  ok(await g.invoke('time.advance', { session: a, ticks: 60 })); ok(await g.invoke('snapshot.save', { session: a, name: 'rb' }));
  ok(await g.invoke('time.advance', { session: a, ticks: 90 }));
  for (const rule of ['restore_fail', 'restore_corrupt']) {
    const h0 = await hash(a); const t0 = (await T(a)).tick;
    ok(await g.invoke('control.seed', { session: a, rule, on: true }, FIX));
    const e = err(await g.invoke('snapshot.load', { session: a, name: 'rb' }), 'E_CHECK_FAILED');
    assert.equal(e.details.rolled_back, true, rule); assert.equal(await hash(a), h0, `${rule}: the state before`); assert.equal((await T(a)).tick, t0);
  }
  ok(await g.invoke('time.advance', { session: a, ticks: 5 }));   // the session goes on
  await stop(a);
});

test('T-SNAP-REFUSE: corrupt, truncated, newer-format, other-game and other-build checkpoints are refused with distinct codes; allow_build_mismatch applies another build as not exact', async () => {
  const a = (await start()).session; ok(await g.invoke('time.advance', { session: a, ticks: 30 }));
  const s = ok(await g.invoke('snapshot.save', { session: a, name: 'good' }));
  const doc = JSON.parse(fs.readFileSync(file('good'), 'utf8')); const { checksum, ...plain } = doc;
  const put = (name, text) => { fs.mkdirSync(path.dirname(file(name)), { recursive: true }); fs.writeFileSync(file(name), text); };
  put('flipped', JSON.stringify({ ...doc, body: { ...doc.body, game: { ...doc.body.game, coins: doc.body.game.coins + 1 } } }));
  put('truncated', fs.readFileSync(file('good'), 'utf8').slice(0, 700));
  { const m = makeDocument(plain.header, plain.body); const { checksum: c2, ...rest } = m; rest.format_version = 99; writeSnapshot(file('newer'), { ...rest, checksum: { ...c2, value: hashOf(rest) } }); }
  writeSnapshot(file('othergame'), makeDocument({ ...plain.header, project: 'quadrillion-corn' }, plain.body));
  writeSnapshot(file('otherbuild'), makeDocument({ ...plain.header, build: { ...plain.header.build, source_tree_sha256: '0'.repeat(64) } }, plain.body));
  const codes = {};
  for (const n of ['flipped', 'truncated', 'newer', 'othergame', 'otherbuild']) { const e = await g.invoke('snapshot.load', { session: a, name: n }); codes[n] = e.ok ? 'ok' : e.error.code; }
  assert.deepEqual(codes, { flipped: 'E_CHECK_FAILED', truncated: 'E_SCHEMA', newer: 'E_VERSION', othergame: 'E_VERSION', otherbuild: 'E_VERSION' });
  assert.equal(await hash(a), s.state_hash, 'a refused file changes nothing');
  const m = ok(await g.invoke('snapshot.load', { session: a, name: 'otherbuild', allow_build_mismatch: true })); assert.deepEqual([m.exact, m.mismatches.map((x) => x.field)], [false, ['source_tree_sha256']]);
  const list = ok(await g.invoke('snapshot.list', { project: REF })).snapshots; const st = Object.fromEntries(list.map((x) => [x.name, x.status]));
  assert.deepEqual([st.good, st.flipped, st.truncated], ['ok', 'unusable', 'unusable']);
  await stop(a);
});

test('T-SNAP-BACKUP: overwriting keeps the previous checkpoint as the backup; a damaged checkpoint loads from its backup and says so; saves of one name never leave a torn file', async () => {
  const a = (await start()).session;
  ok(await g.invoke('time.advance', { session: a, ticks: 10 })); const s1 = ok(await g.invoke('snapshot.save', { session: a, name: 'b' }));
  ok(await g.invoke('time.advance', { session: a, ticks: 10 })); const s2 = ok(await g.invoke('snapshot.save', { session: a, name: 'b', overwrite: true })); assert.equal(s2.replaced, true);
  err(await g.invoke('snapshot.save', { session: a, name: 'b' }), 'E_REVISION');
  fs.writeFileSync(file('b'), fs.readFileSync(file('b'), 'utf8').slice(0, 100));
  const l = await g.invoke('snapshot.load', { session: a, name: 'b' }); const r = ok(l);
  assert.deepEqual([r.tick, r.recovered_from, r.state_hash], [s1.tick, 'backup', s1.state_hash]); assert.match(l.warnings.join(), /backup was loaded/);
  const many = await Promise.all(Array.from({ length: 6 }, () => g.invoke('snapshot.save', { session: a, name: 'race', overwrite: true })));
  assert.ok(many.every((e) => e.ok)); const leftovers = fs.readdirSync(path.dirname(file('race'))).filter((f) => f.includes('.tmp-'));
  assert.deepEqual(leftovers, []); assert.equal(ok(await g.invoke('snapshot.list', { project: REF })).snapshots.find((x) => x.name === 'race').status, 'ok');
  await stop(a);
});

test('T-SNAP-FILES: a checkpoint never writes the player\'s files — the game\'s save and a preferences file are byte-identical after load and restore, the next autosave is the continued run\'s (no stale write), real user folders untouched', async () => {
  const s = await start(); const a = s.session; await scenario(a); const ud = (x) => x.user_data_dir.replace('<studio-home>', home);
  ok(await g.invoke('time.advance', { session: a, ticks: 120 })); const c = ok(await g.invoke('snapshot.save', { session: a, name: 'files' }));
  const prefs = path.join(ud(s), 'prefs.cfg'); fs.writeFileSync(prefs, '[audio]\nvolume_db=-6\n');
  ok(await g.invoke('time.advance', { session: a, ticks: 300 }));   // the exit saves progress.json
  const save = path.join(ud(s), 'progress.json'); const saveBefore = fs.readFileSync(save); const prefsBefore = fs.readFileSync(prefs);
  ok(await g.invoke('snapshot.load', { session: a, name: 'files' }));
  assert.deepEqual([fs.readFileSync(save), fs.readFileSync(prefs)], [saveBefore, prefsBefore], 'load wrote neither the save nor the preferences');
  ok(await g.invoke('time.advance', { session: a, until: { path: 'autosaves', op: '>=', value: 1 }, max_ticks: 1000 }));
  const auto = fs.readFileSync(path.join(ud(s), 'autosave.json'), 'utf8');
  const straight = await start(); await scenario(straight.session); ok(await g.invoke('time.advance', { session: straight.session, until: { path: 'autosaves', op: '>=', value: 1 }, max_ticks: 1000 }));
  assert.equal(auto, fs.readFileSync(path.join(ud(straight), 'autosave.json'), 'utf8'), 'the autosave after a rewind is the straight run\'s');
  const r = restored(ok(await g.invoke('snapshot.restore', { project: REF, name: 'files', include_dirty: true })));
  const rd = ok(await g.invoke('session.probe', { session: r.session })).user_data_dir.replace('<studio-home>', home);
  assert.equal(fs.existsSync(path.join(rd, 'prefs.cfg')), false, 'a restore carries no files of the source session');
  for (const sid of [a, straight.session, r.session]) assert.deepEqual((await stop(sid)).isolation.suspect, []);
});

test('T-SNAP-UNSUPPORTED: states a checkpoint cannot represent are refused with the reason — the game\'s own driver (no tick boundary), a focus hold; the session goes on', async () => {
  const rt = (await start({ mode: 'realtime' })).session; assert.match(err(await g.invoke('snapshot.save', { session: rt, name: 'rt' }), 'E_UNSUPPORTED').message, /no tick boundary/); await stop(rt);
  const h = (await start()).session;
  ok(await g.invoke('env.send', { session: h, kind: 'focus', value: false, tick: '5', frames: 100000 }));   // the window loses focus for 100,000 engine frames, then gets it back
  ok(await g.invoke('env.send', { session: h, kind: 'focus', value: true, tick: '5' }));
  const adv = g.invoke('time.advance', { session: h, ticks: 10 });
  let held = false; const t0 = Date.now();
  while (Date.now() - t0 < 20000) { if (((await T(h)).held?.reasons ?? []).length) { held = true; break; } await sleep(15); }
  assert.ok(held, 'the focus hold was observed');
  assert.match(err(await g.invoke('snapshot.save', { session: h, name: 'held' }), 'E_UNSUPPORTED').message, /held: (focus|environment)/);
  ok(await adv); ok(await g.invoke('snapshot.save', { session: h, name: 'after-hold' }));
  await stop(h);
  // the player touched a coin in the tick just run: its pickup is delivered at the next physics step, which a restore cannot carry
  const c = (await start()).session; await scenario(c); ok(await g.invoke('time.advance', { session: c, ticks: 165 }));
  assert.match(err(await g.invoke('snapshot.save', { session: c, name: 'touch' }), 'E_UNSUPPORTED').message, /touches Coin1/);
  ok(await g.invoke('time.advance', { session: c, ticks: 1 })); assert.equal(ok(await g.invoke('state.get', { session: c, select: 'coins' })).state.value, 2, 'the pickup lands at 166');
  await stop(c);
});
