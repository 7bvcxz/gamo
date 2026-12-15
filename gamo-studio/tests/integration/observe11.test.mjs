// Step 11 (#207) acceptance — state inspection, telemetry and event observability on real Godot sessions of
// the reference (headless). Normative: architecture/OBSERVABILITY.md. Measured numbers are reported.
import { tmp } from '../helpers/tmp.mjs';
import { test, after, afterEach } from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import path from 'node:path';
import { Gateway } from '../../src/gateway/gateway.mjs';
import { buildRegistry } from '../../src/gateway/compose.mjs';

const REF = 'gamo-studio-reference-sandbox';
const FIX = { ceiling: ['read', 'capture', 'input', 'control', 'fixture'] };
const HOME = tmp('gs-o11-'); const g = new Gateway({ registry: buildRegistry(), home: HOME });
after(async () => { await g.close(); });
const live = new Set();   // sessions a test started are stopped after it, even when it failed (the gateway allows 4 live)
afterEach(async () => { for (const sid of live) await g.invoke('session.stop', { session: sid }); live.clear(); });
const ok = (e) => { assert.equal(e.ok, true, JSON.stringify(e.error)); return e.result; };
const err = (e, code) => { assert.equal(e.ok, false, 'expected a refusal'); assert.equal(e.error.code, code, JSON.stringify(e.error)); return e.error; };
const sleep = (ms) => new Promise((r) => setTimeout(r, ms));
async function start(extra = {}, opts) { const sid = ok(await g.invoke('session.start', { project: REF, mode: 'step', include_dirty: true, ...extra }, opts)).session; live.add(sid); return sid; }
const stop = (sid) => { live.delete(sid); return g.invoke('session.stop', { session: sid }).then(ok); };
const get = async (sid, select, extra = {}) => ok(await g.invoke('state.get', { session: sid, ...(select ? { select } : {}), ...extra }));
const hash = async (sid) => ok(await g.invoke('state.hash', { session: sid })).sha256;
const send = (sid, action, kind, tick, extra = {}) => g.invoke('input.send', { session: sid, action, kind, tick: String(tick), ...extra }).then(ok);

test('T-OBS-INPUT: input on the reference changes inspectable state and events — a kept read, a move and a dash, then state.diff, events by kind and the player entity agree', async () => {
  const sid = await start();
  const before = ok(await g.invoke('state.keep', { session: sid, select: 'player' }));
  assert.equal(before.class, 'canonical'); assert.equal(before.present, true); assert.match(before.kept.path, /^artifacts\/state\/state-0-/);
  await send(sid, 'move_right', 'hold', 1, { hold_ticks: 30 }); await send(sid, 'dash', 'tap', 10);
  ok(await g.invoke('time.advance', { session: sid, ticks: 40 }));
  const d = ok(await g.invoke('state.diff', { session: sid, from: before.kept.path }));
  const paths = d.changes.map((c) => c.path);
  assert.ok(paths.includes('player.x') && paths.includes('player.dashes'), JSON.stringify(d));
  assert.deepEqual(d.changes.find((c) => c.path === 'player.dashes'), { path: 'player.dashes', before: 0, after: 1 });
  assert.deepEqual([d.from_tick, d.to_tick], ['0', '40']);
  const ev = ok(await g.invoke('events.since', { session: sid, seq: 0, kinds: ['dash'] }));
  assert.deepEqual(ev.events.map((e) => [e.tick, e.kind]), [[10, 'dash']]);
  const pl = ok(await g.invoke('entity.inspect', { session: sid, id: 'player' }));
  const now = await get(sid, 'player');
  assert.deepEqual([pl.found, pl.state.x, pl.state.dashes], [true, now.state.value.x, 1]);
  assert.equal(now.game_clock, '40'); assert.equal(now.presentation_tick, '40'); assert.equal(now.game_seconds, '2/3');
  await stop(sid);
});

