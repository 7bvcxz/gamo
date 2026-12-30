// Step 30 (#263): the map with fingers, in the Web build on a phone-shaped page (emulated: a desktop browser with touch, not a phone), in the
// world of regions (DEVELOPMENT: ?world=regions, a build under test only).   tests/web.sh map
// FIXTURE: the farm it begins with is made by tests/e2e/gate_save.gd (before the first gate, with one key). Everything after that is touch.
import { open, judge, num, fingers, glassOf } from './lib.mjs';
import { spawnSync } from 'node:child_process';
import fs from 'node:fs'; import os from 'node:os'; import path from 'node:path';
const [folder, out] = process.argv.slice(2);
const { ok, end } = judge();
const KEY = 'user://quadrillion-corn-3d_slot1-regions.json';
const home = fs.mkdtempSync(path.join(os.tmpdir(), 'map-'));
const made = spawnSync('godot', ['--headless', '--path', process.cwd(), '--script', 'res://tests/e2e/gate_save.gd'], { env: { ...process.env, XDG_DATA_HOME: home }, encoding: 'utf8' });
const line = (made.stdout ?? '').split('\n').find((l) => l.startsWith('FIXTURE\t'));
if (!line) { console.log(made.stdout, made.stderr); throw new Error('the fixture was not made'); }
const text = fs.readFileSync(line.split('\t')[1], 'utf8');
fs.rmSync(home, { recursive: true, force: true });
for (const size of [{ width: 844, height: 390 }, { width: 1024, height: 768 }]) {
  const g = await open(folder, { size, phone: true, scale: 1, query: '?world=regions',
    init: `if (!localStorage.getItem(${JSON.stringify(KEY)})) localStorage.setItem(${JSON.stringify(KEY)}, ${JSON.stringify(text)});` });
  const cdp = await g.context.newCDPSession(g.page);
  const { unit, W, H, turn } = glassOf(size);
  const { put, lift } = fingers((type, touchPoints) => cdp.send('Input.dispatchTouchEvent', { type, touchPoints }), () => unit, turn);
  const stick = [190, H - 200];
  const button = [W - 14 - 92 - 16 - 40, 72 + 46], shut = [W - 92 + 36, 12 + 36];      // the map's button left of the upgrades, and the map's own button
  const read = async () => { await g.page.evaluate(() => document.dispatchEvent(new Event('visibilitychange'))); await g.page.waitForTimeout(250);
    return g.page.evaluate((key) => { const t = localStorage.getItem(key); return t ? JSON.parse(t).rules : null; }, KEY); };
  const at = (v) => { const t = String(v.pos.is ?? v.pos).match(/-?[0-9.]+(e-?[0-9]+)?/g).map(Number); return [t[0], t[2]]; };
  const name = `${size.width}x${size.height}`;
  let s = await read();
  const from = at(s), yaw = num(s.yaw);
  await g.page.screenshot({ path: `${out}/${name}_1_the_button.png` });
  await put(1, ...button); await g.page.waitForTimeout(120); await lift(1); await g.page.waitForTimeout(700);
  await g.page.screenshot({ path: `${out}/${name}_2_the_map.png` });
  // with the map open: a thumb where the stick is, a finger dragged where the head is turned, a tap where the hand's button is
  await put(1, ...stick); await put(1, stick[0], stick[1] - 90); await put(2, W * 0.62, H * 0.5); for (let i = 1; i <= 8; i++) await put(2, W * 0.62 - i * 12, H * 0.5);
  await g.page.waitForTimeout(1500); await lift(2); await lift(1);
  await put(3, W - 130, H - 140); await g.page.waitForTimeout(150); await lift(3); await g.page.waitForTimeout(400);
  s = await read();
  ok(Math.hypot(at(s)[0] - from[0], at(s)[1] - from[1]) < 0.001 && Math.abs(num(s.yaw) - yaw) < 0.0001 && s.ledger.opened.length === 0 && s.tick > 60000,
    `${name}: a tap on the map's button; then a thumb on the stick, a finger dragged across and a tap on the hand's button do nothing to the game behind the map: nobody walked, the head did not turn, the gate was not opened, and the clock went on`);
  await put(4, ...shut); await g.page.waitForTimeout(120); await lift(4); await g.page.waitForTimeout(600);
  await g.page.screenshot({ path: `${out}/${name}_3_shut_again.png` });
  await put(1, ...stick); await put(1, stick[0], stick[1] + 90); await g.page.waitForTimeout(1200); await lift(1); await g.page.waitForTimeout(300);
  s = await read();
  ok(Math.hypot(at(s)[0] - from[0], at(s)[1] - from[1]) > 2.0 && Math.abs(num(s.yaw) - yaw) < 0.0001, `${name}: a tap on the map's own button shuts it, and the stick walks again (${Math.hypot(at(s)[0] - from[0], at(s)[1] - from[1]).toFixed(1)} m) without the head having turned`);
  ok(g.errors.length === 0, `${name}: nothing in the console went wrong${g.errors.length ? ': ' + g.errors.slice(0, 3).join(' | ') : ''}`);
  await g.close();
}
end();
