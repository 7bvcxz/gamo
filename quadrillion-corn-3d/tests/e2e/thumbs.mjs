// Several fingers at once on a phone-shaped page (emulated: a desktop browser with touch, not a phone): what each finger's events say and what
// the head does. The browser tells only the fingers that moved, so who moves while who rests is what is varied here.   tests/web.sh thumbs
import { open, flush, judge, num, fingers } from './lib.mjs';
const [folder, out] = process.argv.slice(2);
const { ok, end } = judge();
const size = { width: 844, height: 390 }, unit = size.height / 720, W = size.width / unit, H = size.height / unit;
const g = await open(folder, { size, phone: true, scale: 1 });
const cdp = await g.context.newCDPSession(g.page);
const { put, all: both, lift, down } = fingers((type, touchPoints) => cdp.send('Input.dispatchTouchEvent', { type, touchPoints }), () => unit);
const strike = [W - 130, H - 140], jump = [W - 108, H - 312], stick = [190, H - 200];
const head = async () => { const s = await flush(g.page); return [num(s.yaw), num(s.pitch)]; };
const traced = () => g.page.evaluate(() => window.__touch_traced ?? 0);
const trace = (n) => g.page.evaluate((n) => (window.__touch_trace ?? []).slice(-n), Math.max(1, n));      // the game keeps the last few hundred
const wait = (ms) => g.page.waitForTimeout(ms);
const turned = async (what, play, want = 0, within = 0.02) => {
  const [y0, p0] = await head(); const from = await traced(); await play(); await wait(350); const [y1, p1] = await head();
  const n = (await traced()) - from, rows = n ? (await trace(n)).filter((r) => r[1] !== '') : [];
  const wrong = rows.filter((r) => Math.hypot(r[5][0] - (r[4][0] - r[3][0]), r[5][1] - (r[4][1] - r[3][1])) > 1.5);      // the engine's relative against the finger's own two places
  const worst = wrong.reduce((a, r) => Math.max(a, Math.hypot(r[5][0], r[5][1])), 0);
  console.log(`TRACE ${JSON.stringify({ what, events: rows.length, relative_not_the_fingers_own: wrong.length, largest_such: +worst.toFixed(0), yaw: +(y1 - y0).toFixed(3), pitch: +(p1 - p0).toFixed(3), wanted_yaw: want })}`);
  for (const r of wrong.slice(0, 2)) console.log('   ', JSON.stringify(r));
  if (process.env.ROWS) for (const r of rows.slice(0, 6)) console.log('   .', JSON.stringify(r));
  ok(Math.abs(y1 - y0 - want) <= within && Math.abs(p1 - p0) <= within, `${what}: the head turns by ${want} (${(y1 - y0).toFixed(3)}, ${(p1 - p0).toFixed(3)})`);
  return rows;
};
ok((await flush(g.page)).tick > 0, 'a new game runs');
// one finger alone: the measure for all the others
await turned('one finger dragged by 100', async () => { await put(9, W * 0.62, H * 0.3); for (let i = 1; i <= 10; i++) await put(9, W * 0.62 - i * 10, H * 0.3); await lift(9); }, 0.42);
// the walking thumb moves, the striking thumb rests
await put(1, ...stick); await put(2, ...strike);
await turned('stick circling, striking thumb still', async () => { for (let i = 0; i < 40; i++) await put(1, stick[0] + 80 * Math.cos(i / 4), stick[1] + 80 * Math.sin(i / 4)); });
// the striking thumb trembles by less than its slop while the stick moves: the browser tells one finger at a time
await turned('stick circling, striking thumb trembling', async () => { for (let i = 0; i < 40; i++) { await put(1, stick[0] + 80 * Math.cos(i / 4), stick[1] + 80 * Math.sin(i / 4)); await put(2, strike[0] + (i % 2) * 3, strike[1]); } });
// both at once, deliberately: walk and turn with the striking thumb by 100 to the left
await turned('stick circling, striking thumb dragged by 100', async () => { for (let i = 1; i <= 20; i++) { await put(1, stick[0] + 80 * Math.cos(i / 4), stick[1] + 80 * Math.sin(i / 4)); await put(2, strike[0] - i * 5, strike[1]); } }, 0.42 * (100 - 16) / 100, 0.04);
// the same in one event of the browser, both fingers changed
await lift(2); await put(7, ...strike);
await turned('both in one event', async () => { for (let i = 1; i <= 20; i++) await both([[1, stick[0] + 80 * Math.cos(i / 4), stick[1] + 80 * Math.sin(i / 4)], [7, strike[0] - i * 5, strike[1]]]); }, 0.42 * (100 - 16) / 100, 0.04);
await lift(7);
// a third: jump, held still, while the stick moves and a free finger looks
await put(3, ...jump); await put(4, W * 0.62, H * 0.3);
await turned('stick, jump held, a free finger dragged by 100', async () => { for (let i = 1; i <= 20; i++) { await put(1, stick[0] + 80 * Math.cos(i / 4), stick[1] + 80 * Math.sin(i / 4)); await put(4, W * 0.62 - i * 5, H * 0.3); } }, 0.42, 0.03);
await lift(4); await lift(3);
// reversed order of landing: the right thumb first, then the stick
await lift(1); await wait(200);
await put(5, ...strike); await put(6, ...stick);
await turned('striking thumb landed first, stick circling', async () => { for (let i = 0; i < 40; i++) await put(6, stick[0] + 80 * Math.cos(i / 4), stick[1] + 80 * Math.sin(i / 4)); });
await turned('the first of two leaves, the other moves', async () => { await lift(5); for (let i = 0; i < 20; i++) await put(6, stick[0] + 80 * Math.cos(i / 4), stick[1] + 80 * Math.sin(i / 4)); });
await lift(6);
// two that may both turn: the one that began does; when it leaves nothing snaps, and the other goes on from where it is
await put(10, W * 0.62, H * 0.3); await put(10, W * 0.62 - 10, H * 0.3); await put(11, ...strike);
await turned('a looking finger owns the head; the striking thumb drags by 100 beside it', async () => { for (let i = 1; i <= 20; i++) await put(11, strike[0] - i * 5, strike[1]); });
await turned('the looking finger leaves', async () => { await lift(10); });
await turned('then the striking thumb turns by what it moves from there', async () => { for (let i = 21; i <= 40; i++) await put(11, strike[0] - i * 5, strike[1]); }, 0.42);
// the jumping thumb, held still while the other two work
await put(12, ...stick); await put(13, ...jump);
await turned('stick, striking thumb held, jumping thumb held', async () => { for (let i = 0; i < 30; i++) await put(12, stick[0] + 80 * Math.cos(i / 4), stick[1] + 80 * Math.sin(i / 4)); });
await lift(11); await lift(13); await lift(12);
ok(down.size === 0 && (await flush(g.page)).tick > 0, 'all fingers gone, the game goes on');
await g.page.screenshot({ path: `${out}/thumbs.png` });
ok(g.errors.length === 0, `no error in the console ${JSON.stringify(g.errors.slice(0, 3))}`);
await g.close(); end();
