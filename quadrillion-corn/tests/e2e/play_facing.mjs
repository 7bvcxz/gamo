// Which way she looks while she walks and works (#192, 0.1.14). [FIXTURE] the field, the tool and the Harvest Speed are put in place; the walking is real keys.
// The visual test walks with the bare hand only, one blow a second; with a quick tool there is a moment between two blows, and she blinked ahead in it.
//   BASE=… node tests/e2e/play_facing.mjs evidenceDir      PAGE=game-<hash>.html looks at one build
import fs from 'node:fs';
import { chromium, BASE, sleep, check, dev } from './lib.mjs';
import { snap, focusCanvas, getTrace, clearTrace } from './play.mjs';
import { installCapture, record, savePngs } from './visual_lib.mjs';

const out = process.argv[2] || ''; if (out) fs.mkdirSync(out, { recursive: true });
const results = []; const report = {};
const browser = await chromium.launch();
const ctx = await browser.newContext({ viewport: { width: 1280, height: 720 } });
await installCapture(ctx);
const page = await ctx.newPage(); const errors = [];
page.on('pageerror', (e) => errors.push('pageerror: ' + e.message));
page.on('console', (m) => { if (m.type() === 'error') errors.push('console: ' + m.text()); });
await page.goto(`${BASE}${process.env.PAGE || ''}?qa=fixture&debug=telemetry`);
await page.waitForFunction(() => !!window.__qc, null, { timeout: 90000 }); await sleep(1200);
const place = async (cmd, ok) => { await dev(page, cmd); for (let i = 0; i < 80; i++) { await sleep(120); if (ok(await snap(page))) return; } throw new Error('the fixture did not take ' + JSON.stringify(cmd)); };
await place({ area: 'farm_1', move: null, auto: false }, (s) => s.area === 'farm_1');

const KEYS = { right: ['ArrowRight', 1], left: ['ArrowLeft', -1] };
const TOOLS = [['hand', 0], ['hand', 4], ['pitchfork', 3], ['knife', 4], ['grenade', 0], ['cannon', 0]];
for (const [q, [tool, speed]] of TOOLS.entries()) {
  const sum = { blows: 0, frames: 0, away: 0, blinks: 0, early: 0 };
  for (const [name, [key, want]] of Object.entries(KEYS)) {
    // a strip of standing corn of its own for every walk
    const y = 6 + q * 6.5;
    await place({ tools: { own: tool === 'hand' ? [] : [tool], equip: { harvest: tool } }, levels: { harvest_speed: speed }, pos: want > 0 ? [205, y] : [258, y + 3], move: null, auto: true }, (s) => s.debug.equipment.equipped.harvest === tool);
    await focusCanvas(page); await page.keyboard.down(key); await sleep(400); await clearTrace(page);
    const n0 = (await snap(page)).debug.harvest.swings; await sleep(4500);
    if (out && name === 'right') { await record(page, 24); await savePngs(page, `${out}/${tool}-${speed}`); }
    const tr = await getTrace(page); const n1 = (await snap(page)).debug.harvest.swings;
    await page.keyboard.up(key); await dev(page, { auto: false, move: null, k: `${tool}${speed}${name}` }); await sleep(300);
    const F = tr.idx; const rows = tr.rows.filter((r) => Math.sign(r[F.cmd_x]) === want);
    let since = null; let was = false;            // since: when she last began to look ahead
    for (const r of rows) {
      const away = (r[F.flip] === 1 ? 1 : -1) !== want; sum.frames++;
      if (away) { sum.away++; if (!was && since !== null && r[F.t_ms] - since <= 110) sum.blinks++; if (r[F.state] !== 'reach' && !was) sum.early++; }
      else if (was) since = r[F.t_ms];
      was = away;
    }
    sum.blows += n1 - n0;
  }
  report[`${tool}-${speed}`] = sum; const what = `[fixture] ${tool}, Harvest Speed ${speed}`;
  check(results, sum.blows >= 5 && sum.away > 0, `${what}: she works as she walks, and turns to plants on both sides`, JSON.stringify(sum));
  check(results, sum.early === 0, `${what}: never before there is a blow`, `${sum.early}`);
  check(results, sum.blinks * 10 <= sum.blows, `${what}: she does not blink ahead between two blows`, `${sum.blinks} in ${sum.blows} blows`);
}
// turning round again and again with a heavy tool: it stays up as long as corn is near, and must not keep her looking where she came from
for (const [q, tool] of ['cannon', 'laser'].entries()) {
  await place({ tools: { own: [tool], equip: { harvest: tool } }, levels: { harvest_speed: 0 }, pos: [232, 9 + q * 13], move: null, auto: true }, (s) => s.debug.equipment.equipped.harvest === tool);
  await focusCanvas(page); await clearTrace(page);
  for (let i = 0; i < 14; i++) { const key = i % 2 ? 'ArrowLeft' : 'ArrowRight'; await page.keyboard.down(key); await sleep(650); await page.keyboard.up(key); }
  const tr = await getTrace(page); await dev(page, { auto: false, move: null, k: `turn-${tool}` }); await sleep(300);
  const F = tr.idx; let from = null; let longest = 0; let turns = 0; let last = 0;
  for (const r of tr.rows) {
    const c = Math.sign(r[F.cmd_x]); if (c && last && c !== last) turns++; if (c) last = c;
    if (c && r[F.state] !== 'reach' && (r[F.flip] === 1 ? 1 : -1) !== c) { from ??= r[F.t_ms]; longest = Math.max(longest, r[F.t_ms] - from); } else from = null;
  }
  report[`turn-${tool}`] = { turns, longest_ms: Math.round(longest) };
  check(results, turns >= 10 && longest <= 200, `[fixture] ${tool}: turning round, she does not go on looking where she came from`, `${turns} turns, at most ${longest.toFixed(0)} ms`);
}
check(results, errors.length === 0, 'no console/page errors', errors.join('|'));
if (out) fs.writeFileSync(`${out}/results.json`, JSON.stringify({ base: BASE, page: process.env.PAGE || 'index', report, results }, null, 1));
await browser.close();
const bad = results.filter((r) => !r.ok).length; console.log(`\n${results.length - bad}/${results.length} passed  (${BASE})`); process.exit(bad ? 1 : 0);
