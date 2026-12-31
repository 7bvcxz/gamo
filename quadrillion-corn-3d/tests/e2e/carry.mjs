// A browser that has three farms of 0.1.11, one in each save (tests/saves: written by that build's own rules and save.gd). This build offers all three,
// goes on with each where it was, keeps each old text beside its save to the letter, and never touches the two others.
import fs from 'node:fs';
import { open, judge, slot } from './lib.mjs';
const [folder, out] = process.argv.slice(2);
const { ok, end } = judge();
const read = (f) => fs.readFileSync(new URL(`../saves/${f}`, import.meta.url), 'utf8');
const olds = { 1: read('old_2000.json'), 2: read('old_14000.json'), 3: read('old_45000.json') };
const planted = Object.fromEntries(Object.entries(olds).map(([n, t]) => [slot(+n), t]));
const g = await open(folder, { enter: 'none', init: `if (!sessionStorage.getItem('planted')) { sessionStorage.setItem('planted', '1'); for (const [k, v] of Object.entries(${JSON.stringify(planted)})) localStorage.setItem(k, v); }` });
const p = g.page, text = (k) => p.evaluate((k) => localStorage.getItem(k), k);
const until = async (f, s = 40) => { let v = null; for (const from = Date.now(); Date.now() - from < s * 1000;) { v = await f(); if (v) return v; await p.waitForTimeout(150); } return v; };
let t = await until(() => g.title());
ok(t.state === 'menu' && t.slots.join() === 'good,good,good', `the title has all three (${t.slots})`);
await g.press('click', t.continue); await p.waitForTimeout(400); await p.screenshot({ path: `${out}/carry_0_three.png` });
for (const n of [1, 2, 3]) ok(await text(slot(n)) === olds[n], `showing them changes nothing of number ${n}`);
for (const n of [3, 1, 2]) {
  const others = [1, 2, 3].filter((m) => m !== n), before = await Promise.all(others.map((m) => text(slot(m))));
  await p.keyboard.press(`Digit${n}`); const was = JSON.parse(olds[n]);
  const now = await until(async () => { await p.evaluate(() => document.dispatchEvent(new Event('visibilitychange'))); await p.waitForTimeout(200); const s = JSON.parse(await text(slot(n))); return s.schema !== was.schema && s.rules.tick > was.rules.tick + 60 ? s : null; });
  const r = now?.rules, w = was.rules;
  ok(r && ['harvested', 'corn', 'popcorn', 'cents', 'sold'].every((k) => r[k] === w[k]), `number ${n} goes on: ${r?.harvested} plants, ${r?.corn} in the bag, $${r?.cents / 100}, as it was; schema ${was.schema} to ${now?.schema}, the clock from ${w.tick} to ${r?.tick}`);
  ok(JSON.stringify(r?.ledger.opened) === JSON.stringify(w.ledger.opened) && Object.keys(w.owned).every((u) => r.owned[u] === w.owned[u]) && Object.keys(w.tools).every((u) => u in r.tools), `its gates (${r?.ledger.opened}), tools (${Object.keys(r?.tools ?? {})}) and upgrades too`);
  const kept = await p.evaluate((k) => Object.keys(localStorage).filter((x) => x.startsWith(k)).map((x) => [x, localStorage.getItem(x)]), slot(n));
  ok(kept.some(([k, v]) => k.includes('.kept') && v === olds[n]), `the old one lies beside it to the letter (${kept.map(([k]) => k.split('3d_')[1])})`);
  ok((await Promise.all(others.map((m) => text(slot(m))))).every((v, i) => v === before[i]), 'and nothing of the two others is touched');
  await p.waitForTimeout(700); await p.screenshot({ path: `${out}/carry_${n}.png` });
  await p.reload(); t = await until(() => g.title()); await g.press('click', t.continue);
}
ok(g.errors.length === 0, `no error in the console ${JSON.stringify(g.errors.slice(0, 3))}`);
await g.close(); end();
