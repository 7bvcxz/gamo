// Step 27: Quadrillion Corn's adapter against the static adapter contract (ADAPTER_CONTRACT §4–§6, Step 11 read-only).
// The adapter's surface must pass: declared seams only, read functions that write nothing (the telemetry tap reads the
// game's log by reference and never marks it), a projection without masked canonical fields, clean names, hold reasons
// with sites. The clock audit (the frame-loop census, the time-domain lint) is Step 28's: the test pins those two as the
// only failures, so a regression elsewhere — or a Step 28 change that forgets this test — is seen.
import { tmp } from '../helpers/tmp.mjs';
import { test } from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs'; import path from 'node:path';
import { staticConformance } from '../../src/workspace/conformance.mjs';
import { discover } from '../../src/workspace/discover.mjs';
import { STUDIO_ROOT, REPO_ROOT } from '../../src/core/paths.mjs';

const corn = () => discover(REPO_ROOT).projects.find((p) => p.id === 'quadrillion-corn');
const STEP28 = ['T-ADP-CENSUS', 'T-CLK-LINT'];
const failing = (r) => r.checks.filter((c) => !c.ok).map((c) => c.id.split(' ')[0]).sort();

/** A scratch repository: Corn's scripts and scenes (what the scanners read) and a copy of its adapter, mutated. */
function scratchRepo(mutate) {
  const repo = tmp('gs-corn27-'); const game = path.join(REPO_ROOT, 'quadrillion-corn');
  fs.cpSync(game, path.join(repo, 'quadrillion-corn'), { recursive: true, filter: (src) => { const r = path.relative(game, src); return r === '' || !/^(\.godot|assets|art_src|docs|evidence|tests|tools|test-results)(\/|$)/.test(r); } });
  const ad = path.join(repo, 'gamo-studio', 'adapters', 'quadrillion-corn'); fs.mkdirSync(ad, { recursive: true });
  for (const f of ['adapter.gd', 'studio.json', 'content.schema.json']) fs.copyFileSync(path.join(STUDIO_ROOT, 'adapters', 'quadrillion-corn', f), path.join(ad, f));
  mutate?.(ad);
  return staticConformance({ ...corn() }, repo);
}

test('T-CORN-CONFORM: Corn\'s adapter passes every surface check; only the clock audit (Step 28) is open', () => {
  const r = staticConformance(corn());
  assert.deepEqual(failing(r), STEP28, JSON.stringify(r.checks.filter((c) => !c.ok && !STEP28.includes(c.id.split(' ')[0])).map((c) => [c.id, c.detail])));
  for (const id of ['T-ADP-SYMBOLS', 'T-OBS-READONLY', 'T-OBS-PROJECTION', 'T-ADP-NAMES']) assert.ok(r.checks.find((c) => c.id.startsWith(id))?.ok, id);
  assert.equal(failing(scratchRepo()).join(), STEP28.join(), 'the scratch copy reproduces the same verdict');
});

test('T-CORN-READONLY: marking the game\'s telemetry entries from the tap (the first version did) is a write through a read', () => {
  const r = scratchRepo((ad) => { const f = path.join(ad, 'adapter.gd'); const s = fs.readFileSync(f, 'utf8');
    const o = '\t\tvar k := String(e.get("k", ""))'; assert.equal(s.split(o).length, 2); fs.writeFileSync(f, s.replace(o, '\t\te["_studio_seen"] = true\n' + o)); });
  assert.ok(failing(r).includes('T-OBS-READONLY'), JSON.stringify(failing(r)));
});

test('T-CORN-SEAMS: a game handler the adapter calls but the manifest does not declare is caught', () => {
  const r = scratchRepo((ad) => { const f = path.join(ad, 'studio.json'); const m = JSON.parse(fs.readFileSync(f, 'utf8')); m.seams = m.seams.filter((x) => x.symbol !== '_on_talent'); fs.writeFileSync(f, JSON.stringify(m)); });
  assert.ok(failing(r).includes('T-ADP-SYMBOLS'), JSON.stringify(failing(r)));
  const q = scratchRepo((ad) => { const f = path.join(ad, 'studio.json'); const m = JSON.parse(fs.readFileSync(f, 'utf8')); for (const x of m.seams) delete x.query; fs.writeFileSync(f, JSON.stringify(m)); });
  assert.ok(failing(q).includes('T-OBS-READONLY'), 'modal_open read in hold() must be a declared query');
});
