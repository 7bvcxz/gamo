// A page with the game in it, its errors gathered, and hands for it. Playwright comes from GAMO Studio's own pinned copy.
import http from 'node:http';
import fs from 'node:fs';
import path from 'node:path';
import { createRequire } from 'node:module';
const here = path.dirname(new URL(import.meta.url).pathname);
const require = createRequire(path.resolve(here, '../../../gamo-studio/package.json'));
const { chromium } = require('playwright');
const TYPES = { '.html': 'text/html', '.js': 'text/javascript', '.wasm': 'application/wasm', '.pck': 'application/octet-stream', '.png': 'image/png' };

export async function open(folder, { size = { width: 1280, height: 720 }, phone = false, scale = 1, init = null } = {}) {
  const server = http.createServer((q, a) => {
    const f = path.join(folder, path.normalize(decodeURIComponent(new URL(q.url, 'http://x').pathname)).replace(/\/$/, '/index.html'));
    if (!f.startsWith(folder) || !fs.existsSync(f)) { a.writeHead(404); return a.end(); }
    a.writeHead(200, { 'content-type': TYPES[path.extname(f)] ?? 'application/octet-stream' }); fs.createReadStream(f).pipe(a);
  });
  await new Promise((ok) => server.listen(0, '127.0.0.1', ok));
  const browser = await chromium.launch();
  const context = await browser.newContext({ viewport: size, deviceScaleFactor: scale, ...(phone ? { hasTouch: true, isMobile: true, userAgent: 'Mozilla/5.0 (Linux; Android 14; Pixel 8) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/130.0 Mobile Safari/537.36' } : {}) });
  const page = await context.newPage();
  if (init) await page.addInitScript(init);
  const log = [], errors = [];
  page.on('console', (m) => { log.push(m.text()); if (m.type() === 'error' || /SCRIPT ERROR|^ERROR/.test(m.text())) errors.push(m.text()); });
  page.on('pageerror', (e) => errors.push(String(e)));
  const url = `http://127.0.0.1:${server.address().port}/index.html`;
  const from = Date.now();
  await page.goto(url);
  // the engine says its name when it runs; the loading screen says nothing
  while (!log.some((l) => /Godot Engine v/.test(l))) { if (Date.now() - from > 60000 || errors.some((e) => /missing|WebGL2/.test(e))) throw new Error('the engine did not start: ' + errors.join(' | ')); await page.waitForTimeout(100); }
  await page.waitForTimeout(1500);
  return { page, context, browser, server, log, errors, url, started_ms: Date.now() - from, close: async () => { await browser.close(); server.close(); } };
}
export const KEY = 'user://quadrillion-corn-3d_save.json';
/** The save the game keeps in the browser, as it is read back by the game. */
export async function saved(page) {
  return page.evaluate((key) => { const t = localStorage.getItem(key); return t ? JSON.parse(t).rules : null; }, KEY);
}
/** A number of the save: JSON's own, or the engine's bytes (a kind, then four or eight bytes). */
export function num(v) { if (typeof v === 'number') return v; const b = Buffer.from(v.bytes, 'base64'); return b.length >= 12 ? b.readDoubleLE(4) : b.readFloatLE(4); }
/** Make the game write its save now: it does so when the page is hidden or left. */
export async function flush(page) { await page.evaluate(() => document.dispatchEvent(new Event('visibilitychange'))); await page.waitForTimeout(250); return saved(page); }
export function judge() { let bad = 0; const ok = (c, w) => { if (!c) bad++; console.log(`${c ? 'ok' : 'FAIL'} ${w}`); }; return { ok, end: () => { console.log(bad ? `web FAILED ${bad}` : 'web OK'); process.exitCode = bad ? 1 : 0; } }; }
