// The Web build in Chromium over local HTTP (Step 26; review F4, re-review N2). A folder is served on 127.0.0.1 with no
// special headers (what GitHub Pages serves) and a page of it is opened on a desktop viewport and on mobile emulation (a
// Pixel 7, held the way the game declares: landscape when project.godot's handheld orientation is a landscape one). A
// viewport passes only when:
// - the engine itself started: Godot printed its banner ("Godot Engine v…") to the console, the page fetched a .wasm and a
//   .pck from the served folder and instantiated a WebAssembly module (a page that prints the banner and paints a canvas
//   with no engine is not a game);
// - the canvas was drawn (more than four colours);
// - the game kept running, by evidence from the game, not from the engine's loop: the canvas changed in the second half
//   of a fixed settle window after the first draw — or, when the screen is still (a title waiting for a key), it changed
//   within a few seconds of a standard poke (a tap or click on the canvas, the arrow keys held, Space and Enter). A game
//   paused at the end of _ready, one that quit, and one frozen do neither. Godot's Web main loop keeps asking for animation
//   frames after a quit and under a paused tree, so the frame count is recorded but proves nothing (re-review N2);
// - no console error and no page error happened from the load to the end of the window (and the poke);
// - the page kept answering: every call into it has a time limit, and a page whose main thread hangs fails with that
//   reason instead of stalling the check.
import fs from 'node:fs';
import path from 'node:path';
import http from 'node:http';
import { decodePng } from '../../core/png.mjs';

const TYPES = { '.html': 'text/html', '.js': 'text/javascript', '.wasm': 'application/wasm', '.pck': 'application/octet-stream', '.png': 'image/png', '.json': 'application/json', '.ico': 'image/x-icon', '.svg': 'image/svg+xml' };
export const BANNER = /^Godot Engine v\d/;
export const DEFAULTS = Object.freeze({ settleMs: 8000, drawTimeoutMs: 90000, stallMs: 20000, pokeMs: 4000, callMs: 15000 });
/** project.godot's display/window/handheld/orientation: 0 landscape, 2 reverse landscape, 4 sensor landscape. */
export const phoneOrientation = (value) => ([0, 2, 4].includes(Number(value)) && value !== null && value !== undefined && value !== '' ? 'landscape' : 'portrait');

function colours(img) {
  const set = new Set();
  for (let k = 0; k < img.px.length; k += 16) set.add((img.px[k] << 16) | (img.px[k + 1] << 8) | img.px[k + 2]);
  return set.size;
}
/** Two canvas screenshots show the same picture (pixels, not PNG bytes). */
export function samePicture(a, b) {
  if (!a || !b) return false;
  if (a.equals(b)) return true;
  const x = decodePng(a); const y = decodePng(b);
  return x.w === y.w && x.h === y.h && x.px.equals(y.px);
}
/** A promise with a time limit: {value} or {timedOut: true} or {error}; the late promise's rejection is swallowed. */
function within(ms, p) {
  let t; const late = Promise.resolve(p).then((value) => ({ value }), (e) => ({ error: String(e?.message ?? e).split('\n')[0] }));
  return Promise.race([late, new Promise((ok) => { t = setTimeout(() => ok({ timedOut: true }), ms); })]).finally(() => clearTimeout(t));
}

/**
 * root: the folder served at /; page: the page opened (relative to root); outDir: where screenshots go (null: none).
 * Returns {status: passed|failed|unsupported, viewports: [...], settle_ms, page}.
 */