test('T-OBS-DECLARED: only declared paths are read (absent is not zero) — undeclared refused, declared-but-absent present: false, classes stated, the projection complete', async () => {
  const sid = await start();
  const schema = ok(await g.invoke('state.schema', { session: sid })); assert.equal(schema.declared, true); assert.equal(schema.projection.version, '1.0.0');
  err(await g.invoke('state.get', { session: sid, select: 'player.z' }), 'E_UNSUPPORTED');
  err(await g.invoke('state.get', { session: sid, select: 'lives' }), 'E_UNSUPPORTED');
  const absent = await get(sid, 'presentation.nope'); assert.deepEqual([absent.present, absent.class, absent.state.value], [false, 'presentation', null]);
  assert.equal((await get(sid, 'presentation.coin_rotation')).class, 'presentation');
  assert.equal((await get(sid, 'wall.toast_visible')).class, 'wall');
  assert.deepEqual([(await get(sid, 'player.x')).unit, (await get(sid, 'player.x')).type], ['px', 'number']);
  // every leaf of the canonical projection is declared, and every declared canonical leaf is there
  const all = (await get(sid)).state; const leaf = (o, p = '') => Object.entries(o).flatMap(([k, v]) => (v && typeof v === 'object' ? leaf(v, `${p}${k}.`) : [`${p}${k}`]));
  const declared = schema.projection.fields.filter((f) => f.class === 'canonical').map((f) => f.path).sort();
  assert.deepEqual(leaf(all).sort(), declared);
  await stop(sid);
});

test('T-OBS-REDACT: private diagnostic values (the save path, the user folder) are masked with a short hash; the rest is readable; nothing of the home folder leaks', async () => {
  const sid = await start();
  const d = await get(sid, 'diagnostic');
  assert.equal(d.redacted, 2); assert.equal(d.state.value.save_file.redacted, true); assert.match(d.state.value.save_file.sha256_12, /^[0-9a-f]{12}$/);
  assert.equal(typeof d.state.value.save_exists, 'boolean');
  assert.ok(!JSON.stringify(d).includes(process.env.HOME), 'no home path in the answer');
  const one = await get(sid, 'diagnostic.user_dir'); assert.deepEqual([one.redacted, one.state.value.redacted], [1, true]);
  await stop(sid);
});

test('T-OBS-ENTITY: stable ids, pages and totals; a collected coin is found: false; a bullet appears with its speed; limits and undeclared kinds refused', async () => {
  const sid = await start({ fixture_env: { GAMO_STUDIO_TEST_HOOKS: '1' } }, FIX);
  const all = ok(await g.invoke('entity.list', { session: sid }));
  assert.equal(all.total, '8'); assert.deepEqual(all.items.map((i) => i.id), ['player', 'exit', 'target', 'coin:Coin0', 'coin:Coin1', 'coin:Coin2', 'ui:dash', 'beacon']); // ui:dash: the on-screen button (Step 13)
  const page = ok(await g.invoke('entity.list', { session: sid, offset: 2, limit: 2 })); assert.deepEqual([page.items.map((i) => i.id), page.truncated], [['target', 'coin:Coin0'], true]);
  err(await g.invoke('entity.list', { session: sid, kind: 'dragon' }), 'E_UNSUPPORTED');
  err(await g.invoke('entity.list', { session: sid, limit: 1001 }), 'E_SCHEMA');
  await send(sid, 'move_right', 'hold', 1, { hold_ticks: 47 }); await send(sid, 'move_up', 'hold', 48, { hold_ticks: 27 }); await send(sid, 'fire', 'tap', 80);
  ok(await g.invoke('time.advance', { session: sid, ticks: 82 }));
  assert.equal((await get(sid, 'coins')).state.value, 1);
  assert.deepEqual(ok(await g.invoke('entity.inspect', { session: sid, id: 'coin:Coin0' })), { tick: '82', id: 'coin:Coin0', found: false, generation: 1, scene: 'res://main.tscn', state: {} });
  const b = ok(await g.invoke('entity.list', { session: sid, kind: 'bullet' })); assert.equal(b.total, '1');
  const bi = ok(await g.invoke('entity.inspect', { session: sid, id: b.items[0].id })); assert.deepEqual([bi.found, bi.state.vx], [true, 720]);
  assert.equal(ok(await g.invoke('entity.inspect', { session: sid, id: 'coin:Nothing' })).found, false);
  // an adapter that answers more than a page is cut to the page by the runner, and the page says so
  ok(await g.invoke('control.seed', { session: sid, rule: 'entity_overflow', on: true }, FIX));
  const cut = ok(await g.invoke('entity.list', { session: sid, limit: 2 })); assert.deepEqual([cut.items.length, cut.truncated], [2, true]);
  await stop(sid);
});

