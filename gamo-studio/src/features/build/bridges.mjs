// QA, fixture and dev bridges in a release candidate (Step 26 review F2, re-review N1; architecture/RELEASE.md §1.2).
//
// A game ships ways for something outside it to drive or inspect it: Corn's `?qa=fixture` (gated by `DEV_BRIDGE` in
// Defs.gd), Popcorn's and Windup's `?dev=1`, Momonium's `window.MOMONIUM_E2E`, Motorio's debug keys. This module finds
// every such *opener* in what ships (the scripts of the export source — export-excluded files, nested projects and
// .gdignore folders left out — and the exported page) and says how each is gated:
//   environment   an OS environment variable: a browser sets none, so it is inert on the Web
//   page-script   a window global the game reads at start: only script on the page opens it, no address does
//   debug-build   behind OS.is_debug_build() / has_feature("debug"|"editor"|"template_debug"): off in --export-release
//   const         behind a bool constant of the game: `live` when it holds in this build, `off` when it does not
//   ungated       a flag or an input action with no gate the scan can prove
//   unknown       a read of the page's outside inputs (its address, referrer, window name, messages) whose consequences
//                 the scan cannot enumerate: what is read from it could open anything
// It FAILS CLOSED (re-review N1): a gate counts only where the scan can prove the read cannot run without it — the
// constant is a conjunct of a condition that encloses the read (an `if`, `elif`, `while`, the true arm of a ternary, an
// `and` before the read), or the negation of an `else`/`elif` chain's single literals, or of an early return's condition;
// never through `or`, never with the constant's polarity assumed; a constant is resolved in the file its qualifier
// names (preload alias, class_name, autoload; a bare name in the file and its parents), and an ambiguous one gates
// nothing. A candidate fails on any `live`, `ungated` or `unknown` opener, unless Studio's declaration table (DECLARED)
// covers it — and a declaration holds only while the game's code still says what it relies on (`says`) and every line
// that touches what it covers is exactly the lines it was reviewed with (`pin`). Limits that cannot be decided from the
// text all block: an address read is an opener by itself (a flag name held in a variable, built at run time or outside
// the flag words is never enumerated); a page script that reads the address is an opener by itself.
import fs from 'node:fs';
import path from 'node:path';

const WORD = 'dev|qa|e2e|fixture|test|cheat|debug';
/** A string literal that names an address/command-line flag: "dev", "--dev", "&dev=1", "qa=fixture", "debug=", "cheats=1". */
const FLAG_LITERAL = new RegExp(`^[?&]?(?:--)?(?:${WORD})s?(?:=[A-Za-z0-9_-]*)?$`, 'i');
/** A window global that switches a bridge on: POPCORN_E2E, MOMONIUM_E2E_ISLAND, __qc_dev. */
const FLAG_GLOBAL = new RegExp(`(?:^|_)(?:${WORD})(?:_|$)`, 'i');
/** JavaScript that reads the page's outside inputs: its address (search, href, hash, the URL, the navigation entry, the
 *  shared runner's copy), its referrer, its window name, or messages from other documents. `location.reload()`,
 *  `.replace()`, `.assign()` and `.pathname` navigate or name the page; they read nothing a link can set. */
