// Step 11 unit tests: the projection rules (core/projection.mjs) and the static read-only check.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import path from 'node:path';
import { resolveSelect, redact, summarize, leaves } from '../../src/core/projection.mjs';
import { readOnlyViolations, projectionProblems } from '../../src/workspace/conformance.mjs';
import { STUDIO_ROOT } from '../../src/core/paths.mjs';

const proj = { version: '1.0.0', fields: [{ path: 'coins', type: 'integer', class: 'canonical' }, { path: 'player.x', type: 'number', unit: 'px', class: 'canonical' },
  { path: 'presentation.*', type: 'object', class: 'presentation' }, { path: 'diag.secret', type: 'string', class: 'diagnostic', redact: true }, { path: 'diag.ok', type: 'boolean', class: 'diagnostic' }] };

test('T-OBS-DECLARED (unit): exact leaves, parents of declared leaves and open subtrees are declared; anything else is not; no projection means unchecked', () => {
  assert.deepEqual(resolveSelect(proj, 'player.x'), { declared: true, class: 'canonical', type: 'number', unit: 'px' });
  assert.equal(resolveSelect(proj, 'player').declared, true); assert.equal(resolveSelect(proj, 'player').class, 'canonical');
  assert.equal(resolveSelect(proj, 'presentation.anything.deep').class, 'presentation');
  assert.equal(resolveSelect(proj, 'diag').class, 'diagnostic');
  for (const s of ['player.z', 'play', 'coinsx', 'presentationx', 'lives']) assert.equal(resolveSelect(proj, s).declared, false, s);
  assert.equal(resolveSelect(null, 'anything').declared, null);
});

test('T-OBS-REDACT (unit): a redacted leaf is masked where it is read — itself, under its parent, never elsewhere; equal values mask equally', () => {
  const a = redact(proj, 'diag', { secret: '/home/someone/x', ok: true }); assert.deepEqual([a.redacted, a.value.ok, a.value.secret.redacted], [1, true, true]);
  const b = redact(proj, 'diag.secret', '/home/someone/x'); assert.equal(b.value.sha256_12, a.value.secret.sha256_12);
  const c = redact(proj, 'player', { x: 1 }); assert.deepEqual([c.redacted, c.value], [0, { x: 1 }]);
});

test('summaries and leaves', () => {
  assert.deepEqual(summarize({ a: 1, b: { c: 2 }, d: [1, 2] }), { a: 1, b: { _type: 'object', _keys: 1 }, d: { _type: 'array', _length: 2 } });
  assert.deepEqual([...leaves({ a: { b: 1, c: [1] }, d: 2 }, 'x')], [['x.a.b', 1], ['x.a.c', [1]], ['x.d', 2]]);
});

test('T-OBS-READONLY (unit): assignments and mutating calls on the game, a member alias or a node alias in a read function are found; copies, comparisons and write functions are not; the reference adapter is clean', () => {
  const v = readOnlyViolations(['func project(s):', '\tvar g = game', '\tg.coins = 3', '\tgame.events.append({})', '\tvar d = game.events[0].duplicate()', '\td["a"] = 1',
    '\tvar n: Node2D = null', '\tn = game.get_node_or_null("Exit")', '\tn.position.x = 4', '\tif game.coins == 2:', '\t\tpass', '\tgame.player.velocity.x += 1', 'func entity(id):', '\tgame.queue_free()',
    'func before_tick():', '\tgame.menu_open = false'].join('\n'));
  assert.deepEqual(v.map((x) => x.text), ['g.coins = 3', 'game.events.append({})', 'n.position.x = 4', 'game.player.velocity.x += 1', 'game.queue_free()']);
  assert.deepEqual(readOnlyViolations(fs.readFileSync(path.join(STUDIO_ROOT, 'reference', 'adapter', 'adapter.gd'), 'utf8')), []);
});