test('T-OBS-EVENTS: the game keeps 256 events — reads say which were lost, page with next_seq without gaps or repeats, filter by kind, tail', async () => {
  const sid = await start();
  ok(await g.invoke('input.batch', { session: sid, inputs: Array.from({ length: 300 }, (_, i) => ({ action: 'mark', kind: 'tap', tick: String(2 * i + 1) })) }));
  ok(await g.invoke('time.advance', { session: sid, ticks: 610 }));
  const head = ok(await g.invoke('events.since', { session: sid, seq: 0, limit: 1000 }));
  assert.equal(head.events.length, 256); assert.equal(head.lost, head.oldest_seq - 1); assert.ok(head.lost >= 44, JSON.stringify({ lost: head.lost, last: head.last_seq }));
  const seen = []; let seq = head.oldest_seq - 1; let pages = 0;
  for (;;) { const p = ok(await g.invoke('events.since', { session: sid, seq, limit: 50 })); pages++; seen.push(...p.events.map((e) => e.seq)); seq = p.next_seq; if (!p.truncated) break; }
  assert.deepEqual(seen, Array.from({ length: 256 }, (_, i) => head.oldest_seq + i), 'pages cover the window once, in order'); assert.equal(pages, 6);
  const marks = ok(await g.invoke('events.since', { session: sid, seq: 0, kinds: ['mark'] })); assert.ok(marks.events.every((e) => e.kind === 'mark'));
  const tail = ok(await g.invoke('events.tail', { session: sid, limit: 3 })); assert.deepEqual(tail.events.map((e) => e.seq), [head.last_seq - 2, head.last_seq - 1, head.last_seq]);
  err(await g.invoke('events.since', { session: sid, seq: 0, limit: 1001 }), 'E_SCHEMA');
  await stop(sid);
});

test('T-OBS-SUBSCRIBE: a subscription is answered by the runtime when an event happens (no polling), times out empty, continues from its cursor; a cursor of another session is refused and events never cross sessions', async (t) => {
  const a = await start(); const b = await start();
  let t0 = Date.now(); const idle = ok(await g.invoke('events.subscribe', { session: a, wait_ms: 1500 }));
  assert.deepEqual([idle.timed_out, idle.events.length], [true, 0]); assert.ok(Date.now() - t0 >= 1400, 'waited');
  await send(a, 'dash', 'tap', 5);
  const pending = g.invoke('events.subscribe', { session: a, cursor: idle.cursor, kinds: ['dash'], wait_ms: 15000 });
  const pendingB = g.invoke('events.subscribe', { session: b, wait_ms: 2500 });
  await sleep(300); t0 = Date.now(); ok(await g.invoke('time.advance', { session: a, ticks: 10 }));
  const got = ok(await pending); const lat = Date.now() - t0;
  t.diagnostic(`answered ${lat} ms after the advance began`);
  assert.deepEqual(got.events.map((e) => [e.tick, e.kind]), [[5, 'dash']]); assert.equal(got.timed_out, false); assert.ok(lat < 3000);
  const gb = ok(await pendingB); assert.deepEqual([gb.events.length, gb.timed_out], [0, true], 'session b saw none of a\'s events');
  err(await g.invoke('events.subscribe', { session: b, cursor: got.cursor, wait_ms: 0 }), 'E_SCHEMA');
  const next = ok(await g.invoke('events.subscribe', { session: a, cursor: got.cursor, kinds: ['dash'], wait_ms: 0 })); assert.deepEqual([next.events.length, next.timed_out], [0, true], 'the cursor continues after the dash');
  err(await g.invoke('events.subscribe', { session: a, wait_ms: 30000 }), 'E_SCHEMA');
  const ra = ok(await g.invoke('runtime.inspect', { session: a })); const rb = ok(await g.invoke('runtime.inspect', { session: b }));
  assert.ok(ra.runtime.events_delivered >= 1); assert.equal(rb.runtime.events_delivered, 0); assert.notEqual(ra.session.pid, rb.session.pid);
  await stop(a); await stop(b);
});

test('T-OBS-TORN: reads while the clock runs at max are snapshots of one tick — the idle-phase coin spin and the physics-phase shader uniform both match the tick of the read (reads arriving between a tick\'s physics and idle phases are answered after its idle phase)', async (t) => {
  const sid = await start({ mode: 'engine-fixed-step' });
  ok(await g.invoke('time.set', { session: sid, speed: 'max' })); ok(await g.invoke('time.resume', { session: sid }));
  const bad = []; let n = 0; const TAU = 2 * Math.PI;
  const t0 = Date.now();
  while (Date.now() - t0 < 6000 && n < 400) {
    const r = await get(sid, 'presentation'); n++;
    const tk = Number(r.tick); const v = r.state.value;
    const want = ((tk % 60) / 60) * TAU; const dc = Math.abs(((v.coin_rotation - want + TAU / 2) % TAU + TAU) % TAU - TAU / 2);
    if (dc > 1e-4 || Math.abs(v.pulse_game_time - tk / 60) > 1e-5) bad.push([tk, v.coin_rotation, v.pulse_game_time]);
  }
  const rt = ok(await g.invoke('runtime.inspect', { session: sid })).runtime;
  ok(await g.invoke('time.pause', { session: sid })); await stop(sid);
  t.diagnostic(`${n} reads, ${rt.reads_deferred} deferred to the next tick boundary, ${bad.length} torn`);
  assert.deepEqual(bad.slice(0, 5), [], `${bad.length} of ${n} reads mixed two ticks`);
  assert.ok(n >= 100 && rt.reads_deferred > 0, `reads ${n}, deferred ${rt.reads_deferred}`);
});

