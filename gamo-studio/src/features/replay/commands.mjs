// replay.* (Step 13, architecture/REPLAY.md): record a session's applied inputs and per-tick hashes from a
// checkpoint (a fresh start or a QA checkpoint), play them back in a new isolated session at any speed,
// compare tick by tick and name the first divergence, and seek by restore + replay (never by running
// physics backwards). A replay that used privileged edits (control.seed) is a fixture replay, labelled.
import fs from 'node:fs';
import path from 'node:path';
import crypto from 'node:crypto';
import { withMeta, createAjv } from '../../registry/registry.mjs';
import { STUDIO_ROOT } from '../../core/paths.mjs';
import { StudioError } from '../../core/errors.mjs';
import { SID, TICK, obj, sessionPort, sessionMeta } from '../../core/sessionargs.mjs';
import { replayPath, makeReplay, writeReplay, readReplay, compareRuns, listReplays } from '../../core/replays.mjs';
import { snapshotPath, makeDocument, writeSnapshot } from '../../core/snapshots.mjs';
import { studioHome } from '../../workspace/home.mjs';

const homeOf = (ctx) => ctx.home ?? studioHome();
const common = { capability: 'replay', stateful: true, errors: ['E_SESSION', 'E_RUNTIME', 'E_UNSUPPORTED', 'E_SCHEMA', 'E_VERSION', 'E_CHECK_FAILED', 'E_PATH', 'E_TICK_PAST'] };
const NAME = { type: 'string', pattern: '^[a-z0-9][a-z0-9._-]{0,63}$' };
const PROJECT = { type: 'string', pattern: '^[a-z0-9][a-z0-9-]{0,63}$' };
const EX = 'session-20261214T000000000Z-abcdef';
const EMPTY_HOME = crypto.createHash('sha256').update('').digest('hex');   // a session's data home starts empty (ARCHITECTURE §5)
let headerCheck = null;
const validHeader = (h) => {
  headerCheck ??= createAjv().compile(JSON.parse(fs.readFileSync(path.join(STUDIO_ROOT, 'architecture', 'contracts', 'replay-header.schema.json'), 'utf8')));
  return headerCheck(h) ? null : headerCheck.errors.map((e) => `${e.instancePath} ${e.message}`).join('; ');
};
const recording = new Map();   // session -> { name, start, every }
const playing = new Map();     // session -> { project, name, doc, t0 }

async function pages(port, sid, what) {
  const out = []; let since = 0;
  for (;;) { const r = await port.request(sid, 'replay.rec.get', { what, since, limit: 2000 }); out.push(...r.items); since = r.next; if (!r.truncated) return { items: out, fixture: r.fixture, start_tick: r.start_tick }; }
}
async function eventsFrom(port, sid, startTick) {
  const out = []; let seq = 0; let lost = 0;
  for (;;) { const r = await port.request(sid, 'events.since', { seq, limit: 1000, kinds: [] }); lost += r.lost; out.push(...r.events.filter((e) => Number(e.tick) > Number(startTick)).map((e) => ({ tick: e.tick, kind: e.kind, data: e.data ?? null }))); seq = r.next_seq; if (!r.truncated) return { events: out, lost }; }
}
function header(port, sid, start, fixture, levels) {
  const b = port.build(sid); const id = port.identity(sid) ?? {}; const m = port.manifest(sid) ?? {};
  return { schema: 'gamo-studio.replay/1', game: b.project, game_commit: id.source?.commit ?? 'unknown', dirty: !!id.source?.dirty, source_tree_sha256: b.build.source_tree_sha256,
    adapter: String(m.adapter_version ?? 'none'), sdk: String(b.build.sdk_version ?? 'unknown'), engine: { version: String(id.engine?.version ?? 'unknown'), binary_sha256: id.engine?.binary_sha256 ?? '0'.repeat(64) },
    quantum: m.quantum, platform: b.runtime === 'web' ? 'wasm' : 'native-x86_64', start, initial_data_home_sha256: EMPTY_HOME, fixture_assisted: fixture, input_levels: levels,
    launch: id.launch ?? { argv: [], env: {} },
    // headless sessions draw nothing: viewport 0x0; the locale is the one the session was launched with
    display: { viewport: id.display?.viewport ?? '0x0', locale: String(id.launch?.env?.LANG ?? id.launch?.env?.LC_ALL ?? 'C') },
    identity_sha256: b.identity_sha256, mode: 'engine-fixed-step' };
}
const levelsOf = (inputs) => [...new Set(inputs.map((e) => (e.kind === 'action' ? 'action' : e.kind === 'fixture' ? 'fixture' : 'gesture')))].sort();

