// Step 26 corrections, review F4 and re-review N2: the browser check on pages that stand for a game. A page "is a game"
// here the way the check judges a Godot export: it fetches a .wasm and a .pck from the served folder and instantiates the
// module, prints Godot's banner, draws a canvas, and keeps changing it — by itself, or after a tap or a key. The check
// must fail a page that errs after its first frame, a canvas painted with no engine, a page that prints the banner with
// no engine (the re-review's B4), a game paused after its first frames whose loop still asks for animation frames (B2),
// one that stops asking (a quit), a still screen that ignores input, a main thread that hangs (B5), and a canvas never
// drawn; a running game passes on desktop and mobile, and so does a still title that answers a key.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import path from 'node:path';
import { tmp } from '../helpers/tmp.mjs';
import { browserCheck, browserGate, phoneOrientation } from '../../src/features/build/browser.mjs';

const OPTS = { settleMs: 4000, drawTimeoutMs: 20000, pokeMs: 2500, callMs: 5000 };
const page = (body) => `<!doctype html><html><body style="margin:0;background:#000"><canvas id="c" width="320" height="180"></canvas><script>${body}</script></body></html>`;
// the engine stood in for: a real (empty) WebAssembly module and a pack, fetched from the served folder, then the banner
const ENGINE = `WebAssembly.instantiateStreaming(fetch('index.wasm')).then(() => fetch('index.pck')).then(() => { console.log('Godot Engine v4.7.stable.test - https://godotengine.org'); start(); });`;
const x = `const x = document.getElementById('c').getContext('2d'); const band = (n) => { for (let i = 0; i < 8; i++) { x.fillStyle = 'hsl(' + ((i * 45 + n) % 360) + ',80%,50%)'; x.fillRect(i * 40, 0, 40, 180); } };`;
// a running game: a frame loop painting eight colour bands that move; window.__paintUntil stops the painting only (the
// loop keeps asking for frames: a paused tree), window.__loopUntil stops the loop (a quit)
const GAME = `${x} let n = 0; window.__paintUntil = Infinity; window.__loopUntil = Infinity;
  function start() { const loop = () => { n++; if (n < window.__paintUntil) band(n); if (n < window.__loopUntil) requestAnimationFrame(loop); }; requestAnimationFrame(loop); } ${ENGINE}`;
async function check(body, opts = {}) {
  const d = tmp('gs-b26-browser-'); fs.writeFileSync(path.join(d, 'index.html'), page(body));
  fs.writeFileSync(path.join(d, 'index.wasm'), Buffer.from([0x00, 0x61, 0x73, 0x6d, 0x01, 0x00, 0x00, 0x00])); fs.writeFileSync(path.join(d, 'index.pck'), 'GDPC');
  return browserCheck(d, d, { ...OPTS, viewports: ['desktop'], ...opts });
}

test('T-B26-BROWSER-RUNS (F4, N2): a running game passes on desktop and mobile, by its canvas, and says what it saw', async () => {
  const r = await check(GAME, { viewports: ['desktop', 'mobile'] });
  assert.equal(r.status, 'passed', JSON.stringify(r.viewports.map((v) => v.reasons)));
  for (const v of r.viewports) { assert.deepEqual([v.engine_started, v.running, v.running_by, v.wasm_instantiated], [true, true, 'canvas', 1]); assert.deepEqual(v.console_errors, []); assert.ok(v.frames_after_draw > 0); }
  assert.equal(r.viewports[1].orientation, 'portrait');
  // a landscape game (Corn): a still "rotate your phone" card when the phone is upright; held the way the game declares, it runs
  const wide = `${x} let n = 0; function start() { const loop = () => { n++; if (innerWidth > innerHeight) band(n); else { x.fillStyle = '#123'; x.fillRect(0, 0, 320, 180); for (let i = 0; i < 6; i++) { x.fillStyle = 'hsl(' + i * 60 + ',70%,50%)'; x.fillRect(100 + i * 20, 60, 20, 60); } } requestAnimationFrame(loop); }; requestAnimationFrame(loop); } ${ENGINE}`;
  const held = await check(wide, { viewports: ['mobile'], orientation: 'landscape' });
  assert.deepEqual([held.status, held.viewports[0].orientation, held.viewports[0].running_by], ['passed', 'landscape', 'canvas'], JSON.stringify(held.viewports[0].reasons));
  assert.equal((await check(wide, { viewports: ['mobile'] })).viewports[0].running, false, 'upright, the card is still');
  assert.deepEqual([phoneOrientation(0), phoneOrientation('4'), phoneOrientation(1), phoneOrientation(null), phoneOrientation(undefined)], ['landscape', 'landscape', 'portrait', 'portrait', 'portrait']);
});

test('T-B26-BROWSER-LATE (F4, V3): a console error and a page error after the first frame fail it', async () => {
  const r = await check(`${GAME} setTimeout(() => console.error('late-error'), 3500);`);
  assert.equal(r.status, 'failed'); assert.ok(r.viewports[0].console_errors.some((e) => e.text.includes('late-error')), JSON.stringify(r.viewports[0]));
  const p = await check(`${GAME} setTimeout(() => { throw new Error('late-throw'); }, 3500);`);
  assert.equal(p.status, 'failed'); assert.ok(p.viewports[0].console_errors.some((e) => e.text.includes('late-throw')));
});

