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
import { replayPath, makeReplay, writeReplay, readReplay, compareRuns, listReplays, inputChunks, studioStamp, noTickInCommon } from '../../core/replays.mjs';
import { snapshotPath, headerOf, makeDocument, writeSnapshot, snapshotBody, takeArgs, applyArgs, applyCheckpoint, loadSnapshot } from '../../core/snapshots.mjs';
import { deviceInput } from '../../core/device.mjs';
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
const claiming = new Set();     // sessions inside their own record.start (a claim's owner is live then too)
const playing = new Map();     // session -> { project, name, doc, t0 }

async function pages(port, sid, what) {
  const out = []; let since = 0;
  for (;;) { const r = await port.request(sid, 'replay.rec.get', { what, since, limit: 2000 }); out.push(...r.items); since = r.next; if (!r.truncated) return { items: out, fixture: r.fixture, start_tick: r.start_tick }; }
}
/** The recording's events (drained by the runner every tick from the recording's start: review M4). */
const eventsOf = async (port, sid) => (await pages(port, sid, 'events')).items.map((e) => ({ seq: e.seq, tick: e.tick, ...(e.at != null ? { at: Number(e.at) } : {}), ...(e.early ? { early: true } : {}), kind: e.kind, data: e.data ?? null }));
/** The tolerance profile a recording is compared with: the adapter's at record time, kept in the header (review M1). */
const profileOf = (m) => (m?.replay?.compare === 'tolerance' && m?.replay?.tolerance?.fields ? { compare: 'tolerance', tolerance: { fields: m.replay.tolerance.fields } } : { compare: 'exact', tolerance: null });
/** The start checkpoint as recorded, or why it cannot be used (review H4: a name reused rewrote it). */
function startCheckpoint(home, project, start) {
  if (start.fresh) return null;
  const f = snapshotPath(home, project, 'replay', start.snapshot);
  if (!fs.existsSync(f)) throw new StudioError('E_PATH', `the replay's start checkpoint ${start.snapshot} is gone`);
  const sha = crypto.createHash('sha256').update(fs.readFileSync(f, 'utf8')).digest('hex');
  if (sha !== start.snapshot_sha256) throw new StudioError('E_CHECK_FAILED', `the replay's start checkpoint ${start.snapshot} is not the one recorded (its content changed)`, { recorded: start.snapshot_sha256, now: sha });
  return loadSnapshot(f).doc;
}
function header(port, sid, start, fixture, levels, { mode = 'step', pendingAtStart = 0, profile = null } = {}) {
  const b = port.build(sid); const id = port.identity(sid) ?? {}; const m = port.manifest(sid) ?? {}; const ah = port.adapterHashes?.(sid) ?? {};
  const prof = profile ?? profileOf(m);
  return { schema: 'gamo-studio.replay/1', game: b.project, game_commit: id.source?.commit ?? 'unknown', dirty: !!id.source?.dirty, source_tree_sha256: b.build.source_tree_sha256,
    adapter: String(m.adapter_version ?? 'none'), sdk: String(b.build.sdk_version ?? 'unknown'), engine: { version: String(id.engine?.version ?? 'unknown'), binary_sha256: id.engine?.binary_sha256 ?? '0'.repeat(64) },
    // the tooling's content (review M3): the runner and adapter as they were, not only their version strings
    sdk_sha256: id.sdk?.sha256 ?? '0'.repeat(64), adapter_manifest_sha256: ah.manifest_sha256 ?? '0'.repeat(64), adapter_script_sha256: ah.script_sha256 ?? '0'.repeat(64),
    quantum: m.quantum, platform: b.runtime === 'web' ? 'wasm' : 'native-x86_64', start, initial_data_home_sha256: EMPTY_HOME, fixture_assisted: fixture, input_levels: levels,
    launch: id.launch ?? { argv: [], env: {} },
    // headless sessions draw nothing: viewport 0x0; the locale is the one the session was launched with
    display: { viewport: id.display?.viewport ?? '0x0', locale: String(id.launch?.env?.LANG ?? id.launch?.env?.LC_ALL ?? 'C'), ...(b.device ? { device: b.device } : {}) },
    identity_sha256: b.identity_sha256, mode, pending_at_start: pendingAtStart, compare: prof.compare, ...(prof.tolerance ? { tolerance: prof.tolerance } : {}) };
}
// a game's own command (game.<id>.<command>) is its own level: recorded as an input since Step 28's gameplay QA (D4)
const levelsOf = (inputs) => [...new Set(inputs.map((e) => (e.kind === 'action' ? 'action' : e.kind === 'fixture' ? 'fixture' : e.kind === 'focus' ? 'environment' : e.kind === 'game' ? 'game' : 'gesture')))].sort();
/** A game command that sets a state no input made (side effect fixture: a save loaded, a reset, a new world): recorded and labelled, never played back as a tick input. */
const gameFixtureOf = (doc) => doc.body.inputs.find((e) => e.kind === 'game' && e.side_effect === 'fixture') ?? null;
const hasFixture = (doc) => doc.type === 'fixture' || doc.body.inputs.some((e) => e.kind === 'fixture' || (e.kind === 'game' && e.side_effect === 'fixture')) || (doc.header.fixture_controls ?? []).length > 0;
const FIXTURE_ENV = { GAMO_STUDIO_TEST_HOOKS: '1' };

