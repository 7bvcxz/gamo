// Evidence (Step 7 capture.frames; Step 14 architecture/EVIDENCE.md): real post-render pictures read
// inside the engine after frame_post_draw, written into the session's run as hashed, read-only artifacts
// with what each picture is of — the run, build, game, scenario, tick, frame ids, the transforms from the
// world and the UI to pixels, sizes, DPR, the sprites and animations on screen — and what the set says
// about itself (gaps, failed reads, repeated pictures, ticks per drawn frame). Never interpolated: a frame
// that was not read is a gap, a read that failed is recorded as failed. Contact sheets, video (an encoder
// when present), audio (native), and per-tick frames drawn from a replay.
import fs from 'node:fs';
import crypto from 'node:crypto';
import path from 'node:path';
import { spawnSync } from 'node:child_process';
import { StudioError } from '../../core/errors.mjs';
import { describeArtifact } from '../../core/artifacts.mjs';
import { withMeta } from '../../registry/registry.mjs';
import { SID, obj, sessionPort, sessionMeta } from '../../core/sessionargs.mjs';
import { analyzeFrames, checkBudget, contactSheet, findFfmpeg, VIDEO_CODECS, evidenceMaxBytes } from '../../core/evidence.mjs';
import { decodePng, encodePng, fill } from '../../core/png.mjs';
import { RUN_ID_RE } from '../../core/ids.mjs';
import { pictureWarnings } from '../../core/snapshots.mjs';
import { studioHome } from '../../workspace/home.mjs';

const VIDEO_MAX_BYTES = 512 * 1024 * 1024;
const common = { capability: 'evidence', stateful: true, session: 'required', cli: { positional: ['session'] } };
const SCENARIO = { type: 'string', pattern: '^[A-Za-z0-9][A-Za-z0-9 ._:-]{0,79}$', description: 'a label for what is being captured; written into the manifest' };
const EXAMPLE_SID = 'session-20261214T000000000Z-abcdef';
const stamp = () => `${new Date().toISOString().replace(/[-:.]/g, '').slice(0, 15)}-${process.hrtime.bigint() % 1000000n}`;
const writeJson = (file, v) => { fs.writeFileSync(file, `${JSON.stringify(v, null, 2)}\n`, { flag: 'wx' }); fs.chmodSync(file, 0o444); };

/** Headless sessions draw nothing: no picture is evidence of anything (stated, never a blank image). */
function needPictures(port, sid) {
  const rt = port.get(sid).runtime;
  if (rt === 'native-headless') throw new StudioError('E_UNSUPPORTED', 'a headless session draws nothing: there is no visual evidence to capture (start the session with runtime native-rendered or web; audio can still be recorded)', { runtime: rt });
  return rt;
}

/** What a capture is of: run, build, game, session, scenario (the manifest header). */
function header(ctx, port, sid, scenario) {
  const b = port.build(sid); const v = port.get(sid);
  return { run: v.run, session: sid, game: b.project, runtime: v.runtime, renderer: v.renderer, scenario: scenario ?? null, rate: b.rate, identity_sha256: b.identity_sha256, build: b.build, captured_at: new Date().toISOString() };
}

/**
 * Read `count` consecutive drawn frames into `<run>/artifacts/<rel>`: the runner writes (or, on the Web, sends)
 * each PNG; every file is hashed again here, made read-only, and listed in a manifest with its metadata and the
 * set's analysis. Returns {frames, artifacts, analysis, presentation, manifest}.
 */
