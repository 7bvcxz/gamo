// input.* and env.* (Step 07): legal input through the game's own input map at a tick (CLOCK_CONTRACT
// §3, §5), and environment inputs (focus) that drive the game's own hold rules (§9). control.seed is
// the test-only bypass switch behind the seeded controls of T-LOOP-EQUIV v2: a fixture.
import { withMeta } from '../../registry/registry.mjs';
import { StudioError } from '../../core/errors.mjs';
import { SID, TICK, obj, sessionPort, sessionMeta } from '../../core/sessionargs.mjs';
import { gestureProblem, gestureForRunner, DRAG_TICKS } from '../../core/gestures.mjs';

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

  reg.register({ ...common, id: 'input.gesture', version: '1.1.0', summary: 'Send a gesture at a tick: a key by name, a mouse click, a touch or a drag at a viewport position — through the game\'s own input handling (UI buttons included); durations in ticks',
    side_effect: 'input', timeout_ms: 10000, idempotent: false,
    input: obj({ session: SID, device: { enum: ['key', 'mouse', 'touch'] }, key: { type: 'string', pattern: '^[A-Za-z0-9 _+-]{1,32}$', description: 'key: a Godot key name (Space, Right, F, Escape)' },
      x: { type: 'number', minimum: 0, maximum: 16384, 'x-unit': 'px' }, y: { type: 'number', minimum: 0, maximum: 16384, 'x-unit': 'px' }, index: { type: 'integer', minimum: 0, maximum: 9, 'x-unit': 'finger' },
      kind: { enum: ['tap', 'hold', 'press', 'release', 'drag'] }, to: { type: 'object', additionalProperties: false, required: ['x', 'y'], properties: { x: { type: 'number', minimum: 0, maximum: 16384, 'x-unit': 'px' }, y: { type: 'number', minimum: 0, maximum: 16384, 'x-unit': 'px' } }, description: 'drag: where it goes, in a straight line over hold_ticks (12 when none are given), a move event at every tick (Step 30)' }, tick: TICK, hold_ticks: { type: 'integer', minimum: 1, maximum: 100000, 'x-unit': 'ticks' },
      hold_ms: { type: 'integer', minimum: 1, maximum: 3600000, 'x-unit': 'ms', description: 'a wall duration, converted to ticks at the session rate (recorded as ticks)' } }, ['session', 'device']),
    output: { ...ACK, properties: { ...ACK.properties, hold_ticks: { type: 'integer', 'x-unit': 'ticks' } } },
    examples: [{ input: { session: 'session-20261214T000000000Z-abcdef', device: 'key', key: 'Space' }, cli: 'gstudio input.gesture <session> --device key --key Space' }, { input: { session: 'session-20261214T000000000Z-abcdef', device: 'touch', x: 595, y: 328 } }], cli: { positional: ['session'] },
  }, async (inp, ctx) => {
    const port = sessionPort(ctx);
    // a duration is a number of ticks; a wall duration is converted once, here, at the session's rate (ARCHITECTURE §6.3)
    const rate = port.build?.(inp.session)?.rate ?? 60;
    const bad = gestureProblem(inp); if (bad) throw new StudioError('E_SCHEMA', `a gesture ${bad}`, { path: '/device' });
    const holdTicks = inp.hold_ticks ?? (inp.hold_ms ? Math.max(1, Math.round((inp.hold_ms * rate) / 1000)) : inp.kind === 'drag' ? DRAG_TICKS : 1);
    const r = (await port.request(inp.session, 'input.gesture', gestureForRunner({ device: inp.device, key: inp.key, x: inp.x, y: inp.y, index: inp.index, kind: inp.kind ?? 'tap', ...(inp.to ? { to: inp.to } : {}), hold_ticks: holdTicks, tick: inp.tick !== undefined ? Number(inp.tick) : undefined }), { mutation: true })).result;
    return withMeta({ ...r, hold_ticks: holdTicks }, sessionMeta(ctx, inp.session));
  });

  reg.register({ ...common, id: 'input.batch', version: '1.2.0', summary: 'Schedule many tick-addressed inputs in one round trip (all or none), actions and gestures in the order given: presses, releases, taps and holds',
    side_effect: 'input', timeout_ms: 10000, idempotent: false,
    input: obj({ session: SID, inputs: { type: 'array', minItems: 1, maxItems: 10000, items: obj({ action: { type: 'string', pattern: '^[A-Za-z_][A-Za-z0-9_]{0,63}$', description: 'an action of the game\'s input map; or a gesture (device and key, or x and y) instead' }, device: { enum: ['key', 'mouse', 'touch'] }, key: { type: 'string', pattern: '^[A-Za-z0-9 _+-]{1,32}$', description: 'key: a Godot key name' },
      x: { type: 'number', minimum: 0, maximum: 16384, 'x-unit': 'px' }, y: { type: 'number', minimum: 0, maximum: 16384, 'x-unit': 'px' }, index: { type: 'integer', minimum: 0, maximum: 9, 'x-unit': 'finger' }, kind: { enum: ['tap', 'hold', 'press', 'release', 'drag'] }, to: { type: 'object', additionalProperties: false, required: ['x', 'y'], properties: { x: { type: 'number', minimum: 0, maximum: 16384, 'x-unit': 'px' }, y: { type: 'number', minimum: 0, maximum: 16384, 'x-unit': 'px' } }, description: 'drag: where it goes, in a straight line over hold_ticks (12 when none are given), a move event at every tick (Step 30)' }, tick: TICK, hold_ticks: { type: 'integer', minimum: 1, maximum: 1000000, 'x-unit': 'ticks' } }, ['tick']) } }, ['session', 'inputs']),
    output: { type: 'object', required: ['accepted'], properties: { accepted: { type: 'integer', 'x-unit': 'inputs' }, pending: { type: 'integer', 'x-unit': 'inputs' }, first_tick: TICK } },
    examples: [{ input: { session: 'session-20261214T000000000Z-abcdef', inputs: [{ action: 'dash', kind: 'tap', tick: '20' }, { action: 'move_right', kind: 'hold', tick: '30', hold_ticks: 60 }] } }], cli: { positional: ['session'] },
  }, async (inp, ctx) => {
    const both = inp.inputs.findIndex((x) => (x.action === undefined) === (x.device === undefined));
    if (both >= 0) throw new StudioError('E_SCHEMA', `input ${both} is an action or a gesture (a device), not ${inp.inputs[both].action === undefined ? 'neither' : 'both'}`, { path: `/inputs/${both}` });
    for (const [i, x] of inp.inputs.entries()) { const bad = gestureProblem(x); if (bad) throw new StudioError('E_SCHEMA', `input ${i} ${bad}`, { path: `/inputs/${i}` }); }
    return withMeta((await sessionPort(ctx).request(inp.session, 'input.batch', { inputs: inp.inputs.map((x) => ({ ...gestureForRunner(x), tick: Number(x.tick) })) }, { mutation: true })).result, sessionMeta(ctx, inp.session));
  });

  reg.register({ ...common, id: 'control.seed', version: '1.1.0', summary: 'Test-only, fixture sessions only: switch a seeded bypass (skip a rule or tick, ignore holds or barriers, set a value) so a must-fail control can fail',
    side_effect: 'fixture', timeout_ms: 10000, idempotent: true, errors: [...common.errors, 'E_PERMISSION'],
    input: obj({ session: SID, rule: { type: 'string', pattern: '^[a-z_]{1,32}$' }, on: { type: 'boolean' }, tick: { type: 'integer', minimum: 1, 'x-unit': 'ticks' },
      value: { type: 'number', minimum: 0.001, maximum: 1000, 'x-unit': 'as the rule', description: 'time_scale: the Engine.time_scale to plant (test hooks only; T-CLK-TIMESCALE, T-CLK-GUARD)' } }, ['session', 'rule']),
    output: { type: 'object', required: ['rule', 'on'], properties: { rule: { type: 'string' }, on: { type: 'boolean' } } },
    examples: [{ input: { session: 'session-20261214T000000000Z-abcdef', rule: 'modal', on: true } }], cli: { positional: ['session'] },
  }, async (inp, ctx) => {
    // fixtures run only in a fixture session (Step 18 review F5: coins and rng_seed worked in an ordinary one), and every
    // control it takes, on or off, stays in the session's taint (review F1)
    const port = sessionPort(ctx);
    if (port.isFixture && !port.isFixture(inp.session)) throw new StudioError('E_PERMISSION', 'control.seed is a fixture control: it runs only in a fixture session (session.start with fixture_env, --allow fixture)', { session: inp.session });
    const r = await port.request(inp.session, 'control.seed', { rule: inp.rule, on: inp.on ?? true, tick: inp.tick, value: inp.value }, { mutation: true });
    port.addTaint?.(inp.session, [inp.rule]);
    return withMeta(r.result, sessionMeta(ctx, inp.session));
  });
}
