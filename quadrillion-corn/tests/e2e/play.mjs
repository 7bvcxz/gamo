// Real-play helpers: ordinary player input only (keyboard, mouse drag on the joystick, CDP touch),
// read-only telemetry to decide where to go, screenshots/video to look at. Nothing here writes game
// state: no teleport, no granted corn, no injected events, no hidden speed-up. The fixture bridge
// (?qa=fixture) is NOT opened by launchReal; suites that need it use lib.mjs `open` and say so.
//   BASE=http://localhost:8861/quadrillion-corn/  node tests/e2e/step07star.mjs [evidenceDir]
import { chromium, BASE, sleep, watchCopies } from './lib.mjs';
export { chromium, sleep, BASE };

export async function launchReal(browser, { w = 1280, h = 720, touch = false, dpr = 1, query = 'debug=telemetry', video = '' } = {}) {
  const opts = { viewport: { width: w, height: h }, deviceScaleFactor: dpr, hasTouch: touch, isMobile: touch };
  if (video) opts.recordVideo = { dir: video, size: { width: Math.min(w, 960), height: Math.round(Math.min(w, 960) * h / w) } };
  const ctx = await browser.newContext(opts);          // a new context = empty storage = a fresh save
  const page = await ctx.newPage(); await watchCopies(page);
  const errors = [];
  page.on('pageerror', (e) => errors.push('pageerror: ' + e.message));
  page.on('console', (m) => { if (m.type() === 'error') errors.push('console: ' + m.text()); });
  await page.goto(BASE + (query ? '?' + query : ''));
  await page.waitForFunction(() => !!window.__qc, null, { timeout: 90000 });
  const cdp = await ctx.newCDPSession(page);
  const g = { ctx, page, cdp, errors, w, h };
  await sleep(600);
  return g;
}

export async function snap(page) { return JSON.parse(await page.evaluate(() => window.__qc)); }
export async function canvasBox(page) {
  return page.evaluate(() => { const r = document.querySelector('canvas').getBoundingClientRect(); return { x: r.x, y: r.y, w: r.width, h: r.height }; });
}
// The latest state, never older than `fresh` ms (the game publishes every 100 ms).
export async function fresh(page, ms = 160) { await sleep(ms); return snap(page); }

export async function clearTrace(page) { await page.evaluate(() => { window.__qc_trace_req = 2; }); await sleep(250); }
export async function getTrace(page) {
  await page.evaluate(() => { window.__qc_trace_data = null; window.__qc_trace_req = 1; });
  await page.waitForFunction(() => !!window.__qc_trace_data, null, { timeout: 5000 });
  const t = JSON.parse(await page.evaluate(() => window.__qc_trace_data));
  const idx = Object.fromEntries(t.fields.map((f, i) => [f, i]));
  return { fields: t.fields, rows: t.rows, idx };
}

export async function focusCanvas(page) { await page.evaluate(() => document.querySelector('canvas').focus()); }

// ---- keyboard ----
export async function holdKeys(page, keys, ms) {
  await focusCanvas(page);
  for (const k of keys) await page.keyboard.down(k);
  await sleep(ms);
  for (const k of [...keys].reverse()) await page.keyboard.up(k);
}

// ---- the on-screen stick, by mouse or by touch ----
export async function ring(page) {
  const s = await snap(page); const b = await canvasBox(page);
  const [nx, ny, nr] = s.hud.stick;
  return { x: b.x + nx * b.w, y: b.y + ny * b.h, r: nr * b.w, box: b, s };
}
export class MouseStick {
  constructor(page) { this.page = page; this.down = false; }
  async press() { const r = await ring(this.page); this.c = r; await this.page.mouse.move(r.x, r.y); await this.page.mouse.down(); this.down = true; }
  // aim = a screen direction vector (any length); strength 0..1
  async aim(dx, dy, strength = 1) {
    const l = Math.hypot(dx, dy) || 1;
    await this.page.mouse.move(this.c.x + dx / l * this.c.r * strength, this.c.y + dy / l * this.c.r * strength, { steps: 2 });
  }
  async release() { if (this.down) { await this.page.mouse.up(); this.down = false; } }
}
export class TouchStick {
  constructor(page, cdp) { this.page = page; this.cdp = cdp; this.down = false; }
  async press() { const r = await ring(this.page); this.c = r; await this.cdp.send('Input.dispatchTouchEvent', { type: 'touchStart', touchPoints: [{ x: r.x, y: r.y, id: 1 }] }); this.down = true; }
  async aim(dx, dy, strength = 1) {
    const l = Math.hypot(dx, dy) || 1;
    await this.cdp.send('Input.dispatchTouchEvent', { type: 'touchMove', touchPoints: [{ x: this.c.x + dx / l * this.c.r * strength, y: this.c.y + dy / l * this.c.r * strength, id: 1 }] });
  }
  async release() { if (this.down) { await this.cdp.send('Input.dispatchTouchEvent', { type: 'touchEnd', touchPoints: [] }); this.down = false; } }
}

