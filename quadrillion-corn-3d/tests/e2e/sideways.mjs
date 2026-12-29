// Step 23 (#256): no game is played upright on a phone. A phone-shaped page that is higher than wide shows the game on its side from the title on, and
// nobody is asked to turn anything. EMULATED: a desktop browser with touch and a software renderer, not a phone; the same on a real one is
// tests/e2e/handset.mjs with the phone held upright.      tests/web.sh sideways
// 1. opened held upright: the title, the three saves and the game on their side, entered by fingers; what the browser says when it is asked to lay
//    the whole glass down. 2. two thumbs on the turned glass. 3. the phone is laid down and stood up again with thumbs down: nothing jumps, nothing is
//    lost, nothing is begun anew. 4. opened lying. 5. glasses of other shapes.
import { open, flush, judge, num, fingers, glassOf } from './lib.mjs';
import fs from 'node:fs';
import path from 'node:path';
const [folder, out] = process.argv.slice(2);
const { ok, end } = judge();
const UP = { width: 390, height: 844 }, LYING = { width: 844, height: 390 };
const g = await open(folder, { size: UP, phone: true, scale: 1, enter: 'none' }); const p = g.page;
const cdp = await g.context.newCDPSession(p);
const send = (type, touchPoints) => cdp.send('Input.dispatchTouchEvent', { type, touchPoints });
const glass = () => p.evaluate(() => window.__glass ?? null);
const saves = () => p.evaluate(() => Object.keys(localStorage).filter((k) => k.includes('quadrillion-corn-3d_') && !k.includes('settings') && !k.endsWith('.before')).sort().join());
const head = async () => { await p.waitForTimeout(250); const s = await flush(p); return [num(s.yaw), num(s.pitch)]; };

// 1. opened held upright
let gl = await glass(), t = await g.title();
ok(gl?.sideways === true && Math.abs(gl.size[0] - glassOf(UP).W) < 2 && Math.abs(gl.size[1] - 720) < 1, `opened held upright (${UP.width} by ${UP.height}): the game is on its side from the first picture, on a glass of ${gl?.size.map(Math.round)}`);
ok(t?.state === 'menu' && t.new_game && t.settings && t.exit && !t.continue && [t.new_game, t.settings, t.exit].every(([x, y]) => x > 0.05 && x < 0.95 && y > 0.05 && y < 0.98), 'the title has New Game, Settings and Exit on that glass');
await p.screenshot({ path: `${out}/01_title_held_upright.png` });
await g.press('tap', t.new_game); t = await g.title();
ok(t.state === 'new' && t.slot1 && t.slot2 && t.slot3 && t.slot1[0] < t.slot2[0] && t.slot2[0] < t.slot3[0] && Math.abs(t.slot1[1] - t.slot3[1]) < 0.01, 'a finger where New Game is seen opens the three saves, side by side');
await p.screenshot({ path: `${out}/02_three_saves_held_upright.png` });
await g.press('tap', t.slot1); await p.waitForTimeout(1200);
let s = await flush(p);
const asked = await p.evaluate(() => ({ said: window.__landscape ?? null, whole: document.fullscreenElement !== null, lies: screen.orientation?.type ?? null, page: [innerWidth, innerHeight] }));
console.log('WEB asked to lay the whole glass down, the browser said:', JSON.stringify(asked));
gl = await glass();
ok(s && s.tick > 0 && s.harvested === 0 && await saves() === 'user://quadrillion-corn-3d_slot1.json', 'a finger where the first save is seen begins a farm in it');
ok(asked.said !== null && gl.sideways === (asked.page[1] > asked.page[0]), `the browser was asked for a lying whole glass by that finger (${asked.said}); the game is on its side exactly while the page is higher than wide`);
if (asked.whole) { await p.evaluate(() => document.exitFullscreen().catch(() => null)); await p.waitForTimeout(500); }
await p.screenshot({ path: `${out}/03_in_the_game_held_upright.png` });

