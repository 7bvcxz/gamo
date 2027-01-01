// The tree of upgrades under a thumb (emulated: a desktop browser with touch, not a phone):  tests/web.sh tree            tests/web.sh tree upright
// SIZE=1024x768 another glass, VIDEO=<folder> what it looked like, as a film
// FIXTURE: $20 are put into the save, not earned. tests/play.sh upgrades earns them.
import { page } from './page.mjs';
import { glassOf, open, flush, judge, num } from './lib.mjs';
import fs from 'node:fs';
import path from 'node:path';
const [folder, out, way] = process.argv.slice(2);
const { ok, end } = judge();
const upright = way === 'upright', [w, h] = (process.env.SIZE ?? '844x390').split('x').map(Number), size = upright ? { width: h, height: w } : { width: w, height: h };
const all = JSON.parse(fs.readFileSync(path.resolve(path.dirname(new URL(import.meta.url).pathname), '../../data/rules.json')));
const g = await open(folder, { size, phone: true, scale: 1 });
const cdp = await g.context.newCDPSession(g.page);
const { unit, W, H, turn } = glassOf(size);      // held upright, the game is on its side (#256): every place below is a place of the picture
const spot = ([x, y]) => (turn ? { x: (turn - y) * unit, y: x * unit } : { x: x * unit, y: y * unit });
// A finger that comes and goes. How long it really stayed is measured: beside other work this machine has handed the lifting on a third of a second
// late, and the game rightly took that for a finger that stays and looks (#295). `tap.last` says it, and a short tap that was not short is made again.
const tap = async ([x, y], ms = 60) => {
  const from = Date.now();
  await cdp.send('Input.dispatchTouchEvent', { type: 'touchStart', touchPoints: [{ id: 1, ...spot([x, y]) }] });
  await g.page.waitForTimeout(ms);
  await cdp.send('Input.dispatchTouchEvent', { type: 'touchEnd', touchPoints: [] });
  tap.last = Date.now() - from;
};
const short_tap = async (where) => { for (let n = 0; n < 3; n++) { await tap(where); if (tap.last < 300) return; console.log(`a tap of 60 ms stayed ${tap.last} ms on this machine: it is made again`); await g.page.waitForTimeout(1200); } };
const { node, tab } = page(all, W, H);
const ONE = ['hand'], TWO = ['bag', 'sack', 'quick', 'kettle', 'purse'], MORE = [...TWO, 'yield', 'pots'];      // what the pages have, one after another
const KEY = 'user://quadrillion-corn-3d_slot1.json';
await flush(g.page);
const save = JSON.parse(await g.page.evaluate((k) => localStorage.getItem(k), KEY)); save.rules.cents = 2000; delete save.sum;      // a changed save has no sum: one that is wrong is a broken save
await g.context.addInitScript(([k, t]) => { if (!sessionStorage.getItem('fixture')) { sessionStorage.setItem('fixture', '1'); localStorage.setItem(k, t); } }, [KEY, JSON.stringify(save)]);
await g.page.reload(); await g.page.waitForTimeout(4000);
let s = await flush(g.page);
ok(num(s.cents) === 2000 && Object.keys(s.owned).length === 0, 'the fixture has $20 and nothing bought');
const opens = [W - 14 - 46, 72 + 46], out_of_it = [W - 58, 58], struck = s.struck_at, walked = num(s.walked);
await tap([W * 0.4, H * 0.3]); await g.page.waitForTimeout(300);               // the first finger brings the thumbs' buttons
await tap(opens); await g.page.waitForTimeout(900);
await g.page.screenshot({ path: `${out}/01_the_hand_alone.png` });
await tap(node('hand', ONE), 1500); await g.page.waitForTimeout(350);
s = await flush(g.page);
ok(!s.owned.hand && num(s.cents) === 2000, `a finger that stays on the hand looks at it and buys nothing (${num(s.cents)}, ${JSON.stringify(s.owned)})`);
await g.page.screenshot({ path: `${out}/02_looked_at.png` });
{ const [x, y] = node('hand', ONE);                                                 // one that lands on it and goes away
  await cdp.send('Input.dispatchTouchEvent', { type: 'touchStart', touchPoints: [{ id: 1, ...spot([x, y]) }] });
  for (let i = 1; i <= 6; i++) { await cdp.send('Input.dispatchTouchEvent', { type: 'touchMove', touchPoints: [{ id: 1, ...spot([x + 14 * i, y]) }] }); await g.page.waitForTimeout(16); }
  await cdp.send('Input.dispatchTouchEvent', { type: 'touchEnd', touchPoints: [] }); await g.page.waitForTimeout(250);
  await cdp.send('Input.dispatchTouchEvent', { type: 'touchStart', touchPoints: [{ id: 1, ...spot([x, y]) }] }); await g.page.waitForTimeout(60);      // and one the system takes back
  await cdp.send('Input.dispatchTouchEvent', { type: 'touchCancel', touchPoints: [] }); await g.page.waitForTimeout(250);
  await cdp.send('Input.dispatchTouchEvent', { type: 'touchStart', touchPoints: [{ id: 1, ...spot([x, y]) }] });      // and two that pinch
  await cdp.send('Input.dispatchTouchEvent', { type: 'touchStart', touchPoints: [{ id: 1, ...spot([x, y]) }, { id: 2, ...spot([x + 60, y]) }] }); await g.page.waitForTimeout(60);
  await cdp.send('Input.dispatchTouchEvent', { type: 'touchEnd', touchPoints: [{ id: 1, ...spot([x, y]) }] }); await g.page.waitForTimeout(30);
  await cdp.send('Input.dispatchTouchEvent', { type: 'touchEnd', touchPoints: [] }); await g.page.waitForTimeout(350); }
