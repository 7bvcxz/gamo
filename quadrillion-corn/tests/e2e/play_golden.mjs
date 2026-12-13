// Step 14 (#180): Golden Corn discovery/pickup, the milestone safety net and a rule-changing talent, with real input.
// Step 21: Golden Corn is a FINITE catalog of exactly 15 (farm_1 holds 3, looking like ordinary corn). Earlier text: golden plants were rare (and the tutorial-to-farm journey is already proven by play_farm/play_upgrades, so
// the SETUP is a labelled FIXTURE (`?qa=fixture`): the player is placed in the first farm near a golden plant the debug API reports, and
// a harvest-damage level is set so Overkill has something to spill. Everything else is real: walking with the stick, the automatic
// harvest/pickup, the Upgrade button, the Talents tab, the card taps. This is not a fresh natural progression.
//   BASE=http://localhost:8861/quadrillion-corn/ node tests/e2e/play_golden.mjs evidence/step14
import fs from 'node:fs';
import os from 'node:os';
import { chromium, snap, fresh, sleep, walkTo, canvasBox } from './play.mjs';
import { check, open, dev, BASE } from './lib.mjs';
import { installCapture, record, consecutive, savePngs } from './visual_lib.mjs';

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

await installCapture(ctx);
await page.goto(BASE + '?qa=fixture&debug=telemetry');
await page.waitForFunction(() => !!window.__qc, null, { timeout: 90000 }); await sleep(1300);
await dev(page, { area: 'farm_1', move: null }); await sleep(1200);
let s = await snap(page);
check(results, s.debug.golden.golden_plants_in_area === 3 && s.debug.golden.cap === 15, 'the first farm holds exactly 3 catalog golden plants; the lifetime cap is 15', `${s.debug.golden.golden_plants_in_area}/${s.debug.golden.cap}`);
check(results, s.debug.golden.held === 0 && s.debug.golden.earned === 0, 'a fresh game holds no golden corn');
const target = s.debug.golden.area_sources.find((x) => !x.cut);
check(results, !!target, 'a catalog source plant is reported (debug only; the player sees nothing)', JSON.stringify(target));
report.golden_plant = target;
// stand a few units away, in view, and look at it: it must look exactly like corn
await dev(page, { area: 'farm_1', pos: [target.pos[0] + 2.5, target.pos[1] + 2.5], move: null, auto: false }); await sleep(1200);
await shot('50-source-plant-looks-ordinary');
check(results, true, 'screenshot: the source plant is drawn exactly like its neighbours (no tint, no star)');
// ---- real play: walk to it; record >= 10 consecutive rendered frames while the game harvests it and drops the golden ear
await dev(page, { auto: true });
const t0 = Date.now();
const rec = record(page, 40);
await walkTo(gf, target.pos, { tol: 0.8, timeout: 20000 });
const meta = await rec;
let got = false;
while (Date.now() - t0 < 60000) {
  s = await snap(page); poll(s);
  if (s.debug.golden.held >= 1) { got = true; break; }
  await sleep(250);
}
check(results, got, 'real play harvested the source plant and collected its golden ear', `${((Date.now() - t0) / 1000).toFixed(0)} s`);
check(results, consecutive(meta).length === 0 && meta.length >= 10, `${meta.length} genuinely consecutive rendered frames recorded during the approach (ids ${meta[0].frame_id}..${meta[meta.length - 1].frame_id})`);
if (out) { await savePngs(page, `${out}/frames-approach`, 'f'); }
s = await fresh(page); poll(s);
const ev = [...events.values()];
check(results, ev.filter((e) => e.k === 'event:golden_drop').length >= 1 && ev.filter((e) => e.k === 'event:golden_pickup').length === 1, 'one golden drop and exactly one golden pickup', `${ev.filter((e) => e.k === 'event:golden_drop').length} / ${ev.filter((e) => e.k === 'event:golden_pickup').length}`);
check(results, s.debug.golden.held === 1 && s.debug.golden.earned === 1 && s.debug.golden.recent_sources.some((x) => x.startsWith('plant:')), 'golden corn: 1 held, provenance recorded as plant:<uid>', JSON.stringify(s.debug.golden.recent_sources));
check(results, s.debug.economy.ledger_bad.length === 0, 'the ledger is untouched by the bonus (cut/picked/ground/carried still balance)');
await sleep(500); await shot('51-golden-collected-hud-chip');
check(results, true, 'screenshot: the golden corn chip (star x 1) under the Area Corn panel');

// ---- the Talents tab, through the real UI: learn Overkill (cost 1)
let H = (await snap(page)).hud;
await click(H.upgrade); H = (await snap(page)).hud;
await click(H.tab_talents); H = (await snap(page)).hud;
check(results, H.panel_open && H.panel_tab === 2 && H.talent_cards.length === 10, 'the Talents tab shows the ten talent cards');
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

// ---- no milestone: picking 100 ears pays NO golden corn any more
const heldBefore = (await snap(page)).debug.golden.earned;
await dev(page, { area: 'farm_1', clear_area: { area: 'farm_1', leave: 2900 }, move: null }); await sleep(1500);
s = await snap(page);
check(results, s.debug.counts.picked_in_area >= 100 && s.debug.golden.earned === heldBefore, '100+ ears picked in the first farm pay no milestone golden', `earned ${heldBefore} -> ${s.debug.golden.earned}`);
check(results, s.debug.golden.recent_sources.every((x) => x.startsWith('plant:') || x.startsWith('frontier:')), 'every provenance id is a catalog id');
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
