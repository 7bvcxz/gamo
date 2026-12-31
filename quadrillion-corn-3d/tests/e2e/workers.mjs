// Step 50 (#283): the robot as the page really sends it to the speakers, measured on the audio thread: to the left and to the right, beside a player who
// cuts, silent while the game stands, while nobody looks at the page and when it is turned off; how many sounds begin (each copies all of itself: a loop
// that began anew in every tick once ate a phone's memory); after the page is loaded anew; and how fast it runs.   tests/web.sh workers
// FIXTURE: tests/e2e/robot_save.gd sets the robot at its work and the player beside it. Emulated: the thumb is a desktop browser's touch.
import { open, flush, judge, TAP, num, KEY } from './lib.mjs';
import { spawnSync } from 'node:child_process';
import fs from 'node:fs'; import os from 'node:os'; import path from 'node:path';
const [folder, out] = process.argv.slice(2);
const { ok, end } = judge(), SET = 'user://quadrillion-corn-3d_settings.json';
// a page nobody looks at is given no frames by the browser: here the test keeps them back, since a headless one always looks
const FRAMES = () => { const real = window.requestAnimationFrame.bind(window); window.__held = null; window.requestAnimationFrame = (f) => { if (window.__held) { window.__held.push(f); return 0; } return real(f); }; };
const make = (...args) => {
  const home = fs.mkdtempSync(path.join(os.tmpdir(), 'workers-'));
  const made = spawnSync('godot', ['--headless', '--path', process.cwd(), '--script', 'res://tests/e2e/robot_save.gd', '--', ...args], { env: { ...process.env, XDG_DATA_HOME: home }, encoding: 'utf8', timeout: 120000 });
  const line = (made.stdout ?? '').split('\n').find((l) => l.startsWith('FIXTURE\t')); if (!line) { console.log(made.stdout, made.stderr); throw new Error('the fixture was not made'); }
  const text = fs.readFileSync(line.split('\t')[1], 'utf8'); fs.rmSync(home, { recursive: true, force: true }); return text;
};
const run = async (name, side, phone, set = {}) => {
  const save = make('beside', side), all = {};
  const g = await open(folder, { size: phone ? { width: 844, height: 390 } : { width: 960, height: 540 }, phone, init: `(${TAP})(); (${FRAMES})(); if (!sessionStorage.getItem('f')) { sessionStorage.setItem('f', '1'); localStorage.setItem(${JSON.stringify(KEY)}, ${JSON.stringify(save)}); localStorage.setItem('${SET}', '${JSON.stringify({ look: 1, sound: true, music: false, ...set })}'); }` });
  const p = g.page, wait = (ms) => p.waitForTimeout(ms);
  const read = async () => (await p.evaluate(() => window.__read())).reduce((a, b) => (b[1] > a[1] ? b : a), [0, 0, 0, 0]);
  const hear = async (what, ms) => { const t0 = num((await flush(p)).tick); await wait(250); const from = await p.evaluate(() => window.__begun); await read(); await wait(ms); const [l, peak, r, s] = await read(), began = (await p.evaluate(() => window.__begun)) - from, t1 = num((await flush(p)).tick);
    all[what] = { left: +l.toFixed(4), right: +r.toFixed(4), peak: +peak.toFixed(3), s: +s.toFixed(1), began, ticks: t1 - t0 }; console.log('WORKERS', name, what, JSON.stringify(all[what])); return all[what]; };
  const until = async (is, most = 60000) => { let s = await flush(p); for (const t = Date.now(); !is(s) && Date.now() - t < most;) { await wait(300); s = await flush(p); } return s; };
  if (!phone) await p.keyboard.press('ShiftLeft'); await wait(600);
  const s0 = await flush(p); ok(s0.robot && num(s0.bot.cargo) >= 9, `${name}: FIXTURE the robot cuts to the ${side} (${num(s0.bot.cargo)} in its crate)`);
  const xy = (v, a, b) => { const q = Buffer.from(v.bytes, 'base64'); return [q.readFloatLE(a), q.readFloatLE(b)]; }, me = xy(s0.pos, 4, 12), it = xy(s0.bot.at, 4, 8), gap = Math.hypot(me[0] - it[0], me[1] - it[1]);
  ok(gap < 4, `${name}: and is near by: ${gap.toFixed(1)} m`);      // who is set down elsewhere hears nothing, and it is not the robot's fault
  await hear('at_work', 3500); await p.screenshot({ path: `${out}/${name}.png` });
  if (!phone) { await p.keyboard.down('KeyF'); await hear('both_cut', 5000); await p.keyboard.up('KeyF'); }
  if (!phone) await p.keyboard.press('Escape'); else await p.evaluate(() => { window.__held = []; Object.defineProperty(document, 'hidden', { value: true, configurable: true }); document.dispatchEvent(new Event('visibilitychange')); });
  await wait(900); await hear(phone ? 'nobody_looks' : 'game_stands', 1500);
  if (!phone) await p.keyboard.press('Escape'); else await p.evaluate(() => { const held = window.__held; window.__held = null; Object.defineProperty(document, 'hidden', { value: false, configurable: true }); document.dispatchEvent(new Event('visibilitychange')); held.forEach((f) => window.requestAnimationFrame(f)); });
  await wait(600); await hear('goes_on', 2500);
  await p.reload(); if (!phone) await p.keyboard.press('ShiftLeft'); await wait(800); await hear('loaded_anew', 2500);
  const s = await until((x) => num(x.bot.cut) > num(s0.bot.cut) + 1); ok(num(s.bot.cut) > num(s0.bot.cut), `${name}: it cuts on all the while (${num(s0.bot.cut)} -> ${num(s.bot.cut)})`);
  ok(g.errors.length === 0, `${name}: nothing in the console went wrong ${JSON.stringify(g.errors.slice(0, 3))}`); await g.close(); return all;
};
const [left, right, off] = await Promise.all([run('left', 'left', false), run('right', 'right', true), run('off', 'left', false, { sound: false })]);
ok(left.at_work.left > 1.25 * left.at_work.right, `what is to the left is heard on the left (${left.at_work.left}, ${left.at_work.right})`);
ok(right.at_work.right > 1.25 * right.at_work.left, `and on the right what is to the right (${right.at_work.left}, ${right.at_work.right})`);
ok(left.game_stands.peak === 0 && right.nobody_looks.peak === 0, `not a sample while the game stands, nor while nobody looks at the page (${left.game_stands.peak}, ${right.nobody_looks.peak})`);
ok(left.goes_on.peak > 0.03 && right.goes_on.peak > 0.03 && left.loaded_anew.peak > 0.03 && right.loaded_anew.peak > 0.03, `it is heard again when the game goes on, and after the page is loaded anew (${left.goes_on.peak}, ${right.goes_on.peak}; ${left.loaded_anew.peak}, ${right.loaded_anew.peak})`);
const many = [left, right].flatMap((r) => [r.at_work, r.goes_on]).map((r) => r.began / Math.max(1, r.ticks / 60));
ok(Math.max(...many) < 14, `few sounds begin: ${many.map((n) => n.toFixed(1))} in a second of the game`);
ok(Math.max(...[left, right].flatMap((r) => Object.values(r).map((x) => x.peak))) < 0.97, 'and nothing clips, with the player cutting beside it either');
ok(Object.values(off).every((x) => x.peak === 0), 'turned off, not a sample is sent');
fs.writeFileSync(path.join(out, 'workers.json'), JSON.stringify({ kind: 'desktop Chromium; the right one with emulated touch', left, right, off }, null, 1));
end();