/** The recorded inputs scheduled in the session, chunked under the runner's line limit (Step 28 gameplay QA D5). */
async function scheduleInputs(port, sid, entries) {
  for (const chunk of inputChunks(entries)) await port.request(sid, 'replay.inputs', { entries: chunk }, { mutation: true });
}


/**
 * A new isolated session at a replay's start: a fresh one, or one with the start checkpoint applied and
 * checked. A replay with privileged edits starts a fixture session — the gateway refuses it to a caller
 * without the fixture permission, by either start (review H2: the checkpoint start used to skip that).
 */
async function startAt(port, ctx, project, doc, opts) {
  const ckpt = startCheckpoint(homeOf(ctx), project, doc.header.start);
  // in the window it was recorded in, unless another is asked for (Step 30: a game that lays itself out by its window was played back in the engine's own 64 by 64, and differed from its first tick)
  const recorded = /^[1-9][0-9]{1,3}x[1-9][0-9]{1,3}$/.test(doc.header.display?.viewport ?? '') ? doc.header.display.viewport : undefined; const viewport = opts.viewport ?? recorded;
  const s = await port.start({ project, mode: 'step', ...(opts.runtime ? { runtime: opts.runtime } : {}), ...(viewport ? { viewport } : {}), ...deviceInput(doc.header.display?.device), ...(opts.include_dirty ? { include_dirty: true } : {}),
    ...(hasFixture(doc) ? { fixture_env: FIXTURE_ENV } : {}) }, ctx);
  port.addTaint?.(s.session, [...(doc.header.fixture_controls ?? []), ...(ckpt?.header?.fixture_controls ?? [])]);   // what it plays is as tainted as what it plays from
  if (!ckpt) return s.session;
  try {
    const { failure } = await port.exclusive(s.session, (send) => applyCheckpoint(send, port.manifest(s.session), port.runDir(s.session), ckpt.body, ckpt.header.state_hash, ckpt.header.window ?? null), { signal: ctx.signal, critical: ctx.critical });
    if (failure) throw new StudioError('E_CHECK_FAILED', `the replay's start checkpoint: ${failure.message}`, { differs: failure.differs ?? null });
    return s.session;
  } catch (e) { await port.stop(s.session).catch(() => {}); throw e; }
}

