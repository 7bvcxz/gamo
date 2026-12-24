// session.* and capture.frame (Step 05): runtime sessions through the SessionPort the gateway puts
// in the handler context. Features never import the runtime (ARCHITECTURE §3.1).
import fs from 'node:fs';
import path from 'node:path';
import { StudioError } from '../../core/errors.mjs';
import { homeRelative } from '../../core/paths.mjs';
import { describeArtifact } from '../../core/artifacts.mjs';
import { checkBudget, reserveObserverFrame } from '../../core/evidence.mjs';
import { pictureWarnings } from '../../core/snapshots.mjs';
import { withMeta } from '../../registry/registry.mjs';
import { driftSays } from '../../core/sessionargs.mjs';
import { DEVICE, DEVICE_SCALE } from '../../core/device.mjs';

const SID = { type: 'string', pattern: '^session-[0-9]{8}T[0-9]{9}Z-[0-9a-f]{6}$' };
const obj = (props = {}, required = []) => ({ type: 'object', additionalProperties: false, required, properties: props });
const sessionView = { type: 'object', required: ['session', 'project', 'runtime', 'state', 'run', 'revision'], properties: {
  session: { type: 'string' }, project: { type: 'string' }, runtime: { type: 'string' }, mode: { type: 'string' }, conformance: { enum: ['verified', 'stale', 'none'] }, drift: { type: 'array', items: { enum: ['game', 'adapter', 'sdk'] }, description: 'what is not as conformance saw it live (stale only)' }, state: { type: 'string' }, run: { type: 'string' }, renderer: { type: 'string' },
  revision: { type: 'string', format: 'int64' }, pid: { type: ['integer', 'null'], 'x-unit': 'pid' }, queue: { type: 'integer', 'x-unit': 'requests' },
  content_stale: { type: ['object', 'null'], description: 'a data change made after this session was built (content.apply records it): {transaction, revision, at, picks_up}' },
  fixture: { type: 'boolean', description: 'a fixture session (started with fixture environment knobs): the only kind that takes control.seed' },
  taint: { type: 'array', items: { type: 'string' }, description: 'every fixture control this session ever took, and the taint of what was restored or played into it: what it makes is never earned gameplay (Step 18 review F1)' } } };
const port = (ctx) => { if (!ctx.sessions) throw new StudioError('E_SESSION', 'sessions live in the gateway daemon: start it with `gstudio daemon.start`', { hint: 'gstudio daemon.start' }); return ctx.sessions; };
const common = { capability: 'sessions', stateful: true, errors: ['E_SESSION', 'E_RUNTIME'] };

