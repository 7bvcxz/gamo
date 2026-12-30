// Step 37 (#270): running, in the Web build: Shift on a keyboard's page, and the walking thumb far out on a phone-shaped one (emulated: a desktop
// browser with touch, not a phone). What is measured is the game's own: metres walked against ticks, from its save.   tests/web.sh running
// ?pen=open: a build under test without the enclosure, for room to run. Nothing else is set.
import { open, flush, judge, num, fingers, glassOf } from './lib.mjs';
const [folder, out] = process.argv.slice(2);
const { ok, end } = judge();
const pace = async (g, ms = 900) => { const a = await flush(g.page); await g.page.waitForTimeout(ms); const b = await flush(g.page);
  return { mps: (num(b.walked) - num(a.walked)) * 60 / (b.tick - a.tick), yaw: num(b.yaw) - num(a.yaw), pitch: num(b.pitch) - num(a.pitch), s: b }; };
const near = (v, w) => Math.abs(v - w) < 0.25;
{
  const g = await open(folder, { query: '?pen=open' }), k = g.page.keyboard, wait = (ms) => g.page.waitForTimeout(ms);
  await k.down('d'); await wait(300);
  const walk = await pace(g);
  await k.up('d'); await k.down('Shift'); await k.down('a'); await wait(300);
  const run = await pace(g);
  ok(near(walk.mps, 4.6) && near(run.mps, 6.9), `D walks at ${walk.mps.toFixed(2)} m/s, Shift and A run at ${run.mps.toFixed(2)}`);
  await k.up('Shift'); await wait(200);
  const after = await pace(g);
  ok(near(after.mps, 4.6), `Shift is let go: ${after.mps.toFixed(2)}`);
  await k.up('a'); await k.down('Shift'); await k.down('d'); await k.down('f'); await wait(200);
  const busy = await pace(g);
  ok(near(busy.mps, 6.9) && busy.s.holding === true, `running and striking: ${busy.mps.toFixed(2)}`);
  await k.up('f');
  await g.page.evaluate(() => { const c = document.querySelector('canvas'); c.blur(); setTimeout(() => c.focus(), 150); }); await wait(500);      // as when another window is taken: the canvas loses the keyboard, and has it back
  await k.up('d'); await wait(150); await k.down('d'); await wait(300);
  const back = await pace(g);
  ok(near(back.mps, 4.6), `the window lost the keyboard with Shift down: ${back.mps.toFixed(2)} after it`);
  await k.up('Shift'); await k.down('Shift'); await wait(200);
  await k.press('Tab'); await wait(400);
  const page = await pace(g, 500);
  await g.page.screenshot({ path: `${out}/page_with_shift.png` });
  ok(page.mps < 0.05, `Tab with Shift down opens the page, and nobody runs behind it: ${page.mps.toFixed(2)}`);
  await k.press('Escape'); await k.up('d'); await k.down('a'); await wait(300);
  ok(near((await pace(g)).mps, 4.6), 'back in the field with Shift still down: a walk');
  await k.up('a'); await k.up('Shift'); await k.press('Escape'); await wait(500);
  await g.page.screenshot({ path: `${out}/keys.png` });
  ok(g.errors.length === 0, `no error in the console ${JSON.stringify(g.errors.slice(0, 3))}`);
  await g.close();
}
{
  const size = { width: 844, height: 390 }, { unit, W, H } = glassOf(size);
  const g = await open(folder, { size, phone: true, scale: 1, query: '?pen=open' }), wait = (ms) => g.page.waitForTimeout(ms);
  const cdp = await g.context.newCDPSession(g.page);
  const { put, lift } = fingers((type, touchPoints) => cdp.send('Input.dispatchTouchEvent', { type, touchPoints }), () => unit);
  const stick = [330, H - 200], strike = [W - 130, H - 140], jump = [W - 108, H - 312];
  await put(1, ...stick); await put(1, stick[0] + 95, stick[1]); await wait(300);
  const walk = await pace(g);
  await g.page.screenshot({ path: `${out}/thumb_walks.png` });
  await put(1, stick[0] - 160, stick[1]); await wait(300);
  const run = await pace(g);
  await g.page.screenshot({ path: `${out}/thumb_runs.png` });
  ok(near(walk.mps, 4.6) && near(run.mps, 6.9), `the thumb at the ring walks at ${walk.mps.toFixed(2)} m/s, far out it runs at ${run.mps.toFixed(2)}`);
  await put(1, stick[0] - 125, stick[1]); await wait(200);
  const still = await pace(g, 500);
  await put(1, stick[0] - 100, stick[1]); await wait(200);
  const again = await pace(g, 500);
  ok(near(still.mps, 6.9) && near(again.mps, 4.6), `a little back it still runs (${still.mps.toFixed(2)}), at the ring it walks (${again.mps.toFixed(2)})`);
  await put(1, stick[0] + 160, stick[1]); await put(2, ...strike); await put(3, ...jump); await wait(200);
  const all = await pace(g);
  await g.page.screenshot({ path: `${out}/three_fingers.png` });
  ok(near(all.mps, 6.9) && Math.abs(all.yaw) < 1e-6 && Math.abs(all.pitch) < 1e-6 && all.s.holding === true, `running, striking and jumping: ${all.mps.toFixed(2)} m/s, and the head has not moved`);
  await lift(3); await lift(2); await lift(1); await wait(300);
  const none = await pace(g, 400);
  ok(none.mps === 0, 'the thumb leaves: it stands');
  await put(4, ...stick); await put(4, stick[0] + 95, stick[1]); await wait(300);
  ok(near((await pace(g, 500)).mps, 4.6), 'and the next touch walks');
  await lift(4);
  ok(g.errors.length === 0, `no error in the console ${JSON.stringify(g.errors.slice(0, 3))}`);
  await g.close();
}
end();
