// Step 28 part 1: Quadrillion Corn's clock seam and clock audit (architecture/PILOT_CORN.md §2.1, CLOCK_CONTRACT §6).
// - The seam is inert as shipped: nothing in the game calls studio_seam, only it sets studio_clock, and Main._ready switches
//   the seam's physics step off. The game's own pacer keeps its wall read, its 8-tick cap and its dropped-tick count.
// - Engine-fixed-step eligibility with a project physics rate (60) that is not the quantum's (30): accepted because the game
//   runs no engine physics and its only physics callback is the declared, switched-off clock seam — refused without the
//   declaration, without the switch-off, or with a physics body planted.
// - The census and the time lint fail on a planted unclassified site (the audit is enforced, not decorative).
// - The manifest contract: an inner class's function (file:Class.function) is a valid clock-domain site; clock_seam is
//   validated.
import { tmp } from '../helpers/tmp.mjs';
import { test } from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs'; import path from 'node:path';
import { staticConformance, efsOptions } from '../../src/workspace/conformance.mjs';
import { efsLint, physicsUses, functions } from '../../src/workspace/gdscan.mjs';
import { discover } from '../../src/workspace/discover.mjs';
import { loadManifests } from '../../src/gateway/compose.mjs';
import { backdropBox } from '../../src/core/animation.mjs';
import { suiteProblems } from '../../src/core/timescale.mjs';
import { scenarioProblems } from '../../src/core/scenarios.mjs';
import { STUDIO_ROOT, REPO_ROOT } from '../../src/core/paths.mjs';

const GAME = path.join(REPO_ROOT, 'quadrillion-corn');
const MANIFEST = path.join(STUDIO_ROOT, 'adapters', 'quadrillion-corn', 'studio.json');
const corn = () => discover(REPO_ROOT).projects.find((p) => p.id === 'quadrillion-corn');
const manifest = () => JSON.parse(fs.readFileSync(MANIFEST, 'utf8'));
const failing = (r) => r.checks.filter((c) => !c.ok).map((c) => c.id.split(' ')[0]).sort();

/** A scratch repository: Corn's scripts and scenes and its adapter, either mutated. */
function scratch({ game, adapter } = {}) {
  const repo = tmp('gs-corn28-');
  fs.cpSync(GAME, path.join(repo, 'quadrillion-corn'), { recursive: true, filter: (src) => { const r = path.relative(GAME, src); return r === '' || !/^(\.godot|assets|art_src|docs|evidence|test-results)(\/|$)/.test(r); } });
  fs.mkdirSync(path.join(repo, 'quadrillion-corn', 'assets', 'art'), { recursive: true }); fs.copyFileSync(path.join(GAME, 'assets', 'art', 'manifest.json'), path.join(repo, 'quadrillion-corn', 'assets', 'art', 'manifest.json'));      // the data file that its adapter names
  const ad = path.join(repo, 'gamo-studio', 'adapters', 'quadrillion-corn'); fs.mkdirSync(ad, { recursive: true });
  for (const f of ['adapter.gd', 'studio.json', 'content.schema.json']) fs.copyFileSync(path.join(STUDIO_ROOT, 'adapters', 'quadrillion-corn', f), path.join(ad, f));
  game?.(path.join(repo, 'quadrillion-corn')); adapter?.(ad);
  return { repo, dir: path.join(repo, 'quadrillion-corn'), report: () => staticConformance({ ...corn() }, repo) };
}
const edit = (file, from, to) => { const s = fs.readFileSync(file, 'utf8'); assert.equal(s.split(from).length, 2, `exactly one "${from.slice(0, 60)}" in ${file}`); fs.writeFileSync(file, s.replace(from, to)); };

