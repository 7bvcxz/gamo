// Step 14 (#210) acceptance — capture and evidence on real sessions of the reference: screenshots of the native
// window and the Web canvas through the CLI, verified by hash; an independent pixel check of the moving
// landmark (decoded by ffmpeg, not by Studio's code) against the game's own rule for where it is; gaps and
// failed reads reported, never filled; elapsed ticks versus drawn frames at 20x and the skipped ticks drawn
// one by one from a replay; lossless contact sheets and video; audio; headless stated; budget and redaction.
// Normative: architecture/EVIDENCE.md.
import { tmp } from '../helpers/tmp.mjs';
import { test, after, afterEach } from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import crypto from 'node:crypto';
import { spawnSync } from 'node:child_process';
import { Gateway } from '../../src/gateway/gateway.mjs';
import { buildRegistry } from '../../src/gateway/compose.mjs';
import { STUDIO_ROOT } from '../../src/core/paths.mjs';

const REF = 'gamo-studio-reference-sandbox';
const FIX = { ceiling: ['read', 'capture', 'input', 'control', 'fixture'] };
const HOOKS = { fixture_env: { GAMO_STUDIO_TEST_HOOKS: '1' } };
const FFMPEG = process.env.GAMO_STUDIO_FFMPEG || 'ffmpeg';
const home = tmp('gs-e14-'); const g = new Gateway({ registry: buildRegistry(), home });
after(async () => { await g.close(); });
const live = new Set();
afterEach(async () => { for (const sid of live) await g.invoke('session.stop', { session: sid }); live.clear(); });
const ok = (e) => { assert.equal(e.ok, true, JSON.stringify(e.error)); return e.result; };
const err = (e, code) => { assert.equal(e.ok, false, 'expected a refusal'); assert.equal(e.error.code, code, JSON.stringify(e.error)); return e.error; };
async function start(extra = {}, opts) { const sid = ok(await g.invoke('session.start', { project: REF, mode: 'step', include_dirty: true, ...extra }, opts)).session; live.add(sid); return sid; }
const runDir = async (sid) => path.join(home, 'runs', ok(await g.invoke('session.get', { session: sid })).run);
/** Decode a PNG with ffmpeg (independent of Studio's PNG code): {w, h, px} RGBA. */
function decode(file, w, h) {
  const r = spawnSync(FFMPEG, ['-v', 'error', '-i', file, '-f', 'rawvideo', '-pix_fmt', 'rgba', '-'], { maxBuffer: 64 * 1024 * 1024 });
  assert.equal(r.status, 0, String(r.stderr)); assert.equal(r.stdout.length, w * h * 4, 'ffmpeg decoded the stated size');
  return { w, h, px: r.stdout };
}
/** Centroid of the landmark's magenta in an image (or null). */
function magenta(img) {
  let n = 0; let sx = 0; let sy = 0;
  for (let y = 0; y < img.h; y++) for (let x = 0; x < img.w; x++) { const o = (y * img.w + x) * 4; if (img.px[o] > 200 && img.px[o + 1] < 60 && img.px[o + 2] > 200) { n++; sx += x + 0.5; sy += y + 0.5; } }
  return n > 20 ? { n, x: sx / n, y: sy / n } : null;
}
/** Where the game's own rule puts the landmark at a tick (main.gd beacon_at), in canvas coordinates. */
const beaconAt = (t) => ({ x: 20 + ((t * 3) % 600), y: 328 });
const apply = (m, p) => ({ x: m[0] * p.x + m[2] * p.y + m[4], y: m[1] * p.x + m[3] * p.y + m[5] });

