// Step 22 (#190): the talent tree through the real UI. The golden corn itself is a labelled FIXTURE (`?qa=fixture`, capped at the 15 lifetime
// points); every tap, the walking and the automatic harvest are real input. Not a natural playthrough.
//   BASE=http://localhost:8861/quadrillion-corn/ node tests/e2e/play_talents.mjs evidence/step22
import fs from 'node:fs';
import os from 'node:os';
import { chromium, snap, fresh, sleep, canvasBox } from './play.mjs';
import { check, open, dev, background, BASE } from './lib.mjs';
import { installCapture, record, consecutive, savePngs } from './visual_lib.mjs';

const out = process.argv[2] || '';
if (out) fs.mkdirSync(out, { recursive: true });
const results = []; const report = {};
const browser = await chromium.launch();
console.log('environment:', os.cpus()[0].model.trim(), `x${os.cpus().length}`, '| load', os.loadavg().map((v) => v.toFixed(1)).join(' '), '| headless Chromium, software GL (NOT a phone)');
console.log('--- FIXTURE: golden corn granted through the ledger (<= 15); all taps, walking and harvesting below are real ---');
const ids = ['overkill', 'chain', 'shockwave', 'magnet', 'bottomless', 'critical', 'pop_mastery', 'parallel', 'overclock', 'finale'];

