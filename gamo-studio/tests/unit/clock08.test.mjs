// Step 08 (#204): the clock's exact arithmetic, the speed grammar, the reference scheduler model,
// the time-domain lint and the time-domain table (TIME_DOMAINS.md, CLOCK_CONTRACT.md §4, §11).
import { tmp } from '../helpers/tmp.mjs';
import { test } from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs'; import path from 'node:path';
import { parseSpeed, targetTicks, targetTicksSplit, simulate, gameSeconds } from '../../src/core/clock.mjs';
import { functions } from '../../src/workspace/gdscan.mjs';
import { timeLint, timeSites, GD_RULES } from '../../src/workspace/timelint.mjs';
import { DOMAINS, CONSUMERS } from '../../src/features/time/domains.mjs';
import { STUDIO_ROOT } from '../../src/core/paths.mjs';

test('speed grammar: rationals, decimals, max and pause are parsed exactly and reduced; out-of-range and malformed speeds are refused', () => {
  const ok = { '1': '1', '20': '20', '1/4': '1/4', '0.25': '1/4', '2.5': '5/2', '3/9': '1/3', '10000/10': '1000', '1/1000': '1/1000', '1000': '1000', '7/3': '7/3', '10.0': '10' };
  for (const [s, want] of Object.entries(ok)) assert.equal(parseSpeed(s).text, want, s);
  assert.deepEqual(parseSpeed('max'), { max: true, text: 'max' }); assert.equal(parseSpeed('0').pause, true); assert.equal(parseSpeed('pause').pause, true);
  for (const bad of ['1001', '1/1001', '20000', '-1', '1/0', '0.00001', 'abc', '', '1/2/3', '1e3', ' ']) assert.throws(() => parseSpeed(bad), RangeError, bad);
});

test('exact target: the split int64 formula equals BigInt wherever the result fits int64, and the float formula does not', () => {
  let x = 7n; const rnd = (n) => { x = (x * 6364136223846793005n + 1442695040888963407n) & ((1n << 64n) - 1n); return x % n; };
  let floatWrong = 0;
  for (let i = 0; i < 20000; i++) {
    const e = rnd(1n << 52n); const rate = 1n + rnd(10000n); const num = 1n + rnd(10000n); const den = 1n + rnd(10000n);
    const exact = targetTicks(e, rate, num, den);
    if (exact > (1n << 63n) - 1n) continue;
    assert.equal(targetTicksSplit(e, rate, num, den), exact);
    if (BigInt(Math.floor(Number(e) * Number(rate) * Number(num) / (Number(den) * 1e6))) !== exact) floatWrong++;
  }
  assert.ok(floatWrong > 0, 'float arithmetic is exact on every vector: the control proves nothing');
  // one third of a second is never rounded into or out of a tick
  assert.equal(targetTicks(1000000, 60, 1, 3), 20n); assert.equal(targetTicks(999999, 60, 1, 3), 19n); assert.equal(targetTicks(16667, 60, 1, 1), 1n); assert.equal(targetTicks(16666, 60, 1, 1), 0n);
});

test('reference scheduler: no drift over a simulated day at 1/3 and 20x; a pause runs and owes nothing; resume and speed changes never catch up', () => {
  const frames = (from, to, step) => { const out = []; for (let t = from; t < to; t += step) out.push({ at_us: t, kind: 'frame' }); return out; };
  const day = 86400e6; const third = simulate(frames(0, day, 33333), { speed: '1/3' });   // 30 frames a second, 20 ticks due a second
  assert.equal(third.executed, String(targetTicks(Math.floor((day - 1) / 33333) * 33333, 60, 1, 3)), 'every due tick ran by the last frame of the day, none early');
  // 20x with an engine faster than due ticks: one tick per frame, never ahead of the target
  const r = simulate(frames(0, 10e6, 500), { speed: '20' }); assert.equal(r.executed, String(targetTicks(10e6 - 500, 60, 20, 1)));
  const ev = [...frames(0, 1e6, 1000), { at_us: 1e6, kind: 'pause' }, ...frames(1e6 + 1, 3e6, 1000), { at_us: 3e6, kind: 'resume' }, ...frames(3e6, 4e6, 1000)];
  const p = simulate(ev, { speed: '1' });
  const during = p.frames.filter((f) => BigInt(f.at_us) > 1000000n && BigInt(f.at_us) < 3000000n);
  assert.ok(during.every((f) => !f.ran), 'no tick while paused');
  assert.equal(p.executed, String(targetTicks(999000, 60, 1, 1) * 2n), 'one second before, one after, no catch-up for the two paused seconds');
  const s = simulate([...frames(0, 1e6, 1000), { at_us: 1e6, kind: 'speed', speed: '20' }, ...frames(1e6, 2e6, 1000)], { speed: '1' });
  assert.ok(Number(s.executed) <= 60 + 1200, s.executed);
  assert.deepEqual(gameSeconds(2406, 60), { num: '401', den: '10', text: '401/10' }); assert.equal(gameSeconds(120, 60).text, '2');
});

