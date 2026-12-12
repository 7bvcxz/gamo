// World feedback in a real browser: a swing, a hit (the plant sways and is not drawn twice),
// a drop (bounce), a pickup (flight + "+N"), the key (pop -> hover -> absorb) and the gate pulse.
// Judged on pixels around the player and on the effect counters; frames are saved as a strip
// at native gameplay zoom so alignment can be inspected by eye.
//   BASE=http://localhost:8861/quadrillion-corn/ node tests/e2e/fx.mjs [evidenceDir]
import { chromium, open, state, sleep, canvasBox, check, dev, BASE } from './lib.mjs';
import fs from 'node:fs';

const out = process.argv[2] || '';
if (out) fs.mkdirSync(out, { recursive: true });
const results = [];
const browser = await chromium.launch();
const { ctx, page, errors } = await open(browser, { w: 844, h: 390 });
let n = 0;
const send = (cmd) => dev(page, { ...cmd, n: ++n });
await send({ area: 'test_plot', pos: [72, 24], move: null });
await sleep(1500);

async function grab(w, h, offy = -50) {
  const s = await state(page);
  const b = await canvasBox(page);
  const k = b.w / 960 / (s.viewport[0] / 960);   // css px per game px
  const cx = b.x + s.player_screen[0] * (b.w / s.viewport[0]);
  const cy = b.y + s.player_screen[1] * (b.h / s.viewport[1]);
  const clip = { x: Math.max(0, cx - w / 2), y: Math.max(0, cy + offy - h / 2), width: w, height: h };
  return { buf: await page.screenshot({ clip, type: 'jpeg', quality: 80 }), clip, s };
}
async function pixels(clip, pred) {
  return page.evaluate(({ clip, predSrc }) => {
    const c = document.querySelector('canvas'); const r = c.getBoundingClientRect(); const sx = c.width / r.width;
    const t = document.createElement('canvas'); t.width = Math.round(clip.width * sx); t.height = Math.round(clip.height * sx);
    const g = t.getContext('2d', { willReadFrequently: true });
    g.drawImage(c, (clip.x - r.x) * sx, (clip.y - r.y) * sx, t.width, t.height, 0, 0, t.width, t.height);
    const d = g.getImageData(0, 0, t.width, t.height).data; const f = new Function('r', 'g', 'b', 'return ' + predSrc);
    let n = 0; for (let i = 0; i < d.length; i += 4) if (f(d[i], d[i + 1], d[i + 2])) n++;
    return n / (d.length / 4);
  }, { clip, predSrc: pred });
}

// --- swing -----------------------------------------------------------------------------
const frames = [];
const base = await grab(220, 220);
await send({ events: [{ t: 'swing', at_player: true }] });
for (let i = 0; i < 6; i++) { await sleep(30); frames.push(await grab(220, 220)); }   // the reach pose lasts 0.45 s: sample it quickly
const bufs = frames.map((f) => f.buf.toString('base64'));
check(results, new Set(bufs).size >= 3, 'a swing (the bare-hand reach pose) animates: the player crop differs across the swing frames');
if (out) {
  frames.forEach((f, i) => fs.writeFileSync(`${out}/swing-${i}.jpg`, f.buf));
  fs.writeFileSync(`${out}/swing-base.jpg`, base.buf);
}
await sleep(500);

// --- hit: the plant sways ----------------------------------------------------------------
await send({ events: [{ t: 'hit', near: true }] });
await sleep(260);   // the page publishes its state every 100 ms; the sway lasts 550 ms
let s = await state(page);
check(results, s.fx.alive >= 1 && s.fx.suppressed === 1, 'a hit starts a wobble and hides the plant\'s static copy (never drawn twice)', `${s.fx.alive} alive, ${s.fx.suppressed} suppressed`);
await sleep(900);
s = await state(page);
check(results, s.fx.alive === 0 && s.fx.suppressed === 0, 'the wobble ends and the plant is drawn normally again');

// --- drop (bounce) -> pickup (flight, popup) -----------------------------------------------
await send({ events: [{ t: 'drop', near: true }] });
await sleep(260);
s = await state(page);
check(results, s.fx.alive >= 1, 'a drop bounces');
await sleep(700);
await send({ events: [{ t: 'pickup', at_player: true, n: 1 }, { t: 'pickup', at_player: true, n: 1 }, { t: 'pickup', at_player: true, n: 1 }] });
await sleep(260);
const pu = await grab(240, 120, -75);
s = pu.s;
check(results, s.fx.stats.merged >= 2, 'three pickups at once are merged into one "+3" popup', `merged ${s.fx.stats.merged}`);
const cream = await pixels(pu.clip, 'r > 240 && g > 225 && b > 170 && b < 215');
check(results, cream > 0.0004, 'the +N popup is drawn above the player (cream text pixels)', `${(cream * 100).toFixed(2)}% of the crop`);
if (out) fs.writeFileSync(`${out}/popup.jpg`, pu.buf);
await sleep(1100);
s = await state(page);
check(results, s.fx.alive === 0, 'the popup and the flight are gone after their lifetime');

// --- key: pop -> hover -> absorb --------------------------------------------------------------
await send({ events: [{ t: 'key', at_player: true }] });
await sleep(450);
const hover = await grab(240, 200, -90);
const gold = await pixels(hover.clip, 'r > 235 && g > 190 && g < 230 && b < 110');
check(results, hover.s.fx.alive >= 1 && gold > 0.0005, 'the key hovers over the head (gold pixels)', `${(gold * 100).toFixed(2)}%`);
if (out) fs.writeFileSync(`${out}/key-hover.jpg`, hover.buf);
await sleep(900);
s = await state(page);
check(results, s.fx.alive === 0, 'and is absorbed (nothing left)');
// --- gate ---------------------------------------------------------------------------------------
await send({ events: [{ t: 'gate_open', at_player: true }] });
await sleep(200);
s = await state(page);
check(results, s.fx.alive === 1, 'the gate pulses');
await sleep(800);

// --- budgets under a burst ---------------------------------------------------------------------------
await send({ stress: 500 });
let peakAlive = 0; let last = null;
for (let i = 0; i < 6; i++) { await sleep(120); last = await state(page); peakAlive = Math.max(peakAlive, last.fx.alive); }
s = last;
check(results, peakAlive > 20 && peakAlive <= 10 + 24 + 24 + 8 + 4, 'a burst of 500 events starts many effects and keeps them within the budgets', `peak ${peakAlive} alive; ${s.fx.stats.dropped} dropped, ${s.fx.stats.merged} merged`);
await sleep(4000);
s = await state(page);
check(results, s.fx.alive === 0 && s.fx.suppressed === 0, 'and everything is gone a few seconds later (no queue left behind)');
check(results, errors.length === 0, 'no console errors', errors.join(' | '));
await browser.close();
const bad = results.filter((r) => !r.ok).length;
console.log(`\n${results.length - bad}/${results.length} passed  (${BASE})`);
process.exit(bad ? 1 : 0);
