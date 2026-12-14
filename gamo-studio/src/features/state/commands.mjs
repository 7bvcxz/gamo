// state.* and events.* (Step 07; Step 11 grows them): the adapter's read projection, its canonical
// hash, and the game's own event stream.
import { withMeta } from '../../registry/registry.mjs';
import { SID, TICK, obj, sessionPort, sessionMeta } from '../../core/sessionargs.mjs';
const common = { capability: 'state', stateful: true, session: 'required', errors: ['E_SESSION', 'E_RUNTIME', 'E_UNSUPPORTED'] };

export function register(reg) {
  reg.register({ ...common, id: 'state.get', version: '1.0.0', summary: 'Read the game state through the adapter projection (all, or a dotted field such as player.x)',
    side_effect: 'read', timeout_ms: 10000, idempotent: true, input: obj({ session: SID, select: { type: 'string', pattern: '^[a-z_][a-z0-9_.]*$' } }, ['session']),
    output: { type: 'object', required: ['tick', 'state'], properties: { tick: TICK, state: { type: 'object' } } },
    examples: [{ input: { session: 'session-20261214T000000000Z-abcdef' } }, { input: { session: 'session-20261214T000000000Z-abcdef', select: 'player' }, cli: 'gstudio state.get <session> --select player' }], cli: { positional: ['session'] },
  }, async (inp, ctx) => { const r = await sessionPort(ctx).request(inp.session, 'state.get', { select: inp.select ?? 'all' }); return withMeta(r, sessionMeta(ctx, inp.session, { tick: r.tick })); });

  reg.register({ ...common, id: 'state.hash', version: '1.0.0', summary: 'Canonical SHA-256 of the game state projection at the current tick, with the game\'s own clock',
    side_effect: 'read', timeout_ms: 10000, idempotent: true, input: obj({ session: SID }, ['session']),
    output: { type: 'object', required: ['tick', 'sha256'], properties: { tick: TICK, game_clock: TICK, sha256: { type: 'string' } } },
    examples: [{ input: { session: 'session-20261214T000000000Z-abcdef' } }], cli: { positional: ['session'] },
  }, async (inp, ctx) => { const r = await sessionPort(ctx).request(inp.session, 'state.hash'); return withMeta(r, sessionMeta(ctx, inp.session, { tick: r.tick })); });

  reg.register({ ...common, id: 'events.since', version: '1.0.0', summary: 'Game events after a sequence number, each stamped with the game tick it happened at',
    side_effect: 'read', timeout_ms: 10000, idempotent: true, input: obj({ session: SID, seq: { type: 'integer', minimum: 0, 'x-unit': 'seq' } }, ['session']),
    output: { type: 'object', required: ['events'], properties: { events: { type: 'array', items: { type: 'object' } } } },
    examples: [{ input: { session: 'session-20261214T000000000Z-abcdef', seq: 0 } }], cli: { positional: ['session'] },
  }, async (inp, ctx) => withMeta(await sessionPort(ctx).request(inp.session, 'events.since', { seq: inp.seq ?? 0 }), sessionMeta(ctx, inp.session)));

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
