// The Web build in Chromium over local HTTP (Step 26; review F4). A folder is served on 127.0.0.1 with no special
// headers (what GitHub Pages serves) and a page of it is opened on a desktop viewport and on mobile emulation. A viewport
// passes only when:
// - the engine itself started: Godot printed its banner ("Godot Engine v…") to the console (a canvas painted by any
//   other script is not a game);
// - the canvas was drawn (more than four colours);
// - the game kept running after that: its main loop asked for at least `minFrames` animation frames during a fixed
//   settle window after the first draw (a game that quits in _ready, or freezes, stops asking);
// - no console error and no page error happened from the load to the end of the settle window (errors after the first
//   frame count: the window is fixed, never "until the first screenshot").
import fs from 'node:fs';
import path from 'node:path';
import http from 'node:http';
import { decodePng } from '../../core/png.mjs';

const TYPES = { '.html': 'text/html', '.js': 'text/javascript', '.wasm': 'application/wasm', '.pck': 'application/octet-stream', '.png': 'image/png', '.json': 'application/json', '.ico': 'image/x-icon', '.svg': 'image/svg+xml' };
export const BANNER = /^Godot Engine v\d/;
export const DEFAULTS = Object.freeze({ settleMs: 8000, minFrames: 20, drawTimeoutMs: 90000, stallMs: 20000 });

function colours(png) {
  const img = decodePng(png); const set = new Set();
  for (let k = 0; k < img.px.length; k += 16) set.add((img.px[k] << 16) | (img.px[k + 1] << 8) | img.px[k + 2]);
  return set.size;
}

/**
 * root: the folder served at /; page: the page opened (relative to root); outDir: where screenshots go (null: none).
 * Returns {status: passed|failed|unsupported, viewports: [...], settle_ms, min_frames}.
 */
