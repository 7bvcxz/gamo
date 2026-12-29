// QA access to the tools, asked for in the address (?qa=tools): a debug build gives it, in a run of its own; a release build does not.
//   tests/web.sh qa            RELEASE=1 tests/web.sh qa
import { open, flush, saved, judge, num } from './lib.mjs';
const [folder, out] = process.argv.slice(2);
const release = process.env.RELEASE === '1';
const { ok, end } = judge();
const g = await open(folder, { size: { width: 1280, height: 720 } });
const qa = () => g.page.evaluate(() => localStorage.getItem('user://quadrillion-corn-3d_qa1.json'));
let s = await flush(g.page);
ok(s.held === 'hand' && (await qa()) === null, 'without asking, the hand alone and no QA save');
await g.page.keyboard.press('Digit5'); await g.page.waitForTimeout(500);
s = await flush(g.page);
ok(s.held === 'hand', 'the 5 key gives no rocket to who has none');
const mine = s.tick;
await g.page.goto(g.page.url().split('?')[0] + '?qa=tools'); await g.page.waitForTimeout(5000);
await g.page.keyboard.press('Digit5'); await g.page.waitForTimeout(700);
await flush(g.page);
await g.page.screenshot({ path: `${out}/${release ? 'release' : 'debug'}_asked_for_qa.png` });
const its = await qa();
if (release) {
  s = await saved(g.page);
  ok(its === null, 'a release makes no QA run, whatever the address says');
  ok(s.held === 'hand' && Object.keys(s.tools).length === 0 && s.tick > mine, `it goes on with the player's own game, and the hand (tick ${mine} -> ${s.tick})`);
} else {
  const q = JSON.parse(its).rules;
  ok(q.held === 'rocket' && Object.keys(q.tools).length === 0 && num(q.cents) === 0, 'a debug build has the rocket in the hand, unpaid and not owned');
  s = await saved(g.page);
  ok(s.held === 'hand' && s.tick < mine + 600, "and the player's own save has not gone on");
}
await g.page.keyboard.press('Escape'); await g.page.waitForTimeout(600);
await g.page.screenshot({ path: `${out}/${release ? 'release' : 'debug'}_pause.png` });
ok(g.errors.length === 0, `no error in the console ${JSON.stringify(g.errors.slice(0, 3))}`);
await g.close(); end();