export function register(reg) {
  reg.register({ ...common, id: 'session.start', version: '1.0.0', summary: 'Start a runtime session of a project from a session copy of a commit, with private homes and the SDK runner',
    side_effect: 'control', timeout_ms: 300000, cancellable: true, idempotent: false, errors: ['E_SESSION', 'E_UNSUPPORTED', 'E_RUNTIME', 'E_PERMISSION', 'E_CANCELLED', 'E_VERSION'],
    input: obj({ project: { type: 'string', description: 'project id from workspace.inventory' }, runtime: { enum: ['native-headless', 'native-rendered', 'web'], description: 'web = a Web QA build in Studio\'s pinned Chromium (Step 07b)' },
      commit: { type: 'string', pattern: '^[A-Za-z0-9_./^~-]{1,80}$' }, include_dirty: { type: 'boolean' }, viewport: { type: 'string', pattern: '^[0-9]{2,4}x[0-9]{2,4}$' },
      device: DEVICE, device_scale: DEVICE_SCALE,
      fixture_env: { type: 'object', additionalProperties: { type: 'string' }, propertyNames: { pattern: '^[A-Z][A-Z0-9_]{1,40}$' }, description: 'game knobs that make this a fixture session (needs --allow fixture)' },
      fixed_fps: { type: 'boolean', description: 'realtime only: launch with --fixed-fps (the "realtime-fixed" reference driver of T-LOOP-EQUIV v2)' },
      mode: { enum: ['realtime', 'engine-fixed-step', 'step'], description: 'clock mode (CLOCK_CONTRACT §1): realtime = the game\'s own driver; engine-fixed-step and step need an adapter and launch with --fixed-fps' },
      content_variant: { type: 'array', maxItems: 64, description: 'a data variant (Step 22): JSON-pointer changes applied to the session copy before it is hashed and imported; the session, its identity and its replays are the variant\'s, never the shipped game\'s. Checked by content.validate first (the game\'s schema, its declared files)', items: obj({ file: { type: 'string', pattern: '^[a-z0-9_-]{1,32}$', description: 'a data file the game declares (content.schema files), default content' }, path: { type: 'string', pattern: '^(/[^/]*)+$' }, value: { 'x-open': 'any JSON value the game\'s data schema allows (checked by content.validate before a balance run)' } }, ['path', 'value']) } }, ['project']),
    output: { ...sessionView, properties: { ...sessionView.properties, qa_build: { type: 'object' }, user_data_dir: { type: 'string' }, display_server: { type: 'string' }, source: { type: 'string' }, source_tree_sha256: { type: 'string' }, identity_sha256: { type: 'string' } } },
    examples: [{ input: { project: 'gamo-studio-reference-sandbox' }, cli: 'gstudio session.start --project gamo-studio-reference-sandbox' }, { input: { project: 'gamo-studio-reference-sandbox', runtime: 'native-rendered', viewport: '640x360', mode: 'step' }, cli: 'gstudio session.start --project gamo-studio-reference-sandbox --runtime native-rendered --mode step' }],
  }, async (inp, ctx) => {
    // a variant is a change the game's data schema allows, to a file the game declares (Step 22 review F4): validated as
    // content.validate validates any change, then resolved to the declared file's place in the repository
    if (inp.content_variant?.length) {
      const changes = inp.content_variant.map((c) => ({ ...(c.file ? { file: c.file } : {}), path: c.path, value: c.value }));
      const v = await ctx.invoke('content.validate', { project: inp.project, changes });
      if (!v.ok) throw new StudioError(v.error.code, `content_variant: ${v.error.message}`, v.error.details);
      if (!v.result.ok) throw new StudioError('E_SCHEMA', `content_variant breaks the game's data schema: ${(v.result.problems ?? []).slice(0, 3).map((p) => p.detail ?? p.message ?? JSON.stringify(p)).join('; ')}`, { problems: v.result.problems });
      const sc = await ctx.invoke('content.schema', { project: inp.project }); if (!sc.ok) throw new StudioError(sc.error.code, sc.error.message);
      inp = { ...inp, content_variant: changes.map((c) => ({ repo_file: sc.result.files[c.file ?? 'content'], path: c.path, value: c.value, file: c.file ?? 'content' })) };
    }
    const r = await port(ctx).start(inp, ctx); return withMeta(r, { session: r.session, run: r.run, renderer: r.renderer });
  });

  reg.register({ ...common, id: 'session.list', version: '1.0.0', summary: 'Every session this gateway owns, with state, run, revision and process id',
    side_effect: 'read', timeout_ms: 5000, idempotent: true, input: obj(), output: obj({ sessions: { type: 'array', items: sessionView } }, ['sessions']), examples: [{ input: {} }],
  }, (_i, ctx) => ({ sessions: port(ctx).list() }));

  reg.register({ ...common, id: 'session.get', version: '1.0.0', summary: 'One session: state, run, revision, process id, exit status if it ended',
    side_effect: 'read', timeout_ms: 5000, idempotent: true, input: obj({ session: SID }, ['session']), output: sessionView, examples: [{ input: { session: 'session-20261214T000000000Z-abcdef' } }], cli: { positional: ['session'] },
  }, (inp, ctx) => withMeta(port(ctx).get(inp.session), { session: inp.session, renderer: port(ctx).get(inp.session).renderer }));

  reg.register({ ...common, id: 'session.stop', version: '1.0.0', summary: 'Stop a session (runner quits; the process group is killed if it does not) and check every real user folder',
    side_effect: 'control', timeout_ms: 30000, idempotent: true, errors: ['E_SESSION', 'E_RUNTIME', 'E_CHECK_FAILED'], input: obj({ session: SID }, ['session']),
    output: { ...sessionView, properties: { ...sessionView.properties, exit: {}, isolation: { type: 'object' } } }, examples: [{ input: { session: 'session-20261214T000000000Z-abcdef' } }], cli: { positional: ['session'] },
  }, async (inp, ctx) => { const r = await port(ctx).stop(inp.session); return withMeta(r, { session: inp.session, warnings: r.isolation.suspect.length ? [`isolation suspect: ${r.isolation.suspect.length} real user path(s) changed during the session`] : [] }); });

  reg.register({ ...common, id: 'session.restart', version: '1.0.0', summary: 'Stop a session (also a crashed one) and start a new one of the same project and runtime from a fresh session copy',
    side_effect: 'control', timeout_ms: 300000, cancellable: true, idempotent: false, errors: ['E_SESSION', 'E_RUNTIME', 'E_CANCELLED', 'E_UNSUPPORTED', 'E_PERMISSION', 'E_VERSION', 'E_CHECK_FAILED'], input: obj({ session: SID }, ['session']),
    output: sessionView, examples: [{ input: { session: 'session-20261214T000000000Z-abcdef' } }], cli: { positional: ['session'] },
  }, async (inp, ctx) => { const r = await port(ctx).restart(inp.session, ctx); return withMeta(r, { session: r.session, run: r.run }); });

  reg.register({ ...common, id: 'session.ping', version: '1.0.0', summary: 'Round trips to the runner: latency percentiles in milliseconds',
    side_effect: 'read', timeout_ms: 60000, cancellable: false, idempotent: true, input: obj({ session: SID, count: { type: 'integer', minimum: 1, maximum: 2000, 'x-unit': 'pings' } }, ['session']),
    output: obj({ count: { type: 'integer', 'x-unit': 'pings' }, p50_ms: { type: 'number' }, p95_ms: { type: 'number' }, max_ms: { type: 'number' }, frame: { type: 'string', format: 'int64' } }, ['count', 'p50_ms', 'p95_ms', 'max_ms', 'frame']),
    examples: [{ input: { session: 'session-20261214T000000000Z-abcdef', count: 100 } }], cli: { positional: ['session'] },
  }, async (inp, ctx) => {
    const n = inp.count ?? 50; const rtt = []; let last;
    for (let i = 0; i < n; i++) { const t = performance.now(); last = await port(ctx).request(inp.session, 'ping'); rtt.push(performance.now() - t); }
    rtt.sort((a, b) => a - b); const q = (f) => Math.round(rtt[Math.min(n - 1, Math.floor(f * n))] * 1000) / 1000;
    return withMeta({ count: n, p50_ms: q(0.5), p95_ms: q(0.95), max_ms: q(1), frame: last.frame }, { session: inp.session, renderer: port(ctx).get(inp.session).renderer });
  });

  reg.register({ ...common, id: 'session.probe', version: '1.0.0', summary: 'Runtime facts from inside the game process: frames, scene, display server, renderer, user folder',
    side_effect: 'read', timeout_ms: 10000, idempotent: true, input: obj({ session: SID }, ['session']), output: { type: 'object', required: ['frames', 'scene', 'display_server'], properties: { frames: { type: 'string', format: 'int64' }, physics_frames: { type: 'string', format: 'int64' }, scene: { type: 'string' }, display_server: { type: 'string' }, rendering_driver: { type: 'string' }, user_data_dir: { type: 'string' }, node_count: { type: 'integer', 'x-unit': 'nodes' }, fps: { type: 'number', 'x-unit': 'fps' }, requests: { type: 'integer', 'x-unit': 'requests' }, malformed: { type: 'integer', 'x-unit': 'messages' }, physics_ticks_per_second: { type: 'integer', 'x-unit': 'hz' }, engine: { type: 'string' } } },
    examples: [{ input: { session: 'session-20261214T000000000Z-abcdef' } }], cli: { positional: ['session'] },
  }, async (inp, ctx) => {
    const r = await port(ctx).request(inp.session, 'probe');
    if (r.user_data_dir) r.user_data_dir = homeRelative(r.user_data_dir, ctx.home);   // never the machine's home folder (Step 11 review M-4)
    // the adapter's declared capability levels (exact deterministic / tolerance-limited / unsupported; Step 09 review L-4)
    const caps = port(ctx).capabilities?.(inp.session) ?? null;
    return withMeta({ ...r, capability_levels: caps }, { session: inp.session, renderer: port(ctx).get(inp.session).renderer });
  });

  reg.register({ ...common, id: 'capture.frame', version: '1.3.0', summary: 'Capture the next drawn frame inside the engine into the session run as a hashed PNG artifact',
    side_effect: 'capture', timeout_ms: 20000, idempotent: false, artifacts: ['frame'], errors: ['E_SESSION', 'E_UNSUPPORTED', 'E_RUNTIME'],
    input: obj({ session: SID, observer: { type: 'boolean', description: 'a look by someone who is not the session\'s owner (Step 23): the frame is never the owner\'s evidence of its tick — first_capture_of_tick is false and the session\'s record of captured ticks is unchanged; it is kept under artifacts/observer/' } }, ['session']),
    output: obj({ presentation: { type: ['object', 'null'], description: 'whether the frame is presentation by construction (PRESENTATION §1): exact, reasons' }, to_image: { type: 'object', description: 'the 2x3 transforms [xx, xy, yx, yy, ox, oy] from a place in the world and from a point of the game\'s canvas (screen) to the picture\'s pixels' }, frame: { type: 'string', format: 'int64' }, tick: { type: 'string', format: 'int64' }, game_clock: { type: ['string', 'null'], description: 'the game\'s own clock at the drawn frame (its adapter\'s clock(); null without an adapter). In realtime it is not `tick`: Corn keeps its own wall-clock accumulator (Step 27)' }, first_capture_of_tick: { type: 'boolean', description: 'the evidence of its tick (PRESENTATION §3); always false for an observer' }, observer: { type: 'boolean' }, width_px: { type: 'integer' }, height_px: { type: 'integer' }, path: { type: 'string' }, sha256: { type: 'string' } }, ['frame', 'path', 'sha256']),
    examples: [{ input: { session: 'session-20261214T000000000Z-abcdef' } }], cli: { positional: ['session'] },
  }, async (inp, ctx) => {
    const p = port(ctx); const runDir = p.runDir(inp.session);
    // the evidence budget holds for the single-frame capture too (Step 14 review M4); an observer's frame has its own quota
    // and never counts against the owner's (Step 23 re-review Q1), reserved before the frame is drawn so a burst of
    // parallel frames cannot pass one check together (Steps 23/25 re-review R-3)
    const ticket = inp.observer ? await reserveObserverFrame(runDir, { signal: ctx.signal }) : (checkBudget(runDir), null);
    let r; let a; let file;
    try {
      const dir = path.join(runDir, 'artifacts', inp.observer ? 'observer' : 'frames'); fs.mkdirSync(dir, { recursive: true });
      file = path.join(dir, `frame-${Date.now()}-${process.hrtime.bigint() % 1000000n}.png`);
      r = await p.request(inp.session, 'capture.frame', { path: file, ...(inp.observer ? { observer: true } : {}) }, { timeoutMs: 15000 });
      a = describeArtifact(file, { runDir, runId: path.basename(runDir), kind: 'frame', frame: r.frame });
      if (a.sha256 !== r.sha256) throw new StudioError('E_RUNTIME', 'the frame file is not what the runner wrote (hash differs)', { runner: r.sha256, file: a.sha256 });
      fs.chmodSync(file, 0o444);                                     // artifacts are read-only once described
    } finally { ticket?.release(); }
    return withMeta({ frame: r.frame, tick: r.tick, game_clock: r.game_clock ?? null, first_capture_of_tick: inp.observer ? false : r.first_capture_of_tick, observer: !!inp.observer, width_px: r.width, height_px: r.height, path: a.path, sha256: a.sha256, presentation: r.presentation ?? null, ...(r.to_image ? { to_image: r.to_image } : {}) },
      { session: inp.session, run: path.basename(runDir), artifacts: [a], renderer: p.get(inp.session).renderer, ...(pictureWarnings(r.presentation?.reasons).length ? { warnings: pictureWarnings(r.presentation?.reasons) } : {}) });
  });

  // ADAPTER_CONTRACT §6 (T-ADP-DRIFT): a verdict on a session's clock evidence. NOT-MEASURED when the
  // adapter was not verified on this source tree, or the session runs the game's own driver; FAIL on
  // any clock defect the runner counted; PASS otherwise (Step 07 review M-1).
  reg.register({ ...common, id: 'session.verdict', version: '1.0.0', summary: 'Is this session\'s clock evidence trustworthy? PASS, FAIL or NOT-MEASURED (stale or missing adapter conformance, realtime driver), with reasons',
    side_effect: 'read', timeout_ms: 10000, idempotent: true, stateful: true, session: 'required', capability: 'time', errors: ['E_SESSION', 'E_RUNTIME'],
    input: { type: 'object', additionalProperties: false, required: ['session'], properties: { session: { type: 'string', pattern: '^session-[0-9]{8}T[0-9]{9}Z-[0-9a-f]{6}$' } } },
    output: { type: 'object', required: ['verdict', 'reasons'], properties: { verdict: { enum: ['PASS', 'FAIL', 'NOT-MEASURED'] }, reasons: { type: 'array', items: { type: 'string' } }, conformance: { type: 'string' }, mode: { type: 'string' }, tick: { type: 'string' }, presentation: { type: ['object', 'null'], description: 'whether drawn frames are presentation by construction: exact and the reasons when not' }, rebases: { type: 'integer', 'x-unit': 're-bases' }, realtime_mismatches: { type: 'integer', 'x-unit': 'ticks' } } },
    examples: [{ input: { session: 'session-20261214T000000000Z-abcdef' }, cli: 'gstudio session.verdict <session>' }], cli: { positional: ['session'] },
  }, async (inp, ctx) => {
    const p = ctx.sessions; if (!p) throw new StudioError('E_SESSION', 'sessions live in the gateway daemon: start it with `gstudio daemon.start`');
    const v = p.get(inp.session); const reasons = [];
    const c = await p.request(inp.session, 'clock.state');
    const mode = c.mode ?? v.mode ?? 'realtime';   // the runner's own mode: a page script that switched it behind the gateway is seen (Step 07 delta L-D1)
    if (v.conformance !== 'verified') reasons.push(v.conformance === 'stale' ? `conformance: stale — ${driftSays(v.drift)} (gstudio adapter.conform)` : 'no adapter: only the game\'s own driver runs');
    if (mode === 'realtime') reasons.push('realtime: the game\'s own driver owns time; its runs are not clock evidence (CLOCK_CONTRACT §10.5)');
    if (mode !== (v.mode ?? 'realtime')) reasons.push(`the runner runs ${mode} while the gateway recorded ${v.mode}: switched outside time.set`);
    const fail = [];
    const broken = p.brokenBy?.(inp.session); if (broken) fail.push(`a checkpoint could not be applied, and the state before it could not be put back: ${broken}`);
    if (c.clock_mismatches > 0) fail.push(`${c.clock_mismatches} clock mismatches (${c.hidden_ticks ?? 0} hidden ticks)`);
    if (c.held?.ticks_while_held > 0) fail.push(`${c.held.ticks_while_held} ticks while held`);
    if (mode !== 'realtime' && c.guards?.violations > 0) fail.push(`${c.guards.violations} engine time knob changes (${c.guards.last?.knob})`);
    if (c.attach_refused) fail.push(`attach refused: ${c.attach_refused}`);
    if (c.game_clock !== null && c.game_clock_at_attach !== undefined && BigInt(c.game_clock) - BigInt(c.game_clock_at_attach) !== BigInt(c.tick) && mode !== 'realtime')
      fail.push(`the game's clock moved ${BigInt(c.game_clock) - BigInt(c.game_clock_at_attach)} ticks for ${c.tick} scheduled ticks`);
    if (c.reattach_jumps > 0) fail.push(`${c.reattach_jumps} re-attaches found the game's clock elsewhere`);
    // a pointer gesture into input the game decides by wall time (Step 28 part 2, Corn's wall guards): the run's outcome depends on the speed
    if (mode !== 'realtime' && (c.wall_guarded_inputs ?? 0) > 0) fail.push(`${c.wall_guarded_inputs} gestures went to input the game decides by wall time (${c.wall_guarded_last?.why ?? ''}): the outcome depends on the speed`);
    // a run played by a hand that cannot be is evidence of nothing a player meets (Step 34, review m4)
    if ((c.impossible_inputs ?? 0) > 0) fail.push(`${c.impossible_inputs} gestures of a hand that cannot be (${c.impossible_last?.why ?? ''}, tick ${c.impossible_last?.tick ?? '?'})`);
    if ((c.replay_command_failures ?? 0) > 0) fail.push(`${c.replay_command_failures} recorded game commands came out differently when played back (refused now where the recording took them — a recording made before Studio kept done counts every command as taken — an error, or taken where it refused them): the playback is not the recording`);
    const verdict = reasons.length ? 'NOT-MEASURED' : fail.length ? 'FAIL' : 'PASS';
    // presentation is evidence of its own: a frame is by construction only under its conditions (PRESENTATION.md §5)
    const presentation = c.presentation ? { exact: c.presentation.exact, reasons: c.presentation.reasons } : null;
    // declared re-bases (leaving realtime, a fixture load or reset) are not failures: they are reported (part-1 review F5/F6)
    return withMeta({ verdict, reasons: [...reasons, ...fail], conformance: v.conformance, mode, tick: c.tick, presentation, rebases: c.rebases ?? 0, realtime_mismatches: c.realtime_mismatches ?? 0 }, { session: inp.session });
  });
}