test('T-OBS-READONLY: 600 reads of every kind at a paused tick change nothing — the state hash, the tick and the game clock are the same before and after', async () => {
  const sid = await start(); await send(sid, 'move_right', 'hold', 1, { hold_ticks: 20 }); ok(await g.invoke('time.advance', { session: sid, ticks: 50 }));
  const h0 = await hash(sid); const s0 = await get(sid);
  const reads = [() => get(sid), () => get(sid, 'presentation'), () => get(sid, 'wall'), () => get(sid, 'diagnostic'), () => get(sid, 'player', { detail: 'summary' }),
    () => g.invoke('entity.list', { session: sid }).then(ok), () => g.invoke('entity.inspect', { session: sid, id: 'player' }).then(ok), () => g.invoke('events.since', { session: sid, seq: 0 }).then(ok),
    () => g.invoke('events.tail', { session: sid }).then(ok), () => g.invoke('runtime.inspect', { session: sid }).then(ok), () => g.invoke('state.schema', { session: sid }).then(ok), () => hash(sid)];
  for (let i = 0; i < 600; i++) await reads[i % reads.length]();
  assert.equal(await hash(sid), h0); const s1 = await get(sid); assert.deepEqual([s1.tick, s1.game_clock, s1.state], [s0.tick, s0.game_clock, s0.state]);
  await stop(sid);
});

test('T-OBS-COST: with nothing observing, a tick costs less than half the work of a state hash (measured against a trace of one hash per tick, medians of 3 runs of 60,000 ticks at max); a 50 Hz reader costs under 20 %; the per-tick work counter is 0', async (t) => {
  const run = async (setup) => {
    const sid = await start({ mode: 'engine-fixed-step' }); ok(await g.invoke('time.set', { session: sid, speed: 'max' }));
    const stopReader = setup ? await setup(sid) : null;
    const rt0 = ok(await g.invoke('runtime.inspect', { session: sid })).runtime;
    const r = ok(await g.invoke('time.advance', { session: sid, ticks: 60000 }));
    const rt1 = ok(await g.invoke('runtime.inspect', { session: sid })).runtime;   // the runner's time over the advance alone
    if (stopReader) await stopReader();
    const rt = ok(await g.invoke('runtime.inspect', { session: sid })).runtime; await stop(sid);
    const calls = rt.adapter_read_calls ?? {};
    return { ticks_per_s: Math.round(Number(r.executed_in_request) / (r.request.wall_ms / 1000)), work: rt.observation_work_ticks, reads: rt.reads + rt.reads_deferred,
      hashes: calls.state_hash ?? null, projections: calls.project ?? null,
      // the runner's own time over the advance (Step 11 delta H-2): per iteration, and its share of the wall time
      runner_us: Number(((Number(rt1.runner_us) - Number(rt0.runner_us)) / Math.max(1, Number(rt1.runner_iterations) - Number(rt0.runner_iterations))).toFixed(2)),
      runner_share: Number(((Number(rt1.runner_us) - Number(rt0.runner_us)) / (r.request.wall_ms * 1000)).toFixed(3)) };
  };
  const median = async (setup) => { const xs = [await run(setup), await run(setup), await run(setup)].sort((a, b) => a.ticks_per_s - b.ticks_per_s); return xs[1]; };
  const reader = async (sid) => { let on = true; const loop = (async () => { while (on) { await get(sid, 'player'); await sleep(20); } })(); return async () => { on = false; await loop; }; };
  const rows = {
    idle: await median(null),
    trace_every_tick: await median(async (sid) => { ok(await g.invoke('trace.start', { session: sid, every: 1 })); return null; }),
    reader_50hz: await median(reader),
    subscription: await run(async (sid) => { const p = g.invoke('events.subscribe', { session: sid, kinds: ['menu'], wait_ms: 20000 }); return async () => { await p; }; }),
  };
  t.diagnostic(JSON.stringify(rows));
  // the yardstick is in the same run: a state hash every tick; an always-on hash (or worse) with nothing observing fails this
  assert.ok(rows.idle.ticks_per_s > 1.4 * rows.trace_every_tick.ticks_per_s, `idle ${rows.idle.ticks_per_s} vs one hash per tick ${rows.trace_every_tick.ticks_per_s}`);
  assert.ok(rows.reader_50hz.ticks_per_s > 0.8 * rows.idle.ticks_per_s && rows.reader_50hz.reads >= 20, `a 50 Hz reader: ${JSON.stringify(rows.reader_50hz)}`);
  assert.deepEqual([rows.idle.work, rows.reader_50hz.work], [0, 0], 'nothing per tick when nothing observes; reads are answered between ticks');
  // the runner's own share of an idle iteration is a budget (Step 11 delta H-2): measured 0.574–0.576 on the reference;
  // the review's 150-addition loop in the runner made it 0.609. Raising it is a decision, not a test edit.
  assert.ok(rows.idle.runner_share <= 0.60, `the runner's share of an idle iteration: ${rows.idle.runner_share} (${rows.idle.runner_us} µs)`);
  // the adapter counts every call of its read functions, whoever makes it: idle makes none (an always-on hash is caught here)
  assert.deepEqual([rows.idle.hashes, rows.idle.projections], [0, 0], `idle read calls: ${JSON.stringify(rows.idle)}`);
  assert.ok(rows.trace_every_tick.hashes >= 60000 && rows.reader_50hz.projections <= rows.reader_50hz.reads + 2, 'calls are what was asked for');
  assert.ok(rows.trace_every_tick.work >= 60000 && rows.subscription.work > 0, 'a trace and a subscription are the per-tick costs, and are counted');
});

