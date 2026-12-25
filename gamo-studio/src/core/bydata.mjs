// A schema completed from the data (Step 36, CONTENT.md §2a). A game with thousands of values in its files says its rules in its own loader; a second
// description of every field would be stale the day a table grows. Where the adapter's schema says `x-by-data`, a field that it does not describe is what
// the file has there: a number (where every one there is whole, a fraction is told: a loader that reads whole numbers cuts it off without a word), a text,
// a flag, a record with these names. What the adapter does say wins.
//
// First what stands at a place is gathered over every record of a list (`seen`), then it is written as a JSON schema (`said`).
import { isWhole } from './jsontext.mjs';

const UNIT = [[/(^|_)ms$/, 'ms'], [/(^|_)seconds$/, 's'], [/(^|_)px$/, 'px'], [/(^|_)deg$/, 'deg'], [/(^|_)ticks$/, 'ticks']];
const KIND = (n) => (n.kind === 'word' ? (n.value === null ? 'null' : 'boolean') : n.kind);
const under = (base, key) => base?.properties?.[key] ?? (base?.additionalProperties && typeof base.additionalProperties === 'object' ? base.additionalProperties : undefined);

function seen(n, key, base) {
  const kind = KIND(n); const f = { key, base, kinds: new Set([kind]), whole: kind === 'number' && isWhole(n) };
  if (kind === 'object') { f.members = new Map(n.members.map((m) => [m.key, seen(m.node, m.key, under(base, m.key))])); f.always = new Set(f.members.keys()); }
  if (kind === 'array') {
    const each = n.items.map((e, i) => seen(e, key, base?.prefixItems?.[i] ?? base?.items)); f.items = each.reduce((a, e) => (a ? both(a, e) : e), null);
    // values of several kinds in one list stand each in its own place: a colour and its share
    // (not a value and null: that is a list of one kind that may have holes)
    f.places = new Set(n.items.map(KIND).filter((k) => k !== 'null')).size > 1 ? each : null;
    const ids = n.items.map((e) => (e.kind === 'object' ? e.members.findLast((m) => m.key === 'id')?.node : null)); f.ids = !ids.length ? null : ids.every((x) => x?.kind === 'string') && new Set(ids.map((x) => x.value)).size === ids.length;
  }
  return f;
}

/** Two of one kind of place: what either has; whole, always there, an identity only where both say so. */
function both(a, b) {
  const kinds = new Set([...a.kinds, ...b.kinds]); const num = (f) => f.kinds.has('number'); const f = { key: a.key, base: a.base ?? b.base, kinds, whole: (num(a) ? a.whole : true) && (num(b) ? b.whole : true) && (num(a) || num(b)) };
  if (a.members || b.members) {
    f.members = new Map(a.members ?? []); for (const [k, x] of b.members ?? []) f.members.set(k, f.members.has(k) ? both(f.members.get(k), x) : x);
    f.always = !a.members ? b.always : !b.members ? a.always : new Set([...a.always].filter((k) => b.always.has(k)));
  }
  if (a.items || b.items) f.items = a.items && b.items ? both(a.items, b.items) : a.items ?? b.items;
  if (a.kinds.has('array') && b.kinds.has('array')) { f.places = a.places && b.places && a.places.length === b.places.length ? a.places.map((x, i) => both(x, b.places[i])) : null; f.ids = a.ids === null ? b.ids : b.ids === null ? a.ids : a.ids && b.ids; }      // an empty list has no say else { f.places = a.places ?? b.places ?? null; f.ids = a.ids ?? b.ids; }
  return f;
}

function said(f, { inList = false, id = false } = {}) {
  const base = f.base ?? {}; const types = [...f.kinds].filter((k) => k !== 'null'); const nothing = !types.length; const unit = UNIT.find(([re]) => re.test(String(f.key)))?.[1];
  const leaf = nothing || types.some((t) => t !== 'object' && t !== 'array'); const s = { 'x-from-data': true };
  if (nothing) s['x-no-example'] = true;      // `null` alone: what else may stand here is not to be seen
  else { const t = f.kinds.has('null') ? [...types, 'null'] : types; s.type = t.length === 1 ? t[0] : t; }
  if (leaf) s['x-role'] = id ? 'id' : types.length === 1 && types[0] === 'string' ? 'text' : 'balance';
  if (f.kinds.has('number')) { if (f.whole) s['x-whole'] = true; if (unit) s['x-unit'] = unit; }
  if (f.members) { s.additionalProperties = false; if (inList) s.required = [...f.always]; }
  if (f.kinds.has('array') && !f.items) s.items = { 'x-from-data': true, 'x-no-example': true, 'x-role': 'balance' };
  const out = { ...s, ...base };
  if (f.members) out.properties = { ...base.properties, ...Object.fromEntries([...f.members].map(([k, x]) => [k, said(x, { id: k === 'id' && inList === 'ids' })])) };
  if (f.items) { out.items = said(f.items, { inList: f.ids ? 'ids' : true }); if (f.places) out.prefixItems = f.places.map((x) => said(x, { inList: false })); }
  return out;
}

/** The schema with every part marked `x-by-data` made whole from the layout of the file it is of. */
export function whole(schema, node, key = '') {
  if (!schema || typeof schema !== 'object' || !node) return schema;
  if (schema['x-by-data']) return said(seen(node, key, schema));
  if (node.kind === 'object') { const parts = node.members.filter((m) => marked(under(schema, m.key))); return parts.length ? { ...schema, properties: { ...schema.properties, ...Object.fromEntries(parts.map((m) => [m.key, whole(under(schema, m.key), m.node, m.key)])) } } : schema; }
  if (node.kind === 'array' && marked(schema.items) && node.items.length) { const parts = schema.items['x-by-data'] ? said(node.items.map((e) => seen(e, key, schema.items)).reduce(both), { inList: true }) : null; return { ...schema, ...(parts ? { items: parts } : { prefixItems: node.items.map((e) => whole(schema.items, e, key)) }) }; }
  return schema;
}
/** Whether a schema leaves anything, itself or within it, to the data. */
export const marked = (s) => !!s && typeof s === 'object' && (s['x-by-data'] === true || marked(s.items) || marked(s.additionalProperties) || Object.values(s.properties ?? {}).some(marked));
