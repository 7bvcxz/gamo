// The Web build starts, is drawn, and is played with a real keyboard and mouse as far as the first corn.
import { open, flush, judge, num } from './lib.mjs';
const [folder, out] = process.argv.slice(2);
const { ok, end } = judge();
const g = await open(folder);
console.log(`started in ${g.started_ms} ms`);
await g.page.screenshot({ path: `${out}/01_start.png` });
let s = await flush(g.page);
ok(s && s.tick > 0 && s.harvested === 0, `a new game runs (tick ${s?.tick})`);
await g.page.mouse.move(640, 360);
await g.page.keyboard.down('KeyW'); await g.page.mouse.down();
let first = null;
const pitch = async () => num((await flush(g.page)).pitch);
for (const from = Date.now(); Date.now() - from < 60000;) { await g.page.waitForTimeout(500); s = await flush(g.page); if (s.struck_at > 0 && first === null) { first = s.struck_at; await g.page.keyboard.up('KeyW'); } if (s.harvested >= 1) break; }
ok(s.harvested >= 1 && s.corn === s.harvested, `a corn is cut with the mouse button held (tick ${s.tick}, first blow ${first})`);
ok(await g.page.evaluate(() => document.pointerLockElement !== null), 'the pointer is taken by the first click');
ok(Math.abs(await pitch()) < 0.03, `taking the pointer does not turn the head (pitch ${(await pitch()).toFixed(3)})`);
await g.page.screenshot({ path: `${out}/02_first_corn.png` });
await g.page.mouse.move(700, 330, { steps: 6 });
ok(Math.abs(await pitch()) > 0.02, `and the mouse turns it (pitch ${(await pitch()).toFixed(3)})`);
await g.page.mouse.up();
const was = s.tick;
await g.page.reload(); await g.page.waitForTimeout(4500);
s = await flush(g.page);
ok(s.harvested >= 1 && s.tick > was, 'after a reload the game goes on from its save');
ok(g.errors.length === 0, `no error in the console ${JSON.stringify(g.errors.slice(0, 3))}`);
await g.close(); end();
