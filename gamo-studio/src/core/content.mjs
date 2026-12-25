// Content core (Step 17, architecture/CONTENT.md): a game's canonical data files, edited as transactions.
//
// The game owns its data files and their schema (declared by its adapter: studio.json `content`). Studio is
// generic only about what the schema annotates on each field:
//   x-role   id (immutable once written) | format (changed only by a migration) | balance | area | asset | ref | text
//   x-unit   the field's unit (ticks, px, px/s, coins, frames); a change that names another unit is refused
//   x-ref    "<file>:<pointer with *>" — the value must be one of the ids found there (typed cross-references)
//   x-asset  {ext} — a res:// path that must exist in the game folder with that extension
//   x-bounds [x, y, w, h] — a point or rect (area) that must lie inside
//   x-by-data true on a file (or a part of it): what the schema does not describe there is described by the data itself (Step 36)
// Gameplay rules are not modelled here: they stay in the game, which reads the files.
import fs from 'node:fs';
import path from 'node:path';
import crypto from 'node:crypto';
import Ajv2020 from 'ajv/dist/2020.js';
import { StudioError } from './errors.mjs';
import { layout } from './jsontext.mjs';
import { whole, marked } from './bydata.mjs';

const sha = (b) => crypto.createHash('sha256').update(b).digest('hex');
/** Test hook (in-process tests only): fail the n-th file replacement of the next content commit, to prove the rollback. */
export const faults = { renameFailAt: null };

/** The canonical text of a data file: 2-space JSON, arrays of numbers on one line, a final newline. */
export function canonicalJson(v) {
  const out = (x, ind) => {
    if (Array.isArray(x)) {
      if (x.length === 0) return '[]';
      if (x.every((e) => typeof e === 'number')) return `[${x.map((e) => JSON.stringify(e)).join(', ')}]`;
      return `[\n${x.map((e) => ' '.repeat(ind + 2) + out(e, ind + 2)).join(',\n')}\n${' '.repeat(ind)}]`;
    }
    if (x && typeof x === 'object') {
      const k = Object.keys(x); if (!k.length) return '{}';
      return `{\n${k.map((key) => `${' '.repeat(ind + 2)}${JSON.stringify(key)}: ${out(x[key], ind + 2)}`).join(',\n')}\n${' '.repeat(ind)}}`;
    }
    return JSON.stringify(x);
  };
  return `${out(v, 0)}\n`;
}

/** The revision of a set of files: one hash over each file's name and bytes hash (sorted by name). */
export function revisionOf(bytesByName) {
  return sha(Object.keys(bytesByName).sort().map((n) => `${n}\0${sha(bytesByName[n])}\n`).join(''));
}

// ---------------------------------------------------------------- JSON pointers (RFC 6901)
export function parsePointer(p) {
  if (p === '' ) return [];
  if (typeof p !== 'string' || !p.startsWith('/')) throw new StudioError('E_SCHEMA', `a path is a JSON pointer starting with /: ${p}`);
  return p.slice(1).split('/').map((t) => t.replace(/~1/g, '/').replace(/~0/g, '~'));
}
const ptr = (tokens) => (tokens.length ? `/${tokens.map((t) => String(t).replace(/~/g, '~0').replace(/\//g, '~1')).join('/')}` : '');
export function getAt(doc, tokens) { let v = doc; for (const t of tokens) { if (v === null || typeof v !== 'object' || !(Array.isArray(v) ? INDEX.test(t) && Number(t) < v.length : Object.hasOwn(v, t))) return undefined; v = v[Array.isArray(v) ? Number(t) : t]; } return v; }

const INDEX = /^(?:0|[1-9]\d*)$/;      // /l/01 is no element of /l
/** The schema node for a path (following properties and items), and the nearest annotated role/unit. */
export function schemaAt(schema, tokens) {
  let s = schema; const trail = [s];
  for (const t of tokens) {
    if (!s) return { node: null, trail };
    if (s.type === 'array' || s.items) s = INDEX.test(t) ? s.prefixItems?.[Number(t)] ?? s.items : t === '-' ? s.items : null;
    else s = s.properties?.[t] ?? (typeof s.additionalProperties === 'object' ? s.additionalProperties : null);
    trail.push(s);
  }
  return { node: s, trail };
}

