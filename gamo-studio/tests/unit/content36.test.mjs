// Step 36 (#233): a game's numbers by command, where the game itself describes and judges them (architecture/CONTENT.md §2a, §4a, §4b).
// - T-CNT-LAYOUT: one value changed, added or taken away in a file that a person laid out leaves every other byte as it was; the values are what the change says.
// - T-CNT-BY-DATA: with x-by-data every number, text and flag of the three games' files is a field that can be changed; a name that the file does not have
//   is none; a fraction where the file has whole numbers alone is told; what the adapter says of a field wins over what the file shows.
// - T-CNT-UNDO: a field taken away, a value put where null was, an element taken from a list: the revert gives the bytes back, and the game is asked about them.
// - T-CNT-UNASKED: an engine that does not start or is stopped, a judge that hangs, says nothing, says it twice or without a list, a loader that has moved: no judgement.
// - T-CNT-JUDGE: the game's own loader is asked about the proposed bytes and what it says is the refusal; a loader that dies on them has refused them; every
//   number's range in the three schemas is one that the game's loader keeps too.
// - T-ADP-DATA: conformance misses a data file, a judge's script or a folder of numbers that the game has moved, by name.
// - T-CNT-CODE: the constants of a script are read as the engine has them, with the classes it names and without its pictures; nothing can be written there.
import { tmp } from '../helpers/tmp.mjs';
import { test } from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import path from 'node:path';
import crypto from 'node:crypto';
import { STUDIO_ROOT, REPO_ROOT } from '../../src/core/paths.mjs';
import { edit, layout } from '../../src/core/jsontext.mjs';
import { completeSchema, validateDocs, applyChanges, schemaAt, toldOf } from '../../src/core/content.mjs';
import { runBeside, scriptsOf, codeScripts } from '../../src/workspace/gamescript.mjs';
import { buildRegistry } from '../../src/gateway/compose.mjs';
import { staticConformance } from '../../src/workspace/conformance.mjs';
import { gameRepo } from '../helpers/gamerepo.mjs';

const manifest = (id) => JSON.parse(fs.readFileSync(path.join(STUDIO_ROOT, 'adapters', id, 'studio.json'), 'utf8'));
const schemas = (id) => JSON.parse(fs.readFileSync(path.join(STUDIO_ROOT, 'adapters', id, 'content.schema.json'), 'utf8')).files;
const DATA = ['popcorn-glory', 'windup', 'momonium'].map((id) => ({ id, m: manifest(id), files: Object.fromEntries(Object.entries(manifest(id).content.files).map(([n, rel]) => [n, fs.readFileSync(path.join(REPO_ROOT, id, rel), 'utf8')])) }));
const leaves = (v, t = []) => (v && typeof v === 'object' ? Object.entries(v).flatMap(([k, x]) => leaves(x, [...t, k])) : [[t, v]]);
const at = (doc, t) => t.reduce((v, k) => v[k], doc);

