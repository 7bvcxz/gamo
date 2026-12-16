// QA, fixture and dev bridges in a release candidate (Step 26 review F2, architecture/RELEASE.md §1.2).
//
// A game ships ways for something outside it to drive or inspect it: Corn's `?qa=fixture` (gated by `DEV_BRIDGE` in
// Defs.gd), Popcorn's and Windup's `?dev=1`, Momonium's `window.MOMONIUM_E2E`, Motorio's debug keys. This module finds
// every such *opener* in the scripts that ship (the export source, export-excluded files and nested projects left out)
// and says how each is gated:
//   environment   an OS environment variable: a browser sets none, so it is inert on the Web
//   page-script   a window global the game reads at start: only script on the page opens it, no address does
//   debug-build   behind OS.is_debug_build() / has_feature("debug"|"editor"): off in an --export-release build
//   const         behind a bool constant of the game: `live` when it is true in this build, `off` when false
//   ungated       an address flag or an input action with none of the above: anyone with a link or a key opens it
// A candidate fails when an opener is `live` or `ungated`, unless Studio's declaration table names it a read-only view
// AND the game's own source still says so (a stale declaration is not applied), and when a constant the game itself
// says "must be false in any release" is true. The analysis is textual (GDScript is not executed); its limits are in
// RELEASE.md §1.2 — it fails closed: an address flag whose every use is not guarded is ungated.
import fs from 'node:fs';
import path from 'node:path';