// 2. two thumbs on the turned glass
let G = glassOf(UP); let f = fingers(send, () => G.unit, G.turn);
let strike = [G.W - 130, G.H - 140], stick = [190, G.H - 200];
const a0 = await head();
await f.put(1, ...stick); await f.put(1, stick[0], stick[1] - 90); await f.put(2, ...strike);
for (const from = Date.now(); s.harvested < 1 && s.tick < 1500 && Date.now() - from < 120000;) { await p.waitForTimeout(400); s = await flush(p); }
const a1 = await head();
ok(s.harvested >= 1 && Math.hypot(a1[0] - a0[0], a1[1] - a0[1]) < 0.001, `two thumbs on the turned glass walk to the corn and cut it, and the head has not turned (${s.harvested} plants, tick ${s.tick})`);
await p.screenshot({ path: `${out}/04_two_thumbs_held_upright.png` });

// 3. the phone is laid down with both thumbs down
const before = await flush(p); const kept = await saves();
await p.setViewportSize(LYING); await p.waitForTimeout(1200);
gl = await glass(); const a2 = await head(); let now = await flush(p);
ok(gl.sideways === false && Math.abs(gl.size[0] - glassOf(LYING).W) < 2, 'laid down: nothing is drawn on its side any more, and the glass is as large as it was');
ok(Math.hypot(a2[0] - a1[0], a2[1] - a1[1]) < 0.001, `the head did not jump (${(a2[0] - a1[0]).toFixed(4)}, ${(a2[1] - a1[1]).toFixed(4)})`);
const where = (v) => { const b = Buffer.from(v.pos.bytes, 'base64'); return [b.readFloatLE(4), b.readFloatLE(12)]; };
const turned_at = now; await p.waitForTimeout(900); now = await flush(p);
ok(Math.hypot(where(now)[0] - where(turned_at)[0], where(now)[1] - where(turned_at)[1]) < 0.05 && now.struck_at === turned_at.struck_at && now.harvested === turned_at.harvested, 'the thumbs that were down when it turned hold nothing: the player stands, and nothing strikes');
ok(now.tick > before.tick && now.harvested >= before.harvested && now.guide >= before.guide && await saves() === kept, 'time goes on; nothing is begun anew, and no other save appears');
await p.screenshot({ path: `${out}/05_laid_down.png` });
await f.lift(1); await f.lift(2);
G = glassOf(LYING); f = fingers(send, () => G.unit, G.turn); strike = [G.W - 130, G.H - 140]; stick = [190, G.H - 200];
const y0 = (await head())[0];
await f.put(3, G.W * 0.62, G.H * 0.3); for (let i = 1; i <= 10; i++) await f.put(3, G.W * 0.62 - i * 10, G.H * 0.3); await f.lift(3);
const lying_turn = (await head())[0] - y0;
ok(Math.abs(lying_turn - 0.42) < 0.03, `lying, a finger dragged by 100 turns the head by 0.42 (${lying_turn.toFixed(3)})`);
// and stood up again, with a thumb on the stick
await f.put(4, ...stick); await f.put(4, stick[0], stick[1] - 90); await p.waitForTimeout(300);
const a3 = await head();
await p.setViewportSize(UP); await p.waitForTimeout(1200);
gl = await glass(); const a4 = await head();
ok(gl.sideways === true && Math.hypot(a4[0] - a3[0], a4[1] - a3[1]) < 0.001, 'stood up again: on its side again, once and not twice, and the head did not jump');
await f.lift(4);
G = glassOf(UP); f = fingers(send, () => G.unit, G.turn);
const y1 = (await head())[0];
await f.put(5, G.W * 0.62, G.H * 0.3); for (let i = 1; i <= 10; i++) await f.put(5, G.W * 0.62 - i * 10, G.H * 0.3); await f.lift(5);
const held_turn = (await head())[0] - y1;
ok(Math.abs(held_turn - lying_turn) < 0.01, `held upright, the same drag along the picture turns the head by the same (${held_turn.toFixed(3)})`);
await p.evaluate(() => document.dispatchEvent(new Event('visibilitychange'))); await p.waitForTimeout(200);
const trace = await p.evaluate(() => ({ events: window.__touch_traced ?? null, wrong: (window.__touch_trace ?? []).filter((e) => e.wrong).length }));
console.log('WEB the fingers, traced:', JSON.stringify(trace));
ok(g.errors.length === 0, `no error in the console ${JSON.stringify(g.errors.slice(0, 3))}`);

// 4. opened lying
await p.setViewportSize(LYING); await p.reload(); await p.waitForTimeout(600);
gl = await glass(); t = await g.title();
ok(gl.sideways === false && t.state === 'menu' && t.continue, 'opened lying: nothing is on its side, and the farm that was played can be gone on with');
await p.screenshot({ path: `${out}/06_title_lying.png` });