test('T-EVD-HEADLESS: a headless session has no pictures — every visual capture says so, nothing is written; capture.capabilities states what each runtime gives', async () => {
  const sid = await start();
  for (const [cmd, args] of [['capture.screenshot', {}], ['capture.frames', { count: 3 }], ['capture.video', { count: 3 }]]) assert.match(err(await g.invoke(cmd, { session: sid, ...args }), 'E_UNSUPPORTED').message, /draws nothing/);
  assert.equal(fs.existsSync(path.join(await runDir(sid), 'artifacts', 'screens')), false);
  const c = ok(await g.invoke('capture.capabilities', {}));
  assert.equal(c.runtimes['native-headless'].screenshot.supported, false); assert.equal(c.runtimes['native-headless'].audio.supported, true);
  assert.equal(c.runtimes.web.audio.supported, false); assert.equal(c.runtimes['native-rendered'].video.supported, !!c.encoder);
});

test('T-EVD-LANDMARK: consecutive real frames of a 640x360 game in a 960x540 window — the landmark\'s magenta, decoded by ffmpeg, sits where the game\'s rule and the frame\'s transform put it (≤ 1.5 px) and moves 3 canvas px a tick; frames are consecutive with no gap', async () => {
  const sid = await start({ runtime: 'native-rendered', viewport: '960x540', mode: 'engine-fixed-step' });
  ok(await g.invoke('time.set', { session: sid, speed: '1' })); ok(await g.invoke('time.resume', { session: sid }));
  const c = ok(await g.invoke('capture.frames', { session: sid, count: 12, scenario: 'landmark at 1x' }));
  ok(await g.invoke('time.pause', { session: sid }));
  assert.deepEqual([c.analysis.complete, c.analysis.gaps, c.analysis.failed, c.frames.length], [true, [], [], 12]);
  const dir = await runDir(sid); let prev = null; let checked = 0; let moves = 0;
  for (const f of c.frames) {
    const v = f.visuals.find((x) => x.node === 'Beacon'); assert.ok(v, 'the landmark is listed with its source');
    assert.deepEqual([v.kind, v.texture, v.animation], ['animated_sprite', 'res://assets/beacon.png', 'blink']);
    if (v.covered_by.length || !v.on_screen) continue;
    const img = decode(path.join(dir, f.path), f.width_px, f.height_px); const m = magenta(img); assert.ok(m, `tick ${f.tick}: the landmark is in the picture`);
    const want = apply(f.world_to_image, beaconAt(Number(f.tick)));
    assert.ok(Math.abs(m.x - want.x) <= 1.5 && Math.abs(m.y - want.y) <= 1.5, `tick ${f.tick}: pixels at (${m.x.toFixed(2)}, ${m.y.toFixed(2)}), the rule says (${want.x}, ${want.y})`);
    if (prev && Number(f.tick) === Number(prev.tick) + 1 && beaconAt(Number(f.tick)).x > beaconAt(Number(prev.tick)).x) { assert.ok(Math.abs((m.x - prev.m.x) - 3 * f.stretch_transform[0]) <= 1.0, `moved ${m.x - prev.m.x} px in one tick`); moves++; }
    prev = { tick: f.tick, m }; checked++;
  }
  assert.ok(checked >= 10, `${checked} frames checked`); assert.equal(c.frames[0].stretch_transform[0], 1.5, 'the window scales the canvas by 1.5');
  // the clock ran: ten distinct ticks, and the landmark's move checked between at least eight consecutive pairs (review L7)
  assert.ok(new Set(c.frames.map((f) => f.tick)).size >= 10, 'distinct ticks, not one tick drawn twelve times'); assert.ok(moves >= 8, `${moves} one-tick moves checked`);
  // the manifest is written beside the frames with what each frame is of
  const man = JSON.parse(fs.readFileSync(path.join(dir, c.manifest), 'utf8'));
  assert.deepEqual([man.game, man.scenario, man.frames.length, typeof man.identity_sha256, man.analysis.complete], [REF, 'landmark at 1x', 12, 'string', true]);
  assert.ok(man.frames.every((f) => f.dpr > 0 && f.viewport_size && f.window.minimized === false));
});

