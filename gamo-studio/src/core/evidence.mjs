// Evidence (Step 14, architecture/EVIDENCE.md): what a set of captured frames says about itself — gaps in
// the drawn frames, failed reads, repeated pictures, game ticks per drawn frame — plus contact sheets, the
// encoder Studio may use for video, and the evidence disk budget of a run. Pure logic and file reads.
import fs from 'node:fs';
import path from 'node:path';
import { spawnSync } from 'node:child_process';
import { StudioError } from './errors.mjs';
import { decodePng, encodePng, blank, blit } from './png.mjs';

/** The owner's evidence of a run: what its budget counts. */
export const OWNER_EVIDENCE_DIRS = ['frames', 'screens', 'video', 'audio', 'sheets'];
/**
 * Every evidence file on disk, the observer's frames too (frames a front end looked at that are never the owner's
 * evidence): the home's total counts them all. Observer frames have a small quota per run of their own, so a look at
 * someone's session can never use up the owner's budget (Step 23 re-review Q1: a read-only editor's loop of frames did).
 */
export const EVIDENCE_DIRS = [...OWNER_EVIDENCE_DIRS, 'observer'];
export const EVIDENCE_MAX_BYTES_DEFAULT = 2 * 1024 * 1024 * 1024;
export const OBSERVER_MAX_BYTES_DEFAULT = 256 * 1024 * 1024;
export const observerMaxBytes = () => {
  const v = Number(process.env.GAMO_STUDIO_OBSERVER_MAX_BYTES ?? '');
  return Number.isFinite(v) && v > 0 ? v : OBSERVER_MAX_BYTES_DEFAULT;
};
/** Observers stop when the home's evidence passes this share of its total budget; owners may still use the rest. */
export const OBSERVER_HOME_SHARE = 0.9;
export const evidenceMaxBytes = () => {
  const v = Number(process.env.GAMO_STUDIO_EVIDENCE_MAX_BYTES ?? '');
  return Number.isFinite(v) && v > 0 ? v : EVIDENCE_MAX_BYTES_DEFAULT;
};

/** Bytes of evidence a run holds: by default the owner's (frames, screenshots, video, audio, contact sheets). */
export function evidenceBytes(runDir, dirs = OWNER_EVIDENCE_DIRS) {
  let total = 0;
  const walk = (d) => { if (!fs.existsSync(d)) return; for (const e of fs.readdirSync(d, { withFileTypes: true })) { const p = path.join(d, e.name); if (e.isDirectory()) walk(p); else if (e.isFile()) total += fs.statSync(p).size; } };
  for (const k of dirs) walk(path.join(runDir, 'artifacts', k));
  return total;
}
export const EVIDENCE_TOTAL_MAX_BYTES_DEFAULT = 20 * 1024 * 1024 * 1024;
export const evidenceTotalMaxBytes = () => {
  const v = Number(process.env.GAMO_STUDIO_EVIDENCE_TOTAL_MAX_BYTES ?? '');
  return Number.isFinite(v) && v > 0 ? v : EVIDENCE_TOTAL_MAX_BYTES_DEFAULT;
};
/**
 * The evidence budget before a capture: a run's own budget and the Studio home's (all runs together: each session
 * and each capture.ticks call is a new run, so a per-run budget alone bounds nothing; review M4). `remaining` is
 * what a capture may still write: the runner stops a frame set there (a hard bound, not a check before).
 */
export function checkBudget(runDir, { observer = false } = {}) {
  const runs = path.dirname(runDir); let total = 0;
  for (const r of fs.existsSync(runs) ? fs.readdirSync(runs) : []) total += evidenceBytes(path.join(runs, r), EVIDENCE_DIRS);
  const tmax = evidenceTotalMaxBytes();
  if (observer) {
    // an observer's frame: its own quota in this run, and the home's total before the owners' (refused first)
    const used = evidenceBytes(runDir, ['observer']); const max = observerMaxBytes();
    if (used >= max) throw new StudioError('E_SESSION', `observer frames of this run hold ${used} bytes, their quota is ${max}: no more observer frames here (the owner's own captures are not affected; GAMO_STUDIO_OBSERVER_MAX_BYTES sets the quota, run.clean deletes old runs)`, { used, max, observer: true });
    const share = Math.floor(tmax * OBSERVER_HOME_SHARE);
    if (total >= share) throw new StudioError('E_SESSION', `the Studio home holds ${total} bytes of evidence; observers stop at ${share} (${OBSERVER_HOME_SHARE * 100} % of ${tmax}) so the owners keep the rest (run.clean deletes old runs)`, { total, max: share, observer: true });
    return { used, max, total, total_max: share, remaining: Math.min(max - used, share - total) };
  }
  const used = evidenceBytes(runDir); const max = evidenceMaxBytes();
  if (used >= max) throw new StudioError('E_SESSION', `this run holds ${used} bytes of evidence, its budget is ${max} (run.clean deletes old runs; GAMO_STUDIO_EVIDENCE_MAX_BYTES sets the budget)`, { used, max });
  if (total >= tmax) throw new StudioError('E_SESSION', `the Studio home holds ${total} bytes of evidence over all runs, its budget is ${tmax} (run.clean deletes old runs; GAMO_STUDIO_EVIDENCE_TOTAL_MAX_BYTES sets it)`, { total, max: tmax });
  return { used, max, total, total_max: tmax, remaining: Math.min(max - used, tmax - total) };
}