test('T-OBS-LIMITS: selector depth, page sizes, wait and result size are bounded; a result over max_bytes is its summary, marked truncated; a kept read of another session cannot be diffed', async () => {
  const a = await start(); const b = await start();
  err(await g.invoke('state.get', { session: a, select: 'a.b.c.d.e.f.g.h.i' }), 'E_SCHEMA');
  const full = await get(a); const size = Buffer.byteLength(JSON.stringify(full.state));
  const fits = await get(a, undefined, { max_bytes: size + 64 }); assert.deepEqual([fits.truncated, fits.state], [false, full.state], `${size} bytes fit`);
  for (const bound of [64, Math.floor(size / 3), Math.floor(size / 2)]) {   // the bound is a bound (review M-5): the summary, cut to the keys that fit, says what it cut
    const cut = await get(a, undefined, { max_bytes: bound });
    assert.equal(cut.truncated, true); assert.ok(Buffer.byteLength(JSON.stringify(cut.state)) <= bound, `${bound}: ${JSON.stringify(cut.state).length} bytes`);
    assert.equal(cut.keys_total, Object.keys(full.state).length); assert.equal(Object.keys(cut.state).length, cut.keys_returned);
  }
  err(await g.invoke('state.get', { session: a, max_bytes: 63 }), 'E_SCHEMA'); err(await g.invoke('state.get', { session: a, max_bytes: 900001 }), 'E_SCHEMA');
  const s = await get(a, 'player', { detail: 'summary' }); assert.equal(s.detail, 'summary');
  const sumAll = await get(a, undefined, { detail: 'summary' }); assert.deepEqual(sumAll.state.player, { _type: 'object', _keys: 7 });
  const kept = ok(await g.invoke('state.keep', { session: a, select: 'player' }));
  // a kept read changed afterwards is refused by its checksum; a malformed one is not a kept read (review L-4)
  const file = path.join(HOME, 'runs', ok(await g.invoke('session.get', { session: a })).run, kept.kept.path);
  const j = JSON.parse(fs.readFileSync(file, 'utf8')); j.state.value.x = 999; fs.writeFileSync(path.join(path.dirname(file), 'state-0-forged.json'), JSON.stringify(j));
  fs.writeFileSync(path.join(path.dirname(file), 'state-0-broken.json'), '{"select":');
  err(await g.invoke('state.diff', { session: a, from: 'artifacts/state/state-0-forged.json' }), 'E_CHECK_FAILED');
  err(await g.invoke('state.diff', { session: a, from: 'artifacts/state/state-0-broken.json' }), 'E_SCHEMA');
  const e = await g.invoke('state.diff', { session: b, from: kept.kept.path }); assert.equal(e.ok, false); assert.ok(['E_PATH', 'E_SCHEMA'].includes(e.error.code), JSON.stringify(e.error));
  err(await g.invoke('state.diff', { session: a, from: '../../../etc/passwd' }), 'E_PATH');
  await stop(a); await stop(b);
});

