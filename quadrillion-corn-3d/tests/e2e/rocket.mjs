// Step 39 (#272): the thrown rocket in the Web build, with a key and with a thumb (emulated: a desktop browser with touch, not a phone). FIXTURE: a changed
// save puts the rocket into the hand and the eye up. Where it lands is the game's own word, from its save.   tests/web.sh rocket
import zlib from 'node:zlib';
import { open, flush, judge, fingers, glassOf, num, real, KEY } from './lib.mjs';
const [folder, out] = process.argv.slice(2);
const { ok, end } = judge();
// how many corn lie on the ground (#279), from the save: a byte for each plant of a field
const lie = (s) => Object.values(s.lying ?? {}).reduce((n, f) => { const b = Buffer.from(f.bytes, 'base64'); return n + zlib.zstdDecompressSync(b.subarray(8, 8 + b.readUInt32LE(4))).reduce((a, one) => a + (one ? 1 : 0), 0); }, 0);
for (const phone of [false, true]) {
  const size = phone ? { width: 844, height: 390 } : { width: 1280, height: 720 }, who = phone ? 'thumb' : 'key';
  const g = await open(folder, phone ? { size, phone, scale: 1, query: '?pen=open' } : { size, query: '?pen=open' }), wait = (ms) => g.page.waitForTimeout(ms);
  const { unit, W, H } = glassOf(size);
  await flush(g.page);
  const save = JSON.parse(await g.page.evaluate((k) => localStorage.getItem(k), KEY)); delete save.sum;
  // from where a farm begins, up over the first plants. The bag has room for all
  Object.assign(save.rules, { pitch: real(0.8), corn: 0, tools: { rocket: true }, held: 'rocket', owned: { bag: 7 } });
  await g.context.addInitScript(([k, t]) => { if (!sessionStorage.getItem('g')) { sessionStorage.setItem('g', '1'); localStorage.setItem(k, t); } }, [KEY, JSON.stringify(save)]);
  await g.page.reload(); await wait(4500);
  const cdp = phone ? await g.context.newCDPSession(g.page) : null;
  const hands = phone ? fingers((type, touchPoints) => cdp.send('Input.dispatchTouchEvent', { type, touchPoints }), () => unit) : null;
  const down = (on) => phone ? (on ? hands.put(2, W - 130, H - 140) : hands.lift(2)) : (on ? g.page.keyboard.down('f') : g.page.keyboard.up('f'));
  const until = async (is, most = 60000) => { let s = await flush(g.page); for (const from = Date.now(); !is(s) && Date.now() - from < most;) { await wait(150); s = await flush(g.page); } return s; };
  const was = await flush(g.page);
  ok(was.held === 'rocket' && was.flying.length === 0 && Math.abs(num(was.pitch) - 0.8) < 0.001, `FIXTURE ${who}: the rocket is in the hand, the look is ${num(was.pitch).toFixed(2)} up, and none is in the air`);

  // one press: one in the air, and it comes down in the field
  await down(true); await wait(130); await down(false);
  let s = await until((n) => n.flying.length > 0 || n.harvested > was.harvested);
  ok(s.flying.length === 1 && s.harvested === was.harvested, `${who}: one press, one rocket in the air and nothing cut yet`);
  await g.page.screenshot({ path: `${out}/${who}_1_in_the_air.png` });
  // the page is loaded anew with it in the air: it goes on, and bursts once
  const [thrown] = s.flying, ready = s.ready_at;
  await g.page.reload(); await wait(1500);
  s = await flush(g.page);
  ok(s.ready_at === ready, `${who}: a page loaded anew makes the next one ready no sooner (${s.ready_at - thrown.fired} ticks after the launch)`);
  s = await until((n) => n.flying.length === 0 && n.harvested > was.harvested);
  await g.page.screenshot({ path: `${out}/${who}_2_down.png` });
  const cut = s.harvested - was.harvested;
  s = await until((n) => n.falling.length === 0); await wait(300); s = await flush(g.page);
  ok(cut === 69 && s.harvested - was.harvested === cut && s.corn === 0 && s.falling.length === 0 && lie(s) === cut, `${who}: it came down once and cut ${cut}, all of them on the ground (${lie(s)}) and none in the bag (${s.corn})`);

  // pressed while the game is paused: nothing goes, not then and not afterwards
  s = await until((n) => n.tick > n.ready_at);
  const press = async (key) => { await g.page.keyboard.down(key); await wait(120); await g.page.keyboard.up(key); };
  await press('Escape'); await wait(400);
  const held = await flush(g.page); await wait(700);
  ok((await flush(g.page)).tick === held.tick, `${who}: the game is paused`);
  for (let i = 0; i < 3; i++) { await press('f'); await wait(100); }
  await press('Escape'); await wait(700);
  s = await flush(g.page);
  ok(s.tick > held.tick && s.flying.length === 0 && s.struck_at === held.struck_at && s.harvested === held.harvested, `${who}: three presses on the paused game threw nothing (${s.tick - held.tick} ticks later)`);
  ok(g.errors.length === 0, `no error in the console ${JSON.stringify(g.errors.slice(0, 3))}`);
  await g.close();
}
end();