/** The largest frame a run holds (its observer frames and the owner's): what a frame in flight is expected to add. */
function largestFrame(runDir) {
  let m = 0;
  const walk = (d) => { if (!fs.existsSync(d)) return; for (const e of fs.readdirSync(d, { withFileTypes: true })) { const p = path.join(d, e.name); if (e.isDirectory()) walk(p); else if (e.isFile()) m = Math.max(m, fs.statSync(p).size); } };
  for (const k of ['observer', 'frames']) walk(path.join(runDir, 'artifacts', k));
  return m;
}
// Observer frames in flight, by the home's runs folder (Steps 23/25 re-review R-3). A frame's bytes reach the disk only
// once the runner has drawn it, so a burst of parallel frames all passed one check: 40 frames wrote 1.78× the quota.
// Each frame in flight now holds a reservation — the size of the largest frame its run holds — and a frame is let
// through only when the run's quota and the home's observer share have room for it besides every reservation. Else it
// waits until a frame in flight lands and is checked again against what that frame really wrote. A frame of a run that
// holds no frame to size it by goes alone in the home (no other observer frame is in flight with it), so every
// reservation that runs in parallel has a size. Captures run in one process (the gateway daemon), so the ledger is in
// memory.
const inFlight = new Map();   // runs folder -> Set<{ runDir, bytes }>
const landing = new Map();    // runs folder -> Set<() => void>: woken when a frame in flight lands

/**
 * Reserve the observer quota for one frame of `runDir` before it is captured. Resolves with `{ budget, release }` —
 * `release()` once the frame is on disk (or failed) — or throws E_SESSION at the quota or the share, as checkBudget does.
 */
export async function reserveObserverFrame(runDir, { signal } = {}) {
  const runs = path.dirname(runDir);
  for (;;) {
    signal?.throwIfAborted();
    const budget = checkBudget(runDir, { observer: true });   // the quota and the home's share as they stand: throws at them
    const all = inFlight.get(runs) ?? new Set(); const mine = [...all].filter((f) => f.runDir === runDir);
    const est = largestFrame(runDir);
    const resRun = mine.reduce((s, f) => s + f.bytes, 0); const resHome = [...all].reduce((s, f) => s + f.bytes, 0);
    // a frame without a size goes alone: it waits for the frames in flight, and they wait for it
    const alone = (est === 0 && all.size > 0) || [...all].some((f) => f.bytes === 0);
    if (!alone && budget.used + resRun < budget.max && budget.total + resHome < budget.total_max) {
      const ticket = { runDir, bytes: est }; all.add(ticket); inFlight.set(runs, all);
      let released = false;
      return { budget, release: () => {
        if (released) return; released = true; all.delete(ticket); if (!all.size) inFlight.delete(runs);
        const w = landing.get(runs); landing.delete(runs); for (const wake of w ?? []) wake();
      } };
    }
    // the room is reserved by frames in flight (every check above passed on what is on disk): wait for one to land
    await new Promise((ok) => {
      const w = landing.get(runs) ?? new Set(); landing.set(runs, w);
      const wake = () => { signal?.removeEventListener('abort', wake); w.delete(wake); ok(); };
      w.add(wake); signal?.addEventListener('abort', wake, { once: true });
    });
  }
}

/**
 * What a captured sequence says about itself. `frames`: in capture order, each {frame, tick, failed?, sha256?}.
 * - gaps: drawn frames the capture did not read (frame ids not consecutive) — never filled in;
 * - failed: frames whose read failed — recorded, never substituted;
 * - repeated_images: a frame whose picture is byte-identical to the previous captured one, with the ticks
 *   between them (a still scene repeats legitimately; a picture that does not change while ticks pass is
 *   the reader's to judge — it is reported, never hidden);
 * - elapsed ticks versus drawn frames: at speed several ticks pass per drawn frame; the phases between are
 *   not in the pictures (capture.ticks draws them one tick at a time from a replay).
 */