async function suite(vw, vh, tag, full) {
  const { ctx, page, errors } = await open(browser, { w: vw, h: vh, touch: false, dpr: 1, auto: true });
  const shot = async (name) => { if (out) await page.screenshot({ path: `${out}/${tag}-${name}.jpg`, type: 'jpeg', quality: 86 }); };
  const at = async (r) => { const b = await canvasBox(page); return { x: b.x + (r[0] + r[2] / 2) * b.w, y: b.y + (r[1] + r[3] / 2) * b.h }; };
  const click = async (r) => { const p = await at(r); await page.mouse.click(p.x, p.y); await sleep(450); };
  const events = new Map();
  const poll = (z) => { for (const e of z.debug.events) events.set(`${e.k}|${e.tick}|${e.id ?? ''}|${e.uid ?? ''}|${e.kind ?? ''}`, e); };
  await installCapture(ctx);
  await page.goto(BASE + '?qa=fixture&debug=telemetry');
  await page.waitForFunction(() => !!window.__qc, null, { timeout: 90000 }); await sleep(1300);
  await dev(page, { area: 'farm_1', move: null, auto: false }); await sleep(1000);
  await dev(page, { talents: { golden: 3 } }); await sleep(500);
  let s = await snap(page);
  const g = s.debug.golden;
  check(results, g.earned === 3 && g.held === 3 && g.cap === 15 && g.total_tree_cost >= 25, `[${tag}] 3 fixture points held of the 15 cap; the whole tree costs ${g.total_tree_cost}`);
  let H = (await snap(page)).hud;
  await click(H.upgrade); H = (await snap(page)).hud; await click(H.tab_talents); H = (await snap(page)).hud;
  check(results, H.panel_open && H.panel_tab === 2 && H.talent_cards.length === 10, `[${tag}] the Talents tab shows ten cards`);
  const cards = H.talent_cards;
  const minW = Math.min(...cards.map((c) => c[2] * vw)); const minH = Math.min(...cards.map((c) => c[3] * vh));
  check(results, minW >= 100 && minH >= 40, `[${tag}] every card is at least 100x40 px on screen (min ${minW.toFixed(0)}x${minH.toFixed(0)})`);
  let overlap = 0;
  for (let i = 0; i < cards.length; i++) for (let j = i + 1; j < cards.length; j++) {
    const a = cards[i], b = cards[j];
    if (a[0] < b[0] + b[2] - 1e-4 && b[0] < a[0] + a[2] - 1e-4 && a[1] < b[1] + b[3] - 1e-4 && b[1] < a[1] + a[3] - 1e-4) overlap++;
  }
  check(results, overlap === 0, `[${tag}] no two cards overlap`);
  check(results, cards.every((c) => c[0] >= 0 && c[1] >= 0 && c[0] + c[2] <= 1 && c[1] + c[3] <= 1), `[${tag}] every card is inside the screen`);
  await shot('60-tree-initial');
  check(results, g.tree.chain.missing[0] === 'overkill' && !g.tree.chain.can_learn, `[${tag}] Chain Harvest is locked behind Overkill (debug says so)`);
  // locked tap does nothing
  await click(cards[1]); s = await snap(page);
  check(results, !s.debug.golden.talents.includes('chain') && s.debug.golden.held === 3, `[${tag}] tapping a locked talent changes nothing`);
  await click(cards[0]); await click(cards[1]); s = await snap(page);
  check(results, s.debug.golden.talents.includes('overkill') && s.debug.golden.talents.includes('chain') && s.debug.golden.held === 0, `[${tag}] Overkill (1) then Chain Harvest (2) learned through the UI; 0 held`, JSON.stringify(s.debug.golden.talents));
  await click(cards[2]); s = await snap(page);
  check(results, !s.debug.golden.talents.includes('shockwave') && s.debug.golden.held === 0, `[${tag}] tapping an unaffordable talent changes nothing`);
  await shot('61-tree-two-learned');
  // Overkill cannot be undone while Chain needs it
  await click(cards[0]); s = await snap(page);
  check(results, s.debug.golden.talents.includes('overkill'), `[${tag}] a talent another one depends on cannot be forgotten`);
  H = (await snap(page)).hud; await click(H.respec); s = await snap(page);
  check(results, s.debug.golden.talents.length === 0 && s.debug.golden.held === 3 && s.debug.golden.earned === 3, `[${tag}] Respec refunds exactly the 3 paid points; the lifetime count stays 3`, JSON.stringify(s.debug.golden));
  await shot('62-tree-after-respec');
  if (!full) { check(results, errors.length === 0, `[${tag}] no console/page errors`, errors.join('|')); await ctx.close(); return; }

  // ---- the effects, in real play: 12 points of fixture golden, learn the manual branch + Overclock + Finale by tapping
  await dev(page, { talents: { golden: 12 } }); await sleep(500);
  H = (await snap(page)).hud;
  for (const id of ['overkill', 'chain', 'shockwave', 'overclock', 'finale']) await click(H.talent_cards[ids.indexOf(id)]);
  s = await snap(page);
  check(results, ['overkill', 'chain', 'shockwave', 'overclock', 'finale'].every((t) => s.debug.golden.talents.includes(t)) && s.debug.golden.held === 15 - 13, 'five talents learned by tapping (13 points); 2 held', JSON.stringify(s.debug.golden));
  await shot('63-tree-manual-branch');
  H = (await snap(page)).hud; await click(H.close);
  await dev(page, { area: 'farm_1', pos: [226, 20], move: null, levels: { harvest_damage: 2, harvest_speed: 4 }, auto: false }); await sleep(900);
  const rec = record(page, 60);   // the recorder keeps the LAST consecutive frames
  const t0 = Date.now(); let fxSeen = { chain: 0, shockwave: 0, finale: 0 };
  const spots = [[253, 40], [240, 25], [225, 12], [212, 46], [261, 31], [247, 16], [234, 3], [220, 36], [205, 23], [256, 8], [241, 42], [228, 28]];
  let hop = 0; let lastHop = 0;
  while (Date.now() - t0 < 120000 && !(fxSeen.shockwave && fxSeen.chain)) {
    if (Date.now() - lastHop > 5000) { await dev(page, { pos: spots[hop++ % spots.length], move: null, auto: true }); lastHop = Date.now(); }   // FIXTURE hop to fresh corn (the stick walk is proven elsewhere)
    s = await snap(page); poll(s);
    fxSeen = { chain: 0, shockwave: 0, finale: 0 };
    for (const e of events.values()) if (e.k === 'event:talent_fx') fxSeen[e.kind] = (fxSeen[e.kind] || 0) + 1;
    await sleep(300);
  }
  const meta = await rec;
  check(results, fxSeen.chain > 0 && fxSeen.shockwave > 0, 'real play fired Chain Harvest and Shockwave', JSON.stringify(fxSeen));
  check(results, consecutive(meta).length === 0 && meta.length >= 10, `${meta.length} genuinely consecutive rendered frames recorded while the talents fired (ids ${meta[0].frame_id}..${meta[meta.length - 1].frame_id})`);
  if (out) await savePngs(page, `${out}/frames-${tag}`, 'f');
  await shot('64-talent-fx');
  s = await fresh(page);
  check(results, s.debug.economy.ledger_bad.length === 0 && s.debug.golden.earned === 15, 'the ledger balances and no talent created golden corn (earned stays 15)');
  report.fx = fxSeen;
  // ---- persistence
  const keep = { talents: [...s.debug.golden.talents].sort(), held: s.debug.golden.held, earned: s.debug.golden.earned };
  await background(page, results);
  await page.goto(BASE + '?qa=fixture&debug=telemetry');
  await page.waitForFunction(() => !!window.__qc, null, { timeout: 90000 }); await sleep(1500);
  s = await snap(page);
  check(results, s.save.load === 'ok' && JSON.stringify([...s.debug.golden.talents].sort()) === JSON.stringify(keep.talents) && s.debug.golden.held === keep.held && s.debug.golden.earned === keep.earned, 'after a reload the learned talents, held and lifetime counts are unchanged', JSON.stringify(s.debug.golden));
  H = (await snap(page)).hud;
  await click(H.upgrade); H = (await snap(page)).hud; await click(H.tab_talents); H = (await snap(page)).hud; await click(H.respec); s = await snap(page);
  check(results, s.debug.golden.talents.length === 0 && s.debug.golden.held === 15 && s.debug.golden.earned === 15, 'respec after the reload refunds all 13 paid points (15 held again, 15 found)');
  check(results, s.debug.processor.active === false, 'the popcorn machine is not a talent: still closed in the first farm');
  check(results, errors.length === 0, 'no console/page errors', errors.join('|'));
  await ctx.close();
}
await suite(1280, 720, 'desk', true);
await suite(844, 390, 'small', false);