async function captureSet(ctx, sid, rel, { count, withState = false, scenario = null, kind = 'frame', natural = false, redact = null, sinceSeq = null }) {
  const p = sessionPort(ctx); const runDir = p.runDir(sid); const run = path.basename(runDir);
  needPictures(p, sid); const budget = checkBudget(runDir);
  const dir = path.join(runDir, 'artifacts', rel); fs.mkdirSync(dir, { recursive: true });
  // the runner refuses a capture it cannot finish within max_seconds (a slow draw rate) and stops at max_bytes (the
  // evidence budget left); a wait that still runs out cancels the capture and removes what it wrote (review M3, M4)
  // a set that fails at any point after the runner began writing is removed whole: frames without a manifest are
  // not evidence (Step 14 delta N2: a failed events read, or any non-timeout error, left read-only frames behind)
  const removeSet = () => { let n = 0; try { for (const f of fs.readdirSync(dir)) { fs.rmSync(path.join(dir, f), { force: true }); n += 1; } fs.rmdirSync(dir); } catch { /* gone */ } return n; };
  // the capture's own token: a cancel stops this capture and no other (Step 14 delta N4)
  const token = crypto.randomBytes(6).toString('hex');
  let r;
  try { r = await p.request(sid, 'capture.frames', { dir, count, with_state: withState, natural, max_seconds: CAPTURE_MAX_SECONDS, max_bytes: budget.remaining, token, ...(redact ? { redact } : {}) }, { timeoutMs: captureWaitMs() }); } catch (e) {
    if (e?.code !== 'E_TIMEOUT') { const removed = removeSet(); if (e instanceof StudioError && removed) e.details = { ...(e.details ?? {}), partial_files_removed: removed }; throw e; }
    const c = await p.request(sid, 'capture.cancel', { token }, { timeoutMs: 10000 }).catch(() => null);
    // the runner said this capture has stopped (or was no longer running): its files can go; without that answer it
    // may still be writing, so nothing is removed and the error says where the unfinished set is
    if (!c) {
      // left for now, and recorded: the next capture the runner accepts proves this one ended, and sweeps it (delta-2 R1)
      const lf = path.join(runDir, 'artifacts', '.unfinished.json'); const left = fs.existsSync(lf) ? JSON.parse(fs.readFileSync(lf, 'utf8')) : [];
      fs.writeFileSync(lf, JSON.stringify([...new Set([...left, rel.split(path.sep).join('/')])]));
      throw new StudioError('E_TIMEOUT', `the capture did not finish in ${captureWaitMs() / 1000} s and the runner did not answer the cancel: the unfinished set at ${rel} is not evidence and was left in place (it may still be written); the next capture of this session removes it`, { cancelled: false, dir: rel.split(path.sep).join('/') });
    }
    const removed = removeSet();
    throw new StudioError('E_TIMEOUT', `the capture did not finish in ${captureWaitMs() / 1000} s: cancelled (${c ? 'the runner stopped it' : 'the runner did not answer'}); ${removed} partial files removed, none kept as evidence`, { cancelled: !!c, removed });
  }
  // the runner accepted this capture, so any earlier one it was still writing has ended: unfinished sets left by an
  // unanswered cancel are removed now (delta-2 R1: they stayed, counted against the budget and listed)
  const lf = path.join(runDir, 'artifacts', '.unfinished.json');
  if (fs.existsSync(lf)) {
    for (const u of JSON.parse(fs.readFileSync(lf, 'utf8'))) { const ud = path.join(runDir, 'artifacts', u); if (ud !== dir && fs.existsSync(ud) && !fs.existsSync(path.join(ud, 'manifest.json'))) fs.rmSync(ud, { recursive: true, force: true }); }
    fs.rmSync(lf, { force: true });
  }
  const viaFile = !!r.frames_file;
  try {
  if (r.frames_file) {   // a set whose answer would not fit one wire line comes as a file beside the frames (review L5)
    const ff = path.resolve(r.frames_file); if (path.dirname(ff) !== path.resolve(dir)) throw new StudioError('E_RUNTIME', 'the runner wrote its frame list outside the set');
    r.frames = JSON.parse(fs.readFileSync(ff, 'utf8')); fs.rmSync(ff);
  }
  const artifacts = []; const frames = [];
  for (const [i, f] of r.frames.entries()) {
    if (f.png_base64) { f.path = path.join(dir, `frame-${String(i).padStart(6, '0')}.png`); fs.writeFileSync(f.path, Buffer.from(f.png_base64, 'base64'), { flag: 'wx' }); delete f.png_base64; }
    let a = null;
    if (!f.failed) {
      a = describeArtifact(f.path, { runDir, runId: run, kind, frame: f.frame, tick: f.tick });
      if (a.sha256 !== f.sha256) throw new StudioError('E_RUNTIME', `frame ${f.frame}: the file is not what the runner wrote`, { runner: f.sha256, file: a.sha256 });
      fs.chmodSync(f.path, 0o444); artifacts.push(a);
    }
    // a frame drawn while no tick ran shows the tick an earlier frame already showed (Step 10 review M-5)
    const repeat = f.source_frame != null ? f.source_frame !== f.frame : frames.length > 0 && frames.at(-1).tick === f.tick;
    frames.push({ index: i, frame: f.frame, source_frame: f.source_frame ?? null, tick: f.tick, game_clock: f.game_clock,
      ...(f.failed ? { failed: true, reason: f.reason } : { path: a.path, sha256: a.sha256, width_px: f.width, height_px: f.height }),
      repeat_of_previous_tick: repeat, first_capture_of_tick: f.failed ? false : (f.first_capture_of_tick ?? !repeat),
      ticks_since_previous: frames.length ? Number(BigInt(f.tick) - BigInt(frames.at(-1).tick)) : null,
      world_to_image: f.world_to_image, ui_to_image: f.ui_to_image, canvas_transform: f.canvas_transform, stretch_transform: f.stretch_transform,
      viewport_size: f.viewport_size, content_size: f.content_size, window_size: f.window_size, dpr: f.dpr, window: f.window, visuals: f.visuals,
      ...(f.state_hash ? { state_hash: f.state_hash, last_event_seq: f.last_event_seq } : {}) });
  }
  const analysis = analyzeFrames(frames);
  if (r.stopped) { analysis.complete = false; analysis.stopped = r.stopped; }
  const manifest = { format: 'gamo-studio-evidence', format_version: 1, kind: 'frames', ...header(ctx, p, sid, scenario), dir: rel.split(path.sep).join('/'), requested: count, natural, ...(r.stopped ? { stopped: r.stopped } : {}),
    transport: viaFile ? 'file' : 'line',   // how the runner's frame list came: one wire line, or its file (review L5)
    presentation: r.presentation ?? null, analysis, frames };
  if (withState && frames.some((f) => f.last_event_seq != null)) {
    // the game's events over the captured ticks, the first frame's own tick with them (bounded by the game's ring). That tick had run when the set began: its events
    // are those after `sinceSeq`, where the caller looked before it ran (capture.ticks), else those before the frame's last that carry the game's clock of that frame
    // (a set of one frame said "events: [], lost: 0" of a tick with two: the review of round 5's answers)
    const seen = frames.find((f) => f.last_event_seq != null); let first = Math.min(...frames.filter((f) => f.last_event_seq != null).map((f) => f.last_event_seq));
    if (sinceSeq !== null) first = Math.min(first, sinceSeq);
    else if (first > 0 && seen.game_clock != null) {
      const before = (await p.request(sid, 'events.since', { seq: Math.max(0, first - 200), limit: 1000 })).events ?? [];
      for (const e of before.filter((x) => Number(x.seq) <= first).reverse()) { if (Number(e.tick) !== Number(seen.game_clock)) break; first = Number(e.seq) - 1; }
    }
    const lastTick = Number(frames.at(-1).tick); const all = []; let seq = Math.max(0, first); let lost = 0; let truncated = false;
    for (let page = 0; page < 20; page++) {
      const ev = await p.request(sid, 'events.since', { seq, limit: 1000 });
      lost += ev.lost ?? 0; const got = ev.events ?? []; all.push(...got);
      // events.since answers the events AFTER its cursor: the next cursor is the last seq received (Step 14 delta N1: +1 skipped one event a page)
      if (!ev.truncated || !got.length) break; seq = Number(got.at(-1).seq); if (page === 19) truncated = true;
    }
    // the events of the captured ticks only: a later tick's event is not paired with any frame (review L4). Cut at the number of the last
    // event the last frame saw, never on a clock: an event carries the game's own, which a load or a reset moves (Step 28 QA round 5: a set
    // taken after a load that raised it had no event and said "lost 0")
    const lastSeq = Math.max(...frames.filter((f) => f.last_event_seq != null).map((f) => f.last_event_seq));
    manifest.events = { since_seq: Math.max(0, first), until_tick: String(lastTick), until_seq: lastSeq, events: all.filter((e) => Number(e.seq) <= lastSeq), lost, truncated };
  }
  const mf = path.join(dir, 'manifest.json'); writeJson(mf, manifest);
  artifacts.push(describeArtifact(mf, { runDir, runId: run, kind: 'manifest' }));
  return { frames, artifacts, analysis, presentation: r.presentation ?? null, manifest: artifacts.at(-1), dir: manifest.dir, run, runDir };
  } catch (e) {
    const removed = removeSet();
    if (e instanceof StudioError) { e.details = { ...(e.details ?? {}), partial_files_removed: removed }; throw e; }
    throw new StudioError('E_RUNTIME', `the capture failed after its frames were written (${e.message}); the ${removed} files were removed, none kept as evidence`, { partial_files_removed: removed });
  }
}