export async function browserCheck(root, outDir, { page = 'index.html', settleMs = DEFAULTS.settleMs, minFrames = DEFAULTS.minFrames, drawTimeoutMs = DEFAULTS.drawTimeoutMs, stallMs = DEFAULTS.stallMs, viewports = ['desktop', 'mobile'] } = {}) {
  const base = path.resolve(root);
  const server = http.createServer((req, res) => {
    const rel = decodeURIComponent(new URL(req.url, 'http://x').pathname).replace(/^\/+/, '') || 'index.html'; const f = path.resolve(base, rel);
    if (!f.startsWith(base + path.sep) || !fs.existsSync(f) || !fs.statSync(f).isFile()) { res.writeHead(404); return res.end(); }
    res.writeHead(200, { 'Content-Type': TYPES[path.extname(f)] ?? 'application/octet-stream' }); res.end(fs.readFileSync(f));
  });
  await new Promise((ok) => server.listen(0, '127.0.0.1', ok)); const url = `http://127.0.0.1:${server.address().port}/${page.split('/').map(encodeURIComponent).join('/')}`;
  let pw; try { pw = await import('playwright'); } catch (e) { server.close(); return { status: 'unsupported', reason: `no Chromium for Studio: ${e.message}`, viewports: [] }; }
  const browser = await pw.chromium.launch({ args: ['--use-gl=swiftshader', '--enable-unsafe-swiftshader', '--ignore-gpu-blocklist'] }); const out = [];
  const VIEW = { desktop: { viewport: { width: 1280, height: 720 } }, mobile: { ...pw.devices['Pixel 7'] } };
  try {
    for (const name of viewports) {
      const ctx = await browser.newContext(VIEW[name]);
      // count the animation frames the page's main loop asks for (Godot's runs on requestAnimationFrame)
      await ctx.addInitScript(() => { const raf = window.requestAnimationFrame.bind(window); window.__gsFrames = 0; window.requestAnimationFrame = (cb) => raf((t) => { window.__gsFrames++; cb(t); }); });
      const pg = await ctx.newPage(); const errors = []; let banner = null; let drawnAt = null; const t0 = Date.now();
      const phase = () => (drawnAt === null ? 'before-draw' : 'after-draw');
      pg.on('console', (m) => { const t = m.text(); if (m.type() === 'error') errors.push({ ms: Date.now() - t0, phase: phase(), text: t.slice(0, 300) }); else if (!banner && BANNER.test(t)) banner = t.slice(0, 120); });
      pg.on('pageerror', (e) => errors.push({ ms: Date.now() - t0, phase: phase(), text: `page error: ${String(e.message).slice(0, 290)}` }));
      let n = 0; let png = null; let gone = null; let seen = -1; let since = Date.now();
      try { await pg.goto(url); } catch (e) { gone = `the page did not load: ${e.message.split('\n')[0]}`; }
      while (!gone && Date.now() - t0 < drawTimeoutMs) {
        const c = await pg.$('canvas').catch(() => null);
        if (c) { png = await c.screenshot().catch(() => null); if (png) { n = colours(png); if (n > 4) { drawnAt = Date.now(); break; } } }
        // an engine that started and then stopped asking for frames before drawing (a quit in _ready) is not waited for
        if (banner) { const f = await pg.evaluate(() => window.__gsFrames).catch(() => null); if (f !== seen) { seen = f; since = Date.now(); } else if (Date.now() - since > stallMs) { gone = `the game stopped before drawing: no animation frame for ${stallMs} ms after the engine started`; break; } }
        await pg.waitForTimeout(1000);
      }
      let frames = null; let png2 = null;
      if (drawnAt !== null) {
        const f0 = await pg.evaluate(() => window.__gsFrames).catch(() => null);
        await pg.waitForTimeout(settleMs);   // errors keep being collected through the whole window
        const f1 = await pg.evaluate(() => window.__gsFrames).catch(() => null);
        frames = f0 === null || f1 === null ? null : f1 - f0;
        png2 = await (await pg.$('canvas').catch(() => null))?.screenshot().catch(() => null) ?? null;
      }
      if (outDir) { if (png) fs.writeFileSync(path.join(outDir, `browser-${name}.png`), png); if (png2) fs.writeFileSync(path.join(outDir, `browser-${name}-settled.png`), png2); }
      const drawn = drawnAt !== null; const running = frames !== null && frames >= minFrames;
      const why = gone ?? (!banner ? 'the engine never started (no "Godot Engine v…" on the console)' : !drawn ? `the canvas was not drawn in ${drawTimeoutMs} ms` : !running ? `the game stopped: ${frames ?? 0} animation frame(s) in the ${settleMs} ms after the first draw (at least ${minFrames})` : errors.length ? `${errors.length} console or page error(s)` : null);
      out.push({ viewport: name, url, engine_started: !!banner, banner, drawn, colours: n, ms_to_draw: drawn ? drawnAt - t0 : null, settle_ms: settleMs, frames_after_draw: frames, running, console_errors: errors, ok: !why, why });
      await ctx.close();
    }
  } finally { await browser.close(); server.close(); }
  return { status: out.length === viewports.length && out.every((x) => x.ok) ? 'passed' : 'failed', viewports: out, settle_ms: settleMs, min_frames: minFrames, page };
}

/** The browser part of a verification record is a release's browser gate only when it ran, passed, and covered both viewports. */
export function browserGate(b) {
  if (!b) return { ok: false, why: 'verified without the browser check (browser: false): a release needs it' };
  if (b.status !== 'passed') return { ok: false, why: b.status === 'unsupported' ? `no browser check: ${b.reason}` : `the browser check failed: ${(b.viewports ?? []).filter((v) => !v.ok).map((v) => `${v.viewport}: ${v.why}`).join('; ')}` };
  const vs = new Map((b.viewports ?? []).map((v) => [v.viewport, v]));
  const miss = ['desktop', 'mobile'].filter((v) => !vs.get(v)?.ok || !vs.get(v)?.engine_started || !vs.get(v)?.running);
  return miss.length ? { ok: false, why: `the browser check did not pass on ${miss.join(' and ')}` } : { ok: true, why: null };
}