test('T-EVD-OCCLUSION: a frame in which the landmark passes under the DASH button says so (covered_by) — the picture is not taken for the landmark', async () => {
  const sid = await start({ runtime: 'native-rendered', viewport: '640x360' });
  ok(await g.invoke('time.advance', { session: sid, ticks: 190 }));   // 20 + 3*190 = 590: under the button (560..630)
  const f = ok(await g.invoke('capture.frames', { session: sid, count: 1 })).frames[0];
  assert.deepEqual(f.visuals.find((x) => x.node === 'Beacon').covered_by, ['DashButton']);
  ok(await g.invoke('time.advance', { session: sid, ticks: 20 }));     // 650 % 600 → 50: in the open
  assert.deepEqual(ok(await g.invoke('capture.frames', { session: sid, count: 1 })).frames[0].visuals.find((x) => x.node === 'Beacon').covered_by, []);
});

test('T-EVD-GAPS: a capture that misses a drawn frame and fails to read another reports both — a gap with its size, a failed frame with no file — and never fills either in', async () => {
  const sid = await start({ runtime: 'native-rendered', viewport: '640x360', mode: 'engine-fixed-step', ...HOOKS }, FIX);
  ok(await g.invoke('time.set', { session: sid, speed: '1' })); ok(await g.invoke('time.resume', { session: sid }));
  ok(await g.invoke('capture.fault', { session: sid, skip_frames: [4], fail_frames: [7] }, FIX));
  const c = ok(await g.invoke('capture.frames', { session: sid, count: 10 }));
  ok(await g.invoke('time.pause', { session: sid }));
  assert.equal(c.analysis.complete, false); assert.equal(c.consecutive, false);
  assert.equal(c.analysis.gaps.length, 1); assert.equal(c.analysis.gaps[0].missing, 1);
  assert.equal(c.analysis.failed.length, 1); const bad = c.frames.find((f) => f.failed);
  assert.ok(bad && !bad.path && !bad.sha256, 'a failed frame has no picture');
  const files = fs.readdirSync(path.join(await runDir(sid), 'artifacts', c.dir)).filter((x) => x.endsWith('.png'));
  assert.equal(files.length, 9, 'nine pictures for nine reads; nothing made up for the gap or the failure');
  // the control: without faults the same capture is complete
  const c2 = ok(await g.invoke('capture.frames', { session: sid, count: 10 })); assert.equal(c2.analysis.complete, true);
});

test('T-EVD-SPEED: at 20x with a 60 Hz draw rate the frames the screen showed (natural) are ticks apart and say how many ticks passed without a picture; capture.ticks draws every tick of the range from a replay, step by step, at the recorded state', async () => {
  const sid = await start({ runtime: 'native-rendered', viewport: '640x360', mode: 'engine-fixed-step' });
  ok(await g.invoke('time.set', { session: sid, speed: '20', draw_hz: 60 })); ok(await g.invoke('time.resume', { session: sid }));
  const c = ok(await g.invoke('capture.frames', { session: sid, count: 10, natural: true }));
  const every = ok(await g.invoke('capture.frames', { session: sid, count: 5 }));   // the default draws every tick while it captures
  assert.equal(every.analysis.ticks_per_frame.max, 1);
  ok(await g.invoke('time.pause', { session: sid }));
  assert.ok(c.analysis.ticks_per_frame.mean >= 5, `ticks per drawn frame at 20x: ${JSON.stringify(c.analysis.ticks_per_frame)}`);
  assert.ok(c.analysis.ticks_without_frame > 0 && c.analysis.elapsed_ticks > c.analysis.drawn_frames);
  // record a short run, then draw ticks 100..110 one at a time
  const r = await start(); ok(await g.invoke('replay.record.start', { session: r, name: 'speed' }));
  ok(await g.invoke('input.send', { session: r, action: 'move_right', kind: 'hold', hold_ticks: 120, tick: '1' }));
  ok(await g.invoke('time.advance', { session: r, ticks: 200 })); ok(await g.invoke('replay.record.stop', { session: r }));
  const t = ok(await g.invoke('capture.ticks', { project: REF, name: 'speed', from_tick: 100, to_tick: 110, include_dirty: true }));
  assert.deepEqual(t.frames.map((f) => Number(f.tick)), [100, 101, 102, 103, 104, 105, 106, 107, 108, 109, 110]);
  assert.equal(t.matches_recording, true);
  const dir = path.join(home, 'runs'); const xs = [];
  for (const f of t.frames) {
    const runs = fs.readdirSync(dir).filter((x) => fs.existsSync(path.join(dir, x, f.path))); const file = path.join(dir, runs[0], f.path);
    const m = magenta(decode(file, f.width_px, f.height_px)); xs.push(m.x);
  }
  for (let i = 1; i < xs.length; i++) assert.ok(Math.abs(xs[i] - xs[i - 1] - 3) <= 1.0, `tick ${100 + i}: moved ${xs[i] - xs[i - 1]} px`);
});