const write = (dir, rel, text) => { fs.mkdirSync(path.dirname(path.join(dir, rel)), { recursive: true }); fs.writeFileSync(path.join(dir, rel), text); };
function seededGame() {
  const d = tmp('gs-tl-'); write(d, 'project.godot', 'config_version=5\n');
  write(d, 'rules.gd', [
    'extends Node', 'func _physics_process(_d):', '\tvar w = Time.get_ticks_msec()', '\tEngine.time_scale = 2.0', '\tEngine.physics_ticks_per_second = 30', '\tOS.delay_msec(5)',
    'func timers():', '\tget_tree().create_timer(1.0).timeout.connect(func(): pass)', '\tvar t = Timer.new()', '\tvar tw = create_tween()', '\tvar ap = AnimationPlayer.new()', '\tvar p = GPUParticles2D.new()',
    '\tvar a = AudioStreamPlayer.new()', '\tawait get_tree().process_frame', '\tprocess_mode = Node.PROCESS_MODE_ALWAYS', '\tget_tree().paused = true', '\t# Time.get_ticks_usec() in a comment is not a site', '\tvar ok = Engine.time_scale == 1.0',
    'func more():', '\tvar f = Engine.get_physics_frames()', '\tEngine.set("time_scale", 3.0)', '\tawait RenderingServer.frame_post_draw', '\tvar v = VideoStreamPlayer.new()',
    'var at_load := Time.get_ticks_usec()',
  ].join('\n'));
  write(d, 'alias.gd', ['extends Node', 'func f():', '\tvar e = Engine', '\te.time_scale = 2.0', '\tprocess_mode = 3', '\tvar label = "#" + str(Time.get_ticks_msec())', 'func g():', '\tvar n = Engine.get_process_frames()', '\tset("process_mode", 3)'].join('\n'));
  write(d, 'scene.tscn', '[gd_scene format=3]\n[sub_resource type="Shader" id="1"]\ncode = "shader_type canvas_item; void fragment() { COLOR.r = sin(TIME); }"\n[node name="Root" type="Node2D"]\n[node name="Blink" type="Timer" parent="."]\n[node name="Spark" type="CPUParticles2D" parent="."]\n[node name="Menu" type="Control" parent="."]\nprocess_mode = 3\n[node name="Film" type="VideoStreamPlayer" parent="."]\n');
  write(d, 'fx.gdshader', 'shader_type canvas_item;\nvoid fragment() { COLOR.a = sin(TIME); } // TIME\n');
  return d;
}

test('T-CLK-LINT: every rule finds its seeded site (and nothing in comments or comparisons); in audit mode nothing is judged', () => {
  const d = seededGame(); const sites = timeSites(d);
  const rules = new Set(sites.map((s) => s.rule));
  for (const [rule] of GD_RULES) assert.ok(rules.has(rule), `rule ${rule} found nothing`);
  for (const r of ['timer_node', 'particles', 'process_always', 'shader_time', 'video']) assert.ok(sites.some((s) => s.rule === r && /\.(tscn|gdshader)/.test(s.where)), `${r} in a scene or shader`);
  assert.ok(sites.some((s) => s.rule === 'shader_time' && s.where === 'scene.tscn:Shader'), 'a shader written inline in a scene');
  // the forms the Step 08 review found missing (M-4)
  assert.ok(sites.some((s) => s.rule === 'frame_counter' && s.where === 'rules.gd:more'), 'an engine frame counter');
  assert.ok(sites.some((s) => s.rule === 'time_scale_write' && s.text.includes('Engine.set(')), 'Engine.set("time_scale")');
  assert.ok(sites.some((s) => s.rule === 'time_scale_write' && s.where === 'alias.gd:f'), 'a time_scale write through an alias');
  assert.ok(sites.some((s) => s.rule === 'frame_await' && s.text.includes('frame_post_draw')), 'await RenderingServer.frame_post_draw');
  assert.ok(sites.some((s) => s.rule === 'process_always' && s.where === 'alias.gd:f'), 'process_mode = 3 in a script');
  assert.ok(sites.some((s) => s.rule === 'wall_read' && s.where === 'alias.gd:f'), 'a wall read after a "#" inside a string');
  assert.ok(sites.some((s) => s.rule === 'wall_read' && s.where === 'rules.gd:<top>'), 'a class-level wall read belongs to <top>, not to the function above it');
  assert.ok(sites.some((s) => s.rule === 'frame_counter' && s.where === 'alias.gd:g'), 'Engine.get_process_frames() (Step 07 delta L-D2)');
  assert.ok(sites.some((s) => s.rule === 'process_always' && s.where === 'alias.gd:g'), 'set("process_mode", 3) (Step 07 delta L-D2)');
  assert.equal(sites.filter((s) => s.rule === 'wall_read' && s.where === 'rules.gd:_physics_process').length, 1, 'the commented read is not a site');
  assert.equal(sites.filter((s) => s.rule === 'time_scale_write' && s.where === 'rules.gd:_physics_process').length, 1, 'a comparison is not a write');
  const audit = timeLint(d); assert.equal(audit.mode, 'audit'); assert.equal(audit.ok, null); assert.equal(audit.problems.length, 0);
});

