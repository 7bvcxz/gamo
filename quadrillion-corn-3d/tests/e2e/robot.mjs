// Step 42 (#275): the harvest robot in the Web build, with keys and with a thumb (emulated: a desktop browser with touch, not a phone). FIXTURE: both farms
// are made by tests/e2e/robot_save.gd; what is pressed after that is pressed as a player presses it.   tests/web.sh robot
import { open, flush, judge, fingers, glassOf, num, KEY } from './lib.mjs';
import { spawnSync } from 'node:child_process';
import fs from 'node:fs'; import os from 'node:os'; import path from 'node:path';
const [folder, out] = process.argv.slice(2);
const { ok, end } = judge();
const make = (...args) => {
  const home = fs.mkdtempSync(path.join(os.tmpdir(), 'robot-'));
  const made = spawnSync('godot', ['--headless', '--path', process.cwd(), '--script', 'res://tests/e2e/robot_save.gd', ...(args.length ? ['--', ...args] : [])], { env: { ...process.env, XDG_DATA_HOME: home }, encoding: 'utf8', timeout: 120000 });
  const line = (made.stdout ?? '').split('\n').find((l) => l.startsWith('FIXTURE\t'));
  if (!line) { console.log(made.stdout, made.stderr); throw new Error('the fixture was not made'); }
  const text = fs.readFileSync(line.split('\t')[1], 'utf8');
  fs.rmSync(home, { recursive: true, force: true });
  return text;
};
const before = make(), field = make('field');
for (const phone of [false, true]) {
  const size = phone ? { width: 844, height: 390 } : { width: 1280, height: 720 }, who = phone ? 'thumb' : 'key';
  const { unit, W, H } = glassOf(size);
  for (const [what, text] of [['bought', before], ['called', field]]) {
    const g = await open(folder, { size, phone, scale: 1, init: `if (!localStorage.getItem(${JSON.stringify(KEY)})) localStorage.setItem(${JSON.stringify(KEY)}, ${JSON.stringify(text)});` });
    const wait = (ms) => g.page.waitForTimeout(ms);
    const cdp = phone ? await g.context.newCDPSession(g.page) : null;
    const hands = phone ? fingers((type, touchPoints) => cdp.send('Input.dispatchTouchEvent', { type, touchPoints }), () => unit) : null;
    const press = async (key, x, y) => { if (phone) { await hands.put(2, x, y); await wait(130); await hands.lift(2); } else if (key) { await g.page.keyboard.down(key); await wait(130); await g.page.keyboard.up(key); } else await g.page.mouse.click(x * unit, y * unit, { delay: 60 }); };
    const until = async (is, most = 90000) => { let s = await flush(g.page); for (const from = Date.now(); !is(s) && Date.now() - from < most;) { await wait(400); s = await flush(g.page); } return s; };
    const shot = (n) => g.page.screenshot({ path: `${out}/${who}_${what}_${n}.png` });
    await wait(700);
    let s = await flush(g.page);
    if (what === 'bought') {
      ok(!s.robot && num(s.cents) === 41000, `${who}: FIXTURE before the shed with $410, the robot is not the player's`);
      await shot('1_before'); await press('f', W - 130, H - 140); await wait(500);
      s = await flush(g.page);
      ok(s.robot && num(s.cents) === 11000 && s.bot, `${who}: one press before the shed buys it for $300, in the demo too ($${num(s.cents) / 100} left)`);
      s = await until((n) => num(n.bot.cut) >= 2);
      await shot('2_it_cuts');
      ok(num(s.bot.cut) >= 2 && num(s.bot.cargo) >= 2 && num(s.corn) === 0 && s.bot.work === 'f01', `${who}: nobody presses anything, and it has cut ${num(s.bot.cut)} in ${s.bot.work}: in its crate, not in the player's bag`);
      const was = s; await g.page.reload(); await wait(4500);
      s = await flush(g.page);
      ok(s.robot && num(s.bot.cut) >= num(was.bot.cut) && num(s.bot.cut) - num(was.bot.cut) < 30 && num(s.harvested) - num(s.bot.cut) === 100 && num(s.bot.cargo) + num(s.bot.brought) === num(s.bot.cut),
        `${who}: the page is loaded anew and it goes on: ${num(was.bot.cut)} -> ${num(s.bot.cut)} cut, ${num(s.bot.cargo)} in the crate, none lost and none twice`);
    } else {
      ok(s.robot && s.bot.work === 'f01', `${who}: FIXTURE it works in ${s.bot.work}, the player stands in another field`);
      const call = [W - 14 - 92 - 16 - 80 - 16 - 40, 72 + 46];      // left of the map's button
      await shot('1_the_button'); await press('r', ...call); await wait(400);
      s = await flush(g.page);
      ok(s.bot.work === 'f03', `${who}: called, it is on its way to ${s.bot.work}`);
      await shot('2_called');
      await press('Tab', W - 14 - 46, 72 + 46); await wait(900);
      const n = 7, side = Math.min(88, (W - 460) / n - 8), left = (W - n * (side + 8) + 8) / 2;
      await press('', left + 6 * (side + 8) + side / 2, 14 + side / 2); await wait(900);
      await shot('3_its_page');
      const wide = Math.min(520, W - 32), at = [(W + wide) / 2 - 12 - 42, H - 104 - 14 + 52];
      await press('', ...at); await wait(500); s = await flush(g.page);
      ok(s.bot.rests === true, `${who}: the button on its page lets it rest`);
      const there = String(s.bot.at.is ?? s.bot.at); await wait(1200); await shot('4_at_rest'); s = await flush(g.page);
      ok(String(s.bot.at.is ?? s.bot.at) === there, `${who}: at rest it stands still`);
      await press('', ...at); await wait(1500); s = await flush(g.page);
      ok(s.bot.rests === false && String(s.bot.at.is ?? s.bot.at) !== there, `${who}: and once more, and it goes on`);
    }
    ok(g.errors.length === 0, `${who} ${what}: nothing in the console went wrong ${JSON.stringify(g.errors.slice(0, 3))}`);
    await g.close();
  }
}
end();
