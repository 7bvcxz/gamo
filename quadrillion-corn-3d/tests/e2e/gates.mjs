// Step 26 (#259): the gate and the fence with fingers, in the Web build on a phone-shaped page (emulated: a desktop browser with touch, not a phone).   tests/web.sh gates        tests/web.sh gates nokey
// FIXTURE: the farm it begins with is made by tests/e2e/gate_save.gd: before the first gate, with one key (or none). Everything after that is touch.
import { open, judge, num, fingers, glassOf } from './lib.mjs';
import { spawnSync } from 'node:child_process';
import fs from 'node:fs'; import os from 'node:os'; import path from 'node:path';
const [folder, out, how] = process.argv.slice(2);
const { ok, end } = judge();
const KEY = 'user://quadrillion-corn-3d_slot1.json';
const home = fs.mkdtempSync(path.join(os.tmpdir(), 'gate-'));
const made = spawnSync('godot', ['--headless', '--path', process.cwd(), '--script', 'res://tests/e2e/gate_save.gd', '--', ...(how === 'nokey' ? ['nokey'] : [])],
  { env: { ...process.env, XDG_DATA_HOME: home }, encoding: 'utf8' });      // tests/web.sh runs this in the game's folder
const line = (made.stdout ?? '').split('\n').find((l) => l.startsWith('FIXTURE\t'));
if (!line) { console.log(made.stdout, made.stderr); throw new Error('the fixture was not made'); }
const text = fs.readFileSync(line.split('\t')[1], 'utf8');
fs.rmSync(home, { recursive: true, force: true });
const size = { width: 844, height: 390 };
const g = await open(folder, { size, phone: true, scale: 1, 
  init: `if (!localStorage.getItem(${JSON.stringify(KEY)})) localStorage.setItem(${JSON.stringify(KEY)}, ${JSON.stringify(text)});` });
const cdp = await g.context.newCDPSession(g.page);
const { unit, W, H, turn } = glassOf(size);
const { put, lift } = fingers((type, touchPoints) => cdp.send('Input.dispatchTouchEvent', { type, touchPoints }), () => unit, turn);
const strike = [W - 130, H - 140], jump = [W - 108, H - 312], stick = [190, H - 200];
const read = async () => { await g.page.evaluate(() => document.dispatchEvent(new Event('visibilitychange'))); await g.page.waitForTimeout(250);
  return g.page.evaluate((key) => { const t = localStorage.getItem(key); return t ? JSON.parse(t).rules : null; }, KEY); };
