// A page with the game in it, its errors gathered, and hands for it. Playwright comes from GAMO Studio's own pinned copy.
import http from 'node:http';
import fs from 'node:fs';
import path from 'node:path';
import zlib from 'node:zlib';
const pressed = {};
import { createRequire } from 'node:module';
const here = path.dirname(new URL(import.meta.url).pathname);
const require = createRequire(path.resolve(here, '../../../gamo-studio/package.json'));
const { chromium } = require('playwright');
const TYPES = { '.html': 'text/html', '.js': 'text/javascript', '.wasm': 'application/wasm', '.pck': 'application/octet-stream', '.png': 'image/png' };

/** `enter`: how the title is left, each time the page is loaded: 'tap' (a finger on the first of the menu and then on the save it offers; the default on
 *  a phone), 'key' (Enter twice; the default elsewhere: it takes no pointer, as before there was a title), 'click' (the mouse on the two, which takes the
 *  pointer), or 'none' (stay on the title). The first of the menu is New Game, or Continue where there is a save; the save is the first empty one, or the
 *  one played last. A build under test says where its buttons are (window.__title, in parts of the glass); a release does not, and there the first save's
 *  place is taken from view/title.gd's place(). */
export async function open(folder, { size = { width: 1280, height: 720 }, phone = false, scale = 1, init = null, enter = phone ? 'tap' : 'key', query = '' } = {}) {
  const server = http.createServer((q, a) => {
    const f = path.join(folder, path.normalize(decodeURIComponent(new URL(q.url, 'http://x').pathname)).replace(/\/$/, '/index.html'));
    if (!f.startsWith(folder) || !fs.existsSync(f)) { a.writeHead(404); return a.end(); }
    // a pack goes out as GitHub Pages sends it: kept for ten minutes, and pressed together (content-encoding: gzip), which the browser undoes before
    // the game sees it. A server that sent them plain let 0.1.13 out with themes that could not be worn where it is played (#295)
    if (f.includes('/packs/') && process.env.PLAIN_PACKS !== '1') { const z = (pressed[f] ??= zlib.gzipSync(fs.readFileSync(f), { level: 1 }));
      a.writeHead(200, { 'content-type': 'application/octet-stream', 'cache-control': 'max-age=600', 'content-encoding': 'gzip', 'content-length': z.length }); return a.end(z); }
    a.writeHead(200, { 'content-type': TYPES[path.extname(f)] ?? 'application/octet-stream', ...(f.includes('/packs/') ? { 'cache-control': 'max-age=600', 'content-length': fs.statSync(f).size } : {}) });
    fs.createReadStream(f).pipe(a);
  });
  await new Promise((ok) => server.listen(0, '127.0.0.1', ok));
  // WINDOW=1 (web.sh mouse): a browser with a window. One without draws a frame a second as soon as the pointer is held
  const browser = await chromium.launch(process.env.WINDOW ? { headless: false, args: ['--use-gl=angle', '--use-angle=swiftshader', '--enable-unsafe-swiftshader', '--ignore-gpu-blocklist'] } : {});
  const context = await browser.newContext({ viewport: size, ...(process.env.VIDEO ? { recordVideo: { dir: process.env.VIDEO, size } } : {}), deviceScaleFactor: scale, ...(phone ? { hasTouch: true, isMobile: true, userAgent: 'Mozilla/5.0 (Linux; Android 14; Pixel 8) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/130.0 Mobile Safari/537.36' } : {}) });
  context.setDefaultTimeout(400000);      // the run's own limit is web.sh's: thirty seconds for a picture are too few on a machine that others use
  const page = await context.newPage();
  if (init) await page.addInitScript(init);
  const log = [], errors = [];
  page.on('console', (m) => { log.push(m.text()); if (m.type() === 'error' || /SCRIPT ERROR|^ERROR/.test(m.text())) errors.push(m.text()); });
  page.on('pageerror', (e) => errors.push(String(e)));
  const url = `http://127.0.0.1:${server.address().port}/index.html${query}`;      // query: '?world=regions' is the world that is being built, in a build under test (#257)
  const from = Date.now();
  await page.goto(url);
  // the engine says its name when it runs; the loading screen says nothing
  while (!log.some((l) => /Godot Engine v/.test(l))) { if (Date.now() - from > 60000 || errors.some((e) => /missing|WebGL2/.test(e))) throw new Error('the engine did not start: ' + errors.join(' | ')); await page.waitForTimeout(100); }
  await page.waitForTimeout(1500);
  // the title: left by a real input, now and after every load of the page
  const banners = () => log.filter((l) => /Godot Engine v/.test(l)).length;
  const title = () => page.evaluate(() => window.__title ?? null);
  // A phone held upright shows the game on its side (#256): a place of the picture, in parts of it, is then at (1 - y, x) of the page. A build under test
  // says how its glass lies (window.__glass); a release does not, and there a page of fingers that is higher than wide is taken to be on its side
  const sideways = () => page.evaluate(() => window.__glass ? window.__glass.sideways : (navigator.maxTouchPoints > 0 && matchMedia('(pointer: coarse)').matches && innerHeight > innerWidth));
  const at = ([x, y], turned = false) => { const v = page.viewportSize(); return turned ? [v.width * (1 - y), v.height * x] : [v.width * x, v.height * y]; };
  const press = async (how, where) => { const p = at(where, await sideways()); if (how === 'tap') await page.touchscreen.tap(...p); else await page.mouse.click(...p); await page.waitForTimeout(450); };
  const leave = async (how = enter) => { if (how === 'none') return; await page.waitForTimeout(600);
    if (how === 'key') { await page.keyboard.press('Enter'); await page.waitForTimeout(450); await page.keyboard.press('Enter'); await page.waitForTimeout(500); return; }
    let t = await title(); await press(how, t?.continue ?? t?.new_game ?? [0.5, 0.5]);
    t = await title(); const v = page.viewportSize(); const n = !t ? 1 : t.state === 'continue' ? t.recent : t.slots.indexOf('empty') + 1;
    await press(how, t?.[`slot${n}`] ?? (v.height > v.width && !(await sideways()) ? [0.5, 0.36] : [0.2, 0.56])); await page.waitForTimeout(100); };
  for (const name of ['reload', 'goto']) { const plain = page[name].bind(page); page[name] = async (...a) => { const had = banners(); const r = await plain(...a); for (const t = Date.now(); banners() === had && Date.now() - t < 60000;) await page.waitForTimeout(100); await page.waitForTimeout(900); await leave(); return r; }; }
  await leave();
  return { leave, title, press, at, sideways, page, context, browser, server, log, errors, url, started_ms: Date.now() - from, close: async () => { await browser.close(); server.close(); } };
}
/** Fingers on the glass, through the browser's own touch input (the debugger's Input.dispatchTouchEvent). `send(type, points)` hands it on, `unit()`
 *  tells the CSS pixels for one unit of the game's canvas. put(id, x, y) lands or moves one finger, all([[id, x, y], …]) moves several in one event.
 *  One of several fingers leaves by a touchEnd that names it (lessons/testing.md 2026-12-12). Leaving it out of a touchMove does NOT lift it: until
 *  Step 14 the tests here did that, and their "lifted" fingers stayed down in the game. */
