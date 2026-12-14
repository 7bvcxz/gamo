// Step 11 (#207) acceptance — state inspection, telemetry and event observability on real Godot sessions of
// the reference (headless). Normative: architecture/OBSERVABILITY.md. Measured numbers are reported.
import { tmp } from '../helpers/tmp.mjs';
import { test, after } from 'node:test';
import assert from 'node:assert/strict';
import { Gateway } from '../../src/gateway/gateway.mjs';
import { buildRegistry } from '../../src/gateway/compose.mjs';

const REF = 'gamo-studio-reference-sandbox';
const FIX = { ceiling: ['read', 'capture', 'input', 'control', 'fixture'] };
const g = new Gateway({ registry: buildRegistry(), home: tmp('gs-o11-') });
after(async () => { await g.close(); });
const ok = (e) => { assert.equal(e.ok, true, JSON.stringify(e.error)); return e.result; };
const err = (e, code) => { assert.equal(e.ok, false, 'expected a refusal'); assert.equal(e.error.code, code, JSON.stringify(e.error)); return e.error; };
const sleep = (ms) => new Promise((r) => setTimeout(r, ms));
async function start(extra = {}) { return ok(await g.invoke('session.start', { project: REF, mode: 'step', include_dirty: true, ...extra })).session; }
const stop = (sid) => g.invoke('session.stop', { session: sid }).then(ok);
const get = async (sid, select, extra = {}) => ok(await g.invoke('state.get', { session: sid, ...(select ? { select } : {}), ...extra }));
const hash = async (sid) => ok(await g.invoke('state.hash', { session: sid })).sha256;
const send = (sid, action, kind, tick, extra = {}) => g.invoke('input.send', { session: sid, action, kind, tick: String(tick), ...extra }).then(ok);

test('T-OBS-INPUT: input on the reference changes inspectable state and events — a kept read, a move and a dash, then state.diff, events by kind and the player entity agree', async () => {
  const sid = await start();
  const before = await get(sid, 'player', { keep: true });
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
  const sid = await start();
  const all = ok(await g.invoke('entity.list', { session: sid }));
  assert.equal(all.total, '6'); assert.deepEqual(all.items.map((i) => i.id), ['player', 'exit', 'target', 'coin:Coin0', 'coin:Coin1', 'coin:Coin2']);
  const page = ok(await g.invoke('entity.list', { session: sid, offset: 2, limit: 2 })); assert.deepEqual([page.items.map((i) => i.id), page.truncated], [['target', 'coin:Coin0'], true]);
  err(await g.invoke('entity.list', { session: sid, kind: 'dragon' }), 'E_UNSUPPORTED');
  err(await g.invoke('entity.list', { session: sid, limit: 1001 }), 'E_SCHEMA');
  await send(sid, 'move_right', 'hold', 1, { hold_ticks: 47 }); await send(sid, 'move_up', 'hold', 48, { hold_ticks: 27 }); await send(sid, 'fire', 'tap', 80);
  ok(await g.invoke('time.advance', { session: sid, ticks: 82 }));
  assert.equal((await get(sid, 'coins')).state.value, 1);
  assert.deepEqual(ok(await g.invoke('entity.inspect', { session: sid, id: 'coin:Coin0' })), { tick: '82', id: 'coin:Coin0', found: false, state: {} });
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

test('T-OBS-COST: with nothing observing, observation does no per-tick work (0 ticks of work in 6,000) and throughput is measured with and without a 50 Hz reader; a trace or a subscription is what costs', async (t) => {
  const run = async (setup) => {
    const sid = await start({ mode: 'engine-fixed-step' }); ok(await g.invoke('time.set', { session: sid, speed: 'max' }));
    const stopReader = setup ? await setup(sid) : null;
    const r = ok(await g.invoke('time.advance', { session: sid, ticks: 6000 }));
    if (stopReader) await stopReader();
    const rt = ok(await g.invoke('runtime.inspect', { session: sid })).runtime; await stop(sid);
    return { ticks_per_s: Math.round(Number(r.executed_in_request) / (r.request.wall_ms / 1000)), work: rt.observation_work_ticks, reads: rt.reads + rt.reads_deferred };
  };
  const rows = {
    idle: await run(null),
    reader_50hz: await run(async (sid) => { let on = true; const loop = (async () => { while (on) { await get(sid, 'player'); await sleep(20); } })(); return async () => { on = false; await loop; }; }),
    trace_every_tick: await run(async (sid) => { ok(await g.invoke('trace.start', { session: sid, every: 1 })); return null; }),
    subscription: await run(async (sid) => { const p = g.invoke('events.subscribe', { session: sid, kinds: ['menu'], wait_ms: 20000 }); return async () => { await p; }; }),
  };
  t.diagnostic(JSON.stringify(rows));
  assert.equal(rows.idle.work, 0, 'nothing observing: no per-tick observation work');
  assert.equal(rows.reader_50hz.work, 0, 'reads are answered between ticks: a reader adds no per-tick work');
  assert.ok(rows.trace_every_tick.work >= 6000 && rows.subscription.work > 0, 'a trace and a subscription are the per-tick costs, and are counted');
  assert.ok(rows.idle.ticks_per_s > 600 && rows.reader_50hz.ticks_per_s > 600);
});

test('T-OBS-LIMITS: selector depth, page sizes, wait and result size are bounded; a result over max_bytes is its summary, marked truncated; a kept read of another session cannot be diffed', async () => {
  const a = await start(); const b = await start();
  err(await g.invoke('state.get', { session: a, select: 'a.b.c.d.e.f.g.h.i' }), 'E_SCHEMA');
  const full = await get(a); const size = Buffer.byteLength(JSON.stringify(full.state));
  const fits = await get(a, undefined, { max_bytes: size }); assert.deepEqual([fits.truncated, fits.state], [false, full.state], `${size} bytes fit in ${size}`);
  const cut = await get(a, undefined, { max_bytes: 64 }); assert.equal(cut.truncated, true); assert.deepEqual(cut.state.player, { _type: 'object', _keys: 7 }, 'over the bound: the summary, marked');
  err(await g.invoke('state.get', { session: a, max_bytes: 63 }), 'E_SCHEMA');
  const s = await get(a, 'player', { detail: 'summary' }); assert.equal(s.detail, 'summary');
  const sumAll = await get(a, undefined, { detail: 'summary' }); assert.deepEqual(sumAll.state.player, { _type: 'object', _keys: 7 });
  const kept = await get(a, 'player', { keep: true });
  const e = await g.invoke('state.diff', { session: b, from: kept.kept.path }); assert.equal(e.ok, false); assert.ok(['E_PATH', 'E_SCHEMA'].includes(e.error.code), JSON.stringify(e.error));
  err(await g.invoke('state.diff', { session: a, from: '../../../etc/passwd' }), 'E_PATH');
  await stop(a); await stop(b);
});
