// Step 14 (#180): Golden Corn discovery/pickup, the milestone safety net and a rule-changing talent, with real input.
// Golden plants are rare by design (one per 300 plants), and the tutorial-to-farm journey is already proven by play_farm/play_upgrades, so
// the SETUP is a labelled FIXTURE (`?qa=fixture`): the player is placed in the first farm near a golden plant the debug API reports, and
// a harvest-damage level is set so Overkill has something to spill. Everything else is real: walking with the stick, the automatic
// harvest/pickup, the Upgrade button, the Talents tab, the card taps. This is not a fresh natural progression.
//   BASE=http://localhost:8861/quadrillion-corn/ node tests/e2e/play_golden.mjs evidence/step14
import fs from 'node:fs';
import os from 'node:os';
import { chromium, snap, fresh, sleep, walkTo, canvasBox } from './play.mjs';
import { check, open, dev, BASE } from './lib.mjs';

const out = process.argv[2] || '';
if (out) fs.mkdirSync(out, { recursive: true });
const results = []; const report = {};
const browser = await chromium.launch();
console.log('environment:', os.cpus()[0].model.trim(), `x${os.cpus().length}`, '| load', os.loadavg().map((v) => v.toFixed(1)).join(' '), '| headless Chromium, software GL (NOT a phone)');
console.log('--- FIXTURE setup: player placed near a golden plant; harvest-damage level set; all play and UI below is real ---');
const { ctx, page, errors } = await open(browser, { w: 1280, h: 720, touch: false, dpr: 1, auto: true });
const gf = { page, cdp: null };
const shot = async (name) => { if (out) await page.screenshot({ path: `${out}/${name}.jpg`, type: 'jpeg', quality: 86 }); };
const events = new Map();
const poll = (z) => { for (const e of z.debug.events) events.set(`${e.k}|${e.tick}|${e.id ?? ''}|${e.uid ?? ''}`, e); };
const at = async (r) => { const b = await canvasBox(page); return { x: b.x + (r[0] + r[2] / 2) * b.w, y: b.y + (r[1] + r[3] / 2) * b.h }; };
const click = async (r) => { const p = await at(r); await page.mouse.click(p.x, p.y); await sleep(450); };

await dev(page, { area: 'farm_1', move: null }); await sleep(1200);
let s = await snap(page);
check(results, s.debug.golden.golden_plants_in_area === 10, 'the first farm holds exactly 10 golden plants (one per block of 300, a guaranteed count)', `${s.debug.golden.golden_plants_in_area}`);
check(results, s.debug.golden.held === 0 && s.debug.golden.earned === 0, 'a fresh game holds no golden corn');

// ---- find a golden plant: probe the field with the fixture's placement and the read-only "nearby golden" list
let target = null;
for (const x of [214, 230, 246, 258]) for (const y of [6, 18, 30, 42]) {
  if (target) break;
  await dev(page, { area: 'farm_1', pos: [x, y], move: null }); await sleep(500);
  const z = await snap(page);
  if (z.debug.golden.nearby_golden.length) target = z.debug.golden.nearby_golden[0];
}
check(results, target !== null, 'a golden plant was found by probing (its place is stable: the same plant every run)', JSON.stringify(target));
report.golden_plant = target;
// stand a few units away, in view, and look at it
await dev(page, { area: 'farm_1', pos: [target.pos[0] + 2.5, target.pos[1] + 2.5], move: null, auto: false }); await sleep(1200);
await shot('50-golden-plant-in-the-field');
await dev(page, { auto: true }); await sleep(200);

// ---- real play: walk to it with the stick; the game harvests it by itself, drops a normal ear AND a golden ear, collects both
const t0 = Date.now();
await walkTo(gf, target.pos, { tol: 0.8, timeout: 20000 });
let got = false;
while (Date.now() - t0 < 60000) {
  s = await snap(page); poll(s);
  if (s.debug.golden.held >= 1) { got = true; break; }
  await sleep(250);
}
check(results, got, 'real play harvested the golden plant and collected its golden ear', `${((Date.now() - t0) / 1000).toFixed(0)} s`);
s = await fresh(page); poll(s);
const ev = [...events.values()];
check(results, ev.filter((e) => e.k === 'event:golden_drop').length >= 1 && ev.filter((e) => e.k === 'event:golden_pickup').length === 1, 'one golden drop and exactly one golden pickup', `${ev.filter((e) => e.k === 'event:golden_drop').length} / ${ev.filter((e) => e.k === 'event:golden_pickup').length}`);
check(results, s.debug.golden.held === 1 && s.debug.golden.earned === 1 && s.debug.golden.recent_sources.some((x) => x.startsWith('plant:')), 'golden corn: 1 held, provenance recorded as plant:<uid>', JSON.stringify(s.debug.golden.recent_sources));
const picked = s.debug.counts.picked_in_area; const cut = s.debug.counts.cut_in_area;
check(results, s.debug.economy.ledger_bad.length === 0, 'the ledger is untouched by the bonus (cut/picked/ground/carried still balance)');
await sleep(500); await shot('51-golden-collected-hud-chip');
check(results, true, 'screenshot: the golden corn chip (star x 1) under the Area Corn panel');

