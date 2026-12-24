// state.*, entity.*, events.*, trace.* and runtime.inspect (Step 07; Step 11 observability, OBSERVABILITY.md):
// the adapter's typed projection of the real runtime state (no shadow model), its canonical hash, stable
// entity ids, the game's own bounded event stream, and the runner's counters. Every command here is a read
// (side_effect: read) except trace.start; reads never change game state (T-OBS-READONLY).
import fs from 'node:fs';
import path from 'node:path';
import crypto from 'node:crypto';
import { withMeta } from '../../registry/registry.mjs';
import { StudioError } from '../../core/errors.mjs';
import { describeArtifact } from '../../core/artifacts.mjs';
import { resolveWithin } from '../../core/paths.mjs';
import { SID, TICK, obj, sessionPort, sessionMeta } from '../../core/sessionargs.mjs';
import { resolveSelect, redact, summarize, leaves } from '../../core/projection.mjs';
const common = { capability: 'state', stateful: true, session: 'required', errors: ['E_SESSION', 'E_RUNTIME', 'E_UNSUPPORTED'] };
const SELECT = { type: 'string', pattern: '^[a-z_][a-z0-9_]*(\\.[a-z_][a-z0-9_]*){0,7}$', maxLength: 200, description: 'all, or a dotted path declared by the adapter projection (at most 8 levels)' };
// An entity's id: its kind, and the name the adapter gives it. A game on a grid names things by their cell, and cells are negative
// (`machine:8,-2`): entity.list gave out such ids and entity.inspect and the after_id cursor refused them (Step 29)
const ENTITY_ID = '^[a-z_]{1,32}(:[A-Za-z0-9_.,-]{1,64})?$';
const KINDS = { type: 'array', maxItems: 32, items: { type: 'string', pattern: '^[a-z_]{1,32}$' }, description: 'only these event kinds' };
const PAGE = (def) => ({ type: 'integer', minimum: 1, maximum: 1000, default: def, 'x-unit': 'items' });
const MAX_BYTES = 900000;   // under the 1 MiB wire limit: the runner bounds every answer (Step 11 review H-1)
const KEEP_MAX_DEFAULT = 500; const KEEP_MAX_BYTES = 128 * 1024 * 1024; const keepLocks = new Map();
const keepMax = () => Number(process.env.GAMO_STUDIO_KEEP_MAX) > 0 ? Number(process.env.GAMO_STUDIO_KEEP_MAX) : KEEP_MAX_DEFAULT;   // tests lower it   // kept reads per run (review M-6)
const canon = (v) => crypto.createHash('sha256').update(JSON.stringify(v ?? null)).digest('hex');

/** A read of state.get through the projection rules: undeclared → E_UNSUPPORTED; declared but absent → present: false. */
async function readState(ctx, sid, select, detail = 'full', maxBytes = MAX_BYTES, selects = null) {
  const port = sessionPort(ctx); const proj = port.projection?.(sid) ?? null;
  const want = selects ?? [select];
  const decl = want.map((x) => [x, resolveSelect(proj, x)]);
  for (const [x, d] of decl) if (d.declared === false) throw new StudioError('E_UNSUPPORTED', `"${x}" is not declared by the adapter's projection (absent is not zero: state.schema lists what is)`, { select: x, projection_version: proj.version });
  const r = await port.request(sid, 'state.get', { ...(selects ? { selects } : { select }), max_bytes: maxBytes });
  const one = (x, st) => {
    let present = true;
    if (x !== 'all' && st && Object.hasOwn(st, 'error')) { present = false; st = { value: null }; }
    const holder = x === 'all' ? { value: st } : st;
    const red = redact(proj, x, holder.value); holder.value = red.value;
    if (detail === 'summary') holder.value = summarize(holder.value);
    return { state: x === 'all' ? holder.value : holder, present, redacted: red.redacted };
  };
  const meta = { truncated: !!r.truncated, ...(r.keys_total !== undefined ? { keys_total: r.keys_total, keys_returned: r.keys_returned } : {}) };
  const base = { tick: r.tick, game_clock: r.game_clock, game_seconds: r.game_seconds, presentation_tick: r.presentation_tick, mode: r.mode, generation: r.generation, projection_version: proj?.version ?? null, detail: r.truncated ? 'summary' : detail, ...meta };
  if (selects) {
    const states = {}; let redacted = 0;
    for (const [x, d] of decl) { const o = one(x, (r.states ?? {})[x]); states[x] = { ...o.state, present: o.present, class: d.class }; redacted += o.redacted; }
    return { ...base, states, redacted };
  }
  const d = decl[0][1]; const o = one(select, r.state);
  return { ...base, state: o.state, select, present: o.present, class: d.class, type: d.type ?? null, unit: d.unit ?? null, redacted: o.redacted };
}