test('T-OBS-TRACE (review H-1): the trace is a ring of at most 20,000 rows read in pages — 25,000 traced ticks keep the newest, the dropped rows are counted, pages of 2,000 without gaps', async () => {
  const sid = await start({ mode: 'engine-fixed-step' }); ok(await g.invoke('time.set', { session: sid, speed: 'max' }));
  ok(await g.invoke('trace.start', { session: sid, every: 1 })); ok(await g.invoke('time.advance', { session: sid, ticks: 25000 }));
  let since = 0; let n = 0; let first = null; let prev = null; let lost = null;
  for (;;) {
    const p = ok(await g.invoke('trace.get', { session: sid, since, limit: 2000 })); if (lost === null) lost = p.lost;
    for (const r of p.rows) { if (prev !== null) assert.equal(r.seq, prev + 1); prev = r.seq; first ??= r.seq; n++; }
    since = p.next; if (!p.truncated) break;
  }
  assert.ok(n > 18000 && n <= 20000, `${n} rows held (the ring drops a tenth at a time)`); assert.equal(lost, first - 1, 'the rows the ring dropped are counted'); assert.equal(prev, 25000);
  await stop(sid);
});

test('T-OBS-ROTATE (reviews M-2, M-3, L-2, L-3, L-9, L-10): ids are scoped to a scene generation; a cursor past the last event is refused; an id cursor pages a live set; reads during a level change wait for it; several paths of one tick in one read', async () => {
  const sid = await start();
  let tk = 1; for (const [a, n] of [['move_right', 47], ['move_up', 27], ['move_down', 54], ['move_right', 80], ['move_up', 54], ['move_down', 27], ['move_right', 54]]) { await send(sid, a, 'hold', tk, { hold_ticks: n }); tk += n; }
  const l1 = ok(await g.invoke('entity.list', { session: sid, kind: 'coin' })); assert.equal(l1.generation, 1);
  const p1 = ok(await g.invoke('entity.list', { session: sid, kind: 'coin', limit: 1 }));
  ok(await g.invoke('time.advance', { session: sid, ticks: 80 }));
  const p2 = ok(await g.invoke('entity.list', { session: sid, kind: 'coin', limit: 1, after_id: p1.items[0].id }));
  assert.deepEqual(p2.items.map((x) => x.id), ['coin:Coin1'], 'after a collected coin, the next one');
  const p3 = ok(await g.invoke('entity.list', { session: sid, kind: 'coin', limit: 1, after_id: 'coin:Coin1' }));
  assert.deepEqual(p3.items.map((x) => x.id), ['coin:Coin2'], 'the cursor continues; offset 1 would have given Coin2 only by luck, offset 0 Coin1 again');
  const last = ok(await g.invoke('events.tail', { session: sid, limit: 1 })).last_seq;
  err(await g.invoke('events.since', { session: sid, seq: last + 5 }), 'E_SCHEMA');
  err(await g.invoke('events.subscribe', { session: sid, cursor: `${sid}:${last + 5}`, wait_ms: 0 }), 'E_SCHEMA');
  const both = ok(await g.invoke('state.get', { session: sid, selects: ['tick', 'presentation.coin_rotation', 'player.x'] }));
  assert.deepEqual(Object.keys(both.states).sort(), ['player.x', 'presentation.coin_rotation', 'tick']); assert.equal(String(both.states.tick.value), both.tick);
  // through the level change at 1x: reads see no "reattaching" refusal
  ok(await g.invoke('time.set', { session: sid, mode: 'engine-fixed-step', speed: '1' }));
  const adv = g.invoke('time.advance', { session: sid, until: { path: 'level', op: '>=', value: 2 }, max_ticks: 1000 });
  let refused = 0; let reads = 0; let done = false; adv.then(() => { done = true; });
  while (!done) { const e = await g.invoke('state.get', { session: sid, select: 'tick' }); reads++; if (!e.ok) refused++; }
  ok(await adv); assert.equal(refused, 0, `${refused} of ${reads} reads refused across the level change`);
  const l2 = ok(await g.invoke('entity.inspect', { session: sid, id: 'coin:Coin0', generation: l1.generation }));
  assert.deepEqual([l2.found, l2.scene_changed], [false, true], 'coin:Coin0 of level 1 is not level 2\'s coin:Coin0');
  assert.equal(ok(await g.invoke('entity.inspect', { session: sid, id: 'coin:Coin0' })).generation, 2);
  await stop(sid);
});