export async function browserCheck(root, outDir, { page = 'index.html', settleMs = DEFAULTS.settleMs, drawTimeoutMs = DEFAULTS.drawTimeoutMs, stallMs = DEFAULTS.stallMs, pokeMs = DEFAULTS.pokeMs, callMs = DEFAULTS.callMs, viewports = ['desktop', 'mobile'], orientation = 'portrait', executablePath = null } = {}) {
  const base = path.resolve(root);
  const server = http.createServer((req, res) => {
    const rel = decodeURIComponent(new URL(req.url, 'http://x').pathname).replace(/^\/+/, '') || 'index.html'; const f = path.resolve(base, rel);
    if (!f.startsWith(base + path.sep) || !fs.existsSync(f) || !fs.statSync(f).isFile()) { res.writeHead(404); return res.end(); }
    res.writeHead(200, { 'Content-Type': TYPES[path.extname(f)] ?? 'application/octet-stream' }); res.end(req.method === 'HEAD' ? undefined : fs.readFileSync(f));
  });
  await new Promise((ok) => server.listen(0, '127.0.0.1', ok)); const origin = `http://127.0.0.1:${server.address().port}`; const url = `${origin}/${page.split('/').map(encodeURIComponent).join('/')}`;
  let pw; try { pw = await import('playwright'); } catch (e) { server.close(); return { status: 'unsupported', reason: `no Chromium for Studio: ${e.message}`, viewports: [] }; }
  // a Chromium that does not start (not downloaded where Playwright looks, a crash at launch) is no browser check: the
  // served folder's server closes and the gate says why. Uncaught, the server kept the process alive for ever and the
  // command answered E_INTERNAL (found 2026-12-16 with XDG_CACHE_HOME redirected: Playwright looked for its browsers there)
  let browser;
  try { browser = await pw.chromium.launch({ args: ['--use-gl=swiftshader', '--enable-unsafe-swiftshader', '--ignore-gpu-blocklist'], ...(executablePath ? { executablePath } : {}) }); } catch (e) { server.close(); return { status: 'unsupported', reason: `Chromium for Studio did not start: ${String(e?.message ?? e).split('\n')[0]}`, viewports: [] }; }
  const out = [];
  const VIEW = { desktop: { viewport: { width: 1280, height: 720 } }, mobile: { ...pw.devices[orientation === 'landscape' ? 'Pixel 7 landscape' : 'Pixel 7'] } };
  try {
    for (const name of viewports) {
      const ctx = await browser.newContext(VIEW[name]);
      // the engine's loop (frames, recorded only) and the engine itself: a WebAssembly module instantiated by the page
      await ctx.addInitScript(() => {
        const raf = window.requestAnimationFrame.bind(window); window.__gsFrames = 0; window.__gsWasm = 0;
        window.requestAnimationFrame = (cb) => raf((t) => { window.__gsFrames++; cb(t); });
        for (const k of ['instantiate', 'instantiateStreaming']) {
          const f = WebAssembly[k]; if (typeof f !== 'function') continue;
          WebAssembly[k] = function (...a) { return f.apply(this, a).then((r) => { window.__gsWasm++; return r; }); };
        }
      });
      const pg = await ctx.newPage(); const errors = []; let banner = null; let drawnAt = null; const t0 = Date.now(); const fetched = { wasm: [], pck: [] };
      const phase = () => (drawnAt === null ? 'before-draw' : 'after-draw');
      pg.on('console', (m) => { const t = m.text(); if (m.type() === 'error') errors.push({ ms: Date.now() - t0, phase: phase(), text: t.slice(0, 300) }); else if (!banner && BANNER.test(t)) banner = t.slice(0, 120); });
      pg.on('pageerror', (e) => errors.push({ ms: Date.now() - t0, phase: phase(), text: `page error: ${String(e.message).slice(0, 290)}` }));
      pg.on('response', (r) => { if (!r.url().startsWith(origin) || r.request().method() !== 'GET') return; const p = new URL(r.url()).pathname; if (/\.wasm$/.test(p)) fetched.wasm.push({ path: p, status: r.status() }); else if (/\.pck$/.test(p)) fetched.pck.push({ path: p, status: r.status() }); });
      let gone = null;
      // every call into the page has a time limit: a hung main thread fails the viewport, it does not stall the check
      const ask = async (what, p) => { const r = await within(callMs, p); if (r.timedOut) { gone ??= `the page stopped responding: ${what} did not return in ${callMs} ms (a hung main thread)`; return null; } return r.error ? null : r.value; };
      const shot = async () => { const c = await ask('finding the canvas', pg.$('canvas')); return c ? ask('a canvas screenshot', c.screenshot({ timeout: callMs })) : null; };
      const frames = () => ask('reading the frame count', pg.evaluate(() => window.__gsFrames));
      let n = 0; let first = null; let seen = -1; let since = Date.now();
      const nav = await within(drawTimeoutMs, pg.goto(url, { timeout: drawTimeoutMs })); if (nav.timedOut || nav.error) gone = `the page did not load: ${nav.error ?? 'timed out'}`;
      while (!gone && Date.now() - t0 < drawTimeoutMs) {
        const png = await shot();
        if (png) { const img = decodePng(png); n = colours(img); if (n > 4) { drawnAt = Date.now(); first = png; break; } }
        // an engine that started and then stopped asking for frames before drawing (a quit in _ready) is not waited for
        if (banner && !gone) { const f = await frames(); if (f !== seen) { seen = f; since = Date.now(); } else if (Date.now() - since > stallMs) { gone = `the game stopped before drawing: no animation frame for ${stallMs} ms after the engine started`; break; } }
        if (!gone) await pg.waitForTimeout(1000);
      }
      // the settle window: five pictures (its start, each quarter); the game is running when the canvas changed in its
      // second half, or — a still screen — when it changed after the poke
      const shots = []; let framesAfter = null; let changedLate = false; let changedAny = false; let poked = null;
      if (drawnAt !== null && !gone) {
        const f0 = await frames(); shots.push(first);
        for (let q = 1; q <= 4 && !gone; q++) { await pg.waitForTimeout(settleMs / 4); const s = await shot(); if (s) shots.push(s); }
        const f1 = gone ? null : await frames(); framesAfter = f0 === null || f1 === null ? null : f1 - f0;
        for (let k = 1; k < shots.length; k++) { const differ = !samePicture(shots[k - 1], shots[k]); changedAny ||= differ; if (k >= 3) changedLate ||= differ; }
        if (!changedLate && !gone && shots.length === 5) {
          const still = shots[4]; poked = { changed: false, ms: null }; const p0 = Date.now();
          const box = await ask('locating the canvas', pg.$('canvas').then((c) => c?.boundingBox()));
          if (box) {
            const cx = box.x + box.width / 2; const cy = box.y + box.height / 2;
            await ask('a tap on the canvas', name === 'mobile' ? pg.touchscreen.tap(cx, cy) : pg.mouse.click(cx, cy));
            for (const key of ['ArrowRight', 'ArrowLeft']) { await ask('a key', pg.keyboard.down(key)); await pg.waitForTimeout(500); await ask('a key', pg.keyboard.up(key)); }
            await ask('a key', pg.keyboard.press('Space')); await ask('a key', pg.keyboard.press('Enter'));
          }
          while (!gone && Date.now() - p0 < pokeMs + 1500) { const s = await shot(); if (s && !samePicture(still, s)) { poked = { changed: true, ms: Date.now() - p0 }; shots.push(s); break; } await pg.waitForTimeout(500); }
        }
      }
      const wasm = gone ? null : await ask('reading the WebAssembly count', pg.evaluate(() => window.__gsWasm));
      if (outDir) { if (first) fs.writeFileSync(path.join(outDir, `browser-${name}.png`), first); if (shots.length > 1) fs.writeFileSync(path.join(outDir, `browser-${name}-settled.png`), shots.at(-1)); }
      const engine = !!banner && (wasm ?? 0) > 0 && fetched.wasm.some((x) => x.status === 200) && fetched.pck.some((x) => x.status === 200);
      const drawn = drawnAt !== null; const running = changedLate || poked?.changed === true;
      const reasons = [
        gone,
        !banner ? 'the engine never started (no "Godot Engine v…" on the console)' : !engine ? `the engine never started: the banner was printed, but ${!(wasm > 0) ? 'no WebAssembly module was instantiated' : !fetched.wasm.some((x) => x.status === 200) ? 'no .wasm was fetched from the served folder' : 'no .pck was fetched from the served folder'}` : null,
        !drawn && !gone ? `the canvas was not drawn in ${drawTimeoutMs} ms` : null,
        drawn && !gone && !running ? `the game stopped: the canvas did not change in the second half of the ${settleMs} ms after the first draw${poked ? ', nor in the 4 s after a tap, the arrow keys, Space and Enter' : ''}` : null,
        errors.length ? `${errors.length} console or page error(s)` : null,
      ].filter(Boolean);
      out.push({ viewport: name, url, orientation: name === 'mobile' ? orientation : null, engine_started: engine, banner, wasm_instantiated: wasm, fetched, drawn, colours: n, ms_to_draw: drawn ? drawnAt - t0 : null, settle_ms: settleMs,
        pictures: shots.length, changed: changedAny, changed_late: changedLate, poked, running, running_by: changedLate ? 'canvas' : poked?.changed ? 'input' : null, frames_after_draw: framesAfter,
        responsive: !gone || !/stopped responding/.test(gone), console_errors: errors, ok: reasons.length === 0, why: reasons[0] ?? null, reasons });
      await within(callMs, ctx.close());
    }
  } finally { await within(60000, browser.close()); server.close(); }
  return { status: out.length === viewports.length && out.every((x) => x.ok) ? 'passed' : 'failed', viewports: out, settle_ms: settleMs, page, orientation };
}

/** The browser part of a verification record is a release's browser gate only when it ran, passed, and covered both viewports. */
export function browserGate(b) {
  if (!b) return { ok: false, why: 'verified without the browser check (browser: false): a release needs it' };
  if (b.status !== 'passed') return { ok: false, why: b.status === 'unsupported' ? `no browser check: ${b.reason}` : `the browser check failed: ${(b.viewports ?? []).filter((v) => !v.ok).map((v) => `${v.viewport}: ${v.why}`).join('; ') || b.reason || 'no viewport'}` };
  const vs = new Map((b.viewports ?? []).map((v) => [v.viewport, v]));
  const miss = ['desktop', 'mobile'].filter((v) => !vs.get(v)?.ok || !vs.get(v)?.engine_started || !vs.get(v)?.running);
  return miss.length ? { ok: false, why: `the browser check did not pass on ${miss.join(' and ')}` } : { ok: true, why: null };
}
