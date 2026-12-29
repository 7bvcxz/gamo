// The tree of upgrades under a thumb (emulated: a desktop browser with touch, not a phone):  tests/web.sh tree            tests/web.sh tree upright
// FIXTURE: the first $100 are put into the save, not earned. tests/play.sh upgrades earns them.
import { open, flush, judge, num } from './lib.mjs';
import fs from 'node:fs';
import path from 'node:path';
const [folder, out, way] = process.argv.slice(2);
const { ok, end } = judge();
const upright = way === 'upright', size = upright ? { width: 390, height: 844 } : { width: 844, height: 390 };
const all = JSON.parse(fs.readFileSync(path.resolve(path.dirname(new URL(import.meta.url).pathname), '../../data/rules.json'))).upgrades;
const g = await open(folder, { size, phone: true, scale: 1 });
const cdp = await g.context.newCDPSession(g.page);
const unit = upright ? size.width / 720 : size.height / 720, W = size.width / unit, H = size.height / unit;
const tap = async ([x, y], ms = 60) => {
  await cdp.send('Input.dispatchTouchEvent', { type: 'touchStart', touchPoints: [{ id: 1, x: x * unit, y: y * unit }] });
  await g.page.waitForTimeout(ms);
  await cdp.send('Input.dispatchTouchEvent', { type: 'touchEnd', touchPoints: [] });
};
// where src/view/upgrades.gd puts them (_fit)
const at = (u) => { const [x, y] = u.at; return upright ? [y * 172, x * 190] : [x * 172, y * 190]; };
const place = (ids) => {
  const p = all.filter((u) => ids.includes(u.id)).map(at);
  const x0 = Math.min(...p.map((q) => q[0])) - 80, x1 = Math.max(...p.map((q) => q[0])) + 80, y0 = Math.min(...p.map((q) => q[1])) - 66, y1 = Math.max(...p.map((q) => q[1])) + 110;
  const big = Math.min(1.25, (W - 32) / (x1 - x0), (H - 122) / (y1 - y0));
  return (id) => { const [x, y] = at(all.find((u) => u.id === id)); return [W / 2 + (x - (x0 + x1) / 2) * big, 106 + (H - 122) / 2 + (y - (y0 + y1) / 2) * big]; };
};
const KEY = 'user://quadrillion-corn-3d_save.json';
await flush(g.page);
const save = JSON.parse(await g.page.evaluate((k) => localStorage.getItem(k), KEY)); save.rules.cents = 10000; delete save.sum;      // a changed save has no sum: one that is wrong is a broken save
await g.context.addInitScript(([k, t]) => { if (!sessionStorage.getItem('fixture')) { sessionStorage.setItem('fixture', '1'); localStorage.setItem(k, t); } }, [KEY, JSON.stringify(save)]);
await g.page.reload(); await g.page.waitForTimeout(4000);
let s = await flush(g.page);
ok(num(s.cents) === 10000 && Object.keys(s.owned).length === 0, 'the fixture has $100 and nothing bought');
const button = [W - 14 - 46, 72 + 46], out_of_it = [W - 58, 58], struck = s.struck_at, walked = num(s.walked);
await tap([W * 0.4, H * 0.3]); await g.page.waitForTimeout(300);               // the first finger brings the thumbs' buttons
await tap(button); await g.page.waitForTimeout(900);
await g.page.screenshot({ path: `${out}/01_the_hand_alone.png` });
await tap(place(['hand'])('hand')); await g.page.waitForTimeout(2500);
s = await flush(g.page);
ok(s.owned.hand === 1 && num(s.cents) === 9500, `a thumb buys the hand for $5 once (${num(s.cents)}, ${JSON.stringify(s.owned)})`);
await g.page.screenshot({ path: `${out}/02_four_branches.png` });
await tap(place(['hand', 'quick', 'wide', 'kettle', 'purse'])('kettle')); await g.page.waitForTimeout(3000);
s = await flush(g.page);
ok(s.owned.kettle === 1 && num(s.cents) === 5500, `and the kettle for $40 (${num(s.cents)}, ${JSON.stringify(s.owned)})`);
const seen = place(['hand', 'quick', 'wide', 'kettle', 'purse', 'yield', 'pots']);
await tap(seen('yield')); await g.page.waitForTimeout(600);
s = await flush(g.page);
ok(!s.owned.yield && num(s.cents) === 5500, 'what costs more than there is stays');
await g.page.screenshot({ path: `${out}/03_more_behind.png` });
const tick = s.tick;
await tap(out_of_it); await g.page.waitForTimeout(900);
s = await flush(g.page);
ok(s.tick > tick && s.struck_at === struck && num(s.walked) === walked, 'the way out leads back: nothing was struck and nobody walked');
await g.page.screenshot({ path: `${out}/04_back.png` });
ok(g.errors.length === 0, `no error in the console ${JSON.stringify(g.errors.slice(0, 3))}`);
await g.close(); end();