export function register(reg) {
  reg.register({ ...common, errors: [...common.errors, 'E_REVISION'], id: 'replay.record.start', version: '1.1.0', summary: 'Start recording a replay of a session: from tick 0 (a fresh start) or from a QA checkpoint taken now; every applied input and the per-tick canonical hashes are recorded',
    side_effect: 'capture', timeout_ms: 20000, idempotent: false, session: 'required',
    input: obj({ session: SID, name: NAME, every: { type: 'integer', minimum: 1, maximum: 600, default: 1, 'x-unit': 'ticks', description: 'record the hash every N ticks (1: the first divergence is exact to the tick)' },
      overwrite: { type: 'boolean', description: 'replace an existing replay of that name (refused otherwise, before anything is written)' } }, ['session', 'name']),
    output: { type: 'object', required: ['start'], properties: { start: { type: 'object' }, start_tick: TICK, pending_at_start: { type: 'integer', 'x-unit': 'inputs', description: 'inputs queued for later ticks when a checkpoint start was taken: the checkpoint carries them' } } },
    examples: [{ input: { session: EX, name: 'level1-route' }, cli: 'gstudio replay.record.start <session> --name level1-route' }], cli: { positional: ['session'] },
  }, async (inp, ctx) => {
    claiming.add(inp.session); try {
    const port = sessionPort(ctx); const home = homeOf(ctx); const b = port.build(inp.session);
    if (recording.has(inp.session)) throw new StudioError('E_SESSION', 'this session is already recording');
    // a name is claimed at the start (review H4: a second recording of a name rewrote the first one's start checkpoint)
    if (fs.existsSync(replayPath(home, b.project, inp.name)) && !inp.overwrite) throw new StudioError('E_REVISION', `a replay ${inp.name} exists (overwrite: true replaces it)`);
    // …and the claim is a lock (Step 13 delta, low): a claim file made exclusively, naming the recording session;
    // a claim whose session is gone is stale and taken over
    const claim = `${replayPath(home, b.project, inp.name)}.claim`; fs.mkdirSync(path.dirname(claim), { recursive: true });
    // the owner holds the name only while it is a running session that is recording (Step 13 delta-3 D1: a session
    // stopped mid-recording kept the name locked for the gateway's life)
    // ...or is still inside its own record.start (delta-4 N4: two simultaneous starts on one name both went ahead)
    const live = new Set((port.list?.() ?? []).filter((x) => !['stopped', 'crashed'].includes(x.state) && (recording.has(x.session) || claiming.has(x.session))).map((x) => x.session));
    for (let k = 0; k < 2; k++) {
      try { fs.writeFileSync(claim, inp.session, { flag: 'wx' }); break; } catch (e) {
        if (e.code !== 'EEXIST') throw e;
        const owner = (() => { try { return fs.readFileSync(claim, 'utf8'); } catch { return ''; } })();
        if (owner && owner !== inp.session && live.has(owner)) throw new StudioError('E_REVISION', `${inp.name} is being recorded by ${owner}`, { session: owner });
        try { fs.unlinkSync(claim); } catch { /* taken over by another */ }
        if (k === 1) throw new StudioError('E_REVISION', `${inp.name}: its claim is contended; try again`);
      }
    }
    // a refusal anywhere after the claim releases it, if it is still ours (delta-3: a record.start refused during a
    // scene change left its claim file behind)
    const release = () => { try { if (fs.readFileSync(claim, 'utf8') === inp.session) fs.unlinkSync(claim); } catch { /* none */ } };
    // one tick boundary for the checkpoint and the recording's start (Step 13 delta R1): a running clock is paused
    // first and resumed after; both steps run holding the session's queue, so no tick or input runs in between
    let running = false;
    try {
      const st0 = await port.request(inp.session, 'clock.state');
      running = st0.mode !== 'step' && st0.mode !== 'realtime' && !st0.paused;
      if (running) await port.request(inp.session, 'clock.pause', {}, { mutation: true, control: true });
    } catch (e) { release(); throw e; }
    try { return await port.exclusive(inp.session, async (send) => {
    const st = await send('clock.state'); const tick = st.tick;
    // fixture controls set before the start are not in a recording from tick 0, nor in a checkpoint (Step 13 delta R2)
    const active = (await send('control.active').catch(() => ({ active: [] }))).active ?? [];
    if (active.length) throw new StudioError('E_SESSION', `fixture controls are active (${active.join(', ')}): a recording would not replay them — turn them off (control.seed … on: false) first, or seed them after record.start (recorded as fixture entries)`, { active });
    let start;
    // Tick 0 is a fresh start only while nothing has set the session's state: a save loaded or a world built by a command at
    // tick 0 is in no input, and a playback from a fresh session began somewhere else and differed from its first tick
    // (Step 29). Such a recording starts from a checkpoint, like one begun later
    if (tick === '0' && !st.changed_by_hand) start = { fresh: true };
    else {   // the checkpoint the replay starts from, kept beside it under a name of its own
      const t = await send('snapshot.take', takeArgs(port.manifest(inp.session)), { timeoutMs: 15000 });
      const snap = `${inp.name}-start-${crypto.randomBytes(4).toString('hex')}`; const f = snapshotPath(home, b.project, 'replay', snap);
      // the start checkpoint carries the session's sticky taint like any checkpoint (Step 18 delta N1: it carried none, so an
      // ordinary caller restored it, saved it clean and earned a run made with fixture coins)
      const taint = port.taint?.(inp.session) ?? [];
      const w = writeSnapshot(f, makeDocument(headerOf(t, b, { kind: 'replay_start', project: b.project, namespace: 'replay', name: snap, session: inp.session, ...(taint.length ? { fixture_controls: taint } : {}) }), snapshotBody(t)));
      start = { snapshot_sha256: w.sha256, snapshot: snap, tick: t.tick };
    }
    const prof = profileOf(port.manifest(inp.session));
    // inputs pending at a checkpoint start belong to the checkpoint and are not recorded again (review B1); a fresh
    // start has no checkpoint, so they are recorded when applied
    const r0 = await send('replay.rec.start', { every: inp.every ?? 1, tolerance_paths: Object.keys(prof.tolerance?.fields ?? {}), skip_pending: !start.fresh }, { mutation: true });
    const r = r0.result ?? r0;   // a mutation answers {result, revision}
    if (!start.fresh && String(r.start_tick ?? start.tick) !== String(start.tick)) throw new StudioError('E_RUNTIME', `the recording began at ${r.start_tick}, the checkpoint at ${start.tick}`);
    recording.set(inp.session, { name: inp.name, start, every: inp.every ?? 1, mode: r.mode ?? st.mode ?? 'step', pending: start.fresh ? 0 : Number(r.pending_inputs ?? 0), profile: prof, overwrite: !!inp.overwrite, taint: port.taint?.(inp.session) ?? [] });
    return withMeta({ start, start_tick: start.fresh ? '0' : start.tick, pending_at_start: start.fresh ? 0 : Number(r.pending_inputs ?? 0) }, sessionMeta(ctx, inp.session));
    }, { signal: ctx.signal, critical: ctx.critical }); } catch (e) { release(); throw e; } finally { if (running) await port.request(inp.session, 'clock.resume', {}, { mutation: true, control: true }).catch(() => {}); }
    } finally { claiming.delete(inp.session); }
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
    const ev = { events: await eventsOf(port, inp.session), lost: Number(stop.events_lost ?? 0) };
    // a session tainted by fixture help (a control it ever took, a tainted checkpoint restored into it) records a fixture
    // replay, named with that taint (Step 18 review F1: a recording after restoring a tainted checkpoint was typed normal)
    const taint = [...new Set([...(rec.taint ?? []), ...(port.taint?.(inp.session) ?? [])])].sort();
    const type = stop.fixture || ins.items.some((e) => e.kind === 'fixture') || taint.length ? 'fixture' : 'normal';
    const hdr = header(port, inp.session, rec.start, type === 'fixture', levelsOf(ins.items), { mode: rec.mode, pendingAtStart: rec.pending, profile: rec.profile });
    if (taint.length) hdr.fixture_controls = taint;
    const doc = makeReplay(hdr, type,
      { start_tick: ins.start_tick, end_tick: stop.end_tick, every: rec.every, inputs: ins.items, ticks: ticks.items, events: ev.events, events_lost: ev.lost, stopped: stop.stopped }, validHeader);
    const f = replayPath(home, port.build(inp.session).project, rec.name);
    let oldStart = null; try { oldStart = fs.existsSync(f) ? readReplay(f, validHeader).header.start?.snapshot ?? null : null; } catch { /* unreadable: nothing to clean */ }
    const w = writeReplay(f, doc, { overwrite: !!inp.overwrite || rec.overwrite });
    // the replaced replay's start checkpoint is no one's now (Step 13 delta, low): removed with its backup
    if (oldStart && oldStart !== rec.start.snapshot) for (const x of [snapshotPath(home, port.build(inp.session).project, 'replay', oldStart)]) for (const y of [x, `${x}.bak`]) { try { fs.unlinkSync(y); } catch { /* gone */ } }
    try { fs.unlinkSync(`${f}.claim`); } catch { /* none */ }
    await port.request(inp.session, 'replay.rec.clear', {}); recording.delete(inp.session);
    return withMeta({ name: rec.name, type, path: path.relative(home, f).split(path.sep).join('/'), sha256: w.sha256, start_tick: ins.start_tick, end_tick: stop.end_tick, inputs: ins.items.length, ticks: ticks.items.length, events: ev.events.length, events_lost: ev.lost, stopped: stop.stopped }, sessionMeta(ctx, inp.session));
  });

  reg.register({ ...common, id: 'replay.list', version: '1.0.0', summary: 'The replays of a project: type, ticks, inputs, status',
    side_effect: 'read', timeout_ms: 10000, idempotent: true, session: 'none', input: obj({ project: PROJECT }, ['project']),
    output: { type: 'object', required: ['replays'], properties: { replays: { type: 'array', items: { type: 'object' } } } }, examples: [{ input: { project: 'gamo-studio-reference-sandbox' } }],
  }, (inp, ctx) => ({ replays: listReplays(homeOf(ctx), inp.project, validHeader).map((r) => {
    if (r.status !== 'ok') return r;
    // a replay whose start checkpoint is gone or changed cannot be played (review H4): said here, not at play time
    try { startCheckpoint(homeOf(ctx), inp.project, readReplay(replayPath(homeOf(ctx), inp.project, r.name), validHeader).header.start); return r; } catch (e) { return { ...r, status: 'unusable', error: { code: e.code, message: e.message } }; }
  }) }));

  reg.register({ ...common, id: 'replay.play', version: '1.1.0', summary: 'Play a replay in a new isolated session at a speed (step, 1x, 10x, 20x, max), recording the play, and compare it tick by tick with a recorded replay (itself by default): equal, or the first divergence',
    side_effect: 'control', timeout_ms: 600000, idempotent: false, session: 'none', cancellable: true, errors: [...common.errors, 'E_PERMISSION', 'E_CANCELLED'],
    input: obj({ project: PROJECT, name: NAME, against: NAME, mode: { enum: ['step', 'engine-fixed-step'], default: 'step' }, speed: { type: 'string', pattern: '^(max|[1-9][0-9]{0,3}(/[1-9][0-9]{0,3})?)$' },
      runtime: { enum: ['native-headless', 'native-rendered'] }, viewport: { type: 'string', pattern: '^[0-9]{2,4}x[0-9]{2,4}$' }, include_dirty: { type: 'boolean' },
      until_tick: { type: 'integer', minimum: 0, 'x-unit': 'ticks', description: 'stop here instead of the replay end (the session stays for seek)' },
      keep_session: { type: 'boolean', default: false, description: 'keep the played session for seek (stopped by default: review L4; kept when until_tick is given)' } }, ['project', 'name']),
    output: { type: 'object', required: ['equal', 'compared'], properties: { session: { type: ['string', 'null'] }, equal: { type: 'boolean', description: 'state, logs, build and end tick all equal' },
      state_equal: { type: 'boolean' }, log_equal: { type: 'boolean', description: 'inputs and events equal' }, same_end: { type: 'boolean' }, compare: { enum: ['exact', 'tolerance'] }, compared: { type: 'integer', 'x-unit': 'ticks' }, within_tolerance: { type: 'integer', 'x-unit': 'ticks' },
      first_divergence: { type: ['object', 'null'] }, first_input_difference: { type: ['object', 'null'] }, first_event_difference: { type: ['object', 'null'] }, config: { type: 'array', items: { type: 'object' } },
      events_through: { type: 'string', description: 'the last tick whose events were compared: the end, or the tick before when a recording made before SDK 0.2.3 is cut where a game command or a pointer acts (its events carry the tick before its input)' },
      tick: TICK, type: { type: 'string' }, effective_speed: { type: ['number', 'null'], 'x-unit': 'ratio' } } },
    examples: [{ input: { project: 'gamo-studio-reference-sandbox', name: 'level1-route', mode: 'engine-fixed-step', speed: '20' } }],
  }, async (inp, ctx) => {
    const port = sessionPort(ctx); const home = homeOf(ctx);
    const doc = readReplay(replayPath(home, inp.project, inp.name), validHeader); const ref = inp.against ? readReplay(replayPath(home, inp.project, inp.against), validHeader) : doc;
    // "equal" with nothing compared is no answer (the third way to round 5's D32)
    if (inp.against) {
      const upTo = (d) => ({ ticks: d.body.ticks.filter((t) => Number(t.tick) <= (inp.until_tick ?? Infinity)) }); const [x, y] = [upTo(doc), upTo(ref)];
      if (!x.ticks.length || !y.ticks.length || noTickInCommon(x, y)) throw new StudioError('E_SCHEMA', `${inp.name} (ticks ${doc.body.start_tick} to ${doc.body.end_tick}) and ${inp.against} (${ref.body.start_tick} to ${ref.body.end_tick}) have no recorded tick in common${inp.until_tick === undefined ? '' : ` up to ${inp.until_tick}`}: nothing can be compared`);
    }
    // a game command that sets a state (a save loaded, a reset, a new world) is recorded and labelled, never played as a tick input
    const gf = gameFixtureOf(doc);
    if (gf) throw new StudioError('E_UNSUPPORTED', `${inp.name} carries a game fixture command (${gf.name} at tick ${gf.tick}): it sets a state that no input made (a save loaded, a reset, a new world), which a playback does not repeat as a tick input; play from a checkpoint taken after it`, { tick: Number(gf.tick), command: gf.name });
    const sid = await startAt(port, ctx, inp.project, doc, inp);
    try {
      // the start of a seek: a checkpoint of this session at the replay's start (restore + replay, never backwards)
      const t0 = await port.request(sid, 'snapshot.take', takeArgs(port.manifest(sid), { for_rollback: true, ...(doc.header.start.fresh ? { probe: true } : {}) }), { timeoutMs: 15000 });   // from tick 0 a seek back starts a fresh copy: a game without checkpoints is only read (Step 30)
      playing.set(sid, { project: inp.project, name: inp.name, doc, t0, opts: { runtime: inp.runtime, viewport: inp.viewport, include_dirty: inp.include_dirty } });
      const prof = { compare: doc.header.compare ?? 'exact', tolerance: doc.header.tolerance ?? null };
      await port.request(sid, 'replay.rec.start', { every: doc.body.every ?? 1, tolerance_paths: Object.keys(prof.tolerance?.fields ?? {}), skip_pending: !doc.header.start.fresh }, { mutation: true });
      await scheduleInputs(port, sid, doc.body.inputs);
      // the gateway records the mode it set, as time.set does (Step 28 time QA round 2: a playback at 10x or 20x kept with
      // keep_session was NOT-MEASURED — "the runner runs engine-fixed-step while the gateway recorded step")
      if (inp.mode === 'engine-fixed-step' || inp.speed) { await port.request(sid, 'clock.set', { mode: 'engine-fixed-step', speed: inp.speed ?? '1' }, { mutation: true, control: true }); port.setMode?.(sid, 'engine-fixed-step'); }
      const end = inp.until_tick ?? Number(doc.body.end_tick);
      // as replay.seek answers: nothing was compared, and "equal" was the answer (Step 28 QA round 5, D32)
      if (end < Number(doc.body.start_tick)) throw new StudioError('E_SCHEMA', `tick ${end} is before the replay's start (${doc.body.start_tick}): a replay has nothing before its start`);
      // the replay's start, end, until_tick and per-tick hashes count Studio's tick: the playback runs that many of them (Step
      // 28 save QA round 3, D18). It ran until the game's `tick` reached the end, and after a load_save or reset re-based the
      // game's own clock (CLOCK_CONTRACT §10) that clock is not Studio's: a recording made from a checkpoint taken after the
      // fixture (§1's advice) ran past its end, or not at all
      const now0 = Number((await port.request(sid, 'clock.state')).tick);
      // a play cut at its own start runs no tick (round 4's D24: `Math.max(1, …)` ran one past it)
      const a = end > now0 ? await port.request(sid, 'clock.advance', { ticks: end - now0 }, { mutation: true, timeoutMs: 590000 }) : await port.request(sid, 'clock.state');
      const adv = a.result ?? a;
      const ins = await pages(port, sid, 'inputs'); const ticks = await pages(port, sid, 'ticks'); const evs = await eventsOf(port, sid);
      const played = { header: header(port, sid, doc.header.start, hasFixture(doc), levelsOf(ins.items), { mode: doc.header.mode, pendingAtStart: doc.header.pending_at_start ?? 0, profile: prof }), ticks: ticks.items, inputs: ins.items, events: evs, end_tick: end };
      // an event carries the game's own clock, which after a load_save or reset re-base is not Studio's tick (round 4's R4-T1:
      // after a load that raised the clock no playback was equal, and a cut after a reset reported an event difference). Events
      // are cut on Studio's tick: `at`, which the runner writes beside the game's (SDK 0.2.3). A recording made before has none:
      // there the two clocks differ by one constant, unless a finger reset the game inside it (round 5's D29, D37), and a whole
      // play is not cut at all
      const cs = await port.request(sid, 'clock.state'); const off = Number(cs.game_clock) - Number(cs.tick);
      const whole = end >= Number(ref.body.end_tick);
      // one clock for both sides: the play has `at` whatever the recording has (two cards on two ticks in a row were "not equal" for it)
      const stamped = ref.body.events.some((e) => e.at === undefined); const studioTick = (e) => (!stamped ? e.at : whole ? 0 : studioStamp(e, off));
      const recorded = { ...ref.body, header: ref.header, end_tick: Math.min(end, Number(ref.body.end_tick)), ticks: ref.body.ticks.filter((t) => Number(t.tick) <= end),
        inputs: ref.body.inputs.filter((e) => Number(e.applied_tick ?? e.tick) <= end), events: ref.body.events.filter((e) => studioTick(e) <= end) };
      // a game command, or a finger or a mouse on the HUD, runs between ticks, and the game stamps its events with the tick before its
      // input's (D19; round 5's gameplay QA for the pointer). `at` is the tick of the input, and the cut is right by itself. In a recording
      // without it a playback cut at that tick (until_tick) has not taken the input whose events the recording logged there: the
      // events are then compared through the tick before; that tick's state hash is still compared
      const cutAtCommand = inp.until_tick !== undefined && stamped && ref.body.inputs.some((e) => ['game', 'mouse', 'touch'].includes(e.kind) && Number(e.applied_tick ?? e.tick) === end + 1);
      if (cutAtCommand) { recorded.events = recorded.events.filter((e) => studioTick(e) < end); played.events = played.events.filter((e) => studioTick(e) < end); }
      // the profile is the recording's, not the adapter's of today; exact unless it declared tolerance (review M1)
      const cmp = compareRuns(recorded, played, { tolerance: prof.compare === 'tolerance' ? prof.tolerance : null });
      await port.request(sid, 'replay.rec.clear', {});
      const keep = inp.keep_session === true || inp.until_tick !== undefined;
      if (!keep) { await port.stop(sid); playing.delete(sid); }
      return withMeta({ session: keep ? sid : null, ...cmp, tick: adv.tick, type: doc.type, compare: prof.compare, effective_speed: adv.request?.effective_speed ?? null, events_through: cutAtCommand ? String(end - 1) : String(end) }, { session: sid });
    } catch (e) { await port.stop(sid).catch(() => {}); playing.delete(sid); throw e; }
  });

  reg.register({ ...common, id: 'replay.seek', version: '1.1.0', summary: 'Move a playing replay session to a tick: forward by running it; back by restoring the replay start (a fresh copy for tick 0) and replaying to the tick, never by running physics backwards',
    side_effect: 'control', timeout_ms: 600000, idempotent: false, session: 'required', cancellable: true,
    input: obj({ session: SID, tick: { type: 'integer', minimum: 0, 'x-unit': 'ticks' } }, ['session', 'tick']),
    output: { type: 'object', required: ['tick', 'state_hash', 'session'], properties: { session: SID, tick: TICK, state_hash: { type: 'string' }, recorded_hash: { type: ['string', 'null'] }, matches_recording: { type: ['boolean', 'null'] }, rewound: { type: 'boolean' },
      fresh_copy: { type: 'boolean', description: 'a replay from tick 0 rewinds in a fresh copy of the session: the answer names it' } } },
    examples: [{ input: { session: EX, tick: 120 } }], cli: { positional: ['session'] },
  }, async (inp, ctx) => {
    const port = sessionPort(ctx); const p = playing.get(inp.session);
    if (!p) throw new StudioError('E_SESSION', 'not a replay session (replay.play keeps one)');
    // a fixture replay is re-applied only for a caller who may apply fixtures (Step 13 delta R2: a rewind re-applied its entries for anyone)
    if (hasFixture(p.doc) && !(ctx.ceiling ?? []).includes('fixture')) throw new StudioError('E_PERMISSION', 'this replay applies fixture edits: seeking it re-applies them; request the fixture permission (--allow fixture)', { needs: 'fixture' });
    let sid = inp.session;
    const now = Number((await port.request(sid, 'clock.state')).tick);
    if (inp.tick < Number(p.doc.body.start_tick)) throw new StudioError('E_SCHEMA', `tick ${inp.tick} is before the replay's start (${p.doc.body.start_tick}): a replay has nothing before its start`);
    if (inp.tick > Number(p.doc.body.end_tick)) throw new StudioError('E_SCHEMA', `tick ${inp.tick} is past the replay's end (${p.doc.body.end_tick}): there is no recording to replay there (review L3)`);
    const rewound = inp.tick < now;
    if (rewound && p.doc.header.start.fresh) {
      // a replay from tick 0 rewinds in a fresh copy of the session (exact in everything, particles included:
      // no engine API sets a particle system to a past state), then replays to the tick
      const r = await port.restart(sid, ctx); playing.delete(sid); sid = r.session; playing.set(sid, p);
      await scheduleInputs(port, sid, p.doc.body.inputs);
    } else if (rewound) {
      // a replay from a checkpoint rewinds by restoring that checkpoint in place, checked whole (particles restart:
      // SNAPSHOTS §7); the inputs pending at the start come back with it, the recorded ones are scheduled after (review B1)
      await port.request(sid, 'clock.set', { mode: 'step' }, { mutation: true, control: true }); port.setMode?.(sid, 'step');
      const { failure } = await port.exclusive(sid, (send) => applyCheckpoint(send, port.manifest(sid), port.runDir(sid), snapshotBody(p.t0), p.t0.state_hash), { signal: ctx.signal, critical: ctx.critical });
      if (failure) throw new StudioError('E_CHECK_FAILED', `the replay start did not restore exactly: ${failure.message}`);
      await scheduleInputs(port, sid, p.doc.body.inputs.filter((e) => Number(e.tick) > Number(p.t0.tick)));
    }
    const from = rewound ? Number(p.t0.tick) : now;
    if (inp.tick > from) await port.request(sid, 'clock.advance', { ticks: inp.tick - from }, { mutation: true, timeoutMs: 590000 });   // Studio's ticks (D18)
    const h = await port.request(sid, 'state.hash');
    // the start tick has no recorded row: it is checked against the play's start, itself checked against the checkpoint (review L3)
    const rec = inp.tick === Number(p.doc.body.start_tick) ? p.t0.state_hash : (p.doc.body.ticks.find((t) => Number(t.tick) === inp.tick)?.hash ?? null);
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
    if (noTickInCommon(A.body, B.body)) throw new StudioError('E_SCHEMA', `${inp.a} (ticks ${A.body.start_tick} to ${A.body.end_tick}) and ${inp.b} (${B.body.start_tick} to ${B.body.end_tick}) have no recorded tick in common: nothing can be compared`);
    return compareRuns({ ...A.body, header: A.header }, { ...B.body, header: B.header, end_tick: B.body.end_tick }, { tolerance: inp.tolerance ?? null });
  });
}
