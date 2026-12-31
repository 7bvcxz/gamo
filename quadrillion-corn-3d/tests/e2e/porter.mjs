// Step 51 (#284): the delivery robot in the Web build, with a key and with a thumb (emulated: a desktop browser with touch, not a phone). FIXTURE: the farm is made
// by tests/e2e/robot_save.gd -- porter, in a home of its own in the output folder; what is pressed after that is pressed as a player presses it.   tests/web.sh porter
import { open, flush, judge, fingers, glassOf, num, KEY } from './lib.mjs';
import { spawnSync } from 'node:child_process';
import fs from 'node:fs'; import path from 'node:path';
const [folder, out] = process.argv.slice(2);
const { ok, end } = judge();
const home = fs.mkdtempSync(path.join(path.resolve(out), 'home-'));
const made = spawnSync('godot', ['--headless', '--path', process.cwd(), '--script', 'res://tests/e2e/robot_save.gd', '--', 'porter'], { env: { ...process.env, XDG_DATA_HOME: home }, encoding: 'utf8', timeout: 60000 });
const line = (made.stdout ?? '').split('\n').find((l) => l.startsWith('FIXTURE\t'));
if (!line) { console.log(made.stdout, made.stderr); throw new Error('the fixture was not made'); }
const text = fs.readFileSync(line.split('\t')[1], 'utf8');
for (const phone of [false, true]) {
  const size = phone ? { width: 844, height: 390 } : { width: 1280, height: 720 }, who = phone ? 'thumb' : 'key';
  const { unit, W, H } = glassOf(size);
  const g = await open(folder, { size, phone, scale: 1, init: `if (!localStorage.getItem(${JSON.stringify(KEY)})) localStorage.setItem(${JSON.stringify(KEY)}, ${JSON.stringify(text)});` });
  const wait = (ms) => g.page.waitForTimeout(ms);
  const cdp = phone ? await g.context.newCDPSession(g.page) : null;
  const hands = phone ? fingers((type, touchPoints) => cdp.send('Input.dispatchTouchEvent', { type, touchPoints }), () => unit) : null;
  const press = async (key, x, y) => { if (phone) { await hands.put(2, x, y); await wait(130); await hands.lift(2); } else if (key) { await g.page.keyboard.down(key); await wait(130); await g.page.keyboard.up(key); } else await g.page.mouse.click(x * unit, y * unit); };
  const until = async (is, most = 60000) => { let s = await flush(g.page); for (const from = Date.now(); !is(s) && Date.now() - from < most;) { await wait(400); s = await flush(g.page); } return s; };
  const shot = (n) => g.page.screenshot({ path: `${out}/${who}_${n}.png` });
  // popcorn is made by the machine alone: what it made is in the tray, in a hand, in the bucket, or was sold
  const all = (s) => num(s.tray) + num(s.popcorn) + num(s.porter_bot?.cargo ?? 0) + num(s.sold) === num(s.made);
  await wait(700);
  let s = await flush(g.page);
  ok(s.robot && !s.porter && num(s.cents) === 76000 && num(s.made) === 12, `${who}: FIXTURE before the second robot with $760; 12 popcorn wait in the machine`);
  await shot('1_before'); await press('f', W - 130, H - 140); await wait(500);
  s = await flush(g.page);
  ok(s.porter && num(s.cents) === 1000, `${who}: one press buys it for $750`);
  s = await until((n) => num(n.porter_bot.cargo) > 0); await shot('2_it_takes');
  const was = s; await g.page.reload(); await wait(4500); s = await flush(g.page);
  ok(s.porter && all(s) && num(s.porter_bot.cargo) + num(s.sold) >= num(was.porter_bot.cargo), `${who}: the page is loaded anew in the middle of its round: ${num(s.porter_bot.cargo)} in its bucket, ${num(s.sold)} sold, none lost and none twice`);
  s = await until((n) => num(n.porter_bot.carried) >= 5); await shot('3_sold');
  ok(num(s.porter_bot.carried) >= 5 && num(s.cents) === 1000 + num(s.sold) * 1000 && all(s), `${who}: nobody presses anything, and it has sold ${num(s.porter_bot.carried)} for $${num(s.porter_bot.earned) / 100}`);
  await press('Tab', W - 14 - 46, 72 + 46); await wait(900);
  const n = 7, side = Math.min(88, (W - 460) / n - 8), left = (W - n * (side + 8) + 8) / 2;
  await press('', left + 6 * (side + 8) + side / 2, 14 + side / 2); await wait(900); await shot('4_their_page');
  const wide = Math.min(520, (W - 48) / 2);
  await press('', W / 2 + 8 + wide - 12 - 42, H - 104 - 14 + 52); await wait(500); s = await flush(g.page);
  ok(s.porter_bot.rests === true, `${who}: the button beside it lets it rest`);
  ok(g.errors.length === 0, `${who}: nothing in the console went wrong ${JSON.stringify(g.errors.slice(0, 3))}`);
  await g.close();
}
end();
