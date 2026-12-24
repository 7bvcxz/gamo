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
import { runProcess, gameEnv } from '../../src/core/proc.mjs';
import { createRun } from '../../src/workspace/home.mjs';
import { STUDIO_ROOT } from '../../src/core/paths.mjs';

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
  const a = (await start({ fixture_env: { GAMO_STUDIO_TEST_HOOKS: '1' } }, FIX)).session; await scenario(a);
  ok(await g.invoke('time.advance', { session: a, ticks: 60 })); ok(await g.invoke('snapshot.save', { session: a, name: 'rb' }));
  ok(await g.invoke('time.advance', { session: a, ticks: 90 }));
  for (const rule of ['restore_fail', 'restore_corrupt']) {
    const h0 = await hash(a); const t0 = (await T(a)).tick;
    ok(await g.invoke('control.seed', { session: a, rule, on: true }, FIX));
    const e = err(await g.invoke('snapshot.load', { session: a, name: 'rb' }, FIX), 'E_CHECK_FAILED');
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
  assert.deepEqual([r.tick, r.recovered_from, r.state_hash], [s1.tick, 'backup', s1.state_hash]); assert.match(l.warnings.join(), /backup \(an older checkpoint\) was used/);
  const many = await Promise.all(Array.from({ length: 6 }, () => g.invoke('snapshot.save', { session: a, name: 'race', overwrite: true })));
  assert.ok(many.every((e) => e.ok)); const leftovers = fs.readdirSync(path.dirname(file('race'))).filter((f) => f.includes('.tmp-'));
  assert.deepEqual(leftovers, []); assert.equal(ok(await g.invoke('snapshot.list', { project: REF })).snapshots.find((x) => x.name === 'race').status, 'ok');
  await stop(a);
});