test('T-CLK-LINT: undeclared, misdeclared and forbidden sites fail; declarations and reasoned exceptions pass; an exception that matches nothing fails', () => {
  const d = seededGame();
  const lint = (m) => timeLint(d, m);
  const none = lint({ clock_domains: [] });
  assert.equal(none.ok, false);
  assert.ok(none.problems.some((p) => p.rule === 'wall_read' && p.status === 'unclassified'));
  assert.ok(none.problems.some((p) => p.rule === 'time_scale_write' && p.status === 'forbidden'));
  const asGame = lint({ clock_domains: [{ consumer: 'x', where: 'rules.gd:_physics_process', domain: 'game' }] });
  assert.ok(asGame.problems.some((p) => p.rule === 'wall_read' && p.status === 'misclassified'), 'a wall read declared as game time');
  const full = {
    clock_domains: [{ consumer: 'a', where: 'rules.gd:_physics_process', domain: 'wall-operational' }, { consumer: 'b', where: 'rules.gd:timers', domain: 'presentation-free' },
      { consumer: 'c', where: 'scene.tscn:*', domain: 'presentation-free' }, { consumer: 'd', where: 'fx.gdshader:*', domain: 'presentation-free' },
      { consumer: 'e', where: 'rules.gd:more', domain: 'presentation-free' }, { consumer: 'f', where: 'rules.gd:<top>', domain: 'wall-operational' }, { consumer: 'g', where: 'alias.gd:f', domain: 'wall-operational' }, { consumer: 'h', where: 'alias.gd:g', domain: 'presentation-free' }],
    time_exceptions: [{ where: 'rules.gd:_physics_process', rule: 'time_scale_write', reason: 'seeded fixture: proves an exception is honoured' },
      { where: 'rules.gd:_physics_process', rule: 'engine_rate_write', reason: 'seeded fixture: proves an exception is honoured' },
      { where: 'rules.gd:_physics_process', rule: 'os_delay', reason: 'seeded fixture: proves an exception is honoured' },
      { where: 'rules.gd:timers', rule: 'tree_pause', reason: 'seeded fixture: a tree pause outside game declarations' },
      { where: 'rules.gd:more', rule: 'time_scale_write', reason: 'seeded fixture: proves an exception is honoured' },
      { where: 'alias.gd:f', rule: 'time_scale_write', reason: 'seeded fixture: proves an exception is honoured' }] };
  const r = lint(full); assert.deepEqual(r.problems, []); assert.equal(r.ok, true, JSON.stringify(r.unused_exceptions));
  const stale = structuredClone(full); stale.time_exceptions.push({ where: 'gone.gd:f', rule: 'os_delay', reason: 'a site that no longer exists anywhere' });
  assert.equal(lint(stale).ok, false, 'an exception matching no site fails');
});

test('the reference adapter passes the time lint with its declarations; the manifest schema accepts them', async () => {
  const m = JSON.parse(fs.readFileSync(path.join(STUDIO_ROOT, 'reference', 'adapter', 'studio.json'), 'utf8'));
  const { default: Ajv2020 } = await import('ajv/dist/2020.js');
  const ajv = new Ajv2020({ strict: true, strictRequired: true, allowUnionTypes: true }); ajv.addFormat('date-time', /./); ajv.addFormat('int64', /./);
  const validate = ajv.compile(JSON.parse(fs.readFileSync(path.join(STUDIO_ROOT, 'architecture', 'contracts', 'studio-manifest.schema.json'), 'utf8')));
  assert.equal(validate(m), true, JSON.stringify(validate.errors?.slice(0, 3)));
  const bad = structuredClone(m); bad.time_exceptions = [{ where: 'x.gd:f', rule: 'wall_read', reason: 'short' }];
  assert.equal(validate(bad), false, 'an exception needs a reason of at least 20 characters');
  const r = timeLint(path.join(STUDIO_ROOT, 'reference', 'sandbox'), m);
  assert.equal(r.ok, true, JSON.stringify(r.problems)); assert.ok(r.findings.some((f) => f.where === 'scripts/toast.gd:show_toast' && f.domain === 'wall-guard'));
});

