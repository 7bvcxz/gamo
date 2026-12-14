// Step 07 static conformance (ADAPTER_CONTRACT §4–§6, CLOCK_CONTRACT §6): census, lint, seams, names —
// each with a planted defect that must be caught.
import { tmp } from '../helpers/tmp.mjs';
import { test } from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs'; import path from 'node:path';
import { census, unclassified, efsLint, adapterSymbols, namesCheck } from '../../src/workspace/gdscan.mjs';
import { domainOf } from '../../src/workspace/timelint.mjs';
import { staticConformance } from '../../src/workspace/conformance.mjs';
import { discover } from '../../src/workspace/discover.mjs';
import { STUDIO_ROOT, REPO_ROOT } from '../../src/core/paths.mjs';

const REF = path.join(STUDIO_ROOT, 'reference', 'sandbox');
const copyRef = () => { const d = tmp('gs-ref-'); fs.cpSync(REF, d, { recursive: true }); return d; };
const inventory = JSON.parse(fs.readFileSync(path.join(STUDIO_ROOT, 'reference', 'adapter', 'studio.json'), 'utf8')).frame_loop_inventory;

test('the reference passes static conformance: census fully classified, adapter within its seams, names clean, eligible for engine-fixed-step', () => {
  const ref = discover(REPO_ROOT).projects.find((p) => p.id === 'gamo-studio-reference-sandbox');
  const r = staticConformance(ref);
  assert.equal(r.ok, true, JSON.stringify(r.checks.filter((c) => !c.ok)));
});

test('T-ADP-CENSUS: a rule planted outside the inventory fails conformance', () => {
  const d = copyRef();
  fs.appendFileSync(path.join(d, 'scripts', 'player.gd'), '\nfunc _process(_d: float) -> void:\n\tif dashes > 3:\n\t\tcooldown = 0\n');
  const un = unclassified(census(d), inventory);
  assert.deepEqual(un.map((u) => u.where), ['scripts/player.gd:_process']);
  assert.deepEqual(unclassified(census(REF), inventory), []);
});

test('T-EFS-LINT: each ineligible pattern is refused, the reference is clean', () => {
  // the reference's one wall-clock read and ALWAYS node (the wall-guard toast) pass only through its declaration (Step 08)
  const refManifest = JSON.parse(fs.readFileSync(path.join(STUDIO_ROOT, 'reference', 'adapter', 'studio.json'), 'utf8'));
  const declared = (m) => (w) => domainOf(m, w);
  assert.deepEqual(efsLint(REF, { domainOf: declared(refManifest) }), []);
  assert.deepEqual([...new Set(efsLint(REF).map((f) => f.site))], ['scripts/toast.gd:_ready', 'scripts/toast.gd:show_toast', 'scripts/toast.gd:_process'], 'undeclared, the toast is ineligible');
  const asGame = structuredClone(refManifest); asGame.clock_domains.find((d) => d.where === 'scripts/toast.gd:*').domain = 'game';
  assert.ok(efsLint(REF, { domainOf: declared(asGame) }).some((f) => f.rule === 'wall-clock read'), 'a wall read declared as game time is refused');
  const cases = [['var t = Time.get_ticks_msec()', 'wall-clock read'], ['process_mode = Node.PROCESS_MODE_ALWAYS', 'process mode ALWAYS / WHEN_PAUSED'], ['await get_tree().create_timer(1.0).timeout', 'create_timer without process_always=false'],
    ['tw.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)', 'tween that runs while paused'], ['get_tree().paused = true', 'the game pauses the tree']];
  for (const [line, rule] of cases) {
    const d = copyRef(); fs.appendFileSync(path.join(d, 'scripts', 'main.gd'), `\nfunc _seeded() -> void:\n\t${line}\n`);
    assert.ok(efsLint(d, { domainOf: declared(refManifest) }).some((f) => f.rule === rule && f.site === 'scripts/main.gd:_seeded'), rule);   // in a game rule: declared or not, refused
  }
  const d = copyRef(); fs.writeFileSync(path.join(d, 'project.godot'), fs.readFileSync(path.join(d, 'project.godot'), 'utf8').replace('physics_ticks_per_second=60', 'physics_ticks_per_second=30'));
  assert.ok(efsLint(d, { rate: 60 }).some((f) => /differs from --fixed-fps/.test(f.rule)));
  assert.ok(efsLint(path.join(STUDIO_ROOT, 'tests', 'fixtures', 'godot', 'attach_always')).some((f) => /ALWAYS/.test(f.rule)));
  assert.ok(!efsLint(REF, { domainOf: declared(refManifest) }).length && !efsLint(REF, { rate: 60, domainOf: declared(refManifest) }).length);
  assert.deepEqual(efsLint(path.join(STUDIO_ROOT, 'tests', 'fixtures', 'godot', 'attach_await')), [], 'awaiting a frame is not a lint finding');
  // create_timer with process_always = false is allowed
  const ok = copyRef(); fs.appendFileSync(path.join(ok, 'scripts', 'main.gd'), '\nfunc _fine() -> void:\n\tawait get_tree().create_timer(1.0, false).timeout\n');
  assert.deepEqual(efsLint(ok, { domainOf: declared(refManifest) }), []);
});

test('T-ADP-SYMBOLS and T-ADP-NAMES: an adapter reaching outside its seams, and a game declaring the runner class, are caught', () => {
  const a = tmp('gs-ad-'); fs.writeFileSync(path.join(a, 'adapter.gd'), 'extends RefCounted\nvar game\nfunc clock() -> int: return game.tick\nfunc x() -> void: game.secret_internal = 1\n');
  assert.deepEqual(adapterSymbols(path.join(a, 'adapter.gd')), ['secret_internal', 'tick']);
  const d = copyRef(); assert.deepEqual(namesCheck(d), []);
  fs.writeFileSync(path.join(d, 'scripts', 'x.gd'), 'class_name GamoStudioRunner\nextends Node\n'); fs.mkdirSync(path.join(d, 'studio'));
  assert.equal(namesCheck(d).length, 2);
});

test('the SDK declares exactly one class_name, GamoStudioRunner (ADAPTER_CONTRACT §5)', () => {
  const sdk = path.join(STUDIO_ROOT, 'sdk', 'godot', 'studio');
  const names = fs.readdirSync(sdk).filter((f) => f.endsWith('.gd')).flatMap((f) => [...fs.readFileSync(path.join(sdk, f), 'utf8').matchAll(/^class_name\s+(\w+)/gm)].map((m) => m[1]));
  assert.deepEqual(names, ['GamoStudioRunner']);
});
