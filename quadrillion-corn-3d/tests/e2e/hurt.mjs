// Step 38 (#271): a plant struck three times in the Web build, with a key and with a thumb (emulated: a desktop browser with touch, not a phone). The
// health is the game's own, from its save; the pictures are for looking at: the look is made by a shader, and a browser's may differ.   tests/web.sh hurt
import { open, flush, judge, fingers, glassOf } from './lib.mjs';
const [folder, out] = process.argv.slice(2);
const { ok, end } = judge();
for (const phone of [false, true]) {
  const size = phone ? { width: 844, height: 390 } : { width: 1280, height: 720 };
  const g = await open(folder, phone ? { size, phone, scale: 1, query: '?pen=open' } : { query: '?pen=open' }), wait = (ms) => g.page.waitForTimeout(ms);
  const { unit, W, H } = glassOf(size), who = phone ? 'thumb' : 'key';
  const cdp = phone ? await g.context.newCDPSession(g.page) : null;
  const hands = phone ? fingers((type, touchPoints) => cdp.send('Input.dispatchTouchEvent', { type, touchPoints }), () => unit) : null;
  const down = (on) => phone ? (on ? hands.put(2, W - 130, H - 140) : hands.lift(2)) : (on ? g.page.keyboard.down('f') : g.page.keyboard.up('f'));
  // up to the first plant
  if (phone) { await hands.put(1, 330, H - 200); await hands.put(1, 330, H - 295); } else await g.page.keyboard.down('w');
  await wait(2600);
  if (phone) await hands.lift(1); else await g.page.keyboard.up('w');
  await wait(300);
  await g.page.screenshot({ path: `${out}/${who}_0.png` });
  const before = await flush(g.page);
  const said = [];
  for (let n = 1; n <= 3; n++) {
    const had = await flush(g.page);
    await down(true); await wait(130); await down(false);      // one blow: shorter than the hand's wait
    await wait(450);
    await g.page.screenshot({ path: `${out}/${who}_${n}.png` });
    const s = await flush(g.page);
    said.push([JSON.stringify(s.fields) !== JSON.stringify(had.fields), s.harvested - before.harvested]);
    await wait(900);
  }
  ok(said.every((x) => x[0]) && said[1][1] === 0 && said[2][1] === 1, `${who}: three blows, each leaves its mark in the save, the third fells it (${JSON.stringify(said)})`);
  ok(g.errors.length === 0, `no error in the console ${JSON.stringify(g.errors.slice(0, 3))}`);
  await g.close();
}
end();