test('T-CORN-SEAM-INERT: as shipped nothing turns the clock seam on; the pacer keeps its wall clock, cap and dropped count', () => {
  const main = fs.readFileSync(path.join(GAME, 'scripts', 'Main.gd'), 'utf8');
  const fns = functions(main); const fn = (n) => fns.find((f) => f.name === n); const body = (n) => fn(n).lines.map(([, l]) => l.replace(/#.*$/, '')).join('\n');
  // no game script calls the seam's switch or writes its flag: only studio_seam itself
  for (const f of fs.readdirSync(path.join(GAME, 'scripts')).filter((x) => x.endsWith('.gd'))) {
    const t = fs.readFileSync(path.join(GAME, 'scripts', f), 'utf8');
    for (const g of functions(t)) for (const [n, l] of g.lines) {
      const c = l.replace(/#.*$/, '');
      if (/\bstudio_seam\s*\(/.test(c) && !/^\s*func\s+studio_seam/.test(c)) assert.fail(`${f}:${n} calls studio_seam`);
      // by name too (part-2 review P4 R2: call("studio_seam", true, Callable()) passed this test): any string naming the switch
      if (/["']studio_seam["']/.test(c)) assert.fail(`${f}:${n} names studio_seam in a string (a call by name)`);
      // the engine's internal physics step (part-2 review P4 R12, inside functions the manifest already declares)
      if (/\bset_physics_process_internal\s*\((?!\s*false\s*\))|\bNOTIFICATION_(INTERNAL_)?PHYSICS_PROCESS\b/.test(c)) assert.fail(`${f}:${n} the engine's internal physics step: ${c.trim()}`);
      if (/\bstudio_clock\s*=(?!=)/.test(c) && !(f === 'Main.gd' && g.name === 'studio_seam')) assert.fail(`${f}:${n} writes studio_clock`);
      if (/\btick_clock\s*=(?!=)/.test(c) && !(f === 'Main.gd' && g.name === 'studio_seam')) assert.fail(`${f}:${n} writes tick_clock`);
      // the seam's physics step is switched only in two places: off in Main._ready, and by studio_seam (part-1 review F3: the
      // game enabling its own physics step at frame 10 passed this test, and production then ticked twice a frame)
      if (/\bset_physics_process\b/.test(c) && !(f === 'Main.gd' && (g.name === 'studio_seam' || (g.name === '_ready' && /^\s*set_physics_process\(false\)\s*$/.test(c)))))
        assert.fail(`${f}:${n} switches physics processing outside Main._ready's switch-off and studio_seam: ${c.trim()}`);
      if (/\b(physics_frame|_physics_process)\b/.test(c) && !(f === 'Main.gd' && g.name === '_physics_process' && /^\s*func\s/.test(c))) assert.fail(`${f}:${n} another physics-step hook: ${c.trim()}`);
    }
  }
  assert.match(main, /^var studio_clock: bool = false/m);
  assert.match(body('_ready'), /^\s*set_physics_process\(false\)/m, 'the seam\'s physics step is switched off at ready');
  // the production pacer: the wall read, the cap and the drop count, unchanged in substance
  assert.match(body('_realtime_ticks'), /Time\.get_ticks_usec\(\)[\s\S]*_acc \+= float\(now - _last_usec\) \/ 1_000_000\.0[\s\S]*_update_portrait\(\)[\s\S]*if _held\(\):\s*\n\s*_acc = 0\.0[\s\S]*while _acc >= Defs\.TICK and ticks < Defs\.MAX_TICKS_PER_FRAME:/);
  assert.match(body('_process'), /if studio_clock:[\s\S]*else:\s*\n\s*ticks = _realtime_ticks\(\)[\s\S]*_dispatch\(sim\.drain_events\(\)\)\s*\n\s*if _acc >= Defs\.TICK:\s*\n\s*dropped_ticks \+= int\(_acc \/ Defs\.TICK\)/);
  assert.match(body('_process'), /var alpha: float = 1\.0 if studio_clock else clampf\(_acc \/ Defs\.TICK, 0\.0, 1\.0\)/);
  // the seam's tick is the same statements as the pacer's, behind the game's own hold
  assert.match(body('_physics_process'), /_update_portrait\(\)\s*\n\s*if _held\(\):\s*\n\s*return\s*\n\s*_tick\(\)/);
  assert.match(body('_tick'), /cmd_now = _command\(\)\s*\n\s*sim\.set_move\(cmd_now\)\s*\n\s*sim\.step\(\)/);
});

test('T-EFS-PHYSRATE: Corn is eligible at 30 with a project rate of 60 — no engine physics, its one physics callback the declared, switched-off seam', () => {
  const m = manifest(); const opts = efsOptions(m, corn());
  assert.equal(opts.rate, 30); assert.equal(opts.clockSeam, 'scripts/Main.gd:_physics_process');
  assert.match(fs.readFileSync(path.join(GAME, 'project.godot'), 'utf8').match(/physics_ticks_per_second=(\d+)/)?.[0] ?? 'physics_ticks_per_second=60', /=60$/, 'Corn keeps the engine default (60): Studio sets 30 at launch, the shipped game is untouched');
  assert.deepEqual(efsLint(GAME, opts), []);
  assert.deepEqual(physicsUses(GAME, opts.clockSeam, opts.clockSwitch), []);
  const rateFinding = (d, o) => efsLint(d, o).filter((f) => /differs from --fixed-fps/.test(f.rule));
  // without the declaration, the seam's callback is a physics callback at another rate: refused
  assert.equal(rateFinding(GAME, { ...opts, clockSeam: null }).length, 1);
  // the declared seam that is not switched off at ready runs at 30 instead of 60 in a Studio session: refused
  const noSwitch = scratch({ game: (d) => edit(path.join(d, 'scripts', 'Main.gd'), '\tset_physics_process(false)           # the clock seam', '\tpass           # the clock seam') });
  assert.equal(rateFinding(noSwitch.dir, opts).length, 1, 'a seam left on as shipped is engine physics');
  // a physics body anywhere: refused, seam or not
  const body = scratch({ game: (d) => fs.appendFileSync(path.join(d, 'scripts', 'Main.gd'), '\nfunc _planted() -> void:\n\tvar b := CharacterBody2D.new()\n\tb.free()\n') });
  assert.match(rateFinding(body.dir, opts)[0]?.line ?? '', /CharacterBody2D/);
  assert.ok(failing(body.report()).includes('T-EFS-LINT'));
});

test('T-EFS-PHYSRATE-PLANTS (part-1 review F1): every physics-step dependency planted in Corn is refused at a project rate that is not the quantum\'s', () => {
  const m = manifest(); const opts = efsOptions(m, corn());
  assert.equal(opts.clockSwitch, 'Main.studio_seam');
  const MAIN = (d) => path.join(d, 'scripts', 'Main.gd');
  const rateFinding = (d, o = opts) => efsLint(d, o).filter((f) => /differs from --fixed-fps/.test(f.rule));
  assert.deepEqual(rateFinding(GAME), [], 'the committed game is eligible');
  const plants = {
    'L1 await get_tree().physics_frame in the tick': (d) => edit(MAIN(d), '\tsim.step()\n', '\tsim.step()\n\tawait get_tree().physics_frame\n'),
    'L2 a scene Timer processed in the physics step': (d) => fs.appendFileSync(path.join(d, 'scenes', 'Main.tscn'), '\n[node name="RuleTimer" type="Timer" parent="."]\nprocess_callback = 0\nwait_time = 0.05\nautostart = true\n'),
    'L3 a tween processed in the physics step': (d) => fs.appendFileSync(MAIN(d), '\nfunc _planted_tween() -> void:\n\tvar t := create_tween()\n\tt.set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)\n\tt.tween_callback(sim.step)\n'),
    'L4 a handler on the physics_frame signal': (d) => edit(MAIN(d), '\t_load_game()\n\n\nfunc _process', '\t_load_game()\n\tget_tree().physics_frame.connect(_on_pf)\n\n\nfunc _on_pf() -> void:\n\tsim.step()\n\n\nfunc _process'),
    'L5 the game switches its own seam on (set_physics_process(true) in _process)': (d) => edit(MAIN(d), '\tframes += 1\n', '\tframes += 1\n\tif frames == 10:\n\t\tset_physics_process(true)\n'),
    'L5b the game calls its own seam switch': (d) => edit(MAIN(d), '\tframes += 1\n', '\tframes += 1\n\tif frames == 10:\n\t\tstudio_seam(true, Callable())\n'),
    'L6 the switch-off made conditional in _ready': (d) => edit(MAIN(d), '\tset_physics_process(false)           # the clock seam', '\tif OS.has_feature("editor"):\n\t\tset_physics_process(false)           # the clock seam'),
    'L6b an early return in _ready before the switch-off': (d) => edit(MAIN(d), '\t_pacer_rebase()\n\tset_physics_process(false)', '\t_pacer_rebase()\n\tif OS.has_feature("editor"):\n\t\treturn\n\tset_physics_process(false)'),
    'L7 the physics interpolation fraction read in a rule': (d) => edit(MAIN(d), '\tsim.step()\n', '\tsim.step()\n\tif Engine.get_physics_interpolation_fraction() > 0.5: sim.money += 1\n'),
    'L8 project physics interpolation on': (d) => fs.appendFileSync(path.join(d, 'project.godot'), '\n[physics]\n\ncommon/physics_interpolation=true\n'),
    'L9 an AnimationPlayer processed in the physics step': (d) => fs.appendFileSync(path.join(d, 'scenes', 'Main.tscn'), '\n[node name="RuleAnim" type="AnimationPlayer" parent="."]\ncallback_mode_process = 0\n'),
    'L10 a CharacterBody2D (control: refused before F1 too)': (d) => fs.appendFileSync(MAIN(d), '\nfunc _planted() -> void:\n\tvar b := CharacterBody2D.new()\n\tb.free()\n'),
    // part-2 review P4 (its probes/lint_mutations.mjs plants, verbatim)
    'R1 set_physics_process_internal(true) and a NOTIFICATION_INTERNAL_PHYSICS_PROCESS tick in a new Main._notification': (d) => edit(MAIN(d), '\t_load_game()\n\n\nfunc _process', '\t_load_game()\n\tset_physics_process_internal(true)\n\n\nfunc _notification(what: int) -> void:\n\tif what == NOTIFICATION_INTERNAL_PHYSICS_PROCESS:\n\t\tsim.step()\n\n\nfunc _process'),
    'R2 the seam switch called by name (call("studio_seam", true, Callable()))': (d) => edit(MAIN(d), '\tframes += 1\n', '\tframes += 1\n\tif frames == 10:\n\t\tcall("studio_seam", true, Callable())\n'),
    'R2b the seam switch deferred by name (&"studio_seam")': (d) => edit(MAIN(d), '\tframes += 1\n', '\tframes += 1\n\tif frames == 10:\n\t\tcall_deferred(&"studio_seam", true, Callable())\n'),
    'R4 a NavigationAgent2D in the main scene (its avoidance runs on the physics step)': (d) => fs.appendFileSync(path.join(d, 'scenes', 'Main.tscn'), '\n[node name="Nav" type="NavigationAgent2D" parent="."]\navoidance_enabled = true\n'),
    'R12 inside functions the manifest already declares: Hud._ready switches the internal physics step on, Hud._notification acts on it': (d) => { const H = path.join(d, 'scripts', 'Hud.gd'); edit(H, '\tlayer = 10\n', '\tlayer = 10\n\tset_physics_process_internal(true)\n'); edit(H, '\t\tcancel_all()\n', '\t\tcancel_all()\n\tif what == NOTIFICATION_INTERNAL_PHYSICS_PROCESS:\n\t\t_pulse += 1.0\n'); },
  };
  for (const [name, plant] of Object.entries(plants)) {
    const sc = scratch({ game: plant });
    assert.equal(rateFinding(sc.dir).length, 1, `${name}: refused (${JSON.stringify(physicsUses(sc.dir, opts.clockSeam, opts.clockSwitch))})`);
    assert.ok(failing(sc.report()).includes('T-EFS-LINT'), `${name}: conformance fails T-EFS-LINT`);
  }
  // a project rate other than R without a declared clock seam is refused outright (as before Step 28), physics or not
  assert.match(rateFinding(GAME, { ...opts, clockSeam: null, clockSwitch: null })[0]?.line ?? '', /no clock_seam is declared/);
  // a literal switch-off anywhere is harmless and stays accepted (Corn has none besides _ready's; planted here)
  const harmless = scratch({ game: (d) => edit(MAIN(d), '\tframes += 1\n', '\tframes += 1\n\tif frames == -1:\n\t\tset_physics_process(false)\n\t\tset_physics_process_internal(false)\n') });
  assert.deepEqual(rateFinding(harmless.dir), [], 'a switch-off is not a physics use');
});

test('T-CORN-AUDIT: a planted frame-loop function or time site outside the manifest fails the census or the time lint', () => {
  assert.deepEqual(failing(scratch().report()), [], 'the scratch copy passes as the repository does');
  const fn = scratch({ game: (d) => edit(path.join(d, 'scripts', 'Main.gd'), '\tsim.step()\n', '\tsim.step()\n\t_planted_rule()\n') });
  fs.appendFileSync(path.join(fn.dir, 'scripts', 'Main.gd'), '\nfunc _planted_rule() -> void:\n\tsim.money += 1\n');
  assert.ok(failing(fn.report()).includes('T-ADP-CENSUS'), 'a per-tick helper nobody classified');
  const wall = scratch({ game: (d) => edit(path.join(d, 'scripts', 'Main.gd'), '\tsim.step()\n', '\tsim.step()\n\tif Time.get_ticks_msec() % 2 == 0: sim.money += 1\n') });
  const r = wall.report();
  assert.ok(failing(r).includes('T-CLK-LINT') || failing(r).includes('T-EFS-LINT'), JSON.stringify(failing(r)));
  assert.ok(failing(r).includes('T-EFS-LINT'), 'a wall read in the tick (_tick, declared game) is not eligible');
  // the inventory names every census site: dropping the seam's entry is caught
  const inv = scratch({ adapter: (ad) => { const f = path.join(ad, 'studio.json'); const m = JSON.parse(fs.readFileSync(f, 'utf8')); m.frame_loop_inventory = m.frame_loop_inventory.filter((e) => e.where !== 'scripts/Main.gd:_physics_process'); fs.writeFileSync(f, JSON.stringify(m)); } });
  assert.ok(failing(inv.report()).includes('T-ADP-CENSUS'));
});

test('T-CORN-AUDIT-FPS (Step 28 functional QA D8): a frame-rate read deciding a rule is a wall read — both lints refuse it; Corn\'s own diagnostic reads are declared wall-operational', () => {
  // the QA's variant: Main's tick stops the player every 50th tick when the engine draws fewer than 45 frames a second. It
  // passed adapter.conformance (T-EFS-LINT and T-CLK-LINT) and diverged at 20x, where the frame rate is not 1x's
  // round 2's D12: the monitor named through its enum (Performance.Monitor.TIME_FPS, valid in Godot 4.7) passed both lints and
  // diverged at 20x; so did a space before the parenthesis and a method reference (Engine.get_frames_per_second.call())
  for (const read of ['Engine.get_frames_per_second() < 45', 'Performance.get_monitor(Performance.TIME_FPS) < 45', 'Performance.get_monitor(Performance.TIME_PROCESS) > 0.02', 'Performance.get_monitor(0) < 45',
    'Performance.get_monitor(Performance.Monitor.TIME_FPS) < 45', 'Performance.get_monitor (Performance.Monitor.TIME_PROCESS) > 0.02', 'Performance.get_monitor (1) > 0.02',
    'Engine.get_frames_per_second () < 45', 'Engine.get_frames_per_second.call() < 45']) {
    const v = scratch({ game: (d) => edit(path.join(d, 'scripts', 'Main.gd'), '\tsim.step()\n', `\tsim.step()\n\tif ${read} and sim.tick % 50 == 0: sim.money += 1\n`) });
    const f = failing(v.report());
    assert.ok(f.includes('T-EFS-LINT'), `${read}: not eligible for engine-fixed-step (${JSON.stringify(f)})`);
  }
  // a monitor that is not time (a node count, memory) is not a clock read
  const nodes = scratch({ game: (d) => edit(path.join(d, 'scripts', 'Main.gd'), '\tsim.step()\n', '\tsim.step()\n\tif Performance.get_monitor(Performance.OBJECT_NODE_COUNT) < 0: sim.money += 1\n') });
  assert.deepEqual(failing(nodes.report()), [], 'a node count is not time');
  // Corn reads its process time in two diagnostic dumps: declared, and only those
  const cd = manifest().clock_domains.filter((c) => ['scripts/Debug.gd:block', 'scripts/Main.gd:snapshot'].includes(c.where));
  assert.deepEqual(cd.map((c) => [c.where, c.domain]).sort(), [['scripts/Debug.gd:block', 'wall-operational'], ['scripts/Main.gd:snapshot', 'wall-operational']]);
});

test('T-CORN-AUDIT-SPACING (Step 28 round 3: functional QA R3-F1, time QA D17): a time-relevant call is found however it is spaced or called — a space before the parenthesis, a method reference', () => {
  // round 3's variant: Main's tick reads the physics frame counter with a space before the parenthesis; it passed both lints
  // and session.start and replayed unequal at 1x and 20x, while the same line without the space was refused
  for (const [read, line] of [['Engine.get_physics_frames () % 50 == 0', 'if'], ['Engine.get_process_frames () % 50 == 0', 'if'], ['Engine.get_frames_drawn () % 50 == 0', 'if'],
    ['Engine.get_physics_frames.call() % 50 == 0', 'if'], ['OS.delay_msec (1)', 'do'],
    // round 3's D17 (time QA): the frame-rate monitor through its Callable, by number
    ['Performance.get_monitor.call(0) < 45', 'if'], ['Performance.get_monitor.callv([0]) < 45', 'if'], ['Performance.get_monitor.call(Performance.Monitor.TIME_FPS) < 45', 'if'],
    // round 4's R4-F2 (functional QA): a space around the member dot
    ['Time .get_ticks_msec() % 50 == 0', 'if'], ['Engine. get_frames_per_second() < 45', 'if']]) {
    const body = line === 'if' ? `\tif ${read} and sim.tick % 7 == 0: sim.money += 1\n` : `\tif sim.tick % 500 == 0: ${read}\n`;
    const v = scratch({ game: (d) => edit(path.join(d, 'scripts', 'Main.gd'), '\tsim.step()\n', `\tsim.step()\n${body}`) });
    const f = failing(v.report());
    assert.ok(f.includes('T-CLK-LINT'), `${read}: the time lint refuses it (${JSON.stringify(f)})`);
  }
});

test('T-CORN-AUDIT-PHYSICS-SPACING (Step 28 release QA round 4): the engine-fixed-step physics check reads a line in the same call form — a spaced or .call() physics delta read in a rule is refused as the plain one is', () => {
  // release QA's variant: the tick reads get_physics_process_delta_time with a space before the parenthesis (1/60 as
  // shipped, 1/30 under Studio); the plain spelling was refused, the spaced one passed adapter.conformance and time.lint
  const failsOf = (read) => failing(scratch({ game: (d) => edit(path.join(d, 'scripts', 'Main.gd'), '\tsim.step()\n', `\tsim.step()\n\tif ${read} > 0.02 and sim.tick % 7 == 0: sim.money += 1\n`) }).report());
  const plain = failsOf('get_physics_process_delta_time()');
  assert.ok(plain.length > 0, `the plain spelling is refused (${JSON.stringify(plain)})`);
  for (const read of ['get_physics_process_delta_time ()', 'get_physics_process_delta_time.call()']) {
    const f = failsOf(read);
    assert.deepEqual(f, plain, `${read}: refused by the same checks as the plain spelling`);
  }
  // a '#' inside a string is no comment: what follows it on the line is read (release QA round 5)
  const hash = failing(scratch({ game: (d) => edit(path.join(d, 'scripts', 'Main.gd'), '\tsim.step()\n', '\tsim.step()\n\tvar hue := "#"; if get_physics_process_delta_time() > 0.02 and sim.tick % 7 == 0: sim.money += hue.length()\n') }).report());
  assert.deepEqual(hash, plain, 'after a # in a string: refused by the same checks');
});

test('T-CORN-SLOW-LABEL (Step 28 time QA D3, reopened in rounds 2 and 3): the slow capture\'s repeats are named as they happened', async () => {
  const { slowRepeats } = await import('../../tools/acceptance/repeats.mjs');
  // time QA round 2's capture (corn-speed-28 E at 1/4x, 24 frames): repeated 7, fresh 18 — the first frame repeats a picture
  // drawn before the capture began (a repeat and fresh; round 3: not the paused tick 3,196), 3202 is drawn again, and five
  // ticks are drawn twice while running
  const ticks = ['3202', '3202', '3203', '3204', '3205', '3205', '3206', '3207', '3208', '3208', '3209', '3210', '3211', '3211', '3212', '3213', '3214', '3214', '3215', '3216', '3217', '3217', '3218', '3219'];
  assert.match(slowRepeats({ repeated: 7, ticks }), /^7 reported as repeats: 1 the first frame \(its tick already drawn before the capture began\), 1 the first tick drawn again, 5 ticks drawn twice while running/);
  // a quiet capture: the first frame only
  assert.match(slowRepeats({ repeated: 1, ticks: ['10', '11', '12', '13'] }), /^1 reported as repeats: 1 the first frame \(its tick already drawn before the capture began\), 0 the first tick drawn again, 0 ticks drawn twice/);
  assert.equal(slowRepeats({}), '? repeats');
});

test('T-CORN-MANIFEST-28: the manifest contract takes file:Class.function and the clock seam; Corn offers Studio\'s clocks', () => {
  const ps = discover(REPO_ROOT).projects;
  assert.equal(loadManifests(path.join(STUDIO_ROOT, 'adapters'), ps)['quadrillion-corn'].error, undefined);
  const m = manifest();
  assert.deepEqual(m.modes, ['realtime', 'engine-fixed-step', 'step']);
  assert.equal(m.capabilities.engine_fixed_step.level, 'exact');
  assert.ok(m.capabilities.exact_step.level === 'unsupported' && m.capabilities.exact_step.reason.length > 40, 'exact_step');
  // part 2: checkpoints are built (the save plus every other variable of the simulation), with a reason that names what a
  // save leaves out; the route and the matrix are declared beside the adapter
  assert.equal(m.capabilities.snapshot.level, 'exact');
  for (const w of ['swings', 'proc_cd', '_full_notice', '_rates_cache', 'stuck', 'completed_at_tick', 'chunk cache']) assert.ok(m.capabilities.snapshot.reason.includes(w), `snapshot reason names ${w}`);
  assert.equal(m.capabilities.presentation_binding.level, 'tolerance');
  for (const [k, f] of [['scenarios', 'natural-route.json'], ['timescale', 'corn-matrix.json']]) assert.ok(fs.existsSync(path.join(STUDIO_ROOT, 'adapters', 'quadrillion-corn', m[k].dir, f)), `${k}: ${f}`);
  // and both are valid (part 3: a 301-character "why" in the matrix made timescale.run refuse the suite at run time, and no
  // test had read it): the suite against its schema and rules, the route against the scenario contract
  const suite = JSON.parse(fs.readFileSync(path.join(STUDIO_ROOT, 'adapters', 'quadrillion-corn', m.timescale.dir, 'corn-matrix.json'), 'utf8'));
  const route = JSON.parse(fs.readFileSync(path.join(STUDIO_ROOT, 'adapters', 'quadrillion-corn', m.scenarios.dir, 'natural-route.json'), 'utf8'));
  assert.deepEqual(suiteProblems(suite, { endTick: route.end.max_ticks }), [], 'corn-matrix is a valid suite');
  assert.deepEqual(scenarioProblems(route), [], 'natural-route is a valid scenario');
  // the adapter says what its manifest says (part-1 review F7: the runtime reported exact)
  const ad = fs.readFileSync(path.join(STUDIO_ROOT, 'adapters', 'quadrillion-corn', 'adapter.gd'), 'utf8');
  assert.match(ad, /"presentation_binding": "tolerance"/);
  assert.ok(m.clock_domains.some((d) => d.where === 'scripts/WorldView.gd:BandNode._draw'));
  const where = new Set(); for (const d of m.clock_domains) { assert.ok(!where.has(d.where), `one domain per site: ${d.where}`); where.add(d.where); }
  const bad = (mut) => { const dir = tmp('gs-corn28m-'); fs.mkdirSync(path.join(dir, 'quadrillion-corn'), { recursive: true }); const x = structuredClone(m); mut(x); fs.writeFileSync(path.join(dir, 'quadrillion-corn', 'studio.json'), JSON.stringify(x)); return loadManifests(dir, ps.filter((p) => p.id === 'quadrillion-corn'))['quadrillion-corn'].error; };
  assert.match(bad((x) => { x.clock_seam.where = 'scripts/Main.gd:_process'; }) ?? '', /clock_seam/);
  assert.match(bad((x) => { x.clock_seam.reason = 'short'; }) ?? '', /clock_seam/);
  assert.match(bad((x) => { x.clock_domains[0].where = 'scripts/Main.gd:a..b'; }) ?? '', /clock_domains/);
});

test('T-CORN-CKPT-SKIP (part-2 review P8): a Corn checkpoint leaves out exactly the documented variables, none of them a rule\'s state', () => {
  // the review's M-B2 added "swings" to SKIP.sim: the matrix stayed equal (nothing on the route reads it) and no test pinned the list
  const ad = fs.readFileSync(path.join(STUDIO_ROOT, 'adapters', 'quadrillion-corn', 'adapter.gd'), 'utf8');
  const m = /^const SKIP := (\{.*\})\s*$/m.exec(ad); assert.ok(m, 'adapter.gd declares const SKIP on one line');
  const skip = JSON.parse(m[1]);
  // object references (carried as the objects themselves, or rebuilt by the scene), the event list (empty at a tick
  // boundary: a checkpoint is refused otherwise) and the World's chunk cache (rebuilt from the area seed and the cut sets)
  assert.deepEqual(skip, { sim: ['world', 'frontier', 'robots', '_events'], robots: ['_ref', 'sim'], frontier: ['_ref', 'sim'], world: ['_cache', '_lru', 'chunks_built'] });
  const src = (f) => fs.readFileSync(path.join(GAME, 'scripts', f), 'utf8');
  for (const [file, names] of [['Sim.gd', skip.sim], ['Robots.gd', skip.robots], ['Frontier.gd', skip.frontier], ['World.gd', skip.world]]) for (const n of names) assert.match(src(file), new RegExp(`^var ${n}\\b`, 'm'), `${file} declares ${n}`);
  // what the audit named must be carried (never skipped): the counters a save leaves out
  for (const n of ['swings', 'proc_cd', '_full_notice', 'harvest_cd', 'hits', 'whiffs', 'purchases', 'wasted_damage', 'sales', 'pickups_auto']) {
    assert.ok(!skip.sim.includes(n), `${n} is carried`);
    assert.match(src('Sim.gd'), new RegExp(`^var ${n}\\b`, 'm'), `Sim.gd declares ${n}`);
  }
  // the manifest names what is left out (the chunk cache) and what is carried (the audit's list)
  const reason = manifest().capabilities.snapshot.reason;
  for (const w of ['chunk cache', 'swings', '_full_notice']) assert.ok(reason.includes(w), w);
});

test('T-CORN-CKPT-FILES (Step 28 save QA D1): a Corn checkpoint carries every file of the save the game could bring progress back from', () => {
  // the QA found the checkpoint carrying only the main file: a rewind kept the abandoned run's .bak, which the game's own
  // loader falls back to when the main file is refused, so three sessions at one checkpoint state recovered three games.
  // The list is the game's own (SaveStore.RECOVERY_SUFFIXES on Defs.SAVE_FILE), read from its source, not copied here.
  const src = (f) => fs.readFileSync(path.join(GAME, 'scripts', f), 'utf8');
  const base = /^const SAVE_FILE := "([^"]+)"/m.exec(src('Defs.gd'))?.[1]; assert.ok(base?.startsWith('user://'), 'Defs.SAVE_FILE');
  const sm = /^const RECOVERY_SUFFIXES := (\[.*\])\s*$/m.exec(src('SaveStore.gd')); assert.ok(sm, 'SaveStore.RECOVERY_SUFFIXES on one line');
  const want = JSON.parse(sm[1]).map((s) => base + s);
  // the loader's own fallback is among them (a list that lost it would pass the comparison below by changing both sides)
  assert.match(src('SaveStore.gd'), /load_file[\s\S]*?get_file_as_string\(path \+ "\.bak"\)/, 'load_file reads <save>.bak');
  assert.ok(want.includes(`${base}.bak`), `${base}.bak is a recovery file`);
  const saves = manifest().persistence.gameplay_saves;
  for (const f of want) assert.ok(saves.includes(f), `the checkpoint carries ${f} (persistence.gameplay_saves: ${JSON.stringify(saves)})`);
  // preferences are the player's settings and survive every load: never a gameplay save
  for (const p of manifest().persistence.preferences) assert.ok(!saves.includes(p), `${p} is a preference, not a save`);
});

test('T-TIME-VERIFIED-RUNTIME (part-2 review P5): time.set answers speed_verified per runtime — Corn\'s 20x on native headless only, nothing on the Web', async () => {
  // the real gateway port (speeds, verifiedSpeeds, get) over sessions that carry Corn's real manifest; the runner is faked
  const { Registry } = await import('../../src/registry/registry.mjs');
  const { Gateway } = await import('../../src/gateway/gateway.mjs');
  const { register } = await import('../../src/features/time/commands.mjs');
  const reg = new Registry(); register(reg);
  const gw = new Gateway({ registry: reg, home: tmp('gs-corn28v-') });
  const m = manifest(); let n = 0;
  const session = (runtime) => { const id = `session-20261216T000000000Z-${String(n++).padStart(6, '0')}`; gw.sessions.set(id, { id, project: { id: 'quadrillion-corn' }, runtime, adapter: { manifest: m }, run: { id: 'run-x' }, revision: 0, conformance: 'verified', renderer: 'none', started: 'x' }); return id; };
  const port = { ...gw.port(), checkMode: () => {}, setMode: () => {}, request: async (_id, _cmd, a) => ({ result: { mode: a.mode ?? 'engine-fixed-step', speed: a.speed, tick: '0', held: { reasons: [], frames: 0, ticks_while_held: 0 } } }) };
  const set = async (runtime, speed) => { const r = await reg.invoke('time.set', { session: session(runtime), mode: 'engine-fixed-step', speed }, { sessions: port, ceiling: ['read', 'control'] }); assert.ok(r.ok, JSON.stringify(r.error)); return r; };
  for (const [runtime, speed, want] of [['native-headless', '1', true], ['native-headless', '10', true], ['native-headless', '20', true], ['native-headless', 'max', true], ['native-headless', '15', false],
    ['native-rendered', '1', true], ['native-rendered', '20', false], ['native-rendered', '10', false], ['web', '20', false], ['web', '1', false]]) {
    const r = await set(runtime, speed);
    assert.equal(r.result.speed_verified, want, `${runtime} ${speed}x: speed_verified ${r.result.speed_verified}`);
    if (!want && m.speeds.includes(speed)) assert.ok((r.warnings ?? []).some((w) => w.includes(`not on ${runtime}`)), `${runtime} ${speed}x says why: ${JSON.stringify(r.warnings)}`);
  }
  // a manifest without speeds_by_runtime keeps the old meaning: its speeds hold on every runtime
  delete m.speeds_by_runtime; assert.equal((await set('native-rendered', '20')).result.speed_verified, true);
});

test('T-CONFORM-GAME-COMMIT (part-1 review F9): adapter.conform records the last commit that changed the game, not the checkout\'s HEAD', async () => {
  const { gameCommitAt } = await import('../../src/workspace/conformance.mjs');
  const { execFileSync } = await import('node:child_process');
  const git = (...a) => execFileSync('git', ['-C', REPO_ROOT, ...a], { encoding: 'utf8' }).trim();
  const c = gameCommitAt(REPO_ROOT, 'HEAD', 'quadrillion-corn');
  assert.match(c, /^[0-9a-f]{40}$/);
  assert.equal(c, git('log', '-1', '--format=%H', 'HEAD', '--', 'quadrillion-corn'));
  assert.ok(git('show', '--name-only', '--format=', c).split('\n').some((f) => f.startsWith('quadrillion-corn/')), 'the commit changed the game\'s folder');
  assert.equal(git('rev-parse', `${c}:quadrillion-corn`), git('rev-parse', 'HEAD:quadrillion-corn'), 'and holds the tree HEAD holds');
  // a commit that is not the game's last one (a later Studio-only commit) is never what is recorded for the game
  const studioOnly = git('log', '-1', '--format=%H', 'HEAD', '--', 'gamo-studio');
  if (studioOnly !== c) assert.notEqual(gameCommitAt(REPO_ROOT, studioOnly, 'quadrillion-corn'), studioOnly);
});

test('T-ANIM-BACKDROP-STRETCH: animation.capture measures only the pixels its backdrop covers whole — at Corn\'s 4/3 stretch the edge rows are the game\'s', () => {
  // corn-pilot-e2e e2e-1: in a step-mode Corn session at 1280x720 (a 960x540 game, 4/3) the crop's last row was the field
  // behind the backdrop, so the body ran to the crop's bottom: residual 217 px on all 12 frames, the capture failed
  for (const [rect, st, W, H] of [[[184, 196, 272, 325], 4 / 3, 1280, 720], [[179, 191, 271, 339], 4 / 3, 1280, 720], [[97, 13, 55, 77], 1.5, 960, 540]]) {
    const [x, y, w, h] = backdropBox(rect, st, W, H);
    assert.ok(x >= rect[0] * st && y >= rect[1] * st && x + w <= (rect[0] + rect[2]) * st + 1e-9 && y + h <= (rect[1] + rect[3]) * st + 1e-9, `inside the rect: ${[x, y, w, h]} for ${rect} at ${st}`);
    assert.ok(x - 1 < rect[0] * st && y - 1 < rect[1] * st && x + w + 1 > (rect[0] + rect[2]) * st && y + h + 1 > (rect[1] + rect[3]) * st, 'and no whole pixel of it left out');
    const old = [Math.floor(rect[1] * st), Math.ceil(rect[3] * st)];
    assert.ok(old[0] < y || old[0] + old[1] > y + h, 'the old crop took a row the backdrop only partly covers');
  }
  // at an integer stretch (the reference sandbox) the box is the rect scaled, as before
  for (const st of [1, 2]) assert.deepEqual(backdropBox([179, 191, 272, 169], st, 1280, 720), [179 * st, 191 * st, 272 * st, Math.min(169 * st, 720 - 191 * st)]);
  assert.deepEqual(backdropBox([600, 300, 100, 100], 1, 640, 360), [600, 300, 40, 60], 'clipped to the picture');
});

test('T-LINT-HASH (the review of Step 28 round 5\'s answers): a # inside a string hides nothing from any of the lints: a clock read, an early return, a caller, a handler, a name the adapter reaches', async () => {
  const D = await import('../../src/workspace/gdscan.mjs'); const dir = tmp('gs-hash-'); fs.mkdirSync(path.join(dir, 'scripts')); fs.writeFileSync(path.join(dir, 'project.godot'), 'config_version=5\n[application]\nconfig/name="x"\n');
  const put = (t) => fs.writeFileSync(path.join(dir, 'scripts', 'Main.gd'), t); const same = (make, look) => { put(make('x')); const plain = JSON.stringify(look()); put(make('#')); const hash = JSON.stringify(look()).replaceAll('#', 'x'); return [plain, hash]; };
  const cases = {
    'a clock read': [(c) => `extends Node\nfunc _process(_d):\n\tvar h := "${c}"; Time.get_ticks_msec()\n`, () => D.efsLint(dir, { rate: 60 }), /wall-clock read/],
    'an early return before the switch-off': [(c) => `extends Node2D\n\nfunc _ready() -> void:\n\tif name == "${c}": return\n\tset_physics_process(false)\n\nfunc studio_seam(on: bool) -> void:\n\tset_physics_process(on)\n\nfunc _physics_process(_d: float) -> void:\n\tpass\n`, () => D.physicsUses(dir, 'scripts/Main.gd:_physics_process', 'Main.studio_seam'), /set_physics_process|_physics_process/],
    'a function called from the frame': [(c) => `extends Node2D\n\nfunc _process(_d: float) -> void:\n\tvar c := "${c}"; grow()\n\nfunc grow() -> void:\n\tposition.x += 1\n`, () => D.census(dir), /grow/],
    'a handler': [(c) => `extends Node2D\n\nfunc _ready() -> void:\n\tvar c := Color("${c}"); $B.pressed.connect(_on_it)\n\nfunc _on_it() -> void:\n\tposition.x += 1\n`, () => D.census(dir), /_on_it/],
  };
  for (const [what, [make, look, says]] of Object.entries(cases)) { const [plain, hash] = same(make, look); assert.match(plain, says, what); assert.equal(hash, plain, what); }
  const a = path.join(dir, 'adapter.gd'); const names = (c) => { fs.writeFileSync(a, `extends RefCounted\nvar game\nfunc f():\n\tvar x := "${c}"; game.secret_var = 1\n`); return JSON.stringify(D.adapterSymbols(a)); }; assert.match(names('x'), /secret_var/); assert.equal(names('#'), names('x'), 'a name of the game');
});