s = await flush(g.page);
ok(!s.owned.hand && num(s.cents) === 2000, `nor do one that slides away, one the browser takes back, and two that pinch (${num(s.cents)}, ${JSON.stringify(s.owned)})`);
await short_tap(node('hand', ONE)); await g.page.waitForTimeout(2500);
s = await flush(g.page);
ok(s.owned.hand === 1 && num(s.cents) === 1500, `one short tap buys the hand for $5, once (${num(s.cents)}, ${JSON.stringify(s.owned)})`);
await g.page.screenshot({ path: `${out}/02_four_branches.png` });
await tap(tab('rake')); await g.page.waitForTimeout(500); await g.page.screenshot({ path: `${out}/02_no_rake_no_page.png` });
await tap(tab('common')); await g.page.waitForTimeout(700); await tap(node('bag', ['bag'])); await g.page.waitForTimeout(1800);
s = await flush(g.page);
ok(s.owned.bag === 1 && num(s.cents) === 1000, `the tabs cost nothing, that of the rake does not open, and the shared page sells the bag (${num(s.cents)}, ${JSON.stringify(s.owned)})`);
await g.page.screenshot({ path: `${out}/03_three_more.png` });
const twice = node('kettle', TWO);
await tap(twice); await g.page.waitForTimeout(40); await tap(twice); await g.page.waitForTimeout(3000);      // a finger that bounces
s = await flush(g.page);
ok(s.owned.kettle === 1 && num(s.cents) === 200, `and the kettle for $8, once (${num(s.cents)}, ${JSON.stringify(s.owned)})`);
await tap(node('yield', MORE)); await g.page.waitForTimeout(700); await g.page.screenshot({ path: `${out}/03_too_dear.png` });
s = await flush(g.page);
ok(!s.owned.yield && num(s.cents) === 200, 'what costs more than there is stays, though it was tapped');
await tap([W / 2, 60]); await g.page.waitForTimeout(500);                    // beside everything
await g.page.screenshot({ path: `${out}/03_more_behind.png` });
const tick = s.tick;
await tap(out_of_it); await g.page.waitForTimeout(900);
s = await flush(g.page);
ok(s.tick > tick && s.struck_at === struck && num(s.walked) === walked, 'the way out leads back: nothing was struck and nobody walked');
await g.page.screenshot({ path: `${out}/04_back.png` });
ok(g.errors.length === 0, `no error in the console ${JSON.stringify(g.errors.slice(0, 3))}`);
await g.close(); end();
