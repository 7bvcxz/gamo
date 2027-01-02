// The roller, the petals and the quake in a browser, with the keys (#299): each taken from the page of all tools, and used. A build under test gives
// them for the asking (?qa=tools: a run of its own, never the player's save); a release does not, and there this says so and ends.
//   tests/web.sh ground
import { open, judge, num } from './lib.mjs';
const [folder, out] = process.argv.slice(2);
const { ok, end } = judge();
const g = await open(folder, { size: { width: 1280, height: 720 } });
const qa = async () => { await g.page.evaluate(() => document.dispatchEvent(new Event('visibilitychange'))); await g.page.waitForTimeout(250);
  const t = await g.page.evaluate(() => localStorage.getItem('user://quadrillion-corn-3d_qa1.json')); return t ? JSON.parse(t).rules : null; };
const key = async (k, wait = 350) => { await g.page.keyboard.press(k); await g.page.waitForTimeout(wait); };
await g.page.goto(g.page.url().split('?')[0] + '?qa=tools'); await g.page.waitForTimeout(5000);
let s = await qa();
if (process.env.RELEASE === '1') { ok(s === null, 'a release gives no tool for the asking: nothing to try here'); await g.close(); end(); }
else {
  ok(s && s.held === 'hand', `a QA run begins with the hand (${s?.held})`);
  await key('q', 700);                                      // the page of all tools: the five, reapers, lance, scythe, spark, disc
  await g.page.screenshot({ path: `${out}/1_page_of_thirteen.png` });
  for (let i = 0; i < 10; i++) await key('ArrowRight', 150);
  await key('f', 600);
  s = await qa();
  ok(s.held === 'harvest_roller', `ten steps to the right on the page and the striking key: the roller is in the hand (${s.held})`);
  // A browser without a graphics card runs the farm slower than the clock, and how much slower depends on what else the machine does: nothing here
  // waits for a number of seconds. The keys are held until the farm says what was waited for, or for a minute.
  const until = async (done, most = 40) => { let n = 0; for (; n < most; n++) { await g.page.waitForTimeout(700); s = await qa(); if (done(s)) break; } return n < most; };
  let before = s.harvested;
  const t0 = num(s.tick);
  await g.page.keyboard.press('f'); await g.page.waitForTimeout(600);      // set going: nobody holds a button to walk
  await g.page.keyboard.down('w');
  const rolled = await until((q) => q.harvested > before + 1 || num(q.tick) - t0 > 110);      // up to the corn and a little into it: farther on is the enclosure's gate, and before it a press is the gate's
  await g.page.screenshot({ path: `${out}/2_rolled.png` });
  await g.page.keyboard.up('w'); await g.page.waitForTimeout(300);
  s = await qa();
  ok(rolled && s.harvested > before + 1 && s.spinning !== false, `set going with one press and walked on (${num(s.tick) - t0} ticks of the farm): the roller cut ${s.harvested - before} plants on the way`);
  await key('q', 700); await key('ArrowRight', 150); await key('f', 600);
  s = await qa();
  ok(s.held === 'petal_burst', `one more to the right: the petals (${s.held})`);
  before = s.harvested;
  await g.page.keyboard.down('f');
  const burst = await until((q) => q.harvested > before + 3);
  await g.page.screenshot({ path: `${out}/3_petals.png` });
  await g.page.keyboard.up('f'); await g.page.waitForTimeout(300);
  s = await qa();
  ok(burst, `with the key held the bursts cut ${s.harvested - before} plants`);
  await key('q', 700); await key('ArrowRight', 150); await key('f', 600);
  s = await qa();
  ok(s.held === 'quake_ring' && Object.keys(s.wave ?? {}).length === 0, `one more: the quake ring (${s.held})`);
  before = s.harvested;
  await g.page.waitForTimeout(800);
  await g.page.keyboard.down('f');
  let out_once = false;                                    // three waves cut a plant, and a wave rests for nearly three seconds of the farm: the key is held until corn has fallen
  const shaken = await until((q) => { out_once = out_once || Object.keys(q.wave ?? {}).length > 0; return q.harvested > before + 5; }, 110);
  await g.page.screenshot({ path: `${out}/4_quake.png` });
  await g.page.keyboard.up('f'); await g.page.waitForTimeout(300);
  s = await qa();
  ok(shaken, `with the key held the waves cut ${s.harvested - before} plants round the player (a wave was ${out_once ? 'seen going out' : 'not caught in the air by this look'})`);
  ok(Object.keys(s.tools).length === 0, 'and nothing is owned by it: a QA run gives the use, not the tool');
  ok(g.errors.length === 0, `no error in the console ${JSON.stringify(g.errors.slice(0, 3))}`);
  await g.close(); end();
}