const STATE_OUT = { type: 'object', required: ['tick'], properties: { tick: TICK, game_clock: TICK, game_seconds: { type: 'string', description: 'ticks / rate, reduced' }, presentation_tick: { type: ['string', 'null'], description: 'the tick presentation shows (= tick under Studio\'s clock; null under the game\'s own driver)' },
  mode: { type: 'string' }, generation: { type: 'integer', 'x-unit': 'attaches', description: 'the scene generation (Studio\'s attach count): entity ids are scoped to it' }, state: { type: 'object' }, states: { type: 'object', description: 'selects: each path of the same tick' },
  select: { type: 'string' }, present: { type: 'boolean' }, class: { type: ['string', 'null'], enum: ['canonical', 'presentation', 'wall', 'diagnostic', 'mixed', null] },
  type: { type: ['string', 'null'] }, unit: { type: ['string', 'null'] }, projection_version: { type: ['string', 'null'] }, redacted: { type: 'integer', 'x-unit': 'fields' }, truncated: { type: 'boolean' },
  keys_total: { type: 'integer', 'x-unit': 'keys' }, keys_returned: { type: 'integer', 'x-unit': 'keys' }, detail: { type: 'string' }, kept: { type: 'object' } } };

export function register(reg) {
  reg.register({ ...common, id: 'state.get', version: '1.2.0', summary: 'Read the game state through the adapter\'s typed projection: all (canonical), a declared path, or several paths of one tick; undeclared paths are refused, absent ones say present: false',
    side_effect: 'read', timeout_ms: 10000, idempotent: true,
    input: obj({ session: SID, select: SELECT, selects: { type: 'array', minItems: 1, maxItems: 8, items: SELECT, description: 'several paths answered from one tick (canonical and presentation together)' },
      detail: { enum: ['full', 'summary'], default: 'full', description: 'summary: nested objects and arrays reduced to their size' },
      max_bytes: { type: 'integer', minimum: 64, maximum: MAX_BYTES, default: MAX_BYTES, 'x-unit': 'bytes', description: 'the runner returns at most this many bytes of state: over it, the one-level summary cut to the keys that fit (truncated, keys_total, keys_returned)' } }, ['session']),
    output: STATE_OUT,
    examples: [{ input: { session: 'session-20261214T000000000Z-abcdef' } }, { input: { session: 'session-20261214T000000000Z-abcdef', select: 'player' }, cli: 'gstudio state.get <session> --select player' }], cli: { positional: ['session'] },
  }, async (inp, ctx) => {
    if (inp.select && inp.selects) throw new StudioError('E_SCHEMA', 'select or selects, not both');
    const r = await readState(ctx, inp.session, inp.select ?? 'all', inp.detail ?? 'full', inp.max_bytes ?? MAX_BYTES, inp.selects ?? null);
    return withMeta(r, sessionMeta(ctx, inp.session, { tick: r.tick }));
  });

  reg.register({ ...common, id: 'state.keep', version: '1.0.0', summary: 'Read the state (all or a declared path, in full) and keep it as a write-once state artifact of the run with its checksum, for state.diff',
    side_effect: 'capture', timeout_ms: 10000, idempotent: false, artifacts: ['state'], errors: [...common.errors, 'E_SCHEMA'],
    input: obj({ session: SID, select: SELECT }, ['session']), output: STATE_OUT,
    examples: [{ input: { session: 'session-20261214T000000000Z-abcdef', select: 'player' }, cli: 'gstudio state.keep <session> --select player' }], cli: { positional: ['session'] },
  }, async (inp, ctx) => {
    const r = await readState(ctx, inp.session, inp.select ?? 'all', 'full', MAX_BYTES);
    if (r.truncated) throw new StudioError('E_SCHEMA', 'the state is larger than one answer: keep a narrower path (a truncated read cannot be diffed)', { keys_total: r.keys_total });
    const p = sessionPort(ctx); const runDir = p.runDir(inp.session); const dir = path.join(runDir, 'artifacts', 'state'); fs.mkdirSync(dir, { recursive: true });
    // the quota is checked and the read written under one lock per run (Step 11 delta NEW-8: concurrent keeps passed it together)
    const prev = keepLocks.get(dir) ?? Promise.resolve(); let release; const mine = new Promise((res) => { release = res; }); keepLocks.set(dir, prev.then(() => mine)); await prev;
    try {
    const kept = fs.readdirSync(dir).filter((f) => f.endsWith('.json')); const bytes = kept.reduce((n, f) => n + fs.statSync(path.join(dir, f)).size, 0);
    if (kept.length >= keepMax() || bytes >= KEEP_MAX_BYTES) throw new StudioError('E_SESSION', `this run keeps at most ${keepMax()} state reads or ${KEEP_MAX_BYTES} bytes`, { kept: kept.length, bytes });
    const f = path.join(dir, `state-${r.tick}-${crypto.randomBytes(4).toString('hex')}.json`);
    fs.writeFileSync(f, JSON.stringify({ session: inp.session, tick: r.tick, game_clock: r.game_clock, generation: r.generation, select: r.select, detail: 'full', truncated: false, state: r.state, state_sha256: canon(r.state) }), { flag: 'wx' }); fs.chmodSync(f, 0o444);
    const a = describeArtifact(f, { runDir, runId: path.basename(runDir), kind: 'state', tick: r.tick }); r.kept = a;
    // the file's hash is also kept apart from it (Step 11 delta L-4: a checksum inside the file can be recomputed by an edit)
    fs.appendFileSync(path.join(dir, 'index.jsonl'), `${JSON.stringify({ file: path.basename(f), sha256: a.sha256 })}\n`);
    return withMeta(r, sessionMeta(ctx, inp.session, { tick: r.tick, artifacts: [a] }));
    } finally { release(); if (keepLocks.get(dir) === mine) keepLocks.delete(dir); }
  });

  reg.register({ ...common, id: 'state.schema', version: '1.0.0', summary: 'The adapter\'s typed, versioned projection: every readable path with its type, unit and class (canonical, presentation, wall, diagnostic), the entity kinds and the event kinds',
    side_effect: 'read', timeout_ms: 5000, idempotent: true, input: obj({ session: SID }, ['session']),
    output: { type: 'object', required: ['projection'], properties: { projection: { type: ['object', 'null'] }, declared: { type: 'boolean' } } },
    examples: [{ input: { session: 'session-20261214T000000000Z-abcdef' } }], cli: { positional: ['session'] },
  }, async (inp, ctx) => { const proj = sessionPort(ctx).projection?.(inp.session) ?? null; return withMeta({ projection: proj, declared: !!proj }, sessionMeta(ctx, inp.session)); });

  reg.register({ ...common, id: 'state.diff', version: '1.0.0', summary: 'What changed between a kept state read (state.keep) and another kept read or the state now: changed leaves with before and after',
    side_effect: 'read', timeout_ms: 10000, idempotent: true, errors: [...common.errors, 'E_PATH', 'E_SCHEMA', 'E_CHECK_FAILED'],
    input: obj({ session: SID, from: { type: 'string', maxLength: 300, description: 'the kept artifact path (artifacts/state/…)' }, to: { type: 'string', maxLength: 300, description: 'another kept artifact; default: read the same selector now' }, limit: PAGE(1000) }, ['session', 'from']),
    output: { type: 'object', required: ['changes', 'changed', 'truncated'], properties: { from_tick: TICK, to_tick: TICK, select: { type: 'string' }, changes: { type: 'array', items: { type: 'object' } }, changed: { type: 'integer', 'x-unit': 'leaves' }, truncated: { type: 'boolean' } } },
    examples: [{ input: { session: 'session-20261214T000000000Z-abcdef', from: 'artifacts/state/state-30-0a1b2c3d.json' } }], cli: { positional: ['session'] },
  }, async (inp, ctx) => {
    const runDir = sessionPort(ctx).runDir(inp.session);
    const load = (rel) => {
      let f; try { f = resolveWithin(path.join(runDir, rel), [path.join(runDir, 'artifacts', 'state')]); } catch (e) { throw new StudioError('E_PATH', `${rel}: ${e.message} (kept reads live in this session's artifacts/state)`, { path: rel }); }   // no absolute path in an answer (review M-4)
      if (!fs.existsSync(f)) throw new StudioError('E_PATH', `no kept read ${rel} in this session (state.keep writes one)`, { path: rel });
      let j; try { j = JSON.parse(fs.readFileSync(f, 'utf8')); } catch (e) { throw new StudioError('E_SCHEMA', `${rel} is not a kept read (${e.message})`, { path: rel }); }
      if (!j || typeof j.select !== 'string' || typeof j.session !== 'string' || !('state' in j)) throw new StudioError('E_SCHEMA', `${rel} is not a kept read`, { path: rel });
      if (j.session !== inp.session) throw new StudioError('E_SCHEMA', `${rel} was kept by another session`, { kept_by: j.session });
      if (j.state_sha256 !== canon(j.state)) throw new StudioError('E_CHECK_FAILED', `${rel} was changed after it was kept (checksum)`, { path: rel });
      const idx = path.join(path.dirname(f), 'index.jsonl'); const want = fs.existsSync(idx) ? fs.readFileSync(idx, 'utf8').split('\n').filter(Boolean).map((l) => JSON.parse(l)).find((e) => e.file === path.basename(f)) : null;
      const got = crypto.createHash('sha256').update(fs.readFileSync(f)).digest('hex');
      if (!want || want.sha256 !== got) throw new StudioError('E_CHECK_FAILED', `${rel} is not the read that was kept (its hash is not the one recorded when it was kept)`, { path: rel });
      if (j.truncated || j.detail === 'summary') throw new StudioError('E_SCHEMA', `${rel} is a summary or a truncated read: it cannot be diffed against a full one`, { path: rel });   // review M-1
      return j;
    };
    const a = load(inp.from);
    const b = inp.to ? load(inp.to) : await readState(ctx, inp.session, a.select);
    if (!inp.to && b.truncated) throw new StudioError('E_SCHEMA', 'the state now is larger than one answer: it cannot be diffed in full', { keys_total: b.keys_total });
    if (inp.to && b.select !== a.select) throw new StudioError('E_SCHEMA', `the two reads selected ${a.select} and ${b.select}`);
    // a read of one path keeps {value}; its leaves are named from the selector (player.x, not value.x)
    const val = (r) => (r.select === 'all' ? r.state : r.state?.value);
    const pre = a.select === 'all' ? '' : a.select;
    const la = leaves(val(a), pre); const lb = leaves(val(b), pre); const changes = [];
    for (const k of new Set([...la.keys(), ...lb.keys()])) { const x = la.get(k); const y = lb.get(k); if (JSON.stringify(x) !== JSON.stringify(y)) changes.push({ path: k || a.select, before: x ?? null, after: y ?? null }); }
    changes.sort((p, q) => (p.path < q.path ? -1 : 1)); const limit = inp.limit ?? 1000;
    return withMeta({ from_tick: a.tick, to_tick: b.tick, select: a.select, changes: changes.slice(0, limit), changed: changes.length, truncated: changes.length > limit }, sessionMeta(ctx, inp.session));
  });

  reg.register({ ...common, id: 'state.hash', version: '1.0.0', summary: 'Canonical SHA-256 of the game state projection at the current tick, with the game\'s own clock',
    side_effect: 'read', timeout_ms: 10000, idempotent: true, input: obj({ session: SID }, ['session']),
    output: { type: 'object', required: ['tick', 'sha256'], properties: { tick: TICK, game_clock: TICK, sha256: { type: 'string' } } },
    examples: [{ input: { session: 'session-20261214T000000000Z-abcdef' } }], cli: { positional: ['session'] },
  }, async (inp, ctx) => { const r = await sessionPort(ctx).request(inp.session, 'state.hash'); return withMeta(r, sessionMeta(ctx, inp.session, { tick: r.tick })); });

  const EVENTS_OUT = { type: 'object', required: ['events'], properties: { tick: TICK, events: { type: 'array', items: { type: 'object' } }, next_seq: { type: 'integer', 'x-unit': 'seq' }, last_seq: { type: 'integer', 'x-unit': 'seq' },
    oldest_seq: { type: 'integer', 'x-unit': 'seq', description: 'the oldest event the game\'s bounded buffer still holds' }, truncated: { type: 'boolean', description: 'more events than the limit: continue from next_seq' },
    lost: { type: 'integer', 'x-unit': 'events', description: 'events after seq the buffer no longer holds' }, upstream_gaps: { type: 'integer', 'x-unit': 'gaps', description: 'times after seq the game\'s own event buffer turned over before the adapter read it: events there may be missing, in unknown number (Step 27 review; Corn\'s 64-entry log)' }, timed_out: { type: 'boolean' }, cursor: { type: 'string' },
    timeline: { type: 'integer', 'x-unit': 'applies', description: 'checkpoints applied to this session so far: after one, event seqs are reused by the new run' }, rewound: { type: 'boolean', description: 'a checkpoint was applied while this subscription waited' } } };
  reg.register({ ...common, id: 'events.since', version: '1.2.0', summary: 'Game events after a sequence number, each stamped with the game tick it happened at; paged (limit, next_seq), filtered by kind, with the bounded buffer\'s window and lost events stated',
    side_effect: 'read', timeout_ms: 10000, idempotent: true, input: obj({ session: SID, seq: { type: 'integer', minimum: 0, 'x-unit': 'seq' }, limit: PAGE(1000), kinds: KINDS }, ['session']),
    output: EVENTS_OUT,
    examples: [{ input: { session: 'session-20261214T000000000Z-abcdef', seq: 0 } }], cli: { positional: ['session'] },
  }, async (inp, ctx) => withMeta(await sessionPort(ctx).request(inp.session, 'events.since', { seq: inp.seq ?? 0, limit: inp.limit ?? 1000, kinds: inp.kinds ?? [] }), sessionMeta(ctx, inp.session)));

  reg.register({ ...common, id: 'events.tail', version: '1.1.0', summary: 'The most recent game events (at most limit), optionally of some kinds',
    side_effect: 'read', timeout_ms: 10000, idempotent: true, input: obj({ session: SID, limit: PAGE(100), kinds: KINDS }, ['session']), output: EVENTS_OUT,
    examples: [{ input: { session: 'session-20261214T000000000Z-abcdef', limit: 20 } }], cli: { positional: ['session'] },
  }, async (inp, ctx) => withMeta(await sessionPort(ctx).request(inp.session, 'events.tail', { limit: inp.limit ?? 100, kinds: inp.kinds ?? [] }), sessionMeta(ctx, inp.session)));

  reg.register({ ...common, id: 'events.subscribe', version: '1.2.0', summary: 'Wait for game events after a cursor (a long poll answered by the runtime when an event arrives or at wait_ms); the cursor belongs to its session',
    side_effect: 'read', timeout_ms: 30000, idempotent: true, errors: [...common.errors, 'E_SCHEMA'],
    input: obj({ session: SID, cursor: { type: 'string', pattern: '^session-[0-9]{8}T[0-9]{9}Z-[0-9a-f]{6}:[0-9]{1,18}(@[0-9]{1,9})?$', description: 'from the previous answer (session:seq, @timeline after a checkpoint was applied); omitted: from now' }, kinds: KINDS, limit: PAGE(100),
      wait_ms: { type: 'integer', minimum: 0, maximum: 25000, default: 10000, 'x-unit': 'ms' } }, ['session']),
    output: EVENTS_OUT,
    examples: [{ input: { session: 'session-20261214T000000000Z-abcdef', wait_ms: 5000 } }], cli: { positional: ['session'] },
  }, async (inp, ctx) => {
    const port = sessionPort(ctx); let seq; let timeline;
    if (inp.cursor) {
      const [body, tl] = inp.cursor.split('@');
      const [sid, n] = [body.slice(0, body.lastIndexOf(':')), body.slice(body.lastIndexOf(':') + 1)];
      if (sid !== inp.session) throw new StudioError('E_SCHEMA', 'the cursor belongs to another session', { cursor_session: sid, session: inp.session });
      seq = Number(n); timeline = Number(tl ?? 0);   // a cursor names the timeline it was read in (Step 12 review L-6)
    } else { const t = await port.request(inp.session, 'events.tail', { limit: 1 }); seq = t.last_seq; timeline = t.timeline ?? 0; }
    const wait = inp.wait_ms ?? 10000;
    const r = await port.request(inp.session, 'events.subscribe', { seq, kinds: inp.kinds ?? [], limit: inp.limit ?? 100, wait_ms: wait, timeline }, { timeoutMs: wait + 4000 });
    const tl = r.timeline ?? 0;
    return withMeta({ ...r, cursor: tl ? `${inp.session}:${r.next_seq}@${tl}` : `${inp.session}:${r.next_seq}` }, sessionMeta(ctx, inp.session));
  });

  reg.register({ ...common, id: 'entity.list', version: '1.1.0', summary: 'One page of the game\'s entities with stable ids (kind, offset, limit ≤ 1000) and the total; the adapter builds the page, nothing walks every entity',
    side_effect: 'read', timeout_ms: 10000, idempotent: true, input: obj({ session: SID, kind: { type: 'string', pattern: '^[a-z_]{1,32}$' }, offset: { type: 'integer', minimum: 0, maximum: 1000000000000, default: 0, 'x-unit': 'items' }, limit: PAGE(100),
      after_id: { type: 'string', pattern: ENTITY_ID, description: 'a cursor: the page after this id in id order (stable over a live set; an offset skips entities that left)' } }, ['session']),
    output: { type: 'object', required: ['items', 'total', 'truncated'], properties: { tick: TICK, generation: { type: 'integer', 'x-unit': 'attaches', description: 'ids are scoped to this scene generation' }, scene: { type: 'string' },
      items: { type: 'array', items: { type: 'object' } }, offset: { type: 'integer', 'x-unit': 'items' }, limit: { type: 'integer', 'x-unit': 'items' }, total: TICK, truncated: { type: 'boolean' }, spaces: { type: 'object', description: 'where the x and y of each kind are: screen (the canvas: where a finger goes), world (under the game\'s camera, in pixels) or rules (the game\'s own units: no place on a picture)' } } },
    examples: [{ input: { session: 'session-20261214T000000000Z-abcdef', kind: 'coin' } }], cli: { positional: ['session'] },
  }, async (inp, ctx) => {
    const kinds = (sessionPort(ctx).projection?.(inp.session)?.entities ?? null)?.map((e) => e.kind);
    if (inp.kind && kinds && !kinds.includes(inp.kind)) throw new StudioError('E_UNSUPPORTED', `entity kind ${inp.kind} is not declared (kinds: ${kinds.join(', ')})`, { kinds });
    // where x and y are: 'screen' is a point of the game's canvas (where a finger goes), 'world' a place under its camera, 'rules' the game's own units. The editor puts its markers by it
    const declared = sessionPort(ctx).projection?.(inp.session)?.entities ?? []; const spaces = Object.fromEntries([['ui', 'screen'], ...declared.map((e) => [e.kind, e.space ?? (e.kind === 'ui' ? 'screen' : 'world')])]);
    const page = await sessionPort(ctx).request(inp.session, 'entity.list', { kind: inp.kind ?? '', offset: inp.offset ?? 0, limit: inp.limit ?? 100, ...(inp.after_id ? { after_id: inp.after_id } : {}) });
    return withMeta({ ...page, spaces }, sessionMeta(ctx, inp.session));
  });

  reg.register({ ...common, id: 'entity.inspect', version: '1.1.0', summary: 'One entity\'s state by its stable id; found: false when it does not exist (a collected coin, a bullet gone) — never an empty object taken for zero',
    side_effect: 'read', timeout_ms: 10000, idempotent: true, input: obj({ session: SID, id: { type: 'string', pattern: ENTITY_ID },
      generation: { type: 'integer', minimum: 0, 'x-unit': 'attaches', description: 'the generation the id was listed in: another one answers found: false, scene_changed: true (a level change reuses names)' } }, ['session', 'id']),
    output: { type: 'object', required: ['id', 'found'], properties: { tick: TICK, id: { type: 'string' }, found: { type: 'boolean' }, generation: { type: 'integer', 'x-unit': 'attaches' }, scene: { type: 'string' }, scene_changed: { type: 'boolean' }, state: { type: 'object' } } },
    examples: [{ input: { session: 'session-20261214T000000000Z-abcdef', id: 'player' } }], cli: { positional: ['session', 'id'] },
  }, async (inp, ctx) => withMeta(await sessionPort(ctx).request(inp.session, 'entity.inspect', { id: inp.id, ...(inp.generation !== undefined ? { generation: inp.generation } : {}) }), sessionMeta(ctx, inp.session)));

  reg.register({ ...common, id: 'runtime.inspect', version: '1.0.0', summary: 'The runtime counters (requests, reads, deferred reads, bytes, events, subscriptions, trace, observation work, memory) and the session view: wall and diagnostic data, never game state',
    side_effect: 'read', timeout_ms: 5000, idempotent: true, input: obj({ session: SID }, ['session']),
    output: { type: 'object', required: ['runtime', 'session'], properties: { runtime: { type: 'object' }, session: { type: 'object' } } },
    examples: [{ input: { session: 'session-20261214T000000000Z-abcdef' } }], cli: { positional: ['session'] },
  }, async (inp, ctx) => { const port = sessionPort(ctx); const rt = await port.request(inp.session, 'runtime.inspect', {}); return withMeta({ runtime: rt, session: port.get(inp.session) }, sessionMeta(ctx, inp.session)); });

  reg.register({ ...common, id: 'trace.start', version: '1.0.0', summary: 'Record an observation (tick, game clock, state hash, hold and mismatch counters) after every Nth tick, in the runtime',
    side_effect: 'control', timeout_ms: 10000, idempotent: true, input: obj({ session: SID, every: { type: 'integer', minimum: 1, maximum: 100000, 'x-unit': 'ticks' } }, ['session']),
    output: { type: 'object', required: ['every'], properties: { every: { type: 'integer', 'x-unit': 'ticks' }, ring: { type: 'integer', 'x-unit': 'rows' } } },
    examples: [{ input: { session: 'session-20261214T000000000Z-abcdef', every: 10 } }], cli: { positional: ['session'] },
  }, async (inp, ctx) => withMeta((await sessionPort(ctx).request(inp.session, 'trace.start', { every: inp.every ?? 1 }, { mutation: true })).result, sessionMeta(ctx, inp.session)));

  reg.register({ ...common, id: 'trace.get', version: '1.1.0', summary: 'A page of the observations recorded since trace.start (a ring of 20,000 rows): rows after `since`, next, truncated, and the rows the ring dropped',
    side_effect: 'read', timeout_ms: 30000, idempotent: true,
    input: obj({ session: SID, since: { type: 'integer', minimum: 0, default: 0, 'x-unit': 'rows', description: 'the row seq to continue after (next of the previous page)' }, limit: { type: 'integer', minimum: 1, maximum: 2000, default: 1000, 'x-unit': 'rows' } }, ['session']),
    output: { type: 'object', required: ['rows', 'tick'], properties: { rows: { type: 'array', items: { type: 'object' } }, tick: TICK, next: { type: 'integer', 'x-unit': 'rows' }, truncated: { type: 'boolean' },
      oldest_seq: { type: 'integer', 'x-unit': 'rows' }, last_seq: { type: 'integer', 'x-unit': 'rows' }, lost: { type: 'integer', 'x-unit': 'rows', description: 'rows after since the ring no longer holds' }, every: { type: 'integer', 'x-unit': 'ticks' } } },
    examples: [{ input: { session: 'session-20261214T000000000Z-abcdef' } }, { input: { session: 'session-20261214T000000000Z-abcdef', since: 1000 } }], cli: { positional: ['session'] },
  }, async (inp, ctx) => withMeta(await sessionPort(ctx).request(inp.session, 'trace.get', { since: inp.since ?? 0, limit: inp.limit ?? 1000 }, { timeoutMs: 25000 }), sessionMeta(ctx, inp.session)));
}