const ready = new Map();   // the last few, by what they were made of: a schema is compiled once
/** The adapter's schema of a file with what `x-by-data` leaves to the file (bydata.mjs); the schema itself when it leaves nothing. */
export function completeSchema(schema, text) {
  if (!marked(schema)) return schema;
  const key = sha(`${JSON.stringify(schema)}\0${text}`); if (ready.has(key)) return ready.get(key);
  const done = whole(schema, layout(text)); ready.set(key, done);
  if (ready.size > 24) { const [old, s] = ready.entries().next().value; ready.delete(old); ajv.removeSchema(s); compiled.delete(s); }
  return done;
}

// ---------------------------------------------------------------- validation
const ajv = new Ajv2020({ allErrors: true, strict: false, allowUnionTypes: true, verbose: true });
const compiled = new WeakMap();
const compile = (s) => { if (!compiled.has(s)) compiled.set(s, ajv.compile(s)); return compiled.get(s); };

/** Walk a document beside its schema, calling fn(value, tokens, schemaNode) for every annotated node. */
function walk(doc, schema, fn, tokens = []) {
  if (!schema) return;
  if (schema['x-role'] || schema['x-ref'] || schema['x-asset'] || schema['x-bounds'] || schema['x-unit'] || schema['x-centred-bounds'] || schema['x-scene-sets']) fn(doc, tokens, schema);
  if (Array.isArray(doc)) { if (schema.items || schema.prefixItems) doc.forEach((e, i) => walk(e, schema.prefixItems?.[i] ?? schema.items, fn, [...tokens, String(i)])); return; }
  if (doc && typeof doc === 'object') for (const [k, v] of Object.entries(doc)) walk(v, schema.properties?.[k] ?? (typeof schema.additionalProperties === 'object' ? schema.additionalProperties : null), fn, [...tokens, k]);
}
const idsAt = (docs, sel) => {
  const [file, p] = sel.split(':'); const toks = parsePointer(p); const out = [];
  const go = (v, i) => { if (i === toks.length) { if (typeof v === 'string') out.push(v); return; } if (v === null || typeof v !== 'object') return; if (toks[i] === '*') { for (const e of Array.isArray(v) ? v : Object.values(v)) go(e, i + 1); } else go(Array.isArray(v) ? v[Number(toks[i])] : v[toks[i]], i + 1); };
  go(docs[file], 0); return out;
};

/**
 * Check a set of documents against the game's schema: the JSON schema of each file, unique ids across a file,
 * typed references, assets present in the game folder, areas inside their bounds. Returns problems
 * [{code, file, path, detail}] — codes: schema, duplicate_id, dangling_ref, missing_asset, out_of_bounds.
 */