test('T-OBS-READONLY (Step 11 review H-3): the 19 write forms the review found, and a read that disables the exit, are each caught; copies, comparisons and engine getters are not', () => {
  const cases = {
    node_path_direct: ['\tgame.get_node("Player").position.x = 0'], loop_var: ['\tfor c in game.get_children():', '\t\tc.rotation = 0.0'],
    lambda_param: ['\treturn {"n": game.get_children().filter(func(n): n.queue_free(); return true).size()}'],
    alias_of_alias: ['\tvar g = game', '\tvar h = g', '\th.level = 3'], get_tree_paused: ['\tgame.get_tree().paused = true'],
    set_process: ['\tgame.player.set_physics_process(false)'], move_and_slide: ['\tgame.player.move_and_slide()'], hide: ['\tgame.notice.hide()'],
    input_press: ['\tInput.action_press("dash")'], animation_advance: ['\tgame.get_node("Spin").advance(1.0)'], callv_string: ['\tgame.callv("fire", [Vector2.ZERO])'],
    game_method_call: ['\tgame.fire(Vector2.ZERO)'], index_alias: ['\tvar c = game.get_children()[0]', '\tc.position = Vector2.ZERO'],
    assigned_later: ['\tvar p', '\tp = game.player', '\tp.position.x = 1'], engine_meta: ['\tEngine.set_meta("studio_ref_handoff", {})'],
    dict_assign_bracket: ['\tgame["level"] = 2'], physics_server: ['\tPhysicsServer2D.set_active(false)'], control_direct_assign: ['\tgame.player.position.x = 1'],
    exit_monitoring: ['\tgame.get_node("Exit").set_deferred("monitoring", false)'],
  };
  for (const [k, body] of Object.entries(cases)) assert.ok(readOnlyViolations(['func project(s):', ...body, '\treturn {}'].join('\n'), { gameFunctions: new Set(['fire']) }).length > 0, k);
  assert.ok(readOnlyViolations(['func project(s):', '\t_touch()', '\treturn {}', 'func _touch():', '\tgame.level += 1'].join('\n')).length > 0, 'a helper called from a read function');
  assert.deepEqual(readOnlyViolations(['func project(s):', '\tvar e = game.events[0].duplicate()', '\te["x"] = 1', '\tvar n := game.coins + 1', '\tif game.coins == 2:', '\t\tpass',
    '\tvar t = game.music.get_playback_position()', '\tvar q = game.near()', '\treturn {}'].join('\n'), { gameFunctions: new Set(['near']), querySeams: new Set(['near']) }), []);
});

test('T-OBS-READONLY (Step 11 delta H-3, NEW-4): the forms the delta found still missed are caught; a value copy and engine container methods named like game functions are not flagged', () => {
  const caught = {
    member_cached_in_attach: ['var _music: Node = null', 'func attach(scene, _c):', '\tgame = scene', '\t_music = scene.music', 'func project(s):', '\t_music.stop()', '\treturn {}'],
    alias_from_helper_return: ['func project(s):', '\tvar p = _player()', '\tp.position.x = 1', '\treturn {}', 'func _player():', '\treturn game.player'],
    alias_via_get: ['func project(s):', '\tvar p = game.get("player")', '\tp.position.x = 1', '\treturn {}'],
    alias_via_ternary: ['func project(s):', '\tvar p = game.player if s == "x" else game.player', '\tp.position.x = 1', '\treturn {}'],
    tween_variable: ['func project(s):', '\tvar tw = game.create_tween()', '\ttw.tween_property(game.player, "position:x", 0.0, 0.01)', '\treturn {}'],
    callable_call: ['func project(s):', '\tCallable(self, "_touch").call()', '\treturn {}', 'func _touch():', '\tgame.level += 1'],
    self_call_string: ['func project(s):', '\tself.call("_touch")', '\treturn {}', 'func _touch():', '\tgame.level += 1'],
    multiline_continuation: ['func project(s):', '\tgame.player \\', '\t\t.position.x = 1', '\treturn {}'],
    alias_dict_erase: ['func project(s):', '\tvar e: Dictionary = game.events[0]', '\te.erase("tick")', '\treturn {}'],
    instance_from_id: ['func project(s):', '\tinstance_from_id(game.player.get_instance_id()).position.x = 1', '\treturn {}'],
  };
  for (const [k, body] of Object.entries(caught)) assert.ok(readOnlyViolations(body.join('\n'), { gameFunctions: new Set(['fire']) }).length > 0, k);
  const clean = {
    vector_copy: ['func project(s):', '\tvar pos = game.player.position', '\tpos.x = snappedf(pos.x, 0.01)', '\treturn {"x": pos.x}'],
    local_dict: ['func project(s):', '\tvar out := {}', '\tout["level"] = game.level', '\tout.merge({"a": 1})', '\treturn out'],
    duplicate_copy: ['func project(s):', '\tvar evs: Array = game.events.duplicate()', '\tevs.clear()', '\treturn {}'],
    size_on_member: ['func project(s):', '\treturn {"n": game.events.size()}'],
    is_empty_on_member: ['func project(s):', '\treturn {"e": game.events.is_empty()}'],
  };
  for (const [k, body] of Object.entries(clean)) assert.deepEqual(readOnlyViolations(body.join('\n'), { gameFunctions: new Set(['size', 'is_empty', 'get_state']) }), [], k);
  assert.ok(readOnlyViolations(['func project(s):', '\treturn {"n": game.size()}'].join('\n'), { gameFunctions: new Set(['size']) }).length > 0, 'the game\'s own size() on the game node is still its method');
});

test('T-OBS-PROJECTION (Step 11 review L-5, L-6): a redacted canonical field and a redacted wildcard are refused; leaves of other classes are fine', () => {
  assert.deepEqual(projectionProblems({ fields: [{ path: 'coins', class: 'canonical', redact: true }, { path: 'diag.*', class: 'diagnostic', redact: true }, { path: 'diag.ok', class: 'diagnostic', redact: true }] }).map((p) => p.path), ['coins', 'diag.*']);
  assert.deepEqual(projectionProblems({ fields: [{ path: 'diag.secret', class: 'diagnostic', redact: true }] }), []);
});