export function fingers(send, unit, turn = 0) {
  const down = new Map();
  // turn: how high the glass is, in its units, where a phone held upright shows the game on its side (glassOf): a place of the picture is then at (turn - y, x) of the page
  const high = () => (typeof turn === 'function' ? turn() : turn);      // a phone may be turned while a test runs: then it is asked each time
  const points = (of = [...down]) => of.map(([id, [x, y]]) => (high() ? { id, x: (high() - y) * unit(), y: x * unit() } : { id, x: x * unit(), y: y * unit() }));
  const put = async (id, x, y) => { const had = down.has(id); down.set(id, [x, y]); await send(had ? 'touchMove' : 'touchStart', points()); };
  const all = async (moves) => { for (const [id, x, y] of moves) down.set(id, [x, y]); await send('touchMove', points()); };
  const lift = async (id) => { const at = down.get(id); if (!at) return; down.delete(id); await send('touchEnd', points([[id, at]])); };
  return { put, all, lift, down };
}
/** The glass of a phone-shaped page in the game's own units: at least 1280 by 720, and more along the side that is left over (a phone is longer, a tablet
 *  higher). Held upright (higher than wide) the game is on its side (#256), and the glass is the lying one's: W along the page's long side. `turn` goes to fingers(). */
export function glassOf(size) { const held = size.height > size.width, long = Math.max(size.width, size.height), short = Math.min(size.width, size.height), unit = Math.min(long / 1280, short / 720);
  return { held, unit, W: long / unit, H: short / unit, turn: held ? short / unit : 0 }; }
