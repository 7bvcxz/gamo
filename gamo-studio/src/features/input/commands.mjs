// input.* and env.* (Step 07): legal input through the game's own input map at a tick (CLOCK_CONTRACT
// §3, §5), and environment inputs (focus) that drive the game's own hold rules (§9). control.seed is
// the test-only bypass switch behind the seeded controls of T-LOOP-EQUIV v2: a fixture.
import { withMeta } from '../../registry/registry.mjs';
import { SID, TICK, obj, sessionPort, sessionMeta } from '../../core/sessionargs.mjs';

const ACK = { type: 'object', required: ['at_tick'], properties: { at_tick: TICK, pending: { type: 'integer', 'x-unit': 'inputs' } } };
const common = { capability: 'input', stateful: true, session: 'required', errors: ['E_SESSION', 'E_RUNTIME', 'E_UNSUPPORTED', 'E_TICK_PAST', 'E_SCHEMA'] };

export function register(reg) {
  reg.register({ ...common, id: 'input.send', version: '1.0.0', summary: 'Send a legal input action (tap, hold for N ticks, press, release) at a tick; it goes through the game\'s own input map',
    side_effect: 'input', timeout_ms: 10000, idempotent: false,
    input: obj({ session: SID, action: { type: 'string', pattern: '^[a-z_][a-z0-9_]{0,63}$' }, kind: { enum: ['tap', 'hold', 'press', 'release'] }, tick: TICK, hold_ticks: { type: 'integer', minimum: 1, maximum: 100000, 'x-unit': 'ticks' } }, ['session', 'action']),
    output: ACK, examples: [{ input: { session: 'session-20261214T000000000Z-abcdef', action: 'move_right', kind: 'hold', hold_ticks: 60 }, cli: 'gstudio input.send <session> --action move_right --kind hold --hold-ticks 60' }], cli: { positional: ['session'] },
  }, async (inp, ctx) => withMeta((await sessionPort(ctx).request(inp.session, 'input.send', { action: inp.action, kind: inp.kind ?? 'tap', tick: inp.tick !== undefined ? Number(inp.tick) : undefined, hold_ticks: inp.hold_ticks }, { mutation: true })).result, sessionMeta(ctx, inp.session)));

  reg.register({ ...common, id: 'env.send', version: '1.0.0', summary: 'Send an environment input (window focus) at a tick, lasting a number of rendered frames; it drives the game\'s own hold rule',
    side_effect: 'input', timeout_ms: 10000, idempotent: false,
    input: obj({ session: SID, kind: { enum: ['focus'] }, value: { type: 'boolean' }, tick: TICK, frames: { type: 'integer', minimum: 0, maximum: 100000, 'x-unit': 'frames' } }, ['session', 'kind', 'value']),
    output: ACK, examples: [{ input: { session: 'session-20261214T000000000Z-abcdef', kind: 'focus', value: false, frames: 120 } }], cli: { positional: ['session'] },
  }, async (inp, ctx) => withMeta((await sessionPort(ctx).request(inp.session, 'env.send', { kind: inp.kind, value: inp.value, tick: inp.tick !== undefined ? Number(inp.tick) : undefined, frames: inp.frames ?? 0 }, { mutation: true })).result, sessionMeta(ctx, inp.session)));

  reg.register({ ...common, id: 'input.batch', version: '1.0.0', summary: 'Schedule many tick-addressed inputs in one round trip (all or none): presses, releases, taps and holds',
    side_effect: 'input', timeout_ms: 10000, idempotent: false,
    input: obj({ session: SID, inputs: { type: 'array', minItems: 1, maxItems: 10000, items: obj({ action: { type: 'string', pattern: '^[A-Za-z_][A-Za-z0-9_]{0,63}$' }, kind: { enum: ['tap', 'hold', 'press', 'release'] }, tick: TICK, hold_ticks: { type: 'integer', minimum: 1, maximum: 1000000, 'x-unit': 'ticks' } }, ['action', 'tick']) } }, ['session', 'inputs']),
    output: { type: 'object', required: ['accepted'], properties: { accepted: { type: 'integer', 'x-unit': 'inputs' }, pending: { type: 'integer', 'x-unit': 'inputs' }, first_tick: TICK } },
    examples: [{ input: { session: 'session-20261214T000000000Z-abcdef', inputs: [{ action: 'dash', kind: 'tap', tick: '20' }, { action: 'move_right', kind: 'hold', tick: '30', hold_ticks: 60 }] } }], cli: { positional: ['session'] },
  }, async (inp, ctx) => withMeta((await sessionPort(ctx).request(inp.session, 'input.batch', { inputs: inp.inputs.map((x) => ({ ...x, tick: Number(x.tick) })) }, { mutation: true })).result, sessionMeta(ctx, inp.session)));

  reg.register({ ...common, id: 'control.seed', version: '1.0.0', summary: 'Test-only: switch a seeded bypass (skip one rule, ignore holds or barriers, skip a tick, plant an Engine.time_scale) so a must-fail control can be shown to fail',
    side_effect: 'fixture', timeout_ms: 10000, idempotent: true,
    input: obj({ session: SID, rule: { type: 'string', pattern: '^[a-z_]{1,32}$' }, on: { type: 'boolean' }, tick: { type: 'integer', minimum: 1, 'x-unit': 'ticks' },
      value: { type: 'number', minimum: 0.001, maximum: 1000, 'x-unit': 'as the rule', description: 'time_scale: the Engine.time_scale to plant (test hooks only; T-CLK-TIMESCALE, T-CLK-GUARD)' } }, ['session', 'rule']),
    output: { type: 'object', required: ['rule', 'on'], properties: { rule: { type: 'string' }, on: { type: 'boolean' } } },
    examples: [{ input: { session: 'session-20261214T000000000Z-abcdef', rule: 'modal', on: true } }], cli: { positional: ['session'] },
  }, async (inp, ctx) => withMeta((await sessionPort(ctx).request(inp.session, 'control.seed', { rule: inp.rule, on: inp.on ?? true, tick: inp.tick, value: inp.value }, { mutation: true })).result, sessionMeta(ctx, inp.session)));
}
