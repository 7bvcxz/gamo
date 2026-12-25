// time.* (Steps 07–08): the session clock and the time domains — CLOCK_CONTRACT.md and
// TIME_DOMAINS.md are normative.
import fs from 'node:fs';
import path from 'node:path';
import { withMeta } from '../../registry/registry.mjs';
import { StudioError } from '../../core/errors.mjs';
import { SID, TICK, obj, sessionPort, sessionMeta } from '../../core/sessionargs.mjs';
import { parseSpeed } from '../../core/clock.mjs';
import { DOMAINS, CONSUMERS, SYSTEM_TIME, TIME_SCALE } from './domains.mjs';
import { timeLint } from '../../workspace/timelint.mjs';
import { adapterPaths } from '../../workspace/conformance.mjs';
import { REPO_ROOT } from '../../core/paths.mjs';
import { discover } from '../../workspace/discover.mjs';

const MS = { type: 'string', format: 'int64', pattern: '^(0|-?[1-9][0-9]{0,18})$', 'x-unit': 'ms' };
const SPEED_X = { type: 'number', 'x-unit': 'x realtime' };
const CLOCK = { type: 'object', required: ['mode', 'tick', 'held'], properties: {
  mode: { type: 'string' }, speed: { type: 'string', description: 'the requested speed, reduced (1, 20, 1/4, max)' }, speed_verified: { type: 'boolean', description: 'the speed is among the speeds the adapter manifest verifies on this session\'s runtime (speeds_by_runtime, else speeds)' }, requested_speed: { type: 'string' }, rate_hz: { type: 'integer', 'x-unit': 'hz' }, tick: TICK, game_clock: { type: ['string', 'null'] },
  paused: { type: 'boolean', description: 'a Studio pause (time.pause), distinct from a game hold' }, paused_at_tick: { type: ['string', 'null'] },
  held: { type: 'object', properties: { reasons: { type: 'array' }, frames: { type: 'integer', 'x-unit': 'frames' }, ticks_while_held: { type: 'integer', 'x-unit': 'ticks' } } },
  debt_ticks: { type: 'string' }, debt_rebased_ticks_total: { type: 'string' },
  effective_speed: { ...SPEED_X, description: 'executed ticks since the anchor (the last speed change, resume or hold end) / wall time / rate' },
  effective_speed_session: { ...SPEED_X, description: 'all ticks this session ran (a restored checkpoint brings none) / wall time outside pauses and holds / rate' },
  effective_speed_window: { ...SPEED_X, description: 'over the last second' },
  target_ticks_since_anchor: { type: ['string', 'null'] }, executed_since_anchor: { type: 'string' },
  simulated: { type: 'object', properties: { ticks: TICK, ran_here: { ...TICK, description: 'the ticks this session ran itself: without those a restored checkpoint had behind it' }, seconds: { type: 'string', description: 'game seconds as a reduced rational (ticks / rate)' } } },
  wall: { type: 'object', properties: { since_attach_ms: MS, running_ms: MS, paused_ms: MS, held_ms: MS, idle_ms: MS, unix_ms: MS } },
  reattach_jumps: { type: 'integer', 'x-unit': 'attaches' }, game_clock_at_attach: { type: 'string', description: 'the game\'s clock at scheduler tick 0: game clock − tick, re-based by a checkpoint and by every declared re-base' },
  rebases: { type: 'integer', 'x-unit': 're-bases', description: 'declared re-bases of the tick↔game-clock relation (leaving realtime, a fixture that loads a save or resets): counted, never hidden time (CLOCK_CONTRACT §11)' },
  rebase_last: { type: ['object', 'null'], description: 'the last re-base: reason, the clock expected (was), the game\'s clock (now), the tick, and the clock the fixture stated (expected, when it states one)' },
  rebases_off_target: { type: 'integer', 'x-unit': 're-bases', description: 'declared re-bases whose game clock was not the one the fixture stated (clock_rebase_to): each counted as a mismatch and its difference as hidden ticks (part-2 review P9)' },
  realtime_mismatches: { type: 'integer', 'x-unit': 'ticks', description: 'mismatches counted while the game\'s own driver ran, set apart when it ended: realtime is never clock evidence' },
  wall_guarded_inputs: { type: 'integer', 'x-unit': 'inputs', description: 'pointer gestures delivered under Studio\'s clock into input the game decides by wall time (the adapter\'s wall_guarded_input): their outcome depends on the speed, and the verdict fails' },
  wall_guarded_last: { type: ['object', 'null'] },
  impossible_inputs: { type: 'integer', 'x-unit': 'inputs', description: 'pointer gestures no hand can make: a finger or a mouse button pressed again without having been lifted, or lifted without having been pressed. They are delivered as asked, and the verdict fails' },
  impossible_last: { type: ['object', 'null'] },
  replay_command_failures: { type: 'integer', 'x-unit': 'commands', description: 'recorded game commands a replay playback called at their tick whose outcome differs from the recording\'s — refused (or an error) where the recording took it, taken where it refused it (Step 28 gameplay QA D4, round-2 D11): the playback is not the recording; the verdict fails. A command refused both times is the recording' },
  guards: { type: 'object', properties: { violations: { type: 'integer', 'x-unit': 'changes' }, last: { type: ['object', 'null'] }, time_scale: { type: 'number', 'x-unit': 'ratio' } } },
  clock_mismatches: { type: 'integer', 'x-unit': 'ticks' }, hidden_ticks: { type: 'integer', 'x-unit': 'ticks' }, uncommitted: { type: 'integer', 'x-unit': 'ticks' }, late_inputs: { type: 'integer', 'x-unit': 'inputs' },
  overrun: { type: 'object', description: 'the overrun policy (degrade | fail with a debt bound) and where it tripped', properties: { policy: { enum: ['degrade', 'fail'] }, debt_bound_ticks: { type: 'integer', 'x-unit': 'ticks', description: 'the bound in force (set, or the 100 ms default)' }, bound_set: { type: 'boolean', description: 'set with time.set rather than the default' }, degraded: { type: 'integer', 'x-unit': 'rebases', description: 'times degrade dropped the backlog past the bound' }, load_us: { type: 'integer', 'x-unit': 'us', description: 'test hook load per tick' }, tripped_at_tick: { type: ['string', 'null'] }, load_us: { type: 'integer', 'x-unit': 'us' } } },
  audio: { type: 'object', description: 'audio playback policy (TIME_DOMAINS.md §4): auto plays only at real time (realtime, or engine-fixed-step at exactly 1x outside time.step)', properties: { policy: { enum: ['auto', 'mute', 'play'] }, master_muted: { type: 'boolean', description: 'Studio holds the master bus muted' }, bus_muted: { type: 'boolean', description: 'the master bus as the engine has it (Studio\'s mute or the game\'s own)' }, audible_unpaced_ticks: { type: 'integer', 'x-unit': 'ticks', description: 'ticks run with sound on while not at real time (0 under auto)' } } },
  presentation: { type: 'object', description: 'whether drawn frames are presentation by construction (PRESENTATION.md §1)', properties: { exact: { type: 'boolean' }, reasons: { type: 'array', items: { type: 'string' } }, conditions: { type: 'object' }, gpu_draw_skipped: { type: 'integer', 'x-unit': 'frames' } } },
  render: { type: 'object', description: 'rendered acceleration: simulation steps and drawn frames are distinct', properties: { draw_hz: { type: 'integer', 'x-unit': 'hz' }, frames_drawn: TICK, frames_skipped: { type: 'integer', 'x-unit': 'frames' }, iterations: TICK, canvas_open: { type: 'boolean', description: 'the game\'s canvas is drawn; false: the adapter holds its _draw callbacks back because no frame can be seen (ADAPTER_CONTRACT §2 draw_gate)' }, canvas_gated_ticks: TICK } },
  barriers: { type: 'integer', 'x-unit': 'frames' }, attach_count: { type: 'integer', 'x-unit': 'attaches' }, pending_inputs: { type: 'integer', 'x-unit': 'inputs' },
  executed_in_request: { type: 'string' }, stopped_by: { type: 'string' },
  request: { type: 'object', properties: { ticks: TICK, from_tick: TICK, wall_ms: { type: 'number', 'x-unit': 'ms' }, effective_speed: SPEED_X } } } };