test('T-CNT-LAYOUT: a change of one value leaves every other byte of a file that a person laid out', () => {
  const text = '{\n  "_doc": "a note, with \\"quotes\\" and a }",\n  "row": { "base": 24, "growth": 1.70 },   \n\n  "list": [1, 2,  3],\n  "s": 10.0,\n  "rows": [\n    {"cost": 55, "pos": [430, 648]},\n    {"cost": 160, "pos": [868, 652]}\n  ],\n  "none": [],\n  "deep": {\n    "a": 1\n  }\n}\n';
  const put = (tokens, value, op = 'set') => edit(text, { tokens, op, value });
  assert.equal(put(['row', 'base'], 30), text.replace('24', '30')); assert.equal(put(['s'], 12), text.replace('10.0', '12.0'), 'written as a fraction where one stood'); assert.equal(put(['s'], 12.5), text.replace('10.0', '12.5'));
  assert.equal(put(['list'], [1, 2, 9]), text.replace('[1, 2,  3]', '[1, 2, 9]')); assert.equal(put(['list', '1'], 7), text.replace('2,  3', '7,  3')); assert.equal(put(['list', '-'], 4, 'add'), text.replace('3]', '3,  4]'));
  assert.equal(put(['rows', '-'], { cost: 280, pos: [1, 2] }, 'add'), text.replace('652]}\n', '652]},\n    {"cost": 280, "pos": [1, 2]}\n')); assert.equal(put(['rows', '0'], undefined, 'remove'), text.replace('    {"cost": 55, "pos": [430, 648]},\n', ''));
  assert.equal(put(['rows', '1'], undefined, 'remove'), text.replace(',\n    {"cost": 160, "pos": [868, 652]}', '')); assert.equal(put(['deep', 'a'], undefined, 'remove'), text.replace('{\n    "a": 1\n  }', '{}')); assert.equal(put(['deep', 'b'], true), text.replace('"a": 1\n', '"a": 1,\n    "b": true\n')); assert.equal(put(['none', '-'], 1, 'add'), text.replace('[]', '[1]'));
  assert.equal(edit('{"a": 1, "a": 2}', { tokens: ['a'], op: 'set', value: 3 }), '{"a": 1, "a": 3}', 'of two with one name the later is the value');
  assert.equal(edit('{"a": 1, "b": 0, "a": 2}', { tokens: ['a'], op: 'remove' }), '{"b": 0}', 'a name that stands twice goes twice');
  assert.equal(edit('{\r\n  "r": {\r\n    "a": 1\r\n  }\r\n}', { tokens: ['r'], op: 'set', value: { a: 1, b: [2] } }), '{\r\n  "r": {\r\n    "a": 1,\r\n    "b": [2]\r\n  }\r\n}', 'the line ends of its place');
  assert.throws(() => layout('{"a": 1,}'), /not JSON/); assert.throws(() => layout('{"a": 1} x'), /not JSON/); assert.throws(() => put(['nowhere', 'x'], 1), /no parent/);
  // every file of the three games: each leaf in turn, one line moves and the values are the changed ones
  for (const { id, files } of DATA) for (const [n, t] of Object.entries(files)) {
    const doc = JSON.parse(t); const all = leaves(doc); const lines = t.split('\n');
    for (let i = 0; i < all.length; i += Math.max(1, Math.floor(all.length / 60))) {
      const [tk, v] = all[i]; const value = typeof v === 'number' ? v + 1 : typeof v === 'string' ? `${v} "x"` : !v; const out = edit(t, { tokens: tk, op: 'set', value });
      const want = structuredClone(doc); at(want, tk.slice(0, -1))[tk.at(-1)] = value; assert.deepEqual(JSON.parse(out), want, `${id} ${n} /${tk.join('/')}`); assert.equal(out.split('\n').filter((l, j) => l !== lines[j]).length, 1);
    }
  }
});