test('TIME_DOMAINS.md names every domain and every consumer of the machine-readable table', () => {
  const doc = fs.readFileSync(path.join(STUDIO_ROOT, 'architecture', 'TIME_DOMAINS.md'), 'utf8');
  for (const d of Object.keys(DOMAINS)) assert.ok(doc.includes(`\`${d}\``), d);
  for (const c of CONSUMERS) { assert.ok(doc.includes(`| ${c.consumer} | ${c.domain} |`), c.consumer); assert.ok(Object.hasOwn(DOMAINS, c.domain), c.domain); }
});

test('T-CLK-LINT (Step 10 review M-3): shader TIME written in GDScript strings is a site; game_time, a "TIME LEFT" label and TIME in a comment are not', () => {
  const d = tmp('gs-tl3-'); write(d, 'project.godot', 'config_version=5\n');
  write(d, 'glow.gd', ['extends Node2D', 'func build():', '\tvar sh := Shader.new()', '\tsh.code = "shader_type canvas_item;\\nvoid fragment() { COLOR.a = sin(TIME); }"',
    'func pulse():', '\tvar sh := Shader.new()', '\tsh.code = "shader_type canvas_item; uniform float game_time; void fragment() { COLOR.a = sin(game_time); }"  # TIME here is a comment',
    'func hud():', '\t$Label.text = "TIME LEFT"', 'func block():', '\tvar code := """', 'shader_type canvas_item;', 'void fragment() { COLOR.r = TIME; }', '"""',
    // Step 10 delta N-5: a helper returning shader text is found; a "TIME LEFT" label inside a shader-building function is not
    'func helper() -> String:', '\treturn "COLOR.a = sin(TIME * 2.0);"', 'func label_time():', '\tvar sh := Shader.new()', '\t$Label.text = "TIME LEFT"'].join('\n'));
  const sites = timeLint(d).findings.filter((f) => f.rule === 'shader_time').map((f) => f.where);
  assert.deepEqual(sites, ['glow.gd:build', 'glow.gd:block', 'glow.gd:helper'], 'string shaders in a shader-building function, a triple-quoted block and a helper; not a label');
  const m = { clock_domains: [{ where: 'glow.gd:build', domain: 'presentation-free' }, { where: 'glow.gd:block', domain: 'presentation-free' }, { where: 'glow.gd:helper', domain: 'presentation-free' }] };
  assert.equal(timeLint(d, m).problems.filter((p) => p.rule === 'shader_time').length, 0);
  assert.equal(timeLint(d, { clock_domains: [{ where: 'glow.gd:build', domain: 'game' }] }).problems.find((p) => p.rule === 'shader_time').status, 'misclassified');
  assert.equal(timeLint(d, { clock_domains: [] }).problems.find((p) => p.rule === 'shader_time').status, 'unclassified');
});

test('Step 10 delta N-1: \'"""\' in an ordinary string or a comment opens no triple-quoted block — functions stay apart and a wall read in the next function is attributed to it', () => {
  for (const opener of ['\tvar s := \'"""\'', '\t# docs use """ blocks', '\tvar t := "it\'s """ here"']) {
    const text = ['extends Node', 'func a():', opener, '\tpass', 'func b():', '\tvar w = Time.get_ticks_msec()', 'func c():', '\tvar code := """', 'func not_a_function():', '"""', '\tpass'].join('\n');
    assert.deepEqual(functions(text).map((f) => f.name), ['<top>', 'a', 'b', 'c'], opener);
    const d = tmp('gs-n1-'); write(d, 'project.godot', 'config_version=5\n'); write(d, 'g.gd', text);
    assert.deepEqual(timeLint(d).findings.filter((f) => f.rule === 'wall_read').map((f) => f.where), ['g.gd:b'], opener);
  }
});

test('Step 11 review of N-5: TIME as a shader operand is found in helpers however the text is built; labels with shader-like words are not', () => {
  const d = tmp('gs-n5-'); write(d, 'project.godot', 'config_version=5\n');
  write(d, 'h.gd', ['extends Node', 'func helper_float() -> String:', '\treturn "float t = TIME * 2.0;"', 'func helper_concat() -> String:', '\tvar c := "void fragment() {\\n"', '\tc += "\\tfloat k = TIME;\\n"', '\treturn c + "}"',
    'func helper_format() -> String:', '\treturn "%s = TIME;" % "COLOR.r"', 'func label_uv():', '\t$Label.text = "TIME LEFT (UV)"', 'func label_mix():', '\t$Label.text = "Step TIME: mix (fast)"', 'func label_color():', '\t$Label.text = "COLOR TIME"'].join('\n'));
  assert.deepEqual(timeLint(d).findings.filter((f) => f.rule === 'shader_time').map((f) => f.where), ['h.gd:helper_float', 'h.gd:helper_concat', 'h.gd:helper_format']);
});