// world delta -> screen direction, with the camera's own projection (read-only telemetry)
export function toScreenDir(iso, dx, dy) {
  const [ax, ay] = [iso[0], iso[1]];
  return [ax[0] * dx + ay[0] * dy, ax[1] * dx + ay[1] * dy];
}

// Walk the player to a world point with the stick. Bounded: a timeout, and stuck detection that
// gives up (never teleports) after `retries` nudges. Returns {ok, reason, pos, steps}.
export async function walkTo(g, target, { stick = 'mouse', tol = 0.35, timeout = 25000, retries = 3 } = {}) {
  const st = stick === 'touch' ? new TouchStick(g.page, g.cdp) : new MouseStick(g.page);
  await st.press();
  const t0 = Date.now();
  let last = null; let lastMoveAt = Date.now(); let stuck = 0; let steps = 0;
  const area0 = (await snap(g.page)).area;
  try {
    for (;;) {
      const s = await snap(g.page);
      if (s.area !== area0) return { ok: true, changed_area: s.area, pos: s.debug ? s.debug.player.world : s.player, steps };   // crossed into another area (a pad): stop steering toward the old coordinates
      const [px, py] = s.debug ? s.debug.player.world : s.player;
      const dx = target[0] - px; const dy = target[1] - py;
      const dist = Math.hypot(dx, dy);
      if (dist <= tol) return { ok: true, pos: [px, py], steps };
      if (Date.now() - t0 > timeout) return { ok: false, reason: 'timeout', pos: [px, py], steps };
      if (last && Math.hypot(px - last[0], py - last[1]) > 0.04) { lastMoveAt = Date.now(); last = [px, py]; }
      else if (!last) last = [px, py];
      if (Date.now() - lastMoveAt > 1500) {
        stuck++; lastMoveAt = Date.now();
        if (stuck > retries) return { ok: false, reason: 'stuck', pos: [px, py], steps };
        await st.aim(-dy, dx, 1); await sleep(300);        // nudge sideways, then resume
      }
      const [sx, sy] = toScreenDir(s.iso, dx, dy);
      await st.aim(sx, sy, dist < 1 ? 0.55 : 1);
      steps++;
      await sleep(70);
    }
  } finally { await st.release(); }
}

export function pct(a, q) { const s = [...a].sort((x, y) => x - y); return s.length ? s[Math.min(s.length - 1, Math.floor(s.length * q))] : 0; }

// Per-frame movement analysis over a trace slice. The player's position in view space is derived from
// what was actually drawn (foot on screen + the camera offset), not from the simulation.
export function motion(tr, viewW, viewH, speedPxS) {
  const I = tr.idx; const rows = tr.rows;
  const out = { frames: 0, ratios: [], dts: [], stalled: 0, maxStepPx: 0, camSteps: [], lurches: [], footSteps: [] };
  let prev = null;
  for (const r of rows) {
    const origin = [Math.round(viewW / 2 - r[I.cam_x]), Math.round(viewH / 2 - r[I.cam_y])];
    const v = [r[I.foot_sx] - origin[0], r[I.foot_sy] - origin[1]];
    const moving = Math.hypot(r[I.cmd_x], r[I.cmd_y]) > 0.5;
    if (prev && moving && prev.moving && r[I.dt_ms] > 0 && r[I.dt_ms] < 120) {
      const step = Math.hypot(v[0] - prev.v[0], v[1] - prev.v[1]);
      const expected = speedPxS * r[I.dt_ms] / 1000;
      out.frames++; out.ratios.push(step / expected); out.dts.push(r[I.dt_ms]);
      out.maxStepPx = Math.max(out.maxStepPx, step);
      if (step < 0.2 * expected) out.stalled++;
      const c = [r[I.cam_x] - prev.cam[0], r[I.cam_y] - prev.cam[1]]; const cam = Math.hypot(...c); out.camSteps.push(cam);
      // a lurch: 14 px in a frame, and more than she walked in it (its easing gives up to a quarter more after a long frame), or the other way than she
      // walked. A frame of 110 ms (a busy machine) at Move Speed 3.2 is 15 px of plain walking
      if (cam >= 14 && (cam > 1.35 * step || c[0] * (v[0] - prev.v[0]) + c[1] * (v[1] - prev.v[1]) < 0)) out.lurches.push(+cam.toFixed(1));
      out.footSteps.push(Math.hypot(r[I.foot_sx] - prev.foot[0], r[I.foot_sy] - prev.foot[1]));
    }
    prev = { v, moving, cam: [r[I.cam_x], r[I.cam_y]], foot: [r[I.foot_sx], r[I.foot_sy]] };
  }
  return out;
}
