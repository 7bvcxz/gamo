// Step 46 (#279): corn on the ground in the Web build, with keys and with thumbs (emulated: a desktop browser with touch, not a phone). FIXTURE: the farms are
// made by tests/e2e/drops_save.gd; what is pressed after that is pressed as a player presses it.   tests/web.sh drops
import { open, flush, judge, fingers, glassOf, num, KEY } from './lib.mjs';
import { spawnSync } from 'node:child_process';
import fs from 'node:fs'; import os from 'node:os'; import path from 'node:path';
const [folder, out] = process.argv.slice(2);
const { ok, end } = judge();
const make = (how) => {
  const home = fs.mkdtempSync(path.join(os.tmpdir(), 'drops-'));
  const made = spawnSync('godot', ['--headless', '--path', process.cwd(), '--script', 'res://tests/e2e/drops_save.gd', '--', how], { env: { ...process.env, XDG_DATA_HOME: home }, encoding: 'utf8', timeout: 120000 });
  const line = (made.stdout ?? '').split('\n').find((l) => l.startsWith('FIXTURE\t'));
  if (!line) { console.log(made.stdout, made.stderr); throw new Error('the fixture was not made'); }
  const text = fs.readFileSync(line.split('\t')[1], 'utf8');
  fs.rmSync(home, { recursive: true, force: true });
  return text;
};
const rake = make('rake'), before = JSON.parse(rake).rules;
await Promise.all([false, true].map(async (phone) => {
  const size = phone ? { width: 844, height: 390 } : { width: 1280, height: 720 }, who = phone ? 'thumbs' : 'keys';
  const { unit, W, H } = glassOf(size);
  const g = await open(folder, { size, phone, scale: 1, init: `if (!localStorage.getItem(${JSON.stringify(KEY)})) localStorage.setItem(${JSON.stringify(KEY)}, ${JSON.stringify(rake)});` });
  const wait = (ms) => g.page.waitForTimeout(ms), shot = (n) => g.page.screenshot({ path: `${out}/${who}_${n}.png` });
  const cdp = phone ? await g.context.newCDPSession(g.page) : null;
  const hands = phone ? fingers((type, touchPoints) => cdp.send('Input.dispatchTouchEvent', { type, touchPoints }), () => unit) : null;
  const strike = async (down) => { if (phone) { if (down) await hands.put(2, W - 130, H - 140); else await hands.lift(2); } else if (down) await g.page.keyboard.down('f'); else await g.page.keyboard.up('f'); };
  const walk = async (down) => { if (phone) { if (down) { await hands.put(1, 190, H - 200); await hands.put(1, 190, H - 290); } else await hands.lift(1); } else if (down) await g.page.keyboard.down('w'); else await g.page.keyboard.up('w'); };
  const until = async (is, most = 60000) => { let s = await flush(g.page); for (const from = Date.now(); !is(s) && Date.now() - from < most;) { await wait(250); s = await flush(g.page); } return s; };
  const fell = (s) => num(s.harvested) - num(before.harvested);
  await wait(600);
  let s = await flush(g.page);
  ok(num(s.corn) === 0 && s.held === 'rake' && !s.lying, `${who}: FIXTURE a rake in the hand, an empty bag, nothing on the ground`);
  await strike(true); s = await until((n) => fell(n) >= 9); await strike(false);
  await shot('1_cut');
  s = await until((n) => n.falling.length === 0 && n.lying);
  ok(fell(s) === 9 && num(s.corn) === 0 && Object.keys(s.lying).join() === 'f01', `${who}: a stroke of the rake cuts ${fell(s)}, and all of it lies on the ground: ${num(s.corn)} in the bag`);
  await shot('2_it_lies');
  const lay = JSON.stringify(s.lying);
  await g.page.reload(); await wait(4500); s = await flush(g.page);
  ok(JSON.stringify(s.lying) === lay && num(s.corn) === 0 && fell(s) === 9, `${who}: the page is loaded anew, and the same corn lies in the same places`);
  await walk(true); s = await until((n) => num(n.corn) >= 3); await shot('3_picked_up'); s = await until((n) => num(n.corn) >= 9, 8000); await walk(false);
  ok(num(s.corn) >= 5 && num(s.corn) <= 9 && fell(s) === 9, `${who}: walking over it takes it up without a press (${num(s.corn)} of 9), and cuts nothing`);
  // with a full bag the rake goes on, and what it cuts stays
  await strike(true); await walk(true); s = await until((n) => num(n.corn) === 10 && fell(n) >= 18, 40000); await strike(false); await walk(false);
  s = await until((n) => n.falling.length === 0);
  ok(num(s.corn) === 10 && fell(s) >= 18 && s.lying, `${who}: with ten in a bag for ten it still cuts (${fell(s)}), and the rest lies there`);
  await shot('4_a_full_bag');
  ok(g.errors.length === 0, `${who}: nothing in the console went wrong ${JSON.stringify(g.errors.slice(0, 3))}`);
  await g.close();
}));
end();
