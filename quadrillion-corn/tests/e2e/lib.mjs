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
  await watchCopies(page);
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

// --- leaving the page -------------------------------------------------------------------------------------------------
// The engine copies the game's files into IndexedDB some time after the game wrote them, and a page that leaves before that
// has lost them, whatever the game does. On a busy machine that took longer than any fixed wait here, and the suites then read
// an older save as a defect. So a reload waits until the browser holds a save written after `since` (the page's own clock).
export const clock = (page) => page.evaluate(() => Date.now());
/** How long after `since` the GAME wrote the file that the browser now holds (its own time stamp, however late the browser took it), in ms; null when none came. */
export async function browserHasIt(page, since, ms = 30000, file = 'quadrillion_corn_save.json') {
  const written = () => page.evaluate((file) => new Promise((res) => {
    const q = indexedDB.open('/userfs'); q.onerror = () => res(0);
    q.onsuccess = () => { const db = q.result; const st = db.transaction('FILE_DATA').objectStore('FILE_DATA'); const k = st.getAllKeys();
      k.onsuccess = () => { const key = k.result.find((x) => x.endsWith('/' + file)); if (!key) { db.close(); res(0); return; }
        const g = st.get(key); g.onsuccess = () => { db.close(); res(Number(g.result.timestamp)); }; }; };
  }), file);
  for (const t0 = Date.now(); Date.now() - t0 < ms;) { const w = await written(); if (w >= since) return (await copied(page)) ? w - since : null; await sleep(200); }
  return null;
}
// Whether such a copy is under way, seen from outside the game (every transaction of the page is counted): true when there has
// been none for half a second. A reset that takes the files away in the middle of one makes the engine say "Failed to save IDB
// file system" (3 of 3 runs at load 34); play_reset.mjs makes that race on purpose, the other suites wait it out.
export const watchCopies = (page) => page.addInitScript(() => {
  const p = IDBDatabase.prototype; const begin = p.transaction; window.__idb_busy = 0;
  p.transaction = function (...a) { const t = begin.apply(this, a); window.__idb_busy++; const end = () => { window.__idb_busy--; }; t.addEventListener('complete', end); t.addEventListener('abort', end); return t; };
});
export async function copied(page, ms = 30000) {
  let still = 0;
  for (const t0 = Date.now(); Date.now() - t0 < ms && still < 5;) { still = (await page.evaluate(() => window.__idb_busy || 0)) === 0 ? still + 1 : 0; await sleep(100); }
  return still >= 5;
}
// The tab goes to the background, which saves; then the page may be left. A check of its own: the file that the browser holds was written by THAT event,
// within a few frames of it, and not by the autosave that comes within 30 s of anything. Returns the state as it was when the game had just saved.
export const AT_ONCE = 10000;
export async function background(page, results) {
  const n = (await state(page)).save.saves; const t = await clock(page);
  await page.evaluate(() => window.dispatchEvent(new Event('blur')));
  let z = await state(page); for (const t0 = Date.now(); z.save.saves <= n && Date.now() - t0 < AT_ONCE;) { await sleep(50); z = await state(page); }
  const late = await browserHasIt(page, t);
  check(results, z.save.saves > n && late !== null && late < AT_ONCE, 'the tab went to the background: the game saved at once, and the browser holds that save', late === null ? 'no save came' : `written ${late} ms after it, saves ${n} -> ${z.save.saves}`);
  return z;
}
