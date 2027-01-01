// The Web build starts, is drawn, and is played with a real mouse and a real keyboard as far as the first corn.
// A headless browser that holds the pointer draws one frame a second and grows fast, with any page at all (a bare canvas: 70 MB a second; this game:
// a gigabyte; lessons/testing.md 2026-12-29). So the mouse's part is a moment (in by two clicks, the pointer is taken, the head stands) and the pointer
// is given back; the rest is played with the keys.
import { open, flush, judge, num } from './lib.mjs';
const [folder, out] = process.argv.slice(2);
const { ok, end } = judge();
const g = await open(folder, { enter: 'none', init: `{ const ask = HTMLCanvasElement.prototype.requestPointerLock;
  HTMLCanvasElement.prototype.requestPointerLock = function (...a) { (window.__asks ??= []).push(!!window.__title); (window.__how ??= []).push({ after_press: Math.round(performance.now() - window.__pressed), pressed_still: navigator.userActivation.isActive, focus: document.hasFocus() }); return ask.apply(this, a); };
  addEventListener('mousedown', () => { window.__pressed = performance.now(); }, true);      // when it is not taken, the run says how it was asked for and whether the browser refused
  document.addEventListener('pointerlockerror', () => { window.__refused = Math.round(performance.now() - window.__pressed); });
  // the page itself gives it back the moment it has it: a question from outside comes late on a busy machine, and the browser grows all the while
  document.addEventListener('pointerlockchange', () => { if (document.pointerLockElement) { window.__taken = true; document.exitPointerLock(); } }); }` });
console.log(`started in ${g.started_ms} ms`);
await g.page.screenshot({ path: `${out}/00_title.png` });
await g.leave('click');      // the mouse on the title's New Game and on the first save, as a player with a mouse comes in
let s = await flush(g.page);
const asked_at = Date.now();
const taken = await g.page.waitForFunction(() => window.__taken === true, null, { timeout: 90000 }).then(() => true, () => false);      // (beside two other browsers that draw without a graphics card this one answers after half a minute: #291)
const answered = Date.now() - asked_at;      // and given back at once: see above
ok(s && s.tick > 0 && s.harvested === 0, `clicks on the title's New Game and on the first save lead into a new game (tick ${s?.tick})`);
ok(taken, `the pointer is taken by the click that chose the save (the browser gave it ${answered} ms after it was looked for)${taken ? '' : ' ' + JSON.stringify(await g.page.evaluate(() => ({ how: window.__how, refused_after_ms: window.__refused ?? null, has_it: !!document.pointerLockElement, focus: document.hasFocus() })))}`);
const asks = await g.page.evaluate(() => window.__asks);
ok(asks?.length === 1 && (asks[0] === true || process.env.RELEASE === '1'),      // (the build players get does not say whether its title is up: there only that it is asked for once)
   `and it is asked for once, before the farm is made: a browser forgets a click after five seconds, and a slow machine makes a farm for longer (${JSON.stringify(asks)})`);
ok(Math.abs(num(s.pitch)) < 0.03 && Math.abs(num(s.yaw)) < 0.03, `taking the pointer does not turn the head (pitch ${num(s.pitch).toFixed(3)}, yaw ${num(s.yaw).toFixed(3)})`);
// that a mouse's motion turns the head and that its button strikes is played where a pointer can be held: tests/play.sh first_sale and feel, on Linux
await g.page.waitForTimeout(600);
ok(await g.page.evaluate(() => document.pointerLockElement === null), 'the pointer is free again');
await g.page.screenshot({ path: `${out}/01_start.png` });
// the same farm again, by the keys: Continue, the save that was played
await g.page.reload(); await g.leave('key'); s = await flush(g.page);
ok(s.tick > 0 && s.harvested === 0 && await g.page.evaluate(() => document.pointerLockElement === null), 'loaded again and gone on with by the keys (Continue, the save that was played): no pointer is taken');
await g.page.keyboard.down('KeyW'); await g.page.keyboard.down('KeyF');
let first = null; const seen = [];                       // [seconds, tick]: a run that stands still and one that is slow look the same without it
for (const from = Date.now(), t = s.tick; s.harvested < 1 && s.tick - t < 900 && Date.now() - from < 300000;) { await g.page.waitForTimeout(500); s = await flush(g.page); seen.push([Math.round((Date.now() - from) / 1000), s.tick]); if (first === null && s.harvested >= 1) first = s.tick; }
await g.page.keyboard.up('KeyW'); await g.page.keyboard.up('KeyF'); s = await flush(g.page);
ok(s.harvested >= 1 && s.corn === s.harvested, `a corn is cut with the keys (tick ${s.tick}${s.harvested ? '' : ' ' + JSON.stringify(seen.slice(-6))})`);
await g.page.screenshot({ path: `${out}/02_first_corn.png` });
const was = s.tick;
await g.page.reload(); await g.leave('key');
s = await flush(g.page);
ok(s.harvested >= 1 && s.tick > was, 'after a reload the game goes on from its save');
ok(g.errors.length === 0, `no error in the console ${JSON.stringify(g.errors.slice(0, 3))}`);
await g.close(); end();
