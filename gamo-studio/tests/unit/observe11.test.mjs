// Step 11 unit tests: the projection rules (core/projection.mjs) and the static read-only check.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import path from 'node:path';
import { resolveSelect, redact, summarize, leaves } from '../../src/core/projection.mjs';
import { readOnlyViolations } from '../../src/workspace/conformance.mjs';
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
