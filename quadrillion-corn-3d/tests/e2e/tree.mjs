// The tree of upgrades under a thumb (emulated: a desktop browser with touch, not a phone):  tests/web.sh tree            tests/web.sh tree upright
// FIXTURE: $15 are put into the save, not earned. tests/play.sh upgrades earns them.
import { glassOf, open, flush, judge, num } from './lib.mjs';
import fs from 'node:fs';
import path from 'node:path';
const [folder, out, way] = process.argv.slice(2);
const { ok, end } = judge();
const upright = way === 'upright', size = upright ? { width: 390, height: 844 } : { width: 844, height: 390 };
const all = JSON.parse(fs.readFileSync(path.resolve(path.dirname(new URL(import.meta.url).pathname), '../../data/rules.json'))).upgrades;
const g = await open(folder, { size, phone: true, scale: 1 });
const cdp = await g.context.newCDPSession(g.page);
const { unit, W, H, turn } = glassOf(size);      // held upright, the game is on its side (#256): every place below is a place of the picture
const spot = ([x, y]) => (turn ? { x: (turn - y) * unit, y: x * unit } : { x: x * unit, y: y * unit });
const tap = async ([x, y], ms = 60) => {
  await cdp.send('Input.dispatchTouchEvent', { type: 'touchStart', touchPoints: [{ id: 1, ...spot([x, y]) }] });
  await g.page.waitForTimeout(ms);
  await cdp.send('Input.dispatchTouchEvent', { type: 'touchEnd', touchPoints: [] });
};
// where src/view/upgrades.gd puts them (_fit)
const at = (u) => { const [x, y] = u.at; return [x * 172, y * 190]; };      // held upright the tree is the lying one's too: the game is on its side (#256)
const place = (ids) => {
  const p = all.filter((u) => ids.includes(u.id)).map(at);
  const x0 = Math.min(...p.map((q) => q[0])) - 80, x1 = Math.max(...p.map((q) => q[0])) + 80, y0 = Math.min(...p.map((q) => q[1])) - 66, y1 = Math.max(...p.map((q) => q[1])) + 110;
  const big = Math.min(1.25, (W - 32) / (x1 - x0), (H - 122) / (y1 - y0));
  return (id) => { const [x, y] = at(all.find((u) => u.id === id)); return [W / 2 + (x - (x0 + x1) / 2) * big, 106 + (H - 122) / 2 + (y - (y0 + y1) / 2) * big]; };
};
const KEY = 'user://quadrillion-corn-3d_slot1.json';
await flush(g.page);
const save = JSON.parse(await g.page.evaluate((k) => localStorage.getItem(k), KEY)); save.rules.cents = 1500; delete save.sum;      // a changed save has no sum: one that is wrong is a broken save
await g.context.addInitScript(([k, t]) => { if (!sessionStorage.getItem('fixture')) { sessionStorage.setItem('fixture', '1'); localStorage.setItem(k, t); } }, [KEY, JSON.stringify(save)]);
await g.page.reload(); await g.page.waitForTimeout(4000);
let s = await flush(g.page);
ok(num(s.cents) === 1500 && Object.keys(s.owned).length === 0, 'the fixture has $15 and nothing bought');
const button = [W - 14 - 46, 72 + 46], out_of_it = [W - 58, 58], struck = s.struck_at, walked = num(s.walked);
await tap([W * 0.4, H * 0.3]); await g.page.waitForTimeout(300);               // the first finger brings the thumbs' buttons
await tap(button); await g.page.waitForTimeout(900);
await g.page.screenshot({ path: `${out}/01_the_hand_alone.png` });
await tap(place(['hand', 'bag'])('hand')); await g.page.waitForTimeout(2500);
s = await flush(g.page);
ok(s.owned.hand === 1 && num(s.cents) === 1000, `a thumb buys the hand for $5 once (${num(s.cents)}, ${JSON.stringify(s.owned)})`);
await g.page.screenshot({ path: `${out}/02_four_branches.png` });
await tap(place(['hand', 'bag', 'quick', 'wide', 'kettle', 'purse'])('kettle')); await g.page.waitForTimeout(3000);
s = await flush(g.page);
ok(s.owned.kettle === 1 && num(s.cents) === 200, `and the kettle for $8 (${num(s.cents)}, ${JSON.stringify(s.owned)})`);
const seen = place(['hand', 'bag', 'quick', 'wide', 'kettle', 'purse', 'yield', 'pots']);
await tap(seen('yield')); await g.page.waitForTimeout(600);
s = await flush(g.page);
ok(!s.owned.yield && num(s.cents) === 200, 'what costs more than there is stays');
await g.page.screenshot({ path: `${out}/03_more_behind.png` });
const tick = s.tick;
await tap(out_of_it); await g.page.waitForTimeout(900);
s = await flush(g.page);
ok(s.tick > tick && s.struck_at === struck && num(s.walked) === walked, 'the way out leads back: nothing was struck and nobody walked');
await g.page.screenshot({ path: `${out}/04_back.png` });
ok(g.errors.length === 0, `no error in the console ${JSON.stringify(g.errors.slice(0, 3))}`);
await g.close(); end();