const FRAME = { type: 'object' };

/**
 * After a file that the run's budget did not bound while it was made (a video encoded from a set, a sheet, a WAV), check
 * the budget with the file counted: a run that would end over it loses the file, and the command says so (Step 14
 * delta N3: EVIDENCE.md said every kind was bounded, but only frame sets were).
 */
function keepWithinBudget(runDir, files, what) {
  try { checkBudget(runDir); } catch (e) {
    if (e?.code !== 'E_SESSION') throw e;
    for (const f of files) fs.rmSync(f, { force: true });
    throw new StudioError('E_SESSION', `${e.message}: the ${what} would end over it, so it was removed`, { ...(e.details ?? {}), removed: files.map((f) => path.basename(f)) });
  }
}
const CAPTURE_MAX_SECONDS = 95;   // one capture request: the runner refuses a set it cannot draw in this long
// how long the gateway waits for one capture; GAMO_STUDIO_CAPTURE_WAIT_MS shortens it (tests of the cancel path)
const captureWaitMs = () => { const v = Number(process.env.GAMO_STUDIO_CAPTURE_WAIT_MS ?? ''); return Number.isFinite(v) && v > 0 ? v : (CAPTURE_MAX_SECONDS + 15) * 1000; };
const ANALYSIS = { type: 'object', description: 'gaps (drawn frames not read), failed reads, repeated pictures, elapsed game ticks versus drawn frames (EVIDENCE.md §3)' };