export const ADDRESS = /(?:^|[^A-Za-z0-9_$])location(?=\s*[.)\],;]|\s*$)(?!\s*\.\s*(?:reload|replace|assign|pathname)\b)|URLSearchParams|getEntriesByType\(\s*['"]navigation|\bdocument\s*\.\s*(?:URL|documentURI|baseURI|referrer)\b|RUNNER_PARAMS|\bwindow\s*\.\s*name\b|(?:^|[^.\w$])(?:window\s*\.\s*)?(?:addEventListener\(\s*['"]message(?:error)?['"]|onmessage\s*=)/;
const ACTION = new RegExp(`^(?:${WORD})_`, 'i');
const DEBUG_CALL = /^OS\s*\.\s*(?:is_debug_build\(\s*\)|has_feature\(\s*["'](?:debug|editor|template_debug)["']\s*\))$/;
const RELEASE_RULE = /must be (false|true) in (?:any|a|every) release/i;
const BUILTIN_GLOBALS = new Set(['window', 'document', 'location', 'navigator', 'console', 'performance', 'history', 'screen', 'localStorage', 'sessionStorage', 'matchMedia', 'open', 'name', 'Object', 'JSON', 'Math', 'Date', 'URL', 'Blob', 'fetch', 'setTimeout', 'clearTimeout', 'setInterval', 'clearInterval', 'requestAnimationFrame', 'addEventListener', 'removeEventListener', 'dispatchEvent', 'devicePixelRatio', 'innerWidth', 'innerHeight', 'outerWidth', 'outerHeight', 'getComputedStyle', 'crypto', 'indexedDB', 'caches', 'origin', 'top', 'parent', 'self', 'frames', 'opener', 'focus', 'blur', 'close', 'print', 'alert', 'confirm', 'prompt', 'scrollTo', 'visualViewport', 'AudioContext', 'webkitAudioContext', 'godotAudioContext', 'GodotAudio', 'Engine']);

/**
 * Studio's declarations, each reviewed against the game's code: an opener the scan cannot prove gated that the game's
 * own source explains. A declaration covers an opener only when every place the opener is found at is one of its
 * `sites` (the exact code line), its `says` is still in `file` (or in the page), and every line that mentions one of its
 * `pin.mentions` (in the shipped scripts, or in the page) is exactly one of `pin.lines` — a new or changed line makes the
 * declaration stale, and a stale declaration is not applied. Roles: `view` (inspects, changes nothing), `enumerated` (an
 * address read whose every consequence is an opener judged on its own), `feature` (a parameter of the public game).
 */
export const DECLARED = Object.freeze({
  'quadrillion-corn': [
    { covers: 'address', role: 'enumerated',
      sites: ['return str(JavaScriptBridge.eval("(function(){ const n = performance.getEntriesByType(\'navigation\')[0]; return (n && n.name) || location.href; })()", true))'],
      says: { file: 'scripts/Main.gd', text: '## The address the page was opened with.' },
      pin: { mentions: ['_read_url_flags', '_url_flags', '_flag_value'], lines: [
        'var _url_flags: String = ""',
        '_url_flags = _read_url_flags()',
        'fixture_mode = Defs.DEV_BRIDGE and (_url_flags.contains(Defs.FIXTURE_FLAG) or OS.has_environment("QC_FIXTURE"))',
        'var dflag: String = _flag_value("debug")',
        'func _read_url_flags() -> String:',
        'func _flag_value(key: String) -> String:',
        'var q: String = _url_flags',
      ] },
      why: 'Corn reads its address once, in _read_url_flags, into _url_flags; only the fixture switch (?qa=fixture, behind DEV_BRIDGE) and _flag_value read it, and _flag_value is called for "debug" alone — each of those is an opener judged on its own' },
    { covers: 'url:debug', role: 'view',
      sites: ['var dflag: String = _flag_value("debug")'],
      says: { file: 'scripts/Debug.gd', text: 'READ-ONLY: it observes' },
      pin: { mentions: ['dflag', '_flag_value'], lines: [
        'var dflag: String = _flag_value("debug")',
        'dbg.setup(self, dflag != "", dflag == "1")',
        'func _flag_value(key: String) -> String:',
      ] },
      why: 'Corn\'s ?debug= opens its debug window, read-only by the game\'s own rule (scripts/Debug.gd: "READ-ONLY: it observes Sim, the views and the HUD and writes none of them"); the fixture bridge cannot be opened from it (scripts/Defs.gd, FIXTURE_FLAG)' },
  ],
  momonium: [
    { covers: 'address', role: 'feature',
      sites: ['var asked := String(JavaScriptBridge.eval("(typeof RUNNER_PARAMS !== \'undefined\' && RUNNER_PARAMS.get(\'demo\')) || \'\'", true))'],
      says: { file: 'src/app/main.gd', text: 'The address can open a labelled demo at once' },
      pin: { mentions: ['RUNNER_PARAMS', 'asked'], lines: [
        'var asked := String(JavaScriptBridge.eval("(typeof RUNNER_PARAMS !== \'undefined\' && RUNNER_PARAMS.get(\'demo\')) || \'\'", true))',
        'var kind := DemoWorld.kind_from(asked)',
      ] },
      why: 'Momonium\'s ?demo=large|full opens a labelled demo island that is never saved (the launch page links it); the read names the one parameter, and DemoWorld.kind_from maps it to a known demo or nothing' },
    { covers: 'page-address', role: 'feature',
      sites: ['const t0 = Number(new URLSearchParams(location.search).get(\'t0\')) || 0;'],
      says: { page: true, text: 'the index passes its start, `t0`' },
      pin: { page: true, mentions: ['t0', 'fromPage'], lines: [
        'const t0 = Number(new URLSearchParams(location.search).get(\'t0\')) || 0;',
        'const fromPage = t0 > 0 && t0 <= performance.timeOrigin && performance.timeOrigin - t0 < 120000 ? performance.timeOrigin - t0 : 0;',
        'const now = function () { return fromPage + performance.now(); };',
        'timings: { phases: [], total_ms: -1, from_first_page: fromPage > 0 },',
        'monotonic clock from the first page (the index passes its start, `t0`). */',
      ] },
      why: 'Momonium\'s shell (web/shell.html) reads ?t0= — when the first page started — to time its loading splash; the value only feeds the splash\'s clock' },
  ],
});

// ---------------------------------------------------------------------------------------------------------------------
// GDScript text: each line's code (comment removed), its string literals, and whether it starts inside a """ string.
function lex(lines) {
  const out = []; let triple = null;
  for (const line of lines) {
    let code = ''; let bare = ''; const strs = []; let i = 0; const inString = !!triple; let cur = triple ? '' : null;
    while (i < line.length) {
      if (triple) {
        const e = line.indexOf(triple, i);
        if (e < 0) { cur += line.slice(i); code += line.slice(i); i = line.length; break; }
        cur += line.slice(i, e); code += line.slice(i, e + 3); strs.push(cur); cur = null; i = e + 3; triple = null; continue;
      }
      const c = line[i];
      if (c === '#') break;
      if (line.startsWith('"""', i) || line.startsWith('\'\'\'', i)) { triple = line.slice(i, i + 3); code += triple; bare += '""'; i += 3; cur = ''; continue; }
      if (c === '"' || c === '\'') {
        let j = i + 1; let s = '';
        while (j < line.length && line[j] !== c) { if (line[j] === '\\') { s += line.slice(j, j + 2); j += 2; } else s += line[j++]; }
        strs.push(s); code += line.slice(i, j + 1); bare += `${c}${c}`; i = j + 1; continue;
      }
      code += c; bare += c; i++;
    }
    if (triple && cur !== null) strs.push(cur);
    out.push({ raw: line, code, bare, strs, inString });
  }
  return out;
}
const indentOf = (l) => /^[\t ]*/.exec(l)[0].replace(/ {4}/g, '\t').length;

/** Top-level operators of an expression (outside brackets and strings): and, or, not, if, else (`&&`, `||`, `!`). */
function tokens(s) {
  const out = []; let depth = 0; let q = null;
  for (let i = 0; i < s.length; i++) {
    const c = s[i];
    if (q) { if (c === '\\') i++; else if (c === q) q = null; continue; }
    if (c === '"' || c === '\'') { q = c; continue; }
    if ('([{'.includes(c)) { depth++; continue; }
    if (')]}'.includes(c)) { depth--; continue; }
    if (depth) continue;
    if (s.startsWith('&&', i) || s.startsWith('||', i)) { out.push({ i, tok: c === '&' ? 'and' : 'or', len: 2 }); i++; continue; }
    if (i > 0 && /[A-Za-z0-9_.]/.test(s[i - 1])) continue;
    const m = /^(and|or|if|else)(?![A-Za-z0-9_])/.exec(s.slice(i, i + 5));
    if (m) { out.push({ i, tok: m[1], len: m[1].length }); i += m[1].length - 1; }
  }
  return out;
}
/** Index of the bracket closing the one at `i`, or -1. */
function closing(s, i) {
  let depth = 0; let q = null;
  for (let k = i; k < s.length; k++) {
    const c = s[k];
    if (q) { if (c === '\\') k++; else if (c === q) q = null; continue; }
    if (c === '"' || c === '\'') { q = c; continue; }
    if ('([{'.includes(c)) depth++; else if (')]}'.includes(c) && --depth === 0) return k;
  }
  return -1;
}
/** `s` without the brackets around all of it, and where its text starts in `s`. */
function unwrap(s) {
  let start = 0; let t = s;
  for (;;) { const lead = t.length - t.trimStart().length; const u = t.trim(); if (u.startsWith('(') && closing(u, 0) === u.length - 1) { start += lead + 1; t = u.slice(1, -1); } else return { t, start }; }
}
function ternary(s) {
  const t = tokens(s); const a = t.find((x) => x.tok === 'if'); if (!a) return null;
  const b = t.find((x) => x.tok === 'else' && x.i > a.i); if (!b) return null;
  return { then: [0, a.i], cond: [a.i + 2, b.i], other: [b.i + 4, s.length] };
}
/** Split at the top-level operator `op` ('and' or 'or'): [{text, start}]. */
function split(s, op) {
  const parts = []; let from = 0;
  for (const x of tokens(s).filter((y) => y.tok === op)) { parts.push({ text: s.slice(from, x.i), start: from }); from = x.i + x.len; }
  parts.push({ text: s.slice(from), start: from }); return parts;
}

// ---------------------------------------------------------------------------------------------------------------------
// Constants and how a name resolves: preload aliases, class_name, autoloads, and a class's parents.
function symbols(root, lexed) {
  const consts = new Map(); const classOf = new Map(); const aliases = new Map(); const parent = new Map(); const autoload = new Map(); const rules = [];
  const res = (p) => p.replace(/^res:\/\//, '');
  for (const [f, L] of lexed) {
    const mine = new Map(); const al = new Map();
    L.forEach((l, i) => {
      if (l.inString) return; const code = l.code;
      const cn = /^\s*class_name\s+([A-Za-z_][A-Za-z0-9_]*)(?:\s+extends\s+(?:"res:\/\/([^"]+)"|([A-Za-z_][A-Za-z0-9_]*)))?/.exec(code);
      if (cn) { classOf.set(cn[1], f); if (cn[2] || cn[3]) parent.set(f, cn[2] ? { file: res(cn[2]) } : { cls: cn[3] }); }
      const ex = /^extends\s+(?:"res:\/\/([^"]+)"|([A-Za-z_][A-Za-z0-9_]*))/.exec(code); if (ex) parent.set(f, ex[1] ? { file: res(ex[1]) } : { cls: ex[2] });
      const m = /^\s*(?:static\s+)?const\s+([A-Za-z_][A-Za-z0-9_]*)\s*(?::\s*[A-Za-z_][A-Za-z0-9_]*\s*)?:?=\s*(.+?)\s*$/.exec(code); if (!m || indentOf(code) !== 0) return;
      const v = m[2]; const pre = /^(?:preload|load)\(\s*"(res:\/\/[^"]+\.gd)"\s*\)$/.exec(v);
      if (pre) { al.set(m[1], res(pre[1])); return; }
      const value = v === 'true' ? true : v === 'false' ? false : /^"(?:[^"\\]|\\.)*"$/.test(v) ? v.slice(1, -1) : undefined; if (value === undefined) return;
      let doc = ''; for (let j = i - 1; j >= 0 && /^\s*##/.test(L[j].raw); j--) doc = `${L[j].raw.replace(/^\s*##\s?/, '')} ${doc}`;
      mine.set(m[1], { name: m[1], value, where: `${f}:${i + 1}` });
      const r = RELEASE_RULE.exec(doc);
      if (r && typeof value === 'boolean') { const required = r[1].toLowerCase() === 'true'; rules.push({ const: m[1], where: `${f}:${i + 1}`, says: r[0], required, actual: value, ok: value === required }); }
    });
    consts.set(f, mine); aliases.set(f, al);
  }
  const pg = path.join(root, 'project.godot');
  if (fs.existsSync(pg)) { let inA = false; for (const l of fs.readFileSync(pg, 'utf8').split('\n')) { if (/^\[/.test(l)) inA = /^\[autoload\]/.test(l); else if (inA) { const m = /^([A-Za-z_][A-Za-z0-9_]*)="\*?res:\/\/([^"]+)"/.exec(l); if (m) autoload.set(m[1], m[2]); } } }
  const fileOf = (from, q) => aliases.get(from)?.get(q) ?? classOf.get(q) ?? autoload.get(q) ?? null;
  const inClass = (f, name, seen = new Set()) => {
    if (!f || seen.has(f)) return null; seen.add(f);
    const c = consts.get(f)?.get(name); if (c) return c;
    const p = parent.get(f); return p ? inClass(p.file ?? classOf.get(p.cls) ?? null, name, seen) : null;
  };
  /** A constant reference `Q.NAME` or `NAME` in `file`: {const} or {unresolved: why}. */
  const resolve = (file, q, name) => {
    if (q) {
      const target = fileOf(file, q);
      if (target) return inClass(target, name) ?? { unresolved: `${q}.${name}: ${target} has no constant ${name}` };
      const all = [...consts.values()].map((m) => m.get(name)).filter(Boolean);
      if (all.length && all.every((c) => c.value === all[0].value)) return all[0];
      return { unresolved: all.length ? `${q}.${name}: ${q} names no script the scan knows, and ${all.length} definitions disagree (${all.map((c) => `${c.where} = ${c.value}`).join(', ')})` : `${q}.${name}: no such constant` };
    }
    return inClass(file, name) ?? { unresolved: `${name}: not a constant of ${file} or its parents` };
  };
  return { consts, rules, resolve };
}

// ---------------------------------------------------------------------------------------------------------------------
// Guards: what must hold for a read to run. Each is {kind: const, name, value, positive, where} or {kind: debug-build,
// positive}; a literal the scan cannot resolve is {kind: unresolved, why} and gates nothing.
function guardScan(sym) {
  const literal = (text, file) => {
    let { t } = unwrap(text); let positive = true;
    for (;;) { const m = /^\s*(?:not\b|!)\s*([\s\S]*)$/.exec(t); if (!m) break; positive = !positive; t = unwrap(m[1]).t; }
    t = t.trim();
    if (DEBUG_CALL.test(t)) return { kind: 'debug-build', positive, text: text.trim() };
    const c = /^(?:([A-Za-z_][A-Za-z0-9_]*)\s*\.\s*)?([A-Z][A-Z0-9_]+)$/.exec(t); if (!c) return null;
    const r = sym.resolve(file, c[1], c[2]);
    if (r.unresolved) return { kind: 'unresolved', why: r.unresolved };
    return typeof r.value === 'boolean' ? { kind: 'const', name: r.name, value: r.value, positive, where: r.where, text: text.trim() } : null;
  };
  /** What holds when `s` is true. */
  const conj = (s, file) => {
    if (ternary(s)) return [];
    const u = unwrap(s); if (u.t !== s) return conj(u.t, file);
    if (tokens(s).some((x) => x.tok === 'or')) return [];
    return split(s, 'and').flatMap((p) => { const l = literal(p.text, file); if (l) return [l]; const w = unwrap(p.text); return w.t !== p.text ? conj(w.t, file) : []; });
  };
  /** What holds when `s` is false: not (A or B) = not A and not B; not (A and B) proves nothing. */
  const neg = (s, file) => {
    if (ternary(s)) return [];
    const u = unwrap(s); if (u.t !== s) return neg(u.t, file);
    const ors = split(s, 'or');
    if (ors.length > 1) return ors.flatMap((p) => neg(p.text, file));
    if (tokens(s).some((x) => x.tok === 'and')) return [];
    const l = literal(s, file); return l ? [{ ...l, positive: !l.positive }] : [];
  };
  /** What holds when the sub-expression at `pos` of `s` is evaluated and counts. */
  const at = (s, pos, file) => {
    const t = ternary(s);
    if (t) {
      const cond = s.slice(...t.cond);
      if (pos < t.then[1]) return [...conj(cond, file), ...at(s.slice(0, t.then[1]), pos, file)];
      if (pos >= t.other[0]) return [...neg(cond, file), ...at(s.slice(t.other[0]), pos - t.other[0], file)];
      return at(cond, pos - t.cond[0], file);
    }
    if (tokens(s).some((x) => x.tok === 'or')) return [];
    const parts = split(s, 'and');
    if (parts.length === 1) { const u = unwrap(s); return u.t !== s && pos >= u.start && pos < u.start + u.t.length ? at(u.t, pos - u.start, file) : []; }
    return parts.flatMap((p) => { if (pos >= p.start && pos < p.start + p.text.length) return at(p.text, pos - p.start, file); const l = literal(p.text, file); if (l) return [l]; const w = unwrap(p.text); return w.t !== p.text ? conj(w.t, file) : []; });
  };
  /** `if C:`, `elif C:`, `while C:`, `else:` with an optional statement after the colon. */
  const header = (code) => {
    const m = /^(\s*)(if|elif|while)(?![A-Za-z0-9_])/.exec(code);
    if (m) { const colon = topColon(code, m[0].length); return colon < 0 ? null : { kw: m[2], cond: [m[0].length, colon], tail: colon + 1 }; }
    const e = /^(\s*)else\s*:/.exec(code); return e ? { kw: 'else', cond: null, tail: e[0].length } : null;
  };
  /** Where the value a statement computes starts: after `return`, `var x :=`, or a top-level assignment. */
  const valueStart = (code) => {
    const r = /^\s*return\b\s*/.exec(code); if (r) return r[0].length;
    const v = /^\s*(?:static\s+)?var\s+[A-Za-z_][A-Za-z0-9_]*\s*(?::\s*[^=]*?)?:?=(?!=)\s*/.exec(code); if (v) return v[0].length;
    const a = topAssign(code); return a >= 0 ? a : 0;
  };
  const statement = (code, pos, file) => { const s = valueStart(code); return pos >= s ? at(code.slice(s), pos - s, file) : []; };
  /** The negations of the `if`/`elif` conditions before the `elif`/`else` at line j. */
  const chain = (L, j, file) => {
    const d = indentOf(L[j].code); const g = [];
    for (let k = j - 1; k >= 0; k--) {
      if (L[k].inString || !L[k].code.trim()) continue; const e = indentOf(L[k].code); if (e > d) continue; if (e < d) break;
      const h = header(L[k].code); if (!h || h.kw === 'else' || h.kw === 'while') break;
      g.push(...neg(L[k].code.slice(...h.cond), file)); if (h.kw === 'if') break;
    }
    return g;
  };
  /** Everything that must hold for the read at (line i, column pos) to run. */
  return (L, i, pos, file) => {
    const g = []; const code = L[i].code; const h = header(code);
    if (h) {
      if (h.kw !== 'if' && h.kw !== 'while') g.push(...chain(L, i, file));
      if (h.cond && pos < h.cond[1]) g.push(...at(code.slice(...h.cond), pos - h.cond[0], file));
      else { if (h.cond) g.push(...conj(code.slice(...h.cond), file)); if (pos >= h.tail) g.push(...statement(code.slice(h.tail), pos - h.tail, file)); }
    } else {
      const arm = /^\s*(?:&?"(?:[^"\\]|\\.)*"\s*,\s*)*&?"(?:[^"\\]|\\.)*"\s*:/.exec(code);   // a match arm: its pattern is no guard
      if (arm) { if (pos >= arm[0].length) g.push(...statement(code.slice(arm[0].length), pos - arm[0].length, file)); } else g.push(...statement(code, pos, file));
    }
    let min = indentOf(code); let fn = null;
    for (let j = i - 1; j >= 0; j--) {
      if (L[j].inString || !L[j].code.trim()) continue; const d = indentOf(L[j].code); if (d >= min) continue; min = d;
      if (/^\s*(?:static\s+)?func\s/.test(L[j].code)) { fn = j; break; }
      const e = header(L[j].code); if (!e || L[j].code.slice(e.tail).trim()) continue;   // a block's header: its body is below
      if (e.kw === 'if' || e.kw === 'while') g.push(...conj(L[j].code.slice(...e.cond), file));
      else { if (e.cond) g.push(...conj(L[j].code.slice(...e.cond), file)); g.push(...chain(L, j, file)); }
    }
    if (fn !== null) {   // early returns at the top of the function, above the read: the read runs when they did not
      const top = indentOf(L[fn].code) + 1;
      for (let j = fn + 1; j < i; j++) {
        if (L[j].inString || indentOf(L[j].code) !== top) continue; const e = header(L[j].code); if (!e || e.kw !== 'if') continue;
        const tail = L[j].code.slice(e.tail).trim(); let next = ''; for (let k = j + 1; k < L.length && !next; k++) if (!L[k].inString) next = L[k].code.trim();
        if (tail ? /^return\b/.test(tail) : /^return\b/.test(next)) g.push(...neg(L[j].code.slice(...e.cond), file));
      }
    }
    return g;
  };
}
function topColon(s, from) {
  let depth = 0; let q = null;
  for (let i = from; i < s.length; i++) { const c = s[i]; if (q) { if (c === '\\') i++; else if (c === q) q = null; continue; } if (c === '"' || c === '\'') q = c; else if ('([{'.includes(c)) depth++; else if (')]}'.includes(c)) depth--; else if (c === ':' && !depth) return i; }
  return -1;
}
function topAssign(s) {
  let depth = 0; let q = null;
  for (let i = 0; i < s.length; i++) {
    const c = s[i]; if (q) { if (c === '\\') i++; else if (c === q) q = null; continue; }
    if (c === '"' || c === '\'') q = c; else if ('([{'.includes(c)) depth++; else if (')]}'.includes(c)) depth--;
    else if (c === '=' && !depth && s[i + 1] !== '=' && !'=!<>:'.includes(s[i - 1] ?? '')) return i + 1;
  }
  return -1;
}
/** A read under these guards: off/gated when one cannot hold in a release build, live when constants that hold gate it,
 *  ungated when nothing provable does. */
export function judgeUse(guards) {
  const real = guards.filter((g) => g.kind === 'const' || g.kind === 'debug-build');
  const closer = real.find((g) => g.kind === 'debug-build' && g.positive) ?? real.find((g) => g.kind === 'const' && g.value !== g.positive);
  if (closer) return { state: closer.kind === 'debug-build' ? 'gated' : 'off', gate: closer };
  const on = real.find((g) => g.kind === 'const'); return on ? { state: 'live', gate: on } : { state: 'ungated', gate: null };
}
const RANK = { ungated: 3, unknown: 3, live: 2, off: 0, gated: 0 };
function judge(uses) {
  const js = uses.map((u) => ({ ...judgeUse(u.guards), where: u.where }));
  return js.reduce((w, j) => (RANK[j.state] > RANK[w.state] ? j : w), js[0]);
}

const key = (s) => s.replace(/^[?&]/, '').replace(/^--/, '').replace(/=$/, '').toLowerCase();
/**
 * The flags a line *reads*, with where: a flag literal where a parser or a lookup uses it — `"qa=fixture"`, `"--dev"`,
 * `.get("dev")`, `route["dev"]`, `_flag_value("debug")`, a `match` arm `"dev":` — and, in JavaScript the line evaluates,
 * `.get('dev')` / `.has('dev')`. A dictionary entry (`"fixture": fixture_mode`) or an argument (`save_now("dev")`) is not.
 */
export function flagReads(l) {
  const out = [];
  for (const m of l.matchAll(/&?"((?:[^"\\]|\\.)*)"/g)) {
    const s = m[1]; if (!FLAG_LITERAL.test(s)) continue;
    const before = l.slice(0, m.index); const after = l.slice(m.index + m[0].length);
    if (/^[?&]|^--|=/.test(s) || /\.(?:get|has|contains|begins_with|find|erase)\(\s*$/.test(before) || (/\[\s*$/.test(before) && /^\s*\]/.test(after))
      || /\b[A-Za-z_]*(?:flag|param|query|arg|opt)[A-Za-z_]*\(\s*$/i.test(before)
      || (/^\s*(?:&?"[^"]*"\s*,\s*)*$/.test(before) && /^\s*(?:,\s*&?"[^"]*"\s*)*:\s*$/.test(after))) out.push({ key: key(s), index: m.index });
  }
  for (const m of l.matchAll(/\.(?:get|has)\(\s*'([^']*)'\s*\)/g)) if (FLAG_LITERAL.test(m[1])) out.push({ key: key(m[1]), index: m.index });
  return out;
}
/** Compatibility: the keys only. */
export const flagsRead = (l) => new Set(flagReads(l).map((r) => r.key));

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
/** The window globals a GDScript line reads or writes through JavaScriptBridge: `window.X` in JavaScript it evaluates,
 *  `get_interface("window").X`, `get_interface("X")`. */
function globalsOf(l) {
  const out = new Set();
  for (const s of l.strs) for (const m of s.matchAll(/\b(?:window|globalThis|self)\s*\.\s*([A-Za-z_$][A-Za-z0-9_$]*)/g)) out.add(m[1]);
  for (const m of l.code.matchAll(/get_interface\(\s*"window"\s*\)\s*\.\s*([A-Za-z_][A-Za-z0-9_]*)/g)) out.add(m[1]);
  for (const m of l.code.matchAll(/get_interface\(\s*"([A-Za-z_$][A-Za-z0-9_$]*)"\s*\)/g)) out.add(m[1]);
  for (const b of BUILTIN_GLOBALS) out.delete(b);
  return out;
}
/** Where a GDScript line reads an outside input of the page (column), or -1. */
function addressAt(l) {
  for (const s of l.strs) { const m = ADDRESS.exec(s); if (m) { const k = l.code.indexOf(s); return k >= 0 ? k : 0; } }
  const p = /\.\s*location\b/.exec(l.bare); return p ? p.index : -1;
}
const mentions = (text, m) => (/^[A-Za-z_$][A-Za-z0-9_$]*$/.test(m) ? new RegExp(`(?<![A-Za-z0-9_$])${m.replace(/\$/g, '\\$')}(?![A-Za-z0-9_$])`).test(text) : text.includes(m));
const sortEq = (a, b) => JSON.stringify([...a].sort()) === JSON.stringify([...b].sort());

/**
 * A page (the exported shell, or a deployed page) against the globals the game reads. role 'shell': the game's own
 * page — every line that reads an outside input is an opener (`page-address`, unknown: what it passes on cannot be
 * followed), a global the game reads that the page names is set by the page (`page:X`, ungated when the page reads its
 * address, live when it is a bridge's global set for every player), a computed write to the global object of a page that
 * reads its address is unknown, and a script loaded from elsewhere is unknown. role 'other': another page of the
 * deployed folder — naming a bridge's global, or a global the game reads while reading its own address, is ungated
 * (a page of the same site can set it on the game in a frame).
 */
export function scanPage(text, { name = 'index.html', role = 'shell', globals = [], bridgeGlobals = [], engine = /^(?:index\.js|(?:\.\.\/)?engine\/engine-[0-9a-f]{12}\.js)$/ } = {}) {
  const lines = String(text ?? '').split('\n'); const openers = []; const addr = [];
  lines.forEach((l, i) => { if (ADDRESS.test(l)) addr.push({ where: `${name}:${i + 1}`, line: l.trim() }); });
  const reads = addr.length > 0; const bridgeSet = new Set(bridgeGlobals);
  const esc = (g) => g.replace(/\$/g, '\\$');
  // a write of the global: window.X =, window["X"] =, globalThis.X =, self.X =, X: inside Object.assign/defineProperty of
  // the global object, Reflect.set(window, "X"), or a plain X = at the page's top level
  const writes = (g) => lines.map((l, i) => (new RegExp(`\\b(?:window|globalThis|self|top|parent)\\s*(?:\\.\\s*${esc(g)}\\b|\\[\\s*['"\`]${esc(g)}['"\`]\\s*\\])\\s*(?:[-+*/|&?]{0,2}=)(?!=)|(?:Object\\s*\\.\\s*(?:assign|defineProperty|defineProperties)|Reflect\\s*\\.\\s*(?:set|defineProperty))\\([^)]*\\b${esc(g)}\\b|(?:^|[;{}\\s])(?:var\\s+)?${esc(g)}\\s*=(?!=)`).test(l) ? `${name}:${i + 1}` : null)).filter(Boolean);
  for (const g of [...new Set([...globals, ...bridgeGlobals])].sort()) {
    const named = lines.map((l, i) => (mentions(l, g) ? `${name}:${i + 1}` : null)).filter(Boolean); if (!named.length) continue;
    const bridge = bridgeSet.has(g); const w = writes(g);
    if (role === 'shell' && reads && (bridge || w.length)) openers.push({ id: `page:${g}`, kind: 'page-script', name: g, state: 'ungated', gate: null, why: `the page reads its address and ${w.length ? 'sets' : 'names'} window.${g}`, where: w.length ? w : named });
    else if (role === 'shell' && bridge && w.length) openers.push({ id: `page:${g}`, kind: 'page-script', name: g, state: 'live', gate: null, why: `the shipped page itself sets window.${g}: it is on for every player`, where: w });
    else if (role === 'other' && bridge) openers.push({ id: `other-page:${name}:${g}`, kind: 'other-page', name: g, state: 'ungated', gate: null, why: `${name}, deployed beside the game, names window.${g}: a page of the same site can set it on the game in a frame`, where: named });
  }
  if (role === 'shell') {
    for (const a of addr) openers.push({ id: `page-address:${a.where}`, kind: 'page-address', name: a.where, state: 'unknown', gate: null, why: 'the page reads its address: what it passes to the game (globals, engine arguments, storage) cannot be followed', where: [a.where], sites: [a.line] });
    if (reads) lines.forEach((l, i) => { if (/\b(?:window|globalThis|self|top|parent|frames)\s*\[\s*(?!['"])|Object\s*\.\s*(?:assign|defineProperty|defineProperties)\(\s*(?:window|globalThis|self)\b|Reflect\s*\.\s*(?:set|defineProperty)\(\s*(?:window|globalThis|self)\b/.test(l)) openers.push({ id: `page-computed:${name}:${i + 1}`, kind: 'page-computed', name: `${name}:${i + 1}`, state: 'unknown', gate: null, why: 'a page that reads its address writes the global object by a computed name: any global could be set from the address', where: [`${name}:${i + 1}`] }); });
    for (const m of String(text ?? '').matchAll(/<script\b[^>]*\bsrc\s*=\s*["']([^"']+)["']/gi)) if (!engine.test(m[1])) openers.push({ id: `page-src:${m[1]}`, kind: 'page-src', name: m[1], state: 'unknown', gate: null, why: `the page loads ${m[1]}, which the scan cannot read`, where: [name] });
  }
  return { openers, address_reads: addr.map((a) => a.where) };
}

/** Apply Studio's declarations to the openers (in place); returns the stale ones. `page` is the page's text (or null:
 *  only the declarations about the scripts apply), `gdLines` the shipped scripts' code lines (or null: only the page's). */
function declare(openers, decls, { gdLines = null, page = null, root = null }) {
  const stale = []; const pageText = page === null ? null : String(page ?? ''); const pageLines = pageText === null ? null : pageText.split('\n').map((l) => l.trim()).filter(Boolean);
  const usable = decls.filter((d) => (d.pin.page ? pageLines !== null : gdLines !== null));
  const holds = usable.map((d) => {
    const says = d.says.page ? pageText.includes(d.says.text) : (() => { const f = path.join(root, d.says.file); return fs.existsSync(f) && fs.readFileSync(f, 'utf8').includes(d.says.text); })();
    const touched = (d.pin.page ? pageLines : gdLines).filter((l) => d.pin.mentions.some((m) => mentions(l, m)));
    const pinned = sortEq(touched, d.pin.lines);
    if (!says || !pinned) stale.push({ covers: d.covers, ...(says ? {} : { says: d.says }), ...(pinned ? {} : { added: touched.filter((l) => !d.pin.lines.includes(l)), missing: d.pin.lines.filter((l) => !touched.includes(l)) }) });
    return says && pinned;
  });
  for (const o of openers) {
    o.role = 'bridge';
    const k = usable.findIndex((d) => (d.covers === o.kind || d.covers === o.id) && (o.sites ?? []).length > 0 && o.sites.every((x) => d.sites.includes(x)));
    if (k < 0) continue;
    if (holds[k]) { o.role = usable[k].role; o.declared = { why: usable[k].why, ...(usable[k].says.file ? { file: usable[k].says.file } : { page: true }) }; } else o.stale_declaration = true;
  }
  return stale;
}
function verdict(openers, rules = []) {
  const failing = openers.filter((o) => o.role === 'bridge' && ['live', 'ungated', 'unknown'].includes(o.state));
  const broken = rules.filter((r) => !r.ok);
  const ok = !failing.length && !broken.length;
  const summary = ok ? (openers.length ? `${openers.length} opener(s), every one gated or declared` : 'none')
    : [...failing.map((o) => `${o.id} ${o.state}${o.gate?.kind === 'const' ? ` (${o.gate.text ?? o.gate.name}: ${o.gate.name} = ${o.gate.value}, ${o.gate.where})` : ''} at ${o.where[0]}`), ...broken.map((r) => `${r.const} = ${r.actual} (${r.where}), and the game says it "${r.says}"`)].join('; ');
  return { ok, summary, failing: failing.map((o) => o.id) };
}
/**
 * A page deployed beside the game (release.check-deployed): the game page itself (role 'shell'; Studio's declarations
 * about the page apply) or another page of the folder (role 'other'), against the globals the verified build's
 * scripts read (the manifest's bridges.globals_read and bridge_globals).
 */
export function scanDeployedPage(text, { project = null, name, role = 'shell', globals = [], bridgeGlobals = [] }) {
  const { openers } = scanPage(text, { name, role, globals, bridgeGlobals, engine: /^(?:index\.js|\.\.\/engine\/engine-[0-9a-f]{12}\.js)$/ });
  const stale = declare(openers, role === 'shell' ? (DECLARED[project] ?? []) : [], { page: text });
  return { ...verdict(openers), openers, stale_declarations: stale };
}

/**
 * Scan a tree that ships (a session copy, or a game folder with `excluded` its export filter).
 * opts.project: the project id (Studio's declarations); opts.shell: the exported page (its HTML, the head include).
 */
export function scanBridges(root, { project = null, excluded = null, shell = '' } = {}) {
  const files = scripts(root, excluded); const lexed = new Map(files.map((f) => [f, lex(fs.readFileSync(path.join(root, f), 'utf8').split('\n'))]));
  const sym = symbols(root, lexed); const guards = guardScan(sym);
  const flagConsts = [...sym.consts.values()].flatMap((m) => [...m.values()]).filter((c) => typeof c.value === 'string' && FLAG_LITERAL.test(c.value));
  const address = []; const globals = new Map(); const env = new Map(); const flagUses = new Map(); let cmdline = false;
  for (const [f, L] of lexed) L.forEach((l, i) => {
    const where = `${f}:${i + 1}`;
    const a = addressAt(l); if (a >= 0) address.push({ where, line: l.code.trim(), guards: guards(L, i, a, f) });
    for (const g of globalsOf(l)) { if (!globals.has(g)) globals.set(g, []); globals.get(g).push(where); }
    for (const m of l.code.matchAll(/OS\.(?:get|has)_environment\(\s*"([A-Za-z0-9_]+)"\s*\)/g)) { if (!env.has(m[1])) env.set(m[1], []); env.get(m[1]).push(where); }
    if (/OS\s*\.\s*get_cmdline_(?:user_)?args\(/.test(l.code)) cmdline = true;
    if (l.inString || /^\s*(?:static\s+)?const\s/.test(l.code)) return;   // a flag's declaration is not a use of it
    const reads = flagReads(l.code);
    for (const c of flagConsts) for (const m of l.code.matchAll(new RegExp(`\\b${c.name}\\b`, 'g'))) reads.push({ key: key(c.value), index: m.index });
    for (const r of reads) { if (!flagUses.has(r.key)) flagUses.set(r.key, []); flagUses.get(r.key).push({ where, line: l.code.trim(), guards: guards(L, i, r.index, f) }); }
  });
  const bridgeGlobals = [...globals.keys()].filter((g) => FLAG_GLOBAL.test(g));
  const page = shell ? scanPage(shell, { name: 'index.html', role: 'shell', globals: [...globals.keys()], bridgeGlobals }) : { openers: [], address_reads: [] };
  const anyAddress = address.length > 0 || page.address_reads.length > 0;

  const openers = [];
  const pack = (uses) => { const j = judge(uses); const unresolved = uses.flatMap((u) => u.guards.filter((g) => g.kind === 'unresolved').map((g) => g.why)); return { state: j.state, gate: j.gate, where: uses.map((u) => u.where), sites: uses.map((u) => u.line), ...(unresolved.length ? { unresolved: [...new Set(unresolved)] } : {}) }; };
  for (const a of address) { const j = pack([a]); openers.push({ id: `address:${a.where}`, kind: 'address', name: a.where, ...j, state: j.state === 'ungated' ? 'unknown' : j.state, why: j.state === 'ungated' ? 'the game reads the page\'s address here, ungated: what it reads from it cannot be enumerated' : undefined }); }
  for (const [k, uses] of [...flagUses].sort()) {
    if (!anyAddress) openers.push({ id: `url:${k}`, kind: 'url', name: k, state: 'gated', gate: { kind: 'no-address', why: 'neither the scripts nor the page read the page\'s address: the flag is a command-line option off the Web' }, where: uses.map((u) => u.where), sites: uses.map((u) => u.line) });
    else openers.push({ id: `url:${k}`, kind: 'url', name: k, ...pack(uses) });
  }
  const shellOpeners = new Map(page.openers.filter((o) => o.kind === 'page-script').map((o) => [o.name, o]));
  for (const [g, where] of [...globals].sort()) {
    const s = shellOpeners.get(g);
    if (s) openers.push({ ...s, where: [...where, ...s.where] });
    else if (FLAG_GLOBAL.test(g)) openers.push({ id: `page:${g}`, kind: 'page-script', name: g, state: 'gated', gate: { kind: 'page-script', why: 'only script on the page sets it before the engine reads it; no address does' }, where });
  }
  openers.push(...page.openers.filter((o) => o.kind !== 'page-script'));
  for (const [e, where] of [...env].sort()) openers.push({ id: `env:${e}`, kind: 'environment', name: e, state: 'gated', gate: { kind: 'environment', why: 'a browser sets no environment variable' }, where });
  for (const a of inputActions(root)) {
    const uses = []; for (const [f, L] of lexed) L.forEach((l, i) => { if (l.inString) return; for (const m of l.code.matchAll(/&?"((?:[^"\\]|\\.)*)"/g)) if (m[1] === a.name) uses.push({ where: `${f}:${i + 1}`, line: l.code.trim(), guards: guards(L, i, m.index, f) }); });
    openers.push(uses.length ? { id: `input:${a.name}`, kind: 'input', name: a.name, ...pack(uses), why: 'an input action any player can press', where: [a.where, ...uses.map((u) => u.where)] }
      : { id: `input:${a.name}`, kind: 'input', name: a.name, state: 'gated', gate: { kind: 'unused', why: 'declared, read by no script that ships' }, where: [a.where] });
  }
  // Studio's declarations: applied only while the game's code still says what they rely on, line for line
  const gdLines = [...lexed.values()].flatMap((L) => L.filter((l) => !l.inString).map((l) => l.code.trim()).filter(Boolean));
  const stale = declare(openers, DECLARED[project] ?? [], { gdLines, page: shell ? shell : null, root });
  const { ok, summary } = verdict(openers, sym.rules);
  return { ok, summary, openers, rules: sym.rules, address_reads: address.map((a) => a.where), page_address_reads: page.address_reads, globals_read: [...globals.keys()].sort(), bridge_globals: bridgeGlobals.sort(), reads_cmdline: cmdline, stale_declarations: stale, scanned: files.length };
}
