// Step 17 unit tests: the content core (src/core/content.mjs) on the reference game's real data files and schema —
// canonical text, revisions, roles (ids and formats immutable), units, typed references, assets, areas, diffs.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import path from 'node:path';
import { STUDIO_ROOT } from '../../src/core/paths.mjs';
import { canonicalJson, revisionOf, validateDocs, applyChanges, diffDocs, parsePointer, schemaAt } from '../../src/core/content.mjs';

const DATA = path.join(STUDIO_ROOT, 'reference', 'sandbox', 'data'); const GAME = path.join(STUDIO_ROOT, 'reference', 'sandbox');
const schemas = JSON.parse(fs.readFileSync(path.join(STUDIO_ROOT, 'reference', 'adapter', 'content.schema.json'), 'utf8')).files;
const bytes = { content: fs.readFileSync(path.join(DATA, 'content.json')), strings: fs.readFileSync(path.join(DATA, 'strings.json')) };
const docs = () => ({ content: JSON.parse(bytes.content), strings: JSON.parse(bytes.strings) });
const codes = (d) => validateDocs(d, schemas, { gameDir: GAME }).map((p) => p.code);

test('T-CNT-CORE-FILES: the reference data is valid and canonical; the revision is one hash over both files and changes with either', () => {
  assert.deepEqual(codes(docs()), []);
  for (const n of ['content', 'strings']) assert.equal(canonicalJson(JSON.parse(bytes[n])), bytes[n].toString('utf8'), `${n} is in canonical form`);
  const r = revisionOf(bytes); assert.match(r, /^[0-9a-f]{64}$/);
  assert.notEqual(revisionOf({ ...bytes, strings: Buffer.from(bytes.strings.toString().replace('DASH!', 'GO!')) }), r);
  assert.equal(revisionOf({ strings: bytes.strings, content: bytes.content }), r, 'order of the files does not matter');
});

test('T-CNT-CORE-ROLES: balance, area and asset fields change; an id or the format does not; a unit must be the field\'s; ticks are whole; an unknown path is refused', () => {
  const { docs: d, diff } = applyChanges(docs(), [{ path: '/player/dash_cooldown_ticks', value: 10, unit: 'ticks' }, { path: '/levels/0/blocks/0/rect', value: [420, 140, 40, 80] }], schemas);
  assert.equal(d.content.player.dash_cooldown_ticks, 10); assert.deepEqual(diff.map((x) => [x.path, x.role, x.unit]), [['/player/dash_cooldown_ticks', 'balance', 'ticks'], ['/levels/0/blocks/0/rect', 'area', 'px']]);
  const refused = (changes) => { try { applyChanges(docs(), changes, schemas); return null; } catch (e) { return [e.code, e.details?.violation]; } };
  assert.deepEqual(refused([{ path: '/levels/0/id', value: 'first' }]), ['E_SCHEMA', 'role']);
  assert.deepEqual(refused([{ path: '/format_version', value: 3 }]), ['E_SCHEMA', 'role']);
  assert.deepEqual(refused([{ path: '/levels/0', value: { ...docs().content.levels[0], id: 'renamed' } }]), ['E_SCHEMA', 'role'], 'replacing an entity cannot rename it');
  assert.deepEqual(refused([{ path: '/player/dash_cooldown_ticks', value: 0.5 }]), ['E_SCHEMA', 'unit']);
  assert.deepEqual(refused([{ path: '/player/dash_cooldown_ticks', value: 1, unit: 's' }]), ['E_SCHEMA', 'unit']);
  assert.deepEqual(refused([{ path: '/player/jump_height', value: 1 }]), ['E_SCHEMA', 'path']);
  assert.deepEqual(refused([{ file: 'saves', path: '/x', value: 1 }]), ['E_SCHEMA', 'path'], 'only the declared data files: never a save');
  // add and remove whole entities
  const added = applyChanges(docs(), [{ path: '/levels/0/coins/-', op: 'add', value: { id: 'coin-1d', item: 'coin', at: [500, 300] } }], schemas).docs;
  assert.equal(added.content.levels[0].coins.length, 4); assert.deepEqual(codes(added), []);
  assert.equal(applyChanges(docs(), [{ path: '/levels/0/blocks/0', op: 'remove' }], schemas).docs.content.levels[0].blocks.length, 0);
});

test('T-CNT-CORE-REFS: dangling references, missing assets, duplicate ids, areas out of the arena and schema ranges are found, each at its path', () => {
  const at = (changes) => validateDocs(applyChanges(docs(), changes, schemas).docs, schemas, { gameDir: GAME }).map((p) => `${p.code} ${p.path}`);
  assert.deepEqual(at([{ path: '/levels/0/exit/next', value: 'level-9' }]), ['dangling_ref /levels/0/exit/next']);
  assert.deepEqual(at([{ path: '/levels/1/coins/0/item', value: 'gem' }]), ['dangling_ref /levels/1/coins/0/item']);
  assert.deepEqual(at([{ path: '/landmark/asset', value: 'res://assets/missing.png' }]), ['missing_asset /landmark/asset']);
  assert.deepEqual(at([{ path: '/landmark/asset', value: 'res://../../outside.png' }]), ['missing_asset /landmark/asset']);
  assert.deepEqual(at([{ path: '/levels/0/coins/-', op: 'add', value: { id: 'coin-1a', item: 'coin', at: [20, 20] } }]), ['duplicate_id /levels/0/coins/3/id']);
  assert.deepEqual(at([{ path: '/levels/0/blocks/0/rect', value: [600, 140, 40, 80] }]), ['out_of_bounds /levels/0/blocks/0/rect']);
  assert.ok(at([{ path: '/player/dash_cooldown_ticks', value: 99999 }])[0].startsWith('schema /player/dash_cooldown_ticks'));
  // removing what something names leaves a dangling reference: removing level 2 breaks level 1's exit
  assert.ok(at([{ path: '/levels/1', op: 'remove' }]).includes('dangling_ref /levels/0/exit/next'));
});

test('T-CNT-CORE-DIFF: a field diff names the leaves that changed; pointers escape; the schema node of a path carries its role and unit', () => {
  const b = applyChanges(docs(), [{ path: '/levels/0/exit/price_coins', value: 4 }, { file: 'strings', path: '/strings/dash_button', value: 'GO' }], schemas).docs;
  assert.deepEqual(diffDocs(docs(), b).map((x) => [x.file, x.path, x.before, x.after]), [['content', '/levels/0/exit/price_coins', 3, 4], ['strings', '/strings/dash_button', 'DASH', 'GO']]);
  assert.deepEqual(parsePointer('/a~1b/c~0d'), ['a/b', 'c~d']);
  const n = schemaAt(schemas.content, parsePointer('/levels/1/coins/0/at')).node; assert.deepEqual([n['x-role'], n['x-unit']], ['area', 'px']);
});
