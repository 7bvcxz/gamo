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
const KINDS = { type: 'array', maxItems: 32, items: { type: 'string', pattern: '^[a-z_]{1,32}$' }, description: 'only these event kinds' };
const PAGE = (def) => ({ type: 'integer', minimum: 1, maximum: 1000, default: def, 'x-unit': 'items' });
const MAX_BYTES = 1048576;

/** A read of state.get through the projection rules: undeclared → E_UNSUPPORTED; declared but absent → present: false. */
async function readState(ctx, sid, select, detail = 'full', maxBytes = MAX_BYTES) {
  const port = sessionPort(ctx); const proj = port.projection?.(sid) ?? null;
  const d = resolveSelect(proj, select);
  if (d.declared === false) throw new StudioError('E_UNSUPPORTED', `"${select}" is not declared by the adapter's projection (absent is not zero: state.schema lists what is)`, { select, projection_version: proj.version });
  const r = await port.request(sid, 'state.get', { select });
  let st = r.state; let present = true;
  if (select !== 'all') { if (st && Object.hasOwn(st, 'error')) { present = false; st = { value: null }; } }
  const holder = select === 'all' ? { value: st } : st;
  const red = redact(proj, select, holder.value); holder.value = red.value;
  let truncated = false;
  if (detail === 'summary') holder.value = summarize(holder.value);
  else if (Buffer.byteLength(JSON.stringify(holder.value ?? null)) > maxBytes) { holder.value = summarize(holder.value); truncated = true; }
  return { ...r, state: select === 'all' ? holder.value : holder, select, present, class: d.class, type: d.type ?? null, unit: d.unit ?? null, projection_version: proj?.version ?? null, redacted: red.redacted, truncated, detail };
}