test('T-EVD-SHEET: a contact sheet is the frames 1:1 in a grid — the first cell\'s pixels equal the first frame\'s, decoded independently', async () => {
  const sid = await start({ runtime: 'native-rendered', viewport: '320x180' });
  const c = ok(await g.invoke('capture.frames', { session: sid, count: 6 }));
  const run = ok(await g.invoke('session.get', { session: sid })).run;
  const s = ok(await g.invoke('capture.contact_sheet', { run, dir: c.dir, columns: 3 }));
  const f0 = c.frames[0]; assert.deepEqual([s.width_px, s.height_px], [3 * f0.width_px + 4, 2 * f0.height_px + 2]);
  const dir = await runDir(sid); const sheet = decode(path.join(dir, s.path), s.width_px, s.height_px); const frame = decode(path.join(dir, f0.path), f0.width_px, f0.height_px);
  let diff = 0; for (let y = 0; y < frame.h; y++) for (let x = 0; x < frame.w; x++) { const a = (y * frame.w + x) * 4; const b = (y * sheet.w + x) * 4; if (frame.px[a] !== sheet.px[b] || frame.px[a + 1] !== sheet.px[b + 1] || frame.px[a + 2] !== sheet.px[b + 2]) diff++; }
  assert.equal(diff, 0, 'lossless');
  assert.deepEqual(s.cells.map((x) => x.frame), c.frames.map((x) => x.frame));
});

test('T-EVD-VIDEO: an ffv1 video of 30 frames decodes to exactly the frame set (lossless, by frame checksums); a lossy codec says so; with no encoder the answer says why', async (t) => {
  const caps = ok(await g.invoke('capture.capabilities', {}));
  if (!caps.encoder) { t.skip('no ffmpeg on this machine (capture.capabilities says so)'); return; }
  const sid = await start({ runtime: 'native-rendered', viewport: '320x180', mode: 'engine-fixed-step' });
  ok(await g.invoke('time.set', { session: sid, speed: '1' })); ok(await g.invoke('time.resume', { session: sid }));
  const v = ok(await g.invoke('capture.video', { session: sid, count: 30, fps: 60, codec: 'ffv1' }));
  const w = ok(await g.invoke('capture.video', { session: sid, count: 10, fps: 60, codec: 'vp9' }));
  ok(await g.invoke('time.pause', { session: sid }));
  assert.deepEqual([v.lossless, w.lossless, v.frames], [true, false, 30]);
  const dir = await runDir(sid);
  const md5 = (args) => spawnSync(FFMPEG, ['-v', 'error', ...args, '-f', 'framemd5', '-pix_fmt', 'rgb24', '-'], { encoding: 'utf8' }).stdout.split('\n').filter((l) => l && !l.startsWith('#')).map((l) => l.split(',').at(-1).trim());
  const a = md5(['-i', path.join(dir, v.path)]); const b = md5(['-framerate', '60', '-i', path.join(dir, 'artifacts', v.frames_dir, 'frame-%06d.png')]);
  assert.equal(a.length, 30); assert.deepEqual(a, b, 'every decoded frame equals its PNG');
  process.env.GAMO_STUDIO_FFMPEG = '/nonexistent/ffmpeg';
  try { assert.match(err(await g.invoke('capture.video', { session: sid, count: 3 }), 'E_UNSUPPORTED').message, /no video encoder/); } finally { if (FFMPEG === 'ffmpeg') delete process.env.GAMO_STUDIO_FFMPEG; else process.env.GAMO_STUDIO_FFMPEG = FFMPEG; }
});

