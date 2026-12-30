// Step 18: the first run by two thumbs on a phone-shaped page (emulated: a desktop browser with touch, not a phone), from a new game with nothing to
// the bought hand: every step is done by touches through the browser's own touch input, and where the thumbs walk is read from the game's save.
//   tests/web.sh guide            tests/web.sh guide upright
import { page } from './page.mjs';
import fs from 'node:fs';
import path from 'node:path';
import { open, flush, judge, num, fingers, glassOf } from './lib.mjs';
const [folder, out, way] = process.argv.slice(2);
const { ok, end } = judge();
const upright = way === 'upright';
const size = upright ? { width: 390, height: 844 } : { width: 844, height: 390 };
const g = await open(folder, { size, phone: true, scale: 1 });
const cdp = await g.context.newCDPSession(g.page);
const { unit, W, H, turn } = glassOf(size);      // held upright, the game is on its side (#256): the same glass, and every place below is a place of the picture
const { put, lift } = fingers((type, touchPoints) => cdp.send('Input.dispatchTouchEvent', { type, touchPoints }), () => unit, turn);
const data = JSON.parse(fs.readFileSync(path.resolve(path.dirname(new URL(import.meta.url).pathname), '../../data/rules.json')));
const strike = [W - 130, H - 140], stick = [190, H - 200];
const where = (s) => { const b = Buffer.from(s.pos.bytes, 'base64'); return [b.readFloatLE(4), b.readFloatLE(12)]; };
let s = await flush(g.page), id = 1;
const t0 = s.tick; const at = {};
const note = (what) => { if (at[what] === undefined) { at[what] = +((s.tick - t0) / 60).toFixed(1); console.log(`GUIDE ${what} at ${at[what]} s of the game (step ${s.guide})`); } };
// the stick: the head looks north all the while, so the stick's ways are the world's. Held until the place is reached, as the save tells it
const walk = async (to, near = 0.7) => {
  const thumb = id++; await put(thumb, ...stick);
  for (const from = Date.now(); Date.now() - from < 90000;) {
    s = await flush(g.page); const [x, z] = where(s); const d = [to[0] - x, to[1] - z]; const far = Math.hypot(...d);
    if (far < near) break; if (process.env.TRACE) console.log('   at', x.toFixed(1), z.toFixed(1), 'to', to.join(','), 'yaw', num(s.yaw).toFixed(2));
    const push = far > 6 ? 90 : far > 2.2 ? 46 : 27;      // near the place slowly: the thumb is told where it is only four times a second
    await put(thumb, stick[0] + push * d[0] / far, stick[1] + push * d[1] / far); await g.page.waitForTimeout(far > 6 ? 150 : 30);
  }
  await lift(thumb); await g.page.waitForTimeout(150); s = await flush(g.page); return Math.hypot(to[0] - where(s)[0], to[1] - where(s)[1]);
};
ok(s.guide === 0 && num(s.cents) === 0 && s.harvested === 0, 'a new game with nothing asks for the first of six');
await g.page.screenshot({ path: `${out}/01_hit.png` });
{ const a = id++, b = id++; await put(a, ...stick); await put(a, stick[0], stick[1] - 90); await put(b, ...strike);
  for (const from = Date.now(); s.harvested < 10 && Date.now() - from < 150000;) { await g.page.waitForTimeout(250); s = await flush(g.page); if (s.guide >= 1) note('first blow'); if (s.harvested >= 1) note('first corn'); if (s.harvested === 4 && !at.shot) { at.shot = 1; await g.page.screenshot({ path: `${out}/02_harvest_4_of_10.png` }); } }
  await lift(a); await lift(b); }
note('ten corn'); ok(s.harvested >= 10 && s.guide === 3, `two thumbs cut ten: three steps done (${s.harvested} plants, step ${s.guide})`);
await g.page.screenshot({ path: `${out}/03_make_popcorn.png` });
const lanes = { yard: 0.9, west: -5.5, east: 4.4 };
await walk([where(s)[0], lanes.yard]); await walk([lanes.west, lanes.yard]); { const off = await walk([lanes.west, data.machine.z + 1.6]); s = await flush(g.page); ok(off < 1.6 && s.harvested === 10, `round the starter field to the machine by the stick alone, cutting nothing on the way (${off.toFixed(1)} m from where it meant to stand)`); }
for (const from = Date.now(); !(s.popcorn >= 1) && Date.now() - from < 30000;) { await g.page.waitForTimeout(300); s = await flush(g.page); }
note('popcorn taken'); ok(s.popcorn >= 1 && s.guide === 4, `the machine made one and it was taken (step ${s.guide})`);
await g.page.screenshot({ path: `${out}/04_sell_popcorn.png` });
await walk([lanes.west, lanes.yard]); await walk([lanes.east, lanes.yard]); { const off = await walk([lanes.east, data.stall.z + 1.2]); ok(off < 1.6, `and round to the stall (${off.toFixed(1)} m)`); }
s = await flush(g.page); note('sold'); ok(num(s.cents) === 1000 && s.guide === 5, `sold for $10 (step ${s.guide})`);
await g.page.waitForTimeout(1500); await g.page.screenshot({ path: `${out}/05_upgrade_your_hand.png` });
const tap = async (x, y) => { const f = id++; await put(f, x, y); await g.page.waitForTimeout(70); await lift(f); };
await tap(W - 14 - 46, 72 + 46); await g.page.waitForTimeout(900); s = await flush(g.page);
ok(s.guide === 5, 'the upgrade page is open: that alone is not the sixth');
{ const p = page(data, W, H), two = ['hand', 'bag']; await tap(...p.node('hand', two)); await g.page.waitForTimeout(700); await g.page.screenshot({ path: `${out}/06_the_hand_is_chosen.png` }); await tap(...p.button('hand', two)); }
await g.page.waitForTimeout(1200); s = await flush(g.page);      // chosen by one touch, bought by another
note('hand bought'); ok(s.owned.hand === 1 && num(s.cents) === 500 && s.guide === 6, `a thumb buys the hand for $5: all six (${JSON.stringify(s.owned)}, step ${s.guide})`);
await g.page.screenshot({ path: `${out}/06_all_six.png` });
await tap(W - 58, 58); await g.page.waitForTimeout(2500); await g.page.screenshot({ path: `${out}/07_gone.png` });
console.log('GUIDE', JSON.stringify(at));
ok(at['first blow'] < 10 && at['first corn'] < 15, `the first blow within 10 s and the first corn within 15 (${at['first blow']}, ${at['first corn']})`);
ok(at['hand bought'] !== undefined, `all six by thumbs alone in ${at['hand bought']} s of the game (the walking is slow: a scripted thumb looks where it is four times a second)`);
await g.page.reload(); await g.page.waitForTimeout(4500); s = await flush(g.page);
ok(s.guide === 6 && s.owned.hand === 1, 'after a reload it is done still');
ok(g.errors.length === 0, `no error in the console ${JSON.stringify(g.errors.slice(0, 3))}`);
await g.close(); end();