export function register(reg) {
  reg.register({ ...common, id: 'capture.frames', version: '1.2.0', summary: 'Capture N consecutive rendered frames inside the engine as hashed PNG artifacts with frame ids, ticks, transforms and a manifest; gaps and failed reads are reported, never filled',
    side_effect: 'capture', timeout_ms: 120000, cancellable: false, idempotent: false, artifacts: ['frame', 'manifest'],
    errors: ['E_SESSION', 'E_RUNTIME', 'E_UNSUPPORTED'],
    input: obj({ session: SID, count: { type: 'integer', minimum: 1, maximum: 600, 'x-unit': 'frames' }, with_state: { type: 'boolean', description: 'pair each frame with the canonical state hash and the last event of its tick; the events over the set go into the manifest' }, scenario: SCENARIO,
      natural: { type: 'boolean', description: 'keep the session\'s draw rate (time.set draw_hz): the frames the screen showed, ticks apart at speed; default: every iteration is drawn while capturing (consecutive ticks)' } }, ['session']),
    output: { type: 'object', required: ['frames', 'consecutive', 'analysis'], properties: { frames: { type: 'array', items: FRAME }, consecutive: { type: 'boolean', description: 'frame ids are consecutive (no gap) and no read failed' },
      ticks_consecutive: { type: 'boolean', description: 'each frame shows the tick after the previous frame\'s (a running clock, one tick per drawn frame)' }, distinct_ticks: { type: 'integer', 'x-unit': 'ticks' },
      repeated_frames: { type: 'integer', 'x-unit': 'frames', description: 'frames whose tick was already drawn in an earlier frame of the session (source_frame is that frame): never counted as new evidence' },
      fresh_frames: { type: 'integer', 'x-unit': 'frames', description: 'frames that are the first captured picture of their tick in the session: the evidence of that tick' },
      presentation: { type: 'object', description: 'whether the frames are presentation by construction (PRESENTATION.md §1)' },
      analysis: ANALYSIS, manifest: { type: 'string', description: 'the manifest artifact path' }, dir: { type: 'string' } } },
    examples: [{ input: { session: EXAMPLE_SID, count: 10 }, cli: 'gstudio capture.frames <session> --count 10' }, { input: { session: EXAMPLE_SID, count: 12, with_state: true, scenario: 'dash at 20x' } }],
  }, async (inp, ctx) => {
    const c = await captureSet(ctx, inp.session, path.join('frames', `seq-${stamp()}`), { count: inp.count ?? 10, withState: inp.with_state ?? false, scenario: inp.scenario, natural: inp.natural ?? false });
    const ok = c.frames.filter((f) => !f.failed);
    return withMeta({ frames: c.frames, consecutive: c.analysis.complete, ticks_consecutive: c.frames.every((f, i) => i === 0 || f.ticks_since_previous === 1),
      distinct_ticks: new Set(ok.map((f) => f.tick)).size, repeated_frames: c.frames.filter((f) => f.repeat_of_previous_tick).length, fresh_frames: ok.filter((f) => f.first_capture_of_tick).length,
      presentation: c.presentation, analysis: c.analysis, manifest: c.manifest.path, dir: c.dir }, sessionMeta(ctx, inp.session, { run: c.run, artifacts: c.artifacts, warnings: pictureWarnings(c.presentation?.reasons) }));
  });

  reg.register({ ...common, id: 'capture.screenshot', version: '1.0.0', summary: 'Capture the next rendered frame (native window or Web canvas) as a hashed PNG with what it shows: tick, frame, transforms, sizes, DPR, sprites; optional redaction boxes',
    side_effect: 'capture', timeout_ms: 30000, idempotent: false, artifacts: ['screenshot', 'manifest'], errors: ['E_SESSION', 'E_RUNTIME', 'E_UNSUPPORTED', 'E_SCHEMA'],
    input: obj({ session: SID, scenario: SCENARIO,
      redact: { type: 'array', maxItems: 16, description: 'boxes (image pixels) filled with black before the picture is stored; the manifest lists them', items: obj({ x: { type: 'integer', minimum: 0, 'x-unit': 'pixels' }, y: { type: 'integer', minimum: 0, 'x-unit': 'pixels' }, w: { type: 'integer', minimum: 1, 'x-unit': 'pixels' }, h: { type: 'integer', minimum: 1, 'x-unit': 'pixels' } }, ['x', 'y', 'w', 'h']) } }, ['session']),
    output: { type: 'object', required: ['path', 'sha256', 'tick', 'frame'], properties: { path: { type: 'string' }, sha256: { type: 'string' }, tick: { type: 'string' }, frame: { type: 'string' }, width_px: { type: 'integer', 'x-unit': 'pixels' }, height_px: { type: 'integer', 'x-unit': 'pixels' },
      manifest: { type: 'string' }, metadata: { type: 'object' }, redacted: { type: 'array', items: { type: 'object' } } } },
    examples: [{ input: { session: EXAMPLE_SID }, cli: 'gstudio capture.screenshot <session>' }, { input: { session: EXAMPLE_SID, scenario: 'title', redact: [{ x: 0, y: 0, w: 200, h: 40 }] } }],
  }, async (inp, ctx) => {
    // the runner blacks the boxes out before the picture is written (Step 14 review L2): the unredacted pixels and their
    // hash never exist outside the engine's memory — no file, no manifest entry, no answer field
    const redacted = (inp.redact ?? []).map((b) => ({ ...b }));
    const c = await captureSet(ctx, inp.session, path.join('screens', `shot-${stamp()}`), { count: 1, scenario: inp.scenario, kind: 'screenshot', redact: redacted.length ? redacted : null });
    const f = c.frames[0];
    if (f.failed) throw new StudioError('E_RUNTIME', `the frame could not be read: ${f.reason}`, { frame: f.frame, tick: f.tick });
    const { path: rel, sha256 } = f;
    if (redacted.length) { const side = path.join(c.runDir, path.dirname(rel), 'redaction.json'); writeJson(side, { redacted, note: 'blacked out in the engine before the picture was written; no unredacted copy or hash exists' }); c.artifacts.push(describeArtifact(side, { runDir: c.runDir, runId: c.run, kind: 'manifest' })); }
    const { index, ...metadata } = f;
    return withMeta({ path: rel, sha256, tick: f.tick, frame: f.frame, width_px: f.width_px, height_px: f.height_px, manifest: c.manifest.path, metadata, redacted }, sessionMeta(ctx, inp.session, { run: c.run, artifacts: c.artifacts, warnings: pictureWarnings(c.presentation?.reasons) }));
  });

  reg.register({ id: 'capture.contact_sheet', version: '1.0.0', capability: 'evidence', summary: 'Lay a captured frame set out 1:1 in one lossless PNG grid (no scaling, no drawn labels; the cells are listed with their frames and ticks)',
    side_effect: 'capture', timeout_ms: 60000, cancellable: false, idempotent: false, artifacts: ['sheet', 'manifest'], errors: ['E_SESSION', 'E_PATH', 'E_SCHEMA', 'E_CHECK_FAILED'],
    input: obj({ run: { type: 'string', pattern: RUN_ID_RE.source }, dir: { type: 'string', pattern: '^(frames|screens|video)/[A-Za-z0-9._-]{1,80}(/frames)?$', description: 'a frame set of the run (capture.frames returns it)' },
      columns: { type: 'integer', minimum: 1, maximum: 20, 'x-unit': 'cells' }, every: { type: 'integer', minimum: 1, maximum: 600, 'x-unit': 'frames', description: 'take every Nth captured frame' } }, ['run', 'dir']),
    output: { type: 'object', required: ['path', 'sha256', 'cells', 'complete'], properties: { path: { type: 'string' }, sha256: { type: 'string' }, width_px: { type: 'integer', 'x-unit': 'pixels' }, height_px: { type: 'integer', 'x-unit': 'pixels' }, cells: { type: 'array', items: { type: 'object' } },
      complete: { type: 'boolean', description: 'false when the set has gaps, failed reads or was stopped: the sheet lays out what exists and never fills the holes' }, gaps: { type: 'array' }, failed: { type: 'array' }, repeats: {} } },
    examples: [{ input: { run: EXAMPLE_SID, dir: 'frames/seq-20261214T000000-1', columns: 5 } }], cli: { positional: ['run'] },
  }, (inp, ctx) => {
    const home = ctx.home ?? studioHome(); const runDir = path.join(home, 'runs', inp.run);
    if (!fs.existsSync(path.join(runDir, 'manifest.json'))) throw new StudioError('E_SESSION', `no run ${inp.run}`, { run: inp.run });
    const setDir = path.join(runDir, 'artifacts', inp.dir); const mfFile = path.join(setDir, 'manifest.json');
    if (!fs.existsSync(mfFile)) throw new StudioError('E_PATH', `${inp.dir} is not a captured frame set (no manifest)`);
    checkBudget(runDir);
    const mf = JSON.parse(fs.readFileSync(mfFile, 'utf8'));
    const picked = mf.frames.filter((f) => !f.failed).filter((_, i) => i % (inp.every ?? 1) === 0);
    for (const f of picked) {
      const a = describeArtifact(path.join(runDir, f.path), { runDir, runId: inp.run });
      if (a.sha256 !== f.sha256) throw new StudioError('E_CHECK_FAILED', `${f.path} changed after it was captured`, { path: f.path });
    }
    const sheet = contactSheet(picked.map((f) => path.join(runDir, f.path)), { columns: inp.columns ?? 5 });
    const out = path.join(runDir, 'artifacts', 'sheets', `sheet-${stamp()}`); fs.mkdirSync(out, { recursive: true });
    const png = path.join(out, 'sheet.png'); fs.writeFileSync(png, sheet.png, { flag: 'wx' }); fs.chmodSync(png, 0o444);
    try { keepWithinBudget(runDir, [png], 'contact sheet'); } catch (e) { try { fs.rmdirSync(out); } catch { /* not empty */ } throw e; }
    const cells = sheet.cells.map((c, i) => ({ ...c, frame: picked[i].frame, tick: picked[i].tick, source: picked[i].path, sha256: picked[i].sha256 }));
    const side = path.join(out, 'sheet.json'); writeJson(side, { format: 'gamo-studio-evidence', format_version: 1, kind: 'contact_sheet', run: inp.run, from: inp.dir, lossless: true, columns: sheet.columns, rows: sheet.rows, cells, gaps: mf.analysis?.gaps ?? [], failed: mf.analysis?.failed ?? [] });
    const a = describeArtifact(png, { runDir, runId: inp.run, kind: 'sheet' });
    // a sheet hides nothing: an incomplete set (gaps, failed reads, a stopped capture) is said in the answer (review M5)
    const an = mf.analysis ?? {}; const complete = an.complete !== false && !(an.gaps ?? []).length && !(an.failed ?? []).length;
    if (!complete) ctx.warn?.(`the frame set ${inp.dir} is incomplete: ${(an.gaps ?? []).length} gaps, ${(an.failed ?? []).length} failed reads${an.stopped ? `, stopped: ${an.stopped}` : ''}`);
    return withMeta({ path: a.path, sha256: a.sha256, width_px: sheet.width, height_px: sheet.height, cells, complete, gaps: an.gaps ?? [], failed: an.failed ?? [], repeats: an.repeated_images ?? [] }, { run: inp.run, ...(pictureWarnings(mf.presentation?.reasons).length ? { warnings: pictureWarnings(mf.presentation.reasons) } : {}), artifacts: [a, describeArtifact(side, { runDir, runId: inp.run, kind: 'manifest' })] });
  });

  reg.register({ ...common, id: 'capture.video', version: '1.0.0', summary: 'Record N consecutive rendered frames and encode them as a bounded video (ffv1/apng lossless, vp9/h264 lossy) with the frame set kept beside it; needs an encoder (capture.capabilities)',
    side_effect: 'capture', timeout_ms: 300000, cancellable: false, idempotent: false, artifacts: ['video', 'frame', 'manifest'], errors: ['E_SESSION', 'E_RUNTIME', 'E_UNSUPPORTED'],
    input: obj({ session: SID, count: { type: 'integer', minimum: 2, maximum: 600, 'x-unit': 'frames' }, fps: { type: 'integer', minimum: 1, maximum: 120, 'x-unit': 'frames per second', description: 'playback rate of the file; the manifest keeps each frame\'s tick (video time is not game time unless one tick is drawn per frame at the tick rate)' },
      codec: { enum: Object.keys(VIDEO_CODECS) }, scenario: SCENARIO }, ['session']),
    output: { type: 'object', required: ['path', 'sha256', 'codec', 'lossless'], properties: { path: { type: 'string' }, sha256: { type: 'string' }, codec: { type: 'string' }, lossless: { type: 'boolean' }, frames: { type: 'integer', 'x-unit': 'frames' }, fps: { type: 'integer', 'x-unit': 'frames per second' },
      encoder: { type: 'string' }, analysis: ANALYSIS, frames_dir: { type: 'string' }, audio: { type: 'string', description: 'video files carry no sound: capture.audio records it separately' } } },
    examples: [{ input: { session: EXAMPLE_SID, count: 120, fps: 60, codec: 'ffv1' } }],
  }, async (inp, ctx) => {
    const codec = inp.codec ?? 'ffv1'; const spec = VIDEO_CODECS[codec]; const ff = findFfmpeg();
    if (!ff) throw new StudioError('E_UNSUPPORTED', 'no video encoder on this machine (ffmpeg not found; GAMO_STUDIO_FFMPEG names one): capture.frames keeps the lossless frame set', { encoder: null });
    if (!ff.codecs[codec]) throw new StudioError('E_UNSUPPORTED', `the encoder (${ff.path}) has no ${codec}`, { codecs: ff.codecs });
    const base = path.join('video', `vid-${stamp()}`);
    const c = await captureSet(ctx, inp.session, path.join(base, 'frames'), { count: inp.count ?? 60, scenario: inp.scenario });
    if (!c.analysis.complete) throw new StudioError('E_RUNTIME', 'the frame set has gaps or failed reads: a video would hide them (the frame set and its manifest are kept)', { analysis: c.analysis, frames_dir: c.dir });
    const dir = path.join(c.runDir, 'artifacts', base); const out = path.join(dir, `video.${spec.container === 'apng' ? 'png' : spec.container}`);
    const r = spawnSync(ff.path, ['-hide_banner', '-loglevel', 'error', '-framerate', String(inp.fps ?? 60), '-i', path.join(dir, 'frames', 'frame-%06d.png'), ...spec.args, '-f', spec.container === 'mkv' ? 'matroska' : spec.container, out], { encoding: 'utf8', timeout: 240000 });
    if (r.status !== 0 || !fs.existsSync(out)) throw new StudioError('E_RUNTIME', `the encoder failed: ${(r.stderr || r.error?.message || '').slice(0, 400)}`);
    if (fs.statSync(out).size > VIDEO_MAX_BYTES) { fs.unlinkSync(out); throw new StudioError('E_SESSION', `the video exceeded ${VIDEO_MAX_BYTES} bytes and was not kept (fewer frames)`); }
    fs.chmodSync(out, 0o444);
    keepWithinBudget(c.runDir, [out], 'video (its frame set and manifest are kept)');
    const a = describeArtifact(out, { runDir: c.runDir, runId: c.run, kind: 'video' });
    const side = path.join(dir, 'video.json'); writeJson(side, { format: 'gamo-studio-evidence', format_version: 1, kind: 'video', codec, lossless: spec.lossless, fps: inp.fps ?? 60, encoder: `ffmpeg ${ff.version}`, frames: c.frames.map((f) => ({ frame: f.frame, tick: f.tick, sha256: f.sha256 })), frames_manifest: c.manifest.path, audio: 'none (capture.audio records sound separately)' });
    return withMeta({ path: a.path, sha256: a.sha256, codec, lossless: spec.lossless, frames: c.frames.length, fps: inp.fps ?? 60, encoder: `ffmpeg ${ff.version}`, analysis: c.analysis, frames_dir: c.dir, audio: 'none: capture.audio records sound separately' },
      sessionMeta(ctx, inp.session, { run: c.run, warnings: pictureWarnings(c.presentation?.reasons), artifacts: [a, describeArtifact(side, { runDir: c.runDir, runId: c.run, kind: 'manifest' }), ...c.artifacts] }));
  });

  reg.register({ ...common, id: 'capture.audio.start', version: '1.0.0', summary: 'Start recording the game\'s mix (native: the master bus before Studio\'s silence, wall time); bounded by max_seconds',
    side_effect: 'capture', timeout_ms: 10000, idempotent: false, errors: ['E_SESSION', 'E_UNSUPPORTED'],
    input: obj({ session: SID, max_seconds: { type: 'number', minimum: 0.1, maximum: 600, 'x-unit': 'seconds' } }, ['session']),
    output: { type: 'object', required: ['start_tick'], properties: { start_tick: { type: 'string' }, driver: { type: ['string', 'null'] }, mix_rate: { type: 'number', 'x-unit': 'hertz' } } },
    examples: [{ input: { session: EXAMPLE_SID, max_seconds: 10 } }],
  }, async (inp, ctx) => { const p = sessionPort(ctx); checkBudget(p.runDir(inp.session)); return withMeta(await p.request(inp.session, 'capture.audio.start', { max_seconds: inp.max_seconds ?? 600 }), sessionMeta(ctx, inp.session)); });

  reg.register({ ...common, id: 'capture.audio.stop', version: '1.0.0', summary: 'Stop the recording and keep it as a hashed WAV with its ticks, wall seconds and whether Studio had the game silenced',
    side_effect: 'capture', timeout_ms: 30000, idempotent: false, artifacts: ['audio'], errors: ['E_SESSION', 'E_RUNTIME'],
    input: obj({ session: SID }, ['session']),
    output: { type: 'object', required: ['path', 'sha256'], properties: { path: { type: 'string' }, sha256: { type: 'string' }, seconds: { type: 'number', 'x-unit': 'seconds' }, wall_seconds: { type: 'number', 'x-unit': 'seconds' }, mix_rate: { type: 'number', 'x-unit': 'hertz' }, stereo: { type: 'boolean' },
      start_tick: { type: 'string' }, end_tick: { type: 'string' }, studio_silenced: { type: 'boolean', description: 'Studio had the master volume down (not real time): the recording is the mix before that fader, the player would not have heard it' }, truncated: { type: 'boolean' }, timing: { type: 'string' } } },
    examples: [{ input: { session: EXAMPLE_SID } }],
  }, async (inp, ctx) => {
    const p = sessionPort(ctx); const runDir = p.runDir(inp.session); const run = path.basename(runDir);
    const dir = path.join(runDir, 'artifacts', 'audio'); fs.mkdirSync(dir, { recursive: true }); const file = path.join(dir, `audio-${stamp()}.wav`);
    const r = await p.request(inp.session, 'capture.audio.stop', { path: file }, { timeoutMs: 25000 });
    const a = describeArtifact(file, { runDir, runId: run, kind: 'audio', tick: r.end_tick });
    if (a.sha256 !== r.sha256) throw new StudioError('E_RUNTIME', 'the audio file is not what the runner wrote', { runner: r.sha256, file: a.sha256 });
    fs.chmodSync(file, 0o444);
    keepWithinBudget(runDir, [file], 'audio recording');
    return withMeta({ path: a.path, sha256: a.sha256, seconds: r.seconds, wall_seconds: r.wall_seconds, mix_rate: r.mix_rate, stereo: r.stereo, start_tick: r.start_tick, end_tick: r.end_tick, studio_silenced: r.studio_silenced, truncated: r.truncated,
      timing: 'wall time: the mixer runs on the audio clock, not on ticks; at a speed other than 1x sounds overlap or stretch as they played' }, sessionMeta(ctx, inp.session, { run, artifacts: [a] }));
  });

  reg.register({ id: 'capture.fault', version: '1.1.0', capability: 'evidence', stateful: true, session: 'required', summary: 'Test-only (fixture sessions): make the next capture miss or fail to read given frames, answer through its file, or plant nodes past the visuals walk',
    side_effect: 'fixture', timeout_ms: 10000, idempotent: true, errors: ['E_SESSION', 'E_UNSUPPORTED'],
    input: obj({ session: SID, skip_frames: { type: 'array', maxItems: 16, items: { type: 'integer', minimum: 0, maximum: 599, 'x-unit': 'frames' } }, fail_frames: { type: 'array', maxItems: 16, items: { type: 'integer', minimum: 0, maximum: 599, 'x-unit': 'frames' } },
      answer_file: { type: 'boolean', description: 'the next frame set answers through its file (frames.runner.json), as a set too large for one line does' },
      plant_nodes: { type: 'integer', minimum: 0, maximum: 10000, 'x-unit': 'nodes', description: 'plain nodes planted under the scene, to make it larger than the visuals walk' } }, ['session']),
    output: { type: 'object', properties: { skip_frames: { type: 'array' }, fail_frames: { type: 'array' }, answer_file: { type: 'boolean' }, planted: { type: 'integer', 'x-unit': 'nodes' } } },
    examples: [{ input: { session: EXAMPLE_SID, skip_frames: [4] } }], cli: { positional: ['session'] },
  }, async (inp, ctx) => withMeta(await sessionPort(ctx).request(inp.session, 'capture.fault', { skip_frames: inp.skip_frames ?? [], fail_frames: inp.fail_frames ?? [], answer_file: !!inp.answer_file, plant_nodes: inp.plant_nodes ?? 0 }, { mutation: true }), sessionMeta(ctx, inp.session)));

  reg.register({ id: 'capture.ticks', version: '1.0.0', capability: 'evidence', stateful: true, session: 'none', summary: 'Draw every tick of a range from a stored replay, one rendered frame per tick in step mode — the phases a fast run skipped between its drawn frames',
    // control, not capture: it starts a session and drives its clock (through replay.play)
    side_effect: 'control', timeout_ms: 600000, cancellable: false, idempotent: false, artifacts: ['frame', 'manifest'], errors: ['E_SESSION', 'E_PATH', 'E_SCHEMA', 'E_RUNTIME', 'E_PERMISSION'],
    input: obj({ project: { type: 'string', pattern: '^[a-z0-9][a-z0-9-]{0,63}$' }, name: { type: 'string', pattern: '^[a-z0-9][a-z0-9._-]{0,63}$' }, from_tick: { type: 'integer', minimum: 0, 'x-unit': 'ticks' }, to_tick: { type: 'integer', minimum: 0, 'x-unit': 'ticks' },
      viewport: { type: 'string', pattern: '^[0-9]{2,4}x[0-9]{2,4}$' }, include_dirty: { type: 'boolean' }, keep_session: { type: 'boolean' } }, ['project', 'name', 'from_tick', 'to_tick']),
    output: { type: 'object', required: ['frames'], properties: { session: { type: ['string', 'null'] }, frames: { type: 'array', items: FRAME }, matches_recording: { type: ['boolean', 'null'], description: 'every compared tick\'s state hash is the recording\'s; null when the recording has no hash for any drawn tick (record with every: 1)' },
      compared_ticks: { type: 'integer', 'x-unit': 'ticks' }, uncompared_ticks: { type: 'integer', 'x-unit': 'ticks' }, manifest: { type: 'string' } } },
    examples: [{ input: { project: 'gamo-studio-reference-sandbox', name: 'route', from_tick: 240, to_tick: 260 } }],
  }, async (inp, ctx) => {
    if (inp.to_tick < inp.from_tick || inp.to_tick - inp.from_tick > 240) throw new StudioError('E_SCHEMA', 'to_tick must be from_tick … from_tick + 240');
    const p = sessionPort(ctx);
    // in the window it was recorded in, where it says one (Step 34: a phone's recording drawn in a desktop's window was another run from its first tick)
    let own = null; let own_start = null; try { const d = JSON.parse(fs.readFileSync(path.join(ctx.home ?? studioHome(), 'replays', inp.project, `${inp.name}.replay.json`), 'utf8')); own = d.header.display?.viewport ?? null; own_start = Number(d.body.start_tick); } catch { /* replay.play says what is wrong with the file */ }
    // played to the tick before the first one drawn, where there is one: what came with that tick is then known, the events too that the game stamps with the tick before
    const before = own_start !== null && inp.from_tick > own_start ? inp.from_tick - 1 : inp.from_tick;
    const play = await ctx.invoke('replay.play', { project: inp.project, name: inp.name, runtime: 'native-rendered', viewport: inp.viewport ?? (own && own !== '0x0' ? own : '640x360'), until_tick: before, ...(inp.include_dirty ? { include_dirty: true } : {}) });
    if (!play.ok) throw new StudioError(play.error.code, `replay.play: ${play.error.message}`, play.error.details);
    const sid = play.result.session; const frames = []; const artifacts = []; const said = new Set(); let matches = true; let compared = 0; let lastManifest = null;
    try {
      const rec = JSON.parse(fs.readFileSync(path.join(ctx.home ?? studioHome(), 'replays', inp.project, `${inp.name}.replay.json`), 'utf8')).body.ticks;
      const byTick = new Map(rec.map((t) => [Number(t.tick), t.hash]));
      let sinceSeq = before < inp.from_tick ? Number((await p.request(sid, 'events.since', { seq: 0, limit: 1 })).last_seq) : null; if (!Number.isFinite(sinceSeq)) sinceSeq = null;
      for (let t = inp.from_tick; t <= inp.to_tick; t++) {
        // one of Studio's ticks a frame (D18: the game's `tick` is not Studio's after a load_save or reset re-based it)
        if (t > before) await p.request(sid, 'clock.advance', { ticks: 1 }, { mutation: true, timeoutMs: 60000 });
        const c = await captureSet(ctx, sid, path.join('frames', `ticks-${inp.name}-${t}-${stamp()}`), { count: 1, withState: true, sinceSeq, scenario: `replay ${inp.name} tick ${t}` });
        sinceSeq = c.frames[0].last_event_seq ?? sinceSeq;
        const f = c.frames[0]; artifacts.push(...c.artifacts); lastManifest = c.manifest.path; for (const w of pictureWarnings(c.presentation?.reasons)) said.add(w);
        const recHash = byTick.get(Number(f.tick)) ?? null; const same = recHash ? String(f.state_hash).startsWith(recHash) : null; if (same === false) matches = false; if (same !== null) compared += 1;
        frames.push({ ...f, recorded_hash: recHash, matches_recording: same });
      }
    } finally { if (inp.keep_session === false || inp.keep_session === undefined) await p.stop(sid).catch(() => {}); }
    // a tick the recording has no hash for is not a match (review M1): null when nothing could be compared
    return withMeta({ session: inp.keep_session ? sid : null, frames, matches_recording: compared === 0 ? null : matches, compared_ticks: compared, uncompared_ticks: frames.length - compared, manifest: lastManifest }, { artifacts, ...(said.size ? { warnings: [...said] } : {}) });
  });

  reg.register({ id: 'capture.capabilities', version: '1.0.0', capability: 'evidence', stateful: false, session: 'none', summary: 'What evidence each runtime can give on this machine: pictures, frame sets, video (and with which encoder), audio — and why not where not',
    side_effect: 'read', timeout_ms: 20000, idempotent: true, errors: [], input: obj({}),
    output: { type: 'object', required: ['runtimes'], properties: { runtimes: { type: 'object' }, encoder: { type: ['object', 'null'] }, budget: { type: 'object' } } },
    examples: [{ input: {}, cli: 'gstudio capture.capabilities' }],
  }, () => {
    const ff = findFfmpeg();
    const video = ff ? { supported: true, codecs: ff.codecs, lossless: ['ffv1', 'apng'].filter((c) => ff.codecs[c]), note: 'encoded from the captured frame set, which is kept; no sound track' } : { supported: false, reason: 'no encoder (ffmpeg) found; capture.frames keeps the lossless frame set' };
    return {
      runtimes: {
        'native-rendered': { screenshot: { supported: true }, frames: { supported: true, max_per_request: 600 }, video, audio: { supported: true, how: 'AudioEffectRecord on the master bus, before the master fader (Studio silences with that fader)', timing: 'wall time' } },
        'native-headless': { screenshot: { supported: false, reason: 'a headless session draws nothing' }, frames: { supported: false, reason: 'a headless session draws nothing' }, video: { supported: false, reason: 'no pictures' },
          audio: { supported: true, how: 'the dummy audio driver still mixes; the recording is the game\'s mix', timing: 'wall time' } },
        web: { screenshot: { supported: true, how: 'the canvas, read inside the engine; the gateway writes the PNG' }, frames: { supported: true, max_per_request: 600 }, video: { ...video, note: `${video.note ?? ''} (encoded by the gateway from the canvas frames)`.trim() },
          audio: { supported: false, reason: 'Godot plays Web sounds as browser samples that bypass the bus effects a recording needs' } },
      },
      encoder: ff ? { path: path.basename(ff.path), version: ff.version, codecs: ff.codecs } : null,
      budget: { evidence_max_bytes_per_run: evidenceMaxBytes(), video_max_bytes: VIDEO_MAX_BYTES, retention: 'run.clean deletes runs by age, count or size budget' },
    };
  });
}

