// Step 07 static conformance (ADAPTER_CONTRACT §4–§6, CLOCK_CONTRACT §6): census, lint, seams, names —
// each with a planted defect that must be caught.
import { tmp } from '../helpers/tmp.mjs';
import { test } from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs'; import path from 'node:path';
import { census, unclassified, efsLint, adapterSymbols, namesCheck } from '../../src/workspace/gdscan.mjs';
import { staticConformance, efsOptions } from '../../src/workspace/conformance.mjs';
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

test('T-ADP-CENSUS: rules planted outside the inventory are caught in every realistic shape (review H-2)', () => {
  assert.deepEqual(unclassified(census(REF), inventory), []);
  const plants = [
    ['a new top-level callback', (d) => fs.appendFileSync(path.join(d, 'scripts', 'player.gd'), '\nfunc _process(_d: float) -> void:\n\tif dashes > 3:\n\t\tcooldown = 0\n'), 'scripts/player.gd:_process'],
    ['a signal handler connected inside an inventoried function', (d) => { const f = path.join(d, 'scripts', 'main.gd'); fs.writeFileSync(f, fs.readFileSync(f, 'utf8').replace('\texit.body_entered.connect(_on_exit)', '\texit.body_entered.connect(_on_exit)\n\texit.body_exited.connect(_on_leave)') + '\nfunc _on_leave(_b: Node2D) -> void:\n\tcoins += 1\n'); }, 'scripts/main.gd:_on_leave'],
    ['a per-tick helper called from _physics_process', (d) => { const f = path.join(d, 'scripts', 'player.gd'); fs.writeFileSync(f, fs.readFileSync(f, 'utf8').replace('\tmove_and_slide()', '\tmove_and_slide()\n\t_drift()') + '\nfunc _drift() -> void:\n\tposition.x += 1.0\n'); }, 'scripts/player.gd:_drift'],
    ['an inner class with its own _process', (d) => fs.appendFileSync(path.join(d, 'scripts', 'main.gd'), '\nclass Ticker:\n\textends Node\n\tfunc _process(_d: float) -> void:\n\t\tpass\n'), 'scripts/main.gd:Ticker._process'],
    ['a [connection] in a scene with its handler', (d) => { fs.appendFileSync(path.join(d, 'main.tscn'), '\n[connection signal="ready" from="." to="." method="_on_scene_ready"]\n'); fs.appendFileSync(path.join(d, 'scripts', 'main.gd'), '\nfunc _on_scene_ready() -> void:\n\tcoins = 5\n'); }, 'scripts/main.gd:_on_scene_ready'],
    ['a deferred-call target', (d) => { const f = path.join(d, 'scripts', 'main.gd'); fs.writeFileSync(f, fs.readFileSync(f, 'utf8').replace('\t_save()\n', '\t_save()\n\t_late.call_deferred()\n') + '\nfunc _late() -> void:\n\tcoins += 1\n'); }, 'scripts/main.gd:_late'],
    // the idioms the Step 07 delta re-check found missing (M-D1), each planted on its own
    ...[['connect("signal", handler)', '\texit.connect("body_exited", _idiom_a)', '_idiom_a'], ['Callable(other, "m")', '\texit.body_exited.connect(Callable(self, "_idiom_b"))', '_idiom_b'],
      ['call("m")', '\tcall("_idiom_c")', '_idiom_c'], ['tween_callback(m)', '\tcreate_tween().tween_callback(_idiom_d)', '_idiom_d']].map(([what, line, fn]) => [what, (d) => { const f = path.join(d, 'scripts', 'main.gd'); fs.writeFileSync(f, fs.readFileSync(f, 'utf8').replace('\texit.body_entered.connect(_on_exit)', `\texit.body_entered.connect(_on_exit)\n${line}`) + `\nfunc ${fn}(_x = null) -> void:\n\tcoins += 1\n`); }, `scripts/main.gd:${fn}`]),
  ];
  // Callable(other, "m") with the handler in another object's script (Step 09 delta G-2: it was planted as Callable(self, …))
  plants.push(['Callable(other, "m") on another object', (d) => {
    const f = path.join(d, 'scripts', 'main.gd'); fs.writeFileSync(f, fs.readFileSync(f, 'utf8').replace('\texit.body_entered.connect(_on_exit)', '\texit.body_entered.connect(_on_exit)\n\texit.body_exited.connect(Callable(player, "_idiom_e"))'));
    fs.appendFileSync(path.join(d, 'scripts', 'player.gd'), '\nfunc _idiom_e(_b: Node2D) -> void:\n\tdashes += 1\n');
  }, 'scripts/player.gd:_idiom_e']);
  for (const [what, plant, where] of plants) {
    const d = copyRef(); plant(d);
    assert.ok(unclassified(census(d), inventory).some((u) => u.where === where), `${what}: ${where} not reported`);
  }
});