export function validateDocs(docs, schemas, { gameDir } = {}) {
  const problems = [];
  for (const [file, schema] of Object.entries(schemas)) {
    const doc = docs[file]; if (doc === undefined) { problems.push({ code: 'schema', file, path: '', detail: `the file ${file} is missing` }); continue; }
    const v = compile(schema); if (!v(doc)) for (const e of v.errors) problems.push({ code: 'schema', file, path: e.instancePath, detail: e.message + (e.params?.allowedValues ? ` (${e.params.allowedValues.join(', ')})` : '') + (e.keyword === 'additionalProperties' ? ` (${e.params.additionalProperty})` : '') + (e.keyword === 'type' && e.parentSchema?.['x-from-data'] ? ', as the game\'s file has it' : '') + (e.parentSchema?.['x-why'] && e.keyword !== 'type' ? `: ${e.parentSchema['x-why']}` : '') });
    const seen = new Map();
    walk(doc, schema, (val, tokens, s) => {
      const at = ptr(tokens);
      // unique ids: a string id across the whole file; a number id (a level's number) within its collection — every
      // scalar type is checked (Step 17 review H-2: a second "level 1" was never caught)
      if (s['x-role'] === 'id' && (typeof val === 'string' || typeof val === 'number')) {
        // an id that the data alone declares names its record in its own list (Momonium's stages: every kind of building has a `sow`)
        const key = s['x-from-data'] ? `l:${ptr(tokens.slice(0, -2))}:${val}` : typeof val === 'string' ? `s:${val}` : `n:${tokens.map((t) => (/^\d+$/.test(t) ? '*' : t)).join('/')}:${val}`;
        if (seen.has(key)) problems.push({ code: 'duplicate_id', file, path: at, detail: `id ${JSON.stringify(val)} is also at ${seen.get(key)}` }); else seen.set(key, at);
      }
      if (s['x-ref'] && val !== null && val !== undefined) { const ids = idsAt(docs, s['x-ref']); if (!ids.includes(val)) problems.push({ code: 'dangling_ref', file, path: at, detail: `${JSON.stringify(val)} names nothing in ${s['x-ref']} (${ids.join(', ')})` }); }
      if (s['x-asset'] && typeof val === 'string') {
        const ext = s['x-asset'].ext ?? ''; const rel = val.replace(/^res:\/\//, '');
        if (!val.startsWith('res://') || rel.includes('..') || path.isAbsolute(rel)) problems.push({ code: 'missing_asset', file, path: at, detail: `${val} is not a res:// path inside the game` });
        else if (!val.toLowerCase().endsWith(ext)) problems.push({ code: 'missing_asset', file, path: at, detail: `${val}: a ${ext} asset` });
        else if (gameDir && !fs.existsSync(path.join(gameDir, rel))) problems.push({ code: 'missing_asset', file, path: at, detail: `${val} does not exist in the game` });
      }
      // an entity whose scene sets a property of its own (a level's .tscn declares its level number): the scene named must say
      // the entity's value, or the game builds another level than the data says (Step 17 delta N-3)
      if (s['x-scene-sets'] && val && typeof val === 'object' && gameDir) {
        const ss = s['x-scene-sets']; const scene = val[ss.scene]; const want = val[ss.value];
        if (typeof scene === 'string' && scene.startsWith('res://') && !scene.includes('..')) {
          const f = path.join(gameDir, scene.slice('res://'.length));
          const text = fs.existsSync(f) ? fs.readFileSync(f, 'utf8') : null;
          const m = text?.match(new RegExp(`^${ss.property} = (.+)$`, 'm')); const has = m ? m[1].trim() : null;
          if (text !== null && String(has ?? '') !== String(want)) problems.push({ code: 'scene_mismatch', file, path: at, detail: `${scene} sets ${ss.property} = ${has ?? '(nothing)'}, not ${JSON.stringify(want)}: the game would build another level than this one` });
        }
      }
      // an object the game builds centred on a point (the exit: at ± size / 2) must lie inside its bounds as built (Step 17 review L-2)
      if (s['x-centred-bounds'] && val && typeof val === 'object') {
        const cb = s['x-centred-bounds']; const c = val[cb.at]; const z = val[cb.size]; const [bx, by, bw, bh] = cb.bounds;
        if (Array.isArray(c) && Array.isArray(z) && (c[0] - z[0] / 2 < bx || c[1] - z[1] / 2 < by || c[0] + z[0] / 2 > bx + bw || c[1] + z[1] / 2 > by + bh)) problems.push({ code: 'out_of_bounds', file, path: at, detail: `built at ${JSON.stringify(c)} ± ${JSON.stringify(z)} / 2, it leaves the area ${JSON.stringify(cb.bounds)}` });
      }
      if (s['x-bounds'] && Array.isArray(val)) {
        const [bx, by, bw, bh] = s['x-bounds']; const [x, y, w = 0, h = 0] = val;
        if (x < bx || y < by || x + w > bx + bw || y + h > by + bh) problems.push({ code: 'out_of_bounds', file, path: at, detail: `${JSON.stringify(val)} leaves the area ${JSON.stringify(s['x-bounds'])}` });
      }
    });
  }
  return problems;
}

/**
 * Apply changes to copies of the documents. A change: {file, path (JSON pointer), op: set|add|remove, value,
 * unit}. Refused with E_SCHEMA (details.violation): a path the schema does not know (`path`), an id or format
 * field changed (`role`), a unit other than the field's (`unit`), a non-integer for ticks (`unit`). Returns
 * {docs, diff:[{file, path, op, before, after, role, unit}]}.
 */
export function applyChanges(docs, changes, schemas, { allowFormat = false } = {}) {
  const next = structuredClone(docs); const diff = [];
  for (const [i, c] of changes.entries()) {
    const file = c.file ?? 'content'; const op = c.op ?? 'set';
    if (!schemas[file]) throw new StudioError('E_SCHEMA', `change ${i}: the game declares no data file ${file}`, { violation: 'path', change: i, files: Object.keys(schemas) });
    const tokens = parsePointer(c.path); if (!tokens.length) throw new StudioError('E_SCHEMA', `change ${i}: a whole file is not one change`, { violation: 'path', change: i });
    const { node, trail } = schemaAt(schemas[file], tokens);
    if (!node) throw new StudioError('E_SCHEMA', `change ${i}: ${file}:${c.path} is not a field of the game's schema`, { violation: 'path', change: i, path: c.path });
    if (op !== 'remove' && c.value === undefined) throw new StudioError('E_SCHEMA', `change ${i}: ${op} of ${file}:${c.path} names no value`, { violation: 'value', change: i, path: c.path });
    const role = node['x-role'] ?? null; const unit = node['x-unit'] ?? null;
    const parentTokens = tokens.slice(0, -1); const key = tokens.at(-1); const parent = getAt(next[file], parentTokens);
    if (parent === undefined || parent === null || typeof parent !== 'object') throw new StudioError('E_SCHEMA', `change ${i}: ${c.path} has no parent in ${file}`, { violation: 'path', change: i });
    const before = Array.isArray(parent) ? (key === '-' ? undefined : parent[Number(key)]) : parent[key];
    // an entity's id, and the format, are never edited in place (a removal or an addition of a whole entity is allowed)
    const immutable = (r) => r === 'id' || (r === 'format' && !allowFormat);
    if (op === 'set' && immutable(role) && before !== undefined) throw new StudioError('E_SCHEMA', `change ${i}: ${file}:${c.path} is ${role === 'id' ? 'an id (immutable: add a new entity and remove the old one)' : 'the format (content.migrate changes it)'}`, { violation: 'role', role, change: i, path: c.path });
    // a replacement keeps every entity's id where it was: an object or array set whole may add or drop entities at its
    // end, but an id at a place that exists before and after must not change (Step 17 review H-2: replacing a level, or
    // the levels, renumbered them). Ids are found by the schema's x-role, at any depth and of any type.
    if (op === 'set' && before && typeof before === 'object') {
      const ids = (v) => { const m = new Map(); walk(v, node, (val, t, s) => { if (s['x-role'] === 'id') m.set(t.join('/'), val); }); return m; };
      const a = ids(before); const b = ids(c.value);
      for (const [k, v] of a) if (b.has(k) && JSON.stringify(b.get(k)) !== JSON.stringify(v)) throw new StudioError('E_SCHEMA', `change ${i}: replacing ${c.path} would change the id at ${c.path}/${k} from ${JSON.stringify(v)} to ${JSON.stringify(b.get(k))} (ids are immutable: remove the entity and add a new one)`, { violation: 'role', role: 'id', change: i, path: `${c.path}/${k}` });
    }
    if (c.unit !== undefined && c.unit !== unit) throw new StudioError('E_SCHEMA', `change ${i}: ${c.path} is in ${unit ?? 'no unit'}, not ${c.unit}`, { violation: 'unit', unit, given: c.unit, change: i });
    if (op !== 'remove' && unit === 'ticks' && !(Number.isInteger(c.value) && c.value >= 0)) throw new StudioError('E_SCHEMA', `change ${i}: ${c.path} counts game ticks: a whole number ≥ 0, not ${JSON.stringify(c.value)}`, { violation: 'unit', unit, change: i });
    if (op === 'set') { if (Array.isArray(parent)) { const k = Number(key); if (!(k < parent.length)) throw new StudioError('E_SCHEMA', `change ${i}: no element ${key} at ${c.path}`, { violation: 'path', change: i }); parent[k] = c.value; } else parent[key] = c.value; }
    else if (op === 'add') { if (!Array.isArray(parent) || key !== '-') throw new StudioError('E_SCHEMA', `change ${i}: add appends to an array (path …/-)`, { violation: 'path', change: i }); parent.push(c.value); }
    else if (op === 'remove') { if (before === undefined) throw new StudioError('E_SCHEMA', `change ${i}: nothing at ${c.path}`, { violation: 'path', change: i }); if (Array.isArray(parent)) parent.splice(Number(key), 1); else delete parent[key]; }
    else throw new StudioError('E_SCHEMA', `change ${i}: op ${op}`, { violation: 'op', change: i });
    diff.push({ file, path: c.path, op, before: before === undefined ? null : before, after: op === 'remove' ? null : c.value, role, unit });
  }
  return { docs: next, diff };
}

/**
 * What a change does that nothing refuses and its maker may not mean, told beside the plan: a fraction where the file has whole numbers alone and the
 * adapter does not say what the loader makes of them; a value where the file shows no example of one; fields that are taken away.
 */
export function toldOf(changes, schemas, before, after) {
  const out = []; const at = (o, file, p) => getAt(o[file], parsePointer(p));
  for (const c of changes) { const file = c.file ?? 'content'; const tokens = parsePointer(c.path); const { node } = schemaAt(schemas[file], tokens); if (!node) continue;
    if (c.op !== 'remove') {
      const go = (v, s, t) => { if (s?.['x-no-example'] && v !== null) out.push({ code: 'no_example', file, path: ptr(t), detail: 'the file shows no value of this kind here: what the game makes of it only the game can say' });
        else if (typeof v === 'number') { if (s?.['x-whole'] && s.type === 'number' && !Number.isInteger(v)) out.push({ code: 'fraction', file, path: ptr(t), detail: `${v}: every number here is whole in the game's file; a loader that reads whole numbers cuts the fraction off` }); }
        else if (v && typeof v === 'object') for (const [k, x] of Object.entries(v)) go(x, Array.isArray(v) ? s?.prefixItems?.[Number(k)] ?? s?.items : s?.properties?.[k], [...t, k]); };
      go(c.value, node, tokens);
    }
    // an element taken from a list is what it says; a name taken from a record is a field that something may read
    const was = at(before, file, c.path); const now = c.op === 'remove' ? undefined : at(after, file, c.path); const gone = [];
    const missing = (x, y, t) => { if (Array.isArray(x) || !x || typeof x !== 'object') return; for (const [k, v] of Object.entries(x)) { if (!y || typeof y !== 'object' || !Object.hasOwn(y, k)) gone.push(ptr([...t, k])); else missing(v, y[k], [...t, k]); } };
    const list = Array.isArray(getAt(before[file], tokens.slice(0, -1)));
    if (c.op === 'remove') { if (was !== undefined && !list && at(after, file, c.path) === undefined) gone.push(c.path); } else if (was !== undefined) missing(was, now, tokens);
    if (gone.length) out.push({ code: 'removed', file, path: c.path, detail: `${gone.slice(0, 6).join(', ')}${gone.length > 6 ? ` and ${gone.length - 6} more` : ''}: no longer in the file; a game that reads ${gone.length > 1 ? 'them' : 'it'} finds nothing, and content.revert is what brings ${gone.length > 1 ? 'them' : 'it'} back`, removed: gone });
  }
  return out;
}

/** Compare two document sets field by field (leaves only): [{file, path, before, after}]. */
export function diffDocs(a, b) {
  const out = [];
  const go = (x, y, file, tokens) => {
    if (JSON.stringify(x) === JSON.stringify(y)) return;
    const obj = (v) => v && typeof v === 'object';
    if (obj(x) && obj(y) && Array.isArray(x) === Array.isArray(y) && !(Array.isArray(x) && x.every((e) => typeof e === 'number'))) {
      for (const k of new Set([...Object.keys(x), ...Object.keys(y)])) go(x[k], y[k], file, [...tokens, k]);
      return;
    }
    // the op that turns before into after (the audit of a revert carries it too: review L-3)
    out.push({ file, path: ptr(tokens), op: x === undefined ? 'add' : y === undefined ? 'remove' : 'set', before: x === undefined ? null : x, after: y === undefined ? null : y });
  };
  for (const f of new Set([...Object.keys(a), ...Object.keys(b)])) go(a[f], b[f], f, []);
  return out;
}
