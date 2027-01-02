// The tools beyond the five in a browser, with the keys (#297): taken from the page of all tools, and used. A build under test gives them for the asking
// (?qa=tools: a run of its own, never the player's save); a release does not, and there this says so and ends.
//   tests/web.sh arsenal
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
  await key('q', 700);                                      // the page of all tools: hand, rake, vacuum, gun, rocket, reapers, lance
  await g.page.screenshot({ path: `${out}/1_page_of_seven.png` });
  for (let i = 0; i < 5; i++) await key('ArrowRight', 150);
  await key('f', 600);
  s = await qa();
  ok(s.held === 'orbit_reapers' && s.spare === 'orbit_reapers', `five steps to the right on the page and the striking key: the reapers are in the hand (${s.held})`);
  await key('f', 500);                                      // set going
  const before = s.harvested;
  await g.page.keyboard.down('w'); await g.page.waitForTimeout(6000); await g.page.keyboard.up('w');
  await g.page.screenshot({ path: `${out}/2_walked_with_the_reapers.png` });
  s = await qa();
  ok(s.harvested > before + 10, `walking for six seconds with them turning cuts corn: ${s.harvested - before} plants, and ${Object.keys(s.tools).length === 0 ? 'nothing is owned by it' : 'SOMETHING IS OWNED'}`);
  await key('1', 500); await key('6', 500);
  s = await qa();
  ok(s.held === 'orbit_reapers', '1 is the hand and 6 the tool to spare');
  await key('q', 700); for (let i = 0; i < 1; i++) await key('ArrowRight', 150); await key('f', 600);
  s = await qa();
  ok(s.held === 'solar_lance', `one more to the right: the lance (${s.held})`);
  await g.page.keyboard.down('l'); await g.page.waitForTimeout(1500); await g.page.keyboard.up('l');      // turned away from the fence the walk ended at: before its gate a press is the gate's
  await g.page.keyboard.down('s'); await g.page.waitForTimeout(700); await g.page.keyboard.up('s');
  const cut = s.harvested;
  await key('f', 400);
  await g.page.screenshot({ path: `${out}/3_pulse.png` });
  await g.page.waitForTimeout(1500);
  s = await qa();
  ok(s.harvested > cut && num(s.lance_at) > num(s.tick), `the striking key sends one pulse: ${s.harvested - cut} plants, and the lance rests (${num(s.lance_at) - num(s.tick)} ticks)`);
  const then = s.harvested;
  await key('f', 300); await key('f', 300); await g.page.waitForTimeout(800);
  s = await qa();
  ok(s.harvested === then, 'pressed again while it rests, nothing more is cut');
  await g.page.screenshot({ path: `${out}/4_lane.png` });
  ok(g.errors.length === 0, `no error in the console ${JSON.stringify(g.errors.slice(0, 3))}`);
  await g.close(); end();
}