const common = { capability: 'time', stateful: true, session: 'required', errors: ['E_SESSION', 'E_RUNTIME', 'E_UNSUPPORTED'] };
const EX = 'session-20261214T000000000Z-abcdef';

async function advance(inp, ctx, extra) {
  const p = sessionPort(ctx);
  const stop = () => p.request(inp.session, 'clock.stop').catch(() => {});
  ctx.signal?.addEventListener('abort', stop, { once: true });
  try {
    const r = await p.request(inp.session, 'clock.advance', { ticks: inp.ticks, until: inp.until, max_ticks: inp.max_ticks, ...extra }, { mutation: true, timeoutMs: 590000 });
    return withMeta(r.result, sessionMeta(ctx, inp.session, { tick: r.result.tick }));
  } finally { ctx.signal?.removeEventListener('abort', stop); }
}

export function register(reg) {
  reg.register({ ...common, id: 'time.state', version: '1.1.0', summary: 'The session clock: mode, requested and effective speed, tick, the game\'s own clock, pause and holds, debt, simulated and wall elapsed, guards',
    side_effect: 'read', timeout_ms: 10000, idempotent: true, input: obj({ session: SID }, ['session']), output: CLOCK,
    examples: [{ input: { session: EX } }], cli: { positional: ['session'] },
  }, async (inp, ctx) => withMeta(await sessionPort(ctx).request(inp.session, 'clock.state'), sessionMeta(ctx, inp.session)));

  reg.register({ ...common, id: 'time.set', version: '1.1.0', summary: 'Set the clock mode (realtime, engine-fixed-step, step) and the speed (a rational: 1, 20, 1/4, 0.5 — or max); re-bases the anchor',
    side_effect: 'control', timeout_ms: 10000, idempotent: true, errors: [...common.errors, 'E_SCHEMA'],
    input: obj({ session: SID, mode: { enum: ['realtime', 'engine-fixed-step', 'step'] }, speed: { type: 'string', pattern: '^([0-9]{1,10}(/[1-9][0-9]{0,9})?|[0-9]{1,6}\\.[0-9]{1,4}|max)$', description: 'N, N/D or a decimal, reduced; numerator and denominator ≤ 10000; 1/1000x … 1000x; or max. 0 is a pause: use time.pause' },
      overrun: { enum: ['degrade', 'fail'], description: 'degrade: keep running at the achievable rate (reported); fail: stop with E_CLOCK_OVERRUN past debt_bound_ticks (CLOCK §4)' },
      debt_bound_ticks: { type: 'integer', minimum: 0, maximum: 100000000, 'x-unit': 'ticks', description: 'the debt bound for both policies: fail stops past it, degrade drops the wall-pacing backlog past it; 0 = the default, 100 ms of ticks at the requested speed (at least 2)' },
      draw_hz: { type: 'integer', minimum: 0, maximum: 1000, 'x-unit': 'hz', description: 'rendered sessions: draw at most this many frames per wall second (0 = every iteration); captures always draw' },
      audio: { enum: ['auto', 'mute', 'play'], description: 'playback policy: auto plays only at real time and mutes the master bus in step mode, in time.step, at max and at every speed other than 1x (no pitch-shifted audio, no voice storm, no chopped sound; the game\'s own mute is kept); triggers stay in the event trace' } }, ['session']),
    output: CLOCK, examples: [{ input: { session: EX, mode: 'engine-fixed-step', speed: '20' }, cli: 'gstudio time.set <session> --mode engine-fixed-step --speed 20' }, { input: { session: EX, speed: '1/4' } }], cli: { positional: ['session'] },
  }, async (inp, ctx) => {
    let speed = inp.speed;
    if (speed !== undefined) {
      let sp; try { sp = parseSpeed(speed); } catch (e) { throw new StudioError('E_SCHEMA', e.message, { speed }); }
      if (sp.pause) throw new StudioError('E_SCHEMA', 'speed 0 is a pause: use time.pause (it keeps the speed for time.resume)', { hint: 'gstudio time.pause <session>' });
      speed = sp.text;
    }
    const port = sessionPort(ctx);
    if (inp.mode) port.checkMode?.(inp.session, inp.mode);   // the adapter's modes and the eligibility lint hold for mode changes too (review H-1)
    // "max" is a capability the adapter declares (manifest speeds); other speeds run, marked verified or not (Step 08 review L-4)
    const declared = port.speeds?.(inp.session) ?? null;
    if (speed === 'max' && declared && !declared.includes('max')) throw new StudioError('E_UNSUPPORTED', `the adapter does not offer speed max (manifest speeds: ${declared.join(', ')})`, { speeds: declared });
    const r = (await port.request(inp.session, 'clock.set', { mode: inp.mode, speed, overrun: inp.overrun, debt_bound_ticks: inp.debt_bound_ticks, draw_hz: inp.draw_hz, audio: inp.audio }, { mutation: true, control: true })).result;
    if (inp.mode) port.setMode?.(inp.session, inp.mode);
    // verified per runtime (part-2 review P5: a rendered Corn session at 20x answered true though rendered 20x is not claimed)
    const view = port.get(inp.session);
    const onRuntime = port.verifiedSpeeds?.(inp.session) ?? declared;
    const verified = !onRuntime || onRuntime.includes(r.speed);
    const notes = [...(verified ? [] : [declared && declared.includes(r.speed)
      ? `speed ${r.speed} is verified for this adapter, but not on ${view.runtime} (verified there: ${onRuntime.join(', ') || 'none'}; manifest speeds_by_runtime): it runs, its results are not conformance-verified`
      : `speed ${r.speed} is not among the adapter's verified speeds (${(onRuntime ?? []).join(', ')}): it runs, its results are not conformance-verified`]),
      ...(view.runtime === 'web' && r.speed !== '1' ? ['on the Web at most one tick runs per browser frame: the effective speed is reported, never the requested one (SCHEDULER.md)'] : []),
      ...(inp.draw_hz !== undefined && view.runtime === 'native-headless' ? ['draw_hz has no effect on native-headless: nothing is drawn'] : []),
      ...((r.presentation?.reasons ?? []).filter((x) => x !== 'realtime').map((x) => `frames are not presentation by construction: ${x} (PRESENTATION.md §5)`)),
      ...((inp.draw_hz ?? 0) > 0 && (r.presentation?.conditions?.gpu_particles ?? 0) > 0 ? ['the scene has GPU particles: they advance on drawn frames, so with draw_hz they drift from their tick (PRESENTATION.md §5)'] : [])];
    return withMeta({ ...r, speed_verified: verified }, { ...sessionMeta(ctx, inp.session), ...(notes.length ? { warnings: [...(sessionMeta(ctx, inp.session).warnings ?? []), ...notes] } : {}) });
  });

  reg.register({ ...common, id: 'time.pause', version: '1.0.0', summary: 'Pause game time at the next tick boundary (a Studio pause: holds no game state, keeps the speed); answers with the tick it stopped after',
    side_effect: 'control', timeout_ms: 10000, idempotent: true,
    input: obj({ session: SID }, ['session']), output: CLOCK, examples: [{ input: { session: EX }, cli: 'gstudio time.pause <session>' }], cli: { positional: ['session'] },
  }, async (inp, ctx) => withMeta((await sessionPort(ctx).request(inp.session, 'clock.pause', {}, { mutation: true, control: true })).result, sessionMeta(ctx, inp.session)));

  reg.register({ ...common, id: 'time.resume', version: '1.0.0', summary: 'Resume game time at the session speed; re-bases the anchor so the paused interval is never caught up',
    side_effect: 'control', timeout_ms: 10000, idempotent: true, errors: [...common.errors, 'E_CLOCK_OVERRUN'],
    input: obj({ session: SID }, ['session']), output: CLOCK, examples: [{ input: { session: EX }, cli: 'gstudio time.resume <session>' }], cli: { positional: ['session'] },
  }, async (inp, ctx) => withMeta((await sessionPort(ctx).request(inp.session, 'clock.resume', {}, { mutation: true, control: true })).result, sessionMeta(ctx, inp.session)));

  reg.register({ ...common, id: 'time.step', version: '1.0.0', summary: 'Run exactly N ticks (default 1) from a paused clock or in step mode, as fast as the engine can, then stay paused',
    side_effect: 'control', timeout_ms: 600000, cancellable: true, idempotent: false, errors: [...common.errors, 'E_SCHEMA', 'E_CANCELLED', 'E_CLOCK_GUARD', 'E_CLOCK_OVERRUN'],
    input: obj({ session: SID, ticks: { type: 'integer', minimum: 1, maximum: 10000000, default: 1, 'x-unit': 'ticks' } }, ['session']), output: CLOCK,
    examples: [{ input: { session: EX, ticks: 1 }, cli: 'gstudio time.step <session> --ticks 1' }], cli: { positional: ['session'] },
  }, async (inp, ctx) => advance({ ...inp, ticks: inp.ticks ?? 1 }, ctx, { step: true }));

  reg.register({ ...common, id: 'time.advance', version: '1.1.0', summary: 'Advance the session by N ticks, or until a state field meets a condition (checked after every tick), with a tick bound; at the session speed, or as fast as possible when paused or in step mode',
    side_effect: 'control', timeout_ms: 600000, cancellable: true, idempotent: false, errors: [...common.errors, 'E_SCHEMA', 'E_CANCELLED', 'E_CLOCK_GUARD', 'E_CLOCK_OVERRUN'],
    input: obj({ session: SID, ticks: { type: 'integer', minimum: 1, maximum: 10000000, 'x-unit': 'ticks' },
      until: obj({ path: { type: 'string', pattern: '^[a-z_][a-z0-9_.]*$' }, op: { enum: ['==', '!=', '>=', '<=', '>', '<'] }, value: { type: ['number', 'string', 'boolean'], 'x-unit': 'as the field' } }, ['path', 'op', 'value']),
      max_ticks: { type: 'integer', minimum: 1, maximum: 10000000, 'x-unit': 'ticks' } }, ['session']),
    output: CLOCK,
    examples: [{ input: { session: EX, ticks: 600 }, cli: 'gstudio time.advance <session> --ticks 600' },
      { input: { session: EX, until: { path: 'coins', op: '>=', value: 1 }, max_ticks: 3600 } }], cli: { positional: ['session'] },
  }, async (inp, ctx) => advance(inp, ctx, {}));

  reg.register({ capability: 'time', id: 'time.domains', version: '1.0.0', summary: 'The time domains (game, presentation, wall) and which one each consumer uses; with a project, the adapter\'s declarations and the time lint',
    side_effect: 'read', timeout_ms: 30000, idempotent: true, stateful: false, errors: ['E_SCHEMA', 'E_UNSUPPORTED'],
    input: obj({ project: { type: 'string', description: 'project id from workspace.inventory' } }),
    output: { type: 'object', required: ['domains', 'consumers'], properties: { domains: { type: 'object' }, consumers: { type: 'array' }, system_time: { type: 'string' }, time_scale: { type: 'string' }, project: { type: ['object', 'null'] } } },
    examples: [{ input: {}, cli: 'gstudio time.domains' }, { input: { project: 'gamo-studio-reference-sandbox' } }],
  }, async (inp, ctx) => {
    let project = null;
    if (inp.project) {
      const pr = projectOf(ctx, inp.project); const a = adapterPaths(pr);
      const m = fs.existsSync(a.manifest) ? JSON.parse(fs.readFileSync(a.manifest, 'utf8')) : null;
      const lint = timeLint(path.join(REPO_ROOT, pr.path), m);
      project = { id: pr.id, adapter: !!m, clock_domains: m?.clock_domains ?? [], time_exceptions: m?.time_exceptions ?? [], lint: { mode: lint.mode, ok: lint.ok, sites: lint.sites, counts: lint.counts, problems: lint.problems } };
    }
    return { domains: DOMAINS, consumers: CONSUMERS, system_time: SYSTEM_TIME, time_scale: TIME_SCALE, project };
  });

  reg.register({ capability: 'time', id: 'time.lint', version: '1.0.0', summary: 'Time-domain lint (a project with an adapter) or audit (any project, or all with --all): wall clock reads, Engine.time_scale, timers, tweens, animation, audio, frame awaits',
    side_effect: 'read', timeout_ms: 30000, idempotent: true, stateful: false, errors: ['E_SCHEMA', 'E_UNSUPPORTED', 'E_CHECK_FAILED'],
    input: obj({ project: { type: 'string', description: 'project id from workspace.inventory' }, all: { type: 'boolean', description: 'audit every game in the workspace' }, findings: { type: 'boolean', default: false, description: 'include every finding, not only problems' } }),
    output: { type: 'object', required: ['results'], properties: { results: { type: 'array' } } },
    examples: [{ input: { project: 'gamo-studio-reference-sandbox' }, cli: 'gstudio time.lint --project gamo-studio-reference-sandbox' }, { input: { all: true }, cli: 'gstudio time.lint --all' }],
  }, async (inp, ctx) => {
    if (!inp.project && !inp.all) throw new StudioError('E_SCHEMA', 'time.lint needs --project <id> or --all');
    const projects = inp.all ? inventory().filter((p) => !p.path.includes('/tests/fixtures/')) : [projectOf(ctx, inp.project)];
    const results = projects.map((pr) => {
      const a = adapterPaths(pr); const m = fs.existsSync(a.manifest) ? JSON.parse(fs.readFileSync(a.manifest, 'utf8')) : null;
      const l = timeLint(path.join(REPO_ROOT, pr.path), m);
      return { project: pr.id, path: pr.path, mode: l.mode, ok: l.ok, sites: l.sites, counts: l.counts, counts_game: l.counts_game, problems: l.problems, unused_exceptions: l.unused_exceptions, ...(inp.findings ? { findings: l.findings } : {}) };
    });
    const failed = results.filter((r) => r.ok === false);
    if (failed.length) throw new StudioError('E_CHECK_FAILED', `time lint failed for ${failed.map((r) => r.project).join(', ')}`, { results });
    return { results };
  });
}

function inventory() { return discover(REPO_ROOT).projects; }
function projectOf(_ctx, id) {
  const p = inventory().find((x) => x.id === id);
  if (!p) throw new StudioError('E_UNSUPPORTED', `no project ${id} (see gstudio workspace.inventory)`, { project: id });
  return p;
}