test('hold reasons: every declared reason needs an inventory site and every site reason must be declared (the check was a tautology; review H-2)', () => {
  const ref = discover(REPO_ROOT).projects.find((p) => p.id === 'gamo-studio-reference-sandbox');
  const man = path.join(STUDIO_ROOT, 'reference', 'adapter', 'studio.json'); const orig = fs.readFileSync(man, 'utf8');
  const check = (mutate) => {
    const repo = tmp('gs-holds-'); const studio = path.join(repo, 'gamo-studio', 'reference'); fs.mkdirSync(studio, { recursive: true });
    fs.cpSync(path.join(STUDIO_ROOT, 'reference'), studio, { recursive: true });
    const m = JSON.parse(orig); mutate(m); fs.writeFileSync(path.join(studio, 'adapter', 'studio.json'), JSON.stringify(m));
    return staticConformance({ ...ref, path: 'gamo-studio/reference/sandbox' }, repo).checks.find((c) => c.id.startsWith('hold reasons'));
  };
  assert.equal(check(() => {}).ok, true);
  assert.equal(check((m) => m.hold_reasons.push('portrait')).ok, false, 'a declared reason with no site');
  assert.equal(check((m) => { m.frame_loop_inventory.find((e) => e.where === 'scripts/main.gd:_notification').hold_reasons.push('anything_at_all'); }).ok, false, 'a site naming an undeclared reason');
});

test('T-OBS-PROJECTION in conformance: a manifest whose redacted field is canonical fails static conformance (the check is wired, not only the helper: Step 11 delta L-6)', () => {
  const ref = discover(REPO_ROOT).projects.find((p) => p.id === 'gamo-studio-reference-sandbox');
  const orig = fs.readFileSync(path.join(STUDIO_ROOT, 'reference', 'adapter', 'studio.json'), 'utf8');
  const run = (mutate) => {
    const repo = tmp('gs-proj-'); const studio = path.join(repo, 'gamo-studio', 'reference'); fs.mkdirSync(studio, { recursive: true });
    fs.cpSync(path.join(STUDIO_ROOT, 'reference'), studio, { recursive: true });
    const m = JSON.parse(orig); mutate(m); fs.writeFileSync(path.join(studio, 'adapter', 'studio.json'), JSON.stringify(m));
    return staticConformance({ ...ref, path: 'gamo-studio/reference/sandbox' }, repo).checks.find((c) => c.id.startsWith('T-OBS-PROJECTION'));
  };
  assert.equal(run(() => {}).ok, true);
  assert.equal(run((m) => { m.projection.fields.find((f) => f.path === 'coins').redact = true; }).ok, false, 'a redacted canonical field');
});

