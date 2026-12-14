// time.* (Step 07; hardened in 08–09): the session clock — CLOCK_CONTRACT.md is normative.
import { withMeta } from '../../registry/registry.mjs';
import { SID, TICK, obj, sessionPort, sessionMeta } from '../../core/sessionargs.mjs';

const CLOCK = { type: 'object', required: ['mode', 'tick', 'held'], properties: {
  mode: { type: 'string' }, speed: { type: 'string' }, rate_hz: { type: 'integer', 'x-unit': 'hz' }, tick: TICK, game_clock: { type: ['string', 'null'] },
  held: { type: 'object', properties: { reasons: { type: 'array' }, frames: { type: 'integer', 'x-unit': 'frames' }, ticks_while_held: { type: 'integer', 'x-unit': 'ticks' } } },
  debt_ticks: { type: 'string' }, debt_rebased_ticks_total: { type: 'string' }, effective_speed: { type: 'number', 'x-unit': 'x realtime' }, clock_mismatches: { type: 'integer', 'x-unit': 'ticks' },
  barriers: { type: 'integer', 'x-unit': 'frames' }, attach_count: { type: 'integer', 'x-unit': 'attaches' }, pending_inputs: { type: 'integer', 'x-unit': 'inputs' },
  executed_in_request: { type: 'string' }, stopped_by: { type: 'string' } } };
const common = { capability: 'time', stateful: true, session: 'required', errors: ['E_SESSION', 'E_RUNTIME', 'E_UNSUPPORTED'] };

export function register(reg) {
  reg.register({ ...common, id: 'time.state', version: '1.0.0', summary: 'The session clock: mode, speed, tick, the game\'s own clock, holds, debt and effective speed',
    side_effect: 'read', timeout_ms: 10000, idempotent: true, input: obj({ session: SID }, ['session']), output: CLOCK,
    examples: [{ input: { session: 'session-20261214T000000000Z-abcdef' } }], cli: { positional: ['session'] },
  }, async (inp, ctx) => withMeta(await sessionPort(ctx).request(inp.session, 'clock.state'), sessionMeta(ctx, inp.session)));

  reg.register({ ...common, id: 'time.set', version: '1.0.0', summary: 'Set the clock mode (realtime, engine-fixed-step, step) and the speed (num/den or max); re-bases the anchor',
    side_effect: 'control', timeout_ms: 10000, idempotent: true, errors: [...common.errors, 'E_SCHEMA'],
    input: obj({ session: SID, mode: { enum: ['realtime', 'engine-fixed-step', 'step'] }, speed: { type: 'string', pattern: '^([1-9][0-9]{0,4}(/[1-9][0-9]{0,4})?|max)$', description: 'a positive rational (1, 10, 20, 1/2) or max' } }, ['session']),
    output: CLOCK, examples: [{ input: { session: 'session-20261214T000000000Z-abcdef', mode: 'engine-fixed-step', speed: '20' }, cli: 'gstudio time.set <session> --mode engine-fixed-step --speed 20' }], cli: { positional: ['session'] },
  }, async (inp, ctx) => withMeta((await sessionPort(ctx).request(inp.session, 'clock.set', { mode: inp.mode, speed: inp.speed }, { mutation: true })).result, sessionMeta(ctx, inp.session)));

  reg.register({ ...common, id: 'time.advance', version: '1.0.0', summary: 'Advance the session by N ticks, or until a state field meets a condition (checked after every tick), with a tick bound',
    side_effect: 'control', timeout_ms: 600000, cancellable: true, idempotent: false, errors: [...common.errors, 'E_SCHEMA', 'E_CANCELLED'],
    input: obj({ session: SID, ticks: { type: 'integer', minimum: 1, maximum: 10000000, 'x-unit': 'ticks' },
      until: obj({ path: { type: 'string', pattern: '^[a-z_][a-z0-9_.]*$' }, op: { enum: ['==', '!=', '>=', '<=', '>', '<'] }, value: { type: ['number', 'string', 'boolean'], 'x-unit': 'as the field' } }, ['path', 'op', 'value']),
      max_ticks: { type: 'integer', minimum: 1, maximum: 10000000, 'x-unit': 'ticks' } }, ['session']),
    output: CLOCK,
    examples: [{ input: { session: 'session-20261214T000000000Z-abcdef', ticks: 600 }, cli: 'gstudio time.advance <session> --ticks 600' },
      { input: { session: 'session-20261214T000000000Z-abcdef', until: { path: 'coins', op: '>=', value: 1 }, max_ticks: 3600 } }], cli: { positional: ['session'] },
  }, async (inp, ctx) => {
    const p = sessionPort(ctx);
    const stop = () => p.request(inp.session, 'clock.stop').catch(() => {});
    ctx.signal?.addEventListener('abort', stop, { once: true });
    try {
      const r = await p.request(inp.session, 'clock.advance', { ticks: inp.ticks, until: inp.until, max_ticks: inp.max_ticks }, { mutation: true, timeoutMs: 590000 });
      return withMeta(r.result, sessionMeta(ctx, inp.session, { tick: r.result.tick }));
    } finally { ctx.signal?.removeEventListener('abort', stop); }
  });
}