let s = await read();
const at = (v) => { const t = String(v.pos.is ?? v.pos).match(/-?[0-9.]+(e-?[0-9]+)?/g).map(Number); return [t[0], t[2]]; };      // where the player stands: [x, z]
ok(s && s.ledger && s.ledger.opened.length === 0 && s.ledger.done.length === (how === 'nokey' ? 0 : 2), `the farm goes on before the first gate, ${how === 'nokey' ? 'without a key' : 'with one key'} (at ${JSON.stringify(at(s))})`);
await g.page.screenshot({ path: `${out}/01_before_the_gate.png` });
const corn = s.corn;
// a tap of the hand's button
await put(1, ...strike); await g.page.waitForTimeout(120); await lift(1);
await g.page.waitForTimeout(250);
await g.page.screenshot({ path: `${out}/02_tapped.png` });
await g.page.waitForTimeout(700);
s = await read();
if (how === 'nokey') {
  ok(s.ledger.opened.length === 0 && s.corn === corn && s.harvested === 12, 'a tap before the gate without a key: it stays shut, and nothing was cut or used');
  await put(1, ...stick); await put(1, stick[0], stick[1] - 90); await put(2, ...jump); await g.page.waitForTimeout(2500); await lift(2); await lift(1);
  s = await read();
  ok(at(s)[0] > -48.0 + 0.35 && s.ledger.crossed.length === 0, `the thumb pushes into the locked gate with the jump held: still before it (x ${at(s)[0].toFixed(2)})`);
  await g.page.screenshot({ path: `${out}/03_still_before_it.png` });
} else {
  ok(JSON.stringify(s.ledger.opened) === '["g1"]' && s.ledger.crossed.length === 0, 'a tap before the gate with the key: it is open, and not yet passed');
  await put(1, ...strike); await g.page.waitForTimeout(120); await lift(1); await g.page.waitForTimeout(400);
  s = await read();
  ok(s.ledger.opened.length === 1, 'a second tap opens nothing more');
  await g.page.screenshot({ path: `${out}/03_open.png` });
  // through it with the left thumb
  await put(1, ...stick); await put(1, stick[0], stick[1] - 90);
  for (const from = Date.now(); s.ledger.crossed.length === 0 && Date.now() - from < 20000;) s = await read();
  await lift(1);
  await g.page.screenshot({ path: `${out}/04_through_the_gate.png` });
  await g.page.waitForTimeout(500);
  s = await read();
  ok(JSON.stringify(s.ledger.crossed) === '["g1"]' && at(s)[0] < -48.0, `the thumb on the stick walks through: the gate is passed (x ${at(s)[0].toFixed(2)})`);
  // aside along the fence, then backwards at it with the jump button: over, into Homestead
  await put(1, ...stick); await put(1, stick[0] - 90, stick[1]);
  for (const from = Date.now(); Math.abs(at(s)[1] + 55.2) < 3.0 && Date.now() - from < 20000;) { await g.page.waitForTimeout(60); s = await read(); }      // by the way walked, not by the clock: a busy machine plays slower
  await lift(1); await g.page.waitForTimeout(300);
  s = await read();
  const aside = at(s);
  ok(Math.abs(aside[1] + 55.2) > 2.8, `the thumb to the left walks along the fence, away from the gate (z ${aside[1].toFixed(2)})`);
  await put(1, ...stick); await put(1, stick[0], stick[1] + 90); await g.page.waitForTimeout(1500); await lift(1); await g.page.waitForTimeout(300);
  s = await read();
  ok(at(s)[0] < -48.0 - 0.35, `backwards into the low fence without the jump button: it holds (x ${at(s)[0].toFixed(2)})`);
  await put(1, ...stick); await put(1, stick[0], stick[1] - 90); await g.page.waitForTimeout(250); await lift(1); await g.page.waitForTimeout(200);      // a step away from it
  s = await read();
  const far = -48.0 - at(s)[0];
  await put(1, ...stick); await put(1, stick[0], stick[1] + 90);
  await g.page.waitForTimeout(Math.max(0, (far - 1.4) / 4.6 * 1000));
  await put(2, ...jump); await g.page.waitForTimeout(150);
  await g.page.screenshot({ path: `${out}/05_over_the_fence.png` });
  await g.page.waitForTimeout(700); await lift(2); await lift(1); await g.page.waitForTimeout(300);
  s = await read();
  ok(at(s)[0] > -48.0 + 0.35, `backwards at it from ${far.toFixed(2)} m with the jump button: over, into Homestead (x ${at(s)[0].toFixed(2)})`);
  await g.page.screenshot({ path: `${out}/06_in_homestead_again.png` });
  // and the same forwards, into the Hills again
  const near = at(s)[0] + 48.0;
  await put(1, ...stick); await put(1, stick[0], stick[1] - 90);
  await g.page.waitForTimeout(Math.max(0, (near - 1.4) / 4.6 * 1000));
  await put(2, ...jump); await g.page.waitForTimeout(850); await lift(2); await lift(1); await g.page.waitForTimeout(300);
  s = await read();
  ok(at(s)[0] < -48.0 - 0.35, `and forwards over it again, into the Hills (x ${at(s)[0].toFixed(2)})`);
  // the page is loaded again: what was opened and passed is kept
  await g.page.reload(); await g.leave('tap'); await g.page.waitForTimeout(600);
  s = await read();
  ok(JSON.stringify(s.ledger.opened) === '["g1"]' && JSON.stringify(s.ledger.crossed) === '["g1"]' && at(s)[0] < -48.0, 'after the page was loaded again: the gate is open and passed, and the player is in the Hills');
  await g.page.screenshot({ path: `${out}/07_after_a_reload.png` });
}
ok(g.errors.length === 0, `nothing in the console went wrong${g.errors.length ? ': ' + g.errors.slice(0, 3).join(' | ') : ''}`);
await g.close();
end();