test('T-OBS-PRIVATE and T-OBS-SUBS (reviews M-4, M-6, L-1): no answer carries the machine\'s home folder; subscriptions are capped per session; no coin left means no coin_rotation', async () => {
  const s = ok(await g.invoke('session.start', { project: REF, mode: 'step', include_dirty: true })); const sid = s.session; live.add(sid);
  const home = process.env.HOME;
  assert.match(s.user_data_dir, /^<studio-home>\//); assert.ok(!JSON.stringify(ok(await g.invoke('session.probe', { session: sid }))).includes(home));
  const e = await g.invoke('state.diff', { session: sid, from: '../../../../x.json' }); assert.equal(e.ok, false); assert.ok(!JSON.stringify(e.error).includes(home), JSON.stringify(e.error));
  const subs = Array.from({ length: 64 }, () => g.invoke('events.subscribe', { session: sid, kinds: ['menu'], wait_ms: 3000 }));
  await sleep(500); err(await g.invoke('events.subscribe', { session: sid, wait_ms: 100 }), 'E_SESSION');
  assert.ok((await Promise.all(subs)).every((x) => x.ok && x.result.timed_out));
  assert.equal((await get(sid, 'presentation.coin_rotation')).present, true);
  await send(sid, 'move_right', 'hold', 1, { hold_ticks: 47 }); await send(sid, 'move_up', 'hold', 48, { hold_ticks: 27 }); await send(sid, 'move_down', 'hold', 75, { hold_ticks: 54 }); await send(sid, 'move_right', 'hold', 129, { hold_ticks: 80 }); await send(sid, 'move_up', 'hold', 209, { hold_ticks: 54 });
  ok(await g.invoke('time.advance', { session: sid, ticks: 265 })); assert.equal((await get(sid, 'coins')).state.value, 3);
  const cr = await get(sid, 'presentation.coin_rotation'); assert.deepEqual([cr.present, cr.state.value], [false, null], 'every coin collected: absent, not 0');
  await stop(sid);
});

test('T-OBS-READONLY-RUN (review H-3): the game run with a storm of every read kind (every entity, presentation, wall, diagnostic, events, schema, runtime) between ticks is the run without reads — the same state hash at every tick through the level change and the same rendered frames', async (t) => {
  const route = [['move_right', 47], ['move_up', 27], ['move_down', 54], ['move_right', 80], ['move_up', 54], ['move_down', 27], ['move_right', 54]];
  const run = async (storm) => {
    const sid = (await start({ runtime: 'native-rendered', viewport: '640x360' })); let tk = 1; for (const [a, n] of route) { await send(sid, a, 'hold', tk, { hold_ticks: n }); tk += n; }
    ok(await g.invoke('trace.start', { session: sid, every: 1 })); const frames = [];
    for (let at = 0; at < 400; at += 20) {
      if (storm) {
        for (const e of ok(await g.invoke('entity.list', { session: sid })).items) ok(await g.invoke('entity.inspect', { session: sid, id: e.id }));
        for (const sel of ['presentation', 'wall', 'diagnostic', 'player']) await get(sid, sel);
        ok(await g.invoke('events.tail', { session: sid })); ok(await g.invoke('state.schema', { session: sid })); ok(await g.invoke('runtime.inspect', { session: sid })); await hash(sid);
      }
      ok(await g.invoke('time.advance', { session: sid, ticks: 20 }));
      if (at === 100 || at === 240) frames.push(ok(await g.invoke('capture.frames', { session: sid, count: 1 })).frames[0].sha256);
    }
    const rows = []; let since = 0; for (;;) { const p = ok(await g.invoke('trace.get', { session: sid, since })); rows.push(...p.rows.map((r) => [r.tick, r.sha256])); since = p.next; if (!p.truncated) break; }
    const level = (await get(sid, 'level')).state.value; await stop(sid);
    return { rows, frames, level };
  };
  const quiet = await run(false); const stormy = await run(true);
  t.diagnostic(`${quiet.rows.length} ticks compared; level ${quiet.level}`);
  assert.equal(quiet.level, 2); assert.deepEqual(stormy.rows, quiet.rows); assert.deepEqual(stormy.frames, quiet.frames);
});

test('T-OBS-KEEP (Step 11 delta L-4, NEW-8): a kept read edited with its inner checksum recomputed is refused (the hash recorded when it was kept lives apart); concurrent keeps never pass the quota together', async () => {
  const { hashOf } = await import('../../src/core/canonical.mjs');
  const sid = await start(); ok(await g.invoke('time.advance', { session: sid, ticks: 5 }));
  const k = ok(await g.invoke('state.keep', { session: sid, select: 'player' }));
  const run = ok(await g.invoke('session.get', { session: sid })).run; const f = path.join(HOME, 'runs', run, k.kept.path);
  const j = JSON.parse(fs.readFileSync(f, 'utf8')); j.state.value.x = 12345; j.state_sha256 = hashOf(j.state);
  fs.chmodSync(f, 0o644); fs.writeFileSync(f, JSON.stringify(j));
  assert.match(err(await g.invoke('state.diff', { session: sid, from: k.kept.path }), 'E_CHECK_FAILED').message, /not the read that was kept/);
  process.env.GAMO_STUDIO_KEEP_MAX = '4';
  try {
    const rs = await Promise.all(Array.from({ length: 8 }, () => g.invoke('state.keep', { session: sid, select: 'coins' })));
    assert.equal(rs.filter((e) => e.ok).length, 3, 'one was kept before: 3 more fit under 4');
    assert.ok(rs.filter((e) => !e.ok).every((e) => e.error.code === 'E_SESSION'));
  } finally { delete process.env.GAMO_STUDIO_KEEP_MAX; }
});

test('T-OBS-BOUNDS (Step 11 delta NEW-1, NEW-2, NEW-5, NEW-6): reads with no scene end at 2 s, counted once; Korean event data is cut in bytes, an oversized event travels as a stub a cursor can pass; the late-frame node is not among root\'s children; trace.get past its last row is refused', async () => {
  const s = await start({ fixture_env: { GAMO_STUDIO_TEST_HOOKS: '1' } }, FIX);
  ok(await g.invoke('time.advance', { session: s, ticks: 5 }));
  ok(await g.invoke('control.seed', { session: s, rule: 'big_events', on: true }, FIX));
  for (const [cmd, args] of [['events.since', { seq: 0, limit: 1000 }], ['events.since', { seq: 0, limit: 150 }], ['events.tail', { limit: 1000 }]]) {
    const e = await g.invoke(cmd, { session: s, ...args }); assert.equal(e.ok, true, `${cmd} ${JSON.stringify(args)}: ${JSON.stringify(e.error)?.slice(0, 200)}`);
    assert.ok(Buffer.byteLength(JSON.stringify(e.result)) < 1024 * 1024, `${cmd} under the wire limit`);
  }
  let seq = 0; let stub = null; let pages = 0;
  for (; pages < 40; pages++) { const p = ok(await g.invoke('events.since', { session: s, seq, limit: 1000 })); stub ??= p.events.find((x) => x.oversized); if (p.next_seq === seq || !p.truncated && p.next_seq >= p.last_seq) { seq = p.next_seq; break; } seq = p.next_seq; }
  assert.ok(stub && stub.bytes > 262144, `the 360 KB event is a stub with its size: ${JSON.stringify(stub)}`);
  assert.equal(seq, ok(await g.invoke('events.tail', { session: s, limit: 1 })).last_seq, 'paging passed every event, the oversized one included');
  const rt = ok(await g.invoke('runtime.inspect', { session: s })).runtime; assert.equal(rt.root_children.at(-1), 'Main', `root's last child is the game's scene: ${rt.root_children}`);
  ok(await g.invoke('trace.start', { session: s, every: 1 })); ok(await g.invoke('time.advance', { session: s, ticks: 3 }));
  err(await g.invoke('trace.get', { session: s, since: 999 }), 'E_SCHEMA');
  // the game frees its scene and adds none: a read waits at most 2 s, then E_SESSION, and is counted once
  ok(await g.invoke('control.seed', { session: s, rule: 'unload', on: true }, FIX));
  const t0 = Date.now(); const r = await g.invoke('state.get', { session: s, select: 'coins' });
  assert.equal(r.ok, false); assert.equal(r.error.code, 'E_SESSION', JSON.stringify(r.error)); assert.ok(Date.now() - t0 < 6000, `${Date.now() - t0} ms`);
  const after = ok(await g.invoke('runtime.inspect', { session: s })).runtime; assert.equal(after.deferred_reads_pending, 0); assert.ok(after.reads_deferred <= rt.reads_deferred + 2, `counted once: ${after.reads_deferred} vs ${rt.reads_deferred}`);
});
