// Step 48 (#281): the way of corn, popcorn and money through the hub, in the Web build, with keys and with thumbs (emulated: a desktop browser with touch, not a
// phone). What is asked: that what is seen on its way is there already, whatever happens to the page meanwhile; and what a large sale sends to the speakers.
// FIXTURE: the farms are made by tests/e2e/flow_save.gd; what is pressed after that is pressed as a player presses it.   tests/web.sh flow
import { open, flush, judge, fingers, glassOf, num, KEY, TAP } from './lib.mjs';
import { spawnSync } from 'node:child_process';
import fs from 'node:fs'; import os from 'node:os'; import path from 'node:path';
const [folder, out] = process.argv.slice(2);
const { ok, end } = judge();
const make = (how) => {
  const home = fs.mkdtempSync(path.join(os.tmpdir(), 'flow-'));
  const made = spawnSync('godot', ['--headless', '--path', process.cwd(), '--script', 'res://tests/e2e/flow_save.gd', '--', how], { env: { ...process.env, XDG_DATA_HOME: home }, encoding: 'utf8', timeout: 120000 });
  const line = (made.stdout ?? '').split('\n').find((l) => l.startsWith('FIXTURE\t'));
  if (!line) { console.log(made.stdout, made.stderr); throw new Error('the fixture was not made'); }
  const text = fs.readFileSync(line.split('\t')[1], 'utf8');
  fs.rmSync(home, { recursive: true, force: true });
  return text;
};
const farms = { small: make('small'), large: make('large') };
const play = async (phone, how) => {
  const size = phone ? { width: 844, height: 390 } : { width: 1280, height: 720 }, who = `${phone ? 'thumbs' : 'keys'}, ${how}`;
  const { unit, H } = glassOf(size);
  const g = await open(folder, { size, phone, scale: 1, init: `(${TAP})(); if (!localStorage.getItem(${JSON.stringify(KEY)})) localStorage.setItem(${JSON.stringify(KEY)}, ${JSON.stringify(farms[how])});` });
  const wait = (ms) => g.page.waitForTimeout(ms), shot = (n) => g.page.screenshot({ path: `${out}/${phone ? 'thumbs' : 'keys'}_${how}_${n}.png` });
  const cdp = await g.context.newCDPSession(g.page);
  const hands = phone ? fingers((type, touchPoints) => cdp.send('Input.dispatchTouchEvent', { type, touchPoints }), () => unit) : null;
  const walk = async (down) => { if (phone) { if (down) { await hands.put(1, 190, H - 200); await hands.put(1, 190, H - 290); } else await hands.lift(1); } else if (down) await g.page.keyboard.down('w'); else await g.page.keyboard.up('w'); };
  const until = async (is, most = 60000) => { let s = await flush(g.page); for (const from = Date.now(); !is(s) && Date.now() - from < most;) { await wait(120); s = await flush(g.page); } return s; };
  return { g, cdp, who, wait, shot, walk, until };
};
const levels = async (p) => (await p.g.page.evaluate(() => window.__read())).reduce((a, b) => (b[1] > a[1] ? b : a), [0, 0]);
const all = (s) => num(s.corn) + num(s.hopper) + num(s.popping) * 10 + (num(s.tray) + num(s.popcorn) + num(s.sold)) * 10;
await Promise.all([false, true].map(async (phone) => {
  {
    const p = await play(phone, 'small');
    let s = await flush(p.g.page); const had = all(s);
    ok(num(s.corn) === 23 && num(s.tray) === 5 && num(s.popcorn) === 0, `${p.who}: FIXTURE 23 corn in the bag and five popcorn in the machine`);
    await p.walk(true); s = await p.until((n) => num(n.corn) < 23); await p.walk(false);
    ok(num(s.corn) === 3 && num(s.popcorn) === 3 && num(s.tray) === 2 && all(s) === had, `${p.who}: in the first moment twenty corn are in the machine and three popcorn in the hand, and two wait (${num(s.corn)}, ${num(s.popcorn)}, ${num(s.tray)})`);
    await p.shot('1_on_its_way');
    await p.g.page.reload(); await p.wait(4500); s = await flush(p.g.page);      // while it is still seen to fly
    ok(num(s.corn) === 3 && num(s.popcorn) === 3 && all(s) === had, `${p.who}: the page loaded anew in the middle of it has all of it`);
    await p.shot('2_loaded_anew');
    ok(p.g.errors.length === 0, `${p.who}: no error in the console ${JSON.stringify(p.g.errors.slice(0, 3))}`);
    await p.g.close();
  }
  {
    const p = await play(phone, 'large');
    let s = await flush(p.g.page); const before = num(s.cents);
    ok(num(s.popcorn) === 500, `${p.who}: FIXTURE 500 popcorn in the hands`);
    await levels(p); const begun = () => p.g.page.evaluate(() => window.__begun), from = await begun();
    await p.walk(true); s = await p.until((n) => num(n.popcorn) === 0); await p.walk(false);
    const paid = num(s.cents) - before;
    ok(paid >= 500000 && num(s.sold) === 500, `${p.who}: all of it is paid at once: $${paid / 100}`);
    await p.shot('1_over_the_counter');
    // the browser puts the page away in the middle of it, and takes it out again
    await p.cdp.send('Page.setWebLifecycleState', { state: 'frozen' }); await p.wait(1200); await p.cdp.send('Page.setWebLifecycleState', { state: 'active' });
    const at = (await flush(p.g.page)).tick; await p.until((n) => n.tick >= at + 100); await p.shot('2_after_it');
    s = await flush(p.g.page); const heard = await levels(p), sounds = (await begun()) - from;
    ok(num(s.cents) - before === paid && num(s.sold) === 500 && num(s.popcorn) === 0, `${p.who}: put away in the middle of it and taken out again: the same $${paid / 100}, once`);
    ok(heard[1] > 0.05 && heard[1] < 0.98 && sounds <= 90, `${p.who}: it is heard (peak ${heard[1].toFixed(3)}), nothing clips, and ${sounds} sounds began in all`);
    ok(p.g.errors.length === 0, `${p.who}: no error in the console ${JSON.stringify(p.g.errors.slice(0, 3))}`);
    await p.g.close();
  }
}));
end();
