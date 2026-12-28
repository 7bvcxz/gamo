// The Web build on a phone-shaped page (emulated: a desktop browser with touch, not a phone), played with several fingers at once through the
// browser's own touch input:  tests/web.sh phone            tests/web.sh phone upright
import { open, flush, judge, num } from './lib.mjs';
const [folder, out, way] = process.argv.slice(2);
const { ok, end } = judge();
const size = way === 'upright' ? { width: 390, height: 844 } : { width: 844, height: 390 };
const g = await open(folder, { size, phone: true, scale: 1 });
const cdp = await g.context.newCDPSession(g.page);
const unit = way === 'upright' ? size.width / 720 : size.height / 720;              // CSS pixels of one unit of the game's canvas
const W = size.width / unit, H = size.height / unit;
const down = new Map();                                                            // finger -> where it is, in units of the canvas
const send = (type) => cdp.send('Input.dispatchTouchEvent', { type, touchPoints: [...down].map(([id, [x, y]]) => ({ id, x: x * unit, y: y * unit })) });
const put = async (id, x, y) => { const had = down.has(id); down.set(id, [x, y]); await send(had ? 'touchMove' : 'touchStart'); };
const lift = async (id) => { down.delete(id); await send(down.size ? 'touchMove' : 'touchEnd'); };
const strike = [W - 130, H - 140], jump = [W - 108, H - 312], stop = [W / 2, 48], stick = [190, H - 200];
let s = await flush(g.page);
ok(s && s.harvested === 0, `a new game runs at ${size.width}x${size.height}`);
await g.page.screenshot({ path: `${out}/01_start.png` });
// walk with the left thumb, strike with the right one, both held
await put(1, ...stick); await put(1, stick[0], stick[1] - 90); await put(2, ...strike);
for (const from = Date.now(); s.harvested < 1 && s.tick < 1500 && Date.now() - from < 100000;) { await g.page.waitForTimeout(400); s = await flush(g.page); }
ok(s.harvested >= 1, `two thumbs walk to the corn and cut it (tick ${s.tick}, ${s.harvested} plants)`);
ok(Math.abs(num(s.yaw)) < 0.001 && Math.abs(num(s.pitch)) < 0.001, 'and the head has not turned by itself');
await g.page.screenshot({ path: `${out}/02_two_thumbs.png` });
await lift(1); await lift(2);
// a third job: turn
await g.page.waitForTimeout(600);
const before = num((await flush(g.page)).yaw), cut = (await flush(g.page)).struck_at;
await put(3, W * 0.62, H * 0.3); for (let i = 1; i <= 10; i++) await put(3, W * 0.62 - i * 10, H * 0.3); await lift(3);
await g.page.waitForTimeout(900);
s = await flush(g.page);
ok(Math.abs(num(s.yaw) - before - 0.42) < 0.03, `a finger dragged by 100 turns the head by 0.42 (${(num(s.yaw) - before).toFixed(3)})`);
ok(s.struck_at === cut, 'and strikes nothing, neither as a finger nor as the mouse the browser makes of it');
ok(await g.page.evaluate(() => document.pointerLockElement === null), 'no pointer is taken by a finger');
// pause with a finger still on the stick
await put(4, ...stick); await put(4, stick[0], stick[1] - 90); await put(5, ...stop); await lift(5);
await g.page.waitForTimeout(700);
const held = (await flush(g.page)).tick; await g.page.waitForTimeout(900);
ok((await flush(g.page)).tick === held, 'the pause button stops the game with a thumb still on the stick');
await g.page.screenshot({ path: `${out}/03_pause.png` });
await lift(4);
// the middle of the pause screen is the go-on button, above the slider
await put(6, W / 2, H / 2 - 41); await lift(6); await g.page.waitForTimeout(900);
s = await flush(g.page);
ok(s.tick > held, 'its button goes on');
ok(s.struck_at === cut, 'without a blow');
const at = num(s.pos?.z ?? s.walked); await g.page.waitForTimeout(500);
ok(num((await flush(g.page)).walked) === num(s.walked), 'and without walking off');
await put(7, ...jump); await g.page.waitForTimeout(300); await lift(7);
await g.page.screenshot({ path: `${out}/04_after.png` });
ok(g.errors.length === 0, `no error in the console ${JSON.stringify(g.errors.slice(0, 3))}`);
await g.close(); end();
