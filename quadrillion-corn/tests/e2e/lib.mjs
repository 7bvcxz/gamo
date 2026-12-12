// Browser test helpers for quadrillion-corn. Playwright is not vendored: point
// PLAYWRIGHT_DIR at a folder holding node_modules/playwright (default: the
// popcorn-glory worktree's install on this machine).
//   BASE=http://localhost:PORT/quadrillion-corn/   which build to test
import { createRequire } from 'node:module';
import path from 'node:path';
const dir = process.env.PLAYWRIGHT_DIR || '/home/merti/Workspace/gamo-popcorn/popcorn-glory/tests/e2e';
const require = createRequire(path.join(dir, 'x.js'));
export const { chromium } = require('playwright');

export const BASE = process.env.BASE || 'http://localhost:8861/quadrillion-corn/';
export const STATE = '__qc';
export const sleep = (ms) => new Promise((r) => setTimeout(r, ms));

// Landscape phone profiles. `touch` makes it a touch device (real CDP events).
export const VIEWPORTS = {
  phone_640x360: { w: 640, h: 360 },
  phone_844x390: { w: 844, h: 390 },
  phone_915x412: { w: 915, h: 412 },
  ultrawide_1260x540: { w: 1260, h: 540 },
  tablet_1024x768: { w: 1024, h: 768 },
  desktop_1280x720: { w: 1280, h: 720, touch: false },
};

// The fixture suites use the TEST bridge (state injection), which exists only behind ?qa=fixture.
// Real play (tests/e2e/play.mjs) never adds that flag.
export async function open(browser, { w = 844, h = 390, touch = true, dpr = 2, query = 'qa=fixture&debug=telemetry', auto = false } = {}) {
  const ctx = await browser.newContext({ viewport: { width: w, height: h }, deviceScaleFactor: dpr, hasTouch: touch, isMobile: touch });
  const page = await ctx.newPage();
  const errors = [];
  page.on('pageerror', (e) => errors.push('pageerror: ' + e.message));
  page.on('console', (m) => { if (m.type() === 'error') errors.push('console: ' + m.text()); });
  if (query.includes('qa=fixture') && !auto) await page.addInitScript(() => { window.__qc_dev = JSON.stringify({ auto: false }); });   // quiet world from the first frame
  await page.goto(BASE + (query ? '?' + query : ''));
  await page.waitForFunction((k) => !!window[k], STATE, { timeout: 90000 });
  const cdp = await ctx.newCDPSession(page);
  // fixture suites test other things (art, audio levels, fx, saves): the automatic harvest/pickup (Step 08) is switched off
  // for them unless a suite asks for it (auto: true). Real-play suites never touch this.
  return { ctx, page, cdp, errors };
}

export async function state(page) {
  return JSON.parse(await page.evaluate((k) => window[k], STATE));
}

export async function canvasBox(page) {
  return page.evaluate(() => { const r = document.querySelector('canvas').getBoundingClientRect(); return { x: r.x, y: r.y, w: r.width, h: r.height }; });
}

// normalized (0..1 of the game viewport) -> CSS pixels
export async function px(page, nx, ny) {
  const b = await canvasBox(page);
  return { x: b.x + nx * b.w, y: b.y + ny * b.h };
}

export async function tap(cdp, p, hold = 60) {
  await cdp.send('Input.dispatchTouchEvent', { type: 'touchStart', touchPoints: [{ x: p.x, y: p.y, id: 1 }] });
  await sleep(hold);
  await cdp.send('Input.dispatchTouchEvent', { type: 'touchEnd', touchPoints: [] });
}

export function check(results, ok, what, detail = '') {
  results.push({ ok, what, detail });
  console.log((ok ? 'ok    ' : 'FAIL  ') + what + (detail ? '  ' + detail : ''));
}

export async function dev(page, cmd) {
  await page.evaluate((c) => { window.__qc_dev = JSON.stringify(c); }, cmd);
}
