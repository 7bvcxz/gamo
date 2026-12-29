// The Web build starts, is drawn, and is played with a real keyboard and mouse as far as the first corn.
import { open, flush, judge, num } from './lib.mjs';
const [folder, out] = process.argv.slice(2);
const { ok, end } = judge();
const g = await open(folder, { enter: 'click' });      // the mouse on the title's Play, as a player with a mouse comes in
console.log(`started in ${g.started_ms} ms`);
await g.page.screenshot({ path: `${out}/01_start.png` });
let s = await flush(g.page);
ok(s && s.tick > 0 && s.harvested === 0, `a click on the title's Play leads into a new game (tick ${s?.tick})`);
await g.page.mouse.move(640, 360);
await g.page.keyboard.down('KeyW'); await g.page.mouse.down();
let first = null; const seen = [];                       // [seconds, tick, pointer held]: a run that stands still and one that is slow look the same without it
const pitch = async () => num((await flush(g.page)).pitch);
// fifteen seconds of the game's clock are plenty; how long they take on a busy machine says nothing (two software renderers at once: a minute for five).
// A headless browser that has taken the pointer gives few frames, one in three seconds on such a machine: the game's own share of a frame stays the same (measured in Step 12)
for (const from = Date.now(); s.tick < 900 && Date.now() - from < 500000;) { await g.page.waitForTimeout(500); s = await flush(g.page); seen.push([Math.round((Date.now() - from) / 1000), s.tick, await g.page.evaluate(() => document.pointerLockElement !== null)]); if (s.struck_at > 0 && first === null) { first = s.struck_at; await g.page.keyboard.up('KeyW'); } if (s.harvested >= 1) break; }
ok(s.harvested >= 1 && s.corn === s.harvested, `a corn is cut with the mouse button held (tick ${s.tick}, first blow ${first}${s.harvested ? '' : ' ' + JSON.stringify(seen)})`);
ok(await g.page.evaluate(() => document.pointerLockElement !== null), 'the pointer is taken by the first click');
ok(Math.abs(await pitch()) < 0.03, `taking the pointer does not turn the head (pitch ${(await pitch()).toFixed(3)})`);
await g.page.screenshot({ path: `${out}/02_first_corn.png` });
// in a headless browser a taken pointer tells each move as a jump there and one back, so the motion itself is handed to the page here
await g.page.evaluate(() => { for (let i = 0; i < 10; i++) document.querySelector('canvas').dispatchEvent(new PointerEvent('pointermove', { bubbles: true, movementX: 0, movementY: -10 })); });
await g.page.waitForTimeout(900);                       // the save is written before the tick that takes the motion in
ok(Math.abs(await pitch() - 0.22) < 0.01, `and a motion of 100 pixels up turns it by 0.22 (pitch ${(await pitch()).toFixed(3)})`);
await g.page.mouse.up();
const was = s.tick;
await g.page.reload(); await g.page.waitForTimeout(4500);
s = await flush(g.page);
ok(s.harvested >= 1 && s.tick > was, 'after a reload the game goes on from its save');
ok(g.errors.length === 0, `no error in the console ${JSON.stringify(g.errors.slice(0, 3))}`);
await g.close(); end();