// 5. glasses of other shapes, held upright
for (const [name, w, h] of [['16:9', 360, 640], ['19.5:9', 390, 844], ['20:9', 360, 800], ['21:9', 360, 840], ['a tablet, 4:3', 768, 1024], ['a fold opened, 6:5', 884, 1060]]) {
  await p.setViewportSize({ width: w, height: h }); await p.reload(); await p.waitForTimeout(700);
  gl = await glass(); t = await g.title();
  const names = ['continue', 'new_game', 'settings', 'exit'];
  const want = glassOf({ width: w, height: h });
  ok(gl.sideways === true && Math.abs(gl.size[0] - want.W) < 2 && Math.abs(gl.size[1] - want.H) < 2 && gl.size[0] > gl.size[1] && names.every((n) => t[n] && t[n][0] > 0.2 && t[n][0] < 0.8 && t[n][1] > 0.3 && t[n][1] < 0.97) && names.every((n, i) => i === 0 || t[n][1] - t[names[i - 1]][1] > 0.09),
    `${name} held upright (${w} by ${h}): on its side on a glass of ${gl.size.map(Math.round).join(' by ')}, the four of the menu on it and apart`);
  await p.screenshot({ path: `${out}/07_title_${w}x${h}.png` });
  await g.press('tap', t.continue); t = await g.title();
  ok(t.state === 'continue' && t.slot1 && t.slot1[0] > 0.02 && t.slot1[0] < 0.5 && t.slot1[1] > 0.2 && t.slot1[1] < 0.9 && t.back, `and the three saves`);
  if (name === '19.5:9' || name.startsWith('a tablet')) await p.screenshot({ path: `${out}/08_saves_${w}x${h}.png` });
}
// 6. in another page's frame, as a site that shows the game inside its own page would have it, held upright. The frame is not given the whole glass:
//    a frame of another site has it only where that site says allow="fullscreen". Here the frame is of this same address, which a browser lets have it,
//    so it is taken away by name (allow="fullscreen 'none'"). The game can not ask the browser to lay anything down, and stays on its side.
const frame_page = path.join(folder, 'zz_frame.html');
fs.writeFileSync(frame_page, '<!doctype html><meta name="viewport" content="width=device-width,initial-scale=1"><style>html,body{margin:0;height:100%;overflow:hidden}iframe{border:0;width:100%;height:100%;display:block}</style><iframe src="index.html" allow="fullscreen \'none\'"></iframe>');
try {
  await p.setViewportSize(UP); await p.goto(g.url.replace('index.html', 'zz_frame.html')); await p.waitForTimeout(900);
  const fr = p.frames().find((x) => x !== p.mainFrame());
  const inside = (what) => fr.evaluate((w) => window[w] ?? null, what);
  gl = await inside('__glass'); t = await inside('__title');
  ok(gl?.sideways === true && t?.state === 'menu' && t.continue, 'in a frame of another page, held upright: the title is on its side there too');
  await p.touchscreen.tap(...g.at(t.continue, true)); await p.waitForTimeout(500); t = await inside('__title');
  await p.touchscreen.tap(...g.at(t.slot1, true)); await p.waitForTimeout(1500);
  const said = await inside('__landscape'); gl = await inside('__glass');
  const ticks = async () => fr.evaluate(() => { document.dispatchEvent(new Event('visibilitychange')); return JSON.parse(localStorage.getItem('user://quadrillion-corn-3d_slot1.json')).rules.tick; });
  const t1 = await ticks(); await p.waitForTimeout(700); const t2 = await ticks();
  console.log('WEB in a frame without the whole glass, the browser said:', said);
  ok(/^refused/.test(said ?? '') && gl.sideways === true && t2 > t1, `the frame may not have the whole glass (${said}): the game goes on, on its side (tick ${t1} -> ${t2})`);
  await p.screenshot({ path: `${out}/09_in_a_frame_held_upright.png` });
} finally { fs.unlinkSync(frame_page); }
// the browser writes its refusal into the console: that one line is what was asked for here
const other = g.errors.filter((e) => !/Permissions policy violation: fullscreen/.test(e));
ok(other.length === 0 && g.errors.length - other.length >= 1, `no error in the console but the browser's own word that the frame may not have the whole glass ${JSON.stringify(other.slice(0, 3))}`);
await g.close(); end();