export function register(reg) {
  reg.register({ ...common, id: 'state.get', version: '1.1.0', summary: 'Read the game state through the adapter\'s typed projection: all (canonical), or a declared dotted path; undeclared paths are refused, declared-but-absent ones say present: false',
    side_effect: 'read', timeout_ms: 10000, idempotent: true,
    input: obj({ session: SID, select: SELECT, detail: { enum: ['full', 'summary'], default: 'full', description: 'summary: nested objects and arrays reduced to their size' },
      max_bytes: { type: 'integer', minimum: 64, maximum: 4194304, default: MAX_BYTES, 'x-unit': 'bytes', description: 'a larger value is returned as its summary, truncated: true' },
      keep: { type: 'boolean', description: 'also write the read as a state artifact (for state.diff)' } }, ['session']),
    output: { type: 'object', required: ['tick', 'state'], properties: { tick: TICK, game_clock: TICK, game_seconds: { type: 'string', description: 'ticks / rate, reduced' }, presentation_tick: { type: ['string', 'null'], description: 'the tick presentation shows (= tick under Studio\'s clock; null under the game\'s own driver)' },
      mode: { type: 'string' }, state: { type: 'object' }, select: { type: 'string' }, present: { type: 'boolean' }, class: { type: ['string', 'null'], enum: ['canonical', 'presentation', 'wall', 'diagnostic', 'mixed', null] },
      type: { type: ['string', 'null'] }, unit: { type: ['string', 'null'] }, projection_version: { type: ['string', 'null'] }, redacted: { type: 'integer', 'x-unit': 'fields' }, truncated: { type: 'boolean' }, detail: { type: 'string' }, kept: { type: 'object' } } },
    examples: [{ input: { session: 'session-20261214T000000000Z-abcdef' } }, { input: { session: 'session-20261214T000000000Z-abcdef', select: 'player' }, cli: 'gstudio state.get <session> --select player' }], cli: { positional: ['session'] },
  }, async (inp, ctx) => {
    const r = await readState(ctx, inp.session, inp.select ?? 'all', inp.detail ?? 'full', inp.max_bytes ?? MAX_BYTES);
    let artifacts;
    if (inp.keep) {
      const p = sessionPort(ctx); const runDir = p.runDir(inp.session); const dir = path.join(runDir, 'artifacts', 'state'); fs.mkdirSync(dir, { recursive: true });
      const f = path.join(dir, `state-${r.tick}-${crypto.randomBytes(4).toString('hex')}.json`);
      fs.writeFileSync(f, JSON.stringify({ session: inp.session, tick: r.tick, game_clock: r.game_clock, select: r.select, state: r.state }), { flag: 'wx' }); fs.chmodSync(f, 0o444);
      const a = describeArtifact(f, { runDir, runId: path.basename(runDir), kind: 'state', tick: r.tick }); r.kept = a; artifacts = [a];
    }
    return withMeta(r, sessionMeta(ctx, inp.session, { tick: r.tick, ...(artifacts ? { artifacts } : {}) }));
  });

  reg.register({ ...common, id: 'state.schema', version: '1.0.0', summary: 'The adapter\'s typed, versioned projection: every readable path with its type, unit and class (canonical, presentation, wall, diagnostic), the entity kinds and the event kinds',
    side_effect: 'read', timeout_ms: 5000, idempotent: true, input: obj({ session: SID }, ['session']),
    output: { type: 'object', required: ['projection'], properties: { projection: { type: ['object', 'null'] }, declared: { type: 'boolean' } } },
    examples: [{ input: { session: 'session-20261214T000000000Z-abcdef' } }], cli: { positional: ['session'] },
  }, async (inp, ctx) => { const proj = sessionPort(ctx).projection?.(inp.session) ?? null; return withMeta({ projection: proj, declared: !!proj }, sessionMeta(ctx, inp.session)); });

  reg.register({ ...common, id: 'state.diff', version: '1.0.0', summary: 'What changed between a kept state read (state.get --keep) and another kept read or the state now: changed leaves with before and after',
    side_effect: 'read', timeout_ms: 10000, idempotent: true, errors: [...common.errors, 'E_PATH', 'E_SCHEMA'],
    input: obj({ session: SID, from: { type: 'string', maxLength: 300, description: 'the kept artifact path (artifacts/state/…)' }, to: { type: 'string', maxLength: 300, description: 'another kept artifact; default: read the same selector now' }, limit: PAGE(1000) }, ['session', 'from']),
    output: { type: 'object', required: ['changes', 'changed', 'truncated'], properties: { from_tick: TICK, to_tick: TICK, select: { type: 'string' }, changes: { type: 'array', items: { type: 'object' } }, changed: { type: 'integer', 'x-unit': 'leaves' }, truncated: { type: 'boolean' } } },
    examples: [{ input: { session: 'session-20261214T000000000Z-abcdef', from: 'artifacts/state/state-30-0a1b2c3d.json' } }], cli: { positional: ['session'] },
  }, async (inp, ctx) => {
    const runDir = sessionPort(ctx).runDir(inp.session);
    const load = (rel) => {
      let f; try { f = resolveWithin(path.join(runDir, rel), [path.join(runDir, 'artifacts', 'state')]); } catch (e) { throw new StudioError('E_PATH', `${rel}: ${e.message} (kept reads live in this session's artifacts/state)`, e.details); }
      if (!fs.existsSync(f)) throw new StudioError('E_PATH', `no kept read ${rel} in this session (state.get --keep writes one)`, { path: rel });
      const j = JSON.parse(fs.readFileSync(f, 'utf8')); if (j.session !== inp.session) throw new StudioError('E_SCHEMA', `${rel} was kept by another session`, { kept_by: j.session });
      return j;
    };
    const a = load(inp.from);
    const b = inp.to ? load(inp.to) : await readState(ctx, inp.session, a.select);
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
    lost: { type: 'integer', 'x-unit': 'events', description: 'events after seq the buffer no longer holds' }, timed_out: { type: 'boolean' }, cursor: { type: 'string' } } };
  reg.register({ ...common, id: 'events.since', version: '1.1.0', summary: 'Game events after a sequence number, each stamped with the game tick it happened at; paged (limit, next_seq), filtered by kind, with the bounded buffer\'s window and lost events stated',
    side_effect: 'read', timeout_ms: 10000, idempotent: true, input: obj({ session: SID, seq: { type: 'integer', minimum: 0, 'x-unit': 'seq' }, limit: PAGE(1000), kinds: KINDS }, ['session']),
    output: EVENTS_OUT,
    examples: [{ input: { session: 'session-20261214T000000000Z-abcdef', seq: 0 } }], cli: { positional: ['session'] },
  }, async (inp, ctx) => withMeta(await sessionPort(ctx).request(inp.session, 'events.since', { seq: inp.seq ?? 0, limit: inp.limit ?? 1000, kinds: inp.kinds ?? [] }), sessionMeta(ctx, inp.session)));

  reg.register({ ...common, id: 'events.tail', version: '1.0.0', summary: 'The most recent game events (at most limit), optionally of some kinds',
    side_effect: 'read', timeout_ms: 10000, idempotent: true, input: obj({ session: SID, limit: PAGE(100), kinds: KINDS }, ['session']), output: EVENTS_OUT,
    examples: [{ input: { session: 'session-20261214T000000000Z-abcdef', limit: 20 } }], cli: { positional: ['session'] },
  }, async (inp, ctx) => withMeta(await sessionPort(ctx).request(inp.session, 'events.tail', { limit: inp.limit ?? 100, kinds: inp.kinds ?? [] }), sessionMeta(ctx, inp.session)));

  reg.register({ ...common, id: 'events.subscribe', version: '1.0.0', summary: 'Wait for game events after a cursor (a long poll answered by the runtime when an event arrives or at wait_ms); the cursor belongs to its session',
    side_effect: 'read', timeout_ms: 30000, idempotent: true, errors: [...common.errors, 'E_SCHEMA'],
    input: obj({ session: SID, cursor: { type: 'string', pattern: '^session-[0-9]{8}T[0-9]{9}Z-[0-9a-f]{6}:[0-9]{1,18}$', description: 'from the previous answer; omitted: from now' }, kinds: KINDS, limit: PAGE(100),
      wait_ms: { type: 'integer', minimum: 0, maximum: 25000, default: 10000, 'x-unit': 'ms' } }, ['session']),
    output: EVENTS_OUT,
    examples: [{ input: { session: 'session-20261214T000000000Z-abcdef', wait_ms: 5000 } }], cli: { positional: ['session'] },
  }, async (inp, ctx) => {
    const port = sessionPort(ctx); let seq;
    if (inp.cursor) {
      const [sid, n] = [inp.cursor.slice(0, inp.cursor.lastIndexOf(':')), inp.cursor.slice(inp.cursor.lastIndexOf(':') + 1)];
      if (sid !== inp.session) throw new StudioError('E_SCHEMA', 'the cursor belongs to another session', { cursor_session: sid, session: inp.session });
      seq = Number(n);
    } else seq = (await port.request(inp.session, 'events.tail', { limit: 1 })).last_seq;
    const wait = inp.wait_ms ?? 10000;
    const r = await port.request(inp.session, 'events.subscribe', { seq, kinds: inp.kinds ?? [], limit: inp.limit ?? 100, wait_ms: wait }, { timeoutMs: wait + 4000 });
    return withMeta({ ...r, cursor: `${inp.session}:${r.next_seq}` }, sessionMeta(ctx, inp.session));
  });

  reg.register({ ...common, id: 'entity.list', version: '1.0.0', summary: 'One page of the game\'s entities with stable ids (kind, offset, limit ≤ 1000) and the total; the adapter builds the page, nothing walks every entity',
    side_effect: 'read', timeout_ms: 10000, idempotent: true, input: obj({ session: SID, kind: { type: 'string', pattern: '^[a-z_]{1,32}$' }, offset: { type: 'integer', minimum: 0, maximum: 1000000000000, default: 0, 'x-unit': 'items' }, limit: PAGE(100) }, ['session']),
    output: { type: 'object', required: ['items', 'total', 'truncated'], properties: { tick: TICK, items: { type: 'array', items: { type: 'object' } }, offset: { type: 'integer', 'x-unit': 'items' }, limit: { type: 'integer', 'x-unit': 'items' }, total: TICK, truncated: { type: 'boolean' } } },
    examples: [{ input: { session: 'session-20261214T000000000Z-abcdef', kind: 'coin' } }], cli: { positional: ['session'] },
  }, async (inp, ctx) => {
    const kinds = (sessionPort(ctx).projection?.(inp.session)?.entities ?? null)?.map((e) => e.kind);
    if (inp.kind && kinds && !kinds.includes(inp.kind)) throw new StudioError('E_UNSUPPORTED', `entity kind ${inp.kind} is not declared (kinds: ${kinds.join(', ')})`, { kinds });
    return withMeta(await sessionPort(ctx).request(inp.session, 'entity.list', { kind: inp.kind ?? '', offset: inp.offset ?? 0, limit: inp.limit ?? 100 }), sessionMeta(ctx, inp.session));
  });

  reg.register({ ...common, id: 'entity.inspect', version: '1.0.0', summary: 'One entity\'s state by its stable id; found: false when it does not exist (a collected coin, a bullet gone) — never an empty object taken for zero',
    side_effect: 'read', timeout_ms: 10000, idempotent: true, input: obj({ session: SID, id: { type: 'string', pattern: '^[a-z_]{1,32}(:[A-Za-z0-9_]{1,64})?$' } }, ['session', 'id']),
    output: { type: 'object', required: ['id', 'found'], properties: { tick: TICK, id: { type: 'string' }, found: { type: 'boolean' }, state: { type: 'object' } } },
    examples: [{ input: { session: 'session-20261214T000000000Z-abcdef', id: 'player' } }], cli: { positional: ['session', 'id'] },
  }, async (inp, ctx) => withMeta(await sessionPort(ctx).request(inp.session, 'entity.inspect', { id: inp.id }), sessionMeta(ctx, inp.session)));

  reg.register({ ...common, id: 'runtime.inspect', version: '1.0.0', summary: 'The runtime counters (requests, reads, deferred reads, bytes, events, subscriptions, trace, observation work, memory) and the session view: wall and diagnostic data, never game state',
    side_effect: 'read', timeout_ms: 5000, idempotent: true, input: obj({ session: SID }, ['session']),
    output: { type: 'object', required: ['runtime', 'session'], properties: { runtime: { type: 'object' }, session: { type: 'object' } } },
    examples: [{ input: { session: 'session-20261214T000000000Z-abcdef' } }], cli: { positional: ['session'] },
  }, async (inp, ctx) => { const port = sessionPort(ctx); const rt = await port.request(inp.session, 'runtime.inspect', {}); return withMeta({ runtime: rt, session: port.get(inp.session) }, sessionMeta(ctx, inp.session)); });

  reg.register({ ...common, id: 'trace.start', version: '1.0.0', summary: 'Record an observation (tick, game clock, state hash, hold and mismatch counters) after every Nth tick, in the runtime',
    side_effect: 'control', timeout_ms: 10000, idempotent: true, input: obj({ session: SID, every: { type: 'integer', minimum: 1, maximum: 100000, 'x-unit': 'ticks' } }, ['session']),
    output: { type: 'object', required: ['every'], properties: { every: { type: 'integer', 'x-unit': 'ticks' } } },
    examples: [{ input: { session: 'session-20261214T000000000Z-abcdef', every: 10 } }], cli: { positional: ['session'] },
  }, async (inp, ctx) => withMeta((await sessionPort(ctx).request(inp.session, 'trace.start', { every: inp.every ?? 1 }, { mutation: true })).result, sessionMeta(ctx, inp.session)));

  reg.register({ ...common, id: 'trace.get', version: '1.0.0', summary: 'The observations recorded since trace.start (the observation set of T-LOOP-EQUIV v2)',
    side_effect: 'read', timeout_ms: 30000, idempotent: true, input: obj({ session: SID }, ['session']),
    output: { type: 'object', required: ['rows', 'tick'], properties: { rows: { type: 'array', items: { type: 'object' } }, tick: TICK } },
    examples: [{ input: { session: 'session-20261214T000000000Z-abcdef' } }], cli: { positional: ['session'] },
  }, async (inp, ctx) => withMeta(await sessionPort(ctx).request(inp.session, 'trace.get', {}, { timeoutMs: 25000 }), sessionMeta(ctx, inp.session)));
}