test('T-B26-BROWSER-NOTGAME (F4, V5, V4, N2 B4): a canvas painted with no engine, the banner with no engine, and a canvas never drawn fail it', async () => {
  const painted = await check(`${x} let n = 0; const loop = () => { band(++n); requestAnimationFrame(loop); }; requestAnimationFrame(loop);`);
  assert.equal(painted.status, 'failed'); assert.equal(painted.viewports[0].engine_started, false); assert.match(painted.viewports[0].why, /engine never started \(no "Godot Engine/);
  // the re-review's B4: a page that prints Godot's banner and repaints a canvas, with no engine behind it
  const fake = await check(`${x} console.log('Godot Engine v4.7.stable.official - https://godotengine.org'); let n = 0; const loop = () => { band(++n); requestAnimationFrame(loop); }; requestAnimationFrame(loop);`);
  assert.equal(fake.status, 'failed'); assert.deepEqual([fake.viewports[0].engine_started, fake.viewports[0].running], [false, true]); assert.match(fake.viewports[0].why, /no WebAssembly module was instantiated/);
  const blank = await check(`function start() {} ${ENGINE}`, { drawTimeoutMs: 3000 });
  assert.equal(blank.status, 'failed'); assert.equal(blank.viewports[0].drawn, false);
  const t0 = Date.now(); const quit = await check(`function start() {} ${ENGINE}`, { drawTimeoutMs: 60000, stallMs: 3000 });
  assert.match(quit.viewports[0].why, /stopped before drawing/); assert.ok(Date.now() - t0 < 40000, 'an engine that stopped is not waited for until the draw timeout');
});

test('T-B26-BROWSER-STOPS (F4, V6, N2 B1 B2): a game paused after its first frames — its loop still asking for frames — and one that quits fail it', async () => {
  const paused = await check(GAME.replace('window.__paintUntil = Infinity', 'window.__paintUntil = 10'));
  const v = paused.viewports[0];
  assert.equal(paused.status, 'failed'); assert.deepEqual([v.drawn, v.running, v.changed_late, v.poked?.changed], [true, false, false, false]); assert.match(v.why, /the game stopped/);
  assert.ok(v.frames_after_draw > 20, `the engine's loop kept asking for frames (${v.frames_after_draw}): frames prove nothing`);
  const quit = await check(GAME.replace('window.__loopUntil = Infinity', 'window.__loopUntil = 10'));
  assert.equal(quit.status, 'failed'); assert.equal(quit.viewports[0].running, false); assert.match(quit.viewports[0].why, /stopped/);
  // a game that moves for a second after its first frame and then stops: changes early in the window do not count
  const early = await check(`${x} function start() { const t0 = performance.now(); let n = 0; const loop = () => { n++; if (performance.now() - t0 < 1000) band(n); requestAnimationFrame(loop); }; requestAnimationFrame(loop); } ${ENGINE}`);
  assert.deepEqual([early.status, early.viewports[0].running, early.viewports[0].changed_late], ['failed', false, false]);
});

test('T-B26-BROWSER-INPUT (N2): a still title that answers a key passes by input; a still screen that ignores it fails', async () => {
  const title = `${x} function start() { band(0); let n = 0; window.addEventListener('keydown', (e) => { if (e.key === 'ArrowRight') band(n += 30); }); requestAnimationFrame(function loop() { requestAnimationFrame(loop); }); } ${ENGINE}`;
  const r = await check(title, { viewports: ['desktop', 'mobile'] });
  assert.equal(r.status, 'passed', JSON.stringify(r.viewports.map((v) => v.reasons)));
  for (const v of r.viewports) assert.deepEqual([v.running_by, v.changed_late, v.poked.changed], ['input', false, true]);
  const deaf = await check(`${x} function start() { band(0); requestAnimationFrame(function loop() { requestAnimationFrame(loop); }); } ${ENGINE}`);
  assert.equal(deaf.status, 'failed'); assert.deepEqual([deaf.viewports[0].poked.changed, deaf.viewports[0].running], [false, false]); assert.match(deaf.viewports[0].why, /nor in the 4 s after a tap/);
});

test('T-B26-BROWSER-HANG (N2 B5): a main thread that hangs after the first draw fails the check, which returns', async () => {
  const t0 = Date.now();
  const r = await check(`${GAME} setTimeout(() => { for (;;) {} }, 1500);`, { viewports: ['desktop', 'mobile'], callMs: 3000 });
  assert.equal(r.status, 'failed'); for (const v of r.viewports) assert.match(v.why, /stopped responding: .* did not return in 3000 ms/);
  assert.ok(Date.now() - t0 < 120000, `the check returned (${Date.now() - t0} ms)`);
});

test('T-B26-BROWSER-NOLAUNCH: a Chromium that does not start is no browser check — the served folder\'s server closes and the gate says why (it used to throw, and the server kept the process alive for ever)', async () => {
  const servers = () => process.getActiveResourcesInfo().filter((x) => x === 'TCPServerWrap').length;
  // the test before closes its server as it returns (not awaited): count once that has settled, or it is counted here
  const settle = () => new Promise((ok) => setTimeout(ok, 100));
  await settle(); const before = servers();
  const r = await check(GAME, { executablePath: path.join(tmp('gs-b26-nochrome-'), 'chrome') }).catch((e) => ({ threw: String(e?.message ?? e).split('\n')[0] }));
  await settle();
  assert.equal(r.status, 'unsupported', `browserCheck threw instead: ${r.threw}`);
  assert.match(r.reason, /^Chromium for Studio did not start: /);
  assert.equal(servers(), before, 'the served folder\'s server is closed');
  const g = browserGate(r); assert.equal(g.ok, false); assert.match(g.why, /no browser check: Chromium for Studio did not start/);
});