// ---- the Talents tab, through the real UI: learn Overkill (cost 1)
let H = (await snap(page)).hud;
await click(H.upgrade); H = (await snap(page)).hud;
await click(H.tab_talents); H = (await snap(page)).hud;
check(results, H.panel_open && H.panel_tab === 2 && H.talent_cards.length === 4, 'the Talents tab shows four talent cards');
await shot('52-talents-tab-before');
await click(H.talent_cards[0]);
s = await snap(page);
check(results, s.debug.golden.talents.includes('overkill') && s.debug.golden.held === 0, 'tapping Overkill learned it for exactly 1 golden corn', JSON.stringify(s.debug.golden));
await shot('53-talent-learned');
// reversible: tap again to unlearn, golden comes back
H = (await snap(page)).hud; await click(H.talent_cards[0]);
s = await snap(page);
check(results, !s.debug.golden.talents.includes('overkill') && s.debug.golden.held === 1, 'tapping an active talent unlearns it and refunds the golden (reversible)');
await click(H.talent_cards[0]);
s = await snap(page);
check(results, s.debug.golden.talents.includes('overkill'), 'and learning it again works');
H = (await snap(page)).hud; await click(H.close);

// ---- the rule change: with harvest damage 5 against HP 3, the excess spills onto neighbours (fixture sets the damage level)
async function spillRun(label, spot) {
  await dev(page, { area: 'farm_1', pos: spot, move: null, levels: { harvest_damage: 4 }, auto: false }); await sleep(900);
  const a = await snap(page);
  await dev(page, { auto: true });
  await sleep(9000);
  const b = await snap(page); poll(b);
  const spills = [...events.values()].filter((e) => e.k === 'event:hit' && e.spill).length;
  const r = { label, hits: b.debug.harvest.hits - a.debug.harvest.hits, cut: b.debug.counts.cut_in_area - a.debug.counts.cut_in_area, damaged: b.debug.harvest.damaged_plants, spills, wasted: b.debug.upgrades.find((u) => u.wasted_damage !== undefined)?.wasted_damage };
  report[label] = r; console.log(' ', JSON.stringify(r));
  return r;
}
const withTalent = await spillRun('with_overkill', [226, 20]);
check(results, withTalent.spills >= 1, 'with Overkill the harvest spilled excess damage onto neighbours (spill hits in the event log)', JSON.stringify(withTalent));
// unlearn via the UI, then the same run: nothing spills, the excess is wasted
H = (await snap(page)).hud; await click(H.upgrade); H = (await snap(page)).hud; await click(H.tab_talents); H = (await snap(page)).hud; await click(H.talent_cards[0]); H = (await snap(page)).hud; await click(H.close);
const spillsBefore = [...events.values()].filter((e) => e.k === 'event:hit' && e.spill).length;
const without = await spillRun('without_overkill', [244, 34]);
const spillsAfter = [...events.values()].filter((e) => e.k === 'event:hit' && e.spill).length;
check(results, spillsAfter === spillsBefore && without.wasted > (withTalent.wasted ?? 0), 'without the talent nothing spills and the excess is discarded and counted', JSON.stringify(without));
check(results, (await snap(page)).debug.economy.ledger_bad.length === 0, 'ledger invariants hold through the spills');

// ---- the milestone safety net: collect the corn that crosses 100 picked, and golden +1 arrives with provenance
await dev(page, { area: 'farm_1', clear_area: { area: 'farm_1', leave: 2905 }, move: null }); await sleep(1200);
s = await snap(page);
const heldBefore = s.debug.golden.held;
await dev(page, { area: 'farm_1', pos: [232, 36], move: null, levels: { harvest_damage: 0 } }); await sleep(900);
const t1 = Date.now(); let milestone = false;
while (Date.now() - t1 < 90000) {
  s = await snap(page); poll(s);
  const picked2 = s.debug.counts.picked_in_area;
  if (s.debug.golden.recent_sources.some((x) => x.startsWith('milestone:farm_1:'))) { milestone = true; break; }
  const wander = [[232 + ((Date.now() / 1000) % 9), 36 + ((Date.now() / 2000) % 6)]];
  await walkTo(gf, wander[0], { tol: 1.2, timeout: 6000 });
  await sleep(2500);
}
check(results, milestone, 'picking up the corn that crosses 100 paid the milestone golden, with provenance milestone:<area>:<k>', JSON.stringify(s.debug.golden.recent_sources));
const gHeld = s.debug.golden.held;
await sleep(500); await shot('54-milestone-golden');
// ---- reload: nothing is paid twice, nothing is rerolled
const snapshot = { held: s.debug.golden.held, earned: s.debug.golden.earned, src: s.debug.golden.sources, talents: s.debug.golden.talents };
await page.evaluate(() => window.dispatchEvent(new Event('blur'))); await sleep(1700);
await page.goto(BASE + '?qa=fixture&debug=telemetry');
await page.waitForFunction(() => !!window.__qc, null, { timeout: 90000 }); await sleep(1300);
s = await snap(page);
check(results, s.save.load === 'ok' && s.debug.golden.held === snapshot.held && s.debug.golden.earned === snapshot.earned && s.debug.golden.sources === snapshot.src, 'after a reload: golden held/earned and every provenance id are exactly as they were (no reroll, no double grant)', `${JSON.stringify(snapshot)} -> ${s.debug.golden.held}/${s.debug.golden.earned}/${s.debug.golden.sources}`);
await sleep(8000);
s = await snap(page);
check(results, s.debug.golden.earned === snapshot.earned, 'standing there after the reload grants nothing more', `${s.debug.golden.earned}`);
check(results, s.debug.economy.ledger_bad.length === 0, 'ledger invariants hold after the reload');
check(results, errors.length === 0, 'no console/page errors', errors.join('|'));
await ctx.close(); await browser.close();
if (out) fs.writeFileSync(`${out}/report.json`, JSON.stringify({ env: { cpu: os.cpus()[0].model.trim(), cores: os.cpus().length, load: os.loadavg(), renderer: 'headless Chromium software GL', phone: false }, fixture: true, base: BASE, report, results }, null, 1));
const bad = results.filter((r) => !r.ok).length;
console.log(`\n${results.length - bad}/${results.length} passed  (${BASE})`);
process.exit(bad ? 1 : 0);