const WORD = 'dev|qa|e2e|fixture|test|cheat|debug';
/** A string literal that names an address/command-line flag: "dev", "--dev", "qa=fixture", "debug=". */
const FLAG_LITERAL = new RegExp(`^(?:\\?|--)?(?:${WORD})(?:=[A-Za-z0-9_-]*)?$`, 'i');
/** A window global that switches a bridge on: POPCORN_E2E, MOMONIUM_E2E_ISLAND, __qc_dev. */
const FLAG_GLOBAL = new RegExp(`(?:^|_)(?:${WORD})(?:_|$)`, 'i');
/** Reading the page's address (the query string, the whole URL, the navigation entry, the shared runner's copy). */
export const ADDRESS = /location\.(?:search|href|hash)|URLSearchParams|getEntriesByType\(\s*['"]navigation|document\.URL|RUNNER_PARAMS/;
const ACTION = new RegExp(`^(?:${WORD})_`, 'i');
const DEBUG_GUARD = /OS\.is_debug_build\(\s*\)|OS\.has_feature\(\s*"(?:debug|editor|template_debug)"\s*\)/;
const RELEASE_RULE = /must be (false|true) in (?:any|a|every) release/i;

/**
 * Studio's declarations: openers a game's own source says are read-only views (they inspect, they change nothing). A
 * declaration applies only while `says` is still found in `file` of the scanned tree; otherwise it is stale and the
 * opener is judged like any other.
 */
export const DECLARED = Object.freeze({
  'quadrillion-corn': {
    'url:debug': { role: 'view', file: 'scripts/Debug.gd', says: 'READ-ONLY: it observes',
      why: 'Corn\'s ?debug= opens its debug window, read-only by the game\'s own rule (scripts/Debug.gd: "READ-ONLY: it observes Sim, the views and the HUD and writes none of them"); the fixture bridge cannot be opened from it (scripts/Defs.gd, FIXTURE_FLAG)' },
  },
});

/** Strip a GDScript comment (a `#` outside a string) from one line. */
function code(line) {
  let q = null;
  for (let i = 0; i < line.length; i++) {
    const c = line[i];
    if (q) { if (c === '\\') i++; else if (c === q) q = null; }
    else if (c === '"' || c === '\'') q = c;
    else if (c === '#') return line.slice(0, i);
  }
  return line;
}
const key = (s) => s.replace(/^(\?|--)/, '').replace(/=$/, '').toLowerCase();
/**
 * The flags a line *reads*: a flag literal where a parser or a lookup uses it — `"qa=fixture"`, `"--dev"`, `.get("dev")`,
 * `route["dev"]`, `_flag_value("debug")`, a `match` arm `"dev":` — and, in JavaScript the line evaluates,
 * `.get('dev')` / `.has('dev')`. A dictionary entry (`"fixture": fixture_mode`) or an argument (`save_now("dev")`) is not.
 */
export function flagsRead(l, raw = l) {
  const keys = new Set();
  for (const m of l.matchAll(/&?"((?:[^"\\]|\\.)*)"/g)) {
    const s = m[1]; if (!FLAG_LITERAL.test(s)) continue;
    const before = l.slice(0, m.index); const after = l.slice(m.index + m[0].length);
    if (/^(\?|--)|=/.test(s) || /\.(?:get|has|contains|begins_with|find|erase)\(\s*$/.test(before) || (/\[\s*$/.test(before) && /^\s*\]/.test(after))
      || /\b[A-Za-z_]*(?:flag|param|query|arg|opt)[A-Za-z_]*\(\s*$/i.test(before)
      || (/^\s*(?:&?"[^"]*"\s*,\s*)*$/.test(before) && /^\s*(?:,\s*&?"[^"]*"\s*)*:\s*$/.test(after))) keys.add(key(s));
  }
  for (const m of raw.matchAll(/\.(?:get|has)\(\s*'([^']*)'\s*\)/g)) if (FLAG_LITERAL.test(m[1])) keys.add(key(m[1]));
  return keys;
}
const indent = (l) => /^[\t ]*/.exec(l)[0].replace(/ {4}/g, '\t').length;
const literals = (l) => [...l.matchAll(/&?"((?:[^"\\]|\\.)*)"/g)].map((m) => m[1]);

/** The .gd files that ship from `root`: no dot folders, no `.gdignore` folder, no nested project, no excluded file. */
function scripts(root, excluded) {
  const out = [];
  const walk = (rel) => {
    const dir = path.join(root, rel);
    if (rel && (fs.existsSync(path.join(dir, 'project.godot')) || fs.existsSync(path.join(dir, '.gdignore')))) return;
    for (const e of fs.readdirSync(dir, { withFileTypes: true }).sort((a, b) => a.name.localeCompare(b.name))) {
      const r = rel ? `${rel}/${e.name}` : e.name;
      if (e.isDirectory()) { if (!e.name.startsWith('.')) walk(r); } else if (e.isFile() && e.name.endsWith('.gd') && !excluded?.(r)) out.push(r);
    }
  };
  if (fs.existsSync(root)) walk('');
  return out;
}

/** Input actions named like a debug/dev/cheat key in project.godot's [input] section. */
function inputActions(root) {
  const f = path.join(root, 'project.godot'); if (!fs.existsSync(f)) return [];
  const out = []; let inInput = false;
  fs.readFileSync(f, 'utf8').split('\n').forEach((l, i) => {
    if (/^\[/.test(l)) inInput = /^\[input\]/.test(l);
    else if (inInput) { const m = /^([A-Za-z0-9_]+)=/.exec(l); if (m && ACTION.test(m[1])) out.push({ name: m[1], where: `project.godot:${i + 1}` }); }
  });
  return out;
}

/** The conditions a line runs under: the line itself, the `if`/`elif`/`while`/`match` headers that enclose it, and the
 *  early returns (`if not X: return`) above it in its function. */
function guardText(lines, i) {
  const parts = [code(lines[i])]; let min = indent(lines[i]); let fnIndent = null;
  for (let j = i - 1; j >= 0; j--) {
    const raw = lines[j]; const t = code(raw).trim(); if (!t) continue;
    const d = indent(raw);
    if (/^(static\s+)?func\s/.test(t)) { fnIndent = d; break; }
    if (d < min && /^(if|elif|while|match)\b/.test(t)) { parts.push(t); min = d; }
  }
  if (fnIndent !== null) {
    for (let j = i - 1; j >= 0; j--) {
      const t = code(lines[j]).trim(); if (/^(static\s+)?func\s/.test(t)) break;
      if (indent(lines[j]) !== fnIndent + 1) continue;
      const m = /^if\s+(.+):\s*(return\b.*)?$/.exec(t);
      if (m && (m[2] || /^\s*return\b/.test(code(lines[j + 1] ?? '')))) parts.push(m[1]);
    }
  }
  return parts.join(' ');
}

/**
 * Scan a tree that ships (a session copy, or a game folder with `excluded` its export filter).
 * opts.project: the project id (Studio's declarations); opts.shell: exported HTML/JS text of the page (its shell).
 */
export function scanBridges(root, { project = null, excluded = null, shell = '' } = {}) {
  const files = scripts(root, excluded); const text = new Map(files.map((f) => [f, fs.readFileSync(path.join(root, f), 'utf8').split('\n')]));
  // constants: bool ones gate, string ones may hold a flag ("qa=fixture"); the game's own release rules on them
  const consts = new Map(); const rules = [];
  for (const [f, lines] of text) lines.forEach((l, i) => {
    const m = /^\s*(?:static\s+)?const\s+([A-Z][A-Z0-9_]*)\s*(?::\s*[A-Za-z]+\s*)?:?=\s*(true|false|"(?:[^"\\]|\\.)*")\s*(?:#.*)?$/.exec(l); if (!m) return;
    const value = m[2] === 'true' ? true : m[2] === 'false' ? false : m[2].slice(1, -1);
    let doc = ''; for (let j = i - 1; j >= 0 && /^\s*##/.test(lines[j]); j--) doc = `${lines[j].replace(/^\s*##\s?/, '')} ${doc}`;
    consts.set(m[1], { name: m[1], value, where: `${f}:${i + 1}` });
    const r = RELEASE_RULE.exec(doc);
    if (r && typeof value === 'boolean') { const required = r[1].toLowerCase() === 'true'; rules.push({ const: m[1], where: `${f}:${i + 1}`, says: r[0], required, actual: value, ok: value === required }); }
  });
  const guardsOf = (g) => {
    const out = [];
    for (const m of g.matchAll(/\b(?:[A-Z][A-Za-z0-9_]*\.)?([A-Z][A-Z0-9_]{2,})\b/g)) { const c = consts.get(m[1]); if (c && typeof c.value === 'boolean' && !out.some((x) => x.name === c.name)) out.push({ kind: 'const', name: c.name, value: c.value, where: c.where }); }
    if (DEBUG_GUARD.test(g)) out.push({ kind: 'debug-build' });
    return out;
  };
  // what the scripts read: the address, window globals, the environment
  const address = []; const globals = new Map(); const env = new Map(); const fromAddress = new Set();
  const flagConsts = [...consts.values()].filter((c) => typeof c.value === 'string' && FLAG_LITERAL.test(c.value));
  const flagUses = new Map();   // flag key -> [{where, guards}]
  for (const [f, lines] of text) lines.forEach((raw, i) => {
    const l = code(raw); const where = `${f}:${i + 1}`;
    if (ADDRESS.test(raw)) address.push(where);
    for (const m of raw.matchAll(/window\.([A-Za-z_][A-Za-z0-9_]*)/g)) if (FLAG_GLOBAL.test(m[1])) {
      if (!globals.has(m[1])) globals.set(m[1], []); globals.get(m[1]).push(where);
      if (ADDRESS.test(raw) && new RegExp(`window\\.${m[1]}\\s*=[^=]`).test(raw)) fromAddress.add(m[1]);
    }
    for (const m of l.matchAll(/OS\.(?:get|has)_environment\(\s*"([A-Za-z0-9_]+)"\s*\)/g)) { if (!env.has(m[1])) env.set(m[1], []); env.get(m[1]).push(where); }
    if (/^\s*(?:static\s+)?const\s/.test(l)) return;   // a flag's declaration is not a use of it
    const keys = flagsRead(l, raw);
    for (const c of flagConsts) if (new RegExp(`\\b${c.name}\\b`).test(l)) keys.add(key(c.value));
    for (const k of keys) { if (!flagUses.has(k)) flagUses.set(k, []); flagUses.get(k).push({ where, guards: guardsOf(guardText(lines, i)) }); }
  });
  // the page's own shell may set a bridge's global from the address
  if (shell && ADDRESS.test(shell)) for (const m of shell.matchAll(/window\.([A-Za-z_][A-Za-z0-9_]*)\s*=[^=]/g)) if (FLAG_GLOBAL.test(m[1])) fromAddress.add(m[1]);

  const openers = [];
  const judge = (uses) => {
    if (uses.some((u) => !u.guards.length)) return { state: 'ungated', gate: null };
    const all = uses.flatMap((u) => u.guards); const consts_ = all.filter((g) => g.kind === 'const');
    const live = consts_.find((g) => g.value === true);
    if (live && !all.some((g) => g.kind === 'debug-build')) return { state: 'live', gate: live };
    if (all.some((g) => g.kind === 'debug-build')) return { state: 'gated', gate: { kind: 'debug-build' } };
    return { state: 'off', gate: consts_[0] };
  };
  for (const [k, uses] of [...flagUses].sort()) {
    if (!address.length) openers.push({ id: `url:${k}`, kind: 'url', name: k, state: 'gated', gate: { kind: 'no-address', why: 'no script reads the page\'s address: the flag is a command-line option off the Web' }, where: uses.map((u) => u.where) });
    else openers.push({ id: `url:${k}`, kind: 'url', name: k, ...judge(uses), where: uses.map((u) => u.where) });
  }
  for (const [g, where] of [...globals].sort()) {
    openers.push(fromAddress.has(g) ? { id: `page:${g}`, kind: 'page-script', name: g, state: 'ungated', gate: null, why: `window.${g} is set from the page's address`, where }
      : { id: `page:${g}`, kind: 'page-script', name: g, state: 'gated', gate: { kind: 'page-script', why: 'only script on the page sets it before the engine reads it; no address does' }, where });
  }
  for (const [e, where] of [...env].sort()) openers.push({ id: `env:${e}`, kind: 'environment', name: e, state: 'gated', gate: { kind: 'environment', why: 'a browser sets no environment variable' }, where });
  for (const a of inputActions(root)) {
    const uses = []; for (const [f, lines] of text) lines.forEach((raw, i) => { if (literals(code(raw)).includes(a.name)) uses.push({ where: `${f}:${i + 1}`, guards: guardsOf(guardText(lines, i)) }); });
    openers.push(uses.length ? { id: `input:${a.name}`, kind: 'input', name: a.name, ...judge(uses), why: 'an input action any player can press', where: [a.where, ...uses.map((u) => u.where)] }
      : { id: `input:${a.name}`, kind: 'input', name: a.name, state: 'gated', gate: { kind: 'unused', why: 'declared, read by no script that ships' }, where: [a.where] });
  }
  // Studio's declarations, applied only while the game's own source still says what they rely on
  const decl = DECLARED[project] ?? {}; const stale = [];
  for (const o of openers) {
    const d = decl[o.id]; o.role = 'bridge';
    if (!d) continue;
    const f = path.join(root, d.file); const holds = fs.existsSync(f) && fs.readFileSync(f, 'utf8').includes(d.says);
    if (holds) { o.role = d.role; o.declared = { why: d.why, file: d.file }; } else stale.push({ opener: o.id, file: d.file, says: d.says });
  }
  const failing = openers.filter((o) => o.role === 'bridge' && (o.state === 'live' || o.state === 'ungated'));
  const broken = rules.filter((r) => !r.ok);
  const ok = !failing.length && !broken.length;
  const summary = ok ? (openers.length ? `${openers.length} opener(s), every one gated or a declared view` : 'none')
    : [...failing.map((o) => `${o.id} ${o.state}${o.gate?.kind === 'const' ? ` (${o.gate.name} = ${o.gate.value}, ${o.gate.where})` : ''} at ${o.where[0]}`), ...broken.map((r) => `${r.const} = ${r.actual} (${r.where}), and the game says it "${r.says}"`)].join('; ');
  return { ok, summary, openers, rules, address_reads: address, stale_declarations: stale, scanned: files.length };
}
