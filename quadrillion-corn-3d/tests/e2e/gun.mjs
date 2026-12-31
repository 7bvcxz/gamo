// Step 49 (#282): the popcorn gun in the Web build, with keys and with thumbs (emulated: a desktop browser with touch, not a phone). FIXTURE: a farm as 0.1.12
// wrote it (tests/e2e/drops_save.gd -- gun): five popcorn loaded, forty corn in the bag. What was loaded is fired first and costs nothing; then each shot is
// one corn, also when the page is loaded anew in the middle; and at the end there is nothing left to fire.   tests/web.sh gun
import { open, flush, judge, fingers, glassOf, num, KEY } from './lib.mjs';
import { spawnSync } from 'node:child_process';
import fs from 'node:fs'; import os from 'node:os'; import path from 'node:path';
const [folder, out] = process.argv.slice(2);
const { ok, end } = judge();
const home = fs.mkdtempSync(path.join(os.tmpdir(), 'gun-'));
const made = spawnSync('godot', ['--headless', '--path', process.cwd(), '--script', 'res://tests/e2e/drops_save.gd', '--', 'gun'], { env: { ...process.env, XDG_DATA_HOME: home }, encoding: 'utf8', timeout: 120000 });
const line = (made.stdout ?? '').split('\n').find((l) => l.startsWith('FIXTURE\t'));
if (!line) { console.log(made.stdout, made.stderr); throw new Error('the fixture was not made'); }
const old = fs.readFileSync(line.split('\t')[1], 'utf8'), before = JSON.parse(old).rules;
fs.rmSync(home, { recursive: true, force: true });
ok(!('clip' in before) && num(before.ammo) === 5 && num(before.corn) === 40, 'FIXTURE: a farm of before, five popcorn loaded and forty corn in the bag');
await Promise.all([false, true].map(async (phone) => {
  const size = phone ? { width: 844, height: 390 } : { width: 1280, height: 720 }, who = phone ? 'thumbs' : 'keys';
  const { unit, W, H } = glassOf(size);
  const g = await open(folder, { size, phone, scale: 1, init: `if (!localStorage.getItem(${JSON.stringify(KEY)})) localStorage.setItem(${JSON.stringify(KEY)}, ${JSON.stringify(old)});` });
  const wait = (ms) => g.page.waitForTimeout(ms), shot = (n) => g.page.screenshot({ path: `${out}/${who}_${n}.png` });
  const cdp = phone ? await g.context.newCDPSession(g.page) : null;
  const hands = phone ? fingers((type, touchPoints) => cdp.send('Input.dispatchTouchEvent', { type, touchPoints }), () => unit) : null;
  const strike = async (down) => { if (phone) { if (down) await hands.put(2, W - 130, H - 140); else await hands.lift(2); } else if (down) await g.page.keyboard.down('f'); else await g.page.keyboard.up('f'); };
  const rows = [], look = async () => { const s = await flush(g.page); rows.push([num(s.ammo), num(s.corn)]); return s; };
  const until = async (is, most = 60000) => { let s = await look(); for (const from = Date.now(); !is(s) && Date.now() - from < most;) { await wait(60); s = await look(); } return s; };
  await wait(600);
  let s = await look();
  ok(s.held === 'gun' && num(s.ammo) === 5 && num(s.clip) === 5 && num(s.corn) === 40, `${who}: all that was loaded is loaded, and ready`);
  await shot('1_in_the_hand');
  await strike(true); s = await until((n) => num(n.corn) <= 34); await shot('2_shooting'); await strike(false);
  await wait(300); s = await look();
  const kept = num(s.corn);
  await g.page.reload(); await wait(4500); s = await look();
  ok(num(s.corn) === kept && num(s.ammo) === 0, `${who}: loaded anew in the middle of it: ${num(s.corn)} corn, as before`);
  await strike(true); s = await until((n) => num(n.corn) === 0); await wait(1500); s = await look(); await strike(false);
  await shot('3_empty');
  const first = rows.filter(([a]) => a > 0);
  ok(first.every(([, c]) => c === 40), `${who}: no corn is taken while there is popcorn of before: ${JSON.stringify(first.at(-1))}`);
  ok(rows.every(([a, c], i) => i === 0 || (a <= rows[i - 1][0] && c <= rows[i - 1][1])) && num(s.corn) === 0 && num(s.ammo) === 0, `${who}: both only grow less, and end at nothing`);
  ok(num(s.popcorn) === num(before.popcorn) && num(s.harvested) === num(before.harvested) && num(s.cents) === num(before.cents), `${who}: the popcorn in the bag, the field and the money are as they were`);
  ok(g.errors.length === 0, `${who}: nothing in the console went wrong ${JSON.stringify(g.errors.slice(0, 3))}`);
  await g.close();
}));
end();
