// The Web build in a browser's window, played with a mouse that the game holds (web.sh makes the window: a browser without one all but stops when the
// pointer is taken, see smoke.mjs): in by two clicks, turning, W and the button until corn falls, out of the pointer and back in by the big button.
import { open, flush, judge, num } from './lib.mjs';
const [folder, out] = process.argv.slice(2); const { ok, end } = judge();
const g = await open(folder, { size: { width: 960, height: 540 }, enter: 'none' }); const p = g.page;
const fps = (s) => p.evaluate((s) => new Promise((d) => { let n = 0; const t = performance.now(); const f = () => { n++; performance.now() - t < s * 1000 ? requestAnimationFrame(f) : d(+(n * 1000 / (performance.now() - t)).toFixed(1)); }; requestAnimationFrame(f); }), s);
const held = () => p.evaluate(() => document.pointerLockElement !== null);
console.log('title fps', await fps(2)); await g.leave('click'); await p.waitForTimeout(800);
let s = await flush(p); ok(await held(), 'the click that chose the save takes the pointer'); console.log('held, fps', await fps(3));
ok(Math.abs(num(s.pitch)) < 0.03 && Math.abs(num(s.yaw)) < 0.03, `and the head stands still (yaw ${num(s.yaw).toFixed(3)}, pitch ${num(s.pitch).toFixed(3)})`);
let x = 480, y = 270; await p.mouse.move(x, y); await p.waitForTimeout(200); s = await flush(p); const yaw = num(s.yaw), pitch = num(s.pitch);
const turns = []; for (let i = 0; i < 30; i++) { x += 6; await p.mouse.move(x, y); await p.waitForTimeout(16); if (i % 6 === 5) turns.push(+(num((await flush(p)).yaw)).toFixed(3)); }
s = await flush(p); console.log('yaw', yaw, turns, num(s.yaw)); ok(num(s.yaw) < yaw - 0.1 && Math.abs(num(s.pitch) - pitch) < 0.02, `moved to the right the head turns to the right and does not nod (${yaw.toFixed(3)} to ${num(s.yaw).toFixed(3)})`);
for (let i = 0; i < 30; i++) { x -= 6; await p.mouse.move(x, y); await p.waitForTimeout(16); } s = await flush(p); ok(Math.abs(num(s.yaw) - yaw) < 0.03, `and back by as much (${num(s.yaw).toFixed(3)})`);
// back to where the corn is: the head is turned until it looks straight ahead, as a player does it, by looking
for (let i = 0; i < 60 && Math.abs(num(s.yaw)) > 0.03; i++) { x += Math.sign(num(s.yaw)) * Math.min(12, Math.ceil(Math.abs(num(s.yaw)) / 0.0022 / 2)); await p.mouse.move(x, y); await p.waitForTimeout(120); s = await flush(p); }
ok(Math.abs(num(s.yaw)) < 0.05, `the mouse turns the head to the corn (${num(s.yaw).toFixed(3)})`);
await p.keyboard.down('KeyW'); await p.mouse.down(); for (const t = Date.now(); Date.now() - t < 40000 && s.harvested < 3;) { await p.waitForTimeout(400); s = await flush(p); } await p.mouse.up(); await p.keyboard.up('KeyW');
ok(s.harvested >= 3, `with W and the button held corn falls (${s.harvested})`); await p.screenshot({ path: `${out}/mouse_1.png` });
ok(await held(), 'the pointer is still held'); console.log('held, fps', await fps(3));
await p.evaluate(() => document.exitPointerLock());      /* what a browser does with a real Escape: it keeps the key for itself, and the page only hears that the pointer is gone */ await p.waitForTimeout(900); const t1 = (await flush(p)).tick; await p.waitForTimeout(800); const t2 = (await flush(p)).tick; ok(t1 === t2, `Escape gives the pointer back and the farm stands (${t1}, ${t2})`); await p.screenshot({ path: `${out}/mouse_2.png` });
const before = await flush(p); await p.waitForTimeout(1200); await p.mouse.click(480, 50); await p.waitForTimeout(1000); s = await flush(p); await p.screenshot({ path: `${out}/mouse_3.png` });
ok(s.tick > before.tick && await held(), `a click goes on, with the pointer (${before.tick}, ${s.tick})`); ok(Math.abs(num(s.yaw) - num(before.yaw)) < 0.03 && Math.abs(num(s.pitch) - num(before.pitch)) < 0.03, `and the head looks where it did (${num(before.yaw).toFixed(3)}, ${num(s.yaw).toFixed(3)})`);
ok(g.errors.length === 0, `no error in the console ${JSON.stringify(g.errors.slice(0, 3))}`); await g.close(); end();