test('T-EVD-AUDIO: a recording of the game\'s mix is silent before any sound and holds the dash sound at 1x; at 10x, while Studio silences the game, it still holds the mix and says so; durations are wall time', async () => {
  const pcm = (file) => { const b = fs.readFileSync(file); let p = 12; let data = null; let ch = 2; while (p + 8 <= b.length) { const id = b.toString('ascii', p, p + 4); const n = b.readUInt32LE(p + 4); if (id === 'fmt ') ch = b.readUInt16LE(p + 10); if (id === 'data') { data = b.subarray(p + 8, p + 8 + n); break; } p += 8 + n; } let s = 0; for (let i = 0; i + 1 < data.length; i += 2) { const v = data.readInt16LE(i) / 32768; s += v * v; } return { rms: Math.sqrt(s / (data.length / 2)), frames: data.length / 2 / ch }; };
  const sid = await start({ mode: 'engine-fixed-step' }); const sleep = (ms) => new Promise((r) => setTimeout(r, ms));
  const tick = async () => Number(ok(await g.invoke('time.state', { session: sid })).tick);
  ok(await g.invoke('time.set', { session: sid, speed: '1' })); ok(await g.invoke('time.resume', { session: sid }));
  ok(await g.invoke('capture.audio.start', { session: sid, max_seconds: 10 })); await sleep(600);
  const quiet = ok(await g.invoke('capture.audio.stop', { session: sid }));
  ok(await g.invoke('capture.audio.start', { session: sid, max_seconds: 10 }));
  ok(await g.invoke('input.send', { session: sid, action: 'dash', kind: 'tap', tick: String(await tick() + 15) })); await sleep(1000);
  const dash = ok(await g.invoke('capture.audio.stop', { session: sid }));
  // at 10x Studio silences the game with the master fader; the recording is taken before it
  ok(await g.invoke('time.set', { session: sid, speed: '10' }));
  ok(await g.invoke('capture.audio.start', { session: sid, max_seconds: 10 }));
  ok(await g.invoke('input.send', { session: sid, action: 'dash', kind: 'tap', tick: String(await tick() + 60) })); await sleep(1000);
  const fast = ok(await g.invoke('capture.audio.stop', { session: sid }));
  ok(await g.invoke('time.pause', { session: sid }));
  const dir = await runDir(sid); const q = pcm(path.join(dir, quiet.path)); const d = pcm(path.join(dir, dash.path)); const f = pcm(path.join(dir, fast.path));
  assert.ok(q.rms < 0.001, `silent before any sound: ${q.rms}`); assert.ok(d.rms > 0.005, `the dash sound is in the recording: ${d.rms}`);
  assert.deepEqual([dash.studio_silenced, fast.studio_silenced], [false, true], 'heard at 1x; silenced by Studio at 10x, and said so');
  assert.ok(f.rms > 0.002, `at 10x the recording still holds the game's mix (before the fader): ${f.rms}`); assert.match(dash.timing, /wall time/);
  assert.ok(d.frames > 0 && dash.seconds > 0.5);
});