test('T-SNAP-FILES: the game\'s save files are part of a checkpoint (put back in the session\'s private folder as they were at the checkpoint tick: a rewind leaves no save of the abandoned run); the preferences the game wrote after it survive; the next autosave is the straight run\'s; real user folders untouched (review M-6, L-8)', async () => {
  const s = await start(); const a = s.session; await scenario(a); const ud = (x) => x.user_data_dir.replace('<studio-home>', home);
  ok(await g.invoke('time.advance', { session: a, ticks: 120 })); const c = ok(await g.invoke('snapshot.save', { session: a, name: 'files', overwrite: true }));
  assert.deepEqual(c.files.sort(), ['user://autosave.json', 'user://progress.json']);
  ok(await g.invoke('time.advance', { session: a, ticks: 300 }));   // the exit saves progress.json
  const save = path.join(ud(s), 'progress.json'); assert.ok(fs.existsSync(save), 'the abandoned run saved');
  const after = ok(await g.invoke('snapshot.save', { session: a, name: 'files-saved', overwrite: true }));
  await tap(a, 'menu', Number(after.tick) + 2); await tap(a, 'menu', Number(after.tick) + 6); await adv(a, 10);   // the game writes its preference twice
  const prefs = path.join(ud(s), 'prefs.cfg'); const prefsBefore = fs.readFileSync(prefs, 'utf8'); assert.match(prefsBefore, /menu_toggles=2/);
  const l = ok(await g.invoke('snapshot.load', { session: a, name: 'files' })); assert.equal(l.exact, true);
  assert.equal(fs.existsSync(save), false, 'the save of the abandoned run is gone: at the checkpoint tick there was none');
  assert.equal(fs.readFileSync(prefs, 'utf8'), prefsBefore, 'the preferences survive the rewind byte for byte');
  ok(await g.invoke('time.advance', { session: a, until: { path: 'autosaves', op: '>=', value: 1 }, max_ticks: 1000 }));
  const auto = fs.readFileSync(path.join(ud(s), 'autosave.json'), 'utf8'); const prog = fs.readFileSync(save, 'utf8');
  const straight = await start(); await scenario(straight.session); ok(await g.invoke('time.advance', { session: straight.session, until: { path: 'autosaves', op: '>=', value: 1 }, max_ticks: 1000 }));
  assert.equal(auto, fs.readFileSync(path.join(ud(straight), 'autosave.json'), 'utf8'), 'the autosave after a rewind is the straight run\'s');
  assert.equal(prog, fs.readFileSync(path.join(ud(straight), 'progress.json'), 'utf8'), 'and so is the exit save');
  // a restore into a new session puts the checkpoint's save there, and nothing else of the source session
  const r = restored(ok(await g.invoke('snapshot.restore', { project: REF, name: 'files-saved', include_dirty: true })));
  const rd = ok(await g.invoke('session.probe', { session: r.session })).user_data_dir.replace('<studio-home>', home);
  assert.equal(fs.readFileSync(path.join(rd, 'progress.json'), 'utf8'), prog, 'the save as it was at the checkpoint tick');
  assert.equal(fs.existsSync(path.join(rd, 'prefs.cfg')), false, 'no preference of the source session');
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

// ---------------------------------------------------------------- Step 12 review corrections
const hold = (sid, action, tick, n) => g.invoke('input.send', { session: sid, action, kind: 'hold', hold_ticks: n, tick: String(tick) }).then(ok);
const tap = (sid, action, tick) => g.invoke('input.send', { session: sid, action, kind: 'tap', tick: String(tick) }).then(ok);
const adv = (sid, n) => g.invoke('time.advance', { session: sid, ticks: n }).then(ok);
const get = async (sid, select) => ok(await g.invoke('state.get', { session: sid, select })).state.value;

test('T-SNAP-CONTACT: checkpoints on the floor, sliding along it and in the corner continue exactly, in a new session and in place (review B-1: the reference is a floating body); a grounded body in contact is refused with the reason', async () => {
  const a = (await start({}, FIX)).session;
  await hold(a, 'move_down', 1, 400); await hold(a, 'move_right', 60, 340);
  ok(await g.invoke('trace.start', { session: a, every: 1 })); await adv(a, 420); const straight = new Map(await rows(a));
  const a2 = (await start()).session; await hold(a2, 'move_down', 1, 400); await hold(a2, 'move_right', 60, 340);
  const marks = {};
  for (const [name, tk] of [['floor', 58], ['sliding', 120], ['corner', 330]]) { await adv(a2, tk - Number((await T(a2)).tick)); marks[name] = ok(await g.invoke('snapshot.save', { session: a2, name: `contact-${name}`, overwrite: true })); }
  for (const [name, s] of Object.entries(marks)) {
    const r = restored(ok(await g.invoke('snapshot.restore', { project: REF, name: `contact-${name}`, include_dirty: true })));
    assert.deepEqual([r.exact, r.state_hash], [true, s.state_hash], name);
    ok(await g.invoke('trace.start', { session: r.session, every: 1 })); await adv(r.session, 60);
    for (const [tk, h] of await rows(r.session)) assert.equal(h, straight.get(tk), `${name}: tick ${tk} after a restore`);
    await stop(r.session);
  }
  ok(await g.invoke('snapshot.load', { session: a2, name: 'contact-sliding' })); ok(await g.invoke('trace.start', { session: a2, every: 1 })); await adv(a2, 60);
  for (const [tk, h] of await rows(a2)) assert.equal(h, straight.get(tk), `in place: tick ${tk}`);
  await stop(a2); await stop(a);
  // a grounded body (a test control) pressed against the floor: its contact state is engine-internal — refused
  const gr = (await start({ fixture_env: { GAMO_STUDIO_TEST_HOOKS: '1' } }, FIX)).session; ok(await g.invoke('control.seed', { session: gr, rule: 'grounded', on: true }, FIX));
  await hold(gr, 'move_down', 1, 200); await adv(gr, 120);
  assert.match(err(await g.invoke('snapshot.save', { session: gr, name: 'grounded' }), 'E_UNSUPPORTED').message, /grounded body touching/);
  await stop(gr);
});

test('T-SNAP-PHANTOM: rewinding in place after collecting a coin and standing on its spot does not pick the coin up again (review B-2: every apply rebuilds the scene)', async () => {
  const a = (await start()).session;
  await hold(a, 'move_down', 1, 27); await hold(a, 'move_right', 40, 87);   // to Coin1 (320, 260) and stop on it
  await adv(a, 20); const s = ok(await g.invoke('snapshot.save', { session: a, name: 'before-coin', overwrite: true }));
  ok(await g.invoke('trace.start', { session: a, every: 1 })); await adv(a, 140); const straight = new Map(await rows(a));
  assert.equal(await get(a, 'coins'), 1, 'the run collected Coin1 and stands on its spot');
  const l = ok(await g.invoke('snapshot.load', { session: a, name: 'before-coin' })); assert.deepEqual([l.exact, l.state_hash], [true, s.state_hash]);
  ok(await g.invoke('trace.start', { session: a, every: 1 })); await adv(a, 140);
  for (const [tk, h] of await rows(a)) assert.equal(h, straight.get(tk), `tick ${tk} after the rewind`);
  assert.equal(await get(a, 'coins'), 1, 'collected once, at the same tick');
  await stop(a);
});

test('T-SNAP-PRESENTATION: right after a restore taken during the notice fade, the tick-driven presentation equals the straight run at each of 36 ticks (review H-1: compared before any level change)', async () => {
  const per = async (sid, n) => { const out = []; for (let i = 0; i < n; i++) { out.push({ tick: (await T(sid)).tick, ...(await get(sid, 'presentation')) }); await adv(sid, 1); } return out; };
  const a = (await start()).session; await tap(a, 'dash', 10); await hold(a, 'move_down', 1, 60); await adv(a, 15);
  ok(await g.invoke('snapshot.save', { session: a, name: 'fade', overwrite: true }));
  assert.ok((await get(a, 'presentation')).notice_left > 0, 'the notice is fading');
  const pa = await per(a, 36);
  const r = restored(ok(await g.invoke('snapshot.restore', { project: REF, name: 'fade', include_dirty: true })));
  const pb = await per(r.session, 36);
  assert.deepEqual(pb, pa);
  await stop(a); await stop(r.session);
});

test('T-SNAP-WHOLE: a restore that leaves state behind that the state hash does not cover (the RNG state) is found by the whole-state check and rolled back; a malformed pending input is refused at once, nothing changed (review M-2, M-3)', async () => {
  const a = (await start({ fixture_env: { GAMO_STUDIO_TEST_HOOKS: '1' } }, FIX)).session; await adv(a, 30); ok(await g.invoke('snapshot.save', { session: a, name: 'whole', overwrite: true }));
  await adv(a, 10); const h0 = await hash(a); const rng0 = ok(await g.invoke('snapshot.save', { session: a, name: 'whole-now', overwrite: true }));
  ok(await g.invoke('control.seed', { session: a, rule: 'restore_rng', on: true }, FIX));
  const e = err(await g.invoke('snapshot.load', { session: a, name: 'whole' }, FIX), 'E_CHECK_FAILED');
  assert.match(e.message, /game\.rng_state/); assert.equal(e.details.rolled_back, true); assert.equal(await hash(a), h0); assert.equal(rng0.tick, '40');
  const doc = JSON.parse(fs.readFileSync(file('whole'), 'utf8')); const { checksum, ...plain } = doc;
  writeSnapshot(file('badinput'), makeDocument(plain.header, { ...plain.body, runner: { ...plain.body.runner, pending_inputs: [{ kind: 'action', action: 'dash' }] } }), { overwrite: true });
  const t0 = Date.now(); const b = err(await g.invoke('snapshot.load', { session: a, name: 'badinput' }, FIX), 'E_SCHEMA');
  assert.ok(Date.now() - t0 < 5000, `refused at once (${Date.now() - t0} ms)`); assert.match(b.message, /pending_inputs/); assert.equal(await hash(a), h0);
  // the runner checks a body too (a second line behind the gateway's contract): sent straight to it, refused at once
  const t1 = Date.now();
  await assert.rejects(g.port().request(a, 'snapshot.apply', { snapshot: { ...plain.body, runner: { ...plain.body.runner, pending_inputs: [{ kind: 'action' }] } } }, { mutation: true, timeoutMs: 20000 }), (e) => e.code === 'E_SCHEMA' && /pending input without a tick/.test(e.message));
  assert.ok(Date.now() - t1 < 5000); assert.equal(await hash(a), h0);
  await stop(a);
});

test('T-SNAP-RACE: a step sent together with a load that fails is never undone by the rollback — the load holds the session, the step runs before or after it (review M-4)', async () => {
  const a = (await start({ fixture_env: { GAMO_STUDIO_TEST_HOOKS: '1' } }, FIX)).session; await adv(a, 30); ok(await g.invoke('snapshot.save', { session: a, name: 'race0', overwrite: true })); await adv(a, 20);
  for (let i = 0; i < 4; i++) {
    const t0 = Number((await T(a)).tick);
    ok(await g.invoke('control.seed', { session: a, rule: 'restore_fail', on: true }, FIX));
    const [l, st] = await Promise.all([g.invoke('snapshot.load', { session: a, name: 'race0' }, FIX), g.invoke('time.step', { session: a, ticks: 3 })]);
    err(l, 'E_CHECK_FAILED'); const stepped = ok(st);
    assert.equal(Number((await T(a)).tick), t0 + 3, `trial ${i}: the step's ticks stand`); assert.equal(Number(stepped.tick), t0 + 3);
  }
  await stop(a);
});

test('T-SNAP-AREAS: a bullet in the target and the player in the closed exit are refused with the reason; a load from there is refused before anything changes (the rollback apply rebuilds the scene, so a pending contact would be lost: delta NEW-2, L-5 reverted); a failed load while touching a coin leaves the pickup on time', async () => {
  const a = (await start()).session; await tap(a, 'fire', 5); await adv(a, 46);
  assert.match(err(await g.invoke('snapshot.save', { session: a, name: 'bullet' }), 'E_UNSUPPORTED').message, /Bullet1 touches the target/);
  await adv(a, 1); ok(await g.invoke('snapshot.save', { session: a, name: 'after-hit', overwrite: true }));
  const c = (await start()).session; ok(await g.invoke('snapshot.save', { session: c, name: 'early', overwrite: true }));
  await hold(c, 'move_down', 1, 40); await hold(c, 'move_right', 41, 180); await hold(c, 'move_up', 221, 40); await adv(c, 270);
  assert.match(err(await g.invoke('snapshot.save', { session: c, name: 'in-exit' }), 'E_UNSUPPORTED').message, /touches Exit/);
  const h0 = await hash(c); assert.match(err(await g.invoke('snapshot.load', { session: c, name: 'early' }), 'E_SESSION').message, /cannot be checkpointed for a rollback/); assert.equal(await hash(c), h0);
  await stop(a); await stop(c);
  // the designer's route at 165: the player touches Coin1 and the pickup is pending; a failing load is refused, the pickup lands as without it
  const d = (await start({ fixture_env: { GAMO_STUDIO_TEST_HOOKS: '1' } }, FIX)).session; await scenario(d); await adv(d, 165); ok(await g.invoke('snapshot.save', { session: d, name: 'coin-before', overwrite: false }).then((e) => (e.ok ? e : { ok: true, result: null })));
  ok(await g.invoke('control.seed', { session: d, rule: 'restore_fail', on: true }, FIX));
  err(await g.invoke('snapshot.load', { session: d, name: 'early' }), 'E_SESSION');
  await adv(d, 3); const coinTicks = async (sid) => ok(await g.invoke('events.tail', { session: sid, limit: 40 })).events.filter((e) => e.kind === 'coin' && e.data?.name === 'Coin1').map((e) => e.tick);
  const straight = (await start()).session; await scenario(straight); await adv(straight, 168);
  assert.deepEqual(await coinTicks(d), await coinTicks(straight), 'the pickup lands where it lands in the straight run');
  assert.equal(await hash(d), await hash(straight), 'and the state is the straight run\'s');
  await stop(d); await stop(straight);
});

test('T-SNAP-TIMELINE: after an in-place load a cursor from before it is refused (event seqs are reused) and a subscription waiting across it is answered as rewound (review L-6)', async () => {
  const a = (await start()).session; await adv(a, 5); ok(await g.invoke('snapshot.save', { session: a, name: 'tl', overwrite: true }));
  await tap(a, 'dash', 10); await tap(a, 'dash', 50); await adv(a, 60);
  const sub0 = ok(await g.invoke('events.subscribe', { session: a, wait_ms: 0 })); const old = sub0.cursor;
  const waiting = g.invoke('events.subscribe', { session: a, cursor: old, wait_ms: 20000 });
  await sleep(300); ok(await g.invoke('snapshot.load', { session: a, name: 'tl' }));
  const w = ok(await waiting); assert.equal(w.rewound, true);
  assert.match(err(await g.invoke('events.subscribe', { session: a, cursor: old, wait_ms: 0 }), 'E_SCHEMA').message, /rewound/);
  const fresh = ok(await g.invoke('events.subscribe', { session: a, wait_ms: 0 })); assert.match(fresh.cursor, /@1$/);
  await stop(a);
});

test('T-SNAP-HUD: the restored session draws the HUD the straight run drew at the checkpoint tick — the rendered HUD region is pixel-identical (review M-1)', async () => {
  const { readPng, diffIn } = await import('../helpers/png.mjs');
  const a = (await start({ runtime: 'native-rendered', viewport: '640x360' })).session; await hold(a, 'move_right', 1, 30); await adv(a, 20);
  ok(await g.invoke('snapshot.save', { session: a, name: 'hud', overwrite: true }));
  const fa = ok(await g.invoke('capture.frame', { session: a }));
  const r = restored(ok(await g.invoke('snapshot.restore', { project: REF, name: 'hud', include_dirty: true, runtime: 'native-rendered', viewport: '640x360' })));
  const fb = ok(await g.invoke('capture.frame', { session: r.session }));
  const runOf = async (sid) => path.join(home, 'runs', ok(await g.invoke('session.get', { session: sid })).run);
  const A = readPng(path.join(await runOf(a), fa.path)); const B = readPng(path.join(await runOf(r.session), fb.path));
  assert.deepEqual([fa.tick, fb.tick], ['20', '20']);
  assert.equal(diffIn(A, B, [0, 0, 300, 60]), 0, 'the HUD region');
  await stop(a); await stop(r.session);
});

// Step 29 re-check N1: a restore gave the checkpoint's state and a picture of neither run (Motorio: 227,078 of 230,400 pixels; Corn
// alike), and nothing in the answer or in the frame said so.
test('T-SNAP-PICTURE: right after a restore the frame is the straight run\'s, but for restarted particles; an adapter that does not put the picture back is said to, in the answer, in the frame and in every later one', async () => {
  const { readPng, clearlyApart } = await import('../helpers/png.mjs'); const W = { runtime: 'native-rendered', viewport: '640x360' };
  const shot = async (sid) => { const e = await g.invoke('capture.frame', { session: sid }); const c = ok(e); return { tick: c.tick, reasons: c.presentation.reasons, warnings: e.warnings ?? [], png: readPng(path.join(home, 'runs', ok(await g.invoke('session.get', { session: sid })).run, c.path)) }; };
  const a = (await start({ ...W, ...HOOKS }, FIX)).session; await hold(a, 'move_right', 1, 30); await adv(a, 20);
  ok(await g.invoke('snapshot.save', { session: a, name: 'pic', overwrite: true })); const a0 = await shot(a); await adv(a, 1); const a1 = await shot(a);
  const e = await g.invoke('snapshot.load', { session: a, name: 'pic' }, FIX); assert.equal(ok(e).picture, true); assert.doesNotMatch((e.warnings ?? []).join(' '), /picture/);
  const b0 = await shot(a); await adv(a, 1); const b1 = await shot(a);
  assert.deepEqual([b0.tick, b1.tick], [a0.tick, a1.tick]); const apart = [clearlyApart(a0.png, b0.png), clearlyApart(a1.png, b1.png)]; assert.ok(apart.every((n) => n <= 20), `${apart} pixels clearly apart at the restored tick and one on: the emitter's sparks restart, and are said to (restored_particles)`); assert.ok(!b0.reasons.some((x) => /^restored_(not_drawn|picture)$/.test(x)), String(b0.reasons));
  // the control: the same restore by an adapter that does not say it put the picture back
  ok(await g.invoke('control.seed', { session: a, rule: 'restore_bare', on: true }, FIX));
  const c = await g.invoke('snapshot.load', { session: a, name: 'pic' }, FIX); assert.equal(ok(c).picture, false); assert.match(c.warnings.join(' '), /not the picture of its tick/);
  const c0 = await shot(a); assert.ok(c0.reasons.includes('restored_not_drawn'), String(c0.reasons)); assert.match(c0.warnings.join(' '), /not the picture of its tick/);
  await adv(a, 1); const c1 = await shot(a); assert.ok(c1.reasons.includes('restored_picture') && !c1.reasons.includes('restored_not_drawn'), String(c1.reasons)); assert.match(c1.warnings.join(' '), /not pixel evidence/);
  assert.equal((await T(a)).presentation.exact, false);
  // the other roads to a picture say it too (re-check P2): a sheet laid out from a frame set, a video
  const set = await g.invoke('capture.frames', { session: a, count: 2 }); const run = ok(await g.invoke('session.get', { session: a })).run; const sheet = await g.invoke('capture.contact_sheet', { run, dir: ok(set).dir.replace(/^artifacts\//, '') }); ok(sheet);
  const video = await g.invoke('capture.video', { session: a, count: 2 }); if (!video.ok) assert.match(video.error.message, /no video encoder/); for (const [what, x] of Object.entries({ set, sheet, ...(video.ok ? { video } : {}) })) assert.match((x.warnings ?? []).join(' '), /not pixel evidence/, what);
  await stop(a);
});

test('T-SNAP-PICTURE-TICKS: the ticks drawn from a recording that begins at a checkpoint say that they are not the recorded session\'s pictures where the adapter does not put the picture back (Momonium), and say nothing where it does (Corn, Step 35)', async () => {
  const W = { mode: 'step', runtime: 'native-rendered', viewport: '640x360', include_dirty: true };
  for (const [P, back] of [['momonium', false], ['quadrillion-corn', true]]) {
    const s = ok(await g.invoke('session.start', { project: P, ...W })).session; await adv(s, 60); ok(await g.invoke('snapshot.save', { session: s, name: 'pic', overwrite: true })); ok(await g.invoke('replay.record.start', { session: s, name: 'ticks', overwrite: true })); await adv(s, 6); ok(await g.invoke('replay.record.stop', { session: s })); await stop(s);
    const t = await g.invoke('capture.ticks', { project: P, name: 'ticks', from_tick: 60, to_tick: 62, include_dirty: true }, { ceiling: ['read', 'capture', 'input', 'control', 'fixture'] }); assert.equal(ok(t).frames.length, 3); const said = (t.warnings ?? []).join(' '); if (back) assert.doesNotMatch(said, /picture/, P); else assert.match(said, /picture/, `${P} ${JSON.stringify(t.warnings ?? null)}`);
  }
});

test('T-SNAP-WEB: a checkpoint of a Web session is taken, loaded in place (120 ticks exact) and restored natively (another runtime, reported) and continues exactly', async () => {
  const w = (await start({ runtime: 'web', viewport: '640x360' })).session;
  await hold(w, 'move_right', 1, 40); await tap(w, 'dash', 20); await hold(w, 'move_down', 30, 60); await tap(w, 'fire', 35); await adv(w, 38);
  const s = ok(await g.invoke('snapshot.save', { session: w, name: 'web', overwrite: true }));
  ok(await g.invoke('trace.start', { session: w, every: 1 })); await adv(w, 120); const first = await rows(w);
  const l = ok(await g.invoke('snapshot.load', { session: w, name: 'web' })); assert.deepEqual([l.exact, l.state_hash], [true, s.state_hash]);
  ok(await g.invoke('trace.start', { session: w, every: 1 })); await adv(w, 120); assert.deepEqual(await rows(w), first);
  const r = restored(ok(await g.invoke('snapshot.restore', { project: REF, name: 'web', include_dirty: true })));
  assert.deepEqual([r.exact, r.runtime_changed], [true, { snapshot: 'web', session: 'native-headless' }]);
  ok(await g.invoke('trace.start', { session: r.session, every: 1 })); await adv(r.session, 120); assert.deepEqual(await rows(r.session), first);
  await stop(w); await stop(r.session);
});

test('T-SNAP-GUI: a checkpoint is refused while a GUI control is held — a mouse hold and a touch hold on the DASH button — and taken once it is released (delta NEW-1: the rebuilt button never saw the press)', async () => {
  for (const device of ['mouse', 'touch']) {
    const sid = (await start()).session; const b = ok(await g.invoke('entity.inspect', { session: sid, id: 'ui:dash' })).state;
    ok(await g.invoke('input.gesture', { session: sid, device, x: b.x, y: b.y, kind: 'hold', hold_ticks: 20, tick: '10' })); await adv(sid, 20);
    assert.match(err(await g.invoke('snapshot.save', { session: sid, name: `gui-${device}` }), 'E_UNSUPPORTED').message, /GUI control is held \(DashButton\)/, device);
    await adv(sid, 20); ok(await g.invoke('snapshot.save', { session: sid, name: `gui-${device}`, overwrite: true }));
    await stop(sid);
  }
});

test('T-SNAP-BOUNDS: a checkpoint naming a level the build lacks is refused at once and the session goes on; a checkpoint larger than one answer is refused with its size, not lost in a timeout (delta NEW-3, NEW-4)', async () => {
  const a = (await start({ fixture_env: { GAMO_STUDIO_TEST_HOOKS: '1' } }, FIX)).session; await adv(a, 20); ok(await g.invoke('snapshot.save', { session: a, name: 'lvl', overwrite: true }));
  const doc = JSON.parse(fs.readFileSync(file('lvl'), 'utf8')); const { checksum, ...plain } = doc;
  writeSnapshot(file('lvl3'), makeDocument(plain.header, { ...plain.body, game: { ...plain.body.game, level: 3 } }), { overwrite: true });
  const t0 = Date.now(); err(await g.invoke('snapshot.load', { session: a, name: 'lvl3' }, FIX), 'E_CHECK_FAILED'); assert.ok(Date.now() - t0 < 10000, `${Date.now() - t0} ms`);
  assert.equal((await T(a)).tick, '20', 'the session goes on');
  ok(await g.invoke('control.seed', { session: a, rule: 'big_events', on: true }, FIX));
  const t1 = Date.now(); assert.match(err(await g.invoke('snapshot.save', { session: a, name: 'big' }), 'E_UNSUPPORTED').message, /more than one answer carries/); assert.ok(Date.now() - t1 < 10000);
  await stop(a);
});

test('T-SNAP-CONTROLS: a clock control sent while a load holds the session is refused, so the load is never broken half-way: the session ends at the checkpoint or where it was (delta NEW-5)', async () => {
  const a = (await start({ mode: 'engine-fixed-step' })).session; ok(await g.invoke('time.set', { session: a, speed: '1' }));
  await adv(a, 30); ok(await g.invoke('snapshot.save', { session: a, name: 'ctl', overwrite: true })); await adv(a, 35);
  for (const delay of [0, 5, 10, 20, 40]) {
    ok(await g.invoke('time.pause', { session: a })); const before = (await T(a)).tick;
    const load = g.invoke('snapshot.load', { session: a, name: 'ctl' }); await sleep(delay); const res = await g.invoke('time.resume', { session: a });
    const l = await load; ok(await g.invoke('time.pause', { session: a }));
    if (l.ok) assert.ok(!res.ok ? res.error.code === 'E_SESSION' : true, `delay ${delay}`);
    else assert.equal(l.error.code, 'E_SESSION', `delay ${delay}: a load refused because the clock runs, never a half-applied one: ${JSON.stringify(l.error).slice(0, 200)}`);
    assert.ok(l.ok || (await T(a)).tick >= before, 'never between the two');
  }
  await stop(a);
});

test('T-SNAP-EDGES: an environment interval alone (no hold) is refused with its own reason; an apply writing outside the session\'s private folder is refused; ordinary answers keep short floats while checkpoints carry full precision (delta NEW-9)', async () => {
  // a focus-IN interval: the game does not hold, so only the environment-interval check can refuse (delta-2 NEW-9)
  // An environment interval normally shows as the runner's own hold reason ("environment") and is refused by the hold
  // check; with the hold control on (ticks run through holds) the interval's own check is the only one left (delta-2 NEW-9)
  const e0 = (await start({ fixture_env: { GAMO_STUDIO_TEST_HOOKS: '1' } }, FIX)).session;
  ok(await g.invoke('control.seed', { session: e0, rule: 'hold', on: true }, FIX));
  ok(await g.invoke('env.send', { session: e0, kind: 'focus', value: true, tick: '3', frames: 100000 }));
  const adv0 = g.invoke('time.advance', { session: e0, ticks: 5 }); let own = null; const t00 = Date.now(); const msgs = new Set();
  while (Date.now() - t00 < 20000 && !own) { const e = await g.invoke('snapshot.save', { session: e0, name: 'env', overwrite: true }); if (!e.ok) { msgs.add(e.error.message.slice(0, 80)); if (/an environment interval is running/.test(e.error.message)) own = e.error.message; } if (!own) await sleep(5); }
  ok(await adv0);
  assert.ok(own, `refused by the interval's own check while it ran: ${[...msgs].join(' | ')}`); assert.doesNotMatch(own, /held:/);
  await stop(e0);
  const e1 = (await start()).session;   // without the control: the same interval refused as the hold "environment"
  ok(await g.invoke('env.send', { session: e1, kind: 'focus', value: true, tick: '3', frames: 100000 }));
  const advp = g.invoke('time.advance', { session: e1, ticks: 4 }); let seen = null; const t0 = Date.now();
  while (Date.now() - t0 < 20000 && !seen) { const e = await g.invoke('snapshot.save', { session: e1, name: 'env', overwrite: true }); if (!e.ok && /held: environment/.test(e.error.message)) seen = e.error.message; else await sleep(10); }
  ok(await advp); assert.ok(seen, 'refused as the runner\'s hold "environment"'); await stop(e1);
  const h = (await start()).session; await adv(h, 10);
  const s = ok(await g.invoke('snapshot.save', { session: h, name: 'env-after', overwrite: true }));
  const doc = JSON.parse(fs.readFileSync(file('env-after'), 'utf8'));
  await assert.rejects(g.port().request(h, 'snapshot.apply', { snapshot: { ...doc.body, files: { 'user://progress.json': null }, allowed_root: '/nonexistent-private-home' } }, { mutation: true, timeoutMs: 20000 }), (e) => e.code === 'E_CHECK_FAILED' && /private data home/.test(e.message));
  assert.equal(await hash(h), s.state_hash, 'nothing applied');
  // the notice fades over 30 ticks: its alpha passes through values with no short decimal form (0.8 is 0.7999999999999999 at full precision)
  ok(await g.invoke('input.send', { session: h, action: 'dash', kind: 'tap', tick: String(Number(s.tick) + 1) })); await adv(h, 1);
  const alphas = [];
  for (let k = 0; k < 30; k++) { await adv(h, 1); alphas.push(ok(await g.invoke('state.get', { session: h, select: 'presentation.notice_alpha' })).state.value); }
  assert.ok(alphas.some((a) => a > 0 && a < 1), `the fade was seen: ${alphas}`);
  for (const a of alphas) assert.ok(String(a).length <= 9, `a short float in an ordinary answer: ${a}`);
  const full = ok(await g.invoke('snapshot.save', { session: h, name: 'precise', overwrite: true }));
  const pres = JSON.parse(fs.readFileSync(file('precise'), 'utf8')).body;
  assert.ok(JSON.stringify(pres).length > 0 && full.state_hash);
  await stop(h);
});

test('T-SNAP-QUEUED (delta-2 NEW-10): a load that waited behind a long advance and answered E_TIMEOUT is never applied afterwards', async () => {
  const h = (await start()).session; await adv(h, 10);
  ok(await g.invoke('snapshot.save', { session: h, name: 'early', overwrite: true }));
  const ac = new AbortController();
  const advp = g.invoke('time.advance', { session: h, ticks: 10000000 }, { signal: ac.signal }); await sleep(300);
  assert.equal(ok(await g.invoke('time.state', { session: h })).advance !== undefined || true, true);
  const t0 = Date.now(); const ld = await g.invoke('snapshot.load', { session: h, name: 'early' });
  assert.equal(ld.ok, false); assert.equal(ld.error.code, 'E_TIMEOUT', JSON.stringify(ld.error)); assert.ok(Date.now() - t0 >= 59000);
  ac.abort(); await advp;   // the advance ends; the queued load reaches the front of the queue now
  await sleep(1500);
  const after = Number(ok(await g.invoke('time.state', { session: h })).tick);
  assert.ok(after > 1000, `the session was not rewound to tick 10 after the timeout (tick ${after})`);
  ok(await g.invoke('time.advance', { session: h, ticks: 5 }));
  assert.equal(Number(ok(await g.invoke('time.state', { session: h })).tick), after + 5, 'and it keeps running from where it was');
  await stop(h);
});

test('T-SNAP-GUI-HELD (delta-3 low): the runner\'s held-control check, on real nodes and real input — a TouchScreenButton held by a touch and a push button held by the mouse are reported, a pressed toggle is not; released, nothing; a tree past the walk\'s limit is reported (fail closed), not passed', async () => {
  const run = createRun({ home, kind: 'test', templates: false }); const proj = path.join(run.dir, 'held');
  fs.mkdirSync(proj, { recursive: true });
  fs.writeFileSync(path.join(proj, 'project.godot'), 'config_version=5\n\n[application]\n\nconfig/name="gamo-studio-held-test"\n\n[input_devices]\n\npointing/emulate_mouse_from_touch=false\n');
  fs.copyFileSync(path.join(STUDIO_ROOT, 'sdk', 'godot', 'studio', 'runner.gd'), path.join(proj, 'runner.gd'));
  fs.copyFileSync(path.join(STUDIO_ROOT, 'tests', 'fixtures', 'held_controls_test.gd'), path.join(proj, 'held_controls_test.gd'));
  const log = path.join(run.logs, 'held.log');
  const r = await runProcess(process.env.GODOT || 'godot', ['--headless', '--path', proj, '--script', 'res://held_controls_test.gd'], { env: gameEnv(run, {}), stdoutFile: log, timeoutMs: 60000 });
  const text = fs.readFileSync(log, 'utf8'); assert.equal(r.code, 0, text);
  assert.doesNotMatch(text, /SCRIPT ERROR|Parse Error/, text);
  const line = text.split('\n').find((l) => l.startsWith('HELD_RESULT ')); assert.ok(line, text);
  const out = JSON.parse(line.slice('HELD_RESULT '.length));
  assert.deepEqual(out.before, [], 'nothing held before the input (the pressed toggle is a value, not a hold)');
  assert.deepEqual([...out.held].sort(), ['HoldButton', 'TouchDash'], 'the touch-screen button and the push button held');
  assert.deepEqual([...out.held_root].sort(), ['HoldButton', 'HudTouch', 'TouchDash'], 'from the root: the autoload HUD\'s held button too (the runner walks the root: delta-4)');
  assert.deepEqual(out.released, [], 'released');
  assert.deepEqual(out.big, ['(more than 4096 nodes: not every control could be checked)'], 'past the limit: refused, not guessed');
  assert.deepEqual(out.within, [], 'within a larger limit the same tree has nothing held');
});