export function analyzeFrames(frames) {
  const gaps = []; const repeated = []; let ticksWithoutFrame = 0; const deltas = []; let lastRead = frames[0] && !frames[0].failed ? frames[0] : null;
  for (let i = 1; i < frames.length; i++) {
    const a = frames[i - 1]; const b = frames[i];
    const df = BigInt(b.frame) - BigInt(a.frame);
    if (df !== 1n) gaps.push({ after_frame: a.frame, before_frame: b.frame, missing: Number(df - 1n) });
    const dt = Number(BigInt(b.tick) - BigInt(a.tick)); deltas.push(dt);
    if (dt > 1) ticksWithoutFrame += dt - 1;
    // against the last frame that was read: a failed read between two equal pictures does not hide the repeat (review L3)
    if (!b.failed && lastRead && lastRead.sha256 && lastRead.sha256 === b.sha256) repeated.push({ frame: b.frame, same_as_frame: lastRead.frame, ticks_between: Number(BigInt(b.tick) - BigInt(lastRead.tick)) });
    if (!b.failed) lastRead = b;
  }
  const failed = frames.filter((f) => f.failed).map((f) => ({ frame: f.frame, tick: f.tick, reason: f.reason ?? null }));
  const elapsed = frames.length ? Number(BigInt(frames.at(-1).tick) - BigInt(frames[0].tick)) : 0;
  return {
    captured: frames.filter((f) => !f.failed).length, failed, gaps, missing_frames: gaps.reduce((s, g) => s + g.missing, 0),
    complete: failed.length === 0 && gaps.length === 0, repeated_images: repeated,
    elapsed_ticks: elapsed, drawn_frames: frames.length, ticks_without_frame: ticksWithoutFrame,
    ticks_per_frame: deltas.length ? { min: Math.min(...deltas), max: Math.max(...deltas), mean: Number((deltas.reduce((s, d) => s + d, 0) / deltas.length).toFixed(4)) } : null,
  };
}

/** A lossless contact sheet: frames 1:1 in a grid (no scaling, no labels in the picture; the cells are listed). */
export function contactSheet(files, { columns = 5, gap = 2, maxSide = 8192 } = {}) {
  if (!files.length) throw new StudioError('E_SCHEMA', 'no frames for a contact sheet');
  const imgs = files.map((f) => decodePng(fs.readFileSync(f)));
  const cw = Math.max(...imgs.map((i) => i.w)); const ch = Math.max(...imgs.map((i) => i.h));
  const cols = Math.min(columns, imgs.length); const rows = Math.ceil(imgs.length / cols);
  const W = cols * cw + (cols - 1) * gap; const H = rows * ch + (rows - 1) * gap;
  if (W > maxSide || H > maxSide) throw new StudioError('E_SCHEMA', `the sheet would be ${W}x${H}; at most ${maxSide} a side (fewer frames, fewer columns, or every:N)`, { width: W, height: H });
  const sheet = blank(W, H, [32, 32, 32, 255]); const cells = [];
  imgs.forEach((img, i) => { const x = (i % cols) * (cw + gap); const y = Math.floor(i / cols) * (ch + gap); blit(sheet, img, x, y); cells.push({ index: i, x, y, w: img.w, h: img.h }); });
  return { png: encodePng(sheet), width: W, height: H, columns: cols, rows, cells };
}

const ffmpegCache = new Map();
/** The encoder Studio may use for video: GAMO_STUDIO_FFMPEG or `ffmpeg` on PATH, with the codecs it offers; null when absent. */
export function findFfmpeg() {
  const bin = process.env.GAMO_STUDIO_FFMPEG || 'ffmpeg';
  if (ffmpegCache.has(bin)) return ffmpegCache.get(bin);
  const v = spawnSync(bin, ['-hide_banner', '-version'], { encoding: 'utf8', timeout: 10000 });
  if (v.error || v.status !== 0) { ffmpegCache.set(bin, null); return null; }
  const enc = spawnSync(bin, ['-hide_banner', '-encoders'], { encoding: 'utf8', timeout: 10000 }).stdout ?? '';
  const has = (n) => new RegExp(`^\\s*V\\S*\\s+${n}\\s`, 'm').test(enc);
  const found = { path: bin, version: (v.stdout.split('\n')[0] ?? '').replace(/^ffmpeg version /, '').split(' ')[0], codecs: { ffv1: has('ffv1'), apng: has('apng'), vp9: has('libvpx-vp9'), h264: has('libx264') } };
  ffmpegCache.set(bin, found); return found;
}
export const VIDEO_CODECS = {
  ffv1: { container: 'mkv', args: ['-c:v', 'ffv1', '-level', '3', '-pix_fmt', 'bgr0'], lossless: true },
  apng: { container: 'apng', args: ['-c:v', 'apng', '-plays', '0'], lossless: true },
  vp9: { container: 'webm', args: ['-c:v', 'libvpx-vp9', '-b:v', '0', '-crf', '30', '-pix_fmt', 'yuv420p'], lossless: false },
  h264: { container: 'mp4', args: ['-c:v', 'libx264', '-crf', '18', '-pix_fmt', 'yuv420p'], lossless: false },
};
