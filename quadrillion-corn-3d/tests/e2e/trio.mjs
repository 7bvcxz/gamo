// The scythe, the spark and the disc in a browser, with the keys (#298): each taken from the page of all tools, and used. A build under test gives
// them for the asking (?qa=tools: a run of its own, never the player's save); a release does not, and there this says so and ends.
//   tests/web.sh trio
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
  await g.page.screenshot({ path: `${out}/1_page_of_ten.png` });
  for (let i = 0; i < 7; i++) await key('ArrowRight', 150);
  await key('f', 600);
  s = await qa();
  ok(s.held === 'crescent_scythe', `seven steps to the right on the page and the striking key: the scythe is in the hand (${s.held})`);
  // A browser without a graphics card runs the farm slower than the clock, and how much slower depends on what else the machine does: nothing here
  // waits for a number of seconds. The keys are held until the farm says what was waited for, or for a minute.
  const until = async (done, most = 40) => { let n = 0; for (; n < most; n++) { await g.page.waitForTimeout(700); s = await qa(); if (done(s)) break; } return n < most; };
  let before = s.harvested;
  const t0 = num(s.tick);
  await g.page.keyboard.down('w');                          // seventy ticks of walking: up to the corn, and not as far as the enclosure's gate
  await until((q) => num(q.tick) - t0 >= 70);
  await g.page.keyboard.up('w');
  await g.page.keyboard.down('f');
  const swept = await until((q) => q.harvested > before + 5);
  await g.page.screenshot({ path: `${out}/2_swept.png` });
  await g.page.keyboard.up('f'); await g.page.waitForTimeout(300);
  s = await qa();
  ok(swept, `seventy ticks of walking and the striking key held (${num(s.tick) - t0} ticks of the farm in all): the sweeps cut ${s.harvested - before} plants`);
  await key('q', 700); await key('ArrowRight', 150); await key('f', 600);
  s = await qa();
  ok(s.held === 'chain_spark', `one more to the right: the spark (${s.held})`);
  before = s.harvested;
  await g.page.keyboard.down('f');                          // standing: walked on, one comes to the enclosure's gate, and before it a press is the gate's
  const sparked = await until((q) => q.harvested > before + 3);
  await g.page.screenshot({ path: `${out}/3_spark.png` });
  await g.page.keyboard.up('f'); await g.page.waitForTimeout(300);
  s = await qa();
  ok(sparked, `with the key held the sparks at the corn ahead cut ${s.harvested - before} plants`);
  await key('q', 700); await key('ArrowRight', 150); await key('f', 600);
  s = await qa();
  ok(s.held === 'returning_disc' && Object.keys(s.flung ?? {}).length === 0, `one more: the disc, in the hand (${s.held})`);
  before = s.harvested;
  await g.page.waitForTimeout(800);                         // the hand has taken it up
  await g.page.keyboard.down('f');                          // kept down until it is out: the disc is thrown once all the same
  let thrown = false;
  for (let i = 0; i < 25 && !thrown; i++) { await g.page.waitForTimeout(250); s = await qa(); thrown = Object.keys(s.flung ?? {}).length > 0; }
  await g.page.screenshot({ path: `${out}/4_disc_out.png` });
  await g.page.keyboard.up('f');
  ok(thrown, `the striking key throws it: it is in the air (${thrown ? num(s.flung.gone_m).toFixed(1) : '-'} m out)`);
  await key('f', 300);                                      // pressed again while it is out: nothing
  let waited = 0;
  for (; waited < 40; waited++) { await g.page.waitForTimeout(500); s = await qa(); if (Object.keys(s.flung ?? {}).length === 0) break; }
  ok(Object.keys(s.flung ?? {}).length === 0 && s.harvested > before + 5, `it is caught again (after ${((waited + 1) * 0.75).toFixed(1)} s of this browser's clock), and ${s.harvested - before} plants are cut along its way`);
  await g.page.screenshot({ path: `${out}/5_disc_back.png` });
  ok(Object.keys(s.tools).length === 0, 'and nothing is owned by it: a QA run gives the use, not the tool');
  ok(g.errors.length === 0, `no error in the console ${JSON.stringify(g.errors.slice(0, 3))}`);
  await g.close(); end();
}