// ---- three ways to spend the fifteen points, each learned by tapping and each seen to work (#192). The manual branch is above.
async function build(name, want, points, fixture, probe) {
  const { ctx, page, errors } = await open(browser, { w: 1280, h: 720, touch: false, dpr: 1, auto: true });
  const click = async (r) => { const b = await canvasBox(page); await page.mouse.click(b.x + (r[0] + r[2] / 2) * b.w, b.y + (r[1] + r[3] / 2) * b.h); await sleep(450); };
  await dev(page, { area: 'farm_1', move: null, auto: false, talents: { golden: 15 }, ...fixture }); await sleep(1200);
  const before = await probe(page);
  let H = (await snap(page)).hud; await click(H.upgrade); H = (await snap(page)).hud; await click(H.tab_talents); H = (await snap(page)).hud;
  for (const id of want) await click(H.talent_cards[ids.indexOf(id)]);
  let s = await snap(page);
  check(results, want.every((t) => s.debug.golden.talents.includes(t)) && s.debug.golden.held === 15 - points, `[${name}] ${want.length} talents learned by tapping, ${points} of 15 points`, JSON.stringify(s.debug.golden.talents));
  if (out) await page.screenshot({ path: `${out}/build-${name}.jpg`, type: 'jpeg', quality: 86 });
  H = (await snap(page)).hud; await click(H.close); await sleep(400);
  const after = await probe(page);
  report[`build_${name}`] = { before, after };
  check(results, errors.length === 0, `[${name}] no console/page errors`, errors.join('|'));
  await ctx.close();
  return { before, after };
}
{
  const eco = await build('economy', ['magnet', 'bottomless', 'critical', 'pop_mastery', 'parallel'], 13, {}, async (page) => {
    const s = await snap(page); return { capacity: s.debug.golden.capacity };
  });
  check(results, eco.after.capacity === eco.before.capacity + 60, '[economy] the Deep Basket holds 60 more', `${eco.before.capacity} -> ${eco.after.capacity}`);
  const auto = await build('automation', ['overclock', 'magnet', 'critical', 'overkill', 'chain'], 10, { robots: { money: 100000000, hire: ['harvester', 'harvester', 'collector', 'collector', 'hauler'] } }, async (page) => {
    // the robots' own work over the same stretch of game time: how many plants they cut (the player stands still, her hands are off)
    const a = await snap(page); let b = a; const t0 = Date.now();
    while (Date.now() - t0 < 60000 && b.debug.perf.ticks < a.debug.perf.ticks + 900) { await sleep(500); b = await snap(page); }
    return { cut: b.debug.counts.cut_in_area - a.debug.counts.cut_in_area, ticks: b.debug.perf.ticks - a.debug.perf.ticks };
  });
  check(results, auto.after.cut / auto.after.ticks > 1.1 * auto.before.cut / auto.before.ticks, '[automation] with Overclock the same robots cut more in the same time', JSON.stringify(auto));
}
await browser.close();
if (out) fs.writeFileSync(`${out}/report.json`, JSON.stringify({ env: { cpu: os.cpus()[0].model.trim(), cores: os.cpus().length, load: os.loadavg(), renderer: 'headless Chromium software GL', phone: false }, fixture: true, base: BASE, report, results }, null, 1));
const bad = results.filter((r) => !r.ok).length;
console.log(`\n${results.length - bad}/${results.length} passed  (${BASE})`);
process.exit(bad ? 1 : 0);