test('T-EVD-CLI-WEB: the CLI captures the native window and the Web canvas, artifact.get returns them verified by hash; the manifest carries no machine path; Web says audio is not recordable', async () => {
  const CLI = path.join(STUDIO_ROOT, 'bin', 'gstudio'); const env = { ...process.env, GAMO_STUDIO_HOME: home };
  const cli = (args) => { const r = spawnSync(process.execPath, [CLI, ...args, '--ndjson', '--no-log'], { encoding: 'utf8', env, timeout: 240000 }); return JSON.parse(r.stdout.trim().split('\n').at(-1)); };
  try {
    assert.equal(cli(['daemon.start']).ok, true, 'sessions live in the gateway daemon');
    for (const runtime of ['native-rendered', 'web']) {
      const st = cli(['session.start', '--project', REF, '--runtime', runtime, '--viewport', '640x360', '--mode', 'step', '--include-dirty']); assert.equal(st.ok, true, JSON.stringify(st.error));
      const sid = st.result.session; const run = cli(['session.get', sid]).result.run;
      const shot = cli(['capture.screenshot', sid, '--scenario', `cli ${runtime}`]); assert.equal(shot.ok, true, JSON.stringify(shot.error));
      const out = path.join(home, `${runtime}.png`);
      const got = cli(['artifact.get', '--run', run, '--path', shot.result.path, '--sha256', shot.result.sha256, '--output', out]); assert.equal(got.ok, true, JSON.stringify(got.error));
      assert.equal(crypto.createHash('sha256').update(fs.readFileSync(out)).digest('hex'), shot.result.sha256);
      assert.ok(magenta(decode(out, shot.result.width_px, shot.result.height_px)), `${runtime}: the landmark is in the picture`);
      const man = fs.readFileSync(path.join(home, 'runs', run, shot.result.manifest), 'utf8');
      assert.ok(!man.includes(os.homedir()) && !man.includes(os.userInfo().username), `${runtime}: no machine path or user name in the manifest`);
      if (runtime === 'web') { const a = cli(['capture.audio.start', sid]); assert.equal(a.ok, false); assert.equal(a.error.code, 'E_UNSUPPORTED'); }
      assert.equal(cli(['session.stop', sid]).ok, true);
    }
  } finally { spawnSync(process.execPath, [CLI, 'daemon.stop', '--no-log'], { env }); }
});

test('T-EVD-REDACT-BUDGET: a redacted screenshot is black in its box and lists it (the unredacted bytes are not kept); paired state matches state.hash; past the evidence budget a capture is refused', async () => {
  const sid = await start({ runtime: 'native-rendered', viewport: '640x360' }); ok(await g.invoke('time.advance', { session: sid, ticks: 10 }));
  const s = ok(await g.invoke('capture.screenshot', { session: sid, redact: [{ x: 0, y: 0, w: 200, h: 40 }] }));
  const dir = await runDir(sid); const img = decode(path.join(dir, s.path), s.width_px, s.height_px);
  let lit = 0; for (let y = 0; y < 40; y++) for (let x = 0; x < 200; x++) { const o = (y * img.w + x) * 4; if (img.px[o] || img.px[o + 1] || img.px[o + 2]) lit++; }
  assert.equal(lit, 0); assert.deepEqual(s.redacted, [{ x: 0, y: 0, w: 200, h: 40 }]);
  assert.equal(fs.readdirSync(path.dirname(path.join(dir, s.path))).filter((f) => f.endsWith('.png')).length, 1, 'only the redacted picture is kept');
  // the unredacted picture never existed outside the engine: no file, and no hash of it in any record or answer (review L2)
  const shotDir = path.dirname(path.join(dir, s.path)); const man = JSON.parse(fs.readFileSync(path.join(dir, s.manifest), 'utf8'));
  assert.deepEqual(man.frames.map((f) => f.sha256), [s.sha256], 'the manifest records the redacted picture only');
  assert.equal(/[0-9a-f]{64}/.test(fs.readFileSync(path.join(shotDir, 'redaction.json'), 'utf8')), false, 'the redaction record holds no picture hash');
  assert.equal(JSON.stringify(s.metadata).includes('unredacted'), false); assert.equal(s.metadata.sha256 ?? s.sha256, s.sha256);
  const p = ok(await g.invoke('capture.frames', { session: sid, count: 2, with_state: true }));
  const h = ok(await g.invoke('state.hash', { session: sid }));
  assert.ok(p.frames.every((f) => f.tick === h.tick && f.state_hash === h.sha256), 'a paused frame carries the state hash of its tick');
  process.env.GAMO_STUDIO_EVIDENCE_MAX_BYTES = '1000';
  try { assert.match(err(await g.invoke('capture.screenshot', { session: sid }), 'E_SESSION').message, /budget/); } finally { delete process.env.GAMO_STUDIO_EVIDENCE_MAX_BYTES; }
});