export function register(reg) {
  reg.register({ ...common, id: 'replay.record.start', version: '1.0.0', summary: 'Start recording a replay of a session: from tick 0 (a fresh start) or from a QA checkpoint taken now; every applied input and the per-tick canonical hashes are recorded',
    side_effect: 'capture', timeout_ms: 20000, idempotent: false, session: 'required',
    input: obj({ session: SID, name: NAME, every: { type: 'integer', minimum: 1, maximum: 600, default: 1, 'x-unit': 'ticks', description: 'record the hash every N ticks (1: the first divergence is exact to the tick)' } }, ['session', 'name']),
    output: { type: 'object', required: ['start'], properties: { start: { type: 'object' }, start_tick: TICK } },
    examples: [{ input: { session: EX, name: 'level1-route' }, cli: 'gstudio replay.record.start <session> --name level1-route' }], cli: { positional: ['session'] },
  }, async (inp, ctx) => {
    const port = sessionPort(ctx); const home = homeOf(ctx); const b = port.build(inp.session);
    if (recording.has(inp.session)) throw new StudioError('E_SESSION', 'this session is already recording');
    const tick = (await port.request(inp.session, 'clock.state')).tick;
    let start;
    if (tick === '0') start = { fresh: true };
    else {   // the checkpoint the replay starts from, kept beside it
      const t = await port.request(inp.session, 'snapshot.take', {}, { timeoutMs: 15000 });
      const f = snapshotPath(home, b.project, 'replay', `${inp.name}-start`);
      const w = writeSnapshot(f, makeDocument({ kind: 'qa_checkpoint', project: b.project, namespace: 'replay', name: `${inp.name}-start`, session: inp.session, taken_at: new Date().toISOString(),
        tick: t.tick, game_clock: t.game_clock, rate: t.rate, mode: t.mode, speed: t.speed, state_hash: t.state_hash, runtime: b.runtime, identity_sha256: b.identity_sha256, build: b.build }, { tick: t.tick, game_clock: t.game_clock, runner: t.runner, game: t.game }), { overwrite: true });
      start = { snapshot_sha256: w.sha256, snapshot: `${inp.name}-start`, tick: t.tick };
    }
    const tolPaths = Object.keys(port.manifest(inp.session)?.replay?.tolerance?.fields ?? {});
    await port.request(inp.session, 'replay.rec.start', { every: inp.every ?? 1, tolerance_paths: tolPaths }, { mutation: true });
    recording.set(inp.session, { name: inp.name, start, every: inp.every ?? 1 });
    return withMeta({ start, start_tick: tick }, sessionMeta(ctx, inp.session));
  });

  reg.register({ ...common, id: 'replay.record.stop', version: '1.0.0', summary: 'Stop recording and write the replay (header with build provenance, inputs, per-tick hashes, events) atomically with a checksum; normal or fixture type',
    side_effect: 'capture', timeout_ms: 30000, idempotent: false, session: 'required', errors: [...common.errors, 'E_REVISION'],
    input: obj({ session: SID, overwrite: { type: 'boolean' } }, ['session']),
    output: { type: 'object', required: ['name', 'type'], properties: { name: { type: 'string' }, type: { enum: ['normal', 'fixture'] }, path: { type: 'string' }, sha256: { type: 'string' }, start_tick: TICK, end_tick: TICK,
      inputs: { type: 'integer', 'x-unit': 'inputs' }, ticks: { type: 'integer', 'x-unit': 'ticks' }, events: { type: 'integer', 'x-unit': 'events' }, events_lost: { type: 'integer', 'x-unit': 'events' }, stopped: { type: 'string' } } },
    examples: [{ input: { session: EX } }], cli: { positional: ['session'] },
  }, async (inp, ctx) => {
    const port = sessionPort(ctx); const home = homeOf(ctx); const rec = recording.get(inp.session);
    if (!rec) throw new StudioError('E_SESSION', 'this session is not recording (replay.record.start)');
    const stop = await port.request(inp.session, 'replay.rec.stop', {});
    const ins = await pages(port, inp.session, 'inputs'); const ticks = await pages(port, inp.session, 'ticks');
    const ev = await eventsFrom(port, inp.session, ins.start_tick);
    const type = stop.fixture ? 'fixture' : 'normal';
    const doc = makeReplay(header(port, inp.session, rec.start, stop.fixture, levelsOf(ins.items)), type,
      { start_tick: ins.start_tick, end_tick: stop.end_tick, every: rec.every, inputs: ins.items, ticks: ticks.items, events: ev.events, events_lost: ev.lost, stopped: stop.stopped }, validHeader);
    const f = replayPath(home, port.build(inp.session).project, rec.name); const w = writeReplay(f, doc, { overwrite: !!inp.overwrite });
    await port.request(inp.session, 'replay.rec.clear', {}); recording.delete(inp.session);
    return withMeta({ name: rec.name, type, path: path.relative(home, f).split(path.sep).join('/'), sha256: w.sha256, start_tick: ins.start_tick, end_tick: stop.end_tick, inputs: ins.items.length, ticks: ticks.items.length, events: ev.events.length, events_lost: ev.lost, stopped: stop.stopped }, sessionMeta(ctx, inp.session));
  });

  reg.register({ ...common, id: 'replay.list', version: '1.0.0', summary: 'The replays of a project: type, ticks, inputs, status',
    side_effect: 'read', timeout_ms: 10000, idempotent: true, session: 'none', input: obj({ project: PROJECT }, ['project']),
    output: { type: 'object', required: ['replays'], properties: { replays: { type: 'array', items: { type: 'object' } } } }, examples: [{ input: { project: 'gamo-studio-reference-sandbox' } }],
  }, (inp, ctx) => ({ replays: listReplays(homeOf(ctx), inp.project, validHeader) }));

  reg.register({ ...common, id: 'replay.play', version: '1.0.0', summary: 'Play a replay in a new isolated session at a speed (step, 1x, 10x, 20x, max), recording the play, and compare it tick by tick with a recorded replay (itself by default): equal, or the first divergence',
    side_effect: 'control', timeout_ms: 600000, idempotent: false, session: 'none', cancellable: true, errors: [...common.errors, 'E_PERMISSION', 'E_CANCELLED'],
    input: obj({ project: PROJECT, name: NAME, against: NAME, mode: { enum: ['step', 'engine-fixed-step'], default: 'step' }, speed: { type: 'string', pattern: '^(max|[1-9][0-9]{0,3}(/[1-9][0-9]{0,3})?)$' },
      runtime: { enum: ['native-headless', 'native-rendered'] }, viewport: { type: 'string', pattern: '^[0-9]{2,4}x[0-9]{2,4}$' }, include_dirty: { type: 'boolean' },
      until_tick: { type: 'integer', minimum: 0, 'x-unit': 'ticks', description: 'stop here instead of the replay end (the session stays for seek)' }, keep_session: { type: 'boolean', default: true } }, ['project', 'name']),
    output: { type: 'object', required: ['equal', 'compared'], properties: { session: { type: ['string', 'null'] }, equal: { type: 'boolean' }, compared: { type: 'integer', 'x-unit': 'ticks' }, within_tolerance: { type: 'integer', 'x-unit': 'ticks' },
      first_divergence: { type: ['object', 'null'] }, first_input_difference: { type: ['object', 'null'] }, first_event_difference: { type: ['object', 'null'] }, config: { type: 'array', items: { type: 'object' } },
      tick: TICK, type: { type: 'string' }, effective_speed: { type: ['number', 'null'], 'x-unit': 'ratio' } } },
    examples: [{ input: { project: 'gamo-studio-reference-sandbox', name: 'level1-route', mode: 'engine-fixed-step', speed: '20' } }],
  }, async (inp, ctx) => {
    const port = sessionPort(ctx); const home = homeOf(ctx);
    const doc = readReplay(replayPath(home, inp.project, inp.name), validHeader); const ref = inp.against ? readReplay(replayPath(home, inp.project, inp.against), validHeader) : doc;
    const fixture = doc.type === 'fixture';
    let sid;
    if (doc.header.start.fresh) sid = (await port.start({ project: inp.project, mode: 'step', ...(inp.runtime ? { runtime: inp.runtime } : {}), ...(inp.viewport ? { viewport: inp.viewport } : {}), ...(inp.include_dirty ? { include_dirty: true } : {}), ...(fixture ? { fixture_env: { GAMO_STUDIO_TEST_HOOKS: '1' } } : {}) }, ctx)).session;
    else {
      const r = await ctx.invoke('snapshot.restore', { project: inp.project, name: doc.header.start.snapshot, namespace: 'replay', ...(inp.runtime ? { runtime: inp.runtime } : {}), ...(inp.viewport ? { viewport: inp.viewport } : {}), ...(inp.include_dirty ? { include_dirty: true } : {}) });
      if (!r.ok) throw new StudioError(r.error.code, `the replay's start checkpoint: ${r.error.message}`, r.error.details); sid = r.result.session;
    }
    try {
      // the start of a seek: a checkpoint of this session at the replay's start (restore + replay, never backwards)
      const t0 = await port.request(sid, 'snapshot.take', {}, { timeoutMs: 15000 });
      playing.set(sid, { project: inp.project, name: inp.name, doc, t0 });
      await port.request(sid, 'replay.rec.start', { every: doc.body.every ?? 1, tolerance_paths: Object.keys(port.manifest(sid)?.replay?.tolerance?.fields ?? {}) }, { mutation: true });
      await port.request(sid, 'replay.inputs', { entries: doc.body.inputs }, { mutation: true });
      if (inp.mode === 'engine-fixed-step' || inp.speed) await port.request(sid, 'clock.set', { mode: 'engine-fixed-step', speed: inp.speed ?? '1' }, { mutation: true, control: true });
      const end = inp.until_tick ?? Number(doc.body.end_tick);
      const a = await port.request(sid, 'clock.advance', { until: { path: 'tick', op: '>=', value: end }, max_ticks: Math.max(1, end - Number(doc.body.start_tick)) + 10 }, { mutation: true, timeoutMs: 590000 });
      const adv = a.result ?? a;
      const ins = await pages(port, sid, 'inputs'); const ticks = await pages(port, sid, 'ticks'); const ev = await eventsFrom(port, sid, doc.body.start_tick);
      const played = { header: header(port, sid, doc.header.start, ins.fixture, levelsOf(ins.items)), ticks: ticks.items, inputs: ins.items, events: ev.events, end_tick: end };
      const recorded = { ...ref.body, header: ref.header, ticks: ref.body.ticks.filter((t) => Number(t.tick) <= end), inputs: ref.body.inputs.filter((e) => Number(e.applied_tick ?? e.tick) <= end), events: ref.body.events.filter((e) => Number(e.tick) <= end) };
      const tol = (port.manifest(sid)?.replay?.tolerance) ?? null;
      const cmp = compareRuns(recorded, played, { tolerance: tol });
      await port.request(sid, 'replay.rec.clear', {});
      if (inp.keep_session === false) { await port.stop(sid); playing.delete(sid); }
      return withMeta({ session: inp.keep_session === false ? null : sid, ...cmp, tick: adv.tick, type: doc.type, effective_speed: adv.request?.effective_speed ?? null }, { session: sid });
    } catch (e) { await port.stop(sid).catch(() => {}); playing.delete(sid); throw e; }
  });

  reg.register({ ...common, id: 'replay.seek', version: '1.0.0', summary: 'Move a playing replay session to a tick: forward by running it; back by restoring the replay start (a fresh copy for tick 0) and replaying to the tick, never by running physics backwards',
    side_effect: 'control', timeout_ms: 600000, idempotent: false, session: 'required', cancellable: true,
    input: obj({ session: SID, tick: { type: 'integer', minimum: 0, 'x-unit': 'ticks' } }, ['session', 'tick']),
    output: { type: 'object', required: ['tick', 'state_hash', 'session'], properties: { session: SID, tick: TICK, state_hash: { type: 'string' }, recorded_hash: { type: ['string', 'null'] }, matches_recording: { type: ['boolean', 'null'] }, rewound: { type: 'boolean' },
      fresh_copy: { type: 'boolean', description: 'a replay from tick 0 rewinds in a fresh copy of the session: the answer names it' } } },
    examples: [{ input: { session: EX, tick: 120 } }], cli: { positional: ['session'] },
  }, async (inp, ctx) => {
    const port = sessionPort(ctx); const p = playing.get(inp.session);
    if (!p) throw new StudioError('E_SESSION', 'not a replay session (replay.play keeps one)');
    let sid = inp.session;
    const now = Number((await port.request(sid, 'clock.state')).tick);
    if (inp.tick < Number(p.doc.body.start_tick)) throw new StudioError('E_SCHEMA', `the replay starts at tick ${p.doc.body.start_tick}`);
    const rewound = inp.tick < now;
    if (rewound && p.doc.header.start.fresh) {
      // a replay from tick 0 rewinds in a fresh copy of the session (exact in everything, particles included:
      // no engine API sets a particle system to a past state), then replays to the tick
      const r = await port.restart(sid, ctx); playing.delete(sid); sid = r.session; playing.set(sid, p);
      await port.request(sid, 'replay.inputs', { entries: p.doc.body.inputs }, { mutation: true });
    } else if (rewound) {
      // a replay from a checkpoint rewinds by restoring that checkpoint in place (particles restart: SNAPSHOTS §7)
      await port.request(sid, 'clock.set', { mode: 'step' }, { mutation: true, control: true });
      const r = await port.request(sid, 'snapshot.apply', { snapshot: { tick: p.t0.tick, game_clock: p.t0.game_clock, runner: p.t0.runner, game: p.t0.game } }, { mutation: true, timeoutMs: 30000 });
      if ((r.result ?? r).state_hash !== p.t0.state_hash) throw new StudioError('E_CHECK_FAILED', 'the replay start did not restore exactly');
      await port.request(sid, 'replay.inputs', { entries: p.doc.body.inputs.filter((e) => Number(e.tick) > Number(p.t0.tick)) }, { mutation: true });
    }
    const from = rewound ? Number(p.t0.tick) : now;
    if (inp.tick > from) await port.request(sid, 'clock.advance', { until: { path: 'tick', op: '>=', value: inp.tick }, max_ticks: inp.tick + 10 }, { mutation: true, timeoutMs: 590000 });
    const h = await port.request(sid, 'state.hash');
    const rec = p.doc.body.ticks.find((t) => Number(t.tick) === inp.tick)?.hash ?? null;
    return withMeta({ session: sid, tick: h.tick, state_hash: h.sha256, recorded_hash: rec, matches_recording: rec ? h.sha256.startsWith(rec) : null, rewound, fresh_copy: rewound && !!p.doc.header.start.fresh }, sessionMeta(ctx, sid));
  });

  reg.register({ ...common, id: 'replay.compare', version: '1.0.0', summary: 'Compare two stored replays of a project (a recording and another recording or a saved play): build, inputs, events and per-tick hashes, and the first divergence',
    side_effect: 'read', timeout_ms: 20000, idempotent: true, session: 'none', input: obj({ project: PROJECT, a: NAME, b: NAME,
      tolerance: { type: 'object', additionalProperties: false, properties: { fields: { type: 'object', additionalProperties: { type: 'number', minimum: 0, 'x-unit': 'the field\'s own unit' } } }, description: 'a tolerance profile ({fields: {path: epsilon}}); absent: exact (replay.play uses the adapter\'s own profile)' } }, ['project', 'a', 'b']),
    output: { type: 'object', required: ['equal'], properties: { equal: { type: 'boolean' }, compared: { type: 'integer', 'x-unit': 'ticks' }, within_tolerance: { type: 'integer', 'x-unit': 'ticks' }, first_divergence: { type: ['object', 'null'] },
      first_input_difference: { type: ['object', 'null'] }, first_event_difference: { type: ['object', 'null'] }, config: { type: 'array', items: { type: 'object' } } } },
    examples: [{ input: { project: 'gamo-studio-reference-sandbox', a: 'route', b: 'route-altered' } }],
  }, (inp, ctx) => {
    const home = homeOf(ctx); const A = readReplay(replayPath(home, inp.project, inp.a), validHeader); const B = readReplay(replayPath(home, inp.project, inp.b), validHeader);
    return compareRuns({ ...A.body, header: A.header }, { ...B.body, header: B.header, end_tick: B.body.end_tick }, { tolerance: inp.tolerance ?? null });
  });
}
