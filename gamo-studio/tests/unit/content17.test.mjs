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

test('T-CNT-CORE-IDS (Step 17 review H-2): ids stay where they are whatever replaces them — a level replaced with another number, the levels or a level\'s coins replaced with renamed ids are refused; a second level 1 is a duplicate; adding and dropping at the end are allowed', () => {
  const d = docs(); const role = (changes) => { try { applyChanges(d, changes, schemas); return null; } catch (e) { return e.details?.violation; } };
  assert.equal(role([{ path: '/levels/0', value: { ...d.content.levels[0], level: 3 } }]), 'role', 'a level replaced whole with another number');
  assert.equal(role([{ path: '/levels', value: d.content.levels.map((l, i) => ({ ...l, id: `lv-${i}` })) }]), 'role', 'the levels replaced with renamed ids');
  assert.equal(role([{ path: '/levels/0/coins', value: d.content.levels[0].coins.map((c) => ({ ...c, id: `${c.id}-x` })) }]), 'role', 'a level\'s coins renamed');
  assert.equal(role([{ path: '/items', value: [{ id: 'gem', value: 5 }] }]), 'role', 'an item renamed by replacing the items');
  // the same entities, other values: allowed; an entity dropped from the end, or added: allowed
  assert.equal(role([{ path: '/levels/0', value: { ...d.content.levels[0], exit: { ...d.content.levels[0].exit, price_coins: 4 } } }]), null);
  assert.equal(role([{ path: '/levels/0/coins', value: d.content.levels[0].coins.slice(0, 2) }]), null);
  assert.equal(role([{ path: '/items', value: [...d.content.items, { id: 'gem', value: 5 }] }]), null);
  // a duplicate integer id: refused by validation (it was only checked for strings)
  const dup = applyChanges(d, [{ path: '/levels/-', op: 'add', value: { ...d.content.levels[1], id: 'level-3', level: 1, exit: { ...d.content.levels[1].exit, id: 'exit-3' }, coins: [], blocks: [] } }], schemas).docs;
  assert.ok(codes(dup).includes('duplicate_id'), `a second level 1: ${JSON.stringify(codes(dup))}`);
});

test('T-CNT-CORE-BOUNDS (Step 17 review L-2): a rect with a negative or zero size, an oversized exit, and an exit whose built rect leaves the arena are refused', () => {
  const d = docs(); const v = (changes) => codes(applyChanges(d, changes, schemas).docs);
  assert.ok(v([{ path: '/levels/0/blocks/0/rect', value: [340, 220, -40, -80] }]).includes('schema'));
  assert.ok(v([{ path: '/levels/0/blocks/0/rect', value: [340, 220, 0, 80] }]).includes('schema'));
  assert.ok(v([{ path: '/levels/0/exit/size', value: [5000, 5000] }]).includes('schema'));
  assert.ok(v([{ path: '/levels/0/exit/at', value: [620, 340] }]).includes('out_of_bounds'), 'the 20x60 exit centred there leaves the arena');
  assert.deepEqual(v([{ path: '/levels/0/exit/at', value: [600, 180] }]), []);
});

test('T-CNT-CORE-FORMATS (Step 17 review M-5, L-6): every content file that shipped migrates to the current format and validates — Step 17\'s version 2 gets the game\'s default cap (99), Step 18\'s file (labelled 2, carrying its cap) becomes the current file byte for byte; a version-1 cooldown that would round to 0 ticks is refused', async () => {
  const { migrations } = await import(path.join(STUDIO_ROOT, 'reference', 'adapter', 'content.migrations.mjs'));
  const chain = (doc) => { let x = doc; for (const m of migrations.content) if (x.format_version === m.from) x = m.migrate(x); return x; };
  const fx = (n) => JSON.parse(fs.readFileSync(path.join(STUDIO_ROOT, 'tests', 'fixtures', 'content', n), 'utf8'));
  const v2 = chain(fx('content-a33f064e-v2.json'));
  assert.equal(v2.format_version, 3); assert.equal(v2.player.wallet_max, 99, 'version 2 played without a cap: the game\'s default');
  assert.deepEqual(codes({ content: v2, strings: JSON.parse(bytes.strings) }), []);
  const s18 = chain(fx('content-f94ed6c8-v2-with-cap.json'));
  assert.equal(canonicalJson(s18), bytes.content.toString('utf8'), 'Step 18\'s file becomes today\'s, byte for byte');
  // version 1, made from Step 17's version 2 (seconds, coins_needed)
  const v1 = fx('content-a33f064e-v2.json'); v1.format_version = 1; const { dash_cooldown_ticks: cd, ...pl } = v1.player; v1.player = { ...pl, dash_cooldown_s: cd / 60 };
  v1.levels = v1.levels.map((l) => { const { price_coins: p, ...ex } = l.exit; return { ...l, exit: { ...ex, coins_needed: p } }; });
  assert.deepEqual(chain(v1), v2, 'version 1 reaches the same file as version 2');
  assert.throws(() => chain({ ...v1, player: { ...v1.player, dash_cooldown_s: 0.004 } }), /round to 0 ticks/);
});

test('T-CNT-CORE-DELTA (Step 17 delta N-2, N-3; review R01, R02): an exit leads nowhere only by naming a level; a level\'s scene must declare that level (a renumbered level, a wrong scene); an asset path with `..` is refused even when the file exists; a coin above the arena is out of bounds', () => {
  const d = docs();
  assert.ok(codes(applyChanges(d, [{ path: '/levels/1/exit/next', value: null }], schemas).docs).includes('schema'), 'next: null');
  assert.ok(codes(applyChanges(d, [{ path: '/levels/0/scene', value: 'res://level2.tscn' }], schemas).docs).includes('scene_mismatch'), 'a level pointed at another level\'s scene');
  // renumbered the documented way: remove level 1, add a level 3 with level 1's scene
  const renum = applyChanges(d, [{ path: '/levels/0', op: 'remove' }, { path: '/levels/-', op: 'add', value: { ...d.content.levels[0], id: 'level-3', level: 3, exit: { ...d.content.levels[0].exit, id: 'exit-3', next: 'level-2' }, coins: [], blocks: [] } }, { path: '/levels/0/exit/next', value: 'level-3' }], schemas).docs;
  assert.ok(codes(renum).includes('scene_mismatch'), `main.tscn says level 1, not 3: ${JSON.stringify(codes(renum))}`);
  assert.ok(codes(applyChanges(d, [{ path: '/landmark/asset', value: 'res://../sandbox/assets/flag.png' }], schemas).docs).includes('missing_asset'), 'a .. path, though the file is there');
  assert.ok(codes(applyChanges(d, [{ path: '/levels/0/coins/0/at', value: [200, 5] }], schemas).docs).includes('out_of_bounds'), 'above the arena');
});
