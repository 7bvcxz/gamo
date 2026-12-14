// The adapter projection rules (Step 11, OBSERVABILITY.md): which selectors are declared, redaction,
// summaries and leaf diffs. Pure functions; the state commands and their unit tests use them.
import crypto from 'node:crypto';

/** What the adapter's projection says about a selector (Step 11): declared or not, its class and type. */
export function resolveSelect(proj, select) {
  if (!proj) return { declared: null, class: null };
  if (select === 'all') return { declared: true, class: 'canonical', type: 'object' };
  for (const f of proj.fields) {
    if (f.path === select) return { declared: true, class: f.class, type: f.type, unit: f.unit ?? null };
    if (f.path.endsWith('.*')) { const pre = f.path.slice(0, -2); if (select === pre || select.startsWith(`${pre}.`)) return { declared: true, class: f.class, type: select === pre ? 'object' : 'open', unit: null }; }
  }
  const kids = proj.fields.filter((f) => f.path.startsWith(`${select}.`));
  if (kids.length) { const cls = [...new Set(kids.map((k) => k.class))]; return { declared: true, class: cls.length === 1 ? cls[0] : 'mixed', type: 'object', unit: null }; }
  return { declared: false, class: null };
}
export const mask = (v) => ({ redacted: true, sha256_12: crypto.createHash('sha256').update(JSON.stringify(v ?? null)).digest('hex').slice(0, 12) });
/** Replace every value the projection marks `redact` with a mask (a short hash: equal values stay comparable). */
export function redact(proj, select, value) {
  const paths = (proj?.fields ?? []).filter((f) => f.redact).map((f) => f.path);
  let redacted = 0;
  for (const p of paths) {
    if (p === select) { redacted++; value = mask(value); continue; }
    const pre = select === 'all' ? '' : `${select}.`;
    if (pre && !p.startsWith(pre)) continue;
    const parts = p.slice(pre.length).split('.'); let o = value;
    for (let i = 0; o && typeof o === 'object' && i < parts.length - 1; i++) o = o[parts[i]];
    const k = parts.at(-1);
    if (o && typeof o === 'object' && Object.hasOwn(o, k)) { o[k] = mask(o[k]); redacted++; }
  }
  return { value, redacted };
}
/** One level deep: nested objects and arrays become their size (detail: summary). */
export function summarize(v) {
  const sz = (x) => (Array.isArray(x) ? { _type: 'array', _length: x.length } : x && typeof x === 'object' ? { _type: 'object', _keys: Object.keys(x).length } : x);
  if (Array.isArray(v)) return sz(v);
  return v && typeof v === 'object' ? Object.fromEntries(Object.entries(v).map(([k, x]) => [k, sz(x)])) : v;
}
/** Dotted leaves of a JSON value. */
export function leaves(v, pre = '', out = new Map()) {
  if (v && typeof v === 'object' && !Array.isArray(v) && Object.keys(v).length) { for (const [k, x] of Object.entries(v)) leaves(x, pre ? `${pre}.${k}` : k, out); }
  else out.set(pre, v);
  return out;
}
