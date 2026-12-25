// A change of one value in a JSON file that a person laid out by hand (Step 36, CONTENT.md §4): the bytes of everything else stay
// as they are. Three games keep their numbers in such files (a table on one line, `10.0` where a fraction is meant, a note between
// two groups); writing the whole file again in Studio's own layout would bury a one-number change under a thousand moved lines.
import { StudioError } from './errors.mjs';

/** Parse JSON keeping where every value stands: {start, end, value, kind, items: [node], members: [{key, start, node}]}. */
export function layout(text) {
  let i = 0;
  const fail = (what) => { throw new StudioError('E_CHECK_FAILED', `not JSON at ${i}: ${what}`); };
  const ws = () => { while (i < text.length && ' \t\r\n'.includes(text[i])) i++; };
  const string = () => { const s = i; if (text[i] !== '"') fail('a string'); i++; while (i < text.length && text[i] !== '"') i += text[i] === '\\' ? 2 : 1; i++; return JSON.parse(text.slice(s, i)); };
  const node = () => {
    ws(); const start = i; const c = text[i];
    if (c === '{') {
      const n = { start, kind: 'object', members: [] }; i++; ws();
      if (text[i] !== '}') for (;;) { ws(); const ks = i; const key = string(); ws(); if (text[i] !== ':') fail(':'); i++; n.members.push({ key, start: ks, node: node() }); ws(); if (text[i] === ',') { i++; continue; } break; }
      if (text[i] !== '}') fail('}'); i++; n.end = i; return n;
    }
    if (c === '[') {
      const n = { start, kind: 'array', items: [] }; i++; ws();
      if (text[i] !== ']') for (;;) { n.items.push(node()); ws(); if (text[i] === ',') { i++; continue; } break; }
      if (text[i] !== ']') fail(']'); i++; n.end = i; return n;
    }
    if (c === '"') { const value = string(); return { start, end: i, kind: 'string', value }; }
    const m = /^(?:true|false|null|-?\d+(?:\.\d+)?(?:[eE][+-]?\d+)?)/.exec(text.slice(i, i + 64)); if (!m) fail('a value');
    i += m[0].length; return { start, end: i, kind: /^[tfn]/.test(m[0]) ? 'word' : 'number', text: m[0], value: JSON.parse(m[0]) };
  };
  const root = node(); ws(); if (i !== text.length) fail('the end'); return root;
}

// of two members with one name the later one is the value, as every JSON reader has it
const child = (n, t) => (n?.kind === 'array' ? n.items[Number(t)] : n?.kind === 'object' ? n.members.findLast((m) => m.key === t)?.node : undefined);
export const nodeAt = (root, tokens) => tokens.reduce((n, t) => child(n, t), root);

const oneLine = (v) => (Array.isArray(v) ? `[${v.map(oneLine).join(', ')}]` : v && typeof v === 'object' ? `{${Object.entries(v).map(([k, x]) => `${JSON.stringify(k)}: ${oneLine(x)}`).join(', ')}}` : JSON.stringify(v));
/** A value written the way the one it replaces is: on one line, or over several with that place's indent. */
function written(v, like, text) {
  if (v === null || typeof v !== 'object') {
    // `10.0` says "a fraction is meant here": 12 in its place is written 12.0
    return typeof v === 'number' && Number.isInteger(v) && like?.kind === 'number' && /\./.test(like.text) && Math.abs(v) < 1e15 ? `${JSON.stringify(v)}.0` : JSON.stringify(v);
  }
  if (!like || !text.slice(like.start, like.end).includes('\n')) return oneLine(v);
  const nl = text.slice(like.start, like.end).includes('\r\n') ? '\r\n' : '\n';      // the line ends of the place it is written in
  const line = text.lastIndexOf('\n', like.start) + 1; const pad = /^[ \t]*/.exec(text.slice(line))[0]; const step = pad.includes('\t') ? '\t' : '  ';
  const go = (x, ind) => {
    if (x === null || typeof x !== 'object') return JSON.stringify(x);
    const entries = Array.isArray(x) ? x.map((e) => (e && typeof e === 'object' ? go(e, ind + step) : JSON.stringify(e))) : Object.entries(x).map(([k, e]) => `${JSON.stringify(k)}: ${go(e, ind + step)}`);
    if (!entries.length) return Array.isArray(x) ? '[]' : '{}'; if (Array.isArray(x) && x.every((e) => e === null || typeof e !== 'object')) return `[${entries.join(', ')}]`;
    return `${Array.isArray(x) ? '[' : '{'}${nl}${entries.map((e) => ind + step + e).join(`,${nl}`)}${nl}${ind}${Array.isArray(x) ? ']' : '}'}`;
  };
  return go(v, pad);
}

/** One change put into the text: {tokens, op: set|add|remove, value}. Everything outside the place it names keeps its bytes. */
export function edit(text, { tokens, op, value }) {
  const root = layout(text); const parent = nodeAt(root, tokens.slice(0, -1)); const key = tokens.at(-1);
  if (!parent || !['array', 'object'].includes(parent.kind)) throw new StudioError('E_SCHEMA', `no parent for /${tokens.join('/')}`, { violation: 'path' });
  const inside = parent.kind === 'array' ? parent.items.map((n) => ({ start: n.start, end: n.end, node: n })) : parent.members.map((m) => ({ start: m.start, end: m.node.end, node: m.node }));
  const at = parent.kind === 'array' ? (key === '-' ? -1 : Number(key)) : parent.members.findLastIndex((m) => m.key === key);
  if (op === 'remove') {
    const e = inside[at]; if (!e) throw new StudioError('E_SCHEMA', `nothing at /${tokens.join('/')}`, { violation: 'path' });
    // a name that stands twice goes twice: the earlier one would be the value else
    if (parent.kind === 'object' && parent.members.filter((m) => m.key === key).length > 1) return edit(without(at), { tokens, op });
    return without(at);
  }
  function without(at) {
    const e = inside[at]; if (inside.length === 1) return text.slice(0, parent.start + 1) + text.slice(parent.end - 1);
    // with the comma that goes with it: the one after it, or before it for the last
    return at < inside.length - 1 ? text.slice(0, e.start) + text.slice(inside[at + 1].start) : text.slice(0, inside[at - 1].end) + text.slice(e.end);
  }
  if (at >= 0 && inside[at]) { const n = inside[at].node; return text.slice(0, n.start) + written(value, n, text) + text.slice(n.end); }
  // appended to an array, or a new member: after the last one, separated as the last two are
  const last = inside.at(-1); const name = parent.kind === 'object' ? `${JSON.stringify(key)}: ` : '';
  if (!last) return `${text.slice(0, parent.start + 1)}${name}${written(value, null, text)}${text.slice(parent.end - 1)}`;
  const sep = inside.length > 1 ? text.slice(inside.at(-2).end, last.start) : text.slice(parent.start, last.start).includes('\n') ? `,${text.slice(parent.start + 1, last.start)}` : ', ';
  return `${text.slice(0, last.end)}${/^\s*,\s*$/.test(sep) ? sep : ', '}${name}${written(value, last.node, text)}${text.slice(last.end)}`;
}

/** Every number of the document whose text is a whole one: a set of JSON pointers is too large, so a predicate on a node. */
export const isWhole = (n) => n?.kind === 'number' && !/[.eE]/.test(n.text);