export const slot = (n, qa = false) => `user://quadrillion-corn-3d_${qa ? 'qa' : 'slot'}${n}.json`;
export const OLD_KEY = 'user://quadrillion-corn-3d_save.json';      // the one save of 0.1.0–0.1.8
export const KEY = slot(1);      // the save a test plays in, unless it says another
/** The save the game keeps in the browser, as it is read back by the game. */
export async function saved(page) {
  return page.evaluate((key) => { const t = localStorage.getItem(key); return t ? JSON.parse(t).rules : null; }, KEY);
}
/** A number of the save: JSON's own, or the engine's bytes (a kind, then four or eight bytes). */
export function num(v) { if (typeof v === 'number') return v; const b = Buffer.from(v.bytes, 'base64'); return b.length >= 12 ? b.readDoubleLE(4) : b.readFloatLE(4); }
/** The other way: a number with a fraction, as a save has it. A bare one in the file is read as a whole number (0.8 as 0): src/save.gd, exact(). */
export function real(v) { const b = Buffer.alloc(12); b.writeUInt32LE(0x10003, 0); b.writeDoubleLE(v, 4); return { is: 'fixture', bytes: b.toString('base64') }; }
/** Make the game write its save now: it does so when the page is hidden or left. */
export async function flush(page) { await page.evaluate(() => document.dispatchEvent(new Event('visibilitychange'))); await page.waitForTimeout(250); return saved(page); }
export function judge() { let bad = 0; const ok = (c, w) => { if (!c) bad++; console.log(`${c ? 'ok' : 'FAIL'} ${w}`); }; return { ok, end: () => { console.log(bad ? `web FAILED ${bad}` : 'web OK'); process.exitCode = bad ? 1 : 0; } }; }
/** Put into a page before the game: it listens to what goes to the speakers. __read() tells [rms, peak, rms of the right side alone, seconds] (the first two of the left) since the last time, for each context; __begun counts the sounds that began. */
export const TAP = () => {
  const code = `registerProcessor('meter', class extends AudioWorkletProcessor { constructor() { super(); this.zero(); this.port.onmessage = () => { this.port.postMessage([Math.sqrt(this.sum / Math.max(1, this.n)), this.top, Math.sqrt(this.right / Math.max(1, this.n)), this.n / sampleRate]); this.zero(); }; }
    zero() { this.sum = 0; this.right = 0; this.n = 0; this.top = 0; }
    process(i) { const c = i[0]?.[0]; if (c) for (const v of c) { this.sum += v * v; this.n++; const a = Math.abs(v); if (a > this.top) this.top = a; } for (const v of i[0]?.[1] ?? c ?? []) this.right += v * v; return true; } });`;
  const begin = AudioBufferSourceNode.prototype.start; window.__begun = 0;      // each beginning of a sound copies all of it: one that begins anew in every tick eats a phone
  AudioBufferSourceNode.prototype.start = function (...a) { window.__begun++; return begin.apply(this, a); };
  const real = AudioNode.prototype.connect; window.__meters = [];
  AudioNode.prototype.connect = function (to, ...more) {
    if (!(to instanceof AudioDestinationNode)) return real.call(this, to, ...more);
    const c = this.context;
    if (!c.__tap) { c.__tap = c.createGain(); real.call(c.__tap, to); c.audioWorklet.addModule(URL.createObjectURL(new Blob([code], { type: 'text/javascript' }))).then(() => { const m = new AudioWorkletNode(c, 'meter'); real.call(c.__tap, m); window.__meters.push(m); }); }
    return real.call(this, c.__tap);
  };
  window.__read = () => Promise.all(window.__meters.map((m) => new Promise((r) => { m.port.onmessage = (e) => r(e.data); m.port.postMessage(0); })));
};
/** Put into a page before it loads: all that it sends to the speakers is written down as it is (TAP only measures it). window.__take() gives what came since the last time. */
export const TAPE = () => {
  const code = `registerProcessor('tape', class extends AudioWorkletProcessor { constructor() { super(); this.b = new Float32Array(4096); this.n = 0; }
    process(i) { const c = i[0]; for (let k = 0; k < 128; k++) { this.b[this.n++] = c?.[0] ? (c[0][k] + (c[1] ?? c[0])[k]) / 2 : 0; if (this.n === 4096) { this.port.postMessage(this.b); this.b = new Float32Array(4096); this.n = 0; } } return true; } });`;
  const real = AudioNode.prototype.connect; window.__tape = []; window.__rate = 0;
  AudioNode.prototype.connect = function (to, ...more) {
    if (!(to instanceof AudioDestinationNode)) return real.call(this, to, ...more);
    const c = this.context;
    if (!c.__tap) { c.__tap = c.createGain(); window.__rate = c.sampleRate; window.__audio = c; real.call(c.__tap, to);
      c.audioWorklet.addModule(URL.createObjectURL(new Blob([code], { type: 'text/javascript' }))).then(() => { const m = new AudioWorkletNode(c, 'tape'); real.call(c.__tap, m); m.port.onmessage = (e) => window.__tape.push(e.data); }); }
    return real.call(this, c.__tap);
  };
  // what the page has recorded since the last time, as sixteen-bit numbers in base64
  window.__take = () => { const all = window.__tape; window.__tape = []; const n = all.reduce((a, b) => a + b.length, 0), s = new Int16Array(n); let at = 0;
    for (const b of all) for (const v of b) s[at++] = Math.max(-32768, Math.min(32767, Math.round(v * 32767))); const u = new Uint8Array(s.buffer); let t = ''; for (let i = 0; i < u.length; i += 32768) t += String.fromCharCode(...u.subarray(i, i + 32768)); return btoa(t); };
};
/** Of a recording: how loud, and how often it stopped for five milliseconds or more in the middle. */
export const listened = (x, rate) => { let top = 0, sum = 0; for (const v of x) { const a = Math.abs(v) / 32767; top = Math.max(top, a); sum += a * a; }
  // a hole: five milliseconds or more of nothing at all, with sound before and after it
  let run = 0, holes = 0, longest = 0, had = false; for (const v of x) { if (v === 0) run++; else { if (had && run > rate * 0.005) { holes++; longest = Math.max(longest, run / rate); } run = 0; had = true; } }
  return { s: +(x.length / rate).toFixed(2), peak: +top.toFixed(3), rms: +Math.sqrt(sum / Math.max(1, x.length)).toFixed(4), holes, longest_ms: Math.round(longest * 1000) }; };