test('T-EFS-LINT: each ineligible pattern is refused in scripts and scenes, a declared wall-guard or hold site is not, the reference is clean (review H-1)', () => {
  const refManifest = JSON.parse(fs.readFileSync(path.join(STUDIO_ROOT, 'reference', 'adapter', 'studio.json'), 'utf8'));
  const opts = (m) => efsOptions(m, { physics_ticks_per_second: 60 });
  assert.deepEqual(efsLint(REF, opts(refManifest)), []);
  // undeclared, the wall-guard toast and banner and the banner's declared tree pause are all ineligible
  const undeclared = new Set(efsLint(REF).map((f) => f.site));
  for (const s of ['scripts/toast.gd:_ready', 'scripts/toast.gd:show_toast', 'scripts/banner.gd:_ready', 'scripts/main.gd:_begin_banner', 'scripts/main.gd:banner_done']) assert.ok(undeclared.has(s), s);
  const asGame = structuredClone(refManifest); asGame.clock_domains.find((d) => d.where === 'scripts/toast.gd:*').domain = 'game';
  assert.ok(efsLint(REF, opts(asGame)).some((f) => f.rule === 'wall-clock read'), 'a wall read declared as game time is refused');
  const noHold = structuredClone(refManifest); noHold.frame_loop_inventory.find((e) => e.where === 'scripts/main.gd:_begin_banner').hold_reasons = [];
  assert.ok(efsLint(REF, opts(noHold)).some((f) => f.rule === 'the game pauses the tree'), 'a tree pause that is not a declared hold is refused');
  const cases = [['var t = Time.get_ticks_msec()', 'wall-clock read'], ['var d = Time.get_date_dict_from_system()', 'wall-clock read'], ['process_mode = Node.PROCESS_MODE_ALWAYS', 'process mode ALWAYS / WHEN_PAUSED'],
    ['process_mode = 3', 'process mode ALWAYS / WHEN_PAUSED'], ['await get_tree().create_timer(1.0).timeout', 'create_timer without process_always=false'],
    ['tw.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)', 'tween that runs while paused'], ['get_tree().paused = true', 'the game pauses the tree'], ['get_tree().set_pause(true)', 'the game pauses the tree']];
  for (const [line, rule] of cases) {
    const d = copyRef(); fs.appendFileSync(path.join(d, 'scripts', 'main.gd'), `\nfunc _seeded() -> void:\n\t${line}\n`);
    assert.ok(efsLint(d, opts(refManifest)).some((f) => f.rule === rule && f.site === 'scripts/main.gd:_seeded'), `${line}: in a game rule, declared or not, refused`);
  }
  // scenes: an ALWAYS node (a Timer that runs while paused) and process_mode on the root
  for (const tscn of ['[node name="Tick" type="Timer" parent="."]\nprocess_mode = 3\nautostart = true\n', '[node name="Pausable" type="Node" parent="."]\nprocess_mode = 2\n']) {
    const d = copyRef(); fs.appendFileSync(path.join(d, 'main.tscn'), `\n${tscn}`);
    assert.ok(efsLint(d, opts(refManifest)).some((f) => /ALWAYS/.test(f.rule) && f.site.startsWith('main.tscn:')), tscn);
  }
  const d = copyRef(); fs.writeFileSync(path.join(d, 'project.godot'), fs.readFileSync(path.join(d, 'project.godot'), 'utf8').replace('physics_ticks_per_second=60', 'physics_ticks_per_second=30'));
  assert.ok(efsLint(d, opts(refManifest)).some((f) => /differs from --fixed-fps/.test(f.rule)), 'the project rate differs from the adapter quantum');
  assert.ok(efsLint(path.join(STUDIO_ROOT, 'tests', 'fixtures', 'godot', 'attach_always')).some((f) => /ALWAYS/.test(f.rule)));
  assert.deepEqual(efsLint(path.join(STUDIO_ROOT, 'tests', 'fixtures', 'godot', 'attach_await')), [], 'awaiting a frame is not a lint finding');
  const ok = copyRef(); fs.appendFileSync(path.join(ok, 'scripts', 'main.gd'), '\nfunc _fine() -> void:\n\tawait get_tree().create_timer(1.0, false).timeout\n');
  assert.deepEqual(efsLint(ok, opts(refManifest)), [], 'create_timer with process_always = false is allowed');
});

test('T-ADP-SYMBOLS and T-ADP-NAMES: an adapter reaching outside its seams (directly, through an alias of game, or by node path), and a game declaring the runner class, are caught', () => {
  const a = tmp('gs-ad-'); fs.writeFileSync(path.join(a, 'adapter.gd'), 'extends RefCounted\nvar game\nfunc clock() -> int: return game.tick\nfunc x() -> void: game.secret_internal = 1\nfunc y() -> void:\n\tvar g = game\n\tg.hidden_one = 2\n\tvar n = game.get_node("World/Boss")\n');
  assert.deepEqual(adapterSymbols(path.join(a, 'adapter.gd')), ['hidden_one', 'node:World/Boss', 'secret_internal', 'tick']);
  const d = copyRef(); assert.deepEqual(namesCheck(d), []);
  fs.writeFileSync(path.join(d, 'scripts', 'x.gd'), 'class_name GamoStudioRunner\nextends Node\n'); fs.mkdirSync(path.join(d, 'studio'));
  assert.equal(namesCheck(d).length, 2);
});

test('the SDK declares exactly one class_name, GamoStudioRunner (ADAPTER_CONTRACT §5)', () => {
  const sdk = path.join(STUDIO_ROOT, 'sdk', 'godot', 'studio');
  const names = fs.readdirSync(sdk).filter((f) => f.endsWith('.gd')).flatMap((f) => [...fs.readFileSync(path.join(sdk, f), 'utf8').matchAll(/^class_name\s+(\w+)/gm)].map((m) => m[1]));
  assert.deepEqual(names, ['GamoStudioRunner']);
});