test('T-CNT-BY-DATA: every value of the three games\' files is a field; what the file does not have is none; a fraction among whole numbers is told', () => {
  for (const { id, files } of DATA) {
    const s = Object.fromEntries(Object.entries(schemas(id)).map(([n, x]) => [n, completeSchema(x, files[n])])); const docs = Object.fromEntries(Object.entries(files).map(([n, t]) => [n, JSON.parse(t)]));
    assert.deepEqual(validateDocs(docs, s, { gameDir: path.join(REPO_ROOT, id) }), [], `${id} as shipped`);
    for (const [n, doc] of Object.entries(docs)) for (const [t] of leaves(doc)) assert.ok(schemaAt(s[n], t).node?.['x-role'], `${id} ${n} /${t.join('/')} is a field`);
  }
  const t = '{"a": {"seconds": 2, "n": 3, "f": 1.5, "on": true, "none": null}, "rows": [{"id": "x", "v": 1, "w": 1}, {"id": "y", "v": 2.5}]}'; const s = { c: completeSchema({ 'x-by-data': true, type: 'object', properties: { a: { type: 'object', properties: { n: { type: 'integer', minimum: 1, 'x-role': 'balance', 'x-why': 'the loader says so' } } } } }, t) }; const d = { c: JSON.parse(t) };
  const change = (p, value, op) => { const c = [{ file: 'c', path: p, value, ...(op ? { op } : {}) }]; const r = applyChanges(d, c, s); return { problems: validateDocs(r.docs, s).map((x) => x.detail), told: toldOf(c, s, d, r.docs).map((x) => (x.code === 'fraction' ? x.path : `${x.code} ${(x.removed ?? [x.path]).join()}`)), unit: r.diff[0].unit }; };
  assert.deepEqual(change('/a/seconds', 2.5), { problems: [], told: ['/a/seconds'], unit: 's' }); assert.deepEqual(change('/a/f', 2.25).told, []); assert.deepEqual(change('/rows/0/v', 1.5).told, [], 'a fraction elsewhere in the list'); assert.deepEqual(change('/a/none', 'x').problems, []);
  assert.match(change('/a/n', 0).problems[0], />= 1: the loader says so/); assert.match(change('/a/n', 1.5).problems[0], /integer/); assert.match(change('/a/on', 1).problems[0], /must be boolean, as the game's file has it/);
  assert.match(change('/a', { ...d.c.a, extra: 1 }).problems[0], /additional properties \(extra\)/); assert.match(change('/rows/-', { id: 'z' }, 'add').problems[0], /required property 'v'/); assert.deepEqual(change('/rows/-', { id: 'z', v: 1 }, 'add').problems, []); assert.match(change('/rows/-', { id: 'x', v: 1 }, 'add').problems[0], /is also at/);
  assert.deepEqual(change('/a/none', 'x').told, ['no_example /a/none']); assert.deepEqual(change('/a/f', undefined, 'remove').told, ['removed /a/f']); assert.deepEqual(change('/a', { seconds: 2, n: 3 }).told, ['removed /a/f,/a/on,/a/none'], 'what a record loses when it is replaced');
  assert.throws(() => change('/a/n'), /names no value/); assert.throws(() => change('/rows/00/v', 1), /not a field|no parent/);
  // lists as they come: a record or nothing, a pair of two kinds, an empty one; and a part of a file alone
  const odd = '{"l": [{"a": 1}, null, {"b": 1}], "pairs": [["#fff", 0.5], ["#000", 1.0]], "empty": [], "n": 1}'; const o = { c: completeSchema({ 'x-by-data': true }, odd) }; const od = { c: JSON.parse(odd) }; const put = (p, value, op = 'set') => { const c = [{ file: 'c', path: p, value, op }]; const r = applyChanges(od, c, o); return { bad: validateDocs(r.docs, o).map((x) => `${x.path} ${x.detail}`), told: toldOf(c, o, od, r.docs).map((x) => x.code) }; };
  assert.deepEqual(put('/n', 2), { bad: [], told: [] }, 'a list with a null in it holds nothing up'); assert.deepEqual(put('/l/0', undefined, 'remove').bad, [], 'a list with a hole gives up its first'); assert.match(put('/pairs/0/0', 5).bad[0], /^\/pairs\/0\/0 must be string/); assert.match(put('/pairs/1/1', 'x').bad[0], /must be number/); assert.deepEqual(put('/pairs/1/1', 0.25).bad, []); assert.deepEqual(put('/l/2', { b: 5 }).bad, []); assert.deepEqual(put('/empty/-', 7, 'add'), { bad: [], told: ['no_example'] });
  const g = '{"g": [{"s": [{"id": "x"}, {"id": "y"}]}, {"s": []}]}'; const gs = { c: completeSchema({ 'x-by-data': true }, g) }; assert.throws(() => applyChanges({ c: JSON.parse(g) }, [{ file: 'c', path: '/g/0/s/0/id', value: 'z' }], gs), /immutable/, 'an empty list beside it takes no identity away');
  const h = '{"by": {"1": 5, "2": 6}}'; const hs = { c: completeSchema({ 'x-by-data': true }, h) }; const hd = { c: JSON.parse(h) }; const away = [{ file: 'c', path: '/by/1', op: 'remove' }]; assert.deepEqual(toldOf(away, hs, hd, applyChanges(hd, away, hs).docs).map((x) => x.removed), [['/by/1']], 'a name that is a number is a name'); const again = [...away, { file: 'c', path: '/by/1', value: 7 }]; assert.deepEqual(toldOf(again, hs, hd, applyChanges(hd, again, hs).docs), [], 'taken away and put back is not gone');
  const part = completeSchema({ type: 'object', properties: { a: { 'x-by-data': true }, b: { type: 'object' } } }, '{"a": {"x": 1}, "b": {"y": 1}}'); assert.equal(schemaAt(part, ['a', 'x']).node?.type, 'number'); assert.equal(schemaAt(part, ['b', 'y']).node, null);
  assert.throws(() => change('/a/nothing', 1), /not a field/); assert.throws(() => change('/rows/0/id', 'q'), /immutable/);
});

const world = async (games) => { const { repo, git } = gameRepo(games); const home = tmp('gs-c36-'); const reg = buildRegistry(); const ctx = { home, repo, ceiling: ['read', 'authoring'] }; return { repo, git, home, ask: (id, input, more = {}) => reg.invoke(id, input, { ...ctx, ...more }), manifest: (id, change) => { const f = path.join(repo, 'gamo-studio', 'adapters', id, 'studio.json'); const m = JSON.parse(fs.readFileSync(f, 'utf8')); change(m); fs.writeFileSync(f, JSON.stringify(m, null, 2)); } }; };
test('T-CNT-UNDO: whatever a change took away or put where nothing was, the revert brings the file back byte for byte; and the game is asked about what comes back', async () => {
  const w = await world({ 'popcorn-glory': 'popcorn-glory', windup: 'windup', momonium: 'momonium' });
  for (const [project, change, told] of [['popcorn-glory', { file: 'economy', path: '/perfect/window_ms', op: 'remove' }, 'removed'], ['popcorn-glory', { file: 'machines', path: '/machines/37/runtime', value: 'x' }, null], ['popcorn-glory', { file: 'economy', path: '/stand/auto/0', op: 'remove' }, null], ['windup', { file: 'variants', path: '/a', op: 'remove' }, 'removed'], ['momonium', { file: 'buildings', path: '/types/farm/workers', op: 'remove' }, 'removed']]) {
    const file = path.join(w.repo, project, 'data', `${change.file}.json`); const before = fs.readFileSync(file); const at = await w.ask('content.get', { project, file: change.file }); const done = await w.ask('content.apply', { project, changes: [change], expected_revision: at.result.revision }); assert.equal(done.ok, true, JSON.stringify(done.error));
    if (told) assert.equal(done.result.warnings?.[0]?.code, told, `${project} ${change.path} is told`);
    const back = await w.ask('content.revert', { project, transaction: done.result.transaction, expected_revision: done.result.new_revision }); assert.equal(back.ok, true, `${project} ${change.path}: ${JSON.stringify(back.error)?.slice(0, 400)}`); assert.ok(fs.readFileSync(file).equals(before), `${project} ${change.path}: byte for byte`); assert.equal(back.result.game_check?.ok, true);
  }
  // what a hand had broken before the change is not brought back: the game refuses it
  const file = path.join(w.repo, 'windup', 'data', 'balance.json'); const good = fs.readFileSync(file, 'utf8'); fs.writeFileSync(file, good.replace('"cost": 160', '"cost": 50')); const at = (await w.ask('content.get', { project: 'windup', file: 'balance' })).result.revision;
  const mend = await w.ask('content.apply', { project: 'windup', changes: [{ file: 'balance', path: '/dolls/1/cost', value: 160 }], expected_revision: at }); assert.equal(mend.ok, true); assert.equal(fs.readFileSync(file, 'utf8'), good);
  const no = await w.ask('content.revert', { project: 'windup', transaction: mend.result.transaction, expected_revision: mend.result.new_revision }); assert.equal(no.error?.code, 'E_CHECK_FAILED'); assert.match(no.error.message, /costs must rise/); assert.equal(fs.readFileSync(file, 'utf8'), good);
  // a writer that died: a dry run cannot ask the game while its journal waits, and says so
  const key = crypto.createHash('sha256').update(fs.realpathSync(path.join(w.repo, 'windup'))).digest('hex').slice(0, 16); const journal = path.join(w.repo, '.git', 'gamo-studio-locks', `content-${key}.journal.json`);
  { fs.writeFileSync(journal, JSON.stringify({ tx: 'tx-20261224T000000-abcdef', kind: 'apply', files: [] })); const now = (await w.ask('content.get', { project: 'windup', file: 'balance' })).result.revision; const dry = await w.ask('content.apply', { project: 'windup', changes: [{ file: 'balance', path: '/dolls/1/cost', value: 50 }], expected_revision: now }, { dryRun: true }); assert.equal(dry.ok, true, JSON.stringify(dry.error)); assert.equal(dry.result.pending_recovery, true); assert.match(dry.result.game_check.skipped, /a writer died/); assert.equal((await w.ask('content.plan', { project: 'windup', changes: [{ file: 'balance', path: '/dolls/1/cost', value: 150 }] })).result.pending_recovery, true); fs.unlinkSync(journal); }
  // a byte that is no UTF-8 would be written anew with any change
  fs.writeFileSync(file, Buffer.concat([Buffer.from(good.slice(0, 20)), Buffer.from([0xff]), Buffer.from(good.slice(20))])); assert.match((await w.ask('content.get', { project: 'windup', file: 'balance' })).error?.message ?? '', /not UTF-8/);
});

test('T-CNT-UNASKED: that the game could not be asked is no judgement: nothing is written, and it is said so, never "the game refuses" and never "ok"', async () => {
  const w = await world({ windup: 'windup' }); const judge = path.join(w.repo, 'gamo-studio', 'adapters', 'windup', 'tools', 'check_data.gd'); const own = fs.readFileSync(judge, 'utf8'); const file = path.join(w.repo, 'windup', 'data', 'balance.json'); const data = fs.readFileSync(file);
  const rev = (await w.ask('content.get', { project: 'windup', file: 'balance' })).result.revision; const changes = [{ file: 'balance', path: '/dolls/1/cost', value: 50 }];
  const each = async (what, why, game = null) => { const engine = process.env.GODOT; if (game) process.env.GODOT = game; try { for (const [id, more] of [['content.plan', {}], ['content.validate', {}], ['content.apply', { expected_revision: rev }]]) { const r = await w.ask(id, { project: 'windup', changes, ...more }); assert.deepEqual([r.ok, r.error?.code], [false, 'E_RUNTIME'], `${what}, ${id}: ${JSON.stringify(r).slice(0, 300)}`); assert.match(r.error.message, why, what); } } finally { if (engine === undefined) delete process.env.GODOT; else process.env.GODOT = engine; } assert.ok(fs.readFileSync(file).equals(data), what); };
  await each('an engine that is not there', /the engine did not start/, '/nowhere/godot');
  const killed = path.join(w.home, 'killed'); fs.writeFileSync(killed, '#!/bin/sh\nkill -9 $$\n', { mode: 0o755 }); await each('an engine that is stopped', /the engine was stopped/, killed);
  const say = (code) => fs.writeFileSync(judge, `extends SceneTree\n\nfunc _init() -> void:\n${code.split('\n').map((l) => `\t${l}`).join('\n')}\n\tquit(0)\n`);
  say('print("STUDIO_CHECK " + JSON.stringify({"errors": ["costs must rise"]}))'); await each('an answer without a list of problems', /gives no list of problems/); say('print("STUDIO_CHECK {")'); await each('an answer that is no JSON', /not JSON/);
  say('print("STUDIO_CHECK {\\"problems\\": []}")\nprint("STUDIO_CHECK {\\"problems\\": [\\"x\\"]}")'); await each('two answers', /more than one answer/); say('pass'); await each('no answer', /said nothing/); { const plan = await w.ask('content.plan', { project: 'windup', changes: [{ file: 'balance', path: '/dolls/1/cost', value: 150 }] }); assert.equal(plan.error?.code, 'E_RUNTIME'); }
  say('load("res://src/game/balance.gd").no_such_function()\nprint("STUDIO_CHECK {\\"problems\\": []}")'); await each('a loader that the game has changed', /fails on the data as it is, too/);
  fs.writeFileSync(judge, own); w.manifest('windup', (m) => { m.content.check.needs = ['src/game/gone.gd']; }); await each('a script that the game has moved', /has no src\/game\/gone\.gd/);
  const link = path.join(w.repo, 'windup', 'src', 'game', 'gone.gd'); fs.symlinkSync('/etc/hostname', link); const out = await w.ask('content.plan', { project: 'windup', changes }); assert.equal(out.error?.code, 'E_PATH', 'a link that leads out of the game');
  // one that never ends is ended, and that is no answer
  const slow = path.join(w.home, 'slow'); fs.writeFileSync(slow, '#!/bin/sh\nexec sleep 30\n', { mode: 0o755 }); const was = process.env.GODOT; process.env.GODOT = slow; try { const t0 = Date.now(); await assert.rejects(runBeside({ gameDir: path.join(w.repo, 'windup'), home: w.home, script: judge, timeoutMs: 400 }), (e) => e.code === 'E_RUNTIME' && /did not end/.test(e.message)); assert.ok(Date.now() - t0 < 5000); } finally { if (was === undefined) delete process.env.GODOT; else process.env.GODOT = was; }
});

const LIMIT = { minimum: (v) => v - 1, exclusiveMinimum: (v) => v, maximum: (v) => v + 1, exclusiveMaximum: (v) => v };
test('T-CNT-JUDGE: the game\'s loader judges the proposed bytes, and every range in the three schemas is one it keeps', async () => {
  const home = tmp('gs-judge36-'); const reg = buildRegistry(); const ask = async (id, input) => { const r = await reg.invoke(id, input, { home, repo: REPO_ROOT }); assert.equal(r.ok, true, JSON.stringify(r.error)); return r.result; };
  for (const { id } of DATA) { const r = await ask('content.validate', { project: id }); assert.deepEqual([r.ok, r.game_check.ok, r.game_check.by], [true, true, manifest(id).content.check.by], id); }
  const no = await ask('content.plan', { project: 'momonium', changes: [{ file: 'recipes', path: '/recipes/0/building', value: 'farm' }] }); assert.deepEqual([no.ok, no.problems[0].code], [false, 'game']); assert.match(no.problems[0].detail, /which does not list it/);
  const dead = await ask('content.validate', { project: 'windup', changes: [{ file: 'balance', path: '/wind/hold_delay', op: 'remove' }] }); assert.equal(dead.ok, false); assert.match(dead.problems[0].detail, /own code fails on this data: .*hold_delay/);
  const both = await ask('content.plan', { project: 'windup', changes: [{ file: 'balance', path: '/dolls/0/cost', value: 0 }] }); assert.deepEqual([both.ok, both.problems[0].code, both.game_check.skipped !== undefined], [false, 'schema', true]);
  // each range, one step beyond it, put to the game's loader alone
  for (const { id, m, files } of DATA) {
    const probes = [];
    const walk = (s, v, n, t) => {
      if (v === undefined || !s) return; for (const [k, beyond] of Object.entries(LIMIT)) if (s[k] !== undefined && typeof v === 'number') probes.push([n, t, beyond(s[k])]);
      if (Array.isArray(v)) { if (s.items && v.length) walk(s.items, v[0], n, [...t, '0']); return; }
      if (v && typeof v === 'object') for (const k of Object.keys(v)) walk(s.properties?.[k] ?? (typeof s.additionalProperties === 'object' ? s.additionalProperties : null), v[k], n, [...t, k]);
    };
    for (const [n, s] of Object.entries(schemas(id))) walk(s, JSON.parse(files[n]), n, []);
    const seen = new Set(); let asked = 0;
    for (const [n, t, value] of probes) {
      const like = `${n}/${t.map((k, i) => (n === 'buildings' && i === 1 ? '*' : k)).join('/')}/${value}`; if (seen.has(like)) continue; seen.add(like); asked++;      // one kind of building stands for all
      const bytes = Object.fromEntries(Object.entries(m.content.files).map(([k, rel]) => [rel, k === n ? edit(files[k], { tokens: t, op: 'set', value }) : files[k]]));
      const said = await runBeside({ gameDir: path.join(REPO_ROOT, id), home, script: path.join(STUDIO_ROOT, 'adapters', id, m.content.check.script), needs: m.content.check.needs, files: bytes }).then((r) => r.answer.problems, (e) => [e.message]);
      assert.ok(said.length > 0, `${id} ${n} /${t.join('/')} = ${value}: refused by the schema and taken by the game`);
    }
    assert.ok(asked >= 3, `${id}: ${asked} ranges asked`);
  }
});

test('T-CNT-CODE: the numbers in a game\'s scripts are read as the engine has them, and never written', async () => {
  const home = tmp('gs-code36-'); const reg = buildRegistry(); const ctx = { home, repo: REPO_ROOT }; const get = async (project, file, p) => { const r = await reg.invoke('content.get', { project, file, path: p }, ctx); assert.equal(r.ok, true, JSON.stringify(r.error)); return r.result; };
  const day = await get('motorio', 'defs', '/DAY_SECONDS'); assert.equal(day.value, Number(/const DAY_SECONDS[^=]*=\s*([\d.]+)/.exec(fs.readFileSync(path.join(REPO_ROOT, 'motorio/scripts/Defs.gd'), 'utf8'))[1])); assert.equal(day.in_code, 'motorio/scripts/Defs.gd');
  assert.ok((await get('bubble-wrap-empire', 'sim', '/BASE_COST')).value.length === 5); assert.ok((await get('momonium-experiments', 'rock_plus_levels', '/HITS')).value > 0); assert.equal((await get('momonium-experiments', 'rock_plus', '/_Swing/CONTACT')).value, 0.06); assert.equal((await get('motorio', 'playeractor', '/SPEED')).value, 84); assert.ok((await get('quadrillion-corn', 'defs', '')).value.TOTAL_CORN >= 1e12);
  for (const command of ['content.plan', 'content.apply']) { const r = await reg.invoke(command, { project: 'motorio', changes: [{ file: 'defs', path: '/DAY_SECONDS', value: 1 }], ...(command === 'content.apply' ? { expected_revision: day.revision } : {}) }, { ...ctx, ceiling: ['read', 'authoring'] }); assert.equal(r.error?.code, 'E_UNSUPPORTED', command); assert.match(r.error.message, /code of the game/); }
  assert.match((await reg.invoke('content.validate', { project: 'motorio' }, ctx)).result.note, /no data in files/, 'nothing was looked at, and it says so');
  // a script of its own: what it names comes with it, a picture is no number, a whole number JSON cannot hold is a text
  const dir = tmp('gs-code36-game-'); const w = (f, t) => { fs.mkdirSync(path.dirname(path.join(dir, f)), { recursive: true }); fs.writeFileSync(path.join(dir, f), t); };
  w('a/numbers.gd', 'class_name Numbers\nextends RefCounted\n\nconst Other := preload("res://a/other.gd")\nconst ART := {"pic": preload("res://a/pic.png"), "n": 1}\nconst SUM := Other.HALF * 4.0 + Unit.SIZE   # Nowhere\nconst BIG := 9223372036854775807\nconst AT := Vector2i(3, 4)\nconst BY := {Vector2i(1, 2): "x", 1: "n", "1": "s", "o": Other}\nconst PIE := 3.141592653589793\nconst TINY := 1.2e-40\nstatic var LIMIT: int = 7\nstatic var _cache: Dictionary = {}\n\nclass Swing:\n\tconst CONTACT := 0.06\n');
  w('a/other.gd', 'extends RefCounted\nconst HALF := 0.5\n'); w('unit.gd', 'class_name Unit\nconst SIZE := 16\n'); w('b/numbers.gd', 'const X := 1\n'); w('b/none.gd', 'const O := preload("res://a/other.gd")\nvar x := 1\n'); w('nested/project.godot', ''); w('nested/deep.gd', 'const Y := 1\n');
  assert.deepEqual(scriptsOf(dir, 'a/numbers.gd').sort(), ['a/numbers.gd', 'a/other.gd', 'unit.gd']); assert.deepEqual(Object.keys(codeScripts(dir, { a: { folder: 'a' }, b: { folder: 'b' } }, ['other'])), ['numbers', 'a-other', 'b-numbers']); assert.deepEqual(codeScripts(dir, { one: { script: 'unit.gd' } }), { one: { script: 'unit.gd' } });
  const r = await runBeside({ gameDir: dir, home, script: path.join(STUDIO_ROOT, 'src/workspace/constants.gd'), needs: scriptsOf(dir, 'a/numbers.gd'), numbersOnly: true, args: ['n=res://a/numbers.gd'] });
  assert.deepEqual(r.answer.constants.n, { ART: { n: 1, pic: null }, SUM: 18, BIG: '9223372036854775807', AT: [3, 4], BY: { '(1, 2)': 'x', 1: 'n', 'String:1': 's', o: null }, PIE: 3.141592653589793, TINY: r.answer.constants.n.TINY, LIMIT: 7, Swing: { CONTACT: 0.06 } }); assert.ok(Number(r.answer.constants.n.TINY) > 1e-40, `a very small one is not 0: ${r.answer.constants.n.TINY}`);
  assert.deepEqual(fs.readdirSync(path.join(home, 'content', 'small')), [], 'nothing is left behind');
});

test('T-ADP-DATA: what the data commands are told to read and to ask is there, or conformance names what is not', async () => {
  const { repo } = gameRepo({ windup: 'windup' }); const p = { id: 'windup', path: 'windup', kind: 'game', physics_ticks_per_second: 60 }; const now = () => staticConformance(p, repo).checks.find((c) => c.id.startsWith('T-ADP-DATA')); const was = (f) => path.join(repo, 'windup', f);
  assert.equal(now().ok, true, JSON.stringify(now().detail));
  fs.renameSync(was('src/game/balance.gd'), was('src/game/numbers.gd')); assert.deepEqual(now().detail.missing, ['windup/src/game/balance.gd']); fs.renameSync(was('src/game/numbers.gd'), was('src/game/balance.gd'));
  fs.writeFileSync(was('data/variants.json'), '{'); assert.match(now().detail.missing.join(), /^windup\/data\/variants\.json: /); fs.rmSync(was('data/variants.json')); assert.deepEqual(now().detail.missing, ['windup/data/variants.json']); fs.copyFileSync(path.join(REPO_ROOT, 'windup/data/variants.json'), was('data/variants.json'));
  const ad = (f) => path.join(repo, 'gamo-studio/adapters/windup', f); for (const f of ['content.schema.json', 'tools/check_data.gd']) { fs.renameSync(ad(f), ad(`${f}.away`)); assert.deepEqual(now().detail.missing, [`the adapter's ${f}`]); fs.renameSync(ad(`${f}.away`), ad(f)); }
  fs.renameSync(was('src'), was('source')); const lost = now(); assert.deepEqual(lost.detail.missing, ['windup/src/game/balance.gd', 'windup/src (no script with a constant)'], 'a folder that the game has renamed'); const reg = buildRegistry(); const r = await reg.invoke('content.get', { project: 'windup', file: 'balance', path: '/awaken_seconds' }, { repo, home: tmp('gs-away36-') }); assert.equal(r.ok, true, JSON.stringify(r.error)); fs.renameSync(was('source'), was('src'));
  const m = JSON.parse(fs.readFileSync(ad('studio.json'), 'utf8')); m.content.code = { src: { folder: 'data' }, gone: { script: 'src/none.gd' } }; fs.writeFileSync(ad('studio.json'), JSON.stringify(m)); assert.deepEqual(now().detail.missing, ['windup/data (no script with a constant)', 'windup/src/none.gd']);
  m.content.code = { src: { folder: 'src' } }; fs.writeFileSync(ad('studio.json'), JSON.stringify(m)); for (const d of ['a', 'b']) { fs.mkdirSync(was(`src/${d}/same`), { recursive: true }); fs.writeFileSync(was(`src/${d}/same/x.gd`), 'const N := 1\n'); } assert.deepEqual(now().detail.missing, ['src/b/same/x.gd'], 'two of one name in folders of one name');
});
