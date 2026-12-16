// Step 26 corrections, review F4: the browser check on pages that stand for a game. A page "is a game" here the way the
// check judges a Godot export: it prints Godot's banner, draws a canvas, and its main loop keeps asking for animation
// frames. The check must fail a page that errs after its first frame, a canvas painted with no engine, a game that stops,
// and a canvas that never draws (the review's V3, V5, V6, V4); a running page passes on desktop and mobile.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import path from 'node:path';
import { tmp } from '../helpers/tmp.mjs';
import { browserCheck } from '../../src/features/build/browser.mjs';

const OPTS = { settleMs: 6000, minFrames: 15, drawTimeoutMs: 20000 };
const page = (body) => `<!doctype html><html><body style="margin:0;background:#000"><canvas id="c" width="320" height="180"></canvas><script>${body}</script></body></html>`;
// a running "game": the banner, then a frame loop painting eight colour bands that move
const GAME = `console.log('Godot Engine v4.7.stable.test - https://godotengine.org'); const x = document.getElementById('c').getContext('2d'); let n = 0; window.__stopAt = Infinity;
  const loop = () => { n++; for (let i = 0; i < 8; i++) { x.fillStyle = 'hsl(' + ((i * 45 + n) % 360) + ',80%,50%)'; x.fillRect(i * 40, 0, 40, 180); } if (n < window.__stopAt) requestAnimationFrame(loop); }; requestAnimationFrame(loop);`;
async function check(body, opts = {}) {
  const d = tmp('gs-b26-browser-'); fs.writeFileSync(path.join(d, 'index.html'), page(body));
  return browserCheck(d, d, { ...OPTS, viewports: ['desktop'], ...opts });
}

test('T-B26-BROWSER-RUNS (F4): a running page passes on desktop and mobile, and says what it saw', async () => {
  const r = await check(GAME, { viewports: ['desktop', 'mobile'] });
  assert.equal(r.status, 'passed', JSON.stringify(r.viewports.map((v) => v.why)));
  for (const v of r.viewports) { assert.equal(v.engine_started, true); assert.ok(v.frames_after_draw >= OPTS.minFrames, `${v.viewport}: ${v.frames_after_draw}`); assert.deepEqual(v.console_errors, []); }
});

test('T-B26-BROWSER-LATE (F4, V3): a console error and a page error after the first frame fail it', async () => {
  const r = await check(`${GAME} setTimeout(() => console.error('late-error'), 3500);`);
  assert.equal(r.status, 'failed'); assert.ok(r.viewports[0].console_errors.some((e) => e.text.includes('late-error')), JSON.stringify(r.viewports[0]));
  const p = await check(`${GAME} setTimeout(() => { throw new Error('late-throw'); }, 3500);`);
  assert.equal(p.status, 'failed'); assert.ok(p.viewports[0].console_errors.some((e) => e.text.includes('late-throw')));
});

test('T-B26-BROWSER-NOTGAME (F4, V5, V4): a canvas painted with no engine, and one never drawn, fail it', async () => {
  const painted = await check('const x = document.getElementById("c").getContext("2d"); for (let i = 0; i < 8; i++) { x.fillStyle = "hsl(" + i * 45 + ",80%,50%)"; x.fillRect(i * 40, 0, 40, 180); }');
  assert.equal(painted.status, 'failed'); assert.equal(painted.viewports[0].engine_started, false); assert.match(painted.viewports[0].why, /engine never started/);
  const blank = await check('console.log("Godot Engine v4.7.stable.test");', { drawTimeoutMs: 3000 });
  assert.equal(blank.status, 'failed'); assert.equal(blank.viewports[0].drawn, false);
  const t0 = Date.now(); const quit = await check('console.log("Godot Engine v4.7.stable.test");', { drawTimeoutMs: 60000, stallMs: 3000 });
  assert.match(quit.viewports[0].why, /stopped before drawing/); assert.ok(Date.now() - t0 < 40000, 'an engine that stopped is not waited for until the draw timeout');
});

test('T-B26-BROWSER-STOPS (F4, V6): a game that stops after its first frames fails it', async () => {
  const r = await check(GAME.replace('window.__stopAt = Infinity', 'window.__stopAt = 3'));
  assert.equal(r.status, 'failed'); assert.equal(r.viewports[0].running, false); assert.match(r.viewports[0].why, /stopped/);
});
